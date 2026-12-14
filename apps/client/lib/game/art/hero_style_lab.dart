// v3 style lab: A/B test of the "punchy" hero look on Pyra (0) and Brann (4).
//  A = polished pure top-down (rotates with the aim, like the current rig).
//  B = tilted 3/4 camera (upright figure, flips left/right, weapon follows aim).
// Bold ink outline, 3-tone cel shading (baked), hero-colour rim, drop shadow
// copies, emissive accents and cheap ambient FX.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';
import 'cel_kit.dart';
import 'hero_art.dart' show HeroVisual;

class HeroStyleLab {
  static final Map<String, Sprite> _c = {};
  static Sprite _g(String k, Rect b, void Function(Canvas) f, {bool tilted = false}) {
    final s = _c[k];
    if (s != null) return s;
    if (tilted) {
      Cel.lx = -0.6;
      Cel.ly = -0.8;
    } else {
      Cel.lx = 0.45;
      Cel.ly = -0.89;
    }
    return _c[k] = Sprite.bake(b, f, res: 3);
  }

  static final Paint _p = Paint()..filterQuality = FilterQuality.low;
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

  static Paint _cur = _p;
  static Paint? _rim;
  static double _flashK = 0;
  // drop-shadow / rim offsets in the current local frame
  static double _dx = 0, _dy = 0, _rx = 0, _ry = 0;

  static Paint _rimPaint(int rgb) => _rims.putIfAbsent(
      rgb & 0xFFFFFF,
      () => Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(Color(0xE6000000 | (rgb & 0xFFFFFF)), BlendMode.srcIn));

  static const double _pi = math.pi;

  static double _ease(double x) => x <= 0 ? 0 : (x >= 1 ? 1 : x * x * (3 - 2 * x));

  /// Sprite at a local transform, with drop shadow and rim copies.
  static void _d(Canvas c, Sprite s, double x, double y,
      {double rot = 0, double sx = 1, double sy = 1, double ky = 0, bool rim = true, bool drop = true}) {
    c.save();
    c.translate(x, y);
    if (rot != 0) c.rotate(rot);
    if (sx != 1 || sy != 1) c.scale(sx, sy);
    if (ky != 0) c.skew(0, ky);
    if (drop || (rim && _rim != null)) {
      final cr = math.cos(rot), sr = math.sin(rot);
      if (drop) {
        final ox = (_dx * cr + _dy * sr) / sx, oy = (-_dx * sr + _dy * cr) / sy;
        c.translate(ox, oy);
        s.draw(c, _drop);
        c.translate(-ox, -oy);
      }
      if (rim && _rim != null) {
        final ox = (_rx * cr + _ry * sr) / sx, oy = (-_rx * sr + _ry * cr) / sy;
        c.translate(ox, oy);
        s.draw(c, _rim!);
        c.translate(-ox, -oy);
      }
    }
    s.draw(c, _cur);
    c.restore();
  }

  /// Live limb (sleeve) with ink, drop shadow and a lit edge.
  static void _limb(Canvas c, double x1, double y1, double ex, double ey, double x2, double y2, double w,
      int col) {
    _lp
      ..reset()
      ..moveTo(x1, y1)
      ..quadraticBezierTo(ex, ey, x2, y2);
    c.save();
    c.translate(_dx, _dy);
    _ls
      ..strokeWidth = w + 2.6
      ..color = const Color(0x6A05020C);
    c.drawPath(_lp, _ls);
    c.restore();
    _ls
      ..strokeWidth = w + 2.6
      ..color = const Color(kInk);
    c.drawPath(_lp, _ls);
    final k = _flashK;
    _ls
      ..strokeWidth = w
      ..color = Color(mixC(col, 0xFFFFF6EC, k));
    c.drawPath(_lp, _ls);
    _ls
      ..strokeWidth = w * 0.3
      ..color = Color(mixC(Cel.hi(col, 0.35), 0xFFFFF6EC, k));
    c.save();
    c.translate(-_dx * 0.35, -_dy * 0.35);
    c.drawPath(_lp, _ls);
    c.restore();
  }

  static void _setFrame(double rot, double wdx, double wdy, double wrx, double wry) {
    final cr = math.cos(rot), sr = math.sin(rot);
    _dx = wdx * cr + wdy * sr;
    _dy = -wdx * sr + wdy * cr;
    _rx = wrx * cr + wry * sr;
    _ry = -wrx * sr + wry * cr;
  }

  static void _tone(HeroVisual v) {
    final f = v.hitFlash.clamp(0.0, 1.0);
    _flashK = f * 0.85;
    _cur = f > 0.05 ? _flash[(f * 6).ceil().clamp(1, 6) - 1] : _p;
  }

  // =================================================================== A
  /// Option A: polished pure top-down (local +x = aim).
  static void paintA(Canvas canvas, double x, double y, HeroVisual v) {
    final c = canvas;
    final brann = v.heroIndex == 4;
    final glow = brann ? 0x3FE8FF : 0xFF7A1A;
    final t = v.time;
    Fx.glow(c, x, y, 44, glow, 0.13);
    if (v.ring != 0) _ringA(c, x, y, v.ring, brann ? 27 : 24);
    Fx.shadow(c, x + 4, y + 6, brann ? 30 : 26, brann ? 26 : 23, 0.95);
    _tone(v);
    final mv = v.moveAmount.clamp(0.0, 1.0);
    final rot = v.aim + math.sin(v.walkPhase) * 0.05 * mv;
    _setFrame(rot, 1.6, 2.2, -1.25, -1.0);
    _rim = _rimPaint(glow);
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    final sc = brann ? 1.12 : 1.0;
    c.scale(sc, sc * (1 + math.sin(t * 2.4) * 0.012));
    if (brann) {
      _brannA(c, v, t, mv);
    } else {
      _pyraA(c, v, t, mv);
    }
    c.restore();
    _rim = null;
    _cur = _p;
    _flashK = 0;
    if (brann) {
      _runeSparks(c, x, y, t);
    } else {
      _embers(c, x, y, t);
    }
  }

  static final Paint _ringP = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;

  static void _ringA(Canvas c, double x, double y, int ring, double r) {
    final col = ring == 1 ? 0xF0DCA8 : (ring == 2 ? 0x5E9EEA : 0xE2503E);
    _ringP
      ..strokeWidth = 4
      ..color = Color(0x16000000 | col);
    c.drawCircle(Offset(x, y), r, _ringP);
    _ringP
      ..strokeWidth = 1.2
      ..color = Color(0xB0000000 | col);
    c.drawCircle(Offset(x, y), r, _ringP);
  }

