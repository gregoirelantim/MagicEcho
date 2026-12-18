// 5v5 lane art: minions (melee, caster, siege, super, the summoned ram),
// turrets (standing, disarmed, rubble) and the nexus. Same rules as the
// other art files: the static parts are baked once per team colour into
// sprites (outline + cel shading, light from the top-left); only additive
// glows and a few live strokes are drawn per frame.
//
// Minions are baked facing +x and turned by their aim; structures stand
// upright (their height is drawn upward, like the fountain crystal).
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';

class MobaArt {
  MobaArt._();

  static final Map<int, Sprite> _c = {};
  static final Paint _sp = Paint()..filterQuality = FilterQuality.low;
  static final Paint _addS = Paint()
    ..isAntiAlias = true
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Paint _f = Paint()..isAntiAlias = true;
  static const double _pi = math.pi;

  /// Turrets and the nexus are drawn at Wild Rift scale: a turret stands
  /// about 2.5 heroes tall, the nexus spans a whole base plaza.
  static const double _ts = 1.95;
  static const double _ns = 1.6;

  /// Height of a turret's crystal above its foot (bolts start there).
  static const double turretTop = 128 * _ts;

  /// Top of a turret's sprite above its foot (its bar sits over it).
  static const double turretHeight = 152 * _ts;

  /// Top of the nexus crystal above its foot.
  static const double nexusHeight = 210 * _ns;

  static Sprite _g(int kind, int rgb, Rect b, void Function(Canvas c, int rc) f, {double res = 3}) =>
      _c[kind * 0x1000000 + rgb] ??= Sprite.bake(b, (c) => f(c, 0xFF000000 | rgb), res: res);

  // ================================================================ minions

  /// Lane minions are drawn this much larger than their body.
  static const double minionScale = 1.25;

  /// A lane minion. [kind] 0 melee, 1 caster, 2 siege, 3 super, 4 ram.
  /// [walk] gait phase, [attack] wind-up 0..1, [hit] flash 0..1.
  static void minion(Canvas c, int kind, double x, double y, double aim, double time, int rgb,
      {double walk = 0, double move = 0, double attack = 0, double hit = 0}) {
    final bob = math.sin(walk * 2) * 1.6 * move;
    final lunge = attack > 0.7 ? (1 - attack) / 0.3 * 7 : attack * 3;
    final ox = math.cos(aim) * lunge, oy = math.sin(aim) * lunge;
    // lane minions drawn a quarter larger than their body (they read too
    // small next to the heroes)
    final k = kind == 4 ? 1.0 : minionScale;
    final r = const [22.0, 20.0, 30.0, 34.0, 62.0][kind.clamp(0, 4)] * k;
    Fx.shadow(c, x + 3, y + 5, r * 1.05, r * 0.8, 0.75);
    final spr = switch (kind) {
      0 => _g(0, rgb, const Rect.fromLTRB(-30, -30, 34, 30), _melee),
      1 => _g(1, rgb, const Rect.fromLTRB(-30, -28, 40, 28), _caster),
      2 => _g(2, rgb, const Rect.fromLTRB(-38, -32, 50, 32), _siege),
      3 => _g(3, rgb, const Rect.fromLTRB(-44, -44, 46, 44), _brute),
      _ => _g(4, rgb, const Rect.fromLTRB(-70, -56, 86, 56), _ram),
    };
    c.save();
    c.translate(x + ox, y + oy + bob);
    c.rotate(aim);
    if (k != 1) c.scale(k);
    _sp.color = const Color(0xFFFFFFFF);
    spr.draw(c, _sp);
    c.restore();
    // live: caster orb, siege fuse, super crystal, hit flash
    if (kind == 1) {
      final px = x + ox + (math.cos(aim) * 30 - math.sin(aim) * 13) * k;
      final py = y + oy + bob + (math.sin(aim) * 30 + math.cos(aim) * 13) * k;
      Fx.glow(c, px, py, (12 + 6 * attack + math.sin(time * 6) * 1.5) * k, rgb, 0.85);
    } else if (kind == 3) {
      Fx.glow(c, x + ox - math.cos(aim) * 14 * k, y + oy + bob - math.sin(aim) * 14 * k, 20 * k, rgb,
          0.55 + 0.2 * math.sin(time * 3));
    } else if (kind == 4) {
      Fx.glow(c, x + ox, y + oy + bob, 46, rgb, 0.25 + 0.1 * math.sin(time * 2.5));
    }
    if (hit > 0.05) Fx.glow(c, x, y, r * 1.2, 0xFFFFFF, 0.45 * hit);
  }

  static void _melee(Canvas c, int rc) {
    const steel = 0xFFB9C2CC;
    final dark = darkC(rc, 0.35);
    // sword (right side, +y)
    final blade = Bk.poly([2, 13, 28, 12, 31, 14.5, 28, 17, 2, 16]);
    Bk.ol(c, blade, 2.6);
    Bk.lin(c, blade, const Offset(2, 12), const Offset(30, 17), [lightC(steel, 0.5), steel, darkC(steel, 0.3)]);
    Bk.seg(c, 2, 10, 2, 20, 0xFF6B4A2A, 4);
    // body + pauldrons
    final body = Bk.circle(-2, 0, 15);
    Bk.part(c, body, -6, -5, 18, dark);
    for (final s in const [-1.0, 1.0]) {
      final p = Bk.circle(-2, s * 12, 7.5);
      Bk.part(c, p, -4, s * 12 - 3, 9, steel, ow: 2.6);
    }
    // helmet with crest
    final helm = Bk.circle(1, 0, 10);
    Bk.part(c, helm, -2, -3, 12, steel, ow: 3);
    Bk.seg(c, -8, 0, 9, 0, rc, 3.5);
    Bk.spec(c, -2, -4, 3, 2, 0.6);
    // shield (left side, -y)
    final sh = Bk.poly([-4, -15, 8, -15, 10, -21, 4, -27, -6, -24]);
    Bk.ol(c, sh, 2.8);
    Bk.dome(c, sh, 0, -22, 10, rc);
    Bk.line(c, sh, withA(lightC(rc, 0.6), 0.8), 1.3);
  }

  static void _caster(Canvas c, int rc) {
    final robe = Bk.smooth([12, 0, 4, 13, -12, 14, -22, 0, -12, -14, 4, -13]);
    Bk.ol(c, robe, 3);
    Bk.dome(c, robe, -6, -4, 18, darkC(rc, 0.2));
    Bk.line(c, Bk.curve([-18, 0, -6, 0, 6, 0]), withA(lightC(rc, 0.5), 0.6), 2);
    // staff toward the front-right
    Bk.seg(c, -10, 12, 28, 13, 0xFF5A3A22, 3.6);
    Bk.seg(c, -10, 12, 28, 13, 0xFF8A6238, 1.6);
    final orb = Bk.circle(30, 13, 5);
    Bk.part(c, orb, 29, 11, 6, lightC(rc, 0.4), ow: 2.2);
    // hood
    final hood = Bk.circle(2, 0, 9);
    Bk.part(c, hood, -1, -3, 11, darkC(rc, 0.45), ow: 2.8);
    Bk.solid(c, Bk.oval(6, 0, 3.5, 5), 0xFF141018);
    Fx.glow(c, 7, -1.8, 2.2, lightC(rc, 0.6) & 0xFFFFFF, 0.9);
    Fx.glow(c, 7, 1.8, 2.2, lightC(rc, 0.6) & 0xFFFFFF, 0.9);
  }

  static void _siege(Canvas c, int rc) {
    const wood = 0xFF7A5232, iron = 0xFF4A4E58;
    // wheels
    for (final wx in const [-18.0, 12.0]) {
      for (final s in const [-1.0, 1.0]) {
        final w = Bk.oval(wx, s * 21, 9, 5);
        Bk.ol(c, w, 2.6);
        Bk.solid(c, w, 0xFF2E2620);
        Bk.seg(c, wx - 6, s * 21, wx + 6, s * 21, 0xFF5A4636, 1.6);
      }
    }
    // cart
    final cart = Bk.poly([-28, -18, 16, -18, 20, -12, 20, 12, 16, 18, -28, 18]);
    Bk.ol(c, cart, 3.2);
    Bk.dome(c, cart, -10, -8, 30, wood, hi: 0.25);
    for (final px in const [-18.0, -6.0, 6.0]) {
      Bk.seg(c, px, -17, px, 17, darkC(wood, 0.35), 1.4);
    }
    // team banner band
    Bk.solid(c, Bk.poly([-28, -6, -14, -6, -14, 6, -28, 6]), rc);
    Bk.line(c, Bk.poly([-28, -6, -14, -6, -14, 6, -28, 6]), withA(lightC(rc, 0.5), 0.7), 1.2);
    // cannon barrel
    final barrel = Bk.poly([-4, -8, 38, -6.5, 42, -9, 46, -8, 46, 8, 42, 9, 38, 6.5, -4, 8]);
    Bk.ol(c, barrel, 3);
    Bk.lin(c, barrel, const Offset(0, -9), const Offset(0, 9), [lightC(iron, 0.45), iron, darkC(iron, 0.4)]);
    Bk.solid(c, Bk.oval(46, 0, 2.5, 6), 0xFF0E0E12);
    final hub = Bk.circle(0, 0, 9);
    Bk.part(c, hub, -2, -3, 10, iron, ow: 2.6);
    Bk.spec(c, 16, -4, 10, 1.6, 0.5);
  }

