// v3 portraits: stylised dark-fantasy card art. The face stays mostly in the
// shadow of the hat / helm / hood with glowing eyes and only a lit sliver;
// strong costume shapes (same identity cues as the in-game silhouette),
// dramatic rim light in the element colour, dark background + element aura.
// Painted in a 100x100 box, recorded once, rasterised per size bucket
// (80 / 160 / 320 px) and replayed as vectors above that (home splash).
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';

class PortraitArt {
  static final Map<int, Picture> _pics = {};
  static final Map<int, Image> _imgs = {};
  static final Paint _imgP = Paint()..filterQuality = FilterQuality.medium;
  static final Paint _f = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// True when hero [i] has a v3 card portrait.
  static bool has(int i) => i == 0 || i == 4;

  /// Draws the circular card portrait of hero [i] into [r] (no frame).
  static void paint(Canvas c, Rect r, int i, {double time = 0}) {
    final pic = _pics[i] ??= _record(i);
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
    } else {
      final img = _imgs[i * 10000 + bucket] ??= () {
        final rec = PictureRecorder();
        final cc = Canvas(rec);
        cc.scale(bucket / 100);
        cc.drawPicture(pic);
        final p2 = rec.endRecording();
        final im = p2.toImageSync(bucket, bucket);
        p2.dispose();
        return im;
      }();
      c.drawImageRect(img, Rect.fromLTWH(0, 0, bucket.toDouble(), bucket.toDouble()), r, _imgP);
    }
    // live: flickering element light
    final k = r.width / 100;
    final fl = 0.5 + 0.5 * math.sin(time * 7.3) * math.sin(time * 3.1);
    c.save();
    c.clipPath(Path()..addOval(r));
    if (i == 0) {
      Fx.glow(c, r.left + 79 * k, r.top + 24 * k, (16 + 4 * fl) * k, 0xFF7A1A, 0.35 + 0.15 * fl);
    } else {
      Fx.glow(c, r.left + 84 * k, r.top + 36 * k, (14 + 3 * fl) * k, 0x3FE8FF, 0.3 + 0.12 * fl);
    }
    c.restore();
  }

  static Picture _record(int i) {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    c.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 100, 100)));
    if (i == 4) {
      _brann(c);
    } else {
      _pyra(c);
    }
    _vignette(c);
    return rec.endRecording();
  }

  // ------------------------------------------------------------------ kit
  static void _fill(Canvas c, Path p, int col) {
    _f
      ..shader = null
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver
      ..color = Color(col);
    c.drawPath(p, _f);
  }

  static void _lin(Canvas c, Path p, Offset a, Offset b, List<int> cols, [List<double>? st]) {
    _f
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver
      ..color = const Color(0xFFFFFFFF)
      ..shader = lg(a, b, [for (final k in cols) Color(k)], st);
    c.drawPath(p, _f);
    _f.shader = null;
  }

  static void _rad(Canvas c, Path p, Offset o, double r, List<int> cols, [List<double>? st]) {
    _f
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(o, r, [for (final k in cols) Color(k)], st);
    c.drawPath(p, _f);
    _f.shader = null;
  }

  static void _line(Canvas c, Path p, int col, double w, [double blur = 0]) {
    _s
      ..shader = null
      ..color = Color(col)
      ..strokeWidth = w
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    c.drawPath(p, _s);
    _s.maskFilter = null;
  }

  static void _ink(Canvas c, Path p, [double w = 0.7]) => _line(c, p, 0xE0080408, w * 2);

  static void _bloom(Canvas c, double x, double y, double r, int col, [double a = 1]) {
    _f
      ..shader = null
      ..blendMode = BlendMode.plus
      ..color = Color(withA(col, a))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.5);
    c.drawCircle(Offset(x, y), r * 0.6, _f);
    _f
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver;
  }

  /// Rim light inside [p]: its edge shifted by (-dx,-dy), clipped, blurred.
  static void _rim(Canvas c, Path p, double dx, double dy, int col, double w, [double blur = 0.6]) {
    c.save();
    c.clipPath(p);
    c.translate(-dx, -dy);
    _s
      ..shader = null
      ..color = Color(col)
      ..strokeWidth = w
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    c.drawPath(p, _s);
    _s.maskFilter = null;
    c.restore();
  }

  static void _shadeIn(Canvas c, Path p, double dx, double dy, int col, double w, [double blur = 2]) =>
      _rim(c, p, dx, dy, col, w, blur);

  static void _vignette(Canvas c) {
    _f
      ..maskFilter = null
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(const Offset(50, 46), 62, const [Color(0x00000000), Color(0x00000000), Color(0xC0020104)],
          const [0, 0.62, 1]);
    c.drawRect(const Rect.fromLTWH(0, 0, 100, 100), _f);
    _f.shader = null;
  }

  static void _particles(Canvas c, int seed, int n, int col, double cx, double cy, double spread,
      {double rise = 0}) {
    final rng = ArtRng(seed);
    for (var k = 0; k < n; k++) {
      final x = cx + rng.signed() * spread;
      final y = cy + rng.signed() * spread * 0.8 - rise * rng.next();
      final r = 0.5 + rng.next() * 1.4;
      _bloom(c, x, y, r * 4, col, 0.35 + rng.next() * 0.4);
      _fill(c, Bk.circle(x, y, r * 0.45), lightC(0xFF000000 | col, 0.6));
    }
  }

  // ================================================================== Pyra
  static void _pyra(Canvas c) {
    const ember = 0xFF8A2A;
    // background: ember-lit wine darkness
    _rad(c, Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100)), const Offset(74, 40), 90,
        const [0xFF3E120E, 0xFF1A070C, 0xFF070308], const [0, 0.42, 1]);
    for (final b in const [
      [18.0, 30.0, 22.0],
      [30.0, 78.0, 18.0],
      [88.0, 70.0, 16.0]
    ]) {
      _f
        ..shader = null
        ..color = const Color(0x55150814)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      c.drawCircle(Offset(b[0], b[1]), b[2], _f);
      _f.maskFilter = null;
    }
    _bloom(c, 79, 24, 30, 0xFF5A10, 0.32);
    _particles(c, 11, 18, ember, 70, 40, 30, rise: 20);

    // staff behind the figure (key light source)
    final shaft = Path()
      ..moveTo(90, 102)
      ..lineTo(93.5, 102)
      ..lineTo(81.6, 30)
      ..lineTo(78.6, 30.4)
      ..close();
    _ink(c, shaft);
    _lin(c, shaft, const Offset(78, 0), const Offset(94, 0), const [0xFF6A3A1E, 0xFF2A140A]);
    for (final y in const [44.0, 70.0, 92.0]) {
      final bx = 78.6 + (y - 30) * 0.165;
      final band = Path()..addRect(Rect.fromLTWH(bx - 0.3, y, 4.2, 2.2));
      _ink(c, band, 0.4);
      _lin(c, band, Offset(bx, y), Offset(bx + 4, y), const [0xFFFFE08A, 0xFFB07A28]);
    }
    for (final s in const [-1.0, 1.0]) {
      final cl = Path()
        ..moveTo(80 + s * 1.4, 31)
        ..quadraticBezierTo(80 + s * 9, 25, 80 + s * 6.5, 14)
        ..quadraticBezierTo(80 + s * 5.5, 22, 80 + s * 2, 26)
        ..close();
      _ink(c, cl, 0.5);
      _lin(c, cl, const Offset(76, 14), const Offset(88, 30), const [0xFFFFE8A0, 0xFFC88A30, 0xFF6A4214]);
    }
    final gem = Path()
      ..moveTo(80, 15)
      ..lineTo(85, 22.5)
      ..lineTo(80, 30)
      ..lineTo(75, 22.5)
      ..close();
    _ink(c, gem, 0.5);
    _lin(c, gem, const Offset(75, 15), const Offset(85, 30), const [0xFFFFF0B0, 0xFFFF7A1A, 0xFFB01E08]);
    _line(c, Path()..moveTo(80, 15)..lineTo(80, 30), 0x88FFF0C0, 0.5);
    _bloom(c, 80, 22.5, 16, 0xFF8A2A, 0.8);
    _bloom(c, 80, 22.5, 6, 0xFFFFE0A0, 0.9);

    // shoulders: crimson mantle with gold scalloped trim
    final mantle = Path()
      ..moveTo(-2, 102)
      ..lineTo(-2, 90)
      ..cubicTo(6, 80, 20, 76, 34, 74)
      ..lineTo(66, 74)
      ..cubicTo(80, 76, 92, 80, 102, 88)
      ..lineTo(102, 102)
      ..close();
    _ink(c, mantle);
    _lin(c, mantle, const Offset(10, 76), const Offset(96, 96), const [0xFF6A1020, 0xFF9E1C2C, 0xFFD0402E],
        const [0, 0.55, 1]);
    _shadeIn(c, mantle, -3, -4, 0x88200614, 6, 3);
    _rim(c, mantle, 1.6, -0.6, 0xFFFFA050, 1.4);
    final trim = Path();
    for (var k = 0; k <= 12; k++) {
      final x = 2.0 + k * 8;
      final y = 90 - math.sin(k / 12 * _pi) * 12 + (k.isOdd ? 2.4 : 0);
      if (k == 0) {
        trim.moveTo(x, y);
      } else {
        trim.lineTo(x, y);
      }
    }
    _line(c, trim, 0xFF2A0A08, 3.2);
    _line(c, trim, 0xFFE8B048, 1.6);
    _line(c, trim, 0xFFFFF0B0, 0.5);
    for (final x in const [14.0, 28.0, 72.0, 86.0]) {
      final fl = Bk.leaf(x, 94, -_pi / 2, 6, 2);
      _fill(c, fl, 0xFFE8B048);
      _bloom(c, x, 92, 3, 0xFF8A2A, 0.5);
    }
    final neck = Path()..addRect(const Rect.fromLTRB(45, 58, 55, 74));
    _lin(c, neck, const Offset(0, 58), const Offset(0, 74), const [0xFF0A0406, 0xFF2A1412]);
    // high collar framing the chin
    for (final s in const [-1.0, 1.0]) {
      final col = Path()
        ..moveTo(50 + s * 9, 76)
        ..quadraticBezierTo(50 + s * 19, 70, 50 + s * 20, 56)
        ..lineTo(50 + s * 15, 62)
        ..quadraticBezierTo(50 + s * 12, 70, 50 + s * 5, 74)
        ..close();
      _ink(c, col, 0.6);
      _lin(c, col, Offset(50 + s * 5, 74), Offset(50 + s * 20, 56), const [0xFF2A0A16, 0xFF4A1426]);
      _line(c, Path()..moveTo(50 + s * 9, 76)..quadraticBezierTo(50 + s * 19, 70, 50 + s * 20, 56), 0xFFE8B048, 0.9);
    }
    // neck + face mostly in the brim shadow
    final face = Path()
      ..moveTo(35.5, 42)
      ..cubicTo(35, 54, 42, 64.5, 50.5, 66.5)
      ..cubicTo(59, 64.5, 65.5, 54, 65, 42)
      ..close();
    _ink(c, face, 0.6);
    _lin(c, face, const Offset(0, 42), const Offset(0, 67), const [0xFF080305, 0xFF160A0A, 0xFF3A1E18],
        const [0, 0.55, 1]);
    // lit sliver: right cheek, jaw and chin catch the staff light
    _rim(c, face, 2.2, 0.6, 0xFFFF9A50, 1.8, 0.9);
    _line(c, Path()..moveTo(54.4, 55.5)..quadraticBezierTo(55.4, 58, 53.6, 59.2), 0x88FF9A50, 0.6);
    _line(c, Path()..moveTo(46.5, 62)..quadraticBezierTo(50.5, 63.6, 54.5, 61.8), 0xFF180608, 0.9);
    _line(c, Path()..moveTo(49, 63.6)..quadraticBezierTo(51.5, 64.6, 54, 63.4), 0x66FF9A60, 0.5);
    // fierce glowing eyes
    for (final s in const [-1.0, 1.0]) {
      final ex = 50.5 + s * 7.5;
      final eye = Path()
        ..moveTo(ex - 4, 51.5 - s * 0.6)
        ..quadraticBezierTo(ex - 0.5 * s, 48.6, ex + 4, 50.2 + s * 0.8)
        ..quadraticBezierTo(ex, 52.6, ex - 4, 51.5 - s * 0.6)
        ..close();
      _bloom(c, ex, 50.6, 9, 0xFF9A20, 0.7);
      _fill(c, eye, 0xFFFFB040);
      _fill(c, Bk.oval(ex + 0.4, 50.7, 1.0, 1.3), 0xFFFFF4D0);
      _line(c, Path()..moveTo(ex - 4.6, 49.8 - s * 0.4)..quadraticBezierTo(ex, 46.4, ex + 4.6, 48.4 + s * 0.4),
          0xFF080304, 1.1);
    }
    // copper hair spilling from under the brim
    for (final s in const [-1.0, 1.0]) {
      final lock = Path()
        ..moveTo(50 + s * 11, 38)
        ..cubicTo(50 + s * 18, 46, 50 + s * 15, 58, 50 + s * 21, 68)
        ..cubicTo(50 + s * 24, 74, 50 + s * 21, 80, 50 + s * 26, 84)
        ..cubicTo(50 + s * 31, 76, 50 + s * 29, 62, 50 + s * 27, 52)
        ..cubicTo(50 + s * 26, 44, 50 + s * 24, 40, 50 + s * 22, 37)
        ..close();
      _ink(c, lock, 0.6);
      _lin(c, lock, Offset(50 + s * 12, 38), Offset(50 + s * 28, 84), const [0xFF3A140A, 0xFF8A3A16, 0xFFC85A26]);
      for (var k = 0; k < 3; k++) {
        _line(
            c,
            Path()
              ..moveTo(50 + s * (14 + k * 3), 42)
              ..cubicTo(50 + s * (19 + k * 3), 54, 50 + s * (17 + k * 3), 64, 50 + s * (23 + k * 2), 78),
            s > 0 ? 0x99FFA060 : 0x55E07040,
            0.5);
      }
      if (s > 0) _rim(c, lock, 1.4, 0, 0xFFFFB060, 1.2);
    }
    // braid with gold ring on the lit side
    for (var k = 0; k < 4; k++) {
      final b = Bk.oval(79 + k * 0.6, 62 + k * 4.4, 3.2 - k * 0.3, 2.6);
      _ink(c, b, 0.4);
      _lin(c, b, const Offset(76, 0), const Offset(83, 0), const [0xFF8A3A16, 0xFFFF9A50]);
    }
    final ring = Path()..addRect(const Rect.fromLTWH(78.6, 79.4, 4.6, 2.2));
    _ink(c, ring, 0.4);
    _lin(c, ring, const Offset(78, 0), const Offset(83, 0), const [0xFFB07A28, 0xFFFFE08A]);

    // the hat: wide brim, bent cone, gold band with the ember gem
    final brim = Path()
      ..moveTo(4, 47)
      ..cubicTo(8, 36, 30, 31, 52, 31)
      ..cubicTo(74, 31, 94, 35, 98, 42)
      ..cubicTo(92, 46, 74, 44.6, 52, 44.4)
      ..cubicTo(30, 44.6, 12, 48, 4, 47)
      ..close();
    _ink(c, brim, 0.8);
    _lin(c, brim, const Offset(10, 34), const Offset(94, 46), const [0xFF1A0816, 0xFF3A1230, 0xFF6A2448],
        const [0, 0.6, 1]);
    _rim(c, brim, 0, 1.2, 0xFFFF8A40, 1.3);
    _line(c, Path()..moveTo(8, 45.6)..cubicTo(30, 43, 70, 42.6, 95, 42.8), 0x55FFB070, 0.5);
    final cone = Path()
      ..moveTo(31, 35.5)
      ..cubicTo(33, 24, 37, 14, 40, 6)
      ..cubicTo(36, 2, 24, -2, 10, 1)
      ..cubicTo(20, 4, 30, 6, 38, 2)
      ..cubicTo(46, -1, 52, 6, 56, 12)
      ..cubicTo(62, 22, 66, 30, 70, 35)
      ..cubicTo(56, 33, 42, 33, 31, 35.5)
      ..close();
    _ink(c, cone, 0.8);
    _lin(c, cone, const Offset(26, 6), const Offset(70, 30), const [0xFF1A0816, 0xFF3E1434, 0xFF7A2A54],
        const [0, 0.55, 1]);
    _rim(c, cone, 1.4, -0.4, 0xFFFF8A40, 1.4);
    _line(c, Path()..moveTo(42, 8)..cubicTo(46, 16, 50, 24, 52, 33), 0x44000000, 1.2, 0.8);
    // tip curl + gold bell (top-left, partly cut by the frame)
    _ink(c, Bk.circle(10, 2.6, 2.4), 0.5);
    _lin(c, Bk.circle(10, 2.6, 2.4), const Offset(8, 0), const Offset(12, 5), const [0xFFFFE08A, 0xFFB07A28]);
    final band = Path()
      ..moveTo(31.6, 32.4)
      ..cubicTo(44, 29, 58, 29, 68.8, 31.6)
      ..lineTo(69.6, 35.4)
      ..cubicTo(58, 33, 44, 33, 31, 36.2)
      ..close();
    _ink(c, band, 0.5);
    _lin(c, band, const Offset(31, 30), const Offset(70, 36), const [0xFFB07A28, 0xFFFFE08A, 0xFFE8B048]);
    for (var k = 0; k < 6; k++) {
      _fill(c, Bk.circle(36 + k * 6.2, 33.4 - math.sin(k / 5 * _pi) * 1.2, 0.45), 0xFF6A3A10);
    }
    final hg = Path()
      ..moveTo(50.5, 28.6)
      ..lineTo(53.6, 32.8)
      ..lineTo(50.5, 37)
      ..lineTo(47.4, 32.8)
      ..close();
    _bloom(c, 50.5, 32.8, 9, 0xFF7A1A, 0.75);
    _ink(c, hg, 0.4);
    _lin(c, hg, const Offset(48, 29), const Offset(53, 37), const [0xFFFFF0B0, 0xFFFF6A1A, 0xFF8A1408]);
    // charms dangling from the brim
    for (final p in const [
      [22.0, 41.5, 49.0],
      [82.0, 41.0, 48.0]
    ]) {
      _line(c, Path()..moveTo(p[0], p[1])..lineTo(p[0] + 0.6, p[2]), 0xFFE8B048, 0.5);
      _bloom(c, p[0] + 0.6, p[2] + 1.4, 5, 0xFF7A1A, 0.6);
      _fill(c, Path()..moveTo(p[0] + 0.6, p[2])..lineTo(p[0] + 2, p[2] + 1.6)..lineTo(p[0] + 0.6, p[2] + 3.2)
        ..lineTo(p[0] - 0.8, p[2] + 1.6)..close(), 0xFFFF8A30);
    }
    // foreground embers
    _particles(c, 29, 7, ember, 62, 56, 30, rise: 10);
  }

  // ================================================================== Brann
  static void _brann(Canvas c) {
    const rune = 0x3FE8FF;
    _rad(c, Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100)), const Offset(66, 46), 86,
        const [0xFF123A40, 0xFF0A1A20, 0xFF04080A], const [0, 0.45, 1]);
    // rune circle behind the head
    _line(c, Bk.circle(50, 38, 34), 0x303FE8FF, 0.8);
    _line(c, Bk.circle(50, 38, 30.5), 0x203FE8FF, 0.5);
    for (var k = 0; k < 16; k++) {
      final a = k / 16 * 2 * _pi;
      final x1 = 50 + math.cos(a) * 30.5, y1 = 38 + math.sin(a) * 30.5;
      final x2 = 50 + math.cos(a + 0.12) * 34, y2 = 38 + math.sin(a + 0.12) * 34;
      _line(c, Path()..moveTo(x1, y1)..lineTo(x2, y2), 0x403FE8FF, 0.6);
    }
    _bloom(c, 84, 36, 40, 0x1FB8D0, 0.5);
    _particles(c, 41, 12, rune, 62, 44, 34, rise: 16);

    // hammer resting on the right shoulder
    final handle = Path()
      ..moveTo(60, 104)
      ..lineTo(64, 104)
      ..lineTo(88.4, 44)
      ..lineTo(85, 42.6)
      ..close();
    _ink(c, handle);
    _lin(c, handle, const Offset(60, 0), const Offset(70, 0), const [0xFF6A4428, 0xFF2E1A10]);
    c.save();
    c.translate(87, 36);
    c.rotate(0.38);
    final hh = Path()..addRRect(RRect.fromLTRBR(-15, -10, 15, 10, const Radius.circular(2.4)));
    _ink(c, hh, 0.9);
    _lin(c, hh, const Offset(-15, -10), const Offset(15, 10), const [0xFFE2EAF2, 0xFF8A98AA, 0xFF3A4452],
        const [0, 0.4, 1]);
    for (final bx in const [-13.0, 13.0]) {
      final b = Path()..addRect(Rect.fromLTRB(bx - 1.6, -10, bx + 1.6, 10));
      _ink(c, b, 0.4);
      _lin(c, b, Offset(bx, -10), Offset(bx, 10), const [0xFFFFD08A, 0xFFB06A28]);
    }
    _bloom(c, 0, 0, 16, 0x3FE8FF, 0.7);
    _line(c, Path()..moveTo(-2, -6)..lineTo(-2, 6)..moveTo(-2, -4)..lineTo(3, -1)..lineTo(-2, 2), 0xFFBFFBFF, 1.1);
    _line(c, Path()..moveTo(-2, -6)..lineTo(-2, 6)..moveTo(-2, -4)..lineTo(3, -1)..lineTo(-2, 2), 0x993FE8FF, 2.6, 1);
    c.restore();

    // fur collar + pauldrons
    final fur = Path()..moveTo(-2, 102);
    for (var k = 0; k <= 14; k++) {
      final x = -2 + k * 7.5;
      final y = 80 - math.sin(k / 14 * _pi) * 8 + (k.isOdd ? 4 : 0);
      fur.lineTo(x, y);
    }
    fur
      ..lineTo(104, 102)
      ..close();
    _ink(c, fur);
    _lin(c, fur, const Offset(0, 72), const Offset(0, 100), const [0xFFE8DABC, 0xFF8A7656, 0xFF3A2E20]);
    for (final p in const [
      [14.0, 88.0, 17.0],
      [86.0, 90.0, 16.0]
    ]) {
      final pd = Path()..addOval(Rect.fromCircle(center: Offset(p[0], p[1]), radius: p[2]));
      _ink(c, pd, 0.9);
      _rad(c, pd, Offset(p[0] - 5, p[1] - 6), p[2] * 1.4, const [0xFFEEF4FA, 0xFF95A4B6, 0xFF3A4452],
          const [0, 0.35, 1]);
      _line(c, Bk.circle(p[0], p[1], p[2] - 1.6), 0xFF3A2010, 3.2);
      _line(c, Bk.circle(p[0], p[1], p[2] - 1.6), 0xFFD08A42, 1.8);
      _bloom(c, p[0], p[1] - 2, 11, 0x3FE8FF, 0.6);
      _line(
          c,
          Path()
            ..moveTo(p[0] - 2, p[1] - 8)
            ..lineTo(p[0] - 2, p[1] + 2)
            ..moveTo(p[0] - 2, p[1] - 6)
            ..lineTo(p[0] + 3, p[1] - 3)
            ..lineTo(p[0] - 2, p[1]),
          0xFFBFFBFF,
          1.0);
      _rim(c, pd, 1.6, 0, 0xFF7FF4FF, 1.2);
    }

    // beard: huge copper braids, lit sliver on the right
    final beard = Path()
      ..moveTo(33, 50)
      ..cubicTo(30, 66, 34, 84, 40, 96)
      ..lineTo(44, 90)
      ..lineTo(47, 102)
      ..lineTo(51, 92)
      ..lineTo(55, 102)
      ..lineTo(58, 90)
      ..lineTo(62, 96)
      ..cubicTo(68, 84, 71, 66, 67, 50)
      ..close();
    _ink(c, beard, 0.8);
    _lin(c, beard, const Offset(32, 50), const Offset(70, 98), const [0xFF4A1C0A, 0xFF9A4418, 0xFFD87A3A],
        const [0, 0.55, 1]);
    for (var k = 0; k < 7; k++) {
      final x = 37.0 + k * 4.3;
      _line(c, Path()..moveTo(x, 56)..cubicTo(x - 1, 70, x + 1, 80, x + (k - 3) * 0.8, 92), k > 3 ? 0x88FFB070 : 0x55200A04,
          0.6);
    }
    _rim(c, beard, 1.0, 0, 0xFF7FF4FF, 1.0, 0.8);
    for (final bx in const [42.0, 58.0]) {
      final r = Path()..addRect(Rect.fromLTWH(bx - 2.6, 84, 5.2, 3));
      _ink(c, r, 0.4);
      _lin(c, r, Offset(bx - 2.6, 0), Offset(bx + 2.6, 0), const [0xFFB06A28, 0xFFFFD08A]);
    }
    // moustache + big ruddy nose (the only lit facial features)
    for (final s in const [-1.0, 1.0]) {
      final mo = Path()
        ..moveTo(50, 55)
        ..cubicTo(50 + s * 6, 54, 50 + s * 12, 57, 50 + s * 15, 64)
        ..cubicTo(50 + s * 10, 61, 50 + s * 5, 60, 50, 59.5)
        ..close();
      _ink(c, mo, 0.5);
      _lin(c, mo, const Offset(36, 0), const Offset(64, 0), const [0xFF5A240C, 0xFFB85A26]);
    }
    final nose = Bk.oval(50.5, 52.4, 4.2, 3.6);
    _ink(c, nose, 0.5);
    _rad(c, nose, const Offset(52, 51), 6, const [0xFFB06A54, 0xFF5A2A22, 0xFF2A1210]);
    _fill(c, Bk.oval(52.4, 51.2, 1.0, 0.6), 0x88FFD0B0);

    // helm: dome, copper crest, brow, nose guard, horns
    for (final s in const [-1.0, 1.0]) {
      final horn = Path()
        ..moveTo(50 + s * 17, 34)
        ..cubicTo(50 + s * 30, 34, 50 + s * 40, 24, 50 + s * 44, 6)
        ..cubicTo(50 + s * 38, 16, 50 + s * 30, 24, 50 + s * 18, 26)
        ..close();
      _ink(c, horn, 0.7);
      _lin(c, horn, Offset(50 + s * 18, 30), Offset(50 + s * 44, 6), const [0xFF6A5A44, 0xFFE6D4AE, 0xFFFFF4E0]);
      for (final k in const [0.3, 0.55]) {
        final hx = 50 + s * (18 + 22 * k), hy = 31 - 18 * k * k - 4 * k;
        final rg2 = Path()..addRect(Rect.fromCenter(center: Offset(hx, hy), width: 2.2, height: 5.6));
        _fill(c, rg2, 0xFFD08A42);
      }
      if (s > 0) _rim(c, horn, 1.2, 0.4, 0xFF7FF4FF, 1.0);
    }
    final dome = Path()
      ..moveTo(28, 44)
      ..cubicTo(26, 24, 38, 12, 50, 12)
      ..cubicTo(62, 12, 74, 24, 72, 44)
      ..close();
    _ink(c, dome, 0.8);
    _rad(c, dome, const Offset(42, 22), 34, const [0xFFF0F6FA, 0xFF95A4B6, 0xFF2E3844], const [0, 0.35, 1]);
    _rim(c, dome, 1.8, 0, 0xFF7FF4FF, 1.4);
    final crest = Path()
      ..moveTo(47.6, 12.4)
      ..lineTo(52.4, 12.4)
      ..lineTo(53, 43)
      ..lineTo(47, 43)
      ..close();
    _ink(c, crest, 0.4);
    _lin(c, crest, const Offset(47, 0), const Offset(53, 0), const [0xFFB06A28, 0xFFFFD08A, 0xFFB06A28]);
    for (var k = 0; k < 5; k++) {
      _fill(c, Bk.circle(50, 17 + k * 5.6, 0.7), 0xFFFFF0D0);
    }
    // deep shadow band under the brow with the glowing eyes
    final shadow = Path()
      ..moveTo(30, 42)
      ..lineTo(70, 42)
      ..lineTo(67, 51)
      ..cubicTo(60, 53, 40, 53, 33, 51)
      ..close();
    _fill(c, shadow, 0xFF07090C);
    for (final s in const [-1.0, 1.0]) {
      final ex = 50 + s * 9;
      _bloom(c, ex, 47, 10, 0x3FE8FF, 0.8);
      _fill(
          c,
          Path()
            ..moveTo(ex - 3.6, 46.6 + s * 0.6)
            ..quadraticBezierTo(ex, 45, ex + 3.6, 46.6 - s * 0.6)
            ..quadraticBezierTo(ex, 48.6, ex - 3.6, 46.6 + s * 0.6)
            ..close(),
          0xFFBFFBFF);
    }
    final brow = Path()..addRRect(RRect.fromLTRBR(27, 39.5, 73, 44.5, const Radius.circular(1.6)));
    _ink(c, brow, 0.6);
    _lin(c, brow, const Offset(0, 39.5), const Offset(0, 44.5), const [0xFFFFD08A, 0xFFB06A28, 0xFF5A3010]);
    final guard = Path()
      ..moveTo(48.4, 44)
      ..lineTo(51.6, 44)
      ..lineTo(51.2, 52)
      ..lineTo(48.8, 52)
      ..close();
    _ink(c, guard, 0.4);
    _lin(c, guard, const Offset(48, 0), const Offset(52, 0), const [0xFF5A6470, 0xFFD8E2EC]);
    _particles(c, 57, 5, rune, 70, 66, 26, rise: 8);
  }

  static const double _pi = math.pi;
}
