// Team bases (MOBA phase): a round stone platform with team-coloured runes,
// a floating fountain crystal, the barrier shimmer seen by enemies, fountain
// bolts, the recall light column, and the drake pit at the map centre.
//
// Same rules as the other art files: static parts are baked once into
// sprites (outline + cel shading, light from the top-left); only additive
// glows, a few arcs and motes are drawn live.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';

class BaseArt {
  BaseArt._();

  static const double _r = 240; // GameConfig.baseRadius
  static const double _pi = math.pi;

  /// Rune colour per team (own base: ally blue, see [ownRgb]).
  static const List<int> teamRgb = [
    0xFF6B5A, 0xFFB347, 0xF2E35C, 0x9BE35A, 0x4FE0A6, 0x4FD8E8, 0x5AA8FF, 0x8C7CFF,
    0xC77DFF, 0xFF7CC8, 0xE8A47C, 0xB8E07C, 0x7CE0C8, 0x7CB8E0, 0xB89CE0, 0xE07C9C,
  ];
  static const int ownRgb = 0x6CC8FF;

  static final Map<int, Sprite> _platforms = {};
  static final Map<int, Sprite> _crystals = {};
  static Sprite? _pit;
  static final Paint _sp = Paint()..filterQuality = FilterQuality.low;
  static final Paint _addS = Paint()
    ..isAntiAlias = true
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Paint _f = Paint()..isAntiAlias = true;

  // ------------------------------------------------------------------ platform