  static void _brute(Canvas c, int rc) {
    const stone = 0xFF8C8478;
    // fists forward
    for (final s in const [-1.0, 1.0]) {
      final arm = Bk.smooth([-6, s * 18, 10, s * 26, 26, s * 22, 30, s * 14, 16, s * 10, -2, s * 10]);
      Bk.ol(c, arm, 3.2);
      Bk.dome(c, arm, 10, s * 18 - 4, 16, stone);
      final fist = Bk.circle(28, s * 18, 10);
      Bk.part(c, fist, 25, s * 18 - 4, 12, darkC(stone, 0.1), ow: 3);
    }
    // body
    final body = Bk.smooth([20, 0, 12, 22, -12, 26, -30, 12, -30, -12, -12, -26, 12, -22]);
    Bk.ol(c, body, 3.6);
    Bk.dome(c, body, -8, -8, 32, mixC(stone, rc, 0.22));
    // armour plates in team colour
    for (final s in const [-1.0, 1.0]) {
      final pl = Bk.smooth([4, s * 8, -4, s * 22, -18, s * 20, -14, s * 8]);
      Bk.ol(c, pl, 2.4);
      Bk.dome(c, pl, -6, s * 14 - 3, 12, rc);
    }
    // crystal on the back
    final cr = Bk.poly([-22, 0, -14, -8, -6, 0, -14, 8]);
    Bk.ol(c, cr, 2.6);
    Bk.lin(c, cr, const Offset(-22, -8), const Offset(-6, 8), [lightC(rc, 0.7), rc, darkC(rc, 0.3)]);
    // head
    final head = Bk.circle(10, 0, 9);
    Bk.part(c, head, 7, -3, 11, stone, ow: 3);
    Fx.glow(c, 15, -3, 2.4, lightC(rc, 0.6) & 0xFFFFFF, 1);
    Fx.glow(c, 15, 3, 2.4, lightC(rc, 0.6) & 0xFFFFFF, 1);
  }

  static void _ram(Canvas c, int rc) {
    const stone = 0xFF8E8578;
    // legs
    for (final lx in const [-30.0, 18.0]) {
      for (final s in const [-1.0, 1.0]) {
        final leg = Bk.oval(lx, s * 34, 11, 8);
        Bk.part(c, leg, lx - 2, s * 34 - 3, 12, darkC(stone, 0.25), ow: 3);
      }
    }
    // body
    final body = Bk.smooth([40, 0, 26, 32, -20, 38, -54, 20, -58, 0, -54, -20, -20, -38, 26, -32]);
    Bk.ol(c, body, 4.2);
    Bk.dome(c, body, -14, -12, 56, stone, hi: 0.3);
    // runes in team colour along the back
    for (var i = 0; i < 4; i++) {
      final rx = -40 + i * 18.0;
      Bk.solid(c, Bk.poly([rx, -4, rx + 6, 0, rx, 4, rx - 6, 0]), rc);
    }
    Bk.line(c, Bk.curve([-50, -10, -10, -22, 24, -12]), withA(0xFFFFFFFF, 0.25), 2.4);
    // head and curled horns
    final head = Bk.smooth([66, 0, 58, 16, 38, 18, 32, 0, 38, -18, 58, -16]);
    Bk.ol(c, head, 3.8);
    Bk.dome(c, head, 46, -6, 22, darkC(stone, 0.05));
    for (final s in const [-1.0, 1.0]) {
      final horn = Bk.smooth([42, s * 14, 50, s * 34, 38, s * 46, 24, s * 38, 30, s * 28, 36, s * 30]);
      Bk.ol(c, horn, 3);
      Bk.dome(c, horn, 38, s * 32, 16, 0xFFD8C8A0);
    }
    Fx.glow(c, 58, -7, 3, lightC(rc, 0.5) & 0xFFFFFF, 1);
    Fx.glow(c, 58, 7, 3, lightC(rc, 0.5) & 0xFFFFFF, 1);
  }

  // ================================================================ structures

  // Shared palette and helpers of the carved-stone structures. Horizontal
  // circles (tiers, bands, rims) are drawn as ellipses flattened by [_el]:
  // the structures stand upright under a camera that looks down on them.
  static const int _stone = 0xFFA8A095;
  static const int _slate = 0xFF57546C;
  static const int _gold = 0xFFDDA844;
  static const double _el = 0.36;

  static Rect _er(double cx, double cy, double r, [double f = _el]) =>
      Rect.fromCenter(center: Offset(cx, cy), width: r * 2, height: r * f * 2);

  /// The visible (front) wall of a cone frustum: top radius [rT] at [yT],
  /// bottom radius [rB] at [yB].
  static Path _frustum(double cx, double yT, double rT, double yB, double rB) => Path()
    ..moveTo(cx - rT, yT)
    ..arcTo(_er(cx, yT, rT), _pi, -_pi, false)
    ..lineTo(cx + rB, yB)
    ..arcTo(_er(cx, yB, rB), 0, _pi, false)
    ..close();

  /// Round stone shading: lit on the left, a core shadow past the middle,
  /// a little bounce light on the far right.
  static void _cyl(Canvas c, Path p, double xl, double xr, int base, {double hi = 0.36, double lo = 0.52}) {
    Bk.lin(c, p, Offset(xl, 0), Offset(xr, 0), [
      lightC(base, hi * 0.5),
      lightC(base, hi),
      base,
      darkC(base, lo * 0.6),
      darkC(base, lo),
      darkC(base, lo * 0.66),
    ], const [0, 0.2, 0.47, 0.6, 0.88, 1]);
  }

  /// Polished metal: a hard bright strip on the lit side.
  static void _metal(Canvas c, Path p, double xl, double xr, int base) {
    Bk.lin(c, p, Offset(xl, 0), Offset(xr, 0), [
      darkC(base, 0.2),
      lightC(base, 0.3),
      lightC(base, 0.78),
      base,
      darkC(base, 0.42),
      darkC(base, 0.66),
      darkC(base, 0.4),
    ], const [0, 0.13, 0.23, 0.4, 0.62, 0.88, 1]);
  }

  static void _arc(Canvas c, double cx, double cy, double r, double a0, double sweep, int color, double w) {
    Bk.s
      ..shader = null
      ..color = Color(color)
      ..strokeWidth = w;
    c.drawArc(_er(cx, cy, r), a0, sweep, false, Bk.s);
  }

  static void _clip(Canvas c, Path p, void Function() f) {
    c.save();
    c.clipPath(p);
    f();
    c.restore();
  }

  /// A metal band around a round body (front half), centred on [y].
  static void _band(Canvas c, double cx, double y, double r, double h, int metal, {int rivets = 0}) {
    final p = _frustum(cx, y - h / 2, r, y + h / 2, r);
    Bk.ol(c, p, 2.8);
    _metal(c, p, cx - r, cx + r, metal);
    _clip(c, p, () {
      _arc(c, cx, y - h / 2 + 0.7, r, _pi, -_pi, withA(lightC(metal, 0.7), 0.7), 0.8);
      _arc(c, cx, y + h / 2 - 0.5, r, _pi, -_pi, withA(darkC(metal, 0.7), 0.6), 1.0);
    });
    for (var i = 0; i < rivets; i++) {
      final a = (i + 0.5) / rivets * _pi;
      Bk.rivet(c, cx + math.cos(a) * r * 0.985, y + math.sin(a) * r * _el, math.min(1.5, h * 0.2), lightC(metal, 0.25));
    }
  }

  /// A round stone tier: block wall of height [h] under a top face centred
  /// on ([cx], [cy]).
  static void _tier(Canvas c, double cy, double r, double h, int stone, ArtRng rng, {int blocks = 14}) {
    final wall = _frustum(0, cy, r, cy + h, r);
    final top = Path()..addOval(_er(0, cy, r));
    Bk.ol(c, wall, 4.2);
    Bk.ol(c, top, 4.2);
    _cyl(c, wall, -r, r, darkC(stone, 0.1));
    _clip(c, wall, () {
      // the wall falls into shade toward the ground
      Bk.lin(c, wall, Offset(0, cy + r * _el), Offset(0, cy + r * _el + h), const [0x00000000, 0x66080A14]);
      for (var i = 1; i < blocks; i++) {
        final a = i / blocks * _pi;
        final x = math.cos(a) * r, y = cy + math.sin(a) * r * _el;
        Bk.seg(c, x, y + 1, x, y + h, 0x3A14121C, 1.0);
        Bk.seg(c, x + 0.9, y + 1, x + 0.9, y + h, 0x20FFF6E4, 0.7);
      }
      Bk.grain(c, wall, rng, (r * h * 0.05).round(), 0.4, 1.1, 0xFF2A2630, 0.22);
    });
    Bk.dome(c, top, -r * 0.35, cy - r * _el * 0.5, r * 1.25, lightC(stone, 0.16), hi: 0.3, lo: 0.4);
    _clip(c, top, () {
      // flagstones: a few radial joints, squashed like the face itself
      c.save();
      c.translate(0, cy);
      c.scale(1, _el);
      for (var i = 0; i < blocks; i++) {
        final a = (i + 0.5) / blocks * 2 * _pi;
        Bk.seg(c, math.cos(a) * r * 0.72, math.sin(a) * r * 0.72, math.cos(a) * r, math.sin(a) * r, 0x30181620, 1.1);
      }
      c.restore();
      Bk.grain(c, top, rng, (r * r * _el * 0.012).round(), 0.4, 1.3, 0xFF3A3640, 0.16);
      Bk.grain(c, top, rng, (r * r * _el * 0.006).round(), 0.4, 1.0, 0xFFFFF8E8, 0.2);
    });
    // worn lit lip along the front edge
    _arc(c, 0, cy + 0.5, r - 0.6, _pi * 0.98, -_pi * 0.7, 0x8CFFF6E0, 1.1);
    _arc(c, 0, cy + 0.5, r - 0.6, _pi * 0.28, -_pi * 0.26, 0x30FFF6E0, 1.0);
  }

