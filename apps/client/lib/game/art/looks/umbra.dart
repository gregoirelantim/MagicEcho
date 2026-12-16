// Umbra: deep pointed hood + scarf mask / twin reverse-grip daggers / long
// scarf streamers. Size S. Violet + ink black.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _violet = 0xFF7A52B8;
const int _inkC = 0xFF1C1626;
const int _cloth = 0xFF33284A;
const int _leather = 0xFF3A2E44;
const double _pi = math.pi;

const HeroLook umbraLook = HeroLook(
  id: 'umbra',
  poses: [Pose.basic, Pose.crouch, Pose.crouch, Pose.cross, Pose.throwFlick, Pose.throwFlick],
  headgearSlot: 'deep hood + scarf mask',
  heldSlot: 'twin reverse daggers',
  backSlot: 'long scarf streamers',
  sizeClass: 'small',
  primary: _violet,
  secondary: _inkC,
  glow: 0xC77DFF,
  ambient: Ambient.wisps,
  grip: Grip.daggers,
  reverseGrip: true,
  gripSplay: 1.0,
  scale: 0.92,
  body: PartDef(Rect.fromLTRB(-17, -17, 14, 17), _body),
  back: PartDef(Rect.fromLTRB(-60, -24, 6, 24), _cloak),
  face: PartDef(Rect.fromLTRB(-12, -12, 17, 12), _scarf),
  headgear: PartDef(Rect.fromLTRB(-16, -13, 17, 13), _hood),
  headTip: PartDef(Rect.fromLTRB(-16, -6, 3, 6), _hoodTip),
  weapon: PartDef(Rect.fromLTRB(-5, -5, 22, 5), _dagger),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 15,
  headTipX: -10,
  shoulderY: 10,
  armW: 3.9,
  sleeve: _cloth,
  hand: _leather,
  handR: 0.95,
  glows: [
    GlowPt(Anchor.head, 12.8, -2.8, 3.2, 0xC79BFF, a: 0.95, pulse: 0.2),
    GlowPt(Anchor.head, 12.8, 2.8, 3.2, 0xC79BFF, a: 0.95, pulse: 0.2),
    GlowPt(Anchor.body, -7, 0, 6, 0x8A50E0, a: 0.25),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.2, 2.8), 0xFF1A1620, d: 1.4, h: 0.7);
  Cel.seg(c, -1, -2.2, -1, 2.2, _violet, 0.5);
}

void _cloak(Canvas c) {
  // short tattered cloak with violet lining showing at the cuts
  final p = Path()
    ..moveTo(4, -12)
    ..quadraticBezierTo(-8, -17, -18, -15)
    ..lineTo(-22, -12)
    ..lineTo(-20, -8.5)
    ..lineTo(-27, -7)
    ..lineTo(-24, -3)
    ..lineTo(-31, 0)
    ..lineTo(-24, 3)
    ..lineTo(-27, 7)
    ..lineTo(-20, 8.5)
    ..lineTo(-22, 12)
    ..lineTo(-18, 15)
    ..quadraticBezierTo(-8, 17, 4, 12)
    ..close();
  // two long scarf streamers flowing out from under the cloak
  _streamer(c, const [2, 3, -10, 6, -22, 3, -34, 9, -46, 6, -56, 12], 6.2, 4.2);
  _streamer(c, const [2, -2, -9, -6, -19, -4, -29, -10, -38, -8], 5.6, 4.0);
  Cel.fill(c, p.shift(const Offset(-1.2, 0)), 0xFF4A2E78);
  Cel.part(c, p, _inkC, d: 3, h: 1.2, hiC: 0xFF3E3450);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-2, s * 7, -12, s * 9, -21, s * 9.5]), 0xFF0C0A12, 0.9);
  }
  c.save();
  c.clipPath(p);
  Cel.stroke(c, p, 0xFF5E3E96, 1.2);
  c.restore();
}

