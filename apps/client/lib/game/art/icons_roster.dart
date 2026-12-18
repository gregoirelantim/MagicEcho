// Spell icons of the 5v5 roster heroes: Dombart (bell bronze / verdigris),
// Zekka (mantis lime / bone), Lioba (fireflies / rose petals), Sumi (ink on
// paper / red seal).
part of 'icons.dart';

const int _bronze = 0xFFB0683A, _bone = 0xFFE8E6D2, _paper = 0xFFE9E3D3, _inkC = 0xFF121218;

Path _bellPath(double cx, double cy, double s) => Path()
  ..moveTo(cx - 25 * s, cy + 16 * s)
  ..quadraticBezierTo(cx - 14 * s, cy + 8 * s, cx - 14 * s, cy - 6 * s)
  ..cubicTo(cx - 14 * s, cy - 27 * s, cx + 14 * s, cy - 27 * s, cx + 14 * s, cy - 6 * s)
  ..quadraticBezierTo(cx + 14 * s, cy + 8 * s, cx + 25 * s, cy + 16 * s)
  ..close();

void _bell(Canvas c, double cx, double cy, double s, int rim, {bool clapper = true}) {
  if (clapper) _metal(c, Bk.circle(cx, cy + 21 * s, 4.6 * s), 0xFF6A4A30, shadow: false);
  _metal(c, _bellPath(cx, cy, s), _bronze, rim: rim);
  _metal(c, Bk.oval(cx, cy + 16 * s, 25 * s, 4.4 * s), 0xFF8A5230, shadow: false, occ: 0.2);
  _line(c, Path()..addArc(Rect.fromCircle(center: Offset(cx, cy - 4 * s), radius: 14 * s), 0.25, 2.64), 0x66201008, 1.2 * s);
  _line(c, Path()..addArc(Rect.fromCircle(center: Offset(cx, cy - 14 * s), radius: 13 * s), 0.5, 2.14), 0x55FFD8A0, 0.9 * s);
  _metal(c, Bk.circle(cx, cy - 25 * s, 3.6 * s), 0xFF8A5230, shadow: false, occ: 0.2);
}

Path _crescent(double cx, double cy, double r, double a, [double bite = 0.32]) {
  final p = Path.combine(
      PathOperation.difference, Bk.circle(0, 0, r), Bk.circle(r * bite, -r * 0.04, r * (1 - bite * 0.45)));
  final ca = math.cos(a), sa = math.sin(a);
  return p.transform(Float64List.fromList([ca, sa, 0, 0, -sa, ca, 0, 0, 0, 0, 1, 0, cx, cy, 0, 1]));
}

void _sickle(Canvas c, double hx, double hy, double a, double s, int rim) {
  // handle from (hx, hy) along angle a, blade curling at the tip
  final ca = math.cos(a), sa = math.sin(a);
  final tx = hx + ca * 34 * s, ty = hy + sa * 34 * s;
  final n = Offset(-sa, ca) * (2.4 * s);
  final handle = Bk.poly([hx + n.dx, hy + n.dy, hx - n.dx, hy - n.dy, tx - n.dx, ty - n.dy, tx + n.dx, ty + n.dy]);
  _form(c, handle, 0xFF7A6240, occ: 0.2);
  final bx = tx + ca * 6 * s - sa * 16 * s, by = ty + sa * 6 * s + ca * 16 * s;
  final blade = _crescent(bx, by, 21 * s, a + _pi * 0.5 + 0.35, 0.36);
  _blade(c, blade, rim);
}

void _blade(Canvas c, Path blade, int rim) {
  final b = blade.getBounds();
  _fill(c, blade.shift(const Offset(1.5, 2.5)), 0xAA000000, 2);
  _addFill(c, blade, withA(rim, 0.5), 3);
  _lin(c, blade, b.left, b.top, b.right, b.bottom, [0xFFFFFFF0, 0xFFE4E8C8, 0xFF9AA884]);
  _line(c, blade, 0xFF2A3420, 0.8);
}

