import 'dart:math' as math;

import '../data/config.dart';
import '../data/styles.dart';
import '../util/geom.dart';

class Obstacle {
  final int id;
  final ObstacleStyle style;

  /// Centre.
  final double x;
  final double y;

  /// Radius for circle styles.
  final double r;

  /// Half extents for rect styles.
  final double hw;
  final double hh;

  final int variant;

  const Obstacle({
    required this.id,
    required this.style,
    required this.x,
    required this.y,
    this.r = 0,
    this.hw = 0,
    this.hh = 0,
    this.variant = 0,
  });

  bool get isRect =>
      style == ObstacleStyle.wall || style == ObstacleStyle.crate;

  double get minX => isRect ? x - hw : x - r;
  double get maxX => isRect ? x + hw : x + r;
  double get minY => isRect ? y - hh : y - r;
  double get maxY => isRect ? y + hh : y + r;

  /// Squared distance between this obstacle's boundary and a point, 0 inside.
  double distTo(double px, double py) {
    if (isRect) {
      final cx = clampD(px, x - hw, x + hw);
      final cy = clampD(py, y - hh, y + hh);
      return dist(px, py, cx, cy);
    }
    return math.max(0, dist(px, py, x, y) - r);
  }
}

class Bush {
  final int id;
  final double x;
  final double y;
  final double r;

  /// Overlapping bushes share a patch: players in the same patch see each
  /// other.
  final int patch;
  final int variant;

  const Bush(this.id, this.x, this.y, this.r, this.patch, this.variant);
}

class ChestSpot {
  final int id;
  final double x;
  final double y;
  const ChestSpot(this.id, this.x, this.y);
}

/// Jungle camp (type = index in Monsters.camps) or epic lair (type = index
/// in Monsters.epics).
class CampSpot {
  final int id;
  final int type;
  final double x;
  final double y;

  /// Home camp (two wolves): server side only, not on the wire.
  final bool home;
  const CampSpot(this.id, this.type, this.x, this.y, {this.home = false});
}

/// Team base (index = team): a platform with a fountain, near the map edge.
class BaseSpot {
  final int id;
  final double x;
  final double y;
  const BaseSpot(this.id, this.x, this.y);
}

/// MOBA structure kinds (network order: append only).
enum TowerKind { outer, inner, inhibTurret, inhibitor, nexusTurret, nexus }

/// MOBA structure spot: a turret, an inhibitor or the nexus of [team]
/// ([lane] 0 top, 1 mid, 2 bottom, -1 for the nexus and its turrets).
class TowerSpot {
  final int id;
  final int team;
  final int lane;
  final TowerKind kind;
  final double x;
  final double y;
  const TowerSpot(this.id, this.team, this.lane, this.kind, this.x, this.y);

  bool get isTurret => kind != TowerKind.inhibitor && kind != TowerKind.nexus;
}

/// Interactive map object (type = PropType index). [angle]: wind rune
/// direction.
class PropSpot {
  final int id;
  final int type;
  final double x;
  final double y;
  final double angle;
  const PropSpot(this.id, this.type, this.x, this.y, [this.angle = 0]);
}

/// Static map: obstacles, bushes, chests, spawns, loot spots and decoration
/// paths. Shared by server and client (the server sends it at match start).
class GameMap {
  final double width;
  final double height;
  final int seed;
  final List<Obstacle> obstacles;
  final List<Bush> bushes;
  final List<ChestSpot> chests;

  /// Polylines (flattened x,y pairs), decorative only.
  final List<List<double>> paths;

  final List<CampSpot> camps;
  final List<CampSpot> lairs;
  final List<PropSpot> props;

  /// Team bases (index = team), see [GameConfig.baseRadius].
  final List<BaseSpot> bases;

  /// MOBA: the three lanes (0 top, 1 mid, 2 bottom) as flattened x,y
  /// polylines from team 0's nexus to team 1's; empty on battle royale maps.
  final List<List<double>> lanes;

  /// MOBA structures (turrets, inhibitors, nexus).
  final List<TowerSpot> towers;

  bool get isMoba => towers.isNotEmpty;

  /// Flattened x,y pairs (server only, not sent).
  final List<double> spawns;
  final List<double> lootSpots;

  static const double cellSize = 128;
  late final int _cols;
  late final int _rows;
  late final List<List<int>> _cells;
  late final List<int> _stamp;
  int _query = 0;

  /// Ids of runestone obstacles.
  late final List<int> runestones;

  GameMap({
    required this.width,
    required this.height,
    required this.seed,
    required this.obstacles,
    required this.bushes,
    required this.chests,
    required this.paths,
    this.camps = const [],
    this.lairs = const [],
    this.props = const [],
    this.bases = const [],
    this.lanes = const [],
    this.towers = const [],
    this.spawns = const [],
    this.lootSpots = const [],
  }) {
    _cols = (width / cellSize).ceil();
    _rows = (height / cellSize).ceil();
    _cells = List.generate(_cols * _rows, (_) => <int>[]);
    _stamp = List.filled(obstacles.length, 0);
    for (var i = 0; i < obstacles.length; i++) {
      final o = obstacles[i];
      final c0 = _cx(o.minX), c1 = _cx(o.maxX);
      final r0 = _cy(o.minY), r1 = _cy(o.maxY);
      for (var r = r0; r <= r1; r++) {
        for (var c = c0; c <= c1; c++) {
          _cells[r * _cols + c].add(i);
        }
      }
    }
    runestones = [
      for (final o in obstacles)
        if (o.style == ObstacleStyle.runestone) o.id
    ];
  }

