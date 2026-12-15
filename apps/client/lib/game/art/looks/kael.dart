// Kael: feathered cowl with a three-feather crest / longbow + star arrow /
// quiver and feathered mantle on the back. Size M. Forest teal + gold.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _teal = 0xFF1E7A72;
const int _gold = 0xFFE8C060;
const int _leather = 0xFF6A4A2E;
const int _cloak = 0xFF175A56;
const int _feat = 0xFF2A8C80;
const double _pi = math.pi;

const HeroLook kaelLook = HeroLook(
  id: 'kael',
  poses: [Pose.basic, Pose.volley, Pose.crouch, Pose.raise, Pose.throwFlick, Pose.throwFlick],
  headgearSlot: 'feathered cowl',
  heldSlot: 'longbow',
  backSlot: 'quiver + feathers',
  sizeClass: 'medium',
  primary: _teal,
  secondary: _gold,
  glow: 0xFFD45C,
  ambient: Ambient.stars,
  grip: Grip.bow,
  body: PartDef(Rect.fromLTRB(-18, -18, 15, 18), _body),
  back: PartDef(Rect.fromLTRB(-36, -22, 12, 26), _back),
  face: PartDef(Rect.fromLTRB(-8, -9, 18, 9), _face),
  headgear: PartDef(Rect.fromLTRB(-18, -22, 16, 22), _cowl),
  headTip: PartDef(Rect.fromLTRB(-24, -9, 3, 9), _crest),
  weapon: PartDef(Rect.fromLTRB(-10, -33, 7, 33), _bow),
  aux: PartDef(Rect.fromLTRB(-3, -4, 35, 4), _arrow),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 7,
  headTipX: -9,
  shoulderY: 11.5,
  sleeve: _cloak,
  hand: _leather,
  dangles: [
    Dangle(Anchor.weapon, -1, 4, 5,
        width: 0.6, cord: _gold, bead: PartDef(Rect.fromLTRB(-4, -3, 4, 3), _featherBead), phase: 0.8),
    Dangle(Anchor.body, -8, 12.5, 4.5, width: 1.0, cord: 0xFF8A6A44, phase: 2.2),
  ],
  glows: [
    GlowPt(Anchor.head, 12.4, -2.6, 2.4, 0xFFE6A8, a: 0.9, pulse: 0.1),
    GlowPt(Anchor.head, 12.4, 2.6, 2.4, 0xFFE6A8, a: 0.9, pulse: 0.1),
    GlowPt(Anchor.weapon, 1.6, 0, 5, 0xFFD45C, a: 0.6),
    GlowPt(Anchor.body, 2.5, -2.5, 3.5, 0xFFD45C, a: 0.5),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.4, 3), 0xFF3E2A1C, d: 1.6, h: 0.8);
  Cel.seg(c, 0.5, -2.6, 0.5, 2.6, _gold, 0.5);
}

void _back(Canvas c) {
  // feather fringe at the hem, then the smooth mantle over it
  for (var i = 0; i < 7; i++) {
    final yy = -13.0 + i * 26 / 6;
    final a = _pi + yy / 13 * 0.55;
    LK.feather(c, -19 + (yy.abs() * 0.18), yy, a, 11, 4.2, i.isEven ? _feat : 0xFFF0EAD8, _gold);
  }
  final m2 = Path()
    ..moveTo(5, -12.5)
    ..quadraticBezierTo(-6, -16.5, -16, -14.5)
    ..quadraticBezierTo(-22, -7, -22, 0)
    ..quadraticBezierTo(-22, 7, -16, 14.5)
    ..quadraticBezierTo(-6, 16.5, 5, 12.5)
    ..close();
  Cel.part(c, m2, _cloak, d: 3, h: 1.6, hiC: 0xFF4AA89A);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-2, s * 8, -10, s * 10, -18, s * 9]), Cel.sh(_cloak, 0.55), 0.9);
  }
  c.save();
  c.clipPath(m2);
  Cel.stroke(c, m2, _gold, 1.4);
  c.restore();
  // quiver lying across the back: hip (back left) -> right shoulder
  final q = LK.rpoly(-16, -9, 0.95, [0, -3.4, 27, -3.8, 27, 3.8, 0, 3.4]);
  Cel.part(c, q, _leather, d: 1.8, h: 1.0, hiC: 0xFFC8A070);
  final ca = math.cos(0.95), sa = math.sin(0.95);
  for (final k in const [3.0, 13.0, 24.0]) {
    final b = LK.rpoly(-16 + ca * k, -9 + sa * k, 0.95, [-1, -4.1, 1, -4.1, 1, 4.1, -1, 4.1]);
    Cel.part(c, b, _gold, ow: 0.6, d: 0.6, h: 0.4);
  }
  // fletchings sticking out past the shoulder
  final ex = -16 + ca * 27, ey = -9 + sa * 27;
  for (var i = -1; i <= 2; i++) {
    final a = 0.95 + i * 0.16;
    final fx = ex + math.cos(a + _pi / 2) * i * 1.6, fy = ey + math.sin(a + _pi / 2) * i * 1.6;
    LK.feather(c, fx, fy, a, 8.5, 3.0, i.isEven ? 0xFFF0EAD8 : _feat, i == 0 ? 0xFFE84A3A : _gold, ow: 0.7);
  }
}

