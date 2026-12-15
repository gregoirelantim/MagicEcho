// Glacius: visored great helm with an ice crest / floating ice orb + open
// gauntlet / ice-crystal spikes on the back. Size L. Ice cyan + silver.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _ice = 0xFF8FE0F5;
const int _silver = 0xFFB8C6D4;
const int _steel = 0xFF7A8EA4;
const int _navy = 0xFF22344E;
const double _pi = math.pi;

const HeroLook glaciusLook = HeroLook(
  id: 'glacius',
  poses: [Pose.basic, Pose.slam, Pose.push, Pose.raise, Pose.push, Pose.throwFlick],
  headgearSlot: 'visored great helm + ice crest',
  heldSlot: 'ice orb + gauntlet',
  backSlot: 'ice-crystal spikes',
  sizeClass: 'large',
  primary: _ice,
  secondary: _silver,
  glow: 0x7FE3FF,
  ambient: Ambient.frost,
  grip: Grip.orb,
  scale: 1.04,
  body: PartDef(Rect.fromLTRB(-20, -21, 17, 21), _body),
  back: PartDef(Rect.fromLTRB(-46, -30, 8, 30), _back),
  face: PartDef(Rect.fromLTRB(-14, -14, 14, 14), _coif),
  headgear: PartDef(Rect.fromLTRB(-27, -14, 19, 14), _helm),
  weapon: PartDef(Rect.fromLTRB(-10, -10, 10, 10), _orb),
  aux: PartDef(Rect.fromLTRB(-8, -8, 12, 8), _gauntlet),
  pad: PartDef(Rect.fromLTRB(-16, -20, 16, 16), _pad),
  boot: PartDef(Rect.fromLTRB(-7, -6, 7, 6), _boot),
  castX: 0,
  padX: 0.5,
  padY: 17,
  bootX: 3,
  bootY: 6.5,
  shoulderY: 13,
  armW: 5.4,
  sleeve: 0xFF54667C,
  hand: _silver,
  handR: 1.3,
  dangles: [
    Dangle(Anchor.body, -9, -13.5, 4.5,
        width: 0.8, cord: 0xFF9AAABB, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _shardBead), beadGlow: 0x7FE3FF),
    Dangle(Anchor.body, -9, 13.5, 4.5,
        width: 0.8,
        cord: 0xFF9AAABB,
        bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _shardBead),
        beadGlow: 0x7FE3FF,
        phase: 1.7),
  ],
  glows: [
    GlowPt(Anchor.head, 12.4, -3.0, 2.8, 0x9FF0FF, a: 0.95, pulse: 0.12),
    GlowPt(Anchor.head, 12.4, 3.0, 2.8, 0x9FF0FF, a: 0.95, pulse: 0.12),
    GlowPt(Anchor.head, -9, 0, 7, 0x7FE3FF, a: 0.3),
    GlowPt(Anchor.back, -20, 0, 10, 0x7FE3FF, a: 0.28),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 5.4, 3.8), 0xFF3A4A5E, d: 1.8, h: 0.9);
  Cel.part(c, Bk.oval(2.6, 0, 2.6, 3.0), _silver, ow: 0.8, d: 1, h: 0.6);
  Cel.spec(c, 3.2, -1.1, 0.9, 0.4);
}

void _back(Canvas c) {
  // short navy cape with a frosted hem
  final cape = Path()
    ..moveTo(5, -15)
    ..quadraticBezierTo(-8, -20, -20, -17.5)
    ..quadraticBezierTo(-28, -9, -27, 0)
    ..quadraticBezierTo(-28, 9, -20, 17.5)
    ..quadraticBezierTo(-8, 20, 5, 15)
    ..close();
  Cel.part(c, cape, _navy, d: 3.6, h: 1.6);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-3, s * 9, -13, s * 12, -22, s * 11]), Cel.sh(_navy, 0.6), 1.0);
  }
  c.save();
  c.clipPath(cape);
  Cel.stroke(c, cape, 0xFFC8EEFF, 2.0);
  c.restore();
  for (var i = 0; i < 14; i++) {
    final a = _pi * 0.62 + i / 13 * _pi * 0.76;
    final px = -2 + math.cos(a) * 22.5, py = math.sin(a) * 17;
    Cel.fill(c, Bk.circle(px, py, 0.55 + (i % 3) * 0.25), 0xFFE8FAFF);
  }
  // the crystal spike fan (small first, the long central one on top)
  const sp = [
    [-13.0, -8.0, _pi + 0.72, 15.0, 5.0],
    [-13.0, 8.0, _pi - 0.72, 15.0, 5.0],
    [-6.0, -10.5, _pi + 1.0, 21.0, 6.5],
    [-6.0, 10.5, _pi - 1.0, 21.0, 6.5],
    [-8.5, -5.0, _pi + 0.42, 28.0, 7.5],
    [-8.5, 5.0, _pi - 0.42, 28.0, 7.5],
    [-10.0, 0.0, _pi, 34.0, 8.5],
  ];
  for (final s in sp) {
    LK.crystal(c, s[0], s[1], s[2], s[3], s[4]);
  }
  // frost cluster at the roots
  for (final p in const [
    [-9.0, -2.5, 2.2],
    [-11.0, 3.0, 1.8],
    [-7.0, 7.5, 1.5],
    [-7.5, -8.0, 1.6]
  ]) {
    Cel.part(c, Bk.circle(p[0], p[1], p[2]), 0xFFE6F8FF, ow: 0.6, d: 0.8, h: 0.4);
  }
}

