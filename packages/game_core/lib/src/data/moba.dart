import 'dart:math' as math;

import '../map/game_map.dart';
import 'monsters.dart';

/// 5v5 positions (Wild Rift's roles; network order).
enum MobaPosition {
  solo('Voie du Colosse'),
  jungle('Jungle'),
  mid('Milieu'),
  duo('Voie du Drake'),
  support('Soutien');

  final String label;
  const MobaPosition(this.label);
}

/// 5v5 arena tuning (layout fractions of the map side, timings, structures).
/// Wild Rift's rules and pacing, scaled to Magic Echo's units (heroes walk
/// ~200 u/s, marksmen reach ~330 u: about 0.6 x Wild Rift's).
class MobaConfig {
  static const double mapSize = 9000;

  // ---- layout (fractions of the map side)
  static const double fountainU = 0.05;
  static const double nexusU = 0.11;
  static const double nexusTurretGap = 0.035;
  static const double laneEdge = 0.085;
  static const double laneHalfWidth = 0.026;
  static const double riverHalfWidth = 0.028;
  static const double pathHalfWidth = 0.0135;
  static const double campClearing = 0.026;
  static const double pitRadius = 0.045;
  static const double colossusPit = 0.29;
  static const double wallGrid = 0.024;

  /// Structures along each lane from the team's nexus (fraction of the lane).
  static const List<(TowerKind, double)> towerSteps = [
    (TowerKind.inhibitor, 0.08),
    (TowerKind.inhibTurret, 0.12),
    (TowerKind.inner, 0.22),
    (TowerKind.outer, 0.35),
  ];
  static const double midTowerScale = 1.0;

  // ---- jungle camp types (index into Monsters.camps; append only)
  static const int campBlue = 6;
  static const int campRed = 7;
  static const int campGromp = 8;
  static const int campWolves = 9;
  static const int campRaptors = 10;
  static const int campKrugs = 11;
  static const int campCrab = 12;

  /// [Monster.camp] of minions and structures (not jungle camps).
  static const int minionCamp = -1000;
  static const int structureCamp = -1001;

  // ---- timings (seconds of game time)
  static const double firstWave = 25;
  static const double waveInterval = 25;

  /// Every n-th wave brings a siege minion.
  static const int siegeEvery = 3;
  static const double campFirstSpawn = 60;
  static const double crabFirstSpawn = 150;
  static const double drakeFirstSpawn = 240;
  static const double colossusFirstSpawn = 600;
  static const double inhibitorRespawn = 240;

  static double campRespawn(int type) => switch (type) {
        campBlue || campRed => 150,
        campCrab => 150,
        _ => 105,
      };

  // ---- minions
  static const double waveStartOffset = 160;
  static const double minionGrowthPerMinute = 0.035;
  static const double minionAggro = 420;
  static const double minionShotSpeed = 900;
  static const double minionVision = 420;
  static const double structureVision = 560;
  static const double minionGoldPerMinute = 0.6;

  /// Experience range around a dying minion, and the total share when
  /// several heroes split it (Wild Rift-like: two share more than one).
  static const double xpRange = 840;
  static double xpShare(int n) => n <= 1 ? 1.0 : (n == 2 ? 1.3 : 1.45);

  // ---- structures
  static const double turretShotSpeed = 1100;

  /// Hero damage multipliers on minions and on structures.
  static const double heroToUnit = 1.0;
  static const double heroToStructure = 0.55;

  /// Minion damage on structures.
  static const double minionToStructure = 0.4;

  /// Turret shots on the same hero ramp up by this much each, up to the cap.
  static const double turretRamp = 0.4;
  static const double turretRampMax = 1.2;

  /// Share of a minion's max HP a turret shot takes.
  static double turretMinionShare(MonsterDef d) =>
      d == Monsters.minionSiege ? 0.14 : (d == Monsters.minionSuper ? 0.07 : (d == Monsters.minionCaster ? 0.7 : 0.45));

  static MonsterDef towerDef(TowerKind k) => switch (k) {
        TowerKind.outer => Monsters.turretOuter,
        TowerKind.inner => Monsters.turretInner,
        TowerKind.inhibTurret => Monsters.turretInhib,
        TowerKind.inhibitor => Monsters.inhibitor,
        TowerKind.nexusTurret => Monsters.turretNexus,
        TowerKind.nexus => Monsters.nexus,
      };

  /// Gold to every hero of the team that destroys a structure (on top of
  /// the local gold shared by those nearby).
  static double structureGlobalGold(TowerKind k) => switch (k) {
        TowerKind.outer => 100,
        TowerKind.inner => 100,
        TowerKind.inhibTurret => 75,
        TowerKind.inhibitor => 50,
        _ => 0,
      };

  /// Death timer from the hero's level and the game minute.
  static double deathTime(int level, double minute) {
    final base = 4.0 + level * 2.0;
    return base * (1 + math.max(0.0, minute - 15) * 0.04);
  }
}
