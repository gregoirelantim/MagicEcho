// Sylve: antler crown over leafy hair / gnarled sap staff with an amber
// crystal / cloak of overlapping leaves. Size M. Moss green + amber.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _moss = 0xFF5E8A3A;
const int _amber = 0xFFE0A040;
const int _bark = 0xFF6A4428;
const int _leafD = 0xFF2E5A2A;
const int _leafL = 0xFF8CBF4A;
const int _hair = 0xFF2E4A26;
const double _pi = math.pi;

const HeroLook sylveLook = HeroLook(
  id: 'sylve',
  poses: [Pose.basic, Pose.slam, Pose.push, Pose.raise, Pose.push, Pose.sweep],
  headgearSlot: 'antler crown',
  heldSlot: 'sap staff',
  backSlot: 'leaf cloak',
  sizeClass: 'medium',
  primary: _moss,
  secondary: _amber,
  glow: 0x9BFF6A,
  ambient: Ambient.leaves,
  grip: Grip.staff,
  body: PartDef(Rect.fromLTRB(-18, -19, 15, 19), _body),
  back: PartDef(Rect.fromLTRB(-44, -24, 8, 24), _cloak),
  face: PartDef(Rect.fromLTRB(-20, -14, 19, 14), _face),
  headgear: PartDef(Rect.fromLTRB(-28, -34, 14, 34), _crown),
  weapon: PartDef(Rect.fromLTRB(-27, -12, 50, 12), _staff),
  lock: PartDef(Rect.fromLTRB(-28, -5, 4, 5), _lock),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 40,
  lockX: -4,
  lockY: 7,
  sleeve: 0xFF3E5E34,
  hand: 0xFF8A6A44,
  dangles: [
    Dangle(Anchor.weapon, 33, 5, 6,
        width: 0.8, cord: 0xFF4E8A3A, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _drop), beadGlow: 0xFFB040),
    Dangle(Anchor.head, -9, -15, 4,
        width: 0.6, cord: 0xFF4E8A3A, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _leafBead), phase: 1.3),
    Dangle(Anchor.head, -9, 15, 4,
        width: 0.6, cord: 0xFF4E8A3A, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _leafBead), phase: 2.6),
  ],
  glows: [
    GlowPt(Anchor.head, 13.2, -2.7, 2.6, 0xC8FF6A, a: 0.9, pulse: 0.12),
    GlowPt(Anchor.head, 13.2, 2.7, 2.6, 0xC8FF6A, a: 0.9, pulse: 0.12),
    GlowPt(Anchor.head, 6.8, 0, 4.5, 0xFFB040, a: 0.6),
    GlowPt(Anchor.weapon, 40, 0, 14, 0xFFB040, a: 0.5),
    GlowPt(Anchor.weapon, 40, 0, 4.5, 0xFFF0B0, a: 0.8, pulse: 0.1),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.4, 3), 0xFF4A3420, d: 1.6, h: 0.8);
  Cel.fill(c, Bk.leaf(1, 0, 0, 4, 2.2), _leafD);
}

void _cloak(Canvas c) {
  // base cloak, then shingled leaves from the hem forward
  final base = Path()
    ..moveTo(5, -12.5)
    ..quadraticBezierTo(-8, -17.5, -20, -15.5)
    ..quadraticBezierTo(-30, -9, -31, 0)
    ..quadraticBezierTo(-30, 9, -20, 15.5)
    ..quadraticBezierTo(-8, 17.5, 5, 12.5)
    ..close();
  Cel.part(c, base, 0xFF24401E, d: 3, h: 1);
  const cols = [_leafD, _moss, 0xFF4A7A34, _leafL];
  for (var row = 0; row < 3; row++) {
    final x = -26.0 + row * 8.0;
    final span = 9.5 + row * 2.0;
    final n = 3 + row;
    for (var i = 0; i < n; i++) {
      final yy = -span + (2 * span) * (i + 0.5) / n;
      final a = _pi + yy / span * 0.55;
      final col = cols[(row + i * 3) % 4];
      final p = Bk.leaf(x, yy, a, 14 - row * 0.8, 7.2);
      Cel.part(c, p, col, ow: 0.9, d: 1.8, h: 1.0);
      final ca = math.cos(a), sa = math.sin(a);
      Cel.seg(c, x + ca * 1.5, yy + sa * 1.5, x + ca * 11, yy + sa * 11, Cel.sh(col, 0.45), 0.55);
    }
  }
  // a few amber blossoms
  for (final p in const [
    [-24.0, -6.0],
    [-17.0, 8.0],
  ]) {
    for (var k = 0; k < 5; k++) {
      final a = k / 5 * _pi * 2;
      Cel.fill(c, Bk.circle(p[0] + math.cos(a) * 1.3, p[1] + math.sin(a) * 1.3, 1.0), 0xFFFFE0A0);
    }
    Cel.fill(c, Bk.circle(p[0], p[1], 0.8), _amber);
  }
}

