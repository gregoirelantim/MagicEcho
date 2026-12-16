// Nyx: navy starfield hood with a gold crescent diadem + white porcelain
// mask / two orbiting void spheres / long flowing starfield robe train, no
// feet (floats). Size M. Navy + gold.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _navy = 0xFF1E2A5A;
const int _deep = 0xFF0E1430;
const int _gold = 0xFFE8C060;
const int _mask = 0xFFF0EEE6;
const int _maskTop = 0xFFE8ECFF;
const int _void = 0x8C9CFF;
const double _pi = math.pi;

const HeroLook nyxLook = HeroLook(
  id: 'nyx',
  poses: [Pose.basic, Pose.throwFlick, Pose.slam, Pose.raise, Pose.push, Pose.push],
  headgearSlot: 'starfield hood + crescent',
  heldSlot: 'two orbiting spheres',
  backSlot: 'flowing robe train',
  sizeClass: 'medium',
  primary: _navy,
  secondary: _gold,
  glow: _void,
  ambient: Ambient.voidDust,
  grip: Grip.orb,
  orbiters: 2,
  body: PartDef(Rect.fromLTRB(-18, -18, 14, 18), _body),
  back: PartDef(Rect.fromLTRB(-40, -19, 6, 19), _train),
  face: PartDef(Rect.fromLTRB(-4, -8, 16, 8), _maskPart),
  headgear: PartDef(Rect.fromLTRB(-16, -14, 15, 14), _hood),
  headTip: PartDef(Rect.fromLTRB(-14, -6, 3, 6), _hoodTip),
  weapon: PartDef(Rect.fromLTRB(-8, -8, 8, 8), _sphere),
  boot: PartDef(Rect.fromLTRB(-2, -2, 2, 2), _noBoot),
  castX: 0,
  headTipX: -10,
  shoulderY: 11,
  armW: 4.0,
  sleeve: 0xFF26346A,
  hand: _mask,
  handR: 0.9,
  dangles: [
    Dangle(Anchor.head, 2, -12, 5, width: 0.6, cord: _gold, bead: PartDef(Rect.fromLTRB(-2.5, -2.5, 2.5, 2.5), _starBead), beadGlow: 0xE8C060, phase: 0.5),
    Dangle(Anchor.head, 2, 12, 5, width: 0.6, cord: _gold, bead: PartDef(Rect.fromLTRB(-2.5, -2.5, 2.5, 2.5), _starBead), beadGlow: 0xE8C060, phase: 2.0),
  ],
  glows: [
    GlowPt(Anchor.head, 12.8, -2.6, 2.2, 0xBFC8FF, a: 0.95, pulse: 0.2),
    GlowPt(Anchor.head, 12.8, 2.6, 2.2, 0xBFC8FF, a: 0.95, pulse: 0.2),
    GlowPt(Anchor.head, 3.4, 0, 4.5, 0xE8C060, a: 0.35),
    GlowPt(Anchor.body, 2, 0, 5, _void, a: 0.35),
  ],
);

void _noBoot(Canvas c) {}

void _stars(Canvas c, Path clip, int seed, int n, Rect area) {
  final rng = ArtRng(seed);
  c.save();
  c.clipPath(clip);
  for (var i = 0; i < n; i++) {
    final x = area.left + rng.next() * area.width, y = area.top + rng.next() * area.height;
    final r = 0.35 + rng.next() * 0.6;
    Cel.fill(c, Bk.circle(x, y, r), i % 5 == 0 ? 0xFFFFE8A8 : 0xFFD8DEFF);
    if (i % 7 == 0) Cel.emit(c, Bk.circle(x, y, r * 0.8), 0xBFC8FF, 1.2);
  }
  c.restore();
}

void _train(Canvas c) {
  // long robe train flowing behind (the hero floats), starfield inside,
  // gold hem, split into three tails
  final p = Path()
    ..moveTo(5, -13)
    ..quadraticBezierTo(-8, -17, -20, -14)
    ..quadraticBezierTo(-29, -12, -36, -15)
    ..quadraticBezierTo(-30, -7, -32, -3)
    ..quadraticBezierTo(-35, 0, -32, 3)
    ..quadraticBezierTo(-30, 7, -36, 15)
    ..quadraticBezierTo(-29, 12, -20, 14)
    ..quadraticBezierTo(-8, 17, 5, 13)
    ..close();
  Cel.part(c, p, _navy, d: 3.6, h: 1.6, hiC: 0xFF4A5A9A);
  _stars(c, p, 31, 34, const Rect.fromLTRB(-37, -16, 4, 16));
  c.save();
  c.clipPath(p);
  Cel.stroke(c, p, _gold, 1.4);
  c.restore();
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-4, s * 7, -16, s * 9, -28, s * 8]), _deep, 1.0);
  }
  // a gold crescent sigil on the train
  final cres = Path.combine(PathOperation.difference, Bk.circle(-20, 0, 4.2), Bk.circle(-18.6, -0.9, 3.6));
  Cel.emit(c, cres, 0xE8C060, 1.4);
}

