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

part 'portrait_roster.dart';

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
  static bool has(int i) => i >= 0 && i < 16;

  /// Draws the circular card portrait of hero [i] into [r] (no frame).
  static void paint(Canvas c, Rect r, int i, {double time = 0}) {
    final pic = _pics[i] ??= _record(i);
    final m = c.getTransform();
    final sx = math.sqrt(m[0] * m[0] + m[1] * m[1]);
    final dpr = PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 2.0;
    final px = r.width * sx * dpr;
    final bucket = px <= 80 ? 80 : (px <= 160 ? 160 : (px <= 320 ? 320 : (px <= 640 ? 640 : (px <= 1024 ? 1024 : 0))));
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
  static const List<double> _lx = [79, 21, 22, 50, 84, 13.5, 64, 70, 66, 64, 62, 60, 66, 64, 62, 62];
  static const List<double> _ly = [24, 75, 21, 46, 36, 43, 40, 34, 32, 34, 36, 30, 34, 34, 32, 32];
  static const List<double> _lr = [16, 16, 14, 13, 14, 12, 12, 14, 14, 14, 14, 14, 14, 14, 14, 14];
  static const List<int> _lc = [0xFF7A1A, 0x7FE8FF, 0xFFB040, 0xB458FF, 0x3FE8FF, 0xFFE6A8, 0xFF5AA0, 0xFFB347, 0xFF7A2A, 0x5CF0FF, 0xFF3A2A, 0x8C9CFF,
    0xFFC27A, 0xD4FF4A, 0xE8FF7A, 0xE0303A,
  ];
  static const List<double> _la = [
    0.35, 0.3, 0.32, 0.22, 0.3, 0.3, 0.22, 0.25, 0.25, 0.25, 0.25, 0.25, //
    0.25, 0.25, 0.25, 0.2,
  ];

  static Picture _record(int i) {
    final rec = PictureRecorder();
    paintRaw(Canvas(rec), i);
    return rec.endRecording();
  }

  /// Paints portrait [i] in a 100x100 box (dev renders / tests).
  static void paintRaw(Canvas c, int i) {
    _wk = 1;
    _skinMask = Path();
    _keyL = _keyLights[i] ?? const Offset(-0.6, -0.8);
    c.save();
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
      case 7:
        _hakon(c);
      case 8:
        _morga(c);
      case 9:
        _rikko(c);
      case 10:
        _vhar(c);
      case 11:
        _nyx(c);
      case 12:
        _rosterDombart(c);
      case 13:
        _rosterZekka(c);
      case 14:
        _rosterLioba(c);
      case 15:
        _rosterSumi(c);
      default:
        NewPortraits.paint(c, i);
    }
    _texture(c, i);
    _vignette(c);
    c.restore();
  }

  // ------------------------------------------------------------------ kit
  // painterly finish: every shape is redrawn with an organic, hand-drawn
  // edge (low-frequency wobble along its normal), outlines are brush strokes
  // of varying width, and a brush/grain texture sits over the whole card.
  static double _nz(double x, double y) =>
      math.sin(x * 0.83 + y * 0.31 + 1.7) * 0.55 +
      math.sin(x * 0.27 - y * 0.91 + 4.1) * 0.45 +
      math.sin(x * 2.3 + y * 1.9) * 0.07;

  /// Edge looseness by material: skin / metal tight, cloth 1, hair / fur loose.
  static double _wk = 1;

  /// Skin areas painted so far (in card space): less texture over them.
  static Path _skinMask = Path();

  /// Key light direction (unit-ish), per hero: outlines fade on lit edges.
  static Offset _keyL = const Offset(-0.6, -0.8);
  static const Map<int, Offset> _keyLights = {
    0: Offset(-0.5, -0.85),
    4: Offset(0.55, -0.8),
    6: Offset(0.6, -0.8),
    8: Offset(0.5, -0.85),
    11: Offset(0.55, -0.8),
    13: Offset(0.55, -0.8),
  };

  static T _mat<T>(double k, T Function() f) {
    final o = _wk;
    _wk = k;
    try {
      return f();
    } finally {
      _wk = o;
    }
  }

  static Path _wob(Path p, [double amp = 0.28]) {
    final b = p.getBounds();
    final a = math.min(amp * _wk, b.shortestSide * 0.05);
    if (a < 0.05 || b.width > 150 || b.height > 150) return p;
    final out = Path()..fillType = p.fillType;
    for (final m in p.computeMetrics()) {
      final n = math.max(6, (m.length / 0.8).ceil());
      for (var k = 0; k <= n; k++) {
        final t = m.getTangentForOffset(m.length * k / n);
        if (t == null) continue;
        final v = t.vector, len = v.distance;
        final nx = len > 0 ? -v.dy / len : 0.0, ny = len > 0 ? v.dx / len : 0.0;
        final d = _nz(t.position.dx, t.position.dy) * a;
        final q = t.position + Offset(nx * d, ny * d);
        k == 0 ? out.moveTo(q.dx, q.dy) : out.lineTo(q.dx, q.dy);
      }
      if (m.isClosed) out.close();
    }
    return out;
  }

  static void _texture(Canvas c, int i) {
    final rng = ArtRng(i * 131 + 17);
    final p = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.overlay;
    final skin = _skinMask;
    for (var k = 0; k < 520; k++) {
      final x = rng.next() * 100, y = rng.next() * 100;
      final a = _nz(x * 0.12 + i, y * 0.12) * 1.4 + 0.9;
      final l = 1.4 + rng.next() * 3.6;
      final sk = skin.contains(Offset(x, y)) ? 0.4 : 1.0;
      p
        ..strokeWidth = 0.5 + rng.next() * 1.2
        ..color = Color(rng.next() < 0.5
            ? withA(0xFFFFF4E0, (0.05 + rng.next() * 0.07) * sk)
            : withA(0xFF000000, (0.06 + rng.next() * 0.08) * sk));
      c.drawLine(Offset(x, y), Offset(x + math.cos(a) * l, y + math.sin(a) * l), p);
    }
    p
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.softLight;
    for (var k = 0; k < 1400; k++) {
      final w = rng.next() < 0.5;
      final o = Offset(rng.next() * 100, rng.next() * 100);
      final r = 0.12 + rng.next() * 0.16;
      if (skin.contains(o) && k.isOdd) continue;
      p.color = Color(w ? 0x22FFFFFF : 0x2A000000);
      c.drawCircle(o, r, p);
    }
  }

  static void _fill(Canvas c, Path p, int col) {
    p = _wob(p);
    _f
      ..shader = null
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver
      ..color = Color(col);
    c.drawPath(p, _f);
  }

  static void _lin(Canvas c, Path p, Offset a, Offset b, List<int> cols, [List<double>? st]) {
    p = _wob(p);
    _f
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver
      ..color = const Color(0xFFFFFFFF)
      ..shader = lg(a, b, [for (final k in cols) Color(k)], st);
    c.drawPath(p, _f);
    _f.shader = null;
  }

  static void _rad(Canvas c, Path p, Offset o, double r, List<int> cols, [List<double>? st]) {
    p = _wob(p);
    _f
      ..maskFilter = null
      ..blendMode = BlendMode.srcOver
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(o, r, [for (final k in cols) Color(k)], st);
    c.drawPath(p, _f);
    _f.shader = null;
  }

  static void _line(Canvas c, Path p, int col, double w, [double blur = 0]) {
    p = _wob(p, 0.22);
    _s
      ..shader = null
      ..color = Color(col)
      ..strokeWidth = w
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    c.drawPath(p, _s);
    _s.maskFilter = null;
  }

  /// Brush outline: width swells and thins along the edge.
  static void _ink(Canvas c, Path p, [double w = 0.7]) {
    final q = _wob(p);
    _s
      ..shader = null
      ..maskFilter = null
      ..color = const Color(0xD8120814);
    // Lost edges: on big shapes the outline fades out where the key light
    // hits (upper side toward the light), and is heaviest in the shadow.
    final bb = q.getBounds();
    final ctr = bb.center;
    final rad = math.max(bb.width, bb.height) / 2;
    final lose = rad > 7;
    final ll = _keyL.distance;
    final lx = _keyL.dx / ll, ly = _keyL.dy / ll;
    for (final m in q.computeMetrics()) {
      final n = math.max(3, (m.length / 1.1).ceil());
      Offset? prev;
      for (var k = 0; k <= n; k++) {
        final t = m.getTangentForOffset(m.length * k / n);
        if (t == null) continue;
        final pos = t.position;
        if (prev != null) {
          final mid = (prev + pos) / 2;
          var f = (0.7 + 0.55 * _nz(mid.dx * 1.9 + 3, mid.dy * 1.6)).clamp(0.2, 1.35);
          if (lose) {
            final d = ((mid.dx - ctr.dx) * lx + (mid.dy - ctr.dy) * ly) / rad;
            f *= d > 0.35 ? (1 - (d - 0.35) / 0.4).clamp(0.0, 1.0) : (d < -0.3 ? 1.2 : 1.0);
          }
          if (f > 0.06) {
            _s.strokeWidth = w * 2 * f;
            c.drawLine(prev, pos, _s);
          }
        }
        prev = pos;
      }
    }
  }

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
    p = _wob(p);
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
    final tp = [
      for (var k = 0; k <= 12; k++) Offset(2.0 + k * 8, 90 - math.sin(k / 12 * _pi) * 12 + (k.isOdd ? 2.4 : 0))
    ];
    final trim = Path()..moveTo(tp[0].dx, tp[0].dy);
    for (var k = 1; k < tp.length - 1; k++) {
      final m = (tp[k] + tp[k + 1]) / 2;
      trim.quadraticBezierTo(tp[k].dx, tp[k].dy, m.dx, m.dy);
    }
    _line(c, trim, 0xFF2A0A08, 3.2);
    _line(c, trim, 0xFFE8B048, 1.6);
    _line(c, trim, 0xFFFFF0B0, 0.5);
    for (final x in const [14.0, 28.0, 72.0, 86.0]) {
      final fl = Bk.leaf(x, 94, -_pi / 2, 6, 2);
      _fill(c, fl, 0xFFE8B048);
      _bloom(c, x, 92, 3, 0xFF8A2A, 0.5);
    }
    const sk = [0xFF5A2A26, 0xFF8C4634, 0xFFC67C54, 0xFFEBAA7A, 0xFFFFDDB4];
    final neck = Path()..addRect(const Rect.fromLTRB(44.5, 58, 54.5, 75));
    _lin(c, neck, const Offset(0, 58), const Offset(0, 75), const [0xFF4A1E1C, 0xFF8C4634, 0xFFA85A3E], const [0, 0.35, 1]);
    _rim(c, neck, -1.2, 0, 0xFFEBAA7A, 0.8);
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
    // copper hair, back mass (behind the face)
    const hr = [0xFF3A140A, 0xFFA8421A, 0xFFE0702E];
    const hh = 0xFFFFB060;
    _clump(c, const Offset(40, 39), const Offset(30, 48), const Offset(26, 66), const Offset(18, 86), 12, hr, hh, band: 0.38);
    _clump(c, const Offset(60, 39), const Offset(70, 48), const Offset(74, 64), const Offset(80, 84), 12, hr, hh,
        rim: 0xFFFFB060, rimDx: 1.4, band: 0.46);
    _clump(c, const Offset(38, 40), const Offset(34, 56), const Offset(30, 72), const Offset(27, 90), 10, hr, hh, band: 0.5);
    _clump(c, const Offset(62, 40), const Offset(66, 56), const Offset(69, 70), const Offset(72, 90), 10, hr, hh,
        rim: 0xFFFFB060, rimDx: 1.4, band: 0.34);
    // face: three-quarter view turned toward the key light (top left),
    // brim shadow down to the upper lids, ember rim on the right
    final face = Path()
      ..moveTo(35.5, 42)
      ..cubicTo(35, 52, 39.5, 61.5, 46.5, 66.2)
      ..cubicTo(48.6, 67.6, 51.6, 67.4, 54.6, 65)
      ..cubicTo(61.4, 60, 65.5, 52, 65, 42)
      ..close();
    final fshadow = Path()
      ..moveTo(58.6, 42)
      ..cubicTo(61.4, 48, 61, 54, 57.6, 59)
      ..cubicTo(55.6, 62, 53, 64.6, 50, 67.4)
      ..lineTo(68, 70)
      ..lineTo(68, 42)
      ..close();
    _faceSkin(c, face, sk, shadow: fshadow, light: const Offset(43, 53), lightR: 13, blush: const [Offset(42, 57.6), Offset(57, 57.4)]);
    _rim(c, face, 2.2, 0.6, 0xFFFF9A50, 1.6, 0.8);
    // brim shadow band (hard lower edge at the upper lids)
    c.save();
    c.clipPath(face);
    _fill(c, Path()..moveTo(30, 40)..lineTo(70, 40)..lineTo(70, 48.6)..quadraticBezierTo(50, 50.4, 30, 48.4)..close(), 0x8C3A1430);
    c.restore();
    _browV4(c, 45.4, 48.4, 38.6, 47.8, 0.9, 0xFF4A1C0C, t0: 1.4, t1: 0.4);
    _browV4(c, 51.2, 47.6, 59.6, 46.2, 1.4, 0xFF4A1C0C, t0: 1.5, t1: 0.4);
    _eyeV4(c, 42.2, 51.6, -1, 6.0, h: 3.0, tilt: 0.5, look: -0.5, glow: 0xFF9A20);
    _eyeV4(c, 54.8, 51.4, 1, 7.4, h: 3.4, tilt: 0.7, look: -0.6, glow: 0xFF9A20);
    _noseV4(c, 47.4, 52, 57.4, sk);
    _mouthV4(c, 48.6, 61.6, 7.8, sk, liftL: 0.9, liftR: -0.1);
    // chin cast shadow on the neck
    _fill(c, Path()..moveTo(44.5, 64)..quadraticBezierTo(50, 70.6, 54.5, 66)..lineTo(54.5, 69)..quadraticBezierTo(49, 72, 44.5, 67)..close(), 0x704A2020);
    // copper hair, front: two framing clumps on the outer edges + flyaways
    _clump(c, const Offset(36.6, 41), const Offset(33.6, 52), const Offset(30.6, 64), const Offset(28.6, 78), 5.6, hr, hh,
        band: 0.34);
    _clump(c, const Offset(63.4, 41), const Offset(66.4, 50), const Offset(68.4, 60), const Offset(69.4, 73), 5.2, hr, hh,
        rim: 0xFFFFB060, band: 0.44);
    for (final f in const [
      [26.0, 60.0, 19.0, 70.0, 17.0, 78.0],
      [72.0, 58.0, 79.0, 64.0, 82.0, 74.0],
      [33.0, 72.0, 30.0, 80.0, 31.5, 90.0]
    ]) {
      _line(c, Path()..moveTo(f[0], f[1])..quadraticBezierTo(f[2], f[3], f[4], f[5]), 0xB0E0702E, 0.35);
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

    // beard: a dark mass, then copper clumps (outer first), two braids
    final beard = Path()
      ..moveTo(33, 50)
      ..cubicTo(30, 66, 34, 84, 40, 96)
      ..lineTo(47, 100)
      ..lineTo(55, 100)
      ..lineTo(62, 96)
      ..cubicTo(68, 84, 71, 66, 67, 50)
      ..close();
    _ink(c, beard, 0.8);
    _lin(c, beard, const Offset(50, 50), const Offset(50, 98), const [0xFF3A1406, 0xFF6A260C]);
    final brng = ArtRng(44);
    final order = [0, 12, 1, 11, 2, 10, 3, 9, 4, 8, 5, 7, 6];
    for (final k in order) {
      final t = k / 12, m = 1 - (2 * t - 1) * (2 * t - 1);
      final x0 = 34.5 + t * 31, y0 = 50 + 8 * m + brng.next() * 1.5;
      final x3 = 50 + (x0 - 50) * 0.72 + brng.signed() * 2.4, y3 = 86 + 12 * m + brng.next() * 4;
      final lit = x0 > 50;
      _clump(c, Offset(x0, y0), Offset(x0 + (x0 - 50) * 0.16, y0 + 12), Offset(x3 + (x0 - 50) * 0.12, y3 - 12),
          Offset(x3, y3), 6.2 + brng.next() * 2.2,
          lit ? const [0xFF7A2E0E, 0xFFC85A1E, 0xFFF2994A] : const [0xFF5A200A, 0xFF9A4418, 0xFFC87038],
          lit ? 0xFFFFC88A : 0xFFE89A5A,
          rim: lit ? 0xFF7FF4FF : 0, rimDx: 1.0, gap: 0xFF2A0C04, band: 0.3 + brng.next() * 0.3);
    }
    for (final bx in const [43.0, 57.0]) {
      final r = Path()..addRRect(RRect.fromLTRBR(bx - 2.8, 84, bx + 2.8, 87.2, const Radius.circular(0.8)));
      _ink(c, r, 0.4);
      _lin(c, r, Offset(bx - 2.8, 0), Offset(bx + 2.8, 0), const [0xFFB06A28, 0xFFFFD08A]);
    }
    // moustache + big ruddy nose (the only lit facial features)
    for (final s in const [-1.0, 1.0]) {
      final mo = Path()
        ..moveTo(50, 55)
        ..cubicTo(50 + s * 6, 54, 50 + s * 12, 57, 50 + s * 15, 64)
        ..cubicTo(50 + s * 10, 61, 50 + s * 5, 60, 50, 59.5)
        ..close();
      _ink(c, mo, 0.5);
      _lin(c, mo, const Offset(36, 0), const Offset(64, 0), const [0xFF5A240C, 0xFFC85A1E, 0xFFF2994A]);
      _line(c, Path()..moveTo(50 + s * 3, 56.4)..cubicTo(50 + s * 7, 56.6, 50 + s * 11, 58.6, 50 + s * 13.4, 62.4),
          s > 0 ? 0xAAFFC88A : 0x66E89A5A, 0.5);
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
    for (final e in const [
      [41.0, 47.2, -1.0, 6.0, 2.6],
      [59.0, 47.0, 1.0, 6.6, 2.8]
    ]) {
      _bloom(c, e[0], e[1], 9, 0x3FE8FF, 0.6);
      _eyeV4(c, e[0], e[1], e[2], e[3],
          h: e[4], tilt: -0.2, look: -0.4, irisRim: 0xFF0A3A40, iris: 0xFF3FE8FF, irisLow: 0xFFCFFFFF, glow: 0x3FE8FF,
          lid: 0xFF040608, shade: 0xFF1A2A30, sclera: 0xFFA8B8BC, lashes: false);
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

  // ------------------------------------------------------------ faces (v4)
  // Shared face painter: 5-step skin ramp [core, shadow, mid, light, hi],
  // three-quarter view (features shifted toward the key light, top-left),
  // almond eyes with lid shadow, iris crescent, pupil and two catchlights,
  // tapered lids and brows, outline-free nose, two-tone lips.

  /// Skin planes inside [face]: mid fill, light bloom, far-side shadow shape
  /// with a saturated terminator, core shadow along the far edge, blush.
  static void _faceSkin(Canvas c, Path face, List<int> k,
      {required Path shadow,
      required Offset light,
      double lightR = 12,
      int terminator = 0xFFD8552C,
      List<Offset> blush = const [],
      int blushCol = 0xFFE2604A,
      int ink = 0xE0200810}) {
    final wk0 = _wk;
    _wk = 0.3;
    _skinMask.addPath(face.transform(c.getTransform()), Offset.zero);
    _line(c, face, ink, 1.2);
    _fill(c, face, k[2]);
    c.save();
    c.clipPath(face);
    _rad(c, face, light, lightR, [k[3], withA(k[3], 0)]);
    _rad(c, face, Offset(light.dx - 1, light.dy + 1.5), lightR * 0.3, [withA(k[4], 0.8), withA(k[4], 0)]);
    _f
      ..shader = null
      ..color = Color(k[1])
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.7);
    c.drawPath(shadow, _f);
    _f.maskFilter = null;
    _line(c, shadow, withA(terminator, 0.4), 0.9, 0.8);
    _shadeIn(c, face, 2.0, 0.8, withA(k[0], 0.85), 3, 1.6);
    for (final b in blush) {
      _haze(c, b.dx, b.dy, 4.6, 3, withA(blushCol, 0.25), 2);
    }
    c.restore();
    _wk = wk0;
  }

  /// Almond eye. [side] -1 = viewer-left eye, +1 = right (inner corner faces
  /// the nose). [w] width, [h] height, [look] iris shift (x).
  static void _eyeV4(Canvas c, double x, double y, double side, double w,
      {double h = 3.4,
      double tilt = 0.6,
      double look = 0,
      int irisRim = 0xFF6A2206,
      int iris = 0xFFFF8A1E,
      int irisLow = 0xFFFFD468,
      int glow = 0,
      int lid = 0xFF1A0810,
      int shade = 0xFF7A5262,
      int sclera = 0xFFEADBD0,
      bool lashes = true}) {
    final wk0 = _wk;
    _wk = 0.3;
    final ix0 = x - side * w / 2, iy0 = y; // inner corner
    final ox = x + side * w / 2, oy = y - tilt; // outer corner
    final topC = Offset(x - side * w * 0.05, y - h * 1.05);
    final botC = Offset(x + side * w * 0.05, y + h * 0.78);
    final eye = Path()
      ..moveTo(ix0, iy0)
      ..quadraticBezierTo(topC.dx, topC.dy, ox, oy)
      ..quadraticBezierTo(botC.dx, botC.dy, ix0, iy0)
      ..close();
    _fill(c, eye, sclera);
    c.save();
    c.clipPath(eye);
    final r = h * 0.58;
    final ix = x + look, iy = y - h * 0.12;
    if (glow != 0) _bloom(c, ix, iy, 5, glow, 0.25);
    final ir = Bk.circle(ix, iy, r);
    _rad(c, ir, Offset(ix + r * 0.2, iy + r * 0.5), r * 1.3, [irisLow, iris, irisRim], const [0, 0.5, 1]);
    _fill(c, Bk.circle(ix, iy, r * 0.42), 0xFF140608);
    _lin(c, eye, Offset(0, y - h), Offset(0, y + 0.2), [withA(shade, 0.65), withA(shade, 0)]);
    _fill(c, Bk.circle(ix - r * 0.42, iy - r * 0.38, 0.55), 0xFFFFFFFF);
    _fill(c, Bk.circle(ix + r * 0.5, iy + r * 0.42, 0.25), 0x99FFFFFF);
    c.restore();
    // tapered upper lid + wing + lashes
    final up = <Offset>[], dn = <Offset>[];
    for (var k = 0; k <= 12; k++) {
      final t = k / 12, u = 1 - t;
      final px = u * u * ix0 + 2 * u * t * topC.dx + t * t * ox;
      final py = u * u * iy0 + 2 * u * t * topC.dy + t * t * oy;
      final th = 0.3 + 0.8 * math.sin(t * _pi) + 0.25 * t;
      dn.add(Offset(px, py + 0.15));
      up.add(Offset(px, py - th));
    }
    final lidP = Path()..moveTo(dn.first.dx, dn.first.dy);
    for (final p in dn.skip(1)) {
      lidP.lineTo(p.dx, p.dy);
    }
    lidP.lineTo(ox + side * 1.5, oy - 1.0);
    for (final p in up.reversed) {
      lidP.lineTo(p.dx, p.dy);
    }
    lidP.close();
    _fill(c, lidP, lid);
    if (lashes) {
      for (var k = 0; k < 3; k++) {
        final p = up[8 + k * 2];
        _line(c, Path()..moveTo(p.dx, p.dy)..lineTo(p.dx + side * (0.7 + k * 0.3), p.dy - 0.9 - k * 0.2), lid, 0.35);
      }
    }
    // crease + lower lid (outer half)
    final cr = Path()..moveTo(up[1].dx, up[1].dy - 1.0);
    for (final p in up.skip(2).take(10)) {
      cr.lineTo(p.dx, p.dy - 1.0 - 0.2 * math.sin((p.dx - ix0).abs() / w * _pi));
    }
    _line(c, cr, withA(shade, 0.8), 0.3);
    final lo = Path();
    for (var k = 6; k <= 12; k++) {
      final t = k / 12, u = 1 - t;
      final px = u * u * ix0 + 2 * u * t * botC.dx + t * t * ox;
      final py = u * u * iy0 + 2 * u * t * botC.dy + t * t * oy;
      k == 6 ? lo.moveTo(px, py) : lo.lineTo(px, py);
    }
    _line(c, lo, withA(shade, 0.7), 0.35);
    _wk = wk0;
  }

  /// Filled tapered brow from the inner end (x0,y0) to the tail (x1,y1).
  static void _browV4(Canvas c, double x0, double y0, double x1, double y1, double arch, int col,
      {double t0 = 1.6, double t1 = 0.4}) {
    final wk0 = _wk;
    _wk = 0.3;
    final cx = (x0 + x1) / 2, cy = math.min(y0, y1) - arch;
    final a = <Offset>[], b = <Offset>[];
    for (var k = 0; k <= 10; k++) {
      final t = k / 10, u = 1 - t;
      final px = u * u * x0 + 2 * u * t * cx + t * t * x1;
      final py = u * u * y0 + 2 * u * t * cy + t * t * y1;
      final th = t0 + (t1 - t0) * t;
      a.add(Offset(px, py - th * 0.5));
      b.add(Offset(px, py + th * 0.5));
    }
    final p = Path()..moveTo(a.first.dx, a.first.dy);
    for (final q in a.skip(1)) {
      p.lineTo(q.dx, q.dy);
    }
    for (final q in b.reversed) {
      p.lineTo(q.dx, q.dy);
    }
    p.close();
    _fill(c, p, col);
    _wk = wk0;
  }

  /// Outline-free nose: shadow-side wedge (right of the bridge), nostrils,
  /// hard cast shadow under the tip, bridge highlight and tip dot.
  static void _noseV4(Canvas c, double x, double yTop, double yTip, List<int> k) {
    final wk0 = _wk;
    _wk = 0.3;
    final wedge = Path()
      ..moveTo(x + 0.4, yTop)
      ..quadraticBezierTo(x + 1.2, (yTop + yTip) / 2, x + 2.2, yTip - 0.2)
      ..quadraticBezierTo(x + 1.4, yTip + 1.0, x - 0.2, yTip + 0.6)
      ..quadraticBezierTo(x + 0.9, (yTop + yTip) / 2 + 1, x + 0.4, yTop)
      ..close();
    _f
      ..shader = null
      ..color = Color(withA(k[1], 0.75))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5);
    c.drawPath(wedge, _f);
    _f.maskFilter = null;
    _f
      ..shader = null
      ..color = Color(withA(k[0], 0.4))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.35);
    c.drawPath(Bk.poly([x - 1.6, yTip + 1.2, x + 2.4, yTip + 1.1, x + 0.6, yTip + 2.3]), _f);
    _f.maskFilter = null;
    _fill(c, Bk.oval(x - 1.2, yTip + 0.75, 0.6, 0.26), withA(0xFF4A1E1A, 0.55));
    _fill(c, Bk.oval(x + 1.6, yTip + 0.85, 0.65, 0.28), withA(0xFF4A1E1A, 0.7));
    _line(c, Path()..moveTo(x - 0.5, yTop + 1)..lineTo(x - 0.7, yTip - 1.4), 0x66FFFFFF, 0.3);
    _fill(c, Bk.circle(x - 0.5, yTip - 0.3, 0.5), k[4]);
    _wk = wk0;
  }

  /// Two-tone lips: darker upper, lit lower with a highlight, parting line
  /// with per-corner lift (expression), soft shadow under the lower lip.
  static void _mouthV4(Canvas c, double x, double y, double w, List<int> k,
      {int upper = 0xFF9A3A36, int lower = 0xFFCC5E4E, double liftL = 0, double liftR = 0, double open = 0}) {
    final wk0 = _wk;
    _wk = 0.3;
    final l = Offset(x - w / 2, y - liftL), r = Offset(x + w / 2, y - liftR);
    final up = Path()
      ..moveTo(l.dx, l.dy)
      ..quadraticBezierTo(x - w * 0.25, y - 1.3, x - w * 0.1, y - 1.25)
      ..lineTo(x, y - 0.9)
      ..lineTo(x + w * 0.1, y - 1.25)
      ..quadraticBezierTo(x + w * 0.25, y - 1.3, r.dx, r.dy)
      ..quadraticBezierTo(x, y + 0.3, l.dx, l.dy)
      ..close();
    final lo = Path()
      ..moveTo(l.dx, l.dy)
      ..quadraticBezierTo(x, y + 0.3 + open, r.dx, r.dy)
      ..quadraticBezierTo(x + w * 0.1, y + 2.3 + open, x - w * 0.05, y + 2.2 + open)
      ..quadraticBezierTo(x - w * 0.3, y + 2.0 + open, l.dx, l.dy)
      ..close();
    _haze(c, x, y + 3.2 + open, w * 0.26, 0.7, withA(k[1], 0.7), 0.8);
    _fill(c, lo, lower);
    _fill(c, up, upper);
    if (open > 0) {
      final gap = Path()
        ..moveTo(l.dx + 0.6, l.dy)
        ..quadraticBezierTo(x, y + 0.3, r.dx - 0.6, r.dy)
        ..quadraticBezierTo(x, y + 0.3 + open, l.dx + 0.6, l.dy)
        ..close();
      _fill(c, gap, 0xFF2A080C);
    }
    _fill(c, Bk.oval(x - w * 0.06, y + 1.2 + open, 0.8, 0.22), 0x88FFD8C8);
    _line(c, Path()..moveTo(l.dx, l.dy)..quadraticBezierTo(x, y + 0.35, r.dx, r.dy), 0xFF3A1014, 0.45);
    _wk = wk0;
  }

  /// Hair clump along a cubic spine: tapered body (root dark -> tip light),
  /// a dark gap line, a blurred highlight band across it, strands on the lit
  /// side and an optional rim.
  static void _clump(Canvas c, Offset p0, Offset p1, Offset p2, Offset p3, double w0, List<int> ramp, int hi,
      {int rim = 0, double rimDx = 1.2, double rimDy = 0, int gap = 0xFF2A0C08, double band = 0.4}) {
    final wk0 = _wk;
    _wk = 1.5;
    Offset at(double t) {
      final u = 1 - t;
      return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t);
    }

    const n = 18;
    final pts = [for (var k = 0; k <= n; k++) at(k / n)];
    final nrm = <Offset>[];
    for (var k = 0; k <= n; k++) {
      final d = pts[math.min(n, k + 1)] - pts[math.max(0, k - 1)];
      nrm.add(Offset(-d.dy, d.dx) / d.distance);
    }
    double wd(int k) {
      final t = k / n;
      return w0 * (1 - math.pow(t, 1.7)) * (0.9 + 0.25 * math.sin(t * _pi));
    }

    final body = Path()..moveTo(pts[0].dx + nrm[0].dx * wd(0) / 2, pts[0].dy + nrm[0].dy * wd(0) / 2);
    for (var k = 1; k <= n; k++) {
      final q = pts[k] + nrm[k] * (wd(k) / 2);
      body.lineTo(q.dx, q.dy);
    }
    for (var k = n; k >= 0; k--) {
      final q = pts[k] - nrm[k] * (wd(k) / 2);
      body.lineTo(q.dx, q.dy);
    }
    body.close();
    _ink(c, body, 0.28);
    _lin(c, body, p0, p3, ramp, const [0, 0.5, 1]);
    final q = _wob(body);
    c.save();
    c.clipPath(q);
    // gap line along the shadow side
    final g = Path();
    for (var k = 3; k <= n - 2; k++) {
      final o = pts[k] - nrm[k] * (wd(k) * 0.22);
      k == 3 ? g.moveTo(o.dx, o.dy) : g.lineTo(o.dx, o.dy);
    }
    _line(c, g, withA(gap, 0.7), 0.7, 0.4);
    // highlight band across the clump
    final bk = (band * n).round();
    final b0 = pts[bk] + nrm[bk] * (wd(bk) * 0.7), b1 = pts[bk] - nrm[bk] * (wd(bk) * 0.7);
    _line(c, Path()..moveTo(b0.dx, b0.dy)..lineTo(b1.dx, b1.dy), withA(hi, 0.7), 1.8, 0.9);
    // strands on the lit side
    for (final f in const [0.28, 0.1]) {
      final st = Path();
      for (var k = 2; k <= n - 3; k++) {
        final o = pts[k] + nrm[k] * (wd(k) * f);
        k == 2 ? st.moveTo(o.dx, o.dy) : st.lineTo(o.dx, o.dy);
      }
      _line(c, st, withA(hi, 0.45), 0.3);
    }
    c.restore();
    if (rim != 0) _rim(c, body, rimDx, rimDy, rim, 1.0);
    _wk = wk0;
  }

  /// Bends [p] down toward its ends (a sagging brim): y += amt * ((x-cx)/hw)^2.
  static Path _sag(Path p, double cx, double hw, double amt) {
    final out = Path();
    for (final m in p.computeMetrics()) {
      final n = math.max(8, (m.length / 0.8).ceil());
      for (var k = 0; k <= n; k++) {
        final t = m.getTangentForOffset(m.length * k / n);
        if (t == null) continue;
        final d = (t.position.dx - cx) / hw;
        final q = t.position + Offset(0, amt * d * d);
        k == 0 ? out.moveTo(q.dx, q.dy) : out.lineTo(q.dx, q.dy);
      }
      if (m.isClosed) out.close();
    }
    return out;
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
    // real eyes in the slit: frost-pale skin in shadow, ice irises
    c.save();
    c.clipPath(slit);
    _lin(c, slit, const Offset(0, 39), const Offset(0, 46), const [0xFF0A121C, 0xFF2A4258, 0xFF16222E]);
    for (final e in const [
      [41.6, 43.0, -1.0, 6.2, 2.6],
      [58.4, 42.8, 1.0, 6.8, 2.8]
    ]) {
      _bloom(c, e[0], e[1], 8, ice, 0.55);
      _eyeV4(c, e[0], e[1], e[2], e[3],
          h: e[4], tilt: 0.5, look: -0.4, irisRim: 0xFF0A3A5A, iris: 0xFF5AD8FF, irisLow: 0xFFD8FFFF, glow: ice,
          lid: 0xFF05080E, shade: 0xFF1A3048, sclera: 0xFFB8C8D4, lashes: false);
    }
    c.restore();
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
    _lin(c, neck, const Offset(0, 58), const Offset(0, 76), const [0xFF22341C, 0xFF4A6A3A, 0xFF6E8452], const [0, 0.35, 1]);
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
    // dryad face: green-tinted skin, three-quarter turn toward the amber key
    const sk = [0xFF2E4426, 0xFF4A6A3A, 0xFFB8C48A, 0xFFDCE4B0, 0xFFF4F8DC];
    final face = Path()
      ..moveTo(37, 40)
      ..cubicTo(36.5, 52, 41, 62, 47.4, 65.4)
      ..cubicTo(49.4, 66.6, 52, 66.4, 54.6, 64.6)
      ..cubicTo(60.8, 60, 64.5, 52, 64, 40)
      ..close();
    final fshadow = Path()
      ..moveTo(58.4, 40)
      ..cubicTo(61, 47, 60.6, 53, 57.4, 58.6)
      ..cubicTo(55.4, 61.6, 52.8, 64, 50, 66.4)
      ..lineTo(68, 70)
      ..lineTo(68, 40)
      ..close();
    _faceSkin(c, face, sk,
        shadow: fshadow,
        light: const Offset(43, 52),
        lightR: 13,
        terminator: 0xFF9ACC3A,
        blush: const [Offset(42.4, 56.6), Offset(57, 56.4)],
        blushCol: 0xFFC8785A,
        ink: 0xE00E1A08);
    _rim(c, face, -2.0, 0.6, 0xFFFFB050, 1.6, 0.8);
    c.save();
    c.clipPath(face);
    _fill(c, Path()..moveTo(30, 38)..lineTo(70, 38)..lineTo(70, 47.4)..quadraticBezierTo(50, 49, 30, 47.2)..close(), 0x8C1A2A10);
    c.restore();
    _browV4(c, 45.6, 47.6, 39.4, 47.4, 1.0, 0xFF2E3A18, t0: 1.2, t1: 0.35);
    _browV4(c, 51.4, 47.2, 59.4, 46.6, 1.2, 0xFF2E3A18, t0: 1.3, t1: 0.35);
    for (final e in const [
      [42.6, 50.8, -1.0, 6.0, 3.0],
      [55.0, 50.6, 1.0, 7.3, 3.3]
    ]) {
      _eyeV4(c, e[0], e[1], e[2], e[3],
          h: e[4], tilt: 0.4, look: -0.5, irisRim: 0xFF1E4A10, iris: 0xFF7ACC3A, irisLow: 0xFFD8FF80, glow: 0xB8FF40,
          lid: 0xFF14200A, shade: 0xFF4A6A3A, sclera: 0xFFE4E8D0);
      final ex = e[0], s2 = e[2];
      _line(c, Path()..moveTo(ex + s2 * 0.6, 54.2)..lineTo(ex + s2 * 1.2, 58.6), 0x99B8FF40, 1.3, 0.8);
      _line(c, Path()..moveTo(ex + s2 * 0.6, 54.2)..lineTo(ex + s2 * 1.2, 58.6), 0xFFE8FFB0, 0.35);
    }
    _noseV4(c, 47.8, 51, 56.4, sk);
    _mouthV4(c, 48.8, 61, 7.0, sk, upper: 0xFF8A5A48, lower: 0xFFB87A62, liftL: 0.5, liftR: 0.4);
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
    // leafy fringe under the crown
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
    // a band of the face between hood shadow and scarf: violet-cast skin,
    // narrowed assassin eyes with real irises
    const sk = [0xFF1A0E26, 0xFF3A2450, 0xFF8A6A9A, 0xFFB898C4, 0xFFE0C8EC];
    c.save();
    c.clipPath(open);
    final face = Path()
      ..moveTo(37.6, 42)
      ..cubicTo(37, 52, 41, 60, 48, 63)
      ..lineTo(56, 62)
      ..cubicTo(61, 58, 63, 50, 62.4, 42)
      ..cubicTo(58, 37, 42, 37, 37.6, 42)
      ..close();
    final fsh = Path()
      ..moveTo(57, 40)
      ..cubicTo(60, 46, 60, 52, 57, 58)
      ..lineTo(66, 60)
      ..lineTo(66, 40)
      ..close();
    _faceSkin(c, face, sk,
        shadow: fsh, light: const Offset(44, 50), lightR: 12, terminator: 0xFFB058FF, blush: const [], ink: 0xE0100818);
    _lin(c, face, const Offset(0, 36), const Offset(0, 46.6), const [0xFF000000, 0xE0050208, 0x00050208], const [0, 0.55, 1]);
    c.restore();
    _browV4(c, 46.4, 46.0, 39.6, 43.4, 0.2, 0xFF140A1E, t0: 1.5, t1: 0.4);
    _browV4(c, 52.2, 45.8, 60.4, 43.0, 0.2, 0xFF140A1E, t0: 1.6, t1: 0.4);
    for (final e in const [
      [43.2, 48.4, -1.0, 6.0],
      [55.6, 48.2, 1.0, 7.0]
    ]) {
      _eyeV4(c, e[0], e[1], e[2], e[3],
          h: 2.3, tilt: 1.1, look: -0.4, irisRim: 0xFF3A1060, iris: 0xFFB058FF, irisLow: 0xFFE8C8FF, glow: vio,
          lid: 0xFF0A0612, shade: 0xFF3A2450, sclera: 0xFFD8CCE0, lashes: false);
    }
    _bloom(c, 49.4, 48.2, 16, vio, 0.25);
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
    // soft cloth folds: shadow under, highlight over
    c.save();
    c.clipPath(scarf);
    for (final f in const [
      [57.6, 1.0],
      [63.4, -0.6],
      [69.0, 0.8]
    ]) {
      final y = f[0], t = f[1];
      _line(c, Path()..moveTo(33, y + 1.4)..quadraticBezierTo(50 + t * 4, y - 1.8, 67, y + 1.0 + t), 0x90120820, 2.2, 1.2);
      _line(c, Path()..moveTo(34, y - 0.6)..quadraticBezierTo(48 + t * 4, y - 3.6, 64, y - 0.8 + t), 0x608A5AC0, 1.2, 0.8);
    }
    c.restore();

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
    _lin(c, neck, const Offset(0, 58), const Offset(0, 76), const [0xFF1A302E, 0xFF3A6A6A, 0xFF7A7464], const [0, 0.4, 1]);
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
    // cowl opening, face inside: three-quarter turn toward the star light
    final open = Path()
      ..moveTo(50, 26)
      ..cubicTo(41, 26, 35.4, 36, 35.4, 47)
      ..cubicTo(35.4, 59, 42, 68, 50, 70)
      ..cubicTo(58, 68, 64.6, 59, 64.6, 47)
      ..cubicTo(64.6, 36, 59, 26, 50, 26)
      ..close();
    _line(c, open, 0xFF0A2A2A, 2.4);
    _fill(c, open, 0xFF061210);
    const sk = [0xFF22403E, 0xFF3A6A6A, 0xFFD8B890, 0xFFF0D8B4, 0xFFFFF0D8];
    final face = Path()
      ..moveTo(48.6, 30)
      ..cubicTo(41.5, 30, 37.4, 38, 37.6, 47.4)
      ..cubicTo(37.8, 58, 42.4, 65.4, 47.6, 68)
      ..cubicTo(49.6, 69, 52.2, 68.6, 54.8, 66.6)
      ..cubicTo(60.4, 62, 62.8, 55, 62.6, 47)
      ..cubicTo(62.4, 37, 57, 30, 48.6, 30)
      ..close();
    final fshadow = Path()
      ..moveTo(57.4, 32)
      ..cubicTo(60.4, 42, 60.4, 52, 57.6, 58.6)
      ..cubicTo(55.6, 62.4, 52.8, 65.4, 50, 68.4)
      ..lineTo(66, 70)
      ..lineTo(66, 30)
      ..close();
    _faceSkin(c, face, sk,
        shadow: fshadow,
        light: const Offset(43, 52),
        lightR: 13,
        terminator: 0xFFC8783A,
        blush: const [Offset(43, 57.6), Offset(57.4, 57.4)],
        ink: 0xE0081A18);
    _rim(c, face, -2.0, 0.4, 0xFFFFE6B0, 1.6, 0.8);
    c.save();
    c.clipPath(face);
    _fill(c, Path()..moveTo(30, 28)..lineTo(70, 28)..lineTo(70, 47.6)..quadraticBezierTo(50, 49.4, 30, 47.4)..close(), 0x990A2422);
    c.restore();
    _browV4(c, 45.8, 48.2, 39.6, 48.4, 0.8, 0xFF3A3020, t0: 1.4, t1: 0.4);
    _browV4(c, 51.6, 47.8, 59.4, 47.4, 0.7, 0xFF3A3020, t0: 1.5, t1: 0.4);
    _eyeV4(c, 43, 51.6, -1, 6.0, h: 2.9, tilt: 0.3, look: -0.6, irisRim: 0xFF6A4A08, iris: 0xFFE8B040,
        irisLow: 0xFFFFF0A0, glow: 0xFFD070, lid: 0xFF0A1A18, shade: 0xFF3A6A6A, lashes: false);
    _eyeV4(c, 55.4, 51.4, 1, 7.2, h: 3.2, tilt: 0.4, look: -0.6, irisRim: 0xFF6A4A08, iris: 0xFFE8B040,
        irisLow: 0xFFFFF0A0, glow: 0xFFD070, lid: 0xFF0A1A18, shade: 0xFF3A6A6A, lashes: false);
    _noseV4(c, 48.2, 52, 57.8, sk);
    _mouthV4(c, 49, 62.8, 7.2, sk, upper: 0xFF8A4A3A, lower: 0xFFB86A54, liftL: 0.2, liftR: -0.3);
    _bloom(c, 58.8, 57.4, 4, star, 0.8);
    _fill(c, Bk.star(58.8, 57.4, 1.6, 0.55, -_pi / 2, 4), 0xFFFFE8A0);
    // feather fringe over the brow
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
      [86.0, 12.0, 4.0, -0.6],
      [8.0, 48.0, 3.6, -1.0]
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
    _lin(c, tail, const Offset(60, 8), const Offset(92, 64), const [0xFF5A2A64, 0xFF2A1030, 0xFF12081A]);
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
    _lin(c, hair, const Offset(30, 20), const Offset(70, 66), const [0xFF3A1A44, 0xFF2A1030, 0xFF12081A]);
    _rim(c, hair, -1.4, -0.4, 0xFFFF5FB0, 1.2);
    // face (real skin, plum-rose ramp), lit from the upper right
    const vk = [0xFF3A1E44, 0xFF7A4A72, 0xFFC99AB4, 0xFFF1DDE6, 0xFFFFF6FA];
    final face = Path()
      ..moveTo(50.5, 27.5)
      ..cubicTo(60, 27.5, 64.6, 34, 64.4, 43)
      ..cubicTo(64.2, 50, 61, 56, 56.6, 61.4)
      ..quadraticBezierTo(52.6, 66.4, 50, 66.6)
      ..quadraticBezierTo(46.6, 66.2, 43.2, 61.6)
      ..cubicTo(38.6, 56, 35.4, 50, 35.4, 43)
      ..cubicTo(35.4, 34, 40.6, 27.5, 50.5, 27.5)
      ..close();
    final fshadow = Path()
      ..moveTo(41, 27)
      ..cubicTo(38.6, 36, 40.4, 46, 43.6, 54)
      ..quadraticBezierTo(46.4, 61.6, 50.4, 67.4)
      ..lineTo(33, 68)
      ..lineTo(33, 27)
      ..close();
    _faceSkin(c, face, vk,
        shadow: fshadow,
        light: const Offset(57.5, 40),
        lightR: 15,
        terminator: 0xFFB03A78,
        blush: const [Offset(59.6, 53.4)],
        blushCol: 0xFFE0608E,
        ink: 0xE0240A1E);
    c.save();
    c.clipPath(face);
    // fringe shadow, cheekbone planes
    _haze(c, 49, 32.6, 17, 4.2, withA(vk[0], 0.55), 2.4);
    _line(c, Path()..moveTo(62.4, 50.6)..quadraticBezierTo(60, 53.4, 56.8, 54.6), withA(vk[1], 0.55), 1.3, 1.0);
    _line(c, Path()..moveTo(38.6, 51.4)..quadraticBezierTo(41, 54, 44.2, 55.2), withA(vk[0], 0.5), 1.3, 1.0);
    _haze(c, 60.4, 48.6, 3.4, 1.6, withA(vk[4], 0.5), 1.4);
    c.restore();
    // features: three-quarter, the far (left) eye smaller
    _browV4(c, 53.8, 40.6, 61.8, 39.2, 1.7, 0xFF2A1030, t0: 1.5, t1: 0.35);
    _eyeV4(c, 57.2, 45.2, 1, 7.6,
        h: 3.3, tilt: 0.8, look: 0.3, irisRim: 0xFF5A0A30, iris: 0xFFE05A9A, irisLow: 0xFFFFC0DC, glow: rose,
        lid: 0xFF1A0816, shade: 0xFF6A3A5A, sclera: 0xFFF0E2EA);
    _eyeV4(c, 43.8, 45.6, -1, 6.4,
        h: 3.0, tilt: 0.7, look: 0.3, irisRim: 0xFF5A0A30, iris: 0xFFE05A9A, irisLow: 0xFFFFC0DC, glow: rose,
        lid: 0xFF1A0816, shade: 0xFF6A3A5A, sclera: 0xFFD8C4D0);
    _noseV4(c, 51.4, 47.2, 54.4, vk);
    _mouthV4(c, 51.2, 59.6, 6.2, vk, upper: 0xFF7A2048, lower: 0xFFB8406E, liftL: -0.15, liftR: 0.55);
    // broken porcelain half-mask over the shadow side, eye hole cut out
    final hm = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(51.2, 27.6)
      ..cubicTo(42, 27.4, 35.3, 33.6, 35.3, 43)
      ..cubicTo(35.3, 47, 36.1, 50.6, 37.6, 53.6)
      ..lineTo(40.4, 51)
      ..lineTo(42.2, 53.8)
      ..lineTo(44.8, 50.2)
      ..lineTo(47.6, 51.4)
      ..lineTo(48.6, 47.2)
      ..lineTo(51.2, 45.4)
      ..lineTo(50.2, 41)
      ..lineTo(52.8, 37.2)
      ..lineTo(51.4, 33)
      ..close()
      ..moveTo(39.6, 46.2)
      ..quadraticBezierTo(43.6, 41.2, 47.6, 44.8)
      ..quadraticBezierTo(44, 49.2, 39.6, 46.2)
      ..close();
    final wk0 = _wk;
    _wk = 0.3;
    _ink(c, hm, 0.6);
    _lin(c, hm, const Offset(52, 30), const Offset(37, 52), const [0xFFFAF2F6, 0xFFDCCCD8, 0xFF9A88A2], const [0, 0.45, 1]);
    _rim(c, hm, -1.0, -0.6, 0xFFFFE6F2, 1.0);
    _wk = wk0;
    _line(c, Path()..moveTo(39.6, 46.2)..quadraticBezierTo(43.6, 41.2, 47.6, 44.8), 0xCC1A0816, 0.7);
    // painted teardrop and cracks on the mask cheek only
    _line(c, Path()..moveTo(42.6, 48.8)..quadraticBezierTo(41.8, 51, 42.4, 52.6), 0xCCA03060, 0.6);
    final crack = Path()
      ..moveTo(44.8, 50.2)
      ..lineTo(43.4, 46.8)
      ..moveTo(40.4, 51)
      ..lineTo(38.8, 47.6)
      ..lineTo(39.6, 44)
      ..moveTo(38.8, 47.6)
      ..lineTo(36.4, 46.4)
      ..moveTo(48.6, 47.2)
      ..lineTo(46.8, 46);
    _line(c, crack, 0xBBFF4A9A, 1.6, 1.0);
    _line(c, crack, 0xFF3A0A20, 0.7);
    _line(c, crack, 0xFFFFD6EA, 0.35);
    _bloom(c, 40, 49, 6, rose, 0.6);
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
    _lin(c, fringe, const Offset(68, 22), const Offset(32, 40), const [0xFF5A2A64, 0xFF2A1030, 0xFF12081A]);
    _rim(c, fringe, -1.2, -0.8, 0xFFFF5FB0, 1.1);
    _line(c, Path()..moveTo(36, 32)..cubicTo(42, 25, 52, 23, 62, 25.6), 0x66FFB8D8, 0.5);

    // twin glass daggers
    _dagger(c, 21, 88, -_pi / 2 + 0.06, 40,
        blade: const [0xDDFFF0F8, 0xAAFF7AB8, 0x88B04AE0], edge: 0xFFFFE0F0, guard: 0xFFD8B0C4, glass: true);
    _fist(c, 21, 88, -_pi / 2 + 0.06, 0xFF4A4252, 0xFFFF8AC0);
    _dagger(c, 80, 90, -_pi / 2 + 0.5, 30,
        blade: const [0xDDFFF0F8, 0xAAFF7AB8, 0x88B04AE0], edge: 0xFFFFE0F0, guard: 0xFFD8B0C4, glass: true);
    _fist(c, 80, 90, -_pi / 2 + 0.5, 0xFF4A4252, 0xFFFF8AC0);
    for (final g in const [
      [72.0, 72.0, 2.2, -0.4]
    ]) {
      _glass(c, g[0], g[1], g[2], g[3]);
    }
    for (final pt in const [
      [88.0, 30.0, -0.8],
      [16.0, 66.0, 1.4]
    ]) {
      _fill(c, Bk.leaf(pt[0], pt[1], pt[2], 3.6, 1.6), 0xDDFF7AB0);
      _line(c, Bk.leaf(pt[0], pt[1], pt[2], 3.6, 1.6), 0x88FFD0E4, 0.3);
    }
  }

  // ======================================================= v4: newer five
  static void _chainLink(Canvas c, double x, double y, double a, double s, bool flat, int hot) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    if (flat) {
      final p = Path()..addRRect(RRect.fromLTRBR(-s, -s * 0.3, s, s * 0.3, Radius.circular(s * 0.3)));
      _ink(c, p, 0.35);
      _lin(c, p, Offset(0, -s * 0.3), Offset(0, s * 0.3), const [0xFFA8AEB8, 0xFF464852, 0xFF141518]);
    } else {
      final r = Rect.fromCenter(center: Offset.zero, width: s * 2, height: s * 1.2);
      _line(c, Path()..addOval(r), 0xE0080408, s * 0.6);
      _line(c, Path()..addOval(r), 0xFF4A4E58, s * 0.36);
      _line(c, Path()..addArc(r, math.pi * 1.1, math.pi * 0.8), 0xFFC8CED8, s * 0.13);
    }
    if (hot != 0) {
      _bloom(c, 0, 0, s * 2.6, hot, 0.55);
      _line(c, Path()..moveTo(-s * 0.6, 0)..lineTo(s * 0.6, 0), 0xFFFFB070, s * 0.18);
    }
    c.restore();
  }

  /// Chain along a quadratic curve a -> ctrl -> b, [n] links of size [s].
  static void _chain(Canvas c, Offset a, Offset ctrl, Offset b, int n, double s, int hot) {
    for (var k = 0; k <= n; k++) {
      final t = k / n, u = 1 - t;
      final x = u * u * a.dx + 2 * u * t * ctrl.dx + t * t * b.dx;
      final y = u * u * a.dy + 2 * u * t * ctrl.dy + t * t * b.dy;
      final dx = 2 * u * (ctrl.dx - a.dx) + 2 * t * (b.dx - ctrl.dx);
      final dy = 2 * u * (ctrl.dy - a.dy) + 2 * t * (b.dy - ctrl.dy);
      _chainLink(c, x, y, math.atan2(dy, dx), s, k.isOdd, (hot != 0 && k % 3 == 1) ? hot : 0);
    }
  }

  /// Skin face: 3-step ramp lit from the upper left + shaded far side.
  static void _skin(Canvas c, Path p, Offset light, double r, List<int> ramp, {int rim = 0}) {
    _ink(c, p, 0.7);
    _rad(c, p, light, r, ramp, const [0, 0.5, 1]);
    _shadeIn(c, p, 2.2, 0.6, withA(ramp[2], 0.75), 4, 2.4);
    if (rim != 0) _rim(c, p, 1.2, 0.2, rim, 1.0, 0.7);
  }

  // ================================================================== Hakon
  static void _hakon(Canvas c) {
    const amber = 0xFFB347;
    _rad(c, _box(), const Offset(58, 40), 92, const [0xFF5E3E1E, 0xFF26170A, 0xFF070402], const [0, 0.45, 1]);
    _bloom(c, 82, 26, 40, 0xC07A20, 0.4);
    // pine silhouettes
    for (final p in const [
      [10.0, 60.0, 9.0],
      [22.0, 54.0, 7.0],
      [88.0, 58.0, 8.0]
    ]) {
      _fill(c, Bk.poly([p[0], p[1] - p[2] * 3, p[0] + p[2], p[1] + 10, p[0] - p[2], p[1] + 10]), 0x50140A04);
    }
    _particles(c, 71, 10, amber, 50, 40, 42, rise: 10);

    // leather coat + big fur collar
    final sh = _shoulders(76);
    _ink(c, sh, 0.8);
    _lin(c, sh, const Offset(0, 74), const Offset(0, 100), const [0xFF7A4E2A, 0xFF3A2212, 0xFF140A04]);
    const fr = [0xFF3A2E20, 0xFF8A7458, 0xFFD8C4A0];
    final hr = ArtRng(73);
    for (var k = 0; k < 22; k++) {
      final s2 = k.isEven ? -1.0 : 1.0;
      final x0 = 50 + s2 * (6 + (k ~/ 2) * 4.2 + hr.signed() * 1.5), y0 = 70.0 + (k ~/ 2) * 1.1 + hr.signed() * 1.5;
      final l = 10 + hr.next() * 12, bend = hr.signed() * 4;
      _clump(c, Offset(x0, y0), Offset(x0 + s2 * 1.5 + bend * 0.3, y0 + l * 0.3), Offset(x0 + s2 * 3 + bend, y0 + l * 0.65),
          Offset(x0 + s2 * (2 + hr.next() * 4) + bend * 0.5, y0 + l), 5.5 + hr.next() * 4, fr, 0xFFF4E8D0,
          rim: s2 > 0 ? 0xFFFFC870 : 0, band: 0.25 + hr.next() * 0.3, gap: 0xFF1A140C);
    }
    // tooth necklace
    final neck = Path()
      ..moveTo(34, 76)
      ..quadraticBezierTo(50, 92, 66, 76);
    _line(c, neck, 0xFF2A1A10, 0.8);
    for (var k = 0; k < 9; k++) {
      final t = (k + 0.5) / 9, u = 1 - t;
      final x = u * u * 34 + 2 * u * t * 50 + t * t * 66;
      final y = u * u * 76 + 2 * u * t * 92 + t * t * 76;
      final l = k == 4 ? 6.0 : 3.6 + (k % 2) * 0.8;
      final tooth = Bk.poly([x - 1.1, y, x + 1.1, y, x + 0.2, y + l]);
      _ink(c, tooth, 0.35);
      _lin(c, tooth, Offset(x, y), Offset(x, y + l), const [0xFFFFF8E8, 0xFFC8B898]);
    }

    // neck + weathered face, three-quarter turn toward the key light
    const sk = [0xFF3A2010, 0xFF7A4A2C, 0xFFC98A5E, 0xFFE8AE84, 0xFFFAD4AC];
    _fill(c, Bk.poly([42, 62, 58, 62, 60, 78, 40, 78]), 0xFF6A3E24);
    final face = Path()
      ..moveTo(36, 40)
      ..cubicTo(36, 55, 40.6, 64.6, 47.4, 68.4)
      ..cubicTo(49.6, 69.6, 52.4, 69.4, 55, 67.6)
      ..cubicTo(60.6, 63.6, 64, 55, 64, 40)
      ..close();
    final fshadow = Path()
      ..moveTo(58.6, 40)
      ..cubicTo(61.4, 48, 61, 55, 57.6, 60)
      ..cubicTo(55.6, 63, 53, 66, 50, 69.4)
      ..lineTo(68, 72)
      ..lineTo(68, 40)
      ..close();
    _faceSkin(c, face, sk,
        shadow: fshadow, light: const Offset(43, 56), lightR: 13, terminator: 0xFFC0502A, blush: const [Offset(42.6, 57)]);
    _rim(c, face, 2.0, 0.4, 0xFFFFB45C, 1.4, 0.8);
    c.save();
    c.clipPath(face);
    _fill(c, Path()..moveTo(30, 40)..lineTo(70, 40)..lineTo(70, 49.6)..quadraticBezierTo(50, 51, 30, 49.4)..close(), 0xA0201008);
    c.restore();
    // short full beard in clumps (outer first) + moustache
    final beard = Path()
      ..moveTo(37.5, 54)
      ..cubicTo(39, 63, 43, 70, 50, 72)
      ..cubicTo(57, 70, 61, 63, 62.5, 54)
      ..cubicTo(59, 58, 55, 58.5, 50, 57.6)
      ..cubicTo(45, 58.5, 41, 58, 37.5, 54)
      ..close();
    _ink(c, beard, 0.5);
    _lin(c, beard, const Offset(0, 54), const Offset(0, 72), const [0xFF3A2414, 0xFF1A0E06]);
    final brng = ArtRng(5);
    for (final k in const [0, 10, 1, 9, 2, 8, 3, 7, 4, 6, 5]) {
      final t = k / 10, m = 1 - (2 * t - 1) * (2 * t - 1);
      final x0 = 38.6 + t * 22.8, y0 = 54.6 + 4 * m + brng.next();
      final x3 = 50 + (x0 - 50) * 0.8 + brng.signed() * 1.2, y3 = y0 + 7 + 6 * m + brng.next() * 2;
      final lit = x0 < 50;
      _clump(c, Offset(x0, y0), Offset(x0 + (x0 - 50) * 0.1, y0 + 4), Offset(x3, y3 - 4), Offset(x3, y3),
          3.6 + brng.next() * 1.3,
          lit ? const [0xFF2B1A10, 0xFF5A3A22, 0xFF8A6238] : const [0xFF1E120A, 0xFF4A2E1A, 0xFF6A4A2A],
          lit ? 0xFFC89A68 : 0xFF8A6A48,
          gap: 0xFF140A04, band: 0.35);
    }
    _line(c, Path()..moveTo(46.6, 64.8)..quadraticBezierTo(49.6, 65.6, 53, 64.6), 0xFF140A04, 0.7);
    _line(c, Path()..moveTo(47.6, 66.1)..quadraticBezierTo(49.8, 66.7, 52, 66), 0x80B07850, 0.6);
    for (final sd in const [-1.0, 1.0]) {
      _clump(c, Offset(50 + sd * 0.6, 60.2), Offset(50 + sd * 3.4, 60), Offset(50 + sd * 6.4, 61.6),
          Offset(50 + sd * 8.6, 65.4), 3.0,
          sd < 0 ? const [0xFF2B1A10, 0xFF5A3A22, 0xFF8A6238] : const [0xFF1E120A, 0xFF4A2E1A, 0xFF6A4A2A],
          sd < 0 ? 0xFFC89A68 : 0xFF8A6A48,
          gap: 0xFF140A04, band: 0.4);
    }
    _noseV4(c, 48.8, 52.4, 56.6, sk);
    _line(c, Path()..moveTo(57, 50)..lineTo(60.5, 58), 0x90E8B898, 0.6);

    // brim: back half, crown, front half
    final brimR = Rect.fromCenter(center: const Offset(50, 40), width: 76, height: 17);
    final brimBack = _sag(Path()..addArc(brimR, math.pi, math.pi), 50, 38, 3);
    _ink(c, brimBack, 0.8);
    _lin(c, brimBack, const Offset(0, 31), const Offset(0, 40), const [0xFF8A5A32, 0xFF4A2C16]);
    final crown = Path()
      ..moveTo(33, 40)
      ..cubicTo(31, 26, 38, 13, 50, 13)
      ..cubicTo(62, 13, 69, 26, 67, 40)
      ..close();
    _ink(c, crown, 0.8);
    _rad(c, crown, const Offset(42, 19), 32, const [0xFFB88454, 0xFF74482A, 0xFF2A160A], const [0, 0.45, 1]);
    _line(c, Path()..moveTo(50, 14)..quadraticBezierTo(48.6, 22, 50, 29), 0x902A160A, 1.6, 0.8);
    _rim(c, crown, 1.6, -0.4, 0xFFFFC870, 1.2);
    final band = Path()
      ..moveTo(32.6, 33)
      ..quadraticBezierTo(50, 36, 67.4, 33)
      ..lineTo(67.2, 38.6)
      ..quadraticBezierTo(50, 41.6, 32.8, 38.6)
      ..close();
    _ink(c, band, 0.5);
    _lin(c, band, const Offset(0, 33), const Offset(0, 40), const [0xFF4A2E1A, 0xFF1A0E06]);
    // claws tucked in the band + a feather
    for (var k = 0; k < 3; k++) {
      final x = 37.0 + k * 3.4;
      final cl = Path()
        ..moveTo(x - 1, 36.5)
        ..quadraticBezierTo(x - 2.6, 30, x + 0.6, 26.0 - k)
        ..quadraticBezierTo(x - 0.4, 31, x + 1.2, 36.5)
        ..close();
      _ink(c, cl, 0.35);
      _lin(c, cl, Offset(x, 36), Offset(x, 26), const [0xFFB8A888, 0xFFFFF8E8]);
    }
    final fe = Path()
      ..moveTo(62, 36)
      ..cubicTo(70, 30, 76, 18, 78, 6)
      ..cubicTo(72, 14, 66, 26, 60, 35)
      ..close();
    _ink(c, fe, 0.4);
    _lin(c, fe, const Offset(62, 36), const Offset(78, 6), const [0xFF6A2A10, 0xFFE07A2A, 0xFFFFD08A]);
    _line(c, Path()..moveTo(61.5, 35.6)..cubicTo(68, 29, 73, 19, 77.4, 7), 0x80301008, 0.4);
    _fill(c, Bk.circle(56, 37.6, 1.6), 0xFFE8B84A);
    final brimFront = _sag(Path()..addArc(brimR, 0, math.pi), 50, 38, 3);
    _ink(c, brimFront, 0.8);
    _lin(c, brimFront, const Offset(0, 40), const Offset(0, 48.5), const [0xFF9A6638, 0xFF5A3418, 0xFF1E1008]);
    _line(c, _sag(Path()..addArc(brimR.deflate(2.2), 0.15, math.pi - 0.3), 50, 38, 3), 0x70E8C890, 0.35);
    _rim(c, brimFront, 1.2, 0, 0xFFFFB45C, 1.0);
    // brim shadow down to the upper lids, narrowed hunter's eyes in it
    for (final e in const [
      [43.0, 51.0, -1.0, 5.6, 2.3],
      [55.2, 50.8, 1.0, 6.8, 2.5]
    ]) {
      _eyeV4(c, e[0], e[1], e[2], e[3],
          h: e[4], tilt: 0.5, look: -0.5, irisRim: 0xFF5A3A08, iris: 0xFFD89A30, irisLow: 0xFFFFE08A, glow: amber,
          lid: 0xFF140A04, shade: 0xFF5A3420, sclera: 0xFFE0D0C0, lashes: false);
    }

    // heavy crossbow resting against the right shoulder
    c.save();
    c.translate(81, 80);
    c.rotate(-1.18);
    final stock = Path()
      ..moveTo(-44, -3.6)
      ..lineTo(26, -2.6)
      ..lineTo(28, 0)
      ..lineTo(26, 2.6)
      ..lineTo(-44, 3.6)
      ..close();
    _ink(c, stock, 0.8);
    _lin(c, stock, const Offset(0, -3.6), const Offset(0, 3.6), const [0xFFC08A58, 0xFF6A4224, 0xFF2E1A0C]);
    for (final x in const [-22.0, -2.0, 14.0]) {
      final b = Path()..addRect(Rect.fromLTRB(x, -3.8, x + 3, 3.8));
      _ink(c, b, 0.4);
      _lin(c, b, const Offset(0, -3.8), const Offset(0, 3.8), const [0xFFD8DEE8, 0xFF4A4E58]);
    }
    final prod = Path()
      ..moveTo(23, -21)
      ..quadraticBezierTo(31, 0, 23, 21)
      ..lineTo(20.4, 21)
      ..quadraticBezierTo(27.6, 0, 20.4, -21)
      ..close();
    _ink(c, prod, 0.6);
    _lin(c, prod, const Offset(0, -21), const Offset(0, 21), const [0xFF4A2A12, 0xFFC89058, 0xFF4A2A12]);
    _line(c, Path()..moveTo(22, -20.5)..lineTo(5, 0)..lineTo(22, 20.5), 0xFFE8DCC0, 0.5);
    _line(c, Path()..moveTo(3, 0)..lineTo(35, 0), 0xFF2E1A0C, 1.6);
    _line(c, Path()..moveTo(3, -0.3)..lineTo(35, -0.3), 0xFFB08050, 0.5);
    _bloom(c, 38, 0, 14, amber, 0.85);
    final head = Bk.poly([34, -2.6, 42, 0, 34, 2.6]);
    _ink(c, head, 0.4);
    _lin(c, head, const Offset(34, 0), const Offset(42, 0), const [0xFFFFF0C8, 0xFFFFB347]);
    for (final s in const [-1.0, 1.0]) {
      _fill(c, Bk.poly([3, 0, 8, s * 2.6, 10.5, 0]), 0xFFD8C098);
    }
    c.restore();
    _particles(c, 77, 5, amber, 78, 34, 14, rise: 8);
  }

  // ================================================================== Morga
  static void _morga(Canvas c) {
    const ember = 0xFF7A2A;
    _rad(c, _box(), const Offset(50, 62), 92, const [0xFF52261A, 0xFF1C0C0A, 0xFF060304], const [0, 0.45, 1]);
    _bloom(c, 82, 60, 44, 0xD04A10, 0.45);
    _particles(c, 81, 16, ember, 52, 46, 42, rise: 22);

    // bone-white hood behind the helm
    final hood = Path()
      ..moveTo(17, 86)
      ..cubicTo(15, 56, 24, 21, 50, 15)
      ..cubicTo(76, 21, 85, 56, 83, 86)
      ..close();
    _ink(c, hood, 0.8);
    _rad(c, hood, const Offset(38, 28), 62, const [0xFFEDE4D0, 0xFFA89C84, 0xFF3E3428], const [0, 0.45, 1]);
    for (final x in const [26.0, 34.0, 66.0, 74.0]) {
      final o = x < 50 ? -1.0 : 1.0;
      _line(c, Path()..moveTo(x, 36)..quadraticBezierTo(x + o * 3, 60, x + o * 5, 86), 0x603A3020, 1.4, 0.9);
      _line(c, Path()..moveTo(x + 1.2, 38)..quadraticBezierTo(x + 1.2 + o * 3, 60, x + 1.2 + o * 5, 86), 0x40FFF4E0, 0.6);
    }
    _shadeIn(c, hood, 0, 3, 0xB0201810, 8, 3.5);
    _rim(c, hood, 1.6, 0.8, 0xFFFF9A4A, 1.4);

    // flail: chain from the raised fist (off frame) down to the spiked ball
    _chain(c, const Offset(101, 4), const Offset(91, 26), const Offset(84, 47), 9, 2.1, 0);
    const bx = 83.0, by = 57.0, br = 8.0;
    _bloom(c, bx, by, 28, 0xFF5A1A, 0.55);
    for (var k = 0; k < 10; k++) {
      final a = k / 10 * 2 * _pi + 0.2;
      final ca = math.cos(a), sa = math.sin(a);
      final sp = Path()
        ..moveTo(bx + math.cos(a - 0.3) * br * 0.9, by + math.sin(a - 0.3) * br * 0.9)
        ..lineTo(bx + ca * (br + 5.5), by + sa * (br + 5.5))
        ..lineTo(bx + math.cos(a + 0.3) * br * 0.9, by + math.sin(a + 0.3) * br * 0.9)
        ..close();
      _ink(c, sp, 0.45);
      _lin(c, sp, Offset(bx, by), Offset(bx + ca * (br + 5.5), by + sa * (br + 5.5)), const [0xFF2E3036, 0xFFC8CED8]);
    }
    final ball = Bk.circle(bx, by, br);
    _ink(c, ball, 0.8);
    _rad(c, ball, const Offset(bx - 3, by - 3), br * 1.6, const [0xFF8A8E98, 0xFF34363E, 0xFF0E0F12], const [0, 0.4, 1]);
    final cr = Path()
      ..moveTo(bx - 5, by + 1)
      ..lineTo(bx - 1.5, by + 2.6)
      ..lineTo(bx + 1, by - 1)
      ..lineTo(bx + 5, by + 1.6)
      ..moveTo(bx + 1, by - 1)
      ..lineTo(bx + 0.4, by - 5);
    _line(c, cr, 0xC0FF5A1A, 1.8, 1.0);
    _line(c, cr, 0xFFFFC080, 0.6);
    _rim(c, ball, -1.2, -1.2, 0xFFE0E6F0, 0.8);

    // iron gorget + layered bone pauldrons with spikes
    final sh = _shoulders(76);
    _ink(c, sh, 0.8);
    _lin(c, sh, const Offset(0, 74), const Offset(0, 100), const [0xFF4A4C54, 0xFF1A1B20, 0xFF0A0A0C]);
    for (final s in const [-1.0, 1.0]) {
      for (var k = 0; k < 2; k++) {
        final bx2 = 50 + s * (30 + k * 9.0), by2 = 76.0 + k * 2;
        final sp = Path()
          ..moveTo(bx2 - 2.6, by2 + 2)
          ..quadraticBezierTo(bx2 + s * 2, by2 - 8, bx2 + s * 7, by2 - 16 + k * 4)
          ..quadraticBezierTo(bx2 + s * 3, by2 - 5, bx2 + 2.6, by2 + 2)
          ..close();
        _ink(c, sp, 0.6);
        _lin(c, sp, Offset(bx2, by2), Offset(bx2 + s * 7, by2 - 16), const [0xFF8A7E68, 0xFFF8F0DE]);
      }
      for (var k = 2; k >= 0; k--) {
        final cx = 50 + s * (36 - k * 3.0), cy = 81 + k * 6.0;
        final pl = Bk.oval(cx, cy, 15 - k * 1.5, 7.5);
        _ink(c, pl, 0.7);
        _rad(c, pl, Offset(cx - s * 4, cy - 4), 18, const [0xFFF6EEDC, 0xFFB0A48A, 0xFF4A4030], const [0, 0.45, 1]);
        _line(c, Path()..addArc(Rect.fromCenter(center: Offset(cx, cy + 1.5), width: 24 - k * 3, height: 10), 0.3, 2.5),
            0x503A3020, 0.7);
        _rim(c, pl, s * 1.0, 1.2, 0xFFFF9A4A, 1.0);
      }
    }

    // iron mask helm
    final helm = Path()
      ..moveTo(32, 50)
      ..cubicTo(30, 28, 38, 13, 50, 12)
      ..cubicTo(62, 13, 70, 28, 68, 50)
      ..cubicTo(67, 60, 60, 69, 50, 71)
      ..cubicTo(40, 69, 33, 60, 32, 50)
      ..close();
    _fill(c, Bk.poly([48.4, 13.5, 50, 3, 51.6, 13.5]), 0xFF2E3036);
    _line(c, Path()..moveTo(50.4, 5)..lineTo(51, 13), 0x90C8CED8, 0.4);
    _ink(c, helm, 1.0);
    _rad(c, helm, const Offset(43, 24), 48, const [0xFFA8ACB6, 0xFF4A4C56, 0xFF16171B], const [0, 0.35, 1]);
    _rim(c, helm, 1.4, 1.2, 0xFFFF8A3A, 1.6, 1.0);
    _rim(c, helm, -1.2, -0.6, 0xFF8A94A8, 0.8);
    _line(c, Path()..moveTo(50, 13)..lineTo(50, 70), 0xFF0E0F12, 1.6);
    _line(c, Path()..moveTo(50.7, 14)..lineTo(50.7, 40), 0xFFE0E6F0, 0.5);
    final band = Path()
      ..moveTo(32.4, 32.6)
      ..quadraticBezierTo(50, 27.6, 67.6, 32.6)
      ..lineTo(68, 37.4)
      ..quadraticBezierTo(50, 32.4, 32, 37.4)
      ..close();
    _ink(c, band, 0.5);
    _lin(c, band, const Offset(0, 28.6), const Offset(0, 37.6), const [0xFFC8CED8, 0xFF4A4C54, 0xFF1A1B20]);
    for (var k = 0; k < 7; k++) {
      final x = 35.5 + k * 4.83;
      final y = 35.2 - math.sin((x - 32) / 36 * _pi) * 2.4;
      _fill(c, Bk.circle(x, y, 0.85), 0xFF0E0F12);
      _fill(c, Bk.circle(x - 0.25, y - 0.25, 0.45), 0xFFD8DEE8);
    }
    for (final s in const [-1.0, 1.0]) {
      final rec = Bk.poly([50 + s * 2.2, 46.4, 50 + s * 16.5, 40.4, 50 + s * 17, 45, 50 + s * 2.4, 48.8]);
      final slit = Bk.poly([50 + s * 3, 45.6, 50 + s * 15.5, 41.6, 50 + s * 16, 44, 50 + s * 3.2, 47.6]);
      _fill(c, rec, 0xFF050304);
      _bloom(c, 50 + s * 9.5, 44.5, 13, 0xFF6A1A, 0.9);
      _lin(c, slit, Offset(50 + s * 3, 0), Offset(50 + s * 16, 0), const [0xFFFFF0C0, 0xFFFF8A2A, 0xFFB83A10]);
      for (var i = 0; i < 3; i++) {
        for (var j = 0; j < 2; j++) {
          final hx = 50 + s * (7 + i * 2.8), hy = 55.5 + j * 2.8;
          _fill(c, Bk.circle(hx, hy, 0.75), 0xFF050304);
          _fill(c, Bk.circle(hx, hy + 0.2, 0.35), 0x90FF7A2A);
        }
      }
    }
    _line(c, Path()..moveTo(34.5, 61)..quadraticBezierTo(50, 68, 65.5, 61), 0xFF0E0F12, 0.9);
    _line(c, Path()..moveTo(36, 62.4)..quadraticBezierTo(50, 69.2, 64, 62.4), 0x70FF9A4A, 0.5);
    _bloom(c, 50, 74, 16, 0xFF5A1A, 0.35);

    // chain draped across the chest, ember-hot links
    _chain(c, const Offset(24, 86), const Offset(50, 106), const Offset(76, 86), 15, 2.2, ember);
    _particles(c, 83, 6, ember, 80, 62, 16, rise: 10);
  }

  // ================================================================== Rikko
  static void _rikko(Canvas c) {
    const cyan = 0x5CF0FF;
    _rad(c, _box(), const Offset(46, 44), 92, const [0xFF1E4C52, 0xFF0A1C20, 0xFF020608], const [0, 0.45, 1]);
    _bloom(c, 84, 50, 36, 0x2AB8D0, 0.45);
    // cog silhouette behind
    final cog = Path();
    for (var k = 0; k < 24; k++) {
      final a = k / 24 * 2 * _pi;
      final r = k.isEven ? 30.0 : 26.0;
      final x = 30 + math.cos(a) * r, y = 30 + math.sin(a) * r;
      k == 0 ? cog.moveTo(x, y) : cog.lineTo(x, y);
    }
    cog.close();
    _fill(c, Path.combine(PathOperation.difference, cog, Bk.circle(30, 30, 14)), 0x1A5CF0FF);

    // pressure tank (left, behind the shoulder) with hazard stripes + pipe
    final tank = Path()..addRRect(RRect.fromLTRBR(6, 44, 26, 96, const Radius.circular(9)));
    _ink(c, tank, 0.8);
    _lin(c, tank, const Offset(6, 0), const Offset(26, 0), const [0xFF6A7078, 0xFFD8DEE8, 0xFF3A3E46], const [0, 0.35, 1]);
    c.save();
    c.clipPath(Path()..addRect(const Rect.fromLTRB(6, 60, 26, 70)));
    c.clipPath(tank);
    _fill(c, Path()..addRect(const Rect.fromLTRB(0, 60, 30, 70)), 0xFFF0C020);
    for (var k = -2; k < 6; k++) {
      _fill(c, Bk.poly([k * 6.0, 70, k * 6.0 + 3, 70, k * 6.0 + 13, 60, k * 6.0 + 10, 60]), 0xFF141414);
    }
    c.restore();
    final cap = Path()..addRRect(RRect.fromLTRBR(11, 38, 21, 45, const Radius.circular(1.5)));
    _ink(c, cap, 0.5);
    _lin(c, cap, const Offset(11, 0), const Offset(21, 0), const [0xFFFFE08A, 0xFFB07A28]);
    _bloom(c, 16, 52, 6, cyan, 0.6);
    _fill(c, Bk.circle(16, 52, 2.2), 0xFF0A2A30);
    _fill(c, Bk.circle(16, 52, 1.2), 0xFF9CFFFF);
    final pipe = Path()
      ..moveTo(16, 38)
      ..cubicTo(16, 26, 30, 22, 36, 30);
    _line(c, pipe, 0xE0080408, 3.6);
    _line(c, pipe, 0xFFB07A28, 2.2);
    _line(c, pipe, 0x90FFE8A0, 0.6);

    // jacket: hazard yellow with black straps
    final sh = _shoulders(78);
    _ink(c, sh, 0.8);
    _lin(c, sh, const Offset(0, 76), const Offset(0, 100), const [0xFFFFD640, 0xFFC89418, 0xFF5A3A08]);
    for (final s in const [-1.0, 1.0]) {
      final st = Bk.poly([50 + s * 12, 77, 50 + s * 18, 77, 50 + s * 26, 102, 50 + s * 20, 102]);
      _ink(c, st, 0.4);
      _fill(c, st, 0xFF1A1A1E);
      _fill(c, Bk.circle(50 + s * 17.5, 88, 1.3), 0xFFD8DEE8);
    }
    _fill(c, Bk.poly([44, 76, 56, 76, 53, 84, 47, 84]), 0xFF2A1A10);
    _rim(c, sh, 1.6, -0.6, 0xFF9CFFFF, 1.0);

    // ears, neck, face (big head: small hero)
    for (final s in const [-1.0, 1.0]) {
      final ear = Bk.oval(50 + s * 19.5, 52, 4.2, 6);
      _skin(c, ear, Offset(50 + s * 18, 50), 7, const [0xFFF6C49A, 0xFFD08A60, 0xFF7A4028]);
      _fill(c, Bk.oval(50 + s * 19.8, 52.4, 1.8, 3.4), 0x60803020);
    }
    _fill(c, Bk.poly([44, 66, 56, 66, 57, 78, 43, 78]), 0xFFB87048);
    final face = Path()
      ..moveTo(31.5, 46)
      ..cubicTo(31, 60, 39, 70.5, 50, 71)
      ..cubicTo(61, 70.5, 69, 60, 68.5, 46)
      ..cubicTo(68, 34, 60, 30, 50, 30)
      ..cubicTo(40, 30, 32, 34, 31.5, 46)
      ..close();
    _skin(c, face, const Offset(42, 44), 30, const [0xFFFFD6B0, 0xFFE8A070, 0xFF8A4A2C], rim: 0xFF9CFFFF);
    // blush, freckles, soot
    _haze(c, 38.5, 59, 4.2, 2.6, 0x50FF5A4A, 1.6);
    _haze(c, 61.5, 59, 4.2, 2.6, 0x50FF5A4A, 1.6);
    final frk = ArtRng(9);
    for (var k = 0; k < 10; k++) {
      final s = k.isEven ? -1.0 : 1.0;
      _fill(c, Bk.circle(50 + s * (8 + frk.next() * 6), 56 + frk.next() * 3, 0.35), 0x90804028);
    }
    _haze(c, 63, 63, 3.2, 1.8, 0x50201410, 1.2);
    // nose: button with a highlight
    _fill(c, Bk.oval(50.4, 58.4, 3.2, 1.2), 0x40501808);
    final nose = Bk.oval(50, 56.6, 2.8, 2.3);
    _rad(c, nose, const Offset(49, 55.6), 3.6, const [0xFFFFD0A8, 0xFFE89468, 0xFFB86440]);
    _fill(c, Bk.oval(49, 55.6, 0.9, 0.6), 0xCCFFF0E0);
    // big grin
    final mouth = Path()
      ..moveTo(41, 61.4)
      ..quadraticBezierTo(50, 63, 59, 61.4)
      ..quadraticBezierTo(57.5, 68.6, 50, 69)
      ..quadraticBezierTo(42.5, 68.6, 41, 61.4)
      ..close();
    _ink(c, mouth, 0.5);
    _fill(c, mouth, 0xFF3A0C10);
    c.save();
    c.clipPath(mouth);
    _fill(c, Path()..addRect(const Rect.fromLTRB(40, 61, 60, 64.4)), 0xFFFFF8EC);
    _line(c, Path()..moveTo(46.6, 62)..lineTo(46.6, 64.4)..moveTo(53.4, 62)..lineTo(53.4, 64.4), 0x40806050, 0.35);
    _fill(c, Bk.oval(50, 69, 4.6, 2.6), 0xFFD8505A);
    c.restore();
    _line(c, Path()..moveTo(40.2, 60.6)..quadraticBezierTo(39.6, 62.2, 40.6, 63), 0x90703020, 0.5);
    _line(c, Path()..moveTo(59.8, 60.6)..quadraticBezierTo(60.4, 62.2, 59.4, 63), 0x90703020, 0.5);

    // leather cap with ear flaps
    final capP = Path()
      ..moveTo(30.5, 44)
      ..cubicTo(30, 28, 39, 20, 50, 20)
      ..cubicTo(61, 20, 70, 28, 69.5, 44)
      ..quadraticBezierTo(50, 37, 30.5, 44)
      ..close();
    _ink(c, capP, 0.8);
    _rad(c, capP, const Offset(42, 24), 30, const [0xFFA8744A, 0xFF6A4424, 0xFF2A160A], const [0, 0.45, 1]);
    _line(c, Path()..moveTo(50, 20.5)..quadraticBezierTo(49, 30, 50, 39.2), 0x702A160A, 0.9);
    for (final s in const [-1.0, 1.0]) {
      final flap = Path()
        ..moveTo(50 + s * 19.5, 41)
        ..quadraticBezierTo(50 + s * 22, 50, 50 + s * 20, 60)
        ..quadraticBezierTo(50 + s * 17, 61, 50 + s * 16, 58)
        ..quadraticBezierTo(50 + s * 17, 48, 50 + s * 16, 42)
        ..close();
      _ink(c, flap, 0.6);
      _lin(c, flap, Offset(50 + s * 16, 0), Offset(50 + s * 22, 0), const [0xFF8A5A32, 0xFF3A2010]);
    }
    _rim(c, capP, 1.4, -0.4, 0xFF9CFFFF, 1.0);
    // goggles: strap, brass rims, cyan lenses with the eyes behind
    _line(c, Path()..moveTo(31, 45)..quadraticBezierTo(50, 41, 69, 45), 0xFF1A0E06, 3.4);
    for (final s in const [-1.0, 1.0]) {
      final gx = 50 + s * 8.6;
      const gy = 46.5;
      final rim = Bk.circle(gx, gy, 8);
      _ink(c, rim, 0.8);
      _lin(c, rim, Offset(gx - 6, gy - 6), Offset(gx + 6, gy + 6), const [0xFFFFE8A0, 0xFFC08A30, 0xFF5A3A10]);
      for (var k = 0; k < 8; k++) {
        final a = k / 8 * 2 * _pi;
        _fill(c, Bk.circle(gx + math.cos(a) * 6.9, gy + math.sin(a) * 6.9, 0.45), 0xFF5A3A10);
      }
      final lens = Bk.circle(gx, gy, 5.6);
      _rad(c, lens, Offset(gx - 1.5, gy - 1.5), 7, const [0xFFD8FFFF, 0xFF5AD8E8, 0xFF0A4A5A]);
      // magnified eye behind the glass
      _fill(c, Bk.oval(gx + s * 0.4, gy + 0.6, 3.6, 3.2), 0xE0F8FFFF);
      _fill(c, Bk.circle(gx + 0.6, gy + 0.9, 2.2), 0xFF2A5A30);
      _fill(c, Bk.circle(gx + 0.6, gy + 0.9, 1.2), 0xFF050808);
      _fill(c, Bk.circle(gx - 0.2, gy, 0.6), 0xFFFFFFFF);
      _line(c, Path()..moveTo(gx - 3.6, gy - 1.6)..quadraticBezierTo(gx, gy - 3.8, gx + 3.6, gy - 1.6), 0xA0602818, 0.6);
      _bloom(c, gx, gy, 10, cyan, 0.35);
      _line(c, Path()..addArc(Rect.fromCircle(center: Offset(gx, gy), radius: 4.4), 3.6, 1.2), 0xCCFFFFFF, 0.8);
    }
    _fill(c, Bk.poly([47.6, 45, 52.4, 45, 52, 48, 48, 48]), 0xFFB07A28);

    // repeating launcher (right): barrel, drum, cyan coil
    c.save();
    c.translate(80, 74);
    c.rotate(-0.95);
    final barrel = Path()..addRRect(RRect.fromLTRBR(-10, -4, 22, 4, const Radius.circular(2)));
    _ink(c, barrel, 0.7);
    _lin(c, barrel, const Offset(0, -4), const Offset(0, 4), const [0xFF8A8E98, 0xFF3A3C44, 0xFF141518]);
    final muzzle = Path()..addRRect(RRect.fromLTRBR(20, -5, 25, 5, const Radius.circular(1)));
    _ink(c, muzzle, 0.5);
    _lin(c, muzzle, const Offset(0, -5), const Offset(0, 5), const [0xFFFFE08A, 0xFFB07A28]);
    for (var k = 0; k < 6; k++) {
      final x = 2.0 + k * 2.6;
      _line(c, Path()..moveTo(x, -4.2)..quadraticBezierTo(x + 1.3, 0, x, 4.2), 0xFF5CF0FF, 0.9);
    }
    _bloom(c, 9, 0, 16, cyan, 0.7);
    final drum = Bk.circle(-4, 6, 6.5);
    _ink(c, drum, 0.7);
    _rad(c, drum, const Offset(-6, 4), 8, const [0xFFFFE08A, 0xFFC08A30, 0xFF4A2A08]);
    _line(c, Bk.circle(-4, 6, 3.6), 0xFF4A2A08, 0.6);
    for (var k = 0; k < 6; k++) {
      final a = k / 6 * 2 * _pi;
      _fill(c, Bk.circle(-4 + math.cos(a) * 3.6, 6 + math.sin(a) * 3.6, 0.9), 0xFF141518);
    }
    c.restore();
    _particles(c, 91, 10, cyan, 76, 60, 20, rise: 10);
  }

  // ================================================================== Vhar
  static void _vhar(Canvas c) {
    const blood = 0xFF3A2A;
    _rad(c, _box(), const Offset(50, 46), 92, const [0xFF6A161A, 0xFF240608, 0xFF070102], const [0, 0.45, 1]);
    _bloom(c, 50, 58, 52, 0xA01410, 0.4);
    _particles(c, 101, 14, blood, 50, 50, 44, rise: 18);

    // crossed bearded axes behind the back
    for (final s in const [-1.0, 1.0]) {
      c.save();
      c.translate(50, 70);
      c.rotate(s * 0.62);
      final h = Path()..addRRect(RRect.fromLTRBR(-1.9, -62, 1.9, 40, const Radius.circular(1.2)));
      _ink(c, h, 0.6);
      _lin(c, h, const Offset(-1.9, 0), const Offset(1.9, 0), const [0xFF9A6A3E, 0xFF4A2A14, 0xFF1E1008]);
      for (var k = 0; k < 6; k++) {
        _line(c, Path()..moveTo(-2, -34 + k * 2.2)..lineTo(2, -32.6 + k * 2.2), 0xFF2A1A10, 0.7);
      }
      c.translate(0, -53);
      c.scale(s, 1);
      final blade = Path()
        ..moveTo(1.6, -7)
        ..quadraticBezierTo(9, -10, 17, -13)
        ..quadraticBezierTo(14, 0, 18, 16)
        ..quadraticBezierTo(10, 13, 6, 20)
        ..quadraticBezierTo(4, 8, 1.6, 4)
        ..close();
      _ink(c, blade, 0.8);
      _lin(c, blade, const Offset(0, -10), const Offset(18, 14), const [0xFFE8EEF6, 0xFF9AA4B2, 0xFF3A404A],
          const [0, 0.45, 1]);
      _line(c, Path()..moveTo(13, -9)..quadraticBezierTo(10.6, 0, 13.6, 12), 0x603A404A, 0.7);
      _line(c, Path()..moveTo(16.2, -11.6)..quadraticBezierTo(13, 0, 17, 14.6), 0xFFFFFFFF, 0.7);
      _line(c, Path()..moveTo(5.6, -3)..lineTo(8.6, 2)..lineTo(5.6, 6), 0xC0FF3A2A, 1.2, 0.6);
      c.restore();
    }

    // white mane, back clumps radiating from the crown
    const mr = [0xFF5A5A64, 0xFFC0C0C8, 0xFFFFFFFF];
    const mh = 0xFFFFFFFF;
    final vr = ArtRng(57);
    for (var k = 0; k < 13; k++) {
      final a = _pi * (1.0 + k * 0.083) + vr.signed() * 0.12;
      final ca = math.cos(a), sa = math.sin(a);
      final r1 = 24.0 + vr.next() * 14;
      final sweep = 4 + vr.next() * 5; // wind sweeps the locks to the right
      final wd = 6.0 + vr.next() * 5;
      _clump(c, Offset(50 + ca * 7, 38 + sa * 7), Offset(50 + ca * r1 * 0.4 + sweep * 0.3, 38 + sa * r1 * 0.45),
          Offset(50 + ca * r1 * 0.75 + sweep * 0.8, 38 + sa * r1 * 0.7), Offset(50 + ca * r1 + sweep, 38 + sa * r1 * 0.85 + 2),
          wd, mr, mh,
          rim: ca > 0.1 ? 0xFFFF5A3A : 0, rimDx: 1.2, band: 0.25 + vr.next() * 0.3, gap: 0xFF3A3A44);
    }
    for (final s in const [-1.0, 1.0]) {
      _clump(c, Offset(50 + s * 12, 36), Offset(50 + s * 19, 48), Offset(50 + s * 22, 62), Offset(50 + s * 26, 80), 10, mr,
          mh, rim: s > 0 ? 0xFFFF5A3A : 0, band: 0.42, gap: 0xFF3A3A44);
    }

    // bare chest + shoulders, wolf pelt over them
    const sk = [0xFF3A3236, 0xFF6E6466, 0xFFC8C0B8, 0xFFE8E2DA, 0xFFFFFAF2];
    final sh = _shoulders(74);
    _ink(c, sh, 0.8);
    _rad(c, sh, const Offset(42, 80), 40, const [0xFFE8E2DA, 0xFFB0A8A0, 0xFF4A4244], const [0, 0.5, 1]);
    _line(c, Path()..moveTo(50, 86)..lineTo(50, 104), 0x604A4244, 1.0, 0.8);
    _line(c, Path()..moveTo(38, 84)..quadraticBezierTo(44, 88.6, 49, 86.4), 0x604A4244, 1.0, 0.8);
    _line(c, Path()..moveTo(62, 84)..quadraticBezierTo(56, 88.6, 51, 86.4), 0x804A4244, 1.0, 0.8);
    for (var k = 0; k < 3; k++) {
      final x = 39.0 + k * 3.8;
      final p = Path()
        ..moveTo(x, 80 + k * 0.6)
        ..quadraticBezierTo(x + 2, 88, x + 5, 98);
      _line(c, p, 0x80FF2A1A, 2.4, 1.4);
      _line(c, p, 0xFFD0201A, 1.1);
    }
    _fill(c, Bk.poly([41, 60, 59, 60, 62, 76, 38, 76]), sk[1]);
    _rim(c, Bk.poly([41, 60, 59, 60, 62, 76, 38, 76]), 1.2, 0, 0xFFFF6A4A, 0.8);
    const fr = [0xFF2A2420, 0xFF6A5E54, 0xFFB0A498];
    final pr = ArtRng(61);
    for (final s in const [-1.0, 1.0]) {
      for (var k = 0; k < 9; k++) {
        final x0 = 50 + s * (12 + k * 4.4 + pr.signed() * 1.5), y0 = 71.0 + k * 1.2 + pr.signed() * 1.5;
        final l = 12 + pr.next() * 12, bend = pr.signed() * 4;
        _clump(c, Offset(x0, y0), Offset(x0 + s * 2 + bend * 0.3, y0 + l * 0.3), Offset(x0 + s * 4 + bend, y0 + l * 0.65),
            Offset(x0 + s * (3 + pr.next() * 4) + bend * 0.5, y0 + l), 5.5 + pr.next() * 4.5, fr, 0xFFE8DCCC,
            rim: s > 0 ? 0xFFFF6A4A : 0, band: 0.25 + pr.next() * 0.3, gap: 0xFF14100E);
      }
    }
    // wolf head on the left shoulder
    final wolf = Path()
      ..moveTo(4, 84)
      ..quadraticBezierTo(3, 70, 13, 64)
      ..lineTo(12, 55)
      ..lineTo(18.6, 61.4)
      ..quadraticBezierTo(26, 61, 31, 67)
      ..lineTo(35, 73)
      ..quadraticBezierTo(29, 76, 25, 76)
      ..quadraticBezierTo(16, 82, 4, 84)
      ..close();
    _ink(c, wolf, 0.8);
    _rad(c, wolf, const Offset(16, 66), 22, const [0xFFC8BCB0, 0xFF6A5E54, 0xFF241E1C], const [0, 0.5, 1]);
    _fill(c, Bk.oval(33.6, 72.6, 1.6, 1.1), 0xFF141010);
    _bloom(c, 21.4, 67.2, 5, blood, 0.7);
    final we = Path()
      ..moveTo(18.8, 67.6)
      ..quadraticBezierTo(21.4, 65.8, 24, 67.2)
      ..quadraticBezierTo(21.4, 68.6, 18.8, 67.6)
      ..close();
    _fill(c, we, 0xFFFF7A4A);
    for (var k = 0; k < 3; k++) {
      _fill(c, Bk.poly([26.4 + k * 2.4, 75.8, 27.4 + k * 2.4, 78.6, 28.4 + k * 2.4, 75.6]), 0xFFF4ECDC);
    }
    _line(c, Path()..moveTo(13, 64)..quadraticBezierTo(20, 62, 28, 66), 0x50FFFFFF, 0.6);

    // face: angular, three-quarter turn toward the key light
    final face = Path()
      ..moveTo(37.2, 38)
      ..cubicTo(36.4, 48, 38, 57, 41.6, 64.4)
      ..lineTo(46.6, 68.6)
      ..quadraticBezierTo(50.5, 69.6, 54.4, 68.4)
      ..lineTo(59, 64.4)
      ..cubicTo(62.4, 57, 63.6, 48, 62.8, 38)
      ..cubicTo(58, 31, 42, 31, 37.2, 38)
      ..close();
    final fshadow = Path()
      ..moveTo(57.6, 36)
      ..cubicTo(60.4, 44, 60.2, 52, 57, 58)
      ..lineTo(52.4, 67.8)
      ..lineTo(66, 70)
      ..lineTo(66, 34)
      ..close();
    _faceSkin(c, face, sk,
        shadow: fshadow,
        light: const Offset(43, 46),
        lightR: 13,
        terminator: 0xFFB04A3A,
        blush: const [Offset(42.6, 53)],
        blushCol: 0xFFB05A50,
        ink: 0xE0180C0E);
    _rim(c, face, 2.0, 0.4, 0xFFFF5A3A, 1.6, 0.8);
    _line(c, Path()..moveTo(40, 51.6)..quadraticBezierTo(42.4, 55.4, 45.6, 56), 0x506E6466, 1.0, 0.7);
    // stubble shadow on the jaw
    c.save();
    c.clipPath(face);
    _haze(c, 50, 64.6, 10, 4.6, 0x40302A2E, 1.6);
    final st = ArtRng(19);
    for (var k = 0; k < 40; k++) {
      final x = 40 + st.next() * 20, y = 58 + st.next() * 11;
      _fill(c, Bk.circle(x, y, 0.16), 0x605A5258);
    }
    c.restore();
    _line(c, Path()..moveTo(60, 51.6)..quadraticBezierTo(57.6, 55.4, 54.4, 56), 0x706E6466, 1.0, 0.7);
    // blood war paint across the eyes, with drips
    final paint = Path()
      ..moveTo(36.8, 43.6)
      ..lineTo(63.2, 42.4)
      ..lineTo(63, 48.2)
      ..lineTo(57.4, 48.8)
      ..lineTo(56.6, 53.4)
      ..lineTo(55.6, 49)
      ..lineTo(45, 49.6)
      ..lineTo(44.2, 52.4)
      ..lineTo(43.4, 49.6)
      ..lineTo(37, 49.4)
      ..close();
    c.save();
    c.clipPath(face);
    _fill(c, paint, 0xC0A0101A);
    c.restore();
    for (final e in const [
      [43.4, 46.2, -1.0, 5.8, 2.6],
      [55.6, 46.0, 1.0, 7.0, 2.9]
    ]) {
      _eyeV4(c, e[0], e[1], e[2], e[3],
          h: e[4], tilt: 0.9, look: -0.5, irisRim: 0xFF5A0A08, iris: 0xFFE8281C, irisLow: 0xFFFF9A6A, glow: blood,
          lid: 0xFF140808, shade: 0xFF4A2A2A, sclera: 0xFFE0D4CC, lashes: false);
    }
    _line(c, Path()..moveTo(46.4, 45.2)..lineTo(38.6, 42.6), 0x604A3A3A, 1.4, 0.6);
    _line(c, Path()..moveTo(51.8, 45)..lineTo(60.4, 42.4), 0x804A3A3A, 1.4, 0.6);
    _browV4(c, 46.6, 43.8, 38.4, 41.2, 0.2, 0xFF8A8A96, t0: 2.2, t1: 0.6);
    _browV4(c, 51.6, 43.6, 60.6, 40.8, 0.2, 0xFF6E6E7A, t0: 2.4, t1: 0.6);
    _browV4(c, 46.2, 43.4, 39, 41, 0.2, 0xFFE0E0E8, t0: 0.7, t1: 0.2);
    _noseV4(c, 49.2, 46.8, 55.8, sk);
    _mouthV4(c, 49.8, 61.2, 7.8, sk, upper: 0xFF6A4646, lower: 0xFF8A6060, liftL: -0.5, liftR: -0.8);
    _line(c, Path()..moveTo(57.8, 39.6)..lineTo(55.2, 53.4), 0xB0F4E4DC, 0.5);
    _line(c, Path()..moveTo(58.3, 39.8)..lineTo(55.7, 53.6), 0x806A3A3A, 0.35);
    // braided beard
    _clump(c, const Offset(45.6, 62.6), const Offset(46.6, 68), const Offset(48.4, 74), const Offset(49.6, 84), 5.4, mr, mh,
        band: 0.5, gap: 0xFF3A3A44);
    _clump(c, const Offset(54.4, 62.6), const Offset(53.4, 68), const Offset(51.6, 74), const Offset(50.4, 84), 5.4, mr, mh,
        rim: 0xFFFF5A3A, band: 0.4, gap: 0xFF3A3A44);
    final ring = Path()..addRRect(RRect.fromLTRBR(47.6, 75.6, 52.4, 78.4, const Radius.circular(0.8)));
    _ink(c, ring, 0.4);
    _lin(c, ring, const Offset(47.6, 0), const Offset(52.4, 0), const [0xFF8A4A1A, 0xFFE8A858, 0xFF6A3410]);
    // wild front locks
    for (final l in const [
      [45.0, 31.0, 41.0, 36.0, 39.6, 43.0, 4.6],
      [51.0, 30.5, 52.6, 35.0, 53.4, 40.6, 4.2],
      [57.0, 31.5, 60.0, 36.0, 62.4, 42.0, 4.4],
      [41.0, 32.0, 37.6, 37.0, 36.4, 46.0, 4.0]
    ]) {
      _clump(c, Offset(l[0], l[1]), Offset((l[0] + l[2]) / 2, l[1] + 1), Offset(l[2], l[3]), Offset(l[4], l[5]), l[6], mr, mh,
          rim: l[0] > 55 ? 0xFFFF5A3A : 0, band: 0.3, gap: 0xFF3A3A44);
    }
    _particles(c, 103, 6, blood, 50, 86, 26, rise: 10);
  }

  // ================================================================== Nyx
  static void _nyx(Canvas c) {
    const vd = 0x8C9CFF;
    _rad(c, _box(), const Offset(50, 38), 92, const [0xFF2C3880, 0xFF0E1238, 0xFF03040E], const [0, 0.45, 1]);
    final rng = ArtRng(111);
    for (var k = 0; k < 70; k++) {
      final x = rng.next() * 100, y = rng.next() * 100, r = 0.15 + rng.next() * 0.45;
      _fill(c, Bk.circle(x, y, r), withA(0xFFDCE4FF, 0.25 + rng.next() * 0.6));
    }
    _bloom(c, 50, 40, 56, 0x3A4AC0, 0.45);
    final halo = Path.combine(PathOperation.difference, Bk.circle(50, 40, 37), Bk.circle(57, 33, 35));
    _fill(c, halo, 0x38E8C870);
    _line(c, Bk.circle(50, 40, 37), 0x22E8C870, 0.5);

    // robe shoulders with a starfield
    final sh = _shoulders(72);
    _ink(c, sh, 0.8);
    _lin(c, sh, const Offset(0, 70), const Offset(0, 100), const [0xFF33409A, 0xFF161C50, 0xFF070A1E]);
    c.save();
    c.clipPath(sh);
    for (var k = 0; k < 40; k++) {
      final x = rng.next() * 100, y = 72 + rng.next() * 30;
      _fill(c, Bk.circle(x, y, 0.2 + rng.next() * 0.4), withA(0xFFE8ECFF, 0.4 + rng.next() * 0.5));
    }
    c.restore();
    _rim(c, sh, 0, -1.2, 0xFF9AA8FF, 1.0);

    // pointed starfield hood
    final hood = Path()
      ..moveTo(21, 84)
      ..cubicTo(19, 54, 28, 26, 45, 12)
      ..quadraticBezierTo(50, 6, 56, 2)
      ..cubicTo(57, 12, 72, 28, 78, 52)
      ..cubicTo(80, 64, 80, 74, 79, 84)
      ..close();
    _ink(c, hood, 0.9);
    _rad(c, hood, const Offset(40, 26), 60, const [0xFF4A5AC8, 0xFF1E2668, 0xFF080B26], const [0, 0.45, 1]);
    c.save();
    c.clipPath(hood);
    for (var k = 0; k < 50; k++) {
      final x = 20 + rng.next() * 60, y = 4 + rng.next() * 80;
      final r = 0.2 + rng.next() * 0.5;
      _fill(c, Bk.circle(x, y, r), withA(0xFFE8ECFF, 0.35 + rng.next() * 0.6));
      if (k % 9 == 0) _bloom(c, x, y, 4, 0xB8C4FF, 0.5);
    }
    _line(c, Path()..moveTo(34, 30)..quadraticBezierTo(30, 56, 32, 82), 0x50060818, 2.2, 1.2);
    _line(c, Path()..moveTo(66, 30)..quadraticBezierTo(70, 56, 68, 82), 0x50060818, 2.2, 1.2);
    c.restore();
    _rim(c, hood, -1.4, -0.4, 0xFFB8C4FF, 1.2);
    _rim(c, hood, 1.4, 0, 0xFFE8C870, 0.8);
    // opening + gold trim
    final open = Path()
      ..moveTo(50, 22)
      ..cubicTo(62, 22, 68, 36, 67, 50)
      ..cubicTo(66, 64, 58, 74, 50, 76)
      ..cubicTo(42, 74, 34, 64, 33, 50)
      ..cubicTo(32, 36, 38, 22, 50, 22)
      ..close();
    _fill(c, open, 0xFF04050E);
    _line(c, open, 0xE0080408, 2.6);
    _line(c, open, 0xFFC89A40, 1.4);
    _line(c, open, 0x90FFF0B0, 0.5);
    // porcelain mask, sculpted planes, tilted a little toward the light
    c.save();
    c.translate(50, 70);
    c.rotate(-0.07);
    c.translate(-50, -70);
    final mask = Path()
      ..moveTo(50.6, 27.5)
      ..cubicTo(59.4, 27.5, 63.6, 37, 63.1, 48)
      ..cubicTo(62.6, 60, 56.4, 69, 50.4, 70)
      ..cubicTo(44.2, 69, 37.6, 60, 37.2, 48)
      ..cubicTo(36.8, 37, 41.4, 27.5, 50.6, 27.5)
      ..close();
    final wk0 = _wk;
    _wk = 0.3;
    _rad(c, mask, const Offset(55, 38), 30, const [0xFFFFFFFF, 0xFFDDE2F6, 0xFF8E96CC], const [0, 0.55, 1]);
    c.save();
    c.clipPath(mask);
    // brow band (carved ridge), cheek planes, nose bridge, under-lip shadow
    final brow = Path()
      ..moveTo(36, 39.6)
      ..quadraticBezierTo(44, 36.4, 50.6, 40.2)
      ..quadraticBezierTo(57, 36.4, 65, 39.2)
      ..lineTo(65, 42.6)
      ..quadraticBezierTo(57, 40.4, 50.6, 43.6)
      ..quadraticBezierTo(44, 40.4, 36, 43)
      ..close();
    _f
      ..shader = null
      ..color = Color(withA(0xFF8E96CC, 0.7))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.9);
    c.drawPath(brow, _f);
    _f
      ..color = Color(withA(0xFFB9C0E8, 0.9))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8);
    c.drawPath(Bk.poly([37.6, 50, 45, 51.4, 44.6, 58.4, 40.4, 59.4]), _f);
    _f
      ..color = Color(withA(0xFF8E96CC, 0.5))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
    c.drawPath(Bk.poly([37, 60, 44.6, 60.6, 48, 69, 40, 68]), _f);
    _f
      ..color = Color(withA(0xFFF4F6FF, 0.8))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8);
    c.drawPath(Bk.poly([55.4, 51.4, 61.6, 50, 60.2, 58.6, 55.8, 58]), _f);
    _f.maskFilter = null;
    _line(c, Path()..moveTo(37.4, 37.8)..quadraticBezierTo(44, 34.8, 50.6, 38.4), 0x99FFFFFF, 0.5, 0.3);
    _line(c, Path()..moveTo(50.6, 38.4)..quadraticBezierTo(57, 34.8, 63.6, 37.4), 0xDDFFFFFF, 0.6, 0.3);
    _line(c, Path()..moveTo(49.4, 45)..quadraticBezierTo(48.6, 51, 48.8, 55.6), withA(0xFF8E96CC, 0.9), 1.3, 0.8);
    _line(c, Path()..moveTo(51, 43.6)..quadraticBezierTo(51.4, 50, 51.2, 55.2), 0xFFFFFFFF, 1.0, 0.35);
    _haze(c, 50.4, 57.2, 2.4, 0.8, withA(0xFF6A72AA, 0.7), 0.6);
    _haze(c, 50.4, 64, 2.8, 0.9, withA(0xFF6A72AA, 0.75), 0.7);
    c.restore();
    _rim(c, mask, -1.0, 0.4, 0xFFC8D0FF, 0.8);
    _rim(c, mask, 1.3, -0.2, 0xFFFFE7A0, 1.0, 0.5);
    _wk = wk0;
    // carved almond slits: dark recess, glow deep inside, lit lower bevel
    for (final s in const [-1.0, 1.0]) {
      final ex = 50.5 + s * 6.4, ey = 46.2 - (s > 0 ? 0.3 : 0);
      final w = s < 0 ? 3.4 : 3.9;
      final eye = Path()
        ..moveTo(ex - s * w, ey + 0.9)
        ..quadraticBezierTo(ex - s * 0.4, ey - 2.8, ex + s * w, ey - 0.6)
        ..quadraticBezierTo(ex + s * 0.4, ey + 2.2, ex - s * w, ey + 0.9)
        ..close();
      _fill(c, eye, 0xFF141A44);
      c.save();
      c.clipPath(eye);
      _bloom(c, ex, ey + 0.4, 5, 0x7FA8FF, 0.9);
      _fill(c, Bk.oval(ex, ey + 0.2, 1.3, 0.8), 0xFF7FA8FF);
      _fill(c, Bk.circle(ex - 0.3, ey, 0.45), 0xFFF0F4FF);
      c.restore();
      _line(c, Path()..moveTo(ex - s * w, ey + 0.9)..quadraticBezierTo(ex + s * 0.4, ey + 2.2, ex + s * w, ey - 0.6),
          0xCCFFFFFF, 0.35);
      _line(c, Path()..moveTo(ex - s * w, ey + 0.6)..quadraticBezierTo(ex - s * 0.4, ey - 3.2, ex + s * w, ey - 0.9),
          0xAA1A2050, 0.6);
    }
    _bloom(c, 56.9, 45.9, 9, vd, 0.35);
    // gold kintsugi tear under the lit eye, painted tear under the other
    _line(c, Path()..moveTo(57.6, 48.6)..lineTo(58.6, 52.4)..lineTo(57.4, 56)..lineTo(58.2, 59.2), 0xFFD8A848, 0.55);
    _line(c, Path()..moveTo(57.6, 48.6)..lineTo(58.6, 52.4)..lineTo(57.4, 56), 0x88FFF0C0, 0.25);
    _fill(c, Bk.poly([43, 50.6, 44.6, 50.6, 43.8, 55]), 0xFF2A3478);
    // hairline crack across the forehead
    final cr = Path()
      ..moveTo(55.6, 28.2)
      ..lineTo(54.4, 31.6)
      ..lineTo(55.8, 34.4)
      ..lineTo(54.6, 37.4)
      ..moveTo(54.4, 31.6)
      ..lineTo(52.6, 32.6);
    _line(c, cr, 0xAA2A3060, 0.4);
    _line(c, cr.shift(const Offset(0.3, 0.2)), 0x66FFFFFF, 0.25);
    // closed serene lips
    _line(c, Path()..moveTo(47.6, 61.6)..quadraticBezierTo(50.6, 62.8, 53.6, 61.4), 0xFF5A5E92, 0.7);
    _line(c, Path()..moveTo(48.6, 62.9)..quadraticBezierTo(50.6, 63.6, 52.8, 62.8), 0x99FFFFFF, 0.35);
    c.restore();
    // crescent diadem
    final cres = Path.combine(PathOperation.difference, Bk.circle(50, 24, 6.4), Bk.circle(50, 20.6, 5.6));
    _bloom(c, 50, 27, 12, 0xFFD870, 0.5);
    _ink(c, cres, 0.5);
    _lin(c, cres, const Offset(44, 24), const Offset(56, 30), const [0xFFFFF0B0, 0xFFE8B84A, 0xFF8A5A18]);
    _bloom(c, 50, 30, 5, vd, 0.8);
    _fill(c, Bk.circle(50, 30, 1.3), 0xFFDCE4FF);
    // gold collar
    final collar = Bk.poly([33, 72.5, 50, 88, 67, 72.5, 63.6, 71.4, 50, 83.4, 36.4, 71.4]);
    _ink(c, collar, 0.5);
    _lin(c, collar, const Offset(0, 71), const Offset(0, 88), const [0xFFFFF0B0, 0xFFC89A40, 0xFF6A4A14]);
    _bloom(c, 50, 86, 6, vd, 0.7);
    _fill(c, Bk.circle(50, 86, 1.6), 0xFF0A0A24);
    _fill(c, Bk.circle(49.6, 85.6, 0.6), 0xFFDCE4FF);

    // two orbiting void spheres
    for (final o in const [
      [17.0, 70.0, 8.0, 0.4],
      [85.0, 60.0, 9.0, -0.5]
    ]) {
      final x = o[0], y = o[1], r = o[2];
      _bloom(c, x, y, r * 3.4, vd, 0.6);
      final sp = Bk.circle(x, y, r);
      _rad(c, sp, Offset(x + r * 0.25, y + r * 0.25), r * 1.15, const [0xFF020208, 0xFF0C0C2A, 0xFF4A56C0, 0xFFD0D8FF],
          const [0, 0.55, 0.86, 1]);
      c.save();
      c.clipPath(sp);
      _line(c, Path()..addArc(Rect.fromCircle(center: Offset(x - r * 0.2, y + r * 0.1), radius: r * 0.6), 0.4, 3.4),
          0x709CA8FF, 0.6);
      _fill(c, Bk.circle(x + r * 0.3, y - r * 0.2, 0.5), 0xFFFFFFFF);
      _fill(c, Bk.circle(x - r * 0.35, y + r * 0.3, 0.35), 0xCCFFFFFF);
      c.restore();
      c.save();
      c.translate(x, y);
      c.rotate(o[3]);
      _line(c, Bk.oval(0, 0, r * 1.7, r * 0.45), 0x90B8C4FF, 0.6);
      c.restore();
      _fill(c, Bk.oval(x - r * 0.35, y - r * 0.45, r * 0.3, r * 0.18), 0x90FFFFFF);
    }
    _particles(c, 113, 8, vd, 50, 60, 40, rise: 12);
  }

  static const double _pi = math.pi;
}
