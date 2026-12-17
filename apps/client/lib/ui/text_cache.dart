import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// A laid-out text rasterised once into an image (with its blurred shadow)
/// and drawn as one image afterwards.
///
/// A text shadow with a blur radius is a Gaussian blur of the glyphs: drawn
/// live it costs several offscreen render passes per text and per frame on
/// the GPU (Impeller keeps no raster cache). Baked, the blur is paid once.
/// Same interface as the part of [TextPainter] the per-frame painters use.
class BakedText {
  /// The laid-out text of a whole-string image (null for a glyph run).
  final TextPainter? tp;

  /// Margin around the layout box, in logical units (room for the shadow).
  final double pad;

  /// Image pixels per logical unit, and the position whose device pixel is
  /// a whole number (the image is snapped to device pixels: sharp glyphs).
  final double res;
  double originX, originY;
  ui.Image? _img;

  /// Glyph run (see [BakedText.run]): per piece, its atlas cell (or -1 and
  /// its own images) and its x offset.
  final _GlyphSet? _set;
  final List<_Piece?>? _pieces;
  final List<int>? _cells;
  final List<double>? _dx;
  final double _w, _h;

  BakedText(TextPainter this.tp, {required this.pad, required this.res, this.originX = 0, this.originY = 0})
      : _set = null,
        _pieces = null,
        _cells = null,
        _dx = null,
        _w = tp.width,
        _h = tp.height;

  BakedText._run(this._set, this._pieces, this._cells, this._dx, this._w, this._h, this.pad, this.res)
      : tp = null,
        originX = 0,
        originY = 0;

  /// Whether [text] changes too often to bake as one image (numbers:
  /// health, timers, damage, cooldowns).
  static bool volatile(String text) {
    for (var i = 0; i < text.length; i++) {
      final u = text.codeUnitAt(i);
      if (u >= 0x30 && u <= 0x39) return true;
    }
    return false;
  }

  static final Map<String, _GlyphSet> _sets = {};

  /// A text drawn from shared glyphs, so a number that changes all the time
  /// never bakes a new image: digits and their usual company come from one
  /// atlas per style (one draw for a whole number), any other run of
  /// characters is one shared image pair. Shadows and glyphs are apart, the
  /// shadows drawn first. Same pixels as the whole string baked at once,
  /// kerning between a digit and its neighbours aside. [styleKey]
  /// identifies [style]; [shadows] are its shadows (the style itself must
  /// not carry them).
  factory BakedText.run(String text, String styleKey, TextStyle style, List<Shadow>? shadows,
      {required double pad, required double res}) {
    final set = _sets.putIfAbsent('$styleKey|$res', () => _GlyphSet(style, shadows, pad, res));
    final pieces = <_Piece?>[];
    final cells = <int>[];
    final dx = <double>[];
    var x = 0.0;
    var i = 0;
    while (i < text.length) {
      final k = _GlyphSet.cellOf(text.codeUnitAt(i));
      if (k >= 0) {
        pieces.add(null);
        cells.add(k);
        dx.add(x);
        x += set.advance[k];
        i++;
        continue;
      }
      var j = i + 1;
      while (j < text.length && _GlyphSet.cellOf(text.codeUnitAt(j)) < 0) {
        j++;
      }
      final part = text.substring(i, j);
      final pc = set.runs[part] ??= _Piece(part, style, shadows, pad, res);
      pieces.add(pc);
      cells.add(-1);
      dx.add(x);
      x += pc.width;
      i = j;
    }
    return BakedText._run(set, pieces, cells, dx, x, set.height, pad, res);
  }

  double get width => _w;
  double get height => _h;

  static final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  /// Device pixels per logical pixel of the main view.
  static double get dpr => ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1.0;

  /// Benches only: images baked and still alive.
  static int debugLive = 0, debugBaked = 0;
  static void Function(String text)? debugOnBake;
  static Map<String, int> debugSizes() => {'text.live': debugLive, 'text.baked': debugBaked};

  static ui.Image _bakeTp(TextPainter tp, double pad, double res) {
    debugLive++;
    debugBaked++;
    debugOnBake?.call(tp.text?.toPlainText() ?? '');
    final w = math.max(1, ((tp.width + pad * 2) * res).ceil());
    final h = math.max(1, ((tp.height + pad * 2) * res).ceil());
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(res);
    tp.paint(c, Offset(pad, pad));
    final pic = rec.endRecording();
    final img = pic.toImageSync(w, h);
    pic.dispose();
    return img;
  }

