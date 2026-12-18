// VFX of the heroes added after the first seven (Hakon, Morga, Rikko, Vhar,
// Nyx): missiles, traps (armed / arming), chain arena wall and telegraphs,
// grenade fuse, gravity well and singularity. VfxArt asks here first.
import 'dart:math' as math;
import 'dart:ui';

import 'package:game_core/data.dart';

import 'art_kit.dart';
import 'cel_kit.dart';

class HeroVfx {
  static const double _pi = math.pi;
  static const int _amber = 0xFFB347, _ember = 0xFF7A2A, _cyan = 0x5CF0FF, _void = 0x8C9CFF, _gold = 0xE8C060;
  static const int _fly = 0xE8FF7A, _verd = 0x6FD8B8;
  static final Paint _f = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Map<String, Sprite> _sp = {};
  static final Paint _p = Paint()..filterQuality = FilterQuality.low;

  static Sprite _sprite(String k, Sprite Function() make) => _sp[k] ??= make();

  static void _light() {
    Cel.lx = 0.45;
    Cel.ly = -0.89;
  }

  static void _rot(Canvas c, double x, double y, double a, Sprite s, [double k = 1]) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    if (k != 1) c.scale(k);
    s.draw(c, _p);
    c.restore();
  }

  static void _trail(Canvas c, double x, double y, double ca, double sa, double len, int rgb, double w, double a) {
    _s
      ..strokeWidth = w
      ..shader = lg(Offset(x, y), Offset(x - ca * len, y - sa * len),
          [Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, a), const Color(0x00000000)]);
    c.drawLine(Offset(x, y), Offset(x - ca * len, y - sa * len), _s);
    _s.shader = null;
  }

  // ------------------------------------------------------------ missiles
  static bool projectile(Canvas c, String id, double x, double y, double angle, double time) {
    final ca = math.cos(angle), sa = math.sin(angle);
    switch (id) {
      case 'crossbow':
        _trail(c, x, y, ca, sa, 46, _amber, 3, 0.55);
        Fx.glow(c, x, y, 14, _amber, 0.45);
        _rot(c, x, y, angle, _sprite('bolt', _bakeBolt));
      case 'ricochet_bolt':
      case 'echo_chamber':
        final small = id == 'echo_chamber';
        _trail(c, x, y, ca, sa, small ? 30 : 40, _cyan, small ? 2.4 : 3, 0.7);
        Fx.glow(c, x, y, small ? 12 : 16, _cyan, 0.55);
        _rot(c, x, y, angle, _sprite('rbolt', _bakeRicochet), small ? 0.8 : 1);
        if (((time * 20).floor() + x.floor()) % 3 == 0) Fx.flare(c, x - ca * 6, y - sa * 6, 7, 0xBFFAFF, 0.7, time * 9);
      case 'grapple':
        Fx.glow(c, x, y, 16, _ember, 0.45);
        _rot(c, x, y, angle, _sprite('hook', _bakeHook));
      case 'bounce_grenade':
        Fx.shadow(c, x + 3, y + 5, 9, 7, 0.6);
        _rot(c, x, y, time * 14, _sprite('grenade', _bakeGrenade));
        final blink = (time * 6).floor().isEven;
        Fx.glow(c, x, y, blink ? 12 : 7, _cyan, blink ? 0.8 : 0.4);
      case 'saw_disc':
        Fx.glow(c, x, y, 22, _cyan, 0.3);
        _rot(c, x, y, time * 26, _sprite('saw', _bakeSaw));
        for (var i = 0; i < 3; i++) {
          final a = time * 26 + i * 2.1;
          Fx.flare(c, x + math.cos(a) * 15, y + math.sin(a) * 15, 5, 0xFFE8A0, 0.6, a);
        }
      case 'void_orb':
        _trail(c, x, y, ca, sa, 34, _void, 7, 0.4);
        Fx.glow(c, x, y, 22, _void, 0.55);
        Fx.glow(c, x, y, 10, 0x1A2250, 0.9);
        _f.color = const Color(0xFF0A0E24);
        c.drawCircle(Offset(x, y), 6, _f);
        _s
          ..strokeWidth = 1.2
          ..color = const Color(0xFFE8C060);
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 18, height: 6), _s);
        Fx.glow(c, x + 1.5, y - 1.5, 2.4, 0xFFFFFF, 0.8);
      case 'transposition':
        Fx.glow(c, x, y, 24, _void, 0.5);
        for (var i = 0; i < 2; i++) {
          final a = time * 10 + i * _pi;
          final px = x + math.cos(a) * 8, py = y + math.sin(a) * 8;
          Fx.glow(c, px, py, 7, i == 0 ? _void : _gold, 0.85);
          Fx.glow(c, px, py, 2.4, 0xFFFFFF, 0.9);
        }
        _s
          ..strokeWidth = 1.4
          ..color = const Color(0xCCBFC8FF);
        c.drawCircle(Offset(x, y), 11, _s);
      case 'firefly':
        // Lioba: a drifting firefly, pale wings, warm wake
        final bob = math.sin(time * 18 + x * 0.05) * 2.5;
        final fx = x - sa * bob, fy = y + ca * bob;
        _trail(c, fx, fy, ca, sa, 30, _fly, 2.4, 0.55);
        Fx.glow(c, fx, fy, 15, _fly, 0.6);
        _f.color = const Color(0x99FFFFFF);
        final w = math.sin(time * 60).abs() * 4 + 2;
        c.drawOval(Rect.fromCenter(center: Offset(fx + sa * 4, fy - ca * 4), width: 5, height: w), _f);
        c.drawOval(Rect.fromCenter(center: Offset(fx - sa * 4, fy + ca * 4), width: 5, height: w), _f);
        Fx.glow(c, fx, fy, 4.5, 0xFFFFE0, 1);
      case 'ink_dart':
      case 'quill':
      case 'black_tide':
        // Sumi: ink that travels as a wet brush stroke (true black + paper
        // white edge so it reads on any ground), red seal spark on the quill
        final big = id != 'ink_dart';
        final len = id == 'quill' ? 70.0 : (big ? 44.0 : 30.0), wid = id == 'black_tide' ? 20.0 : (big ? 9.0 : 6.0);
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        final stroke = Path()
          ..moveTo(8, 0)
          ..quadraticBezierTo(0, -wid * 0.55, -len, -wid * 0.12)
          ..lineTo(-len * 0.8, 0)
          ..lineTo(-len, wid * 0.12)
          ..quadraticBezierTo(0, wid * 0.55, 8, 0)
          ..close();
        if (id == 'black_tide') {
          // a crest: bowed front
          final crest = Path()
            ..moveTo(6, -wid)
            ..quadraticBezierTo(16, 0, 6, wid)
            ..quadraticBezierTo(-len * 0.5, wid * 0.5, -len, 0)
            ..quadraticBezierTo(-len * 0.5, -wid * 0.5, 6, -wid)
            ..close();
          _s
            ..strokeWidth = 2.4
            ..color = const Color(0xB0F2EEE6);
          c.drawPath(crest, _s);
          _f.color = const Color(0xF0101016);
          c.drawPath(crest, _f);
          _s
            ..strokeWidth = 1.4
            ..color = const Color(0xCCF2EEE6);
          c.drawArc(Rect.fromCenter(center: const Offset(-2, 0), width: 22, height: wid * 1.8), -1.1, 2.2, false, _s);
        } else {
          _s
            ..strokeWidth = 2
            ..color = const Color(0x99F2EEE6);
          c.drawPath(stroke, _s);
          _f.color = const Color(0xFF101016);
          c.drawPath(stroke, _f);
          _f.color = const Color(0xCCFFFFFF);
          c.drawOval(const Rect.fromLTRB(1, -2.2, 5, -0.6), _f);
        }
        c.restore();
        for (var i = 0; i < 3; i++) {
          final u = ((time * 3 + i * 0.37) % 1.0);
          final d = 10 + u * len, lat = math.sin(i * 2.4 + x * 0.03) * wid * 0.7;
          _f.color = Color.fromRGBO(16, 16, 22, 0.9 * (1 - u));
          c.drawCircle(Offset(x - ca * d - sa * lat, y - sa * d + ca * lat), 2.2 * (1 - u) + 0.6, _f);
        }
        if (id == 'quill') Fx.flare(c, x + ca * 6, y + sa * 6, 8, 0xE0303A, 0.9, time * 6);
      default:
        return false;
    }
    return true;
  }

  /// Morga's hook: iron chain from the caster's hand to the hook head.
  static void hookChain(Canvas c, double x0, double y0, double x1, double y1, double time) {
    final dx = x1 - x0, dy = y1 - y0;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 8) return;
    final ux = dx / d, uy = dy / d;
    final n = (d / 7).floor();
    for (var i = 1; i < n; i++) {
      final u = i / n;
      final px = x0 + dx * u, py = y0 + dy * u;
      c.save();
      c.translate(px, py);
      c.rotate(math.atan2(uy, ux) + (i.isEven ? 0 : _pi / 2));
      _s
        ..strokeWidth = 2.6
        ..color = const Color(0xE0140C0C);
      c.drawOval(const Rect.fromLTRB(-4, -2, 4, 2), _s);
      _s
        ..strokeWidth = 1.2
        ..color = Color(i % 4 == 0 ? 0xFFFF8A3A : 0xFF9A8A80);
      c.drawOval(const Rect.fromLTRB(-4, -2, 4, 2), _s);
      c.restore();
    }
  }

  // ------------------------------------------------------------ areas
  static bool area(Canvas c, String id, SpellDef? def, double x, double y, double radius,
      {required double delayLeft, required double remaining, required double time, required bool friendly}) {
    final ctr = Offset(x, y);
    switch (id) {
      case 'jaw_trap':
      case 'great_hunt':
      case 'spike_mine':
        final total = (def?.delay ?? 0.8) <= 0 ? 0.8 : def!.delay;
        final arm = delayLeft > 0 ? (1 - delayLeft / total).clamp(0.0, 1.0) : 1.0;
        final fade = (remaining / 0.4).clamp(0.0, 1.0);
        if (fade <= 0) return true;
        final r = radius <= 0 ? 52.0 : radius;
        final armed = delayLeft <= 0;
        final mine = id == 'spike_mine';
        // dug-in soil ring, then the iron (armed: closed teeth glint, amber
        // pulse; arming: jaws open, dimmer)
        _f.color = Color.fromRGBO(20, 12, 6, 0.32 * fade);
        c.drawCircle(ctr, r * 0.72, _f);
        if (armed) {
          final pu = 0.5 + 0.5 * math.sin(time * 3 + x * 0.01);
          Fx.glow(c, x, y, r * 0.85, mine ? 0xFF7A3A : _amber, (0.08 + pu * 0.08) * fade);
        }
        c.save();
        c.translate(x, y);
        c.scale(r / 52);
        _p.color = Color.fromRGBO(255, 255, 255, (armed ? 0.95 : 0.55) * fade);
        _sprite(mine ? 'mine' : (armed ? 'jawsShut' : 'jawsOpen'), mine ? _bakeMine : (armed ? _bakeJawsShut : _bakeJawsOpen))
            .draw(c, _p);
        c.restore();
        if (!armed) {
          // arming ring fills in
          _s
            ..strokeWidth = 1.6
            ..color = Color.fromRGBO(255, 190, 110, 0.7 * fade);
          c.drawArc(Rect.fromCircle(center: ctr, radius: r * 0.8), -_pi / 2, 2 * _pi * arm, false, _s);
        }
        if (mine && armed && def != null && def.blastRadius > 0) {
          _s
            ..strokeWidth = 1
            ..color = Color.fromRGBO(255, 120, 60, 0.18 * fade);
          c.drawCircle(ctr, def.blastRadius, _s);
        }
      case 'chain_arena':
        if (delayLeft <= 0) return true;
        final total = (def?.delay ?? 0.5) <= 0 ? 0.5 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        Fx.glow(c, x, y, radius, _ember, 0.08 + prog * 0.12);
        _s
          ..strokeWidth = 3 + prog * 3
          ..color = Color.fromRGBO(255, 122, 42, 0.25 + prog * 0.5);
        c.drawArc(Rect.fromCircle(center: ctr, radius: radius), time * 3, 2 * _pi * prog, false, _s);
        for (var i = 0; i < 12; i++) {
          final a = i / 12 * 2 * _pi;
          Fx.glow(c, x + math.cos(a) * radius, y + math.sin(a) * radius, 6 + prog * 6, _ember, 0.3 + prog * 0.5);
        }
      case 'bounce_grenade':
        if (delayLeft <= 0) return true;
        final total = (def?.delay ?? 1) <= 0 ? 1.0 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        final blink = (time * (6 + prog * 14)).floor().isEven;
        _f.color = Color.fromRGBO(30, 26, 10, 0.16 + 0.12 * prog);
        c.drawCircle(ctr, radius, _f);
        _s
          ..strokeWidth = 1.8
          ..color = Color.fromRGBO(242, 194, 48, 0.5 + 0.4 * prog);
        c.drawCircle(ctr, radius, _s);
        _s.strokeWidth = 1.2;
        c.drawCircle(ctr, radius * prog, _s);
        _rot(c, x, y, 0.4, _sprite('grenade', _bakeGrenade));
        Fx.glow(c, x, y, blink ? 16 : 8, blink ? 0xFF3A2A : _cyan, 0.85);
      case 'gravity_well':
        if (delayLeft <= 0) return true;
        final total = (def?.delay ?? 0.6) <= 0 ? 0.6 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        _vortex(c, x, y, radius, time, 0.35 + prog * 0.5, inward: prog);
      case 'singularity':
        final live = delayLeft <= 0;
        final fade = live ? (remaining / 0.3).clamp(0.0, 1.0) : 0.5;
        _vortex(c, x, y, radius, time * 1.6, fade, inward: 1, big: true);
        if (live) {
          Fx.glow(c, x, y, 26 + 6 * math.sin(time * 6), 0x05040C, 0.95);
          Fx.glow(c, x, y, 34, _void, 0.45 * fade);
          _s
            ..strokeWidth = 2
            ..color = Color.fromRGBO(232, 192, 96, 0.7 * fade);
          c.drawCircle(ctr, 16, _s);
        }
      case 'tocsin':
        // Dombart: the great bell tolls; rings close in on him as it winds up
        if (delayLeft <= 0) return true;
        final total = (def?.delay ?? 0.6) <= 0 ? 0.6 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        _f.color = Color.fromRGBO(40, 24, 12, 0.14 + 0.12 * prog);
        c.drawCircle(ctr, radius, _f);
        _s
          ..strokeWidth = 2.2
          ..color = Color.fromRGBO(192, 106, 58, 0.55 + 0.35 * prog);
        c.drawCircle(ctr, radius, _s);
        for (var i = 0; i < 3; i++) {
          final u = (prog * 1.4 + i / 3) % 1.0;
          _s
            ..strokeWidth = 1.6 + 1.6 * u
            ..color = Color.fromRGBO(111, 216, 184, 0.7 * u);
          c.drawCircle(ctr, radius * (1 - u * 0.85), _s);
        }
        for (var i = 0; i < 8; i++) {
          final a = i / 8 * 2 * _pi + time * 0.6;
          final r0 = radius * (1 - prog * 0.5);
          Fx.glow(c, x + math.cos(a) * r0, y + math.sin(a) * r0, 5 + prog * 5, _verd, 0.35 + prog * 0.4);
        }
        Fx.glow(c, x, y, 30 + prog * 30, _verd, 0.12 + prog * 0.2);
      case 'seal':
        // Sumi: an ink circle is brushed on the ground, the red seal stamps
        if (delayLeft <= 0) return true;
        final total = (def?.delay ?? 0.6) <= 0 ? 0.6 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        _f.color = Color.fromRGBO(242, 238, 230, 0.10 + 0.08 * prog);
        c.drawCircle(ctr, radius, _f);
        _s
          ..strokeWidth = 5
          ..color = const Color(0x66F2EEE6);
        c.drawArc(Rect.fromCircle(center: ctr, radius: radius), -_pi / 2, 2 * _pi * prog, false, _s);
        _s
          ..strokeWidth = 3.4
          ..color = const Color(0xF0101016);
        c.drawArc(Rect.fromCircle(center: ctr, radius: radius), -_pi / 2, 2 * _pi * prog, false, _s);
        final q = radius * 0.34 * (1.6 - 0.6 * prog);
        final sq = RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: q * 2, height: q * 2), const Radius.circular(4));
        _f.color = Color.fromRGBO(224, 48, 58, 0.25 + 0.55 * prog);
        c.drawRRect(sq, _f);
        _s
          ..strokeWidth = 1.6
          ..color = Color.fromRGBO(255, 232, 224, 0.4 + 0.5 * prog);
        c.drawRRect(sq.deflate(q * 0.22), _s);
      default:
        return false;
    }
    return true;
  }

  static void _vortex(Canvas c, double x, double y, double r, double t, double a, {double inward = 0, bool big = false}) {
    _f.color = Color.fromRGBO(8, 10, 30, 0.28 * a);
    c.drawCircle(Offset(x, y), r, _f);
    Fx.glow(c, x, y, r * 0.9, _void, 0.16 * a);
    for (var arm = 0; arm < (big ? 5 : 4); arm++) {
      final p = Path();
      for (var k = 0; k <= 18; k++) {
        final u = k / 18;
        final an = arm * 2 * _pi / (big ? 5 : 4) + u * 2.4 - t * 2.2;
        final rr = r * (1 - u * 0.85);
        final px = x + math.cos(an) * rr, py = y + math.sin(an) * rr;
        if (k == 0) {
          p.moveTo(px, py);
        } else {
          p.lineTo(px, py);
        }
      }
      _s
        ..strokeWidth = big ? 3 : 2
        ..color = Color.fromRGBO(140, 156, 255, 0.45 * a);
      c.drawPath(p, _s);
    }
    _s
      ..strokeWidth = 1.6
      ..color = Color.fromRGBO(232, 192, 96, 0.6 * a);
    c.drawCircle(Offset(x, y), r, _s);
    // motes sucked toward the centre
    for (var i = 0; i < 8; i++) {
      final u = (t * 0.6 + i / 8) % 1.0;
      final an = i * 0.79 + u * 2;
      final rr = r * (1 - u) * (0.6 + 0.4 * inward);
      Fx.glow(c, x + math.cos(an) * rr, y + math.sin(an) * rr, 3, i.isEven ? _void : _gold, 0.7 * a * math.sin(u * _pi));
    }
  }

  /// Morga's chain-arena ring segment (an IceWall of radius 16).
  /// Queues its posts and links in [FxBatch]: flush after the walls.
  static void chainWall(Canvas c, double x1, double y1, double x2, double y2, double remaining, double time) {
    final fade = (remaining / 0.4).clamp(0.0, 1.0);
    final dx = x2 - x1, dy = y2 - y1;
    final d = math.sqrt(dx * dx + dy * dy);
    Fx.glow(c, (x1 + x2) / 2, (y1 + y2) / 2, d * 0.5 + 14, _ember, 0.12 * fade);
    // iron posts at the ends + taut glowing chain: two atlas draws
    FxBatch.addNormal(c, FxBatch.cPost, x1, y1, 1 / FxBatch.postRes, 0, 0xFFFFFF, fade);
    FxBatch.addNormal(c, FxBatch.cPost, x2, y2, 1 / FxBatch.postRes, 0, 0xFFFFFF, fade);
    FxBatch.glow(c, x1, y1, 7, _ember, 0.5 * fade);
    FxBatch.glow(c, x2, y2, 7, _ember, 0.5 * fade);
    if (d >= 2) {
      final ang = math.atan2(dy, dx);
      final n = math.max(2, (d / 8).floor());
      for (var i = 0; i <= n; i++) {
        final u = i / n;
        final px = x1 + dx * u, py = y1 + dy * u + math.sin(time * 4 + i) * 0.6;
        FxBatch.addNormal(c, i % 3 == 0 ? FxBatch.cLinkHot : FxBatch.cLink, px, py, 1 / FxBatch.linkRes,
            ang + (i.isEven ? 0 : _pi / 2), 0xFFFFFF, fade);
        if (i % 3 == 0) FxBatch.glow(c, px, py, 5, _ember, 0.5 * fade);
      }
    }
  }

  // ------------------------------------------------------------ sprites
  static Sprite _bakeBolt() => Sprite.bake(const Rect.fromLTRB(-18, -5, 8, 5), (c) {
        _light();
        Cel.seg(c, -16, 0, 2, 0, 0xFF4A3220, 1.8);
        Cel.part(c, Path()..moveTo(1, -2.4)..lineTo(7, 0)..lineTo(1, 2.4)..close(), 0xFFE8C36A, ow: 0.7, d: 0.5, h: 0.3);
        for (final s in const [-1.0, 1.0]) {
          Cel.part(c, Path()..moveTo(-16, 0)..lineTo(-12, s * 3.4)..lineTo(-9, 0)..close(), 0xFFE8C36A, ow: 0.5, d: 0.4, h: 0.2);
        }
      });

  static Sprite _bakeRicochet() => Sprite.bake(const Rect.fromLTRB(-14, -5, 9, 5), (c) {
        _light();
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-12, -1.6, 4, 1.6, const Radius.circular(1.2))), 0xFF26242A,
            ow: 0.7, d: 0.5, h: 0.3);
        Cel.seg(c, -11, 0, 3, 0, 0xFFF2C230, 0.7);
        Cel.part(c, Path()..moveTo(3, -3)..lineTo(8.5, 0)..lineTo(3, 3)..close(), 0xFFB8F8FF, ow: 0.6, d: 0.4, h: 0.3);
        Cel.emit(c, Bk.circle(4.5, 0, 1.2), 0x5CF0FF, 1.4);
      });

  static Sprite _bakeHook() => Sprite.bake(const Rect.fromLTRB(-10, -10, 12, 10), (c) {
        _light();
        for (final s in const [-1.0, 1.0]) {
          final p = Path()
            ..moveTo(2, 0)
            ..quadraticBezierTo(8, s * 2, 9, s * 8)
            ..lineTo(6, s * 6.4)
            ..quadraticBezierTo(5, s * 3, -1, s * 1.6)
            ..close();
          Cel.part(c, p, 0xFF6A6466, ow: 0.9, d: 0.8, h: 0.5, hiC: 0xFFD8D0CC);
        }
        Cel.part(c, Path()..moveTo(-8, -2)..lineTo(4, -1.6)..lineTo(11, 0)..lineTo(4, 1.6)..lineTo(-8, 2)..close(), 0xFF3A3638,
            ow: 1.0, d: 0.7, h: 0.5, hiC: 0xFF9A9496);
        Cel.emit(c, Bk.circle(-5, 0, 1.4), 0xFF7A2A, 1.4);
      });

  static Sprite _bakeGrenade() => Sprite.bake(const Rect.fromLTRB(-10, -10, 10, 10), (c) {
        _light();
        final b = Bk.circle(0, 0, 7);
        Cel.part(c, b, 0xFFF2C230, ow: 1.1, d: 1.6, h: 0.9, hiC: 0xFFFFF0A0);
        c.save();
        c.clipPath(b);
        for (var x = -14.0; x < 10; x += 4.4) {
          Cel.fill(c, Path()..moveTo(x, -8)..lineTo(x + 2.2, -8)..lineTo(x + 18.2, 8)..lineTo(x + 16, 8)..close(), 0xFF26242A);
        }
        c.restore();
        Cel.part(c, Bk.circle(0, 0, 2.6), 0xFF3A3640, ow: 0.6, d: 0.5, h: 0.3);
        Cel.emit(c, Bk.circle(0, 0, 1.4), 0x5CF0FF, 1.4);
      });

  static Sprite _bakeSaw() => Sprite.bake(const Rect.fromLTRB(-16, -16, 16, 16), (c) {
        _light();
        final p = Path();
        for (var i = 0; i < 24; i++) {
          final a = i / 24 * 2 * _pi;
          final r = i.isEven ? 14.0 : 10.5;
          final px = math.cos(a) * r, py = math.sin(a) * r;
          if (i == 0) {
            p.moveTo(px, py);
          } else {
            p.lineTo(px, py);
          }
        }
        p.close();
        Cel.part(c, p, 0xFFB8B8C0, ow: 1.0, d: 1.4, h: 0.8, hiC: 0xFFF4F4FA);
        Cel.part(c, Bk.circle(0, 0, 7), 0xFFF2C230, ow: 0.8, d: 1.0, h: 0.6);
        Cel.part(c, Bk.circle(0, 0, 2.6), 0xFF26242A, ow: 0.6, d: 0.4, h: 0.3);
        for (var i = 0; i < 3; i++) {
          final a = i * 2 * _pi / 3;
          Cel.fill(c, Bk.circle(math.cos(a) * 4.6, math.sin(a) * 4.6, 1.1), 0xFF26242A);
        }
      });

  static void _jawRing(Canvas c, double open) {
    // iron ring + two jaw arcs with teeth; [open] 0 shut .. 1 wide open
    _light();
    Cel.part(c, Bk.circle(0, 0, 24), 0xFF5C5A58, ow: 1.2, d: 1.4, h: 0.8, hiC: 0xFFB0AAA0);
    Cel.fill(c, Bk.circle(0, 0, 20), 0xFF2A2018);
    for (final s in const [-1.0, 1.0]) {
      final off = s * (2 + open * 8);
      final jaw = Path()..addArc(Rect.fromCircle(center: Offset(0, off), radius: 17), s > 0 ? 0.25 : _pi + 0.25, _pi - 0.5);
      Cel.stroke(c, jaw, 0xFF140C08, 5);
      Cel.stroke(c, jaw, 0xFF8A8478, 2.6);
      for (var i = 0; i < 7; i++) {
        final a = (s > 0 ? 0.35 : _pi + 0.35) + i / 6 * (_pi - 0.7);
        final px = math.cos(a) * 17, py = off + math.sin(a) * 17;
        final t = Path()
          ..moveTo(px - math.sin(a) * 1.8, py + math.cos(a) * 1.8)
          ..lineTo(px - math.cos(a) * 5.5, py - math.sin(a) * 5.5)
          ..lineTo(px + math.sin(a) * 1.8, py - math.cos(a) * 1.8)
          ..close();
        Cel.part(c, t, 0xFFE8E0D0, ow: 0.5, d: 0.4, h: 0.3);
      }
    }
    Cel.part(c, Bk.oval(0, 0, 4.6, 3.4), 0xFFB08A3A, ow: 0.8, d: 0.6, h: 0.4, hiC: 0xFFFFE0A0);
    Cel.seg(c, -24, 0, -30, 0, 0xFF5C5A58, 2);
  }

  static Sprite _bakeJawsShut() => Sprite.bake(const Rect.fromLTRB(-32, -30, 30, 30), (c) => _jawRing(c, 0));
  static Sprite _bakeJawsOpen() => Sprite.bake(const Rect.fromLTRB(-32, -30, 30, 30), (c) => _jawRing(c, 1));

  static Sprite _bakeMine() => Sprite.bake(const Rect.fromLTRB(-30, -30, 30, 30), (c) {
        _light();
        for (var i = 0; i < 12; i++) {
          final a = i / 12 * 2 * _pi;
          final sp = Path()
            ..moveTo(math.cos(a - 0.18) * 14, math.sin(a - 0.18) * 14)
            ..lineTo(math.cos(a) * 26, math.sin(a) * 26)
            ..lineTo(math.cos(a + 0.18) * 14, math.sin(a + 0.18) * 14)
            ..close();
          Cel.part(c, sp, 0xFFD8D0C0, ow: 0.7, d: 0.6, h: 0.4);
        }
        Cel.part(c, Bk.circle(0, 0, 15), 0xFF4A3A2A, ow: 1.2, d: 1.6, h: 0.9, hiC: 0xFF9A7A5A);
        Cel.part(c, Bk.circle(0, 0, 6), 0xFF2A2018, ow: 0.8, d: 0.6, h: 0.4);
        Cel.emit(c, Bk.circle(0, 0, 3), 0xFF7A3A, 2);
      });
}
