import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:game_core/data.dart';

import '../game/art/hero_art.dart';
import 'theme.dart';

/// Paints with a callback (icons, portraits).
class FnPainter extends CustomPainter {
  final void Function(Canvas, Rect) draw;
  final Listenable? repaintOn;
  FnPainter(this.draw, {this.repaintOn}) : super(repaint: repaintOn);

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(covariant FnPainter oldDelegate) => true;
}

/// Round hero portrait in a thin gold ring.
class HeroPortrait extends StatelessWidget {
  final int hero;
  final double size;
  final bool selected;
  const HeroPortrait({super.key, required this.hero, this.size = 48, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final h = Heroes.byIndex(hero);
    final glow = Color(h.glowColor);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(math.max(1.5, size * 0.035)),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(
          colors: selected
              ? const [
                  MagicColors.goldLight,
                  MagicColors.goldDark,
                  MagicColors.gold,
                  MagicColors.goldDark,
                  MagicColors.goldLight
                ]
              : const [Color(0xFF6E6656), Color(0xFF2C2A26), Color(0xFF5A5446), Color(0xFF2C2A26), Color(0xFF6E6656)],
        ),
        boxShadow: [
          const BoxShadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 2)),
          if (selected) BoxShadow(color: glow.withOpacity(0.45), blurRadius: size * 0.25),
        ],
      ),
      child: ClipOval(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(colors: [Color(h.secondaryColor), const Color(0xFF070A12)]),
          ),
          child: CustomPaint(painter: FnPainter((c, r) => HeroArt.paintPortrait(c, r.inflate(r.width * 0.04), hero))),
        ),
      ),
    );
  }
}

/// Big animated hero on an ornate rune pedestal.
class HeroShowcasePainter extends CustomPainter {
  final ValueNotifier<double> time;
  final int hero;
  final HeroVisual _v = HeroVisual();

  HeroShowcasePainter(this.time, this.hero) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final h = Heroes.byIndex(hero);
    final glow = Color(h.glowColor);
    final s = math.min(size.width / 260, size.height / 230);
    final c = Offset(size.width / 2, size.height * 0.40);
    canvas.clipRect(Offset.zero & size);

    // soft light behind the hero
    canvas.drawCircle(
        c - Offset(0, 30 * s),
        130 * s,
        Paint()
          ..shader = ui.Gradient.radial(c - Offset(0, 30 * s), 130 * s, [glow.withOpacity(0.22), glow.withOpacity(0)]));
    // pedestal (ellipse = seen from above with perspective squash)
    canvas.save();
    canvas.translate(c.dx, c.dy + 8 * s);
    canvas.scale(1, 0.5);
    canvas.drawCircle(Offset.zero, 96 * s,
        Paint()..shader = ui.Gradient.radial(Offset.zero, 96 * s, [glow.withOpacity(0.30), glow.withOpacity(0)]));
    canvas.drawCircle(
        Offset.zero,
        78 * s,
        Paint()
          ..shader = const RadialGradient(colors: [Color(0xFF1C2236), Color(0xFF0B0F1A)])
              .createShader(Rect.fromCircle(center: Offset.zero, radius: 78 * s)));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s
      ..color = MagicColors.gold.withOpacity(0.8);
    canvas.drawCircle(Offset.zero, 78 * s, ring);
    canvas.drawCircle(
        Offset.zero,
        64 * s,
        ring
          ..strokeWidth = 1 * s
          ..color = glow.withOpacity(0.5));
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8 + t * 0.25;
      final p = Offset(math.cos(a), math.sin(a)) * 71 * s;
      final path = Path()
        ..moveTo(p.dx, p.dy - 4 * s)
        ..lineTo(p.dx + 2.5 * s, p.dy)
        ..lineTo(p.dx, p.dy + 4 * s)
        ..lineTo(p.dx - 2.5 * s, p.dy)
        ..close();
      canvas.drawPath(
          path, Paint()..color = (i.isEven ? MagicColors.gold : glow).withOpacity(0.45 + 0.45 * math.sin(t * 2 + i)));
    }
    canvas.restore();

    // rising motes
    final mote = Paint();
    for (var i = 0; i < 22; i++) {
      final seed = i * 7919;
      final a = (seed % 360) * math.pi / 180;
      final rr = 25 + (seed % 50).toDouble();
      final life = ((t * 0.3 + (seed % 100) / 100) % 1.0);
      final p = c + Offset(math.cos(a) * rr * s, math.sin(a) * rr * 0.5 * s - life * 120 * s);
      mote.color = glow.withOpacity((1 - life) * 0.7);
      canvas.drawCircle(p, (1.2 + (i % 3) * 0.6) * s, mote);
    }

    // the hero: slow turntable, pausing to cast toward the viewer
    final cyc = t % 4.0;
    _v
      ..heroIndex = hero
      ..aim = math.pi / 2 + t * 0.55
      ..walkPhase = 0
      ..moveAmount = 0
      ..castTime = cyc
      ..castSlot = (t ~/ 4) % 4
      ..time = t
      ..ring = 0
      ..runes = h.passive.kind == PassiveKind.runes ? 3 : 0
      ..barrier = false
      ..charge = h.basic.chargeable ? (1 - cyc).clamp(0.0, 1.0) : 0;
    canvas.save();
    canvas.translate(c.dx, c.dy - 2 * s);
    canvas.scale(s * 1.55);
    HeroArt.paint(canvas, 0, 0, _v);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HeroShowcasePainter oldDelegate) => oldDelegate.hero != hero;
}

