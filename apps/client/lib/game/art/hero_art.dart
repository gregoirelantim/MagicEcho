// Top-down procedural heroes for Magic Echo (dark-fantasy pass).
//
// Each hero is a small rig of pre-rendered part sprites (cape, torso with
// pauldrons, head / headgear, weapon, extras) baked once at 3x into
// ui.Image and animated live with canvas transforms (walk, cape sway, cast),
// plus a few live strokes (arms, bow string) and additive magic glows.
// Silhouettes carry the identity (hat brim, ice spikes, antlers, scarf and
// reversed blades, giant pauldrons + hammer, horizontal bow, porcelain mask).
// Volume = baked overhead shading + AO; the world-space top-left moonlight is
// added live as a thin rim (offset silhouette copy) and the cast shadow.
import 'dart:math' as math;
import 'dart:ui';

import 'package:game_core/data.dart';

import 'art_kit.dart';
import 'hero_looks.dart';
import 'hero_rig.dart';
import 'portrait_art.dart';
import '../palette.dart';

/// Mutable render state of one hero, reused every frame by the caller.
class HeroVisual {
  int heroIndex = 0;
  double aim = 0; // radians
  double walkPhase = 0; // radians, advanced by the caller while moving
  double moveAmount = 0; // 0..1
  double castTime = 99; // seconds since last cast
  int castSlot = -1; // 0 basic, 1 spell1, 2 spell2, 3 ultimate
  double hitFlash = 0; // 0..1
  double opacity = 1;
  bool frozen = false,
      stunned = false,
      rooted = false,
      slowed = false,
      buffed = false,
      marked = false,
      downed = false,
      dashing = false,
      channeling = false;
  double reviveProgress = 0; // 0..1 while downed
  int ring = 0; // 0 none, 1 self, 2 ally, 3 enemy
  double time = 0; // global clock (s)

  // Extra gameplay visuals.
  int form = 0; // Sylve (hero 2): 1 = spectral beast form
  bool barrier = false; // Brann (hero 4): frontal runic barrier arc
  int burnStacks = 0; // 0..3 small flames on the hero
  int chillStacks = 0; // 0..3 frost marks / icy rim
  bool silenced = false; // broken-rune sigil above the head
  int runes = 0; // Brann resource 0..3 (orbiting glyphs, empowered hammer at 3)
  double charge = 0; // 0..1 Kael charged shot
  bool revealed = false; // "spotted" eye ping above the head

  // Optional life-cycle animation (v3 rig), driven by the caller:
  double dying = 0; // 0 alive .. 1 fully dissolved (keep drawing the corpse ~0.9 s)
  double spawn = 1; // 0 .. 1 respawn materialise (1 = fully present)

  // v3 rig extras, driven by the caller:
  double idleT = -1; // seconds into an idle variation (0..0.8), -1 none
  int idleKind = 0; // 0 weapon twirl, 1 look-around
  double basicCd = 0.6; // basic attack cooldown (s): paces the attack recovery
  bool meleeBasic = false; // basic is a melee swing (weapon trail arc)
  bool empowered = false; // next basic empowered by an ability (weapon glow)
  bool mirror = false; // enemy playing a hero of my team (strong team tint)

  // new heroes (8-12), driven by the caller:
  double hpFrac = 1; // 0..1 (Vhar's war paint glows brighter when low)
  int trophies = 0; // Hakon's trophies 0..30 (tooth necklace 5 / 15 / 30)
  bool undying = false; // Vhar's Refus de mourir
}

class _HS {
  Sprite? cape, body, head, weapon, a, b, c, d;
}

class HeroArt {
  static const int _arts = 12; // bespoke rigs (index 6 = Vesper, 7-11 = v3-only heroes)
  static final List<_HS?> _cache = List<_HS?>.filled(_arts, null);
  static _HS? _beast;
  static Sprite? _vines, _ice, _sigilMark, _sigilSilence, _eye, _rune, _frostRim;
  static Path? _flamePath, _motePath, _chevron;

  static const double _res = 3;

  /// Per-hero render scale (Brann bigger, Umbra / Vesper slimmer).
  static const List<double> _scale = [1.0, 1.04, 1.0, 0.92, 1.15, 1.0, 0.95, 1.0, 1.08, 0.88, 1.1, 1.0];

  // head centre (local x) and radius for the world-space rim highlight
  static const List<double> _headX = [1, 0.5, 0.5, 0, 0.5, 0.5, 0.5, 1, 0.5, 0.5, 0.5, 0.5];
  static const List<double> _headR = [17.5, 9.2, 9.4, 9.4, 9.6, 9.6, 9.4, 16, 9.6, 9.4, 9.6, 9.4];

