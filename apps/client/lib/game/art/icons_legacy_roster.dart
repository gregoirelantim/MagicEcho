// Spell icons of Hakon (amber / leather / bone traps), Morga (forge iron,
// chains and ember), Rikko (brass and cyan spark), Vhar (blood and ash axes)
// and Nyx (void blue / gold).
part of 'icons.dart';

const int _ironC = 0xFF6E6A72, _steelC = 0xFFB4B8C0, _woodC = 0xFF64422A, _brassC = 0xFFC2923A;

/// Ribbon of varying width along a spine (w0 at its start, w1 at its end).
Path _taper(Path spine, double w0, double w1, [int n = 22]) {
  final pm = spine.computeMetrics().first;
  final l = <Offset>[], r = <Offset>[];
  for (var i = 0; i <= n; i++) {
    final t = i / n;
    final tg = pm.getTangentForOffset(pm.length * t)!;
    final nrm = Offset(-tg.vector.dy, tg.vector.dx) * ((w0 + (w1 - w0) * t) / 2);
    l.add(tg.position + nrm);
    r.add(tg.position - nrm);
  }
  final p = Path()..moveTo(l.first.dx, l.first.dy);
  for (final o in l.skip(1)) {
    p.lineTo(o.dx, o.dy);
  }
  for (final o in r.reversed) {
    p.lineTo(o.dx, o.dy);
  }
  return p..close();
}

/// Additive motion ribbon (soft body + hot spine).
void _swoosh(Canvas c, Path spine, double w0, double w1, int col, [double a = 1, int? core]) {
  final rib = _taper(spine, w0, w1);
  _addFill(c, rib, withA(col, 0.22 * a), 3);
  _addFill(c, rib, withA(col, 0.4 * a), 0.8);
  _glowLine(c, spine, col, math.max(0.8, w1 * 0.14), 0.8 * a, core);
}

/// Forged chain along a spine: alternating face-on and edge-on links.
void _chain(Canvas c, Path spine, double s, {int base = _ironC, int hot = 0, double hotA = 0.5}) {
  if (hot != 0) _glowLine(c, spine, hot, 1.6 * s, hotA);
  final dk = darkC(base, 0.6), hi = withA(lightC(base, 0.75), 0.85);
  for (final pm in spine.computeMetrics()) {
    final step = 5.4 * s;
    final n = (pm.length / step).round();
    for (var i = 0; i <= n; i++) {
      final tg = pm.getTangentForOffset(math.min(pm.length, i * step))!;
      final a = math.atan2(tg.vector.dy, tg.vector.dx);
      final ca = math.cos(a), sa = math.sin(a);
      // key light offset (top-left) expressed in the link's rotated frame
      final lo = Offset(-0.35 * ca - 0.45 * sa, 0.35 * sa - 0.45 * ca) * s;
      c.save();
      c.translate(tg.position.dx, tg.position.dy);
      c.rotate(a);
      if (i.isEven) {
        final ring = _rr(-4.3 * s, -2.7 * s, 4.3 * s, 2.7 * s, 2.7 * s);
        _line(c, ring.shift(-lo * 2.4), 0x99000000, 2.2 * s, 0.9);
        _line(c, ring, dk, 2.3 * s);
        _line(c, ring, base, 1.4 * s);
        _line(c, ring.shift(lo), hi, 0.55 * s);
      } else {
        _seg(c, -3.2 * s - lo.dx * 2.4, -lo.dy * 2.4, 3.2 * s - lo.dx * 2.4, -lo.dy * 2.4, 0x99000000, 2.4 * s, 0.9);
        _seg(c, -3.2 * s, 0, 3.2 * s, 0, dk, 2.5 * s);
        _seg(c, -3.2 * s, 0, 3.2 * s, 0, base, 1.6 * s);
        _seg(c, -2.6 * s + lo.dx, lo.dy, 2.6 * s + lo.dx, lo.dy, hi, 0.55 * s);
      }
      c.restore();
    }
  }
}

/// Spiked ball (flail head / thorn mine): a ring of spikes behind a sphere.
void _spikeBall(Canvas c, double cx, double cy, double r, int base, int rim,
    {int n = 8, double len = 0.62, double rot = 0.2, int spike = _steelC}) {
  _fill(c, Bk.circle(cx + 2.5, cy + 4, r * 1.25), 0x99000000, r * 0.3);
  for (var i = 0; i < n; i++) {
    final a = rot + i / n * _pi * 2;
    final ca = math.cos(a), sa = math.sin(a);
    final bx = cx + ca * r * 0.8, by = cy + sa * r * 0.8;
    final w = r * 0.3;
    final tip = Offset(cx + ca * r * (1 + len), cy + sa * r * (1 + len));
    final sp = Bk.poly([bx - sa * w, by + ca * w, tip.dx, tip.dy, bx + sa * w, by - ca * w]);
    _metal(c, sp, spike, rim: rim, shadow: false, occ: 0);
    _fill(c, Bk.poly([bx - sa * w, by + ca * w, tip.dx, tip.dy, bx, by]), sa + ca > 0 ? 0x55000000 : 0x00000000);
  }
  _form(c, Bk.circle(cx, cy, r), base, rim: rim, shadow: false, hi: 0.5);
  // foreshortened studs on the face
  for (final p in const [
    [-0.08, -0.1, 0.26],
    [0.5, -0.36, 0.15],
    [0.34, 0.5, 0.16],
    [-0.52, 0.3, 0.15],
    [-0.4, -0.52, 0.13],
  ]) {
    final x = cx + p[0] * r, y = cy + p[1] * r, q = p[2] * r;
    _fill(c, Bk.circle(x + q * 0.35, y + q * 0.5, q * 1.15), 0x88000000, q * 0.4);
    _rad(c, Bk.circle(x, y, q), x - q * 0.4, y - q * 0.45, q * 1.5, [lightC(spike, 0.75), spike, darkC(spike, 0.6)]);
  }
}

/// Crossbow bolt: wooden shaft, short vanes, forged head with a glowing tip.
void _quarrel(Canvas c, double x1, double y1, double x2, double y2, int glow,
    {double s = 1, int shaft = 0xFF8A6A44, int vane = 0xFF7A2E22, int head = _steelC, bool trail = true}) {
  final dx = x2 - x1, dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  final ux = dx / len, uy = dy / len, nx = -uy, ny = ux;
  if (trail) {
    _swoosh(c, Path()
      ..moveTo(x1 - ux * 14 * s, y1 - uy * 14 * s)
      ..lineTo(x2 - ux * 10 * s, y2 - uy * 10 * s), 0.5, 5 * s, glow, 0.8);
  }
  _seg(c, x1 + 1.2, y1 + 1.8, x2 - ux * 6 * s + 1.2, y2 - uy * 6 * s + 1.8, 0x88000000, 3.4 * s, 1);
  _seg(c, x1, y1, x2 - ux * 7 * s, y2 - uy * 7 * s, darkC(shaft, 0.6), 3.0 * s);
  _seg(c, x1, y1, x2 - ux * 7 * s, y2 - uy * 7 * s, shaft, 1.9 * s);
  _seg(c, x1 - nx * 0.5 * s, y1 - ny * 0.5 * s, x2 - ux * 8 * s - nx * 0.5 * s, y2 - uy * 8 * s - ny * 0.5 * s,
      withA(lightC(shaft, 0.6), 0.7), 0.6 * s);
  for (final sd in [-1.0, 1.0]) {
    final f = Bk.poly([
      x1 + ux * 1 * s, y1 + uy * 1 * s,
      x1 + ux * 10 * s + nx * sd * 0.9 * s, y1 + uy * 10 * s + ny * sd * 0.9 * s,
      x1 + ux * 6 * s + nx * sd * 4.6 * s, y1 + uy * 6 * s + ny * sd * 4.6 * s,
      x1 - ux * 2 * s + nx * sd * 4.8 * s, y1 - uy * 2 * s + ny * sd * 4.8 * s,
    ]);
    _form(c, f, vane, shadow: false, occ: 0.25);
  }
  final hx = x2 - ux * 11 * s, hy = y2 - uy * 11 * s;
  final hp = Bk.poly([
    x2, y2,
    hx + nx * 4.6 * s, hy + ny * 4.6 * s,
    hx + ux * 2.4 * s, hy + uy * 2.4 * s,
    hx - nx * 4.6 * s, hy - ny * 4.6 * s,
  ]);
  _glow(c, x2 - ux * 4 * s, y2 - uy * 4 * s, 13 * s, glow, 0.8);
  _metal(c, hp, head, rim: glow, shadow: false, occ: 0);
  _addFill(c, hp, withA(glow, 0.35));
  _seg(c, x2, y2, hx + ux * 2.4 * s, hy + uy * 2.4 * s, 0xAAFFFFFF, 0.6 * s);
}

