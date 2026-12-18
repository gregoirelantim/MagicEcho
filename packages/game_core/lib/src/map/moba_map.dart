import 'dart:math' as math;

import '../data/moba.dart';
import '../data/styles.dart';
import '../util/geom.dart';
import '../util/rng.dart';
import 'game_map.dart';

/// Builds the 5v5 arena ("Val des Échos"): team 0's base in the bottom-left
/// corner, team 1's in the top-right, three lanes, a river along the other
/// diagonal with the drake pit (bottom) and the colossus pit (top), and four
/// jungle quarters. The layout is the mirror image across the river (x <-> y),
/// so both teams get the same map. Everything that is not a lane, the river,
/// a jungle path, a camp clearing or a base is forest/rock.
class MobaMapGenerator {
  final Rng rng;
  final double size;
  final List<Obstacle> _obs = [];
  final List<Bush> _bushes = [];
  final List<CampSpot> _camps = [];
  final List<CampSpot> _lairs = [];
  final List<BaseSpot> _bases = [];
  final List<TowerSpot> _towers = [];
  final List<List<double>> _lanes = [];
  final List<List<double>> _paths = [];
  int _patch = 0;

  /// Open areas: capsules (x1, y1, x2, y2, half width), in map units.
  final List<List<double>> _open = [];

  MobaMapGenerator._(int seed, this.size) : rng = Rng(seed);

  static GameMap generate(int seed, {double size = MobaConfig.mapSize}) {
    final g = MobaMapGenerator._(seed, size);
    g._build();
    return GameMap(
      width: size,
      height: size,
      seed: seed,
      obstacles: g._obs,
      bushes: g._bushes,
      chests: const [],
      paths: g._paths,
      camps: g._camps,
      lairs: g._lairs,
      bases: g._bases,
      lanes: g._lanes,
      towers: g._towers,
    );
  }

  double _s(double u) => u * size;

  /// Adds a feature for team 0 at (u, v) (fractions of the map) and its mirror
  /// for team 1 at (v, u).
  void _both(double u, double v, void Function(double x, double y, int team) f) {
    f(_s(u), _s(v), 0);
    f(_s(v), _s(u), 1);
  }

  void _capsule(double u1, double v1, double u2, double v2, double halfWidth, {bool mirror = true}) {
    _open.add([_s(u1), _s(v1), _s(u2), _s(v2), _s(halfWidth)]);
    if (mirror) _open.add([_s(v1), _s(u1), _s(v2), _s(u2), _s(halfWidth)]);
  }

  /// Jungle trail (mirrored): walkable and drawn as a path.
  void _trail(double u1, double v1, double u2, double v2) {
    _capsule(u1, v1, u2, v2, MobaConfig.pathHalfWidth);
    _paths
      ..add([_s(u1), _s(v1), _s(u2), _s(v2)])
      ..add([_s(v1), _s(u1), _s(v2), _s(u2)]);
  }

  void _circle(double u, double v, double r, {bool mirror = true}) => _capsule(u, v, u, v, r, mirror: mirror);

  /// Distance from (x, y) to the open area (negative inside).
  double _openDist(double x, double y) {
    var best = double.infinity;
    for (final c in _open) {
      final d = math.sqrt(segPointDist2(c[0], c[1], c[2], c[3], x, y)) - c[4];
      if (d < best) best = d;
    }
    return best;
  }