  static Sprite _bakePlatform(int rgb) {
    const m = _r + 34;
    return Sprite.bake(const Rect.fromLTRB(-m, -m, m, m + 10), (c) {
      final rng = ArtRng(rgb);
      // soft drop shadow
      Bk.blurFill(c, Bk.circle(4, 10, _r + 8), 0x88060A14, 14);
      // outer ring of fitted stone blocks
      final outer = Bk.circle(0, 0, _r);
      Bk.ol(c, outer, 6);
      Bk.dome(c, outer, 0, 0, _r, 0xFF555B66, hi: 0.18, lo: 0.45, fx: -_r * 0.4, fy: -_r * 0.5);
      const blocks = 28;
      for (var i = 0; i < blocks; i++) {
        final a0 = i / blocks * 2 * _pi, a1 = (i + 1) / blocks * 2 * _pi;
        final p = Path()
          ..addArc(Rect.fromCircle(center: Offset.zero, radius: _r - 3), a0 + 0.012, a1 - a0 - 0.024)
          ..arcTo(Rect.fromCircle(center: Offset.zero, radius: _r * 0.84), a1 - 0.012, -(a1 - a0 - 0.024), false)
          ..close();
        final shade = 0.08 + rng.next() * 0.16;
        Bk.solid(c, p, lightC(0xFF5E6470, shade));
        Bk.line(c, p, 0x55151820, 1.6);
        // top-left lit lip
        final lit = math.cos(a0 - (-2.2));
        if (lit > 0.2) {
          Bk.s.color = Color.fromRGBO(255, 248, 230, 0.18 * lit);
          Bk.s.strokeWidth = 2;
          c.drawArc(Rect.fromCircle(center: Offset.zero, radius: _r - 5), a0 + 0.03, a1 - a0 - 0.06, false, Bk.s);
        }
      }
      // inner floor: pale flagstones in two rings
      final floor = Bk.circle(0, 0, _r * 0.84);
      Bk.dome(c, floor, 0, 0, _r * 0.84, 0xFF7C786F, hi: 0.2, lo: 0.4, fx: -60, fy: -80);
      for (final ring in const [(0.84, 0.58, 16), (0.58, 0.3, 10)]) {
        final n = ring.$3;
        for (var i = 0; i < n; i++) {
          final a0 = (i + (ring.$3 == 10 ? 0.5 : 0)) / n * 2 * _pi, a1 = a0 + 2 * _pi / n;
          final p = Path()
            ..addArc(Rect.fromCircle(center: Offset.zero, radius: _r * ring.$1 - 4), a0 + 0.02, a1 - a0 - 0.04)
            ..arcTo(Rect.fromCircle(center: Offset.zero, radius: _r * ring.$2 + 4), a1 - 0.02, -(a1 - a0 - 0.04), false)
            ..close();
          Bk.solid(c, p, withA(rng.next() < 0.5 ? 0xFF9A978F : 0xFF7E7C78, 0.55 + rng.next() * 0.35));
          Bk.line(c, p, 0x40202024, 1.2);
        }
      }
      // moss and cracks
      for (var i = 0; i < 9; i++) {
        final a = rng.next() * 2 * _pi, d = _r * (0.35 + rng.next() * 0.55);
        Bk.blurFill(c, Bk.blob(math.cos(a) * d, math.sin(a) * d, 10 + rng.next() * 14, rng), 0x664E7A3E, 3);
      }
      // team rune circle
      final rc = 0xFF000000 | rgb;
      Bk.s
        ..shader = null
        ..strokeWidth = 5
        ..color = Color(darkC(rc, 0.55));
      c.drawCircle(Offset.zero, _r * 0.7, Bk.s);
      Bk.s
        ..strokeWidth = 2.4
        ..color = Color(rc);
      c.drawCircle(Offset.zero, _r * 0.7, Bk.s);
      c.drawCircle(Offset.zero, _r * 0.64, Bk.s..strokeWidth = 1.4);
      for (var i = 0; i < 8; i++) {
        final a = i / 8 * 2 * _pi + _pi / 8;
        final x = math.cos(a) * _r * 0.67, y = math.sin(a) * _r * 0.67;
        final glyph = Bk.poly([x - 9, y, x, y - 13, x + 9, y, x, y + 13]);
        Bk.solid(c, glyph, darkC(rc, 0.6));
        Bk.line(c, glyph, rc, 2);
        Bk.seg(c, x - 4, y, x + 4, y, lightC(rc, 0.4), 2);
      }
      // central dais (hexagon)
      final hex = <double>[];
      for (var i = 0; i < 6; i++) {
        final a = i / 6 * 2 * _pi + _pi / 6;
        hex..add(math.cos(a) * 62)..add(math.sin(a) * 58);
      }
      final dais = Bk.poly(hex);
      Bk.ol(c, dais, 5);
      Bk.dome(c, dais, 0, 0, 62, 0xFF6E7078, hi: 0.3, lo: 0.4, fx: -20, fy: -24);
      final inner = Bk.circle(0, 0, 36);
      Bk.solid(c, inner, darkC(rc, 0.7));
      Bk.line(c, inner, rc, 2.4);
    });
  }