/// Bearded war axe. Origin at the eye of the head, handle towards +y, blade
/// towards +x (or -x when [flip]).
void _axe(Canvas c, double x, double y, double rot, double s, int rim,
    {bool flip = false, double hl = 44, double up = 0, bool blood = true}) {
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.translate(0, -up);
  c.scale(flip ? -s : s, s);
  final handle = Bk.poly([-2.3, -9, 2.3, -9, 2.9, hl, -2.9, hl]);
  _form(c, handle, 0xFF4A3020, occ: 0.3);
  for (var j = 0; j < 3; j++) {
    final yy = hl - 5.0 - j * 4.6;
    _metal(c, Bk.poly([-3.3, yy, 3.3, yy - 1.6, 3.3, yy + 1.0, -3.3, yy + 2.6]), 0xFF7A2A24, shadow: false, occ: 0);
  }
  _metal(c, Bk.poly([-3.6, hl, 3.6, hl, 2.6, hl + 4, -2.6, hl + 4]), _ironC, shadow: false);
  _metal(c, Bk.poly([-2.2, -5, -11, 0.5, -2.2, 6]), 0xFF7E7A80, shadow: false, occ: 0.2);
  final blade = Path()
    ..moveTo(1.6, -7)
    ..quadraticBezierTo(13, -8, 23, -19)
    ..quadraticBezierTo(37, 2, 25, 26)
    ..quadraticBezierTo(15, 12, 1.6, 9)
    ..close();
  _metal(c, blade, 0xFF86828A, rim: rim);
  // ground bevel along the cutting edge
  final bevel = Path()
    ..moveTo(23, -19)
    ..quadraticBezierTo(37, 2, 25, 26)
    ..quadraticBezierTo(29.5, 3, 20.5, -15.5)
    ..close();
  _lin(c, bevel, 22, -18, 28, 24, [0xFFF4F0EA, 0xFFC8C4C8, 0xFF8E8A92]);
  if (blood) {
    final wet = Path()
      ..moveTo(31.5, 2)
      ..quadraticBezierTo(32, 16, 25, 26)
      ..quadraticBezierTo(27.5, 14, 27.5, 3)
      ..close();
    _fill(c, wet, 0xFFB01420);
    _addFill(c, wet, withA(rim, 0.5), 1.2);
  }
  _metal(c, _rr(-3.6, -8, 3.6, 10, 1.4), 0xFF5E5A62, shadow: false, occ: 0.2);
  _rivet(c, 0, 1, 1.5, 0xFFA8A4A0);
  c.restore();
}

Path _sawPath(double cx, double cy, double r, int n, double rot) {
  final p = Path();
  final st = _pi * 2 / n;
  for (var i = 0; i < n; i++) {
    final a = rot + i * st;
    final vx = cx + math.cos(a) * r * 0.8, vy = cy + math.sin(a) * r * 0.8;
    final mx = cx + math.cos(a + st * 0.45) * r * 0.86, my = cy + math.sin(a + st * 0.45) * r * 0.86;
    final tx = cx + math.cos(a + st * 0.9) * r, ty = cy + math.sin(a + st * 0.9) * r;
    if (i == 0) {
      p.moveTo(vx, vy);
    } else {
      p.lineTo(vx, vy);
    }
    p
      ..lineTo(mx, my)
      ..lineTo(tx, ty);
  }
  return p..close();
}

/// Open jaw trap in 3/4 view, centred on (cx, cy): back jaw, pan, front jaw.
void _jawTrap(Canvas c, double cx, double cy, double s, int glow, {bool detail = true}) {
  c.save();
  c.translate(cx, cy);
  c.scale(s);
  _fill(c, Bk.oval(2, 14, 40, 11), 0xAA000000, 4);
  const jaw = 0xFF5E5A60, tooth = 0xFFC2C4C8;
  // spring bars
  _metal(c, Bk.poly([-43, 6, -27, 3, -27, 10, -43, 13]), 0xFF4A4648, shadow: false);
  _metal(c, Bk.poly([43, 6, 27, 3, 27, 10, 43, 13]), 0xFF4A4648, shadow: false);
  // back jaw (raised further)
  for (var j = 0; j < 6; j++) {
    final a = _pi + 0.34 + j * (_pi - 0.68) / 5;
    final bx = math.cos(a) * 30, by = 2 + math.sin(a) * 23;
    final t = Bk.poly([bx - 3.6, by + 1, bx - math.cos(a) * 3, by - 13, bx + 3.6, by + 1]);
    _metal(c, t, 0xFF9A9CA2, rim: glow, shadow: false, occ: 0);
  }
  final back = _taper(Path()..addArc(Rect.fromCenter(center: const Offset(0, 2), width: 60, height: 46), _pi, _pi), 4.4, 4.4);
  _metal(c, back, jaw, rim: glow, shadow: false);
  // pan
  _glow(c, 0, 2, 26, glow, 0.45);
  _metal(c, Bk.oval(0, 7, 12, 6.5), 0xFF4E4A50);
  _rad(c, Bk.oval(0, 6.5, 6.5, 3.4), -1, 5.5, 7, [lightC(glow, 0.7), glow, darkC(glow, 0.5)]);
  _glow(c, 0, 6, 10, glow, 0.7);
  // front jaw
  final front = _taper(Path()..addArc(Rect.fromCenter(center: const Offset(0, 5), width: 60, height: 32), 0, _pi), 5, 5);
  _metal(c, front, jaw, rim: glow);
  for (var j = 0; j < 5; j++) {
    final a = 0.42 + j * (_pi - 0.84) / 4;
    final bx = math.cos(a) * 30, by = 5 + math.sin(a) * 16;
    final t = Bk.poly([bx - 4.2, by, bx - math.cos(a) * 2.5, by - 16, bx + 4.2, by]);
    _fill(c, t.shift(const Offset(1.2, 1.6)), 0x88000000, 1);
    _metal(c, t, tooth, shadow: false, occ: 0);
    _fill(c, Bk.poly([bx, by, bx - math.cos(a) * 2.5, by - 16, bx + 4.2, by]), 0x44000000);
  }
  _rivet(c, -30, 4, 3.4, 0xFF8A8690);
  _rivet(c, 30, 4, 3.4, 0xFF8A8690);
  if (detail) {
    Fx.flare(c, -16.5, -8, 6, 0xFFFFFF, 0.8);
  }
  c.restore();
}

