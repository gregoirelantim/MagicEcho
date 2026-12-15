/// Jungle creatures. Small camps are spread over the map and respawn; epic
/// monsters spawn at fixed times in their lair and are worth fighting for.
enum MonsterAttack { melee, ranged }

class MonsterDef {
  final String id;
  final String name;
  final double hp;
  final double damage;
  final double range;
  final double attackCooldown;
  final double speed;
  final double radius;
  final MonsterAttack attack;

  /// Experience for the killer (shared with nearby allies).
  final double xp;

  /// Gold to the killer (before the camp tier multiplier).
  final double gold;

  /// Orbs dropped on death.
  final int orbs;

  /// 0: potion / common items by chance, 1: one guaranteed item, 2: epic loot.
  final int lootTier;
  final bool epic;

  /// Epic special: ground slam (radius) or breath cone (range), every
  /// [specialCooldown] seconds, telegraphed for [specialWindup] seconds.
  final double specialRadius;
  final double specialDamage;
  final double specialCooldown;
  final double specialWindup;

  const MonsterDef({
    required this.id,
    required this.name,
    required this.hp,
    required this.damage,
    required this.range,
    required this.attackCooldown,
    required this.speed,
    required this.radius,
    this.attack = MonsterAttack.melee,
    required this.xp,
    required this.orbs,
    this.gold = 0,
    this.lootTier = 0,
    this.epic = false,
    this.specialRadius = 0,
    this.specialDamage = 0,
    this.specialCooldown = 0,
    this.specialWindup = 0,
  });

  int get index => Monsters.all.indexOf(this);
}

class Monsters {
  static const wolf = MonsterDef(
      id: 'wolf',
      name: 'Loup des brumes',
      hp: 360,
      damage: 26,
      range: 58,
      attackCooldown: 1.0,
      speed: 235,
      radius: 36,
      xp: 48,
      gold: 18,
      orbs: 1);
  static const alpha = MonsterDef(
      id: 'alpha',
      name: 'Alpha des brumes',
      hp: 760,
      damage: 44,
      range: 66,
      attackCooldown: 1.2,
      speed: 235,
      radius: 46,
      xp: 105,
      gold: 40,
      orbs: 2,
      lootTier: 1);
  static const golem = MonsterDef(
      id: 'golem',
      name: 'Golem de ruines',
      hp: 1350,
      damage: 72,
      range: 74,
      attackCooldown: 1.8,
      speed: 160,
      radius: 56,
      xp: 165,
      gold: 60,
      orbs: 3,
      lootTier: 1);
  static const wisp = MonsterDef(
      id: 'wisp',
      name: 'Feu follet',
      hp: 300,
      damage: 30,
      range: 360,
      attackCooldown: 1.6,
      speed: 200,
      radius: 32,
      attack: MonsterAttack.ranged,
      xp: 45,
      gold: 16,
      orbs: 1);
  static const colossus = MonsterDef(
      id: 'colossus',
      name: 'Colosse ancien',
      hp: 9000,
      damage: 110,
      range: 110,
      attackCooldown: 2.0,
      speed: 150,
      radius: 82,
      xp: 600,
      gold: 300,
      orbs: 10,
      lootTier: 2,
      epic: true,
      specialRadius: 250,
      specialDamage: 260,
      specialCooldown: 7,
      specialWindup: 1.3);
  static const wyrm = MonsterDef(
      id: 'wyrm',
      name: "Wyrm d'ombre",
      hp: 7600,
      damage: 80,
      range: 380,
      attackCooldown: 1.7,
      speed: 170,
      radius: 76,
      attack: MonsterAttack.ranged,
      xp: 600,
      gold: 300,
      orbs: 10,
      lootTier: 2,
      epic: true,
      specialRadius: 460,
      specialDamage: 230,
      specialCooldown: 6,
      specialWindup: 1.1);

  /// Network order: append only.
  static const List<MonsterDef> all = [wolf, alpha, golem, wisp, colossus, wyrm];
  static MonsterDef byIndex(int i) => all[i.clamp(0, all.length - 1)];

  /// Camp compositions (index = [CampSpot.type]).
  static const List<List<MonsterDef>> camps = [
    [alpha, wolf, wolf],
    [golem],
    [wisp, wisp, wisp],
  ];
  static const List<String> campNames = ['Meute des brumes', 'Golem de ruines', 'Feux follets'];

  /// Home camp behind each spawn (server side; sent as a type-0 camp).
  static const List<MonsterDef> homeCamp = [wolf, wolf];

  /// Epic lair types: 0 colossus, 1 wyrm.
  static const List<MonsterDef> epics = [colossus, wyrm];

  /// Team buff granted by each epic.
  static const List<String> epicBuffNames = ['Force du Colosse', "Œil du Wyrm"];
  static const List<String> epicBuffDescriptions = [
    '+12 % de dégâts et -10 % de dégâts subis.',
    '+30 % de vision et +15 % de vitesse.',
  ];
}

/// Character levels: experience from monsters, eliminations and time.
class Levels {
  /// 11 levels = 11 skill points: 3 spells x 3 ranks + ultimate x 2.
  static const int max = 11;

  /// Total experience required to reach level (index + 1).
  static const List<double> thresholds = [
    0, 100, 230, 390, 580, 800, 1060, 1360, 1800, 2350, 3000,
  ];

  static int levelFor(double xp) {
    var l = 1;
    while (l < max && xp >= thresholds[l]) {
      l++;
    }
    return l;
  }

  /// Progress inside the current level, 0..1.
  static double progress(double xp, int level) {
    if (level >= max) return 1;
    final a = thresholds[level - 1], b = thresholds[level];
    return ((xp - a) / (b - a)).clamp(0.0, 1.0);
  }

  /// Max HP and damage gained per level above 1.
  static const double hpPerLevel = 0.05;
  static const double damagePerLevel = 0.065;

  /// Against monsters, levels add only this much damage.
  static const double monsterDamagePerLevel = 0.05;

  /// Damage from heroes reduced per level above 1 (armor-like).
  static const double resistPerLevel = 0.01;

  /// Spell ranks and ultimate ranks (0 = not learned yet).
  static const int maxSpellRank = 3;
  static const int maxUltRank = 2;

  /// The same ability can be ranked at most this many times in a row.
  static const int maxStreak = 2;

  /// Minimum level to reach [rank] of the ultimate.
  static int ultRankLevel(int rank) => rank <= 1 ? 3 : 7;

  /// The three spells start learned (rank 1): free ranks at level 1.
  static const int startRanks = 3;

  /// Per rank above 1.
  static const double spellDamagePerRank = 0.2;
  static const double spellCooldownPerRank = 0.1;
  static const double ultDamagePerRank = 0.35;
  static const double ultCooldownPerRank = 15;
}