void _body(Canvas c) {
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.oval(-5, s * 13.3, 3.1, 2.5), _leather, ow: 1.0, d: 1.2, h: 0.6);
  }
  final p = Bk.smooth([10, 0, 8, -11, 0, -14, -8, -12, -10.5, 0, -8, 12, 0, 14, 8, 11]);
  Cel.part(c, p, 0xFF3E5E52, d: 3.5, h: 1.8);
  // leather jerkin panels
  final j = Bk.smooth([9, 0, 6, -8.5, -2, -10.5, -8.5, -7, -9.5, 0, -8.5, 7, -2, 10.5, 6, 8.5]);
  Cel.part(c, j, _leather, ow: 1.0, d: 2.2, h: 1.2, hiC: 0xFFC8A070);
  LK.dashes(c, Bk.oval(-0.5, 0, 7, 8.6), 0xFFB08A5E, 0.45);
  // quiver strap (left shoulder -> right hip) + gold star buckle
  final st = Path()
    ..moveTo(8, -11)
    ..lineTo(-8, 12);
  Cel.stroke(c, st, kInk, 3.2);
  Cel.stroke(c, st, 0xFF4A3220, 2.0);
  final star = Bk.star(2.5, -2.5, 2.6, 1.1);
  Cel.part(c, star, _gold, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFFFF0C0);
  // feather collar behind the head
  for (var i = 0; i < 9; i++) {
    final a = _pi * 0.56 + i / 8 * _pi * 0.88;
    LK.feather(c, -1 + math.cos(a) * 7.2, math.sin(a) * 7.2, a, 6.5, 3.2, i.isEven ? _feat : _cloak, _gold, ow: 0.7);
  }
}

void _face(Canvas c) {
  const skin = 0xFFE6B68E;
  Cel.part(c, Bk.oval(10.5, 0, 5.8, 6.0), skin, d: 2, h: 1);
  Cel.fill(c, Bk.oval(15.8, 0, 1.2, 1.0), Cel.sh(skin, 0.3));
  // short stubble jaw line + brow shadow from the cowl
  Cel.stroke(c, Bk.curve([12.5, -5, 15.5, 0, 12.5, 5]), 0xFF6A4A30, 0.6);
  Cel.fill(c, Bk.oval(7.5, 0, 2.6, 5.6), 0x55100A06);
}

