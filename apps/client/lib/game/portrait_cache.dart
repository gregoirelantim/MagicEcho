import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'art/hero_art.dart';

/// Hero portraits rasterised once, for small medallions (overhead bars,
/// minimap, kill feed, target picker) drawn every frame.
abstract final class PortraitCache {
  static final Map<int, ui.Image> _images = {};
  static final Map<int, ui.Image> _round = {};
  static final Paint paint = Paint()..filterQuality = FilterQuality.medium;
  static final Paint _bg = Paint();
  static final Paint _ring = Paint()..style = PaintingStyle.stroke;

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

  /// The portrait already clipped to a circle (no clip needed to draw it).
  static ui.Image? round(int hero) {
    final cached = _round[hero];
    if (cached != null) return cached;
    final img = of(hero);
    if (img == null) return null;
    try {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 64, 64)));
      c.drawImage(img, Offset.zero, paint);
      return _round[hero] = rec.endRecording().toImageSync(64, 64);
    } catch (_) {
      return null;
    }
  }

  static const Rect _src = Rect.fromLTWH(0, 0, 64, 64);

  /// Draws the round portrait of [hero] in the circle ([c], [r]).
  static void drawRound(Canvas canvas, Offset c, double r, int hero) {
    final img = round(hero);
    if (img != null) canvas.drawImageRect(img, _src, Rect.fromCircle(center: c, radius: r), paint);
  }

  /// Round medallion: portrait in a circle with a coloured ring. [alpha]
  /// below 1 fades it without an offscreen layer (the opaque portrait hides
  /// the dark backing disc, which is then left out).
  static void medallion(Canvas canvas, Offset c, double r, int hero, Color ring,
      {double ringWidth = 1.5, double alpha = 1}) {
    if (alpha >= 1) {
      canvas.drawCircle(c, r + ringWidth, _bg..color = const Color(0xF00B0F14));
      drawRound(canvas, c, r, hero);
    } else {
      final img = round(hero);
      if (img != null) {
        canvas.drawImageRect(img, _src, Rect.fromCircle(center: c, radius: r),
            _faded..color = Color.fromRGBO(255, 255, 255, alpha));
      }
    }
    canvas.drawCircle(
        c,
        r + ringWidth * 0.3,
        _ring
          ..strokeWidth = ringWidth
          ..color = alpha >= 1 ? ring : ring.withOpacity(ring.opacity * alpha));
  }

  static final Paint _faded = Paint()..filterQuality = FilterQuality.medium;
}
