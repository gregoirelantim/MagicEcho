// Shared "punchy" rendering kit: bold ink outline, 3-tone cel shading baked
// with path booleans, emissive strokes, plus a tiny live rig helper that draws
// baked part sprites with a drop-shadow copy and a coloured rim copy.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';

const int kInk = 0xFF140C18;

/// Cel-shading kit (bake time only).
class Cel {
  static final Paint _f = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  /// Unit vector toward the light, in sprite space.
  static double lx = -0.6, ly = -0.8;

  /// Bake-time volume boost (monsters): deeper shadow / lit crescents and a
  /// soft gloss highlight on every part big enough to read.
  static double toneMul = 1;
  static bool gloss = false;
  static final Paint _g = Paint()
    ..isAntiAlias = true
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);

  static int sh(int c, [double k = 0.5]) => mixC(c, (c & 0xFF000000) | 0x1A1032, k);
  static int hi(int c, [double k = 0.42]) => mixC(c, (c & 0xFF000000) | 0xFFF2DA, k);

  static void fill(Canvas c, Path p, int col) {
    _f
      ..shader = null
      ..maskFilter = null
      ..color = Color(col);
    c.drawPath(p, _f);
  }

  static void ink(Canvas c, Path p, [double w = 1.3]) {
    _s
      ..shader = null
      ..maskFilter = null
      ..color = const Color(kInk)
      ..strokeWidth = w * 2;
    c.drawPath(p, _s);
  }

  static void stroke(Canvas c, Path p, int col, double w) {
    _s
      ..shader = null
      ..maskFilter = null
      ..color = Color(col)
      ..strokeWidth = w;
    c.drawPath(p, _s);
  }

  static void seg(Canvas c, double x1, double y1, double x2, double y2, int col, double w) =>
      stroke(c, Path()..moveTo(x1, y1)..lineTo(x2, y2), col, w);

  /// Base + hard shadow crescent (away from the light) + lit crescent.
  static void tone(Canvas c, Path p, int base, {double d = 3, double h = 1.5, int? shC, int? hiC}) {
    d *= toneMul;
    h *= toneMul;
    fill(c, p, base);
    if (d > 0) {
      fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(lx * d, ly * d))), shC ?? sh(base));
    }
    if (h > 0) {
      fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(-lx * h, -ly * h))), hiC ?? hi(base));
    }
  }

  static void part(Canvas c, Path p, int base,
      {double ow = 1.3, double d = 3, double h = 1.5, int? shC, int? hiC}) {
    if (ow > 0) ink(c, p, ow);
    tone(c, p, base, d: d, h: h, shC: shC, hiC: hiC);
    if (gloss) _gloss(c, p);
  }

  /// Soft specular sheen toward the light, clipped to the part.
  static void _gloss(Canvas c, Path p) {
    final b = p.getBounds();
    if (b.shortestSide < 6) return;
    c.save();
    c.clipPath(p);
    final cx = b.center.dx + lx * b.width * 0.24, cy = b.center.dy + ly * b.height * 0.24;
    _g.color = const Color(0x55FFFFFF);
    c.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: b.width * 0.42, height: b.height * 0.3), _g);
    _g.color = const Color(0xB0FFFFFF);
    c.drawOval(Rect.fromCenter(center: Offset(cx + lx * 1.2, cy + ly * 1.2), width: b.width * 0.12, height: b.height * 0.08), _g);
    c.restore();
  }

  /// Crisp specular glint.
  static void spec(Canvas c, double x, double y, double rx, double ry, [double rot = 0, int col = 0xF2FFFFFF]) {
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    fill(c, Bk.oval(0, 0, rx, ry), col);
    c.restore();
  }

  /// Emissive stroke (rune lines, cracks): blurred halo + hot core.
  static void emitLine(Canvas c, Path p, int rgb, double w) {
    _s
      ..shader = null
      ..color = Color(0xAA000000 | (rgb & 0xFFFFFF))
      ..strokeWidth = w * 2.6
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 1.2);
    c.drawPath(p, _s);
    _s.maskFilter = null;
    stroke(c, p, 0xFF000000 | rgb, w);
    stroke(c, p, lightC(0xFF000000 | rgb, 0.6), w * 0.4);
  }

  /// Emissive filled shape (gems, eyes).
  static void emit(Canvas c, Path p, int rgb, [double halo = 2.5]) {
    _f
      ..shader = null
      ..color = Color(0x99000000 | (rgb & 0xFFFFFF))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, halo);
    c.drawPath(p, _f);
    _f.maskFilter = null;
    fill(c, p, 0xFF000000 | rgb);
  }
}