bool _legacySubject(Canvas c, String id, _Pal pal, ArtRng rng) {
  final m = pal.magic, k = pal.core;
  switch (id) {
    // ---------------- Hakon
    case 'crossbow':
      _glow(c, 66, 36, 30, m, 0.3);
      c.save();
      c.translate(47, 55);
      c.rotate(_pi / 4);
      // steel prod
      for (final sd in [-1.0, 1.0]) {
        final limb = _taper(Path()
          ..moveTo(0, -17)
          ..quadraticBezierTo(sd * 18, -19, sd * 32, -3), 8, 3);
        _metal(c, limb, 0xFF7C7E86, rim: m);
      }
      // string drawn back to the nut
      for (final sd in [-1.0, 1.0]) {
        _seg(c, sd * 31.5, -3, 0, 9, 0xCC000000, 1.9, 0.6);
        _seg(c, sd * 31.5, -3, 0, 9, 0xFFE8DCC0, 0.9);
      }
      // tiller
      final stock = Bk.poly([-3.6, -25, 3.6, -25, 4.2, 14, 7.5, 36, -7.5, 36, -4.2, 14]);
      _form(c, stock, _woodC, rim: m, occ: 0.35);
      _metal(c, _rr(-5.4, 19, 5.4, 23, 1), 0xFF8A5A2B, shadow: false, occ: 0.2);
      _metal(c, _rr(-6.4, 27, 6.4, 31, 1), 0xFF8A5A2B, shadow: false, occ: 0.2);
      _metal(c, _rr(-5.6, -23, 5.6, -12, 1.6), 0xFFB08A40, shadow: false, occ: 0.2);
      _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(0, -26), radius: 5), _pi, _pi), 0xFF2A2A2E, 2.6);
      _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(0, -26), radius: 5), _pi, _pi), 0xFF8A8C94, 1.3);
      // loaded bolt
      _seg(c, 0, 8, 0, -32, 0xFF2A1C10, 2.8);
      _seg(c, 0, 8, 0, -32, 0xFFC8A070, 1.5);
      final head = Bk.poly([0, -46, 4.4, -33, 0, -35.5, -4.4, -33]);
      _glow(c, 0, -40, 14, m, 0.85);
      _metal(c, head, _steelC, rim: m, shadow: false, occ: 0);
      _rivet(c, 0, 9, 2.4, 0xFFD0A858);
      c.restore();
      Fx.flare(c, 79.5, 22.5, 13, k & 0xFFFFFF, 0.95);
      _motes(c, rng, 4, 66, 34, 22, m);
    case 'jaw_trap':
      _glow(c, 50, 56, 38, m, 0.25);
      _chain(c, Bk.curve([80, 66, 88, 76, 78, 84, 92, 92]), 0.75, base: 0xFF5A565C);
      _jawTrap(c, 50, 55, 1.0, m);
      _sparks(c, rng, 6, 50, 44, 30, m, 3);
    case 'spike_mine':
      _fill(c, Bk.oval(52, 84, 24, 5), 0xAA000000, 3);
      _glow(c, 50, 51, 38, m, 0.3);
      _spikeBall(c, 50, 51, 20, 0xFF54463A, m, n: 9, len: 0.7, rot: 0.35, spike: 0xFFD8CCA8);
      // leather straps crossing on the amber eye
      for (final a in const [0.62, -0.62]) {
        c.save();
        c.translate(50, 51);
        c.rotate(a);
        c.clipPath(Bk.circle(0, 0, 19.4));
        _metal(c, _rr(-22, -3.2, 22, 3.2, 0.5), 0xFF7A4E26, shadow: false, occ: 0.3);
        c.restore();
      }
      _metal(c, Bk.circle(50, 51, 8.6), 0xFFB08A40);
      _rad(c, Bk.circle(50, 51, 6), 48.5, 49, 7.5, [0xFFFFFFE8, lightC(m, 0.3), m, darkC(m, 0.45)], const [0, 0.3, 0.7, 1]);
      _glow(c, 50, 51, 16, m, 0.85);
      Fx.flare(c, 50, 51, 12, k & 0xFFFFFF, 0.9, 0.5);
    case 'slip_away':
      _jawTrap(c, 30, 74, 0.52, m, detail: false);
      _smoke(c, rng, 5, 34, 60, 9, 0xFFB8A888, 0.16);
      final leap = Path()
        ..moveTo(30, 62)
        ..quadraticBezierTo(30, 26, 56, 40);
      _swoosh(c, leap, 1, 11, m, 1, k);
      for (var j = 0; j < 3; j++) {
        _glowLine(c, Path()
          ..moveTo(40.0 + j * 7, 66 - j * 3.0)
          ..lineTo(50.0 + j * 7, 59 - j * 3.6), m, 0.9, 0.5);
      }
      // hunting boot kicking off
      c.save();
      c.translate(66, 37);
      c.rotate(-0.5);
      c.scale(0.98);
      final boot = Path()
        ..moveTo(-8, -15)
        ..lineTo(4, -15)
        ..lineTo(5, 0)
        ..quadraticBezierTo(15, 2, 17, 10)
        ..lineTo(-9, 10)
        ..close();
      _form(c, boot, 0xFF7A4E28, rim: m);
      _metal(c, Bk.poly([-10, 10, 18, 10, 18, 13.5, -10, 13.5]), 0xFF3A2A1C, shadow: false);
      _form(c, _rr(-9.5, -19, 5.5, -13, 2.5), 0xFFD8CCB0, shadow: false, occ: 0.3);
      _line(c, Path()
        ..moveTo(-8, -4)
        ..lineTo(5, -6), 0xFF3A2414, 1.6);
      _line(c, Path()
        ..moveTo(-8.5, 2)
        ..lineTo(7, 0.5), 0xFF3A2414, 1.6);
      _rivet(c, 2, -5.2, 1.3, 0xFFD0A858);
      c.restore();
      Fx.flare(c, 80, 24, 8, k & 0xFFFFFF, 0.8);
    case 'great_hunt':
      _glow(c, 50, 52, 42, m, 0.35);
      final ring = Bk.oval(50, 53, 33, 28);
      _glowLine(c, ring, m, 1.6, 0.75, k);
      for (var j = 0; j < 6; j++) {
        final a = _pi / 6 + j * _pi / 3;
        final x1 = 50 + math.cos(a) * 33, y1 = 53 + math.sin(a) * 28;
        _glowLine(c, Path()
          ..moveTo(50 + math.cos(a) * 15, 53 + math.sin(a) * 13)
          ..lineTo(x1, y1), m, 0.8, 0.3);
      }
      // back traps first, front ones last
      for (final j in const [3, 4, 5, 2, 0, 1]) {
        final a = j * _pi / 3 + _pi / 2;
        final sn = math.sin(a);
        _jawTrap(c, 50 + math.cos(a) * 33, 51 + sn * 28, 0.3 + sn * 0.035, m, detail: false);
      }
      // hunting horn
      final horn = _taper(Bk.curve([33, 44, 35, 62, 50, 68, 62, 58, 67, 44]), 3.4, 15, 30);
      _form(c, horn, 0xFFD8C49A, rim: m, hi: 0.45);
      _metal(c, Bk.oval(67.2, 43.4, 7.8, 3.2), 0xFFB08A40, shadow: false);
      _fill(c, Bk.oval(67.2, 43.2, 5.6, 1.9), 0xFF1A0E06);
      _metal(c, _taper(Path()
        ..moveTo(38, 60)
        ..lineTo(43.5, 54.6), 3.4, 3.4, 2), 0xFFB08A40, shadow: false);
      _metal(c, _taper(Path()
        ..moveTo(55.5, 69)
        ..lineTo(51.6, 59.6), 3.6, 3.6, 2), 0xFFB08A40, shadow: false);
      _metal(c, _rr(31, 39.5, 35.4, 45, 1), 0xFFB08A40, shadow: false);
      Fx.flare(c, 67, 40, 12, k & 0xFFFFFF, 0.9);
      _motes(c, rng, 6, 50, 52, 24, m);

    // ---------------- Morga
    case 'flail':
      final arc = Path()..addArc(Rect.fromCircle(center: const Offset(36, 70), radius: 46), -1.95, 1.5);
      _swoosh(c, arc, 1, 10, m, 0.8, k);
      final handle = Bk.poly([13, 85, 18.5, 90, 39, 65, 33.5, 60]);
      _form(c, handle, 0xFF4A3020, occ: 0.3);
      _metal(c, Bk.poly([31, 60.5, 38.5, 67.5, 42, 63.5, 34.5, 56.5]), _ironC, shadow: false);
      _metal(c, Bk.poly([10, 85.5, 17.5, 92.5, 21, 88.5, 13.5, 81.5]), _ironC, shadow: false);
      _chain(c, Bk.curve([39, 59, 42, 46, 52, 40, 60, 37]), 0.95, hot: m, hotA: 0.35);
      _glow(c, 69, 32, 26, m, 0.5);
      _spikeBall(c, 69, 32, 12.5, 0xFF4E4A52, m, n: 8, len: 0.66);
      _sparks(c, rng, 9, 70, 32, 26, m, 4);
    case 'grapple':
      _chain(c, Bk.curve([8, 95, 20, 76, 30, 74, 46, 56]), 1.0, hot: m, hotA: 0.3);
      for (var j = 0; j < 3; j++) {
        final o = (j - 1) * 9.0;
        _glowLine(c, Path()
          ..moveTo(20 + o, 52 + o)
          ..lineTo(38 + o, 34 + o), m, 0.9, 0.4);
      }
      c.save();
      c.translate(58, 44);
      c.rotate(_pi / 4);
      _line(c, Bk.circle(0, 18, 4), 0xFF2A282C, 3);
      _line(c, Bk.circle(0, 18, 4), 0xFF8A868E, 1.6);
      for (final sd in [-1.0, 1.0]) {
        final prong = _taper(Path()
          ..moveTo(0, -11)
          ..cubicTo(sd * 5, -27, sd * 27, -24, sd * 24, 2), 6.6, 0.8);
        _metal(c, prong, 0xFF7A7880, rim: m);
      }
      _metal(c, Bk.poly([-2.8, 15, 2.8, 15, 2.8, -14, -2.8, -14]), 0xFF6A686E, shadow: false);
      _metal(c, Bk.poly([-3.4, -13, 0, -30, 3.4, -13]), 0xFF8E8C94, rim: m, shadow: false);
      _metal(c, _rr(-4.6, -17, 4.6, -10, 1.6), 0xFF4E4A52, shadow: false, occ: 0.2);
      _metal(c, _rr(-3.8, 9, 3.8, 13, 1.2), 0xFF4E4A52, shadow: false, occ: 0.2);
      _glow(c, 0, -24, 12, m, 0.7);
      c.restore();
      _glow(c, 41, 29, 8, m, 0.6);
      _glow(c, 75, 62, 8, m, 0.6);
      Fx.flare(c, 79, 23, 11, k & 0xFFFFFF, 0.9);
    case 'chain_sweep':
      // swept cone
      final cone = Path()
        ..moveTo(16, 88)
        ..arcTo(Rect.fromCircle(center: const Offset(16, 88), radius: 74), -1.72, 1.3, false)
        ..close();
      _addFill(c, cone, withA(m, 0.14), 5);
      for (final r in const [70.0, 54.0, 38.0]) {
        final a = Path()..addArc(Rect.fromCircle(center: const Offset(16, 88), radius: r), -1.72, 1.2);
        _swoosh(c, a, 0.6, r * 0.16, m, r > 60 ? 1 : 0.6, k);
      }
      _chain(c, Bk.curve([12, 90, 30, 70, 50, 64, 70, 60]), 1.05, hot: m, hotA: 0.4);
      _glow(c, 77, 57, 20, m, 0.6);
      _spikeBall(c, 77, 57, 9.5, 0xFF4E4A52, m, n: 7, len: 0.7);
      _sparks(c, rng, 10, 80, 54, 20, m, 5);
    case 'chain_guard':
      _glow(c, 50, 52, 42, m, 0.3);
      final sh = Path()
        ..moveTo(25, 22)
        ..quadraticBezierTo(50, 13, 75, 22)
        ..lineTo(77, 52)
        ..quadraticBezierTo(72, 76, 50, 90)
        ..quadraticBezierTo(28, 76, 23, 52)
        ..close();
      _metal(c, sh, 0xFF625E66, rim: m);
      final inner = _sc(sh, 50, 53, 0.8);
      _form(c, inner, 0xFF2C282E, shadow: false, occ: 0.5);
      _glow(c, 50, 54, 22, m, 0.4);
      for (final p in const [
        [29.5, 25.5],
        [70.5, 25.5],
        [50.0, 85.0],
      ]) {
        _rivet(c, p[0], p[1], 1.9, 0xFFA8A4A8);
      }
      _chain(c, Path()
        ..moveTo(14, 28)
        ..lineTo(86, 78), 1.15, hot: m, hotA: 0.3);
      _chain(c, Path()
        ..moveTo(86, 28)
        ..lineTo(14, 78), 1.15, hot: m, hotA: 0.3);
      _metal(c, Bk.circle(50, 53, 10.5), 0xFF7A767E, rim: m);
      _fill(c, Bk.circle(50, 53, 7), 0xFF141014);
      _rune(c, 50, 53, 5, m, 1, 2);
      _glow(c, 50, 53, 13, m, 0.6);
    case 'chain_arena':
      _hazeOval(c, 50, 62, 40, 22, m, 0.55);
      _glowLine(c, Bk.oval(50, 62, 37, 20), m, 1.2, 0.5);
      Offset base(int j) => Offset(50 + math.cos(j * _pi / 3) * 37, 62 + math.sin(j * _pi / 3) * 20);
      double hgt(int j) => 23 + math.sin(j * _pi / 3) * 6;
      Offset top(int j) => base(j) - Offset(0, hgt(j) - 5);
      void link(int a, int b, double s, double sag) {
        final p = top(a), q = top(b);
        _chain(c, Path()
          ..moveTo(p.dx, p.dy)
          ..quadraticBezierTo((p.dx + q.dx) / 2, (p.dy + q.dy) / 2 + sag * 2, q.dx, q.dy), s, hot: m, hotA: 0.35);
      }

      void post(int j, double w) {
        final b = base(j), h = hgt(j);
        final p = Bk.poly([b.dx - w, b.dy, b.dx + w, b.dy, b.dx + w * 0.8, b.dy - h + 5, b.dx, b.dy - h, b.dx - w * 0.8, b.dy - h + 5]);
        _fill(c, Bk.oval(b.dx + 1.5, b.dy + 0.5, w * 2.2, w * 0.8), 0xAA000000, 1.5);
        _metal(c, p, 0xFF5A565E, rim: m);
        _metal(c, Bk.poly([b.dx - w * 1.25, b.dy - h + 8.5, b.dx + w * 1.25, b.dy - h + 8.5, b.dx + w * 1.25, b.dy - h + 5, b.dx - w * 1.25, b.dy - h + 5]),
            0xFF7E7A82, shadow: false, occ: 0.2);
      }

      link(4, 5, 0.72, 3);
      post(4, 2.6);
      post(5, 2.6);
      link(3, 4, 0.8, 3.5);
      link(5, 0, 0.8, 3.5);
      // forge fire inside the ring
      _glow(c, 50, 58, 30, m, 0.6);
      _flame(c, 50, 68, -_pi / 2, 44, 20);
      _flame(c, 41, 68, -_pi / 2 - 0.18, 28, 12);
      _flame(c, 59, 68, -_pi / 2 + 0.18, 30, 12);
      _glow(c, 50, 60, 16, 0xFFFFE0A0, 0.6);
      post(3, 3.2);
      post(0, 3.2);
      link(2, 3, 0.95, 4.5);
      link(0, 1, 0.95, 4.5);
      link(1, 2, 1.05, 5);
      post(2, 3.8);
      post(1, 3.8);
      _sparks(c, rng, 10, 50, 40, 30, 0xFFFFB060, 4);

    // ---------------- Rikko
    case 'ricochet_bolt':
      final wall = Bk.poly([8, 79, 92, 73, 94, 82, 8, 90]);
      _metal(c, wall, 0xFF8A6A30, rim: m);
      for (final x in const [22.0, 62.0, 78.0]) {
        _rivet(c, x, 82.6 - (x - 8) * 0.071, 1.7, 0xFFE0B860);
      }
      final inc = Path()
        ..moveTo(12, 18)
        ..lineTo(42, 74);
      _swoosh(c, inc, 5, 0.6, m, 0.7, k);
      for (var j = 1; j <= 2; j++) {
        _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(42, 76), radius: 6.0 + j * 7), -_pi + 0.25, _pi - 0.5),
            m, 1.1, 0.75 - j * 0.2);
      }
      _quarrel(c, 47, 66, 84, 22, m, s: 1.35, shaft: 0xFFC89A3A, vane: 0xFF2A6E78);
      _glow(c, 42, 75, 16, m, 0.9);
      Fx.flare(c, 42, 75, 15, k & 0xFFFFFF, 1, 0.3);
      _sparks(c, rng, 10, 42, 72, 20, m, 5);
    case 'bounce_grenade':
      _fill(c, Bk.oval(52, 86, 34, 5), 0x99000000, 3);
      // hops
      final hop1 = Path()
        ..moveTo(6, 84)
        ..quadraticBezierTo(15, 58, 24, 84);
      final hop2 = Path()
        ..moveTo(24, 84)
        ..quadraticBezierTo(34, 26, 52, 36);
      _glowLine(c, hop1, m, 1.2, 0.5);
      _swoosh(c, hop2, 0.6, 7, m, 0.85, k);
      for (final x in const [6.0, 24.0]) {
        _glowLine(c, Bk.oval(x, 84.5, 6, 1.8), m, 0.9, 0.7);
      }
      _glow(c, 62, 50, 36, m, 0.3);
      c.save();
      c.translate(62, 50);
      c.rotate(0.38);
      // cap and fuse
      _metal(c, _rr(-6.5, -27, 6.5, -18, 2), 0xFF6A5A3A);
      _line(c, Path()
        ..moveTo(0, -27)
        ..quadraticBezierTo(2, -36, 10, -35), 0xFF2A2018, 2.6);
      _line(c, Path()
        ..moveTo(0, -27)
        ..quadraticBezierTo(2, -36, 10, -35), 0xFFB8A888, 1.2);
      final body = Bk.circle(0, 0, 21);
      _form(c, body, 0xFFB48630, rim: m, hi: 0.5);
      c.save();
      c.clipPath(body);
      _metal(c, _rr(-23, -5.5, 23, 5.5, 0), 0xFF7A5A28, shadow: false, occ: 0.3);
      _line(c, Path()
        ..moveTo(0, -21)
        ..lineTo(0, 21), 0x66201408, 1.2);
      c.restore();
      for (final x in const [-15.0, 15.0]) {
        _rivet(c, x, 0, 1.8, 0xFFE8C470);
      }
      _metal(c, Bk.circle(0, 0, 9.6), 0xFFD0A040, shadow: false);
      _rad(c, Bk.circle(0, 0, 7), -1.6, -2, 8.5, [0xFFFFFFFF, lightC(m, 0.35), m, darkC(m, 0.5)], const [0, 0.3, 0.7, 1]);
      _glow(c, 0, 0, 17, m, 0.8);
      Bk.spec(c, -9, -11, 6, 3.4, 0.5);
      c.restore();
      Fx.flare(c, 62, 50, 12, k & 0xFFFFFF, 0.85, 0.4);
      // lit fuse
      Fx.flare(c, 83.5, 21, 10, 0xFFFFFF, 1);
      _glow(c, 83.5, 21, 9, m, 0.9);
      _sparks(c, rng, 6, 83.5, 21, 10, k, 3);
    case 'saw_disc':
      for (final r in const [41.0, 36.0]) {
        _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(50, 51), radius: r), 2.3 + (41 - r) * 0.5, 1.9),
            m, 1.5, r > 40 ? 0.7 : 0.4, k);
        _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(50, 51), radius: r), 5.4 + (41 - r) * 0.5, 1.5),
            m, 1.5, r > 40 ? 0.55 : 0.3, k);
      }
      _glow(c, 50, 51, 40, m, 0.3);
      final saw = _sawPath(50, 51, 33, 16, 0.1);
      _metal(c, saw, 0xFFA8AEB6, rim: m);
      // spin sheen
      c.save();
      c.clipPath(Bk.circle(50, 51, 26.2));
      for (final a in const [-2.5, 0.64]) {
        final sheen = Path()
          ..moveTo(50, 51)
          ..arcTo(Rect.fromCircle(center: const Offset(50, 51), radius: 30), a, 0.55, false)
          ..close();
        _addFill(c, sheen, 0x38FFFFFF, 1.5);
      }
      c.restore();
      _line(c, Bk.circle(50, 51, 26.2), 0x66101418, 0.9);
      _line(c, Bk.circle(50, 51, 21), 0x55101418, 0.8);
      for (var j = 0; j < 5; j++) {
        final a = j / 5 * _pi * 2 + 0.5;
        final slot = Bk.leaf(50 + math.cos(a) * 12, 51 + math.sin(a) * 12, a + 0.7, 10, 2.6);
        _fill(c, slot, 0xFF14181C);
        _addFill(c, slot, withA(m, 0.35), 0.6);
      }
      _glowLine(c, Bk.circle(50, 51, 10.6), m, 1.0, 0.85, k);
      _metal(c, Bk.circle(50, 51, 8.6), _brassC);
      _metal(c, Bk.star(50, 51, 4.6, 3.6, 0.3, 6), 0xFF7A5A28, shadow: false, occ: 0.2);
      _rivet(c, 50, 51, 1.6, 0xFFF0D080);
      _sparks(c, rng, 12, 78, 76, 16, 0xFFFFF0C0, 5);
      _sparks(c, rng, 6, 76, 74, 14, m, 4);
      Fx.flare(c, 73.5, 74, 9, k & 0xFFFFFF, 0.9, 0.5);
    case 'propulsor':
      // take-off blast ring
      _hazeOval(c, 34, 80, 34, 10, m, 0.6);
      _glowLine(c, Bk.oval(34, 81, 30, 6.5), m, 1.5, 0.8, k);
      _glowLine(c, Bk.oval(34, 81, 19, 3.8), m, 1.0, 0.5);
      _smoke(c, rng, 6, 34, 80, 16, 0xFFB8C8D0, 0.14);
      c.save();
      c.translate(55, 45);
      c.rotate(0.5);
      c.scale(0.9);
      _flame(c, 0, 8, _pi / 2, 54, 25, outer: 0xFF1C5E9A, mid: 0xFF4CD8F0, core: 0xFFF2FFFF);
      _glow(c, 0, 20, 20, m, 0.6);
      // fins
      for (final sd in [-1.0, 1.0]) {
        _metal(c, Bk.poly([sd * 8, -10, sd * 19, 8, sd * 19, 14, sd * 8, 8]), 0xFF8A5A2B, rim: m);
      }
      // nozzle
      _metal(c, Bk.poly([-6.5, 8, 6.5, 8, 11, 17, -11, 17]), 0xFF4E4A50);
      // canister with rounded nose
      final can = Path()
        ..moveTo(-10, 9)
        ..lineTo(-10, -18)
        ..cubicTo(-10, -30, -3, -36, 0, -38)
        ..cubicTo(3, -36, 10, -30, 10, -18)
        ..lineTo(10, 9)
        ..close();
      _metal(c, can, _brassC, rim: m);
      _metal(c, _rr(-11, 3, 11, 8, 1), 0xFF7A5A28, shadow: false, occ: 0.2);
      _metal(c, _rr(-11, -20, 11, -16, 1), 0xFF7A5A28, shadow: false, occ: 0.2);
      _metal(c, Bk.circle(0, -6, 6.2), 0xFFE0B860, shadow: false);
      _rad(c, Bk.circle(0, -6, 4.4), -1, -7.2, 5.5, [0xFFFFFFFF, lightC(m, 0.3), m, darkC(m, 0.5)], const [0, 0.3, 0.7, 1]);
      _glow(c, 0, -6, 10, m, 0.7);
      c.restore();
      for (var j = 0; j < 3; j++) {
        final o = (j - 1) * 10.0;
        _glowLine(c, Path()
          ..moveTo(60 + o * 0.9, 74 - o * 0.5)
          ..lineTo(68 + o * 0.9, 60 - o * 0.5), m, 0.9, 0.45);
      }
      Fx.flare(c, 46, 61, 13, k & 0xFFFFFF, 0.9, 0.5);
    case 'echo_chamber':
      _glow(c, 50, 50, 44, m, 0.35);
      // chamber walls
      final hex = Bk.star(50, 50, 41.5, 41.5, _pi / 6, 3);
      _line(c, hex, 0xFF0A0804, 6.4);
      _trim(c, hex, pal.metal, 3.6);
      for (final r in const [17.0, 28.0]) {
        _glowLine(c, Bk.circle(50, 50, r), m, 0.9, r < 20 ? 0.5 : 0.3);
      }
      for (var j = 0; j < 12; j++) {
        final a = j * _pi / 6 + 0.26;
        final ca = math.cos(a), sa = math.sin(a);
        final far = j.isEven ? 35.5 : 27.0;
        final ex = 50 + ca * far, ey = 50 + sa * far;
        _swoosh(c, Path()
          ..moveTo(50 + ca * 11, 50 + sa * 11)
          ..lineTo(ex, ey), 0.5, 3.6, m, 0.9, k);
        if (j.isEven) {
          // bolt has bounced off the wall
          final b = a + 2.5;
          _glowLine(c, Path()
            ..moveTo(ex, ey)
            ..lineTo(ex + math.cos(b) * 10, ey + math.sin(b) * 10), m, 1.1, 0.85, k);
          Fx.flare(c, ex, ey, 6.5, k & 0xFFFFFF, 0.95, a);
        } else {
          final hd = Bk.poly([
            ex + ca * 6, ey + sa * 6,
            ex - sa * 2.6, ey + ca * 2.6,
            ex + sa * 2.6, ey - ca * 2.6,
          ]);
          _addFill(c, hd, withA(k, 0.95));
        }
      }
      _metal(c, Bk.star(50, 50, 12.5, 9.8, 0.2, 8), _brassC);
      _fill(c, Bk.circle(50, 50, 7), 0xFF0E1418);
      _rad(c, Bk.circle(50, 50, 6), 49, 49, 7, [0xFFFFFFFF, lightC(m, 0.3), m, darkC(m, 0.4)], const [0, 0.35, 0.75, 1]);
      _glow(c, 50, 50, 20, m, 0.9);
      Fx.flare(c, 50, 50, 20, k & 0xFFFFFF, 1, 0.26);

    // ---------------- Vhar
    case 'blood_axes':
      _glow(c, 50, 46, 40, m, 0.35);
      for (final sd in [-1.0, 1.0]) {
        _glowLine(c, Path()
          ..moveTo(50 - sd * 34, 20)
          ..quadraticBezierTo(50, 44, 50 + sd * 30, 84), m, 1.6, 0.4, k);
      }
      _axe(c, 50, 70, -0.56, 0.86, m, flip: true, hl: 50, up: 34);
      _axe(c, 50, 70, 0.56, 0.86, m, hl: 50, up: 34);
      _sparks(c, rng, 6, 50, 60, 22, m, 4);
      for (final p in const [
        [80.0, 76.0, 2.6],
        [74.0, 84.0, 1.8],
        [22.0, 78.0, 2.2],
      ]) {
        _fill(c, Bk.leaf(p[0], p[1] - p[2] * 2, _pi / 2, p[2] * 3, p[2]), 0xFFC01A24);
        _addFill(c, Bk.circle(p[0] - p[2] * 0.3, p[1] - p[2] * 0.2, p[2] * 0.35), 0x88FFFFFF);
      }
    case 'blood_leap':
      _fill(c, Bk.oval(66, 84, 26, 5), 0xAA000000, 3);
      final leap = Path()
        ..moveTo(8, 80)
        ..quadraticBezierTo(22, 4, 62, 44);
      _swoosh(c, leap, 1, 15, m, 1, k);
      _swoosh(c, Path()
        ..moveTo(16, 86)
        ..quadraticBezierTo(30, 26, 54, 54), 0.6, 7, m, 0.5);
      // impact
      for (var j = 0; j < 5; j++) {
        final a = -2.7 + j * 0.56;
        final p = Path()..moveTo(70, 80);
        for (var q = 1; q <= 3; q++) {
          p.lineTo(70 + math.cos(a + rng.signed() * 0.3) * q * 6.5, 80 + math.sin(a + rng.signed() * 0.3) * q * 3.6);
        }
        _line(c, p, 0xFF020202, 2.6);
        _glowLine(c, p, m, 1.0, 0.9, k);
      }
      _axe(c, 60, 44, 0.95, 1.0, m, hl: 34, up: 0);
      _glow(c, 76, 74, 18, m, 0.7);
      for (var j = 0; j < 7; j++) {
        final a = -_pi / 2 + rng.signed() * 1.25;
        final d = 9 + rng.next() * 15, r = 1.4 + rng.next() * 1.6;
        final x = 74 + math.cos(a) * d, y = 78 + math.sin(a) * d;
        _fill(c, Bk.leaf(x - math.cos(a) * r * 2, y - math.sin(a) * r * 2, a, r * 3.4, r), 0xFFC01A24);
        _addFill(c, Bk.circle(x - r * 0.2, y - r * 0.3, r * 0.3), 0x99FFFFFF);
      }
    case 'whirlwind':
      _glow(c, 50, 50, 42, m, 0.35);
      for (var j = 0; j < 2; j++) {
        final a = 0.5 + j * _pi;
        final trail = Path()..addArc(Rect.fromCircle(center: const Offset(50, 50), radius: 30), a - 2.5, 2.3);
        _swoosh(c, trail, 0.8, 15, m, 1, k);
        final trail2 = Path()..addArc(Rect.fromCircle(center: const Offset(50, 50), radius: 17), a - 2.0, 1.9);
        _swoosh(c, trail2, 0.5, 7, m, 0.6);
      }
      for (var j = 0; j < 2; j++) {
        // handle lies along the radius, blade leads the spin (clockwise)
        _axe(c, 50, 50, 0.5 + j * _pi + _pi / 2, 0.62, m, hl: 42, up: 27);
      }
      final hub = Bk.circle(50, 50, 8.5);
      _form(c, hub, 0xFF3A1418, rim: m, hi: 0.3);
      final sp = Path();
      for (var j = 0; j <= 30; j++) {
        final t = j / 30 * _pi * 2.6;
        final r = 0.6 + t * 0.85;
        final x = 50 + math.cos(t) * r, y = 50 + math.sin(t) * r;
        if (j == 0) {
          sp.moveTo(x, y);
        } else {
          sp.lineTo(x, y);
        }
      }
      _glowLine(c, sp, m, 0.8, 0.9, k);
      for (var j = 0; j < 8; j++) {
        final a = rng.next() * _pi * 2, d = 36 + rng.next() * 7, r = 1.2 + rng.next() * 1.2;
        final x = 50 + math.cos(a) * d, y = 50 + math.sin(a) * d;
        _fill(c, Bk.leaf(x, y, a + 1.3, r * 3.4, r), 0xFFC01A24);
      }
    case 'blood_pact':
      _glow(c, 50, 54, 42, m, 0.4);
      _glowLine(c, Bk.circle(50, 52, 38), m, 1.0, 0.5);
      for (var j = 0; j < 12; j++) {
        final a = j * _pi / 6;
        _glowLine(c, Path()
          ..moveTo(50 + math.cos(a) * 34, 52 + math.sin(a) * 34)
          ..lineTo(50 + math.cos(a) * 38, 52 + math.sin(a) * 38), m, 0.9, 0.6);
      }
      final drop = Path()
        ..moveTo(50, 12)
        ..cubicTo(55, 30, 74, 42, 74, 60)
        ..cubicTo(74, 76, 63, 87, 50, 87)
        ..cubicTo(37, 87, 26, 76, 26, 60)
        ..cubicTo(26, 42, 45, 30, 50, 12)
        ..close();
      _fill(c, drop.shift(const Offset(2.5, 3.5)), 0xAA000000, 3);
      _rad(c, drop, 42, 48, 46, [0xFFFF5A54, 0xFFC81822, 0xFF6A0A12, 0xFF2A0408], const [0, 0.35, 0.75, 1]);
      Bk.inner(c, drop, 4, 0xFF1A0206, 0.6);
      Bk.rim(c, drop, 1.2, 1.4, 0xCCFFB0A8, 1.2, 0.5);
      Bk.rim(c, drop, -1.4, -1.2, withA(m, 0.8), 1.4, 0.8);
      Bk.spec(c, 39, 51, 4, 9, 0.55);
      // the pact mark: three sworn strikes
      for (var j = 0; j < 3; j++) {
        final x = 43.0 + j * 8.5;
        final cut = Path()
          ..moveTo(x + 4, 51 - (j == 1 ? 4 : 0))
          ..lineTo(x - 3, 77 + (j == 1 ? 3 : 0));
        _line(c, cut, 0xFF2A0408, 3.6);
        _glowLine(c, cut, 0xFFFF8A70, 1.4, 1, 0xFFFFF0E0);
      }
      _glow(c, 52, 64, 16, 0xFFFF7060, 0.5);
      for (final p in const [
        [18.0, 74.0, 3.0],
        [84.0, 66.0, 2.4],
        [80.0, 28.0, 1.8],
      ]) {
        _fill(c, Bk.leaf(p[0], p[1] - p[2] * 2.2, _pi / 2, p[2] * 3.3, p[2]), 0xFFC01A24);
        _addFill(c, Bk.circle(p[0] - p[2] * 0.3, p[1] - p[2] * 0.2, p[2] * 0.35), 0x88FFFFFF);
      }
    case 'death_denied':
      _glow(c, 50, 46, 46, m, 0.5);
      for (final f in const [
        [50.0, 78.0, -1.57, 76.0, 66.0],
        [27.0, 74.0, -1.84, 58.0, 22.0],
        [73.0, 74.0, -1.3, 60.0, 22.0],
        [15.0, 76.0, -2.0, 34.0, 13.0],
        [85.0, 76.0, -1.14, 36.0, 13.0],
      ]) {
        _flame(c, f[0], f[1], f[2], f[3], f[4], outer: 0xFF4A060C, mid: 0xFFA8141E, core: 0xFF9A2A14);
      }
      final skull = Path()
        ..moveTo(28, 47)
        ..cubicTo(27, 17, 73, 17, 72, 47)
        ..cubicTo(72, 56, 68, 60, 66, 64)
        ..lineTo(64.5, 72)
        ..lineTo(35.5, 72)
        ..lineTo(34, 64)
        ..cubicTo(32, 60, 28, 56, 28, 47)
        ..close();
      final jaw = _rr(37, 69, 63, 82, 3.5);
      _form(c, jaw, 0xFF9A9088, rim: m, occ: 0.5);
      _form(c, skull, 0xFFCFC6BA, rim: m, hi: 0.45, lo: 0.6);
      for (var j = 0; j < 5; j++) {
        final x = 39.5 + j * 5.25;
        _seg(c, x, 71, x, 80, 0xFF1A0C0C, 1.3);
      }
      _seg(c, 38, 75.5, 62, 75.5, 0xFF1A0C0C, 1.1);
      for (final sd in [-1.0, 1.0]) {
        final eye = Bk.poly([
          50 + sd * 4.5, 51,
          50 + sd * 17.5, 43.5,
          50 + sd * 19.5, 53,
          50 + sd * 13, 59.5,
          50 + sd * 6, 57,
        ]);
        _fill(c, eye, 0xFF12060A);
        _fill(c, eye.shift(const Offset(0.8, 1.2)), 0x55000000, 1.5);
        _glow(c, 50 + sd * 12, 52, 12, m, 0.9);
        _rad(c, Bk.circle(50 + sd * 12, 52, 3.6), 50 + sd * 12 - 0.6, 51.2, 4,
            [0xFFFFFFFF, 0xFFFF8A7A, m, withA(m, 0)], const [0, 0.35, 0.75, 1]);
        Fx.flare(c, 50 + sd * 12, 52, 10, 0xFFD0C8, 0.9, sd * 0.35);
      }
      _fill(c, Bk.poly([50, 58, 53.6, 66, 50, 64.6, 46.4, 66]), 0xFF14080A);
      final crack = Path()
        ..moveTo(52, 19)
        ..lineTo(48, 27)
        ..lineTo(53, 33)
        ..lineTo(49.5, 41);
      _line(c, crack, 0xFF1A0A0C, 2.2);
      _glowLine(c, crack, m, 0.8, 0.9, k);
      _sparks(c, rng, 8, 50, 30, 40, 0xFFFF8A70, 4);

    // ---------------- Nyx
    case 'void_orb':
      final tail = Bk.curve([8, 92, 26, 80, 38, 62, 52, 48]);
      final rib = _taper(tail, 1, 30);
      _fill(c, rib, 0xAA04030C, 3);
      _addFill(c, rib, withA(m, 0.2), 3);
      for (var j = 0; j < 3; j++) {
        final o = (j - 1) * 8.0;
        _glowLine(c, Bk.curve([12 + o, 86 + o, 28 + o * 0.8, 72 + o * 0.8, 44 + o * 0.5, 56 + o * 0.5]), m, 1.0, j == 1 ? 0.75 : 0.45, k);
      }
      _glow(c, 60, 40, 38, m, 0.75);
      _glow(c, 60, 40, 26, 0xFFB07AFF, 0.4);
      final orb = Bk.circle(60, 40, 19.5);
      _rad(c, orb, 53, 33, 26, [0xFF34387A, 0xFF10102E, 0xFF020208], const [0, 0.45, 1]);
      c.save();
      c.clipPath(orb);
      final sw = Path();
      for (var j = 0; j <= 40; j++) {
        final t = j / 40 * _pi * 3.2;
        final r = 1.5 + t * 1.9;
        final x = 60 + math.cos(t + 0.6) * r, y = 40 + math.sin(t + 0.6) * r;
        if (j == 0) {
          sw.moveTo(x, y);
        } else {
          sw.lineTo(x, y);
        }
      }
      _glowLine(c, sw, 0xFF9A7AFF, 1.0, 0.6);
      _fill(c, Bk.circle(60, 40, 6.5), 0xFF000000, 2);
      c.restore();
      _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(60, 40), radius: 19.5), 2.6, 2.9), m, 1.7, 1, k);
      _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(60, 40), radius: 19.5), -0.4, 2.2), 0xFF6A5ACF, 1.1, 0.6);
      Fx.flare(c, 47.5, 27.5, 12, pal.metal & 0xFFFFFF, 0.95, 0.5);
      _motes(c, rng, 6, 60, 40, 30, pal.metal);
    case 'transposition':
      _glow(c, 50, 50, 42, m, 0.35);
      void arrow(double a0, int col) {
        final arc = Path()..addArc(Rect.fromCircle(center: const Offset(50, 50), radius: 29), a0, 2.15);
        final rib = _taper(arc, 2.2, 8.4);
        final e = a0 + 2.15;
        final ex = 50 + math.cos(e) * 29, ey = 50 + math.sin(e) * 29;
        final tx = -math.sin(e), ty = math.cos(e);
        final hd = Bk.poly([
          ex + tx * 15, ey + ty * 15,
          ex + math.cos(e) * 10.5 - tx * 1.5, ey + math.sin(e) * 10.5 - ty * 1.5,
          ex - math.cos(e) * 10.5 - tx * 1.5, ey - math.sin(e) * 10.5 - ty * 1.5,
        ]);
        final shape = Path.combine(PathOperation.union, rib, hd);
        _addFill(c, shape, withA(col, 0.4), 4);
        _form(c, shape, col, hi: 0.5, lo: 0.5, occ: 0.25);
        _glowLine(c, arc, col, 0.9, 0.7);
      }

      arrow(3.5, m);
      arrow(3.5 + _pi, pal.metal);
      // the shard at the pivot
      final sh = Bk.poly([50, 31, 59.5, 50, 50, 69, 40.5, 50]);
      _glow(c, 50, 50, 22, m, 0.6);
      _form(c, sh, 0xFF2A2E78, rim: pal.metal, hi: 0.5);
      _fill(c, Bk.poly([50, 31, 59.5, 50, 50, 50]), 0x55C8D0FF);
      _fill(c, Bk.poly([50, 69, 40.5, 50, 50, 50]), 0x55000008);
      _line(c, Path()
        ..moveTo(50, 31)
        ..lineTo(50, 69)
        ..moveTo(40.5, 50)
        ..lineTo(59.5, 50), 0x66FFFFFF, 0.6);
      Fx.flare(c, 50, 50, 15, k & 0xFFFFFF, 1, 0.4);
      _motes(c, rng, 5, 50, 50, 40, pal.metal);
    case 'gravity_well':
      // funnel of bent space
      final throat = Path()
        ..moveTo(8, 34)
        ..cubicTo(26, 50, 44, 56, 46.5, 84)
        ..lineTo(53.5, 84)
        ..cubicTo(56, 56, 74, 50, 92, 34)
        ..close();
      _lin(c, throat, 50, 36, 50, 86, [0xFF141A4A, 0xFF05061A, 0xFF000004]);
      final mouth = Bk.oval(50, 34, 42, 16);
      _rad(c, mouth, 50, 40, 42, [0xFF000004, 0xFF0A0C2A, 0xFF1C2460], const [0, 0.5, 1]);
      double rx(int j) => 42 * math.pow(0.66, j).toDouble();
      double cy(int j) => 34 + (1 - math.pow(0.62, j).toDouble()) * 62;
      for (var q = 0; q < 10; q++) {
        final a = q / 10 * _pi * 2 + 0.2;
        final p = Path();
        for (var j = 0; j <= 5; j++) {
          final x = 50 + math.cos(a + j * 0.22) * rx(j), y = cy(j) + math.sin(a + j * 0.22) * rx(j) * 0.38;
          if (j == 0) {
            p.moveTo(x, y);
          } else {
            p.lineTo(x, y);
          }
        }
        _glowLine(c, p, m, 0.7, math.sin(a) > 0 ? 0.5 : 0.22);
      }
      for (var j = 0; j <= 5; j++) {
        _glowLine(c, Bk.oval(50, cy(j), rx(j), rx(j) * 0.38), m, 1.5 - j * 0.14, 0.55 + j * 0.08, k);
      }
      _glow(c, 50, 86, 16, pal.metal, 0.7);
      Fx.flare(c, 50, 87, 12, pal.metal & 0xFFFFFF, 0.95);
      // rocks dragged down
      for (final p in const [
        [22.0, 22.0, 5.0, 0.5],
        [76.0, 18.0, 4.0, 2.4],
        [63.0, 52.0, 3.0, 2.0],
      ]) {
        final x = p[0], y = p[1], r = p[2];
        _glowLine(c, Path()
          ..moveTo(x - (50 - x) * 0.45, y - 9)
          ..quadraticBezierTo(x - (50 - x) * 0.1, y - 6, x, y), pal.metal, 0.8, 0.6);
        _form(c, Bk.star(x, y, r, r * 0.72, p[3], 4), 0xFF4A4E7A, rim: pal.metal, occ: 0.3);
      }
      _motes(c, rng, 6, 50, 40, 36, m);
    case 'fold':
      // a sheet of space folded over itself, pierced by the shortcut
      _glow(c, 56, 48, 40, m, 0.3);
      void flap(List<double> q, int c1, int c2) {
        final p = Bk.poly(q);
        _fill(c, p.shift(const Offset(1.5, 3)), 0x88000000, 2.5);
        _lin(c, p, q[6], q[7], q[2], q[3], [c1, c2]);
        for (var j = 1; j <= 3; j++) {
          final t = j / 4;
          _seg(c, q[0] + (q[2] - q[0]) * t, q[1] + (q[3] - q[1]) * t, q[6] + (q[4] - q[6]) * t, q[7] + (q[5] - q[7]) * t,
              withA(lightC(m, 0.3), 0.4), 0.6);
          _seg(c, q[0] + (q[6] - q[0]) * t, q[1] + (q[7] - q[1]) * t, q[2] + (q[4] - q[2]) * t, q[3] + (q[5] - q[3]) * t,
              withA(lightC(m, 0.3), 0.4), 0.6);
        }
        _line(c, p, withA(lightC(m, 0.5), 0.9), 0.9);
      }

      flap(const [13, 73, 61, 85, 88, 68, 40, 58], 0xF2283078, 0xF20C1034);
      final bend = Path()
        ..moveTo(13, 73)
        ..quadraticBezierTo(0, 57, 13, 43)
        ..lineTo(40, 28)
        ..quadraticBezierTo(27, 43, 40, 58)
        ..close();
      _lin(c, bend, 6, 44, 30, 70, [0xFF3A46A8, 0xFF10143C, 0xFF1C2260]);
      _line(c, bend, withA(lightC(m, 0.5), 0.9), 0.9);
      // shortcut between the two sheets
      _glow(c, 58, 71, 14, pal.metal, 0.8);
      _glowLine(c, Path()
        ..moveTo(58, 71)
        ..lineTo(58, 40), pal.metal, 2.0, 1, 0xFFFFFFFF);
      Fx.flare(c, 58, 71, 11, k & 0xFFFFFF, 0.9);
      flap(const [13, 43, 61, 55, 88, 38, 40, 28], 0xE65A66DC, 0xE62A3284);
      _glow(c, 58, 41, 16, pal.metal, 0.9);
      _swoosh(c, Path()
        ..moveTo(58, 41)
        ..lineTo(58, 17), 5, 1.4, pal.metal, 1, 0xFFFFFFFF);
      _fill(c, Bk.oval(58, 41.5, 5.5, 2.4), 0xFF04030C);
      _glowLine(c, Bk.oval(58, 41.5, 5.5, 2.4), pal.metal, 0.8, 1, 0xFFFFFFFF);
      // the shard that slipped through
      final sh = Bk.poly([58, 6, 63, 15, 58, 24, 53, 15]);
      _form(c, sh, 0xFF3A40A0, rim: pal.metal, hi: 0.55);
      _fill(c, Bk.poly([58, 6, 63, 15, 58, 15]), 0x66D8DCFF);
      Fx.flare(c, 58, 15, 13, k & 0xFFFFFF, 1, 0.4);
      _motes(c, rng, 6, 52, 50, 38, pal.metal);
    case 'singularity':
      const gold = 0xFFFFD890;
      _glow(c, 50, 50, 48, m, 0.5);
      c.save();
      c.translate(50, 50);
      c.rotate(-0.32);
      // infalling streaks
      for (var j = 0; j < 9; j++) {
        final a = j / 9 * _pi * 2 + rng.next() * 0.4;
        final r = 31 + rng.next() * 11;
        _glowLine(c, Path()..addArc(Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 1.5), a, 0.7 + rng.next() * 0.6),
            j.isEven ? m : 0xFF6A5ACF, 0.9, 0.3 + rng.next() * 0.35);
      }
      // far side of the accretion disc
      final disc = Bk.oval(0, 2, 45, 10);
      _addFill(c, disc, withA(0xFFE08A3A, 0.3), 5);
      _addFill(c, Bk.oval(0, 2, 43, 7), withA(gold, 0.55), 2);
      _glowLine(c, Path()..addArc(Rect.fromCenter(center: const Offset(0, 2), width: 84, height: 13), _pi, _pi), gold, 1.4, 0.9,
          0xFFFFFFFF);
      // light bent over the top of the hole
      _addFill(c, Bk.circle(0, -2, 22), withA(0xFFE08A3A, 0.35), 4);
      _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(0, -1.5), radius: 20.5), _pi - 0.1, _pi + 0.2), gold, 2.6, 1,
          0xFFFFFFFF);
      _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(0, -1), radius: 19), -0.1, _pi + 0.2), 0xFFE08A3A, 1.3, 0.7);
      // event horizon
      _fill(c, Bk.circle(0, -1, 17.4), 0xFF000000, 1.0);
      _fill(c, Bk.circle(0, -1, 16.6), 0xFF000000);
      _glowLine(c, Bk.circle(0, -1, 17.2), gold, 0.7, 0.85, 0xFFFFFFFF);
      // near side of the disc, in front of the hole
      final near = Path()..addArc(Rect.fromCenter(center: const Offset(0, 2), width: 88, height: 17), 0, _pi);
      _addFill(c, _taper(near, 5, 5), withA(0xFFE08A3A, 0.45), 2.5);
      _glowLine(c, near, gold, 2.6, 1, 0xFFFFFFFF);
      _glowLine(c, Path()..addArc(Rect.fromCenter(center: const Offset(0, 3), width: 70, height: 11), 0.2, _pi - 0.4), 0xFFFFF4D8, 1.0,
          0.8);
      Fx.flare(c, -43, 2, 12, 0xFFF0D0, 0.9);
      Fx.flare(c, 43, 2, 12, 0xFFF0D0, 0.9);
      c.restore();
      Fx.flare(c, 31, 37, 9, k & 0xFFFFFF, 0.9, 0.5);
      _motes(c, rng, 8, 50, 50, 40, m);
      _motes(c, rng, 4, 50, 50, 36, pal.metal);
    default:
      return false;
  }
  return true;
}
