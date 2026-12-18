import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../game/art/hero_art.dart';
import '../game/art/icons.dart';
import '../game/match_controller.dart';
import '../game/palette.dart';
import '../game/pings.dart';
import '../game/portrait_cache.dart';
import 'shop.dart';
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

/// The HUD painter, for render tests.
@visibleForTesting
CustomPainter debugHudPainter(MatchController c) => _HudPainter(c);

class _HudPainter extends CustomPainter {
  final MatchController c;
  static final TextCache _t = TextCache();
  static ui.Image? _miniMap;
  static int _miniSeed = -1;

  // Reused paints (no per-frame allocations).
  static final Paint _f = Paint();
  static final Paint _s = Paint()..style = PaintingStyle.stroke;

  /// Static panels (counter plates, minimap frame) recorded once per size.
  static ui.Picture? _panels;
  static Size _panelsSize = Size.zero;
  static int _panelsPlates = 0;

  /// Minimap fog image, refreshed a few times per second.
  static ui.Image? _miniFog;
  static double _miniFogAt = -1;

  /// Minimap objectives (camps, bases, epic crests) baked at device
  /// resolution, re-baked only when one of them changes.
  static ui.Image? _miniObj;
  static String _miniObjSig = '';
  static double _miniObjDpr = 3;
  static final StringBuffer _sigBuf = StringBuffer();

  _HudPainter(this.c) : super(repaint: c.frame);

  static Paint _fill(Color col) => _f
    ..shader = null
    ..maskFilter = null
    ..color = col;

  static Paint _line(Color col, double width) => _s
    ..shader = null
    ..strokeCap = StrokeCap.butt
    ..strokeWidth = width
    ..color = col;