  /// A faceted crystal standing on its lower tip at (x, y): height [h],
  /// half width [w], leaning by [tilt].
  static void _shard(Canvas c, double x, double y, double h, double w, double tilt, int rc,
      {double lo = 0.22, double hi = 0.74, double ow = 3, bool vivid = true}) {
    if (vivid) rc = _vivid(rc);
    c.save();
    c.translate(x, y);
    if (tilt != 0) c.rotate(tilt);
    final rx = -w * 0.28, yl = -h * lo, yh = -h * hi;
    final ryl = yl + h * 0.07, ryh = yh + h * 0.05;
    final all = Bk.poly([0, 0, -w, yl, -w * 0.86, yh, 0, -h, w * 0.86, yh, w, yl]);
    Bk.ol(c, all, ow, darkC(rc, 0.82));
    final l2 = lightC(rc, 0.3), d1 = _vivid(darkC(rc, 0.3), 0.3), d2 = _vivid(darkC(rc, 0.55), 0.3);
    Bk.lin(c, Bk.poly([-w, yl, -w * 0.86, yh, rx, ryh, rx, ryl]), Offset(0, yh), Offset(0, yl),
        [lightC(rc, 0.6), lightC(rc, 0.16), rc]);
    Bk.lin(c, Bk.poly([rx, ryl, rx, ryh, w * 0.86, yh, w, yl]), Offset(0, yh), Offset(0, yl),
        [lightC(rc, 0.1), darkC(rc, 0.1), d1]);
    Bk.solid(c, Bk.poly([-w * 0.86, yh, 0, -h, rx, ryh]), lightC(rc, 0.84));
    Bk.solid(c, Bk.poly([rx, ryh, 0, -h, w * 0.86, yh]), l2);
    Bk.solid(c, Bk.poly([0, 0, -w, yl, rx, ryl]), d1);
    Bk.solid(c, Bk.poly([0, 0, rx, ryl, w, yl]), d2);
    final ew = math.max(0.5, w * 0.07);
    Bk.line(c, Bk.poly([-w * 0.86, yh, rx, ryh, w * 0.86, yh], close: false), 0x50FFFFFF, ew);
    Bk.line(c, Bk.poly([-w, yl, rx, ryl, w, yl], close: false), 0x38FFFFFF, ew);
    Bk.line(c, Bk.poly([0, -h, rx, ryh, rx, ryl, 0, 0], close: false), 0x99FFFFFF, ew);
    _clip(c, all, () {
      Bk.spec(c, -w * 0.5, -h * 0.52, w * 0.42, h * 0.26, 0.5);
      Bk.spec(c, w * 0.35, -h * 0.3, w * 0.5, h * 0.2, 0.16);
      if (w > 15) {
        // a great crystal: a bright sliver down the lit edge, cleavage lines
        Bk.solid(c, Bk.poly([-w * 0.84, yh + h * 0.03, -w * 0.62, yh + h * 0.05, -w * 0.7, yl - h * 0.04, -w * 0.96, yl - h * 0.02]),
            0x48FFFFFF);
        Bk.line(c, Bk.poly([rx, -h * 0.52, w * 0.9, -h * 0.58], close: false), 0x2CFFFFFF, ew * 0.7);
        Bk.line(c, Bk.poly([-w * 0.9, -h * 0.4, rx, -h * 0.36], close: false), 0x30FFFFFF, ew * 0.7);
        Bk.line(c, Bk.poly([rx + w * 0.5, ryh, rx + w * 0.42, ryl], close: false), 0x22FFFFFF, ew * 0.7);
        Bk.lin(c, all, Offset(0, -h * 0.3), const Offset(0, 0), [withA(d2, 0), withA(d2, 0.45)]);
      }
    });
    c.restore();
  }

  /// Pushes a colour away from grey (crystals want more chroma than the
  /// pale team tints).
  static int _vivid(int c, [double k = 0.45]) {
    final r = (c >> 16) & 255, g = (c >> 8) & 255, b = c & 255;
    final l = r * 0.3 + g * 0.59 + b * 0.11;
    int ch(int v) => (v + (v - l) * k).round().clamp(0, 255);
    return (c & 0xFF000000) | (ch(r) << 16) | (ch(g) << 8) | ch(b);
  }

  /// A crystal that lost its light.
  static int _dead(int rc) => desatC(mixC(rc, 0xFF5A5E6A, 0.72), 0.45);

  static const List<List<List<double>>> _glyphs = [
    [
      [0, -1, 0, 1],
      [-0.62, -0.3, 0, -0.95, 0.62, -0.3],
    ],
    [
      [0, -1, 0.6, -0.32, 0, 0.36, -0.6, -0.32, 0, -1],
      [0, 0.36, 0, 1],
    ],
    [
      [-0.5, -1, 0.5, -0.38, -0.5, 0.24, 0.5, 1],
    ],
    [
      [0, -1, 0, 1],
      [0, -0.2, 0.62, -0.72],
      [0, 0.34, -0.62, 0.86],
    ],
  ];

  /// A carved rune filled with team light; [s] is its half height.
  static void _rune(Canvas c, double x, double y, double s, int rc, int g) {
    for (var pass = 0; pass < 3; pass++) {
      for (final st in _glyphs[g % _glyphs.length]) {
        final path = Bk.poly([for (var i = 0; i < st.length; i += 2) ...[x + st[i] * s * 0.8, y + st[i + 1] * s]],
            close: false);
        Bk.line(c, path, pass == 0 ? darkC(rc, 0.72) : (pass == 1 ? rc : lightC(rc, 0.75)),
            s * const [0.62, 0.32, 0.12][pass]);
      }
    }
  }

  /// An arched niche carved into a wall, with a gold frame.
  static void _niche(Canvas c, double yTop, double yBot, double hw, int rc) {
    final p = Path()
      ..moveTo(-hw, yBot)
      ..lineTo(-hw, yTop + hw)
      ..arcTo(Rect.fromLTRB(-hw, yTop, hw, yTop + hw * 2), _pi, _pi, false)
      ..lineTo(hw, yBot)
      ..close();
    Bk.line(c, p, 0xD0120E16, 3.4);
    Bk.line(c, p, darkC(_gold, 0.25), 2.2);
    c.save();
    c.translate(-0.35, -0.35);
    Bk.line(c, p, lightC(_gold, 0.45), 0.8);
    c.restore();
    Bk.lin(c, p, Offset(0, yTop), Offset(0, yBot), [darkC(mixC(_slate, rc, 0.18), 0.62), darkC(mixC(_slate, rc, 0.3), 0.35)]);
    Bk.inner(c, p, 2.6, 0xFF05060C, 0.7);
  }

  /// A small cut stone block lying on the ground at (x, y), turned by [rot].
  static void _block(Canvas c, double x, double y, double w, double h, double rot, int stone) {
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    final d = w * 0.34;
    final all = Bk.poly([-w / 2, 0, -w / 2, -h, -w / 2 + d, -h - d * 0.6, w / 2 + d, -h - d * 0.6, w / 2 + d, -d * 0.6, w / 2, 0]);
    Bk.ol(c, all, 2.6);
    Bk.solid(c, all, darkC(stone, 0.42));
    Bk.lin(c, Bk.poly([-w / 2, 0, -w / 2, -h, w / 2, -h, w / 2, 0]), Offset(-w / 2, -h), Offset(w / 2, 0),
        [lightC(stone, 0.1), darkC(stone, 0.22)]);
    Bk.solid(c, Bk.poly([-w / 2, -h, -w / 2 + d, -h - d * 0.6, w / 2 + d, -h - d * 0.6, w / 2, -h]), lightC(stone, 0.3));
    Bk.seg(c, -w / 2 + 0.4, -h, w / 2, -h, 0x70FFF6E0, 0.7);
    c.restore();
  }

  // ================================================================ turrets

  static const Rect _turretB = Rect.fromLTRB(-78, -152, 78, 50);
  static const Rect _gemB = Rect.fromLTRB(-30, -156, 30, -98);
  static const Rect _dmgB = Rect.fromLTRB(-64, -108, 64, 44);

  /// A standing turret. [hp] 0..1 (cracks, then gouges and leaking light),
  /// [disarmed] a rebuilt base turret that cannot shoot yet (its crystal is
  /// dead), [shooting] it has a target (the crystal flares).
  static void turret(Canvas c, double x, double y, int rgb, double time,
      {double hp = 1, bool disarmed = false, double hit = 0, bool shooting = false}) {
    Fx.shadow(c, x + 22, y + 24, 150, 74, 0.8);
    _sp.color = const Color(0xFFFFFFFF);
    _g(10, rgb, _turretB, _turret, res: 5).drawScaled(c, x, y, _ts, _sp);
    if (hp < 0.66) {
      (hp < 0.33 ? _g(17, 0, _dmgB, _turretDmg2, res: 4) : _g(16, 0, _dmgB, _turretDmg1, res: 4))
          .drawScaled(c, x, y, _ts, _sp);
    }
    final cy = y - turretTop;
    if (disarmed) {
      _g(15, rgb, _gemB, _turretGemDead, res: 5).drawScaled(c, x, y + 3 * _ts, _ts, _sp);
      if (hit > 0.05) Fx.glow(c, x, y - 60 * _ts, 150, 0xFFFFFF, 0.3 * hit);
      return;
    }
    final pulse = 0.5 + 0.5 * math.sin(time * 2.4 + x * 0.01);
    final hot = shooting ? 1.0 : 0.0;
    // a tower close to falling flickers
    final weak = hp < 0.33 ? 0.72 + 0.28 * math.sin(time * 17 + x) * math.sin(time * 7.3) : 1.0;
    // rune ring at the foot, the two carved runes, the dish under the crystal
    Fx.glowOval(c, x, y + 8 * _ts, 138, 66, rgb, (0.12 + 0.05 * pulse) * weak);
    final run = 0.5 + 0.5 * math.sin(time * 3.2 + x * 0.01 + 1.4);
    Fx.glow(c, x, y - 21 * _ts, 30, rgb, (0.22 + 0.2 * pulse + 0.25 * hot) * weak);
    Fx.glow(c, x, y - 67 * _ts, 26, rgb, (0.22 + 0.2 * run + 0.25 * hot) * weak);
    Fx.glowOval(c, x, y - 105 * _ts, 52, 22, rgb, (0.4 + 0.15 * pulse) * weak);
    if (hp < 0.33) {
      // light leaking out of the deepest cracks
      Fx.glow(c, x + 10 * _ts, y - 74 * _ts, 18, rgb, 0.35 + 0.3 * math.sin(time * 11 + x));
      Fx.glow(c, x - 15 * _ts, y - 30 * _ts, 16, rgb, 0.3 + 0.3 * math.sin(time * 9 + 2));
    }
    Fx.glow(c, x, cy, 92 + 30 * hot, rgb, (0.42 + 0.14 * pulse + 0.25 * hot) * weak);
    final bob = math.sin(time * 1.7 + x * 0.013) * 2.4;
    _g(14, rgb, _gemB, _turretGem, res: 5).drawScaled(c, x, y + bob, _ts, _sp);
    Fx.glow(c, x, cy + bob, 34 + 10 * hot, 0xFFFFFF, (0.16 + 0.1 * pulse + 0.3 * hot) * weak);
    Fx.flare(c, x - 7, cy - 16 + bob, 18 + 5 * pulse + 10 * hot, 0xFFFFFF, 0.6 * weak);
    for (final s in const [-1.0, 1.0]) {
      Fx.glow(c, x + s * 27.5 * _ts, y - 108 * _ts, 9, rgb, 0.5 + 0.3 * pulse);
    }
    if (hit > 0.05) Fx.glow(c, x, y - 60 * _ts, 150, 0xFFFFFF, 0.3 * hit);
  }

