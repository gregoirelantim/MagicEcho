// Interactive jungle props (punchy cel-shaded dark fantasy): blast bulbs,
// sap-fruit shrubs, seer blooms, unstable crystals and wind runes, plus their
// one-shot burst effects.
//
// Static parts are baked once into sprites (bold outline + 3-tone cel shading,
// light from the top-left, slight 3/4 tilt). Only cheap transforms, additive
// glows and a handful of motes are drawn live; no per-frame Path/Paint/Shader
// allocation.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';

class PropArt {
  PropArt._();

  // type ids
  static const int blastBulb = 0, sapFruit = 1, seerBloom = 2, unstableCrystal = 3, windRune = 4;

  static const double _pi = math.pi;
  static const double _res = 3;
  static const int _kOl = 0xFF0E0A12;

  // --------------------------------------------------------------- live paints
  static final Paint _sp = Paint()..filterQuality = FilterQuality.low;
  static final Paint _fadeP = Paint()..filterQuality = FilterQuality.low;
  static final Paint _addP = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus;
  static final Paint _addS = Paint()
    ..isAntiAlias = true
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final List<Paint> _flashP = List.generate(
      6,
      (i) => Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(
            Color.fromRGBO(244, 214, 255, (i + 1) / 6 * 0.58), BlendMode.srcATop));
  // unit streak (x 0..1, fades in toward x = 1)
  static final Paint _streakP = Paint()
    ..blendMode = BlendMode.plus
    ..shader = lg(Offset.zero, const Offset(1, 0), const [
      Color(0x00FFFFFF),
      Color(0x66FFFFFF),
      Color(0xFFFFFFFF),
    ], const [
      0,
      0.7,
      1
    ]);
  // unit reveal cone
  static final Paint _coneP = Paint()
    ..blendMode = BlendMode.plus
    ..shader = rg(Offset.zero, 1, const [
      Color(0x0030C8FF),
      Color(0x1830C8FF),
      Color(0x5560E8FF),
      Color(0x0060E8FF),
    ], const [
      0,
      0.72,
      0.965,
      1
    ]);

  // --------------------------------------------------------------- sprites
  static final Map<int, Sprite> _spr = {};
  static Sprite _s(int k) => _spr[k] ??= _make(k);

  /// Optional: bake every prop sprite up front (avoids a hitch on first sight).
  static void warmUp() {
    for (final k in const [
      1000, 1001, 1002, 1010, 1011, 1012, //
      2000, 2001, 2002, 2010, 2011, 2012, 2020,
      3000, 3001, 3002, 3010, 3011, 3012,
      4000, 4001, 4002, 4010, 4011, 4012, 4020, 4030,
      5000, 5010, 5011,
    ]) {
      _s(k);
    }
  }

  static Sprite _make(int k) {
    switch (k) {
      case 1000:
      case 1001:
      case 1002:
        return _bakeBulbLeaves(k - 1000);
      case 1010:
        return _bakePod(false);
      case 1011:
        return _bakePod(true);
      case 1012:
        return _bakeHusk();
      case 2000:
      case 2001:
      case 2002:
        return _bakeShrub(k - 2000);
      case 2010:
      case 2011:
      case 2012:
        return _bakeFruit(k - 2010, 1);
      case 2020:
        return _bakeFruit(2, 1.75);
      case 3000:
      case 3001:
      case 3002:
        return _bakeBloomLeaves(k - 3000);
      case 3010:
        return _bakeBud(false);
      case 3011:
        return _bakeBud(true);
      case 3012:
        return _bakeWilted();
      case 4000:
      case 4001:
      case 4002:
        return _bakeCrystal(k - 4000, 0);
      case 4010:
      case 4011:
      case 4012:
        return _bakeCrystal(k - 4010, 1);
      case 4020:
        return _bakeCrystal(0, 2);
      case 4030:
        return _bakeShard();
      case 5000:
        return _bakeSlab();
      case 5010:
        return _bakeArrow(false);
      default:
        return _bakeArrow(true);
    }
  }

  // ================================================================= public
  /// type: 0 blastBulb, 1 sapFruit, 2 seerBloom, 3 unstableCrystal, 4 windRune.
  /// [grow] 0..1 regrowth (1 = ripe / active, 0 = just used), [fuse] 0..1
  /// (crystal about to explode), [angle] windRune facing, [seed] variation.
  static void paint(Canvas c, int type, double x, double y, double time,
      {double grow = 1, double fuse = 0, double angle = 0, int seed = 0}) {
    final g = grow.clamp(0.0, 1.0);
    final v = seed.abs() % 3;
    final ph = (seed.abs() % 97) * 0.731;
    switch (type) {
      case blastBulb:
        _bulb(c, x, y, time, g, v, ph);
      case sapFruit:
        _shrub(c, x, y, time, g, v, ph);
      case seerBloom:
        _bloom(c, x, y, time, g, v, ph);
      case unstableCrystal:
        // fuse runs 1 -> 0 (0.7 s) then the crystal explodes: urgency grows as it drains.
        final f = fuse.clamp(0.0, 1.0);
        _crystal(c, x, y, time, g, f > 0 ? 0.25 + 0.75 * (1 - f) : 0.0, v, ph);
      default:
        _rune(c, x, y, time, g, angle, ph);
    }
  }

  /// Healing fruit dropped on the ground (r ≈ 12).
  static void paintFruit(Canvas c, double x, double y, double time, {int seed = 0}) {
    final ph = (seed.abs() % 97) * 0.731;
    final pu = 0.5 + 0.5 * math.sin(time * 3 + ph);
    Fx.shadow(c, x + 3, y + 5, 11, 6, 0.85);
    Fx.glow(c, x, y, 17 + 3 * pu, 0xFFA030, 0.32 + 0.12 * pu);
    _addS
      ..strokeWidth = 1.1
      ..color = Color.fromRGBO(196, 255, 150, 0.18 + 0.16 * pu);
    c.drawCircle(Offset(x, y + 1), 12 + 1.8 * pu, _addS);
    c.save();
    c.translate(x, y - 1 + math.sin(time * 2.2 + ph) * 0.8);
    c.rotate(0.38 + 0.06 * math.sin(time * 1.7 + ph));
    _s(2020).draw(c, _sp);
    c.restore();
    final sp = math.pow(math.max(0.0, math.sin(time * 1.3 + ph)), 14).toDouble();
    if (sp > 0.02) Fx.flare(c, x - 4, y - 6, 6, 0xFFF2B8, sp * 0.9, 0.3);
  }

  /// One-shot effects, [p] = 0..1 progress.
  /// 0 knock-wave (r 200), 1 fruit pop, 2 reveal: beam + circle r 480 centred
  /// 520 from (x, y) toward [angle], 3 crystal explosion (r 180), 4 wind gust
  /// (540 long along [angle]).
  static void paintBurst(Canvas c, int type, double x, double y, double p, {double angle = 0}) {
    if (p < 0 || p > 1) return;
    switch (type) {
      case 0:
        _knock(c, x, y, p);
      case 1:
        _pop(c, x, y, p);
      case 2:
        _reveal(c, x, y, p, angle);
      case 3:
        _explode(c, x, y, p);
      default:
        _gust(c, x, y, p, angle);
    }
  }

