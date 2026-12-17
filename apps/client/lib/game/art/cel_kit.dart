// Shared "punchy" rendering kit: bold ink outline, 3-tone cel shading baked
// with path booleans, emissive strokes, plus a tiny live rig helper that draws
// baked part sprites with a drop-shadow copy and a coloured rim copy.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'art_kit.dart';

const int kInk = 0xFF120A22;

/// Cel-shading kit (bake time only).
class Cel {
  static final Paint _f = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  /// Unit vector toward the light, in sprite space.
  static double lx = -0.6, ly = -0.8;

  /// Bake-time volume boost (monsters): deeper shadow / lit crescents and a
  /// soft gloss highlight on every part big enough to read.
  static double toneMul = 1;
  static bool gloss = false;
  static final Paint _g = Paint()
    ..isAntiAlias = true
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);

  // Shadows go violet-navy (never black), highlights warm cream.
  static int sh(int c, [double k = 0.36]) => mixC(c, (c & 0xFF000000) | 0x2B1D6C, k);
  static int hi(int c, [double k = 0.5]) => mixC(c, (c & 0xFF000000) | 0xFFF6D0, k);

  /// In-game hero bake rules (set by HeroRig while baking parts): drop
  /// strokes thinner than [minFeature] and shapes smaller than twice it
  /// (stitches, studs, hairlines vanish at play size anyway), and normalise
  /// outlines to two weights (outer silhouette 1.6, interior 0.8).
  static double minFeature = 0;

  static bool _tiny(Path p) => minFeature > 0 && p.getBounds().longestSide < minFeature * 2.3;

  /// Hero bake value floor (0 = off): colours darker than [liftKnee] are
  /// remapped into [liftLo, liftKnee] (hue and saturation kept), so base
  /// colours land at 55-75 % and nothing but the ink drops under ~35 %.
  static double liftLo = 0, liftKnee = 0.62;
  static final Map<int, int> _liftMemo = {};

  static int lift(int c) => liftLo <= 0 ? c : liftColor(c, liftLo, liftKnee);

  static int liftColor(int c, double lo, double knee) {
    if ((c & 0xFFFFFF) == (kInk & 0xFFFFFF)) return c;
    // arithmetic key (web ints: no 64-bit shifts)
    final key = (c & 0xFFFFFFFF) + ((lo * 1000).round() * 1024 + (knee * 1000).round()) * 4294967296;
    final m = _liftMemo[key];
    if (m != null) return m;
    final r = (c >> 16) & 0xFF, g = (c >> 8) & 0xFF, b = c & 0xFF;
    final v = math.max(r, math.max(g, b)) / 255;
    var out = c;
    if (v < knee) {
      final nv = lo + v * (knee - lo) / knee;
      if (v < 0.04) {
        // near black: a violet-navy of the target value
        final k = nv / (0x6C / 255);
        out = (c & 0xFF000000) | (((0x2B * k).round()) << 16) | (((0x1D * k).round()) << 8) | (0x6C * k).round();
      } else {
        final k = nv / v;
        int ch(int x) => math.min(255, (x * k).round());
        out = (c & 0xFF000000) | (ch(r) << 16) | (ch(g) << 8) | ch(b);
      }
    }
    return _liftMemo[key] = out;
  }

  static void _fill(Canvas c, Path p, int col) {
    _f
      ..shader = null
      ..maskFilter = null
      ..color = Color(col);
    c.drawPath(p, _f);
  }

  static void fill(Canvas c, Path p, int col) {
    if (_tiny(p)) return;
    _fill(c, p, lift(col));
  }

  static void ink(Canvas c, Path p, [double w = 1.3]) {
    if (minFeature > 0) w = w >= 1.2 ? 1.6 : (w >= 0.55 ? 0.8 : w);
    _s
      ..shader = null
      ..maskFilter = null
      ..color = const Color(kInk)
      ..strokeWidth = w * 2;
    c.drawPath(p, _s);
  }

  static void _stroke(Canvas c, Path p, int col, double w) {
    _s
      ..shader = null
      ..maskFilter = null
      ..color = Color(col)
      ..strokeWidth = w;
    c.drawPath(p, _s);
  }

  static void stroke(Canvas c, Path p, int col, double w) {
    if (minFeature > 0 && w < minFeature) return;
    _stroke(c, p, lift(col), w);
  }

  static void seg(Canvas c, double x1, double y1, double x2, double y2, int col, double w) =>
      stroke(c, Path()..moveTo(x1, y1)..lineTo(x2, y2), col, w);

  /// Base + hard shadow crescent (away from the light) + lit crescent.
  static void tone(Canvas c, Path p, int base, {double d = 3, double h = 1.5, int? shC, int? hiC}) {
    d *= toneMul;
    h *= toneMul;
    base = lift(base);
    if (shC != null) shC = lift(shC);
    if (hiC != null) hiC = lift(hiC);
    _fill(c, p, base);
    if (d > 0) {
      _fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(lx * d, ly * d))), shC ?? sh(base));
    }
    if (h > 0) {
      _fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(-lx * h, -ly * h))), hiC ?? hi(base));
    }
  }

  static void part(Canvas c, Path p, int base,
      {double ow = 1.3, double d = 3, double h = 1.5, int? shC, int? hiC}) {
    if (_tiny(p)) return;
    if (ow > 0) ink(c, p, ow);
    tone(c, p, base, d: d, h: h, shC: shC, hiC: hiC);
    if (gloss) _gloss(c, p);
  }

  /// Soft specular sheen toward the light, clipped to the part.
  static void _gloss(Canvas c, Path p) {
    final b = p.getBounds();
    if (b.shortestSide < 6) return;
    c.save();
    c.clipPath(p);
    final cx = b.center.dx + lx * b.width * 0.24, cy = b.center.dy + ly * b.height * 0.24;
    _g.color = const Color(0x55FFFFFF);
    c.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: b.width * 0.42, height: b.height * 0.3), _g);
    _g.color = const Color(0xB0FFFFFF);
    c.drawOval(Rect.fromCenter(center: Offset(cx + lx * 1.2, cy + ly * 1.2), width: b.width * 0.12, height: b.height * 0.08), _g);
    c.restore();
  }

  /// Crisp specular glint.
  static void spec(Canvas c, double x, double y, double rx, double ry, [double rot = 0, int col = 0xF2FFFFFF]) {
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    fill(c, Bk.oval(0, 0, rx, ry), col);
    c.restore();
  }

  /// Emissive stroke (rune lines, cracks): blurred halo + hot core.
  static void emitLine(Canvas c, Path p, int rgb, double w) {
    _s
      ..shader = null
      ..color = Color(0xAA000000 | (rgb & 0xFFFFFF))
      ..strokeWidth = w * 2.6
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 1.2);
    c.drawPath(p, _s);
    _s.maskFilter = null;
    _stroke(c, p, 0xFF000000 | rgb, w);
    _stroke(c, p, lightC(0xFF000000 | rgb, 0.6), w * 0.4);
  }

  /// Emissive filled shape (gems, eyes).
  static void emit(Canvas c, Path p, int rgb, [double halo = 2.5]) {
    _f
      ..shader = null
      ..color = Color(0x99000000 | (rgb & 0xFFFFFF))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, halo);
    c.drawPath(p, _f);
    _f.maskFilter = null;
    _fill(c, p, 0xFF000000 | rgb);
  }
}