  /// Radius of the tower body at height [y] (-94 top .. -12 bottom).
  static double _br(double y) {
    final t = (84 - math.sqrt(7056 - 8 * (94 + y))) / 4;
    return 17 + 4 * t + 6 * t * t;
  }

  static Path _bodyPath() => Path()
    ..moveTo(-17, -94)
    ..arcTo(_er(0, -94, 17), _pi, -_pi, false)
    ..quadraticBezierTo(19, -52, 27, -12)
    ..arcTo(_er(0, -12, 27), 0, _pi, false)
    ..quadraticBezierTo(-19, -52, -17, -94)
    ..close();

  static Path _wingPath(double s) => Path()
    ..moveTo(17 * s, -103)
    ..lineTo(31 * s, -100.5)
    ..quadraticBezierTo(45 * s, -116, 37 * s, -147)
    ..quadraticBezierTo(35.5 * s, -124, 25 * s, -113)
    ..close();

  /// A low bollard with a gold cap and a crystal tip.
  static void _post(Canvas c, double x, double y, int rc) {
    Bk.ao(c, Bk.oval(x + 1, y + 0.5, 6.5, 2.6), blur: 1.4, a: 0.5);
    final p = _frustum(x, y - 13, 3.5, y, 4.8);
    Bk.ol(c, p, 2.8);
    _cyl(c, p, x - 4.8, x + 4.8, _stone);
    _band(c, x, y - 12.5, 4.3, 2.6, _gold);
    final cap = Path()..addOval(_er(x, y - 13.8, 4.3));
    Bk.ol(c, cap, 2.2);
    Bk.dome(c, cap, x - 1.5, y - 14.5, 5, lightC(_gold, 0.2));
    _shard(c, x, y - 14, 10.5, 2.7, 0, rc, lo: 0.3, hi: 0.66, ow: 2.2);
  }

  static void _turret(Canvas c, int rc) {
    final rng = ArtRng(11);
    // ---- foundation: two round tiers
    Bk.blurFill(c, Bk.oval(2, 23, 62, 24), 0x70060A12, 5);
    _tier(c, 8, 58, 11, _stone, rng, blocks: 16);
    for (var i = 1; i < 8; i++) {
      // team gems set in the lower wall
      final a = i / 8 * _pi;
      final gx = math.cos(a) * 58, gy = 8 + math.sin(a) * 58 * _el + 5.8;
      final k = 0.45 + 0.55 * math.sin(a);
      Bk.solid(c, Bk.poly([gx, gy - 4.4, gx + 3.6 * k, gy, gx, gy + 4.4, gx - 3.6 * k, gy]), 0xE0100C14);
      Bk.solid(c, Bk.poly([gx, gy - 3.2, gx + 2.5 * k, gy, gx, gy + 3.2, gx - 2.5 * k, gy]), rc);
      Bk.solid(c, Bk.poly([gx, gy - 3.2, gx - 2.5 * k, gy, gx, gy]), lightC(rc, 0.6));
    }
    // engraved circle on the lower terrace
    _arc(c, 0, 8, 51, 0, 2 * _pi, 0xB0140F18, 2.6);
    _arc(c, 0, 8, 51, 0, 2 * _pi, darkC(rc, 0.15), 1.3);
    _arc(c, 0, 8.3, 51, _pi, -_pi, lightC(rc, 0.45), 0.6);
    _clip(c, Path()..addOval(_er(0, 8, 58)), () => Bk.ao(c, Bk.oval(3, 9, 46, 16), blur: 3, a: 0.5));
    _tier(c, -4, 43, 10, lightC(_stone, 0.05), rng, blocks: 12);
    _band(c, 0, -2.6, 43.4, 2.8, _gold, rivets: 9);
    _clip(c, Path()..addOval(_er(0, -4, 43)), () => Bk.ao(c, Bk.oval(4, -3, 34, 12.5), blur: 3, a: 0.6));

    // ---- body: a flared round tower of fitted stone
    final body = _bodyPath();
    Bk.ol(c, body, 4.4);
    _cyl(c, body, -24, 24, _stone);
    _clip(c, body, () {
      final ys = [for (var y = -86.0; y < -14; y += 8.6) y];
      for (var i = 0; i < ys.length; i++) {
        final y = ys[i], r = _br(y);
        _arc(c, 0, y, r, _pi, -_pi, 0x4014121C, 1.0);
        _arc(c, 0, y + 0.9, r, _pi, -_pi, 0x26FFF6E4, 0.7);
        final y2 = i + 1 < ys.length ? ys[i + 1] : -12.0, r2 = _br(y2);
        for (var j = 0; j < 6; j++) {
          final a = (j + (i.isEven ? 0.5 : 0.0)) / 6 * _pi;
          final v = rng.next();
          if (v < 0.5) {
            // some blocks a touch lighter or darker than their neighbours
            final a2 = a + _pi / 6;
            Bk.solid(
                c,
                Bk.poly([
                  for (final q in [a, (a + a2) / 2, a2]) ...[math.cos(q) * r, y + math.sin(q) * r * _el],
                  for (final q in [a2, (a + a2) / 2, a]) ...[math.cos(q) * r2, y2 + math.sin(q) * r2 * _el],
                ]),
                v < 0.25 ? 0x16FFF4DC : 0x1C0A0C18);
          }
          if (a < 0.05) continue;
          Bk.seg(c, math.cos(a) * r, y + math.sin(a) * r * _el, math.cos(a) * r2, y2 + math.sin(a) * r2 * _el,
              0x3014121C, 0.9);
        }
      }
      Bk.grain(c, body, rng, 150, 0.4, 1.2, 0xFF2A2630, 0.2);
      Bk.grain(c, body, rng, 60, 0.4, 1.0, 0xFFFFF8E8, 0.22);
      // shade under the head, warm bounce off the terrace, team light from above
      Bk.lin(c, body, const Offset(0, -92), const Offset(0, -70), const [0x8A06080E, 0x00000000]);
      Bk.lin(c, body, const Offset(0, -34), const Offset(0, -4), const [0x00000000, 0x4406080E]);
      Bk.bakeGlow(c, 0, -90, 26, rc & 0xFFFFFF, 0.22);
    });
    Bk.rim(c, body, 1.2, 0.4, 0x66FFF8E6, 1.4, 0.7);

    // carved niches with their runes
    _niche(c, -37, -10, 7.4, rc);
    _rune(c, 0, -28.5, 5.2, rc, 1);
    _rune(c, 0, -16.5, 4.2, rc, 2);
    _niche(c, -82, -57, 6, rc);
    _rune(c, 0, -73.5, 4.6, rc, 0);
    _rune(c, 0, -63, 3.6, rc, 3);
    // arrow slits either side
    for (final s in const [-1.0, 1.0]) {
      final sl = Bk.poly([s * 15.5 - 1.1, -24, s * 15.5 + 1.1, -23.2, s * 15.5 + 1.1, -34, s * 15.5 - 1.1, -34.8]);
      Bk.solid(c, sl, 0xF00A0810);
      Bk.seg(c, s * 15.5 + 1.5, -33.5, s * 15.5 + 1.5, -23.4, 0x55FFF6E4, 0.7);
      Bk.seg(c, s * 15.5, -26, s * 15.5, -32, withA(rc, 0.75), 0.8);
    }

    // buttress fins rooting the tower in the terrace
    for (final s in const [-1.0, 1.0]) {
      final fin = Path()
        ..moveTo(21 * s, -6)
        ..lineTo(40 * s, -3)
        ..lineTo(41 * s, -11)
        ..quadraticBezierTo(27 * s, -20, 23.5 * s, -45)
        ..lineTo(18.5 * s, -47)
        ..close();
      Bk.ol(c, fin, 3.6);
      final fs = s < 0 ? lightC(_stone, 0.12) : darkC(_stone, 0.3);
      Bk.lin(c, fin, Offset(22 * s, -46), Offset(38 * s, -4), [lightC(fs, 0.25), fs, darkC(fs, 0.3)]);
      _clip(c, fin, () => Bk.grain(c, fin, rng, 14, 0.4, 1.0, 0xFF2A2630, 0.22));
      final edge = Path()
        ..moveTo(41 * s, -11)
        ..quadraticBezierTo(27 * s, -20, 23.5 * s, -45);
      Bk.line(c, edge, 0xD0120E16, 3.6);
      Bk.line(c, edge, s < 0 ? _gold : darkC(_gold, 0.3), 2.2);
      if (s < 0) Bk.line(c, edge, withA(lightC(_gold, 0.7), 0.8), 0.7);
      final shoe = Bk.poly([34 * s, -3.6, 42.5 * s, -2.4, 43 * s, -12.5, 37 * s, -11]);
      Bk.ol(c, shoe, 2.6);
      Bk.lin(c, shoe, Offset(34 * s, -12), Offset(43 * s, -3), s < 0 ? [lightC(_gold, 0.55), _gold, darkC(_gold, 0.3)] : [_gold, darkC(_gold, 0.5)]);
    }

    // bronze base moulding and mid band with the team gem
    _band(c, 0, -10.5, 30, 7, _gold, rivets: 8);
    final mr = _br(-56) + 1.7;
    _band(c, 0, -56, mr, 7, _gold, rivets: 6);
    final my = -56 + mr * _el;
    final plate = Bk.poly([0, my - 7.6, 6.4, my, 0, my + 7.6, -6.4, my]);
    Bk.ol(c, plate, 3);
    Bk.lin(c, plate, Offset(-6, my - 6), Offset(6, my + 6), [lightC(_gold, 0.7), _gold, darkC(_gold, 0.5)]);
    Bk.line(c, Bk.poly([0, my - 5.4, 4.4, my, 0, my + 5.4, -4.4, my]), withA(darkC(_gold, 0.6), 0.7), 0.7);
    Bk.gem(c, 0, my, 3.1, rc);

    // ---- head: flared capital, gold rim, dish, wings
    final cap = _frustum(0, -104, 30, -89, 16.6);
    Bk.ol(c, cap, 4.2);
    _cyl(c, cap, -27, 27, lightC(_stone, 0.06));
    _clip(c, cap, () {
      for (var i = 1; i < 10; i++) {
        final a = i / 10 * _pi;
        Bk.seg(c, math.cos(a) * 30, -104 + math.sin(a) * 30 * _el, math.cos(a) * 16.6, -89 + math.sin(a) * 16.6 * _el,
            0x4414121C, 1.0);
      }
      Bk.lin(c, cap, const Offset(0, -100), const Offset(0, -82), const [0x00000000, 0x9006080E]);
    });
    final top = Path()..addOval(_er(0, -104, 30));
    Bk.ol(c, top, 4.2);
    Bk.dome(c, top, -10, -108, 34, lightC(_stone, 0.2), hi: 0.3, lo: 0.4);
    _band(c, 0, -102.6, 30.5, 3.4, _gold, rivets: 9);
    _arc(c, 0, -104, 29.4, _pi, _pi, 0xC0120E16, 2.0);
    _arc(c, 0, -104, 29.4, _pi, _pi, darkC(_gold, 0.12), 1.2);
    final dish = Path()..addOval(_er(0, -104, 20.5));
    Bk.solid(c, dish, darkC(mixC(_slate, rc, 0.3), 0.55));
    Bk.inner(c, dish, 3, 0xFF04050A, 0.8);
    _clip(c, dish, () {
      Bk.bakeGlow(c, 0, -102, 17, rc & 0xFFFFFF, 0.85);
      Bk.bakeGlow(c, 0, -102, 7, 0xFFFFFF, 0.5);
    });
    _arc(c, 0, -104, 20.5, 0, 2 * _pi, darkC(_gold, 0.3), 1.2);
    _arc(c, 0, -103.6, 20.5, _pi, -_pi, lightC(_gold, 0.4), 0.7);
    // rear prongs of the cradle
    for (final s in const [-1.0, 1.0]) {
      final pr = Bk.poly([s * 7, -109, s * 14, -108.5, s * 15.5, -128, s * 11, -117]);
      Bk.ol(c, pr, 2.8);
      Bk.lin(c, pr, Offset(s * 7, -128), Offset(s * 15, -108), [lightC(_slate, s < 0 ? 0.2 : 0.02), darkC(_slate, 0.4)]);
      Bk.seg(c, s * 14, -108.5, s * 15.5, -128, s < 0 ? _gold : darkC(_gold, 0.3), 1.1);
    }
    for (final s in const [-1.0, 1.0]) {
      final w = _wingPath(s);
      Bk.ol(c, w, 4);
      final ws = s < 0 ? lightC(_slate, 0.2) : darkC(_slate, 0.16);
      Bk.lin(c, w, Offset(s < 0 ? -40 : 20, -140), Offset(s < 0 ? -18 : 42, -102), [lightC(ws, 0.3), ws, darkC(ws, 0.4)]);
      // gold spine on the outer edge
      final edge = Path()
        ..moveTo(31 * s, -100.5)
        ..quadraticBezierTo(45 * s, -116, 37 * s, -147);
      Bk.line(c, edge, 0xD0120E16, 4.2);
      Bk.line(c, edge, s < 0 ? _gold : darkC(_gold, 0.28), 2.8);
      c.save();
      c.translate(-0.6, -0.3);
      Bk.line(c, edge, withA(lightC(_gold, 0.75), s < 0 ? 0.9 : 0.35), 0.8);
      c.restore();
      // team channel running up the blade
      final ch = Path()
        ..moveTo(28 * s, -110)
        ..quadraticBezierTo(36.5 * s, -120, 35.6 * s, -137);
      Bk.line(c, ch, darkC(rc, 0.7), 2.4);
      Bk.line(c, ch, rc, 1.2);
      Bk.line(c, ch, lightC(rc, 0.7), 0.45);
      // gold clamp and gem at the root
      final cl = Bk.poly([16 * s, -103.6, 32.5 * s, -100.2, 33.5 * s, -105.6, 20 * s, -110.4]);
      Bk.ol(c, cl, 2.8);
      Bk.lin(c, cl, Offset(16 * s, -110), Offset(33 * s, -100), s < 0 ? [lightC(_gold, 0.6), _gold, darkC(_gold, 0.35)] : [_gold, darkC(_gold, 0.55)]);
      Bk.gem(c, 27.5 * s, -105.4, 2.3, rc);
    }
    // front bollards and a little moss where stone meets grass
    _post(c, -49, 13, rc);
    _post(c, 49, 13, rc);
    for (var i = 0; i < 9; i++) {
      final a = rng.range(0.1, _pi - 0.1);
      Bk.blurFill(c, Bk.blob(math.cos(a) * 58, 19 + math.sin(a) * 21 + 1, rng.range(3, 6), rng, sy: 0.6), 0x8C4A7A3A, 1.6);
    }
  }

