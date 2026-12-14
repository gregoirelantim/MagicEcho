// v3 hero rig (style A: polished pure top-down, rotates with the aim).
//
// A hero is DATA + a few part painters (see hero_looks.dart):
//  * silhouette slots (headgear / held / back) and a size class,
//  * a primary/secondary palette it owns, a signature glow and ambient FX,
//  * baked parts (body, back, face, headgear, weapon, pads, hair locks...),
//  * live dangles (tassels, chains, charms) and emissive glow points.
// The rig does the rest: ring, shadow, ground glow, boots, poses per grip,
// arms/hands, secondary motion, team rim, hit flash and ambient FX.
// Local frame: +x = aim, +y = right hand side.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';
import 'cel_kit.dart';
import 'hero_art.dart' show HeroVisual;

/// How the hero holds its signature weapon (pose family).
enum Grip { staff, hammer, bow, daggers, orb }

/// Signature ambient FX (also a recognition cue).
enum Ambient { embers, frost, leaves, wisps, runes, stars, glass }

/// Anchor frames for dangles / glow points.
enum Anchor { body, head, weapon, back }

/// One baked part: [bounds] in local units, [paint] draws it (bake time).
class PartDef {
  final Rect bounds;
  final void Function(Canvas c) paint;
  const PartDef(this.bounds, this.paint);
}

/// A swinging trinket drawn live: a cord of [len] from an anchor point,
/// lagging behind on movement, with an optional baked [bead] at its end.
class Dangle {
  final Anchor anchor;
  final double x, y, len, width;
  final int cord;
  final PartDef? bead;
  final int beadGlow; // rgb, 0 = none
  final double phase;
  const Dangle(this.anchor, this.x, this.y, this.len,
      {this.width = 1.0, this.cord = 0xFFE8B048, this.bead, this.beadGlow = 0, this.phase = 0});
}

/// Live emissive point (pulsing additive glow) on a part.
class GlowPt {
  final Anchor anchor;
  final double x, y, r, a, pulse;
  final int rgb;
  const GlowPt(this.anchor, this.x, this.y, this.r, this.rgb, {this.a = 0.8, this.pulse = 0.25});
}

class HeroLook {
  final String id;
  // ---- readability system
  final String headgearSlot, heldSlot, backSlot;
  final String sizeClass;
  final int primary, secondary; // owned palette pair (ARGB)
  final int glow; // signature glow (rgb)
  final Ambient ambient;
  final Grip grip;
  final double scale;
  // ---- parts
  final PartDef body, back, face, headgear, weapon;
  final PartDef? headTip, pad, lock, boot;
  // ---- anchors (local units)
  final double backX; // back piece attach point (x)
  final double headTipX, headTipY;
  final double padX, padY; // shoulder pads at (padX, ±padY)
  final double lockX, lockY; // hair locks at (lockX, ±lockY), trailing back
  final double bootX, bootY;
  final double shoulderY; // arm roots at (1, ±shoulderY)
  final double armW;
  final int sleeve, hand;
  final double handR;
  final List<Dangle> dangles;
  final List<GlowPt> glows;
  const HeroLook({
    required this.id,
    required this.headgearSlot,
    required this.heldSlot,
    required this.backSlot,
    required this.sizeClass,
    required this.primary,
    required this.secondary,
    required this.glow,
    required this.ambient,
    required this.grip,
    this.scale = 1,
    required this.body,
    required this.back,
    required this.face,
    required this.headgear,
    required this.weapon,
    this.headTip,
    this.pad,
    this.lock,
    this.boot,
    this.backX = -3,
    this.headTipX = -5,
    this.headTipY = 0,
    this.padX = 0,
    this.padY = 18,
    this.lockX = -3,
    this.lockY = 7.5,
    this.bootX = 3,
    this.bootY = 5.5,
    this.shoulderY = 11,
    this.armW = 4.4,
    required this.sleeve,
    required this.hand,
    this.handR = 1,
    this.dangles = const [],
    this.glows = const [],
  });
}