  static final Paint _sp = Paint()..filterQuality = FilterQuality.low;
  static final Paint _rimP = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0x73A8C0D2), BlendMode.srcIn);
  static final Paint _shimA = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0x66F08CC0), BlendMode.srcIn);
  static final Paint _shimB = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0x5570D8FF), BlendMode.srcIn);
  static final Paint _f = Paint();
  static final Paint _s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Paint _addS = Paint()
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Paint _layer = Paint();

  // tone overlay (srcATop colour) applied to sprites and live parts
  static double _ovA = 0;
  static double _ovR = 0, _ovG = 0, _ovB = 0;

  // local-frame offset toward the light for the rim copies (0 = off)
  static double _lx = 0, _ly = 0;
  static bool _rimOn = true;

  static const double _pi = math.pi;

  // ---------------------------------------------------------------- public
  /// (x,y) = collider centre.
  static void paint(Canvas canvas, double x, double y, HeroVisual v) {
    final hi = v.heroIndex.clamp(0, Heroes.all.length - 1);
    final h = Heroes.all[hi];
    final ai = hi % _arts;
    final t = v.time;
    final c = canvas;
    final beast = ai == 2 && v.form == 1;
    final sc = beast ? 1.05 : _scale[ai];

    final layered = v.opacity < 0.995;
    if (layered) {
      if (v.opacity <= 0.01) return;
      _layer.color = Color.fromRGBO(255, 255, 255, v.opacity.clamp(0.0, 1.0));
      c.saveLayer(Rect.fromCircle(center: Offset(x, y), radius: 125), _layer);
    }

    // ---------------- ground layer
    if (v.downed) _downedCircle(c, x, y, t);
    if (v.buffed) _buffAura(c, x, y, ai, h, t, beast);
    // life-cycle fade of the ground marks (death dissolve / respawn)
    final life = v.dying > 0 ? 1 - v.dying.clamp(0.0, 1.0) : v.spawn.clamp(0.0, 1.0);
    if (v.ring != 0 && life > 0.5) _ring(c, x, y, v.ring, v.aim, t, sc, mirror: v.mirror && v.ring == 3);
    // tight navy contact shadow, offset away from the top-left key light
    final shR = (beast ? 25.0 : 19.0) * sc;
    Fx.shadow(c, x + 6, y + 8, shR, shR * 16 / 19, (v.downed ? 0.6 : 0.95) * life);
    if (v.dashing) _dashGhosts(c, x, y, v, h);

    // ---------------- tone
    final flash = v.hitFlash.clamp(0.0, 1.0) * 0.85;
    var frost = v.frozen ? 0.5 : 0.0;
    if (v.slowed) frost = math.max(frost, 0.26);
    if (v.chillStacks > 0) frost = math.max(frost, 0.08 * v.chillStacks.clamp(0, 3));
    final dark = v.downed ? 0.45 : 0.0;

    // ---------------- v3 rig (data-driven look); Sylve's beast form stays v2
    final look = beast ? null : HeroLooks.of(ai);
    if (look != null) {
      HeroRig.paint(c, x, y, v, look, ground: false, frost: frost, dark: dark);
      _statuses(c, x, y, v, ai, t, beast);
      if (layered) c.restore();
      return;
    }
    _setTone(flash, frost, dark);

    // ---------------- hero body (local frame: +x forward, +y right hand)
    var rot = v.aim;
    if (v.downed) rot += 0.5 + math.sin(t * 1.3) * 0.05;
    final cr = math.cos(rot), sr = math.sin(rot);
    final k = 0.95 / sc;
    _lx = (kLightX * cr + kLightY * sr) * k;
    _ly = (-kLightX * sr + kLightY * cr) * k;
    _rimOn = !v.frozen && !v.downed && flash < 0.5;
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    if (v.downed) c.scale(0.9);
    final br = 1 + math.sin(t * 2.4 + hi) * 0.014;
    c.scale(sc, sc * br);
    switch (ai) {
      case 0:
        _pyra(c, v);
        break;
      case 1:
        _glacius(c, v);
        break;
      case 2:
        if (beast) {
          _beastForm(c, v);
        } else {
          _sylve(c, v);
        }
        break;
      case 3:
        _umbra(c, v);
        break;
      case 4:
        _brann(c, v);
        break;
      case 5:
        _kael(c, v);
        break;
      default:
        _vesper(c, v);
    }
    c.restore();

    // ---------------- world-space moon highlight on the head / headgear
    final hr = beast ? 0.0 : _headR[ai] * sc;
    if (hr > 0 && !v.frozen) {
      final hx = x + cr * _headX[ai] * sc, hy = y + sr * _headX[ai] * sc;
      final la = math.atan2(kLightY, kLightX);
      _addS
        ..strokeWidth = 1.1
        ..color = Color.fromRGBO(190, 214, 230, v.downed ? 0.08 : 0.26);
      c.drawArc(Rect.fromCircle(center: Offset(hx, hy), radius: hr - 1.6), la - 0.8, 1.6, false, _addS);
    }
    _setTone(0, 0, 0);
    _sp.colorFilter = null;
    _statuses(c, x, y, v, ai, t, beast);
    if (layered) c.restore();
  }

  static void _statuses(Canvas c, double x, double y, HeroVisual v, int ai, double t, bool beast) {
    if (v.chillStacks > 0 && !v.frozen) _chill(c, x, y, v.chillStacks, t);
    if (v.burnStacks > 0) _burn(c, x, y, v.burnStacks, t);
    if (v.rooted) _rooted(c, x, y, t);
    if (v.frozen) _frozen(c, x, y, t);
    if (v.slowed && !v.frozen) _slowMotes(c, x, y, t);
    if (ai == 4 && v.barrier) _barrier(c, x, y, v.aim, t);
    if (ai == 4 && v.runes > 0) _runeOrbit(c, x, y, v.runes, t);
    if (v.buffed && ai == 2) _leafOrbit(c, x, y, t, beast);
    if (v.buffed && ai == 8) _chainGuard(c, x, y, t);
    if (v.buffed && ai == 10) _bloodPact(c, x, y, t);
    if (v.undying) _undying(c, x, y, t);
    if (v.stunned) _stun(c, x, y, t);
    var above = 0;
    if (v.marked) _sigil(c, _markSigil(), x, y - 46, t, 0xC8406E, above++);
    if (v.silenced) _sigil(c, _silenceSigil(), x + (above > 0 ? 24 : 0), y - 46, t, 0x8A70D8, above++);
    if (v.revealed) _revealPing(c, x - (above > 0 ? 24 : 0), y - 46, t);
    if (v.downed) _reviveArc(c, x, y, v.reviveProgress, t);
  }

  /// Round 3/4 front bust for HUD / menus / hero select.
  static void paintPortrait(Canvas canvas, Rect rect, int heroIndex, {double time = 0}) {
    final hi = heroIndex.clamp(0, Heroes.all.length - 1);
    final h = Heroes.all[hi];
    final ai = hi % _arts;
    final c = canvas;
    final r = rect.shortestSide / 2;
    final ctr = rect.center;
    final circle = Rect.fromCircle(center: ctr, radius: r);
    if (PortraitArt.has(ai)) {
      // v3 card art (cached raster per size bucket + live key light)
      PortraitArt.paint(c, circle, ai, time: time);
    } else {
      _drawBust(c, circle, ai);
      // live magic shimmer
      final p = 0.5 + 0.5 * math.sin(time * 2.2 + hi);
      c.save();
      c.clipPath(Path()..addOval(circle));
      Fx.glow(c, ctr.dx + r * 0.62, ctr.dy - r * 0.2, r * 0.6, h.glowColor, 0.06 + p * 0.08);
      c.restore();
    }
    // thin metallic frame
    final fw = math.max(1.4, r * 0.055);
    final fr = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = fw + 1.2
      ..color = const Color(0xCC05070A);
    c.drawCircle(ctr, r - fw / 2, fr);
    fr
      ..strokeWidth = fw
      ..shader = lg(circle.topLeft, circle.bottomRight, const [
        Color(0xFFB8BEC4),
        Color(0xFF50565E),
        Color(0xFF2A2E34),
        Color(0xFF7A828A),
      ], const [
        0,
        0.35,
        0.7,
        1
      ]);
    c.drawCircle(ctr, r - fw / 2, fr);
    fr
      ..shader = null
      ..strokeWidth = math.max(0.7, fw * 0.3)
      ..color = Color(withA(h.glowColor, 0.6));
    c.drawCircle(ctr, r - fw * 1.25, fr);
  }


  // ---------------------------------------------------------------- tone
  static void _setTone(double f, double s, double d) {
    final a = 1 - (1 - d) * (1 - s) * (1 - f);
    _ovA = a;
    if (a < 0.01) {
      _ovA = 0;
      _sp.colorFilter = null;
      return;
    }
    final wd = d * (1 - s) * (1 - f), ws = s * (1 - f), wf = f;
    _ovR = (10 * wd + 150 * ws + 255 * wf) / a;
    _ovG = (12 * wd + 210 * ws + 255 * wf) / a;
    _ovB = (16 * wd + 245 * ws + 255 * wf) / a;
    _sp.colorFilter = ColorFilter.mode(
        Color.fromARGB((a * 255).round(), _ovR.round(), _ovG.round(), _ovB.round()), BlendMode.srcATop);
  }

  static Color _t(int c) {
    if (_ovA <= 0) return Color(c);
    final a = (c >> 24) & 0xff;
    final r = ((c >> 16) & 0xff) * (1 - _ovA) + _ovR * _ovA;
    final g = ((c >> 8) & 0xff) * (1 - _ovA) + _ovG * _ovA;
    final b = (c & 0xff) * (1 - _ovA) + _ovB * _ovA;
    return Color.fromARGB(a, r.round(), g.round(), b.round());
  }

  // ---------------------------------------------------------------- live helpers
  /// Sprite with a thin moonlit rim on its light side (offset silhouette copy).
  static void _part(Canvas c, Sprite? s) {
    if (s == null) return;
    if (_rimOn) {
      c.save();
      c.translate(_lx, _ly);
      s.draw(c, _rimP);
      c.restore();
    }
    s.draw(c, _sp);
  }

  /// Two-segment arm (shoulder -> elbow -> hand), elbow bent outward.
  static void _arm(Canvas c, double sx, double sy, double hx, double hy, double bend, double w,
      int sleeve, int glove) {
    final dx = hx - sx, dy = hy - sy;
    final len = math.sqrt(dx * dx + dy * dy) + 1e-6;
    var nx = -dy / len, ny = dx / len;
    if (ny * sy < 0) {
      nx = -nx;
      ny = -ny;
    }
    final ex = (sx + hx) / 2 + nx * bend, ey = (sy + hy) / 2 + ny * bend;
    final s0 = Offset(sx, sy), e = Offset(ex, ey), h = Offset(hx, hy);
    final cf = Offset(ex + (hx - ex) * 0.45, ey + (hy - ey) * 0.45);
    final ap = _armPath
      ..reset()
      ..moveTo(sx, sy)
      ..lineTo(ex, ey)
      ..lineTo(hx, hy);
    _s
      ..strokeWidth = w * 0.84 + 0.9
      ..color = _t(darkC(sleeve, 0.75));
    c.drawPath(ap, _s);
    _s.strokeWidth = w + 0.9;
    c.drawLine(s0, e, _s);
    _s
      ..strokeWidth = w * 0.84
      ..color = _t(sleeve);
    c.drawPath(ap, _s);
    _s.strokeWidth = w;
    c.drawLine(s0, e, _s);
    _s
      ..strokeWidth = w * 0.3
      ..color = _t(withA(lightC(sleeve, 0.25), 0.45));
    c.drawLine(Offset(sx * 0.55 + ex * 0.45, sy * 0.55 + ey * 0.45), Offset(ex * 0.8 + hx * 0.2, ey * 0.8 + hy * 0.2), _s);
    _s
      ..strokeWidth = w * 0.86
      ..color = _t(glove);
    c.drawLine(cf, h, _s);
    _s
      ..strokeWidth = w * 0.24
      ..color = _t(withA(lightC(glove, 0.3), 0.4));
    c.drawLine(cf, Offset(hx * 0.7 + cf.dx * 0.3, hy * 0.7 + cf.dy * 0.3), _s);
  }

  static final Path _armPath = Path();

  static void _hand(Canvas c, double x, double y, double r, int glove) {
    final rr = r * 1.12;
    _f.color = _t(darkC(glove, 0.7));
    c.drawCircle(Offset(x, y), rr + 0.45, _f);
    _f.color = _t(glove);
    c.drawCircle(Offset(x, y), rr, _f);
    _f.color = _t(withA(lightC(glove, 0.3), 0.6));
    c.drawCircle(Offset(x + rr * 0.3, y - rr * 0.2), rr * 0.38, _f);
  }

  static void _feet(Canvas c, HeroVisual v, int color, double spread, double len) {
    final m = v.moveAmount;
    final s = math.sin(v.walkPhase) * m * 9;
    for (var i = 0; i < 2; i++) {
      final side = i == 0 ? -1.0 : 1.0;
      final fx = 3 + (i == 0 ? s : -s);
      final fy = side * spread;
      final rect = Rect.fromCenter(center: Offset(fx, fy), width: len * 2, height: len * 0.95);
      _f.color = _t(darkC(color, 0.8));
      c.drawOval(rect.inflate(0.6), _f);
      _f.color = _t(color);
      c.drawOval(rect, _f);
      _f.color = _t(lightC(color, 0.22));
      c.drawOval(Rect.fromCenter(center: Offset(fx + len * 0.35, fy), width: len * 0.8, height: len * 0.4), _f);
    }
  }

  static void _cape(Canvas c, Sprite? s, HeroVisual v, double px, {double stretch = 0.07, double k = 1}) {
    if (s == null) return;
    final m = v.moveAmount;
    c.save();
    c.translate(px, 0);
    c.rotate(_capeSway(v) * k);
    c.skew(0, (math.sin(v.walkPhase) * m * 0.1 + math.sin(v.time * 1.7) * 0.025) * k);
    c.scale(1 + m * stretch, 1 - m * 0.03);
    c.translate(-px, 0);
    _part(c, s);
    c.restore();
  }

  static double _thrust(HeroVisual v, double dur) {
    if (v.castTime < 0 || v.castTime > dur) return 0;
    return math.sin(_pi * v.castTime / dur);
  }

  static double _flare(HeroVisual v) => v.castTime < 0 ? 0 : math.exp(-v.castTime * 6);

  static double _capeSway(HeroVisual v) =>
      -math.sin(v.walkPhase) * v.moveAmount * 0.08 + math.sin(v.time * 1.6) * 0.025;

  static double _bodySway(HeroVisual v) => math.sin(v.walkPhase) * v.moveAmount * 0.07;

  static double _armSwing(HeroVisual v) => math.sin(v.walkPhase) * v.moveAmount * 2.5;

  // ---------------------------------------------------------------- bake helpers
  static Sprite _bake(Rect r, void Function(Canvas c) f) => Sprite.bake(r, f, res: _res);

  /// Matte material: overhead dome shading + soft inner edge + thin tinted edge.
  static void _m(Canvas c, Path p, int base, double cx, double cy, double r,
      {double hi = 0.14, double lo = 0.55, double inner = 2.2, double ia = 0.5, double edge = 0.8}) {
    Bk.dome(c, p, cx, cy, r, base, hi: hi, lo: lo);
    if (inner > 0) Bk.inner(c, p, inner, darkC(base, 0.92), ia);
    if (edge > 0) Bk.edge(c, p, withA(darkC(base, 0.9), 0.85), edge);
  }

  /// Polished metal: brighter dome, bevel highlight, specular.
  static void _metal(Canvas c, Path p, int base, double cx, double cy, double r,
      {double spec = 0.42, double bevel = 0.4}) {
    _m(c, p, base, cx, cy, r, hi: 0.42, lo: 0.62, inner: 1.5, ia: 0.55, edge: 0.7);
    Bk.rim(c, p, 0, 0, withA(lightC(base, 0.55), bevel), 0.7, 0.25);
    if (spec > 0) Bk.spec(c, cx - r * 0.12, cy - r * 0.08, r * 0.36, r * 0.22, spec);
  }

  static final Paint _bp = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static void _soft(Canvas c, Path p, int color, double w, double blur) {
    _bp
      ..color = Color(color)
      ..strokeWidth = w
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    c.drawPath(p, _bp);
    _bp.maskFilter = null;
  }

  /// Cloth fold: soft dark crease + faint lit lip, clipped to the cloth.
  static void _fold(Canvas c, Path clip, List<double> pts, int base, [double w = 1.5]) {
    c.save();
    c.clipPath(clip);
    final p = Bk.curve(pts);
    _soft(c, p, withA(darkC(base, 0.75), 0.6), w, w * 0.6);
    c.translate(0.6, 0.6);
    _soft(c, p, withA(lightC(base, 0.25), 0.26), w * 0.45, 0.3);
    c.restore();
  }

  /// Trim / strap line with bevel.
  static void _trim(Canvas c, Path p, int col, double w) {
    Bk.line(c, p, withA(darkC(col, 0.85), 0.85), w + 0.8);
    Bk.line(c, p, col, w);
    Bk.line(c, p, withA(lightC(col, 0.45), 0.5), w * 0.35);
  }

  static Path _torso(double fx, double bx, double hw) => Bk.smooth([
        fx, 0, fx - 1.5, hw * 0.55, fx - 6, hw * 0.92, bx + 6, hw, bx + 1, hw * 0.62, bx, 0, //
        bx + 1, -hw * 0.62, bx + 6, -hw, fx - 6, -hw * 0.92, fx - 1.5, -hw * 0.55,
      ]);

  /// Small glowing dot baked in (normal blend).
  static void _ember(Canvas c, double x, double y, double r, int rgb, [double a = 0.6]) {
    Bk.bakeGlow(c, x, y, r * 3, rgb, a * 0.7);
    Bk.solid(c, Bk.circle(x, y, r * 0.5), withA(lightC(0xFF000000 | rgb, 0.6), a));
  }

  /// Crystal shard (two-tone facets) along +x from the origin.
  static void _crystalShard(Canvas c, double ox, double oy, double a, double len, double w, int col,
      {double alpha = 0.95}) {
    c.save();
    c.translate(ox, oy);
    c.rotate(a);
    final hw = w / 2;
    final p = Bk.poly([0, -hw * 0.8, len * 0.68, -hw, len, 0, len * 0.68, hw, 0, hw * 0.8]);
    Bk.ao(c, p, blur: 1.6, a: 0.45, dx: 0.6, dy: 0.6);
    final top = Bk.poly([0, -hw * 0.8, len * 0.68, -hw, len, 0, 0, 0]);
    final bot = Bk.poly([0, 0, len, 0, len * 0.68, hw, 0, hw * 0.8]);
    Bk.lin(c, top, Offset.zero, Offset(len, 0),
        [withA(darkC(col, 0.15), alpha), withA(lightC(col, 0.35), alpha), withA(lightC(col, 0.7), alpha)]);
    Bk.lin(c, bot, Offset.zero, Offset(len, 0),
        [withA(darkC(col, 0.55), alpha), withA(darkC(col, 0.3), alpha), withA(col, alpha)]);
    Bk.seg(c, len * 0.05, 0, len * 0.96, 0, withA(lightC(col, 0.8), 0.7), 0.45);
    Bk.edge(c, p, withA(darkC(col, 0.7), 0.7), 0.5);
    Bk.seg(c, len * 0.2, -hw * 0.82, len * 0.68, -hw * 0.98, withA(0xFFFFFFFF, 0.55), 0.4);
    c.restore();
  }

  // ================================================================ PYRA
  // Pointed witch hat with a bent crown, copper braid, short swallow-tail
  // robe, ember-brazier staff.
  static const int _pyRobe = 0xFF5E1F21, _pyGlove = 0xFF4A362C, _pySleeve = 0xFF4E1A1C;

  /// Flat top-lit body fill: lit shoulder ridge, darker chest/back edges.
  static void _bodyFill(Canvas c, Path p, int base, double hw, {double ridge = 0.22}) {
    Bk.solid(c, p, darkC(base, 0.12));
    c.save();
    c.clipPath(p);
    _soft(c, Bk.curve([-1, -hw * 0.9, 1, 0, -1, hw * 0.9]), withA(lightC(base, ridge), 0.75), hw * 0.45, hw * 0.22);
    c.restore();
    Bk.inner(c, p, 3.0, darkC(base, 0.92), 0.55);
    Bk.edge(c, p, withA(darkC(base, 0.9), 0.85), 0.8);
  }

  /// Shoulder plate (flat, lit along its crest; not a sphere).
  static void _plate(Canvas c, double cx, double cy, double rx, double ry, int base,
      {int lames = 2, int trim = 0, bool metal = true, double spec = 0.18}) {
    final side = cy >= 0 ? 1.0 : -1.0;
    final p = Bk.smooth([
      cx + rx, cy - side * ry * 0.35, cx + rx * 0.55, cy + side * ry * 0.85, cx, cy + side * ry, //
      cx - rx * 0.55, cy + side * ry * 0.85, cx - rx, cy - side * ry * 0.35, cx, cy - side * ry * 0.75,
    ]);
    Bk.ao(c, p, blur: 2.0, a: 0.6, dy: side * 0.6);
    Bk.solid(c, p, darkC(base, 0.15));
    c.save();
    c.clipPath(p);
    _soft(c, Bk.curve([cx - rx * 0.8, cy, cx, cy + side * ry * 0.2, cx + rx * 0.8, cy]), withA(lightC(base, metal ? 0.4 : 0.22), 0.8),
        ry * 0.7, ry * 0.35);
    c.restore();
    Bk.inner(c, p, 1.6, darkC(base, 0.9), 0.55);
    final out = side > 0 ? _pi / 2 : -_pi / 2;
    for (var i = 1; i <= lames; i++) {
      final kk = 1 - i * 0.26;
      final r = Rect.fromCenter(center: Offset(cx, cy + side * ry * (1 - kk) * 0.9), width: rx * 2 * kk, height: ry * 2 * kk);
      final arc = Path()..addArc(r, out - 1.25, 2.5);
      Bk.line(c, arc, withA(darkC(base, 0.85), 0.75), 0.9);
      c.save();
      c.translate(0, -side * 0.6);
      Bk.line(c, arc, withA(lightC(base, metal ? 0.4 : 0.2), 0.35), 0.45);
      c.restore();
    }
    if (trim != 0) Bk.rim(c, p, 0, 0, withA(trim, 0.7), 1.1, 0.2);
    if (metal && spec > 0) Bk.spec(c, cx, cy + side * ry * 0.1, rx * 0.45, ry * 0.25, spec);
    Bk.edge(c, p, withA(darkC(base, 0.9), 0.8), 0.6);
  }

  static void _pyra(Canvas c, HeroVisual v) {
    final s = _sprites(0);
    _feet(c, v, 0xFF241A17, 6, 4.8);
    _cape(c, s.cape, v, -2, stretch: 0.1);
    final th = _thrust(v, 0.24) * 6 + (v.channeling ? 2 : 0);
    final lh = _thrust(v, 0.3) * 5;
    final sw = _armSwing(v);
    c.save();
    c.rotate(_bodySway(v));
    _part(c, s.body);
    c.save();
    c.translate(th, 0);
    s.weapon!.draw(c, _sp);
    c.restore();
    _arm(c, 0, 15, 15 + th, 11, 2.6, 4.4, _pySleeve, _pyGlove);
    _arm(c, 0, -15, 14 + lh + sw, -12, 2.6, 4.2, _pySleeve, _pyGlove);
    _hand(c, 15 + th, 11, 2.2, _pyGlove);
    _hand(c, 14 + lh + sw, -12, 2.1, _pyGlove);
    _part(c, s.d);
    c.restore();
    _part(c, s.head);
    final t = v.time;
    final fl = _flare(v);
    final ch = v.channeling ? 0.5 : 0.0;
    final flick = 1 + math.sin(t * 17) * 0.08 + math.sin(t * 7.3) * 0.06;
    final ox = 45.5 + th;
    Fx.glow(c, ox, 11, (14 + fl * 20 + ch * 8) * flick, 0xD2400E, 0.6 + fl * 0.3);
    Fx.glow(c, ox, 11, (4.5 + fl * 5) * flick, 0xFFC070, 0.85);
    for (var i = 0; i < 3; i++) {
      final ph = (t * 0.9 + i / 3) % 1.0;
      Fx.glow(c, ox - ph * 14, 11 + math.sin(t * 3 + i * 2) * 3.5 * ph, 1.5 + (1 - ph), 0xFF8A3A, (1 - ph) * 0.8);
    }
    Fx.glow(c, 15 + lh + sw, -12.5, 4.5 + math.sin(t * 11) * 0.8 + fl * 6, 0xE0581A, 0.5);
  }

  static _HS _bakePyra() {
    const robe = _pyRobe, robeD = 0xFF2C0D0F, leather = 0xFF4A3628, gold = 0xFF8A6C42, felt = 0xFF46232A;
    final hs = _HS();
    hs.cape = _bake(const Rect.fromLTRB(-48, -20, 6, 20), (c) {
      final rng = ArtRng(11);
      final p = Bk.smooth([
        4, -14, -6, -16.5, -16, -15, -25, -11, -33, -6.5, -42, -4.5, -36, -1.5, //
        -44, 1.5, -34, 3, -40, 6.5, -25, 11, -16, 15, -6, 16.5, 4, 14, 6, 0,
      ]);
      Bk.lin(c, p, const Offset(2, 0), const Offset(-44, 0), [robe, darkC(robe, 0.3), robeD], [0, 0.6, 1]);
      Bk.inner(c, p, 2.6, 0xFF0A0405, 0.55);
      _fold(c, p, [-6, -10, -20, -9, -34, -5], robe, 1.2);
      _fold(c, p, [-8, 0, -24, 0.5, -38, 0], robe, 1.2);
      _fold(c, p, [-6, 10, -20, 9, -34, 5], robe, 1.2);
      c.save();
      c.clipPath(p);
      Bk.blurFill(c, Bk.oval(-42, 0, 9, 8), 0xC8080404, 3);
      Bk.ao(c, Bk.oval(0, 0, 9, 16), blur: 3.5, a: 0.75);
      c.restore();
      Bk.rim(c, p, 0, 0, withA(gold, 0.4), 0.8, 0);
      Bk.grain(c, p, rng, 90, 0.3, 0.7, 0xFF000000, 0.18);
      for (var i = 0; i < 5; i++) {
        _ember(c, -36 - rng.next() * 7, rng.signed() * 5, 0.8 + rng.next() * 0.4, 0xFF6A1A, 0.5);
      }
    });
    hs.body = _bake(const Rect.fromLTRB(-14, -22, 14, 22), (c) {
      final rng = ArtRng(12);
      final tor = _torso(9.5, -9.5, 16.5);
      _bodyFill(c, tor, robe, 16.5);
      _fold(c, tor, [7, -5, 1, -9, -7, -8], robe, 1.1);
      _fold(c, tor, [7, 5, 1, 9, -7, 8], robe, 1.1);
      final strap = Path()
        ..moveTo(-3, -15)
        ..quadraticBezierTo(2, -1, 8, 11);
      _trim(c, strap, leather, 2.2);
      Bk.grain(c, tor, rng, 60, 0.3, 0.7, 0xFF000000, 0.15);
    });
    hs.d = _bake(const Rect.fromLTRB(-10, -24, 10, 24), (c) {
      for (final sd in [-1.0, 1.0]) {
        _plate(c, -0.5, sd * 15.5, 6.6, 5.4, leather, lames: 2, trim: gold, metal: false);
      }
    });
    hs.head = _bake(const Rect.fromLTRB(-28, -17, 18, 17), (c) {
      final rng = ArtRng(13);
      // copper braid trailing from under the hat
      for (var i = 0; i < 6; i++) {
        final x = -10.5 - i * 2.6, y = 2 + i * 0.7;
        final b = Bk.oval(x, y, 1.9 - i * 0.12, 1.5 - i * 0.08);
        Bk.ao(c, b, blur: 0.8, a: 0.5);
        _m(c, b, 0xFF8A3A22, x, y - 0.5, 2.4, hi: 0.35, inner: 0.5, edge: 0.4);
      }
      Bk.seg(c, -26, 5.8, -28, 7, 0xFF3A1A10, 0.9);
      final pts = <double>[];
      for (var i = 0; i < 18; i++) {
        final a = i / 18 * _pi * 2;
        final rr = 13.4 + (i.isEven ? 0.45 : -0.35) + rng.signed() * 0.35;
        pts
          ..add(1 + math.cos(a) * rr)
          ..add(math.sin(a) * rr);
      }
      final brim = Bk.smooth(pts);
      Bk.ao(c, brim, blur: 2.8, a: 0.6);
      Bk.dome(c, brim, 1, 0, 14.5, felt, hi: 0.16, lo: 0.45);
      c.save();
      c.clipPath(brim);
      _soft(c, Bk.circle(1, 0, 10), withA(lightC(felt, 0.15), 0.35), 3, 1.8);
      c.restore();
      Bk.inner(c, brim, 2.0, 0xFF050304, 0.55);
      Bk.rim(c, brim, 0, 0, withA(_pyRobe, 0.7), 0.9, 0.3);
      Bk.grain(c, brim, rng, 90, 0.3, 0.7, 0xFF000000, 0.16);
      Bk.ao(c, Bk.circle(0.5, 0, 7), blur: 2, a: 0.7);
      final crown = Path()
        ..moveTo(7, 0)
        ..cubicTo(7, -5, 3, -7.6, -1.2, -7.4)
        ..cubicTo(-5, -7.2, -8.5, -7, -13.5, -9.5)
        ..cubicTo(-9.5, -3.5, -7.5, 3.6, -3.2, 7)
        ..cubicTo(0.5, 8.2, 7, 5, 7, 0)
        ..close();
      _m(c, crown, felt, 0.5, -1.2, 9.5, hi: 0.26, lo: 0.5, inner: 1.6);
      _fold(c, crown, [5, 2.5, -1, -1, -11, -8], felt, 0.9);
      c.save();
      c.clipPath(crown);
      _soft(c, Bk.curve([4, -3, -3, -5.5, -12, -9]), withA(lightC(felt, 0.3), 0.6), 2.2, 1.2);
      c.restore();
      final band = Path()..addArc(Rect.fromCircle(center: const Offset(0.5, 0), radius: 6.9), -1.7, 3.4);
      Bk.line(c, band, withA(0xFF140708, 0.8), 1.7);
      Bk.line(c, band, darkC(_pyRobe, 0.2), 1.1);
      Bk.line(c, band, withA(lightC(_pyRobe, 0.3), 0.35), 0.35);
      Bk.bakeGlow(c, 7.2, 0, 4.5, 0xD2400E, 0.5);
      Bk.gem(c, 7.2, 0, 1.5, 0xFFD2501A, setting: gold);
      for (var i = 0; i < 3; i++) {
        final a = 1.8 + i * 1.4 + rng.next() * 0.4;
        _ember(c, 1 + math.cos(a) * 13.2, math.sin(a) * 13.2, 0.6, 0xFF5A1A, 0.45);
      }
      Bk.edge(c, brim, 0xCC050304, 0.7);
    });
    hs.weapon = _bake(const Rect.fromLTRB(-14, 1, 56, 21), (c) {
      const wood = 0xFF3B2A1F, iron = 0xFF55555A;
      final shaft = Path()..addRRect(RRect.fromLTRBR(-12, 9.5, 40, 12.5, const Radius.circular(1.5)));
      Bk.ao(c, shaft, blur: 1.4, a: 0.5, dx: 0.5, dy: 0.8);
      Bk.lin(c, shaft, const Offset(0, 9.5), const Offset(0, 12.5), [lightC(wood, 0.25), wood, darkC(wood, 0.55)]);
      for (final bx in [22.0, 33.0, 39.0]) {
        final b = Path()..addRect(Rect.fromLTRB(bx - 0.8, 9, bx + 0.8, 13));
        _metal(c, b, iron, bx, 11, 3, spec: 0.25);
      }
      const cx = 45.5, cy = 11.0;
      for (final a in [0.75, -0.75, 2.4, -2.4, 0.0]) {
        final p = Path()
          ..moveTo(cx + math.cos(a) * 4, cy + math.sin(a) * 4)
          ..quadraticBezierTo(cx + math.cos(a) * 7, cy + math.sin(a) * 7, cx + math.cos(a + 0.5) * 7.8, cy + math.sin(a + 0.5) * 7.8);
        Bk.line(c, p, 0xFF141416, 1.8);
        Bk.line(c, p, iron, 1.1);
      }
      _metal(c, Bk.circle(cx, cy, 5), iron, cx, cy, 5.5, spec: 0.2);
      Bk.solid(c, Bk.circle(cx, cy, 3.8), 0xFF120707);
      Bk.f
        ..color = const Color(0xFFFFFFFF)
        ..shader = rg(const Offset(cx, cy), 3.6, const [
          Color(0xFFFFE2A0),
          Color(0xFFFF8A2A),
          Color(0xFF8A1E0A),
          Color(0xFF2A0A06),
        ], const [
          0,
          0.3,
          0.7,
          1
        ]);
      c.drawCircle(const Offset(cx, cy), 3.6, Bk.f);
      Bk.f.shader = null;
      Bk.seg(c, cx - 3.6, cy - 2.8, cx + 3.6, cy + 2.8, 0xFF201C1C, 0.8);
      Bk.seg(c, cx - 3.6, cy + 2.8, cx + 3.6, cy - 2.8, 0xFF201C1C, 0.8);
    });
    return hs;
  }

  // ================================================================ GLACIUS
  // Tall ice armour: crystal spikes from shoulders/back, layered frost plate,
  // visored helm, floating frost orb.
  static const int _glPlate = 0xFF4C5C70, _glCloth = 0xFF1C2532, _glGlove = 0xFF4A5868;

  static void _glacius(Canvas c, HeroVisual v) {
    final s = _sprites(1);
    final t = v.time;
    _feet(c, v, 0xFF1E2530, 6.5, 5.2);
    _cape(c, s.cape, v, -3, stretch: 0.04, k: 0.6);
    _part(c, s.a);
    Fx.glow(c, -12, 0, 26, 0x3FA8E0, 0.2 + 0.06 * math.sin(v.time * 2));
    final fl = _flare(v);
    final cast = _thrust(v, 0.3);
    final sw = _armSwing(v);
    c.save();
    c.rotate(_bodySway(v) * 0.7);
    _part(c, s.body);
    final rx = 14 + cast * 8 + sw, ry = 14 - cast * 4;
    final lxh = 17 + cast * 6 - sw, lyh = -11 + cast * 2;
    _arm(c, 0, 16, rx, ry, 2.8, 5.0, _glPlate, _glGlove);
    _arm(c, 0, -16, lxh, lyh, 2.8, 5.0, _glPlate, _glGlove);
    _hand(c, rx, ry, 2.5, _glGlove);
    _hand(c, lxh, lyh, 2.5, _glGlove);
    _part(c, s.d);
    c.restore();
    _part(c, s.head);
    final bob = math.sin(t * 2.2) * 1.5;
    final ox = 27 + cast * 6 + bob * 0.4, oy = -11 + bob;
    Fx.glow(c, ox, oy, 14 + fl * 18 + (v.channeling ? 6 : 0), 0x4FB8E8, 0.5 + fl * 0.4);
    s.b!.drawAt(c, ox, oy, _sp);
    Fx.glow(c, ox - 1, oy - 1, 3.5 + fl * 3, 0xDFF6FF, 0.5);
    for (var i = 0; i < 3; i++) {
      final a = t * 2.4 + i * _pi * 2 / 3;
      _crystalMote(c, ox + math.cos(a) * 9, oy + math.sin(a) * 7.5, 1.8, a);
    }
    Fx.glow(c, 9.6, 0, 3.5, 0x7FE3FF, 0.45 + 0.15 * math.sin(t * 3));
  }

  static _HS _bakeGlacius() {
    const plate = _glPlate, plateD = 0xFF2E3A48, cloth = _glCloth, frost = 0xFFCFEAF4, ice = 0xFF7FC4E0;
    final hs = _HS();
    hs.a = _bake(const Rect.fromLTRB(-40, -40, 12, 40), (c) {
      const spikes = [
        [-6.0, 0.0, _pi, 17.0, 5.0],
        [-6.0, 8.0, _pi - 0.45, 20.0, 5.2],
        [-3.0, 13.0, _pi / 2 + 0.8, 19.0, 5.0],
        [0.0, 16.5, _pi / 2 + 0.3, 14.0, 4.4],
        [-5.0, 12.0, _pi - 0.95, 11.0, 3.2],
      ];
      for (final sd in [1.0, -1.0]) {
        for (var i = spikes.length - 1; i >= 0; i--) {
          final sp = spikes[i];
          if (sd < 0 && sp[1] == 0) continue;
          _crystalShard(c, sp[0], sp[1] * sd, sd > 0 ? sp[2] : -sp[2], sp[3], sp[4], i.isEven ? ice : lightC(ice, 0.15));
        }
      }
    });
    hs.cape = _bake(const Rect.fromLTRB(-28, -22, 6, 22), (c) {
      final rng = ArtRng(22);
      final p = Bk.smooth([4, -16, -8, -18, -17, -18, -22, -14, -23, -6, -25, 0, -23, 6, -22, 14, -17, 18, -8, 18, 4, 16, 6, 0]);
      _m(c, p, cloth, -6, 0, 26, hi: 0.15, lo: 0.6, inner: 2.6);
      _fold(c, p, [-6, -10, -16, -10, -23, -6], cloth, 1.2);
      _fold(c, p, [-6, 10, -16, 10, -23, 6], cloth, 1.2);
      c.save();
      c.clipPath(p);
      for (var i = 0; i < 50; i++) {
        final a = _pi / 2 + rng.next() * _pi;
        final rr = 17 + rng.next() * 5;
        Bk.solid(c, Bk.circle(-4 + math.cos(a) * rr * 1.1, math.sin(a) * rr, 0.35 + rng.next() * 0.8), withA(frost, 0.2 + rng.next() * 0.4));
      }
      Bk.ao(c, Bk.oval(0, 0, 10, 17), blur: 3.5, a: 0.7);
      c.restore();
      Bk.rim(c, p, 0, 0, withA(frost, 0.45), 0.9, 0.4);
    });
    hs.body = _bake(const Rect.fromLTRB(-14, -22, 14, 22), (c) {
      final rng = ArtRng(23);
      final tor = _torso(10, -10, 17);
      _bodyFill(c, tor, plate, 17, ridge: 0.35);
      Bk.seg(c, 9, 0, -9, 0, withA(darkC(plate, 0.7), 0.6), 0.8);
      Bk.seg(c, 9, -0.6, -9, -0.6, withA(lightC(plate, 0.5), 0.3), 0.4);
      for (var i = 0; i < 3; i++) {
        final x = 7 - i * 4.5;
        Bk.line(c, Bk.curve([x, -13, x + 1.6, 0, x, 13]), withA(darkC(plate, 0.6), 0.55), 0.6);
      }
      c.save();
      c.clipPath(tor);
      for (var i = 0; i < 40; i++) {
        final a = rng.next() * _pi * 2;
        Bk.solid(c, Bk.circle(math.cos(a) * 9.5, math.sin(a) * 16, 0.35 + rng.next() * 0.7), withA(frost, 0.18 + rng.next() * 0.3));
      }
      c.restore();
      final collar = Bk.smooth([3, -9, 4.5, 0, 3, 9, -3, 10.5, -8, 7, -9, 0, -8, -7, -3, -10.5]);
      Bk.ao(c, collar, blur: 1.8, a: 0.5);
      _m(c, collar, plateD, -2, 0, 11, hi: 0.3, inner: 1.2);
    });
    hs.d = _bake(const Rect.fromLTRB(-12, -26, 12, 26), (c) {
      final rng = ArtRng(24);
      for (final sd in [-1.0, 1.0]) {
        _plate(c, -0.5, sd * 16, 8.4, 6.6, plate, lames: 3, trim: frost, spec: 0.22);
        for (var i = 0; i < 7; i++) {
          final a = (sd > 0 ? _pi / 2 : -_pi / 2) + rng.signed() * 1.2;
          Bk.solid(c, Bk.circle(-0.5 + math.cos(a) * 7.5, sd * 16 + math.sin(a) * 5.6, 0.4 + rng.next() * 0.5), withA(frost, 0.55));
        }
      }
    });
    hs.head = _bake(const Rect.fromLTRB(-20, -12, 13, 12), (c) {
      final helm = Bk.smooth([10, 0, 8, 6.5, 2, 9, -6, 8.2, -9.6, 3, -9.6, -3, -6, -8.2, 2, -9, 8, -6.5]);
      Bk.ao(c, helm, blur: 2.2, a: 0.6);
      Bk.dome(c, helm, -0.5, 0, 10.5, lightC(plate, 0.22), hi: 0.45, lo: 0.45);
      Bk.inner(c, helm, 1.6, darkC(plate, 0.9), 0.55);
      Bk.rim(c, helm, 0, 0, withA(lightC(plate, 0.5), 0.4), 0.6, 0.2);
      Bk.spec(c, 1, -3, 3.5, 2, 0.3);
      // T visor
      Bk.seg(c, 8.6, -4.2, 8.6, 4.2, 0xFF0A1016, 1.6);
      Bk.seg(c, 8.8, -3.4, 8.8, 3.4, withA(0xFF7FE3FF, 0.9), 0.5);
      Bk.seg(c, 4, 0, 9, 0, 0xFF0A1016, 1.2);
      Bk.edge(c, helm, withA(darkC(plate, 0.9), 0.8), 0.6);
      _crystalShard(c, 3, 0, _pi, 19, 3.8, ice);
      _crystalShard(c, 0, -2.6, _pi - 0.35, 10, 2.4, lightC(ice, 0.2));
      _crystalShard(c, 0, 2.6, _pi + 0.35, 10, 2.4, lightC(ice, 0.2));
    });
    hs.b = _bake(const Rect.fromLTRB(-8, -8, 8, 8), (c) {
      Bk.f
        ..color = const Color(0xFFFFFFFF)
        ..shader = rg(const Offset(-1.4, -1.6), 6.8, const [
          Color(0xFFF2FCFF),
          Color(0xFF8CD8F2),
          Color(0xFF2A6A9A),
          Color(0xFF12304A),
        ], const [
          0,
          0.25,
          0.7,
          1
        ]);
      c.drawCircle(Offset.zero, 5.6, Bk.f);
      Bk.f.shader = null;
      for (var i = 0; i < 5; i++) {
        final a = i * _pi * 2 / 5 + 0.3;
        Bk.seg(c, 0, 0, math.cos(a) * 5, math.sin(a) * 5, withA(0xFFFFFFFF, 0.3), 0.35);
      }
      Bk.line(c, Bk.circle(0, 0, 5.6), withA(0xFFDFF6FF, 0.7), 0.45);
      Bk.spec(c, -1.8, -2, 2, 1.3, 0.9);
    });
    return hs;
  }

  static void _crystalMote(Canvas c, double x, double y, double r, double a) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    final p = _motePath ??= Path()
      ..moveTo(0, -1)
      ..lineTo(0.42, 0)
      ..lineTo(0, 1)
      ..lineTo(-0.42, 0)
      ..close();
    c.scale(r);
    _f.color = const Color(0xCCDDF6FF);
    c.drawPath(p, _f);
    c.restore();
    Fx.glow(c, x, y, r * 2.4, 0x5FC8F0, 0.35);
  }

  // ================================================================ SYLVE
  // Wide branching antlers, leaf hood with amber eyes, moss cloak with a
  // leaf hem, bark pauldrons, gnarled sap staff.
  static const int _syMoss = 0xFF34432C, _syBark = 0xFF4A3B2E, _syGlove = 0xFF4A3C2E, _sySleeve = 0xFF2E3A26;

  static void _sylve(Canvas c, HeroVisual v) {
    final s = _sprites(2);
    final t = v.time;
    _feet(c, v, 0xFF221C16, 6, 4.8);
    _cape(c, s.cape, v, -3, stretch: 0.08);
    final th = _thrust(v, 0.26) * 6 + (v.channeling ? 2 : 0);
    final lh = _thrust(v, 0.3) * 4;
    final sw = _armSwing(v);
    c.save();
    c.rotate(_bodySway(v));
    _part(c, s.body);
    c.save();
    c.translate(th, 0);
    s.weapon!.draw(c, _sp);
    c.restore();
    _arm(c, 0, 14.5, 15 + th, 11, 2.6, 4.2, _sySleeve, _syGlove);
    _arm(c, 0, -14.5, 14 + lh + sw, -12, 2.6, 4.0, _sySleeve, _syGlove);
    _hand(c, 15 + th, 11, 2.1, _syGlove);
    _hand(c, 14 + lh + sw, -12, 2.0, _syGlove);
    _part(c, s.d);
    c.restore();
    _part(c, s.head);
    final fl = _flare(v);
    Fx.glow(c, 41 + th, 11, 10 + fl * 16 + math.sin(t * 3) * 1.2, 0xC07A2A, 0.55 + fl * 0.3);
    Fx.glow(c, 41 + th, 11, 3.2 + fl * 3, 0xFFD890, 0.7);
    Fx.glow(c, 14 + lh + sw, -12, 4 + fl * 6, 0x9AB050, 0.35);
    final g = 0.35 + 0.25 * math.sin(t * 2.3);
    Fx.glow(c, 8.8, -2.3, 1.8, 0xF0B050, 0.5 + g * 0.4);
    Fx.glow(c, 8.8, 2.3, 1.8, 0xF0B050, 0.5 + g * 0.4);
    Fx.glow(c, -13, 27, 3, 0xE0A040, g);
    Fx.glow(c, -13, -27, 3, 0xE0A040, g);
  }

  static void _antler(Canvas c, double sd, int col) {
    final main = Bk.curve([-1, sd * 5.5, -3, sd * 12, -7.5, sd * 19, -13, sd * 26]);
    final tines = [
      Bk.curve([-3, sd * 11.5, 1.5, sd * 14.5, 5, sd * 17.5]),
      Bk.curve([-6.5, sd * 18, -3, sd * 22.5, -1.5, sd * 27]),
      Bk.curve([-10, sd * 22.5, -10, sd * 27.5, -8.5, sd * 31]),
      Bk.curve([-13, sd * 26, -18, sd * 27, -21, sd * 25]),
      Bk.curve([-13, sd * 26, -15, sd * 30, -15, sd * 32.5]),
    ];
    final all = [main, ...tines];
    for (final p in all) {
      _soft(c, p, 0x99060806, p == main ? 4.2 : 2.8, 1.2);
    }
    for (final p in all) {
      Bk.line(c, p, darkC(col, 0.55), p == main ? 3.2 : 2.0);
    }
    for (final p in all) {
      Bk.line(c, p, col, p == main ? 2.3 : 1.3);
    }
    for (final p in all) {
      Bk.line(c, p, withA(lightC(col, 0.45), 0.6), p == main ? 0.7 : 0.45);
    }
    Bk.solid(c, Bk.circle(-1.5, sd * 6.5, 2.0), darkC(col, 0.35));
    Bk.solid(c, Bk.circle(-3, sd * 12.5, 1.3), withA(0xFF4E6A3A, 0.8));
    Bk.solid(c, Bk.circle(-7.5, sd * 19.5, 1.0), withA(0xFF4E6A3A, 0.7));
  }

  static _HS _bakeSylve() {
    const moss = _syMoss, mossD = 0xFF1C261A, bark = _syBark, leaf = 0xFF2C4426, antler = 0xFF9A8B70, amber = 0xFFE09A3C;
    final hs = _HS();
    hs.cape = _bake(const Rect.fromLTRB(-36, -24, 6, 24), (c) {
      final rng = ArtRng(31);
      final p = Bk.smooth([4, -15, -7, -17.5, -17, -15, -24, -8, -26, 0, -24, 8, -17, 15, -7, 17.5, 4, 15, 6, 0]);
      _m(c, p, mossD, -8, 0, 24, hi: 0.18, lo: 0.6, inner: 2.6);
      Bk.grain(c, p, rng, 120, 0.4, 1.0, 0xFF4E6A3A, 0.25);
      for (var i = 0; i < 20; i++) {
        final a = _pi / 2 + 0.1 + i / 19 * (_pi - 0.2);
        final rr = 16 + rng.next() * 2.5;
        final x = -6 + math.cos(a) * rr * 1.2, y = math.sin(a) * rr;
        final la = a + rng.signed() * 0.35;
        final l = Bk.leaf(x - math.cos(la) * 2, y - math.sin(la) * 2, la, 6.5 + rng.next() * 3, 2.2 + rng.next() * 0.8);
        final col = mixC(leaf, i.isEven ? 0xFF4A5A2C : 0xFF243A22, rng.next() * 0.6);
        Bk.ao(c, l, blur: 1.0, a: 0.45);
        _m(c, l, col, x, y, 6, hi: 0.25, inner: 0.8, ia: 0.4, edge: 0.35);
      }
      for (var i = 0; i < 8; i++) {
        final y = rng.signed() * 12;
        final x0 = -8 - rng.next() * 6;
        Bk.line(c, Bk.curve([x0, y, x0 - 7, y + rng.signed() * 2, x0 - 13, y + rng.signed() * 3]), withA(0xFF6A7A54, 0.4), 0.5);
      }
      c.save();
      c.clipPath(p);
      Bk.ao(c, Bk.oval(0, 0, 9, 15), blur: 3.5, a: 0.7);
      c.restore();
    });
    hs.body = _bake(const Rect.fromLTRB(-13, -21, 13, 21), (c) {
      final rng = ArtRng(32);
      final tor = _torso(9.5, -9.5, 15.5);
      _bodyFill(c, tor, 0xFF3A3528, 15.5);
      final sash = Path()
        ..moveTo(-4, 14)
        ..quadraticBezierTo(2, 2, 7, -10);
      _trim(c, sash, leaf, 2.2);
      for (var i = 0; i < 4; i++) {
        final l = Bk.leaf(-1 + i * 2.4, 11 - i * 5.5, -1.0, 3.6, 1.3);
        _m(c, l, 0xFF4A5E32, 0, 0, 5, inner: 0, edge: 0.3);
      }
      Bk.bakeGlow(c, 6.5, 8, 4.5, 0xE0A040, 0.5);
      Bk.gem(c, 6.5, 8, 1.4, amber, setting: 0xFF5A4630);
      Bk.grain(c, tor, rng, 60, 0.3, 0.7, 0xFF000000, 0.15);
    });
    hs.d = _bake(const Rect.fromLTRB(-10, -23, 10, 23), (c) {
      final rng = ArtRng(34);
      for (final sd in [-1.0, 1.0]) {
        _plate(c, -0.5, sd * 14.5, 6.4, 5.2, bark, lames: 0, metal: false);
        for (var k = 0; k < 3; k++) {
          final yy = sd * (12.5 + k * 2.0);
          Bk.line(c, Bk.curve([-5, yy, -1, yy + rng.signed() * 0.6, 4.5, yy]), withA(darkC(bark, 0.7), 0.7), 0.5);
        }
        for (var k = 0; k < 4; k++) {
          Bk.solid(c, Bk.circle(-3 + rng.next() * 6, sd * (13 + rng.next() * 3.5), 0.8 + rng.next() * 1.0), withA(0xFF56703C, 0.85));
        }
      }
    });
    hs.head = _bake(const Rect.fromLTRB(-25, -35, 13, 35), (c) {
      final rng = ArtRng(33);
      _antler(c, 1, antler);
      _antler(c, -1, antler);
      final hood = Bk.smooth([9.5, 0, 7.5, 6.8, 0, 9.2, -7, 8.2, -10.5, 2, -10.5, -2, -7, -8.2, 0, -9.2, 7.5, -6.8]);
      Bk.ao(c, hood, blur: 2.2, a: 0.6);
      _m(c, hood, lightC(moss, 0.08), -1.5, 0, 11, hi: 0.38, inner: 1.8);
      for (var i = 0; i < 12; i++) {
        final a = rng.next() * _pi * 2;
        final r = rng.next() * 6;
        final l = Bk.leaf(math.cos(a) * r - 1.5, math.sin(a) * r, _pi + rng.signed() * 0.6, 4.2, 1.5);
        _m(c, l, mixC(leaf, 0xFF4E6232, rng.next()), 0, 0, 6, inner: 0, edge: 0.3);
      }
      // face in the hood opening
      final face = Path()
        ..moveTo(9.4, -5)
        ..quadraticBezierTo(5.8, 0, 9.4, 5)
        ..quadraticBezierTo(10.6, 0, 9.4, -5)
        ..close();
      Bk.solid(c, face, 0xFF1A1410);
      Bk.solid(c, Bk.oval(9.4, 0, 0.9, 3.6), withA(0xFF6A5444, 0.8));
    });
    hs.weapon = _bake(const Rect.fromLTRB(-14, 2, 50, 20), (c) {
      const wood = 0xFF3A2C20;
      final p = Bk.curve([-12, 12, 2, 10.6, 14, 12.2, 26, 10.4, 36, 11.4]);
      _soft(c, p, 0x88060404, 4.2, 1.2);
      Bk.line(c, p, darkC(wood, 0.5), 3.4);
      Bk.line(c, p, wood, 2.5);
      Bk.line(c, p, withA(lightC(wood, 0.3), 0.5), 0.7);
      for (final kx in [6.0, 19.0, 29.0]) {
        Bk.solid(c, Bk.oval(kx, 11.4, 1.3, 1.7), darkC(wood, 0.35));
      }
      for (final sd in [-1.0, 1.0]) {
        final b = Bk.curve([35, 11.2, 38, 11.2 + sd * 5.5, 44, 11.2 + sd * 5, 46, 11.2 + sd * 1.8]);
        Bk.line(c, b, darkC(wood, 0.5), 2.0);
        Bk.line(c, b, wood, 1.3);
      }
      Bk.bakeGlow(c, 41, 11.2, 6.5, 0xE0A040, 0.55);
      final cr = Bk.poly([37.8, 11.2, 41, 8.4, 44.2, 11.2, 41, 14]);
      Bk.lin(c, cr, const Offset(38, 9), const Offset(44, 14), const [0xFFFFE2A0, 0xFFE09A3C, 0xFF8A4A12]);
      for (final sd in [-1.0, 1.0]) {
        final l = Bk.leaf(33, 11.2, sd * 2.2, 4.6, 1.6);
        _m(c, l, leaf, 33, 11.2, 5, inner: 0, edge: 0.3);
      }
    });
    return hs;
  }

  // ================================================================ SYLVE BEAST FORM
  // Lean, menacing wolf-stag spirit: hackled spine, antlers, ember eyes.
  static void _beastForm(Canvas c, HeroVisual v) {
    final s = _beast ??= _bakeBeast();
    final t = v.time;
    final m = v.moveAmount;
    final lunge = _thrust(v, 0.22) * 8;
    // paws (gallop)
    final ph = v.walkPhase;
    for (var i = 0; i < 4; i++) {
      final front = i < 2;
      final sd = i.isEven ? -1.0 : 1.0;
      final off = math.sin(ph + (front ? 0 : _pi) + (sd > 0 ? 0.6 : 0)) * m * 8;
      final px = (front ? 15.0 + lunge * 0.6 : -19.0) + off;
      final py = sd * (front ? 9.0 : 9.5);
      s.a!.drawAt(c, px, py, _sp);
    }
    // tail
    c.save();
    c.translate(-26, 0);
    c.rotate(math.sin(t * 2.2) * 0.12 - math.sin(ph) * m * 0.18);
    c.scale(1 + m * 0.1, 1);
    c.translate(26, 0);
    _part(c, s.c);
    c.restore();
    c.save();
    c.rotate(math.sin(ph) * m * 0.04);
    _part(c, s.body);
    c.save();
    c.translate(lunge, 0);
    c.rotate(math.sin(t * 1.3) * 0.04);
    _part(c, s.head);
    c.restore();
    c.restore();
    // spectral eyes + breath
    final fl = _flare(v);
    final g = 0.75 + 0.25 * math.sin(t * 4);
    Fx.glow(c, 31 + lunge, -3.6, 3.6 + fl * 3, 0xFFA040, g);
    Fx.glow(c, 31 + lunge, 3.6, 3.6 + fl * 3, 0xFFA040, g);
    Fx.glow(c, 0, 0, 26, 0x7A9A40, 0.12);
    for (var i = 0; i < 3; i++) {
      final p = (t * 0.7 + i / 3) % 1.0;
      Fx.glow(c, 8 - p * 40, math.sin(t * 2 + i * 2.1) * 6, 2.2 * (1 - p) + 0.6, 0xC8A050, (1 - p) * 0.5);
    }
  }

  static _HS _bakeBeast() {
    const fur = 0xFF1E2420, furL = 0xFF3A4436, antler = 0xFF8E8068, spirit = 0xFFC8A050;
    final hs = _HS();
    hs.a = _bake(const Rect.fromLTRB(-6, -5, 6, 5), (c) {
      final p = Bk.oval(0, 0, 4.4, 3.0);
      Bk.ao(c, p, blur: 1, a: 0.5);
      _m(c, p, 0xFF161A17, 0.5, 0, 5, inner: 0.8);
      for (var i = -1; i <= 1; i++) {
        Bk.seg(c, 3.6, i * 1.4, 5.4, i * 1.7, 0xFFB8B0A0, 0.55);
      }
    });
    hs.c = _bake(const Rect.fromLTRB(-64, -12, -20, 12), (c) {
      final rng = ArtRng(41);
      final p = Bk.smooth([-22, -5.5, -34, -7.5, -46, -6, -56, -3, -62, 0, -56, 3, -46, 6, -34, 7.5, -22, 5.5, -20, 0]);
      _m(c, p, fur, -34, 0, 20, hi: 0.18);
      for (var i = 0; i < 26; i++) {
        final x = -24 - rng.next() * 36, y = rng.signed() * 5;
        Bk.seg(c, x, y, x - 4, y + rng.signed() * 1.2, withA(furL, 0.5), 0.5);
      }
      c.save();
      c.clipPath(p);
      Bk.blurFill(c, Bk.oval(-58, 0, 8, 5), withA(spirit, 0.35), 3);
      c.restore();
    });
    hs.body = _bake(const Rect.fromLTRB(-34, -18, 24, 18), (c) {
      final rng = ArtRng(42);
      final p = Bk.smooth([21, 0, 18, 8.5, 8, 12, -6, 10.5, -20, 9.5, -30, 6, -32, 0, -30, -6, -20, -9.5, -6, -10.5, 8, -12, 18, -8.5]);
      Bk.ao(c, p, blur: 2.4, a: 0.6);
      _m(c, p, fur, 0, 0, 26, hi: 0.18, lo: 0.65, inner: 2.6);
      // lean muscle / rib shading
      for (var i = 0; i < 4; i++) {
        final x = 4 - i * 6.0;
        _fold(c, p, [x, -9, x - 2, -5, x - 1, -2], fur, 1.0);
        _fold(c, p, [x, 9, x - 2, 5, x - 1, 2], fur, 1.0);
      }
      // fur strokes
      for (var i = 0; i < 90; i++) {
        final x = -30 + rng.next() * 48, y = rng.signed() * 9;
        Bk.seg(c, x, y, x - 3, y + rng.signed() * 0.8, withA(furL, 0.35), 0.4);
      }
      // hackles: jagged ridge along the spine
      final pts = <double>[16, 0];
      for (var i = 0; i < 12; i++) {
        final x = 14 - i * 3.6;
        pts
          ..add(x - 1.2)
          ..add((i.isEven ? 1 : -1) * (3.2 + rng.next() * 1.6));
        pts
          ..add(x - 2.4)
          ..add(rng.signed() * 0.6);
      }
      final ridge = Bk.poly(pts, close: false);
      Bk.line(c, ridge, 0xFF0A0C0A, 2.0);
      Bk.line(c, ridge, 0xFF3E4A34, 0.9);
      // spectral rune marks on the flanks
      for (final sd in [-1.0, 1.0]) {
        final r = Bk.curve([6, sd * 7, -2, sd * 8.5, -12, sd * 7.5, -20, sd * 6]);
        _soft(c, r, withA(spirit, 0.45), 1.6, 1.0);
        Bk.line(c, r, withA(lightC(spirit, 0.4), 0.7), 0.4);
      }
    });
    hs.head = _bake(const Rect.fromLTRB(-10, -30, 44, 30), (c) {
      final rng = ArtRng(43);
      for (final sd in [-1.0, 1.0]) {
        final main = Bk.curve([16, sd * 4, 10, sd * 12, 2, sd * 19, -6, sd * 26]);
        final t1 = Bk.curve([10, sd * 11.5, 14, sd * 17, 17, sd * 21]);
        final t2 = Bk.curve([3, sd * 18, 4, sd * 24, 7, sd * 28]);
        final t3 = Bk.curve([-6, sd * 26, -9, sd * 23, -8, sd * 19]);
        for (final p in [main, t1, t2, t3]) {
          _soft(c, p, 0x88060806, p == main ? 4.4 : 3, 1.2);
          Bk.line(c, p, darkC(antler, 0.55), p == main ? 3.2 : 2.0);
          Bk.line(c, p, antler, p == main ? 2.2 : 1.3);
          Bk.line(c, p, withA(lightC(antler, 0.45), 0.55), 0.5);
        }
      }
      final head = Bk.smooth([42, 0, 38, 2.6, 30, 5.4, 22, 7.4, 15, 6, 13, 0, 15, -6, 22, -7.4, 30, -5.4, 38, -2.6]);
      Bk.ao(c, head, blur: 2, a: 0.6);
      _m(c, head, fur, 24, 0, 16, hi: 0.2, inner: 1.8);
      // muzzle ridge + nose
      Bk.seg(c, 38, 0, 22, 0, withA(furL, 0.45), 1.2);
      Bk.solid(c, Bk.oval(41.2, 0, 1.4, 1.6), 0xFF0A0A0A);
      // ears swept back
      for (final sd in [-1.0, 1.0]) {
        final e = Bk.poly([22, sd * 4.5, 12, sd * 10, 17, sd * 4]);
        _m(c, e, darkC(fur, 0.2), 17, sd * 6, 6, inner: 0.8);
        // eye sockets
        Bk.solid(c, Bk.oval(31, sd * 3.6, 2.2, 1.1), 0xFF0A0806);
        Bk.solid(c, Bk.oval(31.3, sd * 3.6, 1.3, 0.55), 0xFFFFC060);
      }
      for (var i = 0; i < 30; i++) {
        final x = 16 + rng.next() * 20, y = rng.signed() * 5;
        Bk.seg(c, x, y, x - 2.5, y, withA(furL, 0.3), 0.35);
      }
    });
    return hs;
  }

  // ================================================================ UMBRA
  // Slimmest: pointed hood, long trailing scarf, two reversed curved blades.
  static const int _umLeather = 0xFF262229, _umCloth = 0xFF30273A, _umGlove = 0xFF3A3440;

  static void _umbra(Canvas c, HeroVisual v) {
    final s = _sprites(3);
    final t = v.time;
    final m = v.moveAmount;
    _feet(c, v, 0xFF141216, 5, 4.4);
    for (var i = 0; i < 2; i++) {
      final sd = i == 0 ? -1.0 : 1.0;
      c.save();
      c.translate(-7, sd * 2);
      c.rotate(sd * (0.1 + m * 0.03) + math.sin(t * (3.1 + i * 0.7) + i) * (0.07 + m * 0.1) - math.sin(v.walkPhase) * m * 0.08);
      c.scale(1 + m * 0.4, 1);
      _part(c, i == 0 ? s.a : s.b);
      c.restore();
    }
    final slash = _thrust(v, 0.2);
    final fl = _flare(v);
    final sw = _armSwing(v);
    c.save();
    c.rotate(_bodySway(v) * 1.2);
    _part(c, s.body);
    final rx = 12 + slash * 10 + sw, ry = 12.5 - slash * 5;
    final lx = 12 + _thrust(v, 0.28) * 5 - sw, ly = -12.5;
    _arm(c, 0, 12.5, rx, ry, 3.2, 3.8, _umCloth, _umGlove);
    _arm(c, 0, -12.5, lx, ly, 3.2, 3.8, _umCloth, _umGlove);
    c.save();
    c.translate(rx, ry);
    c.rotate(slash * 1.1);
    s.weapon!.draw(c, _sp);
    c.restore();
    c.save();
    c.translate(lx, ly);
    c.scale(1, -1);
    s.weapon!.draw(c, _sp);
    c.restore();
    _hand(c, rx, ry, 2.0, _umGlove);
    _hand(c, lx, ly, 2.0, _umGlove);
    _part(c, s.d);
    c.restore();
    _part(c, s.head);
    final g = 0.55 + 0.3 * math.sin(t * 3);
    Fx.glow(c, 8.4, -2.2, 2.0, 0xA070FF, g);
    Fx.glow(c, 8.4, 2.2, 2.0, 0xA070FF, g);
    Fx.glow(c, rx - 12, ry + 4, 7, 0x8A50E0, 0.3);
    Fx.glow(c, lx - 12, ly - 4, 7, 0x8A50E0, 0.3);
    if (fl > 0.05) Fx.glow(c, rx - 10, ry + 6, 12 * fl + 4, 0x8A50E0, fl * 0.7);
  }

  static _HS _bakeUmbra() {
    const leather = _umLeather, cloth = _umCloth, violet = 0xFF7A52B8, steel = 0xFF8C929C;
    final hs = _HS();
    Sprite scarf(int seed, double len, double w) => _bake(Rect.fromLTRB(-len - 6, -w - 2, 4, w + 2), (c) {
          final rng = ArtRng(seed);
          final p = Bk.smooth([2, -w * 0.5, -len * 0.4, -w * 0.62, -len * 0.8, -w * 0.5, -len - 2, -w * 0.7, -len - 1, 0, //
              -len - 3, w * 0.55, -len * 0.8, w * 0.45, -len * 0.4, w * 0.6, 2, w * 0.5]);
          _m(c, p, cloth, -len * 0.3, 0, len * 0.7, hi: 0.18, inner: 1.0);
          for (var i = 0; i < 4; i++) {
            final x = -5 - i * len / 4.5;
            _fold(c, p, [x, -w * 0.5, x - 2, 0, x - 1, w * 0.5], cloth, 0.7);
          }
          Bk.line(c, Bk.curve([0, w * 0.42, -len * 0.5, w * 0.48, -len, w * 0.42]), withA(violet, 0.45), 0.35);
          for (var i = 0; i < 4; i++) {
            final y = -w * 0.4 + i * w * 0.26;
            Bk.seg(c, -len - 1, y, -len - 4 - rng.next() * 2, y + rng.signed() * 0.8, withA(cloth, 0.8), 0.45);
          }
        });
    hs.a = scarf(51, 36, 5.4);
    hs.b = scarf(52, 15, 4.4);
    hs.body = _bake(const Rect.fromLTRB(-12, -18, 12, 18), (c) {
      final rng = ArtRng(53);
      final tor = _torso(8.5, -9, 13.5);
      _bodyFill(c, tor, leather, 13.5);
      for (final sd in [-1.0, 1.0]) {
        final st = Path()
          ..moveTo(-6, -sd * 11)
          ..quadraticBezierTo(0, 0, 6.5, sd * 8.5);
        _trim(c, st, 0xFF2E2834, 1.4);
        Bk.line(c, st, withA(violet, 0.35), 0.3);
      }
      Bk.gem(c, 0.5, 0, 1.2, 0xFF8A5AD0, setting: 0xFF6A6E78);
      for (var i = 0; i < 3; i++) {
        final y = -5 + i * 5.0;
        Bk.seg(c, -8, y, -12, y + 1, 0xFF0C0A0E, 1.5);
        Bk.seg(c, -8, y, -12, y + 1, steel, 0.7);
      }
      Bk.grain(c, tor, rng, 50, 0.3, 0.6, 0xFF000000, 0.15);
    });
    hs.d = _bake(const Rect.fromLTRB(-9, -20, 9, 20), (c) {
      _plate(c, -0.5, -12.8, 5.8, 4.8, leather, lames: 3, metal: false);
      final wrap = Bk.oval(-0.5, 12.6, 4.6, 4.0);
      Bk.ao(c, wrap, blur: 1.5, a: 0.55);
      _m(c, wrap, cloth, -0.5, 12.2, 5, inner: 1.0);
      for (var i = 0; i < 3; i++) {
        Bk.line(c, Bk.curve([-4.2, 11 + i * 1.4, 0, 11.5 + i * 1.4, 3.8, 11 + i * 1.4]), withA(darkC(cloth, 0.6), 0.6), 0.45);
      }
    });
    hs.head = _bake(const Rect.fromLTRB(-20, -12, 12, 12), (c) {
      final hood = Bk.smooth([9.5, 0, 7.5, 6.8, 0, 9.2, -8, 7.6, -15, 2.2, -18, 0, -15, -2.2, -8, -7.6, 0, -9.2, 7.5, -6.8]);
      Bk.ao(c, hood, blur: 2.2, a: 0.65);
      _m(c, hood, 0xFF40324F, -2.5, 0, 13, hi: 0.38, inner: 1.8);
      _fold(c, hood, [6, -5, -2, -6.2, -12, -2], 0xFF40324F, 1.0);
      _fold(c, hood, [6, 5, -2, 6.2, -12, 2], cloth, 1.0);
      _fold(c, hood, [4, 0, -6, 0, -16, 0], cloth, 0.7);
      final face = Path()
        ..moveTo(9.4, -5)
        ..quadraticBezierTo(5.4, 0, 9.4, 5)
        ..quadraticBezierTo(10.6, 0, 9.4, -5)
        ..close();
      Bk.solid(c, face, 0xFF060508);
      // mask cloth over the lower face
      Bk.seg(c, 9.0, -3.6, 9.0, 3.6, withA(0xFF3A3044, 0.9), 0.9);
      Bk.rim(c, hood, 0, 0, withA(violet, 0.35), 0.55, 0.3);
    });
    hs.weapon = _bake(const Rect.fromLTRB(-28, -4, 6, 14), (c) {
      Bk.seg(c, -1.5, 0, 3.5, 0, 0xFF0A080C, 2.4);
      Bk.seg(c, -1.5, 0, 3.5, 0, 0xFF3A2E2A, 1.6);
      Bk.seg(c, -1.6, -2, -1.6, 2.2, 0xFF6A6E76, 1.1);
      final blade = Path()
        ..moveTo(-2, -1.1)
        ..cubicTo(-10, -1.3, -19, 2, -25, 8.5)
        ..cubicTo(-19, 5, -11, 2.3, -2, 1.5)
        ..close();
      Bk.ao(c, blade, blur: 1.3, a: 0.5, dx: 0.5, dy: 0.8);
      Bk.lin(c, blade, const Offset(-2, 0), const Offset(-24, 8), [lightC(steel, 0.35), steel, darkC(steel, 0.45)]);
      Bk.line(c, Bk.curve([-3, -1.0, -14, -0.4, -24.5, 8.2]), withA(0xFFFFFFFF, 0.7), 0.35);
      Bk.line(c, Bk.curve([-4, 1.3, -14, 2.8, -23, 7.6]), withA(violet, 0.6), 0.45);
      Bk.edge(c, blade, withA(0xFF0A0A10, 0.7), 0.35);
    });
    return hs;
  }

  // ================================================================ BRANN
  // Biggest: dwarf-like, braided beard, horned helm, massive shoulder
  // plates, two-handed runic hammer resting over the right shoulder.
  static const int _brBronze = 0xFF7E5E36, _brSteel = 0xFF61676F, _brGlove = 0xFF5A4430, _brSleeve = 0xFF4A3A2C;
  static const double _brRest = 2.47;

  static void _runeGlyph(Canvas c, double x, double y, double s) {
    final p = Path()
      ..moveTo(x - s, y)
      ..lineTo(x + s, y)
      ..moveTo(x - s * 0.2, y - s * 0.9)
      ..lineTo(x + s * 0.5, y)
      ..lineTo(x - s * 0.2, y + s * 0.9);
    _soft(c, p, withA(0xFF5CE0D0, 0.55), 1.5, 1.0);
    Bk.line(c, p, withA(0xFF0C1414, 0.6), 0.9);
    Bk.line(c, p, 0xFF8AF0E4, 0.5);
  }

  static void _brann(Canvas c, HeroVisual v) {
    final s = _sprites(4);
    final t = v.time;
    _feet(c, v, 0xFF2A2018, 7.5, 5.6);
    _cape(c, s.cape, v, -4, stretch: 0.04, k: 0.6);
    final ct = v.castTime;
    double swing = 0;
    if (ct >= 0 && ct < 0.55) {
      swing = ct < 0.16 ? math.sin(ct / 0.16 * _pi / 2) : 1 - (ct - 0.16) / 0.39;
      swing = swing.clamp(0.0, 1.0);
    }
    final ang = _brRest - swing * 2.55;
    const px = 13.0, py = 5.0;
    final ca = math.cos(ang), sa = math.sin(ang);
    final h2x = px + ca * 9, h2y = py + sa * 9;
    final sw = _armSwing(v) * 0.6;
    c.save();
    c.rotate(_bodySway(v) * 0.6);
    _part(c, s.body);
    _arm(c, 0, -17, px + sw, py, 3.6, 6.2, _brSleeve, _brGlove);
    _arm(c, 0, 17, h2x, h2y, 2.6, 6.2, _brSleeve, _brGlove);
    c.save();
    c.translate(px, py);
    c.rotate(ang);
    s.weapon!.draw(c, _sp);
    c.restore();
    _hand(c, px + sw, py, 3.0, _brGlove);
    _hand(c, h2x, h2y, 3.0, _brGlove);
    _part(c, s.d);
    c.restore();
    _part(c, s.head);
    final hx = px + ca * 34, hy = py + sa * 34;
    final emp = v.runes >= 3 ? 1.0 : 0.0;
    final g = 0.4 + 0.2 * math.sin(t * 3) + emp * 0.35 + _flare(v) * 0.4;
    Fx.glow(c, hx, hy, 11 + emp * 8, 0x2FC8B8, g);
    Fx.glow(c, -1, 19, 5, 0x2FC8B8, 0.25);
    Fx.glow(c, -1, -19, 5, 0x2FC8B8, 0.25);
  }

  static _HS _bakeBrann() {
    const bronze = _brBronze, steel = _brSteel, leather = 0xFF3A2A1E, fur = 0xFF4E4438, horn = 0xFF8A7C66;
    final hs = _HS();
    hs.cape = _bake(const Rect.fromLTRB(-32, -24, 6, 24), (c) {
      final rng = ArtRng(61);
      const wool = 0xFF2E2622;
      final p = Bk.smooth([4, -16, -6, -18, -16, -19.5, -24, -19, -27, -12, -26, -6, -28, 0, -26, 6, -27, 12, -24, 19, -16, 19.5, -6, 18, 4, 16, 6, 0]);
      Bk.lin(c, p, const Offset(2, 0), const Offset(-28, 0), [lightC(wool, 0.06), wool, darkC(wool, 0.3)]);
      Bk.inner(c, p, 2.4, 0xFF050404, 0.55);
      _fold(c, p, [-6, -12, -16, -13, -26, -12], wool, 1.2);
      _fold(c, p, [-6, 12, -16, 13, -26, 12], wool, 1.2);
      _fold(c, p, [-8, -4, -18, -4.5, -27, -4], wool, 1.0);
      _fold(c, p, [-8, 4, -18, 4.5, -27, 4], wool, 1.0);
      // fur hem
      for (var i = 0; i < 40; i++) {
        final y = -18 + i * 0.9;
        final x = -26 + (y.abs() > 15 ? 2 : 0) + rng.signed() * 1.2;
        Bk.seg(c, x + 1.5, y, x - 1.8, y + rng.signed() * 0.8, withA(i.isEven ? 0xFF6A5E50 : 0xFF3E352C, 0.8), 0.8);
      }
      Bk.grain(c, p, rng, 90, 0.3, 0.8, 0xFF000000, 0.2);
      Bk.edge(c, p, withA(0xFF050404, 0.8), 0.6);
      c.save();
      c.clipPath(p);
      Bk.ao(c, Bk.oval(0, 0, 11, 19), blur: 3.5, a: 0.75);
      c.restore();
    });
    hs.body = _bake(const Rect.fromLTRB(-14, -23, 14, 23), (c) {
      final rng = ArtRng(62);
      final tor = _torso(11, -11, 19);
      _bodyFill(c, tor, steel, 19, ridge: 0.32);
      for (var i = 0; i < 3; i++) {
        final x = 8 - i * 5.0;
        Bk.line(c, Bk.curve([x, -14.0 + i, x + 2, 0, x, 14.0 - i]), withA(darkC(steel, 0.7), 0.65), 0.8);
      }
      c.save();
      c.clipPath(tor);
      _m(c, Path()..addRect(const Rect.fromLTRB(-2, -20, 1.5, 20)), leather, 0, 0, 10, inner: 0.7);
      c.restore();
      Bk.grain(c, tor, rng, 80, 0.3, 0.8, 0xFF000000, 0.18);
      final collar = Bk.blob(-1, 0, 11, rng, n: 16, wobble: 0.1, sy: 1.05);
      Bk.ao(c, collar, blur: 2.2, a: 0.6);
      _m(c, collar, fur, -1, 0, 12, hi: 0.22, inner: 1.6);
      for (var i = 0; i < 60; i++) {
        final a = rng.next() * _pi * 2;
        final r0 = 4 + rng.next() * 6.5;
        Bk.seg(c, -1 + math.cos(a) * r0, math.sin(a) * r0, -1 + math.cos(a) * (r0 + 2.2), math.sin(a) * (r0 + 2.2),
            withA(rng.next() < 0.5 ? lightC(fur, 0.3) : darkC(fur, 0.5), 0.5), 0.4);
      }
    });
    hs.d = _bake(const Rect.fromLTRB(-14, -32, 14, 32), (c) {
      final rng = ArtRng(64);
      for (final sd in [-1.0, 1.0]) {
        _plate(c, -1, sd * 19.5, 11, 8.6, bronze, lames: 2, spec: 0.22);
        Bk.line(c, Bk.oval(-1, sd * 19.5, 7.2, 5.4), withA(darkC(bronze, 0.75), 0.7), 0.8);
        for (var i = 0; i < 6; i++) {
          final a = i * _pi / 3 + 0.3;
          Bk.rivet(c, -1 + math.cos(a) * 9.2, sd * 19.5 + math.sin(a) * 6.8, 0.7, steel);
        }
        _runeGlyph(c, -1, sd * 19.5, 2.4);
        for (var i = 0; i < 5; i++) {
          Bk.solid(c, Bk.circle(-1 + rng.signed() * 7, sd * 19.5 + rng.signed() * 5, 0.5 + rng.next() * 0.7), withA(darkC(bronze, 0.7), 0.35));
        }
      }
    });
    hs.head = _bake(const Rect.fromLTRB(-13, -26, 22, 26), (c) {
      final rng = ArtRng(65);
      // forked beard spilling forward from the chin
      const bc = 0xFF7A4C34;
      final bd = Bk.smooth([6, -5.5, 10, -7.6, 14.5, -7, 18.5, -4.6, 21, -2.4, 16.5, -0.5, 16.5, 0.5, 21, 2.4, 18.5, 4.6, 14.5, 7, 10, 7.6, 6, 5.5, 8, 0]);
      Bk.ao(c, bd, blur: 1.6, a: 0.6);
      _m(c, bd, bc, 11, 0, 10, hi: 0.3, inner: 1.3);
      for (var i = 0; i < 16; i++) {
        final y = -6.6 + i * 0.88;
        final ty = y < 0 ? -2.6 : 2.6;
        Bk.line(c, Bk.curve([6.5, y * 0.85, 12, y * 1.02 + rng.signed() * 0.3, 19.5, ty]),
            withA(i.isEven ? lightC(bc, 0.4) : darkC(bc, 0.5), 0.6), 0.3);
      }
      for (final by in [-2.6, 2.6]) {
        Bk.solid(c, Bk.oval(17.2, by * 0.9, 0.8, 1.1), 0xFF9AA0A6);
        Bk.seg(c, 16.8, by * 0.9 - 0.9, 16.8, by * 0.9 + 0.9, withA(0xFFFFFFFF, 0.5), 0.25);
      }
      for (final sd in [-1.0, 1.0]) {
        final hp = Path()
          ..moveTo(-1.5, sd * 6.5)
          ..cubicTo(-4.5, sd * 14.5, -1, sd * 22, 12, sd * 24.5)
          ..cubicTo(3, sd * 20, 1.5, sd * 14, 3, sd * 7.5)
          ..close();
        Bk.ao(c, hp, blur: 1.6, a: 0.55);
        Bk.lin(c, hp, Offset(0, sd * 7), Offset(12, sd * 24.5), [darkC(horn, 0.45), horn, lightC(horn, 0.35)]);
        for (var i = 1; i < 6; i++) {
          final k = i / 6;
          final x = -1.5 + k * 8.5, y = sd * (7 + k * 15.5);
          Bk.seg(c, x - 1.5, y + sd * 0.6, x + 1.7, y - sd * 0.7, withA(darkC(horn, 0.7), 0.6), 0.45);
        }
        Bk.edge(c, hp, withA(darkC(horn, 0.85), 0.8), 0.45);
      }
      final helm = Bk.smooth([9.5, 0, 7.8, 6.6, 2, 9.2, -6, 8.4, -9.8, 3.2, -9.8, -3.2, -6, -8.4, 2, -9.2, 7.8, -6.6]);
      Bk.ao(c, helm, blur: 2.2, a: 0.6);
      Bk.dome(c, helm, -0.5, 0, 10.5, lightC(steel, 0.15), hi: 0.45, lo: 0.45);
      Bk.inner(c, helm, 1.5, darkC(steel, 0.9), 0.55);
      Bk.spec(c, 0, -3, 3.5, 2, 0.3);
      final band = Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 7.6), -2.0, 4.0);
      _trim(c, band, bronze, 1.6);
      Bk.seg(c, 4, 0, 10.5, 0, darkC(steel, 0.5), 2.4);
      Bk.seg(c, 4, 0, 10.5, 0, lightC(steel, 0.2), 1.0);
      Bk.seg(c, -8.5, 0, 3, 0, withA(lightC(steel, 0.5), 0.45), 0.6);
      Bk.edge(c, helm, withA(darkC(steel, 0.9), 0.8), 0.6);
    });
    hs.weapon = _bake(const Rect.fromLTRB(-12, -15, 44, 15), (c) {
      final rng = ArtRng(63);
      const wood = 0xFF3A2A1E;
      final shaft = Path()..addRRect(RRect.fromLTRBR(-9, -1.9, 29, 1.9, const Radius.circular(1.6)));
      Bk.ao(c, shaft, blur: 1.8, a: 0.55, dx: 0.8, dy: 1);
      Bk.lin(c, shaft, const Offset(0, -1.9), const Offset(0, 1.9), [lightC(wood, 0.25), wood, darkC(wood, 0.55)]);
      for (var i = 0; i < 5; i++) {
        final x = -4 + i * 2.2;
        Bk.seg(c, x, -2, x + 1.4, 2, withA(0xFF1A120C, 0.8), 0.6);
      }
      _metal(c, Bk.circle(-9.5, 0, 2.6), bronze, -9.5, 0, 3.2, spec: 0.3);
      final head = Bk.poly([27, -9, 29, -11.5, 39, -11.5, 41, -9, 41, 9, 39, 11.5, 29, 11.5, 27, 9]);
      Bk.ao(c, head, blur: 2.6, a: 0.7, dx: 1, dy: 1.2);
      Bk.solid(c, head, darkC(steel, 0.15));
      c.save();
      c.clipPath(head);
      _soft(c, Bk.curve([34, -11, 34.5, 0, 34, 11]), withA(lightC(steel, 0.35), 0.8), 5, 2.5);
      c.restore();
      Bk.inner(c, head, 1.6, darkC(steel, 0.9), 0.6);
      for (final sd in [-1.0, 1.0]) {
        final face = Bk.poly(sd > 0 ? [28.4, 8, 39.6, 8, 39.6, 9.4, 38.6, 11, 29.4, 11, 28.4, 9.4] : [28.4, -8, 39.6, -8, 39.6, -9.4, 38.6, -11, 29.4, -11, 28.4, -9.4]);
        Bk.solid(c, face, bronze);
        Bk.inner(c, face, 1.0, darkC(bronze, 0.8), 0.6);
        Bk.rim(c, face, 0, 0, withA(lightC(bronze, 0.5), 0.4), 0.5, 0.2);
      }
      Bk.solid(c, Path()..addRect(const Rect.fromLTRB(29.5, -6, 38.5, 6)), withA(darkC(steel, 0.5), 0.45));
      _runeGlyph(c, 34, -3, 2.2);
      _runeGlyph(c, 34, 3, 2.2);
      for (var i = 0; i < 10; i++) {
        Bk.solid(c, Bk.circle(28 + rng.next() * 12, rng.signed() * 11, 0.35 + rng.next() * 0.5), withA(0xFF000000, 0.3));
      }
      Bk.edge(c, head, withA(0xFF0A0C0E, 0.8), 0.6);
    });
    return hs;
  }

  // ================================================================ KAEL
  // Ranger: wide recurve bow across the body, glowing quiver, feathered cowl.
  static const int _kaCloak = 0xFF1E3638, _kaLeather = 0xFF44372A, _kaGlove = 0xFF56463A, _kaSleeve = 0xFF2A3A38;
  static const double _bowX = 21, _bowY = -1;

  static void _kael(Canvas c, HeroVisual v) {
    final s = _sprites(5);
    final t = v.time;
    _feet(c, v, 0xFF1E1A16, 6, 4.8);
    _cape(c, s.cape, v, -3, stretch: 0.08);
    var draw = 0.35 + v.charge.clamp(0.0, 1.0) * 0.65;
    final ct = v.castTime;
    if (ct >= 0 && ct < 0.45) draw = ct < 0.08 ? 0.0 : math.min(draw, (ct - 0.08) / 0.37 * draw);
    if (v.channeling) draw = math.max(draw, 0.85);
    final nx = _bowX - 5 - draw * 12, ny = _bowY + 1.5;
    final sw = _armSwing(v) * 0.5;
    c.save();
    c.rotate(_bodySway(v) * 0.6);
    _part(c, s.body);
    _part(c, s.a);
    _arm(c, 0, -14.5, _bowX + sw, _bowY - 1.2, 2.2, 4.0, _kaSleeve, _kaGlove);
    _arm(c, 0, 14.5, nx, ny + 1.5, 3.4, 4.0, _kaSleeve, _kaGlove);
    c.save();
    c.translate(_bowX + sw, _bowY);
    s.weapon!.draw(c, _sp);
    c.restore();
    final tipX = _bowX + sw - 2.5;
    _s
      ..strokeWidth = 0.55
      ..color = _t(0xCCD8E0E8);
    c.drawLine(Offset(tipX, _bowY - 30), Offset(nx, ny), _s);
    c.drawLine(Offset(tipX, _bowY + 30), Offset(nx, ny), _s);
    final chg = v.charge.clamp(0.0, 1.0);
    if (ct < 0 || ct > 0.12 || v.channeling) {
      _s
        ..strokeWidth = 1.1
        ..color = _t(0xFF6A5A48);
      c.drawLine(Offset(nx, ny), Offset(_bowX + 10, ny), _s);
      _s
        ..strokeWidth = 0.6
        ..color = _t(0xFFB8C4CC);
      c.drawLine(Offset(nx - 1, ny - 1.3), Offset(nx + 3, ny), _s);
      c.drawLine(Offset(nx - 1, ny + 1.3), Offset(nx + 3, ny), _s);
      Fx.glow(c, _bowX + 10, ny, 5 + chg * 12, 0x9FD8FF, 0.5 + chg * 0.4);
      Fx.glow(c, _bowX + 10, ny, 1.6 + chg * 2, 0xFFFFFF, 0.8);
      if (chg > 0.6) Fx.flare(c, _bowX + 10, ny, 7 + chg * 5, 0xBFE8FF, chg * 0.6, t * 1.5);
    }
    _hand(c, _bowX + sw, _bowY - 0.5, 2.2, _kaGlove);
    _hand(c, nx, ny + 0.6, 2.1, _kaGlove);
    _part(c, s.d);
    c.restore();
    _part(c, s.head);
    Fx.glow(c, -3, 9, 5, 0x6FC8E8, 0.3 + 0.12 * math.sin(t * 2.6));
    final fl = _flare(v);
    if (fl > 0.05) Fx.glow(c, _bowX + 14, 0, 16 * fl + 4, 0xBFE8FF, fl * 0.8);
  }

  static void _feathers(Canvas c, ArtRng rng, double cx, double cy, double r0, double r1, double a0, double a1, int n, double len) {
    const feather = 0xFF4E4A44, featherTip = 0xFF2E6A6C;
    for (var i = 0; i < n; i++) {
      final a = a0 + (a1 - a0) * (i + 0.5) / n + rng.signed() * 0.05;
      final r = r0 + (r1 - r0) * rng.next();
      final x = cx + math.cos(a) * r, y = cy + math.sin(a) * r;
      final l = Bk.leaf(x, y, a, len * (0.85 + rng.next() * 0.3), 2.0);
      Bk.ao(c, l, blur: 0.9, a: 0.45);
      Bk.lin(c, l, Offset(x, y), Offset(x + math.cos(a) * len, y + math.sin(a) * len),
          [darkC(feather, 0.2), feather, mixC(feather, featherTip, 0.7)]);
      Bk.seg(c, x, y, x + math.cos(a) * len * 0.9, y + math.sin(a) * len * 0.9, withA(lightC(feather, 0.4), 0.45), 0.3);
      Bk.edge(c, l, withA(darkC(feather, 0.8), 0.6), 0.3);
    }
  }

  static _HS _bakeKael() {
    const cloak = _kaCloak, leather = _kaLeather, silver = 0xFF98A0AA;
    final hs = _HS();
    hs.cape = _bake(const Rect.fromLTRB(-34, -22, 6, 22), (c) {
      final rng = ArtRng(71);
      final p = Bk.smooth([4, -13.5, -7, -15.5, -17, -15, -24, -11, -27, -5, -32, 0, -27, 5, -24, 11, -17, 15, -7, 15.5, 4, 13.5, 6, 0]);
      _m(c, p, cloak, -8, 0, 26, hi: 0.14, lo: 0.6, inner: 2.6);
      _fold(c, p, [-7, -10, -18, -10, -27, -5], cloak, 1.2);
      _fold(c, p, [-7, 10, -18, 10, -27, 5], cloak, 1.2);
      _fold(c, p, [-9, -1, -21, 0, -30, 0], cloak, 1.0);
      Bk.rim(c, p, 0, 0, withA(0xFF8A9CA0, 0.28), 0.7, 0.3);
      Bk.grain(c, p, rng, 80, 0.3, 0.8, 0xFF000000, 0.18);
      c.save();
      c.clipPath(p);
      Bk.ao(c, Bk.oval(0, 0, 9, 15), blur: 3.5, a: 0.7);
      c.restore();
    });
    hs.body = _bake(const Rect.fromLTRB(-16, -21, 13, 21), (c) {
      final rng = ArtRng(72);
      final tor = _torso(9.5, -9.5, 15);
      _bodyFill(c, tor, leather, 15);
      final strap = Path()
        ..moveTo(-6, 13)
        ..quadraticBezierTo(0, 0, 6, -12);
      _trim(c, strap, 0xFF2A2018, 1.8);
      Bk.grain(c, tor, rng, 50, 0.3, 0.7, 0xFF000000, 0.15);
      _feathers(c, rng, -3, 0, 7, 9, _pi / 2 + 0.3, _pi * 1.5 - 0.3, 14, 7);
    });
    hs.d = _bake(const Rect.fromLTRB(-10, -21, 10, 21), (c) {
      final rng = ArtRng(74);
      for (final sd in [-1.0, 1.0]) {
        _plate(c, -0.5, sd * 14, 5.6, 4.6, leather, lames: 1, metal: false);
        _feathers(c, rng, -2, sd * 13, 0, 2, sd > 0 ? _pi * 0.55 : -_pi * 0.95, sd > 0 ? _pi * 0.95 : -_pi * 0.55, 4, 7);
      }
    });
    hs.a = _bake(const Rect.fromLTRB(-28, -2, 2, 20), (c) {
      final q = Path()..addRRect(RRect.fromLTRBR(-24, 6.5, -2, 12, const Radius.circular(2.8)));
      c.save();
      c.translate(-13, 9.2);
      c.rotate(-0.28);
      c.translate(13, -9.2);
      Bk.ao(c, q, blur: 1.8, a: 0.6);
      _m(c, q, 0xFF4E3826, -12, 9.2, 12, hi: 0.25, inner: 1.0);
      Bk.seg(c, -18, 6.6, -18, 11.9, 0xFF8A8F96, 0.6);
      Bk.seg(c, -8, 6.6, -8, 11.9, 0xFF8A8F96, 0.6);
      for (var i = 0; i < 5; i++) {
        final y = 7.3 + i * 1.1;
        Bk.seg(c, -2, y, 2, y + (i - 2) * 0.5, 0xFF5A4A3A, 0.5);
        final f = Bk.leaf(-0.5, y, (i - 2) * 0.12, 3, 0.85);
        Bk.solid(c, f, i.isEven ? 0xFFC8D0D4 : 0xFF6AA8B0);
      }
      Bk.bakeGlow(c, -1, 9.2, 3.6, 0x9FD8FF, 0.45);
      c.restore();
    });
    hs.head = _bake(const Rect.fromLTRB(-22, -13, 12, 13), (c) {
      final rng = ArtRng(73);
      _feathers(c, rng, -4, 0, 4, 5.5, _pi - 0.85, _pi + 0.85, 9, 11);
      final hood = Bk.smooth([9.5, 0, 7.5, 6.8, 0, 9.2, -7, 8.2, -10.5, 2, -10.5, -2, -7, -8.2, 0, -9.2, 7.5, -6.8]);
      Bk.ao(c, hood, blur: 2.2, a: 0.6);
      _m(c, hood, 0xFF2C5658, -1.5, 0, 11, hi: 0.38, inner: 1.8);
      _fold(c, hood, [6, -5, -1, -6.2, -9, -3], 0xFF2C5658, 0.9);
      _trim(c, Path()..addArc(Rect.fromCircle(center: const Offset(2.5, 0), radius: 7.6), -1.1, 2.2), 0xFFC8A050, 0.7);
      _fold(c, hood, [6, 5, -1, 6.2, -9, 3], cloak, 0.9);
      final face = Path()
        ..moveTo(9.3, -5)
        ..quadraticBezierTo(5.8, 0, 9.3, 5)
        ..quadraticBezierTo(10.5, 0, 9.3, -5)
        ..close();
      Bk.solid(c, face, 0xFF2A221C);
      Bk.solid(c, Bk.oval(9.2, 0, 0.9, 3.4), withA(0xFF8A6A54, 0.85));
      Bk.solid(c, Bk.oval(9.6, -1.6, 0.45, 0.7), 0xFF101418);
      Bk.solid(c, Bk.oval(9.6, 1.6, 0.45, 0.7), 0xFF101418);
      Bk.rim(c, hood, 0, 0, withA(silver, 0.28), 0.55, 0.3);
    });
    hs.weapon = _bake(const Rect.fromLTRB(-12, -35, 6, 35), (c) {
      for (final sd in [-1.0, 1.0]) {
        final limb = Bk.curve([0, sd * 2.5, -5, sd * 12, -8.5, sd * 21.5, -6.5, sd * 28, -2.5, sd * 31]);
        _soft(c, limb, 0x88060808, 3.8, 1.2);
        Bk.line(c, limb, darkC(silver, 0.6), 2.7);
        Bk.line(c, limb, silver, 1.9);
        Bk.line(c, limb, withA(0xFFE8F0F8, 0.45), 0.45);
        Bk.line(c, Bk.curve([-3, sd * 8, -7, sd * 16, -8, sd * 21.5]), withA(0xFF9FE0F0, 0.6), 0.35);
        Bk.solid(c, Bk.circle(-2.5, sd * 31, 0.9), lightC(silver, 0.4));
      }
      final grip = Path()..addRRect(RRect.fromLTRBR(-1.5, -3.2, 1.5, 3.2, const Radius.circular(1.1)));
      _m(c, grip, 0xFF2A1E16, 0, 0, 4, inner: 0.5);
      Bk.gem(c, 1.4, 0, 0.85, 0xFF7FE0F0, setting: silver);
    });
    return hs;
  }

  // ================================================================ VESPER
  // Female illusionist rogue: porcelain mask, ash ponytail, long split coat
  // tails dissolving into smoke, twin glass daggers. Shimmers when stealthed.
  static const int _veAsh = 0xFF4A4550, _veSmoke = 0xFF2A2630, _veGlove = 0xFF5A5260, _veSleeve = 0xFF3A3540;

  static void _vesper(Canvas c, HeroVisual v) {
    final s = _sprites(6);
    final t = v.time;
    final m = v.moveAmount;
    _feet(c, v, 0xFF16141A, 5, 4.4);
    for (var i = 0; i < 4; i++) {
      final p = (t * 0.5 + i / 4) % 1.0;
      final y = (i.isEven ? -1 : 1) * (9.0 + math.sin(t * 1.3 + i) * 2);
      Fx.soft(c, -32 - p * (14 + m * 14), y * (1 + p * 0.4), 4 + p * 7, 0x221E28, (1 - p) * 0.5);
    }
    _cape(c, s.cape, v, -2, stretch: 0.14, k: 1.4);
    final th = _thrust(v, 0.18) * 8;
    final lh = _thrust(v, 0.24) * 4;
    final sw = _armSwing(v);
    c.save();
    c.rotate(_bodySway(v));
    _part(c, s.body);
    final rx = 13 + th + sw, ry = 10 - th * 0.3;
    final lx = 13 + lh - sw, ly = -10.0;
    _arm(c, 0, 12.5, rx, ry, 3.0, 3.8, _veSleeve, _veGlove);
    _arm(c, 0, -12.5, lx, ly, 3.0, 3.8, _veSleeve, _veGlove);
    for (var i = 0; i < 2; i++) {
      c.save();
      c.translate(i == 0 ? rx : lx, i == 0 ? ry : ly);
      c.rotate(i == 0 ? 0.12 : -0.12);
      s.weapon!.draw(c, _sp);
      c.restore();
    }
    _hand(c, rx, ry, 1.9, _veGlove);
    _hand(c, lx, ly, 1.9, _veGlove);
    _part(c, s.d);
    c.restore();
    // ponytail sways behind the head
    c.save();
    c.translate(-6, 0);
    c.rotate(math.sin(t * 2.4) * 0.12 - math.sin(v.walkPhase) * m * 0.2);
    c.translate(6, 0);
    _part(c, s.a);
    c.restore();
    _part(c, s.head);
    final fl = _flare(v);
    final g = 0.45 + 0.25 * math.sin(t * 2.7);
    Fx.glow(c, 8.8, -2.2, 1.6, 0xE05A9A, g);
    Fx.glow(c, 8.8, 2.2, 1.6, 0xE05A9A, g);
    Fx.glow(c, rx + 9, ry, 4 + fl * 10, 0xE05A9A, 0.25 + fl * 0.6);
    Fx.glow(c, lx + 9, ly, 4 + fl * 6, 0xE05A9A, 0.2 + fl * 0.4);
    if (v.opacity < 0.995) {
      final ph = t * 5;
      for (var i = 0; i < 2; i++) {
        final pt = i == 0 ? _shimA : _shimB;
        final sg = i == 0 ? 1.0 : -1.0;
        c.save();
        c.translate(sg * math.sin(ph) * 1.8, sg * math.cos(ph * 0.7) * 1.4);
        s.cape!.draw(c, pt);
        s.body!.draw(c, pt);
        s.head!.draw(c, pt);
        c.restore();
      }
      final gx = ((t * 0.8) % 1.0) * 56 - 32;
      Fx.flare(c, gx, math.sin(t * 2) * 10, 6, 0xF8C8E0, 0.5, 0.4);
    }
  }

  static _HS _bakeVesper() {
    const ash = _veAsh, smoke = _veSmoke, mask = 0xFFE4DED6, rose = 0xFFF08CC0, hair = 0xFF9A94A0;
    final hs = _HS();
    hs.cape = _bake(const Rect.fromLTRB(-50, -24, 6, 24), (c) {
      final rng = ArtRng(81);
      // split coat tails
      final back = Bk.smooth([4, -13, -6, -14.5, -12, -11, -14, 0, -12, 11, -6, 14.5, 4, 13, 6, 0]);
      _m(c, back, smoke, -4, 0, 16, hi: 0.18, inner: 2);
      for (final sd in [-1.0, 1.0]) {
        final tail = Bk.smooth([-4, sd * 4, -6, sd * 14, -16, sd * 17, -30, sd * 16, -42, sd * 13, -47, sd * 10.5, -38, sd * 9, -24, sd * 6, -12, sd * 2.5]);
        Bk.ao(c, tail, blur: 1.6, a: 0.5);
        _m(c, tail, smoke, -20, sd * 10, 26, hi: 0.2, lo: 0.55, inner: 1.8, edge: 0.5);
        _fold(c, tail, [-8, sd * 9, -22, sd * 11, -40, sd * 11.5], smoke, 1.0);
        Bk.line(c, Bk.curve([-6, sd * 13.5, -20, sd * 16, -40, sd * 13]), withA(rose, 0.3), 0.35);
        for (var i = 0; i < 3; i++) {
          final x = -40 - rng.next() * 6;
          Bk.seg(c, x, sd * (10 + rng.next() * 3), x - 4, sd * (10 + rng.next() * 4), withA(smoke, 0.7), 0.6);
        }
      }
      c.save();
      c.clipPath(back);
      Bk.ao(c, Bk.oval(0, 0, 9, 13), blur: 3, a: 0.7);
      c.restore();
      final fade = Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = lg(const Offset(-14, 0), const Offset(-50, 0), const [
          Color(0xFFFFFFFF),
          Color(0x88FFFFFF),
          Color(0x00FFFFFF),
        ], const [
          0,
          0.55,
          1
        ]);
      c.drawRect(const Rect.fromLTRB(-50, -24, 6, 24), fade);
      for (var i = 0; i < 6; i++) {
        final sd = i.isEven ? -1.0 : 1.0;
        Bk.blurFill(c, Bk.circle(-36 - rng.next() * 10, sd * (11 + rng.next() * 4), 2.5 + rng.next() * 2.5), withA(0xFF3A3540, 0.35), 2.2);
      }
    });
    hs.body = _bake(const Rect.fromLTRB(-12, -18, 12, 18), (c) {
      final rng = ArtRng(82);
      final tor = _torso(8.5, -9, 13.5);
      _bodyFill(c, tor, ash, 13.5);
      for (var i = 0; i < 3; i++) {
        final x = 5.5 - i * 4.5;
        final w = Bk.curve([x, -11.5 + i * 1.2, x + 2.2, 0, x, 11.5 - i * 1.2]);
        Bk.line(c, w, withA(darkC(ash, 0.7), 0.65), 0.8);
        c.save();
        c.translate(0.5, 0);
        Bk.line(c, w, withA(rose, 0.26), 0.3);
        c.restore();
      }
      final sash = Path()
        ..moveTo(-6.5, -11)
        ..quadraticBezierTo(0, 0, 5.5, 10);
      _trim(c, sash, smoke, 1.5);
      Bk.grain(c, tor, rng, 40, 0.3, 0.6, 0xFF000000, 0.15);
    });
    hs.d = _bake(const Rect.fromLTRB(-8, -18, 8, 18), (c) {
      for (final sd in [-1.0, 1.0]) {
        _plate(c, -0.5, sd * 12.6, 4.8, 4.0, smoke, lames: 2, metal: false);
        Bk.rim(c, Bk.oval(-0.5, sd * 12.6, 4.4, 3.6), 0, 0, withA(rose, 0.35), 0.4, 0);
      }
    });
    hs.a = _bake(const Rect.fromLTRB(-30, -6, -2, 6), (c) {
      final p = Bk.smooth([-4, -3.2, -12, -3.6, -20, -2.6, -27, -1.2, -29, 0, -27, 1.4, -20, 2.6, -12, 3.6, -4, 3.2]);
      Bk.ao(c, p, blur: 1.4, a: 0.5);
      _m(c, p, hair, -12, 0, 14, hi: 0.3, inner: 1.0, edge: 0.4);
      for (var i = 0; i < 6; i++) {
        final y = -2.4 + i * 1.0;
        Bk.line(c, Bk.curve([-5, y, -15, y * 0.8, -26, y * 0.3]), withA(i.isEven ? lightC(hair, 0.35) : darkC(hair, 0.4), 0.5), 0.3);
      }
      Bk.solid(c, Bk.oval(-5.5, 0, 1.4, 3.4), 0xFF3A2A34);
      Bk.solid(c, Bk.oval(-5.5, 0, 0.6, 2.2), withA(rose, 0.6));
    });
    hs.head = _bake(const Rect.fromLTRB(-12, -11, 12, 11), (c) {
      final rng = ArtRng(83);
      final hd = Bk.smooth([8, 0, 6.5, 7, 0, 9, -6.5, 8, -9.5, 3, -10, 0, -9.5, -3, -6.5, -8, 0, -9, 6.5, -7]);
      Bk.ao(c, hd, blur: 2.2, a: 0.65);
      _m(c, hd, hair, -2, 0, 11, hi: 0.42, lo: 0.6, inner: 1.6);
      for (var i = 0; i < 16; i++) {
        final a = -_pi * 0.85 + i / 15 * _pi * 1.7;
        const r1 = 8.5;
        Bk.line(c, Bk.curve([2.5, 0, -2 + math.cos(a) * 4, math.sin(a) * 4, -1 + math.cos(a) * r1, math.sin(a) * r1]),
            withA(rng.next() < 0.5 ? lightC(hair, 0.35) : darkC(hair, 0.45), 0.55), 0.35);
      }
      // part line and a rose hairpin
      Bk.seg(c, 4, 0, -8, 0.5, withA(darkC(hair, 0.6), 0.7), 0.45);
      Bk.solid(c, Bk.circle(-2, -6, 1.0), withA(rose, 0.85));
      Bk.bakeGlow(c, -2, -6, 2.4, 0xE05A9A, 0.4);
      // porcelain mask (the readable pale oval)
      final mk = Bk.oval(5.6, 0, 4.6, 6.0);
      Bk.ao(c, mk, blur: 1.4, a: 0.6);
      Bk.dome(c, mk, 5, -1, 7, mask, hi: 0.4, lo: 0.3);
      Bk.inner(c, mk, 1.0, 0xFF6A6068, 0.4);
      for (final sd in [-1.0, 1.0]) {
        final eye = Path()
          ..moveTo(7.3, sd * 1.1)
          ..quadraticBezierTo(9.2, sd * 2.2, 8.5, sd * 3.5)
          ..quadraticBezierTo(7.5, sd * 2.4, 7.3, sd * 1.1)
          ..close();
        Bk.solid(c, eye, 0xFF120E14);
      }
      Bk.line(c, Bk.curve([3.4, -2.6, 4.8, -1.1, 4.4, 0.4, 5.8, 1.5]), withA(rose, 0.7), 0.3);
      Bk.solid(c, Bk.oval(8.7, 3.0, 0.45, 0.8), withA(rose, 0.7));
      Bk.spec(c, 4.2, -1.7, 2, 1.4, 0.6);
      Bk.edge(c, mk, withA(0xFF2A2430, 0.6), 0.35);
    });
    hs.weapon = _bake(const Rect.fromLTRB(-5, -3, 17, 3), (c) {
      Bk.seg(c, -4, 0, 0.5, 0, 0xFF0A080C, 2.0);
      Bk.seg(c, -4, 0, 0.5, 0, 0xFF5A5460, 1.3);
      Bk.seg(c, 0.8, -1.8, 0.8, 1.8, 0xFF8A8692, 0.8);
      final blade = Bk.poly([1.2, -1.0, 12, -0.55, 16, 0, 12, 0.55, 1.2, 1.0]);
      Bk.lin(c, blade, const Offset(1, 0), const Offset(16, 0), const [0xC8E8F0F8, 0xA0D0DCE8, 0x80F0C0DA]);
      Bk.seg(c, 1.5, -0.2, 15, 0, withA(0xFFFFFFFF, 0.85), 0.3);
      Bk.seg(c, 2, 0.55, 11.5, 0.35, withA(rose, 0.6), 0.25);
      Bk.edge(c, blade, withA(0xFF8A9AA8, 0.5), 0.25);
    });
    return hs;
  }

  // ================================================================ PORTRAIT BUSTS
  // Painted 3/4 front busts in a 100x100 design space: key light from the
  // top-left, rim light in the hero colour from the right, dark vignette.
  // Recorded once per hero, rasterised per size bucket for the HUD.
  static final List<Picture?> _bustPic = List<Picture?>.filled(_arts, null);
  static final Map<int, Image> _bustImg = {};
  static final Paint _bustPaint = Paint()..filterQuality = FilterQuality.medium;

  static void _drawBust(Canvas c, Rect r, int ai) {
    final pic = _bustPic[ai] ??= _recordBust(ai);
    final m = c.getTransform();
    final sx = math.sqrt(m[0] * m[0] + m[1] * m[1]);
    final dpr = PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 2.0;
    final px = r.width * sx * dpr;
    final bucket = px <= 80 ? 80 : (px <= 160 ? 160 : (px <= 320 ? 320 : 0));
    if (bucket == 0) {
      c.save();
      c.translate(r.left, r.top);
      c.scale(r.width / 100, r.height / 100);
      c.drawPicture(pic);
      c.restore();
      return;
    }
    final key = ai * 10000 + bucket;
    final img = _bustImg[key] ??= () {
      final rec = PictureRecorder();
      final cc = Canvas(rec);
      cc.scale(bucket / 100);
      cc.drawPicture(pic);
      final p2 = rec.endRecording();
      final im = p2.toImageSync(bucket, bucket);
      p2.dispose();
      return im;
    }();
    c.drawImageRect(img, Rect.fromLTWH(0, 0, bucket.toDouble(), bucket.toDouble()), r, _bustPaint);
  }

  static Picture _recordBust(int ai) {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    c.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 100, 100)));
    switch (ai) {
      case 0:
        _bustPyra(c);
        break;
      case 1:
        _bustGlacius(c);
        break;
      case 2:
        _bustSylve(c);
        break;
      case 3:
        _bustUmbra(c);
        break;
      case 4:
        _bustBrann(c);
        break;
      case 5:
        _bustKael(c);
        break;
      default:
        _bustVesper(c);
    }
    final vg = Paint()
      ..shader = rg(const Offset(48, 44), 64, const [
        Color(0x00000000),
        Color(0x00000000),
        Color(0xD805070A),
      ], const [
        0,
        0.58,
        1
      ]);
    c.drawRect(const Rect.fromLTWH(0, 0, 100, 100), vg);
    return rec.endRecording();
  }

  static void _pBg(Canvas c, int top, int bottom, int glow, int mote, int seed) {
    final rng = ArtRng(seed);
    final p = Paint()
      ..shader = rg(const Offset(38, 30), 82, [Color(top), Color(bottom), const Color(0xFF040506)], const [0, 0.5, 1]);
    c.drawRect(const Rect.fromLTWH(0, 0, 100, 100), p);
    Bk.bakeGlow(c, 78, 38, 48, glow, 0.22);
    for (var i = 0; i < 22; i++) {
      final x = rng.next() * 100, y = rng.next() * 80;
      final r = 0.4 + rng.next() * 0.9;
      Bk.bakeGlow(c, x, y, r * 4, mote, 0.25 + rng.next() * 0.25);
      Bk.solid(c, Bk.circle(x, y, r * 0.5), withA(lightC(0xFF000000 | mote, 0.5), 0.7));
    }
  }

  static Path _faceP() => Bk.smooth([50, 23, 61, 26, 64.5, 36, 63.5, 47, 59.5, 57, 52.5, 63.5, 46.5, 64, 40.5, 58, 37, 48, 36.5, 36, 39.5, 27]);

  static Path _shouldersP(double spread) => Path()
    ..moveTo(50 - 50 * spread, 104)
    ..cubicTo(50 - 48 * spread, 86, 50 - 38 * spread, 74, 41, 69)
    ..quadraticBezierTo(50, 66, 59, 69)
    ..cubicTo(50 + 38 * spread, 74, 50 + 48 * spread, 86, 50 + 50 * spread, 104)
    ..close();

  /// Hero-coloured rim from the right + faint cool key from the top-left.
  static void _pRim(Canvas c, Path p, int rgb, [double w = 1.5]) {
    Bk.rim(c, p, -1.3, 0.3, withA(0xFF000000 | rgb, 0.85), w, 0.7);
    Bk.rim(c, p, 0.9, 1.1, withA(0xFFDDE6EE, 0.22), 1.0, 0.7);
  }

  static void _pNeck(Canvas c, int skin) {
    final neck = Bk.poly([43.5, 56, 56.5, 56, 58.5, 75, 41.5, 75]);
    Bk.lin(c, neck, const Offset(0, 56), const Offset(0, 75), [darkC(skin, 0.6), darkC(skin, 0.4)]);
  }

  static void _pFace(Canvas c, int skin,
      {int iris = 0xFF4A3A2A, int glow = 0, bool brows = true, int browCol = 0xFF2A1E18, double wide = 1}) {
    if (wide != 1) {
      c.save();
      c.translate(50, 44);
      c.scale(wide, 1);
      c.translate(-50, -44);
    }
    _pFace0(c, skin, iris, glow, brows, browCol);
    if (wide != 1) c.restore();
  }

  static void _pFace0(Canvas c, int skin, int iris, int glow, bool brows, int browCol) {
    final f = _faceP();
    Bk.ao(c, f, blur: 2.5, a: 0.5, dx: 1, dy: 1.5);
    Bk.lin(c, f, const Offset(38, 30), const Offset(64, 62), [lightC(skin, 0.1), skin, darkC(skin, 0.5)], const [0, 0.45, 1]);
    c.save();
    c.clipPath(f);
    Bk.blurFill(c, Bk.oval(63, 46, 6, 15), withA(darkC(skin, 0.75), 0.55), 4);
    Bk.blurFill(c, Bk.oval(50, 65, 13, 3.5), withA(darkC(skin, 0.75), 0.5), 3);
    Bk.blurFill(c, Bk.oval(50, 39, 14, 3.2), withA(darkC(skin, 0.6), 0.45), 2.2);
    Bk.blurFill(c, Bk.oval(42.5, 47, 4, 5), withA(lightC(skin, 0.3), 0.32), 3);
    Bk.blurFill(c, Bk.oval(57.5, 51, 4, 4), withA(darkC(skin, 0.5), 0.35), 3);
    Bk.blurFill(c, Bk.oval(44, 42.5, 5, 3), withA(darkC(skin, 0.6), 0.35), 1.8);
    Bk.blurFill(c, Bk.oval(56, 42.5, 4.2, 3), withA(darkC(skin, 0.65), 0.4), 1.8);
    Bk.blurFill(c, Bk.oval(49.5, 58.6, 3.6, 1.2), withA(mixC(skin, 0xFF8A3A3A, 0.5), 0.35), 0.8);
    c.restore();
    // eyes (3/4: far eye narrower)
    for (var i = 0; i < 2; i++) {
      final ex = i == 0 ? 44.0 : 56.0, ey = 43.0, k = i == 0 ? 1.0 : 0.82;
      final eye = Path()
        ..moveTo(ex - 3.6 * k, ey)
        ..quadraticBezierTo(ex, ey - 2.4, ex + 3.6 * k, ey - 0.2)
        ..quadraticBezierTo(ex, ey + 1.8, ex - 3.6 * k, ey)
        ..close();
      Bk.solid(c, eye, darkC(skin, 0.7));
      c.save();
      c.clipPath(eye);
      Bk.solid(c, Bk.oval(ex, ey, 3.2 * k, 1.6), 0xFFCFC6BA);
      if (glow != 0) Bk.bakeGlow(c, ex + 0.4, ey - 0.2, 3.5, glow, 0.9);
      Bk.solid(c, Bk.circle(ex + 0.4, ey - 0.2, 1.45), glow != 0 ? lightC(0xFF000000 | glow, 0.3) : iris);
      Bk.solid(c, Bk.circle(ex + 0.4, ey - 0.2, 0.6), glow != 0 ? 0xFFFFF4E0 : 0xFF0A0808);
      c.restore();
      Bk.line(c, Bk.curve([ex - 3.8 * k, ey + 0.1, ex, ey - 2.6, ex + 3.8 * k, ey - 0.3]), withA(0xFF140C0A, 0.85), 0.7);
      Bk.solid(c, Bk.circle(ex - 0.6, ey - 0.9, 0.35), withA(0xFFFFFFFF, 0.8));
      if (glow != 0) Bk.bakeGlow(c, ex + 0.4, ey - 0.2, 6, glow, 0.4);
      if (brows) {
        Bk.line(c, Bk.curve([ex - 4 * k, ey - 3.6, ex, ey - 5, ex + 4.2 * k, ey - 4.2]), withA(browCol, 0.9), 1.1);
      }
    }
    // nose
    Bk.line(c, Bk.curve([51.5, 44, 52.5, 49, 50.5, 52.5]), withA(darkC(skin, 0.6), 0.7), 0.9);
    Bk.line(c, Bk.curve([49.5, 44.5, 49.2, 49, 48.6, 51]), withA(lightC(skin, 0.35), 0.5), 0.7);
    Bk.line(c, Bk.curve([47.5, 53, 49.5, 54, 52, 53]), withA(darkC(skin, 0.65), 0.8), 0.7);
    // mouth
    Bk.line(c, Bk.curve([45.5, 57.6, 49, 58.4, 53, 57.3]), withA(darkC(skin, 0.7), 0.9), 0.8);
    Bk.line(c, Bk.curve([46.5, 59.4, 49, 60, 52, 59.2]), withA(lightC(skin, 0.2), 0.35), 0.6);
    Bk.edge(c, f, withA(darkC(skin, 0.85), 0.55), 0.5);
  }

  static void _pAdd(Canvas c, double x, double y, double r, int rgb, double a) {
    final p = Paint()
      ..blendMode = BlendMode.plus
      ..shader = rg(Offset(x, y), r, [Color(withA(0xFF000000 | rgb, a)), Color(withA(0xFF000000 | rgb, a * 0.35)), const Color(0x00000000)],
          const [0, 0.35, 1]);
    c.drawCircle(Offset(x, y), r, p);
  }

  // ---------------------------------------------------------------- Pyra
  static void _bustPyra(Canvas c) {
    const hair = 0xFF7A2E1A, robe = 0xFF5E1F21, felt = 0xFF33201F, gold = 0xFF9A7A48, skin = 0xFFD2AE96;
    _pBg(c, 0xFF3A1416, 0xFF1A0A0C, 0xD2400E, 0xFF8A3A, 201);
    final rng = ArtRng(202);
    // staff + brazier (behind right shoulder)
    Bk.line(c, Bk.curve([84, 104, 85, 70, 86, 46]), 0xFF1A120C, 3.6);
    Bk.line(c, Bk.curve([84, 104, 85, 70, 86, 46]), 0xFF4A3424, 2.4);
    Bk.seg(c, 84.6, 60, 86.6, 60, 0xFF6A6A70, 3);
    for (final a in [-2.4, -1.9, -1.2, -0.7]) {
      Bk.line(c, Bk.curve([86, 44, 86 + math.cos(a) * 7, 44 + math.sin(a) * 7, 86 + math.cos(a + 0.4) * 9, 44 + math.sin(a + 0.4) * 9]), 0xFF2A2A2E, 1.4);
    }
    _pAdd(c, 86, 38, 22, 0xD2400E, 0.6);
    _pAdd(c, 86, 39, 6, 0xFFC070, 0.95);
    // hair mass behind
    final hb = Bk.smooth([37, 28, 31, 48, 28, 70, 25, 92, 40, 94, 44, 72, 56, 72, 60, 94, 76, 92, 72, 70, 69, 48, 64, 28, 50, 22]);
    _m(c, hb, hair, 48, 46, 40, hi: 0.18, lo: 0.55, inner: 3, edge: 0.6);
    for (var i = 0; i < 16; i++) {
      final x = 30 + rng.next() * 42;
      Bk.line(c, Bk.curve([x, 40, x - 2 + rng.signed() * 2, 62, x - 3 + rng.signed() * 3, 88]), withA(lightC(hair, 0.3), 0.35), 0.5);
    }
    // robe shoulders + flared collar
    final sh = _shouldersP(1.0);
    Bk.lin(c, sh, const Offset(20, 70), const Offset(84, 104), [lightC(robe, 0.1), robe, darkC(robe, 0.55)]);
    Bk.inner(c, sh, 3, 0xFF0A0405, 0.55);
    _pRim(c, sh, 0xE0601A);
    _fold(c, sh, [24, 84, 30, 92, 28, 104], robe, 1.4);
    _fold(c, sh, [72, 82, 70, 92, 73, 104], robe, 1.4);
    final strap = Path()
      ..moveTo(30, 76)
      ..quadraticBezierTo(48, 88, 62, 104);
    _trim(c, strap, 0xFF4A3628, 3);
    _pNeck(c, skin);
    for (final sd in [-1.0, 1.0]) {
      final col = Bk.poly([50 + sd * 7, 60, 50 + sd * 19, 58, 50 + sd * 17, 76, 50 + sd * 8, 72]);
      _m(c, col, darkC(robe, 0.25), 50 + sd * 12, 64, 12, hi: 0.2, inner: 1.2);
      Bk.rim(c, col, 0, 0, withA(gold, 0.8), 0.8, 0);
    }
    // locks over the shoulders
    for (final sd in [-1.0, 1.0]) {
      final lk = Bk.smooth([50 + sd * 12, 34, 50 + sd * 15.5, 50, 50 + sd * 17, 72, 50 + sd * 15, 88, 50 + sd * 12.5, 74, 50 + sd * 12, 52]);
      _m(c, lk, hair, 50 + sd * 14, 50, 22, hi: 0.25, inner: 1.2, edge: 0.5);
    }
    _pFace(c, skin, iris: 0xFF8A4A1E, glow: 0xFF7A2A, wide: 0.95);
    // hat brim shadow on the upper face
    c.save();
    c.clipPath(_faceP());
    Bk.blurFill(c, Bk.oval(50, 29, 20, 7), 0xA0100606, 3.5);
    c.restore();
    // witch hat
    c.save();
    c.translate(50, 27);
    c.rotate(-0.1);
    final brim = Bk.oval(0, 0, 41, 9.5);
    Bk.ao(c, brim, blur: 2.5, a: 0.55, dy: 2);
    Bk.lin(c, brim, const Offset(0, -9), const Offset(0, 9), [lightC(felt, 0.22), felt, darkC(felt, 0.6)]);
    Bk.inner(c, brim, 2, 0xFF050303, 0.5);
    Bk.rim(c, brim, -1, 0, withA(0xFFC0501A, 0.6), 1.0, 0.5);
    final crown = Path()
      ..moveTo(-15, -2)
      ..cubicTo(-12, -16, -4, -28, 4, -36)
      ..cubicTo(10, -40, 18, -38, 24, -32)
      ..cubicTo(16, -32, 11, -28, 10, -22)
      ..cubicTo(11, -12, 14, -6, 15, -2)
      ..close();
    Bk.lin(c, crown, const Offset(-14, -20), const Offset(16, -10), [lightC(felt, 0.25), felt, darkC(felt, 0.55)]);
    Bk.inner(c, crown, 1.8, 0xFF050303, 0.5);
    _fold(c, crown, [-6, -6, -2, -20, 6, -32], felt, 1.2);
    Bk.rim(c, crown, -1, 0, withA(0xFFC0501A, 0.55), 1.0, 0.5);
    final band = Path()
      ..moveTo(-14.5, -4)
      ..quadraticBezierTo(0, 1, 14.8, -4)
      ..lineTo(14.2, -8.5)
      ..quadraticBezierTo(0, -3.5, -13.8, -8.5)
      ..close();
    _m(c, band, robe, 0, -6, 12, hi: 0.2, inner: 0.8);
    Bk.bakeGlow(c, 2, -4.5, 6, 0xD2400E, 0.6);
    Bk.gem(c, 2, -4.5, 2.2, 0xFFD2501A, setting: gold);
    for (var i = 0; i < 5; i++) {
      final a = rng.next() * math.pi * 2;
      _ember(c, math.cos(a) * 39, math.sin(a) * 8.5, 0.6, 0xFF5A1A, 0.5);
    }
    c.restore();
    _pRim(c, _faceP(), 0xE0601A, 1.1);
    _pAdd(c, 40, 58, 10, 0xE0581A, 0.25);
  }

  // ---------------------------------------------------------------- Glacius
  static void _bustGlacius(Canvas c) {
    const plate = 0xFF5E7084, plateD = 0xFF2E3A48, ice = 0xFF8CCFE6, frost = 0xFFD8F0F8;
    _pBg(c, 0xFF14263A, 0xFF08101A, 0x4FB8E8, 0xDFF4FF, 211);
    final rng = ArtRng(212);
    for (final sp in [
      [20.0, 80.0, -2.3, 30.0, 7.0],
      [16.0, 88.0, -2.7, 24.0, 6.0],
      [28.0, 74.0, -1.95, 24.0, 6.0],
      [80.0, 80.0, -0.84, 30.0, 7.0],
      [84.0, 88.0, -0.44, 24.0, 6.0],
      [72.0, 74.0, -1.19, 24.0, 6.0],
    ]) {
      _crystalShard(c, sp[0], sp[1], sp[2], sp[3], sp[4], ice);
    }
    final sh = _shouldersP(1.05);
    Bk.lin(c, sh, const Offset(20, 70), const Offset(84, 104), [lightC(plate, 0.15), plate, darkC(plate, 0.6)]);
    Bk.inner(c, sh, 2.5, darkC(plate, 0.9), 0.55);
    _pRim(c, sh, 0x6FD0F8);
    Bk.seg(c, 50, 74, 50, 104, withA(darkC(plate, 0.7), 0.7), 1);
    for (final sd in [-1.0, 1.0]) {
      for (var k = 0; k < 3; k++) {
        final pp = Bk.oval(50 + sd * (32 + k * 3), 84 + k * 5, 19 - k * 2, 12 - k * 1.5);
        Bk.ao(c, pp, blur: 2, a: 0.5, dy: 1.5);
        _metal(c, pp, k == 0 ? plate : darkC(plate, 0.1 * k), 50 + sd * 30, 80, 20, spec: 0.35);
      }
      for (var i = 0; i < 18; i++) {
        final a = -math.pi + rng.next() * math.pi;
        Bk.solid(c, Bk.circle(50 + sd * 32 + math.cos(a) * 17, 84 + math.sin(a) * 10.5, 0.4 + rng.next() * 0.7), withA(frost, 0.6));
      }
    }
    final gorget = Bk.smooth([38, 62, 50, 58, 62, 62, 64, 74, 50, 78, 36, 74]);
    _metal(c, gorget, plateD, 50, 64, 16, spec: 0.2);
    final helm = Bk.smooth([50, 15, 63, 19, 67.5, 32, 67, 48, 62.5, 61, 50, 66, 37.5, 61, 33, 48, 32.5, 32, 37, 19]);
    Bk.ao(c, helm, blur: 3, a: 0.6, dy: 2);
    Bk.lin(c, helm, const Offset(36, 20), const Offset(66, 60), [lightC(plate, 0.3), plate, darkC(plate, 0.55)], const [0, 0.4, 1]);
    Bk.inner(c, helm, 2.2, darkC(plate, 0.9), 0.55);
    Bk.spec(c, 43, 26, 6, 3.5, 0.5);
    // cheek guards + T visor
    for (final sd in [-1.0, 1.0]) {
      Bk.line(c, Bk.curve([50 + sd * 15, 36, 50 + sd * 13, 52, 50 + sd * 6, 62]), withA(darkC(plate, 0.7), 0.7), 0.8);
    }
    final visor = Path()
      ..addRRect(RRect.fromLTRBR(37, 39.5, 63, 44, const Radius.circular(1.5)))
      ..addRRect(RRect.fromLTRBR(47.8, 42, 52.2, 58, const Radius.circular(1.2)));
    Bk.solid(c, visor, 0xFF060A10);
    Bk.bakeGlow(c, 44, 41.8, 7, 0x7FE3FF, 0.7);
    Bk.bakeGlow(c, 56, 41.8, 6, 0x7FE3FF, 0.6);
    Bk.seg(c, 39.5, 41.8, 46.5, 41.6, withA(0xFFDFF8FF, 0.95), 0.8);
    Bk.seg(c, 53.5, 41.6, 60.5, 41.8, withA(0xFFDFF8FF, 0.85), 0.7);
    Bk.edge(c, helm, withA(0xFF0A1016, 0.7), 0.6);
    _crystalShard(c, 50, 22, -math.pi / 2 - 0.08, 22, 6, ice);
    _crystalShard(c, 45, 24, -math.pi / 2 - 0.5, 14, 4.2, lightC(ice, 0.15));
    _crystalShard(c, 55, 24, -math.pi / 2 + 0.38, 14, 4.2, lightC(ice, 0.15));
    // frost orb
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(const Offset(16, 38), 9, const [Color(0xFFF2FCFF), Color(0xFF8CD8F2), Color(0xFF2A6A9A), Color(0xFF12304A)],
          const [0, 0.25, 0.7, 1]);
    c.drawCircle(const Offset(18, 40), 8, Bk.f);
    Bk.f.shader = null;
    _pAdd(c, 18, 40, 20, 0x4FB8E8, 0.6);
    _pAdd(c, 16, 38, 4, 0xFFFFFF, 0.8);
    _pRim(c, helm, 0x6FD0F8, 1.2);
  }

  // ---------------------------------------------------------------- Sylve
  static void _bustSylve(Canvas c) {
    const moss = 0xFF34432C, bark = 0xFF4A3B2E, leaf = 0xFF2C4426, antler = 0xFFA29378, skin = 0xFFC2BCA2;
    _pBg(c, 0xFF1E2A1A, 0xFF0A100A, 0xC07A2A, 0xE0A040, 221);
    final rng = ArtRng(222);
    // antlers
    for (final sd in [-1.0, 1.0]) {
      final main = Bk.curve([50 + sd * 9, 28, 50 + sd * 18, 16, 50 + sd * 28, 8, 50 + sd * 40, -2]);
      final tines = [
        Bk.curve([50 + sd * 18, 16, 50 + sd * 17, 6, 50 + sd * 20, -4]),
        Bk.curve([50 + sd * 28, 8, 50 + sd * 30, -2, 50 + sd * 28, -8]),
        Bk.curve([50 + sd * 24, 11, 50 + sd * 34, 12, 50 + sd * 42, 8]),
        Bk.curve([50 + sd * 34, 4, 50 + sd * 44, 6, 50 + sd * 50, 2]),
      ];
      for (final p in [main, ...tines]) {
        _soft(c, p, 0x88060806, p == main ? 6 : 4, 1.6);
        Bk.line(c, p, darkC(antler, 0.55), p == main ? 4.4 : 2.8);
        Bk.line(c, p, antler, p == main ? 3.2 : 1.9);
        Bk.line(c, p, withA(lightC(antler, 0.45), 0.6), p == main ? 1.0 : 0.6);
      }
      Bk.bakeGlow(c, 50 + sd * 42, 8, 4, 0xE0A040, 0.5);
    }
    // leaf cloak shoulders
    final sh = _shouldersP(1.0);
    _m(c, sh, darkC(moss, 0.3), 46, 80, 50, hi: 0.15, inner: 3);
    _pRim(c, sh, 0xE0A040);
    for (var i = 0; i < 40; i++) {
      final x = 8 + rng.next() * 84, y = 72 + rng.next() * 30;
      final l = Bk.leaf(x, y, -math.pi / 2 + rng.signed() * 0.9, 7 + rng.next() * 4, 2.6);
      final col = mixC(leaf, rng.next() < 0.5 ? 0xFF4A5A2C : 0xFF203820, rng.next() * 0.7);
      Bk.ao(c, l, blur: 1, a: 0.4);
      _m(c, l, col, x, y - 3, 7, hi: 0.25, inner: 0.6, edge: 0.3);
    }
    for (final sd in [-1.0, 1.0]) {
      final pp = Bk.blob(50 + sd * 33, 84, 13, rng, n: 9, wobble: 0.14, sy: 0.7);
      Bk.ao(c, pp, blur: 2, a: 0.5, dy: 1.5);
      _m(c, pp, bark, 50 + sd * 31, 80, 16, hi: 0.25, inner: 1.6);
      for (var k = 0; k < 4; k++) {
        Bk.line(c, Bk.curve([50 + sd * 22, 80 + k * 2.6, 50 + sd * 32, 79 + k * 2.6, 50 + sd * 44, 82 + k * 2.6]), withA(darkC(bark, 0.7), 0.7), 0.6);
      }
      for (var k = 0; k < 5; k++) {
        Bk.solid(c, Bk.circle(50 + sd * (26 + rng.next() * 14), 76 + rng.next() * 4, 1.4 + rng.next() * 1.4), withA(0xFF56703C, 0.9));
      }
    }
    // hood back
    final hood = Bk.smooth([50, 15, 66, 20, 72, 36, 71, 56, 64, 70, 56, 66, 50, 70, 44, 66, 36, 70, 29, 56, 28, 36, 34, 20]);
    _m(c, hood, moss, 46, 34, 34, hi: 0.18, inner: 3);
    _pNeck(c, skin);
    _pFace(c, skin, glow: 0xF0A040, browCol: 0xFF3A3020, wide: 0.94);
    // dryad bark markings
    Bk.line(c, Bk.curve([38.5, 47, 41, 51, 40.5, 56]), withA(0xFF5A4A30, 0.6), 0.5);
    Bk.line(c, Bk.curve([61.5, 46, 60, 50, 60.5, 54]), withA(0xFF5A4A30, 0.5), 0.5);
    // hood front: leaves over the forehead and sides
    c.save();
    c.clipPath(_faceP());
    Bk.blurFill(c, Bk.oval(50, 28, 18, 8), 0x99080A06, 3);
    c.restore();
    for (var i = 0; i < 16; i++) {
      final a = -math.pi + 0.15 + i / 15 * (math.pi - 0.3);
      final x = 50 + math.cos(a) * 16.5, y = 40 + math.sin(a) * 18;
      final l = Bk.leaf(x, y, a + math.pi / 2 + rng.signed() * 0.4 + (math.cos(a) > 0 ? 0.6 : -0.6), 8, 2.8);
      final col = mixC(leaf, 0xFF4E6232, rng.next());
      Bk.ao(c, l, blur: 1, a: 0.45);
      _m(c, l, col, x, y, 7, hi: 0.25, inner: 0.6, edge: 0.3);
    }
    // staff with sap crystal
    Bk.line(c, Bk.curve([86, 104, 84, 74, 87, 50]), 0xFF1A120C, 3.6);
    Bk.line(c, Bk.curve([86, 104, 84, 74, 87, 50]), 0xFF3A2C20, 2.4);
    final cr = Bk.poly([87, 38, 91, 45, 87, 52, 83, 45]);
    Bk.lin(c, cr, const Offset(84, 40), const Offset(90, 52), const [0xFFFFE2A0, 0xFFE09A3C, 0xFF8A4A12]);
    _pAdd(c, 87, 45, 18, 0xC07A2A, 0.6);
    _pRim(c, hood, 0xE0A040, 1.2);
  }

  // ---------------------------------------------------------------- Umbra
  static void _bustUmbra(Canvas c) {
    const leather = 0xFF262229, cloth = 0xFF30273A, violet = 0xFF8A5AD0, steel = 0xFF9AA0AA;
    _pBg(c, 0xFF1E1628, 0xFF0A0810, 0x8A50E0, 0xB080FF, 231);
    // scarf trailing right
    final sc = Bk.smooth([56, 66, 72, 62, 88, 56, 104, 54, 104, 64, 88, 68, 72, 72, 58, 74]);
    _m(c, sc, cloth, 80, 62, 30, hi: 0.18, inner: 1.6);
    _fold(c, sc, [62, 68, 78, 64, 98, 59], cloth, 1.2);
    final sh = _shouldersP(0.92);
    Bk.lin(c, sh, const Offset(20, 70), const Offset(84, 104), [lightC(leather, 0.12), leather, darkC(leather, 0.5)]);
    Bk.inner(c, sh, 2.5, 0xFF050407, 0.55);
    _pRim(c, sh, 0xA070FF);
    for (final sd in [-1.0, 1.0]) {
      final st = Path()
        ..moveTo(50 - sd * 30, 78)
        ..quadraticBezierTo(50, 88, 50 + sd * 22, 104);
      _trim(c, st, 0xFF2E2834, 2.2);
      Bk.line(c, st, withA(violet, 0.4), 0.4);
    }
    for (var k = 0; k < 3; k++) {
      final pp = Bk.oval(20.0 + k * 3, 82 + k * 4.5, 15.0 - k * 2, 9.0 - k);
      Bk.ao(c, pp, blur: 1.5, a: 0.5, dy: 1);
      _m(c, pp, mixC(leather, cloth, 0.3), 22, 80, 16, hi: 0.25, inner: 1.2);
    }
    final hood = Bk.smooth([50, 6, 60, 16, 69, 30, 71, 50, 66, 66, 58, 72, 50, 74, 42, 72, 34, 66, 29, 50, 31, 30, 40, 16]);
    Bk.ao(c, hood, blur: 3, a: 0.6, dy: 2);
    _m(c, hood, cloth, 44, 30, 40, hi: 0.2, inner: 3);
    _fold(c, hood, [42, 14, 36, 30, 34, 52], cloth, 1.4);
    _fold(c, hood, [58, 14, 64, 30, 66, 52], cloth, 1.4);
    final open = Bk.smooth([50, 27, 59, 31, 62, 44, 59, 58, 50, 63, 41, 58, 38, 44, 41, 31]);
    Bk.solid(c, open, 0xFF07060A);
    c.save();
    c.clipPath(open);
    Bk.blurFill(c, Bk.oval(47, 46, 5, 8), withA(0xFF5A4A50, 0.5), 3);
    // cloth mask over the lower face
    final mask = Bk.smooth([36, 49, 50, 46, 64, 49, 64, 66, 36, 66]);
    _m(c, mask, 0xFF2A2234, 48, 54, 16, hi: 0.25, inner: 1.2);
    _fold(c, mask, [40, 52, 50, 50.5, 60, 52], 0xFF2A2234, 0.9);
    _fold(c, mask, [41, 57, 50, 55.5, 59, 57], 0xFF2A2234, 0.9);
    c.restore();
    for (var i = 0; i < 2; i++) {
      final ex = i == 0 ? 45.0 : 55.0;
      Bk.bakeGlow(c, ex, 42.5, 6, 0x9A6AFF, 0.8);
      final e = Path()
        ..moveTo(ex - 3, 42.8)
        ..quadraticBezierTo(ex, 41, ex + 3, 42.4)
        ..quadraticBezierTo(ex, 43.6, ex - 3, 42.8)
        ..close();
      Bk.solid(c, e, 0xFFE8D8FF);
    }
    Bk.rim(c, open, 0, 0, withA(0xFF000000, 0.6), 2, 1.2);
    // reversed blade crossing low-left
    final blade = Path()
      ..moveTo(30, 102)
      ..cubicTo(26, 86, 22, 74, 10, 62)
      ..cubicTo(20, 70, 30, 82, 34, 100)
      ..close();
    Bk.ao(c, blade, blur: 1.5, a: 0.5, dx: 1, dy: 1);
    Bk.lin(c, blade, const Offset(30, 100), const Offset(12, 64), [darkC(steel, 0.4), steel, lightC(steel, 0.4)]);
    Bk.line(c, Bk.curve([33, 100, 27, 80, 11, 63]), withA(violet, 0.7), 0.6);
    Bk.line(c, Bk.curve([29.5, 101, 24, 84, 10.5, 62.5]), withA(0xFFFFFFFF, 0.7), 0.4);
    _pRim(c, hood, 0xA070FF, 1.3);
  }

  // ---------------------------------------------------------------- Brann
  static void _bustBrann(Canvas c) {
    const bronze = 0xFF8A6838, steel = 0xFF656B73, fur = 0xFF4E4438, horn = 0xFF9A8C74, skin = 0xFFC48E70, beard = 0xFF7A4C34;
    _pBg(c, 0xFF14262A, 0xFF070C0E, 0x2FC8B8, 0x5CE0D0, 241);
    final rng = ArtRng(242);
    // hammer over the right shoulder
    c.save();
    c.translate(84, 30);
    c.rotate(0.5);
    Bk.line(c, Bk.curve([0, 80, 0, 40, 0, 0]), 0xFF140E0A, 5);
    Bk.line(c, Bk.curve([0, 80, 0, 40, 0, 0]), 0xFF3A2A1E, 3.6);
    final hh = Path()..addRRect(RRect.fromLTRBR(-16, -14, 16, 6, const Radius.circular(2.5)));
    Bk.ao(c, hh, blur: 2.5, a: 0.6, dy: 2);
    _metal(c, hh, steel, -4, -6, 20, spec: 0.3);
    for (final sd in [-1.0, 1.0]) {
      final face = Path()..addRect(Rect.fromLTRB(sd < 0 ? -16 : 11, -14, sd < 0 ? -11 : 16, 6));
      _m(c, face, bronze, sd * 13, -4, 8, hi: 0.3, inner: 0.8);
    }
    _runeGlyph(c, 0, -4, 4);
    _pAdd(c, 0, -4, 14, 0x2FC8B8, 0.5);
    c.restore();
    // massive shoulders
    final sh = _shouldersP(1.2);
    Bk.lin(c, sh, const Offset(20, 70), const Offset(84, 104), [lightC(steel, 0.15), steel, darkC(steel, 0.6)]);
    Bk.inner(c, sh, 3, darkC(steel, 0.9), 0.55);
    _pRim(c, sh, 0x3FE8D8);
    for (final sd in [-1.0, 1.0]) {
      final pp = Bk.oval(50 + sd * 34, 86, 22, 15);
      Bk.ao(c, pp, blur: 2.5, a: 0.6, dy: 2);
      _metal(c, pp, bronze, 50 + sd * 30, 80, 24, spec: 0.4);
      for (final k in [0.72, 0.45]) {
        Bk.line(c, Bk.oval(50 + sd * 34, 86, 22 * k, 15 * k), withA(darkC(bronze, 0.75), 0.7), 0.9);
      }
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4 + 0.2;
        Bk.rivet(c, 50 + sd * 34 + math.cos(a) * 19, 86 + math.sin(a) * 12.5, 1.0, steel);
      }
      _runeGlyph(c, 50 + sd * 34, 86, 4.5);
      _pAdd(c, 50 + sd * 34, 86, 10, 0x2FC8B8, 0.35);
    }
    // fur collar
    final collar = Bk.blob(50, 70, 18, rng, n: 18, wobble: 0.12, sy: 0.5);
    _m(c, collar, fur, 48, 66, 20, hi: 0.25, inner: 1.8);
    for (var i = 0; i < 70; i++) {
      final x = 33 + rng.next() * 34, y = 64 + rng.next() * 12;
      Bk.seg(c, x, y, x + rng.signed() * 1.5, y + 2.4, withA(rng.next() < 0.5 ? lightC(fur, 0.3) : darkC(fur, 0.5), 0.55), 0.5);
    }
    _pNeck(c, skin);
    _pFace(c, skin, iris: 0xFF3A4A4A, browCol: 0xFF4A2A1A, wide: 1.14);
    // big forked beard
    final bd = Bk.smooth([37, 46, 40, 56, 44, 64, 45, 80, 43, 96, 48, 86, 50, 78, 52, 86, 57, 96, 55, 80, 56, 64, 60, 56, 63, 46, 58, 52, 50, 55, 42, 52]);
    Bk.ao(c, bd, blur: 2, a: 0.55, dy: 1.5);
    _m(c, bd, beard, 47, 58, 26, hi: 0.3, inner: 1.6);
    for (var i = 0; i < 26; i++) {
      final x = 39 + rng.next() * 22;
      Bk.line(c, Bk.curve([x, 50 + rng.next() * 6, x + rng.signed() * 2, 68, x < 50 ? 45 + rng.signed() : 55 + rng.signed(), 88]),
          withA(i.isEven ? lightC(beard, 0.4) : darkC(beard, 0.5), 0.5), 0.45);
    }
    for (final bx in [45.0, 55.0]) {
      for (final by in [80.0, 88.0]) {
        Bk.solid(c, Bk.oval(bx + (by - 80) * (bx < 50 ? -0.2 : 0.2), by, 2.2, 1.4), 0xFF9AA0A6);
        Bk.seg(c, bx - 1.6, by - 0.4, bx + 1.6, by - 0.4, withA(0xFFFFFFFF, 0.5), 0.4);
      }
    }
    // moustache
    for (final sd in [-1.0, 1.0]) {
      Bk.line(c, Bk.curve([50, 54.5, 50 + sd * 6, 55.5, 50 + sd * 10, 60]), darkC(beard, 0.3), 2.2);
      Bk.line(c, Bk.curve([50, 54, 50 + sd * 6, 55, 50 + sd * 9.5, 59]), lightC(beard, 0.2), 0.8);
    }
    // horned half-helm with nasal
    for (final sd in [-1.0, 1.0]) {
      final hp = Path()
        ..moveTo(50 + sd * 14, 32)
        ..cubicTo(50 + sd * 26, 30, 50 + sd * 38, 22, 50 + sd * 42, 4)
        ..cubicTo(50 + sd * 34, 16, 50 + sd * 26, 22, 50 + sd * 15, 25)
        ..close();
      Bk.ao(c, hp, blur: 1.6, a: 0.5);
      Bk.lin(c, hp, Offset(50 + sd * 14, 30), Offset(50 + sd * 42, 4), [darkC(horn, 0.45), horn, lightC(horn, 0.35)]);
      for (var i = 1; i < 6; i++) {
        final k = i / 6;
        final x = 50 + sd * (15 + k * 25), y = 30 - k * 22;
        Bk.seg(c, x - sd * 1.5, y - 2, x + sd * 1.5, y + 2, withA(darkC(horn, 0.7), 0.6), 0.5);
      }
      Bk.edge(c, hp, withA(darkC(horn, 0.85), 0.8), 0.5);
    }
    final helm = Path()
      ..moveTo(34, 40)
      ..cubicTo(33, 22, 42, 15, 50, 15)
      ..cubicTo(58, 15, 67, 22, 66, 40)
      ..quadraticBezierTo(50, 36, 34, 40)
      ..close();
    Bk.ao(c, helm, blur: 2, a: 0.6, dy: 1.5);
    Bk.lin(c, helm, const Offset(38, 18), const Offset(64, 40), [lightC(steel, 0.35), steel, darkC(steel, 0.5)]);
    Bk.inner(c, helm, 1.6, darkC(steel, 0.9), 0.5);
    Bk.spec(c, 44, 22, 5, 3, 0.5);
    final bandH = Path()
      ..moveTo(34, 40)
      ..quadraticBezierTo(50, 35, 66, 40)
      ..lineTo(66, 35.5)
      ..quadraticBezierTo(50, 31, 34, 35.5)
      ..close();
    _m(c, bandH, bronze, 50, 34, 16, hi: 0.35, inner: 0.6);
    final nasal = Path()..addRRect(RRect.fromLTRBR(48.3, 34, 51.7, 50, const Radius.circular(1.2)));
    _metal(c, nasal, steel, 50, 40, 6, spec: 0.2);
    _pRim(c, helm, 0x3FE8D8, 1.2);
    _pRim(c, bd, 0x3FE8D8, 1.0);
  }

  // ---------------------------------------------------------------- Kael
  static void _bustKael(Canvas c) {
    const cloak = 0xFF1E3638, leather = 0xFF44372A, silver = 0xFFA8B0BA, skin = 0xFFC9A68A;
    _pBg(c, 0xFF12262A, 0xFF060B0C, 0x9FD8FF, 0xDFF4FF, 251);
    final rng = ArtRng(252);
    // quiver behind right shoulder
    c.save();
    c.translate(74, 60);
    c.rotate(0.38);
    final q = Path()..addRRect(RRect.fromLTRBR(-6, -26, 6, 40, const Radius.circular(4)));
    _m(c, q, 0xFF4E3826, 0, 0, 20, hi: 0.25, inner: 1.2);
    for (var i = 0; i < 5; i++) {
      final x = -4 + i * 2.0;
      Bk.seg(c, x, -26, x + (i - 2) * 0.6, -36, 0xFF5A4A3A, 0.7);
      final f = Bk.leaf(x + (i - 2) * 0.5, -33, -math.pi / 2 + (i - 2) * 0.1, 7, 1.4);
      Bk.solid(c, f, i.isEven ? 0xFFC8D0D4 : 0xFF6AA8B0);
    }
    _pAdd(c, 0, -27, 10, 0x9FD8FF, 0.5);
    c.restore();
    // bow limb crossing at the left
    final limb = Bk.curve([18, 104, 12, 80, 14, 50, 22, 24, 16, 4]);
    _soft(c, limb, 0x88060808, 5, 1.5);
    Bk.line(c, limb, darkC(silver, 0.6), 3.6);
    Bk.line(c, limb, silver, 2.6);
    Bk.line(c, limb, withA(0xFFF0F6FA, 0.55), 0.7);
    Bk.line(c, Bk.curve([13.5, 90, 12, 70, 15, 50]), withA(0xFF9FE0F0, 0.6), 0.5);
    Bk.seg(c, 16, 4, 18.5, 104, withA(0xFFD8E0E8, 0.55), 0.4);
    final sh = _shouldersP(0.98);
    Bk.lin(c, sh, const Offset(20, 70), const Offset(84, 104), [lightC(leather, 0.1), leather, darkC(leather, 0.55)]);
    Bk.inner(c, sh, 2.5, 0xFF060504, 0.55);
    _pRim(c, sh, 0x9FD8FF);
    _trim(
        c,
        Path()
          ..moveTo(26, 76)
          ..quadraticBezierTo(46, 86, 60, 104),
        0xFF2A2018,
        2.6);
    // feathered mantle
    for (var i = 0; i < 26; i++) {
      final sd = i.isEven ? -1.0 : 1.0;
      final x = 50 + sd * (12 + rng.next() * 30), y = 68 + rng.next() * 12;
      final a = math.pi / 2 + sd * (0.5 + rng.next() * 0.6);
      final l = Bk.leaf(x, y, a, 10 + rng.next() * 4, 2.6);
      Bk.ao(c, l, blur: 1, a: 0.45);
      Bk.lin(c, l, Offset(x, y), Offset(x + math.cos(a) * 12, y + math.sin(a) * 12), const [0xFF3A3632, 0xFF4E4A44, 0xFF2E6A6C]);
      Bk.seg(c, x, y, x + math.cos(a) * 10, y + math.sin(a) * 10, withA(0xFFB0B4B0, 0.35), 0.35);
    }
    // hood
    final hood = Bk.smooth([50, 15, 65, 20, 71, 36, 70, 56, 64, 70, 56, 66, 50, 70, 44, 66, 36, 70, 30, 56, 29, 36, 35, 20]);
    _m(c, hood, cloak, 46, 34, 34, hi: 0.2, inner: 3);
    _fold(c, hood, [38, 22, 33, 40, 34, 60], cloak, 1.3);
    _fold(c, hood, [62, 22, 67, 40, 66, 60], cloak, 1.3);
    _pNeck(c, skin);
    _pFace(c, skin, iris: 0xFF3A7A7A, browCol: 0xFF2A2018);
    Bk.line(c, Bk.curve([58.5, 47, 60, 50, 59.5, 53]), withA(0xFF8A5A4A, 0.6), 0.5);
    c.save();
    c.clipPath(_faceP());
    Bk.blurFill(c, Bk.oval(50, 26, 18, 6), 0x99080A0A, 3);
    c.restore();
    final rim = Bk.smooth([50, 19, 62, 23, 66.5, 34, 64.5, 30, 50, 24.5, 35.5, 30, 33.5, 34, 38, 23]);
    _m(c, rim, darkC(cloak, 0.2), 50, 24, 16, hi: 0.2, inner: 0.8);
    _pRim(c, hood, 0x9FD8FF, 1.2);
    _pAdd(c, 62, 30, 8, 0xE8C060, 0.12);
  }

  // ---------------------------------------------------------------- Vesper
  static void _bustVesper(Canvas c) {
    const ash = 0xFF4A4550, smoke = 0xFF2A2630, mask = 0xFFE6E0D8, rose = 0xFFF08CC0, hair = 0xFFA49EAA;
    _pBg(c, 0xFF2A2230, 0xFF0C0A10, 0xE05A9A, 0xF08CC0, 261);
    final rng = ArtRng(262);
    // ponytail behind, falling to the right shoulder
    final pt = Bk.smooth([58, 26, 70, 32, 76, 48, 80, 68, 76, 88, 70, 72, 66, 52, 60, 38]);
    _m(c, pt, hair, 68, 50, 30, hi: 0.3, inner: 1.6);
    for (var i = 0; i < 10; i++) {
      Bk.line(c, Bk.curve([60 + i * 0.8, 30, 70 + i * 0.5, 50, 74 + i * 0.2, 80]), withA(i.isEven ? lightC(hair, 0.4) : darkC(hair, 0.4), 0.45), 0.4);
    }
    final sh = _shouldersP(0.9);
    Bk.lin(c, sh, const Offset(20, 70), const Offset(84, 104), [lightC(ash, 0.12), ash, darkC(ash, 0.55)]);
    Bk.inner(c, sh, 2.5, 0xFF060508, 0.55);
    _pRim(c, sh, 0xE05A9A);
    for (var i = 0; i < 3; i++) {
      Bk.line(c, Bk.curve([30.0 + i * 4, 104, 36.0 + i * 4, 86, 42.0 + i * 2, 74]), withA(rose, 0.3), 0.5);
      Bk.line(c, Bk.curve([70.0 - i * 4, 104, 64.0 - i * 4, 86, 58.0 - i * 2, 74]), withA(rose, 0.3), 0.5);
    }
    _pNeck(c, 0xFFD8D0CC);
    // high coat collar
    for (final sd in [-1.0, 1.0]) {
      final col = Bk.poly([50 + sd * 6, 62, 50 + sd * 18, 54, 50 + sd * 22, 72, 50 + sd * 9, 78]);
      _m(c, col, smoke, 50 + sd * 14, 62, 14, hi: 0.22, inner: 1.2);
      Bk.rim(c, col, 0, 0, withA(rose, 0.55), 0.6, 0);
    }
    // porcelain mask
    final f = _faceP();
    Bk.ao(c, f, blur: 2.5, a: 0.55, dx: 1, dy: 1.5);
    Bk.lin(c, f, const Offset(38, 28), const Offset(64, 62), [lightC(mask, 0.3), mask, darkC(mask, 0.35)], const [0, 0.45, 1]);
    c.save();
    c.clipPath(f);
    Bk.blurFill(c, Bk.oval(63, 46, 5, 15), withA(darkC(mask, 0.5), 0.45), 4);
    Bk.spec(c, 43, 36, 6, 4, 0.55);
    c.restore();
    for (var i = 0; i < 2; i++) {
      final ex = i == 0 ? 44.0 : 56.0, k = i == 0 ? 1.0 : 0.82;
      final e = Path()
        ..moveTo(ex - 4 * k, 43.4)
        ..quadraticBezierTo(ex, 40.2, ex + 4 * k, 42.6)
        ..quadraticBezierTo(ex, 45, ex - 4 * k, 43.4)
        ..close();
      Bk.solid(c, e, 0xFF0E0A10);
      Bk.bakeGlow(c, ex, 42.8, 4, 0xE05A9A, 0.7);
      Bk.solid(c, Bk.circle(ex + 0.3, 42.8, 0.6), 0xFFFFD0E8);
    }
    Bk.line(c, Bk.curve([46, 46, 45, 51, 46.5, 54]), withA(rose, 0.8), 0.7);
    Bk.solid(c, Bk.oval(56.5, 48.5, 0.8, 1.4), withA(rose, 0.8));
    Bk.line(c, Bk.curve([46.5, 58, 49.5, 58.8, 52.5, 57.8]), withA(rose, 0.6), 0.6);
    Bk.line(c, Bk.curve([52, 25, 54.5, 30, 53, 34, 56, 38]), withA(0xFF6A5A64, 0.7), 0.45);
    Bk.edge(c, f, withA(0xFF2A2430, 0.6), 0.5);
    // side-swept bangs
    final bangs = Bk.smooth([36, 34, 38, 22, 50, 17, 63, 21, 66, 30, 60, 27, 52, 30, 44, 34, 40, 42]);
    Bk.ao(c, bangs, blur: 1.6, a: 0.55, dy: 1.5);
    _m(c, bangs, hair, 48, 22, 20, hi: 0.35, inner: 1.2);
    for (var i = 0; i < 12; i++) {
      Bk.line(c, Bk.curve([62 - i * 2.0, 20, 54 - i * 1.6, 26, 44 - i * 0.6, 36]), withA(i.isEven ? lightC(hair, 0.4) : darkC(hair, 0.4), 0.45), 0.35);
    }
    Bk.bakeGlow(c, 62, 24, 4, 0xE05A9A, 0.6);
    Bk.solid(c, Bk.circle(62, 24, 1.4), rose);
    // glass dagger
    final bl = Bk.poly([82, 100, 84, 64, 85.6, 40, 87.2, 64, 88, 100]);
    Bk.lin(c, Bk.poly([84.6, 66, 85.6, 40, 86.6, 66]), const Offset(85, 66), const Offset(85, 40), const [0xB0D8E4EE, 0xD0F0F6FA]);
    Bk.line(c, Bk.curve([85.4, 64, 85.6, 50, 85.6, 41]), withA(0xFFFFFFFF, 0.8), 0.4);
    Bk.line(c, Bk.curve([86.2, 64, 86, 52, 85.8, 44]), withA(rose, 0.6), 0.35);
    Bk.seg(c, 80.5, 67, 90.5, 67, 0xFF8A8692, 1.4);
    Bk.edge(c, bl, withA(0xFF3A3640, 0.0), 0.1);
    _pAdd(c, 85.6, 42, 7, 0xF8C8E0, 0.5);
    for (var i = 0; i < 8; i++) {
      Bk.blurFill(c, Bk.circle(rng.next() * 100, 88 + rng.next() * 14, 5 + rng.next() * 6), withA(0xFF3A3540, 0.35), 3);
    }
    _pRim(c, f, 0xE05A9A, 1.1);
  }

  // ================================================================ cache
  static _HS _sprites(int i) {
    final cached = _cache[i];
    if (cached != null) return cached;
    final hs = switch (i) {
      0 => _bakePyra(),
      1 => _bakeGlacius(),
      2 => _bakeSylve(),
      3 => _bakeUmbra(),
      4 => _bakeBrann(),
      5 => _bakeKael(),
      _ => _bakeVesper(),
    };
    _cache[i] = hs;
    return hs;
  }

  /// Bakes every hero sprite now (optional; otherwise done lazily on first draw).
  static void warmUp() {
    for (var i = 0; i < _arts; i++) {
      final l = HeroLooks.of(i);
      if (l != null) {
        HeroRig.warmUp(l);
      } else {
        _sprites(i);
      }
    }
    _beast ??= _bakeBeast();
    _vinesSprite();
    _iceSprite();
    _markSigil();
    _silenceSigil();
    _eyeSprite();
    _runeSprite();
  }

  // ================================================================ ground / statuses
  static final Map<int, Paint> _under = {};

  /// Team colours of the ground ring (1 self, 2 ally, 3 enemy).
  static int ringColor(int ring) =>
      ring == 1 ? 0xFFF0DCA8 : (ring == 2 ? 0xFF4DB3FF : (TeamColors.enemy.value & 0xFFFFFFFF));

  static void _ring(Canvas c, double x, double y, int ring, double aim, double t, double sc, {bool mirror = false}) {
    final col = ringColor(ring);
    final r = 25.0 * math.max(1.0, sc);
    // Team underglow: who is who at a glance. An enemy playing one of my
    // team's heroes (mirror) gets a much stronger, wider one.
    final under = _under.putIfAbsent(
        mirror ? col & 0xFFFFFF : col,
        () => Paint()
          ..shader = rg(Offset.zero, 1, [
            Color(withA(col, mirror ? 0.72 : (ring == 1 ? 0.30 : 0.42))),
            Color(withA(col, mirror ? 0.46 : (ring == 1 ? 0.16 : 0.24))),
            Color(withA(col, 0)),
          ], const [
            0,
            0.62,
            1
          ]));
    c.save();
    c.translate(x, y + 3);
    c.scale(r * (mirror ? 1.85 : 1.55), r * (mirror ? 1.35 : 1.05));
    c.drawCircle(Offset.zero, 1, under);
    c.restore();
    _s
      ..strokeWidth = mirror ? 7.0 : 4.0
      ..color = Color(withA(col, mirror ? 0.3 : 0.14));
    c.drawCircle(Offset(x, y), r, _s);
    _s
      ..strokeWidth = ring == 1 ? 1.4 : (mirror ? 3.2 : 2.2)
      ..color = Color(withA(col, ring == 1 ? 0.65 : (mirror ? 0.95 : 0.85)));
    c.drawCircle(Offset(x, y), r, _s);
    if (mirror) {
      // slow outward pulse: reads as "hostile" even when the hero matches
      final p = (t * 0.9) % 1.0;
      _s
        ..strokeWidth = 2
        ..color = Color(withA(col, 0.55 * (1 - p)));
      c.drawCircle(Offset(x, y), r + 4 + 12 * p, _s);
    }
    if (ring == 1) {
      final ch = _chevron ??= Path()
        ..moveTo(0, -4)
        ..lineTo(5, 0)
        ..lineTo(0, 4)
        ..lineTo(1.6, 0)
        ..close();
      c.save();
      c.translate(x, y);
      c.rotate(aim);
      c.translate(r + 9 + math.sin(t * 4) * 0.6, 0);
      _f.color = Color(withA(col, 0.8));
      c.drawPath(ch, _f);
      c.restore();
    }
  }

  static void _downedCircle(Canvas c, double x, double y, double t) {
    final p = 0.5 + 0.5 * math.sin(t * 5);
    _f.color = Color.fromRGBO(120, 14, 20, 0.14 + p * 0.08);
    c.drawCircle(Offset(x, y), 36, _f);
    _s
      ..strokeWidth = 1.2
      ..color = Color.fromRGBO(220, 60, 60, 0.4 + p * 0.3);
    c.drawCircle(Offset(x, y), 36 + p * 2, _s);
    Fx.glow(c, x, y, 46, 0xA01818, 0.18 + p * 0.1);
  }

  static void _reviveArc(Canvas c, double x, double y, double prog, double t) {
    _s
      ..strokeWidth = 3.4
      ..color = const Color(0x8805070A);
    c.drawCircle(Offset(x, y), 42, _s);
    if (prog > 0) {
      _addS
        ..strokeWidth = 2
        ..color = const Color(0xFF7CE0A0);
      c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: 42), -_pi / 2, _pi * 2 * prog.clamp(0.0, 1.0), false, _addS);
      final a = -_pi / 2 + _pi * 2 * prog.clamp(0.0, 1.0);
      Fx.glow(c, x + math.cos(a) * 42, y + math.sin(a) * 42, 8, 0x7CE0A0, 0.7);
    }
  }

  static void _buffAura(Canvas c, double x, double y, int ai, HeroDef h, double t, bool beast) {
    final big = ai == 2 ? 1.2 : (ai == 4 ? 1.15 : 1.0);
    final p = 0.5 + 0.5 * math.sin(t * 4);
    Fx.glow(c, x, y, (44 + p * 5) * big * (beast ? 1.15 : 1), h.glowColor, 0.28);
    _addS
      ..strokeWidth = 1.1
      ..color = Color(withA(h.glowColor, 0.3 + p * 0.25));
    final rr = (35 + p * 2) * big;
    for (var i = 0; i < 4; i++) {
      final a = t * 1.2 + i * _pi / 2;
      c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: rr), a, 0.9, false, _addS);
    }
  }

  /// Morga's Garde enchaînée: two chain rings circling her, ember links.
  static void _chainGuard(Canvas c, double x, double y, double t) {
    for (var ring = 0; ring < 2; ring++) {
      final r = 34.0 + ring * 6;
      final n = 16 + ring * 4;
      for (var i = 0; i < n; i++) {
        final a = (ring.isEven ? t : -t) * 1.4 + i * _pi * 2 / n;
        final lx = x + math.cos(a) * r, ly = y + math.sin(a) * r * 0.92;
        c.save();
        c.translate(lx, ly);
        c.rotate(a + _pi / 2);
        _s
          ..strokeWidth = 1.6
          ..color = const Color(0xE0140C0C);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: i.isEven ? 6 : 4, height: i.isEven ? 3 : 4), _s);
        _s
          ..strokeWidth = 0.9
          ..color = Color(i % 4 == 0 ? 0xFFFF8A3A : 0xFF9A8A80);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: i.isEven ? 6 : 4, height: i.isEven ? 3 : 4), _s);
        c.restore();
        if (i % 4 == 0) Fx.glow(c, lx, ly, 4, 0xFF7A2A, 0.45);
      }
    }
  }

  /// Vhar's Pacte: pulsing blood aura, droplets rising, red rim.
  static void _bloodPact(Canvas c, double x, double y, double t) {
    final p = 0.5 + 0.5 * math.sin(t * 7);
    Fx.glow(c, x, y, 40 + p * 8, 0xFF2A1A, 0.3 + 0.15 * p);
    for (var i = 0; i < 6; i++) {
      final u = (t * 0.9 + i / 6) % 1.0;
      final a = i * 1.05 + 0.3;
      final px = x + math.cos(a) * (18 + u * 8), py = y + math.sin(a) * (18 + u * 8) - u * 18;
      _f.color = Color.fromRGBO(176, 32, 42, math.sin(u * _pi) * 0.9);
      c.drawOval(Rect.fromCenter(center: Offset(px, py), width: 3.2, height: 4.4), _f);
      Fx.glow(c, px, py, 4, 0xFF3A2A, 0.4 * math.sin(u * _pi));
    }
  }

  /// Vhar's Refus de mourir: blazing red-gold aura + spinning death rune ring.
  static void _undying(Canvas c, double x, double y, double t) {
    final p = 0.5 + 0.5 * math.sin(t * 10);
    Fx.glow(c, x, y, 52 + p * 6, 0xFF3A1A, 0.35 + 0.2 * p);
    Fx.glow(c, x, y, 26, 0xFFD27A, 0.18 + 0.1 * p);
    _addS
      ..strokeWidth = 2
      ..color = Color.fromRGBO(255, 90, 50, 0.6 + 0.3 * p);
    c.drawCircle(Offset(x, y), 38, _addS);
    for (var i = 0; i < 6; i++) {
      final a = t * 2.2 + i * _pi / 3;
      final rx = x + math.cos(a) * 38, ry = y + math.sin(a) * 38;
      Fx.flare(c, rx, ry, 6, 0xFFB060, 0.8, a);
    }
    _addS
      ..strokeWidth = 1.2
      ..color = Color.fromRGBO(255, 220, 150, 0.4 + 0.3 * p);
    c.drawArc(Rect.fromCircle(center: Offset(x, y - 2), radius: 30), t * -3, 2.2, false, _addS);
    c.drawArc(Rect.fromCircle(center: Offset(x, y - 2), radius: 30), t * -3 + _pi, 2.2, false, _addS);
  }

  static void _leafOrbit(Canvas c, double x, double y, double t, bool beast) {
    final r = beast ? 46.0 : 40.0;
    for (var i = 0; i < 5; i++) {
      final a = t * 1.6 + i * _pi * 2 / 5;
      final lx = x + math.cos(a) * r, ly = y + math.sin(a) * r * 0.92;
      c.save();
      c.translate(lx, ly);
      c.rotate(a + _pi / 2 + math.sin(t * 3 + i) * 0.3);
      _f.color = Color(i.isEven ? 0xFF4E6A34 : 0xFF3A5A2C);
      c.drawOval(const Rect.fromLTRB(-4.2, -1.5, 4.2, 1.5), _f);
      _f.color = const Color(0x66C8D890);
      c.drawRect(const Rect.fromLTRB(-3.6, -0.2, 3.6, 0.2), _f);
      c.restore();
      Fx.glow(c, lx, ly, 6, 0xC09A40, 0.3);
    }
  }

  static void _dashGhosts(Canvas c, double x, double y, HeroVisual v, HeroDef h) {
    final ca = math.cos(v.aim), sa = math.sin(v.aim);
    for (var i = 1; i <= 3; i++) {
      final d = i * 14.0;
      Fx.glowOval(c, x - ca * d, y - sa * d, 22 - i * 3, 22 - i * 3, h.glowColor, 0.24 - i * 0.05);
    }
    _addS
      ..strokeWidth = 1.1
      ..color = Color(withA(h.glowColor, 0.45));
    for (final o in [-16.0, 0.0, 16.0]) {
      final px = x - sa * o, py = y + ca * o;
      c.drawLine(Offset(px - ca * 28, py - sa * 28), Offset(px - ca * 64, py - sa * 64), _addS);
    }
  }

  static void _chill(Canvas c, double x, double y, int n, double t) {
    final k = n.clamp(1, 3);
    final s = _frostRim ??= _bakeFrostRim();
    _sp.color = Color.fromRGBO(255, 255, 255, 0.3 + k * 0.18);
    s.drawAt(c, x, y, _sp);
    _sp.color = const Color(0xFFFFFFFF);
    for (var i = 0; i < k; i++) {
      final a = -_pi / 2 + (i - (k - 1) / 2) * 0.7;
      _crystalMote(c, x + math.cos(a) * 28, y + math.sin(a) * 28, 3.6, a);
    }
  }

  static Sprite _bakeFrostRim() => Sprite.bake(const Rect.fromLTRB(-40, -40, 40, 40), (c) {
        final rng = ArtRng(91);
        for (var i = 0; i < 22; i++) {
          final a = i / 22 * _pi * 2;
          final r = 28 + rng.next() * 3;
          final l = 3 + rng.next() * 5;
          Bk.seg(c, math.cos(a) * r, math.sin(a) * r, math.cos(a + 0.1) * (r + l), math.sin(a + 0.1) * (r + l), 0xAADDF4FF, 0.8);
          Bk.seg(c, math.cos(a) * r, math.sin(a) * r, math.cos(a - 0.08) * (r + l * 0.6),
              math.sin(a - 0.08) * (r + l * 0.6), 0x77A8DCF0, 0.6);
        }
        Bk.line(c, Bk.circle(0, 0, 29), 0x447FC8E8, 2);
      }, res: 2.5);

  static void _burn(Canvas c, double x, double y, int n, double t) {
    final k = n.clamp(1, 3);
    final fp = _flamePath ??= Path()
      ..moveTo(0, -1)
      ..cubicTo(0.45, -0.4, 0.55, 0.15, 0.4, 0.45)
      ..cubicTo(0.25, 0.8, -0.25, 0.8, -0.4, 0.45)
      ..cubicTo(-0.55, 0.15, -0.3, -0.2, 0, -1)
      ..close();
    const spots = [
      [13.0, -9.0],
      [-11.0, 12.0],
      [-4.0, -17.0],
    ];
    _f.blendMode = BlendMode.plus;
    for (var i = 0; i < k; i++) {
      final px = x + spots[i][0], py = y + spots[i][1];
      final fl = 1 + math.sin(t * 15 + i * 2.1) * 0.15;
      Fx.glow(c, px, py, 12 * fl, 0xB8380E, 0.55);
      c.save();
      c.translate(px, py);
      c.scale(5 * fl, 8 * fl);
      _f.color = const Color(0xAAC0400E);
      c.drawPath(fp, _f);
      c.scale(0.58, 0.62);
      c.translate(0, 0.3);
      _f.color = const Color(0xCCFFC070);
      c.drawPath(fp, _f);
      c.restore();
      final e = (t * 1.3 + i * 0.37) % 1.0;
      Fx.glow(c, px + math.sin(t * 5 + i) * 3, py - 6 - e * 12, 1.4, 0xFF9A40, 1 - e);
    }
    _f.blendMode = BlendMode.srcOver;
    if (k >= 3) {
      _addS
        ..strokeWidth = 1.2
        ..color = Color.fromRGBO(255, 110, 40, 0.35 + 0.2 * math.sin(t * 12));
      c.drawCircle(Offset(x, y), 30, _addS);
    }
  }

  static void _slowMotes(Canvas c, double x, double y, double t) {
    for (var i = 0; i < 4; i++) {
      final a = t * 1.2 + i * _pi / 2;
      final r = 30 + math.sin(t * 2 + i) * 3;
      _crystalMote(c, x + math.cos(a) * r, y + math.sin(a) * r * 0.9, 2.6, a * 2);
    }
  }

  static Sprite _vinesSprite() => _vines ??= Sprite.bake(const Rect.fromLTRB(-42, -42, 42, 42), (c) {
        final rng = ArtRng(5);
        for (var i = 0; i < 8; i++) {
          final a0 = i / 8 * _pi * 2 + rng.next() * 0.4;
          final r0 = 22 + rng.next() * 5;
          final p = Path()
            ..moveTo(math.cos(a0) * (r0 + 10), math.sin(a0) * (r0 + 10))
            ..quadraticBezierTo(math.cos(a0 + 0.3) * (r0 - 6), math.sin(a0 + 0.3) * (r0 - 6), math.cos(a0 + 0.75) * r0,
                math.sin(a0 + 0.75) * r0)
            ..quadraticBezierTo(math.cos(a0 + 1.0) * (r0 + 6), math.sin(a0 + 1.0) * (r0 + 6),
                math.cos(a0 + 1.15) * (r0 - 2), math.sin(a0 + 1.15) * (r0 - 2));
          _soft(c, p, 0x99050604, 5, 1.6);
          Bk.line(c, p, 0xFF1E1812, 3.6);
          Bk.line(c, p, 0xFF3E3022, 2.4);
          Bk.line(c, p, 0x66806A4A, 0.6);
          for (var k = 0; k < 3; k++) {
            final ta = a0 + 0.15 + k * 0.35;
            final tx = math.cos(ta) * (r0 + 0.5), ty = math.sin(ta) * (r0 + 0.5);
            Bk.seg(c, tx, ty, tx + math.cos(ta + 0.6) * 3.2, ty + math.sin(ta + 0.6) * 3.2, 0xFFB8A888, 0.6);
          }
          if (i.isEven) {
            final la = a0 + 0.5;
            Bk.bakeGlow(c, math.cos(la) * r0, math.sin(la) * r0, 3, 0xE0A040, 0.5);
          }
        }
      }, res: 2.5);

  static void _rooted(Canvas c, double x, double y, double t) {
    _sp.color = const Color(0xFFFFFFFF);
    final s = _vinesSprite();
    c.save();
    c.translate(x, y);
    c.scale(1 + math.sin(t * 6) * 0.012);
    s.draw(c, _sp);
    c.restore();
  }

  static Sprite _iceSprite() => _ice ??= Sprite.bake(const Rect.fromLTRB(-46, -46, 46, 46), (c) {
        final pts = <double>[];
        final rng = ArtRng(3);
        for (var i = 0; i < 11; i++) {
          final a = i / 11 * _pi * 2 + rng.next() * 0.22;
          final r = 33 + rng.next() * 7;
          pts
            ..add(math.cos(a) * r)
            ..add(math.sin(a) * r);
        }
        final block = Bk.poly(pts);
        Bk.lin(c, block, const Offset(-30, -30), const Offset(30, 30),
            const [0xA8E2F6FF, 0x7898CCE8, 0x6A4A90C0, 0x8A98CCE8], const [0, 0.35, 0.7, 1]);
        for (var i = 0; i < 11; i += 2) {
          final f = Bk.poly([0, 0, pts[i * 2], pts[i * 2 + 1], pts[((i + 1) % 11) * 2], pts[((i + 1) % 11) * 2 + 1]]);
          Bk.solid(c, f, i < 5 ? 0x26FFFFFF : 0x18001830);
        }
        for (var i = 0; i < 11; i++) {
          Bk.seg(c, pts[i * 2] * 0.5, pts[i * 2 + 1] * 0.5, pts[i * 2], pts[i * 2 + 1], 0x55FFFFFF, 0.5);
        }
        final inner = Bk.poly([for (var i = 0; i < pts.length; i++) pts[i] * 0.5]);
        Bk.line(c, inner, 0x66FFFFFF, 0.6);
        Bk.spec(c, -14, -16, 9, 5, 0.6);
        Bk.line(c, block, 0xCCDFF6FF, 0.8);
      });

  static void _frozen(Canvas c, double x, double y, double t) {
    _sp.color = const Color(0xFFFFFFFF);
    _iceSprite().drawAt(c, x, y, _sp);
    final g = 0.5 + 0.5 * math.sin(t * 5);
    Fx.flare(c, x - 14, y - 16, 7 + g * 3, 0xE8F8FF, 0.35 + g * 0.25, 0.3);
    Fx.glow(c, x, y, 44, 0x4FA8D8, 0.14);
  }

  /// Dazed: thin halo + three orbiting glints (no cartoon stars).
  static void _stun(Canvas c, double x, double y, double t) {
    final cy = y - 8;
    _addS
      ..strokeWidth = 0.9
      ..color = const Color(0x55E8D8A8);
    c.drawOval(Rect.fromCenter(center: Offset(x, cy), width: 36, height: 13), _addS);
    for (var i = 0; i < 3; i++) {
      final a = t * 4.2 + i * _pi * 2 / 3;
      final px = x + math.cos(a) * 18, py = cy + math.sin(a) * 6.5;
      Fx.flare(c, px, py, 4.5 + math.sin(a) * 1.2, 0xF0E0B0, 0.55 + 0.3 * math.sin(a), t * 2 + i);
    }
  }

  static void _thinSigil(Canvas c, Path p, int col) {
    _soft(c, p, withA(col, 0.45), 2.4, 1.2);
    Bk.line(c, p, withA(0xFF05070A, 0.55), 1.6);
    Bk.line(c, p, col, 0.8);
  }

  static Sprite _markSigil() => _sigilMark ??= Sprite.bake(const Rect.fromLTRB(-16, -16, 16, 16), (c) {
        const m = 0xFFE06A98;
        _thinSigil(c, Bk.circle(0, 0, 11), m);
        _thinSigil(c, Bk.poly([0, -10, 8.7, 5, -8.7, 5]), m);
        Bk.solid(c, Bk.circle(0, 0, 1.6), 0xFFFFD6E8);
        for (var i = 0; i < 6; i++) {
          final a = i * _pi / 3 + _pi / 6;
          _thinSigil(c, Bk.poly([math.cos(a) * 11.5, math.sin(a) * 11.5, math.cos(a) * 14.5, math.sin(a) * 14.5], close: false), m);
        }
      }, res: 3);

  static Sprite _silenceSigil() => _sigilSilence ??= Sprite.bake(const Rect.fromLTRB(-16, -16, 16, 16), (c) {
        const v = 0xFFB8A6F0;
        _thinSigil(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 11), 0.3, 2.6), v);
        _thinSigil(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 11), 3.4, 2.5), v);
        _thinSigil(
            c,
            Path()
              ..moveTo(-4, -7)
              ..lineTo(-1, -1)
              ..lineTo(-3.5, 6),
            0xFFE6DEFF);
        _thinSigil(
            c,
            Path()
              ..moveTo(2, -6)
              ..lineTo(4.5, 1)
              ..lineTo(1.5, 7),
            0xFFE6DEFF);
        _thinSigil(c, Bk.poly([-11, 11, 11, -11], close: false), 0xFFE0606A);
      }, res: 3);

  static Sprite _eyeSprite() => _eye ??= Sprite.bake(const Rect.fromLTRB(-16, -10, 16, 10), (c) {
        final e = Path()
          ..moveTo(-12, 0)
          ..quadraticBezierTo(0, -8.5, 12, 0)
          ..quadraticBezierTo(0, 8.5, -12, 0)
          ..close();
        _thinSigil(c, e, 0xFFF0B060);
        Bk.solid(c, Bk.circle(0, 0, 3.4), withA(0xFFE08A2A, 0.85));
        Bk.solid(c, Bk.oval(0, 0, 1.0, 2.6), 0xFF140A06);
      }, res: 3);

  static void _revealPing(Canvas c, double x, double y, double t) {
    final p = (t * 1.2) % 1.0;
    _addS
      ..strokeWidth = 1
      ..color = Color.fromRGBO(255, 160, 70, (1 - p) * 0.7);
    c.drawCircle(Offset(x, y), 8 + p * 18, _addS);
    _sp.color = Color.fromRGBO(255, 255, 255, 0.75 + 0.25 * math.sin(t * 6));
    _eyeSprite().drawAt(c, x, y, _sp);
    _sp.color = const Color(0xFFFFFFFF);
  }

  static void _sigil(Canvas c, Sprite s, double x, double y, double t, int glowRgb, int slot) {
    final bob = math.sin(t * 3 + slot) * 1.5;
    Fx.glow(c, x, y + bob, 18, glowRgb, 0.3 + 0.12 * math.sin(t * 5));
    c.save();
    c.translate(x, y + bob);
    c.rotate(t * 0.6);
    _sp.color = const Color(0xFFFFFFFF);
    s.draw(c, _sp);
    c.restore();
  }

  static Sprite _runeSprite() => _rune ??= Sprite.bake(const Rect.fromLTRB(-9, -9, 9, 9), (c) {
        final d = Bk.poly([0, -7.5, 6, 0, 0, 7.5, -6, 0]);
        Bk.ao(c, d, blur: 1.2, a: 0.5);
        _m(c, d, 0xFF3A4450, 0, -1, 8, hi: 0.3, inner: 1);
        final r = Path()
          ..moveTo(0, -4.5)
          ..lineTo(0, 4.5)
          ..moveTo(0, -1.5)
          ..lineTo(3, -3.5)
          ..moveTo(0, 1)
          ..lineTo(-3, -1);
        _soft(c, r, 0x995CE0D0, 1.8, 0.8);
        Bk.line(c, r, 0xFFA0FFF4, 0.6);
      }, res: 3);

  static void _runeOrbit(Canvas c, double x, double y, int n, double t) {
    final k = n.clamp(0, 3);
    final s = _runeSprite();
    _sp.color = const Color(0xFFFFFFFF);
    for (var i = 0; i < k; i++) {
      final a = t * 1.6 + i * _pi * 2 / 3;
      final px = x + math.cos(a) * 44, py = y + math.sin(a) * 40;
      Fx.glow(c, px, py, 11 + (k >= 3 ? 4 : 0), 0x2FC8B8, 0.45);
      s.drawAt(c, px, py, _sp);
    }
  }

  static void _barrier(Canvas c, double x, double y, double aim, double t) {
    const r = 56.0;
    const half = 1.05;
    final rect = Rect.fromCircle(center: Offset(x, y), radius: r);
    final fl = 0.85 + 0.15 * math.sin(t * 9);
    _addS
      ..strokeWidth = 14
      ..color = Color.fromRGBO(30, 160, 170, 0.14 * fl);
    c.drawArc(rect, aim - half, half * 2, false, _addS);
    _addS
      ..strokeWidth = 4
      ..color = Color.fromRGBO(60, 210, 220, 0.3 * fl);
    c.drawArc(rect, aim - half, half * 2, false, _addS);
    _addS
      ..strokeWidth = 1.2
      ..color = Color.fromRGBO(190, 255, 250, 0.8 * fl);
    c.drawArc(rect.inflate(3), aim - half, half * 2, false, _addS);
    c.drawArc(rect.deflate(3), aim - half * 0.95, half * 1.9, false, _addS);
    _addS.strokeWidth = 1;
    for (var i = -4; i <= 4; i++) {
      final a = aim + i * half / 4.5;
      final ca = math.cos(a), sa = math.sin(a);
      _addS.color = Color.fromRGBO(150, 255, 245, 0.45 + 0.3 * math.sin(t * 6 + i));
      c.drawLine(Offset(x + ca * (r - 3), y + sa * (r - 3)), Offset(x + ca * (r + 3), y + sa * (r + 3)), _addS);
    }
    for (var i = -1; i <= 1; i++) {
      final a = aim + i * 0.6;
      Fx.glow(c, x + math.cos(a) * r, y + math.sin(a) * r, 14, 0x2FC8B8, 0.35 * fl);
    }
  }
}