  // ================================================================= live
  static void _bulb(Canvas c, double x, double y, double t, double g, int v, double ph) {
    Fx.shadow(c, x + 7, y + 8, 31, 20, 0.85);
    _s(1000 + v).drawAt(c, x, y, _sp);
    if (g < 0.08) {
      _s(1012).drawAt(c, x, y, _sp);
      return;
    }
    final s = 0.3 + 0.7 * g;
    final ripe = g >= 0.999;
    final pu = 0.5 + 0.5 * math.sin(t * 3.4 + ph);
    final pr = ripe ? pu : 0.0;
    final sx = s * (1 + 0.03 * pr), sy = s * (1 + 0.06 * pr);
    if (ripe) Fx.glow(c, x, y - 10, 30, 0xFF4A90, 0.10 + 0.08 * pu);
    c.save();
    c.translate(x, y + 4);
    c.scale(sx, sy);
    c.translate(0, -4);
    _s(1010).draw(c, _sp);
    _addP.color = Color.fromRGBO(255, 255, 255, (g * g * (0.4 + 0.6 * pr)).clamp(0.0, 1.0));
    _s(1011).draw(c, _addP);
    c.restore();
    if (!ripe) return;
    final vy = y + 4 - 31 * sy;
    Fx.glow(c, x, vy, 9 + 5 * pu, 0xFFB040, 0.4 + 0.35 * pu);
    // spore puffs leaking from the vent
    for (var i = 0; i < 4; i++) {
      final u = (t * 0.55 + i / 4 + ph * 0.13) % 1.0;
      final px = x + math.sin(t * 1.3 + i * 2.1) * 5 * u + (i - 1.5) * 2.5;
      final py = vy - 3 - u * 24;
      Fx.soft(c, px, py, 2.0 + u * 5, i.isEven ? 0xF4DC8C : 0xFFA8C0, (1 - u) * 0.6);
    }
  }

  static const List<double> _fruitXY = [-12, -12, 12, -10, 1, -29];

  static void _shrub(Canvas c, double x, double y, double t, double g, int v, double ph) {
    Fx.shadow(c, x + 8, y + 7, 31, 19, 0.85);
    _s(2000 + v).drawAt(c, x, y, _sp);
    if (g < 0.04) return;
    final stage = g < 0.4 ? 0 : (g < 0.8 ? 1 : 2);
    final fs = 0.5 + 0.5 * g;
    final pu = 0.5 + 0.5 * math.sin(t * 2.6 + ph);
    final spr = _s(2010 + stage);
    for (var i = 0; i < 3; i++) {
      final fx = x + _fruitXY[i * 2], fy = y + _fruitXY[i * 2 + 1];
      final sw = math.sin(t * 1.6 + i * 1.9 + ph) * 0.12;
      if (stage == 2) Fx.glow(c, fx, fy + 1, 12 + 3 * pu, 0xFFA030, 0.45 + 0.2 * pu);
      c.save();
      c.translate(fx, fy - 7 * fs);
      c.rotate(sw);
      c.scale(fs);
      c.translate(0, 7);
      spr.draw(c, _sp);
      c.restore();
      if (stage == 2) {
        final sp = math.pow(math.max(0.0, math.sin(t * 1.1 + i * 2.4 + ph)), 16).toDouble();
        if (sp > 0.02) Fx.flare(c, fx - 2, fy - 3, 6, 0xFFF0B0, sp * 0.9, 0.3);
      }
    }
  }

  static void _bloom(Canvas c, double x, double y, double t, double g, int v, double ph) {
    Fx.shadow(c, x + 6, y + 6, 25, 15, 0.8);
    if (g >= 0.06) Fx.shadow(c, x + 18, y + 3, 11 * (0.4 + 0.6 * g), 6, 0.45);
    _s(3000 + v).drawAt(c, x, y, _sp);
    if (g < 0.06) {
      _s(3012).drawAt(c, x, y, _sp);
      return;
    }
    final s = 0.42 + 0.58 * g;
    final sw = 0.06 * math.sin(t * 1.25 + ph) + 0.025 * math.sin(t * 2.9 + ph);
    final blink = math.pow(math.max(0.0, math.sin(t * 0.7 + ph)), 30).toDouble();
    final pu = 0.5 + 0.5 * math.sin(t * 2.2 + ph);
    final bx = x + 33 * s * math.sin(sw), by = y + 1 - 33 * s * math.cos(sw);
    if (g >= 0.999) Fx.glow(c, bx, by, 26, 0x2AA8FF, 0.10 + 0.06 * pu + 0.3 * blink);
    c.save();
    c.translate(x, y + 1);
    c.rotate(sw);
    c.scale(s);
    _s(3010).draw(c, _sp);
    _addP.color = Color.fromRGBO(255, 255, 255, (g * g * (0.45 + 0.25 * pu + 0.5 * blink)).clamp(0.0, 1.0));
    _s(3011).draw(c, _addP);
    c.restore();
    if (g < 0.999) return;
    Fx.glow(c, bx, by + 2, 7 + 7 * blink, 0x7FF4FF, 0.2 + 0.55 * blink);
    for (var i = 0; i < 3; i++) {
      final a = t * 0.9 + i * 2.09 + ph;
      final mx = bx + math.cos(a) * 18, my = by + math.sin(a) * 8 + math.sin(t * 2 + i) * 3;
      Fx.glow(c, mx, my, 3.2, 0x8FF4FF, 0.45 + 0.3 * math.sin(t * 3 + i));
    }
  }

  static void _crystal(Canvas c, double x, double y, double t, double g, double fuse, int v, double ph) {
    var jx = 0.0, jy = 0.0;
    if (fuse > 0) {
      jx = math.sin(t * 73) * fuse * 2.0;
      jy = math.cos(t * 61) * fuse * 1.3;
    }
    Fx.shadow(c, x + 7, y + 8, 29, 17, 0.85);
    if (g < 0.06) {
      _s(4020).drawAt(c, x, y, _sp);
      return;
    }
    final pu = 0.5 + 0.5 * math.sin(t * 2.1 + ph);
    Fx.glow(c, x, y - 14, 36 + fuse * 34, 0x8A48FF, (0.14 + 0.08 * pu) * g + fuse * 0.5);
    final s = 0.38 + 0.62 * g;
    // flashing when about to blow
    var flash = 0.0;
    if (fuse > 0) {
      final f = 3 + 12 * fuse;
      flash = math.sin(t * f * 2 * _pi) > 0.1 ? 0.35 + 0.65 * fuse : 0.12 * fuse;
    }
    c.save();
    c.translate(x + jx, y + jy + 8);
    c.scale(s);
    c.translate(0, -8);
    final lvl = (flash * 6).floor().clamp(0, 6);
    _s(4000 + v).draw(c, lvl > 0 ? _flashP[lvl - 1] : _sp);
    final ca = g * (0.4 + 0.25 * pu) + fuse * 0.9;
    _addP.color = Color.fromRGBO(255, 255, 255, ca.clamp(0.0, 1.0));
    _s(4010 + v).draw(c, _addP);
    if (fuse > 0.5) _s(4010 + v).draw(c, _addP);
    c.restore();
    if (g < 0.999) return;
    // floating shards
    final sh = _s(4030);
    for (var i = 0; i < 3; i++) {
      final a = t * (0.7 + fuse * 2) + i * 2.09 + ph;
      final r = 24 + fuse * 6;
      c.save();
      c.translate(x + jx + math.cos(a) * r, y - 16 + math.sin(a) * r * 0.38 + math.sin(t * 2.3 + i) * 2);
      c.rotate(a * 1.7);
      c.scale(0.55);
      sh.draw(c, _sp);
      c.restore();
    }
    if (fuse > 0) {
      final fl = math.max(0.0, math.sin(t * 19 + ph));
      Fx.flare(c, x + jx - 4, y - 26, 9 + 14 * fuse, 0xFFC0FF, fuse * fl, t * 2);
      Fx.flare(c, x + jx + 9, y - 13, 6 + 10 * fuse, 0xE0A0FF, fuse * (1 - fl), -t * 3);
    }
  }

