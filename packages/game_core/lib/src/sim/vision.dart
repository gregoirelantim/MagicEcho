import '../data/config.dart';
import '../util/geom.dart';
import '../map/game_map.dart';
import 'entities.dart';

/// Who sees what. The server only sends what the recipient's team sees.
class Vision {
  /// Does any member of [viewers] (same team) see [target]?
  /// Up close (< this), you always see through/around an obstacle edge.
  static const double sightNear = 110;

  /// [map] enables line of sight (walls, rocks and pillars block vision).
  static bool teamSees(List<Player> viewers, int team, Player target, [GameMap? map]) {
    if (target.team == team) return true;
    if (!target.alive) return false;
    if ((target.teamReveal[team] ?? 0) > 0) return true;
    for (final v in viewers) {
      if (!v.alive) continue;
      if (_sees(v, target, map)) return true;
    }
    return false;
  }

  static bool _sees(Player v, Player t, GameMap? m) {
    final d = dist(v.x, v.y, t.x, t.y);
    if (d > v.visionRadius + t.radius) return false;
    if (t.stealthed) return d < GameConfig.stealthRevealDistance;
    // Hidden in an allied smoke cloud: only seen from inside it, or up close.
    if (t.smokeTeam == t.team && v.smokeTeam != t.team && t.revealTimer <= 0) {
      return d < GameConfig.bushRevealDistance;
    }
    if (t.bushPatch >= 0 && t.revealTimer <= 0) {
      if (!(v.bushPatch == t.bushPatch || d < GameConfig.bushRevealDistance)) return false;
    }
    if (m != null && d > sightNear && m.sightBlocked(v.x, v.y, t.x, t.y)) return false;
    return true;
  }

  /// Is a point (with a margin) inside the vision of one of [viewers]?
  static bool pointVisible(List<Player> viewers, double x, double y,
      [double margin = 0]) {
    for (final v in viewers) {
      if (!v.alive) continue;
      if (dist2(v.x, v.y, x, y) <= sqr(v.visionRadius + margin)) return true;
    }
    return false;
  }

  static bool segmentVisible(List<Player> viewers, double x1, double y1,
      double x2, double y2, double margin) {
    for (final v in viewers) {
      if (!v.alive) continue;
      if (segPointDist2(x1, y1, x2, y2, v.x, v.y) <=
          sqr(v.visionRadius + margin)) {
        return true;
      }
    }
    return false;
  }
}