  static void _turretGem(Canvas c, int rc) => _gemParts(c, rc, false);
  static void _turretGemDead(Canvas c, int rc) => _gemParts(c, _dead(rc), true);

  /// The floating crystal inside its tilted gold ring.
  static void _gemParts(Canvas c, int rc, bool dead) {
    final g = dead ? desatC(darkC(_gold, 0.35), 0.4) : _gold;
    void ring(bool front) {
      c.save();
      c.translate(0, -127);
      c.rotate(-0.3);
      final a0 = front ? 0.0 : _pi;
      _arc(c, 0, 0, 22, a0, _pi, 0xD8120E16, 4.4);
      _arc(c, 0, 0, 22, a0, _pi, front ? g : darkC(g, 0.45), 2.9);
      if (front) {
        _arc(c, 0, -0.7, 22, 0.25 * _pi, 0.7 * _pi, withA(lightC(g, 0.8), 0.9), 0.8);
        Bk.rivet(c, 22 * math.cos(0.5), 22 * _el * math.sin(0.5), 2.0, lightC(g, 0.2));
        Bk.rivet(c, 22 * math.cos(2.5), 22 * _el * math.sin(2.5), 2.0, lightC(g, 0.2));
      }
      c.restore();
    }

    ring(false);
    _shard(c, 0, -105, 46, 12.5, 0, rc, lo: 0.36, hi: 0.63, ow: 3.4, vivid: !dead);
    if (!dead) {
      _clip(c, Bk.poly([0, -105, -12.5, -121.6, -10.8, -134, 0, -151, 10.8, -134, 12.5, -121.6]),
          () => Bk.bakeGlow(c, -1, -128, 13, 0xFFFFFF, 0.5));
    }
    ring(true);
  }

  static Path _turretMask() => Path()
    ..addPath(_bodyPath(), Offset.zero)
    ..addPath(_frustum(0, -104, 30, -89, 16.6), Offset.zero)
    ..addPath(_frustum(0, 8, 58, 19, 58), Offset.zero)
    ..addOval(_er(0, 8, 58))
    ..addOval(_er(0, -4, 43))
    ..addPath(_frustum(0, -4, 43, 6, 43), Offset.zero);

  static void _crack(Canvas c, List<double> p, double w) {
    final path = Bk.poly(p, close: false);
    c.save();
    c.translate(0.7, 0.8);
    Bk.line(c, path, 0x66FFF4E0, w * 0.55);
    c.restore();
    Bk.line(c, path, 0xD01A141E, w * 0.75);
    Bk.line(c, path, 0xFF08060A, w * 0.3);
  }

  static void _chip(Canvas c, double x, double y, double r, ArtRng rng) {
    final b = Bk.blob(x, y, r, rng, n: 7, wobble: 0.38);
    c.save();
    c.translate(0.8, 0.9);
    Bk.solid(c, b, 0x80FFF4E0);
    c.restore();
    Bk.lin(c, b, Offset(x - r, y - r), Offset(x + r, y + r), const [0xFF2C2832, 0xFF5C5660, 0xFF787078]);
    Bk.rim(c, b, 1.1, 1.2, 0xB008060C, 1.8, 0.8);
  }

  static void _turretDmg1(Canvas c, int rc) => _clip(c, _turretMask(), () => _dmg(c, false));
  static void _turretDmg2(Canvas c, int rc) => _clip(c, _turretMask(), () => _dmg(c, true));