  static void _rune(Canvas c, double x, double y, double t, double g, double angle, double ph) {
    _s(5000).drawAt(c, x, y, _sp);
    final on = g >= 0.999;
    final pu = 0.5 + 0.5 * math.sin(t * 3 + ph);
    if (on) Fx.glow(c, x, y, 34, 0x30E0C0, 0.10 + 0.06 * pu);
    _ring(c, x, y, 33.5, 1.4, 0x50F0D0, on ? 0.22 + 0.14 * pu : 0.06 * g);
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    _s(5010).draw(c, _sp);
    _addP.color = Color.fromRGBO(255, 255, 255, on ? 0.6 + 0.4 * pu : 0.08 + 0.2 * g);
    _s(5011).draw(c, _addP);
    if (on) {
      final u = (t * 0.85 + ph) % 1.0;
      Fx.glow(c, -26 + u * 54, 0, 10, 0x6FFFE0, math.sin(u * _pi) * 0.7);
      for (var i = 0; i < 6; i++) {
        final w = (t * 1.15 + i * 0.173 + ph) % 1.0;
        final ly = (i - 2.5) * 10.0 + math.sin(t * 2 + i) * 2;
        final lim = 1 - (ly / 34) * (ly / 34);
        final a = math.sin(w * _pi) * 0.75 * lim;
        if (a < 0.02) continue;
        final lx = -34 + w * 66;
        _streak(c, lx - 13, ly, 13, 1.6, 196, 255, 244, a);
      }
    }
    c.restore();
  }

  /// Additive streak from (x, y) of [len] along +x (fading toward the tail).
  static void _streak(Canvas c, double x, double y, double len, double w, int r, int g, int b, double a) {
    if (len <= 0 || a <= 0.01) return;
    _streakP.color = Color.fromRGBO(r, g, b, a > 1 ? 1 : a);
    c.save();
    c.translate(x, y);
    c.scale(len, w);
    c.drawRect(const Rect.fromLTRB(0, -0.5, 1, 0.5), _streakP);
    c.restore();
  }

  // ================================================================= bursts
  static double _eo(double p) => 1 - (1 - p) * (1 - p) * (1 - p);
  static double _h(int i) => (i * 0.6180339 + 0.137) % 1.0;

  static void _ring(Canvas c, double x, double y, double r, double w, int rgb, double a) {
    if (a <= 0.01 || r <= 0) return;
    final cr = (rgb >> 16) & 0xff, cg = (rgb >> 8) & 0xff, cb = rgb & 0xff;
    _addS
      ..strokeWidth = w
      ..color = Color.fromRGBO(cr, cg, cb, a > 1 ? 1 : a);
    c.drawCircle(Offset(x, y), r, _addS);
  }

  /// Soft band: three stacked strokes (cheap fake blur).
  static void _band(Canvas c, double x, double y, double r, double w, int rgb, double a) {
    _ring(c, x, y, r, w, rgb, a * 0.35);
    _ring(c, x, y, r, w * 0.55, rgb, a * 0.45);
    _ring(c, x, y, r, w * 0.22, rgb, a * 0.6);
  }

  static void _knock(Canvas c, double x, double y, double p) {
    final e = _eo(p), a = 1 - p, r = 14 + 186 * e;
    if (p < 0.3) Fx.glow(c, x, y, 80 * (1 - p * 2), 0xFFE0A0, (0.3 - p) * 2.6);
    Fx.soft(c, x, y, r, 0xF4D08A, 0.10 * a);
    Fx.glow(c, x, y, r * 0.9, 0xFF7A90, 0.2 * a);
    _band(c, x, y, r, 6 + 22 * a, 0xFFC870, 0.9 * a);
    _ring(c, x, y, r, 1.6, 0xFFF6DA, 0.95 * a);
    _band(c, x, y, r * 0.74, 4 + 10 * a, 0xFF7FA8, 0.5 * a);
    for (var i = 0; i < 18; i++) {
      final an = i * 2 * _pi / 18 + (_h(i) - 0.5) * 0.3;
      final d = r * (0.8 + 0.2 * _h(i + 7));
      final sx = x + math.cos(an) * d, sy = y + math.sin(an) * d;
      Fx.soft(c, sx, sy, 3.5 + 7 * a * _h(i + 3), i % 3 == 0 ? 0xFF9AB8 : 0xF4DC8C, 0.9 * a);
      Fx.glow(c, sx, sy, 4, 0xFFF0C0, 0.5 * a);
    }
    for (var i = 0; i < 10; i++) {
      final an = i * 2 * _pi / 10 + 0.3;
      c.save();
      c.translate(x, y);
      c.rotate(an);
      _streak(c, r * 0.5, 0, r * 0.42, 1.8, 255, 236, 190, 0.7 * a);
      c.restore();
    }
  }

  static void _pop(Canvas c, double x, double y, double p) {
    final e = _eo(p), a = 1 - p;
    Fx.glow(c, x, y, 30 * (1 - p * 0.4), 0xFFB040, 0.85 * a);
    if (p < 0.2) Fx.glow(c, x, y, 18, 0xFFF4D0, (0.2 - p) * 5);
    _band(c, x, y, 6 + 38 * e, 2 + 6 * a, 0xFFC860, 0.8 * a);
    for (var i = 0; i < 9; i++) {
      final an = i * 2 * _pi / 9 + 0.2;
      final d = 6 + 36 * e * (0.65 + 0.35 * _h(i));
      final dx = x + math.cos(an) * d, dy = y + math.sin(an) * d + 10 * p * p;
      Fx.soft(c, dx, dy, 3.4 * (1 - p * 0.6), 0xFFB43A, a);
      Fx.glow(c, dx, dy, 3, 0xFFE8A0, 0.6 * a);
    }
    for (var i = 0; i < 4; i++) {
      Fx.flare(c, x + (i - 1.5) * 10, y - 6 - 30 * e - _h(i) * 8, 2 + 5 * a, 0xC8FF8A, a, 0.4);
    }
  }

  static void _reveal(Canvas c, double x, double y, double p, double angle) {
    const dist = 520.0, rad = 480.0;
    final a = p < 0.12 ? 1.0 : 1 - (p - 0.12) / 0.88;
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    // beam from the bloom to the revealed area
    final bp = (p / 0.22).clamp(0.0, 1.0);
    final bx = dist * _eo(bp);
    _streak(c, 0, 0, bx, 10 * a, 90, 220, 255, a * 0.25);
    _streak(c, 0, 0, bx, 2.6, 200, 255, 255, a * 0.85);
    Fx.glow(c, bx, 0, 16 + 10 * (1 - bp), 0x9FF8FF, a);
    final o = 1 - p;
    Fx.glow(c, 0, 0, 34 * o, 0x50E0FF, o * 0.9);
    Fx.flare(c, 0, 0, 28 * o + 4, 0xC8FFFF, o, 0);
    // scan ring sweeping out to the reveal radius
    if (p > 0.18) {
      final q = (p - 0.18) / 0.82;
      final r = 20 + (rad - 20) * _eo(q);
      _coneP.color = Color.fromRGBO(255, 255, 255, a * 0.55);
      c.save();
      c.translate(dist, 0);
      c.scale(r);
      c.drawCircle(Offset.zero, 1, _coneP);
      c.restore();
      _band(c, dist, 0, r, 3 + 14 * (1 - q), 0x7FE8FF, 0.8 * a);
      _ring(c, dist, 0, r, 1.4, 0xD8FFFF, 0.9 * a);
      _ring(c, dist, 0, r * 0.62, 1.0, 0x7FE8FF, 0.35 * a);
      for (var i = 0; i < 10; i++) {
        final an = i * 2 * _pi / 10 + q * 1.2;
        Fx.glow(c, dist + math.cos(an) * r, math.sin(an) * r, 6, 0x9FF8FF, a * 0.7);
      }
      Fx.flare(c, dist, 0, 20 * a + 4, 0xC8FFFF, a * 0.8, q * 2);
    }
    c.restore();
  }

