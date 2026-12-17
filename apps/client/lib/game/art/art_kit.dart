// Shared helpers for the procedural art (colours, RNG, sprite baking, glows).
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui';

/// Dark silhouette-edge colour (drawn thin and translucent, never cartoon-thick).
const int kOutline = 0xFF0B0A0E;

/// Sprite pixels per world unit when baking.
const double kSpriteRes = 2.0;

/// World light direction (unit vector pointing TOWARD the light: top-left).
const double kLightX = -0.6;
const double kLightY = -0.8;

/// Deterministic RNG that behaves the same on VM and web (Park-Miller).
class ArtRng {
  int _s;
  ArtRng(int seed) : _s = (seed.abs() % 2147483646) + 1 {
    next();
    next();
  }
  double next() {
    _s = (_s * 48271) % 2147483647;
    return (_s - 1) / 2147483646;
  }

  double range(double a, double b) => a + (b - a) * next();
  int nextInt(int n) => (next() * n).floor().clamp(0, n - 1);
  double signed() => next() * 2 - 1;
}

/// Small integer hash (web safe).
int hash2(int a, int b) {
  var h = (a * 73856 + b * 19349 + 83492791) % 2147483647;
  h = (h * 48271) % 2147483647;
  return h;
}

// ------------------------------------------------------------------ colours
int mixC(int a, int b, double t) {
  if (t <= 0) return a;
  if (t >= 1) return b;
  final aa = (a >> 24) & 0xff, ar = (a >> 16) & 0xff, ag = (a >> 8) & 0xff, ab = a & 0xff;
  final ba = (b >> 24) & 0xff, br = (b >> 16) & 0xff, bg = (b >> 8) & 0xff, bb = b & 0xff;
  final na = (aa + (ba - aa) * t).round();
  final nr = (ar + (br - ar) * t).round();
  final ng = (ag + (bg - ag) * t).round();
  final nb = (ab + (bb - ab) * t).round();
  return (na << 24) | (nr << 16) | (ng << 8) | nb;
}

/// Darken toward a cold blue-teal shadow colour (keeps alpha).
int darkC(int c, double k) => mixC(c, (c & 0xFF000000) | 0x091116, k);

/// Lighten toward a pale, slightly cool moonlight white (keeps alpha).
int lightC(int c, double k) => mixC(c, (c & 0xFF000000) | 0xF2EEE6, k);

/// Desaturate toward the colour's own luminance (keeps alpha).
int desatC(int c, double k) {
  final r = (c >> 16) & 0xff, g = (c >> 8) & 0xff, b = c & 0xff;
  final l = (r * 0.3 + g * 0.59 + b * 0.11).round();
  return mixC(c, (c & 0xFF000000) | (l << 16) | (l << 8) | l, k);
}

/// Replace alpha.
int withA(int c, double a) => (c & 0xFFFFFF) | (((a.clamp(0.0, 1.0)) * 255).round() << 24);

Color col(int c) => Color(c);

// ------------------------------------------------------------------ sprites
/// A pre-rendered picture positioned in a local coordinate frame.
class Sprite {
  final ui.Image image;
  final Rect src;
  final Rect dst;
  Sprite(this.image, this.dst)
      : src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  void draw(Canvas c, Paint p) => c.drawImageRect(image, src, dst, p);

  /// Draws with the local origin moved to (x, y).
  void drawAt(Canvas c, double x, double y, Paint p) {
    c.drawImageRect(image, src, dst.shift(Offset(x, y)), p);
  }

  /// Draws scaled around the local origin, placed at (x, y).
  void drawScaled(Canvas c, double x, double y, double s, Paint p) {
    c.drawImageRect(
        image,
        src,
        Rect.fromLTRB(x + dst.left * s, y + dst.top * s, x + dst.right * s,
            y + dst.bottom * s),
        p);
  }

  /// Renders [paint] (drawing in local world units) into an image covering [bounds].
  static Sprite bake(Rect bounds, void Function(Canvas c) paint,
      {double res = kSpriteRes}) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(res);
    c.translate(-bounds.left, -bounds.top);
    paint(c);
    final pic = rec.endRecording();
    final w = math.max(1, (bounds.width * res).ceil());
    final h = math.max(1, (bounds.height * res).ceil());
    final img = pic.toImageSync(w, h);
    pic.dispose();
    return Sprite(img, Rect.fromLTWH(bounds.left, bounds.top, w / res, h / res));
  }
}

// ------------------------------------------------------------------ live fx
class Fx {
  static final Map<int, Paint> _glow = {};
  static final Map<int, Paint> _soft = {};
  static Paint? _shadow;