  /// The platform under everything (ground layer).
  static void platform(Canvas c, double x, double y, int rgb, double time, {required bool active}) {
    final spr = _platforms[rgb] ??= _bakePlatform(rgb);
    _sp.color = const Color(0xFFFFFFFF);
    spr.drawAt(c, x, y, _sp);
    if (!active) return;
    // living runes: a slow pulse running around the circle
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * 2 * _pi + _pi / 8;
      final k = 0.5 + 0.5 * math.sin(time * 1.6 - i * 0.8);
      Fx.glow(c, x + math.cos(a) * _r * 0.67, y + math.sin(a) * _r * 0.67, 20 + 8 * k, rgb, 0.18 + 0.3 * k);
    }
    _addS
      ..strokeWidth = 3
      ..color = Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 0.25);
    final a0 = time * 0.5;
    c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: _r * 0.7), a0, _pi * 0.6, false, _addS);
    c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: _r * 0.7), a0 + _pi, _pi * 0.6, false, _addS);
  }

  // ------------------------------------------------------------------ crystal

  static Sprite _bakeCrystal(int rgb) {
    return Sprite.bake(const Rect.fromLTRB(-40, -110, 40, 20), (c) {
      final rc = 0xFF000000 | rgb;
      final body = Bk.poly([0, -100, 22, -52, 14, 0, 0, 10, -14, 0, -22, -52]);
      Bk.ol(c, body, 5);
      Bk.lin(c, body, const Offset(-22, -100), const Offset(22, 10), [lightC(rc, 0.75), lightC(rc, 0.25), darkC(rc, 0.35)]);
      // facets
      final left = Bk.poly([0, -100, -22, -52, -14, 0, 0, 10, 0, -52]);
      Bk.solid(c, left, withA(0xFFFFFFFF, 0.22));
      final right = Bk.poly([0, -100, 22, -52, 0, -52]);
      Bk.solid(c, right, withA(lightC(rc, 0.85), 0.5));
      Bk.line(c, Bk.poly([0, -100, 0, 10], close: false), withA(0xFFFFFFFF, 0.35), 1.6);
      Bk.line(c, Bk.poly([-22, -52, 0, -52, 22, -52], close: false), withA(darkC(rc, 0.5), 0.6), 1.4);
      Bk.spec(c, -7, -70, 4, 14, 0.7);
    }, res: 3);
  }

  /// Floating fountain crystal over the dais (drawn before the heroes).
  static void fountain(Canvas c, double x, double y, int rgb, double time, {required bool active}) {
    final bob = active ? math.sin(time * 2) * 4 : 0.0;
    Fx.shadow(c, x, y + 6, 26, 12, active ? 0.55 : 0.8);
    if (active) {
      Fx.glowOval(c, x, y, 90, 60, rgb, 0.35 + 0.1 * math.sin(time * 3));
      Fx.glow(c, x, y - 52 + bob, 70, rgb, 0.4);
    }
    final spr = _crystals[active ? rgb : 0x8A8F9A] ??= _bakeCrystal(active ? rgb : 0x8A8F9A);
    _sp.color = const Color(0xFFFFFFFF);
    spr.drawAt(c, x, y - 18 + bob, _sp);
    if (!active) return;
    Fx.flare(c, x - 4, y - 104 + bob, 14 + 3 * math.sin(time * 5), 0xFFFFFF, 0.6);
    for (var i = 0; i < 5; i++) {
      final k = (time * 0.35 + i / 5) % 1.0;
      final a = i * 1.3 + time;
      Fx.glow(c, x + math.cos(a) * (30 + 10 * k), y - 10 - k * 90, 4 * (1 - k) + 1.5, rgb, (1 - k) * 0.9);
    }
  }

  // ------------------------------------------------------------------ barrier

  /// Shimmering wall around an enemy base (only enemies are stopped by it).
  static void barrier(Canvas c, double x, double y, int rgb, double time) {
    final o = Offset(x, y);
    final cr = (rgb >> 16) & 255, cg = (rgb >> 8) & 255, cb = rgb & 255;
    // inner haze band
    _addS
      ..strokeWidth = 26
      ..color = Color.fromRGBO(cr, cg, cb, 0.07);
    c.drawCircle(o, _r - 10, _addS);
    // shimmer: segments whose brightness travels around the ring
    const n = 36;
    for (var i = 0; i < n; i++) {
      final a0 = i / n * 2 * _pi;
      final k = 0.5 + 0.5 * math.sin(time * 3 + i * 0.7) * math.sin(time * 1.3 - i * 0.31);
      _addS
        ..strokeWidth = 4 + 4 * k
        ..color = Color.fromRGBO(cr, cg, cb, 0.4 + 0.6 * k);
      c.drawArc(Rect.fromCircle(center: o, radius: _r), a0, 2 * _pi / n * 0.8, false, _addS);
    }
    _s
      ..strokeWidth = 2.5
      ..color = Color.fromRGBO(cr, cg, cb, 0.75);
    c.drawCircle(o, _r + 5, _s);
    // a faint dome of light over the platform
    _f.color = Color.fromRGBO(cr, cg, cb, 0.07 + 0.03 * math.sin(time * 2));
    c.drawCircle(o, _r, _f);
    // hexagon lattice hint: a few rising sparks
    for (var i = 0; i < 6; i++) {
      final a = i / 6 * 2 * _pi + time * 0.2;
      final k = (time * 0.6 + i / 6) % 1.0;
      Fx.glow(c, x + math.cos(a) * _r, y + math.sin(a) * _r - k * 40, 6 * (1 - k) + 2, rgb, (1 - k) * 0.8);
    }
  }

  /// Dashed danger ring: the fountain's reach (shown to nearby enemies).
  static void fountainReach(Canvas c, double x, double y, double r, int rgb, double alpha, double time) {
    if (alpha <= 0.01) return;
    _s
      ..strokeWidth = 4
      ..color = Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 0.6 * alpha);
    const n = 48;
    final off = time * 0.15;
    for (var i = 0; i < n; i += 2) {
      c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r), off + i / n * 2 * _pi, 2 * _pi / n, false, _s);
    }
    _f.color = Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 0.05 * alpha);
    c.drawCircle(Offset(x, y), r, _f);
  }

  // ------------------------------------------------------------------ bolts

  /// Fountain bolt from the crystal tip to the target, [t] 0..1 (age / life).
  static void bolt(Canvas c, double x1, double y1, double x2, double y2, int rgb, double t, int seed) {
    final a = (1 - t).clamp(0.0, 1.0);
    final sx = x1, sy = y1 - 110;
    final dx = x2 - sx, dy = y2 - sy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    final nx = -dy / len, ny = dx / len;
    final path = Path()..moveTo(sx, sy);
    const segs = 9;
    for (var i = 1; i < segs; i++) {
      final k = i / segs;
      final j = (hash2(seed, i) % 1000 / 1000 - 0.5) * 46 * math.sin(k * _pi);
      path.lineTo(sx + dx * k + nx * j, sy + dy * k + ny * j);
    }
    path.lineTo(x2, y2);
    final cr = (rgb >> 16) & 255, cg = (rgb >> 8) & 255, cb = rgb & 255;
    _addS
      ..strokeWidth = 16
      ..color = Color.fromRGBO(cr, cg, cb, 0.25 * a);
    c.drawPath(path, _addS);
    _addS
      ..strokeWidth = 5
      ..color = Color.fromRGBO(255, 255, 255, 0.9 * a);
    c.drawPath(path, _addS);
    Fx.glow(c, x2, y2, 70, rgb, 0.8 * a);
    Fx.flare(c, x2, y2, 40, 0xFFFFFF, a);
    Fx.glow(c, sx, sy, 40, rgb, 0.7 * a);
  }

  /// Ripple where an enemy shot hits a barrier, [t] 0..1.
  static void ripple(Canvas c, double x, double y, int rgb, double t) {
    final a = (1 - t).clamp(0.0, 1.0);
    _addS
      ..strokeWidth = 5 * a + 1
      ..color = Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 0.8 * a);
    c.drawCircle(Offset(x, y), 14 + 40 * t, _addS);
    Fx.glow(c, x, y, 34, rgb, 0.6 * a);
  }

  // ------------------------------------------------------------------ recall

  /// Recall channel: ground circle, light column growing with [p] (0..1).
  static void recallColumn(Canvas c, double x, double y, double p, double time, int rgb) {
    final o = Offset(x, y);
    final cr = (rgb >> 16) & 255, cg = (rgb >> 8) & 255, cb = rgb & 255;
    _addS
      ..strokeWidth = 4
      ..color = Color.fromRGBO(cr, cg, cb, 0.5 + 0.3 * p);
    c.drawArc(Rect.fromCircle(center: o, radius: 52), -_pi / 2, 2 * _pi * p, false, _addS);
    Fx.glowOval(c, x, y, 70, 40, rgb, 0.25 + 0.35 * p);
    Fx.shaft(c, x, y, 54 + 30 * p, 120 + 260 * p, rgb, 0.5 + 0.6 * p);
    for (var i = 0; i < 8; i++) {
      final k = (time * 0.8 + i / 8) % 1.0;
      final a = i * 0.785 + time * 3;
      final rr = 46 * (1 - k * 0.6);
      Fx.glow(c, x + math.cos(a) * rr, y + math.sin(a) * rr * 0.5 - k * (80 + 160 * p), 4 + 3 * p, rgb, (1 - k) * (0.4 + 0.6 * p));
    }
  }

  /// Arrival / departure flash of a recall, [t] 0..1.
  static void recallFlash(Canvas c, double x, double y, int rgb, double t) {
    final a = (1 - t).clamp(0.0, 1.0);
    Fx.shaft(c, x, y, 120 * a + 20, 420, rgb, a);
    Fx.glow(c, x, y, 120 * (0.5 + t), rgb, 0.9 * a);
    _addS
      ..strokeWidth = 6 * a + 1
      ..color = Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, a);
    c.drawCircle(Offset(x, y), 30 + 90 * t, _addS);
  }

  // ------------------------------------------------------------------ drake pit

  static Sprite _bakePit() {
    const m = 320.0;
    return Sprite.bake(const Rect.fromLTRB(-m, -m, m, m), (c) {
      final rng = ArtRng(77);
      // scorched basin
      Bk.blurFill(c, Bk.circle(0, 0, 300), 0x66140A1E, 30);
      Bk.blurFill(c, Bk.circle(0, 0, 250), 0x7A1A1024, 18);
      // cracked stone floor ring
      for (var i = 0; i < 22; i++) {
        final a = rng.next() * 2 * _pi, d = 60 + rng.next() * 190;
        final p = Bk.blob(math.cos(a) * d, math.sin(a) * d, 16 + rng.next() * 22, rng, sy: 0.8);
        Bk.solid(c, p, withA(0xFF3A3346, 0.5 + rng.next() * 0.3));
        Bk.line(c, p, 0x55100A16, 1.4);
      }
      // violet rune circle
      Bk.s
        ..shader = null
        ..strokeWidth = 6
        ..color = const Color(0xAA2A1240);
      c.drawCircle(Offset.zero, 230, Bk.s);
      Bk.s
        ..strokeWidth = 2.5
        ..color = const Color(0xFFB07CFF);
      c.drawCircle(Offset.zero, 230, Bk.s);
      c.drawCircle(Offset.zero, 214, Bk.s..strokeWidth = 1.2);
      for (var i = 0; i < 12; i++) {
        final a = i / 12 * 2 * _pi;
        final x = math.cos(a) * 222, y = math.sin(a) * 222;
        final g = Bk.poly([x - 7, y - 7, x + 7, y - 7, x, y + 9]);
        Bk.solid(c, g, 0xFF2A1240);
        Bk.line(c, g, 0xFFC9A0FF, 1.8);
      }
      // claw marks
      for (var i = 0; i < 4; i++) {
        final a = rng.next() * 2 * _pi, d = 100 + rng.next() * 80;
        final cx = math.cos(a) * d, cy = math.sin(a) * d;
        for (var k = -1; k <= 1; k++) {
          Bk.seg(c, cx + k * 9 - 20, cy - 16, cx + k * 9 + 20, cy + 16, 0x99100816, 4);
        }
      }
    });
  }

  /// The drake pit (ground layer). [up]: a drake is there; [tier] 1..3.
  static void drakePit(Canvas c, double x, double y, double time, {required bool up, int tier = 1}) {
    final spr = _pit ??= _bakePit();
    _sp.color = const Color(0xFFFFFFFF);
    spr.drawAt(c, x, y, _sp);
    final k = 0.5 + 0.5 * math.sin(time * 1.4);
    final rgb = switch (tier) { 3 => 0xFF7CE0, 2 => 0xD07CFF, _ => 0xA87CFF };
    final a = up ? 0.35 + 0.25 * k : 0.12 + 0.06 * k;
    for (var i = 0; i < 12; i++) {
      final ang = i / 12 * 2 * _pi;
      final kk = 0.5 + 0.5 * math.sin(time * 2 - i * 0.6);
      Fx.glow(c, x + math.cos(ang) * 222, y + math.sin(ang) * 222, 16 + 6 * kk, rgb, a * (0.5 + kk));
    }
    if (up) Fx.glowOval(c, x, y, 220, 160, rgb, 0.12 + 0.06 * k);
  }
}
