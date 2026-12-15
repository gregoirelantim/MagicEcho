// Hakon: wide-brim trapper hat / heavy crossbow / fur collar + bear trap on
// the belt. Size M. Leather brown + amber. The tooth necklace grows live at
// 5 / 15 / 30 trophies (HeroVisual.trophies).
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';
import '../hero_art.dart' show HeroVisual;
import '../hero_rig.dart';
import 'look_kit.dart';

const int _leather = 0xFF8A5A2B;
const int _dark = 0xFF3B2A1A;
const int _amber = 0xFFE8C36A;
const int _fur = 0xFF7A6448;
const int _furLt = 0xFFB89C74;
const int _iron = 0xFF5C5A58;
const int _wood = 0xFF6A4424;
const double _pi = math.pi;

const HeroLook hakonLook = HeroLook(
  id: 'hakon',
  poses: [Pose.basic, Pose.crouch, Pose.crouch, Pose.raise, Pose.throwFlick, Pose.charge],
  headgearSlot: 'wide-brim hat',
  heldSlot: 'heavy crossbow',
  backSlot: 'fur collar + bear trap',
  sizeClass: 'medium',
  primary: _leather,
  secondary: _amber,
  glow: 0xFFB347,
  ambient: Ambient.hunt,
  grip: Grip.crossbow,
  body: PartDef(Rect.fromLTRB(-19, -19, 15, 19), _body),
  back: PartDef(Rect.fromLTRB(-36, -21, 8, 21), _back),
  face: PartDef(Rect.fromLTRB(-8, -9, 17, 9), _face),
  headgear: PartDef(Rect.fromLTRB(-18, -20, 20, 20), _hat),
  weapon: PartDef(Rect.fromLTRB(-12, -18, 38, 18), _crossbow),
  pad: PartDef(Rect.fromLTRB(-10, -9, 10, 9), _pad),
  boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _boot),
  castX: 33,
  padY: 15,
  shoulderY: 11.5,
  armW: 4.6,
  sleeve: 0xFF6A4424,
  hand: 0xFF4A3220,
  live: _necklace,
  dangles: [
    Dangle(Anchor.head, -6, -18.5, 5,
        width: 0.8, cord: 0xFF8A6A44, bead: PartDef(Rect.fromLTRB(-3, -2, 3, 2), _tooth), phase: 0.4),
    Dangle(Anchor.weapon, 4, 5, 5, width: 0.8, cord: 0xFF8A6A44, phase: 1.7),
  ],
  glows: [
    GlowPt(Anchor.head, 12.6, -2.8, 2.2, 0xFFD27A, a: 0.85, pulse: 0.1),
    GlowPt(Anchor.head, 12.6, 2.8, 2.2, 0xFFD27A, a: 0.85, pulse: 0.1),
    GlowPt(Anchor.weapon, 30, 0, 5, 0xFFB347, a: 0.55),
  ],
);

void _boot(Canvas c) {
  Cel.part(c, Bk.oval(0, 0, 4.6, 3.1), 0xFF3A2614, d: 1.6, h: 0.8);
  Cel.seg(c, -1.2, -2.6, -1.2, 2.6, _furLt, 0.7);
}