  static void _dmg(Canvas c, bool heavy) {
    final rng = ArtRng(heavy ? 5 : 3);
    if (heavy) {
      Bk.blurFill(c, Bk.oval(11, -80, 13, 12), 0x70100C12, 5);
      Bk.blurFill(c, Bk.oval(-12, -30, 13, 15), 0x66100C12, 5);
      Bk.blurFill(c, Bk.oval(-30, 14, 16, 7), 0x55100C12, 4);
    }
    _crack(c, [-11, -89, -7, -80, -13, -72, -9, -63], 1.5);
    _crack(c, [-7, -80, -2, -75], 1.0);
    _crack(c, [15, -43, 11, -33, 16, -25, 12, -15], 1.5);
    _crack(c, [-32, 20, -28, 27, -33, 34], 1.3);
    _chip(c, 16.5, -71, 2.8, rng);
    _chip(c, -21, -31, 3.2, rng);
    _chip(c, 39, 23, 3.6, rng);
    if (!heavy) return;
    _crack(c, [22, -104, 17, -96, 20, -90, 14, -84, 12, -76, 7, -70, 12, -63], 2.0);
    _crack(c, [14, -84, 19, -79], 1.2);
    _crack(c, [-17, -46, -13, -38, -19, -29, -14, -21, -18, -14], 2.0);
    _crack(c, [-13, -38, -8, -34], 1.1);
    _crack(c, [20, 12, 26, 18, 22, 25, 27, 32], 1.6);
    _crack(c, [-24, -8, -30, -2, -27, 4], 1.4);
    _chip(c, -14.5, -79, 5.2, rng);
    _chip(c, 20, -35, 5, rng);
    _chip(c, -23, -98, 4.2, rng);
    _chip(c, -37, 3, 4.6, rng);
    _chip(c, 8, 26, 4.2, rng);
    _chip(c, -52, 16, 4, rng);
  }

  /// A fallen turret: cracked foundation, the stump, scattered cut stones
  /// and the dead crystal.
  static void rubble(Canvas c, double x, double y, int rgb) {
    Fx.shadow(c, x + 12, y + 22, 130, 62, 0.6);
    final spr = _g(11, rgb, const Rect.fromLTRB(-80, -62, 80, 54), _rubble, res: 4);
    _sp.color = const Color(0xFFFFFFFF);
    spr.drawScaled(c, x, y, _ts, _sp);
  }

  static void _rubble(Canvas c, int rc) {
    final rng = ArtRng(7);
    final st = darkC(desatC(_stone, 0.3), 0.14);
    final dead = _dead(rc);
    final og = desatC(darkC(_gold, 0.3), 0.35);
    Bk.blurFill(c, Bk.oval(2, 24, 68, 26), 0x80060A12, 6);
    _tier(c, 8, 58, 11, st, rng, blocks: 16);
    for (var i = 1; i < 8; i++) {
      if (i == 3 || i == 6) continue;
      final a = i / 8 * _pi;
      final gx = math.cos(a) * 58, gy = 8 + math.sin(a) * 58 * _el + 5.8;
      final k = 0.45 + 0.55 * math.sin(a);
      Bk.solid(c, Bk.poly([gx, gy - 4.4, gx + 3.6 * k, gy, gx, gy + 4.4, gx - 3.6 * k, gy]), 0xE0100C14);
      Bk.solid(c, Bk.poly([gx, gy - 3.2, gx + 2.5 * k, gy, gx, gy + 3.2, gx - 2.5 * k, gy]), darkC(dead, 0.3));
    }
    _tier(c, -4, 43, 10, st, rng, blocks: 12);
    _band(c, 0, -2.6, 43.4, 2.8, og);
    final mask = Path()
      ..addPath(_frustum(0, 8, 58, 19, 58), Offset.zero)
      ..addOval(_er(0, 8, 58))
      ..addOval(_er(0, -4, 43))
      ..addPath(_frustum(0, -4, 43, 6, 43), Offset.zero);
    _clip(c, mask, () {
      Bk.blurFill(c, Bk.oval(0, -2, 40, 15), 0x99100C12, 5);
      Bk.blurFill(c, Bk.oval(-34, 20, 16, 8), 0x66100C12, 4);
      _crack(c, [-50, 6, -42, 12, -46, 19, -40, 26, -43, 34], 1.8);
      _crack(c, [30, -2, 36, 5, 31, 10], 1.5);
      _crack(c, [24, 16, 29, 22, 25, 29, 30, 36], 1.7);
      _crack(c, [-18, 8, -12, 14, -15, 20], 1.3);
      _chip(c, 50, 17, 5.5, rng);
      _chip(c, -22, 27, 4.5, rng);
      _chip(c, -39, -3, 4, rng);
    });
    // the stump: hollow, its far wall first
    final back = Bk.poly([-25, -16, -24, -34, -17, -45, -10, -38, -2, -52, 6, -41, 13, -47, 21, -36, 25, -16]);
    Bk.ol(c, back, 3.6);
    Bk.lin(c, back, const Offset(-25, 0), const Offset(25, 0), [darkC(st, 0.5), darkC(st, 0.72)]);
    Bk.bakeGlow(c, 0, -22, 20, dead & 0xFFFFFF, 0.25);
    final front = Path()
      ..moveTo(-24.6, -30)
      ..lineTo(-18, -22)
      ..lineTo(-11, -33)
      ..lineTo(-4, -23)
      ..lineTo(4, -37)
      ..lineTo(11, -25)
      ..lineTo(18, -31)
      ..lineTo(25, -21)
      ..lineTo(27, -12)
      ..arcTo(_er(0, -12, 27), 0, _pi, false)
      ..close();
    Bk.ol(c, front, 4);
    _cyl(c, front, -26, 26, st);
    _clip(c, front, () {
      _arc(c, 0, -20, 26, _pi, -_pi, 0x4014121C, 1.0);
      _arc(c, 0, -28, 25, _pi, -_pi, 0x4014121C, 1.0);
      Bk.grain(c, front, rng, 40, 0.4, 1.2, 0xFF2A2630, 0.25);
      _crack(c, [6, -30, 3, -20, 8, -12, 5, -4], 1.5);
    });
    Bk.line(
        c,
        Bk.poly([-24.6, -30, -18, -22, -11, -33, -4, -23, 4, -37, 11, -25, 18, -31, 25, -21], close: false),
        0x66FFF6E0,
        0.8);
    _band(c, 0, -10.5, 30, 7, og, rivets: 8);
    // a fallen drum of the tower, lying on its side
    c.save();
    c.translate(36, 30);
    c.rotate(1.22);
    final drum = _frustum(0, -34, 15, 0, 17);
    Bk.ol(c, drum, 4);
    _cyl(c, drum, -17, 17, st);
    _clip(c, drum, () {
      _arc(c, 0, -12, 16.4, _pi, -_pi, 0x4014121C, 1.0);
      _arc(c, 0, -24, 15.6, _pi, -_pi, 0x4014121C, 1.0);
    });
    _band(c, 0, -18, 16.6, 5.5, og, rivets: 4);
    final end = Path()..addOval(_er(0, -34, 15));
    Bk.ol(c, end, 3.4);
    Bk.dome(c, end, -3, -35, 16, darkC(st, 0.35), hi: 0.1, lo: 0.5);
    c.restore();
    // a wing blade thrown clear
    c.save();
    c.translate(-66, 86);
    c.rotate(-0.95);
    final wing = _wingPath(1);
    Bk.ol(c, wing, 4);
    Bk.lin(c, wing, const Offset(20, -140), const Offset(42, -102), [lightC(_slate, 0.2), darkC(_slate, 0.3)]);
    final edge = Path()
      ..moveTo(31, -100.5)
      ..quadraticBezierTo(45, -116, 37, -147);
    Bk.line(c, edge, 0xD0120E16, 4.2);
    Bk.line(c, edge, og, 2.8);
    c.restore();
    // cut stones
    for (var i = 0; i < 11; i++) {
      final a = rng.range(0, 2 * _pi), d = rng.range(34, 68);
      final bx = math.cos(a) * d, by = math.sin(a) * d * 0.42 + 14;
      if (bx > 22 && by > 6) continue;
      _block(c, bx, by, rng.range(7, 13), rng.range(4, 7), rng.range(-0.5, 0.5), mixC(st, _stone, rng.next() * 0.6));
    }
    // what is left of the crystal
    _shard(c, -12, 37, 30, 7.5, 1.95, dead, lo: 0.36, hi: 0.63, ow: 3, vivid: false);
    _shard(c, 8, -14, 13, 3.6, -0.5, dead, ow: 2.4, vivid: false);
    _shard(c, 60, 4, 10, 3, 0.7, dead, ow: 2.2, vivid: false);
    _shard(c, -58, 26, 9, 2.8, -1.2, dead, ow: 2.2, vivid: false);
    // a piece of the gold ring
    c.save();
    c.translate(18, 40);
    c.rotate(0.5);
    _arc(c, 0, 0, 13, 0.1, 2.2, 0xD8120E16, 4);
    _arc(c, 0, 0, 13, 0.1, 2.2, og, 2.5);
    c.restore();
    Bk.grain(c, Bk.oval(0, 16, 72, 30), rng, 46, 0.6, 1.8, st, 0.9);
  }

  // ================================================================ nexus

  static const Rect _nexusB = Rect.fromLTRB(-136, -142, 136, 92);
  static const Rect _nexusCrB = Rect.fromLTRB(-66, -186, 66, 8);
  static const Rect _nexusFrB = Rect.fromLTRB(-52, -52, 52, 22);

