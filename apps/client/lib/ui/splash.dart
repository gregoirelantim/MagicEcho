import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:game_core/data.dart';

import '../game/art/hero_art.dart';
import 'theme.dart';

/// Hero "splash": the 3/4 bust seen through an arcane scrying portal, with
/// light rays, a slowly turning rune ring and embers.
///
/// Layers: animated back (rays, ring) / static bust / animated embers, each in
/// its own RepaintBoundary so the bust is rasterised once.
class HeroSplash extends StatelessWidget {
  final int hero;
  final ValueNotifier<double> time;
  final bool locked;

  /// Portal centre (fraction of the box) and radius (fraction of the
  /// shortest side).
  final Offset center;
  final double radius;
  final bool ring;

  const HeroSplash({
    super.key,
    required this.hero,
    required this.time,
    this.locked = false,
    this.center = const Offset(0.5, 0.47),
    this.radius = 0.44,
    this.ring = true,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      // Static layers are painted once (raster-cached); only the moving
      // parts repaint with [time].
      RepaintBoundary(child: CustomPaint(painter: _SplashBack(null, hero, center, radius, ring, _Part.bloom))),
      RepaintBoundary(child: CustomPaint(painter: _SplashBack(time, hero, center, radius, ring, _Part.rays))),
      RepaintBoundary(child: CustomPaint(painter: _SplashBack(null, hero, center, radius, ring, _Part.well))),
      if (ring)
        RepaintBoundary(child: CustomPaint(painter: _SplashBack(time, hero, center, radius, ring, _Part.runes))),
      RepaintBoundary(child: CustomPaint(painter: _SplashBust(hero, center, radius, locked))),
      RepaintBoundary(
          child: CustomPaint(painter: _Embers(time, Color(Heroes.byIndex(hero).glowColor), center, radius))),
    ]);
  }
}

(Offset, double) _geom(Size size, Offset center, double radius) =>
    (Offset(size.width * center.dx, size.height * center.dy), math.min(size.width, size.height) * radius);

enum _Part { bloom, rays, well, runes }

class _SplashBack extends CustomPainter {
  final ValueNotifier<double>? time;
  final int hero;
  final Offset center;
  final double radius;
  final bool ring;
  final _Part part;
  _SplashBack(this.time, this.hero, this.center, this.radius, this.ring, this.part) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time?.value ?? 0;
    final h = Heroes.byIndex(hero);
    final glow = Color(h.glowColor);
    final (c, r) = _geom(size, center, radius);
    switch (part) {
      case _Part.bloom:
        _bloom(canvas, c, r, glow);
      case _Part.rays:
        _rays(canvas, c, r, glow, t);
      case _Part.well:
        _well(canvas, c, r);
      case _Part.runes:
        _runes(canvas, c, r, glow, t);
    }
  }

  void _bloom(Canvas canvas, Offset c, double r, Color glow) {
    canvas.drawCircle(
        c,
        r * 2.1,
        Paint()
          ..shader = ui.Gradient.radial(
              c, r * 2.1, [glow.withOpacity(0.26), glow.withOpacity(0.08), glow.withOpacity(0)], const [0, 0.45, 1]));
  }

  void _rays(Canvas canvas, Offset c, double r, Color glow, double t) {
    // two shaders (long / short rays) shared by the 16 rays
    final mid = Color.lerp(glow, MagicColors.goldLight, 0.4)!.withOpacity(0.10);
    Shader shader(double len) => ui.Gradient.radial(
        c, len, [Colors.white.withOpacity(0), mid, glow.withOpacity(0)], const [0.3, 0.45, 1]);
    final long = Paint()..shader = shader(r * 2.4);
    final short = Paint()..shader = shader(r * 1.9);
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8 + t * 0.03 + math.sin(t * 0.4 + i) * 0.03;
      final w = (i.isEven ? 0.07 : 0.035) * (0.8 + 0.4 * math.sin(t * 0.7 + i * 1.7));
      final len = r * (i.isEven ? 2.4 : 1.9);
      final p = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - w) * len, c.dy + math.sin(a - w) * len)
        ..lineTo(c.dx + math.cos(a + w) * len, c.dy + math.sin(a + w) * len)
        ..close();
      canvas.drawPath(p, i.isEven ? long : short);
    }
  }

  void _well(Canvas canvas, Offset c, double r) {
    // dark well behind the bust
    canvas.drawCircle(c, r * 1.02,
        Paint()..shader = ui.Gradient.radial(c, r * 1.02, [const Color(0xCC05070C), const Color(0x0005070C)]));
    if (!ring) return;
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, r * 0.006)
      ..color = MagicColors.gold.withOpacity(0.55);
    canvas.drawCircle(c, r * 1.04, gold);
    canvas.drawCircle(c, r * 1.13, gold..color = MagicColors.gold.withOpacity(0.22));
  }

  void _runes(Canvas canvas, Offset c, double r, Color glow, double t) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * 0.04);
    final tick = Paint()
      ..strokeWidth = math.max(0.8, r * 0.005)
      ..color = MagicColors.gold.withOpacity(0.38);
    for (var i = 0; i < 72; i++) {
      final a = i * math.pi * 2 / 72;
      final long = i % 6 == 0;
      final r0 = r * 1.055, r1 = r * (long ? 1.115 : 1.08);
      canvas.drawLine(Offset(math.cos(a) * r0, math.sin(a) * r0), Offset(math.cos(a) * r1, math.sin(a) * r1), tick);
    }
    final dia = Paint()..color = MagicColors.goldLight.withOpacity(0.9);
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final p = Offset(math.cos(a), math.sin(a)) * r * 1.13;
      final k = r * 0.025;
      canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - k)
            ..lineTo(p.dx + k * 0.65, p.dy)
            ..lineTo(p.dx, p.dy + k)
            ..lineTo(p.dx - k * 0.65, p.dy)
            ..close(),
          dia);
    }
    canvas.restore();
    // counter-rotating arcane arcs
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.2, r * 0.012)
      ..color = glow.withOpacity(0.55);
    for (var i = 0; i < 3; i++) {
      final a0 = -t * 0.12 + i * math.pi * 2 / 3;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * 1.21), a0, 0.55, false, arc);
    }
  }

  @override
  bool shouldRepaint(covariant _SplashBack oldDelegate) =>
      oldDelegate.part != part ||
      oldDelegate.hero != hero ||
      oldDelegate.center != center ||
      oldDelegate.radius != radius ||
      oldDelegate.ring != ring;
}

