import 'dart:math' as math;

import '../map/game_map.dart';
import 'monsters.dart';
import 'spells.dart';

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

/// 5v5 arena tuning: Wild Rift's rules, timings and ratios (patch 7.3),
/// converted to Magic Echo's units.
///
/// - Distances: x 0.6 (heroes walk ~200 u/s, Wild Rift ~345).
/// - Health and damage: x [k] (our heroes have ~1.6 x Wild Rift's HP and
///   basic attack damage).
/// - Gold: x [goldScale] (a finished item costs ~540 here, ~2900 there).
class MobaConfig {
  /// Surrender votes open at 12:00 (Wild Rift).
  static const double surrenderFrom = 720;

  /// Second summoner spell by position when none was picked (the jungler
  /// always has Smite; everyone has Flash).
  static SpellDef defaultSummoner(int position) => switch (position) {
        1 => Spells.smite,
        3 => Spells.healSpell,
        4 => Spells.exhaust,
        _ => Spells.ignite,
      };

  /// The summoner spell a seat at [position] gets from its pick [spell].
  static int summonerFor(int position, int spell) {
    if (position == MobaPosition.jungle.index) return Spells.smite.index;
    final ok = spell >= 0 && spell != Spells.smite.index && Spells.summoners.any((s) => s.index == spell);
    return ok ? spell : defaultSummoner(position).index;
  }

  static const double mapSize = 9000;

  /// Health / damage scale from Wild Rift numbers to ours.
  static const double k = 1.6;

  /// Gold scale from Wild Rift numbers to ours.
  static const double goldScale = 0.18;

  /// Distance scale from Wild Rift numbers to ours.
  static const double distScale = 0.6;

  // ---- layout (fractions of the map side)
  // Wild Rift base: a quarter disc in the corner, the fountain right at the
  // map corner and the nexus at the middle of the base (its centroid), the
  // three base turrets just outside the rim.
  static const double fountainU = 0.028;
  static const double nexusU = 0.11;
  static const double baseU = 0.262;
  static const double laneEdge = 0.085;
  // Wild Rift proportions (x0.6): lanes ~650 wide, river ~580, jungle
  // paths ~290.
  static const double laneHalfWidth = 0.036;
  static const double riverHalfWidth = 0.032;
  static const double pathHalfWidth = 0.016;
  static const double campClearing = 0.03;
  static const double pitRadius = 0.045;
  static const double colossusPit = 0.29;
  static const double wallGrid = 0.024;