/// The part sprites of one character packed in one image, each with its
/// white silhouette (and both mirrored when asked): [Rig.d] then draws a
/// part, its drop shadow, its rim and its tint as quads of one atlas draw.
class PartAtlas {
  final Image image;
  final Map<Sprite, Float32List> _cells = Map.identity();
  PartAtlas._(this.image);

  /// Cell of [s]: colour x, y, silhouette x, y, width, height, then the
  /// mirrored colour x, y and silhouette x, y (-1 when not packed).
  Float32List? cell(Sprite s) => _cells[s];

  static const double _gap = 2;

  /// Packs [parts] ([mirrored] ones also flipped top to bottom).
  factory PartAtlas.pack(List<Sprite> parts, Set<Sprite> mirrored) {
    const maxW = 1400.0;
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final white = Paint()..colorFilter = const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn);
    final plain = Paint();
    final cells = <Sprite, Float32List>{};
    var x = _gap, y = _gap, rowH = 0.0, w = 0.0;
    (double, double) place(Sprite s, bool flip, Paint p) {
      final sw = s.src.width, sh = s.src.height;
      if (x + sw + _gap > maxW && x > _gap) {
        x = _gap;
        y += rowH + _gap;
        rowH = 0;
      }
      if (flip) {
        c.save();
        c.translate(x, y + sh);
        c.scale(1, -1);
        c.drawImage(s.image, Offset.zero, p);
        c.restore();
      } else {
        c.drawImage(s.image, Offset(x, y), p);
      }
      final at = (x, y);
      x += sw + _gap;
      if (sh > rowH) rowH = sh;
      if (x > w) w = x;
      return at;
    }