  static void _blit(Canvas canvas, ui.Image img, double x, double y, double res, bool snap, double ox, double oy) {
    if (snap) {
      x = ox + ((x - ox) * res).roundToDouble() / res;
      y = oy + ((y - oy) * res).roundToDouble() / res;
    }
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(x, y, img.width / res, img.height / res), _paint);
  }

  /// Draws the text with its layout box at [o], faded by [alpha].
  void paint(Canvas canvas, Offset o, {double alpha = 1, bool snap = true}) {
    _paint.color = Color.fromRGBO(255, 255, 255, alpha);
    final pieces = _pieces;
    if (pieces == null) {
      final img = _img ??= _bakeTp(tp!, pad, res);
      _blit(canvas, img, o.dx - pad, o.dy - pad, res, snap, originX, originY);
      return;
    }
    final dx = _dx!, cells = _cells!, set = _set!;
    final y = o.dy - pad;
    var atlas = 0;
    for (var i = 0; i < pieces.length; i++) {
      final sh = pieces[i]?.shadow;
      if (sh != null) _blit(canvas, sh, o.dx + dx[i] - pad, y, res, snap, originX, originY);
      if (cells[i] >= 0) atlas++;
    }
    if (atlas > 0) {
      // every atlas glyph of the text in one draw: shadows, then glyphs
      final n = math.min(atlas, _maxQuads ~/ 2);
      final argb = ((alpha.clamp(0.0, 1.0) * 255).round() << 24) | 0xFFFFFF;
      var q = 0;
      if (set.shadowed) {
        for (var i = 0, k = 0; i < pieces.length && k < n; i++) {
          final cl = cells[i];
          if (cl < 0) continue;
          k++;
          if (cl == _GlyphSet.space) continue;
          set.quad(q++, cl, true, o.dx + dx[i], o.dy, snap, originX, originY, argb);
        }
      }
      for (var i = 0, k = 0; i < pieces.length && k < n; i++) {
        final cl = cells[i];
        if (cl < 0) continue;
        k++;
        if (cl == _GlyphSet.space) continue;
        set.quad(q++, cl, false, o.dx + dx[i], o.dy, snap, originX, originY, argb);
      }
      if (q > 0) {
        canvas.drawRawAtlas(set.atlas, Float32List.sublistView(_xf, 0, q * 4), Float32List.sublistView(_rc, 0, q * 4),
            Int32List.sublistView(_col, 0, q), BlendMode.modulate, null, _atlasPaint);
      }
    }
    for (var i = 0; i < pieces.length; i++) {
      final pc = pieces[i];
      if (pc != null) _blit(canvas, pc.glyph, o.dx + dx[i] - pad, y, res, snap, originX, originY);
    }
  }

  static const int _maxQuads = 96;
  static final Float32List _xf = Float32List(_maxQuads * 4), _rc = Float32List(_maxQuads * 4);
  static final Int32List _col = Int32List(_maxQuads);
  static final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.low;

  void dispose() {
    if (_img != null) debugLive--;
    _img?.dispose();
    _img = null;
  }
}

/// The shared glyphs of one text style at one resolution: an atlas of the
/// digits and their usual company (glyph row at [res], shadow row at half
/// of it: a blur needs no more), and the other runs met so far.
class _GlyphSet {
  static const String chars = '0123456789:/.-+s%x,';
  static const int space = 19;
  static final List<int> _cellOf = () {
    final t = List<int>.filled(128, -1);
    for (var i = 0; i < chars.length; i++) {
      t[chars.codeUnitAt(i)] = i;
    }
    t[0x20] = space;
    return t;
  }();

  /// Atlas cell of a UTF-16 code unit, -1 when it is not in the atlas.
  static int cellOf(int u) => u < 128 ? _cellOf[u] : -1;

  final double pad, res;
  final Map<String, _Piece> runs = {};
  final List<double> advance = List.filled(20, 0);
  late final double height;
  late final ui.Image atlas;
  late final bool shadowed;

  // atlas geometry (pixels): glyph cells then shadow cells below
  late final double _gw, _gh, _sw, _sh;
  static const double _gPad = 1;

  _GlyphSet(TextStyle style, List<Shadow>? shadows, this.pad, this.res) {
    BakedText.debugLive++;
    BakedText.debugBaked++;
    BakedText.debugOnBake?.call('(glyph atlas)');
    TextPainter lay(String t, TextStyle st) =>
        TextPainter(text: TextSpan(text: t, style: st), textDirection: TextDirection.ltr)..layout();
    shadowed = shadows != null && shadows.isNotEmpty;
    final glyphs = [for (var i = 0; i < chars.length; i++) lay(chars[i], style)];
    final sp = lay(' ', style);
    advance[space] = sp.width;
    sp.dispose();
    var maxW = 0.0, h = 0.0;
    for (var i = 0; i < glyphs.length; i++) {
      advance[i] = glyphs[i].width;
      if (glyphs[i].width > maxW) maxW = glyphs[i].width;
      if (glyphs[i].height > h) h = glyphs[i].height;
    }
    height = h;
    final sres = res / 2;
    _gw = ((maxW + _gPad * 2) * res).ceilToDouble();
    _gh = ((h + _gPad * 2) * res).ceilToDouble();
    _sw = ((maxW + pad * 2) * sres).ceilToDouble();
    _sh = ((h + pad * 2) * sres).ceilToDouble();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    for (var i = 0; i < glyphs.length; i++) {
      c.save();
      c.translate(i * _gw, 0);
      c.clipRect(Rect.fromLTWH(0, 0, _gw, _gh));
      c.scale(res);
      glyphs[i].paint(c, const Offset(_gPad, _gPad));
      c.restore();
      glyphs[i].dispose();
      if (!shadowed) continue;
      // the shadows alone: transparent glyphs
      final s = lay(chars[i], style.copyWith(color: const Color(0x00000000), shadows: shadows));
      c.save();
      c.translate(i * _sw, _gh);
      c.clipRect(Rect.fromLTWH(0, 0, _sw, _sh));
      c.scale(sres);
      s.paint(c, Offset(pad, pad));
      c.restore();
      s.dispose();
    }
    final pic = rec.endRecording();
    final w = math.max(_gw, shadowed ? _sw : 0) * chars.length;
    atlas = pic.toImageSync(w.ceil(), (_gh + (shadowed ? _sh : 0)).ceil());
    pic.dispose();
  }