  void _build() {
    // ---- bases (Wild Rift: fountain at the map corner, the base a quarter
    // disc around it with the nexus in its middle)
    _both(MobaConfig.fountainU, 1 - MobaConfig.fountainU, (x, y, t) => _bases.add(BaseSpot(t, x, y)));
    _bases.sort((a, b) => a.id.compareTo(b.id));
    _circle(0, 1, MobaConfig.baseU, mirror: true);

    // ---- lanes, from team 0's nexus to team 1's (team 1's half mirrors
    // team 0's: the top lane stays the top lane for both)
    const n0 = (MobaConfig.nexusU, 1 - MobaConfig.nexusU);
    const n1 = (1 - MobaConfig.nexusU, MobaConfig.nexusU);
    const e = MobaConfig.laneEdge;
    final lanes = <List<(double, double)>>[
      [n0, (e, 0.70), (e, 0.17), (0.17, e), (0.70, e), n1],
      [n0, n1],
      [n0, (0.30, 1 - e), (0.83, 1 - e), (1 - e, 0.83), (1 - e, 0.30), n1],
    ];
    for (final l in lanes) {
      final pts = <double>[];
      for (final (u, v) in l) {
        pts
          ..add(_s(u))
          ..add(_s(v));
      }
      _lanes.add(pts);
      for (var i = 0; i + 1 < l.length; i++) {
        _capsule(l[i].$1, l[i].$2, l[i + 1].$1, l[i + 1].$2, MobaConfig.laneHalfWidth, mirror: false);
      }
    }

    // ---- river and pits
    _capsule(0.10, 0.10, 0.90, 0.90, MobaConfig.riverHalfWidth, mirror: false);
    _circle(MobaConfig.colossusPit, MobaConfig.colossusPit, MobaConfig.pitRadius, mirror: false);
    _circle(1 - MobaConfig.colossusPit, 1 - MobaConfig.colossusPit, MobaConfig.pitRadius, mirror: false);
    _lairs
      ..add(CampSpot(0, 1, _s(1 - MobaConfig.colossusPit), _s(1 - MobaConfig.colossusPit))) // drake
      ..add(CampSpot(1, 0, _s(MobaConfig.colossusPit), _s(MobaConfig.colossusPit))); // colossus / herald
    // Paths: [0] the river, then the jungle trails (renderers).
    _paths.add([_s(0.10), _s(0.10), _s(0.90), _s(0.90)]);

    // ---- jungle (team 0's half; mirrored for team 1)
    // Top quarter (between the top lane and mid) and bottom quarter.
    const camps = <(double, double, int)>[
      (0.25, 0.47, MobaConfig.campBlue),
      (0.14, 0.43, MobaConfig.campGromp),
      (0.25, 0.585, MobaConfig.campWolves),
      (0.53, 0.75, MobaConfig.campRed),
      (0.43, 0.665, MobaConfig.campRaptors),
      (0.575, 0.86, MobaConfig.campKrugs),
    ];
    for (final (u, v, type) in camps) {
      _both(u, v, (x, y, t) => _camps.add(CampSpot(_camps.length, type, x, y)));
      _circle(u, v, MobaConfig.campClearing);
    }
    // River crabs (neutral, one per side of mid).
    for (final f in [0.40, 0.60]) {
      _camps.add(CampSpot(_camps.length, MobaConfig.campCrab, _s(f), _s(f)));
    }
    // Top quarter paths.
    _trail(0.20, 0.78, 0.25, 0.585); // base exit -> wolves
    _trail(0.25, 0.585, 0.25, 0.47); // wolves -> blue
    _trail(0.25, 0.47, 0.14, 0.43); // blue -> gromp
    _trail(0.14, 0.43, MobaConfig.laneEdge, 0.40); // gromp -> top lane
    _trail(0.25, 0.47, 0.37, 0.38); // blue -> river
    _trail(0.25, 0.585, 0.37, 0.63); // wolves -> mid lane
    _trail(0.25, 0.47, 0.30, 0.31); // blue -> colossus pit side
    // Bottom quarter paths.
    _trail(0.24, 0.82, 0.43, 0.665); // base exit -> raptors
    _trail(0.43, 0.665, 0.53, 0.75); // raptors -> red
    _trail(0.43, 0.665, 0.42, 0.58); // raptors -> mid lane
    _trail(0.53, 0.75, 0.575, 0.86); // red -> krugs
    _trail(0.575, 0.86, 0.60, 1 - MobaConfig.laneEdge); // krugs -> bot lane
    _trail(0.53, 0.75, 0.63, 0.62); // red -> river
    _trail(0.53, 0.75, 0.69, 0.75); // red -> drake pit side

    // ---- structures (team 0 along each lane, mirrored for team 1)
    for (var lane = 0; lane < 3; lane++) {
      final pts = _lanes[lane];
      for (final (kind, f) in MobaConfig.towerSteps) {
        final (x, y) = _along(pts, f * (lane == 1 ? MobaConfig.midTowerScale : 1));
        _towers.add(TowerSpot(_towers.length, 0, lane, kind, x, y));
        _towers.add(TowerSpot(_towers.length, 1, lane, kind, y, x));
      }
    }
    final nx = _s(MobaConfig.nexusU), ny = _s(1 - MobaConfig.nexusU);
    _towers
      ..add(TowerSpot(_towers.length, 0, -1, TowerKind.nexus, nx, ny))
      ..add(TowerSpot(_towers.length, 1, -1, TowerKind.nexus, ny, nx));

    // ---- brushes (mirrored). Lane brushes are long strips hugging the lane
    // edges (Wild Rift: both sides of the side lanes, the river mouths, the
    // jungle entrances by the outer turrets, both sides of mid).
    const e2 = MobaConfig.laneEdge;
    const lw = MobaConfig.laneHalfWidth - 0.0145;
    const laneStrips = <(double, double, double, double)>[
      // top lane (vertical on team 0's half; turrets at v 0.72/0.55/0.35):
      // outer edge, then inner edge (gromp entrance, river mouth)
      (e2 - lw, 0.45, 0, 1), (e2 - lw, 0.26, 0, 1),
      (e2 + lw, 0.40, 0, 1), (e2 + lw, 0.21, 0, 1),
      // bot lane (horizontal on team 0's half; turrets at u 0.28/0.45/0.65):
      // outer edge, then inner edge (krugs entrance, river mouth)
      (0.55, 1 - e2 + lw, 1, 0), (0.74, 1 - e2 + lw, 1, 0),
      (0.60, 1 - e2 - lw, 1, 0), (0.79, 1 - e2 - lw, 1, 0),
      // mid lane, one on each side between the outer turret and the river
      (0.43, 0.52, 0.7071, -0.7071), (0.47, 0.58, 0.7071, -0.7071),
    ];
    for (final (u, v, du, dv) in laneStrips) {
      _both(u, v, (x, y, t) => _bushPatch(x, y, t == 0 ? du : dv, t == 0 ? dv : du));
    }
    const bushSpots = <(double, double)>[
      (0.34, 0.42), (0.62, 0.69), // river edges
      (0.20, 0.52), (0.48, 0.80), // jungle
    ];
    for (final (u, v) in bushSpots) {
      _both(u, v, (x, y, t) => _bushPatch(x, y));
    }

    // ---- forest: fill everything that is not open
    _fill();
  }

