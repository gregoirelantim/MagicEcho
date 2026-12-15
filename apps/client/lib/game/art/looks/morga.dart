// Morga: iron mask helm with ember visor slits / chain flail (spiked iron
// ball) / chain coiled on the left arm, bone-white mantle with hanging chain
// links. Size L (tall). Iron black + bone white + ember-orange links.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _iron = 0xFF3A3638;
const int _ironLt = 0xFF6A6466;
const int _bone = 0xFFD8CFC0;
const int _ember = 0xFFFF7A2A;
const int _cloth = 0xFF2A2426;
const double _pi = math.pi;

const HeroLook morgaLook = HeroLook(
  id: 'morga',
  poses: [Pose.basic, Pose.throwFlick, Pose.sweep, Pose.raise, Pose.sweep, Pose.brace],
  headgearSlot: 'iron mask helm',
  heldSlot: 'chain flail',
  backSlot: 'bone mantle + chains',
  sizeClass: 'large',
  primary: _iron,
  secondary: _bone,
  glow: 0xFF7A2A,
  ambient: Ambient.cinders,
  grip: Grip.hammer,
  scale: 1.08,
  body: PartDef(Rect.fromLTRB(-20, -21, 16, 21), _body),
  back: PartDef(Rect.fromLTRB(-44, -23, 8, 23), _back),
  face: PartDef(Rect.fromLTRB(-6, -8, 18, 8), _gorget),
  headgear: PartDef(Rect.fromLTRB(-15, -13, 17, 13), _helm),
  headTip: PartDef(Rect.fromLTRB(-20, -5, 3, 5), _crest),
  weapon: PartDef(Rect.fromLTRB(-8, -12, 52, 12), _flail),
  pad: PartDef(Rect.fromLTRB(-11, -11, 11, 11), _pad),
  boot: PartDef(Rect.fromLTRB(-7, -5, 7, 5), _boot),
  castX: 44,
  headTipX: -11,
  padY: 17,
  bootY: 7,
  shoulderY: 15,
  armW: 5.4,
  sleeve: 0xFF4A4446,
  hand: _ironLt,
  handR: 1.15,
  dangles: [
    Dangle(Anchor.body, -4, -17, 7, width: 1.6, cord: 0xFF8A7A70, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _link), phase: 0.6),
    Dangle(Anchor.body, -4, 17, 6, width: 1.6, cord: 0xFF8A7A70, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _link), phase: 2.1),
    Dangle(Anchor.weapon, 10, 0, 6, width: 1.3, cord: 0xFF8A7A70, beadGlow: 0xFF7A2A, phase: 1.2),
  ],
  glows: [
    GlowPt(Anchor.head, 13.2, -3.2, 2.6, 0xFF8A3A, a: 0.95, pulse: 0.15),
    GlowPt(Anchor.head, 13.2, 3.2, 2.6, 0xFF8A3A, a: 0.95, pulse: 0.15),
    GlowPt(Anchor.weapon, 44, 0, 10, 0xFF7A2A, a: 0.4),
    GlowPt(Anchor.body, 0, -15, 4, 0xFF7A2A, a: 0.35),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 5.2, 3.4), 0xFF1E1A1C, d: 1.6, h: 0.8);
  Cel.part(c, Bk.oval(2.6, 0, 2.2, 2.4), _ironLt, ow: 0.7, d: 0.8, h: 0.5);
}

void _chain(Canvas c, List<double> pts, double link, {int col = 0xFF8A7A70, double hot = 0}) {
  // alternating oval links along a polyline
  final path = Path()..moveTo(pts[0], pts[1]);
  for (var i = 2; i < pts.length; i += 2) {
    path.lineTo(pts[i], pts[i + 1]);
  }
  var k = 0;
  for (final m in path.computeMetrics()) {
    for (var s = 0.0; s < m.length; s += link * 1.5) {
      final tg = m.getTangentForOffset(s)!;
      final a = tg.angle;
      final o = tg.position;
      final edge = k.isEven;
      final p = edge
          ? LK.rpoly(o.dx, o.dy, -a, [-link, -0.9, link, -0.9, link, 0.9, -link, 0.9])
          : Bk.oval(o.dx, o.dy, link * 0.95, link * 0.62);
      Cel.part(c, p, col, ow: 0.6, d: 0.5, h: 0.4, hiC: 0xFFE0D4C8);
      if (!edge) Cel.fill(c, Bk.oval(o.dx, o.dy, link * 0.45, link * 0.22), 0xFF1A1416);
      if (hot > 0 && k % 3 == 1) Cel.emit(c, Bk.oval(o.dx, o.dy, link * 0.4, link * 0.3), _ember & 0xFFFFFF, 1.2);
      k++;
    }
  }
}

