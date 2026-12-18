// v3 hero rig (style A: polished pure top-down, rotates with the aim).
//
// A hero is DATA + a few part painters (see hero_looks.dart, looks/*):
//  * silhouette slots (headgear / held / back) and a size class,
//  * a primary/secondary palette it owns, a signature glow and ambient FX,
//  * baked parts (body, back, face, headgear, weapon, pads, hair locks...),
//  * live dangles (tassels, chains, charms) and emissive glow points,
//  * one cast pose per spell slot (see [Pose]).
// The rig does the rest: ring, shadow, ground glow, boots, poses per grip,
// arms/hands, secondary motion, team rim, hit flash, ambient FX and the
// animation layer (breathing, run lean + dust, attack anticipation /
// release / follow-through / recoil, cast poses, hit flinch, dash stretch +
// afterimages, death dissolve into the element, respawn materialise).
// Local frame: +x = aim, +y = right hand side.
import 'dart:math' as math;
import 'dart:ui';

import '../palette.dart';
import 'art_kit.dart';
import 'cel_kit.dart';
import 'hero_art.dart' show HeroVisual;

/// How the hero holds its signature weapon (pose family).
enum Grip { staff, hammer, bow, daggers, orb, crossbow }

/// Signature ambient FX (also a recognition cue and the death dissolve).
enum Ambient {
  embers, frost, leaves, wisps, runes, stars, glass, hunt, cinders, sparks, blood, voidDust, //
  chimes, blades, fireflies, ink
}

/// Anchor frames for dangles / glow points.
enum Anchor { body, head, weapon, back }

/// Cast pose per spell slot. Each grip interprets the pose its own way:
///  * basic: the grip's attack (staff thrust, hammer overhead, orb push,
///    bow draw / release, alternating dagger slashes),
///  * push: off hand / both hands forward (burst, cone, flourish),
///  * raise: weapon lifted overhead (foreshortened) with a big charge,
///  * sweep: wide horizontal arc,
///  * slam: weapon / fist driven into the ground in front,
///  * throwFlick: fast throw / snap shot / lance thrust,
///  * cross: both blades cross-slash,
///  * crouch: low, tucked stance (stealth, trap, roll),
///  * spin: full turn with the weapon out,
///  * volley: bow tilted to the sky,
///  * charge: weapon held forward, leaning in (rush),
///  * brace: weapon planted, guard up.
enum Pose { basic, push, raise, sweep, slam, throwFlick, cross, crouch, spin, volley, charge, brace }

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

  /// Cast pose by castSlot: 0 basic, 1 spell1, 2 spell2, 3 ultimate,
  /// 4 echo (borrowed spell), 5 spell3.
  final List<Pose> poses;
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

  /// Live (unbaked) detail drawn in the local frame: stage 0 right after
  /// the body (necklaces, war paint), stage 1 after the head and glows.
  final void Function(Canvas c, HeroVisual v, int stage)? live;

  /// Extra orbiting spheres around the hero (Nyx), in the signature glow.
  final int orbiters;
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
    this.poses = const [Pose.basic, Pose.push, Pose.raise, Pose.raise, Pose.push, Pose.sweep],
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
    this.live,
    this.orbiters = 0,
  });
}

class HeroRig {
  static const double _pi = math.pi;

  // part slots in the per-look sprite table
  static const int _kBody = 0, _kBack = 1, _kFace = 2, _kHead = 3, _kWeapon = 4;
  static const int _kTip = 5, _kPad = 6, _kLock = 7, _kAux = 8, _kBoot = 9;
  static final Map<HeroLook, List<Sprite?>> _parts = Map.identity();
  static final Map<PartDef, Sprite> _beads = Map.identity();
  static final Map<int, Sprite> _handSp = {};
  static Sprite? _bootDefault;

  /// Value floors per part (big-shape rule): body 36-62 %, the weapon one
  /// step lighter, the head / hat the lightest shapes.
  static Sprite _bake(PartDef p, [double lo = 0.36, double knee = 0.62]) {
    Cel.lx = 0.45;
    Cel.ly = -0.89;
    // play-size readability: no sub-0.7 unit detail, two outline weights
    Cel.minFeature = 0.7;
    Cel.liftLo = lo;
    Cel.liftKnee = knee;
    try {
      return Sprite.bake(p.bounds, p.paint, res: 3);
    } finally {
      Cel.minFeature = 0;
      Cel.liftLo = 0;
    }
  }

  static Sprite _sp(HeroLook l, int k, PartDef p) {
    final t = _parts[l] ??= List<Sprite?>.filled(10, null);
    return t[k] ??= (k == _kHead || k == _kTip
        ? _bake(p, 0.5, 0.72)
        : (k == _kWeapon ? _bake(p, 0.44, 0.68) : _bake(p)));
  }

  /// Head parts are drawn larger (the head / hat is the biggest read).
  static const double _headK = 1.12;

  static final Map<int, int> _sleeves = {};
  static int _sleeve(HeroLook l) => _sleeves[l.sleeve] ??= Cel.liftColor(l.sleeve, 0.36, 0.62);

  static Sprite _bead(PartDef p) => _beads[p] ??= _bake(p);

  /// Bakes every part of [l] up front.
  static void warmUp(HeroLook l) {
    _sp(l, _kBody, l.body);
    _sp(l, _kBack, l.back);
    _sp(l, _kFace, l.face);
    _sp(l, _kHead, l.headgear);
    _sp(l, _kWeapon, l.weapon);
    if (l.headTip != null) _sp(l, _kTip, l.headTip!);
    if (l.pad != null) _sp(l, _kPad, l.pad!);
    if (l.lock != null) _sp(l, _kLock, l.lock!);
    if (l.aux != null) _sp(l, _kAux, l.aux!);
    for (final d in l.dangles) {
      if (d.bead != null) _bead(d.bead!);
    }
    _boot(l);
    _hand(l.hand);
  }

  static final Map<HeroLook, PartAtlas> _atlases = Map.identity();

  /// Every part of [l] in one image (see [PartAtlas]): the rig draws a
  /// hero in a handful of atlas draws instead of three per part.
  static PartAtlas _atlasFor(HeroLook l) => _atlases[l] ??= () {
        warmUp(l);
        final pad = l.pad == null ? null : _sp(l, _kPad, l.pad!);
        final lock = l.lock == null ? null : _sp(l, _kLock, l.lock!);
        final weapon = _sp(l, _kWeapon, l.weapon);
        return PartAtlas.pack([
          _boot(l),
          _sp(l, _kBack, l.back),
          _sp(l, _kBody, l.body),
          _sp(l, _kFace, l.face),
          _sp(l, _kHead, l.headgear),
          weapon,
          if (l.headTip != null) _sp(l, _kTip, l.headTip!),
          if (pad != null) pad,
          if (lock != null) lock,
          if (l.aux != null) _sp(l, _kAux, l.aux!),
          _hand(l.hand),
          for (final d in l.dangles)
            if (d.bead != null) _bead(d.bead!),
        ], {
          if (pad != null) pad,
          if (lock != null) lock,
          if (l.grip == Grip.daggers) weapon,
        });
      }();

  static final Paint _ringP = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;
  static final Paint _cordP = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  static final Paint _layerP = Paint();
  static final Paint _pp = Paint()..isAntiAlias = true;

  static int teamColour(int ring) =>
      ring == 1 ? 0xF0DCA8 : (ring == 2 ? 0x5E9EEA : (TeamColors.enemy.value & 0xFFFFFF));

  // anchor frames for this frame (local): weapon origin, rotation and
  // foreshortening, head offset, back attach
  static double _wx = 0, _wy = 0, _wr = 0, _ws = 1, _hx = 0, _hy = 0, _bx = 0;

  // per-hero timeline inputs for this frame: basic recovery end, idle
  // variation progress (-1 none) and kind, head turn (look-around)
  static double _basicRec = 0.45;
  static double _idle = -1;
  static int _idleKind = 0;
  static double _headRot = 0;

