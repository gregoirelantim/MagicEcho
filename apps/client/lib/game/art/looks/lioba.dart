// Lioba: wide cream sun hat with a rose band and a glowing lantern bud /
// three fireflies circling her (no weapon) / round petal cape. Size M.
// Rose + cream + firefly yellow-green.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _rose = 0xFFE88AA8;
const int _roseDk = 0xFFB85A7C;
const int _roseLt = 0xFFFFC8D8;
const int _plum = 0xFF7A3A5A;
const int _cream = 0xFFFFF3D6;
const int _straw = 0xFFE8D29A;
const int _fly = 0xE8FF7A;
const double _pi = math.pi;

const HeroLook liobaLook = HeroLook(
  id: 'lioba',
  poses: [Pose.basic, Pose.push, Pose.raise, Pose.raise, Pose.push, Pose.push],
  headgearSlot: 'wide sun hat + lantern bud',
  heldSlot: 'three fireflies',
  backSlot: 'petal cape',
  sizeClass: 'medium',
  primary: _rose,
  secondary: _cream,
  glow: _fly,
  ambient: Ambient.fireflies,
  grip: Grip.orb,
  orbiters: 3,
  body: PartDef(Rect.fromLTRB(-18, -18, 14, 18), _body),
  back: PartDef(Rect.fromLTRB(-40, -26, 6, 26), _cape),
  face: PartDef(Rect.fromLTRB(-4, -8, 16, 8), _face),
  headgear: PartDef(Rect.fromLTRB(-17, -17, 17, 17), _hat),
  lock: PartDef(Rect.fromLTRB(-20, -4, 3, 4), _ribbon),
  weapon: PartDef(Rect.fromLTRB(-7, -7, 7, 7), _firefly),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 0,
  lockX: -10,
  lockY: 5,
  shoulderY: 10.5,
  armW: 4.0,
  sleeve: _rose,
  hand: 0xFFF4D0B8,
  handR: 0.9,
  dangles: [
    Dangle(Anchor.body, -6, -12, 5, width: 0.8, cord: _plum, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _jar), beadGlow: _fly, phase: 0.7),
  ],
  glows: [
    GlowPt(Anchor.head, -2, 0, 7, _fly, a: 0.6, pulse: 0.3),
    GlowPt(Anchor.body, 3, 0, 5, _fly, a: 0.25),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.2, 2.8), _plum, d: 1.4, h: 0.7);
  Cel.part(c, Bk.circle(2.4, 0, 1.1), _cream, ow: 0.5, d: 0.4, h: 0.3);
}

void _cape(Canvas c) {
  // five overlapping round petals fanned behind her, cream hems
  for (final k in const [-2, 2, -1, 1, 0]) {
    final a = _pi + k * 0.42;
    final len = 36.0 - k.abs() * 3.5;
    final p = Bk.leaf(2, k * 2.0, a, len, 17);
    Cel.part(c, p, k.isEven ? _rose : _roseDk, d: 3.0, h: 1.5, hiC: _roseLt);
    c.save();
    c.clipPath(p);
    Cel.stroke(c, p, _cream, 1.8);
    c.restore();
    final ca = math.cos(a), sa = math.sin(a);
    Cel.seg(c, 2 + ca * 6, k * 2.0 + sa * 6, 2 + ca * (len - 6), k * 2.0 + sa * (len - 6), _plum, 0.6);
  }
}

void _body(Canvas c) {
  // rose robe with a cream collar and a plum sash, a jar of fireflies
  final p = Bk.smooth([10, 0, 8, -12, 0, -15, -8.5, -12.5, -11, 0, -8.5, 12.5, 0, 15, 8, 12]);
  Cel.part(c, p, _rose, d: 3.4, h: 1.6, hiC: _roseLt);
  final collar = Bk.smooth([9.5, 0, 7.5, -7, 2, -8.5, 0.5, 0, 2, 8.5, 7.5, 7]);
  Cel.part(c, collar, _cream, ow: 0.9, d: 1.4, h: 0.8, hiC: 0xFFFFFFFF);
  final sash = Bk.curve([-6.5, -12.5, -8.5, 0, -6.5, 12.5]);
  Cel.stroke(c, sash, kInk, 4.0);
  Cel.stroke(c, sash, _plum, 2.8);
  Cel.part(c, Bk.circle(-8.2, 0, 2.2), _straw, ow: 0.6, d: 0.6, h: 0.4);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([4, s * 10, -2, s * 12.6, -7, s * 11]), _roseDk, 0.8);
  }
}