/// Live part drawing (no allocations): sprites at local transforms with a
/// drop-shadow copy and an optional coloured rim copy, plus ink limbs.
class Rig {
  static final Paint p = Paint()..filterQuality = FilterQuality.low;
  static final Paint _drop = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0x6A05020C), BlendMode.srcIn);
  static final Map<int, Paint> _rims = {};
  static final List<Paint> _flash = [
    for (var i = 1; i <= 6; i++)
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color.fromRGBO(255, 246, 236, i / 6 * 0.85), BlendMode.srcATop)
  ];
  static final Paint _ls = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Path _lp = Path();

  static final List<Paint> _frost = [
    for (var i = 1; i <= 6; i++)
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color.fromRGBO(150, 210, 245, i / 6 * 0.6), BlendMode.srcATop)
  ];
  static final List<Paint> _dark = [
    for (var i = 1; i <= 6; i++)
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color.fromRGBO(10, 12, 18, i / 6 * 0.55), BlendMode.srcATop)
  ];

  static Paint cur = p;
  static Paint? rim;

  /// Overlay mix for live parts (limbs, cords): amount + colour.
  static double flashK = 0;
  static int flashCol = 0xFFFFF6EC;
  static double dx = 0, dy = 0, rx = 0, ry = 0;

  static Paint rimPaint(int rgb, [double a = 0.9]) => _rims.putIfAbsent(
      ((rgb & 0xFFFFFF) << 4) | (a * 15).round(),
      () => Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color(withA(0xFF000000 | rgb, a)), BlendMode.srcIn));

  /// Sets the frame: [rot] = local rotation; world drop / rim offsets.
  static void begin(double rot, double wdx, double wdy, double wrx, double wry, int? rimRgb, double flash,
      [double rimA = 0.9]) {
    final cr = math.cos(rot), sr = math.sin(rot);
    dx = wdx * cr + wdy * sr;
    dy = -wdx * sr + wdy * cr;
    rx = wrx * cr + wry * sr;
    ry = -wrx * sr + wry * cr;
    rim = rimRgb == null ? null : rimPaint(rimRgb, rimA);
    final f = flash.clamp(0.0, 1.0);
    flashK = f * 0.85;
    flashCol = 0xFFFFF6EC;
    cur = f > 0.05 ? _flash[(f * 6).ceil().clamp(1, 6) - 1] : p;
  }

  /// Optional status tint after [begin]: [frost] (frozen / slowed) or [dark]
  /// (downed), each 0..1. A running hit flash wins.
  static void tint(double frost, double dark) {
    if (flashK > 0.04) return;
    if (frost > 0.03) {
      final f = frost.clamp(0.0, 1.0);
      cur = _frost[(f * 6).ceil().clamp(1, 6) - 1];
      flashK = f * 0.6;
      flashCol = 0xFF96D2F5;
    } else if (dark > 0.03) {
      final f = dark.clamp(0.0, 1.0);
      cur = _dark[(f * 6).ceil().clamp(1, 6) - 1];
      flashK = f * 0.55;
      flashCol = 0xFF0A0C12;
    }
  }

  static final Map<int, List<Paint>> _team = {};

  /// Team tint after [begin] (mirror enemies): [rgb] over the parts at
  /// [k] (0..1). A running hit flash wins.
  static void teamTint(int rgb, double k) {
    if (flashK > 0.04 || k <= 0.03) return;
    final list = _team.putIfAbsent(
        rgb & 0xFFFFFF,
        () => [
              for (var i = 1; i <= 6; i++)
                Paint()
                  ..filterQuality = FilterQuality.low
                  ..colorFilter = ColorFilter.mode(Color(withA(0xFF000000 | rgb, i / 6 * 0.6)), BlendMode.srcATop)
            ]);
    final f = k.clamp(0.0, 1.0);
    cur = list[(f / 0.6 * 6).ceil().clamp(1, 6) - 1];
    flashK = f;
    flashCol = 0xFF000000 | rgb;
  }

  static void end() {
    rim = null;
    cur = p;
    flashK = 0;
    flashCol = 0xFFFFF6EC;
  }

  static void d(Canvas c, Sprite s, double x, double y,
      {double rot = 0, double sx = 1, double sy = 1, double ky = 0, bool useRim = true, bool drop = true}) {
    c.save();
    c.translate(x, y);
    if (rot != 0) c.rotate(rot);
    if (sx != 1 || sy != 1) c.scale(sx, sy);
    if (ky != 0) c.skew(0, ky);
    final r = useRim ? rim : null;
    if (drop || r != null) {
      final cr = math.cos(rot), sr = math.sin(rot);
      if (drop) {
        final ox = (dx * cr + dy * sr) / sx, oy = (-dx * sr + dy * cr) / sy;
        c.translate(ox, oy);
        s.draw(c, _drop);
        c.translate(-ox, -oy);
      }
      if (r != null) {
        final ox = (rx * cr + ry * sr) / sx, oy = (-rx * sr + ry * cr) / sy;
        c.translate(ox, oy);
        s.draw(c, r);
        c.translate(-ox, -oy);
      }
    }
    s.draw(c, cur);
    c.restore();
  }

  /// Live tapered-free limb: ink + colour + lit edge, with drop shadow.
  static void limb(Canvas c, double x1, double y1, double ex, double ey, double x2, double y2, double w, int col) {
    _lp
      ..reset()
      ..moveTo(x1, y1)
      ..quadraticBezierTo(ex, ey, x2, y2);
    c.save();
    c.translate(dx, dy);
    _ls
      ..strokeWidth = w + 2.6
      ..color = const Color(0x6A05020C);
    c.drawPath(_lp, _ls);
    c.restore();
    _ls
      ..strokeWidth = w + 2.6
      ..color = const Color(kInk);
    c.drawPath(_lp, _ls);
    _ls
      ..strokeWidth = w
      ..color = Color(mixC(col, flashCol, flashK));
    c.drawPath(_lp, _ls);
    _ls
      ..strokeWidth = w * 0.3
      ..color = Color(mixC(Cel.hi(col, 0.35), flashCol, flashK));
    c.save();
    c.translate(-dx * 0.35, -dy * 0.35);
    c.drawPath(_lp, _ls);
    c.restore();
  }
}