void _body(Canvas c) {
  final p = Bk.smooth([10, 0, 8, -11, 0, -14, -8, -12, -10.5, 0, -8, 12, 0, 14, 8, 11]);
  Cel.part(c, p, _navy, d: 3.4, h: 1.8, hiC: 0xFF4A5A9A);
  _stars(c, p, 7, 18, const Rect.fromLTRB(-11, -14, 10, 14));
  // gold clasp chain across the chest + a void gem
  final ch = Bk.curve([6, -10, 8, 0, 6, 10]);
  Cel.stroke(c, ch, kInk, 2.4);
  Cel.stroke(c, ch, _gold, 1.2);
  Cel.part(c, Bk.oval(8, 0, 2.4, 3.0), 0xFF2A3A8A, ow: 0.7, d: 0.6, h: 0.4);
  Cel.emit(c, Bk.oval(8.2, 0, 1.4, 1.9), _void, 1.6);
  // high mantle collar
  final m = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 10.5), _pi * 0.5, _pi);
  Cel.stroke(c, m, kInk, 5.6);
  Cel.stroke(c, m, 0xFF2A3A7A, 3.8);
  Cel.stroke(c, m.shift(const Offset(0.4, -0.5)), _gold, 0.6);
}

void _maskPart(Canvas c) {
  // smooth white porcelain mask with gold tear lines and dark eye slits
  final m = Bk.smooth([15.5, 0, 13.5, -6, 8, -7.2, 5.5, 0, 8, 7.2, 13.5, 6]);
  Cel.part(c, m, _mask, ow: 1.0, d: 1.4, h: 0.9, hiC: 0xFFFFFFFF);
  for (final s in const [-1.0, 1.0]) {
    final eye = LK.rpoly(12.4, s * 2.6, 0, [-1.6, -0.6, 1.6, -0.4, 1.6, 0.4, -1.6, 0.6]);
    Cel.fill(c, eye, 0xFF0A0E20);
    Cel.seg(c, 11.6, s * 3.6, 9, s * 5.6, _gold, 0.5);
  }
  Cel.seg(c, 14.6, 0, 9, 0, 0x55B0A890, 0.5);
}

void _hood(Canvas c) {
  // deep navy hood with starfield, gold crescent diadem at the brow
  final h = Path()
    ..moveTo(13.5, -6.5)
    ..quadraticBezierTo(10, -12, 1, -11.6)
    ..quadraticBezierTo(-8, -10.5, -12.5, -3.5)
    ..lineTo(-13.5, 0)
    ..lineTo(-12.5, 3.5)
    ..quadraticBezierTo(-8, 10.5, 1, 11.6)
    ..quadraticBezierTo(10, 12, 13.5, 6.5)
    ..quadraticBezierTo(11.5, 0, 13.5, -6.5)
    ..close();
  Cel.part(c, h, _navy, d: 3.2, h: 1.8, hiC: 0xFF5A6AAA);
  _stars(c, h, 3, 16, const Rect.fromLTRB(-13, -12, 13, 12));
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([9, s * 8, 2, s * 7.6, -6, s * 5, -11, s * 1.5]), _deep, 0.8);
  }
  // pale porcelain mask disc seen from above, framed by the hood: the head
  // read on the dark cloak, gold crescent diadem lying on it
  final disc = Bk.oval(5.2, 0, 7.4, 7.0);
  Cel.part(c, disc, _maskTop, ow: 1.3, d: 1.8, h: 0.9, hiC: 0xFFFFFFFF);
  final rim = Bk.curve([7.2, -8.4, 0.6, -7.4, -2.6, 0, 0.6, 7.4, 7.2, 8.4]);
  Cel.stroke(c, rim, kInk, 2.2);
  Cel.stroke(c, rim, _gold, 0.9);
  final cres = Path.combine(PathOperation.difference, Bk.circle(4.4, 0, 5.0), Bk.circle(6.4, 0, 4.1));
  Cel.ink(c, cres, 0.6);
  Cel.part(c, cres, _gold, ow: 0, d: 0.6, h: 0.4, hiC: 0xFFFFF0C0);
  Cel.emit(c, Bk.circle(-4.6, 0, 1.2), 0xE8C060, 1.4);
}

void _hoodTip(Canvas c) {
  final p = Path()
    ..moveTo(1, -4.6)
    ..quadraticBezierTo(-6, -3.4, -12, 0)
    ..quadraticBezierTo(-6, 3.4, 1, 4.6)
    ..close();
  Cel.part(c, p, _navy, ow: 1.0, d: 1.6, h: 0.9, hiC: 0xFF4A5A9A);
  Cel.part(c, Bk.circle(-11.5, 0, 1.6), _gold, ow: 0.5, d: 0.4, h: 0.3);
}

void _sphere(Canvas c) {
  // void sphere: dark core, violet-blue swirl, gold ring
  final o = Bk.circle(0, 0, 6.2);
  Cel.part(c, o, 0xFF1A2250, ow: 1.1, d: 1.8, h: 1.0, hiC: 0xFF6A7ACA);
  Cel.emitLine(c, Bk.curve([-4, -1.6, -1, -3.6, 2.6, -2.2, 3.6, 1.2]), _void, 0.7);
  Cel.emitLine(c, Bk.curve([-3, 2.4, 0, 3.6, 3, 2.6]), 0xBFC8FF, 0.5);
  Cel.stroke(c, Bk.oval(0, 0, 7.4, 2.4), _gold, 0.7);
  Cel.spec(c, -1.8, -2.6, 1.6, 0.9, -0.5, 0xCCFFFFFF);
}

void _starBead(Canvas c) {
  Cel.part(c, Bk.star(0, 0, 2.3, 0.9), _gold, ow: 0.5, d: 0.4, h: 0.3, hiC: 0xFFFFF0C0);
}
