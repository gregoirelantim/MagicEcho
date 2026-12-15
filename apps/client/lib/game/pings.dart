import 'dart:ui';

/// Team ping kinds (PlayerInput.ping): 1 danger / retreat, 2 attack here,
/// 3 on my way, 4 enemy spotted.
abstract final class Pings {
  static const List<String> labels = ['', 'Danger, repli !', 'Attaque ici !', "J'arrive !", 'Ennemi repéré !'];
  static const List<String> short = ['', 'DANGER', 'ATTAQUE', "J'ARRIVE", 'ENNEMI'];
  static const List<Color> colors = [
    Color(0xFFFFFFFF),
    Color(0xFFFF5A5A),
    Color(0xFFFF9F43),
    Color(0xFF5AB4FF),
    Color(0xFFFFD45C),
  ];

  /// Seconds a ping stays on screen.
  static const double life = 3;

  static final Paint _f = Paint();
  static final Paint _s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  /// Round badge with the glyph of [kind] (r = badge radius).
  static void badge(Canvas c, Offset p, double r, int kind, {double alpha = 1}) {
    final col = colors[kind.clamp(0, 4)];
    _f.color = Color.fromRGBO(12, 10, 18, 0.9 * alpha);
    c.drawCircle(p, r, _f);
    _s
      ..strokeWidth = r * 0.14
      ..color = col.withOpacity(alpha);
    c.drawCircle(p, r, _s);
    glyph(c, p, r * 0.62, kind, col.withOpacity(alpha));
  }

  static void glyph(Canvas c, Offset p, double r, int kind, Color col) {
    _s
      ..strokeWidth = r * 0.26
      ..color = col;
    _f.color = col;
    switch (kind) {
      case 1: // "!"
        c.drawLine(p + Offset(0, -r * 0.8), p + Offset(0, r * 0.25), _s);
        c.drawCircle(p + Offset(0, r * 0.75), r * 0.16, _f);
      case 2: // crossed blades
        c.drawLine(p + Offset(-r * 0.75, -r * 0.75), p + Offset(r * 0.75, r * 0.75), _s);
        c.drawLine(p + Offset(r * 0.75, -r * 0.75), p + Offset(-r * 0.75, r * 0.75), _s);
      case 3: // arrow forward
        c.drawLine(p + Offset(-r * 0.8, 0), p + Offset(r * 0.7, 0), _s);
        c.drawLine(p + Offset(r * 0.15, -r * 0.6), p + Offset(r * 0.75, 0), _s);
        c.drawLine(p + Offset(r * 0.15, r * 0.6), p + Offset(r * 0.75, 0), _s);
      default: // eye
        final path = Path()
          ..moveTo(p.dx - r * 0.9, p.dy)
          ..quadraticBezierTo(p.dx, p.dy - r * 0.9, p.dx + r * 0.9, p.dy)
          ..quadraticBezierTo(p.dx, p.dy + r * 0.9, p.dx - r * 0.9, p.dy);
        _s.strokeWidth = r * 0.2;
        c.drawPath(path, _s);
        c.drawCircle(p, r * 0.3, _f);
    }
  }

  /// Expanding ground ring of a ping, [age] in seconds.
  static void ring(Canvas c, Offset p, double r, int kind, double age) {
    final col = colors[kind.clamp(0, 4)];
    final fade = (1 - age / life).clamp(0.0, 1.0);
    for (var k = 0; k < 2; k++) {
      final t = ((age * 1.4 + k * 0.5) % 1.0);
      _s
        ..strokeWidth = r * 0.08
        ..color = col.withOpacity(0.8 * (1 - t) * fade);
      c.drawCircle(p, r * (0.4 + t), _s);
    }
    _s
      ..strokeWidth = r * 0.06
      ..color = col.withOpacity(0.9 * fade);
    c.drawCircle(p, r * 0.35, _s);
  }
}