void _body(Canvas c) {
  // seed pouches
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.oval(-5, s * 13.2, 3.2, 2.5), 0xFF6A4A2E, ow: 1.0, d: 1.2, h: 0.6);
    Cel.part(c, Bk.circle(-3.6, s * 13.2, 0.9), _amber, ow: 0.5, d: 0.4, h: 0.3);
  }
  final p = Bk.smooth([10, 0, 8, -11, 0, -13.8, -8, -12, -10.5, 0, -8, 12, 0, 13.8, 8, 11]);
  Cel.part(c, p, 0xFF4A6E34, d: 3.5, h: 1.8);
  // bark shoulder guards
  for (final s in const [-1.0, 1.0]) {
    final g = Bk.smooth([7, s * 9, 3, s * 14.5, -3, s * 15, -6, s * 10.5, 0, s * 8.5]);
    Cel.part(c, g, _bark, ow: 1.0, d: 1.8, h: 1.0);
    Cel.stroke(c, Bk.curve([4, s * 11, 0, s * 13, -3.5, s * 12]), Cel.sh(_bark, 0.5), 0.6);
    Cel.fill(c, Bk.leaf(-4, s * 14, _pi + s * 0.4, 5, 2.6), _leafL);
  }
  // vine wrap + sash of amber beads
  Cel.stroke(c, Bk.curve([8, -10, 2, -4, -4, 3, -9, 9]), kInk, 1.8);
  Cel.stroke(c, Bk.curve([8, -10, 2, -4, -4, 3, -9, 9]), 0xFF5E9A3A, 1.0);
  for (var i = 0; i < 4; i++) {
    final px = 6.0 - i * 4.4, py = -7.5 + i * 5.2;
    Cel.part(c, Bk.circle(px, py, 1.1), _amber, ow: 0.5, d: 0.5, h: 0.3);
  }
  // leafy collar behind the head
  for (var i = 0; i < 9; i++) {
    final a = _pi * 0.56 + i / 8 * _pi * 0.88;
    Cel.part(c, Bk.leaf(-1 + math.cos(a) * 8.2, math.sin(a) * 8.2, a, 6.5, 3.4), i.isEven ? _moss : _leafD,
        ow: 0.8, d: 1, h: 0.6);
  }
}

void _face(Canvas c) {
  // long leafy hair mass around the back of the head
  final hair = Path()
    ..moveTo(-1, -13)
    ..quadraticBezierTo(-14, -13.5, -18.5, -5)
    ..lineTo(-16.5, -2)
    ..lineTo(-19.5, 0)
    ..lineTo(-16.5, 2)
    ..lineTo(-18.5, 5)
    ..quadraticBezierTo(-14, 13.5, -1, 13)
    ..close();
  Cel.part(c, hair, _hair, d: 2.6, h: 1.4, hiC: 0xFF5E8A46);
  const skin = 0xFFD8C8A0;
  Cel.part(c, Bk.oval(10.5, 0, 6.1, 6.4), skin, d: 2, h: 1);
  // druid marks
  for (final s in const [-1.0, 1.0]) {
    Cel.emitLine(c, Bk.curve([12, s * 4.2, 9.5, s * 5.2, 7.5, s * 4.6]), 0xB8FF6A, 0.45);
  }
  Cel.fill(c, Bk.oval(16.2, 0, 1.2, 1.0), Cel.sh(skin, 0.3));
  // leaf fringe over the brow
  for (final yy in const [-4.0, 0.0, 4.0]) {
    Cel.part(c, Bk.leaf(5, yy, yy * 0.08, 8.4, 3.6), yy == 0 ? _leafL : _moss, ow: 0.8, d: 1.0, h: 0.6);
  }
}