void _fly(Canvas c, double x, double y, double r, int m, [double a = 0.6]) {
  _glow(c, x, y, r * 3.2, m, 0.55);
  _addFill(c, Bk.leaf(x, y, a - 2.2, r * 2.4, r * 1.1), 0x88FFFFFF, 0.6);
  _addFill(c, Bk.leaf(x, y, a + 2.2, r * 2.4, r * 1.1), 0x88FFFFFF, 0.6);
  _fill(c, Bk.oval(x - math.cos(a) * r * 0.9, y - math.sin(a) * r * 0.9, r * 0.8, r * 0.7), 0xFF3A2A1C);
  _addFill(c, Bk.circle(x, y, r), withA(m, 0.95), 0.8);
  _addFill(c, Bk.circle(x, y, r * 0.5), 0xFFFFFFFF);
}

void _paperPatch(Canvas c, ArtRng rng, double cx, double cy, double r) {
  final p = Bk.blob(cx, cy, r, rng);
  _fill(c, p.shift(const Offset(1.5, 2.5)), 0x99000000, 3);
  _rad(c, p, cx - r * 0.3, cy - r * 0.4, r * 1.6, [0xFFF6F1E4, _paper, 0xFFB9B09C], const [0, 0.5, 1]);
}

Path _inkStroke(double x1, double y1, double x2, double y2, double w, [double bow = 0.18]) {
  final dx = x2 - x1, dy = y2 - y1;
  final mx = (x1 + x2) / 2 - dy * bow, my = (y1 + y2) / 2 + dx * bow;
  final d = math.sqrt(dx * dx + dy * dy);
  final nx = -dy / d * w, ny = dx / d * w;
  return Path()
    ..moveTo(x1, y1)
    ..quadraticBezierTo(mx + nx, my + ny, x2, y2)
    ..quadraticBezierTo(mx - nx, my - ny, x1, y1)
    ..close();
}

void _inkDrop(Canvas c, double x, double y, double r, double a) {
  final p = Bk.leaf(x - math.cos(a) * r * 2.6, y - math.sin(a) * r * 2.6, a, r * 3.6, r * 1.7);
  _fill(c, p, _inkC);
  _fill(c, Bk.circle(x, y, r), _inkC);
  _addFill(c, Bk.oval(x - r * 0.3, y - r * 0.35, r * 0.34, r * 0.22), 0xAAFFFFFF, 0.4);
}