  /// The nexus: a great crystal held over a three-tier dais; [shield] 0..1
  /// is the early-game shield still up.
  static void nexus(Canvas c, double x, double y, int rgb, double time, {double hp = 1, double shield = 0, double hit = 0}) {
    const k = _ns;
    Fx.shadow(c, x + 10 * k, y + 22 * k, 150 * k, 70 * k, 0.75);
    final base = _g(12, rgb, _nexusB, _nexusBase, res: 4);
    _sp.color = const Color(0xFFFFFFFF);
    base.drawScaled(c, x, y, k, _sp);
    final pulse = 0.5 + 0.5 * math.sin(time * 1.8);
    Fx.glowOval(c, x, y + 8 * k, 132 * k, 62 * k, rgb, 0.14 + 0.07 * pulse);
    // the well under the crystal and its light column
    Fx.glowOval(c, x, y - 10 * k, 62 * k, 26 * k, rgb, 0.5 + 0.2 * pulse);
    final bob = math.sin(time * 1.4) * 4 * k;
    Fx.glow(c, x, y - 110 * k + bob, 120 * k, rgb, 0.32 + 0.15 * pulse * hp);
    _g(13, rgb, _nexusCrB, _nexusCrystal, res: 4).drawScaled(c, x, y - 24 * k + bob, k, _sp);
    _g(18, rgb, _nexusFrB, _nexusFront, res: 4).drawScaled(c, x, y, k, _sp);
    Fx.glow(c, x - 4 * k, y - 140 * k + bob, 46 * k, 0xFFFFFF, 0.14 + 0.08 * pulse);
    Fx.flare(c, x - 8 * k, y - 168 * k + bob, (20 + 6 * pulse) * k, 0xFFFFFF, 0.6);
    // the four pillar crystals
    for (var i = 0; i < 4; i++) {
      final px = x + (i.isEven ? -1 : 1) * (i < 2 ? 78 : 112) * k;
      final py = y + (i < 2 ? -128.5 : -52.5) * k;
      final pk = 0.5 + 0.5 * math.sin(time * 2.2 + i * 1.6);
      Fx.glow(c, px, py, (20 + 5 * pk) * k, rgb, 0.45 + 0.3 * pk);
    }
    // orbiting shards
    for (var i = 0; i < 4; i++) {
      final a = time * 0.8 + i * _pi / 2;
      final sx = x + math.cos(a) * 78 * k, sy = y - 96 * k + math.sin(a) * 26 * k + bob;
      Fx.glow(c, sx, sy, 10 * k, rgb, 0.8);
      Fx.flare(c, sx, sy, 6 * k, 0xFFFFFF, 0.6);
    }
    if (shield > 0.01) {
      final o = Offset(x, y - 64 * k);
      final r = Rect.fromCenter(center: o, width: 316 * k, height: 310 * k);
      _f.color = Color.fromRGBO(160, 220, 255, 0.07 * shield);
      c.drawOval(r, _f);
      _addS
        ..strokeWidth = 6 * k
        ..color = Color.fromRGBO(200, 235, 255, 0.35 * shield + 0.1 * pulse * shield);
      c.drawOval(r, _addS);
      _addS
        ..strokeWidth = 2 * k
        ..color = Color.fromRGBO(255, 255, 255, 0.3 * shield);
      c.drawArc(r.deflate(9 * k), -2.6, 1.1, false, _addS);
    }
    if (hit > 0.05) Fx.glow(c, x, y - 80 * k, 130 * k, 0xFFFFFF, 0.3 * hit);
  }

  /// A square obelisk with a gold cap and a floating crystal.
  static void _pillar(Canvas c, double x, double y, double h, int rc, int g) {
    Bk.ao(c, Bk.oval(x + 2, y + 1, 13, 5), blur: 2.2, a: 0.55);
    _block(c, x - 2, y + 3, 17, 6, 0, _stone);
    final l = Bk.poly([x - 7, y - 3, x - 4.8, y - h, x + 1.4, y - h + 1.6, x + 2, y - 1.4]);
    final r = Bk.poly([x + 2, y - 1.4, x + 1.4, y - h + 1.6, x + 5.6, y - h - 1, x + 7.6, y - 4.4]);
    final all = Bk.poly([x - 7, y - 3, x - 4.8, y - h, x - 0.6, y - h - 2.6, x + 5.6, y - h - 1, x + 7.6, y - 4.4, x + 2, y - 1.4]);
    Bk.ol(c, all, 3.8);
    Bk.lin(c, l, Offset(0, y - h), Offset(0, y), [lightC(_stone, 0.3), _stone, darkC(_stone, 0.15)]);
    Bk.lin(c, r, Offset(0, y - h), Offset(0, y), [darkC(_stone, 0.3), darkC(_stone, 0.52)]);
    Bk.solid(c, Bk.poly([x - 4.8, y - h, x - 0.6, y - h - 2.6, x + 5.6, y - h - 1, x + 1.4, y - h + 1.6]), lightC(_stone, 0.4));
    for (var yy = y - 12.0; yy > y - h + 6; yy -= 11) {
      Bk.seg(c, x - 6.4, yy, x + 1.8, yy + 1.5, 0x3814121C, 0.9);
      Bk.seg(c, x + 1.8, yy + 1.5, x + 7, yy - 1.5, 0x4414121C, 0.9);
    }
    Bk.seg(c, x + 1.7, y - 2, x + 1.4, y - h + 2, 0x60FFF6E0, 0.8);
    _rune(c, x - 2.4, y - h * 0.42, 5.2, rc, g);
    _rune(c, x - 2.5, y - h * 0.42 - 13, 3.8, rc, g + 1);
    // gold collars
    for (final by in [y - h * 0.82, y - 7.0]) {
      final t = (y - by) / h, hw = 7 - 2.2 * t + 0.9;
      final bl = Bk.poly([x - hw, by - 1.4, x + 1.8, by + 0.4, x + 1.8, by + 4, x - hw, by + 2.2]);
      final br = Bk.poly([x + 1.8, by + 0.4, x + hw + 0.6, by - 2.4, x + hw + 0.6, by + 1.2, x + 1.8, by + 4]);
      Bk.ol(c, bl, 2.4);
      Bk.ol(c, br, 2.4);
      Bk.lin(c, bl, Offset(x - hw, 0), Offset(x + 2, 0), [lightC(_gold, 0.7), _gold]);
      Bk.solid(c, br, darkC(_gold, 0.45));
    }
    // pyramid cap
    final capL = Bk.poly([x - 5.6, y - h + 0.4, x + 0.2, y - h - 12, x + 1.4, y - h + 2.2]);
    final capR = Bk.poly([x + 1.4, y - h + 2.2, x + 0.2, y - h - 12, x + 6.4, y - h - 0.6]);
    Bk.ol(c, Bk.poly([x - 5.6, y - h + 0.4, x + 0.2, y - h - 12, x + 6.4, y - h - 0.6, x + 1.4, y - h + 2.2]), 3);
    Bk.lin(c, capL, Offset(x - 5, y - h - 10), Offset(x + 1, y - h + 2), [lightC(_gold, 0.75), _gold]);
    Bk.solid(c, capR, darkC(_gold, 0.42));
    _shard(c, x + 0.2, y - h - 14, 17, 4.4, 0, rc, lo: 0.34, hi: 0.64, ow: 2.6);
  }

  /// A curved gold claw of the crystal's cradle.
  static void _claw(Canvas c, Path p, double s, Offset a, Offset b) {
    Bk.ol(c, p, 3.8);
    Bk.lin(c, p, a, b, s < 0 ? [lightC(_gold, 0.75), lightC(_gold, 0.2), _gold, darkC(_gold, 0.4)] : [lightC(_gold, 0.25), _gold, darkC(_gold, 0.35), darkC(_gold, 0.62)]);
    Bk.rim(c, p, s < 0 ? 0.9 : -0.6, 0.6, withA(lightC(_gold, 0.85), s < 0 ? 0.8 : 0.3), 1.0, 0.4);
  }