void _lock(Canvas c) {
  final p = LK.taper([2, 0, -6, 0.8, -14, -0.6, -22, 0.6, -26, 0], 6, 1.6);
  Cel.part(c, p, _hair, ow: 1.0, d: 1.4, h: 0.8, hiC: 0xFF5E8A46);
  Cel.stroke(c, Bk.curve([0, -0.5, -10, 0.3, -20, -0.2]), Cel.hi(_hair, 0.3), 0.5);
  Cel.part(c, Bk.leaf(-12, 0, _pi - 0.5, 6, 3), _leafL, ow: 0.7, d: 0.8, h: 0.5);
  Cel.part(c, Bk.leaf(-19, 0, _pi + 0.6, 5, 2.6), _moss, ow: 0.7, d: 0.8, h: 0.5);
}

void _antler(Canvas c, double s) {
  // main beam from the circlet sweeping out and back, three tines
  const bone = 0xFFB89468;
  final beam = LK.taper([-1, s * 6.5, -2, s * 13, -6, s * 19.5, -12.5, s * 25, -21, s * 28.5], 5.6, 2.0);
  Cel.part(c, beam, bone, ow: 1.1, d: 1.6, h: 1.0, hiC: 0xFFF2E2BE);
  final t1 = LK.taper([-2.2, s * 13, 3.5, s * 16.5, 8.5, s * 17.5], 3.4, 1.2);
  final t2 = LK.taper([-6, s * 19.5, -2.5, s * 25.5, 0.5, s * 29.5], 3.2, 1.2);
  final t3 = LK.taper([-12.5, s * 25, -13, s * 30, -10.5, s * 32], 2.6, 1.0);
  for (final t in [t1, t2, t3]) {
    Cel.part(c, t, bone, ow: 1.0, d: 1.2, h: 0.7, hiC: 0xFFF2E2BE);
  }
  // small leaves + an amber drop caught in the beam
  Cel.part(c, Bk.leaf(-4, s * 16, _pi * 0.5 * s + 0.6, 5.2, 2.6), _leafL, ow: 0.7, d: 0.8, h: 0.5);
  Cel.part(c, Bk.leaf(-9, s * 21.5, -_pi * 0.5 * s + 2.4, 4.6, 2.4), _moss, ow: 0.7, d: 0.8, h: 0.5);
}

void _crown(Canvas c) {
  // hair top with a parting, then the woven circlet and the antlers
  final top = Bk.circle(-1.5, 0, 9.6);
  Cel.part(c, top, _hair, d: 3, h: 1.6, hiC: 0xFF6A9A50);
  for (final yy in const [-5.5, -2.0, 2.0, 5.5]) {
    Cel.stroke(c, Bk.curve([5, yy * 0.7, -2, yy, -9, yy * 0.95]), Cel.sh(_hair, 0.5), 0.6);
  }
  _antler(c, -1);
  _antler(c, 1);
  final ring = Bk.circle(-1, 0, 7.8);
  Cel.stroke(c, ring, kInk, 3.6);
  Cel.stroke(c, ring, _bark, 2.2);
  for (var i = 0; i < 12; i++) {
    final a = i / 12 * _pi * 2;
    Cel.seg(c, -1 + math.cos(a) * 6.9, math.sin(a) * 6.9, -1 + math.cos(a + 0.22) * 8.7, math.sin(a + 0.22) * 8.7,
        0xFFB08A5E, 0.5);
  }
  // white flowers on the circlet
  for (final a in const [1.0, -1.0, 2.4, -2.4]) {
    final fx = -1 + math.cos(a) * 7.8, fy = math.sin(a) * 7.8;
    for (var k = 0; k < 5; k++) {
      final b = k / 5 * _pi * 2;
      Cel.fill(c, Bk.circle(fx + math.cos(b) * 1.0, fy + math.sin(b) * 1.0, 0.8), 0xFFF4F0E0);
    }
    Cel.fill(c, Bk.circle(fx, fy, 0.55), _amber);
  }
  // amber seed at the front
  final gem = Path()
    ..moveTo(4.4, 0)
    ..lineTo(6.8, -2.4)
    ..lineTo(9.2, 0)
    ..lineTo(6.8, 2.4)
    ..close();
  Cel.part(c, gem, 0xFFFFA828, ow: 0.8, d: 1, h: 0.6, hiC: 0xFFFFE6A0);
  Cel.spec(c, 6.4, -0.9, 0.7, 0.4);
}