void _back(Canvas c) {
  // bear trap hanging at the back of the belt (open jaws, iron teeth)
  const tx = -24.0, ty = 6.0;
  final ring = Bk.circle(tx, ty, 8.2);
  Cel.part(c, ring, _iron, ow: 1.1, d: 1.6, h: 0.8, hiC: 0xFFB0AAA0);
  Cel.fill(c, Bk.circle(tx, ty, 5.4), 0xFF1A1410);
  for (var i = 0; i < 12; i++) {
    final a = i / 12 * 2 * _pi;
    final p = LK.rpoly(tx + math.cos(a) * 5.6, ty + math.sin(a) * 5.6, a + _pi, [0, -1.1, 2.6, 0, 0, 1.1]);
    Cel.fill(c, p, 0xFFD8D0C0);
  }
  Cel.part(c, Bk.oval(tx, ty, 1.8, 1.4), 0xFF8A8478, ow: 0.5, d: 0.5, h: 0.3);
  Cel.seg(c, tx + 8, ty - 1, -14, 2, 0xFF5A4A3A, 1.3);
  // short travelling cape under the fur collar
  final p = Path()
    ..moveTo(5, -13)
    ..quadraticBezierTo(-8, -17, -18, -14)
    ..lineTo(-23, -8)
    ..lineTo(-21, -3)
    ..lineTo(-25, 1)
    ..lineTo(-21, 5)
    ..quadraticBezierTo(-12, 16, 5, 13)
    ..close();
  Cel.part(c, p, 0xFF4E3A26, d: 3, h: 1.4, hiC: 0xFF8A6A48);
  for (final s in const [-1.0, 1.0]) {
    Cel.stroke(c, Bk.curve([-2, s * 7, -11, s * 9, -19, s * 7]), 0xFF2A1C10, 0.8);
  }
  // fur collar: shaggy ring over the shoulders (drawn on the back so the
  // body overlaps its front)
  final rng = ArtRng(71);
  for (var i = 0; i < 22; i++) {
    final a = _pi * 0.42 + i / 21 * _pi * 1.16;
    final r = 13.5 + rng.next() * 2.2;
    final tuft = Bk.leaf(math.cos(a) * 9, math.sin(a) * 9, a, r - 7, 3.4 + rng.next());
    Cel.part(c, tuft, i.isEven ? _fur : 0xFF66523A, ow: 0.8, d: 1.0, h: 0.6, hiC: _furLt);
  }
}

void _body(Canvas c) {
  final p = Bk.smooth([10, 0, 8, -11, 0, -14, -8, -12, -10.5, 0, -8, 12, 0, 14, 8, 11]);
  Cel.part(c, p, _leather, d: 3.4, h: 1.8, hiC: 0xFFC8925A);
  // padded hunting jerkin with stitched seams
  final j = Bk.smooth([9, 0, 6.5, -9, -2, -11, -8.5, -7.5, -9.5, 0, -8.5, 7.5, -2, 11, 6.5, 9]);
  Cel.part(c, j, 0xFF6E4524, ow: 0.9, d: 2.0, h: 1.0, hiC: 0xFFB07A44);
  LK.dashes(c, Bk.oval(-0.5, 0, 7, 8.8), 0xFFC8A070, 0.4);
  // bolt bandolier across the chest (left shoulder -> right hip)
  final st = Path()
    ..moveTo(8, -11)
    ..lineTo(-8, 12);
  Cel.stroke(c, st, kInk, 3.6);
  Cel.stroke(c, st, _dark, 2.4);
  for (var i = 0; i < 5; i++) {
    final u = 0.12 + i * 0.18;
    final x = 8 - 16 * u, y = -11 + 23 * u;
    Cel.part(c, LK.rpoly(x, y, -0.6, [-0.8, -2.6, 0.8, -2.6, 0.8, 2.6, -0.8, 2.6]), 0xFFB8B0A0, ow: 0.4, d: 0.3, h: 0.2);
    Cel.fill(c, Bk.circle(x - 1.6, y - 2.2, 0.8), _amber);
  }
  // belt pouches
  for (final s in const [-1.0, 1.0]) {
    Cel.part(c, Bk.oval(-6, s * 13.5, 3.2, 2.6), _dark, ow: 0.9, d: 1.1, h: 0.6);
    Cel.part(c, Bk.circle(-4.6, s * 13.5, 0.8), _amber, ow: 0.4, d: 0.3, h: 0.2);
  }
}

