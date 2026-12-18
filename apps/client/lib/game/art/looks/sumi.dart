// Sumi: wide white conical hat with a red seal and an ink spiral / a giant
// calligraphy brush / black-and-white split coat with a long ink sash, black
// ponytail. Size M (slim). Paper white + ink black + vermilion.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _paper = 0xFFF2EEE6;
const int _paperSh = 0xFFC4BEB4;
const int _inkC = 0xFF16161C;
const int _inkLt = 0xFF3A3A48;
const int _red = 0xFFE0303A;
const int _bamboo = 0xFF2A2420;
const double _pi = math.pi;

const HeroLook sumiLook = HeroLook(
  id: 'sumi',
  poses: [Pose.basic, Pose.throwFlick, Pose.slam, Pose.sweep, Pose.push, Pose.crouch],
  headgearSlot: 'white conical hat + red seal',
  heldSlot: 'giant ink brush',
  backSlot: 'split coat + ink sash',
  sizeClass: 'medium',
  primary: _paper,
  secondary: _inkC,
  glow: 0xE0303A,
  ambient: Ambient.ink,
  grip: Grip.staff,
  scale: 0.98,
  body: PartDef(Rect.fromLTRB(-17, -17, 14, 17), _body),
  back: PartDef(Rect.fromLTRB(-46, -20, 7, 20), _coat),
  face: PartDef(Rect.fromLTRB(-2, -8, 16, 8), _face),
  headgear: PartDef(Rect.fromLTRB(-19, -19, 19, 19), _hat),
  lock: PartDef(Rect.fromLTRB(-24, -4, 3, 4), _tail),
  weapon: PartDef(Rect.fromLTRB(-26, -9, 54, 9), _brush),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 46,
  lockX: -9,
  lockY: 0.01,
  shoulderY: 10.5,
  armW: 4.0,
  sleeve: _paper,
  hand: 0xFFE8D0BC,
  handR: 0.9,
  dangles: [
    Dangle(Anchor.weapon, 30, 3.4, 6, width: 0.8, cord: _red, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _sealBead), phase: 0.8),
    Dangle(Anchor.body, -6, 12, 5, width: 0.9, cord: _inkC, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _inkPot), phase: 2.2),
  ],
  glows: [
    GlowPt(Anchor.head, 5.5, -9.5, 3.2, 0xE0303A, a: 0.55, pulse: 0.2),
    GlowPt(Anchor.weapon, 46, 0, 7, 0x5A5F7A, a: 0.3),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.2, 2.8), _paper, d: 1.4, h: 0.7, shC: _paperSh);
  Cel.seg(c, 0.5, -2.4, 0.5, 2.4, _inkC, 0.8);
}

void _coat(Canvas c) {
  // long coat split down the back: one tail paper white, one ink black,
  // and a ragged ink sash trailing between them
  for (final s in const [-1.0, 1.0]) {
    final p = Path()
      ..moveTo(4, s * 11.5)
      ..quadraticBezierTo(-10, s * 16.5, -24, s * 13.5)
      ..lineTo(-33, s * 9)
      ..quadraticBezierTo(-27, s * 5.5, -22, s * 2.2)
      ..quadraticBezierTo(-10, s * 3, 3, s * 2.2)
      ..close();
    if (s < 0) {
      Cel.part(c, p, _paper, d: 3.4, h: 1.6, shC: _paperSh, hiC: 0xFFFFFFFF);
      // brush strokes on the white tail
      Cel.stroke(c, Bk.curve([-6, s * 8, -14, s * 11, -24, s * 9.5]), kInk, 1.6);
      Cel.stroke(c, Bk.curve([-10, s * 5.5, -18, s * 6.5, -26, s * 6]), _inkLt, 0.8);
    } else {
      Cel.part(c, p, _inkC, d: 3.4, h: 1.6, hiC: 0xFF5A5A6E);
      Cel.stroke(c, Bk.curve([-6, s * 8, -14, s * 11, -24, s * 9.5]), _paper, 0.9);
      Cel.part(c, Bk.circle(-15, s * 7, 2.2), _red, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFFF8A8A);
    }
  }
  final sash = Path()
    ..moveTo(-2, -3)
    ..quadraticBezierTo(-18, -4.5, -30, -2)
    ..lineTo(-36, -4)
    ..lineTo(-34, 0)
    ..lineTo(-43, 1.5)
    ..lineTo(-34, 3)
    ..quadraticBezierTo(-18, 5, -2, 3)
    ..close();
  Cel.part(c, sash, 0xFF24242E, ow: 1.0, d: 1.4, h: 0.8, hiC: 0xFF5A5A6E);
  for (final x in const [-38.0, -41.5]) {
    Cel.fill(c, Bk.circle(x - 3, x == -38.0 ? -4.5 : 4.2, 1.1), _inkC);
  }
}