  /// Point at [f] (fraction of the length) along a polyline.
  (double, double) _along(List<double> pts, double f) {
    var total = 0.0;
    for (var i = 0; i + 3 < pts.length; i += 2) {
      total += dist(pts[i], pts[i + 1], pts[i + 2], pts[i + 3]);
    }
    var left = total * f;
    for (var i = 0; i + 3 < pts.length; i += 2) {
      final l = dist(pts[i], pts[i + 1], pts[i + 2], pts[i + 3]);
      if (left <= l) {
        final t = left / l;
        return (lerpD(pts[i], pts[i + 2], t), lerpD(pts[i + 1], pts[i + 3], t));
      }
      left -= l;
    }
    return (pts[pts.length - 2], pts[pts.length - 1]);
  }

  void _fill() {
    // Edge band: dense medium trees/rocks (the walls players see and flash
    // over); deeper: big rocks on a coarse grid (no empty pockets to dash into).
    final fine = _s(MobaConfig.wallGrid);
    final band = _s(0.05);
    for (var y = fine / 2; y < size; y += fine) {
      for (var x = fine / 2; x < size; x += fine) {
        if (x > y) continue; // team 0's half (and the diagonal); mirrored below
        final jx = x + rng.range(-fine * 0.2, fine * 0.2), jy = y + rng.range(-fine * 0.2, fine * 0.2);
        final d = _openDist(jx, jy);
        final r = fine * rng.range(0.62, 0.78);
        if (d < r * 0.55 || d > band) continue;
        final style = rng.chance(0.7) ? ObstacleStyle.tree : ObstacleStyle.rock;
        _mirrored(style, jx, jy, r);
      }
    }
    final coarse = _s(0.06);
    for (var y = coarse / 2; y < size; y += coarse) {
      for (var x = coarse / 2; x < size; x += coarse) {
        if (x > y) continue;
        final d = _openDist(x, y);
        if (d <= band * 0.8) continue;
        _mirrored(ObstacleStyle.rock, x, y, coarse * 0.62);
      }
    }
  }

  void _mirrored(ObstacleStyle style, double x, double y, double r) {
    final v = rng.nextInt(256);
    _obs.add(Obstacle(id: _obs.length, style: style, x: x, y: y, r: r, variant: v));
    if ((x - y).abs() > 1) {
      _obs.add(Obstacle(id: _obs.length, style: style, x: y, y: x, r: r, variant: v ^ 0x5A));
    }
  }

  /// A brush patch near (x0, y0); with a direction ([dx], [dy]) a strip of
  /// 4-5 tufts along it (lane-edge brushes), else a small random cluster.
  void _bushPatch(double x0, double y0, [double dx = 0, double dy = 0]) {
    // Nudge the spot inside the walkable area (the edge of a lane or path).
    var x = x0, y = y0;
    search:
    for (var rad = 0.0; rad <= 420; rad += 30) {
      for (var k = 0; k < 16; k++) {
        final a = k * math.pi / 8;
        final cx = x0 + math.cos(a) * rad, cy = y0 + math.sin(a) * rad;
        if (_openDist(cx, cy) < (dx != 0 || dy != 0 ? -125 : -70)) {
          x = cx;
          y = cy;
          break search;
        }
      }
    }
    final patch = _patch++;
    final strip = dx != 0 || dy != 0;
    final n = strip ? 4 + rng.nextInt(2) : 2 + rng.nextInt(2);
    var px = x, py = y;
    if (strip) {
      px -= dx * 80 * (n - 1) / 2;
      py -= dy * 80 * (n - 1) / 2;
    }
    for (var i = 0; i < n; i++) {
      final r = strip ? rng.range(80, 96) : rng.range(52, 70);
      if (_openDist(px, py) < -r * 0.3) _bushes.add(Bush(_bushes.length, px, py, r, patch, rng.nextInt(256)));
      if (strip) {
        final j = rng.range(-12, 12);
        px += dx * r * 0.9 - dy * j;
        py += dy * r * 0.9 + dx * j;
      } else {
        final a = rng.angle();
        px += math.cos(a) * r * 1.1;
        py += math.sin(a) * r * 1.1;
      }
    }
  }
}