void _back(Canvas c) {
  // ragged bone-white mantle, iron-dark lining, chain links draped across
  final p = Path()
    ..moveTo(5, -15)
    ..quadraticBezierTo(-8, -20, -22, -18)
    ..lineTo(-30, -14)
    ..lineTo(-27, -9)
    ..lineTo(-35, -5)
    ..lineTo(-29, -1)
    ..lineTo(-37, 3)
    ..lineTo(-29, 7)
    ..lineTo(-33, 12)
    ..lineTo(-24, 15)
    ..quadraticBezierTo(-10, 20, 5, 15)
    ..close();
  Cel.fill(c, p.shift(const Offset(-1.4, 0)), _cloth);
  Cel.part(c, p, 0xFFC8BEAE, d: 3.6, h: 1.4, hiC: 0xFFF4EEE4);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-3, s * 8, -14, s * 11, -26, s * 9]), 0xFF8A8070, 0.9);
  }
  c.save();
  c.clipPath(p);
  Cel.stroke(c, p, 0xFF8A7E6E, 1.4);
  c.restore();
  _chain(c, const [0, -14, -12, -8, -22, -2, -30, 4], 2.4, hot: 1);
  _chain(c, const [0, 14, -10, 10, -18, 12], 2.4);
}

void _body(Canvas c) {
  // tall iron cuirass with bone ribs over a dark tunic
  final p = Bk.smooth([11, 0, 9, -12.5, 0, -15.5, -9, -13, -11.5, 0, -9, 13, 0, 15.5, 9, 12.5]);
  Cel.part(c, p, _cloth, d: 3.4, h: 1.6, hiC: 0xFF5A5052);
  final plate = Bk.smooth([10, 0, 7.5, -9.5, -1, -11.5, -8, -8, -9, 0, -8, 8, -1, 11.5, 7.5, 9.5]);
  Cel.part(c, plate, _iron, ow: 1.1, d: 2.6, h: 1.4, hiC: 0xFF8A8486);
  for (var i = 0; i < 4; i++) {
    final x = 5.0 - i * 3.6;
    final rib = Bk.curve([x, -8.5 + i, x - 1.6, 0, x, 8.5 - i]);
    Cel.stroke(c, rib, kInk, 2.4);
    Cel.stroke(c, rib, _bone, 1.3);
  }
  Cel.part(c, Bk.circle(7, 0, 2.2), _ember, ow: 0.6, d: 0.5, h: 0.4, hiC: 0xFFFFD0A0);
  // belt + iron ring keys
  final belt = Bk.curve([-6, -12, -8, 0, -6, 12]);
  Cel.stroke(c, belt, kInk, 3.4);
  Cel.stroke(c, belt, 0xFF4A3A30, 2.2);
  for (final y in const [-7.0, 7.0]) {
    Cel.stroke(c, Bk.oval(-8.6, y, 2.2, 2.2), kInk, 1.6);
    Cel.stroke(c, Bk.oval(-8.6, y, 2.2, 2.2), _ironLt, 0.8);
  }
}

void _pad(Canvas c) {
  // layered iron pauldron with a bone spike; the left one carries the coiled
  // chain (mirrored part: the coil reads on both, heavier on the lit side)
  final p = Bk.oval(0, 0, 8.6, 7.6);
  Cel.part(c, p, _iron, d: 2.2, h: 1.2, hiC: 0xFF8A8486);
  for (var i = 0; i < 2; i++) {
    final r = 6.4 - i * 2.4;
    final arc = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: r), -1.9, 3.8);
    Cel.stroke(c, arc, kInk, 1.4);
  }
  final spike = LK.rpoly(0, -2, -_pi / 2 - 0.5, [0, -1.8, 7, 0, 0, 1.8]);
  Cel.part(c, spike, _bone, ow: 0.7, d: 0.6, h: 0.4, hiC: 0xFFFFFAF0);
  // coiled chain around the upper arm
  for (var i = 0; i < 3; i++) {
    final yy = 3.0 + i * 2.2;
    _chain(c, [-7, yy, -2, yy + 1.2, 4, yy + 0.4, 8, yy - 0.6], 1.6, hot: i == 1 ? 1 : 0);
  }
}

void _gorget(Canvas c) {
  // iron gorget plate peeking forward under the mask
  final g = Bk.smooth([14, 0, 11, -6, 4, -7, 2, 0, 4, 7, 11, 6]);
  Cel.part(c, g, _iron, ow: 1.0, d: 1.6, h: 0.9, hiC: 0xFF8A8486);
  for (final y in const [-3.0, 0.0, 3.0]) {
    Cel.seg(c, 6, y, 12.5, y * 0.8, 0xFF1A1618, 0.5);
  }
}

