// Vhar: wild white mane / twin bearded axes / bare ash-pale shoulders with red
// war paint that glows brighter as HP drops (HeroVisual.hpFrac), wolf pelt
// on the back. Size L. Blood red + ash.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_art.dart' show HeroVisual;
import '../hero_rig.dart';
import 'look_kit.dart';

const int _skin = 0xFFB4A49A;
const int _ash = 0xFF5E5650;
const int _red = 0xFFB0202A;
const int _hair = 0xFFF6F2EA;
const int _peltC = 0xFF6A5E54;
const double _pi = math.pi;

const HeroLook vharLook = HeroLook(
  id: 'vhar',
  poses: [Pose.basic, Pose.charge, Pose.spin, Pose.raise, Pose.cross, Pose.cross],
  headgearSlot: 'wild white mane',
  heldSlot: 'twin axes',
  backSlot: 'wolf pelt',
  sizeClass: 'large',
  primary: _red,
  secondary: _ash,
  glow: 0xFF3A2A,
  ambient: Ambient.blood,
  grip: Grip.daggers,
  gripSplay: 0.3,
  scale: 1.1,
  body: PartDef(Rect.fromLTRB(-19, -22, 15, 22), _body),
  back: PartDef(Rect.fromLTRB(-40, -22, 6, 22), _pelt),
  face: PartDef(Rect.fromLTRB(-4, -9, 18, 9), _face),
  headgear: PartDef(Rect.fromLTRB(-20, -14, 13, 14), _mane),
  lock: PartDef(Rect.fromLTRB(-22, -4, 3, 4), _braid),
  weapon: PartDef(Rect.fromLTRB(-5, -9, 30, 9), _axe),
  boot: PartDef(Rect.fromLTRB(-7, -5, 7, 5), _boot),
  castX: 24,
  lockX: -8,
  lockY: 7,
  bootY: 7,
  shoulderY: 15.5,
  armW: 6.0,
  sleeve: _skin,
  hand: 0xFF4A3A30,
  handR: 1.2,
  live: _warPaint,
  dangles: [
    Dangle(Anchor.body, -7, -14, 5, width: 0.9, cord: 0xFF8A6A50, bead: PartDef(Rect.fromLTRB(-3, -2, 3, 2), _boneBead), phase: 0.9),
  ],
  glows: [
    GlowPt(Anchor.head, 12.6, -3, 2.4, 0xFF5A40, a: 0.9, pulse: 0.15),
    GlowPt(Anchor.head, 12.6, 3, 2.4, 0xFF5A40, a: 0.9, pulse: 0.15),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 5.2, 3.6), 0xFF3A2E26, d: 1.6, h: 0.8);
  Cel.seg(c, -1.4, -3, -1.4, 3, _peltC, 0.9);
}

void _pelt(Canvas c) {
  // wolf pelt over the back: head + paws trailing, shaggy edge
  final p = Path()
    ..moveTo(4, -14)
    ..quadraticBezierTo(-8, -19, -20, -16)
    ..lineTo(-26, -19)
    ..lineTo(-27, -13)
    ..quadraticBezierTo(-33, 0, -27, 13)
    ..lineTo(-26, 19)
    ..lineTo(-20, 16)
    ..quadraticBezierTo(-8, 19, 4, 14)
    ..close();
  Cel.part(c, p, _peltC, d: 3.6, h: 1.6, hiC: 0xFFA89A8C);
  final rng = ArtRng(13);
  for (var i = 0; i < 16; i++) {
    final yy = -15 + i * 2.0;
    final x = -24 - math.cos(yy / 16 * _pi / 2) * 6 + rng.next() * 2;
    Cel.part(c, Bk.leaf(x, yy, _pi + yy / 30, 5 + rng.next() * 3, 2.4), i.isEven ? _peltC : 0xFF544A42,
        ow: 0.7, d: 0.7, h: 0.4, hiC: 0xFFA89A8C);
  }
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-2, s * 7, -12, s * 10, -22, s * 8]), 0xFF3A322C, 0.9);
  }
  // wolf head at the nape (ears + snout pointing back)
  final head = Bk.smooth([-30, 0, -27, -5, -22, -5.5, -20, 0, -22, 5.5, -27, 5]);
  Cel.part(c, head, 0xFF7A6E64, ow: 1.0, d: 1.4, h: 0.8, hiC: 0xFFB8AA9C);
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, LK.rpoly(-22, s * 4.4, s * 0.9, [0, -1.6, 4, 0, 0, 1.6]), 0xFF5A4E46, ow: 0.6, d: 0.4, h: 0.3);
  }
  Cel.fill(c, Bk.oval(-30.5, 0, 1.4, 1.1), 0xFF141010);
}

