// 5v5 terrain (Wild Rift readability): wide paved lanes with curbs, a water
// river with banks, packed-earth jungle trails and clearings, paved base
// plazas, and the walls as raised rock-and-forest masses (union of the
// obstacles) whose trees never spill over the walkable ground.
import 'dart:math' as math;
import 'dart:ui';

import 'package:game_core/game_core.dart';

import 'env_art.dart';

class RiftArt {
  final GameMap map;
  late final double laneW, riverW, trailW, clearR, plazaR;
  late final List<Path> _lanes;
  late final Path? _river;
  late final Path _trails;
  late final List<Offset> _riverEnds;

  /// Transverse paving joints along the lanes: (a, b) segments.
  final List<(Offset, Offset)> _joints = [];

  /// Wall masses per cell (obstacles touching the cell, inflated).
  static const double _cell = 1024;
  final Map<int, Path> _wallCells = {};
  final Map<int, List<Obstacle>> _cellObs = {};

  RiftArt(this.map) {
    final size = map.width;
    laneW = MobaConfig.laneHalfWidth * 2 * size * 0.9;
    riverW = MobaConfig.riverHalfWidth * 2 * size * 0.92;
    trailW = MobaConfig.pathHalfWidth * 2 * size * 0.78;
    clearR = MobaConfig.campClearing * size * 0.92;
    plazaR = 0.115 * size * 0.92;
    _lanes = [
      for (final l in map.lanes)
        () {
          final p = Path()..moveTo(l[0], l[1]);
          for (var i = 2; i + 1 < l.length; i += 2) {
            p.lineTo(l[i], l[i + 1]);
          }
          return p;
        }()
    ];
    // paving joints every ~95 units, across the lane
    for (final l in map.lanes) {
      for (var i = 0; i + 3 < l.length; i += 2) {
        final ax = l[i], ay = l[i + 1], bx = l[i + 2], by = l[i + 3];
        final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
        if (len < 1) continue;
        final dx = (bx - ax) / len, dy = (by - ay) / len;
        final hw = laneW / 2 - 16;
        for (var d = 60.0; d < len - 30; d += 95) {
          final cx = ax + dx * d, cy = ay + dy * d;
          _joints.add((Offset(cx - dy * hw, cy + dx * hw), Offset(cx + dy * hw, cy - dx * hw)));
        }
      }
    }
    final paths = map.paths;
    if (paths.isNotEmpty && paths[0].length >= 4) {
      final r = paths[0];
      _riverEnds = [Offset(r[0], r[1]), Offset(r[r.length - 2], r[r.length - 1])];
      _river = Path()
        ..moveTo(r[0], r[1])
        ..lineTo(r[r.length - 2], r[r.length - 1]);
    } else {
      _riverEnds = const [];
      _river = null;
    }
    _trails = Path();
    for (var i = 1; i < paths.length; i++) {
      final p = paths[i];
      _trails.moveTo(p[0], p[1]);
      for (var k = 2; k + 1 < p.length; k += 2) {
        _trails.lineTo(p[k], p[k + 1]);
      }
    }
    // obstacles per wall cell
    final cols = (size / _cell).ceil();
    for (final o in map.obstacles) {
      if (o.style != ObstacleStyle.tree && o.style != ObstacleStyle.rock) continue;
      final rr = o.r * 1.12 + 40;
      final c0 = ((o.x - rr) / _cell).floor(), c1 = ((o.x + rr) / _cell).floor();
      final r0 = ((o.y - rr) / _cell).floor(), r1 = ((o.y + rr) / _cell).floor();
      for (var cy = r0; cy <= r1; cy++) {
        for (var cx = c0; cx <= c1; cx++) {
          if (cx < 0 || cy < 0 || cx >= cols || cy >= cols) continue;
          (_cellObs[cy * cols + cx] ??= []).add(o);
        }
      }
    }
    for (final e in _cellObs.entries) {
      final p = Path();
      for (final o in e.value) {
        p.addOval(Rect.fromCircle(center: Offset(o.x, o.y), radius: o.r * 1.12));
      }
      _wallCells[e.key] = p;
    }
  }

  final Paint _f = Paint()..isAntiAlias = true;
  final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _stroke(Canvas c, Path p, double w, int col) {
    _s
      ..strokeWidth = w
      ..color = Color(col);
    c.drawPath(p, _s);
  }

