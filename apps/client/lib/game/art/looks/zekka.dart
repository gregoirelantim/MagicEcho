// Zekka: chartreuse hood with a white wedge mask and two long antenna
// ribbons / twin sickles / split leaf-wing coat tails. Size S (lean, fast).
// Chartreuse + charcoal + bone white.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _lime = 0xFFA8D82A;
const int _limeDk = 0xFF6E9A1A;
const int _limeLt = 0xFFE4FF8A;
const int _char = 0xFF23302A;
const int _charLt = 0xFF41564C;
const int _bone = 0xFFF4F7E8;
const double _pi = math.pi;

const HeroLook zekkaLook = HeroLook(
  id: 'zekka',
  poses: [Pose.basic, Pose.charge, Pose.sweep, Pose.cross, Pose.cross, Pose.crouch],
  headgearSlot: 'hood + wedge mask + antennae',
  heldSlot: 'twin sickles',
  backSlot: 'leaf-wing coat tails',
  sizeClass: 'small',
  primary: _lime,
  secondary: _char,
  glow: 0xD4FF4A,
  ambient: Ambient.blades,
  grip: Grip.daggers,
  gripSplay: 0.45,
  scale: 0.96,
  body: PartDef(Rect.fromLTRB(-17, -17, 14, 17), _body),
  back: PartDef(Rect.fromLTRB(-46, -22, 6, 22), _wings),
  face: PartDef(Rect.fromLTRB(-2, -10, 20.5, 10), _mask),
  headgear: PartDef(Rect.fromLTRB(-16, -13, 15, 13), _hood),
  lock: PartDef(Rect.fromLTRB(-30, -4, 3, 4), _antenna),
  weapon: PartDef(Rect.fromLTRB(-7, -6, 31, 18), _sickle),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 20,
  lockX: -4,
  lockY: 8.5,
  shoulderY: 10.5,
  armW: 4.0,
  sleeve: _char,
  hand: _bone,
  handR: 0.95,
  glows: [
    GlowPt(Anchor.head, 13.4, -2.9, 2.6, 0xD4FF4A, a: 0.95, pulse: 0.2),
    GlowPt(Anchor.head, 13.4, 2.9, 2.6, 0xD4FF4A, a: 0.95, pulse: 0.2),
    GlowPt(Anchor.body, -6, 0, 5, 0xA8D82A, a: 0.25),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.4, 2.8), 0xFF161E1A, d: 1.4, h: 0.7);
  Cel.part(c, Bk.poly([2.4, -1.8, 5.4, 0, 2.4, 1.8]), _lime, ow: 0.6, d: 0.5, h: 0.3);
}

void _wings(Canvas c) {
  // two long leaf-shaped coat tails, veined like folded wings, over a short
  // charcoal under-coat
  final under = Path()
    ..moveTo(4, -11)
    ..quadraticBezierTo(-8, -14, -17, -9)
    ..lineTo(-21, 0)
    ..lineTo(-17, 9)
    ..quadraticBezierTo(-8, 14, 4, 11)
    ..close();
  Cel.part(c, under, _char, d: 2.6, h: 1.2, hiC: _charLt);
  for (final s in const [-1.0, 1.0]) {
    final p = Path()
      ..moveTo(3, s * 4)
      ..quadraticBezierTo(-8, s * 17.5, -24, s * 17)
      ..quadraticBezierTo(-36, s * 15.5, -43, s * 9)
      ..quadraticBezierTo(-30, s * 8, -20, s * 3.4)
      ..quadraticBezierTo(-8, s * 1.4, 3, s * 4)
      ..close();
    Cel.part(c, p, _lime, d: 3.4, h: 1.6, hiC: _limeLt);
    // midrib + veins
    final rib = Bk.curve([1, s * 5, -14, s * 11, -30, s * 12.5, -42, s * 9.2]);
    Cel.stroke(c, rib, _limeDk, 1.1);
    for (var i = 0; i < 5; i++) {
      final x = -6.0 - i * 6.5;
      Cel.seg(c, x, s * (7.6 + i * 1.0), x - 5, s * (13.6 + i * 0.5), _limeDk, 0.6);
      Cel.seg(c, x, s * (7.6 + i * 1.0), x - 6, s * (4.6 + i * 0.6), _limeDk, 0.5);
    }
    c.save();
    c.clipPath(p);
    Cel.stroke(c, p, _char, 1.6);
    c.restore();
  }
}

void _body(Canvas c) {
  // lean charcoal jerkin, lime chest wrap crossing in an X, bone buckle
  final p = Bk.smooth([10, 0, 8, -11.5, 0, -14.5, -8, -12, -10.5, 0, -8, 12, 0, 14.5, 8, 11.5]);
  Cel.part(c, p, _char, d: 3.2, h: 1.5, hiC: _charLt);
  c.save();
  c.clipPath(p);
  for (final s in const [-1.0, 1.0]) {
    final w = LK.taper([9, s * 10, 0, 0, -9, s * -11], 3.6, 3.0);
    Cel.part(c, w, _lime, ow: 0.8, d: 1.0, h: 0.6, hiC: _limeLt);
  }
  c.restore();
  Cel.part(c, Bk.poly([0, -2.4, 2.6, 0, 0, 2.4, -2.6, 0]), _bone, ow: 0.7, d: 0.6, h: 0.4);
  // segmented belt plates (carapace)
  for (final y in const [-9.0, -3.0, 3.0, 9.0]) {
    Cel.part(c, Bk.oval(-8.6, y, 1.6, 2.4), _charLt, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFF7A9488);
  }
}