void _pad(Canvas c) {
  // fur shoulder tufts
  final rng = ArtRng(5);
  for (var i = 0; i < 6; i++) {
    final a = -0.4 + i * 0.32 + rng.signed() * 0.1;
    Cel.part(c, Bk.leaf(-2, 0, a + _pi * 0.5, 8 + rng.next() * 2, 4), i.isEven ? _fur : 0xFF66523A,
        ow: 0.8, d: 1.0, h: 0.6, hiC: _furLt);
  }
  Cel.part(c, Bk.oval(0, 0, 5.6, 4.6), 0xFF6E5A40, ow: 0.9, d: 1.4, h: 0.8, hiC: _furLt);
}

void _face(Canvas c) {
  // stubbled jaw and nose peeking past the brim, scarf knot at the neck
  Cel.part(c, Bk.oval(9, 0, 6.2, 7.2), 0xFFB07A58, ow: 1.0, d: 1.8, h: 0.8, hiC: 0xFFE0B090);
  Cel.part(c, Bk.oval(13.6, 0, 2.2, 1.8), 0xFFC08A66, ow: 0.6, d: 0.6, h: 0.4);
  final beard = Path()..addArc(Rect.fromCircle(center: const Offset(9, 0), radius: 6.6), -1.2, 2.4);
  Cel.stroke(c, beard, 0xFF4A3220, 1.6);
  Cel.part(c, Bk.oval(1, 0, 4.4, 7.6), 0xFF8A3A24, ow: 0.9, d: 1.2, h: 0.6, hiC: 0xFFC8603A);
}

void _hat(Canvas c) {
  // wide round brim (dominant silhouette), creased crown, amber band,
  // a tuft of feathers tucked in the band
  final brim = Bk.oval(1, 0, 16.5, 17.5);
  Cel.part(c, brim, 0xFF5A3C20, d: 3.2, h: 1.6, hiC: 0xFF9A6E40);
  // brim rolled edge + stitching
  c.save();
  c.clipPath(brim);
  Cel.stroke(c, Bk.oval(1, 0, 16.5, 17.5), 0xFF3A2614, 2.2);
  c.restore();
  LK.dashes(c, Bk.oval(1, 0, 14, 15), 0xFF9A7448, 0.45);
  // shadow cast by the crown on the brim (light from top-left)
  Cel.fill(c, Bk.oval(2.6, 2.4, 10.5, 10), 0x55120A04);
  final crown = Bk.smooth([10, 0, 8, -8, 0, -10.5, -8, -8, -10, 0, -8, 8, 0, 10.5, 8, 8]);
  Cel.part(c, crown, 0xFF6E4A28, d: 2.4, h: 1.4, hiC: 0xFFB08050);
  Cel.stroke(c, Bk.curve([7, 0, 0, 0.6, -7, 0]), 0xFF3A2614, 1.2);
  final band = Bk.oval(0, 0, 10.2, 10.6);
  Cel.stroke(c, band, kInk, 3.0);
  Cel.stroke(c, band, _amber, 1.6);
  Cel.stroke(c, Bk.oval(0, 0, 10.2, 10.6).shift(const Offset(-0.3, -0.4)), 0xFFFFF0C0, 0.4);
  for (var i = 0; i < 3; i++) {
    final a = _pi * 0.78 + i * 0.22;
    LK.feather(c, math.cos(a) * 10, math.sin(a) * 10, a + 0.3, 9, 3, i == 1 ? 0xFFE8C36A : 0xFF8A6A44, 0xFF3A2614,
        ow: 0.7);
  }
}