void _cowl(Canvas c) {
  // rounded hood covered in feather scales, opening at the front
  final h = Path()
    ..moveTo(12.5, -7)
    ..quadraticBezierTo(8, -12.2, -1, -11.8)
    ..quadraticBezierTo(-11, -10.6, -12.5, 0)
    ..quadraticBezierTo(-11, 10.6, -1, 11.8)
    ..quadraticBezierTo(8, 12.2, 12.5, 7)
    ..quadraticBezierTo(10.5, 0, 12.5, -7)
    ..close();
  Cel.part(c, h, _teal, d: 3.2, h: 1.8, hiC: 0xFF6AC8B8);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([9, s * 8, 2, s * 8.5, -6, s * 6.5, -11, s * 2]), Cel.sh(_teal, 0.55), 0.8);
  }
  LK.dashes(c, Bk.curve([8, -10.3, -2, -10.8, -10, -6]), 0xFF8ADCCB, 0.45);
  // wing-like feathers sweeping back from the temples (hawk cowl)
  for (final s in const [-1.0, 1.0]) {
    LK.feather(c, 4, s * 8.5, _pi + s * 0.62, 13, 4.4, 0xFFF0EAD8, _gold, ow: 0.9);
    LK.feather(c, 1, s * 9.5, _pi + s * 0.42, 14, 4.8, _feat, _gold, ow: 0.9);
    LK.feather(c, -3, s * 8.5, _pi + s * 0.22, 13, 4.4, 0xFF237A70, _gold, ow: 0.9);
  }
  // gold trim on the opening
  final rim = Bk.curve([12.5, -7, 10.7, -3, 10.4, 0, 10.7, 3, 12.5, 7]);
  Cel.stroke(c, rim, kInk, 2.4);
  Cel.stroke(c, rim, _gold, 1.1);
  Cel.spec(c, 3, -8.4, 2.6, 0.9, 0.15, 0x77FFFFFF);
}

void _crest(Canvas c) {
  for (final a in const [-0.3, 0.3, 0.0]) {
    LK.feather(c, 1, a * 3, _pi + a, a == 0 ? 22 : 17, 4.8, a == 0 ? _gold : _feat, a == 0 ? 0xFFFFF0C0 : _gold);
  }
}

void _bow(Canvas c) {
  // limbs along y: grip at the origin, sweeping back, recurved tips
  for (final s in const [-1.0, 1.0]) {
    final limb = LK.taper([0, s * 2, -1.5, s * 9, -3.6, s * 17, -5.4, s * 24, -5.6, s * 28.5, -3.6, s * 31.5], 3.4, 1.6);
    Cel.part(c, limb, 0xFF5A3A22, ow: 1.0, d: 1.0, h: 0.6, hiC: 0xFFC89A60);
    Cel.stroke(c, Bk.curve([-0.6, s * 5, -2.6, s * 14, -4.6, s * 22]), _gold, 0.6);
    Cel.part(c, Bk.circle(-5.5, s * 28.5, 1.2), _gold, ow: 0.5, d: 0.5, h: 0.3);
  }
  final grip = Path()..addRRect(RRect.fromLTRBR(-2.2, -4, 2.2, 4, const Radius.circular(1.6)));
  Cel.part(c, grip, 0xFF3E2A1C, ow: 0.8, d: 0.8, h: 0.4);
  for (var i = 0; i < 4; i++) {
    Cel.seg(c, -2.2, -3 + i * 2, 2.2, -2 + i * 2, 0xFF8A6A44, 0.5);
  }
  final star = Bk.star(2.2, 0, 2.6, 1.1, 0);
  Cel.part(c, star, 0xFFFFE08A, ow: 0.6, d: 0.5, h: 0.4, hiC: 0xFFFFFFFF);
}

void _arrow(Canvas c) {
  Cel.stroke(c, Bk.poly([0, 0, 28, 0], close: false), kInk, 2.2);
  Cel.stroke(c, Bk.poly([0, 0, 28, 0], close: false), 0xFFD8C098, 1.0);
  for (final s in const [-1.0, 1.0]) {
    final f = Path()
      ..moveTo(0.5, 0)
      ..lineTo(6.5, 0)
      ..lineTo(2.5, s * 2.8)
      ..lineTo(-1.5, s * 2.6)
      ..close();
    Cel.part(c, f, _feat, ow: 0.6, d: 0.5, h: 0.3);
  }
  final head = Path()
    ..moveTo(27, -2)
    ..lineTo(33.5, 0)
    ..lineTo(27, 2)
    ..lineTo(28, 0)
    ..close();
  Cel.part(c, head, 0xFFFFF0C0, ow: 0.6, d: 0.6, h: 0.3, hiC: 0xFFFFFFFF);
}

void _featherBead(Canvas c) => LK.feather(c, -3.2, 0, 0, 6.4, 2.6, _feat, _gold, ow: 0.6);
