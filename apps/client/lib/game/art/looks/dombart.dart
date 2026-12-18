// Dombart: riveted copper skullcap with a verdigris band + white braided
// beard / a great bronze bell on a yoke pole / heavy round bronze shoulders,
// rope-coiled dark mantle. Size XL (the widest hero). Copper + verdigris.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_art.dart' show HeroVisual;
import '../hero_rig.dart';
import 'look_kit.dart';

const int _copper = 0xFFC06A3A;
const int _bronze = 0xFFB8862E;
const int _bronzeLt = 0xFFF0C878;
const int _verd = 0xFF6FD8B8;
const int _verdDk = 0xFF3E9A84;
const int _cloth = 0xFF3A2A24;
const int _rope = 0xFFD8C49A;
const int _beard = 0xFFF2ECE0;
const double _pi = math.pi;

const HeroLook dombartLook = HeroLook(
  id: 'dombart',
  poses: [Pose.basic, Pose.spin, Pose.charge, Pose.slam, Pose.spin, Pose.brace],
  headgearSlot: 'copper skullcap',
  heldSlot: 'great bell on a pole',
  backSlot: 'rope mantle',
  sizeClass: 'colossus',
  primary: _copper,
  secondary: _verd,
  glow: 0xFFC27A,
  ambient: Ambient.chimes,
  grip: Grip.hammer,
  scale: 1.2,
  body: PartDef(Rect.fromLTRB(-21, -25, 17, 25), _body),
  back: PartDef(Rect.fromLTRB(-38, -25, 7, 25), _mantle),
  face: PartDef(Rect.fromLTRB(2, -11, 30, 11), _beardPart),
  headgear: PartDef(Rect.fromLTRB(-15, -15, 16, 15), _cap),
  weapon: PartDef(Rect.fromLTRB(-18, -19, 53, 19), _bell),
  pad: PartDef(Rect.fromLTRB(-13, -13, 13, 13), _pad),
  boot: PartDef(Rect.fromLTRB(-8, -6, 8, 6), _boot),
  castX: 40,
  padY: 20,
  bootX: 2,
  bootY: 8.5,
  shoulderY: 19,
  armW: 6.6,
  sleeve: 0xFF5A3A2A,
  hand: 0xFF8A5A3A,
  handR: 1.35,
  live: _resonance,
  dangles: [
    Dangle(Anchor.weapon, 22, 0, 7, width: 1.2, cord: _rope, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _knot), phase: 0.4),
    Dangle(Anchor.body, -8, -17, 6, width: 1.3, cord: _rope, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _handBell), phase: 1.3),
    Dangle(Anchor.body, -8, 17, 6, width: 1.3, cord: _rope, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _handBell), phase: 2.6),
  ],
  glows: [
    GlowPt(Anchor.weapon, 40, 0, 13, 0xFFC27A, a: 0.35),
    GlowPt(Anchor.body, 2, 0, 6, 0x6FD8B8, a: 0.3),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 6, 4.2), 0xFF2E2220, d: 1.8, h: 0.9);
  Cel.part(c, Bk.oval(3, 0, 2.6, 3), _bronze, ow: 0.7, d: 0.9, h: 0.5, hiC: _bronzeLt);
}

void _mantle(Canvas c) {
  // short heavy mantle, scalloped hem, a thick rope coiled across it
  final p = Path()
    ..moveTo(5, -17)
    ..quadraticBezierTo(-10, -23, -22, -19)
    ..quadraticBezierTo(-29, -15, -27, -9)
    ..quadraticBezierTo(-33, -5, -30, 0)
    ..quadraticBezierTo(-33, 5, -27, 9)
    ..quadraticBezierTo(-29, 15, -22, 19)
    ..quadraticBezierTo(-10, 23, 5, 17)
    ..close();
  Cel.part(c, p, _cloth, d: 3.8, h: 1.6, hiC: 0xFF6A4E40);
  c.save();
  c.clipPath(p);
  Cel.stroke(c, p, _verdDk, 2.6);
  c.restore();
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-2, s * 9, -12, s * 12, -24, s * 9]), 0xFF241A16, 1.0);
  }
  // rope coil
  for (var i = 0; i < 3; i++) {
    final x = -9.0 - i * 5.5;
    final r = Bk.curve([x, -15 + i * 1.5, x - 3, 0, x, 15 - i * 1.5]);
    Cel.stroke(c, r, kInk, 3.4);
    Cel.stroke(c, r, _rope, 2.2);
    LK.dashes(c, r, 0xFF9A8458, 0.7, 1.2, 1.6);
  }
}

