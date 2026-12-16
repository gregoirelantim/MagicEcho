import '../data/config.dart';
import '../map/game_map.dart';
import '../util/geom.dart';
import 'entities.dart';
import 'player_sim.dart';

/// Collisions against the static map and the temporary ice walls.
class SimCollider implements Collider {
  final GameMap map;
  List<IceWall> walls;

  SimCollider(this.map, this.walls);

  /// Base barriers: while [basesOn], a mover of team [team] cannot enter the
  /// other active bases ([activeBases][i]: base i has a team in the match).
  /// [team] = -2: no barrier (default), -1: every active base (monsters).
  bool basesOn = false;
  List<bool> activeBases = const [];
  int team = -2;

  /// Pushes a circle out of the enemy base platforms (see [team]).
  (double, double) pushOutOfBases(double x, double y, double r, int team) {
    if (!basesOn || team == -2) return (x, y);
    var px = x, py = y;
    for (final b in map.bases) {
      if (b.id == team || b.id >= activeBases.length || !activeBases[b.id]) continue;
      final min = GameConfig.baseRadius + r;
      final dx = px - b.x, dy = py - b.y;
      final d2 = dx * dx + dy * dy;
      if (d2 >= min * min) continue;
      if (d2 < 1e-6) {
        px = b.x + min;
      } else {
        final d = sqrtD(d2);
        px = b.x + dx / d * min;
        py = b.y + dy / d * min;
      }
    }
    return (px, py);
  }

  @override
  (double, double) resolve(double x, double y, double r) {
    var (px, py) = map.pushOut(x, y, r);
    if (basesOn && team != -2 && map.bases.isNotEmpty) {
      final (bx, by) = pushOutOfBases(px, py, r, team);
      if (bx != px || by != py) (px, py) = map.pushOut(bx, by, r);
    }
    if (walls.isEmpty) return (px, py);
    var moved = false;
    for (final w in walls) {
      final wr = w.radius + r;
      if (segPointDist2(w.x1, w.y1, w.x2, w.y2, px, py) > sqr(wr + 2)) continue;
      for (var i = 0; i < w.nodes.length; i += 2) {
        final nx = w.nodes[i], ny = w.nodes[i + 1];
        final dx = px - nx, dy = py - ny;
        final d2 = dx * dx + dy * dy;
        if (d2 >= wr * wr) continue;
        if (d2 < 1e-6) {
          px += wr;
        } else {
          final d = sqrtD(d2);
          px = nx + dx / d * wr;
          py = ny + dy / d * wr;
        }
        moved = true;
      }
    }
    if (moved) (px, py) = map.pushOut(px, py, r);
    return (px, py);
  }

  @override
  bool blocked(double x, double y, double r) =>
      map.circleBlocked(x, y, r) || wallBlocks(x, y, r) || (basesOn && team != -2 && _inEnemyBase(x, y, r));

  bool _inEnemyBase(double x, double y, double r) {
    final (bx, by) = pushOutOfBases(x, y, r, team);
    return bx != x || by != y;
  }

  bool wallBlocks(double x, double y, double r) {
    for (final w in walls) {
      if (segPointDist2(w.x1, w.y1, w.x2, w.y2, x, y) < sqr(w.radius + r)) {
        return true;
      }
    }
    return false;
  }

  /// Wall hit by a point-ish projectile, or null.
  IceWall? wallAt(double x, double y, double r) {
    for (final w in walls) {
      if (segPointDist2(w.x1, w.y1, w.x2, w.y2, x, y) < sqr(w.radius + r)) {
        return w;
      }
    }
    return null;
  }
}