  int _cx(double x) => clampD((x / cellSize).floorToDouble(), 0, _cols - 1.0).toInt();
  int _cy(double y) => clampD((y / cellSize).floorToDouble(), 0, _rows - 1.0).toInt();

  /// Calls [f] for each obstacle whose cell overlaps the given box.
  void forEachNear(double minX, double minY, double maxX, double maxY,
      void Function(Obstacle o) f) {
    _query++;
    final c0 = _cx(minX), c1 = _cx(maxX);
    final r0 = _cy(minY), r1 = _cy(maxY);
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        for (final i in _cells[r * _cols + c]) {
          if (_stamp[i] == _query) continue;
          _stamp[i] = _query;
          f(obstacles[i]);
        }
      }
    }
  }

  /// True if a circle overlaps any obstacle or leaves the map.
  bool circleBlocked(double x, double y, double r) {
    if (x < r || y < r || x > width - r || y > height - r) return true;
    var hit = false;
    forEachNear(x - r, y - r, x + r, y + r, (o) {
      if (hit) return;
      if (circleHitsObstacle(o, x, y, r)) hit = true;
    });
    return hit;
  }

  /// Does a wall, rock or pillar cut the sight line between two points?
  /// (Tree trunks and crates do not block vision.)
  bool sightBlocked(double x1, double y1, double x2, double y2) {
    var hit = false;
    forEachNear(math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2), (o) {
      if (hit) return;
      switch (o.style) {
        case ObstacleStyle.wall:
          if (_segHitsRect(x1, y1, x2, y2, o.x - o.hw, o.y - o.hh, o.x + o.hw, o.y + o.hh)) hit = true;
        case ObstacleStyle.rock || ObstacleStyle.pillar:
          if (segPointDist2(x1, y1, x2, y2, o.x, o.y) < o.r * o.r) hit = true;
        default:
      }
    });
    return hit;
  }

  static bool _segHitsRect(double x1, double y1, double x2, double y2,
      double minX, double minY, double maxX, double maxY) {
    var t0 = 0.0, t1 = 1.0;
    final dx = x2 - x1, dy = y2 - y1;
    bool clip(double p, double q) {
      if (p == 0) return q >= 0;
      final t = q / p;
      if (p < 0) {
        if (t > t1) return false;
        if (t > t0) t0 = t;
      } else {
        if (t < t0) return false;
        if (t < t1) t1 = t;
      }
      return true;
    }

    return clip(-dx, x1 - minX) && clip(dx, maxX - x1) && clip(-dy, y1 - minY) && clip(dy, maxY - y1) && t0 <= t1;
  }

  static bool circleHitsObstacle(Obstacle o, double x, double y, double r) {
    if (o.isRect) {
      final cx = clampD(x, o.x - o.hw, o.x + o.hw);
      final cy = clampD(y, o.y - o.hh, o.y + o.hh);
      return dist2(x, y, cx, cy) < r * r;
    }
    return dist2(x, y, o.x, o.y) < sqr(r + o.r);
  }

  /// Pushes a circle out of obstacles and keeps it inside the map.
  (double, double) pushOut(double x, double y, double r) {
    var px = x, py = y;
    for (var iter = 0; iter < 3; iter++) {
      var moved = false;
      forEachNear(px - r, py - r, px + r, py + r, (o) {
        final res = pushOutOf(o, px, py, r);
        if (res != null) {
          px = res.$1;
          py = res.$2;
          moved = true;
        }
      });
      if (!moved) break;
    }
    px = clampD(px, r, width - r);
    py = clampD(py, r, height - r);
    return (px, py);
  }

  static (double, double)? pushOutOf(Obstacle o, double x, double y, double r) {
    if (o.isRect) {
      final minX = o.x - o.hw, maxX = o.x + o.hw;
      final minY = o.y - o.hh, maxY = o.y + o.hh;
      final cx = clampD(x, minX, maxX);
      final cy = clampD(y, minY, maxY);
      final dx = x - cx, dy = y - cy;
      final d2 = dx * dx + dy * dy;
      if (d2 >= r * r) return null;
      if (d2 > 1e-9) {
        final d = math.sqrt(d2);
        final push = r - d;
        return (x + dx / d * push, y + dy / d * push);
      }
      // centre inside the rect: leave by the closest side
      final left = x - minX, right = maxX - x, top = y - minY, bottom = maxY - y;
      final m = math.min(math.min(left, right), math.min(top, bottom));
      if (m == left) return (minX - r, y);
      if (m == right) return (maxX + r, y);
      if (m == top) return (x, minY - r);
      return (x, maxY + r);
    }
    final dx = x - o.x, dy = y - o.y;
    final d2 = dx * dx + dy * dy;
    final min = r + o.r;
    if (d2 >= min * min) return null;
    if (d2 < 1e-9) return (o.x + min, y);
    final d = math.sqrt(d2);
    return (o.x + dx / d * min, o.y + dy / d * min);
  }

  /// Patch id of the static bush containing the point, or -1.
  int bushAt(double x, double y) {
    for (final b in bushes) {
      if (dist2(x, y, b.x, b.y) < b.r * b.r * 0.85) return b.patch;
    }
    return -1;
  }

  Obstacle obstacle(int id) => obstacles[id];

  /// Index of the base whose platform contains the point (+ [margin]), or -1.
  int baseAt(double x, double y, [double margin = 0]) {
    for (final b in bases) {
      if (dist2(x, y, b.x, b.y) < sqr(GameConfig.baseRadius + margin)) return b.id;
    }
    return -1;
  }

  double get centerX => width / 2;
  double get centerY => height / 2;
}
