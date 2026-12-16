// Jungle monsters (v3): polished top-down, cel-shaded part sprites (baked
// once) on a light live rig. Local frame: +x = aim, +y = right side.
// Types follow Monsters.all: 0 wolf, 1 alpha, 2 golem, 3 wisp, 4 colossus, 5 wyrm.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';
import 'cel_kit.dart';

class MonsterArt {
  /// Gameplay radius per type (= Monsters.all radius). Jungle monsters are
  /// kept clearly bigger than a hero (26) so they never read as players.
  static const List<double> radius = [36, 46, 56, 32, 82, 76];

  /// Radius the part sprites were drawn for (art is scaled to [radius]).
  static const List<double> _design = [27, 36, 44, 23, 82, 76];

  // rim-light tint per type
  static const List<int> _rimRgb = [0xBFD8FF, 0x5FFFE0, 0x6FFFC8, 0x7FF4FF, 0xFFB850, 0xB070FF];

  static final Map<String, Sprite> _c = {};
  static final Paint _layer = Paint();
  static const double _pi = math.pi;
  static const List<double> _sides = [-1.0, 1.0];

  static Sprite _g(String k, Rect b, void Function(Canvas c) f, [double res = 3]) {
    final s = _c[k];
    if (s != null) return s;
    Cel.lx = 0.45;
    Cel.ly = -0.89;
    // Same "punchy" volume as the heroes: deeper tones and gloss highlights.
    Cel.toneMul = 1.45;
    Cel.gloss = true;
    try {
      return _c[k] = Sprite.bake(b, f, res: res);
    } finally {
      Cel.toneMul = 1;
      Cel.gloss = false;
    }
  }

  /// Optional: bakes every sprite up front (avoids a hitch on first sight).
  static void warmUp() {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    for (var t = 0; t < 6; t++) {
      paint(c, t, 0, 0, 0, 0);
      paint(c, t, 0, 0, 0, 0, attack: 1);
    }
    rec.endRecording().dispose();
  }

  /// [walk] gait phase (radians), [move] 0..1, [attack] wind-up 0..1 (1 =
  /// strike), [hit] flash 0..1, [seed] per-monster variation, [death] 0..1
  /// collapse + dissolve (optional).
  static void paint(Canvas c, int type, double x, double y, double aim, double time,
      {double walk = 0,
      double move = 0,
      double attack = 0,
      double hit = 0,
      int seed = 0,
      double opacity = 1,
      double death = 0}) {
    final ty = type.clamp(0, 5);
    final r = radius[ty];
    final dd = death.clamp(0.0, 1.0);
    final op = opacity.clamp(0.0, 1.0) * (1 - dd * dd);
    if (dd > 0) _deathFx(c, ty, x, y, r, dd);
    if (op <= 0.01) return;
    final mv = move.clamp(0.0, 1.0);
    final a0 = attack.clamp(0.0, 1.0);
    final e = a0 * a0 * (3 - 2 * a0);
    final ph = (seed.abs() % 97) * 0.731;
    final t = time + ph;
    final w = walk + ph;

    final sz = r / _design[ty];
    _shadow(c, ty, x, y, _design[ty], aim, t, op, sz);
    // faint ground glow in the rim colour: monsters read on any ground
    Fx.glow(c, x, y, r * 1.4, _rimRgb[ty], 0.10 * op);
    final layered = op < 0.995;
    if (layered) {
      _layer.color = Color.fromRGBO(255, 255, 255, op);
      c.saveLayer(Rect.fromCircle(center: Offset(x, y), radius: r * 3.2), _layer);
    }
    var rot = aim;
    c.save();
    c.translate(x, y);
    c.scale(sz);
    if (dd > 0) {
      rot += dd * 0.45;
      c.scale(1 - 0.2 * dd);
    }
    c.rotate(rot);
    Rig.begin(rot, 1.7, 2.3, -1.7, -1.4, _rimRgb[ty], hit, 0.95);
    switch (ty) {
      case 0:
        _wolf(c, t, w, mv, e, false);
      case 1:
        _wolf(c, t, w, mv, e, true);
      case 2:
        _golem(c, t, w, mv, e);
      case 3:
        _wisp(c, t, mv, e);
      case 4:
        _colossus(c, t, w, mv, e);
      default:
        _wyrm(c, t, w, mv, e);
    }
    Rig.end();
    c.restore();
    if (layered) c.restore();
  }

  // ================================================================ ground
  static void _shadow(Canvas c, int ty, double x, double y, double r, double aim, double t, double op, double sz) {
    c.save();
    c.translate(x, y);
    c.scale(sz);
    x = 0;
    y = 0;
    switch (ty) {
      case 3: // floating wisp
        final b = 0.5 + 0.5 * math.sin(t * 2.6);
        Fx.glow(c, x, y, r * 1.6, 0x3FD8F0, 0.07 * op);
        c.translate(x + 7 + b * 2, y + 12 + b * 3);
        c.rotate(aim);
        Fx.shadow(c, 0, 0, r * (0.85 - 0.1 * b), r * (0.6 - 0.06 * b), 0.55 * op);
      case 5: // hovering wyrm
        c.translate(x + 20, y + 30);
        c.rotate(aim);
        Fx.shadow(c, -10, 0, 95, 70, 0.55 * op);
        Fx.shadow(c, -95, 0, 70, 20, 0.45 * op);
      case 4:
        c.translate(x + 7, y + 10);
        c.rotate(aim);
        Fx.shadow(c, 0, 0, r * 1.05, r * 1.0, 0.9 * op);
      case 2:
        c.translate(x + 5, y + 7);
        c.rotate(aim);
        Fx.shadow(c, 0, 0, r * 0.95, r * 1.0, 0.9 * op);
      default: // wolves: long body
        c.translate(x + 4, y + 6);
        c.rotate(aim);
        final k = ty == 1 ? 1.33 * 1.08 : 1.08;
        Fx.shadow(c, -4 * k, 0, 34 * k, 17 * k, 0.9 * op);
    }
    c.restore();
  }

  static void _deathFx(Canvas c, int ty, double x, double y, double r, double d) {
    const cols = [0x9FB4C8, 0x3FC8B8, 0x8A8270, 0x7FF4FF, 0xA89878, 0x4A2A7A];
    final col = cols[ty];
    final a = (1 - d) * 0.5;
    for (var i = 0; i < 8; i++) {
      final an = i * 0.785 + d * 0.8;
      final dist = r * (0.25 + 0.9 * d);
      final px = x + math.cos(an) * dist, py = y + math.sin(an) * dist - d * r * 0.3;
      if (ty == 3 || ty == 5) {
        Fx.glow(c, px, py, r * 0.22 * (1 + d), ty == 3 ? 0x7FF4FF : 0xB060FF, a);
      }
      Fx.soft(c, px, py, r * 0.28 * (1 + d), col, a * 0.8);
    }
    if (d < 0.3) Fx.glow(c, x, y, r * 1.2, _rimRgb[ty], (0.3 - d) * 1.5);
  }

  // ================================================================ wolf / alpha
  // Grey wolf: dark slate coat, pale dorsal stripe / ruff / muzzle and
  // big amber eyes, so heads, backs and tails separate inside a pack.
  static int _fur(bool a) => a ? 0xFF5E6C8A : 0xFF3E4A66;
  static int _furD(bool a) => a ? 0xFF3A4468 : 0xFF272F46;
  static int _furL(bool a) => a ? 0xFFCCD4E2 : 0xFFC9D6F0;
  static const int _wolfEye = 0xFFD23A;