void _crossbow(Canvas c) {
  // stock -11..18, steel prod across at x 26, bolt groove, amber bolt
  final stock = Path()
    ..moveTo(-11, -2.6)
    ..lineTo(-4, -3.2)
    ..lineTo(22, -2.2)
    ..lineTo(30, -1.6)
    ..lineTo(30, 1.6)
    ..lineTo(22, 2.2)
    ..lineTo(-4, 3.2)
    ..lineTo(-11, 2.6)
    ..close();
  Cel.part(c, stock, _wood, ow: 1.1, d: 1.4, h: 0.8, hiC: 0xFFB07A44);
  Cel.seg(c, -9, 0, 28, 0, 0xFF3A2410, 0.7);
  // iron furniture
  for (final x in const [-2.0, 12.0]) {
    Cel.part(c, LK.rpoly(x, 0, 0, [-1, -3.6, 1, -3.6, 1, 3.6, -1, 3.6]), _iron, ow: 0.6, d: 0.6, h: 0.4);
  }
  // prod (recurved limbs) + string
  final prod = LK.taper([25, -16.5, 28, -9, 29.5, 0, 28, 9, 25, 16.5], 2.2, 2.2);
  Cel.part(c, prod, 0xFF8A8478, ow: 1.0, d: 0.9, h: 0.6, hiC: 0xFFE0DACE);
  Cel.stroke(c, Path()..moveTo(25, -16.5)..lineTo(14, 0)..lineTo(25, 16.5), 0xFFE8DCC0, 0.6);
  // loaded bolt
  Cel.seg(c, 14, 0, 35.5, 0, 0xFF4A3220, 1.6);
  final head = LK.rpoly(35, 0, 0, [0, -1.8, 3.4, 0, 0, 1.8]);
  Cel.part(c, head, _amber, ow: 0.6, d: 0.4, h: 0.3, hiC: 0xFFFFF0C0);
  LK.feather(c, 15.5, 0, _pi, 4, 2.4, 0xFFE8C36A, 0xFF3A2614, ow: 0.5);
  Cel.spec(c, 4, -1.6, 3, 0.4);
}

void _tooth(Canvas c) {
  Cel.part(c, LK.rpoly(-2, 0, 0, [0, -1.2, 4.2, 0, 0, 1.2]), 0xFFF0E8D8, ow: 0.5, d: 0.4, h: 0.3);
}

// Tooth necklace around the collar: 3 teeth, +3 at 5, +4 at 15, golden
// fang + amber glow at 30 trophies. Drawn live so it grows mid-match.
void _necklace(Canvas c, HeroVisual v, int stage) {
  if (stage != 1) return;
  final n = v.trophies;
  final tier = n >= 30 ? 3 : (n >= 15 ? 2 : (n >= 5 ? 1 : 0));
  final count = const [3, 5, 7, 9][tier];
  final arc = const [0.7, 1.15, 1.6, 1.95][tier];
  const cx = 2.0, r = 15.2;
  // cord hanging just below the brim edge, in front of the chest
  final cord = Path()..addArc(Rect.fromCircle(center: const Offset(cx, 0), radius: r), -arc / 2 - 0.12, arc + 0.24);
  Cel.stroke(c, cord, kInk, 1.8);
  Cel.stroke(c, cord, 0xFF8A6A44, 0.8);
  for (var i = 0; i < count; i++) {
    final a = count == 1 ? 0.0 : -arc / 2 + arc * i / (count - 1);
    final x = cx + math.cos(a) * r, y = math.sin(a) * r;
    final big = tier == 3 && i == count ~/ 2;
    final len = big ? 7.5 : (i.isEven ? 5.2 : 4.2) + tier * 0.4;
    final w = big ? 1.9 : 1.4;
    final p = LK.rpoly(x, y, a, [0, -w, len, 0, 0, w]);
    Cel.ink(c, p, 0.5);
    Cel.fill(c, p, big ? 0xFFFFD27A : 0xFFF4ECDC);
    Cel.fill(c, LK.rpoly(x, y, a, [0, 0, len, 0, 0, w]), big ? 0xFFC8902A : 0xFFC0B4A0);
  }
  if (tier >= 1) {
    final g = tier == 3 ? 0.55 + 0.25 * math.sin(v.time * 3) : 0.12 * tier + 0.1;
    Fx.glow(c, cx + r + 3, 0, 6 + tier * 3.0, 0xFFB347, g);
  }
}