void _body(Canvas c) {
  // belt pouches
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.oval(-6, s * 15.5, 3.2, 2.6), 0xFF3A4A5E, ow: 1.0, d: 1.2, h: 0.6);
    LK.stud(c, -4.6, s * 15.5, 0.8, _silver);
  }
  final torso = Bk.smooth([13, 0, 10, -14.5, 0, -17.8, -11, -15.5, -14.5, 0, -11, 15.5, 0, 17.8, 10, 14.5]);
  Cel.part(c, torso, 0xFF98AABD, d: 4.2, h: 2.2, hiC: 0xFFE8F4FC);
  // diagonal navy surcoat sash with silver trim
  c.save();
  c.clipPath(torso);
  final sash = Path()
    ..moveTo(9, -16)
    ..lineTo(14, -11)
    ..lineTo(-7, 18)
    ..lineTo(-12, 13)
    ..close();
  Cel.part(c, sash, _navy, ow: 0.8, d: 1.6, h: 0.8);
  Cel.stroke(c, Bk.poly([9, -16, -12, 13], close: false), _silver, 0.7);
  Cel.stroke(c, Bk.poly([14, -11, -7, 18], close: false), _silver, 0.7);
  // back plate lames
  for (final k in const [-4.5, -8.5]) {
    final arc = Path()..addArc(Rect.fromCircle(center: Offset(k + 6, 0), radius: 14), _pi * 0.62, _pi * 0.76);
    Cel.stroke(c, arc, kInk, 1.6);
    Cel.stroke(c, arc.shift(const Offset(0.4, -0.5)), 0xFFD8E6F2, 0.6);
  }
  c.restore();
  // frost rime on the shoulders
  for (final p in const [
    [6.0, -13.0],
    [3.0, -15.5],
    [-1.0, -16.5],
    [6.0, 13.0],
    [3.0, 15.5]
  ]) {
    Cel.fill(c, Bk.circle(p[0], p[1], 0.9), 0xFFEAFAFF);
  }
  // gorget collar behind the head
  final col = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 11), _pi * 0.55, _pi * 0.9);
  Cel.stroke(c, col, kInk, 5.6);
  Cel.stroke(c, col, 0xFF5E7088, 3.8);
  Cel.stroke(c, col, 0xFFC8EEFF, 0.8);
}

void _coif(Canvas c) {
  final r = Bk.circle(0, 0, 11.2);
  Cel.part(c, r, 0xFF5A6A7E, d: 2.2, h: 1.1);
  for (var i = 0; i < 20; i++) {
    final a = i / 20 * _pi * 2;
    Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset(math.cos(a) * 9.6, math.sin(a) * 9.6), radius: 1.1), a - 1.4, 2.8),
        0xFF3A4656, 0.5);
  }
}

void _helm(Canvas c) {
  // great helm dome (slightly long front to back)
  final hm = Bk.smooth([13.5, 0, 11, -8.6, 2, -10.6, -7.5, -9.6, -11.5, 0, -7.5, 9.6, 2, 10.6, 11, 8.6]);
  Cel.part(c, hm, _silver, d: 3.8, h: 2.2, hiC: 0xFFF2FAFF);
  c.save();
  c.clipPath(hm);
  // visor plate at the front with the eye slit + breathing holes
  final vis = Path()..addRRect(RRect.fromLTRBR(8, -9, 16, 9, const Radius.circular(3)));
  Cel.part(c, vis, _steel, ow: 1.0, d: 1.6, h: 0.9, hiC: 0xFFD8E6F2);
  Cel.stroke(c, Bk.poly([12.4, -6.2, 12.4, -0.9], close: false), kInk, 1.8);
  Cel.stroke(c, Bk.poly([12.4, 0.9, 12.4, 6.2], close: false), kInk, 1.8);
  Cel.emitLine(c, Bk.poly([12.4, -5.6, 12.4, -1.3], close: false), 0x9FF0FF, 0.7);
  Cel.emitLine(c, Bk.poly([12.4, 1.3, 12.4, 5.6], close: false), 0x9FF0FF, 0.7);
  for (final yy in const [-4.0, -2.0, 2.0, 4.0]) {
    Cel.fill(c, Bk.circle(14.6, yy, 0.45), kInk);
  }
  // rim band + rivets
  final band = Path()..addArc(Rect.fromCenter(center: const Offset(1, 0), width: 22, height: 19.5), _pi * 0.6, _pi * 0.8);
  Cel.stroke(c, band, kInk, 2.4);
  Cel.stroke(c, band, 0xFF8EA2B8, 1.2);
  c.restore();
  for (var i = 0; i < 6; i++) {
    final a = _pi * 0.66 + i / 5 * _pi * 0.68;
    LK.stud(c, 1 + math.cos(a) * 10.6, math.sin(a) * 9.4, 0.7, 0xFFE6F2FA);
  }
  Cel.spec(c, 1, -6, 3.2, 1.2, 0.2);
  // ice crest: a fin of shards along the centre line, sweeping back
  LK.crystal(c, -4, 0, _pi + 0.32, 16, 5.0);
  LK.crystal(c, -4, 0, _pi - 0.32, 16, 5.0);
  LK.crystal(c, 2, 0, _pi, 25, 6.0);
  LK.crystal(c, 6, 0, _pi, 11, 4.4, glow: false);
  Cel.part(c, Bk.circle(6.5, 0, 1.6), 0xFFE6F8FF, ow: 0.6, d: 0.6, h: 0.4);
}