  static final Paint _shimA = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0x66F08CC0), BlendMode.srcIn);
  static final Paint _shimB = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0x5570D8FF), BlendMode.srcIn);

  // ------------------------------------------------------------ timelines
  static double _ease(double x) => x <= 0 ? 0 : (x >= 1 ? 1 : x * x * (3 - 2 * x));

  /// Attack / cast curve: anticipation over [ant] (dips to -0.3), fast
  /// release to 1 over [rel], follow-through hold until [hold], recovery to
  /// 0 at [rec].
  static double _curve(double ct, double ant, double rel, double hold, double rec) {
    if (ct < 0 || ct >= rec) return 0;
    if (ct < ant) return -0.3 * _ease(ct / ant);
    final r = ant + rel;
    if (ct < r) return -0.3 + 1.3 * _ease((ct - ant) / rel);
    if (ct < hold) return 1 - 0.08 * (ct - r) / (hold - r);
    return 0.92 * (1 - _ease((ct - hold) / (rec - hold)));
  }

  /// Basic attack timeline: anticipation 0.06 s, release 0.07 s, hold to
  /// 0.20 s, recovery paced by the cooldown (see [_basicRec]).
  static const double _bAnt = 0.06, _bRel = 0.07, _bHold = 0.20;

  /// Pose curve for a slot (ultimates hold longer).
  static double _k(int slot, double ct) => slot == 0
      ? _curve(ct, _bAnt, _bRel, _bHold, _basicRec)
      : (slot == 3 ? _curve(ct, 0.05, 0.06, 0.42, 0.8) : _curve(ct, 0.05, 0.06, 0.24, 0.52));

  static Pose _pose(HeroLook l, HeroVisual v) {
    final s = v.castSlot;
    if (s < 0 || v.castTime < 0 || v.castTime > 0.85) return Pose.basic;
    return s < l.poses.length ? l.poses[s] : Pose.push;
  }

  // ------------------------------------------------------------ paint
  /// Draws the hero body (ground glow, ring, shadow, rig, ambient FX).
  /// Statuses are drawn by HeroArt around it. With [ground] false the ring
  /// and the contact shadow are left to the caller. [frost] / [dark] tint the
  /// whole rig (frozen, slowed, downed).
  static void paint(Canvas c, double x, double y, HeroVisual v, HeroLook l,
      {bool ambient = true, bool ground = true, double frost = 0, double dark = 0}) {
    final t = v.time;
    final sc = l.scale;
    final dying = v.dying.clamp(0.0, 1.0);
    final spawn = v.spawn.clamp(0.0, 1.0);
    if (dying >= 1) return;
    final fade = dying > 0 ? math.pow(1 - dying, 1.3).toDouble() : (spawn < 1 ? _ease(spawn * 1.3) : 1.0);
    final layered = fade < 0.995;
    if (layered) {
      _layerP.color = Color.fromRGBO(255, 255, 255, fade);
      c.saveLayer(Rect.fromCircle(center: Offset(x, y), radius: 100 * sc), _layerP);
    }
    Fx.glow(c, x, y, 44 * sc, l.glow, v.downed ? 0.05 : (v.ring == 1 ? 0.18 : 0.12));
    if (ground) {
      if (v.ring != 0) _ring(c, x, y, v.ring, 24 * math.max(1.0, sc));
      Fx.shadow(c, x + 6, y + 8, 19 * sc, 16 * sc, 0.95);
    }
    final mv = v.downed || dying > 0 ? 0.0 : v.moveAmount.clamp(0.0, 1.0);
    final w = v.walkPhase;
    final ct = v.castTime;
    final slot = v.castSlot < 0 ? 0 : v.castSlot;
    final pose = _pose(l, v);
    final hk = v.hitFlash.clamp(0.0, 1.0);
    _basicRec = math.max(_bHold + 0.05, math.min(0.45, v.basicCd * 0.85));
    _idle = v.idleT >= 0 && v.idleT < 0.8 && mv < 0.05 ? v.idleT / 0.8 : -1;
    _idleKind = l.grip == Grip.bow ? 1 : v.idleKind;
    var rot = v.aim + math.sin(w) * 0.09 * mv + math.sin(hk * _pi) * 0.18;
    if (v.downed) rot += 0.5 + math.sin(t * 1.3) * 0.05;
    if (pose == Pose.spin && ct < 0.5) rot += 2 * _pi * _ease(ct / 0.5);
    if (dying > 0) rot += 0.45 * _ease(dying);
    final mirror = v.mirror && v.ring == 3;
    // mirror enemy: a thicker, opaque team rim and a team tint on the body
    Rig.begin(rot, 1.6, 2.2, mirror ? -2.4 : -1.9, mirror ? -2.0 : -1.5, v.ring != 0 ? teamColour(v.ring) : l.glow,
        math.max(v.hitFlash, spawn < 1 ? 1 - spawn : 0.0), v.downed || v.frozen ? 0.35 : (mirror ? 1.0 : 0.92));
    if (frost > 0 || dark > 0) {
      Rig.tint(frost, dark);
    } else if (mirror) {
      Rig.teamTint(teamColour(3), 0.3);
    }
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    // squash & stretch: breathing, dash stretch, hit squash, pose squash
    var gx = 1.0, gy = 1.0 + math.sin(t * 2.4) * 0.012;
    if (v.dashing) {
      gx *= 1.16;
      gy *= 0.86;
    }
    gx *= 1 - 0.06 * hk;
    gy *= 1 + 0.03 * hk;
    final pk = math.max(0.0, _k(slot, ct));
    if (pose == Pose.crouch) {
      gx *= 1 - 0.1 * pk;
      gy *= 1 - 0.1 * pk;
    } else if ((pose == Pose.raise || pose == Pose.slam) && l.grip == Grip.hammer) {
      final im = _impact(l, pose, slot, ct);
      gx *= 1 - 0.08 * im;
      gy *= 1 + 0.08 * im;
    }
    // running bob: the body rises (reads bigger) on each stride, +-3 %
    final bob = 1 + 0.03 * mv * (2 * math.sin(w).abs() - 1);
    gx *= bob;
    gy *= bob;
    final ds = v.downed ? 0.9 : 1.0;
    final coll = dying > 0 ? 1 - 0.22 * _ease(dying) : (spawn < 1 ? 0.7 + 0.3 * _ease(spawn) : 1.0);
    c.scale(sc * ds * coll * gx, sc * ds * coll * gy);
    if (v.dashing) _afterimages(c, l);
    Rig.useAtlas(_atlasFor(l));
    _rig(c, v, l, t, mv, w, slot, pose, hk);
    Rig.flush(c);
    Rig.useAtlas(null);
    if (v.opacity < 0.995 && l.ambient == Ambient.glass) _shimmer(c, l, t);
    c.restore();
    Rig.end();
    if (layered) c.restore();
    if (ambient && !v.downed && dying == 0) paintAmbient(c, x, y, l.ambient, t, sc);
    if (dying > 0) _dissolve(c, x, y, l, dying, sc);
    if (spawn < 1) _materialise(c, x, y, l, spawn, t, sc);
  }

  /// Dash / blink afterimages: tinted silhouette copies trailing behind.
  static void _afterimages(Canvas c, HeroLook l) {
    for (var i = 1; i <= 3; i++) {
      final p = Rig.rimPaint(l.glow, 0.42 - i * 0.11);
      final ox = -i * 13.0;
      _sp(l, _kBack, l.back).drawAt(c, l.backX + ox, 0, p);
      _sp(l, _kBody, l.body).drawAt(c, ox, 0, p);
      _sp(l, _kHead, l.headgear).drawAt(c, ox, 0, p);
    }
  }

  /// Stealth refraction: two additive, jittering silhouette copies.
  static void _shimmer(Canvas c, HeroLook l, double t) {
    final ph = t * 5;
    for (var i = 0; i < 2; i++) {
      final pt = i == 0 ? _shimA : _shimB;
      final sg = i == 0 ? 1.0 : -1.0;
      c.save();
      c.translate(sg * math.sin(ph) * 1.8, sg * math.cos(ph * 0.7) * 1.4);
      _sp(l, _kBack, l.back).drawAt(c, l.backX, 0, pt);
      _sp(l, _kBody, l.body).drawAt(c, 0, 0, pt);
      _sp(l, _kHead, l.headgear).drawAt(c, 0, 0, pt);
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

  /// Recoil kick of the upper body just after a release.
  static double _recoil(double ct, int slot, Pose pose) {
    if (pose == Pose.crouch || pose == Pose.spin) return 0;
    final r0 = slot == 3 ? 0.12 : (slot == 0 ? _bAnt + _bRel : 0.1);
    final u = ct - r0;
    if (ct < 0 || u < 0 || u > 0.22) return 0;
    return (1 - u / 0.22) * (slot == 3 ? 1.6 : 1.0);
  }

  static void _rig(Canvas c, HeroVisual v, HeroLook l, double t, double mv, double w, int slot, Pose pose,
      double hk) {
    final ct = v.castTime;
    // ---- feet stay planted; dust puffs while running
    if (mv > 0.05) _dust(c, l, w, mv);
    final st = math.sin(w) * 9 * mv;
    final boot = _boot(l);
    Rig.d(c, boot, l.bootX + st, -l.bootY, useRim: false);
    Rig.d(c, boot, l.bootX - st, l.bootY, useRim: false);
    // ---- upper body: lean into the run, knocked back on hit, recoil
    var kx = 3.5 * mv - 6 * hk - 1.6 * _recoil(ct, slot, pose);
    if (pose == Pose.charge) kx += 3 * math.max(0.0, _k(slot, ct));
    Rig.flush(c);
    c.save();
    c.translate(kx, 0);
    // ---- back piece: trails, stretches and waves on the move
    final wave = math.sin(t * 2.1) * 0.06 + math.sin(w + 1) * 0.22 * mv + hk * 0.1;
    _bx = l.backX;
    Rig.d(c, _sp(l, _kBack, l.back), l.backX, 0,
        rot: math.sin(t * 1.3) * 0.035, sx: 1 + 0.2 * mv + (v.dashing ? 0.15 : 0), ky: wave);
    // ---- body
    Rig.d(c, _sp(l, _kBody, l.body), 0, 0);
    if (l.live != null) {
      Rig.flush(c);
      l.live!(c, v, 0);
      Rig.flush(c);
    }
    // ---- weapon + arms per grip and pose
    _ws = 1;
    switch (l.grip) {
      case Grip.hammer:
        _poseHammer(c, l, ct, slot, pose);
      case Grip.orb:
        _poseOrb(c, l, ct, t, mv, w, slot, pose);
      case Grip.bow:
        _poseBow(c, l, v, t, mv, w, slot, pose);
      case Grip.daggers:
        _poseDaggers(c, l, ct, t, mv, w, slot, pose);
      case Grip.staff:
        _poseStaff(c, l, ct, t, slot, pose);
      case Grip.crossbow:
        _poseCrossbow(c, l, ct, t, mv, w, slot, pose);
    }
    // ---- pads
    if (l.pad != null) {
      final p = _sp(l, _kPad, l.pad!);
      final brace = pose == Pose.brace ? math.max(0.0, _k(slot, ct)) * 3 : 0.0;
      Rig.d(c, p, l.padX + brace, -l.padY + brace * 0.6);
      Rig.d(c, p, l.padX + brace, l.padY - brace * 0.6, sy: -1);
    }
    // ---- head: face, trailing locks, headgear, tip (head leads the lean)
    final hb = math.sin(t * 1.1) * 0.3;
    _hx = hb + 2.2 * mv - 1.2 * hk;
    _hy = 0;
    // idle look-around: the head turns one way, then the other
    final hr = _headRot = _idle >= 0 && _idleKind == 1 ? math.sin(_idle * 2 * _pi) * 0.55 * _ease(math.sin(_idle * _pi) * 2) : 0.0;
    final hc = math.cos(hr), hs = math.sin(hr);
    const hk2 = _headK;
    Rig.d(c, _sp(l, _kFace, l.face), _hx, 0, useRim: false, rot: hr, sx: hk2, sy: hk2);
    if (l.lock != null) {
      final lk = _sp(l, _kLock, l.lock!);
      final bl = math.sin(t * 1.9) * 0.07 + math.sin(w + 1.4) * 0.13 * mv + hr;
      final lx = l.lockX * hk2, ly = l.lockY * hk2;
      Rig.d(c, lk, _hx + lx * hc + ly * hs, -ly * hc + lx * hs, rot: 0.16 + bl, sx: hk2, sy: hk2);
      Rig.d(c, lk, _hx + lx * hc - ly * hs, ly * hc + lx * hs, rot: -0.16 + bl, sx: hk2, sy: -hk2);
    }
    Rig.d(c, _sp(l, _kHead, l.headgear), _hx, 0, rot: hr, sx: hk2, sy: hk2);
    if (l.headTip != null) {
      final tx = l.headTipX * hk2, ty = l.headTipY * hk2;
      Rig.d(c, _sp(l, _kTip, l.headTip!), _hx + tx * hc - ty * hs, ty * hc + tx * hs,
          rot: math.sin(t * 1.5 + 0.7) * 0.13 + math.sin(w + 2) * 0.12 * mv + hk * 0.2 + hr, sx: hk2, sy: hk2);
    }
    // ---- dangles + glows
    for (final d in l.dangles) {
      _dangle(c, d, t, mv, w);
    }
    for (final g in l.glows) {
      final p = _anchor(g.anchor, g.x, g.y);
      final pu = 0.5 + 0.5 * math.sin(t * 3.1 + g.x * 0.3);
      Fx.glow(c, p.dx, p.dy, g.r * (1 + g.pulse * (pu - 0.5)), g.rgb, g.a);
    }
    if (l.live != null) {
      Rig.flush(c);
      l.live!(c, v, 1);
      Rig.flush(c);
    }
    if (l.orbiters > 0) _orbiters(c, l, t, ct, slot);
    _castGlow(c, l, ct, slot);
    if (slot == 0 && v.meleeBasic && v.castSlot == 0) _meleeTrail(c, l, ct);
    if (v.empowered) _empowerGlow(c, l, t);
    Rig.flush(c);
    c.restore();
  }

  /// Spheres circling the hero (Nyx): weapon sprite, flung forward on casts.
  static void _orbiters(Canvas c, HeroLook l, double t, double ct, int slot) {
    final k = math.max(0.0, _k(slot, ct));
    final sp = _sp(l, _kWeapon, l.weapon);
    for (var i = 0; i < l.orbiters; i++) {
      final a = t * 1.6 + i * 2 * _pi / l.orbiters;
      final r = 24 - 6 * k;
      final x = math.cos(a) * r + 14 * k, y = math.sin(a) * r * 0.9;
      Fx.glow(c, x, y, 10 + 6 * k, l.glow, 0.32 + 0.3 * k);
      Rig.d(c, sp, x, y, drop: false, sx: 0.8, sy: 0.8);
      final tx = math.cos(a - 0.5) * r, ty = math.sin(a - 0.5) * r * 0.9;
      Fx.glow(c, tx, ty, 3, l.glow, 0.3);
    }
  }

  /// Melee basic: a crescent slash arc swept in front of the hero during the
  /// release, fading over 0.12 s.
  static void _meleeTrail(Canvas c, HeroLook l, double ct) {
    final hammer = l.grip == Grip.hammer;
    final t0 = hammer ? 0.07 : _bAnt, t1 = hammer ? 0.19 : (l.grip == Grip.daggers ? 0.15 : _bAnt + _bRel);
    if (ct < t0 || ct > t1 + 0.12) return;
    final grow = _ease((ct - t0) / (t1 - t0));
    final fade = ct <= t1 ? 1.0 : 1 - (ct - t1) / 0.12;
    if (grow <= 0.02 || fade <= 0) return;
    const a0 = 1.3, a1 = -0.8; // right side to front-left
    final r = hammer ? 50.0 : 36.0, th = hammer ? 11.0 : 8.0;
    final end = a0 + (a1 - a0) * grow;
    const n = 10;
    _cp.reset();
    for (var i = 0; i <= n; i++) {
      final u = i / n, a = a0 + (end - a0) * u;
      final rr = r + th * 0.5 * math.sin(u * _pi);
      if (i == 0) {
        _cp.moveTo(math.cos(a) * rr, math.sin(a) * rr);
      } else {
        _cp.lineTo(math.cos(a) * rr, math.sin(a) * rr);
      }
    }
    for (var i = n; i >= 0; i--) {
      final u = i / n, a = a0 + (end - a0) * u;
      final rr = r - th * 0.5 * math.sin(u * _pi) * (0.4 + 0.6 * u);
      _cp.lineTo(math.cos(a) * rr, math.sin(a) * rr);
    }
    _cp.close();
    Rig.flush(c);
    final g = l.glow;
    _pp
      ..style = PaintingStyle.fill
      ..color = Color.fromRGBO((g >> 16) & 0xff, (g >> 8) & 0xff, g & 0xff, 0.5 * fade);
    c.drawPath(_cp, _pp);
    _ringP
      ..strokeWidth = 1.6
      ..color = Color.fromRGBO(255, 250, 240, 0.8 * fade);
    c.drawArc(Rect.fromCircle(center: Offset.zero, radius: r + th * 0.3), end, a0 - end, false, _ringP);
  }

  /// Empowered basic ready: pulsing cyan glow on the weapon (same colour as
  /// the attack button aura).
  static void _empowerGlow(Canvas c, HeroLook l, double t) {
    final pu = 0.5 + 0.5 * math.sin(t * 10);
    final p = _anchor(Anchor.weapon, l.castX, l.castY);
    Fx.glow(c, p.dx, p.dy, 15 + 5 * pu, 0x8CF6FF, 0.6 + 0.3 * pu);
    Fx.glow(c, p.dx, p.dy, 5 + 2 * pu, 0xFFFFFF, 0.75);
    Fx.flare(c, p.dx, p.dy, 9 + 4 * pu, 0xBDF8FF, 0.7, t * 2);
    final q = _anchor(Anchor.weapon, l.castX * 0.45, l.castY * 0.45);
    Fx.glow(c, q.dx, q.dy, 10 + 3 * pu, 0x8CF6FF, 0.35 + 0.2 * pu);
  }

  /// Two dust puffs per stride, kicked behind the feet.
  static void _dust(Canvas c, HeroLook l, double w, double mv) {
    for (var i = 0; i < 2; i++) {
      final u = (w / (2 * _pi) + i * 0.5) % 1.0;
      final side = i == 0 ? -1.0 : 1.0;
      Fx.soft(c, l.bootX - 4 - u * 13, side * (l.bootY + 1 + u * 3), 2.5 + u * 5.5, 0xB8A890, (1 - u) * 0.24 * mv);
    }
  }

  static Offset _anchor(Anchor a, double x, double y) {
    switch (a) {
      case Anchor.weapon:
        final cr = math.cos(_wr), sr = math.sin(_wr);
        final xs = x * _ws;
        return Offset(_wx + xs * cr - y * sr, _wy + xs * sr + y * cr);
      case Anchor.head:
        x *= _headK;
        y *= _headK;
        if (_headRot == 0) return Offset(_hx + x, _hy + y);
        final hc = math.cos(_headRot), hs = math.sin(_headRot);
        return Offset(_hx + x * hc - y * hs, _hy + x * hs + y * hc);
      case Anchor.back:
        return Offset(_bx + x, y);
      default:
        return Offset(x, y);
    }
  }

  static final Path _cp = Path();

  static void _dangle(Canvas c, Dangle d, double t, double mv, double w) {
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
    Rig.flush(c);
    _cordP
      ..strokeWidth = d.width + 1.6
      ..color = const Color(0xD0140C18);
    c.drawPath(_cp, _cordP);
    _cordP
      ..strokeWidth = d.width
      ..color = Color(mixC(d.cord, Rig.flashCol, Rig.flashK));
    c.drawPath(_cp, _cordP);
    if (d.bead != null) {
      Rig.d(c, _bead(d.bead!), ex, ey, rot: ang - _pi, useRim: false);
    }
    if (d.beadGlow != 0) {
      Fx.glow(c, ex, ey, 6 + math.sin(t * 5 + d.phase) * 1.2, d.beadGlow, 0.55);
    }
  }

  static void _hands(Canvas c, HeroLook l, double x1, double y1, double x2, double y2) {
    final h = _hand(l.hand);
    Rig.d(c, h, x1, y1, useRim: false, sx: l.handR, sy: l.handR);
    Rig.d(c, h, x2, y2, useRim: false, sx: l.handR, sy: l.handR);
  }

  // ------------------------------------------------------------ staff
  static void _poseStaff(Canvas c, HeroLook l, double ct, double t, int slot, Pose pose) {
    final k = _k(slot, ct), kk = math.max(0.0, k);
    var hx = 12.0, hy = 10.0, wr = -0.07, fs = 1.0;
    var fx = 13.0, fy = -8.5;
    var flame = 0.0; // free-hand spell flame boost
    switch (pose) {
      case Pose.push:
        fx = 13 + 10 * k;
        fy = -8.5 + 5 * kk;
        hx = 12 - 2 * kk;
        flame = kk;
      case Pose.sweep:
        wr = -0.07 + (k < 0 ? (-k / 0.3) * 0.95 : -k * 0.75);
        hx = 12 + 4 * kk;
        hy = 10 - 6 * kk;
        fx = 9;
        fy = -12;
      case Pose.slam:
      case Pose.raise:
        final big = pose == Pose.raise ? 1.0 : 0.7;
        fs = 1 - 0.55 * kk * big;
        hx = 12 + (pose == Pose.raise ? -3 : 2) * kk;
        hy = 10 - 7 * kk;
        wr = -0.07 - 0.25 * kk;
        fx = hx - 2.5 + (1 - kk) * 3;
        fy = -8.5 + (hy - 3 + 8.5) * kk;
      default:
        hx = 12 + 9 * k;
        wr = -0.07 - 0.12 * k;
        final tw = _twirl();
        if (tw >= 0) {
          // flourish: the staff swings out, twirls and settles back
          wr += math.sin(tw * _pi) * 1.1 + math.sin(tw * 3 * _pi) * 0.18;
          hx += math.sin(tw * _pi) * 3;
        }
    }
    _wx = hx;
    _wy = hy;
    _wr = wr;
    _ws = fs;
    Rig.d(c, _sp(l, _kWeapon, l.weapon), _wx, _wy, rot: _wr, sx: fs);
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 5, sy + 3, hx - 1.5, hy, l.armW, _sleeve(l));
    Rig.limb(c, 1, -sy, 6, -sy - 2, fx - 1, fy, l.armW, _sleeve(l));
    _hands(c, l, hx, hy, fx, fy);
    // free hand: live spell flame in the signature colour
    final fl = 0.5 + 0.5 * math.sin(t * 13) * math.sin(t * 7.3);
    Fx.glow(c, fx + 3, fy, 7 + fl * 2 + flame * 14, l.glow, 0.55 + flame * 0.4);
    Fx.glow(c, fx + 3, fy, 3 + flame * 4, 0xFFE6B0, 0.85);
    if ((pose == Pose.slam || pose == Pose.raise) && kk > 0.05) {
      final p = _anchor(Anchor.weapon, l.castX, 0);
      _ringP
        ..strokeWidth = 1.6
        ..color = Color.fromRGBO((l.glow >> 16) & 0xff, (l.glow >> 8) & 0xff, l.glow & 0xff, 0.6 * kk);
      Rig.flush(c);
      c.drawCircle(p, 6 + 16 * kk, _ringP);
    }
  }

  /// Idle weapon twirl progress (0..1), -1 when not twirling.
  static double _twirl() => _idle >= 0 && _idleKind == 0 ? _idle : -1;

  // ------------------------------------------------------------ crossbow
  // Shouldered crossbow / launcher held forward in both hands (trigger hand
  // right, fore-grip left): recoil kick on the basic, the off hand leaves the
  // stock to throw / set traps (push, throwFlick, crouch), raised for ults.
  static void _poseCrossbow(Canvas c, HeroLook l, double ct, double t, double mv, double w, int slot, Pose pose) {
    final k = _k(slot, ct), kk = math.max(0.0, k);
    final sw = math.sin(w) * 1.0 * mv;
    var wx = 7.0 + sw, wy = 4.5, wr = 0.0, fs = 1.0;
    var free = 0.0; // 1 = off hand away from the fore-grip
    var fx = 0.0, fy = 0.0;
    final rc = slot == 0 && ct >= 0 && ct < 0.18 ? math.sin(ct / 0.18 * _pi) : 0.0;
    wx -= rc * 4.5;
    wr -= rc * 0.06;
    switch (pose) {
      case Pose.crouch:
        // weapon tucked, off hand sets something on the ground ahead-left
        wr = 0.55 * kk;
        wx -= 3 * kk;
        free = kk;
        fx = 15 + 6 * kk;
        fy = -12 - 2 * kk;
      case Pose.push:
      case Pose.throwFlick:
        free = kk;
        fx = 10 + 14 * k;
        fy = -11 + 3 * kk;
        wr = 0.25 * kk;
      case Pose.raise:
      case Pose.volley:
        fs = 1 - 0.45 * kk;
        wx -= 2 * kk;
        wr = -0.05 * kk;
      case Pose.charge:
        wr = 0.7 * kk;
        wx -= 4 * kk;
        wy += 2 * kk;
      case Pose.spin:
        wr = -0.4 * kk;
      default:
        final tw = _twirl();
        if (tw >= 0) {
          // checks the bolt: the weapon tilts up and back
          final e = math.sin(tw * _pi);
          wr += e * 0.55;
          fs = 1 - 0.2 * e;
        }
    }
    _wx = wx;
    _wy = wy;
    _wr = wr;
    _ws = fs;
    final cr = math.cos(wr), sr = math.sin(wr);
    // trigger grip (weapon space 1, 1.5) and fore-grip (14, -1)
    final tx = wx + 1 * fs * cr - 1.5 * sr, ty = wy + 1 * fs * sr + 1.5 * cr;
    final gx = wx + 14 * fs * cr + 1 * sr, gy = wy + 14 * fs * sr - 1 * cr;
    final lhx = gx + (fx - gx) * free, lhy = gy + (fy - gy) * free;
    Rig.d(c, _sp(l, _kWeapon, l.weapon), wx, wy, rot: wr, sx: fs);
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 3, sy + 1, tx - 1, ty, l.armW, _sleeve(l));
    Rig.limb(c, 1, -sy, 9, -sy + 2, lhx - 1, lhy, l.armW, _sleeve(l));
    _hands(c, l, tx, ty, lhx, lhy);
    if (free > 0.05 && pose != Pose.crouch) {
      Fx.glow(c, lhx + 3, lhy, 6 + 8 * free, l.glow, 0.5 * free);
    }
    if (rc > 0.05) {
      final m = _anchor(Anchor.weapon, l.castX, l.castY);
      Fx.glow(c, m.dx + 3, m.dy, 8 + 8 * rc, l.glow, 0.55 * rc);
      Fx.flare(c, m.dx + 4, m.dy, 6 + 6 * rc, 0xFFF4D0, 0.6 * rc, 0);
    }
  }

  // ------------------------------------------------------------ hammer
  static double _hammerRot(double ct, double rest) {
    if (ct < 0) return rest;
    if (ct < 0.07) return rest + (1.5 - rest) * _ease(ct / 0.07);
    if (ct < 0.19) return 1.5 + (-0.85 - 1.5) * _ease((ct - 0.07) / 0.12);
    if (ct < 0.5) return -0.85 + (rest + 0.85) * _ease((ct - 0.19) / 0.31);
    return rest;
  }

  /// Overhead slam timeline: (lift, strike) for raise (long) / slam (short).
  static double _lift(int slot, Pose pose, double ct) {
    final a = pose == Pose.raise && slot == 3 ? 0.22 : 0.1, b = a + 0.06;
    if (ct < 0) return 0;
    if (ct < a) return _ease(ct / a);
    if (ct < b) return 1 - _ease((ct - a) / (b - a));
    return 0;
  }

  static double _strike(int slot, Pose pose, double ct) {
    final a = pose == Pose.raise && slot == 3 ? 0.22 : 0.1, b = a + 0.06, r = b + (slot == 3 ? 0.5 : 0.32);
    if (ct < a || ct >= r) return 0;
    if (ct < b) return _ease((ct - a) / (b - a));
    return 1 - _ease((ct - b) / (r - b));
  }

  /// Impact squash right after the strike lands.
  static double _impact(HeroLook l, Pose pose, int slot, double ct) {
    final b = (pose == Pose.raise && slot == 3 ? 0.22 : 0.1) + 0.06;
    final u = ct - b;
    if (ct < 0 || u < 0 || u > 0.12) return 0;
    return math.sin(u / 0.12 * _pi);
  }

  static void _poseHammer(Canvas c, HeroLook l, double ct, int slot, Pose pose) {
    const rest = 0.22;
    var hr = rest, ox = 5.0, oy = 11.0, fs = 1.0;
    final k = _k(slot, ct), kk = math.max(0.0, k);
    switch (pose) {
      case Pose.sweep:
        hr = rest + (k < 0 ? (-k / 0.3) * (1.9 - rest) : -k * (rest + 1.6));
      case Pose.charge:
        hr = rest - 0.32 * kk;
        ox = 5 + 4 * kk;
        oy = 11 - 5 * kk;
      case Pose.brace:
        hr = rest - 0.37 * kk;
        fs = 1 - 0.5 * kk;
        ox = 5 + 7 * kk;
        oy = 11 - 7 * kk;
      case Pose.raise:
      case Pose.slam:
        final lf = _lift(slot, pose, ct), sk = _strike(slot, pose, ct);
        fs = 1 - 0.6 * lf + 0.12 * sk;
        hr = rest * (1 - lf - sk) - 0.05 * sk;
        ox = 5 + 9 * sk - 2 * lf;
        oy = 11 - 9 * sk - 6 * lf;
      default:
        hr = _hammerRot(ct, rest);
        final tw = _twirl();
        if (tw >= 0) {
          // hefts the hammer off the shoulder and back
          final e = math.sin(tw * _pi);
          hr += e * 0.85;
          fs = 1 - 0.25 * e;
          ox += 2 * e;
        }
    }
    final ca = math.cos(hr), sa = math.sin(hr);
    _wx = ox;
    _wy = oy;
    _wr = hr;
    _ws = fs;
    final h1x = ox - 1 * ca * fs, h1y = oy - 1 * sa * fs;
    final h2x = ox + 9 * ca * fs, h2y = oy + 9 * sa * fs;
    Rig.d(c, _sp(l, _kWeapon, l.weapon), ox, oy, rot: hr, sx: fs);
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 4, sy, h1x, h1y, l.armW, _sleeve(l));
    Rig.limb(c, 1, -sy, 12, -10, h2x, h2y, l.armW, _sleeve(l));
    _hands(c, l, h1x, h1y, h2x, h2y);
    final im = (pose == Pose.raise || pose == Pose.slam) ? _impact(l, pose, slot, ct) : 0.0;
    if (im > 0.02) {
      final p = _anchor(Anchor.weapon, l.castX, 0);
      Fx.glow(c, p.dx, p.dy, 22 + 18 * im, l.glow, 0.6 * im);
      _ringP
        ..strokeWidth = 2
        ..color = Color.fromRGBO((l.glow >> 16) & 0xff, (l.glow >> 8) & 0xff, l.glow & 0xff, 0.7 * im);
      Rig.flush(c);
      c.drawCircle(p, 10 + 22 * (1 - im), _ringP);
    }
  }

  // ------------------------------------------------------------ orb
  // floating crystal orb over the right palm, open gauntlet in the left
  static void _poseOrb(Canvas c, HeroLook l, double ct, double t, double mv, double w, int slot, Pose pose) {
    final k = _k(slot, ct), kk = math.max(0.0, k);
    final sw = math.sin(w) * 1.8 * mv;
    var hx = 12.5 + sw, hy = 10.0, fx = 11.5 - sw, fy = -10.5;
    var ox = 4.0, oy = -0.5; // orb offset from the orb hand
    var os = 1.0, gs = 1.0; // orb / gauntlet scale
    switch (pose) {
      case Pose.push:
        hx += 8 * k;
        hy -= 5 * kk;
        fx += 8 * k;
        fy += 5 * kk;
        ox = 4 + 2 * kk;
        oy = -0.5 * (1 - kk) + (fy - hy) / 2 * kk;
      case Pose.raise:
        hx = 12.5 - 5 * kk + sw;
        hy = 10 - 3.5 * kk;
        fx = 11.5 - 5 * kk - sw;
        fy = -10.5 + 3.5 * kk;
        ox = 4 - 8 * kk;
        oy = -0.5 - 6 * kk;
        os = 1 + 0.45 * kk;
      case Pose.slam:
        fx += 11 * k;
        fy += 6 * kk;
        gs = 1 + 0.25 * kk;
        hx -= 3 * kk;
      case Pose.throwFlick:
        // lance: lifted on the wind-up, thrust far on the release
        hx += 10 * k;
        hy -= 3 * kk;
        os = 1 + (k < 0 ? -k * 0.8 : 0);
      default:
        hx += 6 * k;
        hy -= 2.5 * kk;
        fx += 4 * k;
        fy += 2 * kk;
        final tw = _twirl();
        if (tw >= 0) {
          // the orb loops once around the palm
          final a = 2 * _pi * _ease(tw);
          ox += math.sin(a) * 7;
          oy -= (1 - math.cos(a)) * 5;
        }
    }
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 6, sy + 2.5, hx - 1, hy, l.armW, _sleeve(l));
    Rig.limb(c, 1, -sy, 6, -sy - 2.5, fx - 1, fy, l.armW, _sleeve(l));
    final h = _hand(l.hand);
    Rig.d(c, h, hx, hy, useRim: false, sx: l.handR, sy: l.handR);
    if (l.aux != null) {
      Rig.d(c, _sp(l, _kAux, l.aux!), fx, fy, rot: -0.2 + kk * 0.3, sx: gs, sy: gs);
    } else {
      Rig.d(c, h, fx, fy, useRim: false, sx: l.handR, sy: l.handR);
    }
    if (pose == Pose.slam && kk > 0.05) {
      Fx.glow(c, fx + 6, fy, 10 + 14 * kk, l.glow, 0.6 * kk);
    }
    _wx = hx + ox;
    _wy = hy + oy + math.sin(t * 2.2) * 0.7;
    _wr = 0;
    if (l.orbiters > 0) {
      // the spheres orbit the body instead (see _orbiters): a palm spark
      Fx.glow(c, _wx, _wy, (6 + kk * 10) * os, l.glow, 0.3 + kk * 0.45);
      Fx.glow(c, fx + 3, fy, 4 + kk * 8, l.glow, 0.25 + kk * 0.4);
      return;
    }
    Fx.glow(c, _wx, _wy, (12 + kk * 8) * os, l.glow, 0.35 + kk * 0.4);
    Rig.d(c, _sp(l, _kWeapon, l.weapon), _wx, _wy, drop: false, sx: os, sy: os);
    // motes orbiting the orb
    for (var i = 0; i < 3; i++) {
      final a = t * 2.6 + i * 2.094;
      Fx.glow(c, _wx + math.cos(a) * 9 * os, _wy + math.sin(a) * 4.5 * os, 2.2, l.glow, 0.55 + 0.3 * math.sin(a));
    }
  }

  // ------------------------------------------------------------ bow
  // grip hand forward-left, string hand draws back with the charge
  static void _poseBow(Canvas c, HeroLook l, HeroVisual v, double t, double mv, double w, int slot, Pose pose) {
    final ct = v.castTime;
    var draw = 0.3 + v.charge.clamp(0.0, 1.0) * 0.7;
    final snap = pose == Pose.throwFlick ? 0.05 : 0.07;
    if (ct >= 0 && ct < 0.45) draw = ct < snap ? 0.0 : math.min(draw, (ct - snap) / (0.45 - snap) * draw);
    if (pose == Pose.volley && ct >= 0 && ct < 0.3) {
      // three quick releases
      final u = (ct % 0.1) / 0.1;
      draw = u < 0.3 ? 0.0 : (u - 0.3) / 0.7 * 0.8;
    }
    if (v.channeling) draw = math.max(draw, 0.85);
    final k = _k(slot, ct), kk = math.max(0.0, k);
    final up = pose == Pose.volley || pose == Pose.raise ? (ct < 0.6 ? 1.0 - _ease((ct - 0.35) / 0.25) : 0.0) : 0.0;
    final rc = ct >= 0 && ct < 0.12 ? math.sin(ct / 0.12 * _pi) * (slot == 3 ? 4.5 : 2.2) : 0.0;
    final sw = math.sin(w) * 1.2 * mv;
    final crouch = pose == Pose.crouch ? kk : 0.0;
    final bx = 17.5 - rc + sw - 4 * crouch - 3 * up, by = -2.0;
    final bsy = 1 - 0.3 * up; // bow tilted toward the sky
    final asx = 1 - 0.55 * up; // arrow foreshortened when aimed up
    final sy = l.shoulderY;
    _wx = bx;
    _wy = by;
    _wr = 0;
    // bow arm (left) then the bow
    Rig.limb(c, 1, -sy, 9, -sy + 1, bx - 1.5, by - 0.5, l.armW, _sleeve(l));
    Rig.d(c, _sp(l, _kWeapon, l.weapon), bx, by, sy: bsy);
    final nx = bx - 7 - draw * 13 * (1 - 0.4 * up), ny = by;
    // string (tips at -5.5, +-28.5 in bow space)
    _cp
      ..reset()
      ..moveTo(bx - 5.5, by - 28.5 * bsy)
      ..lineTo(nx, ny)
      ..lineTo(bx - 5.5, by + 28.5 * bsy);
    Rig.flush(c);
    _cordP
      ..strokeWidth = 1.5
      ..color = const Color(0x90140C18);
    c.drawPath(_cp, _cordP);
    _cordP
      ..strokeWidth = 0.6
      ..color = Color(mixC(0xFFF0E6CC, Rig.flashCol, Rig.flashK));
    c.drawPath(_cp, _cordP);
    final chg = math.max(v.charge.clamp(0.0, 1.0), slot == 3 && ct < 0.4 ? 1 - ct / 0.4 : 0.0);
    if (l.aux != null && (ct < 0 || ct > snap + 0.03 || v.channeling)) {
      Rig.d(c, _sp(l, _kAux, l.aux!), nx, ny, useRim: false, sx: asx);
      final tx = nx + 31 * asx;
      Fx.glow(c, tx, ny, 5 + chg * 12 + up * 6, l.glow, 0.45 + chg * 0.4);
      Fx.glow(c, tx, ny, 1.6 + chg * 2, 0xFFFFFF, 0.8);
      if (chg > 0.6) Fx.flare(c, tx, ny, 7 + chg * 5, 0xFFF0C0, chg * 0.6, t * 1.5);
    }
    // string arm (right)
    Rig.limb(c, 1, sy, 3 - draw * 3, sy - 1, nx - 0.5, ny + 1.8, l.armW, _sleeve(l));
    _hands(c, l, bx - 0.5, by, nx - 0.5, ny + 1.4);
  }

  // ------------------------------------------------------------ daggers
  static double _slash(double ct, double delay) {
    final u = ct - delay;
    if (ct < 0 || u < 0 || u > 0.4) return 0;
    if (u < 0.06) return -_ease(u / 0.06) * 0.35;
    if (u < 0.15) return -0.35 + 1.35 * _ease((u - 0.06) / 0.09);
    return 1 - _ease((u - 0.15) / 0.25);
  }

  // one per hand: alternating slashes, throws, cross-slash, crouch, spin
  static void _poseDaggers(Canvas c, HeroLook l, double ct, double t, double mv, double w, int slot, Pose pose) {
    final rev = l.reverseGrip, off = l.offhandReverse;
    final sw = math.sin(w) * 2.4 * mv;
    final wide = rev ? 2.5 : 0.0;
    final base = rev ? _pi - l.gripSplay : l.gripSplay;
    final lb = off ? _pi - 0.75 : base;
    final k = _k(slot, ct), kk = math.max(0.0, k);
    double rx, ry, lx, ly, rr, lr;
    switch (pose) {
      case Pose.throwFlick:
        rx = 12 + 10 * k + sw;
        ry = 10 + wide - 7 * kk;
        rr = base * (1 - kk);
        lx = (off ? 6.5 : 12) - 3 * kk - sw;
        ly = -10 - wide - (off ? 1.5 : 0);
        lr = -lb;
      case Pose.cross:
      case Pose.push:
        final s = _slash(ct, 0);
        final sp = pose == Pose.cross ? 1.0 : -0.6; // push = flourish outward
        rx = 12 + s * 8 + sw;
        ry = 10 + wide - s * 13 * sp;
        lx = 12 + s * 8 - sw;
        ly = -10 - wide + s * 13 * sp;
        rr = base - s * 1.1 * sp;
        lr = -base + s * 1.1 * sp;
      case Pose.crouch:
        rx = 12 - 4 * kk;
        ry = 10 + wide - 2 * kk;
        lx = (off ? 6.5 : 12) - 4 * kk;
        ly = -10 - wide + 2 * kk;
        rr = base + (rev ? 0 : 1.2) * kk;
        lr = -lb - (rev || off ? 0 : 1.2) * kk;
      case Pose.spin:
        rx = 8;
        ry = 15;
        lx = 8;
        ly = -15;
        rr = _pi / 2 - 0.4;
        lr = -_pi / 2 + 0.4;
      default:
        final s1 = _slash(ct, 0), s2 = _slash(ct, 0.09) * 0.75;
        rx = 12 + s1 * 9 + sw;
        ry = 10 + wide - s1 * 11;
        lx = (off ? 6.5 : 12) + s2 * 8 - sw;
        ly = -10 - wide - (off ? 1.5 : 0) + s2 * 9;
        rr = base - s1 * (rev ? 0.7 : 1.15);
        lr = -lb + s2 * (rev || off ? 0.7 : 1.15);
        final tw = _twirl();
        if (tw >= 0) {
          // blade flip: both daggers spin a full turn in the fingers
          rr += 2 * _pi * _ease(tw);
          lr -= 2 * _pi * _ease(math.min(1, tw * 1.15));
        }
    }
    final sy = l.shoulderY;
    Rig.limb(c, 1, sy, 6, sy + 2.5, rx - 1, ry, l.armW, _sleeve(l));
    Rig.limb(c, 1, -sy, 6, -sy - 2.5, lx - 1, ly, l.armW, _sleeve(l));
    final wp = _sp(l, _kWeapon, l.weapon);
    Rig.d(c, wp, rx, ry, rot: rr);
    Rig.d(c, wp, lx, ly, rot: lr, sy: -1);
    _hands(c, l, rx, ry, lx, ly);
    _wx = rx;
    _wy = ry;
    _wr = rr;
    if (pose == Pose.spin && ct >= 0 && ct < 0.5) {
      // blade trail ring while spinning
      final a = 1 - ct / 0.5;
      _ringP
        ..strokeWidth = 2.2
        ..color = Color.fromRGBO((l.glow >> 16) & 0xff, (l.glow >> 8) & 0xff, l.glow & 0xff, 0.55 * a);
      Rig.flush(c);
      c.drawCircle(Offset.zero, 26, _ringP);
    }
  }

  static void _castGlow(Canvas c, HeroLook l, double ct, int slot) {
    if (ct < 0 || ct > 0.8) return;
    final k = _k(slot, ct);
    if (k <= 0.02) return;
    final big = slot == 3 ? 1.6 : (slot == 0 ? 0.8 : 1.0);
    final p = _anchor(Anchor.weapon, l.castX, l.castY);
    Fx.glow(c, p.dx, p.dy, (12 + 16 * k) * big, l.glow, 0.5 * k);
    if (slot == 3) Fx.flare(c, p.dx, p.dy, 16 * k, 0xFFFFFF, 0.5 * k, ct * 3);
  }

  // ------------------------------------------------------------ death / respawn
  static final Path _shard = Path()
    ..moveTo(-1.2, -2.6)
    ..lineTo(1.5, -0.6)
    ..lineTo(0.6, 2.8)
    ..lineTo(-1.5, 0.8)
    ..close();
  static final Path _petal = Path()..addOval(const Rect.fromLTRB(-2.4, -1.1, 2.4, 1.1));

  static void _bit(Canvas c, Path p, double x, double y, double rot, double s, int argb) {
    _pp.color = Color(argb);
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    c.scale(s);
    c.drawPath(p, _pp);
    c.restore();
  }

  /// Death: the body collapses and dissolves into its element.
  static void _dissolve(Canvas c, double x, double y, HeroLook l, double d, double sc) {
    final e = 1 - (1 - d) * (1 - d);
    final a = 1 - d * d;
    final ai = ((a * 255).round() & 0xFF) << 24;
    if (d < 0.4) Fx.glow(c, x, y, 44 * sc * (0.6 + d), l.glow, 0.55 * (1 - d / 0.4));
    for (var i = 0; i < 20; i++) {
      final h = (i * 0.6180339) % 1.0;
      final an = i * 2.39996 + h;
      final h2 = (i * 0.7548776 + 0.31) % 1.0;
      final r = (8 + 52 * e * (0.45 + h2 * 0.8)) * sc;
      final px = x + math.cos(an) * r, py = y + math.sin(an) * r * 0.85;
      final spin = an + e * (4 + h * 6);
      switch (l.ambient) {
        case Ambient.embers:
          final ry = py - 30 * e * (0.5 + h);
          Fx.soft(c, px, ry, 4 + h * 4, 0x2A2224, 0.5 * a);
          _bit(c, _shard, px + 2, ry - 2, spin, 1.0 + h * 0.6, ai | 0x6A5E5A);
          Fx.glow(c, px, ry, 4.2, 0xFF7A1A, 0.95 * a * (1 - h * 0.4));
          Fx.glow(c, px, ry, 1.4, 0xFFE0A0, a);
        case Ambient.frost:
          _bit(c, _shard, px, py, spin, 1.4 + h * 1.0, ai | 0xCFF4FF);
          Fx.glow(c, px, py, 4.5, 0x7FE3FF, 0.7 * a);
        case Ambient.leaves:
          final dy = py - 12 * e + math.sin(an * 3 + e * 6) * 4;
          _bit(c, _petal, px, dy, spin, 1.3 + h * 0.6, ai | (i.isEven ? 0xF4B8D0 : 0x8CBF4A));
          if (i % 3 == 0) Fx.glow(c, px, dy, 3.4, 0xC8FF6A, 0.8 * a);
        case Ambient.wisps:
          Fx.soft(c, px, py - 10 * e, 6 + 12 * e, 0x140C1E, 0.6 * a);
          if (i.isEven) Fx.glow(c, px, py - 10 * e, 3.4, 0xC77DFF, 0.9 * a);
        case Ambient.runes:
          Fx.flare(c, px, py - 22 * e, 5, 0x3FE8FF, a, spin);
        case Ambient.stars:
          Fx.flare(c, px, py - 26 * e * h, 4.6, 0xFFE8A0, a, spin);
          if (i.isEven) Fx.glow(c, px, py, 3.4, 0xFFD45C, 0.7 * a);
        case Ambient.glass:
          _bit(c, _shard, px, py, spin, 1.4 + h * 0.9, ai | (i.isEven ? 0xFFD0E8 : 0xF08CC0));
          if (i % 3 == 0) Fx.flare(c, px, py, 4.4, 0xFFE6F2, a, spin);
        case Ambient.hunt:
          final dy = py - 8 * e + math.sin(an * 3 + e * 6) * 3;
          _bit(c, _petal, px, dy, spin, 1.2 + h * 0.5, ai | (i.isEven ? 0xC88A40 : 0x8A5A2B));
          if (i % 3 == 0) Fx.glow(c, px, dy, 3.2, 0xFFB347, 0.8 * a);
        case Ambient.cinders:
          final ry = py - 20 * e * (0.5 + h);
          _bit(c, _shard, px, ry, spin, 1.1 + h * 0.5, ai | 0x4A4448);
          Fx.glow(c, px, ry, 3.6, 0xFF7A2A, 0.9 * a * (1 - h * 0.4));
        case Ambient.sparks:
          _bit(c, _shard, px, py, spin, 1.0 + h * 0.6, ai | (i.isEven ? 0xF2C230 : 0x26242A));
          if (i.isEven) Fx.flare(c, px, py, 4.2, 0x5CF0FF, a, spin);
        case Ambient.blood:
          final dy = py + 6 * e;
          _bit(c, _petal, px, dy, spin, 1.1 + h * 0.6, ai | (i.isEven ? 0xB0202A : 0x6A0E16));
          if (i % 3 == 0) Fx.glow(c, px, dy, 3.4, 0xFF3A2A, 0.7 * a);
        case Ambient.voidDust:
          Fx.soft(c, px, py - 6 * e, 5 + 10 * e, 0x0E1430, 0.6 * a);
          if (i.isEven) Fx.flare(c, px, py - 6 * e, 4, i % 4 == 0 ? 0xE8C060 : 0x8C9CFF, a, spin);
        case Ambient.chimes:
          _bit(c, _shard, px, py, spin, 1.2 + h * 0.6, ai | (i.isEven ? 0xB8862E : 0x6FD8B8));
          if (i % 3 == 0) Fx.glow(c, px, py, 3.6, 0xFFC27A, 0.8 * a);
        case Ambient.blades:
          final dy = py - 10 * e + math.sin(an * 3 + e * 6) * 4;
          _bit(c, _petal, px, dy, spin, 1.2 + h * 0.6, ai | (i.isEven ? 0xA8D82A : 0x41564C));
          if (i % 3 == 0) Fx.glow(c, px, dy, 3.2, 0xD4FF4A, 0.8 * a);
        case Ambient.fireflies:
          final ry = py - 34 * e * (0.4 + h);
          Fx.glow(c, px, ry, 4.4, 0xE8FF7A, 0.9 * a);
          Fx.glow(c, px, ry, 1.4, 0xFFFFFF, a);
          if (i % 3 == 0) _bit(c, _petal, px, py, spin, 1.2 + h * 0.5, ai | 0xE88AA8);
        case Ambient.ink:
          Fx.soft(c, px, py + 4 * e, 5 + 9 * e, 0x101014, 0.75 * a);
          if (i % 4 == 0) _bit(c, _shard, px, py, spin, 1.0 + h * 0.5, ai | 0xE0303A);
      }
    }
  }

  /// Respawn: element motes converge, a light shaft fades, the body forms.
  static void _materialise(Canvas c, double x, double y, HeroLook l, double s, double t, double sc) {
    final k = 1 - s;
    final a = math.sin(s * _pi);
    for (var i = 0; i < 10; i++) {
      final an = i * 0.628 + t * 1.5;
      final r = (14 + 50 * k) * sc;
      Fx.glow(c, x + math.cos(an) * r, y + math.sin(an) * r * 0.85, 3, l.glow, 0.85 * a);
    }
    Fx.shaft(c, x, y + 8, 34 * sc, 120 * sc, l.glow, 0.9 * k);
    _ringP
      ..strokeWidth = 2
      ..color = Color.fromRGBO((l.glow >> 16) & 0xff, (l.glow >> 8) & 0xff, l.glow & 0xff, 0.7 * a);
    c.drawCircle(Offset(x, y), (10 + 34 * k) * sc, _ringP);
  }

  // ------------------------------------------------------------ shared parts
  static Sprite _boot(HeroLook l) {
    final b = l.boot;
    if (b != null) return _sp(l, _kBoot, b);
    return _bootDefault ??= _bake(PartDef(const Rect.fromLTRB(-6, -5, 6, 5), (c) {
      Cel.part(c, Bk.oval(0, 0, 4.4, 3), 0xFF2C1A22, d: 1.6, h: 0.8);
    }));
  }

  static Sprite _hand(int col) => _handSp[col] ??= _bake(PartDef(const Rect.fromLTRB(-5, -5, 5, 5), (c) {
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
          FxBatch.glow(c, px, py, 3.2, 0xFF7A1A, 0.55 * al);
          FxBatch.glow(c, px, py, 1.1, 0xFFE0A0, 0.9 * al);
        }
      case Ambient.runes:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.35 + i / 4) % 1.0;
          final px = x + math.sin(i * 4.3 + 1) * 20 * sc;
          final py = y - u * 30;
          FxBatch.flare(c, px, py, 3.4, 0x3FE8FF, 0.7 * math.sin(u * _pi), t * 2 + i);
        }
      case Ambient.frost:
        for (var i = 0; i < 6; i++) {
          final u = (t * 0.25 + i / 6) % 1.0;
          final an = i * 1.7 + t * 0.4;
          final r = (16 + u * 14) * sc;
          final al = math.sin(u * _pi);
          FxBatch.glow(c, x + math.cos(an) * r, y + math.sin(an) * r, 2.6, 0xBFEFFF, 0.6 * al);
        }
        FxBatch.soft(c, x, y + 4, 30 * sc, 0xA8D8F0, 0.06);
      case Ambient.leaves:
        for (var i = 0; i < 5; i++) {
          final u = (t * 0.3 + i / 5) % 1.0;
          final an = i * 2.3 + t * 0.6;
          final px = x + math.cos(an) * (14 + u * 10) * sc, py = y + math.sin(an) * (14 + u * 10) * sc - u * 6;
          FxBatch.glow(c, px, py, 2.4, i.isEven ? 0xC8FF6A : 0xFFE88A, 0.7 * math.sin(u * _pi));
        }
      case Ambient.wisps:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.35 + i / 4) % 1.0;
          final px = x + math.sin(i * 3.7 + t * 0.8) * 14 * sc, py = y + 6 - u * 26;
          FxBatch.soft(c, px, py, 5 + u * 6, 0x2A1838, 0.35 * math.sin(u * _pi));
          FxBatch.glow(c, px, py, 2, 0xC77DFF, 0.35 * math.sin(u * _pi));
        }
      case Ambient.stars:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.5 + i / 4) % 1.0;
          final an = i * 1.57 + t * 0.9;
          final r = 22 * sc;
          FxBatch.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 3, 0xFFE8A0, 0.6 * math.sin(u * _pi), an);
        }
      case Ambient.glass:
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.4 + i / 4) % 1.0;
          final an = i * 1.9 - t * 0.7;
          final r = (18 + 6 * u) * sc;
          FxBatch.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 2.6, i.isEven ? 0xF08CC0 : 0xBFEFFF,
              0.6 * math.sin(u * _pi), an * 2);
        }
      case Ambient.hunt:
        // drifting amber dust motes / pollen of the hunting grounds
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.28 + i / 4) % 1.0;
          final an = i * 2.1 + t * 0.35;
          final px = x + math.cos(an) * (16 + u * 8) * sc, py = y + math.sin(an) * (16 + u * 8) * sc + u * 6;
          FxBatch.glow(c, px, py, 2.2, 0xFFB347, 0.55 * math.sin(u * _pi));
        }
      case Ambient.cinders:
        // sparks shaken off the hot chain links
        for (var i = 0; i < 5; i++) {
          final u = (t * 0.55 + i / 5) % 1.0;
          final px = x + math.sin(i * 4.7 + 0.5) * 18 * sc + math.sin(t * 2 + i) * 2;
          final py = y + 6 - u * 26;
          final al = math.sin(u * _pi);
          FxBatch.glow(c, px, py, 2.6, 0xFF7A2A, 0.6 * al);
          FxBatch.glow(c, px, py, 0.9, 0xFFE0A0, 0.9 * al);
        }
      case Ambient.sparks:
        // crackling cyan arcs off the backpack tank
        for (var i = 0; i < 3; i++) {
          final u = (t * 1.3 + i / 3) % 1.0;
          if (u > 0.35) continue;
          final an = i * 2.4 + (t * 3).floorToDouble() * 1.7;
          final r = (14 + 8 * u) * sc;
          FxBatch.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 3.2, 0x5CF0FF, 0.9 * (1 - u / 0.35), an);
        }
      case Ambient.blood:
        // red mist drifting low around the berserker
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.3 + i / 4) % 1.0;
          final an = i * 1.6 - t * 0.5;
          final r = (14 + u * 12) * sc;
          FxBatch.soft(c, x + math.cos(an) * r, y + math.sin(an) * r + 4, 5 + u * 4, 0x8A1018, 0.22 * math.sin(u * _pi));
          FxBatch.glow(c, x + math.cos(an) * r, y + math.sin(an) * r + 4, 1.8, 0xFF3A2A, 0.5 * math.sin(u * _pi));
        }
      case Ambient.voidDust:
        // slow starfield specks circling the robe
        for (var i = 0; i < 5; i++) {
          final u = (t * 0.22 + i / 5) % 1.0;
          final an = i * 1.26 + t * 0.5;
          final r = (20 + 5 * math.sin(u * _pi)) * sc;
          FxBatch.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 2.4, i.isEven ? 0x8C9CFF : 0xE8C060,
              0.55 * math.sin(u * _pi), an);
        }
      case Ambient.chimes:
        // a faint bronze hum: warm motes shaken loose, drifting up
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.4 + i / 4) % 1.0;
          final px = x + math.sin(i * 4.1 + 0.7) * 22 * sc, py = y + 4 - u * 28;
          final al = math.sin(u * _pi);
          FxBatch.glow(c, px, py, 2.4, i.isEven ? 0xFFC27A : 0x6FD8B8, 0.55 * al);
        }
      case Ambient.blades:
        // quick green glints darting around her
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.9 + i / 4) % 1.0;
          if (u > 0.5) continue;
          final an = i * 1.9 + (t * 0.9 + i / 4).floorToDouble() * 2.3;
          final r = (16 + 14 * u) * sc;
          FxBatch.flare(c, x + math.cos(an) * r, y + math.sin(an) * r, 2.8, 0xD4FF4A, 0.8 * math.sin(u * 2 * _pi), an);
        }
      case Ambient.fireflies:
        // slow wandering lights that blink
        for (var i = 0; i < 6; i++) {
          final an = i * 1.05 + t * (0.35 + i * 0.05);
          final r = (24 + 7 * math.sin(t * 0.8 + i * 1.7)) * sc;
          final px = x + math.cos(an) * r, py = y + math.sin(an * 1.3) * r * 0.8 - 4;
          final al = 0.5 + 0.5 * math.sin(t * 2.6 + i * 2.1);
          FxBatch.glow(c, px, py, 3.0, 0xE8FF7A, 0.7 * al);
          FxBatch.glow(c, px, py, 1.0, 0xFFFFFF, 0.8 * al);
        }
      case Ambient.ink:
        // drops of ink falling off the brush and spreading on the ground
        for (var i = 0; i < 4; i++) {
          final u = (t * 0.35 + i / 4) % 1.0;
          final an = i * 2.4 + 0.6;
          final px = x + math.cos(an) * 20 * sc, py = y + math.sin(an) * 16 * sc + 6;
          FxBatch.soft(c, px, py, 3 + u * 6, 0x101014, 0.5 * math.sin(u * _pi));
        }
    }
    FxBatch.flush(c);
  }
}