void _staff(Canvas c) {
  // gnarled shaft
  final sh = LK.taper([-24, 0.6, -14, -0.8, -4, 0.7, 6, -0.6, 16, 0.8, 26, -0.4, 33, 0], 3.8, 3.0);
  Cel.part(c, sh, _bark, d: 1.4, h: 0.8, hiC: 0xFFC8A070);
  for (final x in const [-17.0, -2.0, 13.0]) {
    Cel.part(c, Bk.oval(x, 0, 1.6, 2.4), Cel.sh(_bark, 0.2), ow: 0.6, d: 0.6, h: 0.4);
  }
  // spiral vine with leaves
  final vine = Path()..moveTo(-20, 1.8);
  for (var i = 0; i < 7; i++) {
    final x0 = -20.0 + i * 7.5;
    vine.quadraticBezierTo(x0 + 1.9, (i.isEven ? -3.2 : 3.2), x0 + 3.75, 0);
    vine.quadraticBezierTo(x0 + 5.6, (i.isEven ? 3.2 : -3.2), x0 + 7.5, i.isEven ? 1.8 : -1.8);
  }
  Cel.stroke(c, vine, kInk, 1.6);
  Cel.stroke(c, vine, 0xFF5E9A3A, 0.8);
  for (final p in const [
    [-12.0, -2.5, -2.2],
    [3.0, 2.5, 2.2],
    [19.0, -2.5, -2.0]
  ]) {
    Cel.part(c, Bk.leaf(p[0], p[1], p[2], 5.5, 2.6), _leafL, ow: 0.7, d: 0.8, h: 0.5);
  }
  // root cage around the amber crystal
  for (final s in const [-1.0, 1.0]) {
    final cl = LK.taper([31, s * 1.5, 35, s * 6.5, 41, s * 7.5, 46, s * 4.5, 47.5, s * 1.2], 2.4, 1.0);
    Cel.part(c, cl, _bark, ow: 0.9, d: 0.9, h: 0.5, hiC: 0xFFC8A070);
  }
  final gem = Path()
    ..moveTo(34.5, 0)
    ..lineTo(37.5, -4.8)
    ..lineTo(42.5, -4.8)
    ..lineTo(45.5, 0)
    ..lineTo(42.5, 4.8)
    ..lineTo(37.5, 4.8)
    ..close();
  Cel.part(c, gem, 0xFFFFA020, d: 2.2, h: 1.3, shC: 0xFFB0600A, hiC: 0xFFFFE6A0);
  Cel.seg(c, 34.5, 0, 45.5, 0, 0x66FFF0C0, 0.5);
  Cel.emit(c, Bk.circle(40, 0.6, 1.4), 0xFFF0B0, 1.4);
  Cel.spec(c, 38.6, -2.4, 1.4, 0.7, -0.5);
  // sap drip
  Cel.part(c, Bk.oval(36, 6.2, 0.9, 1.2), 0xFFFFB040, ow: 0.5, d: 0.3, h: 0.3);
}

void _drop(Canvas c) {
  final p = Path()
    ..moveTo(-2.2, 0)
    ..quadraticBezierTo(0, -1.8, 1.8, 0)
    ..quadraticBezierTo(0, 1.8, -2.2, 0)
    ..close();
  Cel.part(c, p, 0xFFFFA828, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFFFE6A0);
}

void _leafBead(Canvas c) => Cel.part(c, Bk.leaf(-2.4, 0, 0, 4.6, 2.4), _leafL, ow: 0.6, d: 0.6, h: 0.4);