void _helm(Canvas c) {
  // rounded iron mask helm: bone-white face plate at the front with two
  // ember visor slits, rivets and a riveted brow ridge
  final h = Bk.smooth([14, 0, 11.5, -9.5, 2, -12, -8, -10, -12.5, 0, -8, 10, 2, 12, 11.5, 9.5]);
  Cel.part(c, h, _iron, d: 3.2, h: 1.8, hiC: 0xFF8A8486);
  final mask = Path()
    ..moveTo(15, 0)
    ..quadraticBezierTo(14.5, -8.5, 7, -10)
    ..quadraticBezierTo(4.5, 0, 7, 10)
    ..quadraticBezierTo(14.5, 8.5, 15, 0)
    ..close();
  Cel.part(c, mask, _bone, ow: 1.0, d: 1.6, h: 1.0, hiC: 0xFFFFFAF0);
  for (final s in const [-1.0, 1.0]) {
    final slit = LK.rpoly(12.4, s * 3.4, s * 0.25, [-2.4, -0.7, 2.6, -0.5, 2.6, 0.5, -2.4, 0.7]);
    Cel.fill(c, slit, 0xFF140806);
    Cel.emit(c, LK.rpoly(12.6, s * 3.4, s * 0.25, [-1.6, -0.35, 1.8, -0.25, 1.8, 0.25, -1.6, 0.35]), 0xFF8A3A, 1.0);
  }
  Cel.stroke(c, Bk.curve([6.6, -9.5, 3.8, 0, 6.6, 9.5]), kInk, 1.4);
  for (var i = 0; i < 5; i++) {
    final a = _pi * 0.62 + i / 4 * _pi * 0.76;
    LK.stud(c, math.cos(a) * 9.6, math.sin(a) * 9.6, 0.9, _ironLt);
  }
  Cel.spec(c, 2, -7, 3, 0.8, 0.2, 0x66FFFFFF);
}

void _crest(Canvas c) {
  // short iron crest running back from the crown
  final p = LK.rpoly(1, 0, _pi, [0, -3.4, 18, -1.2, 19.5, 0, 18, 1.2, 0, 3.4]);
  Cel.part(c, p, _iron, ow: 1.0, d: 1.2, h: 0.7, hiC: 0xFF8A8486);
  Cel.seg(c, -1, 0, -17, 0, _ember, 0.6);
}

void _flail(Canvas c) {
  // iron haft -6..10 (leather wrap), chain 10..34, spiked ball at 43
  final haft = LK.rpoly(-6, 0, 0, [0, -2.2, 16, -1.8, 16, 1.8, 0, 2.2]);
  Cel.part(c, haft, 0xFF4A3A30, ow: 1.0, d: 0.8, h: 0.5, hiC: 0xFF8A6A50);
  for (var i = 0; i < 5; i++) {
    Cel.seg(c, -4 + i * 2.6, -2, -3 + i * 2.6, 2, 0xFF2A2018, 0.5);
  }
  Cel.part(c, Bk.circle(-6.4, 0, 2.4), _ironLt, ow: 0.6, d: 0.6, h: 0.4);
  Cel.part(c, LK.rpoly(10, 0, 0, [-1, -3, 1.6, -3, 1.6, 3, -1, 3]), _ironLt, ow: 0.6, d: 0.5, h: 0.4);
  _chain(c, const [12, 0, 22, 1.2, 33, 0], 2.2, hot: 1);
  // spiked ball
  for (var i = 0; i < 10; i++) {
    final a = i / 10 * 2 * _pi;
    final sp = LK.rpoly(43 + math.cos(a) * 6.4, math.sin(a) * 6.4, a, [0, -1.7, 4.2, 0, 0, 1.7]);
    Cel.part(c, sp, _bone, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFFFFFAF0);
  }
  final ball = Bk.circle(43, 0, 7.2);
  Cel.part(c, ball, _iron, ow: 1.2, d: 2.2, h: 1.2, hiC: 0xFF9A9496);
  Cel.emitLine(c, Bk.curve([39, -3, 43, -0.5, 47, -3]), 0xFF7A2A, 0.6);
  Cel.emitLine(c, Bk.curve([39, 3, 43, 0.5, 47, 3]), 0xFF7A2A, 0.6);
  Cel.spec(c, 41, -3.6, 2, 1.0, 0.3, 0x88FFFFFF);
}

void _link(Canvas c) {
  Cel.stroke(c, Bk.oval(0, 0, 2.4, 1.6), kInk, 1.8);
  Cel.stroke(c, Bk.oval(0, 0, 2.4, 1.6), 0xFF9A8A80, 0.9);
}
