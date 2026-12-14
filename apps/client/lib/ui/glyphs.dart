import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Hand-drawn line icons (24-unit grid) in the game's engraved style.
enum Glyph {
  home,
  heroes,
  guide,
  profile,
  settings,
  play,
  back,
  chevronLeft,
  chevronRight,
  close,
  plus,
  check,
  lock,
  crown,
  user,
  users2,
  users5,
  userPlus,
  bolt,
  trophy,
  skull,
  target,
  flame,
  swords,
  shield,
  hourglass,
  logout,
  login,
  server,
  volume,
  music,
  sparkle,
  mail,
  key,
  info,
  star,
  dummy,
  eye,
  warning,
  percent,
  edit,
  gem,
  scroll,
  hand,
}

class GlyphIcon extends StatelessWidget {
  final Glyph glyph;
  final double size;
  final Color color;
  final double stroke;
  const GlyphIcon(this.glyph, {super.key, this.size = 20, this.color = const Color(0xFFECE6D6), this.stroke = 1.7});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: GlyphPainter(glyph, color, stroke: stroke)),
    );
  }
}

class GlyphPainter extends CustomPainter {
  final Glyph glyph;
  final Color color;
  final double stroke;
  GlyphPainter(this.glyph, this.color, {this.stroke = 1.7});

  @override
  void paint(Canvas canvas, Size size) => paintGlyph(canvas, Offset.zero & size, glyph, color, stroke: stroke);

  @override
  bool shouldRepaint(covariant GlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color || oldDelegate.stroke != stroke;
}

Path _arc(double cx, double cy, double r, double a0, double sweep) =>
    Path()..addArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), a0, sweep);

Path _circle(double cx, double cy, double r) => Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));

Path _poly(List<double> xy, {bool close = true}) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  if (close) p.close();
  return p;
}

Path _figure(double cx, double headY, double headR, double bodyW, double bottom) {
  final p = _circle(cx, headY, headR);
  final top = headY + headR + 1.6;
  p
    ..moveTo(cx - bodyW, bottom)
    ..cubicTo(cx - bodyW, top + 1.5, cx - bodyW * 0.55, top, cx, top)
    ..cubicTo(cx + bodyW * 0.55, top, cx + bodyW, top + 1.5, cx + bodyW, bottom);
  return p;
}

