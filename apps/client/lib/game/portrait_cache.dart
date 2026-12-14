import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'art/hero_art.dart';

/// Hero portraits rasterised once, for small medallions (overhead bars,
/// minimap) drawn every frame.
abstract final class PortraitCache {
  static final Map<int, ui.Image> _images = {};
  static final Paint paint = Paint()..filterQuality = FilterQuality.medium;

  static ui.Image? of(int hero) {
    final cached = _images[hero];
    if (cached != null) return cached;
    try {
      final rec = ui.PictureRecorder();
      HeroArt.paintPortrait(Canvas(rec), const Rect.fromLTWH(0, 0, 64, 64), hero);
      return _images[hero] = rec.endRecording().toImageSync(64, 64);
    } catch (_) {
      return null;
    }
  }

  /// Round medallion: portrait clipped to a circle with a coloured ring.
  static void medallion(Canvas canvas, Offset c, double r, int hero, Color ring, {double ringWidth = 1.5}) {
    canvas.drawCircle(c, r + ringWidth, Paint()..color = const Color(0xF00B0F14));
    final img = of(hero);
    if (img != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCircle(center: c, radius: r), paint);
      canvas.restore();
    }
    canvas.drawCircle(
        c,
        r + ringWidth * 0.3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringWidth
          ..color = ring);
  }
}
