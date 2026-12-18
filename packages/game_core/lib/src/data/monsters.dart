/// Jungle creatures. Small camps are spread over the map and respawn; epic
/// monsters spawn at fixed times in their lair and are worth fighting for.
enum MonsterAttack { melee, ranged }

/// What a monster entry is: a neutral jungle creature, a lane minion or a
/// structure of the 5v5 arena (turret, inhibitor, nexus).
enum MonsterRole { jungle, minion, structure }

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

  final MonsterRole role;

  /// Jungle buff granted to the killer (0 none, 1 blue, 2 red).
  final int buff;

  /// Structures: share of hero damage ignored (fortified walls).
  final double toughness;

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
    this.role = MonsterRole.jungle,
    this.buff = 0,
    this.toughness = 0,
  });

  int get index => Monsters.all.indexOf(this);
  bool get isMinion => role == MonsterRole.minion;
  bool get isStructure => role == MonsterRole.structure;
  bool get attacks => damage > 0;
}

class Monsters {
  static const wolf = MonsterDef(
      id: 'wolf',
      name: 'Loup des brumes',
      hp: 360,
      damage: 26,
      range: 58,
      attackCooldown: 1.0,
      speed: 190,
      radius: 36,
      xp: 48,
      gold: 21,
      orbs: 1);
  static const alpha = MonsterDef(
      id: 'alpha',
      name: 'Alpha des brumes',
      hp: 760,
      damage: 44,
      range: 66,
      attackCooldown: 1.2,
      speed: 190,
      radius: 46,
      xp: 105,
      gold: 46,
      orbs: 2,
      lootTier: 1);
  static const golem = MonsterDef(
      id: 'golem',
      name: 'Golem de ruines',
      hp: 1350,
      damage: 72,
      range: 74,
      attackCooldown: 1.8,
      speed: 130,
      radius: 56,
      xp: 165,
      gold: 69,
      orbs: 3,
      lootTier: 1);
  static const wisp = MonsterDef(
      id: 'wisp',
      name: 'Feu follet',
      hp: 300,
      damage: 30,
      range: 360,
      attackCooldown: 1.6,
      speed: 162,
      radius: 32,
      attack: MonsterAttack.ranged,
      xp: 45,
      gold: 18,
      orbs: 1);
  static const colossus = MonsterDef(
      id: 'colossus',
      name: 'Colosse ancien',
      hp: 9000,
      damage: 110,
      range: 110,
      attackCooldown: 2.0,
      speed: 122,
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
      name: "Drake d'ombre",
      hp: 7600,
      damage: 80,
      range: 380,
      attackCooldown: 1.7,
      speed: 138,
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

  // ---------------------------------------------------------- 5v5 arena
  // (stats in Magic Echo units: hero HP ~1.5 x Wild Rift's, ranges ~0.6 x)

  static const minionMelee = MonsterDef(
      id: 'minion_melee', name: 'Sbire de mêlée', hp: 720, damage: 18, range: 55, attackCooldown: 1.25,
      speed: 192, radius: 22, xp: 62, gold: 21, orbs: 0, role: MonsterRole.minion);
  static const minionCaster = MonsterDef(
      id: 'minion_caster', name: 'Sbire lanceur', hp: 450, damage: 28, range: 300, attackCooldown: 1.6,
      speed: 192, radius: 20, attack: MonsterAttack.ranged, xp: 31, gold: 15, orbs: 0, role: MonsterRole.minion);
  static const minionSiege = MonsterDef(
      id: 'minion_siege', name: 'Sbire de siège', hp: 1350, damage: 60, range: 330, attackCooldown: 2.0,
      speed: 192, radius: 30, attack: MonsterAttack.ranged, xp: 94, gold: 55, orbs: 0, role: MonsterRole.minion);
  static const minionSuper = MonsterDef(
      id: 'minion_super', name: 'Super-sbire', hp: 2500, damage: 120, range: 75, attackCooldown: 0.85,
      speed: 192, radius: 34, xp: 97, gold: 40, orbs: 0, role: MonsterRole.minion);
  static const turretOuter = MonsterDef(
      id: 'turret_outer', name: 'Tour extérieure', hp: 5000, damage: 260, range: 450, attackCooldown: 1.0,
      speed: 0, radius: 70, attack: MonsterAttack.ranged, xp: 0, gold: 250, orbs: 0, role: MonsterRole.structure);
  static const turretInner = MonsterDef(
      id: 'turret_inner', name: 'Tour intérieure', hp: 5200, damage: 290, range: 450, attackCooldown: 1.0,
      speed: 0, radius: 70, attack: MonsterAttack.ranged, xp: 0, gold: 225, orbs: 0, role: MonsterRole.structure);
  static const turretInhib = MonsterDef(
      id: 'turret_inhib', name: 'Tour d\'inhibiteur', hp: 5500, damage: 320, range: 450, attackCooldown: 1.0,
      speed: 0, radius: 70, attack: MonsterAttack.ranged, xp: 0, gold: 200, orbs: 0, role: MonsterRole.structure);
  static const inhibitor = MonsterDef(
      id: 'inhibitor', name: 'Inhibiteur', hp: 4000, damage: 0, range: 0, attackCooldown: 1,
      speed: 0, radius: 72, xp: 0, gold: 50, orbs: 0, role: MonsterRole.structure);
  static const turretNexus = MonsterDef(
      id: 'turret_nexus', name: 'Tour du nexus', hp: 5000, damage: 320, range: 450, attackCooldown: 1.0,
      speed: 0, radius: 70, attack: MonsterAttack.ranged, xp: 0, gold: 50, orbs: 0, role: MonsterRole.structure);
  static const nexus = MonsterDef(
      id: 'nexus', name: 'Nexus', hp: 5500, damage: 0, range: 0, attackCooldown: 1,
      speed: 0, radius: 110, xp: 0, gold: 0, orbs: 0, role: MonsterRole.structure);
  static const tideSpirit = MonsterDef(
      id: 'tide_spirit', name: 'Esprit des marées', hp: 2100, damage: 42, range: 300, attackCooldown: 1.4,
      speed: 150, radius: 46, attack: MonsterAttack.ranged, xp: 140, gold: 80, orbs: 0, buff: 1);
  static const emberBeast = MonsterDef(
      id: 'ember_beast', name: 'Bête de braise', hp: 2100, damage: 52, range: 70, attackCooldown: 1.2,
      speed: 150, radius: 46, xp: 140, gold: 80, orbs: 0, buff: 2);
  static const marshToad = MonsterDef(
      id: 'marsh_toad', name: 'Crapaud des marais', hp: 1700, damage: 46, range: 280, attackCooldown: 1.5,
      speed: 140, radius: 44, attack: MonsterAttack.ranged, xp: 120, gold: 70, orbs: 0);
  static const stilt = MonsterDef(
      id: 'stilt', name: 'Échassier', hp: 800, damage: 30, range: 60, attackCooldown: 1.0,
      speed: 200, radius: 30, xp: 36, gold: 16, orbs: 0);
  static const stiltMother = MonsterDef(
      id: 'stilt_mother', name: 'Mère échassière', hp: 1300, damage: 40, range: 66, attackCooldown: 1.1,
      speed: 200, radius: 40, xp: 70, gold: 36, orbs: 0);
  static const shardling = MonsterDef(
      id: 'shardling', name: 'Éclat de golem', hp: 900, damage: 34, range: 60, attackCooldown: 1.3,
      speed: 140, radius: 32, xp: 40, gold: 20, orbs: 0);
  static const fordShell = MonsterDef(
      id: 'ford_shell', name: 'Carapace des gués', hp: 1500, damage: 0, range: 0, attackCooldown: 1,
      speed: 170, radius: 40, xp: 110, gold: 70, orbs: 0);

  /// Network order: append only.
  static const List<MonsterDef> all = [
    wolf, alpha, golem, wisp, colossus, wyrm, //
    minionMelee, minionCaster, minionSiege, minionSuper,
    turretOuter, turretInner, turretInhib, inhibitor, turretNexus, nexus,
    tideSpirit, emberBeast, marshToad, stilt, stiltMother, shardling, fordShell,
  ];
  static MonsterDef byIndex(int i) => all[i.clamp(0, all.length - 1)];

  /// Camp compositions (index = [CampSpot.type]; append only). 3 and 4 are
  /// the small camps of the outer ring, 5 the guardians of the inner ring.
  static const List<List<MonsterDef>> camps = [
    [alpha, wolf, wolf],
    [golem],
    [wisp, wisp, wisp],
    [wolf, wolf],
    [wisp, wisp],
    [golem, alpha],
    // 5v5 arena (see MobaConfig.camp*): blue, red, toad, wolves, stilts,
    // golems, river shell.
    [tideSpirit],
    [emberBeast],
    [marshToad],
    [alpha, wolf, wolf],
    [stiltMother, stilt, stilt, stilt],
    [golem, shardling],
    [fordShell],
  ];
  static const List<String> campNames = [
    'Meute des brumes',
    'Golem de ruines',
    'Feux follets',
    'Louveteaux',
    'Lueurs',
    'Gardiens des ruines',
    'Esprit des marées',
    'Bête de braise',
    'Crapaud des marais',
    'Meute des brumes',
    'Nichée d\'échassiers',
    'Golems de ruines',
    'Carapace des gués',
  ];

  /// Jungle ring of a camp: 0 outer (weak, near the bases), 1 middle, 2 inner
  /// (strong, near the drake). [baseRing] = distance of the bases from the
  /// centre.
  static int ringOf(double distToCentre, double baseRing) {
    final f = distToCentre / baseRing;
    return f > 0.66 ? 0 : (f > 0.43 ? 1 : 2);
  }

  /// Per ring: HP/damage multiplier, reward multiplier, respawn seconds.
  static const List<double> ringStats = [0.8, 1.2, 1.7];
  static const List<double> ringRewards = [0.9, 1.35, 2.1];
  static const List<double> ringRespawn = [50, 70, 90];
  static const List<String> ringNames = ['Lisière', 'Sous-bois', 'Cœur'];

  /// Home camp behind each spawn (server side; sent as a type-0 camp).
  static const List<MonsterDef> homeCamp = [wolf, wolf];

  /// Epic lair types: 0 colossus, 1 wyrm.
  static const List<MonsterDef> epics = [colossus, wyrm];

  /// Team buff granted by each epic (the drake's depends on its tier, see
  /// [drakeBuffNames]).
  static const List<String> epicBuffNames = ['Force du Colosse', 'Bénédiction du drake'];
  static const List<String> epicBuffDescriptions = [
    '+12 % de dégâts et -10 % de dégâts subis.',
    'Bonus d\'équipe selon le drake (voir ci-dessous).',
  ];

  /// Drake tiers (spawns at 4:00, 7:30, 10:30): name and team bonus.
  static const List<String> drakeNames = ['Drake des brumes', 'Drake ancien', 'Drake primordial'];
  static const List<String> drakeBuffNames = ['Souffle du drake', 'Fureur du drake', 'Âme du drake'];
  static const List<String> drakeBuffDescriptions = [
    '+6 % de dégâts, jusqu\'à la fin de la partie.',
    '+10 % de dégâts et +5 % de vitesse, jusqu\'à la fin de la partie.',
    '+15 % de dégâts, +8 % de vitesse et 0,5 % PV max/s, jusqu\'à la fin de la partie.',
  ];
  static String drakeName(int tier) => drakeNames[(tier - 1).clamp(0, 2)];
  static String drakeBuff(int tier) => drakeBuffNames[(tier - 1).clamp(0, 2)];
}

/// Character levels: experience from monsters, eliminations and time.
class Levels {
  /// 11 levels = 11 skill points: 3 spells x 3 ranks + ultimate x 2.
  static const int max = 11;

  /// Total experience required to reach level (index + 1).
  static const List<double> thresholds = [
    0, 110, 250, 420, 630, 880, 1180, 1550, 2050, 2800, 3800,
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
  static const double hpPerLevel = 0.04;
  static const double damagePerLevel = 0.06;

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