  /// Additive radial glow paint of colour [rgb], unit radius at the origin.
  static Paint glowPaint(int rgb) {
    return _glow.putIfAbsent(rgb & 0xFFFFFF, () {
      final c = Color(0xFF000000 | rgb);
      return Paint()
        ..blendMode = BlendMode.plus
        ..shader = rg(Offset.zero, 1, [
          c,
          c.withOpacity(0.45),
          c.withOpacity(0.12),
          c.withOpacity(0),
        ], const [
          0,
          0.25,
          0.6,
          1
        ]);
    });
  }

  /// Normal-blend radial blob (for tinted soft shapes).
  static Paint softPaint(int rgb) {
    return _soft.putIfAbsent(rgb & 0xFFFFFF, () {
      final c = Color(0xFF000000 | rgb);
      return Paint()
        ..shader = rg(Offset.zero, 1, [
          c,
          c.withOpacity(0.6),
          c.withOpacity(0),
        ], const [
          0,
          0.5,
          1
        ]);
    });
  }

  static void glow(Canvas c, double x, double y, double r, int rgb, [double a = 1]) {
    if (a <= 0.004 || r <= 0) return;
    final p = glowPaint(rgb);
    p.color = Color.fromRGBO(255, 255, 255, a > 1 ? 1 : a);
    c.save();
    c.translate(x, y);
    c.scale(r);
    c.drawCircle(Offset.zero, 1, p);
    c.restore();
  }

  static void glowOval(Canvas c, double x, double y, double rx, double ry, int rgb,
      [double a = 1]) {
    if (a <= 0.004) return;
    final p = glowPaint(rgb);
    p.color = Color.fromRGBO(255, 255, 255, a > 1 ? 1 : a);
    c.save();
    c.translate(x, y);
    c.scale(rx, ry);
    c.drawCircle(Offset.zero, 1, p);
    c.restore();
  }

  static void soft(Canvas c, double x, double y, double r, int rgb, [double a = 1]) {
    if (a <= 0.004) return;
    final p = softPaint(rgb);
    p.color = Color.fromRGBO(255, 255, 255, a > 1 ? 1 : a);
    c.save();
    c.translate(x, y);
    c.scale(r);
    c.drawCircle(Offset.zero, 1, p);
    c.restore();
  }

  static Paint? _shaftP;
  static final Paint _flareP = Paint()
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  /// Thin vertical light shaft rising from (x, y) (additive): [w] base width,
  /// [h] height (world up = -y).
  static void shaft(Canvas c, double x, double y, double w, double h, int rgb, [double a = 1]) {
    if (a <= 0.004) return;
    final p = _shaftP ??= Paint()
      ..blendMode = BlendMode.plus
      ..shader = lg(Offset.zero, const Offset(0, -1), const [
        Color(0xFFFFFFFF),
        Color(0x55FFFFFF),
        Color(0x00FFFFFF),
      ], const [
        0,
        0.35,
        1
      ]);
    final cr = (rgb >> 16) & 0xff, cg = (rgb >> 8) & 0xff, cb = rgb & 0xff;
    c.save();
    c.translate(x, y);
    c.scale(1, h);
    for (var i = 0; i < 3; i++) {
      final k = const [1.0, 0.55, 0.2][i];
      final aa = a * const [0.16, 0.24, 0.55][i];
      p.color = Color.fromRGBO(cr, cg, cb, aa > 1 ? 1 : aa);
      p.colorFilter = null;
      final hw = w * k / 2;
      c.drawRect(Rect.fromLTRB(-hw, -1, hw, 0), p);
    }
    c.restore();
  }

  /// Thin 4-point lens glint (additive strokes).
  static void flare(Canvas c, double x, double y, double r, int rgb, [double a = 1, double rot = 0]) {
    if (a <= 0.004) return;
    final cr = (rgb >> 16) & 0xff, cg = (rgb >> 8) & 0xff, cb = rgb & 0xff;
    final ca = math.cos(rot), sa = math.sin(rot);
    _flareP
      ..strokeWidth = math.max(0.6, r * 0.08)
      ..color = Color.fromRGBO(cr, cg, cb, a > 1 ? 1 : a);
    c.drawLine(Offset(x - ca * r, y - sa * r), Offset(x + ca * r, y + sa * r), _flareP);
    c.drawLine(Offset(x + sa * r * 0.6, y - ca * r * 0.6), Offset(x - sa * r * 0.6, y + ca * r * 0.6), _flareP);
    glow(c, x, y, r * 0.45, rgb, a * 0.8);
  }