  static void _wolf(Canvas c, double t, double w, double mv, double e, bool a) {
    c.scale(a ? 1.33 * 1.12 : 1.12);
    final s1 = math.sin(w) * mv;
    final breathe = 1 + math.sin(t * 2.3) * 0.025 * (1 - mv);
    final cx = -3.0 * e;
    final sp = 0.2 * e;
    final leg = _wolfLeg(a);
    // legs under the body (diagonal pairs: FL+BR, FR+BL)
    Rig.d(c, leg, 9 + cx, -8.5, rot: -0.8 - sp + s1 * 0.5, sx: 1.2, useRim: false);
    Rig.d(c, leg, 9 + cx, 8.5, rot: 0.8 + sp + s1 * 0.5, sx: 1.2, useRim: false);
    Rig.d(c, leg, -14 + cx * 0.5, -8, rot: -2.34 - s1 * 0.45 + sp * 0.5, sx: 1.2, useRim: false);
    Rig.d(c, leg, -14 + cx * 0.5, 8, rot: 2.34 - s1 * 0.45 - sp * 0.5, sx: 1.2, useRim: false);
    // tail
    final tr = (math.sin(t * 1.7) * 0.16 + math.sin(w) * 0.3 * mv) * (1 - e);
    Rig.d(c, _wolfTail(a), -21 + cx * 0.5, 0, rot: tr, sx: 1 + 0.08 * mv);
    // body
    Rig.d(c, _wolfBody(a), cx * 0.6, 0, sx: 1 - 0.06 * e, sy: 1.2 * breathe * (1 + 0.04 * e));
    if (e > 0.04) Rig.d(c, _wolfHackles(a), -3 + cx, 0, sx: 0.7 + 0.3 * e, sy: 1.3 * e, useRim: false, drop: false);
    if (a) Rig.d(c, _alphaMane(), 9 + cx, 0, sy: breathe);
    // head (pulled back + lowered while winding up)
    final hx = 14 + cx * 1.5 + math.sin(w * 2) * 0.7 * mv;
    final hr = math.sin(t * 0.9) * 0.12 * (1 - mv) * (1 - e);
    Rig.d(c, _wolfHead(a, e > 0.3), hx, 0, rot: hr, sx: 1.22 - 0.05 * e, sy: 1.22 - 0.05 * e);
    final eye = a ? 0x5FFFE8 : _wolfEye;
    final ch = math.cos(hr), sh = math.sin(hr);
    for (final s in _sides) {
      if (a) {
        final ex = hx + 13.6 * ch - s * 5.4 * sh, ey = 13.6 * sh + s * 5.4 * ch;
        Fx.glow(c, ex, ey, 3.8 + 2.6 * e, eye, 0.9 + 0.1 * e);
      } else {
        final ex = hx + 14.2 * ch - s * 5.6 * sh, ey = 14.2 * sh + s * 5.6 * ch;
        Fx.glow(c, ex, ey, 6.4 + 3 * e, eye, 0.75 + 0.2 * e);
      }
    }
    // mist
    final mist = a ? 0x3FC8B8 : 0x9AB0C8;
    for (var i = 0; i < 3; i++) {
      final u = (t * 0.22 + i / 3) % 1.0;
      Fx.soft(c, -16 - u * 24, math.sin(i * 2.1 + t * 0.7) * 10, 6 + u * 9, mist, 0.16 * math.sin(u * _pi));
    }
    if (a) Fx.glow(c, 0, 0, 36, 0x3FC8B8, 0.07 + 0.08 * e);
  }

  static Sprite _wolfLeg(bool a) => _g('${a ? 'a' : 'w'}_leg', const Rect.fromLTRB(-5, -6, 19, 6), (c) {
        final base = darkC(_fur(a), 0.1);
        final p = Path()
          ..moveTo(-2, -3.6)
          ..quadraticBezierTo(7, -3.3, 11.4, -2.2)
          ..lineTo(11.4, 2.2)
          ..quadraticBezierTo(7, 3.3, -2, 3.6)
          ..close();
        Cel.part(c, p, base, d: 1.6, h: 0.8);
        Cel.part(c, Bk.oval(13.4, 0, 3.7, 3.1), darkC(base, 0.18), ow: 1.1, d: 1.2, h: 0.6);
        for (final yy in const [-1.5, 0.0, 1.5]) {
          Cel.seg(c, 15, yy, 16.6, yy * 1.2, kInk, 0.6);
        }
      });

  static Sprite _wolfTail(bool a) => _g('${a ? 'a' : 'w'}_tail', const Rect.fromLTRB(-33, -9, 4, 9), (c) {
        final fur = _fur(a);
        final p = Bk.smooth([2.5, 0, 0, -4.2, -8, -6.6, -18, -6.4, -26.5, -3.6, -30.5, 0, -26.5, 3.6, -18, 6.4, -8, 6.6, 0, 4.2]);
        Cel.part(c, p, fur, d: 2.6, h: 1.3);
        c.save();
        c.clipPath(p);
        Cel.fill(c, Bk.oval(-28, 0, 7, 9), _furL(a));
        Cel.fill(c, Bk.oval(-6, 0, 9, 2.4), _furD(a));
        // the pale dorsal stripe runs on to the tip
        if (!a) Cel.fill(c, Bk.smooth([1, 0, -6, -1.5, -18, -1.9, -25, 0, -18, 1.9, -6, 1.5]), _furL(a));
        c.restore();
        for (var i = 0; i < 6; i++) {
          final xx = -6.0 - i * 3.6, yy = (i.isEven ? 1 : -1) * (2 + i * 0.35);
          Cel.stroke(c, Bk.curve([xx, yy, xx - 3, yy * 1.2, xx - 5, yy * 1.3]), withA(_furD(a), 0.7), 0.7);
        }
      });

