import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../game/art/hero_art.dart';
import '../game/art/icons.dart';
import '../game/match_controller.dart';
import '../game/portrait_cache.dart';
import 'text_cache.dart';

/// In-game HUD painted every frame: counters, zone timer, minimap, health,
/// equipment.
class HudOverlay extends StatelessWidget {
  final MatchController controller;
  const HudOverlay({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _HudPainter(controller),
      ),
    );
  }
}

class _HudPainter extends CustomPainter {
  final MatchController c;
  static final TextCache _t = TextCache();
  static ui.Image? _miniMap;
  static int _miniSeed = -1;

  _HudPainter(this.c) : super(repaint: c.frame);

  @override
  void paint(Canvas canvas, Size size) {
    final s = c.session;
    final snap = s.latest;
    if (snap == null) return;
    final u = (size.height / 400).clamp(0.75, 1.5);

    _counters(canvas, u, snap);
    _zoneTimer(canvas, size, u);
    _minimap(canvas, size, u);
    if (Settings.showFps && c.measuredFps > 0) {
      final f = c.measuredFps;
      final col = f >= 100
          ? const Color(0xFF7ED3A2)
          : f >= 50
              ? const Color(0xFFECE6D6)
              : f >= 28
                  ? const Color(0xFFFFC94D)
                  : const Color(0xFFE0705E);
      final tp = _t.get('$f FPS', 9 * u, col, weight: FontWeight.w800);
      tp.paint(canvas, Offset(size.width - 12 * u - tp.width, 10 * u + 128 * u + 22 * u));
    }
    if (s.alive) {
      _health(canvas, size, u);
      _lives(canvas, u, c.me);
    } else if ((snap.self?.respawnTimer ?? 0) > 0 && !s.spectating) {
      _respawnPanel(canvas, size, u, snap.self!);
    } else if (s.spectating && c.end.value == null) {
      final name = c.nameOf(snap.perspective);
      _pill(canvas, Offset(size.width / 2, size.height - 40 * u), 'SPECTATEUR · $name', u,
          const Color(0xCC1A1030));
    }
  }

  /// Remaining lives (hearts) under the counters, or the Dernier souffle tag.
  void _lives(Canvas canvas, double u, Player me) {
    if (c.tutorial != null) return;
    final y = 18 * u;
    if (me.lastStand) {
      _t.get('DERNIER SOUFFLE', 9.5 * u, const Color(0xFFFFC94D), weight: FontWeight.w900)
          .paint(canvas, Offset(162 * u, y));
      return;
    }
    final total = 1 + me.spareLives;
    for (var i = 0; i < 2; i++) {
      final full = i < total;
      final cx = 168 * u + i * 18 * u, cy = y + 7 * u;
      final heart = Path()
        ..moveTo(cx, cy + 6 * u)
        ..cubicTo(cx - 9 * u, cy - 1 * u, cx - 5 * u, cy - 8 * u, cx, cy - 3 * u)
        ..cubicTo(cx + 5 * u, cy - 8 * u, cx + 9 * u, cy - 1 * u, cx, cy + 6 * u)
        ..close();
      canvas.drawPath(heart, Paint()..color = full ? const Color(0xFFFF4D6A) : const Color(0x55FFFFFF));
      canvas.drawPath(
          heart,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 * u
            ..color = const Color(0xAA000000));
    }
  }

