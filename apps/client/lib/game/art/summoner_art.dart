// Icons of the 5v5 summoner spells (Flash and the second spell), drawn in a
// 100x100 box: dark round backdrop, one bright glyph. Recorded once.
import 'dart:math' as math;
import 'dart:ui';

import 'package:game_core/game_core.dart';

class SummonerArt {
  static final Map<String, Picture> _pics = {};

  static bool has(int spell) => spell >= 0 && spell < Spells.all.length && _painters.containsKey(Spells.all[spell].id);

  static final Map<String, void Function(Canvas c)> _painters = {
    'flash': _flash,
    'ignite': _ignite,
    'heal': _heal,
    'barrier': _barrier,
    'exhaust': _exhaust,
    'ghost': _ghost,
    'smite': _smite,
  };

  /// Accent colour of [spell]'s icon (rings, tooltips).
  static Color accent(int spell) => Color(switch (spell >= 0 && spell < Spells.all.length ? Spells.all[spell].id : '') {
        'flash' => 0xFFFFE27A,
        'ignite' => 0xFFFF7A2A,
        'heal' => 0xFF7CFF9B,
        'barrier' => 0xFFFFD36A,
        'exhaust' => 0xFFB48CFF,
        'ghost' => 0xFF7FE8FF,
        'smite' => 0xFFFFD36A,
        _ => 0xFFFFFFFF,
      });

  static void paint(Canvas c, Rect r, int spell) {
    if (!has(spell)) return;
    final id = Spells.all[spell].id;
    final pic = _pics[id] ??= () {
      final pr = PictureRecorder();
      _painters[id]!(Canvas(pr));
      return pr.endRecording();
    }();
    c.save();
    c.translate(r.left, r.top);
    c.scale(r.width / 100, r.height / 100);
    c.drawPicture(pic);
    c.restore();
  }
}

final Paint _p = Paint()..isAntiAlias = true;

void _bg(Canvas c, int inner, int outer) {
  _p.shader = Gradient.radial(const Offset(46, 40), 58, [Color(inner), Color(outer)]);
  c.drawCircle(const Offset(50, 50), 50, _p);
  _p.shader = null;
}

void _fillPath(Canvas c, Path path, List<int> cols, Offset a, Offset b) {
  _p.shader = Gradient.linear(a, b, [for (final x in cols) Color(x)],
      cols.length > 2 ? [for (var i = 0; i < cols.length; i++) i / (cols.length - 1)] : null);
  c.drawPath(path, _p);
  _p.shader = null;
}

void _stroke(Canvas c, Path path, int col, double w) {
  c.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = w
        ..color = Color(col));
}

void _halo(Canvas c, double x, double y, double r, int col, double a) {
  _p.shader = Gradient.radial(Offset(x, y), r, [Color(col).withOpacity(a), Color(col).withOpacity(0)]);
  c.drawCircle(Offset(x, y), r, _p);
  _p.shader = null;
}

Path _star(double x, double y, double r, double inner, int n, double rot) {
  final p = Path();
  for (var i = 0; i < n * 2; i++) {
    final a = rot + i * math.pi / n;
    final d = i.isEven ? r : inner;
    final q = Offset(x + math.cos(a) * d, y + math.sin(a) * d);
    i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
  }
  return p..close();
}

/// Flash: a burst of light with speed streaks.
void _flash(Canvas c) {
  _bg(c, 0xFF4A3A10, 0xFF120E04);
  for (final s in const [
    [18.0, 62.0, 40.0, 54.0],
    [14.0, 48.0, 38.0, 46.0],
    [22.0, 34.0, 42.0, 40.0],
  ]) {
    _stroke(c, Path()..moveTo(s[0], s[1])..lineTo(s[2], s[3]), 0x99FFE27A, 3.2);
  }
  _halo(c, 60, 46, 34, 0xFFFFE27A, 0.7);
  _fillPath(c, _star(60, 46, 28, 6, 4, -math.pi / 2), const [0xFFFFFFFF, 0xFFFFE27A, 0xFFE0A020],
      const Offset(50, 20), const Offset(70, 74));
  _fillPath(c, _star(60, 46, 13, 4, 4, -math.pi / 4), const [0xFFFFFFFF, 0xFFFFF4C8], const Offset(50, 36),
      const Offset(70, 56));
}

/// Ignite: a twin-tongued flame.
void _ignite(Canvas c) {
  _bg(c, 0xFF4A1A08, 0xFF140604);
  _halo(c, 50, 58, 36, 0xFFFF6A1A, 0.55);
  Path flame(double s, double dx) => Path()
    ..moveTo(50 + dx, 84)
    ..cubicTo(50 + dx - 26 * s, 80, 50 + dx - 30 * s, 52, 50 + dx - 12 * s, 36)
    ..cubicTo(50 + dx - 10 * s, 48, 50 + dx - 4 * s, 50, 50 + dx, 54)
    ..cubicTo(50 + dx - 2 * s, 38, 50 + dx + 6 * s, 22, 50 + dx + 14 * s, 14)
    ..cubicTo(50 + dx + 12 * s, 30, 50 + dx + 30 * s, 46, 50 + dx + 26 * s, 66)
    ..cubicTo(50 + dx + 24 * s, 78, 50 + dx + 12 * s, 84, 50 + dx, 84)
    ..close();
  _fillPath(c, flame(1, 0), const [0xFFFFE08A, 0xFFFF7A2A, 0xFFB0200C], const Offset(50, 84), const Offset(50, 14));
  _fillPath(c, flame(0.5, 1).shift(const Offset(0, 0)), const [0xFFFFFFFF, 0xFFFFE08A],
      const Offset(50, 84), const Offset(50, 50));
}