  // ------------------------------------------------------------- Pyra A
  static void _pyraA(Canvas c, HeroVisual v, double t, double mv) {
    final w = v.walkPhase;
    final ct = v.castTime;
    final thrust = ct < 0.4 ? math.sin(ct / 0.4 * _pi) : 0.0;
    final st = math.sin(w) * 4.5 * mv;
    _d(c, _bootA(), 3 + st, -5.5, rim: false);
    _d(c, _bootA(), 3 - st, 5.5, rim: false);
    // swallow-tail robe trails and waves
    final wave = math.sin(t * 2.1) * 0.07 + math.sin(w + 1) * 0.12 * mv;
    _d(c, _pyraTailA(), -3, 0, rot: math.sin(t * 1.3) * 0.04, sx: 1 + 0.2 * mv, ky: wave);
    _d(c, _pyraBodyA(), 0, 0);
    // staff in the right hand
    final hx = 12 + thrust * 7, hy = 10.0;
    _d(c, _pyraStaffA(), hx, hy, rot: -0.07 - thrust * 0.08);
    _limb(c, 1, 11, 5, 14, hx - 1.5, hy, 4.4, 0xFFA01E30);
    final fx = 13 + thrust * 9, fy = -8.5 + thrust * 3;
    _limb(c, 1, -11, 6, -13, fx - 1, fy, 4.4, 0xFFA01E30);
    _d(c, _handA(0xFFF0BE96), hx, hy, rim: false);
    _d(c, _handA(0xFFF0BE96), fx, fy, rim: false);
    // head: face, braids (trailing), hat
    _d(c, _pyraFaceA(), 0, 0, rim: false);
    final bl = math.sin(t * 1.9) * 0.07 + math.sin(w + 1.4) * 0.12 * mv;
    _d(c, _pyraBraidA(-1), -3, -7.5, rot: 0.16 + bl);
    _d(c, _pyraBraidA(1), -3, 7.5, rot: -0.16 + bl);
    _d(c, _pyraBrimA(), 0, 0);
    _d(c, _pyraCrownA(), 0, 0, rim: false);
    _d(c, _pyraTipA(), -4, 0, rot: math.sin(t * 1.5 + 0.7) * 0.13 + math.sin(w + 2) * 0.12 * mv, sx: 1.15, sy: 1.15);
    // emissives
    final pu = 0.5 + 0.5 * math.sin(t * 3.1);
    Fx.glow(c, 14.4, -3.1, 3.2, 0xFFB040, 0.9);
    Fx.glow(c, 14.4, 3.1, 3.2, 0xFFB040, 0.9);
    Fx.glow(c, 2.6, 0, 5 + pu * 2, 0xFF7A1A, 0.55);
    final gx = hx + 41 * math.cos(-0.07), gy = hy + 41 * math.sin(-0.07);
    Fx.glow(c, gx, gy, 13 + pu * 4 + thrust * 10, 0xFF6A10, 0.55 + thrust * 0.4);
    Fx.glow(c, gx, gy, 4.5, 0xFFE0A0, 0.8);
    final fl = 0.5 + 0.5 * math.sin(t * 13) * math.sin(t * 7.3);
    Fx.glow(c, fx + 3, fy, 8 + fl * 2 + thrust * 10, 0xFF7A1A, 0.6 + thrust * 0.4);
    Fx.glow(c, fx + 3, fy, 3.2 + thrust * 3, 0xFFE6B0, 0.9);
  }

  static Sprite _bootA() => _g('a_boot', const Rect.fromLTRB(-6, -5, 6, 5), (c) {
        Cel.part(c, Bk.oval(0, 0, 4.4, 3), 0xFF2C1A22, d: 1.6, h: 0.8);
      });

  static Sprite _handA(int col) => _g('a_hand$col', const Rect.fromLTRB(-5, -5, 5, 5), (c) {
        Cel.part(c, Bk.circle(0, 0, 2.8), col, ow: 1.1, d: 1.4, h: 0.8);
      });

  static Sprite _pyraTailA() => _g('pA_tail', const Rect.fromLTRB(-46, -19, 9, 19), (c) {
        const base = 0xFFB01F2E;
        final p = Path()
          ..moveTo(5, -10.5)
          ..quadraticBezierTo(-10, -16.5, -25, -14)
          ..lineTo(-41, -9.5)
          ..quadraticBezierTo(-31, -4.5, -28, 0)
          ..quadraticBezierTo(-31, 4.5, -41, 9.5)
          ..lineTo(-25, 14)
          ..quadraticBezierTo(-10, 16.5, 5, 10.5)
          ..close();
        Cel.part(c, p, base, d: 4.5, h: 2);
        // creases
        for (final s in const [-1.0, 1.0]) {
          Cel.stroke(c, Bk.curve([-2, s * 4.5, -14, s * 6.5, -27, s * 8.5]), Cel.sh(base, 0.6), 1.1);
        }
        // gold hem on the tails
        c.save();
        c.clipPath(p);
        c.clipRect(const Rect.fromLTRB(-50, -20, -20, 20));
        Cel.stroke(c, p, 0xFFF0B848, 3.6);
        Cel.stroke(c, p, 0xFF8A4A16, 0.7);
        c.restore();
        // ember embroidery
        for (var i = 0; i < 5; i++) {
          final xx = -8.0 - i * 4.2;
          Cel.emit(c, Bk.circle(xx, (i.isEven ? 1 : -1) * 2.2, 0.9), 0xFF8A2A, 1.4);
        }
      });