void _pad(Canvas c) {
  // layered ice-steel pauldron (outer side = -y), crystals growing outward
  LK.crystal(c, -2, -9, -_pi / 2 - 0.5, 10, 4.2);
  LK.crystal(c, 3, -9.5, -_pi / 2 - 0.15, 8, 3.6);
  LK.crystal(c, -6, -7, -_pi / 2 - 0.95, 7, 3.2, glow: false);
  final p = Bk.smooth([11, -1, 9, -9.5, 0, -12.5, -9, -9.5, -11, -1, 0, 2.5]);
  Cel.part(c, p, 0xFFA6B8CA, d: 3.6, h: 2.0, hiC: 0xFFF0F8FF);
  c.save();
  c.clipPath(p);
  for (final k in const [-3.5, -7.0]) {
    final l = Bk.curve([11, k + 2, 0, k - 1.5, -11, k + 2]);
    Cel.stroke(c, l, kInk, 1.6);
    Cel.stroke(c, l.shift(const Offset(0, 0.9)), 0xFFE6F2FA, 0.6);
  }
  Cel.stroke(c, p, _ice, 1.6);
  c.restore();
  LK.stud(c, -6, -4.5, 0.8, 0xFFE6F2FA);
  LK.stud(c, 6, -4.5, 0.8, 0xFFE6F2FA);
  Cel.spec(c, 3, -8.8, 2.6, 0.8, 0.2);
}

void _orb(Canvas c) {
  // silver claw cage behind, the orb, then the front prongs
  for (final a in const [2.2, 4.1]) {
    final p = LK.taper([math.cos(a) * 3, math.sin(a) * 3, math.cos(a) * 7.6, math.sin(a) * 7.6, math.cos(a + 0.5) * 8.4, math.sin(a + 0.5) * 8.4], 2.0, 0.8);
    Cel.part(c, p, _silver, ow: 0.7, d: 0.6, h: 0.4);
  }
  final o = Bk.circle(0, 0, 6.2);
  Cel.ink(c, o, 1.0);
  Bk.lin(c, o, const Offset(4, -5), const Offset(-4, 5), const [0xFFEFFFFF, 0xFF8FE0F5, 0xFF2A78B8]);
  Cel.emitLine(c, Bk.curve([-3, 2.5, -1, -1.5, 2, -0.5, 1.5, 2.5]), 0xCFF6FF, 0.8);
  Cel.emit(c, Bk.circle(0.5, 0.3, 1.5), 0xE8FCFF, 1.6);
  Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 5.0), -1.9, 1.3), 0xCCFFFFFF, 0.8);
  Cel.spec(c, 2.2, -3.0, 1.6, 0.8, -0.6, 0xEEFFFFFF);
  for (final a in const [0.2, -1.0]) {
    final p = LK.taper([math.cos(a) * 4, math.sin(a) * 4, math.cos(a) * 7.4, math.sin(a) * 7.4, math.cos(a - 0.45) * 8.6, math.sin(a - 0.45) * 8.6], 1.8, 0.7);
    Cel.part(c, p, _silver, ow: 0.7, d: 0.6, h: 0.4);
  }
}

void _gauntlet(Canvas c) {
  // armoured open fist, ice claws forward
  for (final yy in const [-3.4, -1.1, 1.2, 3.4]) {
    LK.crystal(c, 5.5, yy, yy * 0.06, 5.2, 2.0, glow: false, ow: 0.7);
  }
  final p = Path()..addRRect(RRect.fromLTRBR(-5.5, -5.2, 6.5, 5.2, const Radius.circular(3)));
  Cel.part(c, p, _silver, ow: 1.1, d: 1.8, h: 1.0, hiC: 0xFFF2FAFF);
  for (final xx in const [1.5, 4.2]) {
    Cel.stroke(c, Bk.poly([xx, -4.6, xx, 4.6], close: false), 0xFF6E8296, 0.7);
  }
  Cel.part(c, Bk.oval(-3.2, 0, 1.6, 1.6), _ice, ow: 0.5, d: 0.6, h: 0.4);
  Cel.spec(c, 2, -3.4, 2.4, 0.6);
}

void _shardBead(Canvas c) => LK.crystal(c, -2.6, 0, 0, 5.2, 2.6, ow: 0.6);