/// Night backdrop: navy depth, distant spires, mist and drifting motes.
class BackdropPainter extends CustomPainter {
  final ValueNotifier<double> time;
  final Color tint;
  final Alignment focus;
  BackdropPainter(this.time, this.tint, {this.focus = const Alignment(-0.1, -0.1)}) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    paintBackdropStatic(canvas, size, tint, focus);
    paintBackdropMotes(canvas, size, time.value, tint);
  }

  @override
  bool shouldRepaint(covariant BackdropPainter oldDelegate) => oldDelegate.tint != tint || oldDelegate.focus != focus;
}

/// Backdrop split into a static layer and an animated one (cheaper).
class MagicBackdrop extends StatelessWidget {
  final ValueNotifier<double> time;
  final Color tint;
  final Alignment focus;
  const MagicBackdrop({super.key, required this.time, required this.tint, this.focus = const Alignment(-0.1, -0.1)});

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(child: CustomPaint(painter: _StaticBackdrop(tint, focus))),
      RepaintBoundary(child: CustomPaint(painter: _MotesBackdrop(time, tint))),
    ]);
  }
}

class _StaticBackdrop extends CustomPainter {
  final Color tint;
  final Alignment focus;
  _StaticBackdrop(this.tint, this.focus);
  @override
  void paint(Canvas canvas, Size size) => paintBackdropStatic(canvas, size, tint, focus);
  @override
  bool shouldRepaint(covariant _StaticBackdrop oldDelegate) => oldDelegate.tint != tint || oldDelegate.focus != focus;
}

class _MotesBackdrop extends CustomPainter {
  final ValueNotifier<double> time;
  final Color tint;
  _MotesBackdrop(this.time, this.tint) : super(repaint: time);
  @override
  void paint(Canvas canvas, Size size) => paintBackdropMotes(canvas, size, time.value, tint);
  @override
  bool shouldRepaint(covariant _MotesBackdrop oldDelegate) => oldDelegate.tint != tint;
}