  /// Ground layer: plazas, trails and clearings, lanes, the river.
  void drawGround(Canvas c, Rect view, double time) {
    // base plazas
    for (final b in map.bases) {
      final ctr = Offset(b.x + (b.x < map.width / 2 ? 1 : -1) * map.width * 0.035,
          b.y + (b.y < map.height / 2 ? 1 : -1) * map.height * 0.035);
      if (!view.inflate(plazaR).contains(ctr)) continue;
      _f.color = const Color(0x40100C08);
      c.drawCircle(ctr, plazaR + 30, _f);
      _f.color = const Color(0xFF5E5850);
      c.drawCircle(ctr, plazaR, _f);
      _f.color = const Color(0xFF8E8676);
      c.drawCircle(ctr, plazaR - 22, _f);
      _s
        ..strokeWidth = 6
        ..color = const Color(0x22000000);
      for (var k = 1; k <= 4; k++) {
        c.drawCircle(ctr, (plazaR - 22) * k / 5, _s);
      }
    }
    // jungle trails and clearings: packed earth
    _stroke(c, _trails, trailW + 34, 0x30140E08);
    _stroke(c, _trails, trailW, 0xFF5C4A34);
    _stroke(c, _trails, trailW * 0.7, 0xFF6E5A40);
    for (final cp in map.camps) {
      if (!view.inflate(clearR + 40).contains(Offset(cp.x, cp.y))) continue;
      _f.color = const Color(0x30140E08);
      c.drawCircle(Offset(cp.x, cp.y), clearR + 22, _f);
      _f.color = const Color(0xFF5C4A34);
      c.drawCircle(Offset(cp.x, cp.y), clearR, _f);
      _f.color = const Color(0xFF6E5A40);
      c.drawCircle(Offset(cp.x, cp.y), clearR * 0.78, _f);
    }
    // lanes: soft margin, stone curb, sandstone paving, joints, worn centre
    for (final l in _lanes) {
      _stroke(c, l, laneW + 46, 0x38140E08);
      _stroke(c, l, laneW, 0xFF6A6258);
      _stroke(c, l, laneW - 24, 0xFFA99B80);
      _stroke(c, l, laneW * 0.62, 0xFFB3A588);
      _stroke(c, l, laneW * 0.24, 0x12FFF6E0);
    }
    _s
      ..strokeWidth = 3
      ..color = const Color(0x2A2A2014);
    final vj = view.inflate(laneW);
    for (final (a, b) in _joints) {
      if (!vj.contains(a)) continue;
      c.drawLine(a, b, _s);
    }
    // the river: banks, shallow, deep, moving glints
    final river = _river;
    if (river != null) {
      _stroke(c, river, riverW + 70, 0x40100C08);
      _stroke(c, river, riverW + 36, 0xFF8C7A56);
      _stroke(c, river, riverW, 0xFF2E7486);
      _stroke(c, river, riverW * 0.62, 0xFF235E78);
      _stroke(c, river, riverW * 0.28, 0xFF1D5470);
      final a = _riverEnds[0], b = _riverEnds[1];
      final len = (b - a).distance;
      final d = (b - a) / len, n = Offset(-d.dy, d.dx);
      _s.strokeWidth = 4;
      for (var k = 0; k < len / 120; k++) {
        final t = ((k * 120 + time * 38) % len);
        final side = ((k * 37) % 11 - 5) / 5 * riverW * 0.38;
        final p = a + d * t + n * side;
        if (!view.contains(p)) continue;
        _s.color = const Color(0x55BFEFFF);
        c.drawLine(p, p + d * 34, _s);
      }
    }
  }

  /// Wall masses (raised forest and rock), their trees and rocks clipped to
  /// them: nothing spills over the walkable ground.
  void drawWalls(Canvas c, Rect view, EnvArt env, double time) {
    final cols = (map.width / _cell).ceil();
    final c0 = (view.left / _cell).floor(), c1 = (view.right / _cell).floor();
    final r0 = (view.top / _cell).floor(), r1 = (view.bottom / _cell).floor();
    final all = Path();
    final obs = <Obstacle>{};
    for (var cy = r0; cy <= r1; cy++) {
      for (var cx = c0; cx <= c1; cx++) {
        if (cx < 0 || cy < 0 || cx >= cols || cy >= cols) continue;
        final k = cy * cols + cx;
        final p = _wallCells[k];
        if (p == null) continue;
        final rect = Rect.fromLTWH(cx * _cell, cy * _cell, _cell, _cell);
        c.save();
        c.clipRect(rect, doAntiAlias: false);
        // cast shadow on the ground, cliff face, lit lip, top
        _f.color = const Color(0x55000000);
        c.drawPath(p.shift(const Offset(16, 26)), _f);
        _f.color = const Color(0xFF2B2A24);
        c.drawPath(p.shift(const Offset(0, 14)), _f);
        _f.color = const Color(0xFF6E7A5A);
        c.drawPath(p.shift(const Offset(0, -4)), _f);
        _f.color = const Color(0xFF263A27);
        c.drawPath(p, _f);
        c.restore();
        all.addPath(p, Offset.zero);
        obs.addAll(_cellObs[k]!);
      }
    }
    if (obs.isEmpty) return;
    c.save();
    c.clipPath(all);
    final list = obs.toList()..sort((a, b) => a.y.compareTo(b.y));
    for (final o in list) {
      if (!view.inflate(o.r * 2.6).contains(Offset(o.x, o.y))) continue;
      if (o.style == ObstacleStyle.rock) {
        env.drawObstacle(c, o.style.index, o.x, o.y, r: o.r, variant: o.variant, time: time);
      }
    }
    for (final o in list) {
      if (o.style != ObstacleStyle.tree || !view.inflate(o.r * 2.6).contains(Offset(o.x, o.y))) continue;
      // greens only (no autumn or teal crowns): the walls read as one mass
      env.drawCanopy(c, o.x, o.y, o.r * 0.72, const [0, 2, 3, 5][o.variant % 4], time);
    }
    c.restore();
  }
}