/// Heal: a glowing green cross.
void _heal(Canvas c) {
  _bg(c, 0xFF12401E, 0xFF041008);
  _halo(c, 50, 50, 36, 0xFF7CFF9B, 0.5);
  final cross = Path()
    ..addRRect(RRect.fromLTRBR(40, 18, 60, 82, const Radius.circular(6)))
    ..addRRect(RRect.fromLTRBR(18, 40, 82, 60, const Radius.circular(6)));
  _fillPath(c, cross, const [0xFFEFFFF2, 0xFF7CFF9B, 0xFF2A9A48], const Offset(30, 18), const Offset(70, 82));
  _stroke(c, Path()..moveTo(44, 24)..lineTo(44, 40), 0x88FFFFFF, 2.4);
}

/// Barrier: a golden shield bubble.
void _barrier(Canvas c) {
  _bg(c, 0xFF3A3010, 0xFF100C04);
  _halo(c, 50, 50, 40, 0xFFFFD36A, 0.35);
  final shield = Path()
    ..moveTo(50, 14)
    ..lineTo(80, 26)
    ..cubicTo(80, 56, 68, 74, 50, 86)
    ..cubicTo(32, 74, 20, 56, 20, 26)
    ..close();
  _fillPath(c, shield, const [0xFFFFF4C8, 0xFFFFD36A, 0xFF9A6A18], const Offset(30, 14), const Offset(70, 86));
  final inner = Path()
    ..moveTo(50, 24)
    ..lineTo(71, 32)
    ..cubicTo(71, 54, 62, 67, 50, 76)
    ..cubicTo(38, 67, 29, 54, 29, 32)
    ..close();
  _fillPath(c, inner, const [0xFF6A4A10, 0xFF3A2808], const Offset(50, 24), const Offset(50, 76));
  _stroke(c, Path()..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: 40)), 0x66FFE9A8, 2);
}

/// Exhaust: a drooping, fading spiral.
void _exhaust(Canvas c) {
  _bg(c, 0xFF2E2240, 0xFF0A0610);
  _halo(c, 50, 46, 34, 0xFFB48CFF, 0.4);
  final sw = Path();
  for (var j = 0; j <= 60; j++) {
    final t = j / 60 * math.pi * 3.2;
    final r = 4 + t * 3.2;
    final q = Offset(50 + math.cos(t) * r, 44 + math.sin(t) * r * 0.8);
    j == 0 ? sw.moveTo(q.dx, q.dy) : sw.lineTo(q.dx, q.dy);
  }
  _stroke(c, sw, 0xFFD8C4FF, 4.2);
  // falling drops
  for (final x in const [32.0, 50.0, 68.0]) {
    _stroke(c, Path()..moveTo(x, 72)..lineTo(x, 84), 0x99B48CFF, 3.4);
  }
}

/// Ghost: a spectral wisp rushing forward.
void _ghost(Canvas c) {
  _bg(c, 0xFF10303A, 0xFF040C10);
  _halo(c, 56, 46, 34, 0xFF7FE8FF, 0.45);
  final body = Path()
    ..moveTo(70, 34)
    ..cubicTo(70, 20, 50, 16, 44, 30)
    ..cubicTo(38, 44, 30, 58, 14, 66)
    ..cubicTo(26, 70, 34, 66, 40, 62)
    ..cubicTo(36, 72, 28, 78, 22, 82)
    ..cubicTo(40, 82, 56, 72, 62, 60)
    ..cubicTo(68, 52, 70, 44, 70, 34)
    ..close();
  _fillPath(c, body, const [0xFFEFFFFF, 0xFF7FE8FF, 0x337FE8FF], const Offset(64, 22), const Offset(20, 80));
  final eye = Paint()..color = const Color(0xFF0A2A36);
  c.drawCircle(const Offset(56, 32), 3.4, eye);
  c.drawCircle(const Offset(65, 33), 3.0, eye);
  for (final s in const [
    [76.0, 50.0, 90.0, 48.0],
    [74.0, 60.0, 86.0, 60.0],
  ]) {
    _stroke(c, Path()..moveTo(s[0], s[1])..lineTo(s[2], s[3]), 0x887FE8FF, 2.6);
  }
}

/// Smite: three golden claw slashes.
void _smite(Canvas c) {
  _bg(c, 0xFF5A3A12, 0xFF1A0F06);
  _halo(c, 50, 50, 34, 0xFFFFD36A, 0.4);
  for (var i = -1; i <= 1; i++) {
    final dx = i * 15.0;
    final path = Path()
      ..moveTo(36 + dx, 24)
      ..quadraticBezierTo(56 + dx, 48, 58 + dx, 76);
    _stroke(c, path, 0xFFFFD36A, 7);
    _stroke(c, path, 0xFFFFF4C8, 2.2);
  }
}