  /// Writes quad [q]: the glyph (or shadow) of [cell] with its layout box at
  /// (x, y).
  void quad(int q, int cell, bool shadow, double x, double y, bool snap, double ox, double oy, int argb) {
    final m = shadow ? pad : _gPad;
    final k = shadow ? 2 / res : 1 / res; // units per atlas pixel
    var px = x - m, py = y - m;
    if (snap) {
      px = ox + ((px - ox) * res).roundToDouble() / res;
      py = oy + ((py - oy) * res).roundToDouble() / res;
    }
    final i = q * 4;
    BakedText._xf[i] = k;
    BakedText._xf[i + 1] = 0;
    BakedText._xf[i + 2] = px;
    BakedText._xf[i + 3] = py;
    if (shadow) {
      BakedText._rc[i] = cell * _sw;
      BakedText._rc[i + 1] = _gh;
      BakedText._rc[i + 2] = cell * _sw + _sw;
      BakedText._rc[i + 3] = _gh + _sh;
    } else {
      BakedText._rc[i] = cell * _gw;
      BakedText._rc[i + 1] = 0;
      BakedText._rc[i + 2] = cell * _gw + _gw;
      BakedText._rc[i + 3] = _gh;
    }
    BakedText._col[q] = argb;
  }
}

/// One shared piece of a glyph run: a digit or a run of other characters,
/// its glyphs and its shadows in two images.
class _Piece {
  final double width, height;
  late final ui.Image glyph;
  ui.Image? shadow;

  _Piece._(this.width, this.height);

  factory _Piece(String text, TextStyle style, List<Shadow>? shadows, double pad, double res) {
    TextPainter lay(TextStyle st) =>
        TextPainter(text: TextSpan(text: text, style: st), textDirection: TextDirection.ltr)..layout();
    final g = lay(style);
    final p = _Piece._(g.width, g.height)..glyph = BakedText._bakeTp(g, pad, res);
    g.dispose();
    if (shadows != null && shadows.isNotEmpty && text.trim().isNotEmpty) {
      // the shadows alone: transparent glyphs
      final s = lay(style.copyWith(color: const Color(0x00000000), shadows: shadows));
      p.shadow = BakedText._bakeTp(s, pad, res);
      s.dispose();
    }
    return p;
  }
}

/// Small cache of laid-out texts for per-frame painters. Texts with a shadow
/// are baked into images (see [BakedText]).
class TextCache {
  final Map<String, BakedText> _m = {};

  BakedText get(String text, double size, Color color,
      {FontWeight weight = FontWeight.w800, bool shadow = true}) {
    final key = '$text|$size|${color.value}|${weight.index}|$shadow';
    final hit = _m[key];
    if (hit != null) return hit;
    if (_m.length > 300) {
      for (final b in _m.values) {
        b.dispose();
      }
      _m.clear();
    }
    const shadows = [Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1))];
    final style = TextStyle(
      fontFamily: 'Barlow',
      fontSize: size * 1.12,
      color: color,
      fontWeight: weight,
      letterSpacing: 0.3,
    );
    if (BakedText.volatile(text)) {
      return _m[key] = BakedText.run(text, 'hud|$size|${color.value}|${weight.index}|$shadow', style,
          shadow ? shadows : null,
          pad: shadow ? 9 : 2, res: BakedText.dpr);
    }
    final tp = TextPainter(
      text: TextSpan(text: text, style: shadow ? style.copyWith(shadows: shadows) : style),
      textDirection: TextDirection.ltr,
    )..layout();
    return _m[key] = BakedText(tp, pad: shadow ? 9 : 2, res: BakedText.dpr);
  }

  void paintCentered(Canvas c, String text, Offset at, double size, Color color,
      {FontWeight weight = FontWeight.w800}) {
    final tp = get(text, size, color, weight: weight);
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }
}