  static final Map<int, Sprite> _blurOvals = {};
  static final Paint _blurOvalP = Paint()..filterQuality = FilterQuality.low;

  /// A Gaussian-blurred oval ([sigma] in local units) of colour [rgb],
  /// faded by [a]: rasterised once per shape and drawn as an image. Same
  /// pixels as an oval with a blur mask filter, without a blur pass on the
  /// GPU every frame.
  static void blurOval(Canvas c, Rect r, double sigma, int rgb, double a) {
    if (a <= 0.004) return;
    final key = Object.hash(r.width, r.height, sigma, rgb);
    final sp = _blurOvals[key] ??= () {
      final m = sigma * 3 + 1;
      final hw = r.width / 2, hh = r.height / 2;
      return Sprite.bake(Rect.fromLTRB(-hw - m, -hh - m, hw + m, hh + m), (cc) {
        cc.drawOval(
            Rect.fromLTRB(-hw, -hh, hw, hh),
            Paint()
              ..color = Color(0xFF000000 | rgb)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma));
      });
    }();
    _blurOvalP.color = Color.fromRGBO(255, 255, 255, a > 1 ? 1 : a);
    sp.drawAt(c, r.center.dx, r.center.dy, _blurOvalP);
  }

  /// Soft cast shadow (ellipse) on the ground.
  static void shadow(Canvas c, double x, double y, double rx, double ry, [double a = 1]) {
    final p = _shadow ??= Paint()
      ..shader = rg(Offset.zero, 1, const [
        Color(0x8C0A1030),
        Color(0x500A1030),
        Color(0x000A1030),
      ], const [
        0,
        0.6,
        1
      ]);
    p.color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0));
    c.save();
    c.translate(x, y);
    c.scale(rx, ry);
    c.drawCircle(Offset.zero, 1, p);
    c.restore();
  }
}