void _face(Canvas c) {
  // soft round face under the hat brim, rosy cheeks
  Cel.part(c, Bk.oval(9, 0, 5.8, 6.6), 0xFFF8D8C0, ow: 1.0, d: 1.6, h: 0.8, hiC: 0xFFFFF4EA);
  for (final s in const [-1.0, 1.0]) {
    Cel.fill(c, Bk.oval(12.2, s * 2.6, 1.0, 1.2), 0xFF3A2030);
    Cel.fill(c, Bk.oval(10.2, s * 4.6, 1.3, 1.0), 0x88E88AA8);
  }
}

void _hat(Canvas c) {
  // wide woven sun hat seen from above: brim rings, rose band with a bow,
  // a lantern bud glowing at the crown
  final brim = Bk.circle(0, 0, 14.6);
  Cel.part(c, brim, _straw, d: 4.2, h: 2.2, hiC: 0xFFFFF4C8);
  c.save();
  c.clipPath(brim);
  for (final r in const [12.6, 10.6]) {
    Cel.stroke(c, Bk.circle(0, 0, r), 0xFFB89A5A, 0.6);
  }
  for (var i = 0; i < 16; i++) {
    final a = i * _pi / 8;
    Cel.seg(c, math.cos(a) * 9.5, math.sin(a) * 9.5, math.cos(a) * 14.6, math.sin(a) * 14.6, 0x66A88A4A, 0.5);
  }
  c.restore();
  final crown = Bk.circle(-1, 0, 7.6);
  Cel.part(c, crown, _cream, ow: 1.1, d: 2.4, h: 1.4, hiC: 0xFFFFFFFF);
  Cel.stroke(c, Bk.circle(-1, 0, 7.2), kInk, 3.6);
  Cel.stroke(c, Bk.circle(-1, 0, 7.2), _rose, 2.6);
  // bow at the back
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.leaf(-8.5, 0, _pi + s * 0.7, 7, 4.6), _roseDk, ow: 0.8, d: 0.8, h: 0.5, hiC: _roseLt);
  }
  Cel.part(c, Bk.circle(-8.5, 0, 1.8), _rose, ow: 0.6, d: 0.5, h: 0.3);
  // lantern bud
  Cel.part(c, Bk.circle(-1, 0, 3.6), 0xFFF4FFB0, ow: 0.9, d: 0.9, h: 0.6, hiC: 0xFFFFFFFF);
  Cel.emit(c, Bk.circle(-1, 0, 2.2), _fly, 3.0);
  for (var i = 0; i < 4; i++) {
    final a = i * _pi / 2 + _pi / 4;
    Cel.seg(c, -1 + math.cos(a) * 2.2, math.sin(a) * 2.2, -1 + math.cos(a) * 3.8, math.sin(a) * 3.8, _plum, 0.6);
  }
}

void _ribbon(Canvas c) {
  final p = LK.taper([0, 0, -6, 0.9, -12, 0, -18, 0.9], 3.0, 1.6);
  Cel.part(c, p, _roseDk, ow: 0.8, d: 0.7, h: 0.4, hiC: _roseLt);
  Cel.part(c, Bk.circle(-18, 0.9, 1.2), _cream, ow: 0.5, d: 0.4, h: 0.3);
}

void _firefly(Canvas c) {
  // a fat firefly: two glassy wings, dark head, glowing abdomen
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.leaf(0.5, s * 0.8, s * 2.2, 5.6, 3.2), 0xFFE8F4F0, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFFFFFFFF);
  }
  Cel.part(c, Bk.oval(-1.6, 0, 3.4, 2.6), 0xFFF4FFB0, ow: 0.8, d: 0.8, h: 0.5, hiC: 0xFFFFFFFF);
  Cel.emit(c, Bk.oval(-1.8, 0, 2.2, 1.6), _fly, 2.6);
  Cel.part(c, Bk.circle(2.6, 0, 1.7), 0xFF3A2030, ow: 0.5, d: 0.5, h: 0.3);
}

void _jar(Canvas c) {
  Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-2, -2.2, 2, 2.4, const Radius.circular(1))), 0xFFD8F0E8,
      ow: 0.6, d: 0.6, h: 0.4);
  Cel.part(c, Path()..addRect(const Rect.fromLTRB(-1.6, -2.8, 1.6, -1.8)), _straw, ow: 0.4, d: 0.3, h: 0.2);
  Cel.emit(c, Bk.circle(0, 0.4, 0.9), _fly, 1.6);
}
