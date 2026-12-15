// Vesper: cracked porcelain mask + high ponytail / twin glass daggers /
// long coat dissolving into smoke. Size S. Rose + ash.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_rig.dart';
import 'look_kit.dart';

const int _rose = 0xFFE05A9A;
const int _roseL = 0xFFF08CC0;
const int _ash = 0xFF3A3642;
const int _hair = 0xFFA89CB4;
const double _pi = math.pi;

const HeroLook vesperLook = HeroLook(
  id: 'vesper',
  poses: [Pose.throwFlick, Pose.push, Pose.crouch, Pose.spin, Pose.basic, Pose.basic],
  headgearSlot: 'porcelain mask + ponytail',
  heldSlot: 'twin glass daggers',
  backSlot: 'dissolving smoke coat',
  sizeClass: 'small',
  primary: _rose,
  secondary: _ash,
  glow: 0xE05A9A,
  ambient: Ambient.glass,
  grip: Grip.daggers,
  gripSplay: 0.22,
  offhandReverse: true,
  scale: 0.92,
  body: PartDef(Rect.fromLTRB(-17, -17, 14, 17), _body),
  back: PartDef(Rect.fromLTRB(-56, -25, 6, 25), _coat),
  face: PartDef(Rect.fromLTRB(-2, -9, 17, 9), _mask),
  headgear: PartDef(Rect.fromLTRB(-13, -12, 13, 12), _hairTop),
  headTip: PartDef(Rect.fromLTRB(-30, -7, 4, 7), _ponytail),
  weapon: PartDef(Rect.fromLTRB(-5, -4, 25, 4), _dagger),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 18,
  headTipX: -8.5,
  shoulderY: 10,
  armW: 3.8,
  sleeve: _ash,
  hand: 0xFF2A2630,
  handR: 0.95,
  dangles: [
    Dangle(Anchor.body, -7, -12, 4.5,
        width: 0.6, cord: 0xFFB8B0C0, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _shard), beadGlow: 0xE05A9A),
    Dangle(Anchor.body, -7, 12, 4.5,
        width: 0.6,
        cord: 0xFFB8B0C0,
        bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _shard),
        beadGlow: 0xE05A9A,
        phase: 2),
  ],
  glows: [
    GlowPt(Anchor.head, 12, -2.5, 2.2, 0xFF5AA0, a: 0.9, pulse: 0.15),
    GlowPt(Anchor.head, 12, 2.5, 2.2, 0xFF5AA0, a: 0.9, pulse: 0.15),
    GlowPt(Anchor.head, 10, -1, 5, 0xE05A9A, a: 0.35),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.2, 2.8), 0xFF1E1C24, d: 1.4, h: 0.7);
  Cel.part(c, Bk.circle(2.2, 0, 0.8), _roseL, ow: 0.4, d: 0.3, h: 0.2);
}

void _coat(Canvas c) {
  // smoke puffs beyond the tails (drawn first, they fade out)
  for (final p in const [
    [-44.0, -8.0, 4.5, 0.55],
    [-50.0, -5.0, 3.4, 0.35],
    [-44.0, 8.0, 4.5, 0.55],
    [-50.0, 5.5, 3.4, 0.35],
    [-53.0, -9.0, 2.4, 0.22],
    [-53.5, 9.0, 2.4, 0.22],
  ]) {
    Bk.blurFill(c, Bk.circle(p[0], p[1], p[2]), withA(0xFF2E2A36, p[3]), 1.2);
  }
  // split coat tails with rose lining
  for (final s in const [-1.0, 1.0]) {
    final tail = Path()
      ..moveTo(4, s * 6)
      ..quadraticBezierTo(-6, s * 14, -20, s * 13.5)
      ..quadraticBezierTo(-32, s * 12.5, -42, s * 9.5)
      ..lineTo(-37, s * 7.5)
      ..lineTo(-41, s * 5)
      ..quadraticBezierTo(-28, s * 4.5, -16, s * 2.5)
      ..quadraticBezierTo(-6, s * 1.5, 4, s * 1.5)
      ..close();
    Cel.fill(c, tail.shift(Offset(-1, s * 0.8)), _rose);
    Cel.part(c, tail, _ash, d: 3, h: 1.6, hiC: 0xFF8A8494);
    Cel.stroke(c, Bk.curve([-4, s * 9, -18, s * 12.5, -34, s * 12]), 0xFF2E2A36, 0.8);
    // dissolving edge flakes
    for (var i = 0; i < 4; i++) {
      final fx = -41.0 - i * 3.2, fy = s * (8 + (i.isEven ? 1.8 : -1.2));
      final sz = 1.4 - i * 0.25;
      Cel.fill(c, LK.rpoly(fx, fy, i * 0.9, [-sz, -sz, sz, -sz, sz, sz, -sz, sz]), withA(_ash, 0.9 - i * 0.18));
    }
  }
  // back of the coat
  final back = Bk.smooth([4, -11.5, -6, -12.5, -12, -8, -13.5, 0, -12, 8, -6, 12.5, 4, 11.5]);
  Cel.part(c, back, 0xFF3E3A46, d: 2.6, h: 1.2);
}

