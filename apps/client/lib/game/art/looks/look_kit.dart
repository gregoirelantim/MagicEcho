// Small bake-time helpers shared by the v3 hero looks (cel style, light from
// Cel.lx / Cel.ly in sprite space). Shapes are built in sprite space (no
// canvas rotation) so the cel crescents always face the real light.
import 'dart:math' as math;
import 'dart:ui';

import '../art_kit.dart';
import '../cel_kit.dart';

class LK {
  /// Polygon from local (u, v) points placed at (x, y) and turned by [a].
  static Path rpoly(double x, double y, double a, List<double> uv, {bool close = true}) {
    final ca = math.cos(a), sa = math.sin(a);
    final p = Path();
    for (var i = 0; i < uv.length; i += 2) {
      final px = x + uv[i] * ca - uv[i + 1] * sa, py = y + uv[i] * sa + uv[i + 1] * ca;
      if (i == 0) {
        p.moveTo(px, py);
      } else {
        p.lineTo(px, py);
      }
    }
    if (close) p.close();
    return p;
  }

  /// True when the local -v side of a shape turned by [a] faces the light.
  static bool litNeg(double a) => (math.sin(a) * Cel.lx - math.cos(a) * Cel.ly) > 0;

  /// Faceted crystal shard from (x, y) along angle [a]: ink, two facets
  /// (lit / shadow), white ridge, emissive core and a tip glint.
  static void crystal(Canvas c, double x, double y, double a, double len, double w,
      {int lit = 0xFFD2F4FF, int dark = 0xFF3F94C6, int core = 0x7FE3FF, double ow = 1.0, bool glow = true}) {
    final hw = w / 2;
    final all = rpoly(x, y, a, [0, -hw * 0.7, len * 0.62, -hw, len, 0, len * 0.62, hw, 0, hw * 0.7]);
    Cel.ink(c, all, ow);
    final neg = rpoly(x, y, a, [0, -hw * 0.7, len * 0.62, -hw, len, 0, 0, 0]);
    final pos = rpoly(x, y, a, [0, 0, len, 0, len * 0.62, hw, 0, hw * 0.7]);
    final ln = litNeg(a);
    Cel.fill(c, neg, ln ? lit : dark);
    Cel.fill(c, pos, ln ? dark : lit);
    final ca = math.cos(a), sa = math.sin(a);
    if (glow) Cel.emitLine(c, Path()..moveTo(x + ca * len * 0.08, y + sa * len * 0.08)..lineTo(x + ca * len * 0.6, y + sa * len * 0.6), core, 0.7);
    Cel.seg(c, x + ca * len * 0.1, y + sa * len * 0.1, x + ca * len * 0.97, y + sa * len * 0.97, 0xDDFFFFFF, 0.45);
    // glint on the lit edge near the tip
    final gx = x + ca * len * 0.7 + (ln ? sa : -sa) * hw * 0.55, gy = y + sa * len * 0.7 - (ln ? ca : -ca) * hw * 0.55;
    Cel.spec(c, gx, gy, len * 0.09, 0.35, a, 0xCCFFFFFF);
  }

  /// Tapered ribbon along a polyline [pts] (x, y pairs), width [w0] -> [w1].
  static Path taper(List<double> pts, double w0, double w1) {
    final n = pts.length ~/ 2;
    final l = <double>[], r = <double>[];
    for (var i = 0; i < n; i++) {
      final x = pts[i * 2], y = pts[i * 2 + 1];
      final i0 = math.max(0, i - 1), i1 = math.min(n - 1, i + 1);
      var dx = pts[i1 * 2] - pts[i0 * 2], dy = pts[i1 * 2 + 1] - pts[i0 * 2 + 1];
      final d = math.sqrt(dx * dx + dy * dy) + 1e-6;
      dx /= d;
      dy /= d;
      final hw = (w0 + (w1 - w0) * i / (n - 1)) / 2;
      l
        ..add(x - dy * hw)
        ..add(y + dx * hw);
      r
        ..add(x + dy * hw)
        ..add(y - dx * hw);
    }
    final p = Path()..moveTo(l[0], l[1]);
    for (var i = 1; i < n; i++) {
      p.lineTo(l[i * 2], l[i * 2 + 1]);
    }
    for (var i = n - 1; i >= 0; i--) {
      p.lineTo(r[i * 2], r[i * 2 + 1]);
    }
    p.close();
    return p;
  }

  /// Rounded feather pointing along [a]: vane, darker split, gold-ish tip.
  static void feather(Canvas c, double x, double y, double a, double len, double w, int col, int tip,
      {double ow = 0.8}) {
    final ca = math.cos(a), sa = math.sin(a);
    final p = Bk.leaf(x, y, a, len, w);
    Cel.part(c, p, col, ow: ow, d: w * 0.35, h: w * 0.2);
    c.save();
    c.clipPath(p);
    Cel.fill(c, Bk.circle(x + ca * len, y + sa * len, len * 0.3), tip);
    c.restore();
    Cel.seg(c, x + ca * len * 0.08, y + sa * len * 0.08, x + ca * len * 0.9, y + sa * len * 0.9, Cel.hi(col, 0.5), 0.35);
    // notch
    final nx = x + ca * len * 0.55, ny = y + sa * len * 0.55;
    Cel.seg(c, nx - sa * w * 0.5, ny + ca * w * 0.5, nx + ca * len * 0.08 - sa * w * 0.15, ny + sa * len * 0.08 + ca * w * 0.15,
        kInk, 0.4);
  }

  /// Stitched dashes along a path.
  static void dashes(Canvas c, Path p, int col, double w, [double on = 1.3, double off = 1.3]) {
    final d = Path();
    for (final m in p.computeMetrics()) {
      for (var s = 0.0; s < m.length; s += on + off) {
        d.addPath(m.extractPath(s, s + on), Offset.zero);
      }
    }
    Cel.stroke(c, d, col, w);
  }

  /// Small rivet / stud.
  static void stud(Canvas c, double x, double y, double r, int col) {
    Cel.part(c, Bk.circle(x, y, r), col, ow: 0.45, d: r * 0.5, h: r * 0.3);
  }
}