class HeroRig {
  static final Map<String, Sprite> _cache = {};
  static const double _pi = math.pi;

  static Sprite _sp(HeroLook l, String slot, PartDef p) {
    final k = '${l.id}/$slot';
    final s = _cache[k];
    if (s != null) return s;
    Cel.lx = 0.45;
    Cel.ly = -0.89;
    return _cache[k] = Sprite.bake(p.bounds, p.paint, res: 3);
  }

  static Sprite _spRaw(String k, PartDef p) {
    final s = _cache[k];
    if (s != null) return s;
    Cel.lx = 0.45;
    Cel.ly = -0.89;
    return _cache[k] = Sprite.bake(p.bounds, p.paint, res: 3);
  }

  /// Bakes every part of [l] up front.
  static void warmUp(HeroLook l) {
    _sp(l, 'body', l.body);
    _sp(l, 'back', l.back);
    _sp(l, 'face', l.face);
    _sp(l, 'headgear', l.headgear);
    _sp(l, 'weapon', l.weapon);
    if (l.headTip != null) _sp(l, 'headTip', l.headTip!);
    if (l.pad != null) _sp(l, 'pad', l.pad!);
    if (l.lock != null) _sp(l, 'lock', l.lock!);
    _boot(l);
    _hand(l.hand);
  }

  static final Paint _ringP = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;
  static final Paint _cordP = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;

  static int teamColour(int ring) => ring == 1 ? 0xF0DCA8 : (ring == 2 ? 0x5E9EEA : 0xE2503E);

  // anchor frames for this frame (local): weapon origin + rotation, head offset
  static double _wx = 0, _wy = 0, _wr = 0, _hx = 0, _hy = 0, _bx = 0;

  /// Draws the hero body (ring, shadow, rig, ambient FX). Statuses are drawn
  /// by HeroArt around it.
  static void paint(Canvas c, double x, double y, HeroVisual v, HeroLook l, {bool ambient = true}) {
    final t = v.time;
    final sc = l.scale;
    Fx.glow(c, x, y, 44 * sc, l.glow, 0.12);
    if (v.ring != 0) _ring(c, x, y, v.ring, 24 * math.max(1.0, sc));
    Fx.shadow(c, x + 4, y + 6, 26 * sc, 23 * sc, 0.95);
    final mv = v.moveAmount.clamp(0.0, 1.0);
    final w = v.walkPhase;
    final rot = v.aim + math.sin(w) * 0.05 * mv;
    Rig.begin(rot, 1.6, 2.2, -1.25, -1.0, v.ring != 0 ? teamColour(v.ring) : l.glow, v.hitFlash, 0.92);
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    c.scale(sc, sc * (1 + math.sin(t * 2.4) * 0.012));
    _rig(c, v, l, t, mv, w);
    c.restore();
    Rig.end();
    if (ambient) paintAmbient(c, x, y, l.ambient, t, sc);
  }

  static void _ring(Canvas c, double x, double y, int ring, double r) {
    final col = teamColour(ring);
    _ringP
      ..strokeWidth = 4
      ..color = Color(0x18000000 | col);
    c.drawCircle(Offset(x, y), r, _ringP);
    _ringP
      ..strokeWidth = 1.3
      ..color = Color(0xC0000000 | col);
    c.drawCircle(Offset(x, y), r, _ringP);
  }

  static double _ease(double x) => x <= 0 ? 0 : (x >= 1 ? 1 : x * x * (3 - 2 * x));