void _body(Canvas c) {
  // glass vials on the belt
  for (final s in const [-1.0, 1.0]) {
    final v = Path()..addRRect(RRect.fromLTRBR(-8, s * 12.5 - 1.4, -2.5, s * 12.5 + 1.4, const Radius.circular(1.2)));
    Cel.part(c, v, 0xFFB86A9A, ow: 0.7, d: 0.6, h: 0.4, hiC: 0xFFFFD0E8);
    Cel.emit(c, Bk.oval(-5.6, s * 12.5, 1.6, 0.6), 0xFF5AA0, 0.8);
  }
  final p = Bk.smooth([10, 0, 8, -10.5, 0, -13, -8, -11, -10, 0, -8, 11, 0, 13, 8, 10.5]);
  Cel.part(c, p, _ash, d: 3.2, h: 1.6, hiC: 0xFF8A8494);
  // rose sash + silver buttons down the back seam
  final sash = Path()
    ..moveTo(7, -9.5)
    ..lineTo(9.5, -6.5)
    ..lineTo(-6, 11.5)
    ..lineTo(-8.5, 8.5)
    ..close();
  c.save();
  c.clipPath(p);
  Cel.part(c, sash, _rose, ow: 0.7, d: 1, h: 0.6, hiC: 0xFFFFB0D8);
  c.restore();
  for (final xx in const [-2.0, -5.5, -9.0]) {
    LK.stud(c, xx, 0, 0.7, 0xFFD8D4E0);
  }
  // high collar with rose lining behind the head
  final col = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 10), _pi * 0.5, _pi);
  Cel.stroke(c, col, kInk, 5.8);
  Cel.stroke(c, col, 0xFF3A3642, 4.0);
  Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 8.6), _pi * 0.55, _pi * 0.9),
      _roseL, 0.9);
}

void _mask(Canvas c) {
  // porcelain mask, only its front shows past the hair
  final m = Bk.oval(9.6, 0, 6.6, 6.8);
  Cel.part(c, m, 0xFFF0EAE4, d: 2.2, h: 1.0, shC: 0xFFB8AEB8, hiC: 0xFFFFFFFF);
  for (final s in const [-1.0, 1.0]) {
    final eye = Path()
      ..moveTo(10.4, s * 1.3)
      ..quadraticBezierTo(12.4, s * 2.0, 13.6, s * 3.9)
      ..quadraticBezierTo(11.6, s * 3.6, 10.4, s * 1.3)
      ..close();
    Cel.fill(c, eye, 0xFF140C18);
  }
  // glowing cracks + painted teardrop
  Cel.emitLine(c, Bk.poly([13.6, -3.6, 12.2, -4.8, 12.8, -5.8, 11.2, -6.4], close: false), 0xFF5AA0, 0.45);
  Cel.emitLine(c, Bk.poly([14.2, 1.2, 12.6, 0.4, 11.6, 0.9], close: false), 0xFF5AA0, 0.4);
  Cel.fill(c, Bk.oval(11.8, 5.1, 0.9, 0.6), _rose);
  Cel.spec(c, 12.6, -1.6, 1.0, 0.5, -0.3);
}

