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

  /// Extra baked part used by some grips: the nocked arrow (bow), the
  /// off-hand gauntlet (orb).
  final PartDef? aux;

  /// Daggers held blade-back along the forearms (Umbra) instead of forward.
  final bool reverseGrip;

  /// Outward angle of the daggers at rest (radians).
  final double gripSplay;

  /// Off-hand dagger tucked low in a reverse grip (asymmetric duelist).
  final bool offhandReverse;

  /// Weapon-space point where the cast glow blooms (staff gem, orb, tip...).
  final double castX, castY;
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
    this.aux,
    this.reverseGrip = false,
    this.gripSplay = 0.12,
    this.offhandReverse = false,
    this.castX = 41,
    this.castY = 0,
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
    if (l.aux != null) _sp(l, 'aux', l.aux!);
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

  static final Paint _shimA = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0x66F08CC0), BlendMode.srcIn);
  static final Paint _shimB = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0x5570D8FF), BlendMode.srcIn);

  /// Draws the hero body (ground glow, ring, shadow, rig, ambient FX).
  /// Statuses are drawn by HeroArt around it. With [ground] false the ring
  /// and the contact shadow are left to the caller. [frost] / [dark] tint the
  /// whole rig (frozen, slowed, downed).
  static void paint(Canvas c, double x, double y, HeroVisual v, HeroLook l,
      {bool ambient = true, bool ground = true, double frost = 0, double dark = 0}) {
    final t = v.time;
    final sc = l.scale;
    Fx.glow(c, x, y, 44 * sc, l.glow, v.downed ? 0.05 : 0.12);
    if (ground) {
      if (v.ring != 0) _ring(c, x, y, v.ring, 24 * math.max(1.0, sc));
      Fx.shadow(c, x + 4, y + 6, 26 * sc, 23 * sc, 0.95);
    }
    final mv = v.downed ? 0.0 : v.moveAmount.clamp(0.0, 1.0);
    final w = v.walkPhase;
    var rot = v.aim + math.sin(w) * 0.05 * mv;
    if (v.downed) rot += 0.5 + math.sin(t * 1.3) * 0.05;
    Rig.begin(rot, 1.6, 2.2, -1.25, -1.0, v.ring != 0 ? teamColour(v.ring) : l.glow, v.hitFlash,
        v.downed || v.frozen ? 0.35 : 0.92);
    if (frost > 0 || dark > 0) Rig.tint(frost, dark);
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    final ds = v.downed ? 0.9 : 1.0;
    c.scale(sc * ds, sc * ds * (1 + math.sin(t * 2.4) * 0.012));
    _rig(c, v, l, t, mv, w);
    if (v.opacity < 0.995 && l.ambient == Ambient.glass) _shimmer(c, l, t);
    c.restore();
    Rig.end();
    if (ambient && !v.downed) paintAmbient(c, x, y, l.ambient, t, sc);
  }

  /// Stealth refraction: two additive, jittering silhouette copies.
  static void _shimmer(Canvas c, HeroLook l, double t) {
    final ph = t * 5;
    for (var i = 0; i < 2; i++) {
      final pt = i == 0 ? _shimA : _shimB;
      final sg = i == 0 ? 1.0 : -1.0;
      c.save();
      c.translate(sg * math.sin(ph) * 1.8, sg * math.cos(ph * 0.7) * 1.4);
      _sp(l, 'back', l.back).drawAt(c, l.backX, 0, pt);
      _sp(l, 'body', l.body).drawAt(c, 0, 0, pt);
      _sp(l, 'headgear', l.headgear).drawAt(c, 0, 0, pt);
      c.restore();
    }
    final gx = ((t * 0.8) % 1.0) * 56 - 32;
    Fx.flare(c, gx, math.sin(t * 2) * 10, 6, 0xF8C8E0, 0.5, 0.4);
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
      case Grip.orb:
        _poseOrb(c, l, ct, t, mv, w);
      case Grip.bow:
        _poseBow(c, l, v, t, mv, w);
      case Grip.daggers:
        _poseDaggers(c, l, ct, t, mv, w);
      case Grip.staff:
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
      ..color = Color(mixC(d.cord, Rig.flashCol, Rig.flashK));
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

  // orb: floating crystal orb over the right palm, open gauntlet in the left
  static void _poseOrb(Canvas c, HeroLook l, double ct, double t, double mv, double w) {
    final th = ct >= 0 && ct < 0.32 ? math.sin(ct / 0.32 * _pi) : 0.0;
    final sw = math.sin(w) * 1.8 * mv;
    final hx = 12.5 + th * 6 + sw, hy = 10.0 - th * 2.5;
    final fx = 11.5 + th * 4 - sw, fy = -10.5 + th * 2;
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 6, sy + 2.5, hx - 1, hy, l.armW, l.sleeve);
    Rig.limb(c, 1, -sy, 6, -sy - 2.5, fx - 1, fy, l.armW, l.sleeve);
    final h = _hand(l.hand);
    Rig.d(c, h, hx, hy, useRim: false, sx: l.handR, sy: l.handR);
    if (l.aux != null) {
      Rig.d(c, _sp(l, 'aux', l.aux!), fx, fy, rot: -0.2 + th * 0.3);
    } else {
      Rig.d(c, h, fx, fy, useRim: false, sx: l.handR, sy: l.handR);
    }
    _wx = hx + 4 + th * 3;
    _wy = hy - 0.5 + math.sin(t * 2.2) * 0.7;
    _wr = 0;
    Fx.glow(c, _wx, _wy, 12 + th * 8, l.glow, 0.35 + th * 0.4);
    Rig.d(c, _sp(l, 'weapon', l.weapon), _wx, _wy, drop: false);
    // motes orbiting the orb
    for (var i = 0; i < 3; i++) {
      final a = t * 2.6 + i * 2.094;
      Fx.glow(c, _wx + math.cos(a) * 9, _wy + math.sin(a) * 4.5, 2.2, l.glow, 0.55 + 0.3 * math.sin(a));
    }
  }

  // bow: grip hand forward-left, string hand draws back with the charge
  static void _poseBow(Canvas c, HeroLook l, HeroVisual v, double t, double mv, double w) {
    final ct = v.castTime;
    var draw = 0.3 + v.charge.clamp(0.0, 1.0) * 0.7;
    if (ct >= 0 && ct < 0.45) draw = ct < 0.07 ? 0.0 : math.min(draw, (ct - 0.07) / 0.38 * draw);
    if (v.channeling) draw = math.max(draw, 0.85);
    final rc = ct >= 0 && ct < 0.12 ? math.sin(ct / 0.12 * _pi) * 2.2 : 0.0;
    final sw = math.sin(w) * 1.2 * mv;
    final bx = 17.5 - rc + sw, by = -2.0;
    final sy = l.shoulderY;
    _wx = bx;
    _wy = by;
    _wr = 0;
    // bow arm (left) then the bow
    Rig.limb(c, 1, -sy, 9, -sy + 1, bx - 1.5, by - 0.5, l.armW, l.sleeve);
    Rig.d(c, _sp(l, 'weapon', l.weapon), bx, by);
    final nx = bx - 7 - draw * 13, ny = by;
    // string (tips at -5.5, +-28.5 in bow space)
    _cp
      ..reset()
      ..moveTo(bx - 5.5, by - 28.5)
      ..lineTo(nx, ny)
      ..lineTo(bx - 5.5, by + 28.5);
    _cordP
      ..strokeWidth = 1.5
      ..color = const Color(0x90140C18);
    c.drawPath(_cp, _cordP);
    _cordP
      ..strokeWidth = 0.6
      ..color = Color(mixC(0xFFF0E6CC, Rig.flashCol, Rig.flashK));
    c.drawPath(_cp, _cordP);
    final chg = v.charge.clamp(0.0, 1.0);
    if (l.aux != null && (ct < 0 || ct > 0.1 || v.channeling)) {
      Rig.d(c, _sp(l, 'aux', l.aux!), nx, ny, useRim: false);
      final tx = nx + 31;
      Fx.glow(c, tx, ny, 5 + chg * 12, l.glow, 0.45 + chg * 0.4);
      Fx.glow(c, tx, ny, 1.6 + chg * 2, 0xFFFFFF, 0.8);
      if (chg > 0.6) Fx.flare(c, tx, ny, 7 + chg * 5, 0xFFF0C0, chg * 0.6, t * 1.5);
    }
    // string arm (right)
    Rig.limb(c, 1, sy, 3 - draw * 3, sy - 1, nx - 0.5, ny + 1.8, l.armW, l.sleeve);
    final h = _hand(l.hand);
    Rig.d(c, h, bx - 0.5, by, useRim: false, sx: l.handR, sy: l.handR);
    Rig.d(c, h, nx - 0.5, ny + 1.4, useRim: false, sx: l.handR, sy: l.handR);
  }

  static double _slash(double ct, double delay) {
    final u = ct - delay;
    if (ct < 0 || u < 0 || u > 0.4) return 0;
    if (u < 0.06) return -_ease(u / 0.06) * 0.35;
    if (u < 0.15) return -0.35 + 1.35 * _ease((u - 0.06) / 0.09);
    return 1 - _ease((u - 0.15) / 0.25);
  }

  // daggers: one per hand, alternating slashes (forward or reverse grip)
  static void _poseDaggers(Canvas c, HeroLook l, double ct, double t, double mv, double w) {
    final s1 = _slash(ct, 0), s2 = _slash(ct, 0.09) * 0.75;
    final sw = math.sin(w) * 2.4 * mv;
    final rev = l.reverseGrip, off = l.offhandReverse;
    final wide = rev ? 2.5 : 0.0;
    final rx = 12 + s1 * 9 + sw, ry = 10 + wide - s1 * 11;
    final lx = (off ? 6.5 : 12) + s2 * 8 - sw, ly = -10 - wide - (off ? 1.5 : 0) + s2 * 9;
    final base = rev ? _pi - l.gripSplay : l.gripSplay;
    final lb = off ? _pi - 0.75 : base;
    final rr = base - s1 * (rev ? 0.7 : 1.15);
    final lr = -lb + s2 * (rev || off ? 0.7 : 1.15);
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 6, sy + 2.5, rx - 1, ry, l.armW, l.sleeve);
    Rig.limb(c, 1, -sy, 6, -sy - 2.5, lx - 1, ly, l.armW, l.sleeve);
    final wp = _sp(l, 'weapon', l.weapon);
    Rig.d(c, wp, rx, ry, rot: rr);
    Rig.d(c, wp, lx, ly, rot: lr, sy: -1);
    final h = _hand(l.hand);
    Rig.d(c, h, rx, ry, useRim: false, sx: l.handR, sy: l.handR);
    Rig.d(c, h, lx, ly, useRim: false, sx: l.handR, sy: l.handR);
    _wx = rx;
    _wy = ry;
    _wr = rr;
    if (s1 > 0.3) {
      final p = _anchor(Anchor.weapon, l.castX, 0);
      Fx.glow(c, p.dx, p.dy, 9 * s1, l.glow, 0.55 * s1);
    }
  }

  static void _castGlow(Canvas c, HeroLook l, double ct, double t) {
    if (ct < 0 || ct > 0.45) return;
    final k = 1 - ct / 0.45;
    final p = _anchor(Anchor.weapon, l.castX, l.castY);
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