  static void _rig(Canvas c, HeroVisual v, HeroLook l, double t, double mv, double w) {
    final ct = v.castTime;
    // ---- feet
    final st = math.sin(w) * 4.5 * mv;
    final boot = _boot(l);
    Rig.d(c, boot, l.bootX + st, -l.bootY, useRim: false);
    Rig.d(c, boot, l.bootX - st, l.bootY, useRim: false);
    // ---- back piece: trails, stretches and waves on the move
    final wave = math.sin(t * 2.1) * 0.06 + math.sin(w + 1) * 0.12 * mv;
    _bx = l.backX;
    Rig.d(c, _sp(l, 'back', l.back), l.backX, 0, rot: math.sin(t * 1.3) * 0.035, sx: 1 + 0.2 * mv, ky: wave);
    // ---- body
    Rig.d(c, _sp(l, 'body', l.body), 0, 0);
    // ---- weapon + arms per grip
    switch (l.grip) {
      case Grip.hammer:
        _poseHammer(c, l, ct);
      default:
        _poseStaff(c, l, ct, t);
    }
    // ---- pads
    if (l.pad != null) {
      final p = _sp(l, 'pad', l.pad!);
      Rig.d(c, p, l.padX, -l.padY);
      Rig.d(c, p, l.padX, l.padY, sy: -1);
    }
    // ---- head: face, trailing locks, headgear, tip
    final hb = math.sin(t * 1.1) * 0.3;
    _hx = hb;
    _hy = 0;
    Rig.d(c, _sp(l, 'face', l.face), _hx, 0, useRim: false);
    if (l.lock != null) {
      final lk = _sp(l, 'lock', l.lock!);
      final bl = math.sin(t * 1.9) * 0.07 + math.sin(w + 1.4) * 0.13 * mv;
      Rig.d(c, lk, l.lockX + _hx, -l.lockY, rot: 0.16 + bl);
      Rig.d(c, lk, l.lockX + _hx, l.lockY, rot: -0.16 + bl, sy: -1);
    }
    Rig.d(c, _sp(l, 'headgear', l.headgear), _hx, 0);
    if (l.headTip != null) {
      Rig.d(c, _sp(l, 'headTip', l.headTip!), l.headTipX + _hx, l.headTipY,
          rot: math.sin(t * 1.5 + 0.7) * 0.13 + math.sin(w + 2) * 0.12 * mv);
    }
    // ---- dangles + glows
    for (final d in l.dangles) {
      _dangle(c, d, l, t, mv, w);
    }
    for (final g in l.glows) {
      final p = _anchor(g.anchor, g.x, g.y);
      final pu = 0.5 + 0.5 * math.sin(t * 3.1 + g.x * 0.3);
      Fx.glow(c, p.dx, p.dy, g.r * (1 + g.pulse * (pu - 0.5)), g.rgb, g.a);
    }
    _castGlow(c, l, ct, t);
  }

  static Offset _anchor(Anchor a, double x, double y) {
    switch (a) {
      case Anchor.weapon:
        final cr = math.cos(_wr), sr = math.sin(_wr);
        return Offset(_wx + x * cr - y * sr, _wy + x * sr + y * cr);
      case Anchor.head:
        return Offset(_hx + x, _hy + y);
      case Anchor.back:
        return Offset(_bx + x, y);
      default:
        return Offset(x, y);
    }
  }

  static final Path _cp = Path();

  static void _dangle(Canvas c, Dangle d, HeroLook l, double t, double mv, double w) {
    final a = _anchor(d.anchor, d.x, d.y);
    // hangs "down" = trails backwards (-x) in top-down, swinging sideways
    final sw = math.sin(t * 2.6 + d.phase) * 0.35 + math.sin(w + d.phase) * 0.5 * mv;
    final ang = _pi + sw * 0.6 + (d.y > 0 ? -0.25 : 0.25);
    final ex = a.dx + math.cos(ang) * d.len, ey = a.dy + math.sin(ang) * d.len;
    final mx = (a.dx + ex) / 2 + math.sin(t * 3.1 + d.phase) * 0.8, my = (a.dy + ey) / 2;
    _cp
      ..reset()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(mx, my, ex, ey);
    _cordP
      ..strokeWidth = d.width + 1.6
      ..color = const Color(0xD0140C18);
    c.drawPath(_cp, _cordP);
    _cordP
      ..strokeWidth = d.width
      ..color = Color(mixC(d.cord, 0xFFFFF6EC, Rig.flashK));
    c.drawPath(_cp, _cordP);
    if (d.bead != null) {
      Rig.d(c, _spRaw('${l.id}/bead${d.bead.hashCode}', d.bead!), ex, ey, rot: ang - _pi, useRim: false);
    }
    if (d.beadGlow != 0) {
      Fx.glow(c, ex, ey, 6 + math.sin(t * 5 + d.phase) * 1.2, d.beadGlow, 0.55);
    }
  }