  static void _nexusBase(Canvas c, int rc) {
    final rng = ArtRng(23);
    Bk.blurFill(c, Bk.oval(3, 28, 130, 54), 0x70060A12, 6);
    // ---- tier 1
    _tier(c, 10, 124, 12, _stone, rng, blocks: 26);
    for (var i = 1; i < 16; i++) {
      final a = i / 16 * _pi;
      final gx = math.cos(a) * 124, gy = 10 + math.sin(a) * 124 * _el + 6.2;
      if (gx.abs() < 36) continue;
      final k = 0.4 + 0.6 * math.sin(a);
      Bk.solid(c, Bk.poly([gx, gy - 4.8, gx + 4 * k, gy, gx, gy + 4.8, gx - 4 * k, gy]), 0xE0100C14);
      Bk.solid(c, Bk.poly([gx, gy - 3.5, gx + 2.8 * k, gy, gx, gy + 3.5, gx - 2.8 * k, gy]), rc);
      Bk.solid(c, Bk.poly([gx, gy - 3.5, gx - 2.8 * k, gy, gx, gy]), lightC(rc, 0.6));
    }
    _arc(c, 0, 10, 112, 0, 2 * _pi, 0xB0140F18, 3.0);
    _arc(c, 0, 10, 112, 0, 2 * _pi, darkC(rc, 0.12), 1.5);
    _arc(c, 0, 10.4, 112, _pi, -_pi, lightC(rc, 0.5), 0.6);
    _clip(c, Path()..addOval(_er(0, 10, 124)), () => Bk.ao(c, Bk.oval(4, 12, 100, 36), blur: 4, a: 0.5));
    // ---- tier 2, with a channel of light around its wall
    _tier(c, 0, 96, 10, lightC(_stone, 0.04), rng, blocks: 20);
    _arc(c, 0, 6, 96.2, _pi, -_pi, 0xD0100C14, 3.2);
    _arc(c, 0, 6, 96.2, _pi, -_pi, rc, 1.7);
    _arc(c, 0, 6, 96.2, _pi, -_pi, lightC(rc, 0.75), 0.6);
    _band(c, 0, 1.5, 96.5, 3, _gold, rivets: 17);
    _pillar(c, -78, -22, 84, rc, 0);
    _pillar(c, 78, -22, 84, rc, 2);
    _clip(c, Path()..addOval(_er(0, 0, 96)), () => Bk.ao(c, Bk.oval(4, 2, 72, 26), blur: 4, a: 0.55));
    // ---- tier 3: the dais of the crystal
    _tier(c, -10, 66, 10, lightC(_stone, 0.08), rng, blocks: 14);
    _band(c, 0, -8, 66.6, 4, _gold, rivets: 13);
    _arc(c, 0, -10, 65, _pi, _pi, 0xC0120E16, 2.2);
    _arc(c, 0, -10, 65, _pi, _pi, darkC(_gold, 0.1), 1.3);
    final basin = Path()..addOval(_er(0, -10, 56));
    Bk.solid(c, basin, darkC(mixC(_slate, rc, 0.25), 0.5));
    Bk.inner(c, basin, 5, 0xFF04050A, 0.8);
    _arc(c, 0, -10, 56, 0, 2 * _pi, darkC(_gold, 0.25), 1.6);
    _arc(c, 0, -9.5, 56, _pi, -_pi, lightC(_gold, 0.5), 0.8);
    // rune circle laid flat in the basin
    c.save();
    c.translate(0, -10);
    c.scale(1, _el);
    Bk.s
      ..shader = null
      ..strokeWidth = 4
      ..color = Color(darkC(rc, 0.6));
    c.drawCircle(Offset.zero, 48, Bk.s);
    c.drawCircle(Offset.zero, 33, Bk.s);
    Bk.s
      ..strokeWidth = 2
      ..color = Color(rc);
    c.drawCircle(Offset.zero, 48, Bk.s);
    c.drawCircle(Offset.zero, 33, Bk.s);
    for (var i = 0; i < 10; i++) {
      final a = i / 10 * 2 * _pi + 0.3;
      c.save();
      c.translate(math.cos(a) * 40.5, math.sin(a) * 40.5);
      c.rotate(a + _pi / 2);
      _rune(c, 0, 0, 5.4, rc, i);
      c.restore();
    }
    c.restore();
    _clip(c, basin, () {
      Bk.bakeGlow(c, 0, -10, 40, rc & 0xFFFFFF, 0.7);
      Bk.bakeGlow(c, 0, -9, 14, 0xFFFFFF, 0.55);
    });
    // side claws of the cradle
    for (final s in const [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(52 * s, -5)
        ..lineTo(66 * s, -10)
        ..quadraticBezierTo(80 * s, -46, 46 * s, -78)
        ..quadraticBezierTo(62 * s, -44, 52 * s, -5)
        ..close();
      _claw(c, p, s, Offset(s < 0 ? -74 : 46, -60), Offset(s < 0 ? -48 : 74, -20));
      Bk.gem(c, 60.5 * s, -14, 3, rc);
    }

    // ---- the grand stair, with a team runner down its middle
    const steps = 6, sy0 = 78.0, rise = 3.9, tread = 3.3, syT = sy0 - steps * (rise + tread);
    double hwAt(double y) => 21 + (y - syT) / (sy0 - syT) * 6;
    for (final s in const [-1.0, 1.0]) {
      // side walls
      final w = Bk.poly([
        s * (hwAt(sy0) + 1), sy0 + 2, s * (hwAt(sy0) + 10), sy0 + 2, s * (hwAt(sy0) + 10), sy0 - 9, //
        s * (hwAt(syT) + 8), syT - 8, s * (hwAt(syT) + 1), syT - 8,
      ]);
      Bk.ol(c, w, 3.6);
      final ws = s < 0 ? lightC(_stone, 0.06) : darkC(_stone, 0.22);
      Bk.lin(c, w, const Offset(0, syT - 8), const Offset(0, sy0), [lightC(ws, 0.2), ws, darkC(ws, 0.3)]);
      final cope = Bk.poly([s * (hwAt(sy0) + 10), sy0 - 9, s * (hwAt(syT) + 8), syT - 8, s * (hwAt(syT) + 1), syT - 8, s * (hwAt(sy0) + 1), sy0 - 9]);
      Bk.ol(c, cope, 2.2);
      Bk.lin(c, cope, Offset(s * 20, syT - 8), Offset(s * 38, sy0), s < 0 ? [lightC(_gold, 0.6), _gold, darkC(_gold, 0.25)] : [_gold, darkC(_gold, 0.4)]);
    }
    for (var i = 0; i < steps; i++) {
      final yb = sy0 - i * (rise + tread), hw = hwAt(yb), hw2 = hwAt(yb - rise - tread);
      final riser = Bk.poly([-hw, yb, -hw, yb - rise, hw, yb - rise, hw, yb]);
      final tr = Bk.poly([-hw, yb - rise, -hw2, yb - rise - tread, hw2, yb - rise - tread, hw, yb - rise]);
      Bk.lin(c, riser, Offset(-hw, 0), Offset(hw, 0), [darkC(_stone, 0.2), darkC(_stone, 0.34), darkC(_stone, 0.5)]);
      Bk.lin(c, tr, Offset(-hw, 0), Offset(hw, 0), [lightC(_stone, 0.42), lightC(_stone, 0.22), lightC(_stone, 0.02)]);
      // runner
      final rw = hw * 0.36, rw2 = hw2 * 0.36;
      Bk.solid(c, Bk.poly([-rw, yb, -rw, yb - rise, rw, yb - rise, rw, yb]), darkC(rc, 0.42));
      Bk.solid(c, Bk.poly([-rw, yb - rise, -rw2, yb - rise - tread, rw2, yb - rise - tread, rw, yb - rise]), darkC(rc, 0.08));
      for (final s in const [-1.0, 1.0]) {
        Bk.seg(c, s * rw, yb, s * rw, yb - rise, darkC(_gold, 0.3), 1.1);
        Bk.seg(c, s * rw, yb - rise, s * rw2, yb - rise - tread, lightC(_gold, 0.2), 1.1);
      }
      Bk.seg(c, -hw, yb - rise, hw, yb - rise, 0x80FFF6E0, 0.7);
      Bk.seg(c, -hw, yb, hw, yb, 0x5014121C, 0.9);
    }
    _post(c, -(hwAt(sy0) + 5.5), sy0 + 3, rc);
    _post(c, hwAt(sy0) + 5.5, sy0 + 3, rc);
    _pillar(c, -112, 24, 54, rc, 3);
    _pillar(c, 112, 24, 54, rc, 1);
    for (var i = 0; i < 14; i++) {
      final a = rng.range(0.08, _pi - 0.08);
      if ((math.cos(a) * 124).abs() < 40) continue;
      Bk.blurFill(c, Bk.blob(math.cos(a) * 124, 22 + math.sin(a) * 45, rng.range(4, 8), rng, sy: 0.6), 0x8C4A7A3A, 2);
    }
  }

  /// The two front claws, drawn over the crystal's foot.
  static void _nexusFront(Canvas c, int rc) {
    for (final s in const [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(21 * s, 13)
        ..lineTo(37 * s, 9.5)
        ..quadraticBezierTo(46 * s, -22, 19 * s, -46)
        ..quadraticBezierTo(31 * s, -20, 21 * s, 13)
        ..close();
      _claw(c, p, s, Offset(s < 0 ? -42 : 18, -30), Offset(s < 0 ? -20 : 42, 6));
      Bk.gem(c, 30 * s, 5, 2.8, rc);
    }
  }

  static void _nexusCrystal(Canvas c, int rc) {
    // a cluster around one great spire; the origin is its lower tip
    _shard(c, -22, -22, 104, 12, -0.44, darkC(rc, 0.16), ow: 3.6);
    _shard(c, 23, -20, 114, 13, 0.38, darkC(rc, 0.22), ow: 3.6);
    _shard(c, 0, 0, 180, 28, 0, rc, lo: 0.2, hi: 0.77, ow: 4.4);
    _shard(c, -19, -16, 64, 9.5, -0.2, lightC(rc, 0.08), ow: 3.2);
    _shard(c, 20, -12, 50, 8.5, 0.25, darkC(rc, 0.06), ow: 3.2);
    _clip(c, Bk.poly([0, 0, -28, -36, -24, -138.6, 0, -180, 24, -138.6, 28, -36]), () {
      Bk.bakeGlow(c, -3, -100, 46, 0xFFFFFF, 0.4);
      Bk.spec(c, -15, -110, 4, 34, 0.7);
    });
  }

  /// Turret range ring (WR: shown when a hero is close), red when it aims at
  /// me.
  static void range(Canvas c, double x, double y, double r, int rgb, double alpha, double time, {bool onMe = false}) {
    if (alpha <= 0.01) return;
    final col = onMe ? 0xFF4A3A : rgb;
    final cr = (col >> 16) & 255, cg = (col >> 8) & 255, cb = col & 255;
    _addS
      ..strokeWidth = onMe ? 5 : 3.5
      ..color = Color.fromRGBO(cr, cg, cb, (onMe ? 0.8 : 0.5) * alpha);
    c.drawCircle(Offset(x, y), r, _addS);
    _f.color = Color.fromRGBO(cr, cg, cb, (onMe ? 0.08 : 0.04) * alpha);
    c.drawCircle(Offset(x, y), r, _f);
  }

  /// A turret shot in flight: a crystal bolt from the turret's tip, [t] 0..1.
  static void turretShot(Canvas c, double x1, double y1, double x2, double y2, int rgb, double t) {
    final sx = x1, sy = y1 - turretTop;
    final px = sx + (x2 - sx) * t, py = sy + (y2 - sy) * t;
    final tx = sx + (x2 - sx) * math.max(0, t - 0.25), ty = sy + (y2 - sy) * math.max(0, t - 0.25);
    final cr = (rgb >> 16) & 255, cg = (rgb >> 8) & 255, cb = rgb & 255;
    _addS
      ..strokeWidth = 14
      ..color = Color.fromRGBO(cr, cg, cb, 0.3);
    c.drawLine(Offset(tx, ty), Offset(px, py), _addS);
    _addS
      ..strokeWidth = 5
      ..color = const Color.fromRGBO(255, 255, 255, 0.85);
    c.drawLine(Offset(tx, ty), Offset(px, py), _addS);
    Fx.glow(c, px, py, 26, rgb, 0.9);
    Fx.flare(c, px, py, 16, 0xFFFFFF, 0.9);
  }

  /// A caster minion's bolt in flight, [t] 0..1.
  static void minionShot(Canvas c, double x1, double y1, double x2, double y2, int rgb, double t) {
    final px = x1 + (x2 - x1) * t, py = y1 - 10 + (y2 - y1 + 10) * t;
    Fx.glow(c, px, py, 10, rgb, 0.9);
    Fx.flare(c, px, py, 5, 0xFFFFFF, 0.8);
  }
}