// ------------------------------------------------------------------ baking toolkit
/// Helpers used while baking sprites (allocation is fine here).
class Bk {
  static final Paint f = Paint()..isAntiAlias = true;
  static final Paint s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static Path oval(double cx, double cy, double rx, double ry) =>
      Path()..addOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2));

  static Path circle(double cx, double cy, double r) => oval(cx, cy, r, r);

  static Path poly(List<double> xy, {bool close = true}) {
    final p = Path()..moveTo(xy[0], xy[1]);
    for (var i = 2; i + 1 < xy.length; i += 2) {
      p.lineTo(xy[i], xy[i + 1]);
    }
    if (close) p.close();
    return p;
  }

  /// Smooth closed blob through points (quadratic midpoints).
  static Path smooth(List<double> xy) {
    final n = xy.length ~/ 2;
    final p = Path();
    double mx(int i) => (xy[(i % n) * 2] + xy[((i + 1) % n) * 2]) / 2;
    double my(int i) => (xy[(i % n) * 2 + 1] + xy[((i + 1) % n) * 2 + 1]) / 2;
    p.moveTo(mx(0), my(0));
    for (var i = 1; i <= n; i++) {
      p.quadraticBezierTo(xy[(i % n) * 2], xy[(i % n) * 2 + 1], mx(i), my(i));
    }
    p.close();
    return p;
  }

  /// Wobbly circle-ish blob.
  static Path blob(double cx, double cy, double r, ArtRng rng,
      {int n = 10, double wobble = 0.18, double sy = 1}) {
    final pts = <double>[];
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final rr = r * (1 + rng.signed() * wobble);
      pts..add(cx + math.cos(a) * rr)..add(cy + math.sin(a) * rr * sy);
    }
    return smooth(pts);
  }

  /// Pointed leaf from (x, y) along angle [a].
  static Path leaf(double x, double y, double a, double len, double wid) {
    final ca = math.cos(a), sa = math.sin(a);
    Offset t(double u, double v) => Offset(x + ca * u - sa * v, y + sa * u + ca * v);
    final p = Path();
    final o = t(0, 0), e = t(len, 0);
    final c1 = t(len * 0.35, -wid), c2 = t(len * 0.75, -wid * 0.7);
    final d1 = t(len * 0.75, wid * 0.7), d2 = t(len * 0.35, wid);
    p.moveTo(o.dx, o.dy);
    p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    p.cubicTo(d1.dx, d1.dy, d2.dx, d2.dy, o.dx, o.dy);
    p.close();
    return p;
  }

  /// Thin, translucent, tinted silhouette edge (drawn before the fill, so only
  /// the outer half shows: ~w/4 units). Kept for API compatibility.
  static void ol(Canvas c, Path p, [double w = 3.6, int color = kOutline]) {
    final a = ((color >> 24) & 0xff) / 255.0 * 0.72;
    s
      ..shader = null
      ..maskFilter = null
      ..color = Color(withA(color, a))
      ..strokeWidth = w * 0.5;
    c.drawPath(p, s);
  }

  /// Thin edge stroke of an explicit colour (no scaling).
  static void edge(Canvas c, Path p, int color, [double w = 1.2]) {
    s
      ..shader = null
      ..color = Color(color)
      ..strokeWidth = w;
    c.drawPath(p, s);
  }

  static final Paint _blur = Paint()..isAntiAlias = true;

  /// Blurred contact shadow / ambient occlusion under a shape (bake time).
  static void ao(Canvas c, Path p, {double blur = 3, double a = 0.55, double dx = 0, double dy = 0,
      int color = 0xFF05080A}) {
    _blur
      ..shader = null
      ..style = PaintingStyle.fill
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur)
      ..color = Color(withA(color, a));
    if (dx != 0 || dy != 0) {
      c.save();
      c.translate(dx, dy);
      c.drawPath(p, _blur);
      c.restore();
    } else {
      c.drawPath(p, _blur);
    }
    _blur.maskFilter = null;
  }

  /// Darkens the inside of [p] along its edge (soft inner shadow = volume
  /// without outlines). [w] = width of the darkened band.
  static void inner(Canvas c, Path p, double w, int color, [double a = 0.6]) {
    c.save();
    c.clipPath(p);
    _blur
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 1.6
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.55)
      ..color = Color(withA(color, a));
    c.drawPath(p, _blur);
    _blur
      ..maskFilter = null
      ..style = PaintingStyle.fill;
    c.restore();
  }

  /// Lit inner edge on one side: the shape edge shifted by (dx,dy), clipped
  /// to the shape (rim / bevel highlight).
  static void rim(Canvas c, Path p, double dx, double dy, int color, [double w = 1.4, double blur = 0.8]) {
    c.save();
    c.clipPath(p);
    c.translate(dx, dy);
    _blur
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null
      ..color = Color(color);
    c.drawPath(p, _blur);
    _blur
      ..maskFilter = null
      ..style = PaintingStyle.fill;
    c.restore();
  }

  /// Random speckle texture clipped to [p] (grain, wear, pores).
  static void grain(Canvas c, Path p, ArtRng rng, int n, double r0, double r1, int color,
      [double a = 0.25]) {
    final b = p.getBounds();
    c.save();
    c.clipPath(p);
    for (var i = 0; i < n; i++) {
      final x = b.left + rng.next() * b.width, y = b.top + rng.next() * b.height;
      f
        ..shader = null
        ..color = Color(withA(color, a * (0.4 + rng.next() * 0.6)));
      c.drawCircle(Offset(x, y), r0 + (r1 - r0) * rng.next(), f);
    }
    c.restore();
  }

  /// Soft blurred fill (for baked light pools, smoke, haze).
  static void blurFill(Canvas c, Path p, int color, double blur) {
    _blur
      ..shader = null
      ..style = PaintingStyle.fill
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur)
      ..color = Color(color);
    c.drawPath(p, _blur);
    _blur.maskFilter = null;
  }

  /// Curved stroke through points (open path).
  static Path curve(List<double> xy) {
    final p = Path()..moveTo(xy[0], xy[1]);
    if (xy.length == 4) {
      p.lineTo(xy[2], xy[3]);
      return p;
    }
    for (var i = 2; i + 3 < xy.length; i += 2) {
      final mx = (xy[i] + xy[i + 2]) / 2, my = (xy[i + 1] + xy[i + 3]) / 2;
      p.quadraticBezierTo(xy[i], xy[i + 1], i + 4 >= xy.length ? xy[i + 2] : mx,
          i + 4 >= xy.length ? xy[i + 3] : my);
    }
    return p;
  }

  static void solid(Canvas c, Path p, int color) {
    f
      ..shader = null
      ..color = Color(color);
    c.drawPath(p, f);
  }

  static void line(Canvas c, Path p, int color, double w) {
    s
      ..shader = null
      ..color = Color(color)
      ..strokeWidth = w;
    c.drawPath(p, s);
  }

  static void seg(Canvas c, double x1, double y1, double x2, double y2, int color, double w) {
    s
      ..shader = null
      ..color = Color(color)
      ..strokeWidth = w;
    c.drawLine(Offset(x1, y1), Offset(x2, y2), s);
  }

  /// Radial shading: lighter around (cx+fx, cy+fy), darker at the rim.
  static void dome(Canvas c, Path p, double cx, double cy, double r, int base,
      {double hi = 0.32, double lo = 0.5, double fx = 0, double fy = 0}) {
    f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset(cx + fx, cy + fy), r, [
        Color(lightC(base, hi)),
        Color(base),
        Color(darkC(base, lo)),
      ], const [
        0,
        0.5,
        1
      ]);
    c.drawPath(p, f);
    f.shader = null;
  }

  /// Linear shading between two points.
  static void lin(Canvas c, Path p, Offset a, Offset b, List<int> cols, [List<double>? stops]) {
    f
      ..color = const Color(0xFFFFFFFF)
      ..shader = lg(a, b, [for (final k in cols) Color(k)], stops);
    c.drawPath(p, f);
    f.shader = null;
  }

  /// Outline + dome in one call.
  static void part(Canvas c, Path p, double cx, double cy, double r, int base,
      {double ow = 3.6, double hi = 0.32, double lo = 0.5, double fx = 0, double fy = 0}) {
    if (ow > 0) ol(c, p, ow);
    dome(c, p, cx, cy, r, base, hi: hi, lo: lo, fx: fx, fy: fy);
  }

  /// Soft specular highlight.
  static void spec(Canvas c, double x, double y, double rx, double ry, [double a = 0.55]) {
    f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset.zero, 1, [
        Color.fromRGBO(255, 255, 255, a),
        Color.fromRGBO(255, 255, 255, a * 0.3),
        const Color(0x00FFFFFF),
      ], const [
        0,
        0.45,
        1
      ]);
    c.save();
    c.translate(x, y);
    c.scale(rx, ry);
    c.drawCircle(Offset.zero, 1, f);
    c.restore();
    f.shader = null;
  }

  /// Soft glow baked into a sprite (normal blend, so it works on any background).
  static void bakeGlow(Canvas c, double x, double y, double r, int rgb, [double a = 0.6]) {
    final cc = Color(0xFF000000 | rgb);
    f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset(x, y), r, [
        cc.withOpacity(a),
        cc.withOpacity(a * 0.35),
        cc.withOpacity(0),
      ], const [
        0,
        0.4,
        1
      ]);
    c.drawCircle(Offset(x, y), r, f);
    f.shader = null;
  }

  /// Faceted gem in a small metal setting.
  static void gem(Canvas c, double x, double y, double r, int color, {int setting = 0xFFE8B84A}) {
    final setP = circle(x, y, r + 1.1);
    ol(c, setP, 1.8);
    dome(c, setP, x, y, r + 1.1, setting, hi: 0.5, lo: 0.4);
    final g = circle(x, y, r);
    f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset(x - r * 0.3, y - r * 0.3), r * 1.3, [
        Color(lightC(color, 0.6)),
        Color(color),
        Color(darkC(color, 0.55)),
      ], const [
        0,
        0.45,
        1
      ]);
    c.drawPath(g, f);
    f.shader = null;
    // facet
    final fp = poly([x - r * 0.55, y - r * 0.1, x, y - r * 0.6, x + r * 0.55, y - r * 0.1, x, y + r * 0.45]);
    solid(c, fp, withA(lightC(color, 0.4), 0.45));
    spec(c, x - r * 0.35, y - r * 0.35, r * 0.4, r * 0.3, 0.95);
  }

  /// Rivet dot.
  static void rivet(Canvas c, double x, double y, double r, int base) {
    final p = circle(x, y, r);
    ol(c, p, 1.2);
    dome(c, p, x - r * 0.3, y - r * 0.3, r * 1.3, base, hi: 0.6, lo: 0.5);
  }

  /// 5-point star path.
  static Path star(double x, double y, double r1, double r2, [double rot = -math.pi / 2, int n = 5]) {
    final pts = <double>[];
    for (var i = 0; i < n * 2; i++) {
      final a = rot + i * math.pi / n;
      final rr = i.isEven ? r1 : r2;
      pts..add(x + math.cos(a) * rr)..add(y + math.sin(a) * rr);
    }
    return poly(pts);
  }
}

List<double>? _evenStops(int n, List<double>? stops) {
  if (stops != null || n == 2) return stops;
  return [for (var i = 0; i < n; i++) i / (n - 1)];
}

/// Gradient.radial that tolerates >2 colours without stops (even spacing).
Gradient rg(Offset center, double radius, List<Color> colors, [List<double>? stops]) =>
    Gradient.radial(center, radius, colors, _evenStops(colors.length, stops));

/// Gradient.linear that tolerates >2 colours without stops (even spacing).
Gradient lg(Offset a, Offset b, List<Color> colors, [List<double>? stops]) =>
    Gradient.linear(a, b, colors, _evenStops(colors.length, stops));