void _body(Canvas c) {
  // barrel torso: dark tunic under a riveted bronze breastplate, verdigris
  // streaks, a wide rope belt
  final p = Bk.smooth([12, 0, 9.5, -16, -1, -21, -10, -17, -13, 0, -10, 17, -1, 21, 9.5, 16]);
  Cel.part(c, p, 0xFF4A3830, d: 4, h: 1.8, hiC: 0xFF8A6A58);
  final plate = Bk.smooth([11, 0, 8.5, -11, 1, -14, -5, -10.5, -6.5, 0, -5, 10.5, 1, 14, 8.5, 11]);
  Cel.part(c, plate, _bronze, ow: 1.1, d: 3, h: 1.6, hiC: _bronzeLt);
  c.save();
  c.clipPath(plate);
  // verdigris runs down from the collar
  for (final y in const [-8.0, -2.5, 4.0, 9.0]) {
    Cel.fill(c, LK.taper([10, y, 4, y + 0.6, -3, y + 0.2], 2.6, 0.6), 0xCC6FD8B8);
  }
  Cel.stroke(c, plate, 0xFF7A5418, 1.6);
  c.restore();
  for (var i = 0; i < 6; i++) {
    final a = -1.2 + i * 0.48;
    LK.stud(c, 2.5 + math.cos(a) * 7.2, math.sin(a) * 11.5, 0.9, _bronzeLt);
  }
  // rope belt at the back of the waist
  final belt = Bk.curve([-9, -16, -12, 0, -9, 16]);
  Cel.stroke(c, belt, kInk, 4.6);
  Cel.stroke(c, belt, _rope, 3.2);
  LK.dashes(c, belt, 0xFF9A8458, 0.8, 1.3, 1.8);
}

void _pad(Canvas c) {
  // round bronze shoulder: a half bell with a verdigris rim and a boss
  final o = Bk.circle(0, 0, 9.6);
  Cel.part(c, o, _bronze, d: 3.2, h: 1.8, hiC: _bronzeLt);
  Cel.stroke(c, Bk.circle(0, 0, 7.8), _verdDk, 1.5);
  Cel.stroke(c, Bk.circle(0, 0, 5.2), 0xFF7A5418, 0.7);
  Cel.part(c, Bk.circle(0, 0, 2.6), _copper, ow: 0.7, d: 0.9, h: 0.6, hiC: 0xFFFFC090);
  Cel.spec(c, -2.6, -5.4, 2.6, 1.0, 0.4);
}

void _beardPart(Canvas c) {
  // weathered face, heavy brow, a broad white beard in three braids
  Cel.part(c, Bk.oval(9.5, 0, 6.6, 7.6), 0xFFB07A58, ow: 1.0, d: 1.8, h: 0.9, hiC: 0xFFE8B890);
  for (final s in const [-1.0, 1.0]) {
    Cel.fill(c, Bk.oval(12.4, s * 3.1, 1.3, 0.9), 0xFF1A1210);
    Cel.seg(c, 13.6, s * 1.4, 13.2, s * 5.2, 0xFFE8E0D0, 1.3);
  }
  final b = Bk.smooth([27, 0, 23, -6.5, 16, -8, 13.5, 0, 16, 8, 23, 6.5]);
  Cel.part(c, b, _beard, ow: 1.1, d: 1.6, h: 0.9, hiC: 0xFFFFFFFF);
  for (final y in const [-4.2, 0.0, 4.2]) {
    Cel.stroke(c, Bk.curve([15.5, y, 20, y * 1.05, 25.5, y * 0.5]), 0xFFB8AE9E, 0.6);
  }
  for (final y in const [-3.4, 0.0, 3.4]) {
    Cel.part(c, Bk.oval(24.6, y * 0.75, 1.3, 1.1), _verd, ow: 0.5, d: 0.4, h: 0.3);
  }
}

void _cap(Canvas c) {
  // copper skullcap: riveted crown seams, verdigris brow band, bell knob
  final h = Bk.circle(0, 0, 12);
  Cel.part(c, h, _copper, d: 4, h: 2.2, hiC: 0xFFFFC090);
  c.save();
  c.clipPath(h);
  for (final a in const [-1.05, 0.0, 1.05]) {
    final ca = math.cos(a + _pi), sa = math.sin(a + _pi);
    Cel.seg(c, 0, 0, ca * 13, sa * 13, 0xFF7A3A1A, 0.9);
  }
  final band = Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 10.6), -1.25, 2.5);
  Cel.stroke(c, band, kInk, 3.6);
  Cel.stroke(c, band, _verdDk, 2.4);
  Cel.stroke(c, band, _verd, 0.9);
  c.restore();
  for (var i = 0; i < 7; i++) {
    final a = _pi * 0.5 + i * _pi / 6;
    LK.stud(c, math.cos(a) * 8.6, math.sin(a) * 8.6, 0.85, 0xFFFFD0A0);
  }
  // knob (a little bell crown)
  Cel.part(c, Bk.circle(-1, 0, 3.2), _bronze, ow: 0.9, d: 1.0, h: 0.7, hiC: _bronzeLt);
  Cel.part(c, Bk.circle(-1, 0, 1.3), _verd, ow: 0.5, d: 0.4, h: 0.3);
  Cel.spec(c, -3.5, -6.6, 3.2, 1.2, 0.35);
}

