// Rikko: huge brass goggles + leather cap / stubby repeating launcher with a
// drum and a cyan coil / backpack pressure tank with hazard stripes. Size S.
// Hazard yellow + black, cyan sparks.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _yellow = 0xFFF2C230;
const int _black = 0xFF26242A;
const int _cyan = 0x5CF0FF;
const int _brass = 0xFFC89A3A;
const int _leather = 0xFF6A4A30;
const double _pi = math.pi;

const HeroLook rikkoLook = HeroLook(
  id: 'rikko',
  poses: [Pose.basic, Pose.throwFlick, Pose.charge, Pose.spin, Pose.throwFlick, Pose.push],
  headgearSlot: 'huge goggles + cap',
  heldSlot: 'repeating launcher',
  backSlot: 'pressure tank backpack',
  sizeClass: 'small',
  primary: _yellow,
  secondary: _black,
  glow: _cyan,
  ambient: Ambient.sparks,
  grip: Grip.crossbow,
  scale: 0.88,
  body: PartDef(Rect.fromLTRB(-17, -17, 14, 17), _body),
  back: PartDef(Rect.fromLTRB(-36, -19, 6, 19), _tank),
  face: PartDef(Rect.fromLTRB(-6, -14, 21, 14), _goggles),
  headgear: PartDef(Rect.fromLTRB(-15, -14, 14, 14), _cap),
  lock: PartDef(Rect.fromLTRB(-10, -4, 3, 4), _tuft),
  weapon: PartDef(Rect.fromLTRB(-9, -10, 34, 10), _launcher),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 31,
  lockX: -6,
  lockY: 8,
  shoulderY: 10.5,
  armW: 4.2,
  sleeve: 0xFF3A3640,
  hand: _leather,
  handR: 1.0,
  dangles: [
    Dangle(Anchor.back, -6, -12, 6, width: 1.4, cord: 0xFF1A1A1E, phase: 0.2),
    Dangle(Anchor.weapon, 8, 7, 4, width: 0.8, cord: _yellow, phase: 1.4),
  ],
  glows: [
    GlowPt(Anchor.head, 15.5, -6.2, 4.6, _cyan, a: 0.7, pulse: 0.3),
    GlowPt(Anchor.head, 15.5, 6.2, 4.6, _cyan, a: 0.7, pulse: 0.3),
    GlowPt(Anchor.back, -16, 0, 7, _cyan, a: 0.5, pulse: 0.4),
    GlowPt(Anchor.weapon, 18, 0, 4, _cyan, a: 0.7, pulse: 0.4),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.4, 3.0), _black, d: 1.4, h: 0.7);
  Cel.part(c, Bk.oval(2.4, 0, 1.8, 2.2), _yellow, ow: 0.6, d: 0.6, h: 0.4);
}

void _hazard(Canvas c, Path clip, double x0, double x1, double y0, double y1) {
  c.save();
  c.clipPath(clip);
  for (var x = x0 - (y1 - y0); x < x1; x += 4.4) {
    Cel.fill(c, Path()..moveTo(x, y0)..lineTo(x + 2.2, y0)..lineTo(x + 2.2 + (y1 - y0), y1)..lineTo(x + (y1 - y0), y1)..close(),
        _black);
  }
  c.restore();
}