void _body(Canvas c) {
  final p = Bk.smooth([10, 0, 8, -10.5, 0, -13, -8, -11, -10, 0, -8, 11, 0, 13, 8, 10.5]);
  Cel.part(c, p, _leather, d: 3.2, h: 1.6, hiC: 0xFF6A5A80);
  // throwing knives fanned in a back sheath
  for (var i = -2; i <= 2; i++) {
    final a = _pi + i * 0.28;
    final x0 = -4 + math.cos(a) * 2.0, y0 = i * 1.2;
    final bl = LK.rpoly(x0, y0, a, [0, -0.9, 6.5, -0.7, 8.6, 0, 6.5, 0.7, 0, 0.9]);
    Cel.part(c, bl, 0xFF8C88A0, ow: 0.6, d: 0.5, h: 0.4, hiC: 0xFFE8E4F4);
  }
  Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-6, -5, -2, 5, const Radius.circular(1.2))), 0xFF241C2E,
      ow: 0.8, d: 0.8, h: 0.4);
  // crossed straps with violet buckles
  for (final s in const [-1.0, 1.0]) {
    final st = Path()
      ..moveTo(7, s * 9)
      ..lineTo(-7, -s * 9);
    Cel.stroke(c, st, kInk, 2.8);
    Cel.stroke(c, st, 0xFF241C2E, 1.6);
  }
  Cel.part(c, Bk.circle(0, 0, 1.6), _violet, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFD8B8FF);
  // hooded mantle over the shoulders
  final m = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 10), _pi * 0.5, _pi);
  Cel.stroke(c, m, kInk, 6.4);
  Cel.stroke(c, m, _cloth, 4.4);
  Cel.stroke(c, m.shift(const Offset(0.4, -0.6)), 0xFF4A3E5C, 0.8);
}

void _scarf(Canvas c) {
  // thick scarf wrapped around the neck, mask over the lower face (front)
  final ring = Bk.circle(0, 0, 9.8);
  Cel.part(c, ring, 0xFF5A3E8E, d: 2.4, h: 1.2, hiC: 0xFFA888E0);
  for (var i = 0; i < 6; i++) {
    final a = _pi * 0.6 + i / 5 * _pi * 0.8;
    Cel.stroke(c, Bk.curve([math.cos(a) * 5, math.sin(a) * 5, math.cos(a + 0.2) * 7.5, math.sin(a + 0.2) * 7.5, math.cos(a + 0.1) * 9.6, math.sin(a + 0.1) * 9.6]),
        0xFF221830, 0.6);
  }
  final mask = Bk.smooth([15.5, 0, 13, -5.6, 8, -6.6, 7, 0, 8, 6.6, 13, 5.6]);
  Cel.part(c, mask, 0xFF2E2240, ow: 1.0, d: 1.6, h: 0.9, hiC: 0xFF5E4A7A);
  for (final yy in const [-3.0, 0.0, 3.0]) {
    Cel.stroke(c, Bk.curve([9, yy * 1.3, 12, yy * 1.1, 14.6, yy * 0.8]), 0xFF1A1224, 0.5);
  }
  Cel.stroke(c, Bk.curve([14.8, -3.6, 15.6, 0, 14.8, 3.6]), _violet, 0.6);
}

void _hood(Canvas c) {
  // deep hood: dark opening at the front, folds running to the point
  final h = Path()
    ..moveTo(13.5, -6)
    ..quadraticBezierTo(10, -11.5, 1, -11.2)
    ..quadraticBezierTo(-8, -10, -12.5, -3.5)
    ..lineTo(-13.5, 0)
    ..lineTo(-12.5, 3.5)
    ..quadraticBezierTo(-8, 10, 1, 11.2)
    ..quadraticBezierTo(10, 11.5, 13.5, 6)
    ..quadraticBezierTo(11.5, 0, 13.5, -6)
    ..close();
  Cel.part(c, h, _cloth, d: 3.4, h: 2.0, hiC: 0xFF7A64A8);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([9, s * 7.5, 2, s * 7, -6, s * 4.5, -11, s * 1.5]), 0xFF16101E, 0.9);
    Cel.stroke(c, Bk.curve([8, s * 9.5, 0, s * 9.6, -7, s * 7]), Cel.hi(_cloth, 0.2), 0.5);
  }
  // deep opening read from above: a dark cowl mouth cut into the front of
  // the hood (ink: exempt from the head value floor), violet-trimmed brim,
  // two violet eyes in the dark
  final open = Path()
    ..moveTo(15.2, -6.2)
    ..quadraticBezierTo(8.6, -6.6, 5.6, -2.8)
    ..quadraticBezierTo(4.6, 0, 5.6, 2.8)
    ..quadraticBezierTo(8.6, 6.6, 15.2, 6.2)
    ..quadraticBezierTo(16.4, 0, 15.2, -6.2)
    ..close();
  Cel.fill(c, open, kInk);
  final brim = Bk.curve([14.4, -7.2, 8.4, -7.4, 4.6, -3, 3.8, 0, 4.6, 3, 8.4, 7.4, 14.4, 7.2]);
  Cel.stroke(c, brim, kInk, 2.6);
  Cel.stroke(c, brim, _violet, 1.2);
  Cel.stroke(c, brim.shift(const Offset(-0.9, 0)), Cel.hi(_violet, 0.4), 0.5);
  for (final s in const [-1.0, 1.0]) {
    Cel.emit(c, Bk.oval(11.4, s * 2.5, 1.5, 1.05), 0xC79BFF, 1.8);
    Cel.fill(c, Bk.oval(11.6, s * 2.5, 0.7, 0.45), 0xFFF4EAFF);
  }
  Cel.spec(c, 0, -8, 3, 0.9, 0.1, 0x66FFFFFF);
}

