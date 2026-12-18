// v3 hero looks: data entries + part painters for the modular rig (hero_rig).
// Adding a hero = one HeroLook entry + its few part painters.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';
import 'cel_kit.dart';
import 'hero_rig.dart';
import 'looks/dombart.dart';
import 'looks/glacius.dart';
import 'looks/hakon.dart';
import 'looks/kael.dart';
import 'looks/lioba.dart';
import 'looks/morga.dart';
import 'looks/nyx.dart';
import 'looks/rikko.dart';
import 'looks/sumi.dart';
import 'looks/sylve.dart';
import 'looks/umbra.dart';
import 'looks/vesper.dart';
import 'looks/vhar.dart';
import 'looks/zekka.dart';

const int _gold = 0xFFE8B048;
const int _copper = 0xFFD08A42;
const double _pi = math.pi;

class HeroLooks {
  /// Looks by hero index (null = still on the v2 rig).
  static const List<HeroLook?> byIndex = [
    pyra, glaciusLook, sylveLook, umbraLook, brann, kaelLook, vesperLook, //
    hakonLook, morgaLook, rikkoLook, vharLook, nyxLook, //
    dombartLook, zekkaLook, liobaLook, sumiLook,
  ];

  static HeroLook? of(int heroIndex) =>
      heroIndex >= 0 && heroIndex < byIndex.length ? byIndex[heroIndex] : null;

  // ================================================================= Pyra
  static const HeroLook pyra = HeroLook(
    id: 'pyra',
    poses: [Pose.basic, Pose.sweep, Pose.slam, Pose.raise, Pose.push, Pose.push],
    headgearSlot: 'pointed witch hat',
    heldSlot: 'staff + lantern',
    backSlot: 'swallow-tail robe',
    sizeClass: 'medium',
    primary: 0xFFB01F2E,
    secondary: _gold,
    glow: 0xFF7A1A,
    ambient: Ambient.embers,
    grip: Grip.staff,
    body: PartDef(Rect.fromLTRB(-18, -19, 15, 19), _pyraBody),
    back: PartDef(Rect.fromLTRB(-47, -20, 9, 20), _pyraBack),
    face: PartDef(Rect.fromLTRB(-22, -16, 20, 16), _pyraFace),
    headgear: PartDef(Rect.fromLTRB(-23, -22, 16, 22), _pyraHat),
    headTip: PartDef(Rect.fromLTRB(-27, -8, 4, 10), _pyraHatTip),
    weapon: PartDef(Rect.fromLTRB(-26, -12, 53, 12), _pyraStaff),
    lock: PartDef(Rect.fromLTRB(-30, -6, 4, 6), _pyraBraid),
    boot: PartDef(Rect.fromLTRB(-6, -5, 6, 5), _pyraBoot),
    headTipX: -4.5,
    sleeve: 0xFFA01E30,
    hand: 0xFF5A3420,
    dangles: [
      Dangle(Anchor.weapon, 34, 5.5, 6.5,
          width: 0.8, cord: 0xFFB08A48, bead: PartDef(Rect.fromLTRB(-4, -4, 4, 4), _lantern), beadGlow: 0xFF7A1A),
      Dangle(Anchor.head, -4, -16.5, 4.5,
          width: 0.6, bead: PartDef(Rect.fromLTRB(-2.5, -2.5, 2.5, 2.5), _emberCharm), beadGlow: 0xFF5A10, phase: 1),
      Dangle(Anchor.head, -4, 16.5, 4.5,
          width: 0.6, bead: PartDef(Rect.fromLTRB(-2.5, -2.5, 2.5, 2.5), _emberCharm), beadGlow: 0xFF5A10, phase: 2),
      Dangle(Anchor.body, -6, -13, 5, width: 1.1, cord: 0xFFC8283A, phase: 0.5),
      Dangle(Anchor.body, -6, 13, 5, width: 1.1, cord: 0xFFC8283A, phase: 2.5),
    ],
    glows: [
      GlowPt(Anchor.head, 14.6, -3.1, 3.2, 0xFFB040, a: 0.9, pulse: 0.1),
      GlowPt(Anchor.head, 14.6, 3.1, 3.2, 0xFFB040, a: 0.9, pulse: 0.1),
      GlowPt(Anchor.head, 2.8, 0, 5.5, 0xFF7A1A, a: 0.55),
      GlowPt(Anchor.weapon, 41, 0, 14, 0xFF6A10, a: 0.55),
      GlowPt(Anchor.weapon, 41, 0, 4.5, 0xFFE0A0, a: 0.8, pulse: 0.1),
    ],
  );

