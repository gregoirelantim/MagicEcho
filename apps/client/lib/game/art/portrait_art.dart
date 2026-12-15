// v3 portraits: stylised dark-fantasy card art. The face stays mostly in the
// shadow of the hat / helm / hood with glowing eyes and only a lit sliver;
// strong costume shapes (same identity cues as the in-game silhouette),
// dramatic rim light in the element colour, dark background + element aura.
// Painted in a 100x100 box, recorded once, rasterised per size bucket
// (80 / 160 / 320 px) and replayed as vectors above that (home splash).
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';
import 'portrait_new.dart';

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
  static bool has(int i) => i >= 0 && i < 12;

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
    final j = has(i) ? i : 0;
    Fx.glow(c, r.left + _lx[j] * k, r.top + _ly[j] * k, (_lr[j] + 4 * fl) * k, _lc[j], _la[j] + 0.15 * fl);
    c.restore();
  }

  // live flicker light per hero: key light position / radius / colour / alpha
  static const List<double> _lx = [79, 21, 22, 50, 84, 13.5, 64, 70, 66, 64, 62, 60];
  static const List<double> _ly = [24, 75, 21, 46, 36, 43, 40, 34, 32, 34, 36, 30];
  static const List<double> _lr = [16, 16, 14, 13, 14, 12, 12, 14, 14, 14, 14, 14];
  static const List<int> _lc = [0xFF7A1A, 0x7FE8FF, 0xFFB040, 0xB458FF, 0x3FE8FF, 0xFFE6A8, 0xFF5AA0, 0xFFB347, 0xFF7A2A, 0x5CF0FF, 0xFF3A2A, 0x8C9CFF];
  static const List<double> _la = [0.35, 0.3, 0.32, 0.22, 0.3, 0.3, 0.22, 0.25, 0.25, 0.25, 0.25, 0.25];

  static Picture _record(int i) {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    c.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 100, 100)));
    switch (i) {
      case 1:
        _glacius(c);
      case 2:
        _sylve(c);
      case 3:
        _umbra(c);
      case 4:
        _brann(c);
      case 5:
        _kael(c);
      case 6:
        _vesper(c);
      case 0:
        _pyra(c);
      default:
        NewPortraits.paint(c, i);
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

  // ------------------------------------------------------------ shared bits
  static Path _box() => Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100));

  static void _haze(Canvas c, double x, double y, double rx, double ry, int col, double blur) {
    _f
      ..shader = null
      ..blendMode = BlendMode.srcOver
      ..color = Color(col)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), _f);
    _f.maskFilter = null;
  }

  /// Standard bust shoulders (same footprint for every hero).
  static Path _shoulders([double top = 74]) => Path()
    ..moveTo(-2, 102)
    ..lineTo(-2, 90)
    ..cubicTo(10, 80, 24, top + 2, 36, top)
    ..lineTo(64, top)
    ..cubicTo(76, top + 2, 90, 80, 102, 90)
    ..lineTo(102, 102)
    ..close();

  /// Ice / glass crystal from base (x0,y0) to tip (x1,y1): two facets + ridge.
  static void _shard(Canvas c, double x0, double y0, double x1, double y1, double w,
      {int lit0 = 0xFF1E6C94, int lit1 = 0xFFC0F2FF, int dk0 = 0xFF04182A, int dk1 = 0xFF1A5A82}) {
    final dx = x1 - x0, dy = y1 - y0;
    final len = math.sqrt(dx * dx + dy * dy);
    final ux = dx / len, uy = dy / len;
    Offset t(double u, double v) => Offset(x0 + ux * u - uy * v, y0 + uy * u + ux * v);
    final a0 = t(0, -w), a1 = t(len * 0.72, -w), tip = Offset(x1, y1), b1 = t(len * 0.72, w), b0 = t(0, w);
    final m0 = t(0, 0), m1 = t(len * 0.72, w * 0.1);
    final all = Path()
      ..moveTo(a0.dx, a0.dy)
      ..lineTo(a1.dx, a1.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(b1.dx, b1.dy)
      ..lineTo(b0.dx, b0.dy)
      ..close();
    _ink(c, all, 0.5);
    final fa = Path()
      ..moveTo(a0.dx, a0.dy)
      ..lineTo(a1.dx, a1.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(m1.dx, m1.dy)
      ..lineTo(m0.dx, m0.dy)
      ..close();
    final fb = Path()
      ..moveTo(m0.dx, m0.dy)
      ..lineTo(m1.dx, m1.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(b1.dx, b1.dy)
      ..lineTo(b0.dx, b0.dy)
      ..close();
    // v<0 is the left side for upward shards: lit facet
    _lin(c, fa, m0, tip, [lit0, lit1]);
    _lin(c, fb, m0, tip, [dk0, dk1]);
    _line(c, Path()..moveTo(m0.dx, m0.dy)..lineTo(m1.dx, m1.dy)..lineTo(tip.dx, tip.dy), 0xAAFFFFFF, 0.45);
    final g = t(len * 0.8, -w * 0.35);
    _fill(c, Bk.oval(g.dx, g.dy, 0.7, 0.7), 0xDDFFFFFF);
  }

  static void _flake(Canvas c, double x, double y, double r, int col) {
    final p = Path();
    for (var k = 0; k < 6; k++) {
      final a = k / 6 * 2 * _pi + 0.26;
      final ca = math.cos(a), sa = math.sin(a);
      p
        ..moveTo(x, y)
        ..lineTo(x + ca * r, y + sa * r);
      for (final u in const [0.45, 0.72]) {
        final bx = x + ca * r * u, by = y + sa * r * u;
        final l = r * (0.95 - u) * 0.7;
        for (final s in const [-1.0, 1.0]) {
          final b = a + s * 0.85;
          p
            ..moveTo(bx, by)
            ..lineTo(bx + math.cos(b) * l, by + math.sin(b) * l);
        }
      }
    }
    _line(c, p, col, 0.6);
  }

  /// Leaf / feather with vein, gradient base→tip and optional lit edge.
  static void _leafP(Canvas c, double x, double y, double a, double len, double wid, int col,
      {int litC = 0, int tipC = 0, bool barbs = false}) {
    final p = Bk.leaf(x, y, a, len, wid);
    final ca = math.cos(a), sa = math.sin(a);
    final e = Offset(x + ca * len, y + sa * len);
    _ink(c, p, 0.45);
    if (tipC != 0) {
      _lin(c, p, Offset(x, y), e, [darkC(col, 0.35), col, tipC], const [0, 0.6, 0.78]);
    } else {
      _lin(c, p, Offset(x, y), e, [darkC(col, 0.4), col, lightC(col, 0.14)]);
    }
    _line(c, Path()..moveTo(x, y)..lineTo(x + ca * len * 0.88, y + sa * len * 0.88), withA(darkC(col, 0.55), 0.85),
        0.45);
    if (barbs) {
      final bp = Path();
      for (var k = 1; k < 5; k++) {
        final u = len * k / 5.5;
        for (final s in const [-1.0, 1.0]) {
          final bx = x + ca * u, by = y + sa * u;
          final w = wid * 0.8 * math.sin(k / 5.5 * _pi);
          bp
            ..moveTo(bx, by)
            ..lineTo(bx + ca * 1.6 - sa * w * s, by + sa * 1.6 + ca * w * s);
        }
      }
      _line(c, bp, withA(darkC(col, 0.6), 0.5), 0.3);
    }
    if (litC != 0) _rim(c, p, -0.9, -0.5, litC, 0.9);
  }

  /// Feather: narrow quill, rounded asymmetric vane, split notch, coloured tip.
  static void _feather(Canvas c, double x, double y, double a, double len, double wid, int col,
      {int litC = 0, int tipC = 0}) {
    final ca = math.cos(a), sa = math.sin(a);
    Offset t(double u, double v) => Offset(x + ca * u - sa * v, y + sa * u + ca * v);
    final l1 = t(len * 0.3, -wid * 0.8), l2 = t(len * 0.85, -wid * 1.05), l3 = t(len, -wid * 0.15);
    final r0 = t(len * 1.03, wid * 0.45), r1 = t(len * 0.86, wid * 0.85);
    final r2 = t(len * 0.55, wid * 1.0), r3 = t(len * 0.2, wid * 0.6);
    final p = Path()
      ..moveTo(x, y)
      ..cubicTo(l1.dx, l1.dy, l2.dx, l2.dy, l3.dx, l3.dy)
      ..quadraticBezierTo(r0.dx, r0.dy, r1.dx, r1.dy)
      ..cubicTo(r2.dx, r2.dy, r3.dx, r3.dy, x, y)
      ..close();
    final e = t(len, 0);
    _ink(c, p, 0.45);
    _lin(c, p, Offset(x, y), e, tipC != 0 ? [darkC(col, 0.4), col, tipC, darkC(tipC, 0.3)] : [darkC(col, 0.4), col],
        tipC != 0 ? const [0, 0.55, 0.8, 1] : null);
    final q = t(len * 0.92, wid * 0.1);
    _line(c, Path()..moveTo(x, y)..lineTo(q.dx, q.dy), withA(lightC(col, 0.35), 0.8), 0.45);
    final n0 = t(len * 0.62, -wid * 1.0), n1 = t(len * 0.5, -wid * 0.25);
    _line(c, Path()..moveTo(n0.dx, n0.dy)..lineTo(n1.dx, n1.dy), 0xCC061414, 0.5);
    if (litC != 0) _rim(c, p, -0.9, -0.5, litC, 0.9);
  }

  /// Thick tapered branch drawn as ink + wood + lit edge strokes.
  static void _branch(Canvas c, Path p, double w, int wood, int lit) {
    _line(c, p, 0xE0080408, w + 1.4);
    _line(c, p, wood, w);
    c.save();
    c.translate(-w * 0.22, -w * 0.18);
    _line(c, p, lit, w * 0.3);
    c.restore();
  }

  static void _eyeGlow(Canvas c, double ex, double ey, double s, int glow, int core,
      {double w = 4, double up = 2.6, double tilt = 0.6, double bloom = 9}) {
    final eye = Path()
      ..moveTo(ex - w, ey + 0.8 - s * tilt)
      ..quadraticBezierTo(ex - 0.5 * s, ey - up, ex + w, ey - 0.6 + s * tilt)
      ..quadraticBezierTo(ex, ey + 1.6, ex - w, ey + 0.8 - s * tilt)
      ..close();
    _bloom(c, ex, ey, bloom, glow, 0.75);
    _fill(c, eye, 0xFF000000 | lightC(0xFF000000 | glow, 0.25));
    _fill(c, Bk.oval(ex + 0.3 * s, ey - 0.1, 0.9, 1.0), lightC(0xFF000000 | glow, 0.85));
  }

  /// Dagger at hilt (x,y) pointing along [a]: guard, grip, pommel, blade.
  static void _dagger(Canvas c, double x, double y, double a, double len,
      {required List<int> blade, required int edge, required int guard, bool glass = false}) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    // grip + pommel (behind the hand)
    final grip = Path()..addRRect(RRect.fromLTRBR(-8, -1.5, 1, 1.5, const Radius.circular(0.8)));
    _ink(c, grip, 0.4);
    _lin(c, grip, const Offset(0, -1.5), const Offset(0, 1.5), const [0xFF4A3A44, 0xFF14100E]);
    for (var k = 0; k < 4; k++) {
      _line(c, Path()..moveTo(-7 + k * 2.0, -1.5)..lineTo(-6 + k * 2.0, 1.5), 0x66000000, 0.4);
    }
    _ink(c, Bk.circle(-9, 0, 2), 0.4);
    _rad(c, Bk.circle(-9, 0, 2), const Offset(-9.6, -0.6), 2.4, [lightC(guard, 0.4), guard, darkC(guard, 0.5)]);
    // blade
    final b = Path()
      ..moveTo(3, -2.1)
      ..quadraticBezierTo(len * 0.55, -3.2, len, 0)
      ..quadraticBezierTo(len * 0.6, 1.4, 3, 1.9)
      ..close();
    if (glass) _bloom(c, len * 0.55, 0, len * 0.7, edge & 0xFFFFFF, 0.35);
    _ink(c, b, glass ? 0.35 : 0.5);
    _lin(c, b, const Offset(0, -3), const Offset(0, 2), blade);
    _line(c, Path()..moveTo(3.5, -1.6)..quadraticBezierTo(len * 0.55, -2.7, len - 0.6, -0.1), edge, 0.55);
    _line(c, Path()..moveTo(3.5, -1.6)..quadraticBezierTo(len * 0.55, -2.7, len - 0.6, -0.1), withA(edge, 0.5), 1.6, 1.0);
    _line(c, Path()..moveTo(4, 0)..lineTo(len * 0.8, -0.4), glass ? 0x9960E8FF : 0x44000000, 0.4);
    if (glass) {
      _line(c, Path()..moveTo(len * 0.3, 1.2)..lineTo(len * 0.62, -0.6), 0xCCFFFFFF, 0.35);
      _fill(c, Bk.oval(len * 0.7, -1.2, 1.4, 0.5), 0xCCFFFFFF);
    }
    // guard
    final gd = Path()
      ..moveTo(0.6, -4.6)
      ..quadraticBezierTo(2.6, -2.4, 3.4, -2.2)
      ..lineTo(3.4, 2.2)
      ..quadraticBezierTo(2.6, 2.4, 0.6, 4.6)
      ..lineTo(1.4, 0)
      ..close();
    _ink(c, gd, 0.4);
    _lin(c, gd, const Offset(0, -4.6), const Offset(0, 4.6), [lightC(guard, 0.45), guard, darkC(guard, 0.5)]);
    c.restore();
  }

  static void _fist(Canvas c, double x, double y, double a, int col, int stud) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    final f = Path()..addRRect(RRect.fromLTRBR(-3.6, -4.4, 3.6, 4.4, const Radius.circular(2.6)));
    _ink(c, f, 0.5);
    _lin(c, f, const Offset(-3.6, -4.4), const Offset(3.6, 4.4), [lightC(col, 0.2), col, darkC(col, 0.55)]);
    for (var k = 0; k < 3; k++) {
      _line(c, Path()..moveTo(1.4, -2.6 + k * 2.6)..lineTo(3.4, -2.6 + k * 2.6), 0x66000000, 0.4);
    }
    _fill(c, Bk.circle(-1.2, 0, 0.8), stud);
    c.restore();
  }

  // ================================================================== Glacius
  static void _glacius(Canvas c) {
    const ice = 0x7FE8FF;
    _rad(c, _box(), const Offset(24, 72), 100, const [0xFF143C52, 0xFF081624, 0xFF02050A], const [0, 0.4, 1]);
    _flake(c, 80, 19, 12, 0x506FD8F0);
    _flake(c, 14, 30, 7, 0x386FD8F0);
    _flake(c, 90, 58, 6, 0x386FD8F0);
    _bloom(c, 22, 74, 52, 0x2FB8E8, 0.36);
    _particles(c, 71, 14, 0xBFF4FF, 54, 40, 40, rise: 4);

    // ice-crystal spikes growing from the back
    for (final s in const [-1.0, 1.0]) {
      _shard(c, 50 + s * 20, 82, 50 + s * 30, 30, 4.4);
      _shard(c, 50 + s * 28, 86, 50 + s * 43, 46, 3.8);
      _shard(c, 50 + s * 36, 92, 50 + s * 50, 70, 3.0);
    }
    // breastplate
    final chest = _shoulders();
    _ink(c, chest);
    _lin(c, chest, const Offset(10, 76), const Offset(90, 100), const [0xFF5A6E84, 0xFF2A3848, 0xFF0C121A]);
    _line(c, Path()..moveTo(50.6, 76)..lineTo(50.6, 102), 0xFF0A1018, 1.4);
    _line(c, Path()..moveTo(49.4, 76)..lineTo(49.4, 102), 0x99D8ECF8, 0.6);
    final gm = Path()
      ..moveTo(50, 83)
      ..lineTo(54.2, 89)
      ..lineTo(50, 96)
      ..lineTo(45.8, 89)
      ..close();
    _bloom(c, 50, 89, 14, ice, 0.7);
    _ink(c, gm, 0.4);
    _lin(c, gm, const Offset(46, 83), const Offset(54, 96), const [0xFFFFFFFF, 0xFF7FE8FF, 0xFF1A6A9A]);
    // pauldrons: layered plates with frost on the top edge
    for (final s in const [-1.0, 1.0]) {
      final pd = Path()
        ..moveTo(50 + s * 13, 98)
        ..cubicTo(50 + s * 12, 84, 50 + s * 20, 72, 50 + s * 32, 69)
        ..cubicTo(50 + s * 43, 67, 50 + s * 51, 72, 50 + s * 55, 81)
        ..cubicTo(50 + s * 50, 91, 50 + s * 40, 100, 50 + s * 24, 106)
        ..close();
      _ink(c, pd, 0.9);
      _lin(c, pd, Offset(50 + s * 16, 68), Offset(50 + s * 48, 102),
          s < 0 ? const [0xFFD0E2EE, 0xFF6E849A, 0xFF1A2430] : const [0xFF8AA0B4, 0xFF3A4C60, 0xFF0E141C],
          const [0, 0.4, 1]);
      final top = Path()
        ..moveTo(50 + s * 12, 86)
        ..cubicTo(50 + s * 16, 76, 50 + s * 22, 72, 50 + s * 32, 70)
        ..cubicTo(50 + s * 43, 68, 50 + s * 51, 73, 50 + s * 56, 82);
      c.save();
      c.clipPath(pd);
      for (var k = 1; k <= 3; k++) {
        c.save();
        c.translate(s * 1.5 * k, 7.5 * k);
        _line(c, top, 0xCC0A1018, 1.5);
        c.translate(0, -0.9);
        _line(c, top, s < 0 ? 0xAAE8F6FF : 0x66B8CCE0, 0.55);
        c.restore();
      }
      c.restore();
      _rim(c, pd, 0, 1.3, 0xFFE8FCFF, 1.2);
      if (s < 0) _rim(c, pd, -1.6, 0, 0xFF8FF0FF, 1.4);
      for (var k = 0; k < 3; k++) {
        _fill(c, Bk.circle(50 + s * (24 + k * 9.0), 73.6 - (k == 1 ? 1.6 : 0) + (k == 2 ? 1.2 : 0), 0.8), 0xFFDDEEFA);
      }
      // frost crystals growing on the plate
      _shard(c, 50 + s * 30, 72, 50 + s * 33, 61, 1.8);
      _shard(c, 50 + s * 39, 71, 50 + s * 46, 63, 1.5);
    }
    // gorget
    for (var k = 2; k >= 0; k--) {
      final y0 = 63.0 + k * 4.4;
      final w0 = 14.0 + k * 2.8;
      final g = Path()
        ..moveTo(50 - w0, y0 + 5)
        ..quadraticBezierTo(50, y0 - 2, 50 + w0, y0 + 5)
        ..lineTo(50 + w0 - 1, y0 + 8.8)
        ..quadraticBezierTo(50, y0 + 2.2, 50 - w0 + 1, y0 + 8.8)
        ..close();
      _ink(c, g, 0.6);
      _lin(c, g, Offset(50 - w0, 0), Offset(50 + w0, 0), const [0xFFC0D4E4, 0xFF5A6E84, 0xFF101820]);
    }

    // ice crest behind the helm top
    _shard(c, 50, 24, 50, -4, 4.6);
    _shard(c, 43, 22, 33, 2, 3.2);
    _shard(c, 57, 22, 67, 2, 3.2);
    _shard(c, 37, 27, 24, 13, 2.6);
    _shard(c, 63, 27, 76, 13, 2.6);
    // great helm
    final helm = Path()
      ..moveTo(32, 66)
      ..lineTo(30.5, 32)
      ..cubicTo(30.5, 19, 39, 13, 50, 13)
      ..cubicTo(61, 13, 69.5, 19, 69.5, 32)
      ..lineTo(68, 66)
      ..quadraticBezierTo(60, 72, 50, 73)
      ..quadraticBezierTo(40, 72, 32, 66)
      ..close();
    _ink(c, helm, 0.9);
    _lin(c, helm, const Offset(30, 0), const Offset(70, 0), const [0xFFDCEEFA, 0xFF8AA0B6, 0xFF3C4E62, 0xFF0E1620],
        const [0, 0.22, 0.56, 1]);
    _shadeIn(c, helm, 0, 6, 0x99060A10, 9, 3.5);
    _rim(c, helm, -1.8, 0, 0xFF9FF2FF, 1.6);
    _rim(c, helm, 0, -1.2, 0x88E8FCFF, 1.0);
    _line(c, Path()..moveTo(35, 19)..quadraticBezierTo(33.4, 26, 34, 33), 0xAAFFFFFF, 1.6, 1.0);
    // centre ridge
    _line(c, Path()..moveTo(50.7, 13.6)..lineTo(50.7, 35), 0xCC0A1018, 1.4);
    _line(c, Path()..moveTo(49.5, 13.6)..lineTo(49.5, 35), 0xCCF4FBFF, 0.6);
    // brow band with rivets
    final band = Path()
      ..moveTo(30.6, 33)
      ..quadraticBezierTo(50, 30.5, 69.4, 33)
      ..lineTo(69.2, 38.6)
      ..quadraticBezierTo(50, 36.2, 30.8, 38.6)
      ..close();
    _ink(c, band, 0.5);
    _lin(c, band, const Offset(30, 0), const Offset(70, 0), const [0xFFC8D8E6, 0xFF7A8EA2, 0xFF2A3644]);
    for (var k = 0; k < 6; k++) {
      final x = 33.5 + k * 6.6;
      _fill(c, Bk.circle(x, 35.4 - math.sin(k / 5 * _pi) * 0.6, 0.65), k < 3 ? 0xFFF4FBFF : 0xFF9AACBE);
    }
    // visor: eye slit, breath slit, holes
    final slit = Path()
      ..moveTo(33.6, 40.2)
      ..quadraticBezierTo(50, 39.2, 66.4, 40.2)
      ..lineTo(65.6, 44.6)
      ..quadraticBezierTo(50, 46.2, 34.4, 44.6)
      ..close();
    _fill(c, slit, 0xFF03060A);
    _line(c, Path()..moveTo(34.6, 45.2)..quadraticBezierTo(50, 46.8, 65.4, 45.2), 0x88DDEEFF, 0.5);
    final breath = Path()..addRect(const Rect.fromLTRB(48.9, 46, 51.1, 66));
    _fill(c, breath, 0xFF03060A);
    for (final s in const [-1.0, 1.0]) {
      for (var r = 0; r < 3; r++) {
        for (var q = 0; q < 2; q++) {
          final x = 50 + s * (6 + q * 3.6), y = 52.0 + r * 4;
          _fill(c, Bk.circle(x, y, 0.75), 0xFF05080C);
          _fill(c, Bk.oval(x, y + 0.8, 0.6, 0.25), s < 0 ? 0x88FFFFFF : 0x44FFFFFF);
        }
      }
      _line(c, Path()..moveTo(50 + s * 14.5, 46)..quadraticBezierTo(50 + s * 15, 56, 50 + s * 13.5, 66), 0x66080C12, 0.8);
    }
    // glowing eyes inside the slit
    for (final s in const [-1.0, 1.0]) {
      final ex = 50 + s * 8.6;
      _bloom(c, ex, 42.6, 11, ice, 0.9);
      _fill(
          c,
          Path()
            ..moveTo(ex - 3.4, 42.8)
            ..quadraticBezierTo(ex, 41.2, ex + 3.4, 42.8)
            ..quadraticBezierTo(ex, 44, ex - 3.4, 42.8)
            ..close(),
          0xFFE8FDFF);
    }
    _line(c, Path()..moveTo(36, 42.7)..lineTo(64, 42.7), 0x447FE8FF, 1.6, 1.2);
    // frost creeping on the helm edges
    final fr = Path();
    for (final p in const [
      [32.0, 50.0, -0.4],
      [32.5, 58.0, 0.3],
      [36.0, 66.0, 0.9],
      [33.0, 24.0, -0.8]
    ]) {
      final x = p[0], y = p[1], a = p[2];
      fr
        ..moveTo(x, y)
        ..lineTo(x + math.cos(a) * 4, y + math.sin(a) * 4)
        ..moveTo(x + math.cos(a) * 2, y + math.sin(a) * 2)
        ..lineTo(x + math.cos(a + 0.8) * 3.4, y + math.sin(a + 0.8) * 3.4)
        ..moveTo(x + math.cos(a) * 2, y + math.sin(a) * 2)
        ..lineTo(x + math.cos(a - 0.8) * 3.4, y + math.sin(a - 0.8) * 3.4);
    }
    _line(c, fr, 0xCCF0FCFF, 0.45);

    // gauntlet cradling the frost orb (key light)
    final arm = Path()
      ..moveTo(-4, 98)
      ..lineTo(4, 106)
      ..lineTo(27, 90)
      ..lineTo(17, 82)
      ..close();
    _ink(c, arm);
    _lin(c, arm, const Offset(8, 82), const Offset(18, 100), const [0xFFD0E0EE, 0xFF5A6E84, 0xFF161E2A]);
    _line(c, Path()..moveTo(3, 98)..lineTo(19, 86), 0xAA0A1018, 1.0);
    _line(c, Path()..moveTo(8, 101)..lineTo(23, 89.6), 0xAA0A1018, 1.0);
    final palm = Bk.oval(21, 86.5, 10, 4.6);
    _ink(c, palm, 0.7);
    _lin(c, palm, const Offset(12, 82), const Offset(30, 90), const [0xFFE0EEF8, 0xFF6A7E94, 0xFF1A2430]);
    _bloom(c, 21, 75, 38, 0x3FC8FF, 0.6);
    final orb = Bk.circle(21, 74.5, 11.5);
    _ink(c, orb, 0.6);
    _rad(c, orb, const Offset(17.6, 70.4), 15, const [0xFFFFFFFF, 0xFFC8F8FF, 0xFF48C8F0, 0xFF0C3A66],
        const [0, 0.16, 0.52, 1]);
    _flake(c, 21, 74.5, 7.4, 0x99FFFFFF);
    _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(21, 74.5), radius: 9.2), 0.3, 2.4), 0x77FFFFFF, 0.6);
    _fill(c, Bk.oval(16.8, 69.6, 3.2, 2.0), 0xDDFFFFFF);
    _bloom(c, 21, 74.5, 12, 0xBFF6FF, 0.85);
    for (final s in const [-1.0, 1.0]) {
      final tl = Path()
        ..moveTo(21 + s * 6.5, 87.5)
        ..quadraticBezierTo(21 + s * 15, 80, 21 + s * 10.4, 66)
        ..quadraticBezierTo(21 + s * 12, 78, 21 + s * 3.2, 86)
        ..close();
      _ink(c, tl, 0.45);
      _lin(c, tl, Offset(21 + s * 4, 86), Offset(21 + s * 12, 66), const [0xFF2A3644, 0xFF9AB0C4, 0xFFF0FAFF]);
    }
    _haze(c, 72, 98, 30, 6, 0x22CFF4FF, 5);
    _particles(c, 77, 6, 0xDFFAFF, 52, 64, 40);
  }

  // ================================================================== Sylve
  static void _sylve(Canvas c) {
    const amber = 0xFFB040;
    const fly = 0xC8FF6A;
    _rad(c, _box(), const Offset(24, 22), 100, const [0xFF2C3816, 0xFF0C180C, 0xFF030604], const [0, 0.4, 1]);
    // light shafts through the canopy
    for (final b in const [
      [36.0, 6.0],
      [58.0, 4.0],
      [74.0, 5.0]
    ]) {
      final p = Path()
        ..moveTo(b[0], -2)
        ..lineTo(b[0] + b[1], -2)
        ..lineTo(b[0] + b[1] + 22, 104)
        ..lineTo(b[0] + 16, 104)
        ..close();
      _f
        ..shader = null
        ..color = const Color(0x12FFE8A0)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      c.drawPath(p, _f);
      _f.maskFilter = null;
    }
    // dark foliage at the frame edges
    for (final b in const [
      [4.0, 62.0, 15.0],
      [96.0, 28.0, 14.0],
      [94.0, 78.0, 12.0],
      [70.0, 0.0, 10.0]
    ]) {
      for (var k = 0; k < 7; k++) {
        _fill(c, Bk.leaf(b[0], b[1], k / 7 * 2 * _pi + 0.3, b[2], b[2] * 0.32), 0xFF081408);
      }
    }
    _bloom(c, 22, 21, 44, 0xFF9A30, 0.3);
    _particles(c, 83, 14, fly, 58, 46, 40, rise: 12);

    // sap staff behind the left shoulder, amber crystal on top (key light)
    final shaft = Path()
      ..moveTo(8, 104)
      ..lineTo(13, 104)
      ..lineTo(24.4, 33)
      ..lineTo(20.6, 32.4)
      ..close();
    _ink(c, shaft);
    _lin(c, shaft, const Offset(8, 0), const Offset(24, 0), const [0xFF8A5A30, 0xFF4A3018, 0xFF1E140A]);
    final vine = Path()..moveTo(11, 100);
    for (var k = 0; k < 7; k++) {
      final y = 96.0 - k * 9.6;
      final x = 10.6 + (100 - y) * 0.155;
      vine.quadraticBezierTo(x + (k.isEven ? 4 : -4), y - 2, x + 0.6, y - 6);
    }
    _line(c, vine, 0xFF0A1406, 2.0);
    _line(c, vine, 0xFF5A8A2A, 1.0);
    for (var k = 0; k < 4; k++) {
      final y = 90.0 - k * 15;
      final x = 11.4 + (100 - y) * 0.155;
      _leafP(c, x + 1, y, k.isEven ? -0.5 : _pi + 0.5, 6, 2.2, 0xFF5A8A2A);
    }
    // root prongs cradling the crystal
    for (final p in const [
      [-1.0, 13.6, 14.0],
      [1.0, 30.4, 14.0],
      [0.0, 22.0, 6.0]
    ]) {
      final pr = Path()
        ..moveTo(22.5, 33)
        ..quadraticBezierTo(22.5 + p[0] * 11, 28, p[1], p[2]);
      _branch(c, pr, p[0] == 0 ? 1.4 : 2.0, 0xFF6A4424, 0xFFFFC870);
    }
    final cry = Path()
      ..moveTo(22, 8)
      ..lineTo(26.8, 14.4)
      ..lineTo(26.4, 26)
      ..lineTo(22, 31)
      ..lineTo(17.6, 26)
      ..lineTo(17.2, 14.4)
      ..close();
    _bloom(c, 22, 20, 22, 0xFF9A20, 0.85);
    _ink(c, cry, 0.5);
    _lin(c, cry, const Offset(17, 8), const Offset(27, 31), const [0xFFFFF6C8, 0xFFFFB848, 0xFFB85A10, 0xFF6A2A08],
        const [0, 0.35, 0.75, 1]);
    _line(c, Path()..moveTo(22, 8)..lineTo(22, 31)..moveTo(17.2, 14.4)..lineTo(22, 18)..lineTo(26.8, 14.4),
        0x88FFF4D0, 0.45);
    _fill(c, Bk.oval(19.6, 15, 0.9, 2.6), 0xDDFFFFFF);
    _bloom(c, 22, 19, 8, 0xFFE8A0, 0.9);
    for (final d in const [
      [25.0, 36.0, 1.1],
      [20.0, 41.0, 0.8]
    ]) {
      final dp = Path()
        ..moveTo(d[0], d[1] - d[2] * 2.2)
        ..quadraticBezierTo(d[0] + d[2] * 1.2, d[1], d[0], d[1] + d[2])
        ..quadraticBezierTo(d[0] - d[2] * 1.2, d[1], d[0], d[1] - d[2] * 2.2)
        ..close();
      _bloom(c, d[0], d[1], 5, amber, 0.7);
      _fill(c, dp, 0xFFFFC050);
    }

    // leaf cloak: dark base + two rows of overlapping leaves
    final cloak = _shoulders(72);
    _ink(c, cloak);
    _lin(c, cloak, const Offset(0, 72), const Offset(100, 100), const [0xFF2A4418, 0xFF142810, 0xFF060E06]);
    const pal = [0xFF3E6A26, 0xFF2A5020, 0xFF5A8430, 0xFF46682A];
    final rng = ArtRng(5);
    for (var row = 1; row >= 0; row--) {
      for (var k = 0; k < 10; k++) {
        final x = -2 + k * 11.5 + (row == 1 ? 5.5 : 0) + rng.signed() * 1.2;
        final t = (x - 50) / 50;
        if (row == 0 && t.abs() < 0.22) continue; // keep the neck clear
        final y = 72 + t * t * 15 + row * 11 + rng.signed() * 1.2;
        final a = _pi / 2 - t * 0.95 + rng.signed() * 0.18;
        _leafP(c, x, y, a, 15.5 - row * 1.5, 5.6, pal[(k + row) % 4], litC: x < 46 ? 0xCCFFC060 : 0);
      }
    }
    final neck = Path()
      ..moveTo(45.4, 58)
      ..lineTo(55.4, 58)
      ..lineTo(56.6, 76)
      ..lineTo(44.2, 76)
      ..close();
    _lin(c, neck, const Offset(0, 58), const Offset(0, 76), const [0xFF050604, 0xFF2E2616]);
    _rim(c, neck, -1.4, 0, 0x99FFB050, 1.0);
    // standing leaf collar
    for (final s in const [-1.0, 1.0]) {
      for (var k = 2; k >= 0; k--) {
        _leafP(c, 50 + s * (8 + k * 3), 74, -_pi / 2 + s * (0.42 + k * 0.38), 15 - k * 1.2, 4.6,
            k == 1 ? 0xFF5A8430 : 0xFF3A6424,
            litC: s < 0 ? 0xCCFFC060 : 0);
      }
    }
    for (final s in const [-1.0, 1.0]) {
      _leafP(c, 50, 73, _pi / 2 + s * 0.5, 9, 3.2, s < 0 ? 0xFF5A8430 : 0xFF3A6424, litC: s < 0 ? 0xCCFFC060 : 0);
    }
    _bloom(c, 50, 73.4, 6, amber, 0.7);
    _ink(c, Bk.oval(50, 73.4, 1.8, 2.2), 0.4);
    _lin(c, Bk.oval(50, 73.4, 1.8, 2.2), const Offset(48, 71), const Offset(52, 76), const [0xFFFFF2C0, 0xFFFFA830, 0xFF8A3A08]);
    // leafy hair mass behind the face
    final hair = Path()
      ..moveTo(50, 20)
      ..cubicTo(62, 20, 70, 26, 71, 38)
      ..cubicTo(72, 50, 75, 60, 82, 68)
      ..lineTo(75, 67)
      ..lineTo(79, 76)
      ..cubicTo(70, 73, 66, 68, 63, 60)
      ..lineTo(37, 60)
      ..cubicTo(34, 68, 30, 73, 21, 76)
      ..lineTo(25, 67)
      ..lineTo(18, 68)
      ..cubicTo(25, 60, 28, 50, 29, 38)
      ..cubicTo(30, 26, 38, 20, 50, 20)
      ..close();
    _ink(c, hair, 0.7);
    for (final l in const [
      [28.0, 44.0, 2.9],
      [26.0, 58.0, 2.5],
      [72.0, 44.0, 0.25],
      [74.0, 58.0, 0.6]
    ]) {
      _leafP(c, l[0], l[1], l[2], 9, 3.2, l[0] < 50 ? 0xFF3A6424 : 0xFF22421A, litC: l[0] < 50 ? 0xCCFFC060 : 0);
    }
    _lin(c, hair, const Offset(24, 20), const Offset(76, 76), const [0xFF2A4418, 0xFF12220C, 0xFF050A04]);
    _rim(c, hair, -1.6, -0.4, 0xFFFFC060, 1.3);
    for (var k = 0; k < 6; k++) {
      final s = k.isEven ? -1.0 : 1.0;
      final x = 50 + s * (17 + (k ~/ 2) * 3.0);
      _line(c, Path()..moveTo(x, 30 + k * 2.0)..cubicTo(x + s * 4, 44, x + s * 2, 58, x + s * 5, 70),
          s < 0 ? 0x66FFC060 : 0x33000000, 0.5);
    }
    // face in the crown's shadow, amber sliver on the left
    final face = Path()
      ..moveTo(37, 40)
      ..cubicTo(36.5, 53, 43, 63.5, 50.5, 65.6)
      ..cubicTo(58, 63.5, 64.5, 53, 64, 40)
      ..close();
    _ink(c, face, 0.6);
    _lin(c, face, const Offset(0, 40), const Offset(0, 66), const [0xFF060805, 0xFF14160C, 0xFF3A2E1A],
        const [0, 0.55, 1]);
    _rim(c, face, -2.2, 0.6, 0xFFFFB050, 1.8, 0.9);
    _line(c, Path()..moveTo(46, 62)..quadraticBezierTo(50.5, 63.4, 55, 61.8), 0xFF100A04, 0.9);
    _line(c, Path()..moveTo(45.6, 56)..quadraticBezierTo(44.6, 58.6, 46.8, 59.6), 0x88FFB050, 0.6);
    for (final s in const [-1.0, 1.0]) {
      final ex = 50.5 + s * 7.4;
      _eyeGlow(c, ex, 50.6, s, 0xB8FF40, 0, w: 3.8, up: 2.2, tilt: -0.5);
      _line(c, Path()..moveTo(ex - 4.4, 48.8 + s * 0.6)..quadraticBezierTo(ex, 46.8, ex + 4.4, 48.4 - s * 0.6), 0xFF060804,
          1.0);
      // druid marks
      _line(c, Path()..moveTo(ex + s * 0.6, 54)..lineTo(ex + s * 1.2, 58.6), 0xAAB8FF40, 1.4, 0.8);
      _line(c, Path()..moveTo(ex + s * 0.6, 54)..lineTo(ex + s * 1.2, 58.6), 0xFFE8FFB0, 0.4);
    }
    // side locks ending in leaves
    for (final s in const [-1.0, 1.0]) {
      final lock = Path()
        ..moveTo(50 + s * 12, 36)
        ..cubicTo(50 + s * 17, 44, 50 + s * 15, 56, 50 + s * 19, 66)
        ..cubicTo(50 + s * 21, 70, 50 + s * 22, 72, 50 + s * 21, 76)
        ..cubicTo(50 + s * 26, 70, 50 + s * 25, 58, 50 + s * 24, 50)
        ..cubicTo(50 + s * 23, 42, 50 + s * 21, 38, 50 + s * 19, 35)
        ..close();
      _ink(c, lock, 0.5);
      _lin(c, lock, Offset(50 + s * 12, 36), Offset(50 + s * 24, 76), const [0xFF1C3412, 0xFF34561E, 0xFF4E7A28]);
      if (s < 0) _rim(c, lock, -1.2, 0, 0xFFFFC060, 1.0);
      _leafP(c, 50 + s * 21, 74, _pi / 2 + s * 0.2, 7, 2.6, 0xFF6E9A36, litC: s < 0 ? 0xCCFFC060 : 0);
    }
    // leafy fringe under the crown (casts the eye shadow)
    c.save();
    c.clipPath(face);
    _haze(c, 50.5, 42, 15, 4.6, 0xCC020302, 2.4);
    c.restore();
    for (final l in const [
      [40.0, 34.0, 1.95, 11.0],
      [60.0, 34.0, 1.2, 11.0],
      [45.0, 34.0, 1.75, 10.0],
      [55.0, 34.0, 1.4, 10.0],
      [50.0, 34.0, 1.6, 9.0]
    ]) {
      _leafP(c, l[0], l[1], l[2], l[3], 3.4, l[0] < 50 ? 0xFF46742A : 0xFF2E5420, litC: l[0] < 48 ? 0xCCFFC060 : 0);
    }
    // antler crown
    for (final s in const [-1.0, 1.0]) {
      final lit = s < 0 ? 0xFFFFD890 : 0xCCC8A070;
      final beam = Path()
        ..moveTo(50 + s * 11, 33)
        ..cubicTo(50 + s * 17, 25, 50 + s * 24, 23, 50 + s * 30, 15)
        ..quadraticBezierTo(50 + s * 34, 9, 50 + s * 35, 1);
      final t1 = Path()
        ..moveTo(50 + s * 19.5, 24.8)
        ..quadraticBezierTo(50 + s * 15.5, 16, 50 + s * 18.5, 6);
      final t2 = Path()
        ..moveTo(50 + s * 27.5, 18.4)
        ..quadraticBezierTo(50 + s * 38, 18, 50 + s * 44, 8);
      final t3 = Path()
        ..moveTo(50 + s * 39.5, 13.6)
        ..quadraticBezierTo(50 + s * 46, 15, 50 + s * 49, 21);
      final t4 = Path()
        ..moveTo(50 + s * 32.6, 9)
        ..quadraticBezierTo(50 + s * 28.6, 5, 50 + s * 28.4, -2);
      _branch(c, t3, 2.2, 0xFF7A5030, lit);
      _branch(c, t2, 3.0, 0xFF7A5030, lit);
      _branch(c, t4, 2.6, 0xFF7A5030, lit);
      _branch(c, t1, 2.9, 0xFF7A5030, lit);
      _branch(c, beam, 4.6, 0xFF8A5E36, lit);
      // bark rings
      for (final p in const [
        [16.0, 26.6],
        [23.6, 21.6],
        [31.6, 12.0]
      ]) {
        _line(c, Path()..moveTo(50 + s * (p[0] - 1.2), p[1] - 0.6)..lineTo(50 + s * (p[0] + 1.2), p[1] + 0.9), 0x88301A08,
            0.5);
      }
      // moss + tiny leaves on the tines
      _leafP(c, 50 + s * 30, 15.5, _pi / 2 + s * 0.6, 6, 2.2, 0xFF6E9A36, litC: s < 0 ? 0xCCFFC060 : 0);
      _leafP(c, 50 + s * 19, 21, -_pi / 2 - s * 0.9, 5.4, 2.0, 0xFF5A8A2E);
      _line(c, Path()..moveTo(50 + s * 41, 15)..quadraticBezierTo(50 + s * 42.6, 19, 50 + s * 41.6, 23), 0xCC4E7A28, 0.8);
      _bloom(c, 50 + s * 44, 8, 4, fly, 0.8);
    }
    // woven twig circlet with an amber seed
    final band = Path()
      ..moveTo(33.4, 33.2)
      ..quadraticBezierTo(50, 29.4, 66.6, 33.2)
      ..lineTo(66.4, 36.4)
      ..quadraticBezierTo(50, 32.8, 33.6, 36.4)
      ..close();
    _ink(c, band, 0.5);
    _lin(c, band, const Offset(33, 0), const Offset(67, 0), const [0xFFC88A48, 0xFF7A4E28, 0xFF3A2410]);
    final weave = Path();
    for (var k = 0; k < 8; k++) {
      final x = 35.0 + k * 4;
      weave
        ..moveTo(x, 35.6 - math.sin(k / 7 * _pi) * 2)
        ..lineTo(x + 3, 32.6 - math.sin(k / 7 * _pi) * 2);
    }
    _line(c, weave, 0x88301A08, 0.5);
    _bloom(c, 50, 32.4, 9, amber, 0.8);
    final seed = Bk.oval(50, 32.4, 2.2, 2.8);
    _ink(c, seed, 0.4);
    _lin(c, seed, const Offset(48, 30), const Offset(52, 35), const [0xFFFFF2C0, 0xFFFFA830, 0xFF8A3A08]);
    _particles(c, 89, 6, fly, 60, 64, 36, rise: 6);
    for (final l in const [
      [84.0, 52.0, 0.8],
      [12.0, 40.0, 2.4],
      [76.0, 92.0, -0.4]
    ]) {
      _leafP(c, l[0], l[1], l[2], 6, 2.4, 0xFF8AA03A);
    }
  }

  // ================================================================== Umbra
  static void _umbra(Canvas c) {
    const vio = 0xB458FF;
    _rad(c, _box(), const Offset(54, 40), 92, const [0xFF2E1650, 0xFF130824, 0xFF040208], const [0, 0.45, 1]);
    for (final b in const [
      [14.0, 34.0, 20.0],
      [86.0, 80.0, 18.0],
      [20.0, 86.0, 14.0],
      [84.0, 12.0, 12.0]
    ]) {
      _haze(c, b[0], b[1], b[2], b[2], 0x88060210, 7);
      _line(c, Path()..addArc(Rect.fromCircle(center: Offset(b[0], b[1]), radius: b[2] * 0.7), 2.0, 3.4), 0x44B458FF,
          1.2, 1.2);
    }
    _bloom(c, 50, 44, 56, 0x6A20C0, 0.38);
    _particles(c, 97, 14, vio, 50, 46, 42, rise: 14);

    // long scarf streamers sweeping out behind (iconic)
    final sA = Path()
      ..moveTo(56, 62)
      ..cubicTo(70, 58, 78, 50, 83, 38)
      ..cubicTo(87, 28, 93, 20, 104, 14)
      ..lineTo(99, 23)
      ..lineTo(106, 26)
      ..cubicTo(97, 30, 93, 38, 89, 47)
      ..cubicTo(83, 60, 72, 68, 58, 72)
      ..close();
    final sB = Path()
      ..moveTo(60, 70)
      ..cubicTo(72, 70, 80, 64, 88, 61)
      ..cubicTo(94, 59, 100, 60, 106, 55)
      ..lineTo(102, 64)
      ..lineTo(107, 70)
      ..cubicTo(99, 68, 94, 69, 90, 71)
      ..cubicTo(80, 75, 72, 80, 62, 79)
      ..close();
    for (final p in [sB, sA]) {
      _ink(c, p, 0.7);
      _lin(c, p, const Offset(56, 70), const Offset(104, 20), const [0xFF1E0C30, 0xFF3E1C62, 0xFF5A2A88, 0xFF24103A],
          const [0, 0.4, 0.7, 1]);
      _shadeIn(c, p, 0, 3.4, 0xAA06020C, 4, 1.2);
      _rim(c, p, 0.3, -1.0, 0xFFD89AFF, 0.9, 0.4);
    }
    for (final tw in [
      [sA, 84.0, 34.0, 94.0, 46.0],
      [sB, 88.0, 58.0, 92.0, 72.0]
    ]) {
      c.save();
      c.clipPath(tw[0] as Path);
      final x0 = tw[1] as double, y0 = tw[2] as double, x1 = tw[3] as double, y1 = tw[4] as double;
      final band = Path()
        ..moveTo(x0, y0)
        ..lineTo(x0 + 3.4, y0)
        ..lineTo(x1 + 3.4, y1)
        ..lineTo(x1, y1)
        ..close();
      _f
        ..shader = null
        ..color = const Color(0xCC0A0414)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8);
      c.drawPath(band, _f);
      _f.maskFilter = null;
      _line(c, Path()..moveTo(x0 + 3.6, y0)..lineTo(x1 + 3.6, y1), 0x99C890FF, 0.5);
      c.restore();
    }
    for (final f in const [
      [74.0, 57.0, 79.0, 64.0],
      [86.0, 36.0, 92.0, 41.0],
      [80.0, 68.0, 84.0, 75.0],
      [94.0, 59.0, 96.0, 67.0]
    ]) {
      _line(c, Path()..moveTo(f[0], f[1])..quadraticBezierTo(f[0] + 4, (f[1] + f[3]) / 2, f[2], f[3]), 0x99100618, 0.8);
    }

    // dark leather shoulders + crossing straps
    final cloak = _shoulders();
    _ink(c, cloak);
    _lin(c, cloak, const Offset(10, 74), const Offset(90, 102), const [0xFF2E2240, 0xFF1A1226, 0xFF09060E]);
    _rim(c, cloak, 1.4, -0.6, 0xFFB070F0, 1.2);
    final strap = Path()
      ..moveTo(28, 78)
      ..lineTo(33, 76)
      ..lineTo(74, 104)
      ..lineTo(68, 104)
      ..close();
    _ink(c, strap, 0.5);
    _lin(c, strap, const Offset(28, 76), const Offset(74, 104), const [0xFF4A3A2E, 0xFF2A1E18]);
    for (var k = 0; k < 4; k++) {
      final x = 38.0 + k * 8, y = 83.4 + k * 5.4;
      _fill(c, Bk.circle(x, y, 0.6), 0xFFBFA8D8);
    }

    // deep hood (pointed, draping onto the shoulders)
    final hood = Path()
      ..moveTo(15, 94)
      ..cubicTo(21, 78, 25, 62, 27, 46)
      ..cubicTo(29, 28, 38, 14, 50, 5)
      ..quadraticBezierTo(54, 1, 58, 1.6)
      ..quadraticBezierTo(55, 4, 56, 7)
      ..cubicTo(67, 17, 73, 30, 73, 46)
      ..cubicTo(75, 62, 79, 78, 85, 94)
      ..cubicTo(72, 86, 60, 83, 50, 83)
      ..cubicTo(40, 83, 28, 86, 15, 94)
      ..close();
    _ink(c, hood, 0.9);
    _lin(c, hood, const Offset(28, 8), const Offset(78, 90), const [0xFF4A3070, 0xFF2A1A44, 0xFF120A20],
        const [0, 0.45, 1]);
    _rim(c, hood, 1.6, -0.4, 0xFFC888FF, 1.4);
    _rim(c, hood, -1.0, 0, 0x667A90FF, 0.9);
    for (final f in const [
      [44.0, 12.0, 32.0, 40.0, 26.0, 74.0],
      [56.0, 10.0, 68.0, 36.0, 74.0, 76.0],
      [50.0, 8.0, 40.0, 22.0, 36.0, 30.0]
    ]) {
      _line(c, Path()..moveTo(f[0], f[1])..quadraticBezierTo(f[2], f[3], f[4], f[5]), 0x88100818, 1.0, 0.6);
    }
    // the opening: pure darkness, deepest at the top
    final open = Path()
      ..moveTo(50, 21)
      ..cubicTo(40, 23, 34.6, 35, 34.6, 47)
      ..cubicTo(34.6, 58, 40, 66, 50, 68)
      ..cubicTo(60, 66, 65.4, 58, 65.4, 47)
      ..cubicTo(65.4, 35, 60, 23, 50, 21)
      ..close();
    _line(c, open, 0xFF5A3C80, 2.6);
    _line(c, open, 0xFF1A0E2A, 1.0);
    _lin(c, open, const Offset(0, 22), const Offset(0, 68), const [0xFF000000, 0xFF06020C, 0xFF160A24],
        const [0, 0.5, 1]);
    _shadeIn(c, open, 0, -1.6, 0x55B070FF, 1.2, 1.0);
    // faint face planes
    _line(c, Path()..moveTo(50.2, 46)..lineTo(51, 53), 0x55B070FF, 0.6);
    _line(c, Path()..moveTo(60.6, 47)..quadraticBezierTo(61.6, 52, 59.6, 56), 0x77C890FF, 0.6);
    // menacing slanted eyes
    for (final s in const [-1.0, 1.0]) {
      final ex = 50 + s * 7;
      final eye = Path()
        ..moveTo(50 + s * 2.8, 47.6)
        ..quadraticBezierTo(ex, 44.8, 50 + s * 11.2, 44.2)
        ..quadraticBezierTo(ex + s * 0.6, 48.2, 50 + s * 2.8, 47.6)
        ..close();
      _bloom(c, ex, 46.4, 12, vio, 0.9);
      _fill(c, eye, 0xFFE4C4FF);
      _fill(c, Bk.oval(ex + s * 0.6, 46.2, 0.9, 0.9), 0xFFFFFFFF);
    }
    // scarf mask wrapping the lower face
    final scarf = Path()
      ..moveTo(33, 54)
      ..cubicTo(42, 50.6, 58, 50.6, 67, 54)
      ..cubicTo(68.4, 62, 66.4, 70, 62, 75)
      ..cubicTo(56, 78, 44, 78, 38, 75)
      ..cubicTo(33.6, 70, 31.6, 62, 33, 54)
      ..close();
    _ink(c, scarf, 0.7);
    _lin(c, scarf, const Offset(36, 52), const Offset(66, 78), const [0xFF5A3480, 0xFF341C50, 0xFF160A24]);
    _rim(c, scarf, 1.4, -0.4, 0xFFC888FF, 1.2);
    for (final y in const [58.0, 63.6, 69.0]) {
      _line(c, Path()..moveTo(35, y)..quadraticBezierTo(50, y - 3, 65.6, y), 0xAA120820, 0.9);
      _line(c, Path()..moveTo(37, y + 1)..quadraticBezierTo(52, y - 1.8, 65, y + 1), 0x448A5AC0, 0.5);
    }

    // twin reversed daggers flanking the hood
    for (final s in const [-1.0, 1.0]) {
      final hx = 50 + s * 21, hy = 92.0;
      final a = -_pi / 2 + s * 0.5;
      _dagger(c, hx, hy, a, 38,
          blade: const [0xFFB8B0D0, 0xFF5A5474, 0xFF1C1A28], edge: 0xFFE8C8FF, guard: 0xFF8A7AA8);
      _fist(c, hx, hy, a, 0xFF2E2440, 0xFFC890FF);
    }
    _particles(c, 101, 5, vio, 50, 70, 36, rise: 10);
  }

  // ================================================================== Kael
  static void _kael(Canvas c) {
    const star = 0xFFE6A8;
    _rad(c, _box(), const Offset(26, 42), 100, const [0xFF1A4C56, 0xFF0B202A, 0xFF03080D], const [0, 0.42, 1]);
    final rng = ArtRng(311);
    for (var k = 0; k < 44; k++) {
      final x = rng.next() * 100, y = rng.next() * 72;
      _fill(c, Bk.circle(x, y, 0.2 + rng.next() * 0.45), withA(0xFFFFFFFF, 0.25 + rng.next() * 0.5));
    }
    const pts = [68.0, 10.0, 77.0, 18.0, 88.0, 14.0, 93.0, 27.0, 84.0, 33.0, 77.0, 18.0];
    final con = Path()..moveTo(pts[0], pts[1]);
    for (var k = 2; k < pts.length; k += 2) {
      con.lineTo(pts[k], pts[k + 1]);
    }
    _line(c, con, 0x66FFD890, 0.4);
    for (var k = 0; k < pts.length - 2; k += 2) {
      _bloom(c, pts[k], pts[k + 1], 5, star, 0.7);
      _fill(c, Bk.star(pts[k], pts[k + 1], 1.5, 0.5, -_pi / 2, 4), 0xFFFFF6DC);
    }
    _bloom(c, 14, 44, 44, 0xFFD080, 0.25);
    _particles(c, 131, 14, star, 52, 46, 42, rise: 8);

    // longbow upright behind the left side, starlit string
    final stave = Path()
      ..moveTo(31, -6)
      ..quadraticBezierTo(-5, 48, 31, 106);
    _line(c, Path()..moveTo(31, -6)..lineTo(31, 106), 0x66FFE8B0, 1.8, 1.2);
    _line(c, Path()..moveTo(31, -6)..lineTo(31, 106), 0xDDFFF0C8, 0.45);
    _branch(c, stave, 3.6, 0xFF2E4A44, 0xFF9AE0D0);
    _line(c, stave, 0xCCE0B04A, 0.7);
    for (final y in const [8.0, 88.0]) {
      final t = (y + 6) / 112;
      final x = 31 - 72 * t * (1 - t);
      _fill(c, Bk.circle(x, y, 1.2), 0xFFE0B04A);
    }
    // grip + star gem (key light)
    final grip = Path()..addRRect(RRect.fromLTRBR(10.6, 44, 16.4, 58, const Radius.circular(1.4)));
    _ink(c, grip, 0.5);
    _lin(c, grip, const Offset(10, 0), const Offset(17, 0), const [0xFF8A6440, 0xFF4A301C]);
    for (var k = 0; k < 5; k++) {
      _line(c, Path()..moveTo(10.8, 46 + k * 2.6)..lineTo(16.2, 47.4 + k * 2.6), 0x88201008, 0.5);
    }
    _bloom(c, 13.5, 41, 22, 0xFFE0A0, 0.85);
    _fill(c, Bk.star(13.5, 41, 4.6, 1.6, -_pi / 2, 4), 0xFFFFF4D8);
    _bloom(c, 13.5, 41, 7, 0xFFFFFF, 0.9);

    // quiver behind the right shoulder, fletchings up
    final qv = Path()
      ..moveTo(66, 100)
      ..lineTo(74, 104)
      ..lineTo(90, 64)
      ..lineTo(82, 60)
      ..close();
    _ink(c, qv);
    _lin(c, qv, const Offset(66, 0), const Offset(90, 0), const [0xFF5A3A22, 0xFF2A1A10]);
    for (final a in const [
      [80.0, 62.0, 74.0, 44.0],
      [84.0, 63.0, 82.0, 42.0],
      [88.0, 65.0, 90.0, 47.0],
      [86.0, 64.0, 96.0, 52.0]
    ]) {
      _line(c, Path()..moveTo(a[0], a[1])..lineTo(a[2], a[3]), 0xFF2A1A10, 1.4);
      _line(c, Path()..moveTo(a[0], a[1])..lineTo(a[2], a[3]), 0xFFB08A5A, 0.7);
      final ang = math.atan2(a[3] - a[1], a[2] - a[0]);
      for (final s in const [-1.0, 1.0]) {
        _feather(c, a[2] - math.cos(ang) * 7, a[3] - math.sin(ang) * 7, ang + s * 0.3, 8, 1.8,
            s < 0 ? 0xFF2E8A86 : 0xFF1E6A6E,
            tipC: 0xFFE0B04A);
      }
    }
    final qrim = Path()
      ..moveTo(79.6, 59)
      ..lineTo(92.4, 65.4)
      ..lineTo(91, 68.4)
      ..lineTo(78.2, 62)
      ..close();
    _ink(c, qrim, 0.5);
    _lin(c, qrim, const Offset(78, 59), const Offset(92, 68), const [0xFFFFE08A, 0xFFB07A28]);

    // feather mantle
    final mantle = _shoulders();
    _ink(c, mantle);
    _lin(c, mantle, const Offset(0, 74), const Offset(100, 100), const [0xFF1E5A5C, 0xFF123A3E, 0xFF061A1C]);
    for (var row = 2; row >= 0; row--) {
      for (var k = 0; k < 11; k++) {
        final x = -4 + k * 10.8 + (row.isOdd ? 5.4 : 0);
        final t = (x - 50) / 50;
        if (row == 0 && t.abs() < 0.2) continue;
        final y = 73 + t * t * 15 + row * 8.5;
        final a = _pi / 2 - t * 0.9;
        _feather(c, x, y, a, 15, 3.4, (k + row).isEven ? 0xFF2E8A86 : 0xFF237470,
            litC: x < 44 ? 0xCCFFE6A8 : 0, tipC: 0xFFE8B850);
      }
    }
    // star clasp
    _bloom(c, 50, 78, 9, star, 0.7);
    _fill(c, Bk.star(50, 78, 4.2, 1.7, -_pi / 2, 4), 0xFFFFE08A);
    _line(c, Bk.star(50, 78, 4.2, 1.7, -_pi / 2, 4), 0xFF6A4410, 0.4);

    final neck = Path()..addRect(const Rect.fromLTRB(45, 58, 55, 76));
    _lin(c, neck, const Offset(0, 58), const Offset(0, 76), const [0xFF060A0A, 0xFF1C2A28]);
    // cowl: rounded hood scaled with feathers, feather crest on top
    for (final s in const [-1.0, 0.0, 1.0]) {
      _feather(c, 50 + s * 5, 18, -_pi / 2 + s * 0.5, 21 - s.abs() * 4, 3.8, 0xFF2E8A86,
          litC: s <= 0 ? 0xCCFFE6A8 : 0, tipC: 0xFFE8B850);
    }
    final cowl = Path()
      ..moveTo(19, 86)
      ..cubicTo(21, 68, 23, 52, 26, 40)
      ..cubicTo(29, 22, 39, 12, 50, 12)
      ..cubicTo(61, 12, 71, 22, 74, 40)
      ..cubicTo(77, 52, 79, 68, 81, 86)
      ..cubicTo(68, 79, 60, 77, 50, 77)
      ..cubicTo(40, 77, 32, 79, 19, 86)
      ..close();
    _ink(c, cowl, 0.9);
    _lin(c, cowl, const Offset(24, 14), const Offset(80, 84), const [0xFF2A7E7A, 0xFF17504E, 0xFF082426]);
    c.save();
    c.clipPath(cowl);
    for (var row = 0; row < 5; row++) {
      final y = 10.0 + row * 13;
      for (var k = -1; k < 6; k++) {
        final x = 24 + k * 11.0 + (row.isOdd ? 5.5 : 0);
        final t = (x - 50) / 30;
        _feather(c, x, y, _pi / 2 - t * 0.55, 17, 4.4, (k + row).isEven ? 0xFF23706C : 0xFF1A5C58,
            litC: x < 42 ? 0x99FFE6A8 : 0, tipC: 0xFF7A9A6A);
      }
    }
    c.restore();
    _rim(c, cowl, -1.6, 0, 0xFFFFE6A8, 1.4);
    _rim(c, cowl, 1.2, 0, 0x8860E0D0, 1.0);
    // feather tips breaking the silhouette on the sides
    for (final s in const [-1.0, 1.0]) {
      for (var k = 0; k < 3; k++) {
        _feather(c, 50 + s * (24 + k * 2.2), 50.0 + k * 11, _pi / 2 - s * 0.7, 11, 2.6, 0xFF2E8A86,
            litC: s < 0 ? 0xCCFFE6A8 : 0, tipC: 0xFFE8B850);
      }
    }
    // opening = face in the cowl's shadow, starlight sliver on the left
    final face = Path()
      ..moveTo(50, 26)
      ..cubicTo(41, 26, 35.4, 36, 35.4, 47)
      ..cubicTo(35.4, 59, 42, 68, 50, 70)
      ..cubicTo(58, 68, 64.6, 59, 64.6, 47)
      ..cubicTo(64.6, 36, 59, 26, 50, 26)
      ..close();
    _line(c, face, 0xFF0A2A2A, 2.4);
    _lin(c, face, const Offset(0, 26), const Offset(0, 70), const [0xFF010303, 0xFF080E0C, 0xFF2A2A22, 0xFF5E4E3A],
        const [0, 0.38, 0.72, 1]);
    _rim(c, face, -2.4, 0.4, 0xFFFFE6B0, 2.0, 0.9);
    _rim(c, face, 1.2, 0, 0x6660E0D0, 0.9, 0.8);
    _line(c, Path()..moveTo(42, 64)..quadraticBezierTo(50, 71, 58.4, 64), 0x55000000, 1.4, 1.0);
    _line(c, Path()..moveTo(46.6, 64)..quadraticBezierTo(50.4, 65.2, 54.4, 63.8), 0xFF050806, 0.8);
    _line(c, Path()..moveTo(45.4, 57)..quadraticBezierTo(44.4, 59.4, 46.6, 60.4), 0x88FFE0A0, 0.6);
    for (final s in const [-1.0, 1.0]) {
      final ex = 50.4 + s * 7.2;
      _eyeGlow(c, ex, 51.4, s, 0xFFD070, 0, w: 3.8, up: 2.0, tilt: -0.3);
      _line(c, Path()..moveTo(ex - 4.4, 49.4 + s * 0.4)..quadraticBezierTo(ex, 47.6, ex + 4.4, 49.2 - s * 0.4), 0xFF040808,
          0.9);
    }
    _bloom(c, 59, 56.6, 4, star, 0.8);
    _fill(c, Bk.star(59, 56.6, 1.8, 0.6, -_pi / 2, 4), 0xFFFFE8A0);
    // feather fringe shading the brow
    c.save();
    c.clipPath(face);
    _haze(c, 50.4, 45, 15, 4, 0xCC010303, 2.2);
    c.restore();
    for (final l in const [
      [38.0, 27.0, 1.05, 15.0],
      [62.0, 27.0, 2.1, 15.0],
      [44.0, 26.0, 1.3, 14.0],
      [56.0, 26.0, 1.85, 14.0],
      [50.0, 25.0, 1.57, 13.0]
    ]) {
      _feather(c, l[0], l[1], l[2], l[3], 3.2, l[0] == 50 ? 0xFF2E8A86 : 0xFF237470,
          litC: l[0] < 48 ? 0xAAFFE6A8 : 0, tipC: 0xFFE8B850);
    }
    _particles(c, 137, 6, star, 56, 70, 36, rise: 6);
  }

  // ================================================================== Vesper
  static void _glass(Canvas c, double x, double y, double r, double rot, [double a = 1]) {
    final p = Path()
      ..moveTo(x + math.cos(rot) * r, y + math.sin(rot) * r)
      ..lineTo(x + math.cos(rot + 2.3) * r * 0.55, y + math.sin(rot + 2.3) * r * 0.55)
      ..lineTo(x + math.cos(rot + 3.9) * r * 0.8, y + math.sin(rot + 3.9) * r * 0.8)
      ..close();
    _bloom(c, x, y, r * 2.2, 0xFF5AA0, 0.3 * a);
    _lin(c, p, Offset(x - r, y - r), Offset(x + r, y + r),
        [withA(0xFFFFE8F4, 0.75 * a), withA(0xFFFF6AAE, 0.45 * a), withA(0xFF60D0FF, 0.3 * a)]);
    _line(c, p, withA(0xFFFFF4FA, 0.85 * a), 0.4);
  }

  static void _vesper(Canvas c) {
    const rose = 0xFF5AA0;
    _rad(c, _box(), const Offset(62, 38), 94, const [0xFF4C1C36, 0xFF1D0A17, 0xFF060306], const [0, 0.45, 1]);
    for (final b in const [
      [14.0, 30.0, 18.0],
      [86.0, 84.0, 16.0]
    ]) {
      _haze(c, b[0], b[1], b[2], b[2] * 0.8, 0x66120610, 8);
    }
    _bloom(c, 66, 34, 46, 0xC0306A, 0.28);
    for (final g in const [
      [12.0, 22.0, 5.0, 0.4],
      [86.0, 12.0, 4.0, -0.6],
      [94.0, 44.0, 3.2, 1.2],
      [8.0, 48.0, 3.6, -1.0],
      [28.0, 8.0, 2.6, 0.9]
    ]) {
      _glass(c, g[0], g[1], g[2], g[3], 0.8);
    }
    _particles(c, 151, 10, rose, 58, 44, 40, rise: 10);

    // high ponytail sweeping out to the right
    final tail = Path()
      ..moveTo(55, 19)
      ..cubicTo(64, 6, 84, 4, 93, 17)
      ..cubicTo(101, 29, 98, 48, 92, 64)
      ..lineTo(89.6, 56)
      ..lineTo(86, 66)
      ..cubicTo(86, 52, 84, 40, 80, 32)
      ..cubicTo(76, 24, 68, 22, 60, 25)
      ..close();
    _ink(c, tail, 0.8);
    _lin(c, tail, const Offset(60, 8), const Offset(92, 64), const [0xFF6A5468, 0xFF3A2C3E, 0xFF141018]);
    _rim(c, tail, 1.6, -0.6, 0xFFFF8AC0, 1.4);
    for (var k = 0; k < 4; k++) {
      _line(
          c,
          Path()
            ..moveTo(62 + k * 3.0, 14 + k * 0.6)
            ..cubicTo(80 + k * 2, 8 + k * 2, 94 - k * 1.5, 24 + k * 2, 90 - k * 1.6, 48 + k * 3),
          k < 2 ? 0x88FFB0D8 : 0x55100810,
          0.5);
    }
    final tie = Path()..addRRect(RRect.fromLTRBR(56.6, 16.4, 61.6, 20.6, const Radius.circular(1.6)));
    _ink(c, tie, 0.4);
    _lin(c, tie, const Offset(56, 0), const Offset(62, 0), const [0xFFFF8AC0, 0xFFA02A5A]);
    for (final s in const [-1.0, 1.0]) {
      final rb = Path()
        ..moveTo(59.2, 18.6)
        ..quadraticBezierTo(62 + s * 2, 24, 60 + s * 4, 30)
        ..lineTo(58.6 + s * 3.6, 28.8)
        ..quadraticBezierTo(60 + s * 1.6, 24, 58.4, 19.4)
        ..close();
      _fill(c, rb, s < 0 ? 0xFFB83470 : 0xFFE05A94);
    }

    // ash coat dissolving into smoke
    final coat = _shoulders();
    _ink(c, coat);
    _lin(c, coat, const Offset(10, 74), const Offset(90, 102), const [0xFF6A6272, 0xFF3C3646, 0xFF18141E]);
    _rim(c, coat, 1.6, -0.6, 0xFFFF9AC8, 1.2);
    _line(c, Path()..moveTo(50, 80)..lineTo(50, 102), 0xAA100C14, 1.0);
    for (var k = 0; k < 3; k++) {
      _fill(c, Bk.circle(53, 84.0 + k * 6, 0.9), 0xFFE8C0D0);
    }
    final rng = ArtRng(17);
    for (var k = 0; k < 16; k++) {
      final s = k.isEven ? -1.0 : 1.0;
      final x = 50 + s * (30 + rng.next() * 22), y = 78 + rng.next() * 24;
      _haze(c, x, y, 4 + rng.next() * 5, 3 + rng.next() * 3, k.isEven ? 0x66706478 : 0x55241C2A, 2.5);
      if (k < 12) {
        final mx = x + s * rng.next() * 6, my = y - 6 - rng.next() * 16;
        _fill(c, Path()..addRect(Rect.fromCenter(center: Offset(mx, my), width: 1.4, height: 1.4)),
            k.isEven ? 0x99A898B0 : 0x88FF8AC0);
      }
    }
    _haze(c, 6, 92, 10, 12, 0xAA0E0A12, 4);
    _haze(c, 95, 90, 9, 12, 0xAA0E0A12, 4);
    for (final w in const [
      [16.0, 84.0, -1.0],
      [24.0, 80.0, -1.0],
      [84.0, 84.0, 1.0],
      [76.0, 80.0, 1.0]
    ]) {
      _line(
          c,
          Path()
            ..moveTo(w[0], w[1])
            ..cubicTo(w[0] + w[2] * 4, w[1] - 6, w[0] - w[2] * 2, w[1] - 10, w[0] + w[2] * 3, w[1] - 16),
          0x66B8A8C0,
          1.2,
          1.0);
    }
    // high collar with rose lining
    for (final s in const [-1.0, 1.0]) {
      final col = Path()
        ..moveTo(50 + s * 6, 79)
        ..lineTo(50 + s * 22, 75)
        ..lineTo(50 + s * 25, 52)
        ..quadraticBezierTo(50 + s * 17, 62, 50 + s * 9, 72)
        ..close();
      _ink(c, col, 0.6);
      _lin(c, col, Offset(50 + s * 6, 78), Offset(50 + s * 25, 52), const [0xFF8A2A50, 0xFFC04A7A]);
      final out = Path()
        ..moveTo(50 + s * 14, 77)
        ..lineTo(50 + s * 22, 75)
        ..lineTo(50 + s * 25, 52)
        ..quadraticBezierTo(50 + s * 20, 64, 50 + s * 14, 77)
        ..close();
      _lin(c, out, Offset(50 + s * 14, 77), Offset(50 + s * 25, 52), const [0xFF4A4252, 0xFF7A7084]);
      if (s > 0) _rim(c, col, 1.2, 0, 0xFFFFB0D8, 1.0);
    }
    // hair framing the mask
    final hair = Bk.smooth(const [50, 20, 66, 23, 70, 36, 69, 52, 66, 64, 60, 60, 50, 66, 40, 60, 34, 66, 31, 52, 30, 36, 34, 23]);
    _ink(c, hair, 0.7);
    _lin(c, hair, const Offset(30, 20), const Offset(70, 66), const [0xFF5A4A5E, 0xFF2A2030, 0xFF100C14]);
    _rim(c, hair, 1.4, -0.4, 0xFFFF8AC0, 1.2);
    // porcelain mask, split-lit
    final mask = Path()
      ..moveTo(50, 27.5)
      ..cubicTo(60, 27.5, 64.8, 34, 64.8, 44)
      ..cubicTo(64.8, 54, 58, 63.6, 50, 67)
      ..cubicTo(42, 63.6, 35.2, 54, 35.2, 44)
      ..cubicTo(35.2, 34, 40, 27.5, 50, 27.5)
      ..close();
    _ink(c, mask, 0.7);
    _lin(c, mask, const Offset(64, 32), const Offset(38, 58), const [0xFFF8EEEC, 0xFFD6C6CC, 0xFF76667A, 0xFF221A28],
        const [0, 0.3, 0.62, 1]);
    _line(c, Path()..moveTo(52, 28.6)..cubicTo(60, 29.4, 63.6, 36, 63.6, 44), 0xCCFFFFFF, 0.6);
    _rim(c, mask, 1.4, -0.4, 0xFFFFD0E4, 1.2);
    // fringe shadow on the mask
    c.save();
    c.clipPath(mask);
    _haze(c, 46, 31, 16, 5, 0xAA1A1020, 2.5);
    c.restore();
    // carved eye holes (no lashes, no brows: it is a mask)
    for (final s in const [-1.0, 1.0]) {
      final ex = 50 + s * 7;
      final hole = Path()
        ..moveTo(50 + s * 2.8, 46.6)
        ..lineTo(50 + s * 5.6, 43.6)
        ..lineTo(50 + s * 11.4, 43)
        ..lineTo(50 + s * 9.4, 47)
        ..close();
      _fill(c, hole, 0xFF0A0408);
      _line(c, hole, s > 0 ? 0x99FFE0EC : 0x44201018, 0.45);
      _bloom(c, ex + s * 0.4, 45.2, 7, rose, 0.8);
      _fill(c, Bk.oval(ex + s * 0.6, 45.2, 0.9, 0.7), 0xFFFFA0CC);
    }
    // painted teardrop + a thin rose mouth line
    _line(c, Path()..moveTo(43, 49.4)..quadraticBezierTo(42.4, 52.4, 43.2, 54.8), 0x99A03060, 0.6);
    _fill(c, Bk.oval(43.2, 55.4, 0.6, 0.9), 0xAAC0406E);
    _line(c, Path()..moveTo(47.6, 60.2)..quadraticBezierTo(50, 59.4, 52.4, 60.2), 0xCC9A2A56, 0.7);
    // glowing cracks
    final crack = Path()
      ..moveTo(61.6, 44.4)
      ..lineTo(63.4, 40)
      ..lineTo(62.2, 36.6)
      ..lineTo(63.8, 32.6)
      ..moveTo(62.2, 36.6)
      ..lineTo(59.4, 33.4)
      ..moveTo(58.4, 48.6)
      ..lineTo(56.6, 53)
      ..lineTo(58.2, 56.4)
      ..lineTo(55.2, 61)
      ..moveTo(56.6, 53)
      ..lineTo(53.2, 54.2)
      ..moveTo(38.2, 38)
      ..lineTo(41.4, 40.2)
      ..lineTo(40.6, 43);
    _line(c, crack, 0xBBFF4A9A, 1.8, 1.1);
    _line(c, crack, 0xFF3A0A20, 0.8);
    _line(c, crack, 0xFFFFD6EA, 0.4);
    _bloom(c, 62.6, 38, 6, rose, 0.7);
    _bloom(c, 56.8, 55, 6, rose, 0.6);
    // swept fringe over the forehead
    final fringe = Path()
      ..moveTo(31, 36)
      ..cubicTo(34, 24, 46, 20, 58, 22)
      ..cubicTo(64, 23, 68, 28, 69, 34)
      ..cubicTo(64, 30, 58, 29.6, 54, 31)
      ..lineTo(50, 37.6)
      ..lineTo(49, 32.4)
      ..lineTo(42, 39)
      ..lineTo(41.6, 33.6)
      ..cubicTo(37, 35, 34, 38, 33, 44)
      ..close();
    _ink(c, fringe, 0.6);
    _lin(c, fringe, const Offset(32, 22), const Offset(68, 38), const [0xFF6A5A6E, 0xFF3A2E42, 0xFF16101A]);
    _rim(c, fringe, 1.2, -0.8, 0xFFFF9AC8, 1.1);
    _line(c, Path()..moveTo(36, 32)..cubicTo(42, 25, 52, 23, 62, 25.6), 0x66FFB8D8, 0.5);

    // twin glass daggers
    _dagger(c, 21, 88, -_pi / 2 + 0.06, 40,
        blade: const [0xDDFFF0F8, 0xAAFF7AB8, 0x88B04AE0], edge: 0xFFFFE0F0, guard: 0xFFD8B0C4, glass: true);
    _fist(c, 21, 88, -_pi / 2 + 0.06, 0xFF4A4252, 0xFFFF8AC0);
    _dagger(c, 80, 90, -_pi / 2 + 0.5, 30,
        blade: const [0xDDFFF0F8, 0xAAFF7AB8, 0x88B04AE0], edge: 0xFFFFE0F0, guard: 0xFFD8B0C4, glass: true);
    _fist(c, 80, 90, -_pi / 2 + 0.5, 0xFF4A4252, 0xFFFF8AC0);
    for (final g in const [
      [34.0, 82.0, 2.6, 2.2],
      [72.0, 72.0, 2.2, -0.4],
      [60.0, 90.0, 1.8, 1.0]
    ]) {
      _glass(c, g[0], g[1], g[2], g[3]);
    }
    for (final pt in const [
      [40.0, 90.0, 0.6],
      [88.0, 30.0, -0.8],
      [16.0, 66.0, 1.4],
      [66.0, 84.0, 2.4]
    ]) {
      _fill(c, Bk.leaf(pt[0], pt[1], pt[2], 3.6, 1.6), 0xDDFF7AB0);
      _line(c, Bk.leaf(pt[0], pt[1], pt[2], 3.6, 1.6), 0x88FFD0E4, 0.3);
    }
  }

  static const double _pi = math.pi;
}