void _hoodTip(Canvas c) {
  final p = Path()
    ..moveTo(1, -4.6)
    ..quadraticBezierTo(-7, -3.6, -14, 0)
    ..quadraticBezierTo(-7, 3.6, 1, 4.6)
    ..close();
  Cel.part(c, p, _cloth, ow: 1.0, d: 1.6, h: 0.9, hiC: 0xFF5E4E78);
  Cel.stroke(c, Bk.curve([-1, 0, -7, 0.2, -12, 0]), 0xFF16101E, 0.6);
}

void _streamer(Canvas c, List<double> pts, double w0, double w1) {
  final p = LK.taper(pts, w0, w1);
  Cel.part(c, p, 0xFF5A3E8E, ow: 1.1, d: 1.6, h: 0.9, hiC: 0xFFA888E0);
  // ink band near the end + frayed tip
  final n = pts.length;
  final ex = pts[n - 2], ey = pts[n - 1], px = pts[n - 4], py = pts[n - 3];
  final bx = ex + (px - ex) * 0.45, by = ey + (py - ey) * 0.45;
  final dx = ex - px, dy = ey - py;
  final d = math.sqrt(dx * dx + dy * dy);
  final a = math.atan2(dy, dx);
  c.save();
  c.clipPath(p);
  Cel.fill(c, LK.rpoly(bx, by, a, [-1.6, -5, 1.6, -5, 1.6, 5, -1.6, 5]), 0xFF1C1626);
  Cel.fill(c, LK.rpoly(bx, by, a, [2.2, -5, 3.0, -5, 3.0, 5, 2.2, 5]), 0xFFD8B8FF);
  c.restore();
  for (final o in const [-1.5, 0.0, 1.5]) {
    final ox = ex - math.sin(a) * o, oy = ey + math.cos(a) * o;
    Cel.seg(c, ox, oy, ox + dx / d * 4, oy + dy / d * 4 + o * 0.6, 0xFF5A3E8E, 1.0);
  }
}

void _dagger(Canvas c) {
  // grip -3..3 (leather + violet pommel), curved guard, black blade 4..20
  Cel.part(c, Bk.circle(-3.6, 0, 1.6), _violet, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFE0C8FF);
  Cel.part(c, Path()..addRect(const Rect.fromLTRB(-2.6, -1.4, 3, 1.4)), 0xFF241C2E, ow: 0.7, d: 0.6, h: 0.3);
  for (var i = 0; i < 3; i++) {
    Cel.seg(c, -1.8 + i * 1.6, -1.4, -0.8 + i * 1.6, 1.4, 0xFF4A3E5C, 0.4);
  }
  final guard = LK.taper([3.4, -4, 4.2, 0, 3.4, 4], 1.6, 1.6);
  Cel.part(c, guard, 0xFF6A6478, ow: 0.6, d: 0.5, h: 0.3);
  final blade = Path()
    ..moveTo(4, -2.2)
    ..quadraticBezierTo(13, -3.8, 21.5, 0.8)
    ..quadraticBezierTo(13, 1.4, 4, 2.2)
    ..close();
  Cel.part(c, blade, 0xFF4A4460, ow: 1.0, d: 1.2, h: 0.8, hiC: 0xFFB0A8D0);
  Cel.emitLine(c, Bk.curve([5, -2.0, 13, -3.2, 20.5, 0.4]), 0xD8A0FF, 0.8);
  Cel.spec(c, 11, -1.8, 2.6, 0.4, -0.1);
}