void _tank(Canvas c) {
  // big pressure tank lying across the back, hazard band, cyan gauge, hoses
  final t = Path()..addRRect(RRect.fromLTRBR(-30, -15, -4, 15, const Radius.circular(11)));
  Cel.part(c, t, _yellow, d: 3.4, h: 1.8, hiC: 0xFFFFF0A0);
  final band = Path()..addRect(const Rect.fromLTRB(-22, -16, -16, 16));
  c.save();
  c.clipPath(t);
  Cel.fill(c, band, _yellow);
  _hazard(c, band, -22, -16, -16, 16);
  Cel.stroke(c, t, 0xFFB08A1A, 1.4);
  c.restore();
  // end caps + rivets
  for (final x in const [-28.0, -6.0]) {
    Cel.stroke(c, Bk.curve([x, -11, x + (x < -10 ? -1.2 : 1.2), 0, x, 11]), kInk, 1.0);
  }
  for (var i = 0; i < 4; i++) {
    LK.stud(c, -12 + 0.0, -10.5 + i * 7, 0.8, 0xFF9A9490);
  }
  // gauge
  Cel.part(c, Bk.circle(-11, 0, 4.2), 0xFF2A2A30, ow: 0.9, d: 0.8, h: 0.5);
  Cel.emit(c, Bk.circle(-11, 0, 2.8), _cyan, 2.2);
  Cel.seg(c, -11, 0, -9.2, -1.6, _black, 0.6);
  // hoses to the hands
  for (final s in const [-1.0, 1.0]) {
    final h = Bk.curve([-6, s * 9, 0, s * 15, 4, s * 12]);
    Cel.stroke(c, h, kInk, 2.6);
    Cel.stroke(c, h, 0xFF3A3A44, 1.4);
  }
  // exhaust stack with a cyan pilot flame
  Cel.part(c, Bk.circle(-31.5, -8, 2.6), 0xFF4A4650, ow: 0.8, d: 0.6, h: 0.4);
  Cel.emit(c, Bk.circle(-31.5, -8, 1.3), _cyan, 1.6);
}

void _body(Canvas c) {
  final p = Bk.smooth([9, 0, 7.5, -10.5, 0, -13, -7.5, -11, -9.5, 0, -7.5, 11, 0, 13, 7.5, 10.5]);
  Cel.part(c, p, 0xFF3A3640, d: 3.0, h: 1.6, hiC: 0xFF6A6474);
  // tool apron with pockets, wrench and screwdriver
  final ap = Bk.smooth([8, 0, 6, -8, -1, -9.5, -6, -7, -7, 0, -6, 7, -1, 9.5, 6, 8]);
  Cel.part(c, ap, _leather, ow: 0.9, d: 1.8, h: 1.0, hiC: 0xFFB08A60);
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, LK.rpoly(2, s * 5.5, 0, [-2.6, -2, 2.6, -2, 2.6, 2, -2.6, 2]), 0xFF5A3A24, ow: 0.6, d: 0.5, h: 0.3);
  }
  final wr = LK.rpoly(-1, -2, 0.4, [-5, -0.7, 4, -0.7, 4, 0.7, -5, 0.7]);
  Cel.part(c, wr, 0xFFB0AAA6, ow: 0.5, d: 0.3, h: 0.2);
  Cel.stroke(c, Bk.oval(3.4, -0.4, 1.4, 1.4), 0xFFB0AAA6, 0.8);
  // yellow shoulder straps with hazard tabs
  for (final s in const [-1.0, 1.0]) {
    final st = Path()
      ..moveTo(6, s * 10)
      ..lineTo(-6, s * 9);
    Cel.stroke(c, st, kInk, 3.4);
    Cel.stroke(c, st, _yellow, 2.2);
    Cel.seg(c, 0, s * 8.2, 0, s * 10.8, _black, 0.9);
  }
}

void _goggles(Canvas c) {
  // oversized brass goggles over the face: two big lenses glowing cyan
  for (final s in const [-1.0, 1.0]) {
    final rim = Bk.circle(13.5, s * 6.2, 6.4);
    Cel.part(c, rim, _brass, ow: 1.1, d: 1.4, h: 0.8, hiC: 0xFFFFE8A0);
    final lens = Bk.circle(14, s * 6.2, 4.6);
    Cel.fill(c, lens, 0xFF0E2A30);
    Cel.emit(c, Bk.circle(14.4, s * 6.2, 3.4), _cyan, 2.4);
    Cel.fill(c, Bk.circle(15.2, s * 6.2 - 1.4, 1.2), 0xEEFFFFFF);
    for (var i = 0; i < 4; i++) {
      final a = i * _pi / 2 + 0.4;
      LK.stud(c, 13.5 + math.cos(a) * 5.4, s * 6.2 + math.sin(a) * 5.4, 0.55, 0xFF8A6A2A);
    }
  }
  Cel.part(c, LK.rpoly(13.2, 0, 0, [-1.5, -1.2, 1.5, -1.2, 1.5, 1.2, -1.5, 1.2]), _brass, ow: 0.6, d: 0.4, h: 0.3);
  // strap running back around the cap
  for (final s in const [-1.0, 1.0]) {
    Cel.seg(c, 8, s * 9.5, 0, s * 11, kInk, 2.6);
    Cel.seg(c, 8, s * 9.5, 0, s * 11, 0xFF3A2A1E, 1.4);
  }
}