void _body(Canvas c) {
  // white wrap robe, black lapel crossing, red waist cord
  final p = Bk.smooth([10, 0, 8, -11.5, 0, -14.5, -8, -12, -10.5, 0, -8, 12, 0, 14.5, 8, 11.5]);
  Cel.part(c, p, _paper, d: 3.2, h: 1.5, shC: _paperSh, hiC: 0xFFFFFFFF);
  c.save();
  c.clipPath(p);
  Cel.fill(c, LK.taper([10, 7, 2, 0, -10, -9], 4.6, 3.6), kInk);
  Cel.fill(c, Bk.oval(1, 9, 3.4, 2.0), 0x3316161C);
  Cel.fill(c, Bk.circle(5, 10.5, 1.0), 0x5516161C);
  c.restore();
  final cord = Bk.curve([-7, -12, -9.2, 0, -7, 12]);
  Cel.stroke(c, cord, kInk, 3.4);
  Cel.stroke(c, cord, _red, 2.2);
  Cel.part(c, Bk.circle(-9, 0, 1.8), _red, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFFFF8A8A);
}

void _face(Canvas c) {
  // pale face, a red stroke painted under each eye
  Cel.part(c, Bk.oval(9, 0, 5.6, 6.2), 0xFFF4E2D2, ow: 1.0, d: 1.6, h: 0.8, hiC: 0xFFFFFFFF);
  for (final s in const [-1.0, 1.0]) {
    Cel.fill(c, LK.rpoly(12.2, s * 2.6, 0, [-1.6, -0.6, 1.6, -0.4, 1.6, 0.4, -1.6, 0.6]), 0xFF101014);
    Cel.seg(c, 10.2, s * 3.6, 10.2, s * 5.2, _red, 0.8);
  }
}

void _hat(Canvas c) {
  // conical hat from above: white disc, fine ribs, an ink spiral from the
  // tip and a square vermilion seal on the brim
  final disc = Bk.circle(0, 0, 17);
  Cel.part(c, disc, _paper, d: 4.4, h: 2.2, shC: _paperSh, hiC: 0xFFFFFFFF);
  c.save();
  c.clipPath(disc);
  for (var i = 0; i < 12; i++) {
    final a = i * _pi / 6 + 0.2;
    Cel.seg(c, math.cos(a) * 3, math.sin(a) * 3, math.cos(a) * 17, math.sin(a) * 17, 0x44A09888, 0.5);
  }
  // ink spiral, thick to thin like one brush stroke
  final pts = <double>[];
  for (var i = 0; i <= 26; i++) {
    final t = i / 26;
    final a = -0.6 + t * _pi * 2.6;
    final r = 1.5 + t * 12.5;
    pts
      ..add(math.cos(a) * r)
      ..add(math.sin(a) * r);
  }
  Cel.fill(c, LK.taper(pts, 0.8, 3.4), kInk);
  Cel.stroke(c, disc, kInk, 2.2);
  c.restore();
  // seal
  final seal = LK.rpoly(5.5, -9.5, 0.3, [-2.8, -2.8, 2.8, -2.8, 2.8, 2.8, -2.8, 2.8]);
  Cel.part(c, seal, _red, ow: 0.8, d: 0.8, h: 0.5, hiC: 0xFFFF8A8A);
  Cel.seg(c, 4.4, -10.6, 6.8, -8.4, _paper, 0.6);
  Cel.seg(c, 6.6, -10.8, 4.4, -8.4, _paper, 0.6);
  Cel.part(c, Bk.circle(0, 0, 1.9), _inkC, ow: 0.5, d: 0.5, h: 0.3, hiC: 0xFF5A5A6E);
}