void _body(Canvas c) {
  // bare broad chest + shoulders (skin), ash scars, fur loincloth belt
  final p = Bk.smooth([11, 0, 8.5, -14, -1, -17.5, -9, -14.5, -11.5, 0, -9, 14.5, -1, 17.5, 8.5, 14]);
  Cel.part(c, p, _skin, d: 3.6, h: 1.6, hiC: 0xFFE0D2C8);
  // muscle definition
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([7, s * 1.5, 3, s * 7, -3, s * 10]), 0xFFA89C94, 0.8);
    Cel.stroke(c, Bk.curve([3, s * 12, -2, s * 14.5, -7, s * 13.5]), 0xFFA89C94, 0.7);
  }
  Cel.stroke(c, Bk.curve([8, 0, 0, 0, -8, 0]), 0xFFB8ACA4, 0.6);
  // ash smears
  Cel.fill(c, Bk.oval(-4, -9, 3.6, 2.2), 0x445E5650);
  Cel.fill(c, Bk.oval(-5, 8, 3.0, 2.0), 0x445E5650);
  // belt of bone + fur
  final belt = Bk.curve([-7.5, -14, -9.5, 0, -7.5, 14]);
  Cel.stroke(c, belt, kInk, 4.4);
  Cel.stroke(c, belt, 0xFF4A3A30, 3.0);
  for (final y in const [-9.0, -3.0, 3.0, 9.0]) {
    Cel.part(c, Bk.oval(-9.2, y, 1.3, 1.8), 0xFFE8E0D0, ow: 0.5, d: 0.4, h: 0.3);
  }
}

void _face(Canvas c) {
  // brow, red war-paint band across the eyes, braided white beard forward
  Cel.part(c, Bk.oval(9, 0, 6.4, 7.4), _skin, ow: 1.0, d: 1.8, h: 0.8, hiC: 0xFFFFFAF4);
  final band = Path()
    ..moveTo(7.6, -7.2)
    ..quadraticBezierTo(11.2, -3.6, 11.2, 0)
    ..quadraticBezierTo(11.2, 3.6, 7.6, 7.2)
    ..lineTo(10.6, 7.0)
    ..quadraticBezierTo(14.2, 3.6, 14.2, 0)
    ..quadraticBezierTo(14.2, -3.6, 10.6, -7.0)
    ..close();
  Cel.part(c, band, _red, ow: 0.9, d: 0.9, h: 0.5, hiC: 0xFFE8503A);
  final beard = Bk.smooth([18.4, 0, 16.6, -3.6, 13.4, -4.2, 12.4, 0, 13.4, 4.2, 16.6, 3.6]);
  Cel.part(c, beard, _hair, ow: 1.0, d: 1.2, h: 0.7, hiC: 0xFFFFFFFF);
  for (final y in const [-2.0, 0.0, 2.0]) {
    Cel.stroke(c, Bk.curve([13.6, y * 1.3, 15.6, y * 1.1, 17.6, y * 0.5]), 0xFFB8B0A8, 0.5);
  }
  Cel.part(c, Bk.circle(17.6, 0, 1.1), _red, ow: 0.4, d: 0.3, h: 0.2);
}

void _mane(Canvas c) {
  // wild white mane: spiky locks swept back from the brow, kept compact
  // (75 %) so the red face band and the painted shoulders show
  c.save();
  c.translate(-1.5, 0);
  c.scale(0.75);
  final rng = ArtRng(9);
  for (var i = 0; i < 15; i++) {
    final a = _pi * 0.5 + i / 14 * _pi;
    final len = 5.0 + rng.next() * 4 + (math.cos(a) < -0.6 ? 4 : 0);
    final x = math.cos(a) * 6, y = math.sin(a) * 7;
    Cel.part(c, Bk.leaf(x, y, a + rng.signed() * 0.15, len, 3.6), i.isEven ? _hair : 0xFFCFC8BE,
        ow: 0.8, d: 0.8, h: 0.5, hiC: 0xFFFFFFFF);
  }
  final top = Bk.smooth([9.5, 0, 7.5, -7.5, 0, -9.5, -7.5, -7.5, -9.5, 0, -7.5, 7.5, 0, 9.5, 7.5, 7.5]);
  Cel.part(c, top, _hair, d: 2.4, h: 1.4, hiC: 0xFFFFFFFF);
  for (var i = 0; i < 3; i++) {
    final yy = -5.0 + i * 5.0;
    Cel.stroke(c, Bk.curve([6, yy * 0.6, -1, yy, -8, yy * 1.1]), 0xFFC8C0B6, 0.5);
  }
  c.restore();
}