void _bell(Canvas c) {
  // oak yoke pole -14..26, then the bell lying mouth-forward: crown, waist,
  // flared lip, verdigris bands, the clapper showing in the mouth
  const wood = 0xFF5A3A22;
  Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-14, -2.3, 27, 2.3, const Radius.circular(2))), wood, d: 1.6, h: 0.9);
  for (var i = 0; i < 5; i++) {
    final xx = -6.0 + i * 2.8;
    Cel.seg(c, xx, -2.4, xx + 2, 2.4, _rope, 0.9);
  }
  for (final bx in const [-12.0, 10.0]) {
    Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.3, -2.9, bx + 1.3, 2.9)), _bronze, ow: 0.8, d: 0.8, h: 0.5);
  }
  Cel.part(c, Bk.poly([-14, -2.8, -17.5, 0, -14, 2.8]), _bronze, ow: 0.9, d: 0.8, h: 0.5);
  // yoke crown
  Cel.part(c, Path()..addRRect(RRect.fromLTRBR(22, -5.5, 28, 5.5, const Radius.circular(2))), 0xFF7A5418,
      ow: 1.0, d: 1.2, h: 0.7);
  final body = Path()
    ..moveTo(27, -7.5)
    ..quadraticBezierTo(34, -9.5, 39, -11.5)
    ..quadraticBezierTo(44, -13.5, 48, -17.5)
    ..lineTo(50.5, -15)
    ..quadraticBezierTo(52, 0, 50.5, 15)
    ..lineTo(48, 17.5)
    ..quadraticBezierTo(44, 13.5, 39, 11.5)
    ..quadraticBezierTo(34, 9.5, 27, 7.5)
    ..close();
  Cel.part(c, body, _bronze, d: 4.4, h: 2.4, hiC: _bronzeLt);
  c.save();
  c.clipPath(body);
  for (final x in const [31.0, 41.0]) {
    final band = Bk.curve([x, -18, x + 1.6, 0, x, 18]);
    Cel.stroke(c, band, 0xFF2A1E10, 3.2);
    Cel.stroke(c, band, _verdDk, 2.2);
    Cel.stroke(c, band, _verd, 0.8);
  }
  // patina streaks
  final rng = ArtRng(21);
  for (var i = 0; i < 7; i++) {
    final y = -12 + rng.next() * 24, x = 33 + rng.next() * 10;
    Cel.fill(c, Bk.oval(x, y, 2.4 + rng.next() * 2, 0.8), 0x886FD8B8);
  }
  c.restore();
  // dark mouth + clapper
  final mouth = Bk.oval(49.6, 0, 2.2, 13.6);
  Cel.part(c, mouth, 0xFF2A1A10, ow: 0.9, d: 0.8, h: 0.4);
  Cel.part(c, Bk.circle(50.2, 2.5, 2.6), 0xFF8A8A90, ow: 0.8, d: 0.9, h: 0.6, hiC: 0xFFE8E8F0);
  Cel.emitLine(c, Bk.curve([36, -5, 37.5, 0, 36, 5]), 0xFFC27A, 0.9);
  Cel.spec(c, 36, -8.6, 5.5, 1.0, -0.28);
}

void _knot(Canvas c) {
  Cel.part(c, Bk.circle(0, 0, 2.2), _rope, ow: 0.6, d: 0.6, h: 0.4);
  Cel.seg(c, -1.4, -1.4, 1.4, 1.4, 0xFF9A8458, 0.6);
}

void _handBell(Canvas c) {
  Cel.part(c, Bk.poly([-1.6, -1.2, 1.2, -2.4, 2.2, 0, 1.2, 2.4, -1.6, 1.2]), _bronze, ow: 0.6, d: 0.6, h: 0.4, hiC: _bronzeLt);
  Cel.fill(c, Bk.circle(1.6, 0, 0.7), _verd);
}

// Résonance (HeroVisual.runes 0..5): sound rings pulsing out of the bell and
// one verdigris pip per stack around the shoulders.
void _resonance(Canvas c, HeroVisual v, int stage) {
  final n = v.runes;
  if (n <= 0 || stage != 1) return;
  for (var i = 0; i < n; i++) {
    final a = v.time * 1.6 + i * _pi * 2 / math.max(n, 1);
    Fx.glow(c, math.cos(a) * 25, math.sin(a) * 25, 3.2, 0x6FD8B8, 0.85);
    Fx.glow(c, math.cos(a) * 25, math.sin(a) * 25, 1.2, 0xFFFFFF, 0.9);
  }
  final u = (v.time * 1.4) % 1.0;
  final p = Paint()
    ..style = PaintingStyle.stroke
    ..blendMode = BlendMode.plus
    ..strokeWidth = 1.4
    ..color = Color.fromRGBO(255, 194, 122, (1 - u) * 0.12 * n);
  c.drawCircle(Offset.zero, 18 + u * 20, p);
}