bool _rosterSubject(Canvas c, String id, _Pal pal, ArtRng rng) {
  final m = pal.magic, k = pal.core;
  switch (id) {
    // ---------------- Dombart
    case 'bell_strike':
      final arc = Path()..addArc(Rect.fromCircle(center: const Offset(40, 70), radius: 44), -1.9, 1.5);
      _glowLine(c, arc, m, 3, 0.55, k);
      c.save();
      c.translate(50, 52);
      c.rotate(0.7);
      _form(c, Bk.poly([-3, -6, 3, -6, 3, 44, -3, 44]), 0xFF4A3424, occ: 0.3);
      _bell(c, 0, -18, 1.05, m);
      c.restore();
      _sparks(c, rng, 8, 68, 30, 24, m, 4);
      _glow(c, 70, 34, 16, m, 0.4);
    case 'knell':
      for (var j = 3; j >= 1; j--) {
        _glowLine(c, Bk.circle(50, 52, 14.0 + j * 10), m, 2.4 - j * 0.4, 0.3 + (3 - j) * 0.22, k);
      }
      _glow(c, 50, 50, 26, m, 0.35);
      _bell(c, 50, 48, 0.82, m);
      _motes(c, rng, 8, 50, 52, 40, m);
    case 'bronze_stride':
      _smoke(c, rng, 7, 24, 78, 12, 0xFF3A2A20, 0.5);
      for (var j = 0; j < 4; j++) {
        final y = 30.0 + j * 11;
        _glowLine(c, Path()
          ..moveTo(6, y)
          ..lineTo(30 - j * 3, y), m, 1.1, 0.55);
      }
      // armoured greave striding right
      final leg = Bk.poly([40, 14, 60, 12, 64, 50, 86, 62, 88, 76, 40, 76, 36, 50]);
      _metal(c, leg, _bronze, rim: m);
      _metal(c, Bk.poly([38, 76, 90, 76, 90, 83, 38, 83]), 0xFF5A3A26, shadow: false);
      _metal(c, Bk.poly([37, 40, 63, 38, 64, 47, 36, 49]), 0xFF8A5230, shadow: false, occ: 0.2);
      _rivet(c, 44, 44, 1.8, 0xFFD9A070);
      _rivet(c, 56, 43, 1.8, 0xFFD9A070);
      _rune(c, 50, 26, 6, m, 1, 1);
      _glow(c, 50, 26, 12, m, 0.4);
    case 'bronze_mantle':
      _glow(c, 50, 52, 40, m, 0.3);
      _bell(c, 50, 50, 1.45, m, clapper: false);
      final ring = _sc(_bellPath(50, 50, 1.45), 50, 50, 1.14);
      _glowLine(c, ring, m, 1.8, 0.85, k);
      _rune(c, 50, 50, 9, m, 1, 2);
      _glow(c, 50, 50, 16, m, 0.5);
      _motes(c, rng, 6, 50, 50, 40, m);
    case 'tocsin':
      _fill(c, Bk.oval(50, 56, 40, 30), 0x99020406, 4);
      for (var j = 0; j < 9; j++) {
        final a = j / 9 * _pi * 2 + 0.3;
        final r0 = 20 + rng.next() * 4, r1 = 38 + rng.next() * 6;
        final p = Path()
          ..moveTo(50 + math.cos(a) * r0, 54 + math.sin(a) * r0 * 0.8)
          ..lineTo(50 + math.cos(a + 0.12) * (r0 + r1) / 2, 54 + math.sin(a + 0.12) * (r0 + r1) / 2 * 0.8)
          ..lineTo(50 + math.cos(a - 0.05) * r1, 54 + math.sin(a - 0.05) * r1 * 0.8);
        _line(c, p, 0xFF050607, 2.6);
        _glowLine(c, p, m, 1.0, 0.8, k);
      }
      _glowLine(c, Bk.oval(50, 54, 40, 32), m, 2.2, 0.8, k);
      // the great bell seen from above
      _metal(c, Bk.circle(50, 52, 21), 0xFF8A5230, rim: m);
      _metal(c, Bk.circle(50, 51, 15), _bronze, shadow: false);
      _metal(c, Bk.circle(50, 50, 7), 0xFFD08A50, shadow: false, occ: 0.2);
      _glow(c, 50, 50, 12, m, 0.7);
      Fx.flare(c, 50, 50, 16, k & 0xFFFFFF, 0.9);
    // ---------------- Zekka
    case 'sickles':
      _glow(c, 50, 46, 30, m, 0.25);
      _sickle(c, 24, 86, -0.95, 1.05, m);
      c.save();
      c.translate(100, 0);
      c.scale(-1, 1);
      _sickle(c, 24, 86, -0.95, 1.05, m);
      c.restore();
      Fx.flare(c, 50, 58, 10, k & 0xFFFFFF, 0.8);
    case 'mantis_leap':
      final hop = Path()
        ..moveTo(12, 82)
        ..quadraticBezierTo(34, 6, 78, 46);
      _glowLine(c, hop, m, 3.2, 0.7, k);
      _smoke(c, rng, 5, 14, 84, 9, 0xFF2A3A20, 0.5);
      for (var j = 0; j < 3; j++) {
        final t = 0.3 + j * 0.2;
        final x = (1 - t) * (1 - t) * 12 + 2 * (1 - t) * t * 34 + t * t * 78;
        final y = (1 - t) * (1 - t) * 82 + 2 * (1 - t) * t * 6 + t * t * 46;
        _addFill(c, Bk.leaf(x, y, 0.5 + j * 0.5, 13, 5), withA(m, 0.25 + j * 0.12), 1);
      }
      _sickle(c, 50, 30, 0.55, 0.95, m);
      Fx.flare(c, 80, 60, 12, k & 0xFFFFFF, 0.9);
    case 'crescent':
      _glow(c, 50, 60, 40, m, 0.3);
      _addFill(c, _crescent(50, 64, 42, _pi / 2, 0.5), withA(m, 0.4), 5);
      _blade(c, _crescent(50, 64, 38, _pi / 2, 0.5), m);
      _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(50, 64), radius: 38), _pi * 1.12, _pi * 0.76), k, 1.4, 0.9);
      _form(c, Bk.poly([44, 62, 50, 54, 56, 62, 50, 84]), 0xFF2A3A24, rim: m, occ: 0.2);
      _fill(c, Bk.poly([47, 62, 53, 62, 50, 70]), _bone);
      _sparks(c, rng, 9, 50, 34, 34, m, 5);
    case 'sidestep':
      for (var j = 0; j < 3; j++) {
        final x = 26.0 + j * 20;
        final body = Path()
          ..moveTo(x, 24)
          ..quadraticBezierTo(x + 14, 50, x, 80)
          ..quadraticBezierTo(x - 12, 50, x, 24)
          ..close();
        if (j < 2) {
          _addFill(c, body, withA(m, 0.14 + j * 0.14), 2 - j.toDouble());
          _glowLine(c, body, m, 0.9, 0.3 + j * 0.2);
        } else {
          _form(c, body, 0xFF2A3A24, rim: m);
          _fill(c, Bk.poly([x - 4, 40, x + 5, 42, x + 1, 54]), _bone);
          _glow(c, x, 44, 10, m, 0.5);
        }
      }
      for (var j = 0; j < 3; j++) {
        final y = 36.0 + j * 14;
        _glowLine(c, Path()
          ..moveTo(6, y)
          ..lineTo(20, y), m, 1.1, 0.6);
      }
      final ch = Path()
        ..moveTo(78, 38)
        ..lineTo(90, 52)
        ..lineTo(78, 66);
      _glowLine(c, ch, m, 2.4, 0.9, k);
    case 'quarry':
      _glow(c, 50, 50, 38, 0xFFE0303A, 0.28);
      _glowLine(c, Bk.circle(50, 50, 33), 0xFFE0303A, 1.6, 0.7);
      for (var j = 0; j < 4; j++) {
        final a = j * _pi / 2;
        _glowLine(c, Path()
          ..moveTo(50 + math.cos(a) * 27, 50 + math.sin(a) * 27)
          ..lineTo(50 + math.cos(a) * 39, 50 + math.sin(a) * 39), 0xFFE0303A, 2, 0.9);
      }
      // the mantis mask: a bone wedge with slit eyes
      final mask = Bk.poly([30, 30, 50, 24, 70, 30, 62, 58, 50, 80, 38, 58]);
      _form(c, mask, _bone, rim: m, occ: 0.35);
      _line(c, Path()
        ..moveTo(50, 26)
        ..lineTo(50, 78), 0x55201810, 1);
      _fill(c, Bk.poly([35, 40, 47, 45, 46, 49, 37, 46]), 0xFF101408);
      _fill(c, Bk.poly([65, 40, 53, 45, 54, 49, 63, 46]), 0xFF101408);
      _glow(c, 41, 45, 6, m, 0.9);
      _glow(c, 59, 45, 6, m, 0.9);
      _glowLine(c, Path()
        ..moveTo(18, 22)
        ..quadraticBezierTo(50, 44, 84, 80), m, 1.8, 0.75, k);
    // ---------------- Lioba
    case 'firefly':
      final tr = Path()
        ..moveTo(14, 84)
        ..quadraticBezierTo(30, 46, 62, 40);
      _glowLine(c, tr, m, 2.4, 0.6, k);
      _motes(c, rng, 8, 40, 60, 28, m);
      _fly(c, 64, 38, 8.5, m, -0.3);
      Fx.flare(c, 64, 38, 18, k & 0xFFFFFF, 0.9);
    case 'cocoon':
      _glow(c, 50, 52, 40, m, 0.35);
      final egg = Bk.oval(50, 52, 24, 32);
      _rad(c, egg, 44, 40, 40, [0xFFFFFFE8, withA(m, 0.75), withA(0xFFE88AA8, 0.45)], const [0, 0.55, 1]);
      for (var j = 0; j < 5; j++) {
        final y = 30.0 + j * 11;
        _glowLine(c, Path()
          ..moveTo(28, y + 4)
          ..quadraticBezierTo(50, y - 10 + j * 3, 72, y + 2), k, 1.0, 0.75);
      }
      _glowLine(c, egg, m, 2, 0.9, k);
      _fill(c, Bk.circle(50, 46, 6), 0x885A2A3A, 1);
      _fill(c, Bk.poly([42, 68, 45, 54, 55, 54, 58, 68]), 0x885A2A3A, 1);
      _fly(c, 22, 30, 3.4, m, 0.9);
      _fly(c, 80, 70, 3.4, m, 2.4);
    case 'flight':
      _glow(c, 50, 56, 36, m, 0.3);
      for (final s in const [-1.0, 1.0]) {
        for (var j = 0; j < 3; j++) {
          final a = -_pi / 2 + s * (0.55 + j * 0.42);
          final petal = Bk.leaf(50 + s * 4, 66, a, 44.0 - j * 7, 12.0 - j * 1.5);
          _form(c, petal, j == 0 ? 0xFFF2A8C0 : (j == 1 ? 0xFFE88AA8 : 0xFFC86A8E), rim: m, occ: 0.25);
        }
      }
      final up = Path()
        ..moveTo(40, 40)
        ..lineTo(50, 26)
        ..lineTo(60, 40);
      _glowLine(c, up, m, 2.6, 0.95, k);
      _glowLine(c, up.shift(const Offset(0, 14)), m, 2, 0.7, k);
      _motes(c, rng, 8, 50, 40, 34, m);
      _fly(c, 50, 74, 4.5, m, -_pi / 2);
    case 'light_breath':
      final cone = Bk.poly([16, 86, 92, 36, 62, 8]);
      _addFill(c, cone, withA(m, 0.22), 5);
      _addFill(c, Bk.poly([16, 86, 84, 34, 66, 16]), withA(k, 0.22), 3);
      for (var j = 1; j <= 3; j++) {
        _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(16, 86), radius: 24.0 * j + 6), -1.02, 0.56), m,
            2.6 - j * 0.4, 0.9 - j * 0.15, k);
      }
      for (var j = 0; j < 6; j++) {
        final u = 0.3 + rng.next() * 0.65, a = -1.0 + rng.next() * 0.5;
        _fly(c, 16 + math.cos(a) * 78 * u, 86 + math.sin(a) * 78 * u, 2.4 + rng.next() * 1.6, m, a);
      }
      _glow(c, 18, 84, 14, k, 0.8);
    case 'swarm':
      _glow(c, 50, 52, 42, m, 0.3);
      final dome = Path()..addArc(Rect.fromCircle(center: const Offset(50, 62), radius: 34), _pi, _pi);
      _addFill(c, Path()
        ..addArc(Rect.fromCircle(center: const Offset(50, 62), radius: 34), _pi, _pi)
        ..close(), withA(m, 0.18), 2);
      _glowLine(c, dome, m, 2.4, 0.9, k);
      _glowLine(c, Bk.oval(50, 62, 34, 9), m, 1.6, 0.8, k);
      for (var j = 0; j < 9; j++) {
        final a = j / 9 * _pi * 2 + 0.2;
        _fly(c, 50 + math.cos(a) * 36, 44 + math.sin(a) * 28, j.isEven ? 4.2 : 3, m, a + _pi / 2);
      }
      _form(c, Bk.star(50, 54, 10, 4.5, -_pi / 2, 4), 0xFFFFF3D6, rim: m, occ: 0.1, shadow: false);
      Fx.flare(c, 50, 54, 16, k & 0xFFFFFF, 0.9);
    // ---------------- Sumi
    case 'ink_dart':
      _paperPatch(c, rng, 50, 50, 34);
      _fill(c, _inkStroke(18, 80, 60, 42, 3.2, 0.1), withA(_inkC, 0.75));
      for (var j = 0; j < 5; j++) {
        _fill(c, Bk.circle(24 + rng.next() * 30, 50 + rng.next() * 30, 1 + rng.next() * 1.6), _inkC);
      }
      _inkDrop(c, 66, 36, 9.5, -0.74);
      _glow(c, 66, 36, 16, m, 0.25);
    case 'quill':
      _paperPatch(c, rng, 50, 52, 36);
      _fill(c, _inkStroke(12, 78, 70, 30, 5.5, 0.12), _inkC);
      _fill(c, _inkStroke(20, 86, 54, 60, 2, 0.1), withA(_inkC, 0.7));
      // the brush: bamboo shaft, ferrule, wet tip
      _form(c, Bk.poly([66, 30, 70, 34, 92, 12, 88, 8]), 0xFFB89A5A, occ: 0.3);
      _metal(c, Bk.poly([63, 33, 67, 37, 72, 32, 68, 28]), 0xFFE0303A, shadow: false);
      _fill(c, Bk.leaf(67, 33, 2.36, 16, 7), _inkC);
      _glowLine(c, Path()
        ..moveTo(14, 74)
        ..quadraticBezierTo(40, 44, 68, 28), m, 1.0, 0.7);
    case 'seal':
      _paperPatch(c, rng, 50, 50, 38);
      _line(c, Bk.circle(50, 50, 31), withA(_inkC, 0.85), 2.4);
      _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(50, 50), radius: 26), 0.4, 4.6), withA(_inkC, 0.5), 1);
      final st = _rr(33, 33, 67, 67, 4);
      _form(c, st, 0xFFD0242E, occ: 0.25);
      _line(c, _rr(37, 37, 63, 63, 2), 0xFFF6E6DC, 1.4);
      _line(c, Path()
        ..moveTo(42, 44)
        ..quadraticBezierTo(52, 40, 58, 46)
        ..quadraticBezierTo(50, 50, 43, 57)
        ..quadraticBezierTo(52, 60, 58, 55), 0xFFF6E6DC, 2);
      _fill(c, Bk.circle(51, 50.5, 1.6), 0xFFF6E6DC);
      _glow(c, 50, 50, 26, m, 0.3);
    case 'ink_step':
      _paperPatch(c, rng, 50, 52, 37);
      // the blot she leaves, the dashed way back, and where she lands
      final blot = Bk.blob(30, 68, 13, rng);
      _fill(c, blot, _inkC);
      for (var j = 0; j < 5; j++) {
        final a = rng.next() * _pi * 2;
        _fill(c, Bk.circle(30 + math.cos(a) * 17, 68 + math.sin(a) * 15, 1.2 + rng.next() * 1.4), _inkC);
      }
      for (var j = 0; j < 5; j++) {
        final t = 0.16 + j * 0.17;
        final x = (1 - t) * (1 - t) * 30 + 2 * (1 - t) * t * 36 + t * t * 70;
        final y = (1 - t) * (1 - t) * 68 + 2 * (1 - t) * t * 20 + t * t * 34;
        _fill(c, Bk.circle(x, y, 1.8), withA(_inkC, 0.8));
      }
      final fig = Path()
        ..moveTo(70, 18)
        ..quadraticBezierTo(82, 36, 76, 54)
        ..lineTo(64, 54)
        ..quadraticBezierTo(58, 36, 70, 18)
        ..close();
      _form(c, fig, 0xFF1C1C24, rim: m, occ: 0.2);
      _form(c, Bk.poly([58, 28, 70, 16, 82, 28]), 0xFFF2EEE6, occ: 0.2, shadow: false);
      _gem(c, 30, 68, 3.2, m, 0.8);
    case 'black_tide':
      _paperPatch(c, rng, 50, 50, 38);
      for (var j = 0; j < 3; j++) {
        final y = 76.0 - j * 20, w = 70.0 - j * 10, x0 = 50 - w / 2;
        final wave = Path()
          ..moveTo(x0, y)
          ..quadraticBezierTo(x0 + w * 0.2, y - 26, x0 + w * 0.62, y - 22)
          ..quadraticBezierTo(x0 + w * 0.92, y - 20, x0 + w * 0.86, y - 8)
          ..quadraticBezierTo(x0 + w * 0.74, y - 15, x0 + w * 0.6, y - 9)
          ..quadraticBezierTo(x0 + w * 0.8, y - 2, x0 + w, y)
          ..close();
        _fill(c, wave.shift(const Offset(1, 2)), 0x66000000, 2);
        _fill(c, wave, j == 2 ? 0xFF2A2A34 : _inkC);
        _line(c, Path()
          ..moveTo(x0 + w * 0.14, y - 12)
          ..quadraticBezierTo(x0 + w * 0.3, y - 22, x0 + w * 0.6, y - 19), 0x66FFFFFF, 0.9);
      }
      for (var j = 0; j < 7; j++) {
        _fill(c, Bk.circle(20 + rng.next() * 60, 16 + rng.next() * 26, 1 + rng.next() * 1.8), _inkC);
      }
      _gem(c, 74, 22, 3.6, m, 0.9);
    default:
      return false;
  }
  return true;
}