void _braid(Canvas c) {
  final p = LK.taper([0, 0, -7, 0.8, -14, 0, -20, 0.8], 3.6, 2.4);
  Cel.part(c, p, _hair, ow: 0.8, d: 0.8, h: 0.5, hiC: 0xFFFFFFFF);
  for (final x in const [-5.0, -10.0, -15.0]) {
    Cel.seg(c, x, -1.6, x - 1.4, 1.6, 0xFFB0A89E, 0.5);
  }
  Cel.part(c, Bk.circle(-20.5, 0.8, 1.4), _red, ow: 0.5, d: 0.4, h: 0.3);
}

void _axe(Canvas c) {
  // wrapped haft -4..20, bearded blade on the outer side (+y), back spike
  final haft = LK.rpoly(-4, 0, 0, [0, -1.6, 25, -1.4, 25, 1.4, 0, 1.6]);
  Cel.part(c, haft, 0xFF5A4030, ow: 1.0, d: 0.7, h: 0.4, hiC: 0xFF9A7454);
  for (var i = 0; i < 4; i++) {
    Cel.seg(c, -2 + i * 2.2, -1.6, -1 + i * 2.2, 1.6, _red, 0.7);
  }
  final blade = Path()
    ..moveTo(15, 1.2)
    ..quadraticBezierTo(15, 6, 12, 8.6)
    ..quadraticBezierTo(19, 8.2, 26.5, 4.2)
    ..quadraticBezierTo(24, 2.2, 24, 1.2)
    ..close();
  Cel.part(c, blade, 0xFF8A8A90, ow: 1.1, d: 1.0, h: 0.7, hiC: 0xFFE8E8F0);
  Cel.stroke(c, Bk.curve([12.6, 8.3, 19, 7.8, 26, 4.2]), 0xFFF4F4FA, 0.6);
  Cel.emitLine(c, Bk.curve([16, 2.6, 19, 4.6, 22.5, 3.4]), 0xFF3A2A, 0.5);
  final spike = LK.rpoly(20, -1.2, -_pi / 2, [0, -1.4, 4.4, 0, 0, 1.4]);
  Cel.part(c, spike, 0xFF6A6A70, ow: 0.7, d: 0.5, h: 0.3);
  Cel.part(c, LK.rpoly(25, 0, 0, [0, -1.6, 2.6, 0, 0, 1.6]), 0xFF6A6A70, ow: 0.6, d: 0.4, h: 0.3);
}

void _boneBead(Canvas c) {
  Cel.part(c, LK.rpoly(-2.5, 0, 0, [0, -1.2, 5, 0, 0, 1.2]), 0xFFF0E8D8, ow: 0.5, d: 0.4, h: 0.3);
}

// Red war paint on the shoulders / chest and across the mane: dull at full
// HP, burning bright under 50 %, pulsing under 25 %.
void _warPaint(Canvas c, HeroVisual v, int stage) {
  final miss = (1 - v.hpFrac).clamp(0.0, 1.0);
  final heat = miss < 0.5 ? miss * 0.8 : 0.4 + (miss - 0.5) * 1.2;
  final pulse = miss > 0.75 ? 0.5 + 0.5 * math.sin(v.time * 9) : 1.0;
  final glowA = (0.15 + 0.85 * heat) * (0.7 + 0.3 * pulse);
  final col = mixC(0xFF7A1A20, 0xFFFF4A30, heat);
  if (stage == 0) {
    for (final s in const [-1.0, 1.0]) {
      // three claw stripes on each shoulder + a chest chevron
      for (var i = 0; i < 3; i++) {
        final y0 = s * (10.5 + i * 2.2);
        final p = Bk.curve([5, y0, 0, y0 + s * 1.2, -5, y0 + s * 0.4]);
        Cel.stroke(c, p, col, 1.3);
        if (heat > 0.05) Fx.glow(c, 0, y0 + s * 0.8, 4.5, 0xFF3A2A, glowA * 0.45);
      }
      Cel.stroke(c, Bk.curve([9, 0, 5, s * 4.5, 1, s * 6.5]), col, 1.4);
    }
    if (heat > 0.05) Fx.glow(c, 5, 0, 7, 0xFF3A2A, glowA * 0.5);
  } else {
    // the face band heats up (over the baked red band, eyes level)
    if (heat > 0.05) {
      Cel.stroke(c, Bk.curve([10.6, -7.6, 14.4, 0, 10.6, 7.6]), withA(col, heat.clamp(0.0, 1.0)), 1.6);
      Fx.glow(c, 13, 0, 6, 0xFF3A2A, glowA * 0.55);
    }
    if (miss > 0.5) Fx.glow(c, 0, 0, 30, 0xFF2A1A, (miss - 0.5) * 0.35 * pulse);
  }
}