void _cap(Canvas c) {
  // round leather cap with ear flaps
  final p = Bk.smooth([11, 0, 9, -9, 0, -11.5, -9, -9, -11.5, 0, -9, 9, 0, 11.5, 9, 9]);
  Cel.part(c, p, _leather, d: 2.8, h: 1.6, hiC: 0xFFC09068);
  for (var i = 0; i < 4; i++) {
    final a = i * _pi / 4 - _pi * 0.375;
    Cel.stroke(c, Bk.curve([0, 0, math.cos(a) * 6, math.sin(a) * 6, math.cos(a) * 10.5, math.sin(a) * 10.5]), 0xFF3A2614, 0.6);
  }
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.oval(-1, s * 11, 4.2, 2.4), 0xFF5A3A24, ow: 0.9, d: 0.9, h: 0.5);
  }
  Cel.part(c, Bk.circle(0, 0, 1.6), _yellow, ow: 0.6, d: 0.5, h: 0.3);
  Cel.spec(c, 2, -5, 3, 0.9, 0.2, 0x66FFFFFF);
}

void _tuft(Canvas c) {
  // spiky orange hair sticking out from under the cap
  for (var i = 0; i < 3; i++) {
    final p = LK.rpoly(0, -1.6 + i * 1.6, _pi + (i - 1) * 0.3, [0, -1.3, 8 - i * 1.2, 0, 0, 1.3]);
    Cel.part(c, p, 0xFFE07A2A, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFFFFC080);
  }
}

void _launcher(Canvas c) {
  // chunky body -8..20, drum magazine under, cyan coil, flared muzzle
  final body = Path()..addRRect(RRect.fromLTRBR(-8, -3.6, 22, 3.6, const Radius.circular(2.2)));
  Cel.part(c, body, _black, ow: 1.1, d: 1.2, h: 0.7, hiC: 0xFF6A6474);
  c.save();
  c.clipPath(body);
  Cel.fill(c, Path()..addRect(const Rect.fromLTRB(-8, -3.6, 0, 3.6)), _yellow);
  _hazard(c, Path()..addRect(const Rect.fromLTRB(-8, -3.6, 0, 3.6)), -8, 0, -3.6, 3.6);
  c.restore();
  // drum
  Cel.part(c, Bk.circle(6, 5, 5), 0xFF4A4650, ow: 1.0, d: 1.2, h: 0.7, hiC: 0xFF9A94A0);
  for (var i = 0; i < 6; i++) {
    final a = i / 6 * 2 * _pi;
    Cel.fill(c, Bk.circle(6 + math.cos(a) * 3, 5 + math.sin(a) * 3, 0.8), _yellow);
  }
  // coil
  for (var i = 0; i < 4; i++) {
    Cel.stroke(c, Bk.oval(14 + i * 1.8, 0, 0.9, 4.2), kInk, 1.4);
    Cel.stroke(c, Bk.oval(14 + i * 1.8, 0, 0.9, 4.2), 0xFFC89A3A, 0.7);
  }
  Cel.emitLine(c, Path()..moveTo(13, 0)..lineTo(21, 0), _cyan, 0.8);
  // muzzle + small prongs (bolt rails)
  final muz = LK.rpoly(22, 0, 0, [0, -3.8, 7, -5.2, 7.6, -2, 7.6, 2, 7, 5.2, 0, 3.8]);
  Cel.part(c, muz, 0xFF6A6474, ow: 0.9, d: 0.8, h: 0.5, hiC: 0xFFB8B2C0);
  Cel.fill(c, Bk.oval(29.6, 0, 1.2, 2.2), 0xFF101016);
  Cel.spec(c, 4, -2.4, 3, 0.5);
}