void _mask(Canvas c) {
  // bone wedge mask: a long narrow triangle pointing forward, slit eyes
  final m = Path()
    ..moveTo(18.5, 0)
    ..quadraticBezierTo(13, -6.4, 6.5, -8.2)
    ..quadraticBezierTo(4.5, 0, 6.5, 8.2)
    ..quadraticBezierTo(13, 6.4, 18.5, 0)
    ..close();
  Cel.part(c, m, _bone, ow: 1.1, d: 1.5, h: 0.9, hiC: 0xFFFFFFFF);
  for (final s in const [-1.0, 1.0]) {
    Cel.fill(c, LK.rpoly(11.6, s * 2.9, s * -0.35, [-2.4, -0.9, 2.4, -0.4, 2.4, 0.4, -2.4, 0.9]), 0xFF10180E);
    Cel.seg(c, 7.6, s * 5.6, 10.2, s * 6.0, _lime, 0.8);
  }
  Cel.seg(c, 16.5, 0, 8, 0, 0x66A0A890, 0.5);
}

void _hood(Canvas c) {
  // close hood, darker seam, two antenna roots at the brow
  final h = Path()
    ..moveTo(12.5, -6)
    ..quadraticBezierTo(9, -11.6, 0, -11.2)
    ..quadraticBezierTo(-9, -10, -13, 0)
    ..quadraticBezierTo(-9, 10, 0, 11.2)
    ..quadraticBezierTo(9, 11.6, 12.5, 6)
    ..quadraticBezierTo(9.5, 0, 12.5, -6)
    ..close();
  Cel.part(c, h, _char, d: 3.2, h: 1.8, hiC: _charLt);
  // lime crest stripe from the brow to the nape, and two side chevrons
  Cel.part(c, LK.taper([11, 0, 0, 0, -12.5, 0], 5.4, 2.4), _lime, ow: 0.8, d: 1.0, h: 0.6, hiC: _limeLt);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([7, s * 8.6, -1, s * 8.2, -8, s * 5.2]), _lime, 1.4);
    Cel.part(c, Bk.oval(7.5, s * 6.2, 2.0, 1.5), _lime, ow: 0.6, d: 0.5, h: 0.3);
  }
  Cel.spec(c, -2.5, -6.2, 3.0, 1.1, 0.35);
}

void _antenna(Canvas c) {
  // long thin ribbon, bone tip
  final p = LK.taper([0, 0, -9, 1.0, -18, 0, -27, 1.2], 2.6, 1.0);
  Cel.part(c, p, _char, ow: 0.8, d: 0.7, h: 0.4, hiC: _charLt);
  Cel.part(c, Bk.leaf(-26, 1.1, _pi, 4, 2.4), _lime, ow: 0.6, d: 0.5, h: 0.3, hiC: _limeLt);
}

void _sickle(Canvas c) {
  // wrapped haft -4..17, the crescent blade hooks forward and outward (+y)
  final haft = LK.rpoly(-4, 0, 0, [0, -1.4, 21, -1.2, 21, 1.2, 0, 1.4]);
  Cel.part(c, haft, 0xFF2E2A22, ow: 1.0, d: 0.7, h: 0.4, hiC: 0xFF6A6252);
  for (var i = 0; i < 4; i++) {
    Cel.seg(c, -2.6 + i * 2.2, -1.4, -1.6 + i * 2.2, 1.4, _lime, 0.7);
  }
  Cel.part(c, Bk.circle(-4.6, 0, 1.5), _bone, ow: 0.6, d: 0.5, h: 0.3);
  final blade = Path()
    ..moveTo(14.5, 0.4)
    ..quadraticBezierTo(28.5, -1, 28, 11.5)
    ..quadraticBezierTo(26.5, 15, 22, 15.6)
    ..quadraticBezierTo(23.5, 6.8, 14.5, 4.6)
    ..close();
  Cel.part(c, blade, 0xFFDDE6D2, ow: 1.2, d: 1.3, h: 0.9, hiC: 0xFFFFFFFF);
  Cel.emitLine(c, Bk.curve([15.5, 1.4, 26.6, 1.6, 27, 11.5]), 0xD4FF4A, 0.8);
  Cel.part(c, Path()..addRect(const Rect.fromLTRB(13.2, -1.9, 16, 3.9)), _limeDk, ow: 0.7, d: 0.6, h: 0.4);
  Cel.spec(c, 24, 4, 2.0, 0.5, 0.8);
}