  static Sprite _wolfBody(bool a) => _g('${a ? 'a' : 'w'}_body', const Rect.fromLTRB(-29, -16, 21, 16), (c) {
        final fur = _fur(a), dk = _furD(a), lt = _furL(a);
        final p = Bk.smooth([17.5, 0, 15, -8.4, 8, -12, -2, -10, -10, -9, -18, -10.4, -24.5, -6.4, -26, 0, -24.5, 6.4, -18, 10.4, -10, 9, -2, 10, 8, 12, 15, 8.4]);
        Cel.part(c, p, fur, d: 3.2, h: 1.6);
        c.save();
        c.clipPath(p);
        for (final s in _sides) {
          Cel.fill(c, Bk.oval(-3, s * 11.5, 23, 4.6), withA(lt, a ? 0.6 : 0.28));
        }
        Cel.fill(c, Bk.smooth([13, 0, 6, -4.8, -6, -4.3, -18, -5.2, -25, 0, -18, 5.2, -6, 4.3, 6, 4.8]), dk);
        c.restore();
        final rng = ArtRng(a ? 7 : 3);
        for (var i = 0; i < 44; i++) {
          final xx = -23 + rng.next() * 38, yy = rng.signed() * 9.5;
          Cel.stroke(c, Bk.curve([xx, yy, xx - 3, yy * 1.08, xx - 5.6, yy * 1.16]),
              withA(yy.abs() > 5.5 ? (a ? lt : mixC(fur, lt, 0.4)) : (i.isEven ? dk : Cel.hi(fur, 0.3)), 0.8), 0.8);
        }
        // shoulder blades / haunch volumes
        for (final s in _sides) {
          Cel.stroke(c, Bk.curve([9, s * 3, 4, s * 8, -2, s * 9]), withA(dk, 0.7), 0.9);
          Cel.stroke(c, Bk.curve([-12, s * 4, -18, s * 8.5, -23, s * 6]), withA(dk, 0.7), 0.9);
        }
        if (!a) {
          // pale dorsal stripe from the nape to the tail root, fur-edged
          Cel.fill(c, Bk.smooth([16, 0, 9, -2.6, -4, -2.1, -16, -2.9, -25.5, 0, -16, 2.9, -4, 2.1, 9, 2.6]), lt);
          for (var i = 0; i < 9; i++) {
            final xx = 10 - i * 4.0, s = i.isEven ? 1.0 : -1.0;
            Cel.stroke(c, Bk.curve([xx, s * 1.6, xx - 2.4, s * 2.6, xx - 4.4, s * 3.4]), withA(lt, 0.8), 0.7);
          }
        }
        Cel.fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(Cel.lx * 3.4, Cel.ly * 3.4))),
            withA(Cel.sh(fur, 0.6), 0.45));
        Cel.fill(c, Path.combine(PathOperation.difference, p, p.shift(Offset(-Cel.lx * 1.2, -Cel.ly * 1.2))),
            withA(Cel.hi(fur, 0.4), 0.3));
        if (a) {
          for (var i = 0; i < 3; i++) {
            Cel.stroke(c, Bk.curve([-13 + i * 2.6, -8.6, -10 + i * 2.6, -4, -8 + i * 2.6, -0.5]), 0xFFE0B6B6, 0.9);
          }
          Cel.stroke(c, Bk.curve([-4, 3, -1, 6, 2, 8.6]), 0xFFE0B6B6, 0.8);
        }
      });

  static Sprite _wolfHackles(bool a) => _g('${a ? 'a' : 'w'}_hack', const Rect.fromLTRB(-24, -7, 12, 7), (c) {
        final col = mixC(_furL(a), _furD(a), 0.3);
        for (var i = 0; i < 8; i++) {
          final xx = 8 - i * 3.3;
          for (final s in _sides) {
            final lf = Bk.leaf(xx, s * 0.8, _pi - s * 0.5, 6.4 - i * 0.25, 1.9);
            Cel.part(c, lf, col, ow: 0.8, d: 0.9, h: 0.5, hiC: 0xFFF0F4F8);
          }
        }
      });

  static Sprite _alphaMane() => _g('a_mane', const Rect.fromLTRB(-16, -19, 16, 19), (c) {
        const mane = 0xFFC8CCD2;
        final pts = <double>[];
        for (var i = 0; i < 22; i++) {
          final an = i / 22 * 2 * _pi;
          final rr = i.isEven ? 16.0 : 12.0;
          pts
            ..add(-1.5 + math.cos(an) * rr * 0.85)
            ..add(math.sin(an) * rr);
        }
        final p = Bk.poly(pts);
        Cel.part(c, p, mane, d: 3, h: 1.5);
        for (var i = 0; i < 14; i++) {
          final an = i / 14 * 2 * _pi;
          Cel.stroke(c, Bk.curve([math.cos(an) * 5, math.sin(an) * 6, math.cos(an) * 9, math.sin(an) * 10.5,
              math.cos(an + 0.15) * 11.5, math.sin(an + 0.15) * 13.5]), withA(Cel.sh(mane, 0.5), 0.8), 0.8);
        }
      });

  static Sprite _wolfHead(bool a, bool snarl) =>
      _g('${a ? 'a' : 'w'}_head${snarl ? 'S' : ''}', const Rect.fromLTRB(-28, -26, 26, 26), (c) {
        final fur = _fur(a), dk = _furD(a), lt = _furL(a);
        final eye = a ? 0x5FFFE8 : _wolfEye;
        if (a) {
          // bone crown: tapered curved horns sweeping back
          for (final s in _sides) {
            _horn(c, 3, s * 5.5, -6, s * 15, -21, s * 18.5, 3.4, 0xFFE2D6BE);
            _horn(c, -4, s * 12, -4, s * 18, -9, s * 23, 2.0, 0xFFE2D6BE);
            _horn(c, -12, s * 16, -15, s * 21, -21, s * 24.5, 1.7, 0xFFE2D6BE);
          }
        }
        // cheek ruff
        final rf = <double>[];
        for (var i = 0; i < 16; i++) {
          final an = _pi * 0.45 + i / 15 * _pi * 1.1;
          final rr = i.isEven ? 11.0 : 8.6;
          rf
            ..add(4 + math.cos(an) * rr)
            ..add(math.sin(an) * rr * 1.05);
        }
        rf.addAll([6, 7.5, 6, -7.5]);
        Cel.part(c, Bk.poly(rf), lt, ow: 1.0, d: 1.6, h: 0.8);
        final sk = Bk.oval(6.4, 0, 8.4, 8.0);
        Cel.part(c, sk, fur, d: 2.4, h: 1.2);
        // ears
        for (final s in _sides) {
          final ear = snarl ? Bk.poly([4, s * 2.6, -9, s * 9.4, 4.4, s * 7.6]) : Bk.poly([5.4, s * 2.4, -3.4, s * 11.2, 6.6, s * 8.2]);
          Cel.part(c, ear, mixC(dk, fur, 0.35), d: 1.4, h: 0.8);
          final inn = snarl ? Bk.poly([3, s * 4, -6, s * 8.4, 3.4, s * 6.8]) : Bk.poly([4.6, s * 3.9, -1.4, s * 9.6, 5.3, s * 7.4]);
          Cel.fill(c, inn, mixC(lt, 0xFFB08890, 0.3));
        }
        Cel.fill(c, Bk.oval(4.6, 0, 5.4, 2.3), dk);
        final mz = Path()
          ..moveTo(9, -4.8)
          ..quadraticBezierTo(18, -3.8, 21.8, -1.5)
          ..quadraticBezierTo(23, 0, 21.8, 1.5)
          ..quadraticBezierTo(18, 3.8, 9, 4.8)
          ..close();
        Cel.part(c, mz, lt, d: 1.6, h: 0.8);
        Cel.fill(c, Bk.oval(15.4, 0, 5.6, 1.4), withA(fur, a ? 0.85 : 0.45));
        if (snarl) {
          for (var i = 0; i < 3; i++) {
            Cel.seg(c, 12.5 + i * 1.8, -2.4, 13.2 + i * 1.8, 2.4, kInk, 0.7);
          }
          for (final s in _sides) {
            Cel.stroke(c, Bk.curve([10, s * 4.7, 16, s * 4.4, 21, s * 2]), 0xFF6A1A26, 1.2);
            Cel.part(c, Bk.poly([16.6, s * 3.4, 18.4, s * 5.8, 19.2, s * 3]), 0xFFF4F0E2, ow: 0.5, d: 0.4, h: 0.2);
            Cel.part(c, Bk.poly([12.8, s * 4.2, 13.8, s * 6, 14.8, s * 4]), 0xFFF4F0E2, ow: 0.5, d: 0.4, h: 0.2);
          }
        }
        Cel.part(c, Bk.oval(21.6, 0, 1.7, 1.9), 0xFF120E16, ow: 0.6, d: 0.6, h: 0.3);
        Cel.spec(c, 21.2, -0.8, 0.6, 0.4);
        for (final s in _sides) {
          if (a) {
            Cel.fill(c, Bk.oval(11.2, s * 4.4, 2.3, 1.4), kInk);
            Cel.emit(c, Bk.oval(11.5, s * 4.4, 1.6, 0.95), eye, 1.0);
            Cel.stroke(c, Bk.curve([8.4, s * 2.2, 10.6, s * 3.2, 13.2, s * 6]), kInk, snarl ? 1.3 : 0.9);
          } else {
            // amber eyes, twice the old size, slit pupil, brow above
            Cel.fill(c, Bk.oval(11.4, s * 4.6, 3.9, 2.5), kInk);
            Cel.emit(c, Bk.oval(11.7, s * 4.6, 3.2, 1.9), eye, 1.2);
            Cel.fill(c, Bk.oval(12.1, s * 4.6, 0.6, 1.5), kInk);
            Cel.spec(c, 10.9, s * 4.0, 0.7, 0.45);
            Cel.stroke(c, Bk.curve([7.6, s * 1.8, 10.4, s * 2.0, 14.6, s * 3.4]), kInk, snarl ? 1.3 : 1.0);
          }
        }
        if (a) {
          Cel.stroke(c, Bk.curve([8, -8, 11, -5, 14.5, -1.5]), 0xFFE0B6B6, 0.8);
          Cel.emitLine(c, Bk.poly([1.5, -1.6, 4.5, 0, 1.5, 1.6], close: false), 0x5FFFE8, 0.7);
        }
      });

  /// Tapered curved horn from (x0,y0) via (cx,cy) to (x1,y1), base width w.
  static void _horn(Canvas c, double x0, double y0, double cx, double cy, double x1, double y1, double w, int col) {
    final dx = x1 - x0, dy = y1 - y0;
    final l = math.sqrt(dx * dx + dy * dy);
    final nx = -dy / l * w / 2, ny = dx / l * w / 2;
    final p = Path()
      ..moveTo(x0 + nx, y0 + ny)
      ..quadraticBezierTo(cx + nx * 0.6, cy + ny * 0.6, x1, y1)
      ..quadraticBezierTo(cx - nx * 0.6, cy - ny * 0.6, x0 - nx, y0 - ny)
      ..close();
    Cel.part(c, p, col, ow: 1.0, d: 1.2, h: 0.7);
    Cel.seg(c, x0 + dx * 0.3 + nx * 0.8, y0 + dy * 0.3 + ny * 0.8, x0 + dx * 0.3 - nx * 0.8, y0 + dy * 0.3 - ny * 0.8,
        0xFF8A7E6A, 0.8);
  }

  // ================================================================ golem
  static const int _stone = 0xFF7E7A6E;
  static const int _moss = 0xFF5E8E3A;

  static void _golem(Canvas c, double t, double w, double mv, double e) {
    final s1 = math.sin(w) * mv;
    Rig.d(c, _gFoot(), -15 + s1 * 5, -16, useRim: false);
    Rig.d(c, _gFoot(), -15 - s1 * 5, 16, useRim: false);
    c.save();
    c.rotate(math.sin(w) * 0.04 * mv);
    c.translate(-3 * e, 0);
    Rig.d(c, _gBody(), 0, 0, sx: 1 + math.sin(t * 1.6) * 0.012);
    Rig.d(c, _gHead(), 23 - 4 * e, 0, sx: 1.25, sy: 1.25);
    for (final s in _sides) {
      final swing = s1 * 7 * s;
      final fx = 20 + swing + (7 - 20 - swing) * e, fy = s * (34 + (19 - 34) * e);
      const shx = 2.0;
      final shy = s * 23;
      final dx = fx - shx, dy = fy - shy;
      final len = math.sqrt(dx * dx + dy * dy);
      Rig.d(c, _gArm(), shx, shy, rot: math.atan2(dy, dx), sx: math.max(0.2, len / 18), sy: 1 + 0.2 * e);
      Rig.d(c, _gShoulder(), shx, shy, sy: s);
      if (e > 0.03) Fx.shadow(c, fx + Rig.dx * (2 + 9 * e), fy + Rig.dy * (2 + 9 * e), 11, 10, 0.7 * e);
      final fs = 1 + 0.45 * e;
      Rig.d(c, _gFist(), fx, fy, sx: fs, sy: s * fs);
    }
    final pu = 0.5 + 0.5 * math.sin(t * 2.2);
    Fx.glow(c, -5, 0, 13 + pu * 3 + e * 12, 0x5CFFC8, 0.4 + 0.45 * e);
    Fx.glow(c, 30.5 - 4 * e, 0, 7 + 2 * e, 0x5CFFC8, 0.95);
    c.restore();
  }

  static Sprite _gFoot() => _g('g_foot', const Rect.fromLTRB(-12, -11, 13, 11), (c) {
        final p = Bk.poly([10, -6, 7, -9, -7, -8.5, -10, -5, -10, 5, -7, 8.5, 7, 9, 10, 6]);
        Cel.part(c, p, darkC(_stone, 0.12), d: 2.4, h: 1.2);
        for (final yy in const [-4.0, 0.0, 4.0]) {
          Cel.seg(c, 6.5, yy, 10, yy * 1.1, kInk, 0.8);
        }
      }, 2.5);

  static Sprite _gBody() => _g('g_body', const Rect.fromLTRB(-31, -27, 25, 27), (c) {
        final b1 = Bk.poly([21, -14, 15, -23, -8, -25, -25, -19, -28, 0, -25, 19, -8, 25, 15, 23, 21, 14]);
        Cel.part(c, b1, darkC(_stone, 0.16), d: 3.6, h: 1.6);
        for (final s in _sides) {
          Cel.seg(c, 4, s * 23.6, 3, s * 19, kInk, 0.9);
          Cel.seg(c, -16, s * 22, -15, s * 17, kInk, 0.9);
        }
        Cel.seg(c, -26, -6, -21, -6, kInk, 0.9);
        final b2 = Bk.poly([16, -11, 11, -18, -6, -19.5, -20, -14.5, -22, 1, -19, 15, -5, 19, 11, 17.5, 16.5, 10]);
        Cel.part(c, b2, _stone, d: 3, h: 1.6);
        Cel.seg(c, -2, -19, -3, -11, kInk, 0.9);
        Cel.seg(c, 9, 17.5, 8, 10, kInk, 0.9);
        Cel.stroke(c, Bk.poly([-16, 8, -11, 8, -11, 12, -6, 12, -6, 8], close: false), darkC(_stone, 0.35), 0.8);
        final b3 = Bk.poly([8, -8, 4, -12.5, -9, -13, -15, -8, -16, 0, -15, 8, -9, 13, 4, 12.5, 8.5, 8]);
        Cel.part(c, b3, lightC(_stone, 0.08), d: 2.6, h: 1.4);
        // carved spiral
        Cel.stroke(c, Bk.curve([-12, -6, -12, -10, -7, -10.5, -4, -8]), darkC(_stone, 0.35), 0.8);
        // cracks + core rune
        for (final cr in const [
          [-4.0, 0.0, 2.0, -5.0, 6.0, -4.0],
          [-4.0, 0.0, -9.0, 5.0, -13.0, 4.0],
          [-4.0, 0.0, 1.0, 6.0, 0.0, 11.0],
          [-4.0, 0.0, -10.0, -4.0, -11.0, -9.0],
        ]) {
          Cel.emitLine(c, Bk.poly(cr, close: false), 0x5CFFC8, 0.7);
        }
        Cel.part(c, Bk.circle(-4, 0, 5.6), 0xFF1C3632, ow: 1.0, d: 0, h: 0);
        Cel.emit(c, Bk.circle(-4, 0, 4), 0x5CFFC8, 2.2);
        Cel.stroke(c, Bk.poly([-4, -2.6, -4, 2.6], close: false), 0xFF0E4A3C, 0.8);
        Cel.stroke(c, Bk.poly([-5.8, -1.4, -4, 0, -2.2, -1.4], close: false), 0xFF0E4A3C, 0.8);
        // moss
        final rng = ArtRng(44);
        for (final m in const [
          [-14.0, -15.0, 6.0],
          [-20.0, 9.0, 5.0],
          [6.0, -15.0, 4.0],
          [-10.0, 15.0, 4.6],
        ]) {
          final bl = Bk.blob(m[0], m[1], m[2], rng, n: 9, wobble: 0.25);
          Cel.part(c, bl, _moss, ow: 1.0, d: 1.6, h: 0.9);
          for (var i = 0; i < 3; i++) {
            final ax = m[0] + rng.signed() * m[2] * 0.6, ay = m[1] + rng.signed() * m[2] * 0.6;
            Cel.seg(c, ax, ay, ax + rng.signed() * 2, ay + 2.5, darkC(_moss, 0.3), 0.6);
          }
        }
        for (var i = 0; i < 5; i++) {
          final lf = Bk.leaf(-17, -12, -2.2 + i * 0.5, 7, 1.8);
          Cel.part(c, lf, 0xFF7AAE48, ow: 0.7, d: 0.8, h: 0.5);
        }
      }, 2.5);

  static Sprite _gHead() => _g('g_head', const Rect.fromLTRB(-10, -11, 11, 11), (c) {
        final h = Bk.poly([7.5, -5.5, 4.5, -8.4, -5, -8, -7.6, -4, -7.6, 4, -5, 8, 4.5, 8.4, 7.5, 5.5]);
        Cel.part(c, h, lightC(_stone, 0.12), d: 2.4, h: 1.2);
        Cel.fill(c, Bk.poly([3.6, -8, 7.5, -5.5, 7.5, 5.5, 3.6, 8]), darkC(_stone, 0.25));
        Cel.emit(c, Path()..addRRect(RRect.fromLTRBR(5.2, -5, 6.8, 5, const Radius.circular(0.8))), 0x5CFFC8, 1.6);
        Cel.seg(c, -3, -8, -1, -2, kInk, 0.8);
        Cel.part(c, Bk.oval(-4.5, 3, 2.6, 3), _moss, ow: 0.8, d: 1, h: 0.6);
      }, 3);

  static Sprite _gShoulder() => _g('g_shoulder', const Rect.fromLTRB(-15, -15, 15, 15), (c) {
        final p = Bk.poly([12, -3, 9, -9.5, 2, -12.5, -6, -11, -12, -5, -12.5, 3, -8, 10, 1, 12.5, 9, 9]);
        Cel.part(c, p, _stone, d: 3.2, h: 1.6);
        Cel.seg(c, -1, -12, 1, -4, kInk, 0.9);
        Cel.seg(c, 1, -4, 8, 2, kInk, 0.8);
        final rng = ArtRng(9);
        Cel.part(c, Bk.blob(-3, 5, 5.5, rng, n: 9, wobble: 0.25), _moss, ow: 0.9, d: 1.4, h: 0.8);
        Cel.emit(c, Bk.circle(5, -4, 1.3), 0x5CFFC8, 1.2);
      }, 2.5);

  static Sprite _gArm() => _g('g_arm', const Rect.fromLTRB(-2, -9, 20, 9), (c) {
        final p = Bk.poly([0, -7, 16, -6, 18.5, 0, 16, 6, 0, 7]);
        Cel.part(c, p, darkC(_stone, 0.06), d: 2.6, h: 1.3);
        Cel.seg(c, 8.5, -6.6, 8, 6.6, kInk, 0.9);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(11, -6.3, 13.6, 6.3)), _moss, ow: 0.8, d: 0.9, h: 0.5);
      }, 2.5);

  static Sprite _gFist() => _g('g_fist', const Rect.fromLTRB(-14, -14, 14, 14), (c) {
        final p = Bk.poly([10.5, -8, 12.5, 0, 10.5, 8, 2, 11.5, -8, 10.5, -11.5, 4, -11.5, -4, -8, -10.5, 2, -11.5]);
        Cel.part(c, p, lightC(_stone, 0.05), d: 3, h: 1.6);
        for (final yy in const [-5.5, 0.0, 5.5]) {
          Cel.seg(c, 6, yy, 12, yy * 1.05, kInk, 1.0);
        }
        Cel.seg(c, -2, -11, -3, 11, darkC(_stone, 0.35), 0.8);
        Cel.emitLine(c, Bk.poly([-6, -3, -4, 0, -6, 3], close: false), 0x5CFFC8, 0.8);
      }, 2.5);

  // ================================================================ wisp
  static void _wisp(Canvas c, double t, double mv, double e) {
    c.scale(1.12);
    final fl = 1 + 0.14 * e;
    final wave = math.sin(t * 3.3) * 0.25 + math.sin(t * 1.7) * 0.1;
    Rig.d(c, _wTail(), -5, 0, rot: math.sin(t * 2.1) * 0.12, sx: 1 + 0.25 * mv, ky: wave, useRim: false, drop: false);
    Fx.glow(c, 2, 0, 27 * fl, 0x3FE0F0, 0.3 + 0.2 * e);
    for (final s in _sides) {
      Rig.d(c, _wArm(), 0, s * 10.5, rot: s * (1.25 + math.sin(t * 4.2 + s) * 0.3) - 0.3 * e * s, useRim: false, drop: false);
    }
    final fz = fl * (1 + math.sin(t * 5.3) * 0.035);
    Rig.d(c, _wHead(e > 0.25), 0, 0, sx: fz, sy: fz, drop: false);
    for (final s in _sides) {
      Fx.glow(c, 9 * fz, s * 4.6 * fz, 2.8, 0xE8FFFF, 0.85);
    }
    if (e > 0.02) {
      final ox = 18 + 3 * e;
      Fx.glow(c, ox, 0, 6 + 13 * e, 0x5FF0FF, 0.45 + 0.5 * e);
      Fx.glow(c, ox, 0, 2.5 + 4.5 * e, 0xF0FFFF, 0.95);
      for (var i = 0; i < 4; i++) {
        final an = t * 6 + i * _pi / 2;
        final d = 12 * (1 - e) + 4;
        Fx.glow(c, ox + math.cos(an) * d, math.sin(an) * d, 2, 0xBFFFFF, 0.7);
      }
    }
    for (var i = 0; i < 4; i++) {
      final u = (t * 0.6 + i / 4) % 1.0;
      Fx.glow(c, -10 - u * 26, math.sin(i * 2.4 + t * 2) * 8 * u, 2.2, 0x9FFFFF, 0.6 * (1 - u));
    }
  }

  static Sprite _wTail() => _g('wi_tail', const Rect.fromLTRB(-45, -12, 3, 12), (c) {
        final p = Path()
          ..moveTo(0, -8)
          ..cubicTo(-10, -9, -20, -4.5, -31, -5.5)
          ..quadraticBezierTo(-40, -5.5, -43, -1)
          ..quadraticBezierTo(-36, -1.5, -30, 1)
          ..cubicTo(-20, 4.5, -10, 9, 0, 8)
          ..close();
        Cel.ink(c, p, 0.9);
        Cel.tone(c, p, 0xD022A6C2, d: 2.4, h: 1.2, shC: 0xC00E5878, hiC: 0xD09FFFF4);
        Cel.stroke(c, Bk.curve([-2, 0, -14, 1.5, -26, -1, -38, -2.5]), 0xAAC8FFFA, 1.2);
      });

  static Sprite _wArm() => _g('wi_arm', const Rect.fromLTRB(-2, -4, 12, 4), (c) {
        final p = Bk.leaf(0, 0, 0, 10, 3.2);
        Cel.part(c, p, 0xFF2AB4CC, ow: 0.8, d: 1.2, h: 0.7, hiC: 0xFFA8FFF6);
      });

  static Sprite _wHead(bool open) => _g('wi_head${open ? 'O' : ''}', const Rect.fromLTRB(-21, -17, 17, 17), (c) {
        final p = Path()
          ..moveTo(14, 0)
          ..cubicTo(14, -8.2, 8, -12.8, 1, -12.8)
          ..quadraticBezierTo(-6, -12.8, -9, -10)
          ..lineTo(-16.5, -14)
          ..lineTo(-11.8, -6.6)
          ..lineTo(-19.5, -4)
          ..lineTo(-12.4, -1)
          ..lineTo(-19, 3.6)
          ..lineTo(-11.8, 6.6)
          ..lineTo(-16.5, 14)
          ..lineTo(-9, 10)
          ..quadraticBezierTo(-6, 12.8, 1, 12.8)
          ..cubicTo(8, 12.8, 14, 8.2, 14, 0)
          ..close();
        Cel.part(c, p, 0xFF22A6C2, d: 3.4, h: 1.8, shC: 0xFF0E5878, hiC: 0xFFA8FFF6);
        Cel.fill(c, Bk.oval(2.5, 0, 8.6, 8.8), 0xFF6FE8E4);
        Cel.fill(c, Bk.oval(1.2, 0, 4.8, 5.2), 0xFFE6FFFC);
        Cel.spec(c, 5, -7.4, 2.4, 1.1, 0.4);
        for (final s in _sides) {
          c.save();
          c.translate(8.6, s * 4.6);
          c.rotate(s * 0.35);
          Cel.fill(c, Bk.oval(0, 0, open ? 1.9 : 2.5, 2.3), 0xFF062A34);
          c.restore();
          Cel.fill(c, Bk.circle(9.3, s * 4.4, 0.9), 0xFFFFFFFF);
          Cel.stroke(c, Bk.curve([5.6, s * 2.2, 6.4, s * 4.6, 6.2, s * 7.4]), 0xFF062A34, 1.1);
        }
        if (open) {
          Cel.fill(c, Bk.oval(12.2, 0, 2.6, 3.8), 0xFF062A34);
          Cel.fill(c, Bk.oval(12.4, 0, 1.4, 2.2), 0xFFBFFFFF);
        } else {
          final m = Path()
            ..moveTo(11.4, -4.2)
            ..lineTo(12.6, -2.6)
            ..lineTo(12.2, -1.2)
            ..lineTo(13.3, 0)
            ..lineTo(12.2, 1.2)
            ..lineTo(12.6, 2.6)
            ..lineTo(11.4, 4.2)
            ..quadraticBezierTo(13.8, 0, 11.4, -4.2)
            ..close();
          Cel.fill(c, m, 0xFF062A34);
        }
      });

  // ================================================================ colossus
  static const int _ancient = 0xFF8C8472;
  static const int _bronze = 0xFFB08A48;
  static const List<double> _cracks = [-30, -30, -4, -12, 10, -26, -40, 20, -20, 10, -6, 30, -50, -4, -36, 4];

  static void _colossus(Canvas c, double t, double w, double mv, double e) {
    final s1 = math.sin(w) * mv;
    Rig.d(c, _cFoot(), -44 + s1 * 8, -31, useRim: false);
    Rig.d(c, _cFoot(), -44 - s1 * 8, 31, useRim: false);
    c.save();
    c.rotate(math.sin(w) * 0.03 * mv);
    c.translate(-6 * e, 0);
    Rig.d(c, _cBody(), 0, 0, sy: 1 + math.sin(t * 1.2) * 0.01);
    Rig.d(c, _cHead(), 44 - 6 * e, 0, rot: math.sin(t * 0.6) * 0.05 * (1 - e), sx: 1.3, sy: 1.3);
    for (final s in _sides) {
      final swing = s1 * 9 * s;
      final fx = 58 + swing + (16 - 58 - swing) * e, fy = s * (67 + (38 - 67) * e);
      const shx = 8.0;
      final shy = s * 51;
      final dx = fx - shx, dy = fy - shy;
      final len = math.sqrt(dx * dx + dy * dy);
      Rig.d(c, _cArm(), shx, shy, rot: math.atan2(dy, dx), sx: math.max(0.2, len / 36), sy: 1.1 + 0.2 * e);
      Rig.d(c, _cShoulder(), shx, shy, sx: 0.86, sy: s * 0.86);
      if (e > 0.03) Fx.shadow(c, fx + Rig.dx * (3 + 14 * e), fy + Rig.dy * (3 + 14 * e), 20, 18, 0.7 * e);
      final fs = 1.12 + 0.4 * e;
      Rig.d(c, _cFist(), fx, fy, sx: fs, sy: s * fs);
    }
    final pu = 0.5 + 0.5 * math.sin(t * 1.8);
    for (var i = 0; i < _cracks.length; i += 2) {
      Fx.glow(c, _cracks[i], _cracks[i + 1], 9 + 8 * e, 0xFFA030, 0.16 + 0.12 * pu + 0.55 * e);
    }
    Fx.glow(c, -14, 0, 26 + 14 * e, 0xFF9A30, 0.1 + 0.3 * e);
    for (final s in _sides) {
      Fx.glow(c, 63.5 - 6 * e, s * 7.8, 7 + 2 * e, 0xFFC050, 1.0);
    }
    c.restore();
  }

  static Sprite _cFoot() => _g('c_foot', const Rect.fromLTRB(-19, -18, 21, 18), (c) {
        final p = Bk.poly([14, -10, 9, -15, -10, -14.5, -15.5, -9, -15.5, 9, -10, 14.5, 9, 15, 14, 10]);
        Cel.part(c, p, darkC(_ancient, 0.14), d: 3.4, h: 1.6);
        for (final yy in const [-7.0, 0.0, 7.0]) {
          Cel.part(c, Bk.oval(16, yy, 3.4, 3), darkC(_ancient, 0.05), ow: 0.9, d: 1, h: 0.6);
        }
        Cel.stroke(c, Bk.circle(-1, 0, 9), _bronze, 1.4);
      }, 2);

  static Sprite _cBody() => _g('c_body', const Rect.fromLTRB(-64, -58, 44, 58), (c) {
        final p = Bk.smooth([40, 0, 34, -30, 14, -50, -14, -54, -40, -44, -56, -22, -60, 0, -56, 22, -40, 44, -14, 54, 14, 50, 34, 30]);
        Cel.part(c, p, _ancient, d: 6.5, h: 3.2);
        // slabs: spine groove + side seams
        Cel.stroke(c, Bk.curve([32, 0, 0, 1.5, -30, -1, -56, 0]), darkC(_ancient, 0.4), 1.6);
        for (final s in _sides) {
          Cel.stroke(c, Bk.curve([24, s * 24, 6, s * 26, -18, s * 30, -40, s * 32]), darkC(_ancient, 0.38), 1.3);
          for (final xx in const [18.0, -6.0, -32.0]) {
            Cel.seg(c, xx, s * 2, xx - 3, s * 26, darkC(_ancient, 0.38), 1.1);
          }
        }
        // carved sigil on the back
        Cel.stroke(c, Bk.circle(-14, 0, 14), darkC(_ancient, 0.4), 1.4);
        Cel.stroke(c, Bk.circle(-14, 0, 9), darkC(_ancient, 0.4), 1.0);
        Cel.emitLine(c, Bk.poly([-14, -6, -14, 6], close: false), 0xFFA030, 1.0);
        Cel.emitLine(c, Bk.poly([-19, -3, -14, 0, -9, -3], close: false), 0xFFA030, 0.9);
        // bronze collar
        final col = Bk.curve([18, -44, 32, -22, 36, 0, 32, 22, 18, 44]);
        Cel.stroke(c, col, kInk, 6.4);
        Cel.stroke(c, col, _bronze, 4.2);
        Cel.stroke(c, Bk.curve([19, -42, 31, -22, 34.6, 0]), 0xFFF0D090, 1.0);
        // rune cracks
        for (var i = 0; i < _cracks.length; i += 6) {
          if (i + 5 >= _cracks.length) break;
          Cel.emitLine(c, Bk.poly(_cracks.sublist(i, i + 6), close: false), 0xFFA030, 1.2);
        }
        Cel.emitLine(c, Bk.poly(const [-50, -4, -36, 4, -30, 14], close: false), 0xFFA030, 1.1);
        // moss carpet, small growth, crystals
        final rng = ArtRng(82);
        for (final m in const [
          [-30.0, -22.0, 15.0],
          [-44.0, -8.0, 10.0],
          [-6.0, -36.0, 9.0],
          [-26.0, 30.0, 9.0],
        ]) {
          Cel.part(c, Bk.blob(m[0], m[1], m[2], rng, n: 11, wobble: 0.22), _moss, d: 2.4, h: 1.2);
          for (var i = 0; i < 6; i++) {
            final ax = m[0] + rng.signed() * m[2] * 0.7, ay = m[1] + rng.signed() * m[2] * 0.7;
            Cel.seg(c, ax, ay, ax + rng.signed() * 2.4, ay - 2.8, 0xFF9CC860, 0.7);
          }
        }
        for (final tr in const [
          [-36.0, -26.0, 7.0],
          [-22.0, -30.0, 5.6],
          [-46.0, -14.0, 5.0],
        ]) {
          Bk.ao(c, Bk.circle(tr[0] + 2, tr[1] + 2.6, tr[2]), blur: 2.5, a: 0.6);
          Cel.part(c, Bk.blob(tr[0], tr[1], tr[2], rng, n: 9, wobble: 0.18), 0xFF3E6A34, d: 2.4, h: 1.2, hiC: 0xFF8CC060);
        }
        for (final cr in const [
          [-44.0, 28.0, -0.6, 9.0],
          [-38.0, 33.0, 0.3, 7.0],
          [-49.0, 22.0, -1.2, 6.0],
        ]) {
          c.save();
          c.translate(cr[0], cr[1]);
          c.rotate(cr[2]);
          final sh = Bk.poly([cr[3], 0, cr[3] * 0.4, -2.6, -2, -2.2, -2, 2.2, cr[3] * 0.4, 2.6]);
          Cel.part(c, sh, 0xFFFFB040, ow: 0.9, d: 1.4, h: 0.8, shC: 0xFFB0581A, hiC: 0xFFFFF0B0);
          c.restore();
        }
      }, 2);

  static Sprite _cHead() => _g('c_head', const Rect.fromLTRB(-28, -30, 24, 30), (c) {
        for (final s in _sides) {
          final hp = Path()
            ..moveTo(0, s * 10)
            ..quadraticBezierTo(-10, s * 22, -26, s * 26)
            ..quadraticBezierTo(-14, s * 17, -6, s * 6)
            ..close();
          Cel.part(c, hp, darkC(_ancient, 0.25), d: 2, h: 1.1);
        }
        final h = Bk.poly([18, -8, 20.5, 0, 18, 8, 8, 14, -8, 13, -14, 6, -14, -6, -8, -13, 8, -14]);
        Cel.part(c, h, lightC(_ancient, 0.08), d: 3, h: 1.6);
        Cel.fill(c, Bk.poly([12, -12, 18, -8, 20.5, 0, 18, 8, 12, 12, 14, 0]), darkC(_ancient, 0.22));
        final band = Path()..addArc(Rect.fromCircle(center: const Offset(-2, 0), radius: 11), _pi * 0.55, _pi * 0.9);
        Cel.stroke(c, band, kInk, 4.2);
        Cel.stroke(c, band, _bronze, 2.6);
        for (final s in _sides) {
          Cel.fill(c, Bk.oval(14.5, s * 6, 3, 2.2), kInk);
          Cel.emit(c, Bk.oval(15, s * 6, 2, 1.3), 0xFFC050, 1.4);
        }
        Cel.emitLine(c, Bk.poly([18.6, -2.4, 19.4, 0, 18.6, 2.4], close: false), 0xFFA030, 0.6);
        Cel.spec(c, 2, -8, 3, 1.2, 0.3);
      }, 2.5);

  static Sprite _cShoulder() => _g('c_shoulder', const Rect.fromLTRB(-28, -28, 28, 28), (c) {
        final p = Bk.poly([24, -6, 17, -19, 4, -25, -12, -22, -23, -11, -24, 6, -16, 19, 2, 25, 17, 19]);
        Cel.part(c, p, _ancient, d: 5, h: 2.4);
        final band = Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 16), -0.9, 2.2);
        Cel.stroke(c, band, kInk, 5);
        Cel.stroke(c, band, _bronze, 3.2);
        Cel.stroke(c, Bk.poly([-4, -23, 0, -10, 10, -6], close: false), darkC(_ancient, 0.4), 1.1);
        final rng = ArtRng(5);
        Cel.part(c, Bk.blob(-6, 8, 11, rng, n: 10, wobble: 0.24), _moss, d: 2, h: 1);
        for (var i = 0; i < 5; i++) {
          final ax = -6 + rng.signed() * 7, ay = 8 + rng.signed() * 7;
          Cel.seg(c, ax, ay, ax + rng.signed() * 2, ay - 2.6, 0xFF9CC860, 0.7);
        }
        Cel.emit(c, Bk.circle(10, -8, 2), 0xFFA030, 1.6);
      }, 2);

  static Sprite _cArm() => _g('c_arm', const Rect.fromLTRB(-2, -16, 38, 16), (c) {
        final p = Bk.poly([0, -13, 32, -11, 36, 0, 32, 11, 0, 13]);
        Cel.part(c, p, darkC(_ancient, 0.08), d: 4, h: 2);
        Cel.seg(c, 15, -12, 14, 12, kInk, 1.0);
        Cel.part(c, Path()..addRect(const Rect.fromLTRB(24, -11.6, 28.6, 11.6)), _bronze, ow: 1.0, d: 1.4, h: 0.8);
        Cel.emitLine(c, Bk.poly([6, -4, 10, 0, 6, 4], close: false), 0xFFA030, 0.9);
      }, 2);

  static Sprite _cFist() => _g('c_fist', const Rect.fromLTRB(-25, -25, 26, 25), (c) {
        final p = Bk.poly([19, -14, 22.5, 0, 19, 14, 4, 21, -14, 19, -21, 7, -21, -7, -14, -19, 4, -21]);
        Cel.part(c, p, lightC(_ancient, 0.04), d: 4.6, h: 2.2);
        for (final yy in const [-10.0, -3.4, 3.4, 10.0]) {
          Cel.seg(c, 11, yy, 21, yy * 1.04, kInk, 1.4);
        }
        final band = Bk.curve([8, -19, 12, 0, 8, 19]);
        Cel.stroke(c, band, kInk, 5.4);
        Cel.stroke(c, band, _bronze, 3.4);
        Cel.stroke(c, Bk.curve([8.6, -18, 11.4, -6]), 0xFFF0D090, 1.0);
        Cel.emitLine(c, Bk.poly([-10, -6, -5, 0, -10, 6], close: false), 0xFFA030, 1.2);
        Cel.spec(c, 2, -14, 4, 1.4, 0.2);
      }, 2);

  // ================================================================ wyrm
  static const int _scale = 0xFF6A4AA8;
  static const int _plate = 0xFF9A7CD8;
  static const int _bone = 0xFFD6CBB6;
  static const int _scaleHi = 0xFFC4ACF0;
  static const int _scaleLine = 0xFF3A2A7A;
  static const int _tailN = 11;

  static void _wyrm(Canvas c, double t, double w, double mv, double e) {
    final fl = math.sin(t * 2.0 + w * 0.3);
    final br = 1 + math.sin(t * 1.4) * 0.015;
    // wings (under the body)
    for (final s in _sides) {
      Rig.d(c, _yWing(), 2, s * 13,
          rot: s * (0.07 * fl - 0.4 * e), sx: 1 + 0.06 * e, sy: s * (0.84 + 0.16 * (0.5 + 0.5 * fl) + 0.08 * e));
    }
    // tail chain, tip first
    final phase = t * 1.9 + w * 0.6;
    for (var i = _tailN - 1; i >= 0; i--) {
      final x0 = -26 - i * 11.5;
      final y0 = (2 + i * 1.4) * math.sin(phase - i * 0.6);
      final xn = -26 - (i + 1) * 11.5;
      final yn = (2 + (i + 1) * 1.4) * math.sin(phase - (i + 1) * 0.6);
      final an = math.atan2(y0 - yn, x0 - xn);
      final sc = 1 - i * 0.065;
      if (i == _tailN - 1) {
        Rig.d(c, _yTip(), xn + 4, yn, rot: an);
      }
      Rig.d(c, _ySeg(), x0, y0, rot: an, sx: sc, sy: sc);
    }
    // hind claws
    for (final s in _sides) {
      Rig.d(c, _yLeg(), -18, s * 16, rot: s * 0.9, useRim: false);
      Rig.d(c, _yLeg(), 14, s * 15, rot: s * 0.5, useRim: false);
    }
    Rig.d(c, _yBody(), 0, 0, sy: br);
    // neck + head (pulled back while winding up)
    final pull = -11 * e;
    for (var j = 0; j < 3; j++) {
      final nx = 26 + j * 10 + pull * (j + 1) / 3;
      final ny = math.sin(t * 1.3 + j * 0.7) * 1.6 * (j + 1) * (1 - e);
      Rig.d(c, _ySeg(), nx, ny, sx: 0.86 - j * 0.06, sy: 0.86 - j * 0.06);
    }
    final hx = 56 + pull, hy = math.sin(t * 1.3 + 2.1) * 5 * (1 - e);
    final hr = math.sin(t * 1.1) * 0.06 * (1 - e);
    Rig.d(c, _yHead(e > 0.25), hx, hy, rot: hr);
    // eyes + violet fire
    final ch = math.cos(hr), sh = math.sin(hr);
    for (final s in _sides) {
      Fx.glow(c, hx + 12 * ch - s * 6.2 * sh, hy + 12 * sh + s * 6.2 * ch, 4.5 + 2 * e, 0xE0A8FF, 1.0);
    }
    final fx = hx + 31 * ch, fy = hy + 31 * sh;
    final fk = 0.5 + 0.5 * math.sin(t * 11) * math.sin(t * 6.3);
    Fx.glow(c, fx, fy, 7 + fk * 3 + e * 22, 0xA050FF, 0.45 + 0.5 * e);
    Fx.glow(c, fx, fy, 2.5 + e * 7, 0xF0D8FF, 0.6 + 0.4 * e);
    for (var i = 0; i < 3; i++) {
      final u = (t * 0.9 + i / 3) % 1.0;
      Fx.glow(c, fx - u * 18, fy + (i - 1) * 4 * u, 3 + u * 4, 0x8A40E0, 0.35 * (1 - u));
    }
    Fx.glow(c, 0, 0, 40, 0x6A30C0, 0.08 + 0.1 * e);
  }

  static Sprite _ySeg() => _g('y_seg', const Rect.fromLTRB(-14, -14, 14, 14), (c) {
        Cel.part(c, Bk.oval(0, 0, 11.5, 10.5), _scale, d: 2.8, h: 1.4, hiC: _scaleHi);
        Cel.part(c, Bk.poly([8, 0, 1, -4.4, -8, 0, 1, 4.4]), _plate, ow: 0.9, d: 1.4, h: 0.8);
        Cel.part(c, Bk.poly([6, 0, -9, -1.6, -11.5, 0, -9, 1.6]), _bone, ow: 0.8, d: 0.8, h: 0.5);
        for (final s in _sides) {
          Cel.stroke(c, Bk.curve([4, s * 6.5, 0, s * 8.6, -5, s * 7]), _scaleLine, 0.8);
        }
      }, 2.5);

  static Sprite _yTip() => _g('y_tip', const Rect.fromLTRB(-26, -10, 4, 10), (c) {
        final p = Path()
          ..moveTo(2, 0)
          ..quadraticBezierTo(-8, -9, -24, -1.5)
          ..lineTo(-15, 0)
          ..lineTo(-24, 1.5)
          ..quadraticBezierTo(-8, 9, 2, 0)
          ..close();
        Cel.part(c, p, _plate, d: 2, h: 1.1);
        Cel.emitLine(c, Bk.curve([0, 0, -10, -2.5, -20, -1.4]), 0xB070FF, 0.7);
        Cel.emitLine(c, Bk.curve([0, 0, -10, 2.5, -20, 1.4]), 0xB070FF, 0.7);
      }, 2.5);

  static Sprite _yLeg() => _g('y_leg', const Rect.fromLTRB(-3, -7, 16, 7), (c) {
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-1, -3.4, 9, 3.4, const Radius.circular(3))), _scale,
            d: 1.4, h: 0.8, hiC: _scaleHi);
        for (final yy in const [-3.2, 0.0, 3.2]) {
          final cl = Bk.poly([8, yy - 1.2, 14.5, yy * 1.4, 8, yy + 1.2]);
          Cel.part(c, cl, _bone, ow: 0.7, d: 0.6, h: 0.4);
        }
      }, 2.5);

  static Sprite _yBody() => _g('y_body', const Rect.fromLTRB(-38, -27, 32, 27), (c) {
        final p = Bk.smooth([28, 0, 22, -15, 6, -22, -14, -20, -30, -12, -35, 0, -30, 12, -14, 20, 6, 22, 22, 15]);
        Cel.part(c, p, _scale, d: 4.4, h: 2.2, hiC: _scaleHi);
        for (final s in _sides) {
          Cel.part(c, Bk.oval(6, s * 15, 8, 6), lightC(_scale, 0.06), ow: 0.9, d: 1.6, h: 0.9, hiC: _scaleHi);
        }
        for (var i = 0; i < 6; i++) {
          final xx = 20 - i * 9.0;
          Cel.part(c, Bk.poly([xx + 4.6, 0, xx, -4.2, xx - 4.6, 0, xx, 4.2]), _plate, ow: 0.9, d: 1.4, h: 0.8);
          if (i > 0) Cel.emitLine(c, Bk.poly([xx + 4.6, -1, xx + 4.6, 1], close: false), 0xB070FF, 0.6);
          Cel.part(c, Bk.poly([xx + 2, 0, xx - 6, -1.4, xx - 7.6, 0, xx - 6, 1.4]), _bone, ow: 0.7, d: 0.7, h: 0.4);
        }
        for (final s in _sides) {
          for (var i = 0; i < 5; i++) {
            final xx = 14 - i * 9.0;
            Cel.stroke(c, Bk.curve([xx + 3, s * 8, xx, s * 11, xx - 4, s * 9]), _scaleLine, 0.9);
          }
        }
      }, 2);

  static Sprite _yHead(bool open) => _g('y_head${open ? 'O' : ''}', const Rect.fromLTRB(-30, -24, 38, 24), (c) {
        for (final s in _sides) {
          final hp = Path()
            ..moveTo(-1, s * 6)
            ..quadraticBezierTo(-12, s * 10, -27, s * 18.5)
            ..quadraticBezierTo(-14, s * 13, -6, s * 2.5)
            ..close();
          Cel.part(c, hp, _bone, d: 1.8, h: 1);
          Cel.seg(c, -11, s * 10.4, -12.6, s * 8, 0xFF8A7E6A, 0.8);
          for (var i = 0; i < 3; i++) {
            final xx = -2.0 - i * 3.6;
            Cel.part(c, Bk.poly([xx + 1.6, s * 8.6, xx - 3, s * 13, xx - 1.4, s * 8.2]), _plate, ow: 0.7, d: 0.6, h: 0.3);
          }
        }
        final sk = Path()
          ..moveTo(-6, -9)
          ..quadraticBezierTo(6, -11.4, 16, -7.4)
          ..quadraticBezierTo(26, open ? -6.6 : -4.6, 32.4, open ? -4.2 : -2)
          ..quadraticBezierTo(34.2, 0, 32.4, open ? 4.2 : 2)
          ..quadraticBezierTo(26, open ? 6.6 : 4.6, 16, 7.4)
          ..quadraticBezierTo(6, 11.4, -6, 9)
          ..quadraticBezierTo(-10, 0, -6, -9)
          ..close();
        Cel.part(c, sk, _scale, d: 2.8, h: 1.4, hiC: _scaleHi);
        Cel.part(c, Bk.poly([24, 0, 14, -3.6, 0, -4.4, -6, 0, 0, 4.4, 14, 3.6]), _plate, ow: 0.9, d: 1.4, h: 0.8);
        for (final s in _sides) {
          Cel.fill(c, Bk.oval(12, s * 6.2, 2.6, 1.5), kInk);
          Cel.emit(c, Bk.oval(12.3, s * 6.2, 1.8, 1.0), 0xD090FF, 1.2);
          Cel.part(c, Bk.poly([8, s * 7.6, 14, s * 8.6, 17, s * 6.6]), lightC(_scale, 0.08), ow: 0.7, d: 0.6, h: 0.3);
          for (var i = 0; i < 4; i++) {
            final xx = 19.0 + i * 3.2;
            final yy = (open ? 5.6 : 4.4) - i * 0.5;
            Cel.part(c, Bk.poly([xx, s * yy, xx + 1.2, s * (yy + 1.8), xx + 2, s * yy]), 0xFFF0E8F4, ow: 0.4, d: 0.3, h: 0.2);
          }
          Cel.fill(c, Bk.oval(29.6, s * 1.7, 1.1, 0.7), kInk);
        }
        if (open) {
          final m = Path()
            ..moveTo(19, 0)
            ..lineTo(34, -4.2)
            ..lineTo(34, 4.2)
            ..close();
          Cel.fill(c, m, 0xFF2A0A40);
          Cel.emit(c, Bk.poly([22, 0, 33, -2.6, 33, 2.6]), 0xC080FF, 2);
        }
      }, 2.5);

  static Sprite _yWing() => _g('y_wing', const Rect.fromLTRB(-76, -6, 18, 124), (c) {
        const wx = 8.0, wy = 52.0;
        const tips = [-6.0, 118.0, -38.0, 104.0, -62.0, 76.0, -68.0, 40.0];
        final m = Path()
          ..moveTo(0, 0)
          ..lineTo(wx, wy)
          ..lineTo(tips[0], tips[1]);
        for (var i = 1; i < 4; i++) {
          final x0 = tips[(i - 1) * 2], y0 = tips[(i - 1) * 2 + 1];
          final x1 = tips[i * 2], y1 = tips[i * 2 + 1];
          m.quadraticBezierTo((x0 + x1) / 2 + (wx - (x0 + x1) / 2) * 0.3, (y0 + y1) / 2 + (wy - (y0 + y1) / 2) * 0.3, x1, y1);
        }
        m
          ..quadraticBezierTo(-46, 22, -30, 6)
          ..quadraticBezierTo(-14, 6, 0, 0)
          ..close();
        Cel.ink(c, m, 1.3);
        // membrane: deep plum at the bones (arm and wrist) to bright orchid
        // at the trailing edge, then the cel crescents over it
        c.drawPath(
            m,
            Paint()
              ..shader = rg(const Offset(wx - 4, wy - 10), 84, const [
                Color(0xFF5A1E6E),
                Color(0xFF5A1E6E),
                Color(0xFF8E32A4),
                Color(0xFFC84BD0),
              ], const [
                0,
                0.2,
                0.55,
                0.92
              ]));
        Cel.fill(c, Path.combine(PathOperation.difference, m, m.shift(Offset(Cel.lx * 6, Cel.ly * 6))), 0x662B1D6C);
        Cel.fill(c, Path.combine(PathOperation.difference, m, m.shift(Offset(-Cel.lx * 3, -Cel.ly * 3))), 0x88F4B0F0);
        // leading-edge finger (bone), then three darker finger bones
        for (var i = 0; i < 4; i++) {
          final f = Bk.curve([wx, wy, (wx + tips[i * 2]) / 2 + 3, (wy + tips[i * 2 + 1]) / 2, tips[i * 2], tips[i * 2 + 1]]);
          if (i == 0) {
            Cel.stroke(c, f, kInk, 3.2);
            Cel.stroke(c, f, 0xFF6A4AA8, 1.8);
          } else {
            Cel.stroke(c, f, withA(0xFF2A0C38, 0.9), 2.6);
            Cel.stroke(c, f, 0xFF431656, 1.3);
          }
        }
        final arm = Bk.curve([0, 0, 6, 26, wx, wy]);
        Cel.stroke(c, arm, kInk, 6);
        Cel.stroke(c, arm, 0xFF6A4AA8, 3.8);
        Cel.stroke(c, Bk.curve([-1, 2, 4.4, 26, 6.6, 50]), 0xFFC4ACF0, 0.9);
        Cel.part(c, Bk.poly([wx + 1, wy - 2, wx + 9, wy - 5, wx + 3, wy + 2]), _bone, ow: 0.8, d: 0.8, h: 0.4);
      }, 2);
}