class _SplashBust extends CustomPainter {
  final int hero;
  final Offset center;
  final double radius;
  final bool locked;
  _SplashBust(this.hero, this.center, this.radius, this.locked);

  static const _grey = ColorFilter.matrix([
    0.25, 0.55, 0.12, 0, -8, //
    0.25, 0.55, 0.12, 0, -8,
    0.25, 0.55, 0.12, 0, -4,
    0, 0, 0, 1, 0,
  ]);

  @override
  void paint(Canvas canvas, Size size) {
    final (c, r) = _geom(size, center, radius);
    final rect = Rect.fromCircle(center: c, radius: r);
    final layer = Paint();
    if (locked) layer.colorFilter = _grey;
    canvas.saveLayer(rect.inflate(2), layer);
    HeroArt.paintPortrait(canvas, rect, hero);
    // soft circular fade into the backdrop, stronger towards the bottom
    canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.radial(
              c, r, [Colors.white, Colors.white, Colors.white.withOpacity(0)], const [0, 0.7, 0.97]));
    canvas.drawRect(
        rect.inflate(2),
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
              Offset(0, c.dy + r * 0.3), Offset(0, c.dy + r), [Colors.white, Colors.white.withOpacity(0)]));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SplashBust oldDelegate) =>
      oldDelegate.hero != hero ||
      oldDelegate.locked != locked ||
      oldDelegate.center != center ||
      oldDelegate.radius != radius;
}

class _Embers extends CustomPainter {
  final ValueNotifier<double> time;
  final Color color;
  final Offset center;
  final double radius;
  _Embers(this.time, this.color, this.center, this.radius) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final (c, r) = _geom(size, center, radius);
    final p = Paint();
    for (var i = 0; i < 26; i++) {
      final seed = i * 7919 + 13;
      final x0 = c.dx + ((seed % 200) / 100 - 1) * r * 1.3;
      final speed = 0.06 + (seed % 7) * 0.012;
      final life = (t * speed + (seed % 100) / 100) % 1.0;
      final y = c.dy + r * 1.1 - life * r * 2.4;
      final x = x0 + math.sin(t * 0.8 + i) * r * 0.06;
      final a = math.sin(life * math.pi) * (0.35 + 0.35 * math.sin(t * 3 + i));
      p.color = (i % 3 == 0 ? MagicColors.goldLight : color).withOpacity(a.clamp(0.0, 1.0) * 0.8);
      canvas.drawCircle(Offset(x, y), (0.8 + (i % 3) * 0.55) * math.max(1, r / 160), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Embers oldDelegate) => oldDelegate.color != color;
}