  static Sprite _pyraBodyA() => _g('pA_body', const Rect.fromLTRB(-15, -16, 14, 16), (c) {
        const base = 0xFF8E1A2A;
        final p = Bk.smooth([10, 0, 8, -10.5, 0, -13.5, -8, -11.5, -10.5, 0, -8, 11.5, 0, 13.5, 8, 10.5]);
        Cel.part(c, p, base, d: 3.5, h: 1.8);
        // gold epaulette trims
        for (final s in const [-1.0, 1.0]) {
          final a = Path()..addArc(Rect.fromCircle(center: const Offset(0, 0), radius: 11.2), s > 0 ? 0.55 : -2.15, 1.6);
          Cel.stroke(c, a, kInk, 3.2);
          Cel.stroke(c, a, 0xFFE8B048, 1.7);
        }
        // high mage collar behind the head
        final col = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 9.8), _pi * 0.58, _pi * 0.84);
        Cel.stroke(c, col, kInk, 5.4);
        Cel.stroke(c, col, 0xFF3A0E1C, 3.6);
        Cel.stroke(c, col, 0xFFE8B048, 1.0);
      });

  static Sprite _pyraStaffA() => _g('pA_staff', const Rect.fromLTRB(-26, -11, 52, 11), (c) {
        final sh = Path()..addRRect(RRect.fromLTRBR(-23, -1.8, 36, 1.8, const Radius.circular(1.8)));
        Cel.part(c, sh, 0xFF4E2C18, d: 1.6, h: 0.9);
        for (final bx in const [-18.0, 6.0, 31.0]) {
          Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.3, -2.5, bx + 1.3, 2.5)), 0xFFE8B048,
              ow: 0.9, d: 1, h: 0.7);
        }
        for (final s in const [-1.0, 1.0]) {
          final cl = Path()
            ..moveTo(32, s * 1.6)
            ..quadraticBezierTo(37, s * 9.5, 47, s * 6)
            ..quadraticBezierTo(41, s * 6.2, 38, s * 2.2)
            ..close();
          Cel.part(c, cl, 0xFFE8B048, ow: 1.0, d: 1.2, h: 0.7);
        }
        final gem = Path()
          ..moveTo(35.5, 0)
          ..lineTo(41, -5.2)
          ..lineTo(46.5, 0)
          ..lineTo(41, 5.2)
          ..close();
        Cel.part(c, gem, 0xFFFF5A12, d: 2.4, h: 1.4, shC: 0xFFB0200A, hiC: 0xFFFFC060);
        Cel.seg(c, 35.5, 0, 46.5, 0, 0x55FFE0A0, 0.6);
        Cel.spec(c, 39.6, -2, 1.5, 0.8, -0.7);
      });

  static Sprite _pyraFaceA() => _g('pA_face', const Rect.fromLTRB(2, -10, 20, 10), (c) {
        const skin = 0xFFF2C29A;
        Cel.part(c, Bk.oval(11, 0, 6.3, 6.6), skin, d: 2, h: 1);
        Cel.fill(c, Bk.oval(16.9, 0, 1.3, 1.1), Cel.sh(skin, 0.3));
        final fr = Path()
          ..moveTo(5, -6.9)
          ..quadraticBezierTo(12, -8.2, 15, -4.2)
          ..lineTo(12.6, -2.4)
          ..lineTo(14.2, 0)
          ..lineTo(12.6, 2.4)
          ..lineTo(15, 4.2)
          ..quadraticBezierTo(12, 8.2, 5, 6.9)
          ..close();
        Cel.part(c, fr, 0xFFD0602A, ow: 1.0, d: 1.6, h: 1);
      });

  static Sprite _pyraBraidA(int side) => _g('pA_braid$side', const Rect.fromLTRB(-30, -6, 4, 6), (c) {
        const hair = 0xFFD0622A;
        for (var i = 3; i >= 0; i--) {
          final xx = -2.0 - i * 5.2, r = 3.3 - i * 0.35;
          Cel.part(c, Bk.oval(xx, 0, r * 1.15, r), hair, ow: 1.0, d: 1.4, h: 0.8);
          Cel.stroke(c, Bk.curve([xx + r * 0.6, -r * 0.8, xx - r * 0.3, 0, xx + r * 0.6, r * 0.8]),
              Cel.sh(hair, 0.55), 0.6);
        }
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(-21.5, -2, -19, 2)), 0xFFE8B048, ow: 0.8, d: 0.8, h: 0.5);
        final tuft = Path()
          ..moveTo(-21.5, -2)
          ..quadraticBezierTo(-26, -2.6 * side, -28, 1.2 * side)
          ..quadraticBezierTo(-25, 1.6, -21.5, 2)
          ..close();
        Cel.part(c, tuft, hair, ow: 0.9, d: 1, h: 0.6);
      });

  static Sprite _pyraBrimA() => _g('pA_brim', const Rect.fromLTRB(-23, -22, 16, 22), (c) {
        const felt = 0xFF4E1A40;
        final pts = <double>[];
        for (var i = 0; i < 14; i++) {
          final a = i / 14 * 2 * _pi;
          final wob = 1 + 0.035 * math.sin(i * 2.7);
          pts
            ..add(-3 + math.cos(a) * 15 * wob)
            ..add(math.sin(a) * 17.6 * wob);
        }
        final b = Bk.smooth(pts);
        Cel.part(c, b, felt, d: 3.6, h: 1.8);
        Bk.ao(c, Bk.circle(-5, 0, 9.8), blur: 2.2, a: 0.6);
        Cel.stroke(c, Bk.curve([7, -12, 11.5, -4, 11.8, 2]), Cel.hi(felt, 0.5), 0.8);
      });

  static Sprite _pyraTipA() => _g('pA_tip', const Rect.fromLTRB(-26, -7, 3, 9), (c) {
        final tp = Path()
          ..moveTo(1, -5.4)
          ..quadraticBezierTo(-12, -4.6, -19, -1)
          ..quadraticBezierTo(-23.5, 1.6, -21, 4.8)
          ..quadraticBezierTo(-19, 2.2, -16, 2.6)
          ..quadraticBezierTo(-9, 5, 1, 5.4)
          ..close();
        Cel.part(c, tp, 0xFF5E2048, d: 2.4, h: 1.2);
        Cel.part(c, Bk.circle(-21.2, 5.6, 1.6), 0xFFE8B048, ow: 0.8, d: 0.8, h: 0.5);
      });

  static Sprite _pyraCrownA() => _g('pA_crown', const Rect.fromLTRB(-15, -11, 7, 11), (c) {
        Cel.part(c, Bk.circle(-5, 0, 8.4), 0xFF5E2048, d: 3, h: 1.6);
        final band = Path()..addArc(Rect.fromCircle(center: const Offset(-5, 0), radius: 7.3), -1.9, 3.8);
        Cel.stroke(c, band, kInk, 3.6);
        Cel.stroke(c, band, 0xFFE8B048, 2.0);
        Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: const Offset(-5, 0), radius: 7.3), -2.4, 1.3),
            0xFFFFF0B8, 0.8);
        Cel.part(c, Bk.oval(2.6, 0, 2.2, 2.5), 0xFFFF6A1A, ow: 0.9, d: 1, h: 0.6, hiC: 0xFFFFD080);
        Cel.spec(c, 2.2, -0.9, 0.7, 0.45);
      });

  // ------------------------------------------------------------- Brann A
  static double _hammerRot(double ct, double rest) {
    if (ct < 0.07) return rest + (1.5 - rest) * _ease(ct / 0.07);
    if (ct < 0.19) return 1.5 + (-0.85 - 1.5) * _ease((ct - 0.07) / 0.12);
    if (ct < 0.5) return -0.85 + (rest + 0.85) * _ease((ct - 0.19) / 0.31);
    return rest;
  }

  static void _brannA(Canvas c, HeroVisual v, double t, double mv) {
    final w = v.walkPhase;
    final st = math.sin(w) * 4.5 * mv;
    _d(c, _brannBootA(), 2 + st, -8, rim: false);
    _d(c, _brannBootA(), 2 - st, 8, rim: false);
    final wave = math.sin(t * 1.7) * 0.05 + math.sin(w + 1) * 0.08 * mv;
    _d(c, _brannCapeA(), -2, 0, sx: 1 + 0.15 * mv, ky: wave);
    _d(c, _brannBodyA(), 0, 0);
    // two-handed hammer
    final hr = _hammerRot(v.castTime, 0.22);
    const ox = 5.0, oy = 11.0;
    final ca = math.cos(hr), sa = math.sin(hr);
    final h1x = ox - 1 * ca, h1y = oy - 1 * sa;
    final h2x = ox + 9 * ca, h2y = oy + 9 * sa;
    _d(c, _hammerA(), ox, oy, rot: hr);
    _limb(c, 1, 18, 4, 18, h1x, h1y, 6.2, 0xFF6E4A2E);
    _limb(c, 1, -18, 12, -10, h2x, h2y, 6.2, 0xFF6E4A2E);
    _d(c, _handA(0xFF8E9CAE), h1x, h1y, rim: false, sx: 1.3, sy: 1.3);
    _d(c, _handA(0xFF8E9CAE), h2x, h2y, rim: false, sx: 1.3, sy: 1.3);
    _d(c, _brannPadA(), 0, -19);
    _d(c, _brannPadA(), 0, 19);
    _d(c, _brannBeardA(), 0, 0, rim: false);
    _d(c, _brannHelmA(), 0, 0);
    // emissives: eyes, pad runes, hammer rune
    final pu = 0.5 + 0.5 * math.sin(t * 2.7);
    Fx.glow(c, 11.6, -4.4, 3.2, 0x3FE8FF, 0.95);
    Fx.glow(c, 11.6, 4.4, 3.2, 0x3FE8FF, 0.95);
    Fx.glow(c, 0, -19, 7 + pu * 2, 0x3FE8FF, 0.35);
    Fx.glow(c, 0, 19, 7 + pu * 2, 0x3FE8FF, 0.35);
    Fx.glow(c, ox + 35 * ca, oy + 35 * sa, 13 + pu * 3, 0x3FE8FF, 0.45);
  }

  static Sprite _brannBootA() => _g('bA_boot', const Rect.fromLTRB(-7, -6, 7, 6), (c) {
        Cel.part(c, Bk.oval(0, 0, 5.4, 3.8), 0xFF4A2E1E, d: 1.8, h: 0.9);
        Cel.part(c, Bk.oval(3, 0, 2.4, 2.8), 0xFF8E9CAE, ow: 0.8, d: 1, h: 0.6);
      });

  static Sprite _brannCapeA() => _g('bA_cape', const Rect.fromLTRB(-40, -25, 7, 25), (c) {
        const cloth = 0xFF2A4C86;
        final p = Path()
          ..moveTo(4, -16)
          ..quadraticBezierTo(-6, -22.5, -20, -22.5)
          ..lineTo(-31, -19)
          ..quadraticBezierTo(-34, 0, -31, 19)
          ..lineTo(-20, 22.5)
          ..quadraticBezierTo(-6, 22.5, 4, 16)
          ..close();
        Cel.part(c, p, cloth, d: 4.5, h: 2.2);
        for (final s in const [-1.0, 1.0]) {
          Cel.stroke(c, Bk.curve([-4, s * 9, -16, s * 12, -28, s * 12]), Cel.sh(cloth, 0.6), 1.2);
        }
        c.save();
        c.clipPath(p);
        Cel.stroke(c, p, 0xFFE8B048, 2.4);
        c.restore();
        // fur hem
        for (var i = -5; i <= 5; i++) {
          final yy = i * 3.9;
          final xx = -30.5 + (i * i) * 0.03;
          final lf = Bk.leaf(xx, yy, _pi + (i.isEven ? 0.18 : -0.18), 6.5, 2.6);
          Cel.part(c, lf, 0xFFD8C6A0, ow: 0.9, d: 1.2, h: 0.7);
        }
      });

  static Sprite _brannBodyA() => _g('bA_body', const Rect.fromLTRB(-19, -22, 16, 22), (c) {
        const leather = 0xFF74462A;
        Cel.part(c, Bk.smooth([13, 0, 10, -15, 0, -19, -11, -16, -14, 0, -11, 16, 0, 19, 10, 15]), leather,
            d: 4, h: 2);
        final pl = Bk.oval(-2, 0, 8.5, 11.5);
        Cel.part(c, pl, 0xFF8E9CAE, d: 2.6, h: 1.4, hiC: 0xFFD8E2EC);
        Cel.stroke(c, Bk.oval(-2, 0, 7.2, 10.2), 0xFFE8B048, 1.2);
        Cel.emitLine(c, Bk.poly([-6, 0, 2, 0], close: false), 0x3FE8FF, 0.9);
        Cel.emitLine(c, Bk.poly([-1, -4, -4, 0, -1, 4], close: false), 0x3FE8FF, 0.9);
        // fur collar behind the head
        final col = Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 11.5), _pi * 0.55, _pi * 0.9);
        Cel.stroke(c, col, kInk, 7.8);
        Cel.stroke(c, col, 0xFFD8C6A0, 5.4);
        Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: const Offset(-1, 0), radius: 12.6), _pi * 0.6, _pi * 0.8),
            0xFF9E8A66, 1.2);
      });

  static Sprite _brannPadA() => _g('bA_pad', const Rect.fromLTRB(-15, -15, 15, 15), (c) {
        const steel = 0xFF95A4B6;
        Cel.part(c, Bk.circle(0, 0, 12), steel, d: 4.2, h: 2.4, hiC: 0xFFE6EEF6);
        final rim = Bk.circle(0, 0, 10.6);
        Cel.stroke(c, rim, kInk, 3.8);
        Cel.stroke(c, rim, 0xFFE8B048, 2.4);
        Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 10.6), -1.9, 1.4), 0xFFFFF0B0, 0.9);
        Cel.part(c, Bk.circle(0, 0, 6.6), lightC(steel, 0.08), ow: 0.9, d: 2, h: 1.2, hiC: 0xFFF0F6FA);
        Cel.emitLine(c, Bk.poly([-2.2, -3.5, -2.2, 3.5], close: false), 0x3FE8FF, 0.9);
        Cel.emitLine(c, Bk.poly([-2.2, -2.5, 2.4, 0, -2.2, 2.5], close: false), 0x3FE8FF, 0.9);
        for (var i = 0; i < 6; i++) {
          final a = i / 6 * 2 * _pi + 0.3;
          Cel.part(c, Bk.circle(math.cos(a) * 10.6, math.sin(a) * 10.6, 1.0), 0xFFFFE6A0, ow: 0.5, d: 0.6, h: 0.3);
        }
        Cel.spec(c, 3.4, -6.6, 2.6, 1.1, 0.5);
      });

  static Sprite _brannBeardA() => _g('bA_beard', const Rect.fromLTRB(3, -15, 36, 15), (c) {
        const hair = 0xFFC8622A;
        final bd = Path()
          ..moveTo(6, -9.5)
          ..quadraticBezierTo(18, -13, 24.5, -7.5)
          ..lineTo(28.5, -5)
          ..lineTo(25.5, -2.4)
          ..lineTo(28.5, 0)
          ..lineTo(25.5, 2.4)
          ..lineTo(28.5, 5)
          ..lineTo(24.5, 7.5)
          ..quadraticBezierTo(18, 13, 6, 9.5)
          ..close();
        Cel.part(c, bd, hair, d: 3, h: 1.6);
        for (final yy in const [-6.0, -3.0, 0.0, 3.0, 6.0]) {
          Cel.stroke(c, Bk.curve([9, yy * 1.1, 17, yy * 1.05, 24, yy * 0.8]), Cel.sh(hair, 0.55), 0.7);
        }
        for (final s in const [-1.0, 1.0]) {
          for (var i = 0; i < 3; i++) {
            Cel.part(c, Bk.oval(27.5 + i * 2.6, s * 4.2, 1.7, 1.5), hair, ow: 0.7, d: 0.8, h: 0.5);
          }
          Cel.part(c, Path()..addRect(Rect.fromLTRB(33.5, s * 4.2 - 1.8, 35.2, s * 4.2 + 1.8)), 0xFFE8B048,
              ow: 0.7, d: 0.6, h: 0.4);
          final mo = Path()
            ..moveTo(10, s * 1)
            ..quadraticBezierTo(15, s * 3, 16.5, s * 8.5)
            ..quadraticBezierTo(13, s * 6, 9.5, s * 4)
            ..close();
          Cel.part(c, mo, darkC(hair, 0.18), ow: 0.8, d: 1, h: 0.6);
        }
      });

  static Sprite _brannHelmA() => _g('bA_helm', const Rect.fromLTRB(-15, -29, 18, 29), (c) {
        for (final s in const [-1.0, 1.0]) {
          final hp = Path()
            ..moveTo(-2, s * 8)
            ..quadraticBezierTo(-1, s * 23, 9.5, s * 26)
            ..quadraticBezierTo(13, s * 26.5, 14.5, s * 23.5)
            ..quadraticBezierTo(6.5, s * 21.5, 4.5, s * 9)
            ..close();
          Cel.part(c, hp, 0xFFE6D4AE, d: 2.2, h: 1.2);
          for (final k in const [0.35, 0.6]) {
            final yy = s * (9 + 13 * k), xx = -1.5 + 8 * k * k;
            Cel.seg(c, xx - 2.4, yy, xx + 3.2, yy - s * 0.6, 0xFF8A7458, 0.9);
          }
        }
        const steel = 0xFF8E9CAE;
        final hm = Bk.circle(0, 0, 12.2);
        Cel.part(c, hm, steel, d: 4, h: 2.2, hiC: 0xFFE6EEF6);
        c.save();
        c.clipPath(hm);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(-14, -2.3, 14, 2.3)), 0xFFE8B048, ow: 0.9, d: 1.2, h: 0.7);
        c.restore();
        for (final xx in const [-8.0, -2.5, 3.0]) {
          Cel.part(c, Bk.circle(xx, 0, 0.9), 0xFFFFF0B8, ow: 0.4, d: 0.4, h: 0.2);
        }
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(9.5, -1.7, 15, 1.7, const Radius.circular(1))), steel,
            ow: 1.0, d: 1, h: 0.6);
        Cel.spec(c, -2.5, -6.4, 3.4, 1.4, 0.35);
      });

  static Sprite _hammerA() => _g('bA_hammer', const Rect.fromLTRB(-17, -19, 50, 19), (c) {
        const wood = 0xFF5A3A22;
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-13, -2, 28, 2, const Radius.circular(2))), wood, d: 1.6, h: 0.9);
        for (var i = 0; i < 4; i++) {
          final xx = -5.0 + i * 3;
          Cel.seg(c, xx, -2, xx + 2, 2, 0xFF2E1A10, 0.9);
        }
        for (final bx in const [-11.0, 24.0]) {
          Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.2, -2.7, bx + 1.2, 2.7)), 0xFFE8B048,
              ow: 0.8, d: 0.8, h: 0.5);
        }
        Cel.part(c, Bk.poly([-13, -2.4, -16.5, 0, -13, 2.4]), 0xFF8E9CAE, ow: 0.9, d: 0.8, h: 0.5);
        const steel = 0xFF8A98AA;
        final head = Path()..addRRect(RRect.fromLTRBR(26, -15.5, 45, 15.5, const Radius.circular(3)));
        Cel.part(c, head, steel, d: 4.2, h: 2.2, hiC: 0xFFE2EAF2);
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(29, -12.5, 42, 12.5, const Radius.circular(2))),
            lightC(steel, 0.06), ow: 0.8, d: 2, h: 1.1, hiC: 0xFFEEF4F8);
        for (final bx in const [27.4, 43.6]) {
          Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.4, -15.5, bx + 1.4, 15.5)), 0xFFE8B048,
              ow: 0.7, d: 0.8, h: 0.5);
        }
        Cel.emitLine(c, Bk.poly([35.5, -7, 35.5, 7], close: false), 0x3FE8FF, 1.1);
        Cel.emitLine(c, Bk.poly([35.5, -4, 39.5, -1, 35.5, 2], close: false), 0x3FE8FF, 1.1);
        Cel.emitLine(c, Bk.poly([32, 4.5, 35.5, 7, 39, 4.5], close: false), 0x3FE8FF, 0.9);
        Cel.spec(c, 33, -13.6, 4.5, 0.9);
      });

  // =================================================================== B
  /// Option B: tilted 3/4 (upright figure; (x, y) = collider centre, feet
  /// slightly below it). Flips to face the aim; the weapon arm follows it.
  static void paintB(Canvas canvas, double x, double y, HeroVisual v) {
    final c = canvas;
    final brann = v.heroIndex == 4;
    final glow = brann ? 0x3FE8FF : 0xFF7A1A;
    final t = v.time;
    Fx.glow(c, x, y + 6, 40, glow, 0.13);
    if (v.ring != 0) _ringB(c, x, y + 6, v.ring, brann ? 27 : 24);
    final mv = v.moveAmount.clamp(0.0, 1.0);
    Fx.shadow(c, x + 3, y + 7, brann ? 23 : 19, brann ? 9 : 7.5, 1);
    _tone(v);
    final right = math.cos(v.aim) >= 0;
    var la = right ? v.aim : _pi - v.aim;
    while (la > _pi) {
      la -= 2 * _pi;
    }
    while (la < -_pi) {
      la += 2 * _pi;
    }
    c.save();
    c.translate(x, y + 8);
    if (!right) c.scale(-1, 1);
    final sc = brann ? 1.1 : 1.0;
    c.scale(sc);
    // offsets in the (possibly mirrored) local frame
    final fl = right ? 1.0 : -1.0;
    _dx = 1.4 * fl;
    _dy = 1.8;
    _rx = -1.1 * fl;
    _ry = -1.0;
    _rim = _rimPaint(glow);
    if (brann) {
      _brannB(c, v, t, mv, la);
    } else {
      _pyraB(c, v, t, mv, la);
    }
    c.restore();
    _rim = null;
    _cur = _p;
    _flashK = 0;
    if (brann) {
      _runeSparks(c, x, y - 14, t);
    } else {
      _embers(c, x, y - 18, t);
    }
  }

  static void _ringB(Canvas c, double x, double y, int ring, double r) {
    final col = ring == 1 ? 0xF0DCA8 : (ring == 2 ? 0x5E9EEA : 0xE2503E);
    final rect = Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 0.8);
    _ringP
      ..strokeWidth = 4
      ..color = Color(0x16000000 | col);
    c.drawOval(rect, _ringP);
    _ringP
      ..strokeWidth = 1.2
      ..color = Color(0xB0000000 | col);
    c.drawOval(rect, _ringP);
  }

  // ------------------------------------------------------------- Pyra B
  static void _pyraB(Canvas c, HeroVisual v, double t, double mv, double la) {
    final w = v.walkPhase;
    final ct = v.castTime;
    final thrust = ct < 0.4 ? math.sin(ct / 0.4 * _pi) : 0.0;
    final bob = -(math.sin(w * 2).abs()) * 1.8 * mv + math.sin(t * 2.2) * 0.4;
    final lean = 0.07 * mv;
    // feet
    final st = math.sin(w) * 3.6 * mv;
    final lift1 = math.max(0.0, math.cos(w)) * 1.6 * mv, lift2 = math.max(0.0, -math.cos(w)) * 1.6 * mv;
    _d(c, _pyraBootB(), -3.5 + st, -lift1, rim: false);
    _d(c, _pyraBootB(), 3.5 - st, -lift2, rim: false);
    c.save();
    c.translate(0, bob);
    c.rotate(lean);
    // hair behind, staff (back hand), robe tail
    final hs = math.sin(t * 1.8) * 0.05 + math.sin(w + 1) * 0.08 * mv + 0.1 * mv;
    _d(c, _pyraHairB(), -2, -44, rot: -hs);
    final ts = math.sin(t * 2.0) * 0.06 + math.sin(w + 0.6) * 0.12 * mv + 0.16 * mv;
    _d(c, _pyraTailB(), -4, -21, rot: -ts, sx: 1 + 0.15 * mv);
    final sa = -0.12 + thrust * 0.12 + math.sin(t * 1.4) * 0.02;
    _d(c, _pyraStaffB(), -10, -22, rot: sa);
    _limb(c, -6.5, -31, -10, -27, -10, -23, 4.0, 0xFFA01E30);
    _d(c, _handA(0xFFF0BE96), -10, -22.5, rim: false);
    _d(c, _pyraSkirtB(), 0, 0);
    _d(c, _pyraTorsoB(), 0, 0);
    // front arm toward the aim
    final aa = la.clamp(-1.3, 1.3);
    final reach = 9 + thrust * 6;
    final fx = 6 + math.cos(aa) * reach, fy = -29 + math.sin(aa) * reach;
    _limb(c, 6, -31, 8 + math.cos(aa) * 3, -26, fx, fy, 4.0, 0xFFA01E30);
    _d(c, _handA(0xFFF0BE96), fx, fy, rim: false);
    _d(c, _pyraHeadB(), 0, 0);
    _d(c, _pyraBrimB(), 0, 0);
    final tip = math.sin(t * 1.5 + 0.7) * 0.1 + math.sin(w + 2) * 0.12 * mv + 0.08 * mv;
    _d(c, _pyraCrownB(), 0, 0);
    _d(c, _pyraTipB(), -0.5, -66, rot: -tip);
    // emissives
    final pu = 0.5 + 0.5 * math.sin(t * 3.1);
    Fx.glow(c, 1.2, -42.6, 2.6, 0xFFB040, 0.95);
    Fx.glow(c, 7.4, -42.6, 2.4, 0xFFB040, 0.95);
    Fx.glow(c, 2.4, -55.5, 4.5 + pu * 2, 0xFF7A1A, 0.6);
    final gx = -10 + math.sin(sa) * 44, gy = -22 - math.cos(sa) * 44;
    Fx.glow(c, gx, gy, 12 + pu * 4 + thrust * 8, 0xFF6A10, 0.55 + thrust * 0.4);
    Fx.glow(c, gx, gy, 4.5, 0xFFE0A0, 0.85);
    final fl = 0.5 + 0.5 * math.sin(t * 13) * math.sin(t * 7.3);
    final ox = fx + math.cos(aa) * 3, oy = fy + math.sin(aa) * 3;
    Fx.glow(c, ox, oy, 8 + fl * 2 + thrust * 12, 0xFF7A1A, 0.6 + thrust * 0.4);
    Fx.glow(c, ox, oy, 3.2 + thrust * 3, 0xFFE6B0, 0.9);
    c.restore();
  }

  static Sprite _pyraBootB() => _g('pB_boot', const Rect.fromLTRB(-6, -4, 7, 4), (c) {
        final p = Path()
          ..moveTo(-3.6, -2.2)
          ..lineTo(2, -2.2)
          ..quadraticBezierTo(5.5, -1.6, 5.4, 1.4)
          ..lineTo(-3.6, 1.6)
          ..close();
        Cel.part(c, p, 0xFF2C1A22, ow: 1.0, d: 1.2, h: 0.7);
      }, tilted: true);

  static Sprite _pyraHairB() => _g('pB_hair', const Rect.fromLTRB(-16, -10, 12, 26), (c) {
        // pivot (0,0) = back of the head (-2,-44)
        final p = Path()
          ..moveTo(-8, -6)
          ..cubicTo(-14, 2, -13, 13, -10, 21)
          ..lineTo(-7, 16)
          ..lineTo(-5, 22)
          ..lineTo(-2.5, 15)
          ..lineTo(1, 18)
          ..cubicTo(4, 10, 7, 2, 4, -8)
          ..close();
        Cel.part(c, p, 0xFFC85A26, d: 2.6, h: 1.4);
        for (final xx in const [-8.0, -4.0]) {
          Cel.stroke(c, Bk.curve([xx + 2, 0, xx, 8, xx + 1, 15]), Cel.sh(0xFFC85A26, 0.55), 0.8);
        }
      }, tilted: true);

  static Sprite _pyraTailB() => _g('pB_tail', const Rect.fromLTRB(-34, -5, 6, 26), (c) {
        // pivot (0,0) = back of the waist
        const base = 0xFF8E1828;
        final p = Path()
          ..moveTo(2, -1)
          ..cubicTo(-8, 1, -18, 9, -28, 17)
          ..lineTo(-22, 17.5)
          ..lineTo(-27, 23)
          ..cubicTo(-16, 22, -7, 18, 3, 13)
          ..close();
        Cel.part(c, p, base, d: 3, h: 1.4);
        c.save();
        c.clipPath(p);
        c.clipRect(const Rect.fromLTRB(-40, 12, 10, 30));
        Cel.stroke(c, p, 0xFFF0B848, 3.2);
        c.restore();
      }, tilted: true);

  static Sprite _pyraStaffB() => _g('pB_staff', const Rect.fromLTRB(-11, -53, 11, 27), (c) {
        // grip at (0,0), shaft vertical
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-1.8, -37, 1.8, 24, const Radius.circular(1.8))), 0xFF4E2C18,
            d: 1.4, h: 0.8);
        for (final by in const [-30.0, 4.0, 19.0]) {
          Cel.part(c, Path()..addRect(Rect.fromLTRB(-2.5, by - 1.3, 2.5, by + 1.3)), 0xFFE8B048, ow: 0.9, d: 1, h: 0.6);
        }
        for (final s in const [-1.0, 1.0]) {
          final cl = Path()
            ..moveTo(s * 1.6, -36)
            ..quadraticBezierTo(s * 9.5, -41, s * 6, -51)
            ..quadraticBezierTo(s * 6.2, -45, s * 2.2, -42)
            ..close();
          Cel.part(c, cl, 0xFFE8B048, ow: 1.0, d: 1.2, h: 0.7);
        }
        final gem = Path()
          ..moveTo(0, -38.5)
          ..lineTo(5, -44)
          ..lineTo(0, -50)
          ..lineTo(-5, -44)
          ..close();
        Cel.part(c, gem, 0xFFFF5A12, d: 2.4, h: 1.4, shC: 0xFFB0200A, hiC: 0xFFFFC060);
        Cel.spec(c, -1.8, -46, 1.5, 0.8, -0.7);
      }, tilted: true);

  static Sprite _pyraSkirtB() => _g('pB_skirt', const Rect.fromLTRB(-17, -25, 17, 4), (c) {
        const base = 0xFFAE1E2E;
        final p = Path()
          ..moveTo(-7, -22)
          ..lineTo(7, -22)
          ..cubicTo(10, -14, 13, -6, 14.5, -2)
          ..quadraticBezierTo(0, 1.4, -14.5, -2)
          ..cubicTo(-13, -6, -10, -14, -7, -22)
          ..close();
        Cel.part(c, p, base, d: 3.6, h: 1.6);
        for (final xx in const [-6.0, 0.0, 6.0]) {
          Cel.stroke(c, Bk.curve([xx * 0.4, -20, xx * 0.8, -11, xx * 1.15, -1.5]), Cel.sh(base, 0.6), 1.0);
        }
        c.save();
        c.clipPath(p);
        c.clipRect(const Rect.fromLTRB(-20, -5, 20, 5));
        Cel.stroke(c, p, 0xFFF0B848, 3.8);
        c.restore();
        for (var i = 0; i < 5; i++) {
          Cel.emit(c, Bk.circle(-9 + i * 4.5, -6.5 + (i - 2).abs() * 0.5, 0.85), 0xFF8A2A, 1.3);
        }
      }, tilted: true);

  static Sprite _pyraTorsoB() => _g('pB_torso', const Rect.fromLTRB(-12, -38, 12, -19), (c) {
        const base = 0xFF7A1424;
        final p = Path()
          ..moveTo(-6.8, -34)
          ..quadraticBezierTo(0, -36.5, 6.8, -34)
          ..lineTo(7.2, -22)
          ..quadraticBezierTo(0, -20, -7.2, -22)
          ..close();
        Cel.part(c, p, base, d: 2.6, h: 1.3);
        for (var i = 0; i < 4; i++) {
          final yy = -32.0 + i * 2.6;
          Cel.seg(c, -1.6, yy, 1.6, yy + 2.2, 0xFFE8B048, 0.7);
          Cel.seg(c, 1.6, yy, -1.6, yy + 2.2, 0xFFE8B048, 0.7);
        }
        Cel.stroke(c, Bk.curve([-6.8, -34, 0, -36.5, 6.8, -34]), 0xFFE8B048, 1.1);
        for (final s in const [-1.0, 1.0]) {
          Cel.part(c, Bk.oval(s * 7.6, -32.5, 3.4, 3), 0xFFA01E30, ow: 1.0, d: 1.4, h: 0.8);
        }
      }, tilted: true);

  static Sprite _pyraHeadB() => _g('pB_head', const Rect.fromLTRB(-14, -56, 14, -31), (c) {
        const skin = 0xFFF4C8A2;
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(-2, -36, 2.4, -33)), skin, ow: 0.9, d: 1, h: 0);
        final face = Path()
          ..moveTo(-8.5, -44)
          ..cubicTo(-9, -52, 9, -53, 10.2, -44)
          ..cubicTo(10.6, -39, 8, -34.6, 3.5, -34)
          ..cubicTo(-2, -33.6, -8, -37, -8.5, -44)
          ..close();
        Cel.part(c, face, skin, d: 2.4, h: 1.2);
        // cheeks, nose, mouth
        Cel.fill(c, Bk.oval(7.6, -38.6, 1.8, 1.0), 0x55FF7A70);
        Cel.fill(c, Bk.oval(-0.6, -38.8, 1.6, 0.9), 0x40FF7A70);
        Cel.fill(c, Bk.poly([9.6, -41.5, 11, -38.8, 9.2, -38.6]), Cel.sh(skin, 0.3));
        Cel.stroke(c, Bk.curve([3.2, -36.4, 5, -35.7, 6.6, -36.4]), 0xFF8A2A2A, 0.8);
        // glowing eyes with heavy lids and arched brows
        for (final ex in const [1.2, 7.4]) {
          final w = ex < 5 ? 2.0 : 1.7;
          Cel.emit(c, Bk.oval(ex, -42.6, w, 1.25), 0xFFB040, 1.2);
          Cel.fill(c, Bk.oval(ex + 0.3, -42.6, 0.55, 1.0), 0xFF5A1A08);
          Cel.stroke(c, Bk.curve([ex - w - 0.3, -42.4, ex, -44.4, ex + w + 0.3, -43]), kInk, 0.9);
          Cel.stroke(c, Bk.curve([ex - w, -45.6, ex, -46.8, ex + w + 0.4, -46.2]), 0xFF7A2A14, 0.9);
        }
        // copper hair: fringe + side lock covering the back of the head
        final hr = Path()
          ..moveTo(-9.2, -40)
          ..cubicTo(-11, -52, 6, -57, 11, -46)
          ..lineTo(8.4, -47)
          ..lineTo(6.8, -44.6)
          ..lineTo(4.6, -47.2)
          ..lineTo(1.6, -45.4)
          ..lineTo(-1.2, -47.6)
          ..lineTo(-3.4, -43)
          ..lineTo(-4.6, -36)
          ..lineTo(-8, -34.5)
          ..close();
        Cel.part(c, hr, 0xFFD0622A, d: 2.2, h: 1.2);
        Cel.stroke(c, Bk.curve([-6, -44, -6.5, -40, -6, -36.5]), Cel.sh(0xFFD0622A, 0.55), 0.8);
      }, tilted: true);

  static Sprite _pyraBrimB() => _g('pB_brim', const Rect.fromLTRB(-25, -60, 25, -42), (c) {
        const felt = 0xFF4E1A40;
        c.save();
        c.translate(0, -51);
        c.rotate(-0.08);
        final b = Path()
          ..moveTo(-21.5, 0.6)
          ..cubicTo(-18, -6.4, 18, -7.4, 21.5, -0.6)
          ..cubicTo(19, 5.8, -19, 6.6, -21.5, 0.6)
          ..close();
        Cel.part(c, b, felt, d: 3, h: 1.4);
        Cel.stroke(c, Bk.curve([-18, 2.2, 0, 5, 18, 1.6]), Cel.hi(felt, 0.45), 0.8);
        c.restore();
      }, tilted: true);

  static Sprite _pyraCrownB() => _g('pB_crown', const Rect.fromLTRB(-12, -77, 12, -49), (c) {
        const felt = 0xFF5E2048;
        final p = Path()
          ..moveTo(-9, -53)
          ..cubicTo(-7.5, -59, -6, -63, -5, -66.5)
          ..lineTo(4.2, -65.5)
          ..cubicTo(5.5, -61, 7.5, -57, 9.5, -53.5)
          ..quadraticBezierTo(0, -50.5, -9, -53)
          ..close();
        Cel.part(c, p, felt, d: 3, h: 1.4);
        c.save();
        c.clipPath(p);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(-12, -57.6, 12, -53.6)), 0xFFE8B048, ow: 0.9, d: 1.2, h: 0.7);
        c.restore();
        Cel.part(c, Bk.oval(2.4, -55.5, 2.2, 2.4), 0xFFFF6A1A, ow: 0.9, d: 1, h: 0.6, hiC: 0xFFFFD080);
        Cel.spec(c, 1.9, -56.4, 0.7, 0.45);
      }, tilted: true);

  static Sprite _pyraTipB() => _g('pB_tip', const Rect.fromLTRB(-22, -18, 8, 5), (c) {
        // pivot (0,0) = top of the crown (-0.5, -66)
        final p = Path()
          ..moveTo(-4.8, 0.8)
          ..cubicTo(-5, -7, -9, -13, -16, -14.5)
          ..quadraticBezierTo(-20, -14, -19, -10.5)
          ..quadraticBezierTo(-17.5, -12, -14.5, -11)
          ..cubicTo(-8, -9, -1, -5, 5, 1.6)
          ..close();
        Cel.part(c, p, 0xFF5E2048, d: 2, h: 1.1);
        Cel.part(c, Bk.circle(-19.2, -9.4, 1.7), 0xFFE8B048, ow: 0.8, d: 0.8, h: 0.5);
      }, tilted: true);

  // ------------------------------------------------------------- Brann B
  static void _brannB(Canvas c, HeroVisual v, double t, double mv, double la) {
    final w = v.walkPhase;
    final bob = -(math.sin(w * 2).abs()) * 1.6 * mv + math.sin(t * 2.0) * 0.4;
    final st = math.sin(w) * 3.4 * mv;
    final lift1 = math.max(0.0, math.cos(w)) * 1.5 * mv, lift2 = math.max(0.0, -math.cos(w)) * 1.5 * mv;
    _d(c, _brannBootB(), -6 + st, -lift1, rim: false);
    _d(c, _brannBootB(), 6 - st, -lift2, rim: false);
    c.save();
    c.translate(0, bob);
    c.rotate(0.06 * mv);
    final cs = math.sin(t * 1.6) * 0.04 + math.sin(w + 0.8) * 0.08 * mv + 0.12 * mv;
    _d(c, _brannCapeB(), 0, -34, rot: -cs * 0.5, sx: 1 + 0.1 * mv, ky: -cs * 0.3);
    // back arm + fist
    _limb(c, -11, -27, -15, -21, -14, -15, 6.0, 0xFF6E4A2E);
    _d(c, _handA(0xFF8E9CAE), -14, -15, rim: false, sx: 1.4, sy: 1.4);
    _d(c, _brannTorsoB(), 0, 0);
    _d(c, _brannPadB(), -14.5, -24.5);
    _d(c, _brannPadB(), 17, -24.5, sx: -1);
    _d(c, _brannBeardB(), 0, 0);
    _d(c, _brannHeadB(), 0, 0, rim: false);
    _d(c, _brannHelmB(), 0, 0);
    // hammer follows the aim, swings on cast
    final aa = la.clamp(-1.4, 1.4);
    final rest = 0.45 * aa + 0.5;
    final hr = _hammerRotB(v.castTime, rest);
    const sxp = 13.0, syp = -26.0;
    final hx = sxp + 3 + math.cos(hr) * 6, hy = syp + 9 + math.sin(hr) * 4;
    _d(c, _hammerA(), hx + math.cos(hr) * 7, hy + math.sin(hr) * 7, rot: hr, sx: 0.85, sy: 0.85);
    _limb(c, sxp, syp, sxp + 4, syp + 4, hx, hy, 6.0, 0xFF6E4A2E);
    _d(c, _handA(0xFF8E9CAE), hx, hy, rim: false, sx: 1.4, sy: 1.4);
    final pu = 0.5 + 0.5 * math.sin(t * 2.7);
    Fx.glow(c, 2.0, -33.4, 2.6, 0x3FE8FF, 0.95);
    Fx.glow(c, 8.6, -33.4, 2.4, 0x3FE8FF, 0.95);
    Fx.glow(c, 2.5, -8.2, 5 + pu * 2, 0x3FE8FF, 0.45);
    Fx.glow(c, hx + math.cos(hr) * 37, hy + math.sin(hr) * 37, 12 + pu * 3, 0x3FE8FF, 0.45);
    c.restore();
  }

  static Sprite _brannPadB() => _g('bB_pad', const Rect.fromLTRB(-13, -11, 13, 8), (c) {
        const steel = 0xFF95A4B6;
        final p = Path()
          ..moveTo(-10.5, 3.5)
          ..cubicTo(-11.5, -9.5, 11.5, -9.5, 10.5, 3.5)
          ..quadraticBezierTo(0, 6.5, -10.5, 3.5)
          ..close();
        Cel.part(c, p, steel, d: 3, h: 1.8, hiC: 0xFFE6EEF6);
        c.save();
        c.clipPath(p);
        c.clipRect(const Rect.fromLTRB(-14, 0.5, 14, 8));
        Cel.stroke(c, p, 0xFFE8B048, 4.4);
        c.restore();
        Cel.stroke(c, Bk.curve([-10.2, 1, 0, 3.6, 10.2, 1]), kInk, 0.8);
        for (final xx in const [-6.5, 0.0, 6.5]) {
          Cel.part(c, Bk.circle(xx, 2.6 + (xx == 0 ? 0.8 : 0), 0.9), 0xFFFFE6A0, ow: 0.4, d: 0.5, h: 0.3);
        }
        Cel.emitLine(c, Bk.poly([0, -5.5, 0, -0.5], close: false), 0x3FE8FF, 0.9);
        Cel.emitLine(c, Bk.poly([0, -4.6, 2.4, -3, 0, -1.6], close: false), 0x3FE8FF, 0.8);
        Cel.spec(c, -4.6, -4.4, 2.6, 1.0, -0.5);
      }, tilted: true);

  static double _hammerRotB(double ct, double rest) {
    if (ct < 0.08) return rest + (-2.3 - rest) * _ease(ct / 0.08);
    if (ct < 0.2) return -2.3 + (1.25 + 2.3) * _ease((ct - 0.08) / 0.12);
    if (ct < 0.5) return 1.25 + (rest - 1.25) * _ease((ct - 0.2) / 0.3);
    return rest;
  }

  static Sprite _brannBootB() => _g('bB_boot', const Rect.fromLTRB(-8, -6, 9, 4), (c) {
        final p = Path()
          ..moveTo(-5, -4.5)
          ..lineTo(3, -4.5)
          ..quadraticBezierTo(7.6, -3, 7.4, 1.6)
          ..lineTo(-5, 1.8)
          ..close();
        Cel.part(c, p, 0xFF4A2E1E, d: 1.6, h: 0.8);
        Cel.part(c, Bk.oval(5, -0.6, 2.4, 2.2), 0xFF8E9CAE, ow: 0.8, d: 1, h: 0.6);
      }, tilted: true);

  static Sprite _brannCapeB() => _g('bB_cape', const Rect.fromLTRB(-34, -5, 18, 36), (c) {
        // pivot (0,0) = top of the shoulders
        const cloth = 0xFF2A4C86;
        final p = Path()
          ..moveTo(-12, -1)
          ..quadraticBezierTo(2, -4, 13, 0)
          ..cubicTo(12, 12, 8, 24, 6, 30)
          ..lineTo(-27, 29)
          ..cubicTo(-24, 18, -19, 7, -12, -1)
          ..close();
        Cel.part(c, p, cloth, d: 4, h: 1.8);
        c.save();
        c.clipPath(p);
        Cel.stroke(c, p, 0xFFE8B048, 2.2);
        c.restore();
        for (var i = 0; i < 9; i++) {
          final xx = -25.0 + i * 3.9;
          final lf = Bk.leaf(xx, 28.5, _pi / 2 + (i.isEven ? 0.2 : -0.2), 6, 2.6);
          Cel.part(c, lf, 0xFFD8C6A0, ow: 0.9, d: 1.2, h: 0.7);
        }
      }, tilted: true);

  static Sprite _brannTorsoB() => _g('bB_torso', const Rect.fromLTRB(-18, -32, 18, -1), (c) {
        const leather = 0xFF74462A;
        final p = Bk.oval(0, -16, 14.8, 12.5);
        Cel.part(c, p, leather, d: 3.6, h: 1.8);
        c.save();
        c.clipPath(p);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(-16, -12, 16, -3)), 0xFF6A7584, ow: 0.8, d: 2, h: 1);
        for (var i = 0; i < 8; i++) {
          Cel.stroke(c, Bk.curve([-14 + i * 4.0, -11, -12 + i * 4.0, -9, -14 + i * 4.0, -7]), 0xFF4A5462, 0.6);
        }
        c.restore();
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-14.5, -10.5, 14.5, -5.5, const Radius.circular(1.5))),
            0xFF2E1E16, ow: 1.0, d: 1.2, h: 0.6);
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-1.5, -12, 6.5, -4, const Radius.circular(1.5))), 0xFFE8B048,
            ow: 1.0, d: 1.4, h: 0.8);
        Cel.emitLine(c, Bk.poly([2.5, -10.5, 2.5, -5.5], close: false), 0x3FE8FF, 0.9);
        Cel.emitLine(c, Bk.poly([2.5, -9.6, 4.6, -8, 2.5, -6.6], close: false), 0x3FE8FF, 0.8);
      }, tilted: true);

  static Sprite _brannBeardB() => _g('bB_beard', const Rect.fromLTRB(-9, -33, 16, -2), (c) {
        const hair = 0xFFC8622A;
        final p = Path()
          ..moveTo(-4.5, -30)
          ..quadraticBezierTo(4, -33, 12, -29)
          ..cubicTo(13.5, -21, 11, -14, 8.6, -10)
          ..lineTo(6.4, -13)
          ..lineTo(4, -8.5)
          ..lineTo(2, -13)
          ..lineTo(-0.6, -9)
          ..cubicTo(-4, -15, -6.4, -23, -4.5, -30)
          ..close();
        Cel.part(c, p, hair, d: 2.8, h: 1.4);
        for (final xx in const [-1.0, 3.0, 7.0, 10.0]) {
          Cel.stroke(c, Bk.curve([xx, -28, xx - 0.4, -21, xx - 1, -14]), Cel.sh(hair, 0.55), 0.7);
        }
        for (final bx in const [8.6, -0.6]) {
          for (var i = 0; i < 2; i++) {
            Cel.part(c, Bk.oval(bx, -8.2 + i * 2.4, 1.6, 1.4), hair, ow: 0.7, d: 0.8, h: 0.5);
          }
          Cel.part(c, Path()..addRect(Rect.fromLTRB(bx - 1.8, -4.6, bx + 1.8, -3)), 0xFFE8B048, ow: 0.7, d: 0.6, h: 0.4);
        }
        final mo = Path()
          ..moveTo(1, -29.5)
          ..quadraticBezierTo(6, -31.5, 12.5, -28)
          ..quadraticBezierTo(13.5, -25, 11, -24.5)
          ..quadraticBezierTo(8, -28, 3, -27)
          ..close();
        Cel.part(c, mo, darkC(hair, 0.15), ow: 0.8, d: 1, h: 0.6);
      }, tilted: true);

  static Sprite _brannHeadB() => _g('bB_head', const Rect.fromLTRB(-10, -44, 15, -24), (c) {
        const skin = 0xFFE8AE88;
        final f = Path()
          ..moveTo(-7.5, -35)
          ..cubicTo(-8, -41, 11.5, -42, 12, -35)
          ..cubicTo(12, -31, 9, -27.5, 2.5, -27.5)
          ..cubicTo(-4, -27.5, -7.5, -30.5, -7.5, -35)
          ..close();
        Cel.part(c, f, skin, d: 2.2, h: 1.1);
        Cel.fill(c, Bk.oval(1, -31.5, 2, 1.1), 0x50FF6A5A);
        for (final ex in const [2.0, 8.6]) {
          Cel.emit(c, Bk.oval(ex, -33.4, 1.6, 1.0), 0x3FE8FF, 1.1);
          Cel.part(c, Path()..addRRect(RRect.fromLTRBR(ex - 2.4, -35.9, ex + 2.4, -34.6, const Radius.circular(0.6))),
              0xFFA8582A, ow: 0.6, d: 0.5, h: 0.3);
        }
        Cel.part(c, Bk.oval(6.4, -30.6, 2.2, 2.0), lightC(0xFFE0907A, 0.05), ow: 0.9, d: 1.0, h: 0.6);
      }, tilted: true);

  static Sprite _brannHelmB() => _g('bB_helm', const Rect.fromLTRB(-25, -58, 28, -29), (c) {
        for (final s in const [-1.0, 1.0]) {
          final bx = s < 0 ? -7.5 : 11.0;
          final hp = Path()
            ..moveTo(bx, -42)
            ..cubicTo(bx + s * 9, -42, bx + s * 14, -48, bx + s * 12.5, -55.5)
            ..quadraticBezierTo(bx + s * 10.4, -49, bx - s * 0.5, -38)
            ..close();
          Cel.part(c, hp, 0xFFE6D4AE, d: 2, h: 1.1);
          Cel.seg(c, bx + s * 5, -44.6, bx + s * 6.2, -41.6, 0xFF8A7458, 0.9);
          Cel.seg(c, bx + s * 9.6, -48.6, bx + s * 11.8, -47.2, 0xFF8A7458, 0.9);
        }
        const steel = 0xFF8E9CAE;
        final dome = Path()
          ..moveTo(-8.6, -36)
          ..cubicTo(-9.4, -47.5, 12.4, -48.5, 12.4, -36)
          ..close();
        Cel.part(c, dome, steel, d: 3, h: 1.6, hiC: 0xFFE6EEF6);
        c.save();
        c.clipPath(dome);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(0.6, -50, 4, -36)), 0xFFE8B048, ow: 0.8, d: 1, h: 0.6);
        c.restore();
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-9.4, -38, 13.2, -35, const Radius.circular(1.2))), 0xFFE8B048,
            ow: 1.0, d: 1.2, h: 0.7);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(4.6, -35.4, 6.0, -32.4)), steel, ow: 0.7, d: 0.6, h: 0.4);
        Cel.spec(c, -2.4, -43.4, 3, 1.1, -0.3);
      }, tilted: true);

  // =================================================================== ambient
  static void _embers(Canvas c, double x, double y, double t) {
    for (var i = 0; i < 6; i++) {
      final u = (t * 0.42 + i / 6) % 1.0;
      final px = x + math.sin(i * 5.1) * 14 + math.sin(t * 1.7 + i) * 3 * u;
      final py = y - 4 - u * 38;
      final a = math.sin(u * _pi);
      Fx.glow(c, px, py, 3.2, 0xFF7A1A, 0.55 * a);
      Fx.glow(c, px, py, 1.1, 0xFFE0A0, 0.9 * a);
    }
  }

  static void _runeSparks(Canvas c, double x, double y, double t) {
    for (var i = 0; i < 4; i++) {
      final u = (t * 0.35 + i / 4) % 1.0;
      final px = x + math.sin(i * 4.3 + 1) * 18;
      final py = y - u * 30;
      final a = math.sin(u * _pi);
      Fx.flare(c, px, py, 3.4, 0x3FE8FF, 0.7 * a, t * 2 + i);
    }
  }
}
