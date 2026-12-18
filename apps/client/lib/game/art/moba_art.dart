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
  static const double turretHeight = 150 * _ts;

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

  // ================================================================ turrets

  /// A standing turret. [hp] 0..1 (cracks), [disarmed] a rebuilt base turret
  /// that cannot shoot yet, [aimX]/[aimY] its target (crystal glare).
  static void turret(Canvas c, double x, double y, int rgb, double time,
      {double hp = 1, bool disarmed = false, double hit = 0, bool shooting = false}) {
    Fx.shadow(c, x + 22, y + 24, 150, 74, 0.8);
    final spr = _g(10, rgb, const Rect.fromLTRB(-72, -150, 72, 44), _turret, res: 5);
    _sp.color = const Color(0xFFFFFFFF);
    spr.drawScaled(c, x, y, _ts, _sp);
    if (hp < 0.66) {
      c.save();
      c.translate(x, y);
      c.scale(_ts);
      c.translate(-x, -y);
      // cracks
      _addS
        ..strokeWidth = 2
        ..color = Color.fromRGBO(20, 14, 10, hp < 0.33 ? 0.85 : 0.55);
      _addS.blendMode = BlendMode.srcOver;
      c.drawPath(
          Path()
            ..moveTo(x - 12, y - 92)
            ..lineTo(x - 4, y - 70)
            ..lineTo(x - 14, y - 52)
            ..lineTo(x - 6, y - 30),
          _addS);
      if (hp < 0.33) {
        c.drawPath(
            Path()
              ..moveTo(x + 14, y - 84)
              ..lineTo(x + 6, y - 60)
              ..lineTo(x + 15, y - 38),
            _addS);
      }
      _addS.blendMode = BlendMode.plus;
      c.restore();
    }
    final cy = y - turretTop;
    if (disarmed) {
      Fx.glow(c, x, cy, 34, 0x8A8F9A, 0.5);
      return;
    }
    final pulse = 0.5 + 0.5 * math.sin(time * 2.4 + x * 0.01);
    Fx.glow(c, x, cy, 84 + (shooting ? 28 : 0), rgb, 0.45 + 0.15 * pulse + (shooting ? 0.25 : 0));
    Fx.flare(c, x - 6, cy - 12, 18 + 5 * pulse, 0xFFFFFF, 0.55);
    // rune ring at the foot
    Fx.glowOval(c, x, y + 8, 138, 70, rgb, 0.12 + 0.05 * pulse);
    if (hit > 0.05) Fx.glow(c, x, y - 60 * _ts, 150, 0xFFFFFF, 0.3 * hit);
  }

  static void _turret(Canvas c, int rc) {
    const stone = 0xFF8D8A86, stoneD = 0xFF5E5A58;
    // plinth: octagon seen slightly from above
    final plinth = Bk.poly([-58, 6, -40, -14, 40, -14, 58, 6, 58, 18, 40, 36, -40, 36, -58, 18]);
    Bk.ol(c, plinth, 4.2);
    Bk.lin(c, plinth, const Offset(0, -14), const Offset(0, 36), [lightC(stone, 0.25), stone, darkC(stone, 0.3)]);
    final top = Bk.poly([-58, 6, -40, -14, 40, -14, 58, 6, 40, 20, -40, 20]);
    Bk.dome(c, top, -16, -6, 60, lightC(stone, 0.12), hi: 0.25);
    // team runes on the plinth
    for (var i = 0; i < 5; i++) {
      final rx = -36 + i * 18.0;
      Bk.solid(c, Bk.poly([rx, 27, rx + 4, 23, rx + 8, 27, rx + 4, 31]), rc);
    }
    // column
    final col = Bk.poly([-24, 2, -18, -104, 18, -104, 24, 2]);
    Bk.ol(c, col, 4);
    Bk.lin(c, col, const Offset(-24, 0), const Offset(24, 0), [lightC(stone, 0.35), stone, stoneD]);
    for (final by in const [-30.0, -62.0, -92.0]) {
      final band = Bk.poly([-22, by + 5, -21, by - 3, 21, by - 3, 22, by + 5]);
      Bk.ol(c, band, 2.4);
      Bk.lin(c, band, const Offset(-22, 0), const Offset(22, 0), [lightC(rc, 0.35), rc, darkC(rc, 0.4)]);
    }
    // cradle and crystal
    final cradle = Bk.poly([-30, -102, -20, -116, 20, -116, 30, -102, 20, -96, -20, -96]);
    Bk.ol(c, cradle, 3.6);
    Bk.lin(c, cradle, const Offset(0, -116), const Offset(0, -96), [lightC(stoneD, 0.4), stoneD]);
    for (final s in const [-1.0, 1.0]) {
      final prong = Bk.poly([s * 22, -110, s * 30, -138, s * 18, -118]);
      Bk.ol(c, prong, 2.6);
      Bk.solid(c, prong, stoneD);
    }
    final gem = Bk.poly([0, -146, 13, -128, 0, -110, -13, -128]);
    Bk.ol(c, gem, 3.2);
    Bk.lin(c, gem, const Offset(-13, -146), const Offset(13, -110), [lightC(rc, 0.75), rc, darkC(rc, 0.35)]);
    Bk.solid(c, Bk.poly([0, -146, -13, -128, 0, -128]), withA(0xFFFFFFFF, 0.3));
    Bk.spec(c, -9, 0, 3, 60, 0.35);
  }

  /// A fallen turret: broken plinth and scattered stones.
  static void rubble(Canvas c, double x, double y, int rgb) {
    final spr = _g(11, rgb, const Rect.fromLTRB(-72, -60, 72, 44), _rubble, res: 4);
    _sp.color = const Color(0xFFFFFFFF);
    spr.drawScaled(c, x, y, _ts, _sp);
  }

  static void _rubble(Canvas c, int rc) {
    const stone = 0xFF6E6A66;
    final plinth = Bk.poly([-58, 6, -40, -14, 40, -14, 58, 6, 58, 18, 40, 36, -40, 36, -58, 18]);
    Bk.ol(c, plinth, 4);
    Bk.lin(c, plinth, const Offset(0, -14), const Offset(0, 36), [lightC(stone, 0.15), darkC(stone, 0.35)]);
    final stump = Bk.poly([-24, 2, -20, -34, -6, -26, 4, -44, 18, -30, 24, 2]);
    Bk.ol(c, stump, 3.6);
    Bk.lin(c, stump, const Offset(-24, 0), const Offset(24, 0), [lightC(stone, 0.25), stone, darkC(stone, 0.3)]);
    final rng = ArtRng(7);
    for (var i = 0; i < 9; i++) {
      final a = rng.range(0, 2 * _pi), d = rng.range(30, 64);
      final bx = math.cos(a) * d, by = math.sin(a) * d * 0.55 + 8;
      final r = rng.range(5, 11);
      final b = Bk.blob(bx, by, r, rng);
      Bk.part(c, b, bx - 2, by - 2, r * 1.2, stone, ow: 2.4);
    }
    Bk.solid(c, Bk.poly([-10, -10, -4, -16, 2, -10, -4, -4]), withA(darkC(rc, 0.3), 0.9));
  }

  // ================================================================ nexus

  /// The nexus: a great crystal over a rune platform; [shield] 0..1 is the
  /// early-game shield still up.
  static void nexus(Canvas c, double x, double y, int rgb, double time, {double hp = 1, double shield = 0, double hit = 0}) {
    const k = _ns;
    Fx.shadow(c, x + 8 * k, y + 10 * k, 120 * k, 60 * k, 0.7);
    final base = _g(12, rgb, const Rect.fromLTRB(-130, -70, 130, 80), _nexusBase, res: 4);
    _sp.color = const Color(0xFFFFFFFF);
    base.drawScaled(c, x, y, k, _sp);
    final pulse = 0.5 + 0.5 * math.sin(time * 1.8);
    Fx.glowOval(c, x, y + 4 * k, 120 * k, 64 * k, rgb, 0.18 + 0.08 * pulse);
    final bob = math.sin(time * 1.4) * 5 * k;
    Fx.glow(c, x, y - 90 * k + bob, 90 * k, rgb, 0.35 + 0.15 * pulse * hp);
    final cr = _g(13, rgb, const Rect.fromLTRB(-60, -190, 60, 20), _nexusCrystal, res: 4);
    cr.drawScaled(c, x, y - 20 * k + bob, k, _sp);
    // orbiting shards
    for (var i = 0; i < 4; i++) {
      final a = time * 0.8 + i * _pi / 2;
      final sx = x + math.cos(a) * 78 * k, sy = y - 70 * k + math.sin(a) * 26 * k + bob;
      Fx.glow(c, sx, sy, 10 * k, rgb, 0.8);
      Fx.flare(c, sx, sy, 6 * k, 0xFFFFFF, 0.6);
    }
    if (shield > 0.01) {
      final o = Offset(x, y - 60 * k);
      _addS
        ..strokeWidth = 6 * k
        ..color = Color.fromRGBO(200, 235, 255, 0.35 * shield + 0.1 * pulse * shield);
      c.drawOval(Rect.fromCenter(center: o, width: 280 * k, height: 260 * k), _addS);
      _f.color = Color.fromRGBO(160, 220, 255, 0.06 * shield);
      c.drawOval(Rect.fromCenter(center: o, width: 280 * k, height: 260 * k), _f);
    }
    if (hit > 0.05) Fx.glow(c, x, y - 80 * k, 110 * k, 0xFFFFFF, 0.3 * hit);
  }

  static void _nexusBase(Canvas c, int rc) {
    const stone = 0xFF8A8682;
    final ring = Bk.oval(0, 6, 124, 66);
    Bk.ol(c, ring, 4.4);
    Bk.lin(c, ring, const Offset(0, -60), const Offset(0, 72), [lightC(stone, 0.25), stone, darkC(stone, 0.35)]);
    final top = Bk.oval(0, 0, 112, 56);
    Bk.dome(c, top, -30, -20, 120, lightC(stone, 0.1), hi: 0.2);
    final inner = Bk.oval(0, 0, 70, 34);
    Bk.ol(c, inner, 3);
    Bk.dome(c, inner, -10, -8, 70, darkC(stone, 0.2));
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * 2 * _pi;
      final rx = math.cos(a) * 92, ry = math.sin(a) * 45;
      Bk.solid(c, Bk.poly([rx, ry - 5, rx + 6, ry, rx, ry + 5, rx - 6, ry]), rc);
    }
  }

  static void _nexusCrystal(Canvas c, int rc) {
    // a cluster: a tall central spire and two side shards
    void shard(List<double> p, double hi) {
      final path = Bk.poly(p);
      Bk.ol(c, path, 4);
      Bk.lin(c, path, Offset(p[0] - 30, p[1]), Offset(p[0] + 30, p[1] + 160), [lightC(rc, hi), rc, darkC(rc, 0.4)]);
    }

    shard([-34, -110, -18, -70, -24, -4, -44, 0, -52, -64], 0.55);
    shard([34, -120, 52, -70, 44, 0, 24, -4, 18, -70], 0.6);
    shard([0, -184, 30, -100, 18, 0, 0, 14, -18, 0, -30, -100], 0.8);
    Bk.solid(c, Bk.poly([0, -184, -30, -100, -18, 0, 0, 14, 0, -100]), withA(0xFFFFFFFF, 0.2));
    Bk.line(c, Bk.poly([0, -184, 0, 14], close: false), withA(0xFFFFFFFF, 0.35), 2);
    Bk.spec(c, -10, -120, 5, 26, 0.7);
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
