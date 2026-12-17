import 'dart:math' as math;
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
  final TextPainter tp;

  /// Margin around the layout box, in logical units (room for the shadow).
  final double pad;

  /// Image pixels per logical unit, and the position whose device pixel is
  /// a whole number (the image is snapped to device pixels: sharp glyphs).
  final double res;
  double originX, originY;
  ui.Image? _img;

  BakedText(this.tp, {required this.pad, required this.res, this.originX = 0, this.originY = 0});

  double get width => tp.width;
  double get height => tp.height;

  static final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  /// Device pixels per logical pixel of the main view.
  static double get dpr => ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1.0;

  ui.Image _bake() {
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

  /// Draws the text with its layout box at [o], faded by [alpha].
  void paint(Canvas canvas, Offset o, {double alpha = 1, bool snap = true}) {
    final img = _img ??= _bake();
    var x = o.dx - pad, y = o.dy - pad;
    if (snap) {
      x = originX + ((x - originX) * res).roundToDouble() / res;
      y = originY + ((y - originY) * res).roundToDouble() / res;
    }
    _paint.color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(x, y, img.width / res, img.height / res), _paint);
  }

  void dispose() {
    _img?.dispose();
    _img = null;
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
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Barlow',
          fontSize: size * 1.12,
          color: color,
          fontWeight: weight,
          letterSpacing: 0.3,
          shadows: shadow
              ? const [Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1))]
              : null,
        ),
      ),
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