    for (final s in parts) {
      if (cells.containsKey(s)) continue;
      final f = Float32List(10);
      final a = place(s, false, plain), b = place(s, false, white);
      f[0] = a.$1;
      f[1] = a.$2;
      f[2] = b.$1;
      f[3] = b.$2;
      f[4] = s.src.width;
      f[5] = s.src.height;
      f[6] = -1;
      if (mirrored.contains(s)) {
        final m = place(s, true, plain), n = place(s, true, white);
        f[6] = m.$1;
        f[7] = m.$2;
        f[8] = n.$1;
        f[9] = n.$2;
      }
      cells[s] = f;
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(w.ceil(), (y + rowH + _gap).ceil());
    pic.dispose();
    return PartAtlas._(img).._cells.addAll(cells);
  }
}

/// Live part drawing (no allocations): sprites at local transforms with a
/// drop-shadow copy and an optional coloured rim copy, plus ink limbs.
class Rig {
  static final Paint p = Paint()..filterQuality = FilterQuality.low;
  static final Paint _drop = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0x6A0A1030), BlendMode.srcIn);
  static final Map<int, Paint> _rims = {};
  static final List<Paint> _flash = [
    for (var i = 1; i <= 6; i++)
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color.fromRGBO(255, 246, 236, i / 6 * 0.85), BlendMode.srcATop)
  ];
  static final Paint _ls = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Path _lp = Path();

  static final List<Paint> _frost = [
    for (var i = 1; i <= 6; i++)
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color.fromRGBO(150, 210, 245, i / 6 * 0.6), BlendMode.srcATop)
  ];
  static final List<Paint> _dark = [
    for (var i = 1; i <= 6; i++)
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color.fromRGBO(10, 12, 18, i / 6 * 0.55), BlendMode.srcATop)
  ];

  static Paint cur = p;
  static Paint? rim;

  // ---- batched drawing: with an atlas set (see [useAtlas]), the parts
  // are queued as quads in the canvas' current coordinates and sent in one
  // draw at the next [flush]. The transform must not change, and nothing
  // else be drawn, without a flush first ([Fx] effects flush by themselves).
  static PartAtlas? _atlas;
  static const int _maxQ = 160;
  static final Float32List _xf = Float32List(_maxQ * 4), _rc = Float32List(_maxQ * 4);
  static final Int32List _qc = Int32List(_maxQ);
  static int _nq = 0;
  static const int _dropArgb = 0x6A0A1030;
  static int _rimArgb = 0, _tintArgb = 0;
  static final Paint _atlasP = Paint()..filterQuality = FilterQuality.low;

  /// Parts are drawn from [a] until [end] (null: one draw per sprite).
  static void useAtlas(PartAtlas? a) => _atlas = batching ? a : null;

  /// Tests only: false draws every sprite on its own (the reference).
  static bool batching = true;

  /// Draws the queued parts.
  static void flush(Canvas c) {
    final n = _nq;
    if (n == 0) return;
    _nq = 0;
    Fx.pending = null;
    c.drawRawAtlas(_atlas!.image, Float32List.sublistView(_xf, 0, n * 4), Float32List.sublistView(_rc, 0, n * 4),
        Int32List.sublistView(_qc, 0, n), BlendMode.modulate, null, _atlasP);
  }

  static void _quad(double cx, double cy, double w, double h, double scos, double ssin, double tx, double ty,
      int argb) {
    final i = _nq * 4;
    _xf[i] = scos;
    _xf[i + 1] = ssin;
    _xf[i + 2] = tx;
    _xf[i + 3] = ty;
    _rc[i] = cx;
    _rc[i + 1] = cy;
    _rc[i + 2] = cx + w;
    _rc[i + 3] = cy + h;
    _qc[_nq++] = argb;
  }

  /// Queues [s] (drop, rim, part, tint) when the atlas holds it and the
  /// transform is a rotation with one scale (mirrored or not).
  static bool _queue(Canvas c, Sprite s, double x, double y, double rot, double sx, double sy, bool useRim,
      bool drop) {
    final cell = _atlas!.cell(s);
    if (cell == null || sx <= 0) return false;
    final flip = sy == -sx;
    if (!flip && sy != sx) return false;
    if (flip && cell[6] < 0) return false;
    if (_nq + 4 > _maxQ) flush(c);
    final w = cell[4], h = cell[5];
    final k = s.dst.width / w * sx; // units per atlas pixel
    final cr = rot == 0 ? 1.0 : math.cos(rot), sr = rot == 0 ? 0.0 : math.sin(rot);
    final scos = cr * k, ssin = sr * k;
    // the sprite's corner in its own frame (mirrored: top and bottom swap)
    final lx = s.dst.left * sx, ly = (flip ? -s.dst.bottom : s.dst.top) * sx;
    final tx = x + lx * cr - ly * sr, ty = y + lx * sr + ly * cr;
    final o = flip ? 6 : 0;
    final colX = cell[o], colY = cell[o + 1], silX = cell[o + 2], silY = cell[o + 3];
    if (drop) _quad(silX, silY, w, h, scos, ssin, tx + dx, ty + dy, _dropArgb);
    if (useRim && _rimArgb != 0) _quad(silX, silY, w, h, scos, ssin, tx + rx, ty + ry, _rimArgb);
    _quad(colX, colY, w, h, scos, ssin, tx, ty, 0xFFFFFFFF);
    if (_tintArgb != 0) _quad(silX, silY, w, h, scos, ssin, tx, ty, _tintArgb);
    Fx.pending = flush;
    return true;
  }

  /// Overlay mix for live parts (limbs, cords): amount + colour.
  static double flashK = 0;
  static int flashCol = 0xFFFFF6EC;
  static double dx = 0, dy = 0, rx = 0, ry = 0;

  static Paint rimPaint(int rgb, [double a = 0.9]) => _rims.putIfAbsent(
      ((rgb & 0xFFFFFF) << 4) | (a * 15).round(),
      () => Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color(withA(0xFF000000 | rgb, a)), BlendMode.srcIn));

  /// Sets the frame: [rot] = local rotation; world drop / rim offsets.
  static void begin(double rot, double wdx, double wdy, double wrx, double wry, int? rimRgb, double flash,
      [double rimA = 0.9]) {
    final cr = math.cos(rot), sr = math.sin(rot);
    dx = wdx * cr + wdy * sr;
    dy = -wdx * sr + wdy * cr;
    rx = wrx * cr + wry * sr;
    ry = -wrx * sr + wry * cr;
    rim = rimRgb == null ? null : rimPaint(rimRgb, rimA);
    _rimArgb = rimRgb == null ? 0 : withA(0xFF000000 | rimRgb, rimA);
    final f = flash.clamp(0.0, 1.0);
    flashK = f * 0.85;
    flashCol = 0xFFFFF6EC;
    cur = f > 0.05 ? _flash[(f * 6).ceil().clamp(1, 6) - 1] : p;
    _tintArgb = f > 0.05 ? withA(0xFFFFF6EC, (f * 6).ceil().clamp(1, 6) / 6 * 0.85) : 0;
  }

  /// Optional status tint after [begin]: [frost] (frozen / slowed) or [dark]
  /// (downed), each 0..1. A running hit flash wins.
  static void tint(double frost, double dark) {
    if (flashK > 0.04) return;
    if (frost > 0.03) {
      final f = frost.clamp(0.0, 1.0);
      cur = _frost[(f * 6).ceil().clamp(1, 6) - 1];
      _tintArgb = withA(0xFF96D2F5, (f * 6).ceil().clamp(1, 6) / 6 * 0.6);
      flashK = f * 0.6;
      flashCol = 0xFF96D2F5;
    } else if (dark > 0.03) {
      final f = dark.clamp(0.0, 1.0);
      cur = _dark[(f * 6).ceil().clamp(1, 6) - 1];
      _tintArgb = withA(0xFF0A0C12, (f * 6).ceil().clamp(1, 6) / 6 * 0.55);
      flashK = f * 0.55;
      flashCol = 0xFF0A0C12;
    }
  }

  static final Map<int, List<Paint>> _team = {};

  /// Team tint after [begin] (mirror enemies): [rgb] over the parts at
  /// [k] (0..1). A running hit flash wins.
  static void teamTint(int rgb, double k) {
    if (flashK > 0.04 || k <= 0.03) return;
    final list = _team.putIfAbsent(
        rgb & 0xFFFFFF,
        () => [
              for (var i = 1; i <= 6; i++)
                Paint()
                  ..filterQuality = FilterQuality.low
                  ..colorFilter = ColorFilter.mode(Color(withA(0xFF000000 | rgb, i / 6 * 0.6)), BlendMode.srcATop)
            ]);
    final f = k.clamp(0.0, 1.0);
    cur = list[(f / 0.6 * 6).ceil().clamp(1, 6) - 1];
    _tintArgb = withA(0xFF000000 | rgb, (f / 0.6 * 6).ceil().clamp(1, 6) / 6 * 0.6);
    flashK = f;
    flashCol = 0xFF000000 | rgb;
  }

  /// Ends the frame (flush the queued parts first).
  static void end() {
    assert(_nq == 0, 'Rig.flush before Rig.end');
    _atlas = null;
    _rimArgb = 0;
    _tintArgb = 0;
    rim = null;
    cur = p;
    flashK = 0;
    flashCol = 0xFFFFF6EC;
  }

  static void d(Canvas c, Sprite s, double x, double y,
      {double rot = 0, double sx = 1, double sy = 1, double ky = 0, bool useRim = true, bool drop = true}) {
    if (_atlas != null) {
      if (ky == 0 && _queue(c, s, x, y, rot, sx, sy, useRim, drop)) return;
      flush(c);
    }
    c.save();
    c.translate(x, y);
    if (rot != 0) c.rotate(rot);
    if (sx != 1 || sy != 1) c.scale(sx, sy);
    if (ky != 0) c.skew(0, ky);
    final r = useRim ? rim : null;
    if (drop || r != null) {
      final cr = math.cos(rot), sr = math.sin(rot);
      if (drop) {
        final ox = (dx * cr + dy * sr) / sx, oy = (-dx * sr + dy * cr) / sy;
        c.translate(ox, oy);
        s.draw(c, _drop);
        c.translate(-ox, -oy);
      }
      if (r != null) {
        final ox = (rx * cr + ry * sr) / sx, oy = (-rx * sr + ry * cr) / sy;
        c.translate(ox, oy);
        s.draw(c, r);
        c.translate(-ox, -oy);
      }
    }
    s.draw(c, cur);
    c.restore();
  }

  /// Live tapered-free limb: ink + colour + lit edge, with drop shadow.
  static void limb(Canvas c, double x1, double y1, double ex, double ey, double x2, double y2, double w, int col) {
    if (_nq > 0) flush(c);
    _lp
      ..reset()
      ..moveTo(x1, y1)
      ..quadraticBezierTo(ex, ey, x2, y2);
    c.save();
    c.translate(dx, dy);
    _ls
      ..strokeWidth = w + 2.6
      ..color = const Color(0x6A0A1030);
    c.drawPath(_lp, _ls);
    c.restore();
    _ls
      ..strokeWidth = w + 2.6
      ..color = const Color(kInk);
    c.drawPath(_lp, _ls);
    _ls
      ..strokeWidth = w
      ..color = Color(mixC(col, flashCol, flashK));
    c.drawPath(_lp, _ls);
    _ls
      ..strokeWidth = w * 0.3
      ..color = Color(mixC(Cel.hi(col, 0.35), flashCol, flashK));
    c.save();
    c.translate(-dx * 0.35, -dy * 0.35);
    c.drawPath(_lp, _ls);
    c.restore();
  }
}