/// Paints [g] into [r] (square). Strokes are in 24-unit space.
void paintGlyph(Canvas c, Rect r, Glyph g, Color color, {double stroke = 1.7}) {
  final s = r.shortestSide / 24;
  c.save();
  c.translate(r.center.dx - 12 * s, r.center.dy - 12 * s);
  c.scale(s);
  final st = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color
    ..isAntiAlias = true;
  final fill = Paint()
    ..color = color
    ..isAntiAlias = true;
  final soft = Paint()..color = color.withOpacity(color.opacity * 0.22);

  switch (g) {
    case Glyph.home:
      final keep = _poly(
          [5, 21, 5, 7.5, 8, 7.5, 8, 10, 10.5, 10, 10.5, 7.5, 13.5, 7.5, 13.5, 10, 16, 10, 16, 7.5, 19, 7.5, 19, 21]);
      c.drawPath(keep, soft);
      c.drawPath(keep, st);
      c.drawPath(
          Path()
            ..moveTo(10, 21)
            ..lineTo(10, 16.5)
            ..arcToPoint(const Offset(14, 16.5), radius: const Radius.circular(2))
            ..lineTo(14, 21),
          st);
      c.drawLine(const Offset(3.5, 21), const Offset(20.5, 21), st);
    case Glyph.heroes:
      final helm = Path()
        ..moveTo(6.5, 20)
        ..cubicTo(6, 13, 7, 8.5, 12, 3.8)
        ..cubicTo(17, 8.5, 18, 13, 17.5, 20)
        ..close();
      c.drawPath(helm, soft);
      c.drawPath(helm, st);
      c.drawLine(const Offset(8.4, 12.5), const Offset(15.6, 12.5), st);
      c.drawLine(const Offset(12, 12.5), const Offset(12, 17.5), st);
    case Glyph.guide:
    case Glyph.scroll:
      final book = Path()
        ..moveTo(12, 6.5)
        ..cubicTo(9.5, 5, 6.5, 4.8, 3.5, 5.5)
        ..lineTo(3.5, 18.5)
        ..cubicTo(6.5, 17.8, 9.5, 18, 12, 19.5)
        ..cubicTo(14.5, 18, 17.5, 17.8, 20.5, 18.5)
        ..lineTo(20.5, 5.5)
        ..cubicTo(17.5, 4.8, 14.5, 5, 12, 6.5)
        ..close();
      c.drawPath(book, soft);
      c.drawPath(book, st);
      c.drawLine(const Offset(12, 6.5), const Offset(12, 19.5), st);
      if (g == Glyph.guide) {
        c.drawLine(const Offset(6, 9), const Offset(9.5, 9.8), st..strokeWidth = stroke * 0.7);
        c.drawLine(const Offset(6, 12), const Offset(9.5, 12.8), st);
        c.drawLine(const Offset(14.5, 9.8), const Offset(18, 9), st);
      }
    case Glyph.profile:
    case Glyph.user:
      final f = _figure(12, 8, 3.6, 6.5, 20.5);
      c.drawPath(f, st);
    case Glyph.users2:
      c.drawPath(_figure(9, 8.5, 3, 5.5, 19.5), st);
      c.drawPath(
          _circle(16, 7.5, 2.5)
            ..moveTo(16.5, 12.6)
            ..cubicTo(19, 12.8, 20.8, 14.5, 20.8, 18),
          st);
    case Glyph.users5:
      c.drawPath(_figure(12, 8, 2.8, 4.8, 20), st);
      c.drawPath(
          _circle(5.5, 9.5, 2.1)
            ..moveTo(2.2, 18)
            ..cubicTo(2.2, 15.4, 3.4, 13.6, 6.2, 13.6),
          st);
      c.drawPath(
          _circle(18.5, 9.5, 2.1)
            ..moveTo(21.8, 18)
            ..cubicTo(21.8, 15.4, 20.6, 13.6, 17.8, 13.6),
          st);
    case Glyph.userPlus:
      c.drawPath(_figure(9.5, 8, 3.3, 5.8, 20), st);
      c.drawLine(const Offset(18.5, 8), const Offset(18.5, 14), st);
      c.drawLine(const Offset(15.5, 11), const Offset(21.5, 11), st);
    case Glyph.settings:
      c.drawCircle(const Offset(12, 12), 6.2, st);
      c.drawCircle(const Offset(12, 12), 2.4, st);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        c.drawLine(Offset(12 + math.cos(a) * 6.4, 12 + math.sin(a) * 6.4),
            Offset(12 + math.cos(a) * 9, 12 + math.sin(a) * 9), st..strokeWidth = stroke * 1.35);
      }
    case Glyph.play:
      c.drawPath(_poly([8, 5, 19.5, 12, 8, 19]), fill);
    case Glyph.back:
      c.drawPath(_poly([14.5, 5.5, 8, 12, 14.5, 18.5], close: false), st);
      c.drawLine(const Offset(8.5, 12), const Offset(19.5, 12), st);
    case Glyph.chevronLeft:
      c.drawPath(_poly([14.5, 5.5, 8, 12, 14.5, 18.5], close: false), st);
    case Glyph.chevronRight:
      c.drawPath(_poly([9.5, 5.5, 16, 12, 9.5, 18.5], close: false), st);
    case Glyph.close:
      c.drawLine(const Offset(6.5, 6.5), const Offset(17.5, 17.5), st);
      c.drawLine(const Offset(17.5, 6.5), const Offset(6.5, 17.5), st);
    case Glyph.plus:
      c.drawLine(const Offset(12, 5), const Offset(12, 19), st);
      c.drawLine(const Offset(5, 12), const Offset(19, 12), st);
    case Glyph.check:
      c.drawPath(_poly([5.5, 12.5, 10, 17, 18.5, 7.5], close: false), st);
    case Glyph.lock:
      final body = RRect.fromLTRBR(5.5, 10.5, 18.5, 20.5, const Radius.circular(1.8));
      c.drawRRect(body, soft);
      c.drawRRect(body, st);
      c.drawPath(
          Path()
            ..moveTo(8.3, 10.5)
            ..lineTo(8.3, 8)
            ..arcToPoint(const Offset(15.7, 8), radius: const Radius.circular(3.7))
            ..lineTo(15.7, 10.5),
          st);
      c.drawCircle(const Offset(12, 14.6), 1.3, fill);
      c.drawLine(const Offset(12, 15), const Offset(12, 17.4), st);
    case Glyph.crown:
      final crown = _poly([4, 17.5, 4.8, 8, 9, 12, 12, 5.5, 15, 12, 19.2, 8, 20, 17.5]);
      c.drawPath(crown, fill);
      c.drawLine(const Offset(4.5, 20), const Offset(19.5, 20), st);
    case Glyph.bolt:
      c.drawPath(_poly([13.5, 2.5, 5.5, 13.5, 11.2, 13.5, 10.2, 21.5, 18.5, 10.2, 12.6, 10.2]), fill);
    case Glyph.trophy:
      final cup = Path()
        ..moveTo(7.5, 4.5)
        ..lineTo(16.5, 4.5)
        ..lineTo(16.5, 9.5)
        ..arcToPoint(const Offset(7.5, 9.5), radius: const Radius.circular(4.5))
        ..close();
      c.drawPath(cup, soft);
      c.drawPath(cup, st);
      c.drawPath(
          Path()
            ..moveTo(7.5, 6.5)
            ..lineTo(4.8, 6.5)
            ..cubicTo(4.5, 9.5, 5.8, 11, 8, 11.3),
          st);
      c.drawPath(
          Path()
            ..moveTo(16.5, 6.5)
            ..lineTo(19.2, 6.5)
            ..cubicTo(19.5, 9.5, 18.2, 11, 16, 11.3),
          st);
      c.drawLine(const Offset(12, 14), const Offset(12, 17.5), st);
      c.drawLine(const Offset(8.5, 20), const Offset(15.5, 20), st);
      c.drawLine(const Offset(9.5, 17.5), const Offset(14.5, 17.5), st);
    case Glyph.skull:
      final head = Path()
        ..moveTo(6.5, 14.5)
        ..arcToPoint(const Offset(17.5, 14.5), radius: const Radius.circular(5.6), largeArc: true)
        ..lineTo(17.5, 16.5)
        ..lineTo(15, 16.5)
        ..lineTo(15, 19.5)
        ..lineTo(9, 19.5)
        ..lineTo(9, 16.5)
        ..lineTo(6.5, 16.5)
        ..close();
      c.drawPath(head, st);
      c.drawCircle(const Offset(9.7, 12.2), 1.6, fill);
      c.drawCircle(const Offset(14.3, 12.2), 1.6, fill);
    case Glyph.target:
      c.drawCircle(const Offset(12, 12), 7.5, st);
      c.drawCircle(const Offset(12, 12), 2.6, st);
      c.drawLine(const Offset(12, 2), const Offset(12, 6.5), st);
      c.drawLine(const Offset(12, 17.5), const Offset(12, 22), st);
      c.drawLine(const Offset(2, 12), const Offset(6.5, 12), st);
      c.drawLine(const Offset(17.5, 12), const Offset(22, 12), st);
    case Glyph.flame:
      final f = Path()
        ..moveTo(12, 2.8)
        ..cubicTo(13.3, 7, 18, 9.2, 18, 14.3)
        ..cubicTo(18, 18, 15.3, 20.8, 12, 20.8)
        ..cubicTo(8.7, 20.8, 6, 18, 6, 14.3)
        ..cubicTo(6, 11.2, 8, 9.6, 9.2, 8)
        ..cubicTo(9.6, 10, 10.6, 11.2, 11.8, 11.5)
        ..cubicTo(11.2, 8.5, 11, 5.6, 12, 2.8)
        ..close();
      c.drawPath(f, soft);
      c.drawPath(f, st);
    case Glyph.swords:
      c.drawLine(const Offset(4.5, 4.5), const Offset(16, 16), st);
      c.drawLine(const Offset(19.5, 4.5), const Offset(8, 16), st);
      c.drawLine(const Offset(13.5, 18.5), const Offset(18.5, 13.5), st);
      c.drawLine(const Offset(5.5, 13.5), const Offset(10.5, 18.5), st);
      c.drawLine(const Offset(17, 17), const Offset(20, 20), st);
      c.drawLine(const Offset(7, 17), const Offset(4, 20), st);
    case Glyph.shield:
      final sh = Path()
        ..moveTo(12, 3.2)
        ..lineTo(19, 6)
        ..lineTo(19, 11.5)
        ..cubicTo(19, 16, 15.6, 19.2, 12, 20.8)
        ..cubicTo(8.4, 19.2, 5, 16, 5, 11.5)
        ..lineTo(5, 6)
        ..close();
      c.drawPath(sh, soft);
      c.drawPath(sh, st);
    case Glyph.hourglass:
      c.drawLine(const Offset(6.5, 3.5), const Offset(17.5, 3.5), st);
      c.drawLine(const Offset(6.5, 20.5), const Offset(17.5, 20.5), st);
      c.drawPath(
          Path()
            ..moveTo(8, 3.5)
            ..cubicTo(8, 9, 12, 10, 12, 12)
            ..cubicTo(12, 14, 8, 15, 8, 20.5)
            ..moveTo(16, 3.5)
            ..cubicTo(16, 9, 12, 10, 12, 12)
            ..cubicTo(12, 14, 16, 15, 16, 20.5),
          st);
      c.drawPath(_poly([9.5, 20, 12, 16.5, 14.5, 20]), fill);
    case Glyph.logout:
      c.drawPath(_poly([12.5, 4.5, 5.5, 4.5, 5.5, 19.5, 12.5, 19.5], close: false), st);
      c.drawLine(const Offset(10, 12), const Offset(20, 12), st);
      c.drawPath(_poly([16.5, 8.5, 20, 12, 16.5, 15.5], close: false), st);
    case Glyph.login:
      c.drawPath(_poly([11.5, 4.5, 18.5, 4.5, 18.5, 19.5, 11.5, 19.5], close: false), st);
      c.drawLine(const Offset(4, 12), const Offset(14, 12), st);
      c.drawPath(_poly([10.5, 8.5, 14, 12, 10.5, 15.5], close: false), st);
    case Glyph.server:
      c.drawPath(_poly([12, 2.8, 14.6, 6.6, 12, 10.4, 9.4, 6.6]), fill);
      c.drawLine(const Offset(12, 10.5), const Offset(12, 20.5), st);
      c.drawLine(const Offset(8, 20.5), const Offset(16, 20.5), st);
      c.drawPath(_arc(12, 6.6, 6, -0.75, 1.5), st);
      c.drawPath(_arc(12, 6.6, 6, math.pi - 0.75, 1.5), st);
    case Glyph.volume:
      final spk = _poly([4, 9.5, 7.8, 9.5, 12.5, 5.5, 12.5, 18.5, 7.8, 14.5, 4, 14.5]);
      c.drawPath(spk, soft);
      c.drawPath(spk, st);
      c.drawPath(_arc(13, 12, 3.6, -0.9, 1.8), st);
      c.drawPath(_arc(13, 12, 7, -0.9, 1.8), st);
    case Glyph.music:
      c.drawPath(_poly([9.5, 17.5, 9.5, 5.5, 18.5, 3.8, 18.5, 15.5], close: false), st);
      c.drawCircle(const Offset(7.3, 17.6), 2.3, fill);
      c.drawCircle(const Offset(16.3, 15.6), 2.3, fill);
    case Glyph.sparkle:
      final sp = Path()
        ..moveTo(12, 2.5)
        ..cubicTo(12.8, 8.4, 15.6, 11.2, 21.5, 12)
        ..cubicTo(15.6, 12.8, 12.8, 15.6, 12, 21.5)
        ..cubicTo(11.2, 15.6, 8.4, 12.8, 2.5, 12)
        ..cubicTo(8.4, 11.2, 11.2, 8.4, 12, 2.5)
        ..close();
      c.drawPath(sp, fill);
    case Glyph.mail:
      c.drawRRect(RRect.fromLTRBR(3.5, 6, 20.5, 18, const Radius.circular(1.5)), st);
      c.drawPath(_poly([4, 6.8, 12, 12.8, 20, 6.8], close: false), st);
    case Glyph.key:
      c.drawCircle(const Offset(7.5, 12), 3.6, st);
      c.drawLine(const Offset(11.1, 12), const Offset(20.5, 12), st);
      c.drawLine(const Offset(17, 12), const Offset(17, 15.2), st);
      c.drawLine(const Offset(20, 12), const Offset(20, 14.5), st);
    case Glyph.info:
      c.drawCircle(const Offset(12, 12), 8.6, st);
      c.drawLine(const Offset(12, 11), const Offset(12, 16.6), st);
      c.drawCircle(const Offset(12, 7.9), 1.1, fill);
    case Glyph.star:
      final pts = <double>[];
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        final rr = i.isEven ? 9.0 : 3.9;
        pts
          ..add(12 + math.cos(a) * rr)
          ..add(12.6 + math.sin(a) * rr);
      }
      c.drawPath(_poly(pts), fill);
    case Glyph.dummy:
      c.drawCircle(const Offset(12, 6), 2.6, st);
      c.drawLine(const Offset(12, 8.6), const Offset(12, 20.5), st);
      c.drawLine(const Offset(5.5, 11.5), const Offset(18.5, 11.5), st);
      c.drawLine(const Offset(8.5, 20.5), const Offset(15.5, 20.5), st);
      c.drawLine(const Offset(9, 15), const Offset(15, 15), st);
    case Glyph.eye:
      c.drawPath(
          Path()
            ..moveTo(2.5, 12)
            ..cubicTo(5.5, 7, 9, 5.5, 12, 5.5)
            ..cubicTo(15, 5.5, 18.5, 7, 21.5, 12)
            ..cubicTo(18.5, 17, 15, 18.5, 12, 18.5)
            ..cubicTo(9, 18.5, 5.5, 17, 2.5, 12)
            ..close(),
          st);
      c.drawCircle(const Offset(12, 12), 3, fill);
    case Glyph.warning:
      c.drawPath(_poly([12, 3.8, 21, 19.5, 3, 19.5]), st);
      c.drawLine(const Offset(12, 9.8), const Offset(12, 14), st);
      c.drawCircle(const Offset(12, 16.8), 1.1, fill);
    case Glyph.percent:
      c.drawLine(const Offset(6, 18), const Offset(18, 6), st);
      c.drawCircle(const Offset(7.5, 7.5), 2.2, st);
      c.drawCircle(const Offset(16.5, 16.5), 2.2, st);
    case Glyph.edit:
      c.drawPath(_poly([15.5, 4.5, 19.5, 8.5, 9, 19, 4.5, 19.5, 5, 15]), st);
      c.drawLine(const Offset(13.2, 6.8), const Offset(17.2, 10.8), st);
    case Glyph.gem:
      final gem = _poly([7, 5, 17, 5, 20.5, 9.5, 12, 20, 3.5, 9.5]);
      c.drawPath(gem, soft);
      c.drawPath(gem, st);
      c.drawLine(const Offset(3.8, 9.5), const Offset(20.2, 9.5), st..strokeWidth = stroke * 0.75);
      c.drawPath(_poly([9, 9.5, 12, 19.5, 15, 9.5], close: false), st);
    case Glyph.hand:
      c.drawPath(
          Path()
            ..moveTo(7, 13)
            ..lineTo(7, 7)
            ..moveTo(10, 12)
            ..lineTo(10, 5)
            ..moveTo(13, 12)
            ..lineTo(13, 5.5)
            ..moveTo(16, 12.5)
            ..lineTo(16, 7.5)
            ..moveTo(7, 12)
            ..cubicTo(5, 11, 4, 12.5, 5.2, 14.2)
            ..lineTo(8.5, 19)
            ..cubicTo(9.6, 20.4, 11, 21, 12.8, 21)
            ..cubicTo(15.6, 21, 16.8, 19, 16.8, 16.5)
            ..lineTo(16.8, 12),
          st);
  }
  c.restore();
}