void _tail(Canvas c) {
  // long black ponytail, red tie
  final p = LK.taper([0, 0, -7, 1.2, -14, -0.6, -22, 0.8], 4.2, 1.2);
  Cel.part(c, p, _inkC, ow: 0.9, d: 0.9, h: 0.6, hiC: 0xFF5A5A6E);
  Cel.part(c, Path()..addRect(const Rect.fromLTRB(-3.4, -2.4, -1.6, 2.4)), _red, ow: 0.5, d: 0.4, h: 0.3);
}

void _brush(Canvas c) {
  // black lacquer handle -23..30, white ferrule, a fat bristle head loaded
  // with ink (wet tip), red hanging cord
  final sh = Path()..addRRect(RRect.fromLTRBR(-23, -1.8, 31, 1.8, const Radius.circular(1.8)));
  Cel.part(c, sh, _bamboo, d: 1.6, h: 0.9, hiC: 0xFF6A5E54);
  for (final bx in const [-12.0, 2.0, 16.0]) {
    Cel.seg(c, bx, -1.8, bx, 1.8, 0xFF5A4E44, 0.7);
  }
  Cel.part(c, Bk.circle(-23.6, 0, 2.2), _red, ow: 0.7, d: 0.6, h: 0.4, hiC: 0xFFFF8A8A);
  Cel.part(c, Path()..addRRect(RRect.fromLTRBR(29, -3.4, 35, 3.4, const Radius.circular(1))), _paper,
      ow: 0.9, d: 1.0, h: 0.6, shC: _paperSh);
  Cel.seg(c, 32, -3.4, 32, 3.4, _red, 0.8);
  final head = Path()
    ..moveTo(34.5, -3.4)
    ..quadraticBezierTo(41, -9, 46.5, -4.6)
    ..quadraticBezierTo(50.5, -2, 53, 0.6)
    ..quadraticBezierTo(49.5, 3.2, 46.5, 5)
    ..quadraticBezierTo(41, 9, 34.5, 3.4)
    ..close();
  Cel.part(c, head, 0xFFE8E0D0, d: 2.0, h: 1.1, shC: _paperSh, hiC: 0xFFFFFFFF);
  c.save();
  c.clipPath(head);
  Cel.fill(c, Bk.oval(49.5, 0.4, 9.5, 9), kInk);
  for (final y in const [-3.5, -1.0, 1.6, 3.8]) {
    Cel.seg(c, 36, y * 0.8, 42.5, y * 1.2, 0xFFA8A094, 0.5);
  }
  c.restore();
  Cel.fill(c, Bk.circle(51.2, 3.6, 0.9), kInk);
  Cel.spec(c, 46.5, -2.6, 1.6, 0.5, 0.5, 0x99FFFFFF);
}

void _sealBead(Canvas c) {
  Cel.part(c, Path()..addRect(const Rect.fromLTRB(-1.8, -1.8, 1.8, 1.8)), _red, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFFFF8A8A);
}

void _inkPot(Canvas c) {
  Cel.part(c, Bk.circle(0, 0, 2.3), _inkLt, ow: 0.6, d: 0.6, h: 0.4);
  Cel.fill(c, Bk.circle(0, 0, 1.3), _inkC);
}