void _hairTop(Canvas c) {
  final h = Bk.circle(-1.5, 0, 9.2);
  Cel.part(c, h, _hair, d: 3, h: 1.6, hiC: 0xFFE8E0F0, shC: 0xFF6A6078);
  for (final yy in const [-6.0, -3.0, 3.0, 6.0]) {
    Cel.stroke(c, Bk.curve([7, yy * 0.4, 0, yy * 0.95, -8, yy * 0.7]), Cel.sh(_hair, 0.45), 0.6);
  }
  // parted bangs sweeping over the mask edges
  for (final s in const [-1.0, 1.0]) {
    final b = Path()
      ..moveTo(6, s * 0.6)
      ..quadraticBezierTo(11, s * 3.6, 10.5, s * 8.4)
      ..quadraticBezierTo(7, s * 7.6, 3.5, s * 6.5)
      ..close();
    Cel.part(c, b, _hair, ow: 0.9, d: 1.2, h: 0.7, hiC: 0xFFE4E0EA);
  }
  // rose tie where the ponytail starts + glass hairpin
  Cel.part(c, Bk.oval(-8.6, 0, 2.2, 3.0), _rose, ow: 0.8, d: 0.8, h: 0.5, hiC: 0xFFFFB0D8);
  LK.crystal(c, -4, -6.5, -2.3, 6, 2.2, lit: 0xFFFFE0F0, dark: 0xFFC0508A, core: 0xFF8CC0, ow: 0.6);
}

void _ponytail(Canvas c) {
  final p = LK.taper([1, 0, -6, 1.2, -13, -0.8, -20, 0.9, -27, -0.4], 6.2, 1.2);
  Cel.part(c, p, _hair, ow: 1.0, d: 1.6, h: 0.9, hiC: 0xFFE4E0EA);
  Cel.stroke(c, Bk.curve([-1, -0.8, -9, 0.4, -18, -0.4]), Cel.hi(_hair, 0.4), 0.5);
  Cel.stroke(c, Bk.curve([-2, 1.2, -11, 1.4, -20, 0.6]), Cel.sh(_hair, 0.4), 0.5);
  // ribbon tails
  for (final s in const [-1.0, 1.0]) {
    final r = LK.taper([-1, s * 1.5, -5, s * 4.5, -8.5, s * 5.5], 1.8, 1.2);
    Cel.part(c, r, _rose, ow: 0.6, d: 0.5, h: 0.3, hiC: 0xFFFFB0D8);
  }
}

void _dagger(Canvas c) {
  Cel.part(c, Path()..addRect(const Rect.fromLTRB(-3.2, -1.3, 3, 1.3)), 0xFF2A2630, ow: 0.7, d: 0.6, h: 0.3);
  for (var i = 0; i < 3; i++) {
    Cel.seg(c, -2.4 + i * 1.7, -1.3, -1.4 + i * 1.7, 1.3, _rose, 0.4);
  }
  Cel.part(c, Bk.circle(-3.8, 0, 1.2), 0xFFD8D4E0, ow: 0.5, d: 0.4, h: 0.3);
  Cel.part(c, Path()..addRRect(RRect.fromLTRBR(3, -3.2, 4.6, 3.2, const Radius.circular(0.8))), 0xFFD8D4E0,
      ow: 0.6, d: 0.5, h: 0.3);
  // slender faceted glass blade
  LK.crystal(c, 4.6, 0, 0, 18.4, 3.6, lit: 0xFFFFE6F2, dark: 0xFFD0609A, core: 0xFF8CC0, ow: 0.8);
}

void _shard(Canvas c) =>
    LK.crystal(c, -2.4, 0, 0, 4.8, 2.4, lit: 0xFFFFE6F2, dark: 0xFFD0609A, core: 0xFF8CC0, ow: 0.6);