  /// Turrets along each lane from the team's nexus (fraction of the lane).
  /// Wild Rift: 3 per lane (outer, inner, base), no inhibitor buildings and
  /// no nexus turrets (the nexus shoots).
  static const List<(TowerKind, double)> towerSteps = [
    (TowerKind.inhibTurret, 0.11),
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
  /// First wave leaves the nexus (they meet ~0:38).
  static const double firstWave = 20;

  /// 30 s between waves, 25 s from 4:00 to 10:00.
  static double waveInterval(double t) => t >= 240 && t < 600 ? 25 : 30;

  /// Every 3rd wave brings a cannon; from 11:15 it is a siege minion
  /// (two of them every other wave after 12:15).
  static const int siegeEvery = 3;
  static const double siegeTime = 675;
  static const double doubleSiegeTime = 735;

  static const double campFirstSpawn = 20;
  static const double crabFirstSpawn = 90;
  static const double drakeFirstSpawn = 360;
  static const double colossusFirstSpawn = 660;

  /// Base turrets come back (unable to shoot) after 4 / 5 / 6 min.
  static double baseTurretRespawn(double t) => t < 780 ? 240 : (t < 1080 ? 300 : 360);

  static double campRespawn(int type) => switch (type) {
        campBlue || campRed => 150,
        campCrab => 150,
        _ => 105,
      };

  // ---- economy (Wild Rift: 500 start, 3 g/s from 0:20)
  static const double startGold = 500 * goldScale;
  static const double passiveGold = 3 * goldScale;
  static const double passiveGoldStart = 20;
  static const double firstBloodGold = 150 * goldScale;

  /// Kill gold by the victim's kill streak (0, 1, 2 ... kills without dying)
  /// and by its death streak (dies again and again: worth less).
  static const List<double> killGoldStreak = [300, 350, 475, 600, 725, 850, 975, 1100, 1200];
  static const List<double> killGoldDeaths = [300, 300, 250, 200, 150, 125, 100];
  static double killGold(int streak, int deaths) =>
      (deaths > 0
          ? killGoldDeaths[deaths.clamp(0, killGoldDeaths.length - 1)]
          : killGoldStreak[streak.clamp(0, killGoldStreak.length - 1)]) *
      goldScale;

  /// Assisters share half the kill value (35 % for a lone assister).
  static double assistPool(int assisters) => assisters <= 1 ? 0.35 : 0.5;

  /// Kill experience by the victim's level (Wild Rift takedown brackets,
  /// in our minion experience units: cannon 1800 -> [Monsters.minionSiege]).
  static double killXp(int victimLevel) {
    const brackets = [1300.0, 1800, 2300, 2800, 3550];
    final b = brackets[((victimLevel - 1) ~/ 3).clamp(0, 4)];
    return b / 1800 * Monsters.minionSiege.xp;
  }

  /// Allies near a minion that someone else killed get this share of its
  /// gold (Wild Rift pays a little for being there).
  static const double nearbyMinionGold = 0.45;

  // ---- minions
  static const double waveStartOffset = 160;

  /// Health / damage growth per minute (Wild Rift upgrades every 90 s).
  static const double minionGrowthPerMinute = 0.04;

  /// Minion move speed boost from 5:30: +15 every 150 s, 6 times.
  static double minionSpeedBonus(double t) => t < 330 ? 0 : 15.0 * math.min(6, 1 + ((t - 330) ~/ 150));

  /// Minions deal 60 % damage to heroes.
  static const double minionToHero = 0.6;
  static const double minionAggro = 420;
  static const double minionShotSpeed = 900;
  static const double minionVision = 420;
  static const double structureVision = 560;

  /// Experience range around a dying minion (Wild Rift 1000), and the total
  /// share when several heroes split it (two share more than one).
  static const double xpRange = 1000 * distScale;
  static double xpShare(int n) => n <= 1 ? 1.0 : (n == 2 ? 1.3 : 1.45);

  // ---- structures
  static const double turretShotSpeed = 1100;

  /// Turret range (Wild Rift 750).
  static const double turretRange = 750 * distScale;

  /// Turret armor (60) as a damage multiplier for heroes and minions; the
  /// outer turrets lose it from 5:00 (15 every 30 s, 4 times).
  static double turretArmor(TowerKind kind, double t) {
    var a = 60.0;
    if (kind == TowerKind.outer && t >= 300) a = math.max(0, 60 - 15.0 * (1 + (t - 300) ~/ 30));
    return a;
  }

  static double armorMul(double armor) => 100 / (100 + armor);

  /// Turrets take +20 % from melee heroes.
  static const double meleeVsTurret = 1.2;

  /// Without enemy minions in range a turret takes 75 % less (nexus 80 %).
  static const double backdoor = 0.25;
  static const double backdoorNexus = 0.2;

  /// Cannon / siege minions deal a fixed 84 % to structures.
  static const double siegeToStructure = 0.84;

  /// Turret damage: 200, +5 every 30 s from 7:30 up to +130 (19:00).
  static double turretDamage(double t) =>
      (200 + (t < 450 ? 0 : math.min(130.0, 5.0 * (1 + (t - 450) ~/ 30)))) * k;

  /// Shots on the same hero: 100 / 150 / 210 / 270 %.
  static const List<double> turretRamp = [1.0, 1.5, 2.1, 2.7];
  static const double turretRampKeep = 3.5;

  /// 0.83 shots/s, +20 % against heroes.
  static const double turretCooldown = 1 / 0.83;
  static const double turretCooldownHero = 1 / (0.83 * 1.2);

  /// Nexus: shoots like a fast turret, damage grows until 18:30.
  static double nexusDamage(double t) => (180 + 100 * math.min(1.0, t / 1110)) * k;
  static const double nexusCooldown = 0.6;

  /// The nexus carries a shield of its max HP that fades from 11:00 over 4 min.
  static double nexusShield(double t) => (1 - ((t - 660) / 240)).clamp(0.0, 1.0);

  /// Plates: one falls at each of these HP fractions; local gold each.
  static const List<double> plateAt = [0.9, 0.75, 0.55, 0.3];
  static double plateGold(TowerKind kind, double t) {
    if (kind != TowerKind.outer) return 120 * goldScale;
    final decay = t < 300 ? 0 : math.min(4, 1 + (t - 300) ~/ 30);
    return (140 - 10.0 * decay) * goldScale;
  }

  /// A falling plate: +20 armor for 10 s, +5 per enemy hero nearby.
  static const double plateArmor = 20;
  static const double plateArmorPerHero = 5;
  static const double plateArmorTime = 10;
  static const double plateHeroRange = 850 * distScale;

  /// Gold for every hero of the team that destroys a turret, and the first
  /// turret of the game's bonus (shared by those nearby).
  static double turretGlobalGold(TowerKind k) => (k == TowerKind.outer ? 50 : 25) * goldScale;
  static const double firstTurretGold = 150 * goldScale;

  /// From 25:00 the outermost turret of each lane burns: -25 armor and 3 %
  /// max HP every 3 s (base turrets stop at 25 %).
  static const double burnStart = 1500;
  static const double burnInterval = 3;
  static const double burnShare = 0.03;
  static const double burnArmor = 25;

  /// Turret shots on minions: share of the minion's max HP.
  static double turretMinionShare(MonsterDef d) => d == Monsters.minionSiege
      ? 0.14
      : (d == Monsters.minionSuper || d == Monsters.allyRam ? 0.07 : (d == Monsters.minionCaster ? 0.7 : 0.45));

  /// Colossus blessing: minions near a blessed hero hit harder (melee,
  /// caster, siege) and take less (from heroes: 55 % less at 11:00 up to
  /// 75 % at 25:00, siege 35 %; from minions; from turrets).
  static double empoweredDamage(MonsterDef d) =>
      d == Monsters.minionSiege ? 3.0 : (d == Monsters.minionCaster ? 2.2 : 1.8);
  static double empoweredFromHeroes(MonsterDef d, double t) =>
      d == Monsters.minionSiege ? 0.65 : 1 - (0.55 + 0.2 * ((t - 660) / 840).clamp(0.0, 1.0));
  static double empoweredFromMinions(MonsterDef d) => d == Monsters.minionMelee ? 0.1 : 0.75;
  static const double empoweredFromTurrets = 0.7;

  static MonsterDef towerDef(TowerKind k) => switch (k) {
        TowerKind.outer => Monsters.turretOuter,
        TowerKind.inner => Monsters.turretInner,
        TowerKind.inhibTurret => Monsters.turretInhib,
        TowerKind.inhibitor => Monsters.inhibitor,
        TowerKind.nexusTurret => Monsters.turretNexus,
        TowerKind.nexus => Monsters.nexus,
      };

  /// Death timer by level (Wild Rift 4.2 bands: 4-15 s before 3:00 ...
  /// 46-52 s at 15-17 min), a little longer after 17:00, capped at 55 s.
  static const List<double> deathByLevel = [4, 7, 11, 15, 17.5, 20, 22, 24, 27, 30, 33, 37, 41, 45, 49];
  static double deathTime(int level, double minute) {
    final base = deathByLevel[(level - 1).clamp(0, deathByLevel.length - 1)];
    return math.min(55.0, base * (1 + math.max(0.0, minute - 17) * 0.02));
  }

  /// Recall channel (Wild Rift ~6 s) and the shop: only at the fountain.
  static const double recallTime = 6;
}