  // ------------------------------------------------------------ poses
  static void _poseStaff(Canvas c, HeroLook l, double ct, double t) {
    final thrust = ct < 0.4 ? math.sin(ct / 0.4 * _pi) : 0.0;
    final hx = 12 + thrust * 7, hy = 10.0;
    _wx = hx;
    _wy = hy;
    _wr = -0.07 - thrust * 0.08;
    Rig.d(c, _sp(l, 'weapon', l.weapon), _wx, _wy, rot: _wr);
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 5, sy + 3, hx - 1.5, hy, l.armW, l.sleeve);
    final fx = 13 + thrust * 9, fy = -8.5 + thrust * 3;
    Rig.limb(c, 1, -sy, 6, -sy - 2, fx - 1, fy, l.armW, l.sleeve);
    final h = _hand(l.hand);
    Rig.d(c, h, hx, hy, useRim: false, sx: l.handR, sy: l.handR);
    Rig.d(c, h, fx, fy, useRim: false, sx: l.handR, sy: l.handR);
    // free hand: live spell flame in the signature colour
    final fl = 0.5 + 0.5 * math.sin(t * 13) * math.sin(t * 7.3);
    Fx.glow(c, fx + 3, fy, 7 + fl * 2 + thrust * 10, l.glow, 0.55 + thrust * 0.4);
    Fx.glow(c, fx + 3, fy, 3 + thrust * 3, 0xFFE6B0, 0.85);
  }

  static double _hammerRot(double ct, double rest) {
    if (ct < 0.07) return rest + (1.5 - rest) * _ease(ct / 0.07);
    if (ct < 0.19) return 1.5 + (-0.85 - 1.5) * _ease((ct - 0.07) / 0.12);
    if (ct < 0.5) return -0.85 + (rest + 0.85) * _ease((ct - 0.19) / 0.31);
    return rest;
  }

  static void _poseHammer(Canvas c, HeroLook l, double ct) {
    final hr = _hammerRot(ct, 0.22);
    const ox = 5.0, oy = 11.0;
    final ca = math.cos(hr), sa = math.sin(hr);
    _wx = ox;
    _wy = oy;
    _wr = hr;
    final h1x = ox - 1 * ca, h1y = oy - 1 * sa;
    final h2x = ox + 9 * ca, h2y = oy + 9 * sa;
    Rig.d(c, _sp(l, 'weapon', l.weapon), ox, oy, rot: hr);
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 4, sy, h1x, h1y, l.armW, l.sleeve);
    Rig.limb(c, 1, -sy, 12, -10, h2x, h2y, l.armW, l.sleeve);
    final h = _hand(l.hand);
    Rig.d(c, h, h1x, h1y, useRim: false, sx: l.handR, sy: l.handR);
    Rig.d(c, h, h2x, h2y, useRim: false, sx: l.handR, sy: l.handR);
  }

  static void _castGlow(Canvas c, HeroLook l, double ct, double t) {
    if (ct > 0.45) return;
    final k = 1 - ct / 0.45;
    final p = _anchor(Anchor.weapon, l.grip == Grip.hammer ? 35 : 41, 0);
    Fx.glow(c, p.dx, p.dy, 14 + 16 * k, l.glow, 0.5 * k);
  }

  // ------------------------------------------------------------ shared parts
  static Sprite _boot(HeroLook l) {
    final b = l.boot;
    if (b != null) return _sp(l, 'boot', b);
    return _spRaw('boot', PartDef(const Rect.fromLTRB(-6, -5, 6, 5), (c) {
      Cel.part(c, Bk.oval(0, 0, 4.4, 3), 0xFF2C1A22, d: 1.6, h: 0.8);
    }));
  }

  static Sprite _hand(int col) => _spRaw('hand$col', PartDef(const Rect.fromLTRB(-5, -5, 5, 5), (c) {
        Cel.part(c, Bk.circle(0, 0, 2.8), col, ow: 1.1, d: 1.4, h: 0.8);
        Cel.spec(c, 0.8, -1.2, 0.8, 0.45, -0.5, 0x88FFFFFF);
      }));

  // ------------------------------------------------------------ ambient FX
  /// Cheap signature ambient particles around a hero (world space).
  static void paintAmbient(Canvas c, double x, double y, Ambient a, double t, [double sc = 1]) {
    switch (a) {
      case Ambient.embers:
        for (var i = 0; i < 6; i++) {
          final u = (t * 0.42 + i / 6) % 1.0;
          final px = x + math.sin(i * 5.1) * 14 * sc + math.sin(t * 1.7 + i) * 3 * u;
          final py = y - 4 - u * 38;
          final al = math.sin(u * _pi);
          Fx.glow(c, px, py, 3.2, 0xFF7A1A, 0.55 * al);
          Fx.glow(c, px, py, 1.1, 0xFFE0A0, 0.9 * al);
        }
      case Ambient.runes:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.35 + i / 4) % 1.0;
          final px = x + math.sin(i * 4.3 + 1) * 20 * sc;
          final py = y - u * 30;
          Fx.flare(c, px, py, 3.4, 0x3FE8FF, 0.7 * math.sin(u * _pi), t * 2 + i);
        }
      case Ambient.frost:
        for (var i = 0; i < 6; i++) {
          final u = (t * 0.25 + i / 6) % 1.0;
          final an = i * 1.7 + t * 0.4;
          final r = (16 + u * 14) * sc;
          final al = math.sin(u * _pi);
          Fx.glow(c, x + math.cos(an) * r, y + math.sin(an) * r, 2.6, 0xBFEFFF, 0.6 * al);
        }
        Fx.soft(c, x, y + 4, 30 * sc, 0xA8D8F0, 0.06);
      case Ambient.leaves:
        for (var i = 0; i < 5; i++) {
          final u = (t * 0.3 + i / 5) % 1.0;
          final an = i * 2.3 + t * 0.6;
          final px = x + math.cos(an) * (14 + u * 10) * sc, py = y + math.sin(an) * (14 + u * 10) * sc - u * 6;
          Fx.glow(c, px, py, 2.4, i.isEven ? 0xC8FF6A : 0xFFE88A, 0.7 * math.sin(u * _pi));
        }
      case Ambient.wisps:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.35 + i / 4) % 1.0;
          final px = x + math.sin(i * 3.7 + t * 0.8) * 14 * sc, py = y + 6 - u * 26;
          Fx.soft(c, px, py, 5 + u * 6, 0x2A1838, 0.35 * math.sin(u * _pi));
          Fx.glow(c, px, py, 2, 0xC77DFF, 0.35 * math.sin(u * _pi));
        }
      case Ambient.stars:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.5 + i / 4) % 1.0;
          final an = i * 1.57 + t * 0.9;
          final r = 22 * sc;
          Fx.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 3, 0xFFE8A0, 0.6 * math.sin(u * _pi), an);
        }
      case Ambient.glass:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.4 + i / 4) % 1.0;
          final an = i * 1.9 - t * 0.7;
          final r = (18 + 6 * u) * sc;
          Fx.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 2.6, i.isEven ? 0xF08CC0 : 0xBFEFFF,
              0.6 * math.sin(u * _pi), an * 2);
        }
    }
  }
}