  static void _pyraBoot(Canvas c) {
    Cel.part(c, Bk.oval(0, 0, 4.4, 3), 0xFF2C1A22, d: 1.6, h: 0.8);
    Cel.part(c, Bk.oval(2.2, 0, 1.2, 1.6), _gold, ow: 0.6, d: 0.6, h: 0.4);
  }

  static void _pyraBack(Canvas c) {
    const base = 0xFFB01F2E;
    // dark lining peeking out under the tails
    final lining = Path()
      ..moveTo(5, -11.5)
      ..quadraticBezierTo(-10, -17.8, -26, -15.2)
      ..lineTo(-44, -10.5)
      ..quadraticBezierTo(-33, -5, -29, 0)
      ..quadraticBezierTo(-33, 5, -44, 10.5)
      ..lineTo(-26, 15.2)
      ..quadraticBezierTo(-10, 17.8, 5, 11.5)
      ..close();
    Cel.part(c, lining, 0xFF4A0E22, d: 2, h: 1);
    // underskirt panel between the tails (patterned)
    final under = Path()
      ..moveTo(-4, -6)
      ..lineTo(-30, -4)
      ..lineTo(-33, 0)
      ..lineTo(-30, 4)
      ..lineTo(-4, 6)
      ..close();
    Cel.part(c, under, 0xFF5E1830, ow: 0.8, d: 1.4, h: 0.8);
    for (var i = 0; i < 4; i++) {
      final xx = -9.0 - i * 5.5;
      Cel.stroke(c, Bk.poly([xx + 1.6, -2.2, xx, 0, xx + 1.6, 2.2], close: false), 0xFFB08A48, 0.6);
    }
    // outer swallow tails (two separate flaps)
    for (final s in const [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(5, s * 10.5)
        ..quadraticBezierTo(-10, s * 16.5, -25, s * 14)
        ..lineTo(-41, s * 9.5)
        ..quadraticBezierTo(-33, s * 5.5, -27, s * 2.2)
        ..quadraticBezierTo(-12, s * 3.4, 3, s * 2.5)
        ..close();
      Cel.part(c, p, base, d: 4, h: 2);
      Cel.stroke(c, Bk.curve([-2, s * 7, -14, s * 9.5, -27, s * 10]), Cel.sh(base, 0.6), 1.0);
      // gold hem + embroidered flames
      c.save();
      c.clipPath(p);
      c.clipRect(const Rect.fromLTRB(-50, -20, -19, 20));
      Cel.stroke(c, p, _gold, 3.4);
      Cel.stroke(c, p, 0xFF8A4A16, 0.6);
      c.restore();
      for (var i = 0; i < 3; i++) {
        final xx = -9.0 - i * 6.5, yy = s * (8.2 + i * 0.6);
        final fl = Bk.leaf(xx, yy, _pi + s * 0.25, 4.2, 1.5);
        Cel.fill(c, fl, _gold);
        Cel.emit(c, Bk.circle(xx - 2.4, yy, 0.6), 0xFF8A2A, 1.0);
      }
    }
  }

  static void _pyraBody(Canvas c) {
    const robe = 0xFF8E1A2A;
    // hip pouches + scroll case
    for (final s in const [-1.0, 1.0]) {
      Cel.part(c, Bk.oval(-4.5, s * 13, 3.4, 2.6), 0xFF5A3420, ow: 1.0, d: 1.3, h: 0.7);
      Cel.part(c, Bk.circle(-3.2, s * 13, 0.9), _gold, ow: 0.5, d: 0.4, h: 0.3);
    }
    final p = Bk.smooth([10, 0, 8, -10.5, 0, -13.5, -8, -11.5, -10.5, 0, -8, 11.5, 0, 13.5, 8, 10.5]);
    Cel.part(c, p, robe, d: 3.5, h: 1.8);
    // scalloped mantle over the shoulders, open at the front
    final m = Path();
    const n = 15;
    for (var i = 0; i <= n; i++) {
      final a = 0.7 + i * (2 * _pi - 1.4) / n;
      final r = i.isOdd ? 13.2 : 14.6;
      final px = math.cos(a) * r, py = math.sin(a) * r;
      if (i == 0) {
        m.moveTo(px, py);
      } else {
        m.lineTo(px, py);
      }
    }
    for (var i = n; i >= 0; i--) {
      final a = 0.7 + i * (2 * _pi - 1.4) / n;
      m.lineTo(-1 + math.cos(a) * 7, math.sin(a) * 7.5);
    }
    m.close();
    Cel.part(c, m, 0xFFA82234, d: 2.6, h: 1.3);
    c.save();
    c.clipPath(m);
    Cel.stroke(c, m, _gold, 1.8);
    c.restore();
    for (final a in const [1.6, 2.6, 3.14, 3.68, 4.7]) {
      final px = math.cos(a) * 10.2, py = math.sin(a) * 10.2;
      Cel.fill(c, Bk.leaf(px, py, a + _pi, 2.8, 1.1), _gold);
    }
    // high collar behind the head
    final col = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 9.6), _pi * 0.58, _pi * 0.84);
    Cel.stroke(c, col, kInk, 5.4);
    Cel.stroke(c, col, 0xFF3A0E1C, 3.6);
    Cel.stroke(c, col, _gold, 1.0);
  }

  static void _pyraFace(Canvas c) {
    // copper hair mass: shows around the back edge of the brim
    final hair = Path()
      ..moveTo(-2, -15)
      ..quadraticBezierTo(-16, -15, -20.5, -6)
      ..lineTo(-18, -3)
      ..lineTo(-21, 0)
      ..lineTo(-18, 3)
      ..lineTo(-20.5, 6)
      ..quadraticBezierTo(-16, 15, -2, 15)
      ..close();
    Cel.part(c, hair, 0xFFC85A26, d: 2.6, h: 1.4);
    for (final yy in const [-9.0, -4.0, 4.0, 9.0]) {
      Cel.stroke(c, Bk.curve([-6, yy * 1.2, -13, yy * 1.05, -18.5, yy * 0.75]), Cel.sh(0xFFC85A26, 0.5), 0.7);
    }
    const skin = 0xFFF2C29A;
    Cel.part(c, Bk.oval(11, 0, 6.3, 6.6), skin, d: 2, h: 1);
    Cel.fill(c, Bk.oval(16.9, 0, 1.3, 1.1), Cel.sh(skin, 0.3));
    Cel.spec(c, 17.1, -0.4, 0.5, 0.35, 0, 0xAAFFFFFF);
    final fr = Path()
      ..moveTo(5, -6.9)
      ..quadraticBezierTo(12, -8.2, 15, -4.2)
      ..lineTo(12.6, -2.4)
      ..lineTo(14.2, 0)
      ..lineTo(12.6, 2.4)
      ..lineTo(15, 4.2)
      ..quadraticBezierTo(12, 8.2, 5, 6.9)
      ..close();
    Cel.part(c, fr, 0xFFD0602A, ow: 1.0, d: 1.6, h: 1);
  }

  static void _pyraBraid(Canvas c) {
    const hair = 0xFFD0622A;
    for (var i = 3; i >= 0; i--) {
      final xx = -2.0 - i * 5.2, r = 3.3 - i * 0.35;
      Cel.part(c, Bk.oval(xx, 0, r * 1.15, r), hair, ow: 1.0, d: 1.4, h: 0.8);
      Cel.stroke(c, Bk.curve([xx + r * 0.6, -r * 0.8, xx - r * 0.3, 0, xx + r * 0.6, r * 0.8]), Cel.sh(hair, 0.55), 0.6);
    }
    Cel.part(c, Path()..addRect(const Rect.fromLTRB(-21.5, -2, -19, 2)), _gold, ow: 0.8, d: 0.8, h: 0.5);
    final tuft = Path()
      ..moveTo(-21.5, -2)
      ..quadraticBezierTo(-26, -2.6, -28, 1.2)
      ..quadraticBezierTo(-25, 1.6, -21.5, 2)
      ..close();
    Cel.part(c, tuft, hair, ow: 0.9, d: 1, h: 0.6);
  }

  static void _pyraHat(Canvas c) {
    const felt = 0xFF4E1A40;
    final pts = <double>[];
    for (var i = 0; i < 14; i++) {
      final a = i / 14 * 2 * _pi;
      final wob = 1 + 0.035 * math.sin(i * 2.7);
      pts
        ..add(-3 + math.cos(a) * 15 * wob)
        ..add(math.sin(a) * 17.6 * wob);
    }
    final b = Bk.smooth(pts);
    Cel.part(c, b, felt, d: 3.6, h: 1.8);
    // stitched seam near the brim edge
    final seam = Path()..addOval(Rect.fromCenter(center: const Offset(-3, 0), width: 25, height: 30));
    final dash = Path();
    for (final m in seam.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 2.6) {
        dash.addPath(m.extractPath(d, d + 1.3), Offset.zero);
      }
    }
    Cel.stroke(c, dash, Cel.hi(felt, 0.35), 0.5);
    Bk.ao(c, Bk.circle(-5, 0, 9.8), blur: 2.2, a: 0.6);
    // crown base with a patterned band and the ember gem
    Cel.part(c, Bk.circle(-5, 0, 8.4), 0xFF5E2048, d: 3, h: 1.6);
    final band = Path()..addArc(Rect.fromCircle(center: const Offset(-5, 0), radius: 7.3), -1.9, 3.8);
    Cel.stroke(c, band, kInk, 3.6);
    Cel.stroke(c, band, _gold, 2.0);
    for (var i = 0; i < 7; i++) {
      final a = -1.6 + i * 0.53;
      Cel.fill(c, Bk.circle(-5 + math.cos(a) * 7.3, math.sin(a) * 7.3, 0.45), 0xFF7A3A10);
    }
    Cel.part(c, Bk.oval(2.6, 0, 2.2, 2.5), 0xFFFF6A1A, ow: 0.9, d: 1, h: 0.6, hiC: 0xFFFFD080);
    Cel.spec(c, 2.2, -0.9, 0.7, 0.45);
  }

  static void _pyraHatTip(Canvas c) {
    final tp = Path()
      ..moveTo(1, -5.4)
      ..quadraticBezierTo(-12, -4.6, -19, -1)
      ..quadraticBezierTo(-23.5, 1.6, -21, 4.8)
      ..quadraticBezierTo(-19, 2.2, -16, 2.6)
      ..quadraticBezierTo(-9, 5, 1, 5.4)
      ..close();
    Cel.part(c, tp, 0xFF5E2048, d: 2.4, h: 1.2);
    Cel.stroke(c, Bk.curve([-2, -1.5, -10, -0.5, -16, 1.2]), Cel.sh(0xFF5E2048, 0.5), 0.7);
    Cel.part(c, Bk.circle(-21.2, 6.2, 1.8), _gold, ow: 0.8, d: 0.8, h: 0.5);
    Cel.spec(c, -21.7, 5.6, 0.5, 0.35);
  }

  static void _pyraStaff(Canvas c) {
    final sh = Path()..addRRect(RRect.fromLTRBR(-23, -1.8, 36, 1.8, const Radius.circular(1.8)));
    Cel.part(c, sh, 0xFF4E2C18, d: 1.6, h: 0.9);
    // spiral gold inlay
    for (var i = 0; i < 9; i++) {
      final xx = 9.0 + i * 2.6;
      Cel.seg(c, xx, -1.7, xx + 1.6, 1.7, 0xFFB08A48, 0.5);
    }
    // leather grip wrap
    Cel.part(c, Path()..addRect(const Rect.fromLTRB(-4, -2.2, 5, 2.2)), 0xFF2E1A10, ow: 0.8, d: 0.8, h: 0.4);
    for (var i = 0; i < 4; i++) {
      Cel.seg(c, -3.4 + i * 2.2, -2.2, -2.2 + i * 2.2, 2.2, 0xFF6A4428, 0.6);
    }
    for (final bx in const [-18.0, 6.5, 31.0]) {
      Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.3, -2.5, bx + 1.3, 2.5)), _gold, ow: 0.9, d: 1, h: 0.7);
    }
    Cel.part(c, Bk.poly([-23, -2, -26, 0, -23, 2]), _gold, ow: 0.8, d: 0.6, h: 0.4);
    for (final s in const [-1.0, 1.0]) {
      final cl = Path()
        ..moveTo(32, s * 1.6)
        ..quadraticBezierTo(37, s * 9.5, 47, s * 6)
        ..quadraticBezierTo(41, s * 6.2, 38, s * 2.2)
        ..close();
      Cel.part(c, cl, _gold, ow: 1.0, d: 1.2, h: 0.7);
      Cel.spec(c, 40, s * 6.4, 1.0, 0.4, 0.3);
    }
    final gem = Path()
      ..moveTo(35.5, 0)
      ..lineTo(41, -5.2)
      ..lineTo(46.5, 0)
      ..lineTo(41, 5.2)
      ..close();
    Cel.part(c, gem, 0xFFFF5A12, d: 2.4, h: 1.4, shC: 0xFFB0200A, hiC: 0xFFFFC060);
    Cel.seg(c, 35.5, 0, 46.5, 0, 0x66FFE0A0, 0.6);
    Cel.seg(c, 41, -5.2, 41, 5.2, 0x44FFE0A0, 0.5);
    Cel.spec(c, 39.6, -2, 1.5, 0.8, -0.7);
  }

  static void _lantern(Canvas c) {
    Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-3, -2.6, 3, 2.6, const Radius.circular(1))), 0xFF6A4A22,
        ow: 0.8, d: 0.8, h: 0.5);
    Cel.emit(c, Bk.oval(0, 0, 1.8, 1.6), 0xFF8A2A, 1.2);
    Cel.fill(c, Bk.circle(0, 0, 0.8), 0xFFFFE0A0);
    Cel.seg(c, -3, 0, 3, 0, 0xFFB08A48, 0.5);
  }

  static void _emberCharm(Canvas c) {
    final p = Path()
      ..moveTo(0, -1.8)
      ..lineTo(1.6, 0)
      ..lineTo(0, 1.8)
      ..lineTo(-1.6, 0)
      ..close();
    Cel.part(c, p, 0xFFFF6A1A, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFFFD080);
  }

  // ================================================================= Brann
  static const HeroLook brann = HeroLook(
    id: 'brann',
    poses: [Pose.basic, Pose.charge, Pose.brace, Pose.raise, Pose.sweep, Pose.slam],
    headgearSlot: 'horned helm',
    heldSlot: 'two-handed hammer',
    backSlot: 'fur cape',
    sizeClass: 'bruiser',
    primary: 0xFFC8622A,
    secondary: 0xFF8E9CAE,
    glow: 0x3FE8FF,
    ambient: Ambient.runes,
    grip: Grip.hammer,
    scale: 1.12,
    body: PartDef(Rect.fromLTRB(-20, -24, 17, 24), _brannBody),
    back: PartDef(Rect.fromLTRB(-42, -26, 7, 26), _brannCape),
    face: PartDef(Rect.fromLTRB(3, -15, 37, 15), _brannBeard),
    headgear: PartDef(Rect.fromLTRB(-16, -30, 18, 30), _brannHelm),
    weapon: PartDef(Rect.fromLTRB(-18, -19, 51, 19), _brannHammer),
    pad: PartDef(Rect.fromLTRB(-16, -16, 16, 16), _brannPad),
    boot: PartDef(Rect.fromLTRB(-7, -6, 7, 6), _brannBoot),
    padY: 19,
    bootX: 2,
    bootY: 8,
    shoulderY: 18,
    armW: 6.2,
    sleeve: 0xFF6E4A2E,
    hand: 0xFF8E9CAE,
    handR: 1.3,
    dangles: [
      Dangle(Anchor.head, 30, -4.2, 4,
          width: 1.4, cord: 0xFFC8622A, bead: PartDef(Rect.fromLTRB(-2, -2, 2, 2), _copperRing), phase: 0.3),
      Dangle(Anchor.head, 30, 4.2, 4,
          width: 1.4, cord: 0xFFC8622A, bead: PartDef(Rect.fromLTRB(-2, -2, 2, 2), _copperRing), phase: 1.9),
      Dangle(Anchor.weapon, -15, 0, 7,
          width: 0.9, cord: 0xFF9AA4B0, bead: PartDef(Rect.fromLTRB(-3, -3, 3, 3), _runeToken), beadGlow: 0x3FE8FF),
    ],
    glows: [
      GlowPt(Anchor.head, 11.8, -4.4, 3.2, 0x3FE8FF, a: 0.95, pulse: 0.1),
      GlowPt(Anchor.head, 11.8, 4.4, 3.2, 0x3FE8FF, a: 0.95, pulse: 0.1),
      GlowPt(Anchor.body, 0, -19, 7.5, 0x3FE8FF, a: 0.35),
      GlowPt(Anchor.body, 0, 19, 7.5, 0x3FE8FF, a: 0.35),
      GlowPt(Anchor.body, -6, 0, 6, 0x3FE8FF, a: 0.3),
      GlowPt(Anchor.weapon, 35.5, 0, 13, 0x3FE8FF, a: 0.45),
    ],
  );

  static void _brannBoot(Canvas c) {
    Cel.part(c, Bk.oval(0, 0, 5.4, 3.8), 0xFF4A2E1E, d: 1.8, h: 0.9);
    Cel.part(c, Bk.oval(3, 0, 2.4, 2.8), 0xFF8E9CAE, ow: 0.8, d: 1, h: 0.6);
    Cel.spec(c, 3.4, -1, 0.8, 0.4);
  }

  static void _brannCape(Canvas c) {
    const cloth = 0xFF3A4C62;
    final p = Path()
      ..moveTo(4, -16)
      ..quadraticBezierTo(-6, -22.5, -20, -22.5)
      ..lineTo(-31, -19)
      ..quadraticBezierTo(-34, 0, -31, 19)
      ..lineTo(-20, 22.5)
      ..quadraticBezierTo(-6, 22.5, 4, 16)
      ..close();
    Cel.part(c, p, cloth, d: 4.5, h: 2.2);
    for (final s in const [-1.0, 1.0]) {
      Cel.stroke(c, Bk.curve([-4, s * 9, -16, s * 12, -27, s * 12]), Cel.sh(cloth, 0.6), 1.2);
    }
    c.save();
    c.clipPath(p);
    Cel.stroke(c, p, _copper, 2.2);
    // knotwork band near the hem
    final band = Path()..addRect(const Rect.fromLTRB(-28, -21, -23.5, 21));
    Cel.fill(c, band, 0xFF2A3848);
    for (var i = -5; i < 5; i++) {
      final yy = i * 4.0;
      Cel.stroke(c, Bk.curve([-27.5, yy, -25.7, yy + 2, -24, yy + 4]), _copper, 0.7);
      Cel.stroke(c, Bk.curve([-24, yy, -25.7, yy + 2, -27.5, yy + 4]), _copper, 0.7);
    }
    c.restore();
    for (var i = -5; i <= 5; i++) {
      final yy = i * 3.9;
      final xx = -30.5 + (i * i) * 0.03;
      Cel.part(c, Bk.leaf(xx, yy, _pi + (i.isEven ? 0.18 : -0.18), 6.5, 2.6), 0xFFD8C6A0, ow: 0.9, d: 1.2, h: 0.7);
    }
  }

  static void _brannBody(Canvas c) {
    // belt gear: pouches + drinking horn
    for (final s in const [-1.0, 1.0]) {
      Cel.part(c, Bk.oval(-6, s * 17.5, 3.6, 2.8), 0xFF5A3A22, ow: 1.0, d: 1.3, h: 0.7);
      Cel.part(c, Bk.circle(-4.6, s * 17.5, 0.9), _copper, ow: 0.5, d: 0.4, h: 0.3);
    }
    final horn = Path()
      ..moveTo(-1, -19.5)
      ..quadraticBezierTo(-8, -23.5, -15, -20)
      ..lineTo(-14, -18.2)
      ..quadraticBezierTo(-8, -20.8, -2, -17.6)
      ..close();
    Cel.part(c, horn, 0xFFE6D4AE, ow: 0.9, d: 1, h: 0.6);
    Cel.part(c, Path()..addRect(const Rect.fromLTRB(-3.4, -20, -1.8, -17.4)), _copper, ow: 0.5, d: 0.4, h: 0.3);
    const leather = 0xFF74462A;
    final torso = Bk.smooth([13, 0, 10, -15, 0, -19, -11, -16, -14, 0, -11, 16, 0, 19, 10, 15]);
    Cel.part(c, torso, leather, d: 4, h: 2);
    // chainmail at the arm roots
    for (final s in const [-1.0, 1.0]) {
      final mail = Bk.oval(4, s * 14.5, 5.5, 3.6);
      Cel.part(c, mail, 0xFF6A7584, ow: 0.8, d: 1.4, h: 0.8);
      for (var i = 0; i < 4; i++) {
        Cel.stroke(c, Bk.curve([0.5 + i * 2.2, s * 12.5, 1.4 + i * 2.2, s * 14.5, 0.5 + i * 2.2, s * 16.5]),
            0xFF4A5462, 0.5);
      }
    }
    // runic back plates
    final pl = Bk.oval(-3, 0, 8.6, 11.5);
    Cel.part(c, pl, 0xFF8E9CAE, d: 2.6, h: 1.4, hiC: 0xFFD8E2EC);
    Cel.stroke(c, Bk.oval(-3, 0, 7.3, 10.2), _copper, 1.2);
    for (final yy in const [-5.0, 0.0, 5.0]) {
      Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-8.5, yy - 1.8, -3.5, yy + 1.8, const Radius.circular(0.6))),
          0xFF6A7584, ow: 0.6, d: 0.6, h: 0.4);
      Cel.emitLine(c, Bk.poly([-7.6, yy - 0.8, -6, yy + 0.8, -4.4, yy - 0.8], close: false), 0x3FE8FF, 0.6);
    }
    // fur collar behind the head
    final col = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 11.5), _pi * 0.55, _pi * 0.9);
    Cel.stroke(c, col, kInk, 7.8);
    Cel.stroke(c, col, 0xFFD8C6A0, 5.4);
    Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 12.6), _pi * 0.6, _pi * 0.8),
        0xFF9E8A66, 1.2);
  }

  static void _brannPad(Canvas c) {
    const steel = 0xFF95A4B6;
    Cel.part(c, Bk.circle(0, 0, 12.5), steel, d: 4.2, h: 2.4, hiC: 0xFFE6EEF6);
    // second lame toward the arm
    final lame = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 3), radius: 11.5), 0.15, 2.85);
    Cel.stroke(c, lame, kInk, 2.6);
    Cel.stroke(c, lame, Cel.sh(steel, 0.25), 1.4);
    final rim = Bk.circle(0, 0, 11.1);
    Cel.stroke(c, rim, kInk, 3.8);
    Cel.stroke(c, rim, _copper, 2.4);
    Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 11.1), -1.9, 1.4), 0xFFFFE0B0, 0.9);
    final plate = Path()..addRRect(RRect.fromLTRBR(-5.5, -6, 5.5, 6, const Radius.circular(2)));
    Cel.part(c, plate, 0xFF6A7584, ow: 0.9, d: 1.4, h: 0.8);
    Cel.emitLine(c, Bk.poly([-2.2, -3.8, -2.2, 3.8], close: false), 0x3FE8FF, 0.9);
    Cel.emitLine(c, Bk.poly([-2.2, -2.6, 2.4, 0, -2.2, 2.6], close: false), 0x3FE8FF, 0.9);
    for (var i = 0; i < 6; i++) {
      final a = i / 6 * 2 * _pi + 0.3;
      Cel.part(c, Bk.circle(math.cos(a) * 11.1, math.sin(a) * 11.1, 1.0), 0xFFFFD8A0, ow: 0.5, d: 0.6, h: 0.3);
    }
    Cel.spec(c, 3.4, -7, 2.6, 1.1, 0.5);
  }

  static void _brannBeard(Canvas c) {
    const hair = 0xFFC8622A;
    final bd = Path()
      ..moveTo(6, -9.5)
      ..quadraticBezierTo(18, -13, 24.5, -7.5)
      ..lineTo(28.5, -5)
      ..lineTo(25.5, -2.4)
      ..lineTo(28.5, 0)
      ..lineTo(25.5, 2.4)
      ..lineTo(28.5, 5)
      ..lineTo(24.5, 7.5)
      ..quadraticBezierTo(18, 13, 6, 9.5)
      ..close();
    Cel.part(c, bd, hair, d: 3, h: 1.6);
    for (final yy in const [-6.0, -3.0, 0.0, 3.0, 6.0]) {
      Cel.stroke(c, Bk.curve([9, yy * 1.1, 17, yy * 1.05, 24, yy * 0.8]), Cel.sh(hair, 0.55), 0.7);
    }
    for (final s in const [-1.0, 1.0]) {
      for (var i = 0; i < 2; i++) {
        Cel.part(c, Bk.oval(27.2 + i * 2.4, s * 4.2, 1.6, 1.45), hair, ow: 0.7, d: 0.8, h: 0.5);
      }
      final mo = Path()
        ..moveTo(10, s * 1)
        ..quadraticBezierTo(15, s * 3, 16.5, s * 8.5)
        ..quadraticBezierTo(13, s * 6, 9.5, s * 4)
        ..close();
      Cel.part(c, mo, darkC(hair, 0.18), ow: 0.8, d: 1, h: 0.6);
    }
    // ruddy nose tip under the guard
    Cel.part(c, Bk.oval(13.6, 0, 1.8, 1.6), 0xFFE0907A, ow: 0.7, d: 0.8, h: 0.5);
  }

  static void _brannHelm(Canvas c) {
    for (final s in const [-1.0, 1.0]) {
      final hp = Path()
        ..moveTo(-2, s * 8)
        ..quadraticBezierTo(-1, s * 23, 9.5, s * 26)
        ..quadraticBezierTo(13, s * 26.5, 14.5, s * 23.5)
        ..quadraticBezierTo(6.5, s * 21.5, 4.5, s * 9)
        ..close();
      Cel.part(c, hp, 0xFFE6D4AE, d: 2.2, h: 1.2);
      for (final k in const [0.3, 0.55]) {
        final yy = s * (9 + 13 * k), xx = -1.5 + 8 * k * k;
        Cel.part(c, Bk.oval(xx + 0.4, yy, 1.4, 2.6), _copper, ow: 0.6, d: 0.6, h: 0.4);
      }
    }
    const steel = 0xFF8E9CAE;
    final hm = Bk.circle(0, 0, 12.2);
    Cel.part(c, hm, steel, d: 4, h: 2.2, hiC: 0xFFE6EEF6);
    c.save();
    c.clipPath(hm);
    Cel.part(c, Path()..addRect(const Rect.fromLTRB(-14, -2.4, 14, 2.4)), _copper, ow: 0.9, d: 1.2, h: 0.7);
    for (var i = 0; i < 6; i++) {
      final xx = -10.0 + i * 3.6;
      Cel.stroke(c, Bk.poly([xx, -1.6, xx + 1.8, 1.6, xx + 3.6, -1.6], close: false), 0xFF8A4A1A, 0.5);
    }
    // brow band at the front
    Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 11.4), -1.0, 2.0), kInk, 2.6);
    Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 11.4), -1.0, 2.0), _copper, 1.4);
    c.restore();
    for (final xx in const [-8.0, -2.5]) {
      Cel.part(c, Bk.circle(xx, -6.5, 0.9), 0xFFFFE6B8, ow: 0.4, d: 0.4, h: 0.2);
      Cel.part(c, Bk.circle(xx, 6.5, 0.9), 0xFFFFE6B8, ow: 0.4, d: 0.4, h: 0.2);
    }
    Cel.part(c, Path()..addRRect(RRect.fromLTRBR(9.5, -1.7, 15, 1.7, const Radius.circular(1))), steel,
        ow: 1.0, d: 1, h: 0.6);
    Cel.spec(c, -2.5, -6.4, 3.4, 1.4, 0.35);
    Cel.spec(c, 12.5, -0.9, 1.2, 0.4);
  }

  static void _brannHammer(Canvas c) {
    const wood = 0xFF5A3A22;
    Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-13, -2, 28, 2, const Radius.circular(2))), wood, d: 1.6, h: 0.9);
    Cel.part(c, Path()..addRect(const Rect.fromLTRB(-6, -2.5, 8, 2.5)), 0xFF2E1A10, ow: 0.8, d: 0.8, h: 0.4);
    for (var i = 0; i < 5; i++) {
      final xx = -5.4 + i * 2.8;
      Cel.seg(c, xx, -2.5, xx + 2, 2.5, 0xFF6A4428, 0.7);
    }
    for (final bx in const [-11.0, 11.5, 24.0]) {
      Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.2, -2.7, bx + 1.2, 2.7)), _copper, ow: 0.8, d: 0.8, h: 0.5);
    }
    for (var i = 0; i < 3; i++) {
      Cel.part(c, Bk.circle(14.5 + i * 3, 0, 0.7), 0xFFFFD8A0, ow: 0.4, d: 0.3, h: 0.2);
    }
    Cel.part(c, Bk.poly([-13, -2.6, -17.5, 0, -13, 2.6]), 0xFF8E9CAE, ow: 0.9, d: 0.8, h: 0.5);
    const steel = 0xFF8A98AA;
    final head = Path()..addRRect(RRect.fromLTRBR(26, -15.5, 45, 15.5, const Radius.circular(3)));
    Cel.part(c, head, steel, d: 4.2, h: 2.2, hiC: 0xFFE2EAF2);
    // back spike + front face
    Cel.part(c, Bk.poly([44.5, -5, 50, 0, 44.5, 5]), steel, ow: 0.9, d: 1, h: 0.6);
    final inner = Path()..addRRect(RRect.fromLTRBR(29, -12.5, 42, 12.5, const Radius.circular(2)));
    Cel.part(c, inner, lightC(steel, 0.06), ow: 0.8, d: 2, h: 1.1, hiC: 0xFFEEF4F8);
    // engraved border
    final eng = Path()..addRRect(RRect.fromLTRBR(30.4, -11, 40.6, 11, const Radius.circular(1.4)));
    Cel.stroke(c, eng, Cel.sh(steel, 0.4), 0.6);
    for (final bx in const [27.4, 43.6]) {
      Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.4, -15.5, bx + 1.4, 15.5)), _copper, ow: 0.7, d: 0.8, h: 0.5);
    }
    Cel.emitLine(c, Bk.poly([35.5, -7, 35.5, 7], close: false), 0x3FE8FF, 1.1);
    Cel.emitLine(c, Bk.poly([35.5, -4, 39.5, -1, 35.5, 2], close: false), 0x3FE8FF, 1.1);
    Cel.emitLine(c, Bk.poly([32, 4.5, 35.5, 7, 39, 4.5], close: false), 0x3FE8FF, 0.9);
    Cel.spec(c, 33, -13.6, 4.5, 0.9);
    Cel.spec(c, 29.6, 12.6, 1.2, 0.5);
  }

  static void _copperRing(Canvas c) {
    Cel.part(c, Path()..addRect(const Rect.fromLTRB(-1.2, -1.6, 1.2, 1.6)), _copper, ow: 0.6, d: 0.6, h: 0.4);
  }

  static void _runeToken(Canvas c) {
    final p = Path()
      ..moveTo(0, -2.4)
      ..lineTo(2.2, 0)
      ..lineTo(0, 2.4)
      ..lineTo(-2.2, 0)
      ..close();
    Cel.part(c, p, 0xFF6A7584, ow: 0.7, d: 0.8, h: 0.5);
    Cel.emitLine(c, Bk.poly([0, -1.2, 0, 1.2], close: false), 0x3FE8FF, 0.5);
  }
}