  @override
  void paint(Canvas canvas, Size size) {
    final s = c.session;
    final snap = s.latest;
    if (snap == null) return;
    final u = (size.height / 400).clamp(0.75, 1.5);

    // Training ground: no zone and no survivors count (kills only).
    final moba = snap.moba;
    final plates = moba ? 0 : (c.training ? 1 : 2);
    if (_panels == null || _panelsSize != size || _panelsPlates != plates) {
      _panels?.dispose();
      _panels = _recordPanels(size, u, plates);
      _panelsSize = size;
      _panelsPlates = plates;
    }
    canvas.drawPicture(_panels!);
    if (moba) {
      _mobaTop(canvas, size, u, snap);
    } else {
      _counters(canvas, u, snap);
    }
    // The elimination / end screen covers the match: no zone or respawn
    // banners showing through it.
    final covered = c.endOverlay;
    if (!covered && !c.training && !moba) _zoneTimer(canvas, size, u);
    _minimap(canvas, size, u);
    if (s.alive && !covered && !c.training && !moba) _zoneArrow(canvas, size, u);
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
      if (!moba) {
        _lives(canvas, u, c.me);
        _drakeBadges(canvas, u, c.me);
      }
    } else if (covered) {
      // nothing under the end screen
    } else if ((snap.self?.respawnTimer ?? 0) > 0 && !s.spectating) {
      _respawnPanel(canvas, size, u, snap.self!);
    } else if (s.spectating && c.end.value == null) {
      final name = c.nameOf(snap.perspective);
      _pill(canvas, Offset(size.width / 2, size.height - 40 * u), 'SPECTATEUR · $name', u,
          const Color(0xCC1A1030));
    }
  }

  /// Respawn status under the counters: time left with respawns (heart +
  /// clock), then DERNIÈRE VIE once deaths are final.
  void _lives(Canvas canvas, double u, Player me) {
    if (c.tutorial != null) return;
    final y = 18 * u;
    final t = c.session.latest?.time ?? 0;
    final cut = GameConfig.respawnCutoff * c.mode.pace;
    final left = math.min(cut, cut - t);
    if (left <= 0) {
      _t.get('DERNIÈRE VIE', 9.5 * u, const Color(0xFFFF6A7A), weight: FontWeight.w900)
          .paint(canvas, Offset(162 * u, y));
      return;
    }
    final cx = 168 * u, cy = y + 7 * u;
    final heart = Path()
      ..moveTo(cx, cy + 6 * u)
      ..cubicTo(cx - 9 * u, cy - 1 * u, cx - 5 * u, cy - 8 * u, cx, cy - 3 * u)
      ..cubicTo(cx + 5 * u, cy - 8 * u, cx + 9 * u, cy - 1 * u, cx, cy + 6 * u)
      ..close();
    canvas.drawPath(heart, _fill(const Color(0xFFFF4D6A)));
    canvas.drawPath(heart, _line(const Color(0xAA000000), 1.2 * u));
    final urgent = left <= 30;
    _t.get('RÉAP. ${GameConfig.clock(left)}', 9.5 * u, urgent ? const Color(0xFFFFC94D) : const Color(0xCCFFFFFF),
            weight: FontWeight.w800)
        .paint(canvas, Offset(180 * u, y + 1 * u));
  }

  /// Drake bonuses held (kept until the end): one badge per tier, then the
  /// summed bonus.
  static const List<Color> drakeTierColors = [Color(0xFF7FD8E8), Color(0xFFFF8A4C), Color(0xFFE9B8FF)];

  void _drakeBadges(Canvas canvas, double u, Player me) {
    if (me.drakeTier == 0) return;
    final y = 45 * u;
    var x = 170 * u;
    var dmg = 0.0, spd = 0.0;
    var soul = false;
    for (var k = 0; k < 3; k++) {
      if (me.drakeTier & (1 << k) == 0) continue;
      dmg += GameConfig.drakeDamageBonus[k];
      spd += GameConfig.drakeSpeedBonus[k];
      soul |= k == 2;
      paintDrakeBadge(canvas, Offset(x, y), 9 * u, k);
      x += 21 * u;
    }
    final parts = [
      '+${(dmg * 100).round()} % dég.',
      if (spd > 0) '+${(spd * 100).round()} % vit.',
      if (soul) 'régén.',
    ];
    final tp = _t.get(parts.join(' · '), 8.5 * u, const Color(0xFFE6D2FF), weight: FontWeight.w800);
    tp.paint(canvas, Offset(x - 6 * u, y - tp.height / 2));
  }

  /// A drake bonus badge: dark disc, tier-coloured ring and wing, tier pips.
  static final Paint _badgeFill = Paint();
  static final Paint _badgeLine = Paint()..style = PaintingStyle.stroke;
  static final Paint _badgeBone = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static void paintDrakeBadge(Canvas canvas, Offset c0, double r, int tier) {
    final col = drakeTierColors[tier.clamp(0, 2)];
    final f = _badgeFill..color = const Color(0x66000000);
    canvas.drawCircle(c0, r + 1.5 * r / 8, f);
    canvas.drawCircle(c0, r, f..color = const Color(0xFF221432));
    canvas.drawCircle(
        c0,
        r,
        _badgeLine
          ..strokeWidth = r * 0.2
          ..color = col);
    // Dragon wing: arm up to the wrist, three finger bones, scalloped membrane.
    final s = r / 8;
    Offset q(double x, double y) => Offset(c0.dx + x * s, c0.dy + (y - 0.9) * s);
    final sh = q(-4.6, 3.2), wr = q(1.2, -4.6), f1 = q(5.2, -2.2), f2 = q(4.6, 1.8), f3 = q(1.2, 4.4);
    final wing = Path()
      ..moveTo(sh.dx, sh.dy)
      ..quadraticBezierTo(q(-3.2, -3.4).dx, q(-3.2, -3.4).dy, wr.dx, wr.dy)
      ..lineTo(f1.dx, f1.dy)
      ..quadraticBezierTo(q(3.0, -0.4).dx, q(3.0, -0.4).dy, f2.dx, f2.dy)
      ..quadraticBezierTo(q(1.8, 1.6).dx, q(1.8, 1.6).dy, f3.dx, f3.dy)
      ..quadraticBezierTo(q(-1.2, 2.0).dx, q(-1.2, 2.0).dy, sh.dx, sh.dy)
      ..close();
    canvas.drawPath(wing, f..color = col);
    final bone = _badgeBone
      ..strokeWidth = 0.7 * s
      ..color = const Color(0xCC221432);
    for (final f in [f1, f2, f3]) {
      canvas.drawLine(wr, Offset(wr.dx + (f.dx - wr.dx) * 0.85, wr.dy + (f.dy - wr.dy) * 0.85), bone);
    }
    // Tier pips under the wing.
    for (var i = 0; i <= tier; i++) {
      canvas.drawCircle(Offset(c0.dx + (i - tier / 2) * 2.6 * s, c0.dy + 5.6 * s), 0.9 * s, f..color = col);
    }
  }

  void _respawnPanel(Canvas canvas, Size size, double u, Player self) {
    final center = Offset(size.width / 2, size.height * 0.42);
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: 340 * u, height: 100 * u), Radius.circular(14 * u));
    canvas.drawRRect(r, _fill(const Color(0xD8140B1E)));
    canvas.drawRRect(
        r,
        _line(const Color(0xFFC9A24A), 1.5 * u));
    _t.get('TU ES TOMBÉ', 18 * u, const Color(0xFFFF7A8A), weight: FontWeight.w900)
        .paint(canvas, center + Offset(-_t.get('TU ES TOMBÉ', 18 * u, const Color(0xFFFF7A8A), weight: FontWeight.w900).width / 2, -36 * u));
    final moba = c.session.latest?.moba ?? false;
    final txt = moba
        ? 'Réapparition à la fontaine dans ${self.respawnTimer.ceil()} s'
        : 'Réapparition dans ${self.respawnTimer.ceil()} s avec ${(GameConfig.respawnHp * 100).round()} % de PV';
    final tp = _t.get(txt, 12 * u, const Color(0xFFFFFFFF), weight: FontWeight.w700);
    tp.paint(canvas, center + Offset(-tp.width / 2, -8 * u));
    final r0 = c.recap;
    final sub = r0 != null && (r0.killer >= 0 || r0.sources.isNotEmpty)
        ? 'Par ${r0.killer >= 0 ? r0.killerName : r0.sources.first.name} · ${r0.total.round()} dégâts subis en '
            '${MatchController.recapWindow.round()} s'
        : moba
            ? 'Profites-en pour acheter tes objets.'
            : 'Tu gardes ton niveau, tes objets et ton or.';
    final sp = _t.get(sub, 9.5 * u, const Color(0xFFFFC7D0), weight: FontWeight.w700);
    sp.paint(canvas, center + Offset(-sp.width / 2, 10 * u));
    if (r0 != null && r0.killerHero >= 0) {
      PortraitCache.medallion(canvas, center + Offset(-150 * u + 22 * u, -24 * u), 13 * u, r0.killerHero,
          TeamColors.enemy, ringWidth: 1.8 * u);
    }
    const keep = 'Tu gardes ton niveau, tes objets et ton or.';
    if (r0 != null && !moba) {
      final kp = _t.get(keep, 8.5 * u, const Color(0xFFBFB4CF), weight: FontWeight.w600);
      kp.paint(canvas, center + Offset(-kp.width / 2, 27 * u));
    }
  }

  void _pill(Canvas canvas, Offset center, String text, double u, Color bg) {
    final tp = _t.get(text, 13 * u, const Color(0xFFFFFFFF));
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: tp.width + 28 * u, height: tp.height + 12 * u),
        Radius.circular(20 * u));
    canvas.drawRRect(r, _fill(bg));
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  /// Panels that never change for a given screen size.
  static ui.Picture _recordPanels(Size size, double u, int plates) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    // counter plates
    final bg = _fill(const Color(0xB30B1118));
    for (var k = 0; k < plates; k++) {
      final x = 12 * u + k * 72 * u;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 10 * u, 64 * u, 30 * u), Radius.circular(8 * u)), bg);
    }
    // minimap frame shadow (the frame strokes are drawn over the map)
    final side = 128 * u;
    final rect = Rect.fromLTWH(size.width - side - 12 * u, 10 * u, side, side);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(10 * u));
    canvas.drawRRect(rr.inflate(2 * u), _fill(const Color(0xCC05070A)));
    return rec.endRecording();
  }

  void _counters(Canvas canvas, double u, Snapshot snap) {
    var x = 12 * u;
    final y = 10 * u;
    for (var k = c.training ? 1 : 0; k < 2; k++) {
      final value = k == 0 ? snap.alive : (c.session.alive ? c.me.kills : (snap.self?.kills ?? 0));
      final w = 64 * u;
      final ic = Offset(x + 16 * u, y + 15 * u);
      final p = _fill(const Color(0xFFE8EEF5));
      if (k == 0) {
        canvas.drawCircle(ic + Offset(0, -5 * u), 4.2 * u, p);
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: ic + Offset(0, 5 * u), width: 12 * u, height: 8 * u),
                Radius.circular(4 * u)),
            p);
      } else {
        final sw = _line(const Color(0xFFFFB0B0), 2.6 * u)..strokeCap = StrokeCap.round;
        canvas.drawLine(ic + Offset(-6 * u, -6 * u), ic + Offset(6 * u, 6 * u), sw);
        canvas.drawLine(ic + Offset(6 * u, -6 * u), ic + Offset(-6 * u, 6 * u), sw);
        sw.strokeCap = StrokeCap.butt;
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
    final phases = c.session.start.mode.zonePhases.length;
    // Compact pill (swirl + time) until the last 20 s before a shrink;
    // the full banner when it matters (countdown, shrinking, pre-game).
    final urgent = snap.time < 0 || z.shrinking || (z.phase < phases && z.timer <= 20);
    if (!urgent) {
      final fin = z.phase >= phases;
      final tp = _t.get(fin ? 'ZONE FINALE' : time, (fin ? 9 : 12.5) * u,
          fin ? const Color(0xFFD9C8FF) : const Color(0xFFFFFFFF),
          weight: fin ? FontWeight.w700 : FontWeight.w800);
      final pw = 30 * u + tp.width + 10 * u, ph = 22 * u;
      final pr = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(size.width / 2, 8 * u + ph / 2), width: pw, height: ph),
          Radius.circular(ph / 2));
      canvas.drawRRect(pr, _fill(const Color(0x99120B22)));
      canvas.drawRRect(pr, _line(const Color(0x55D08CFF), 1.2 * u));
      final ic = Offset(pr.left + 14 * u, pr.center.dy);
      final sw = _line(const Color(0xCCC77DFF), 1.8 * u);
      for (var k = 0; k < 2; k++) {
        canvas.drawArc(Rect.fromCircle(center: ic, radius: (3.5 + k * 3.5) * u),
            c.time * (2 + k) + k * 2, math.pi * 1.2, false, sw);
      }
      tp.paint(canvas, Offset(pr.left + 26 * u, pr.center.dy - tp.height / 2));
      return;
    }
    final w = 190 * u, h = 44 * u;
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, 8 * u + h / 2), width: w, height: h),
        Radius.circular(12 * u));
    canvas.drawRRect(r, _fill(const Color(0xC0120B22)));
    canvas.drawRRect(
        r,
        _line(z.shrinking ? const Color(0xFFD08CFF) : const Color(0x66D08CFF), 1.5 * u));
    // swirl icon
    final ic = Offset(r.left + 22 * u, r.center.dy);
    final sw = _line(const Color(0xFFC77DFF), 2.4 * u);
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
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawImageRect(_miniMap!, const Rect.fromLTWH(0, 0, _miniRes, _miniRes), rect, _fill(const Color(0xFFFFFFFF)));
    final k = side / map.width;
    Offset m(double x, double y) => Offset(rect.left + x * k, rect.top + y * k);
    final snap = s.latest;

    // Fog of war: what the team does not see is darker (baked a few times
    // per second into a small image: no layer every frame).
    if (_miniFog == null || c.time - _miniFogAt > 0.2 || _miniFogAt > c.time) {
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
        if (snap.moba) {
          for (final m in snap.monsters) {
            if (m.team == c.myTeam) {
              srcs.add((m.x, m.y, m.def.isStructure ? MobaConfig.structureVision : MobaConfig.minionVision));
            }
          }
        }
      }
      const res = 96.0;
      final fk = res / map.width;
      final rec = ui.PictureRecorder();
      final fc = Canvas(rec);
      fc.drawRect(const Rect.fromLTWH(0, 0, res, res), _fill(const Color(0x6604070A)));
      final hole = Paint()..blendMode = BlendMode.dstOut;
      for (final f in srcs) {
        final ctr = Offset(f.$1 * fk, f.$2 * fk);
        final r = f.$3 * fk;
        hole.shader = ui.Gradient.radial(
            ctr, r, const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], const [0, 0.85, 1]);
        fc.drawCircle(ctr, r, hole);
      }
      _miniFog?.dispose();
      final fogPic = rec.endRecording();
      _miniFog = fogPic.toImageSync(res.toInt(), res.toInt());
      fogPic.dispose();
      _miniFogAt = c.time;
    }
    canvas.drawImageRect(_miniFog!, const Rect.fromLTWH(0, 0, 96, 96), rect, _fill(const Color(0xFFFFFFFF)));

    // Zone: outside tinted, border, next circle dashed.
    final z = s.zone;
    if (snap != null && snap.moba) {
      _miniLanes(canvas, rect, k, u, snap);
    } else {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect)
      ..addOval(Rect.fromCircle(center: m(z.x, z.y), radius: z.r * k));
    canvas.drawPath(outside, _fill(const Color(0x8C6A22B0)));
    canvas.drawCircle(m(z.x, z.y), z.r * k, _line(const Color(0xFFD08CFF), 1.6 * u));
    if (z.toR > 1 && (z.toR - z.r).abs() > 2) {
      final dash = _line(const Color(0xE6FFFFFF), 1.1 * u);
      final zr = Rect.fromCircle(center: m(z.toX, z.toY), radius: z.toR * k);
      const seg = 28;
      for (var i = 0; i < seg; i++) {
        canvas.drawArc(zr, i * math.pi * 2 / seg, math.pi / seg, false, dash);
      }
    }
    }

    if (snap != null) {
      // Camps, bases and epic crests: one cached image (they change a few
      // times a minute), redrawn only when their state changes.
      final on = s.basesOn;
      final sig = _sigBuf..clear();
      sig
        ..write(rect.width.toStringAsFixed(1))
        ..write(on ? 'B' : 'b')
        ..write(c.myTeam)
        ..write('|');
      for (var i = 0; i < map.camps.length && i < snap.campTimers.length; i++) {
        sig.write(snap.campTimers[i] == 0 ? '1' : '0');
      }
      sig.write('|');
      for (final b in map.bases) {
        sig.write(s.baseOf(b.id) == null ? '0' : '1');
      }
      sig.write('|');
      for (var i = 0; i < map.lairs.length && i < snap.epicTimers.length; i++) {
        sig.write(snap.epicTimers[i] <= 0 ? '1' : '0');
      }
      final key = sig.toString();
      if (_miniObj == null || key != _miniObjSig) {
        _miniObjSig = key;
        final dpr = ui.PlatformDispatcher.instance.views.firstOrNull?.devicePixelRatio ?? 3.0;
        _miniObjDpr = dpr;
        final rec = ui.PictureRecorder();
        final oc = Canvas(rec);
        oc.scale(dpr);
        Offset mo(double x, double y) => Offset(x * k, y * k);
        // Jungle camps: an icon per camp type while alive.
        for (var i = 0; i < map.camps.length && i < snap.campTimers.length; i++) {
          if (snap.campTimers[i] != 0) continue;
          final cp = map.camps[i];
          _campIcon(oc, mo(cp.x, cp.y), 3.4 * u, cp.type);
        }
        // Team bases: mine blue, enemies red (grey once they switch off).
        for (final b in map.bases) {
          if (s.baseOf(b.id) == null) continue;
          final mine = b.id == c.myTeam;
          final col = !on ? const Color(0xFF7A7F88) : (mine ? TeamColors.ally : TeamColors.enemy);
          final p = mo(b.x, b.y);
          oc.drawCircle(p, 3.6 * u, _fill(const Color(0xE6070A0E)));
          oc.drawCircle(p, 2.6 * u, _fill(col));
          if (mine) oc.drawCircle(p, 5 * u, _line(TeamColors.ally, 1.1 * u));
        }
        // Epic lairs: boss crest.
        for (var i = 0; i < map.lairs.length && i < snap.epicTimers.length; i++) {
          final l = map.lairs[i];
          final drake = l.type == 1;
          _epicIcon(oc, mo(l.x, l.y), (drake ? 7 : 6) * u, snap.epicTimers[i] <= 0, u, drake: drake);
        }
        _miniObj?.dispose();
        final px = (side * dpr).ceil();
        final objPic = rec.endRecording();
        _miniObj = objPic.toImageSync(px, px);
        objPic.dispose();
      }
      final oi = _miniObj!;
      canvas.drawImageRect(oi, Rect.fromLTWH(0, 0, oi.width.toDouble(), oi.height.toDouble()),
          Rect.fromLTWH(rect.left, rect.top, oi.width / _miniObjDpr, oi.height / _miniObjDpr),
          _fill(const Color(0xFFFFFFFF)));
      // Epic respawn countdowns (the drake: up to 3 min), live.
      for (var i = 0; i < map.lairs.length && i < snap.epicTimers.length; i++) {
        final l = map.lairs[i];
        final t = snap.epicTimers[i];
        final drake = l.type == 1;
        if (t > 0 && t < (drake ? 180 : 60)) {
          final label = t >= 60 ? GameConfig.clock(t) : '${t.ceil()}';
          final tp = _t.get(label, 7 * u, drake ? const Color(0xFFE6D2FF) : const Color(0xFFFFE6C8), weight: FontWeight.w900);
          tp.paint(canvas, m(l.x, l.y) + Offset(-tp.width / 2, 7.5 * u));
        }
      }
    }

    // Loot close to me: orbs violet, items by rarity (dots).
    if (snap != null && s.alive) {
      final mx = s.selfX, my = s.selfY;
      for (final l in snap.loot) {
        // a fallen teammate's echo: always shown (stand 2 s on it to rally them)
        if (l.kind == LootDrop.echo && l.owner >= 0 && l.owner != c.myId && s.entry(l.owner)?.team == c.myTeam) {
          final p = m(l.x, l.y);
          final pulse = 0.5 + 0.5 * math.sin(c.time * 5);
          canvas.drawCircle(p, (4 + 1.5 * pulse) * u, _line(TeamColors.ally, 1.4 * u));
          canvas.drawCircle(p, 2 * u, _fill(TeamColors.ally));
          continue;
        }
        if (dist2(l.x, l.y, mx, my) > 1400 * 1400) continue;
        final Color col;
        switch (l.kind) {
          case LootDrop.orb:
            col = const Color(0xFFC88CFF);
          case LootDrop.gold:
            col = const Color(0xFFFFD45C);
          case LootDrop.echo:
            col = const Color(0xFF7FE3FF);
          case LootDrop.item:
            final it = l.index >= 0 && l.index < Items.all.length ? Items.byIndex(l.index) : null;
            if (it == null) continue;
            col = it.isAugment
                ? const Color(0xFFFFC94D)
                : switch (it.rarity) {
                    Rarity.common => const Color(0xFFE8E8E8),
                    Rarity.rare => const Color(0xFF5AB4FF),
                    Rarity.epic => const Color(0xFFC77DFF),
                  };
          default:
            continue;
        }
        final p = m(l.x, l.y);
        canvas.drawCircle(p, 2.3 * u, _fill(const Color(0xE6070A0E)));
        canvas.drawCircle(p, 1.5 * u, _fill(col));
      }
    }

    // Team pings.
    for (final pg in c.pings) {
      final age = c.time - pg.t;
      Pings.ring(canvas, m(pg.x, pg.y), 16 * u, pg.kind, age);
      Pings.badge(canvas, m(pg.x, pg.y), 4.5 * u, pg.kind, alpha: (1 - age / Pings.life).clamp(0.0, 1.0));
    }

    // Camera frame (where the screen is looking).
    if (c.camHalfW > 0) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTRB(rect.left + (c.camX - c.camHalfW) * k, rect.top + (c.camY - c.camHalfH) * k,
                  rect.left + (c.camX + c.camHalfW) * k, rect.top + (c.camY + c.camHalfH) * k),
              Radius.circular(2 * u)),
          _line(c.input.freeCam ? const Color(0xFFFFFFFF) : const Color(0x73FFFFFF), 1.1 * u));
    }

    // Heroes: enemies seen by the team, allies, then self on top.
    for (final v in s.views) {
      final e = s.entry(v.id);
      if (e == null || v.id == c.myId || !v.has(PF.alive)) continue;
      if (e.team == c.myTeam) continue;
      PortraitCache.medallion(canvas, m(v.x, v.y), 5 * u, e.hero, TeamColors.enemy, ringWidth: 1.4 * u);
    }
    for (final v in s.views) {
      final e = s.entry(v.id);
      if (e == null || v.id == c.myId || !v.has(PF.alive) || e.team != c.myTeam) continue;
      PortraitCache.medallion(canvas, m(v.x, v.y), 5 * u, e.hero, TeamColors.ally, ringWidth: 1.4 * u);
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
      canvas.drawPath(wedge, _fill(const Color(0xFFFFFFFF)));
      PortraitCache.medallion(canvas, p, r, c.me.hero.index, TeamColors.self, ringWidth: 1.6 * u);
    }
    canvas.restore();
    // frame
    canvas.drawRRect(rr, _line(const Color(0xFFC9A24A), 1.6 * u));
    canvas.drawRRect(rr.deflate(2 * u), _line(const Color(0x55FFE9A8), 0.8 * u));
  }


  // ---------------------------------------------------------------- 5v5

  static const List<int> _drakeRgb = [0xFFFF7A3A, 0xFFD2B48A, 0xFF4FA8FF];

  /// 5v5 top bar: team kills around the clock (tap: scoreboard), my
  /// K / D / A and creep score, the drakes of each team.
  void _mobaTop(Canvas canvas, Size size, double u, Snapshot snap) {
    var ally = 0, enemy = 0;
    MobaScore? mine;
    var allyDrakes = 0, enemyDrakes = 0;
    for (final sc in snap.scores ?? const <MobaScore>[]) {
      final e = c.session.entry(sc.id);
      if (e == null) continue;
      if (e.team == c.myTeam) {
        ally += sc.kills;
        allyDrakes |= sc.drakes;
      } else {
        enemy += sc.kills;
        enemyDrakes |= sc.drakes;
      }
      if (sc.id == c.myId) mine = sc;
    }
    final cx = size.width / 2;
    final h = 26 * u, w = 150 * u;
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, 8 * u + h / 2), width: w, height: h),
        Radius.circular(h / 2));
    canvas.drawRRect(r, _fill(const Color(0xC00B1118)));
    canvas.drawRRect(r, _line(const Color(0x66C9A24A), 1.2 * u));
    final t = math.max(0.0, snap.time);
    final clock = _t.get(GameConfig.clock(t), 11 * u, const Color(0xFFECE6D6), weight: FontWeight.w800);
    clock.paint(canvas, Offset(cx - clock.width / 2, r.center.dy - clock.height / 2));
    final a = _t.get('$ally', 15 * u, const Color(0xFF6CC8FF));
    a.paint(canvas, Offset(r.left + 16 * u, r.center.dy - a.height / 2));
    final b = _t.get('$enemy', 15 * u, const Color(0xFFFF6B5E));
    b.paint(canvas, Offset(r.right - 16 * u - b.width, r.center.dy - b.height / 2));
    // drakes under the bar: mine left, theirs right
    void drakes(int bits, double x0, double dir) {
      var x = x0;
      for (var e = 0; e < 3; e++) {
        final n = (bits >> (e * 2)) & 3;
        for (var i = 0; i < n; i++) {
          final p = Offset(x, r.bottom + 7 * u);
          final d = Path()
            ..moveTo(p.dx, p.dy - 4 * u)
            ..lineTo(p.dx + 3.2 * u, p.dy)
            ..lineTo(p.dx, p.dy + 4 * u)
            ..lineTo(p.dx - 3.2 * u, p.dy)
            ..close();
          canvas.drawPath(d, _fill(Color(_drakeRgb[e])));
          canvas.drawPath(d, _line(const Color(0xCC000000), 0.8 * u));
          x += dir * 8 * u;
        }
      }
      final soul = (bits >> 6) & 3;
      if (soul > 0) {
        final p = Offset(x + dir * 2 * u, r.bottom + 7 * u);
        canvas.drawCircle(p, 4.6 * u, _fill(Color(_drakeRgb[soul - 1])));
        canvas.drawCircle(p, 4.6 * u, _line(const Color(0xFFFFFFFF), 1 * u));
      }
    }

    drakes(allyDrakes, r.left + 18 * u, 1);
    drakes(enemyDrakes, r.right - 18 * u, -1);
    // my line, top left
    if (mine != null) {
      final x = 14 * u, y = 12 * u;
      final pr = RRect.fromRectAndRadius(Rect.fromLTWH(x - 4 * u, y - 3 * u, 112 * u, 24 * u), Radius.circular(8 * u));
      canvas.drawRRect(pr, _fill(const Color(0xB30B1118)));
      final kda = _t.get('${mine.kills} / ${mine.deaths} / ${mine.assists}', 11 * u, const Color(0xFFFFFFFF));
      kda.paint(canvas, Offset(x + 2 * u, pr.center.dy - kda.height / 2));
      // creep score: a small sword glyph and the count
      final gx = x + 66 * u, gy = pr.center.dy;
      final sw = _line(const Color(0xFFE8D8A8), 1.8 * u)..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(gx - 4 * u, gy + 4 * u), Offset(gx + 4 * u, gy - 4 * u), sw);
      canvas.drawLine(Offset(gx - 4.5 * u, gy + 1 * u), Offset(gx - 1 * u, gy + 4.5 * u), sw);
      sw.strokeCap = StrokeCap.butt;
      final cs = _t.get('${mine.cs}', 11 * u, const Color(0xFFE8D8A8));
      cs.paint(canvas, Offset(gx + 8 * u, gy - cs.height / 2));
    }
    if (!c.connection.isLocal) {
      final tp = _t.get('${c.pingMs} ms', 9 * u,
          c.pingMs < 90 ? const Color(0xFF8CFFB0) : const Color(0xFFFFC46B),
          weight: FontWeight.w600);
      tp.paint(canvas, Offset(14 * u, 40 * u));
    }
  }

  /// 5v5 minimap layer: structures (squares, the nexus a diamond) and the
  /// minions (dots) in team colours.
  void _miniLanes(Canvas canvas, Rect rect, double k, double u, Snapshot snap) {
    Offset m(double x, double y) => Offset(rect.left + x * k, rect.top + y * k);
    final dark = _fill(const Color(0xE6070A0E));
    for (final mo in c.session.monsters) {
      if (mo.team < 0 || !mo.def.isMinion) continue;
      final col = mo.team == c.myTeam ? const Color(0xFF6CC8FF) : const Color(0xFFFF6B5E);
      canvas.drawCircle(m(mo.x, mo.y), 1.3 * u, _fill(col));
    }
    for (final mo in c.session.monsters) {
      if (!mo.def.isStructure || mo.team < 0) continue;
      final col = mo.team == c.myTeam ? const Color(0xFF6CC8FF) : const Color(0xFFFF6B5E);
      final p = m(mo.x, mo.y);
      if (mo.def == Monsters.nexus) {
        final d = Path()
          ..moveTo(p.dx, p.dy - 5 * u)
          ..lineTo(p.dx + 5 * u, p.dy)
          ..lineTo(p.dx, p.dy + 5 * u)
          ..lineTo(p.dx - 5 * u, p.dy)
          ..close();
        canvas.drawPath(d, dark);
        canvas.drawPath(d.shift(Offset.zero), _fill(col));
        continue;
      }
      final sq = Rect.fromCenter(center: p, width: 5.2 * u, height: 5.2 * u);
      canvas.drawRect(sq.inflate(1.1 * u), dark);
      canvas.drawRect(sq, _fill(mo.disarmed ? const Color(0xFF7A7F88) : col));
    }
  }

  /// Outside the next safe zone: an arrow toward it at the screen edge
  /// (or around the hero when the edge of the zone is on screen), with the
  /// time to get there at the current speed.
  void _zoneArrow(Canvas canvas, Size size, double u) {
    if (c.tutorial != null) return;
    final s = c.session;
    final z = s.zone;
    final next = z.toR > 1;
    final zx = next ? z.toX : z.x, zy = next ? z.toY : z.y, zr = next ? z.toR : z.r;
    if (zr <= 1) return;
    final mx = s.selfX, my = s.selfY;
    final d = dist(mx, my, zx, zy);
    if (d <= zr) return;
    final a = math.atan2(zy - my, zx - mx);
    final dx = math.cos(a), dy = math.sin(a);
    final zoom = c.viewZoom;
    final hx = size.width / 2 + (mx - c.camX) * zoom, hy = size.height / 2 + (my - c.camY) * zoom;
    // nearest point of the safe circle, on screen?
    final ex = size.width / 2 + (zx - dx * zr - c.camX) * zoom, ey = size.height / 2 + (zy - dy * zr - c.camY) * zoom;
    final screen = Rect.fromLTRB(60 * u, 70 * u, size.width - 60 * u, size.height - 60 * u);
    Offset at;
    if (screen.contains(Offset(ex, ey))) {
      at = Offset(hx + dx * 86 * u, hy + dy * 86 * u);
    } else {
      var t = double.infinity;
      if (dx > 1e-4) t = math.min(t, (screen.right - hx) / dx);
      if (dx < -1e-4) t = math.min(t, (screen.left - hx) / dx);
      if (dy > 1e-4) t = math.min(t, (screen.bottom - hy) / dy);
      if (dy < -1e-4) t = math.min(t, (screen.top - hy) / dy);
      if (!t.isFinite || t <= 0) return;
      at = Offset(hx + dx * t, hy + dy * t);
    }
    final pulse = 0.5 + 0.5 * math.sin(c.time * 5);
    final col = z.shrinking ? const Color(0xFFFF8AD8) : const Color(0xFFE6C8FF);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(a);
    final r = (14 + 2 * pulse) * u;
    final arrow = Path()
      ..moveTo(r, 0)
      ..lineTo(-r * 0.7, -r * 0.75)
      ..lineTo(-r * 0.3, 0)
      ..lineTo(-r * 0.7, r * 0.75)
      ..close();
    canvas.drawPath(arrow, _fill(const Color(0xCC1A0B2A)));
    canvas.drawPath(arrow, _line(col, 2 * u));
    canvas.restore();
    final speed = math.max(1.0, c.me.moveSpeed());
    final secs = ((d - zr) / speed).ceil();
    final tp = _t.get('ZONE · ${secs}s', 9.5 * u, col, weight: FontWeight.w900);
    final lbl = at - Offset(dx, dy) * 26 * u;
    tp.paint(canvas, lbl - Offset(tp.width / 2, tp.height / 2));
  }

  /// Camp icon: wolves = amber paw, golems = stone block, wisps = cyan spark.
  void _campIcon(Canvas canvas, Offset p, double r, int type) {
    canvas.drawCircle(p, r + 1.3, _fill(const Color(0xE6070A0E)));
    // types 3-5 (outer pair camps, inner guardians) reuse the icons
    switch (const [0, 1, 2, 0, 2, 1][type % 6]) {
      case 0: // wolves: paw (pad + 3 toes)
        final f = _fill(const Color(0xFFF2B24A));
        canvas.drawCircle(p + Offset(0, r * 0.25), r * 0.5, f);
        for (final dx in const [-0.55, 0.0, 0.55]) {
          canvas.drawCircle(p + Offset(dx * r, -r * 0.45 - (dx == 0 ? r * 0.12 : 0)), r * 0.24, f);
        }
      case 1: // golems: stone block
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCircle(center: p, radius: r * 0.62), Radius.circular(r * 0.2)),
            _fill(const Color(0xFFD6C49A)));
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
        canvas.drawPath(path, _fill(const Color(0xFF8CF0FF)));
    }
  }

  /// Epic monster lair: horned crest, bright when the boss is up.
  void _epicIcon(Canvas canvas, Offset p, double r, bool alive, double u, {bool drake = false}) {
    canvas.drawCircle(p, r + 1.5 * u, _fill(const Color(0xEE070A0E)));
    canvas.drawCircle(
        p,
        r,
        _fill(drake
            ? (alive ? const Color(0xFF7A3AC8) : const Color(0xFF2E2240))
            : (alive ? const Color(0xFFB8402A) : const Color(0xFF3A2A22))));
    final horn = _fill(alive ? const Color(0xFFFFE0B0) : const Color(0xFF8A7A6A));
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
        _line(alive ? const Color(0xFFFFC58A) : const Color(0x80FFC58A), 1.2 * u));
  }

  static const double _miniRes = 512;

  /// Static terrain: muted ground, paths, bushes, obstacles, echo stones.
  static ui.Image _bakeMinimap(GameMap map) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const n = _miniRes;
    final k = n / map.width;
    if (map.lanes.isNotEmpty) {
      _bakeRiftMinimap(canvas, map, k);
      return rec.endRecording().toImageSync(n.toInt(), n.toInt());
    }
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

  /// 5v5 minimap (Wild Rift style): dark jungle and walls, the river in
  /// blue, thin trails, wide light lanes and the two base plazas.
  static void _bakeRiftMinimap(Canvas canvas, GameMap map, double k) {
    const n = _miniRes;
    final size = map.width;
    canvas.drawRect(const Rect.fromLTWH(0, 0, n, n), Paint()..color = const Color(0xFF34503A));
    Paint stroke(double w, Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = col;
    Path line(List<double> p) {
      final pp = Path()..moveTo(p[0] * k, p[1] * k);
      for (var i = 2; i + 1 < p.length; i += 2) {
        pp.lineTo(p[i] * k, p[i + 1] * k);
      }
      return pp;
    }

    // trails, then the river
    final trail = stroke(MobaConfig.pathHalfWidth * 2 * size * k, const Color(0xFF55664A));
    for (var i = 1; i < map.paths.length; i++) {
      canvas.drawPath(line(map.paths[i]), trail);
    }
    if (map.paths.isNotEmpty) {
      canvas.drawPath(line(map.paths[0]), stroke(MobaConfig.riverHalfWidth * 2 * size * k, const Color(0xFF2D6F8C)));
    }
    // walls: rock and forest masses
    final wall = Paint()..color = const Color(0xFF1C2E22);
    for (final o in map.obstacles) {
      if (o.style == ObstacleStyle.tree || o.style == ObstacleStyle.rock || o.style == ObstacleStyle.pillar) {
        canvas.drawCircle(Offset(o.x * k, o.y * k), math.max(2.0, o.r * 1.1 * k), wall);
      }
    }
    // base plazas: quarter discs in the corners (Wild Rift)
    final plaza = Paint()..color = const Color(0xFF8E8470);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size * k, size * k));
    for (final b in map.bases) {
      final corner = Offset(b.x < size / 2 ? 0 : size * k, b.y < size / 2 ? 0 : size * k);
      canvas.drawCircle(corner, MobaConfig.baseU * size * k, plaza);
    }
    canvas.restore();
    // lanes: dark rim, light paving
    final laneW = MobaConfig.laneHalfWidth * 2 * size * k * 0.9;
    for (final l in map.lanes) {
      canvas.drawPath(line(l), stroke(laneW + 3, const Color(0xFF26231C)));
    }
    for (final l in map.lanes) {
      canvas.drawPath(line(l), stroke(laneW, const Color(0xFFB8AC8E)));
    }
  }

  void _health(Canvas canvas, Size size, double u) {
    final me = c.me;
    final hero = me.hero;
    // Left-handed controls: the panel goes to the joystick side (right).
    final base = Offset(Settings.leftHanded ? size.width - 14 * u - 246 * u : 14 * u, size.height - 14 * u);
    // portrait
    final pr = 26 * u;
    final pc = base + Offset(pr, -pr);
    canvas.drawCircle(pc, pr + 3 * u, _fill(const Color(0xE60B1118)));
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: pc, radius: pr)));
    HeroArt.paintPortrait(canvas, Rect.fromCircle(center: pc, radius: pr), hero.index, time: c.time);
    canvas.restore();
    canvas.drawCircle(
        pc,
        pr + 1.5 * u,
        _line(Color(hero.glowColor), 2.5 * u));
    // XP ring around the portrait + level badge (Wild Rift style).
    final xpFrac = me.level >= me.rules.max ? 1.0 : me.rules.progress(me.xp, me.level).clamp(0.0, 1.0);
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
    final lb = pc + Offset(pr * 0.82, pr * 0.74);
    canvas.drawCircle(lb, 15 * u, _fill(const Color(0xFF1A1226)));
    canvas.drawCircle(
        lb,
        15 * u,
        _line(const Color(0xFFFFD45C), 2.4 * u));
    final lt = _t.get('${me.level}', 16 * u, const Color(0xFFFFF2C8), weight: FontWeight.w900);
    lt.paint(canvas, lb - Offset(lt.width / 2, lt.height / 2 - 2.5 * u));
    final ln = _t.get('NIV', 6.5 * u, const Color(0xFFFFD45C), weight: FontWeight.w900);
    ln.paint(canvas, lb - Offset(ln.width / 2, 12.5 * u));
    if (me.skillPoints > 0) {
      final sp = pc + Offset(-pr * 0.8, -pr * 0.8);
      canvas.drawCircle(sp, 8 * u, _fill(const Color(0xFFFFD45C)));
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

    // inventory row (shop items)
    var x = bx;
    final y = base.dy - 66 * u;
    for (var i = 0; i < me.inv.length; i++) {
      final item = me.inv[i];
      final r = Rect.fromLTWH(x, y, 18 * u, 18 * u);
      final completed = item >= 0 && !ShopItems.byIndex(item).component;
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(4 * u)),
          _fill(const Color(0xB30B1118)));
      if (item >= 0) {
        ShopIcons.paint(canvas, r.deflate(1.5 * u), item);
        if (completed) {
          canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(4 * u)),
              _line(const Color(0xCCD7B26A), 1 * u));
        }
      }
      x += 21 * u;
    }
    // signature augment (level 6)
    var ax = bx;
    final ay = y - 22 * u;
    for (var a = 0; a < me.augLevels.length; a++) {
      final lvl = me.augLevels[a];
      if (lvl <= 0) continue;
      final r = Rect.fromLTWH(ax, ay, 18 * u, 18 * u);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(4 * u)),
          _fill(const Color(0xCC1A0F24)));
      ItemIcons.paint(canvas, r.deflate(1.5 * u), Items.indexOf(Items.augments[a]));
      ax += 21 * u;
    }
    // Item active (blink) cooldown, next to the inventory.
    if (me.items.blink && me.blinkCooldown > 0) {
      _t.get('ÉCLAT ${me.blinkCooldown.ceil()}s', 8.5 * u, const Color(0xFFB8F1FF), weight: FontWeight.w800)
          .paint(canvas, Offset(x + 4 * u, y + 4 * u));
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
    if (me.underdogTimer > 0) tags.add('REVANCHE ${me.underdogTimer.ceil()}s');
    if (tags.isNotEmpty) {
      _t.get(tags.join('  ·  '), 10 * u, const Color(0xFFFFE08A))
          .paint(canvas, Offset(x + 6 * u, y + 3 * u));
    }
  }

  void _bar(Canvas canvas, Rect r, double frac, Color color, String text, double u,
      {double fontSize = 10, double extra = 0, Color extraColor = const Color(0xFFFFFFFF)}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    canvas.drawRRect(rr.inflate(2 * u), _fill(const Color(0xE60B1118)));
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(r, _fill(const Color(0xFF1E262F)));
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
          _fill(extraColor));
    }
    canvas.restore();
    final tp = _t.get(text, fontSize * u, const Color(0xFFFFFFFF), weight: FontWeight.w700);
    tp.paint(canvas, Offset(r.left + 8 * u, r.center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _HudPainter old) => true;
}