  static void _explode(Canvas c, double x, double y, double p) {
    final e = _eo(p), a = 1 - p, r = 20 + 160 * e;
    // smoke (normal blend) under the fire
    for (var i = 0; i < 7; i++) {
      final an = i * 0.9 + 0.4;
      final d = r * (0.42 + 0.3 * _h(i));
      Fx.soft(c, x + math.cos(an) * d, y + math.sin(an) * d - 12 * p, 20 + 32 * e, 0x22123A, 0.6 * a);
    }
    if (p < 0.3) Fx.glow(c, x, y, 100 + 60 * p, 0xF0D8FF, (0.3 - p) * 3.2);
    Fx.glow(c, x, y, r * 1.05, 0x8A3CFF, 0.8 * a);
    Fx.glow(c, x, y, r * 0.55, 0xFF5ADC, 0.7 * a * a);
    for (var i = 0; i < 7; i++) {
      final an = i * 2 * _pi / 7 + 0.5;
      Fx.glow(c, x + math.cos(an) * r * 0.8, y + math.sin(an) * r * 0.8, 30 * a + 4, 0xB04CFF, 0.6 * a);
    }
    _band(c, x, y, r, 4 + 18 * a, 0xC080FF, 0.85 * a);
    _ring(c, x, y, r, 1.5, 0xF4E4FF, 0.9 * a);
    for (var i = 0; i < 12; i++) {
      final an = i * 2 * _pi / 12 + 0.25;
      c.save();
      c.translate(x, y);
      c.rotate(an);
      _streak(c, r * 0.55, 0, r * 0.4, 1.8, 255, 208, 255, 0.8 * a);
      c.restore();
    }
    final sh = _s(4030);
    _fadeP.color = Color.fromRGBO(255, 255, 255, a > 1 ? 1 : a);
    for (var i = 0; i < 12; i++) {
      final an = i * 2 * _pi / 12 + _h(i) * 0.4;
      final d = r * (0.5 + 0.6 * _h(i + 5));
      c.save();
      c.translate(x + math.cos(an) * d, y + math.sin(an) * d);
      c.rotate(an + p * 9 * (_h(i + 2) - 0.5));
      c.scale(0.8 + 0.7 * _h(i));
      sh.draw(c, _fadeP);
      c.restore();
    }
  }