  void _respawnPanel(Canvas canvas, Size size, double u, Player self) {
    final center = Offset(size.width / 2, size.height * 0.42);
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: 300 * u, height: 92 * u), Radius.circular(14 * u));
    canvas.drawRRect(r, Paint()..color = const Color(0xD8140B1E));
    canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * u
          ..color = const Color(0xFFC9A24A));
    _t.get('TU ES TOMBÉ', 18 * u, const Color(0xFFFF7A8A), weight: FontWeight.w900)
        .paint(canvas, center + Offset(-_t.get('TU ES TOMBÉ', 18 * u, const Color(0xFFFF7A8A), weight: FontWeight.w900).width / 2, -36 * u));
    final txt = 'Réapparition dans ${self.respawnTimer.ceil()} s · dernière vie';
    final tp = _t.get(txt, 12 * u, const Color(0xFFFFFFFF), weight: FontWeight.w700);
    tp.paint(canvas, center + Offset(-tp.width / 2, -6 * u));
    const sub = 'Tu gardes ton niveau et tes augments, ton équipement est perdu.';
    final sp = _t.get(sub, 9 * u, const Color(0xFFBFB4CF), weight: FontWeight.w600);
    sp.paint(canvas, center + Offset(-sp.width / 2, 16 * u));
  }

  void _pill(Canvas canvas, Offset center, String text, double u, Color bg) {
    final tp = _t.get(text, 13 * u, const Color(0xFFFFFFFF));
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: tp.width + 28 * u, height: tp.height + 12 * u),
        Radius.circular(20 * u));
    canvas.drawRRect(r, Paint()..color = bg);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _counters(Canvas canvas, double u, Snapshot snap) {
    final bg = Paint()..color = const Color(0xB30B1118);
    var x = 12 * u;
    final y = 10 * u;
    for (var k = 0; k < 2; k++) {
      final value = k == 0 ? snap.alive : (c.session.alive ? c.me.kills : (snap.self?.kills ?? 0));
      final w = 64 * u;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, 30 * u), Radius.circular(8 * u)), bg);
      final ic = Offset(x + 16 * u, y + 15 * u);
      final p = Paint()..color = const Color(0xFFE8EEF5);
      if (k == 0) {
        canvas.drawCircle(ic + Offset(0, -5 * u), 4.2 * u, p);
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: ic + Offset(0, 5 * u), width: 12 * u, height: 8 * u),
                Radius.circular(4 * u)),
            p);
      } else {
        final sw = Paint()
          ..color = const Color(0xFFFFB0B0)
          ..strokeWidth = 2.6 * u
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(ic + Offset(-6 * u, -6 * u), ic + Offset(6 * u, 6 * u), sw);
        canvas.drawLine(ic + Offset(6 * u, -6 * u), ic + Offset(-6 * u, 6 * u), sw);
      }
      final tp = _t.get('$value', 16 * u, const Color(0xFFFFFFFF));
      tp.paint(canvas, Offset(x + 30 * u, y + 15 * u - tp.height / 2));
      x += w + 8 * u;
    }
    if (!c.connection.isLocal) {
      final tp = _t.get('${c.pingMs} ms', 10 * u,
          c.pingMs < 90 ? const Color(0xFF8CFFB0) : const Color(0xFFFFC46B),
          weight: FontWeight.w600);
      tp.paint(canvas, Offset(14 * u, y + 34 * u));
    }
  }

  void _zoneTimer(Canvas canvas, Size size, double u) {
    if (c.tutorial != null) return;
    final z = c.session.zone;
    final snap = c.session.latest!;
    String label;
    if (snap.time < 0) {
      label = 'PRÉPAREZ-VOUS';
    } else if (z.phase >= c.session.start.mode.zonePhases.length) {
      label = 'ZONE FINALE';
    } else if (z.shrinking) {
      label = 'LA ZONE SE RÉDUIT';
    } else {
      label = 'LA ZONE SE RÉDUIT DANS';
    }
    final secs = math.max(0, z.timer.ceil());
    final time = '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
    final w = 190 * u, h = 44 * u;
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, 8 * u + h / 2), width: w, height: h),
        Radius.circular(12 * u));
    canvas.drawRRect(r, Paint()..color = const Color(0xC0120B22));
    canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * u
          ..color = z.shrinking ? const Color(0xFFD08CFF) : const Color(0x66D08CFF));
    // swirl icon
    final ic = Offset(r.left + 22 * u, r.center.dy);
    final sw = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * u
      ..color = const Color(0xFFC77DFF);
    for (var k = 0; k < 3; k++) {
      canvas.drawArc(Rect.fromCircle(center: ic, radius: (5 + k * 4) * u),
          c.time * (2 + k) + k * 2, math.pi * 1.2, false, sw);
    }
    _t.get(label, 9.5 * u, const Color(0xFFD9C8FF), weight: FontWeight.w700)
        .paint(canvas, Offset(r.left + 40 * u, r.top + 6 * u));
    if (snap.time >= 0 && z.phase < c.session.start.mode.zonePhases.length) {
      _t.get(time, 17 * u, const Color(0xFFFFFFFF)).paint(canvas, Offset(r.left + 40 * u, r.top + 19 * u));
    }
  }

  /// Wild Rift-like minimap: clean terrain, fog outside the team's vision,
  /// zone, objectives as icons, heroes as portrait medallions.
  void _minimap(Canvas canvas, Size size, double u) {
    final s = c.session;
    final map = s.map;
    final side = 128 * u; // keep in sync with ControlsLayout.minimap
    final rect = Rect.fromLTWH(size.width - side - 12 * u, 10 * u, side, side);
    if (_miniMap == null || _miniSeed != map.seed) {
      _miniMap = _bakeMinimap(map);
      _miniSeed = map.seed;
    }
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(10 * u));
    // frame shadow
    canvas.drawRRect(rr.inflate(2 * u), Paint()..color = const Color(0xCC05070A));
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawImageRect(_miniMap!, const Rect.fromLTWH(0, 0, _miniRes, _miniRes), rect, Paint());
    final k = side / map.width;
    Offset m(double x, double y) => Offset(rect.left + x * k, rect.top + y * k);
    final snap = s.latest;

    // Fog of war: what the team does not see is darker.
    final srcs = <(double, double, double)>[];
    if (s.alive) srcs.add((s.selfX, s.selfY, c.me.visionRadius));
    for (final v in s.views) {
      if (v.id == c.myId || !v.has(PF.alive)) continue;
      final e = s.entry(v.id);
      if (e == null || e.team != c.myTeam) continue;
      srcs.add((v.x, v.y, Heroes.byIndex(e.hero).vision));
    }
    if (snap != null) {
      for (final r in snap.reveals) {
        srcs.add((r.x, r.y, r.r));
      }
    }
    canvas.saveLayer(rect, Paint());
    canvas.drawRect(rect, Paint()..color = const Color(0x6604070A));
    final hole = Paint()..blendMode = BlendMode.dstOut;
    for (final f in srcs) {
      final ctr = m(f.$1, f.$2);
      final r = f.$3 * k;
      hole.shader = ui.Gradient.radial(
          ctr, r, const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], const [0, 0.85, 1]);
      canvas.drawCircle(ctr, r, hole);
    }
    canvas.restore();

    // Zone: outside tinted, border, next circle dashed.
    final z = s.zone;
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect)
      ..addOval(Rect.fromCircle(center: m(z.x, z.y), radius: z.r * k));
    canvas.drawPath(outside, Paint()..color = const Color(0x8C6A22B0));
    canvas.drawCircle(
        m(z.x, z.y),
        z.r * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * u
          ..color = const Color(0xFFD08CFF));
    if (z.toR > 1 && (z.toR - z.r).abs() > 2) {
      final dash = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1 * u
        ..color = const Color(0xE6FFFFFF);
      final zr = Rect.fromCircle(center: m(z.toX, z.toY), radius: z.toR * k);
      const seg = 28;
      for (var i = 0; i < seg; i++) {
        canvas.drawArc(zr, i * math.pi * 2 / seg, math.pi / seg, false, dash);
      }
    }

    if (snap != null) {
      // Jungle camps: an icon per camp type while alive.
      for (var i = 0; i < map.camps.length && i < snap.campTimers.length; i++) {
        if (snap.campTimers[i] != 0) continue;
        final cp = map.camps[i];
        _campIcon(canvas, m(cp.x, cp.y), 3.4 * u, cp.type);
      }
      // Epic lairs: boss crest, respawn countdown.
      for (var i = 0; i < map.lairs.length && i < snap.epicTimers.length; i++) {
        final l = map.lairs[i];
        final t = snap.epicTimers[i];
        _epicIcon(canvas, m(l.x, l.y), 6 * u, t <= 0, u);
        if (t > 0 && t < 60) {
          final tp = _t.get('${t.ceil()}', 7 * u, const Color(0xFFFFE6C8), weight: FontWeight.w900);
          tp.paint(canvas, m(l.x, l.y) + Offset(-tp.width / 2, 6.5 * u));
        }
      }
    }

    // Camera frame (where the screen is looking).
    if (c.camHalfW > 0) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTRB(rect.left + (c.camX - c.camHalfW) * k, rect.top + (c.camY - c.camHalfH) * k,
                  rect.left + (c.camX + c.camHalfW) * k, rect.top + (c.camY + c.camHalfH) * k),
              Radius.circular(2 * u)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1 * u
            ..color = c.input.freeCam ? const Color(0xFFFFFFFF) : const Color(0x73FFFFFF));
    }

    // Heroes: enemies seen by the team, allies, then self on top.
    for (final v in s.views) {
      final e = s.entry(v.id);
      if (e == null || v.id == c.myId || !v.has(PF.alive)) continue;
      if (e.team == c.myTeam) continue;
      PortraitCache.medallion(canvas, m(v.x, v.y), 5 * u, e.hero, const Color(0xFFFF4D5E), ringWidth: 1.4 * u);
    }
    for (final v in s.views) {
      final e = s.entry(v.id);
      if (e == null || v.id == c.myId || !v.has(PF.alive) || e.team != c.myTeam) continue;
      PortraitCache.medallion(canvas, m(v.x, v.y), 5 * u, e.hero, const Color(0xFF4DB3FF), ringWidth: 1.4 * u);
    }
    if (s.alive) {
      final p = m(s.selfX, s.selfY);
      final a = s.selfAim;
      final r = 6 * u;
      // facing wedge behind the medallion
      final tip = p + Offset(math.cos(a), math.sin(a)) * (r + 5 * u);
      final wedge = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(p.dx + math.cos(a + 0.75) * r, p.dy + math.sin(a + 0.75) * r)
        ..lineTo(p.dx + math.cos(a - 0.75) * r, p.dy + math.sin(a - 0.75) * r)
        ..close();
      canvas.drawPath(wedge, Paint()..color = const Color(0xFFFFFFFF));
      PortraitCache.medallion(canvas, p, r, c.me.hero.index, const Color(0xFF5BE37D), ringWidth: 1.6 * u);
    }
    canvas.restore();
    // frame
    canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * u
          ..color = const Color(0xFFC9A24A));
    canvas.drawRRect(
        rr.deflate(2 * u),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8 * u
          ..color = const Color(0x55FFE9A8));
  }

  /// Camp icon: wolves = amber paw, golems = stone block, wisps = cyan spark.
  void _campIcon(Canvas canvas, Offset p, double r, int type) {
    canvas.drawCircle(p, r + 1.3, Paint()..color = const Color(0xE6070A0E));
    switch (type) {
      case 0: // wolves: paw (pad + 3 toes)
        final f = Paint()..color = const Color(0xFFF2B24A);
        canvas.drawCircle(p + Offset(0, r * 0.25), r * 0.5, f);
        for (final dx in const [-0.55, 0.0, 0.55]) {
          canvas.drawCircle(p + Offset(dx * r, -r * 0.45 - (dx == 0 ? r * 0.12 : 0)), r * 0.24, f);
        }
      case 1: // golems: stone block
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCircle(center: p, radius: r * 0.62), Radius.circular(r * 0.2)),
            Paint()..color = const Color(0xFFD6C49A));
      default: // wisps: four-point spark
        final path = Path()
          ..moveTo(p.dx, p.dy - r * 0.85)
          ..lineTo(p.dx + r * 0.25, p.dy - r * 0.25)
          ..lineTo(p.dx + r * 0.85, p.dy)
          ..lineTo(p.dx + r * 0.25, p.dy + r * 0.25)
          ..lineTo(p.dx, p.dy + r * 0.85)
          ..lineTo(p.dx - r * 0.25, p.dy + r * 0.25)
          ..lineTo(p.dx - r * 0.85, p.dy)
          ..lineTo(p.dx - r * 0.25, p.dy - r * 0.25)
          ..close();
        canvas.drawPath(path, Paint()..color = const Color(0xFF8CF0FF));
    }
  }

  /// Epic monster lair: horned crest, bright when the boss is up.
  void _epicIcon(Canvas canvas, Offset p, double r, bool alive, double u) {
    canvas.drawCircle(p, r + 1.5 * u, Paint()..color = const Color(0xEE070A0E));
    canvas.drawCircle(p, r, Paint()..color = alive ? const Color(0xFFB8402A) : const Color(0xFF3A2A22));
    final horn = Paint()..color = alive ? const Color(0xFFFFE0B0) : const Color(0xFF8A7A6A);
    for (final sgn in const [-1.0, 1.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(p.dx + sgn * r * 0.2, p.dy - r * 0.1)
            ..quadraticBezierTo(p.dx + sgn * r * 0.9, p.dy - r * 0.2, p.dx + sgn * r * 0.75, p.dy - r * 0.85)
            ..quadraticBezierTo(p.dx + sgn * r * 0.55, p.dy - r * 0.35, p.dx + sgn * r * 0.05, p.dy + r * 0.15)
            ..close(),
          horn);
    }
    canvas.drawCircle(p + Offset(0, r * 0.3), r * 0.28, horn);
    canvas.drawCircle(
        p,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 * u
          ..color = alive ? const Color(0xFFFFC58A) : const Color(0x80FFC58A));
  }

  static const double _miniRes = 512;

  /// Static terrain: muted ground, paths, bushes, obstacles, echo stones.
  static ui.Image _bakeMinimap(GameMap map) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const n = _miniRes;
    final k = n / map.width;
    canvas.drawRect(
        const Rect.fromLTWH(0, 0, n, n),
        Paint()
          ..shader = ui.Gradient.radial(const Offset(n / 2, n / 2), n * 0.75,
              const [Color(0xFF3E6A4A), Color(0xFF2C4C37)]));
    final path = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF6E6247);
    for (final p in map.paths) {
      final pp = Path()..moveTo(p[0] * k, p[1] * k);
      for (var i = 2; i + 1 < p.length; i += 2) {
        pp.lineTo(p[i] * k, p[i + 1] * k);
      }
      canvas.drawPath(pp, path);
    }
    final bush = Paint()..color = const Color(0xFF1B3A26);
    for (final b in map.bushes) {
      canvas.drawCircle(Offset(b.x * k, b.y * k), b.r * k, bush);
    }
    final tree = Paint()..color = const Color(0xFF152E1E);
    final solid = Paint()..color = const Color(0xFFA7A08E);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF3B3830);
    for (final o in map.obstacles) {
      final c = Offset(o.x * k, o.y * k);
      switch (o.style) {
        case ObstacleStyle.tree:
          canvas.drawCircle(c, math.max(2.5, o.r * 1.3 * k), tree);
        case ObstacleStyle.rock:
        case ObstacleStyle.pillar:
          final r = math.max(2.5, o.r * k);
          canvas.drawCircle(c, r, solid);
          canvas.drawCircle(c, r, edge);
        case ObstacleStyle.runestone:
          final r = 5.0;
          final d = Path()
            ..moveTo(c.dx, c.dy - r)
            ..lineTo(c.dx + r * 0.7, c.dy)
            ..lineTo(c.dx, c.dy + r)
            ..lineTo(c.dx - r * 0.7, c.dy)
            ..close();
          canvas.drawPath(d, Paint()..color = const Color(0xFF5CF2E6));
          canvas.drawPath(d, edge);
        case ObstacleStyle.wall:
        case ObstacleStyle.crate:
          final r = Rect.fromCenter(center: c, width: math.max(3, o.hw * 2 * k), height: math.max(3, o.hh * 2 * k));
          canvas.drawRect(r, solid);
          canvas.drawRect(r, edge);
      }
    }
    return rec.endRecording().toImageSync(n.toInt(), n.toInt());
  }

  void _health(Canvas canvas, Size size, double u) {
    final me = c.me;
    final hero = me.hero;
    final base = Offset(14 * u, size.height - 14 * u);
    // portrait
    final pr = 26 * u;
    final pc = base + Offset(pr, -pr);
    canvas.drawCircle(pc, pr + 3 * u, Paint()..color = const Color(0xE60B1118));
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: pc, radius: pr)));
    HeroArt.paintPortrait(canvas, Rect.fromCircle(center: pc, radius: pr), hero.index, time: c.time);
    canvas.restore();
    canvas.drawCircle(
        pc,
        pr + 1.5 * u,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * u
          ..color = Color(hero.glowColor));
    // XP ring around the portrait + level badge (Wild Rift style).
    final xpFrac = me.level >= Levels.max ? 1.0 : Levels.progress(me.xp, me.level).clamp(0.0, 1.0);
    canvas.drawArc(
        Rect.fromCircle(center: pc, radius: pr + 5.5 * u),
        math.pi / 2,
        math.pi * 2 * xpFrac,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * u
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFB98CFF));
    final lb = pc + Offset(pr * 0.78, pr * 0.72);
    canvas.drawCircle(lb, 11 * u, Paint()..color = const Color(0xFF1A1226));
    canvas.drawCircle(
        lb,
        11 * u,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8 * u
          ..color = const Color(0xFFFFD45C));
    final lt = _t.get('${me.level}', 11 * u, const Color(0xFFFFE9A8), weight: FontWeight.w900);
    lt.paint(canvas, lb - Offset(lt.width / 2, lt.height / 2));
    if (me.skillPoints > 0) {
      final sp = pc + Offset(-pr * 0.8, -pr * 0.8);
      canvas.drawCircle(sp, 8 * u, Paint()..color = const Color(0xFFFFD45C));
      final st = _t.get('+${me.skillPoints}', 8.5 * u, const Color(0xFF2A1A05), weight: FontWeight.w900);
      st.paint(canvas, sp - Offset(st.width / 2, st.height / 2));
    }

    // bars
    final bx = pc.dx + pr + 10 * u;
    final bw = 170 * u;
    // HP + shield on one bar (shield = silver segment after the HP).
    final shCap = math.max(me.maxShield, me.shield);
    final total = me.maxHp + shCap;
    final hpFrac = (me.hp / total).clamp(0.0, 1.0);
    final shFrac = (me.shield / total).clamp(0.0, 1.0);
    final shTxt = me.shield >= 1 ? '  +${me.shield.ceil()}' : '';
    _bar(canvas, Rect.fromLTWH(bx, base.dy - 44 * u, bw, 15 * u), hpFrac,
        me.downed ? const Color(0xFFFF7A3D) : const Color(0xFF4FC46A), '${me.hp.ceil()} / ${me.maxHp.round()}$shTxt', u,
        extra: shFrac, extraColor: const Color(0xFFD9E2EC));
    // Mana.
    _bar(canvas, Rect.fromLTWH(bx, base.dy - 25 * u, bw * 0.8, 11 * u),
        me.maxMana > 0 ? (me.mana / me.maxMana).clamp(0.0, 1.0) : 0, const Color(0xFF3D7BFF),
        '${me.mana.floor()} / ${me.maxMana.round()}', u,
        fontSize: 9);

    // equipment row
    var x = bx;
    final y = base.dy - 66 * u;
    for (var i = 0; i < me.equip.length; i++) {
      final item = me.equip[i];
      final r = Rect.fromLTWH(x, y, 18 * u, 18 * u);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(4 * u)),
          Paint()..color = const Color(0xB30B1118));
      if (item >= 0) ItemIcons.paint(canvas, r.deflate(1.5 * u), item);
      x += 21 * u;
    }
    // augments row (above the equipment)
    var ax = bx;
    final ay = y - 22 * u;
    for (var a = 0; a < me.augLevels.length; a++) {
      final lvl = me.augLevels[a];
      if (lvl <= 0) continue;
      final r = Rect.fromLTWH(ax, ay, 18 * u, 18 * u);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(4 * u)),
          Paint()..color = const Color(0xCC1A0F24));
      ItemIcons.paint(canvas, r.deflate(1.5 * u), Items.indexOf(Items.augments[a]));
      final tp = _t.get(const ['', 'I', 'II', 'III'][lvl.clamp(0, 3)], 7.5 * u, const Color(0xFFFFD45C),
          weight: FontWeight.w900);
      tp.paint(canvas, Offset(r.right - tp.width, r.bottom - tp.height + 1 * u));
      ax += 21 * u;
    }
    // Orb gauge (under the minimap): a segmented bar toward the next augment
    // choice, always within the minimap width whatever the number of orbs.
    if (c.tutorial == null) {
      final need = math.max(1, me.orbsNeeded);
      final ready = me.augChoices.isNotEmpty;
      final right = size.width - 12 * u;
      final left = right - 128 * u;
      final oy = 10 * u + 128 * u + 12 * u;
      final ot = _t.get(ready ? 'AUGMENT PRÊT !' : 'ORBES ${me.orbs}/$need', 8.5 * u,
          ready ? const Color(0xFFFFD45C) : const Color(0xFFD9C8FF),
          weight: FontWeight.w800);
      ot.paint(canvas, Offset(right - ot.width, oy - ot.height / 2));
      final bar = Rect.fromLTRB(left, oy - 3.5 * u, right - ot.width - 8 * u, oy + 3.5 * u);
      final rr = RRect.fromRectAndRadius(bar, Radius.circular(3.5 * u));
      canvas.drawRRect(rr, Paint()..color = const Color(0xAA1A1026));
      final frac = ready ? 1.0 : (me.orbs / need).clamp(0.0, 1.0);
      if (frac > 0) {
        canvas.save();
        canvas.clipRRect(rr);
        canvas.drawRect(
            Rect.fromLTWH(bar.left, bar.top, bar.width * frac, bar.height),
            Paint()
              ..shader = ui.Gradient.linear(bar.topLeft, bar.topRight,
                  ready ? const [Color(0xFFFFB020), Color(0xFFFFE08A)] : const [Color(0xFF6A34B8), Color(0xFFE0B0FF)]));
        canvas.restore();
      }
      // one notch per orb (when it stays readable)
      if (need <= 16) {
        final notch = Paint()
          ..color = const Color(0xCC0B0713)
          ..strokeWidth = 1.2 * u;
        for (var k = 1; k < need; k++) {
          final x = bar.left + bar.width * k / need;
          canvas.drawLine(Offset(x, bar.top), Offset(x, bar.bottom), notch);
        }
      }
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 * u
            ..color = ready ? const Color(0xFFFFD45C) : const Color(0x99B98CFF));
    }
    // statuses text
    final tags = <String>[];
    if (me.silenceTimer > 0) tags.add('MUET');
    if (me.slowTimer > 0 || me.chillStacks > 0) tags.add('RALENTI');
    if (me.rootTimer > 0) tags.add('IMMOBILISÉ');
    if (me.stunTimer > 0) tags.add('ÉTOURDI');
    if (me.spotted > 0) tags.add('REPÉRÉ');
    if (me.freezeTimer > 0) tags.add('GELÉ');
    if (me.bushPatch >= 0) tags.add('CACHÉ');
    if (tags.isNotEmpty) {
      _t.get(tags.join('  ·  '), 10 * u, const Color(0xFFFFE08A))
          .paint(canvas, Offset(x + 6 * u, y + 3 * u));
    }
  }

  void _bar(Canvas canvas, Rect r, double frac, Color color, String text, double u,
      {double fontSize = 10, double extra = 0, Color extraColor = const Color(0xFFFFFFFF)}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    canvas.drawRRect(rr.inflate(2 * u), Paint()..color = const Color(0xE60B1118));
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(r, Paint()..color = const Color(0xFF1E262F));
    canvas.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width * frac, r.height),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(color, Colors.white, 0.35)!, color],
          ).createShader(r));
    if (extra > 0) {
      canvas.drawRect(Rect.fromLTWH(r.left + r.width * frac, r.top, r.width * extra, r.height),
          Paint()..color = extraColor);
    }
    canvas.restore();
    final tp = _t.get(text, fontSize * u, const Color(0xFFFFFFFF), weight: FontWeight.w700);
    tp.paint(canvas, Offset(r.left + 8 * u, r.center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _HudPainter old) => true;
}