void paintBackdropStatic(Canvas canvas, Size size, Color tint, Alignment focus) {
  final r = Offset.zero & size;
  canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, const [
          Color(0xFF0C1326),
          Color(0xFF090E1C),
          Color(0xFF05070D),
        ], const [
          0,
          0.55,
          1
        ]));
  final f = focus.alongSize(size);
  final big = math.max(size.width, size.height);
  canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
            f, big * 0.55, [tint.withOpacity(0.16), tint.withOpacity(0.04), tint.withOpacity(0)], const [0, 0.5, 1]));
  canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset(size.width * 0.05, 0), big * 0.45,
            [MagicColors.violet.withOpacity(0.10), MagicColors.violet.withOpacity(0)]));
  canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset(size.width, size.height), big * 0.5,
            [MagicColors.teal.withOpacity(0.07), MagicColors.teal.withOpacity(0)]));

  // distant spires (two layers) with mist between
  final h = size.height;
  void spires(double base, double amp, int seed, Color color, double widthK) {
    final p = Path()..moveTo(0, h);
    var x = -20.0;
    var i = seed;
    p.lineTo(x, h - base);
    while (x < size.width + 40) {
      final w = (40 + (i * 53) % 70) * widthK;
      final tall = (i * 37) % 5 == 0;
      final top = h - base - amp * (0.3 + ((i * 29) % 10) / 14) - (tall ? amp * 1.1 : 0);
      p
        ..lineTo(x + w * 0.2, h - base - amp * 0.2)
        ..lineTo(x + w * 0.38, top + 10)
        ..lineTo(x + w * 0.5, top)
        ..lineTo(x + w * 0.62, top + 10)
        ..lineTo(x + w * 0.8, h - base - amp * 0.15);
      x += w;
      i++;
    }
    p
      ..lineTo(size.width + 40, h)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  spires(h * 0.16, h * 0.13, 3, const Color(0xFF0D152A), 1.4);
  canvas.drawRect(
      Rect.fromLTWH(0, h * 0.6, size.width, h * 0.4),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, h * 0.6), Offset(0, h),
            [const Color(0x00203048), const Color(0x26203048), const Color(0x00203048)], const [0, 0.6, 1]));
  spires(h * 0.05, h * 0.09, 11, const Color(0xFF070B16), 1.0);
  // vignette
  canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset(size.width / 2, size.height * 0.45), big * 0.72,
            [const Color(0x00000000), const Color(0x00000000), const Color(0xB3000000)], const [0, 0.55, 1]));
}

void paintBackdropMotes(Canvas canvas, Size size, double t, Color tint) {
  // drifting mist (gradient ovals, no blur)
  for (var k = 0; k < 2; k++) {
    final y = size.height * (0.55 + k * 0.2);
    final w = size.width * 0.9;
    final x = (t * (6 + k * 4) + k * 500) % (size.width + w) - w / 2;
    final rect = Rect.fromCenter(center: Offset(x, y), width: w, height: size.height * 0.28);
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.scale(1, rect.height / rect.width);
    canvas.drawCircle(
        Offset.zero,
        rect.width / 2,
        Paint()
          ..shader =
              ui.Gradient.radial(Offset.zero, rect.width / 2, [const Color(0x109AB0CC), const Color(0x009AB0CC)]));
    canvas.restore();
  }
  final p = Paint();
  for (var k = 0; k < 38; k++) {
    final seed = k * 9301 + 49297;
    final mx = (seed % 1000) / 1000 * size.width;
    final speed = 5 + (seed % 7) * 2.0;
    final my = size.height - ((t * speed + (seed % 977)) % (size.height + 40)) + 20;
    final tw = 0.35 + 0.35 * math.sin(t * 1.6 + k);
    p.color = (k % 3 == 0 ? tint : const Color(0xFFE6B866)).withOpacity(tw * 0.5);
    canvas.drawCircle(Offset(mx + math.sin(t * 0.5 + k) * 10, my), 0.7 + (k % 3) * 0.45, p);
  }
}

/// Small chamfered label.
class Tag extends StatelessWidget {
  final String text;
  final Color color;
  const Tag(this.text, {super.key, this.color = const Color(0xFFB24BFF)});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(
        gradient: LinearGradient(colors: [color.withOpacity(0.20), color.withOpacity(0.06)]),
        shape: BeveledRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: color.withOpacity(0.55)),
        ),
      ),
      child: Text(text, style: capsStyle(10, color: Color.lerp(color, Colors.white, 0.4)!, spacing: 1.6)),
    );
  }
}