  static void _gust(Canvas c, double x, double y, double p, double angle) {
    final e = _eo(p);
    final a = p < 0.15 ? p / 0.15 : 1 - (p - 0.15) / 0.85;
    final head = 40 + 500 * e;
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    for (var i = 0; i < 7; i++) {
      final k = (i - 3).abs();
      final lat = (i - 3) * 13.0 + math.sin(i * 2.3 + p * 6) * 4;
      final hx = head - _h(i) * 60;
      final tail = math.max(0.0, hx - 150 - 60 * _h(i + 4));
      _streak(c, tail, lat, hx - tail, 12 - k * 2.0, 120, 230, 220, a * 0.22);
      _streak(c, tail, lat, hx - tail, 4.2 - k * 0.7, 210, 255, 248, a * (0.95 - k * 0.12));
      Fx.glow(c, hx, lat, 8, 0xBFFFF4, a * 0.7);
    }
    _addS.strokeWidth = 1.5;
    for (var i = 0; i < 3; i++) {
      final cx = head - 50 - i * 60, cy = (i - 1) * 22.0;
      if (cx < 10) continue;
      _addS.color = Color.fromRGBO(210, 255, 248, a * 0.6);
      c.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: 9 + i * 2.0), p * 10 + i, 4.2, false, _addS);
    }
    for (var i = 0; i < 6; i++) {
      Fx.soft(c, head * (0.35 + 0.1 * i), (_h(i) - 0.5) * 70, 10, 0xC8D8C0, 0.28 * a);
    }
    c.restore();
  }

  // ================================================================= bake kit
  static final Paint _bf = Paint()..isAntiAlias = true;
  static final Paint _bs = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  static void _fill(Canvas c, Path p, int col) {
    _bf
      ..shader = null
      ..maskFilter = null
      ..color = Color(col);
    c.drawPath(p, _bf);
  }

  static void _line(Canvas c, Path p, int col, double w, {double blur = 0}) {
    _bs
      ..color = Color(col)
      ..strokeWidth = w
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    c.drawPath(p, _bs);
    _bs.maskFilter = null;
  }

  static void _seg(Canvas c, double x1, double y1, double x2, double y2, int col, double w) {
    _bs
      ..color = Color(col)
      ..strokeWidth = w
      ..maskFilter = null;
    c.drawLine(Offset(x1, y1), Offset(x2, y2), _bs);
  }

  static void _outline(Canvas c, Path p, [double w = 2.6]) => _line(c, p, _kOl, w);

  static int _shadeOf(int b) => mixC(darkC(b, 0.42), 0xFF2B1D5C, 0.3);
  static int _litOf(int b) => mixC(b, 0xFFFFF1D6, 0.36);

  /// Bold outline + 3-tone cel fill (light from the top-left).
  static void _cel(Canvas c, Path p, int base,
      {double sd = 3.0, double ld = 1.7, int? shade, int? lit, double ow = 2.6}) {
    if (ow > 0) _outline(c, p, ow);
    _fill(c, p, base);
    if (sd > 0) {
      _fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(-sd * 0.6, -sd * 0.8))),
          shade ?? _shadeOf(base));
    }
    if (ld > 0) {
      _fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(ld * 0.6, ld * 0.8))),
          lit ?? _litOf(base));
    }
  }

  static void _spec(Canvas c, double x, double y, double rx, double ry, [double a = 0.9]) {
    _bf
      ..shader = null
      ..maskFilter = null
      ..color = Color.fromRGBO(255, 255, 255, a);
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), _bf);
  }

  static Path _oval(double cx, double cy, double rx, double ry) => Bk.oval(cx, cy, rx, ry);

  // ================================================================= bakes
  // ---------------------------------------------------------------- blast bulb
  static Sprite _bakeBulbLeaves(int v) => Sprite.bake(const Rect.fromLTRB(-38, -32, 38, 30), (c) {
        final rng = ArtRng(311 + v * 17);
        const n = 7;
        final ang = <double>[for (var i = 0; i < n; i++) i / n * 2 * _pi + v * 0.45 + rng.signed() * 0.22];
        final idx = [for (var i = 0; i < n; i++) i]..sort((a, b) => math.sin(ang[a]).compareTo(math.sin(ang[b])));
        Bk.ao(c, _oval(0, 2, 22, 13), blur: 5, a: 0.55);
        c.save();
        c.scale(1, 0.78);
        for (final i in idx) {
          final a = ang[i];
          final len = 24 + rng.next() * 8, wid = 8.5 + rng.next() * 3;
          final p = Bk.leaf(math.cos(a) * 3, math.sin(a) * 3, a, len, wid);
          _cel(c, p, 0xFF2C7452, sd: 2.8, ld: 1.5, shade: 0xFF173150, lit: 0xFF78C46E, ow: 2.6);
          _seg(c, math.cos(a) * 5, math.sin(a) * 5, math.cos(a) * len * 0.82, math.sin(a) * len * 0.82, 0xAA153A30,
              1.1);
        }
        c.restore();
      }, res: _res);

  static Path _podPath() {
    final body = _oval(0, -9, 16.5, 14.5);
    final neck = Path()
      ..moveTo(-8, -19)
      ..quadraticBezierTo(-3.6, -24, -4.4, -29)
      ..lineTo(4.4, -29)
      ..quadraticBezierTo(3.6, -24, 8, -19)
      ..close();
    return Path.combine(PathOperation.union, body, neck);
  }

  static Path _seam(double k) => Path()
    ..moveTo(k * 2.6, -27)
    ..cubicTo(k * 15.5, -22, k * 16.5, -2, k * 4.5, 4.6);

  static Sprite _bakePod(bool veins) => Sprite.bake(const Rect.fromLTRB(-24, -36, 24, 12), (c) {
        final p = _podPath();
        if (!veins) {
          Bk.ao(c, _oval(1, 4, 15, 4.5), blur: 2.5, a: 0.7);
          _cel(c, p, 0xFFC4306C, sd: 4.6, ld: 2.4, shade: 0xFF4E1756, lit: 0xFFFF80A8, ow: 2.8);
          c.save();
          c.clipPath(p);
          for (final k in const [-1.0, -0.5, 0.5, 1.0]) {
            _line(c, _seam(k), 0xFF5A0E46, 1.5);
            _line(c, _seam(k).shift(const Offset(-0.9, -0.5)), 0x55FFB0C8, 0.7);
          }
          // pressure blisters
          final rng = ArtRng(77);
          for (var i = 0; i < 7; i++) {
            final bx = rng.range(-12, 12), by = rng.range(-18, 0);
            final br = rng.range(1.2, 2.4);
            _fill(c, Bk.circle(bx, by, br), 0xFF7A1C5C);
            _fill(c, Bk.circle(bx - br * 0.3, by - br * 0.35, br * 0.45), 0xFFFF9CC0);
          }
          c.restore();
          // vent crown
          for (var i = 0; i < 5; i++) {
            final a = -_pi / 2 + (i - 2) * 0.55;
            final lp = Bk.leaf(0, -28, a + (i - 2) * 0.12 - 0.0, 6.5, 2.6);
            _cel(c, lp, 0xFF8E2058, sd: 1.4, ld: 0.8, ow: 1.8);
          }
          _outline(c, _oval(0, -29, 4.6, 2.3), 2.0);
          _fill(c, _oval(0, -29, 4.6, 2.3), 0xFF2A0A26);
          _spec(c, -8.5, -16, 3.8, 2.3, 0.85);
          _spec(c, -4.2, -21.5, 1.1, 0.8, 0.9);
          _spec(c, 9.5, -4, 1.2, 2.2, 0.18);
        } else {
          for (final k in const [-1.0, -0.5, 0.5, 1.0]) {
            _line(c, _seam(k), 0x88FFA830, 4.2, blur: 2.2);
          }
          c.save();
          c.clipPath(p);
          for (final k in const [-1.0, -0.5, 0.5, 1.0]) {
            _line(c, _seam(k), 0xFFFFE08A, 1.1);
            // branch twigs
            for (final u in const [0.3, 0.55, 0.78]) {
              final y0 = -27 + u * 31;
              final x0 = k * (2.6 + 13.5 * math.sin(u * _pi) * 0.95);
              _seg(c, x0, y0, x0 + k * 3.2 * (u < 0.5 ? -1 : 1), y0 + 2.6, 0xCCFFC060, 0.8);
            }
          }
          c.restore();
          _fill(c, _oval(0, -29, 3.2, 1.5), 0xFFFFC85A);
          _line(c, _oval(0, -29, 3.4, 1.7), 0xAAFFB040, 3, blur: 2);
        }
      }, res: _res);

  static Sprite _bakeHusk() => Sprite.bake(const Rect.fromLTRB(-26, -22, 26, 18), (c) {
        Bk.ao(c, _oval(0, 0, 18, 9), blur: 3, a: 0.6);
        c.save();
        c.scale(1, 0.8);
        final rng = ArtRng(9);
        for (var i = 0; i < 6; i++) {
          final a = i / 6 * 2 * _pi + 0.3 + rng.signed() * 0.2;
          final ca = math.cos(a), sa = math.sin(a);
          final px = -sa, py = ca;
          final l = 15 + rng.next() * 6, w = 6 + rng.next() * 2;
          final p = Bk.poly([
            ca * 5 + px * w, sa * 5 + py * w, //
            ca * l * 0.7 + px * w * 0.8, sa * l * 0.7 + py * w * 0.8,
            ca * l + px * 1.5, sa * l + py * 1.5,
            ca * l * 0.82, sa * l * 0.82,
            ca * l * 0.95 - px * 2, sa * l * 0.95 - py * 2,
            ca * l * 0.6 - px * w * 0.8, sa * l * 0.6 - py * w * 0.8,
            ca * 5 - px * w, sa * 5 - py * w,
          ]);
          _cel(c, p, 0xFF9A2E62, sd: 2.2, ld: 1.2, shade: 0xFF3E1248, lit: 0xFFE87CA0, ow: 2.4);
        }
        _outline(c, Bk.circle(0, 0, 7), 2.4);
        _fill(c, Bk.circle(0, 0, 7), 0xFF2A0C28);
        for (var i = 0; i < 9; i++) {
          _fill(c, Bk.circle(rng.range(-6, 6), rng.range(-6, 6), rng.range(0.6, 1.2)), 0xFFE8C060);
        }
        c.restore();
      }, res: _res);

  // ---------------------------------------------------------------- sap shrub
  static Sprite _bakeShrub(int v) => Sprite.bake(const Rect.fromLTRB(-36, -50, 36, 16), (c) {
        final rng = ArtRng(523 + v * 41);
        Bk.ao(c, _oval(2, 4, 22, 9), blur: 4, a: 0.65);
        // trunk + roots
        final trunk = Path()
          ..moveTo(-5, 7)
          ..quadraticBezierTo(-3, -2, -4, -10)
          ..lineTo(4, -10)
          ..quadraticBezierTo(3, -2, 5.5, 7)
          ..close();
        for (final r in const [
          [-4.0, 5.0, -12.0, 9.0],
          [4.0, 5.0, 12.0, 8.0],
          [0.0, 6.0, 2.0, 11.0]
        ]) {
          final rp = Bk.poly([r[0] - 1.8, r[1] - 1, r[2], r[3], r[0] + 1.8, r[1] + 1]);
          _cel(c, rp, 0xFF6A4630, sd: 1.2, ld: 0.6, shade: 0xFF2A1E36, lit: 0xFFA67A50, ow: 2.2);
        }
        _cel(c, trunk, 0xFF6A4630, sd: 2.2, ld: 1.2, shade: 0xFF2A1E36, lit: 0xFFA67A50, ow: 2.4);
        _seg(c, -1, 4, -0.5, -6, 0x88301E20, 0.9);
        // canopy blobs: back then front
        const back = [-11.0, -27.0, 11.5, 12.0, -26.0, 11.5, 0.0, -34.0, 11.0];
        const front = [-14.0, -13.0, 11.5, 14.0, -12.0, 11.0, 0.0, -17.0, 13.0];
        for (var i = 0; i < 3; i++) {
          final p = Bk.blob(back[i * 3] + rng.signed() * 1.5, back[i * 3 + 1], back[i * 3 + 2], rng,
              n: 13, wobble: 0.1);
          _cel(c, p, 0xFF256A40, sd: 3.2, ld: 1.8, shade: 0xFF152A48, lit: 0xFF6DB458, ow: 2.6);
        }
        for (var i = 0; i < 3; i++) {
          final p = Bk.blob(front[i * 3] + rng.signed() * 1.5, front[i * 3 + 1], front[i * 3 + 2], rng,
              n: 13, wobble: 0.1);
          Bk.ao(c, p, blur: 3, a: 0.45, dx: 1.5, dy: 2.5);
          _cel(c, p, 0xFF2F7B45, sd: 3.4, ld: 2.0, shade: 0xFF173250, lit: 0xFF86CC5E, ow: 2.6);
        }
        // leaf flecks on the lit tops
        for (var i = 0; i < 16; i++) {
          final x = rng.range(-20, 18), y = rng.range(-40, -8);
          final a = -_pi / 2 + rng.signed() * 1.2;
          _fill(c, Bk.leaf(x, y, a, rng.range(3.5, 5.5), 1.5), i.isEven ? 0xFF9EDC6A : 0xFF4E9A4A);
        }
      }, res: _res);

  static Path _fruitPath() => Bk.smooth(const [
        0.0, -5.8, 3.4, -3.8, 5.3, 0.8, 3.6, 4.9, 0.0, 6.0, -3.6, 4.9, -5.3, 0.8, -3.4, -3.8 //
      ]);

  static Sprite _bakeFruit(int stage, double k) =>
      Sprite.bake(Rect.fromLTRB(-9 * k, -12 * k, 9 * k, 9 * k), (c) {
        c.scale(k);
        const base = [0xFF6E9C3A, 0xFFE2B630, 0xFFFF9A1E];
        const sh = [0xFF2A4842, 0xFF7E4A3E, 0xFF9C2E44];
        const li = [0xFFB2D670, 0xFFFFEA8A, 0xFFFFE27A];
        final p = _fruitPath();
        _seg(c, 0, -5.5, 0.9, -8.6, _kOl, 2.6);
        _seg(c, 0, -5.5, 0.9, -8.6, 0xFF6A4630, 1.2);
        final lf = Bk.leaf(0.9, -8.2, -0.5, 6, 2.3);
        _cel(c, lf, 0xFF3E8A44, sd: 1.0, ld: 0.6, ow: 1.8);
        _cel(c, p, base[stage], sd: 2.2, ld: 1.3, shade: sh[stage], lit: li[stage], ow: 2.2);
        if (stage == 2) {
          c.save();
          c.clipPath(p);
          Bk.blurFill(c, _oval(0.6, 0.8, 2.8, 3.2), 0x99FFF0A0, 2.2);
          c.restore();
        }
        _spec(c, -1.9, -2.4, 1.4, 0.95, 0.92);
        _spec(c, 2.6, 2.8, 0.6, 1.0, 0.25);
      }, res: _res);

  // ---------------------------------------------------------------- seer bloom
  static Sprite _bakeBloomLeaves(int v) => Sprite.bake(const Rect.fromLTRB(-34, -26, 34, 22), (c) {
        final rng = ArtRng(907 + v * 29);
        Bk.ao(c, _oval(0, 2, 16, 8), blur: 4, a: 0.55);
        c.save();
        c.scale(1, 0.74);
        const n = 6;
        final ang = <double>[
          for (var i = 0; i < n; i++) -_pi * 0.92 + i / (n - 1) * _pi * 1.84 + v * 0.2 + rng.signed() * 0.15
        ];
        final idx = [for (var i = 0; i < n; i++) i]..sort((a, b) => math.sin(ang[a]).compareTo(math.sin(ang[b])));
        for (final i in idx) {
          final a = ang[i];
          final len = 22 + rng.next() * 9;
          final p = Bk.leaf(math.cos(a) * 2, math.sin(a) * 2 + 3, a, len, 4.6);
          _cel(c, p, 0xFF23786A, sd: 2.0, ld: 1.1, shade: 0xFF16304E, lit: 0xFF66CCA6, ow: 2.4);
        }
        c.restore();
      }, res: _res);

  static Path _lidU() => Path()
    ..moveTo(-15, -33)
    ..quadraticBezierTo(0, -51, 15, -33)
    ..quadraticBezierTo(0, -29.4, -15, -33)
    ..close();
  static Path _lidL() => Path()
    ..moveTo(-15, -33)
    ..quadraticBezierTo(0, -29.4, 15, -33)
    ..quadraticBezierTo(0, -17, -15, -33)
    ..close();
  static Path _seamP() => Path()
    ..moveTo(-14.4, -33)
    ..quadraticBezierTo(0, -29.6, 14.4, -33);

  static Sprite _bakeBud(bool glow) => Sprite.bake(const Rect.fromLTRB(-26, -60, 26, 6), (c) {
        if (glow) {
          _line(c, _seamP(), 0x6650F0FF, 4.0, blur: 2.4);
          _line(c, _seamP(), 0xFFC8FFFF, 0.9);
          Bk.blurFill(c, _oval(0, -31.2, 3.6, 1.6), 0x998FF8FF, 1.4);
          _fill(c, _oval(0, -31.2, 1.8, 0.8), 0xFFF4FFFF);
          c.save();
          c.clipPath(_lidU());
          for (final k in const [-0.55, 0.0, 0.55]) {
            _line(
                c,
                Path()
                  ..moveTo(k * 12, -31.6)
                  ..quadraticBezierTo(k * 13, -38, k * 8.5, -44),
                0x6670E8FF,
                0.9);
          }
          c.restore();
          return;
        }
        // stem
        final stem = Path()
          ..moveTo(-2.2, 0)
          ..quadraticBezierTo(-3.4, -14, -1.3, -28)
          ..lineTo(1.3, -28)
          ..quadraticBezierTo(-0.6, -14, 2.2, 0)
          ..close();
        _cel(c, stem, 0xFF2E7E5C, sd: 1.4, ld: 0.8, shade: 0xFF163A4C, lit: 0xFF7AD2A0, ow: 2.2);
        _cel(c, Bk.leaf(-1.4, -9, _pi + 0.55, 11, 3.6), 0xFF2A7A5C, sd: 1.2, ld: 0.7, ow: 2.0);
        _cel(c, Bk.leaf(0.6, -16, -0.55, 9.5, 3.2), 0xFF2A7A5C, sd: 1.2, ld: 0.7, ow: 2.0);
        // lotus petals behind the eye-bud
        for (final a in const [-_pi / 2 - 2.0, -_pi / 2 + 2.0, -_pi / 2 - 1.15, -_pi / 2 + 1.15, -_pi / 2 - 0.4, -_pi / 2 + 0.4]) {
          final d = (a + _pi / 2).abs();
          final l = d > 1.6 ? 11.0 : (d > 0.8 ? 15.0 : 17.0);
          _cel(c, Bk.leaf(0, -33, a, l, 5.6), 0xFF1F6E9C, sd: 1.8, ld: 1.0, shade: 0xFF16285A, lit: 0xFF62CDEB, ow: 2.2);
        }
        // eye-bud: upper and lower lids
        final u = _lidU(), l = _lidL();
        _outline(c, Path.combine(PathOperation.union, u, l), 2.8);
        _cel(c, l, 0xFF2468B0, sd: 2.4, ld: 0, shade: 0xFF1E2A66, ow: 0);
        _cel(c, u, 0xFF2E92D2, sd: 2.6, ld: 1.6, shade: 0xFF243474, lit: 0xFF9AEEFF, ow: 0);
        c.save();
        c.clipPath(u);
        for (final k in const [-0.55, 0.0, 0.55]) {
          _line(
              c,
              Path()
                ..moveTo(k * 12, -31.6)
                ..quadraticBezierTo(k * 13, -38, k * 8.5, -44),
              0x664AA8E0,
              0.9);
        }
        c.restore();
        // seam + lashes
        _line(c, _seamP(), 0xFF0C1430, 1.8);
        // eyelid crease
        final crease = Path()
          ..moveTo(-11, -35.6)
          ..quadraticBezierTo(0, -44, 11, -35.6);
        _line(c, crease, 0xFF16285E, 1.3);
        _line(c, crease.shift(const Offset(0, -1.1)), 0x889AEEFF, 0.8);
        // long lashes curling down from the seam
        for (var i = 0; i < 9; i++) {
          final x = -11.2 + i * 2.8;
          final y = -33 + 3.4 * (1 - (x / 14.4) * (x / 14.4));
          final lash = Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x * 1.12, y + 3.2, x * 1.3 + (x > 0 ? 1.2 : -1.2), y + 4.6);
          _line(c, lash, 0xFF0A1028, 1.35);
        }
        _spec(c, -6, -41, 3.2, 1.6, 0.9);
        _spec(c, 6.5, -24.5, 2.0, 0.9, 0.22);
      }, res: _res);

  static Sprite _bakeWilted() => Sprite.bake(const Rect.fromLTRB(-10, -24, 24, 6), (c) {
        final stem = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(2, -18, 12, -14)
          ..quadraticBezierTo(17, -11, 16, -5);
        _line(c, stem, _kOl, 4.2);
        _line(c, stem, 0xFF3E6048, 2.2);
        c.save();
        c.translate(16, -3);
        c.rotate(1.25);
        c.scale(0.42);
        c.translate(0, 33);
        final u = _lidU(), l = _lidL();
        _outline(c, Path.combine(PathOperation.union, u, l), 4.6);
        _cel(c, l, 0xFF2E4060, sd: 2.4, ld: 0, ow: 0);
        _cel(c, u, 0xFF3A5A78, sd: 2.6, ld: 1.4, ow: 0);
        _line(c, _seamP(), 0xFF0C1430, 2.4);
        c.restore();
      }, res: _res);

  // ---------------------------------------------------------------- crystal
  // bx, by, angle, length, width
  static const List<double> _prisms = [
    -1, -3, -_pi / 2 - 0.04, 37, 12.5, //
    9, -1, -_pi / 2 + 0.5, 28, 10,
    -9, 0, -_pi / 2 - 0.52, 26, 9.5,
    -15, 5, -_pi + 0.6, 17, 7.5,
    15, 5, -0.55, 16, 7,
    3, 7, -_pi / 2 + 0.22, 14, 7.5,
  ];

  /// mode 0 = body, 1 = crack glow, 2 = shattered stump.
  static Sprite _bakeCrystal(int v, int mode) => Sprite.bake(const Rect.fromLTRB(-34, -52, 34, 20), (c) {
        final rng = ArtRng(1301 + v * 53);
        if (mode != 1) {
          Bk.ao(c, _oval(1, 6, 24, 9), blur: 4, a: 0.65);
          _rock(c, 0, -4, 9.5, rng);
        }
        for (var i = 0; i < 6; i++) {
          final bx = _prisms[i * 5], by = _prisms[i * 5 + 1];
          final a = _prisms[i * 5 + 2] + rng.signed() * 0.12 + (v - 1) * 0.06;
          var len = _prisms[i * 5 + 3] * (0.88 + rng.next() * 0.22);
          final w = _prisms[i * 5 + 4];
          if (mode == 2) len *= 0.34 + rng.next() * 0.12;
          _prism(c, bx, by, a, len, w, mode, rng);
        }
        if (mode != 1) {
          _rock(c, -13, 10, 7.5, rng);
          _rock(c, 12, 11, 7, rng);
          _rock(c, 1, 13, 6.2, rng);
        }
      }, res: _res);

  static void _rock(Canvas c, double x, double y, double r, ArtRng rng) {
    final p = Bk.blob(x, y, r, rng, n: 7, wobble: 0.2, sy: 0.8);
    _cel(c, p, 0xFF3E3654, sd: 2.4, ld: 1.4, shade: 0xFF1A1630, lit: 0xFF7A6E9A, ow: 2.4);
  }

  static void _prism(Canvas c, double bx, double by, double a, double len, double w, int mode, ArtRng rng) {
    final ca = math.cos(a), sa = math.sin(a);
    final px = -sa, py = ca;
    final hw = w / 2;
    double ux(double u, double v) => bx + ca * u + px * v;
    double uy(double u, double v) => by + sa * u + py * v;
    final broken = mode == 2;
    final List<double> outline;
    if (broken) {
      outline = [
        ux(0, -hw), uy(0, -hw), ux(len, -hw), uy(len, -hw), //
        ux(len * 1.25, -hw * 0.2), uy(len * 1.25, -hw * 0.2),
        ux(len * 0.95, hw * 0.25), uy(len * 0.95, hw * 0.25),
        ux(len * 1.15, hw), uy(len * 1.15, hw), ux(0, hw), uy(0, hw),
      ];
    } else {
      outline = [
        ux(0, -hw), uy(0, -hw), ux(len * 0.72, -hw), uy(len * 0.72, -hw), //
        ux(len, 0), uy(len, 0), ux(len * 0.72, hw), uy(len * 0.72, hw), ux(0, hw), uy(0, hw),
      ];
    }
    final shape = Bk.poly(outline);
    if (mode == 1) {
      if (broken) return;
      // emissive cracks + core
      final cr = _crack(ux, uy, len, hw, rng);
      _line(c, cr, 0x99E070FF, 3.2, blur: 1.8);
      _line(c, cr, 0xFFFFE6FF, 0.9);
      _line(c, Path()..moveTo(ux(len * 0.1, 0), uy(len * 0.1, 0))..lineTo(ux(len * 0.8, 0), uy(len * 0.8, 0)),
          0x55C890FF, 2.6, blur: 2);
      return;
    }
    // which long face catches the light (light toward the top-left)
    final leftLit = (-px * -0.6 + -py * -0.8) > 0;
    final rl = len * (broken ? 1.0 : 0.72);
    final faceA = Bk.poly([
      ux(0, -hw), uy(0, -hw), ux(rl, -hw), uy(rl, -hw), //
      ux(len, 0), uy(len, 0), ux(0, 0), uy(0, 0)
    ]);
    final faceB = Bk.poly([
      ux(0, 0), uy(0, 0), ux(len, 0), uy(len, 0), //
      ux(rl, hw), uy(rl, hw), ux(0, hw), uy(0, hw)
    ]);
    const lit = 0xFFC8A4FF, mid = 0xFF8A56E8, dark = 0xFF3E2290;
    final cBroken = broken ? 0.45 : 0.0;
    _outline(c, shape, 2.6);
    _fill(c, shape, desatC(mid, cBroken));
    c.save();
    c.clipPath(shape);
    _fill(c, leftLit ? faceA : faceB, desatC(lit, cBroken));
    // cool shadow band on the lower-right edge
    _fill(c, Path.combine(PathOperation.difference, shape, shape.shift(const Offset(-1.6, -2.1))),
        desatC(dark, cBroken));
    // luminous core
    if (!broken) {
      Bk.blurFill(
          c,
          Path()
            ..moveTo(ux(len * 0.1, -hw * 0.25), uy(len * 0.1, -hw * 0.25))
            ..lineTo(ux(len * 0.8, 0), uy(len * 0.8, 0))
            ..lineTo(ux(len * 0.1, hw * 0.25), uy(len * 0.1, hw * 0.25))
            ..close(),
          0x66F0C8FF,
          2.2);
      // tip facet
      _fill(
          c,
          Bk.poly([
            ux(len * 0.72, -hw), uy(len * 0.72, -hw), ux(len, 0), uy(len, 0), //
            ux(len * 0.78, 0), uy(len * 0.78, 0)
          ]),
          0xFFEEDDFF);
    }
    // ridge
    _seg(c, ux(0, 0), uy(0, 0), ux(len, 0), uy(len, 0), 0x6624104E, 0.9);
    // crack (dark in the body)
    if (!broken) _line(c, _crack(ux, uy, len, hw, rng), 0xFF2A0E44, 1.0);
    c.restore();
    if (!broken) {
      final sv = leftLit ? -hw * 0.5 : hw * 0.5;
      _seg(c, ux(len * 0.3, sv), uy(len * 0.3, sv), ux(len * 0.64, sv), uy(len * 0.64, sv), 0xDDFFFFFF, 1.1);
    }
  }

  static Path _crack(double Function(double, double) ux, double Function(double, double) uy, double len, double hw,
      ArtRng rng) {
    final p = Path()..moveTo(ux(len * 0.18, -hw * 0.85), uy(len * 0.18, -hw * 0.85));
    var u = len * 0.18, v = -hw * 0.85;
    for (var k = 0; k < 4; k++) {
      u += len * (0.08 + rng.next() * 0.06);
      v = (k.isEven ? 1 : -1) * hw * (0.2 + rng.next() * 0.5);
      p.lineTo(ux(u, v), uy(u, v));
    }
    return p;
  }

  static Sprite _bakeShard() => Sprite.bake(const Rect.fromLTRB(-8, -4, 8, 4), (c) {
        final p = Bk.poly([-6.5, 0, -1.5, -2.6, 6.5, 0, -1.5, 2.6]);
        _outline(c, p, 1.8);
        _fill(c, p, 0xFF8A56E8);
        _fill(c, Bk.poly([-6.5, 0, -1.5, -2.6, 6.5, 0]), 0xFFC8A4FF);
        _seg(c, -3, -0.8, 3, -0.3, 0xDDFFFFFF, 0.7);
      }, res: _res);

  // ---------------------------------------------------------------- wind rune
  static Sprite _bakeSlab() => Sprite.bake(const Rect.fromLTRB(-46, -46, 46, 50), (c) {
        final rng = ArtRng(4242);
        Bk.ao(c, Bk.circle(3, 8, 40), blur: 5, a: 0.6);
        // front thickness
        final side = Bk.circle(0, 4.5, 39);
        _outline(c, side, 2.8);
        _fill(c, side, 0xFF1E2440);
        final top = Bk.circle(0, 0, 39);
        _cel(c, top, 0xFF4E6078, sd: 3.6, ld: 2.2, shade: 0xFF283252, lit: 0xFF96ACC6, ow: 2.4);
        c.save();
        c.clipPath(top);
        Bk.grain(c, top, rng, 90, 0.4, 1.3, 0xFF1A2036, 0.35);
        Bk.grain(c, top, rng, 40, 0.4, 1.0, 0xFFB8C8DA, 0.25);
        // recessed inner disc
        _fill(c, Bk.circle(0, 0, 29.5), 0x33101830);
        _line(c, Bk.circle(0, 0, 29.5).shift(const Offset(0.7, 0.9)), 0x8899B0C8, 0.9);
        // carved ring groove
        _line(c, Bk.circle(0, 0, 33.5), 0xFF151A2E, 2.4);
        _line(c, Bk.circle(0, 0, 33.5).shift(const Offset(-0.9, -1.1)), 0x55A0B6CE, 0.8);
        // rune notches around the ring
        for (var i = 0; i < 16; i++) {
          final a = i / 16 * 2 * _pi + 0.1;
          final ca = math.cos(a), sa = math.sin(a);
          if (i.isEven) {
            _seg(c, ca * 35, sa * 35, ca * 38, sa * 38, 0xFF151A2E, 1.4);
          } else {
            final d = Bk.poly([ca * 36.4 - sa * 1.3, sa * 36.4 + ca * 1.3, ca * 37.8, sa * 37.8, ca * 36.4 + sa * 1.3,
              sa * 36.4 - ca * 1.3, ca * 35, sa * 35]);
            _fill(c, d, 0xFF151A2E);
          }
        }
        // cracks
        for (var k = 0; k < 3; k++) {
          final a = rng.next() * 2 * _pi;
          var x = math.cos(a) * 38, y = math.sin(a) * 38;
          final p = Path()..moveTo(x, y);
          for (var j = 0; j < 4; j++) {
            x -= math.cos(a) * rng.range(2.5, 5) + rng.signed() * 2;
            y -= math.sin(a) * rng.range(2.5, 5) + rng.signed() * 2;
            p.lineTo(x, y);
          }
          _line(c, p, 0xCC121628, 0.9);
        }
        c.restore();
        // moss tufts on the rim
        for (final a in const [2.3, 3.9, 0.6]) {
          final mx = math.cos(a) * 37, my = math.sin(a) * 37;
          final m = Bk.blob(mx, my, 5.5, rng, n: 8, wobble: 0.25, sy: 0.7);
          _cel(c, m, 0xFF3E7E4A, sd: 1.6, ld: 1.0, shade: 0xFF1C3A44, lit: 0xFF8ACB66, ow: 2.0);
        }
      }, res: 2.5);

  static Path _arrowPath() {
    final shaft = Bk.poly([-21, -3.4, 10, -3.4, 10, 3.4, -21, 3.4]);
    final head = Bk.poly([8, -12.5, 28, 0, 8, 12.5, 12, 0]);
    final ch1 = Bk.poly([-31, -11, -26.5, -11, -17.5, 0, -26.5, 11, -31, 11, -22, 0]);
    return Path.combine(PathOperation.union, Path.combine(PathOperation.union, shaft, head), ch1);
  }

  static Sprite _bakeArrow(bool glow) => Sprite.bake(const Rect.fromLTRB(-36, -18, 34, 18), (c) {
        final p = _arrowPath();
        if (glow) {
          Bk.blurFill(c, p, 0xAA30E8C8, 3.2);
          _fill(c, p, 0xE08CFFEE);
          Bk.inner(c, p, 1.4, 0xFF1C8A84, 0.6);
          _line(c, Bk.poly([-18, 0, 22, 0], close: false), 0xFFEFFFFF, 0.9);
          return;
        }
        _line(c, p, 0xFF141A2C, 2.6);
        _fill(c, p, 0xFF141A2C);
        Bk.rim(c, p, -1.2, -1.4, 0xCC9AB2CC, 1.4, 0);
      }, res: 2.5);
}
