import 'moba.dart';
import 'spells.dart';

/// Hero classes (champion select filter tabs), in tab order.
enum HeroClass {
  fighter('Combattant'),
  tank('Tank'),
  mage('Mage'),
  assassin('Assassin'),
  marksman('Tireur'),
  support('Soutien');

  final String label;
  const HeroClass(this.label);
}

/// Unique passive mechanic of a hero.
enum PassiveKind {
  /// Hits stack Brûlure (damage over time); at max stacks the target ignites.
  burn,

  /// Hits stack Givre (slow per stack); at max stacks the target freezes.
  chill,

  /// Regenerates and moves faster while hidden in a bush.
  sap,

  /// Bonus damage against low-health targets.
  execute,

  /// Builds runes by hitting / being hit; at max the next basic is empowered.
  runes,

  /// Bonus damage on long-distance hits.
  longshot,

  /// Out of combat and without casting for a while: invisible. The first
  /// attack out of it deals bonus damage and slows.
  camouflage,

  // ---- appended (index order is used by the client): new heroes

  /// Hakon: trophies from monster and hero kills (permanent damage and HP,
  /// stored in [Player.runes]); monsters trigger his traps.
  trophies,

  /// Morga: basics deal bonus damage to controlled / displaced targets.
  jailer,

  /// Rikko: basic bolts bounce off walls and hit harder after a bounce.
  ricochet,

  /// Vhar: damage and life steal grow with missing HP.
  bloodrage,

  /// Nyx: basic hits on heroes shorten her other spells' cooldowns.
  voidEcho,

  // ---- appended: 5v5 roster (Dombart, Zekka, Lioba, Sumi)

  /// Dombart: hits on heroes stack Résonance (kept in [Player.runes]):
  /// damage per stack, and his basics heal him per stack.
  resonance,

  /// Zekka: monster kills and takedowns heal her and bring her dashes back.
  predator,

  /// Lioba: her basic hits on heroes heal the most wounded ally nearby.
  kindle,

  /// Sumi: spells stain heroes with ink; her basic attack bursts the stain.
  inkStain,
}

class PassiveDef {
  final PassiveKind kind;
  final String name;
  final String description;

  /// Parameters, meaning depends on [kind] (see the World implementation).
  final double a;
  final double b;
  final double c;

  const PassiveDef({
    required this.kind,
    required this.name,
    required this.description,
    this.a = 0,
    this.b = 0,
    this.c = 0,
  });

  static const int maxStacks = 3;
}

/// Character definition. Everything here is data: add heroes by adding
/// entries to [Heroes.all] (append only: the index is used on the network).
class HeroDef {
  final String id;
  final String name;
  final String title;
  final String role;
  final String description;

  final double maxHp;
  final double speed;
  final double vision;
  final double radius;

  final PassiveDef passive;
  final SpellDef basic;
  final SpellDef spell1;
  final SpellDef spell2;
  final SpellDef spell3;
  final SpellDef ultimate;

  /// Basic attack while transformed (heroes with a transform ultimate).
  final SpellDef? formBasic;

  /// Colours (ARGB) used by the client renderer.
  final int primaryColor;
  final int secondaryColor;
  final int accentColor;
  final int glowColor;

  /// Preferred fighting distance, used by bots.
  final double preferredRange;

  /// Damage dealt to jungle monsters (Wild Rift style: heroes that clear
  /// camps too fast deal less to monsters only, never to heroes).
  final double monsterDamage;

  /// Bonus attack speed per level (Wild Rift growth: marksmen the most).
  final double attackSpeedPerLevel;

  /// Main damage type of the spells (adaptive force follows it).
  final DamageType damageType;

  /// Armor and magic resist at level 1, and gained per level.
  final double armor, mr, armorPerLevel, mrPerLevel;

  /// Difficulty 1..3 (shown in hero select).
  final int difficulty;

  /// Mana pool and regeneration per second (doubled out of combat).
  final double maxMana;
  final double manaRegen;

  /// Permanent damage reduction (tanks).
  final double damageReduction;

  /// Critical strike chance of basic attacks.
  final double critChance;

  /// One or two classes (champion select tabs).
  final List<HeroClass> classes;

  /// Recommended 5v5 positions, best first.
  final List<MobaPosition> positions;

  const HeroDef({
    required this.id,
    required this.name,
    required this.title,
    required this.role,
    this.monsterDamage = 1.0,
    this.attackSpeedPerLevel = 0.02,
    required this.damageType,
    this.armor = 26,
    this.mr = 28,
    this.armorPerLevel = 2.5,
    this.mrPerLevel = 1.2,
    required this.description,
    required this.maxHp,
    required this.speed,
    required this.vision,
    this.radius = 26,
    required this.passive,
    required this.basic,
    required this.spell1,
    required this.spell2,
    required this.spell3,
    required this.ultimate,
    this.formBasic,
    required this.primaryColor,
    required this.secondaryColor,
    required this.accentColor,
    required this.glowColor,
    required this.preferredRange,
    this.difficulty = 1,
    this.maxMana = 100,
    this.manaRegen = 3.9,
    this.damageReduction = 0,
    this.critChance = 0,
    required this.classes,
    required this.positions,
  });

  bool hasClass(HeroClass c) => classes.contains(c);
  bool fits(MobaPosition p) => positions.contains(p);

  /// Spells by cast slot: 0 basic, 1-2 spells, 3 ultimate, 4 (echo, unused
  /// here), 5 third spell.
  List<SpellDef> get spells => [basic, spell1, spell2, ultimate, ultimate, spell3];

  /// The four abilities in button order (spells 1-3 then the ultimate).
  List<SpellDef> get kit => [spell1, spell2, spell3, ultimate];

  int get index => Heroes.all.indexOf(this);
}

class Heroes {
  static const pyra = HeroDef(
    id: 'pyra',
    classes: [HeroClass.mage],
    positions: [MobaPosition.mid, MobaPosition.support],
    name: 'Pyra',
    title: 'Mage de feu',
    attackSpeedPerLevel: 0.015,
    damageType: DamageType.magic,
    armor: 22,
    mr: 28,
    armorPerLevel: 2.4,
    mrPerLevel: 1.0,
    role: 'Dégâts de zone',
    description:
        'Enchaîne ses sorts pour cumuler la Brûlure et faire exploser ses cibles.',
    maxHp: 980,
    speed: 190,
    vision: 430,
    passive: PassiveDef(
      kind: PassiveKind.burn,
      name: 'Embrasement',
      description:
          'Chaque sort touché ajoute une Brûlure (dégâts sur la durée). À 3 Brûlures, la cible s\'embrase et explose.',
      a: 14, // damage per second per stack
      b: 4, // stack duration
      c: 110, // ignite damage
    ),
    basic: Spells.fireball,
    spell1: Spells.flameDash,
    spell2: Spells.nova,
    spell3: Spells.emberOrb,
    ultimate: Spells.meteorRain,
    primaryColor: 0xFFD8432E,
    secondaryColor: 0xFF7A1F2B,
    accentColor: 0xFFFFC44D,
    glowColor: 0xFFFF7A1A,
    preferredRange: 260,
    difficulty: 1,
    maxMana: 130,
    manaRegen: 5.1,
    monsterDamage: 0.8,
  );

  static const glacius = HeroDef(
    id: 'glacius',
    classes: [HeroClass.mage, HeroClass.support],
    positions: [MobaPosition.mid, MobaPosition.support],
    name: 'Glacius',
    title: 'Mage de glace',
    attackSpeedPerLevel: 0.015,
    damageType: DamageType.magic,
    armor: 30,
    mr: 30,
    armorPerLevel: 2.6,
    mrPerLevel: 1.2,
    role: 'Contrôle',
    description:
        'Ralentit, enferme et gèle. Le Givre cumulé finit par figer ses ennemis.',
    maxHp: 1200,
    speed: 185,
    vision: 420,
    passive: PassiveDef(
      kind: PassiveKind.chill,
      name: 'Cœur de givre',
      description:
          'Chaque sort touché ajoute un Givre (-12 % vitesse par cumul) ; ses attaques de base, 1 Givre au plus. '
          'À 3 Givres, la cible est gelée 1 s.',
      a: 0.12, // slow per stack
      b: 3, // stack duration
      c: 1.0, // freeze duration
    ),
    basic: Spells.iceShard,
    spell1: Spells.iceWall,
    spell2: Spells.frostCone,
    spell3: Spells.frostLance,
    ultimate: Spells.frostTomb,
    primaryColor: 0xFF3E8FD8,
    secondaryColor: 0xFF1D3F78,
    accentColor: 0xFFE6F6FF,
    glowColor: 0xFF7FE3FF,
    preferredRange: 260,
    difficulty: 2,
    maxMana: 130,
    manaRegen: 4.8,
    monsterDamage: 1.15,
  );

  static const sylve = HeroDef(
    id: 'sylve',
    classes: [HeroClass.support, HeroClass.mage],
    positions: [MobaPosition.support, MobaPosition.mid],
    name: 'Sylve',
    title: 'Druidesse',
    attackSpeedPerLevel: 0.02,
    damageType: DamageType.magic,
    armor: 28,
    mr: 30,
    armorPerLevel: 2.8,
    mrPerLevel: 1.3,
    role: 'Soutien / métamorphe',
    description:
        'Soigne, crée des buissons pour son équipe et se transforme en bête.',
    maxHp: 1080,
    speed: 195,
    vision: 450,
    passive: PassiveDef(
      kind: PassiveKind.sap,
      name: 'Sève',
      description:
          'Dans un buisson : régénère 2 % de ses PV par seconde hors combat et se déplace 15 % plus vite.',
      a: 0.02,
      b: 0.15,
    ),
    basic: Spells.thorn,
    spell1: Spells.roots,
    spell2: Spells.bloom,
    spell3: Spells.brambles,
    ultimate: Spells.wildForm,
    formBasic: Spells.claw,
    primaryColor: 0xFF4FA845,
    secondaryColor: 0xFF2A5A2E,
    accentColor: 0xFFF2D86B,
    glowColor: 0xFF9BFF6A,
    preferredRange: 260,
    difficulty: 2,
    maxMana: 110,
    manaRegen: 4.0,
  );

  static const umbra = HeroDef(
    id: 'umbra',
    classes: [HeroClass.assassin],
    positions: [MobaPosition.jungle, MobaPosition.mid],
    name: 'Umbra',
    title: "Assassin de l'ombre",
    attackSpeedPerLevel: 0.04,
    damageType: DamageType.physical,
    armor: 28,
    mr: 30,
    armorPerLevel: 2.8,
    mrPerLevel: 1.3,
    role: 'Assassin',
    description:
        'Surgit de l\'invisibilité, marque sa proie et revient dans son ombre.',
    maxHp: 1040,
    speed: 228,
    vision: 410,
    passive: PassiveDef(
      kind: PassiveKind.execute,
      name: 'Lames du néant',
      description:
          'Pas de coups critiques : ses attaques dans le dos infligent +30 %. '
          'Depuis l\'invisibilité, l\'attaque inflige +50 % en dégâts bruts (ignore boucliers '
          'et réductions). Chaque élimination réinitialise Pas de l\'ombre.',
      a: 0.6, // unused (no crits)
      b: 0.5, // true-damage bonus of the strike from stealth
    ),
    basic: Spells.shadowBlade,
    spell1: Spells.shadowStep,
    spell2: Spells.veil,
    spell3: Spells.voidKunai,
    ultimate: Spells.mark,
    primaryColor: 0xFF6B3FA0,
    secondaryColor: 0xFF241638,
    accentColor: 0xFFE04C8A,
    glowColor: 0xFFC77DFF,
    preferredRange: 70,
    difficulty: 3,
    maxMana: 90,
    manaRegen: 3.9,
  );

  static const brann = HeroDef(
    id: 'brann',
    classes: [HeroClass.tank, HeroClass.support],
    positions: [MobaPosition.support, MobaPosition.solo],
    name: 'Brann',
    title: 'Gardien runique',
    attackSpeedPerLevel: 0.02,
    damageType: DamageType.magic,
    armor: 40,
    mr: 34,
    armorPerLevel: 3.6,
    mrPerLevel: 1.8,
    role: 'Tank',
    description:
        'Protège son équipe derrière sa barrière, charge et étourdit au marteau.',
    maxHp: 1460,
    speed: 190,
    vision: 400,
    passive: PassiveDef(
      kind: PassiveKind.runes,
      name: 'Runes de pierre',
      description:
          'Peau de pierre : subit toujours 10 % de dégâts en moins. '
          'Gagne une rune quand il frappe ou est frappé ; à 3 runes, son '
          'prochain coup libère une onde de choc qui étourdit.',
      a: 0.5, // stun
      b: 80, // bonus damage
      c: 1.4, // range multiplier
    ),
    basic: Spells.hammerSwing,
    spell1: Spells.runicCharge,
    spell2: Spells.bulwark,
    spell3: Spells.shockwave,
    ultimate: Spells.earthquake,
    primaryColor: 0xFF5C7A99,
    secondaryColor: 0xFF2E3A4F,
    accentColor: 0xFF5CF2E6,
    glowColor: 0xFF3FE8FF,
    preferredRange: 90,
    difficulty: 1,
    maxMana: 80,
    manaRegen: 3.4,
    damageReduction: 0.06,
  );

  static const kael = HeroDef(
    id: 'kael',
    classes: [HeroClass.marksman],
    positions: [MobaPosition.duo],
    name: 'Kael',
    title: 'Archer astral',
    attackSpeedPerLevel: 0.045,
    damageType: DamageType.physical,
    armor: 22,
    mr: 28,
    armorPerLevel: 2.4,
    mrPerLevel: 1.0,
    role: 'Tireur',
    description:
        'Punit à très longue distance. Voit plus loin que tous.',
    maxHp: 900,
    speed: 198,
    vision: 480,
    passive: PassiveDef(
      kind: PassiveKind.longshot,
      name: 'Œil de lynx',
      description:
          'Les flèches qui touchent après 260 unités de vol infligent 12 % de dégâts en plus.',
      a: 260,
      b: 0.12,
    ),
    basic: Spells.astralArrow,
    spell1: Spells.volley,
    spell2: Spells.tumble,
    spell3: Spells.bindingArrow,
    ultimate: Spells.zenithArrow,
    primaryColor: 0xFF2FA39A,
    secondaryColor: 0xFF1B4D5C,
    accentColor: 0xFFFFE08A,
    glowColor: 0xFFFFD45C,
    preferredRange: 280,
    difficulty: 2,
    maxMana: 95,
    manaRegen: 4.2,
  );

  static const vesper = HeroDef(
    id: 'vesper',
    classes: [HeroClass.assassin, HeroClass.marksman],
    positions: [MobaPosition.jungle, MobaPosition.duo],
    name: 'Vesper',
    title: "L'Illusionniste",
    attackSpeedPerLevel: 0.04,
    damageType: DamageType.physical,
    armor: 26,
    mr: 30,
    armorPerLevel: 2.6,
    mrPerLevel: 1.2,
    role: 'Infiltratrice',
    description:
        'Disparaît hors combat, piège les passages et frappe depuis l\'invisible.',
    maxHp: 920,
    speed: 215,
    vision: 430,
    passive: PassiveDef(
      kind: PassiveKind.camouflage,
      name: 'Camouflage',
      description:
          'Hors combat, après 3 s sans lancer de sort, devient invisible. '
          'Sa première attaque depuis l\'invisibilité inflige +60 % de dégâts '
          'et ralentit de 40 %.',
      a: 3,
      b: 0.6,
      c: 0.4,
    ),
    basic: Spells.glassDagger,
    spell1: Spells.mirage,
    spell2: Spells.shadowTrap,
    spell3: Spells.glassStep,
    ultimate: Spells.smokeVeil,
    primaryColor: 0xFF4A4550,
    secondaryColor: 0xFF2A2630,
    accentColor: 0xFFF08CC0,
    glowColor: 0xFFE05A9A,
    preferredRange: 260,
    difficulty: 3,
    monsterDamage: 1.25,
    maxMana: 100,
    manaRegen: 4.2,
  );


  // ================================================================ new heroes
  static const hakon = HeroDef(
    id: 'hakon',
    classes: [HeroClass.marksman],
    positions: [MobaPosition.duo, MobaPosition.mid],
    name: 'Hakon',
    title: 'Le Trappeur',
    attackSpeedPerLevel: 0.045,
    damageType: DamageType.physical,
    armor: 27,
    mr: 28,
    armorPerLevel: 2.5,
    mrPerLevel: 1.0,
    role: 'Piégeur',
    description:
        'Piège le terrain, chasse les monstres et devient redoutable en fin de partie.',
    maxHp: 980,
    speed: 198,
    vision: 460,
    passive: PassiveDef(
      kind: PassiveKind.trophies,
      name: 'Trophées',
      description:
          'Gagne des trophées : +1 par loup ou feu follet, +2 par alpha ou golem, +6 par monstre '
          'épique, +3 par élimination. Chaque trophée donne +0,8 % de dégâts et +8 PV (30 au plus). '
          'Les monstres déclenchent ses pièges, qui leur infligent le double de dégâts.',
      a: 0.008, // damage per trophy
      b: 8, // max HP per trophy
      c: 30, // cap
    ),
    basic: Spells.crossbow,
    spell1: Spells.jawTrap,
    spell2: Spells.spikeMine,
    spell3: Spells.slipAway,
    ultimate: Spells.greatHunt,
    primaryColor: 0xFF8A5A2B,
    secondaryColor: 0xFF3B2A1A,
    accentColor: 0xFFE8C36A,
    glowColor: 0xFFFFB347,
    preferredRange: 320,
    difficulty: 2,
    maxMana: 100,
    manaRegen: 4.2,
  );

  static const morga = HeroDef(
    id: 'morga',
    classes: [HeroClass.tank, HeroClass.fighter],
    positions: [MobaPosition.solo, MobaPosition.jungle],
    name: 'Morga',
    title: 'La Geôlière',
    attackSpeedPerLevel: 0.025,
    damageType: DamageType.physical,
    armor: 38,
    mr: 32,
    armorPerLevel: 3.4,
    mrPerLevel: 1.7,
    role: 'Combattante',
    description:
        'Harponne sa proie, l\'attire au contact et l\'enferme dans une arène de chaînes.',
    maxHp: 1550,
    speed: 194,
    vision: 410,
    passive: PassiveDef(
      kind: PassiveKind.jailer,
      name: 'Geôle',
      description:
          'Ses attaques de base infligent +40 % de dégâts aux cibles ralenties, immobilisées, '
          'étourdies, gelées ou en train d\'être déplacées.',
      a: 0.4,
    ),
    basic: Spells.flail,
    spell1: Spells.grapple,
    spell2: Spells.chainSweep,
    spell3: Spells.chainGuard,
    ultimate: Spells.chainArena,
    primaryColor: 0xFF3A3638,
    secondaryColor: 0xFFD8CFC0,
    accentColor: 0xFFFF7A2A,
    glowColor: 0xFFFF8A3A,
    preferredRange: 40,
    difficulty: 2,
    maxMana: 90,
    manaRegen: 3.6,
    damageReduction: 0.12,
  );

  static const rikko = HeroDef(
    id: 'rikko',
    classes: [HeroClass.marksman],
    positions: [MobaPosition.duo, MobaPosition.mid],
    name: 'Rikko',
    title: "L'Artificier",
    attackSpeedPerLevel: 0.045,
    damageType: DamageType.physical,
    armor: 26,
    mr: 28,
    armorPerLevel: 2.6,
    mrPerLevel: 1.0,
    role: 'Tireur',
    description:
        'Ses carreaux ricochent d\'un ennemi à l\'autre ; bondit par-dessus les obstacles.',
    maxHp: 1100,
    speed: 202,
    vision: 440,
    passive: PassiveDef(
      kind: PassiveKind.ricochet,
      name: 'Ricochet',
      description:
          'Une attaque de base sur trois ricoche sur l\'ennemi le plus proche de la cible '
          '(350 unités) et lui inflige 60 % des dégâts.',
      a: 3, // every n-th basic hit
      b: 0.6, // damage share of the ricochet
      c: 350, // reach of the ricochet
    ),
    basic: Spells.ricochetBolt,
    spell1: Spells.bounceGrenade,
    spell2: Spells.propulsor,
    spell3: Spells.sawDisc,
    ultimate: Spells.echoChamber,
    primaryColor: 0xFFF2C230,
    secondaryColor: 0xFF26242A,
    accentColor: 0xFF4FE8FF,
    glowColor: 0xFF5CF0FF,
    preferredRange: 300,
    difficulty: 2,
    maxMana: 100,
    manaRegen: 4.2,
  );

  static const vhar = HeroDef(
    id: 'vhar',
    classes: [HeroClass.fighter],
    positions: [MobaPosition.solo, MobaPosition.jungle],
    name: 'Vhar',
    title: 'Le Berserker de sang',
    attackSpeedPerLevel: 0.03,
    damageType: DamageType.physical,
    armor: 36,
    mr: 32,
    armorPerLevel: 3.0,
    mrPerLevel: 1.5,
    role: 'Combattant',
    description:
        'Paie ses sorts de son sang et frappe plus fort à mesure qu\'il s\'approche de la mort.',
    maxHp: 1200,
    speed: 206,
    vision: 410,
    passive: PassiveDef(
      kind: PassiveKind.bloodrage,
      name: 'Rage sanguine',
      description:
          'Gagne +0,45 % de dégâts par 1 % de PV manquants (+36 % au plus). Vole 10 % des dégâts '
          'infligés, jusqu\'à 20 % sous 40 % de PV. Pas de mana : ses sorts coûtent des PV.',
      a: 0.45, // damage per missing HP fraction
      b: 0.10, // life steal at full HP
      c: 0.2, // life steal at 40 % HP and below
    ),
    basic: Spells.bloodAxes,
    spell1: Spells.bloodLeap,
    spell2: Spells.whirlwind,
    spell3: Spells.bloodPact,
    ultimate: Spells.deathDenied,
    primaryColor: 0xFFB0202A,
    secondaryColor: 0xFF5E5650,
    accentColor: 0xFFEDE8E0,
    glowColor: 0xFFFF3A2A,
    preferredRange: 60,
    difficulty: 2,
    maxMana: 0,
    manaRegen: 0,
  );

  static const nyx = HeroDef(
    id: 'nyx',
    classes: [HeroClass.mage],
    positions: [MobaPosition.mid, MobaPosition.solo],
    name: 'Nyx',
    title: 'Tisseuse du vide',
    attackSpeedPerLevel: 0.015,
    damageType: DamageType.magic,
    armor: 24,
    mr: 30,
    armorPerLevel: 2.6,
    mrPerLevel: 1.2,
    role: 'Contrôle',
    description:
        'Échange sa place avec ses ennemis et les attire dans des puits de gravité.',
    maxHp: 1120,
    speed: 192,
    vision: 450,
    passive: PassiveDef(
      kind: PassiveKind.voidEcho,
      name: 'Écho du vide',
      description:
          'Chaque attaque de base qui touche un héros réduit de 0,8 s les temps de recharge '
          'de Puits de gravité et de Pli.',
      a: 0.8,
    ),
    basic: Spells.voidOrb,
    spell1: Spells.transposition,
    spell2: Spells.gravityWell,
    spell3: Spells.fold,
    ultimate: Spells.singularity,
    primaryColor: 0xFF1E2A5A,
    secondaryColor: 0xFF0E1430,
    accentColor: 0xFFE8C060,
    glowColor: 0xFF8C9CFF,
    preferredRange: 300,
    difficulty: 3,
    maxMana: 130,
    manaRegen: 5.0,
    monsterDamage: 0.85,
  );

  // ================================================================ 5v5 roster
  static const dombart = HeroDef(
    id: 'dombart',
    classes: [HeroClass.fighter, HeroClass.tank],
    positions: [MobaPosition.solo, MobaPosition.jungle],
    name: 'Dombart',
    title: 'Le Sonneur',
    attackSpeedPerLevel: 0.02,
    damageType: DamageType.physical,
    armor: 38,
    mr: 32,
    armorPerLevel: 3.3,
    mrPerLevel: 1.6,
    role: 'Colosse',
    description:
        'Lent et increvable. Chaque coup de cloche le fait résonner : plus le combat dure, plus il frappe fort et se soigne.',
    maxHp: 1480,
    speed: 186,
    vision: 400,
    radius: 28,
    passive: PassiveDef(
      kind: PassiveKind.resonance,
      name: 'Résonance',
      description:
          'Chaque coup porté à un héros ajoute une Résonance pendant 5 s (4 au plus) : +5 % de dégâts '
          'par cumul, et ses attaques de base lui rendent 0,9 % de ses PV max par cumul.',
      a: 0.05, // damage per stack
      b: 5, // stack duration
      c: 0.009, // max HP healed per stack on a basic hit
    ),
    basic: Spells.bellStrike,
    spell1: Spells.knell,
    spell2: Spells.bronzeStride,
    spell3: Spells.bronzeMantle,
    ultimate: Spells.tocsin,
    primaryColor: 0xFFC06A3A,
    secondaryColor: 0xFF3A2A24,
    accentColor: 0xFF6FD8B8,
    glowColor: 0xFFFFC27A,
    preferredRange: 50,
    difficulty: 1,
    maxMana: 90,
    manaRegen: 3.6,
    damageReduction: 0.08,
  );

  static const zekka = HeroDef(
    id: 'zekka',
    classes: [HeroClass.fighter, HeroClass.assassin],
    positions: [MobaPosition.jungle, MobaPosition.solo],
    name: 'Zekka',
    title: 'La Mante',
    attackSpeedPerLevel: 0.035,
    damageType: DamageType.physical,
    armor: 30,
    mr: 30,
    armorPerLevel: 2.8,
    mrPerLevel: 1.3,
    role: 'Chasseuse',
    description:
        'Bondit de camp en camp et tombe sur les couloirs. Chaque proie abattue la relance.',
    maxHp: 1100,
    speed: 214,
    vision: 420,
    passive: PassiveDef(
      kind: PassiveKind.predator,
      name: 'Charognarde',
      description:
          'Tuer un monstre lui rend 5 % de ses PV max et réduit de moitié les délais de Bond de mante '
          'et de Pas chassé. Une élimination lui rend 12 % de ses PV max et les recharge aussitôt.',
      a: 0.05, // max HP healed per monster kill
      b: 0.12, // max HP healed per takedown
      c: 0.5, // dash cooldown share refunded per monster kill
    ),
    basic: Spells.sickles,
    spell1: Spells.mantisLeap,
    spell2: Spells.crescent,
    spell3: Spells.sidestep,
    ultimate: Spells.quarry,
    primaryColor: 0xFFA8D82A,
    secondaryColor: 0xFF23302A,
    accentColor: 0xFFF4F7E8,
    glowColor: 0xFFD4FF4A,
    preferredRange: 60,
    difficulty: 2,
    maxMana: 95,
    manaRegen: 4.0,
    monsterDamage: 1.15,
  );

  static const lioba = HeroDef(
    id: 'lioba',
    classes: [HeroClass.support],
    positions: [MobaPosition.support],
    name: 'Lioba',
    title: 'Gardienne des lucioles',
    attackSpeedPerLevel: 0.015,
    damageType: DamageType.magic,
    armor: 26,
    mr: 30,
    armorPerLevel: 2.5,
    mrPerLevel: 1.2,
    role: 'Enchanteresse',
    description:
        'Ses lucioles protègent, soignent et portent ses alliés. Seule, elle ne fait peur à personne.',
    maxHp: 1110,
    speed: 194,
    vision: 450,
    passive: PassiveDef(
      kind: PassiveKind.kindle,
      name: 'Lueur partagée',
      description:
          'Ses attaques de base sur un héros soignent de 30 PV l\'allié le plus blessé à moins de '
          '420 unités (elle-même, de moitié, si elle est seule).',
      a: 30, // heal
      b: 420, // reach
      c: 0.5, // share when she heals herself
    ),
    basic: Spells.firefly,
    spell1: Spells.cocoon,
    spell2: Spells.flight,
    spell3: Spells.lightBreath,
    ultimate: Spells.swarm,
    primaryColor: 0xFFE88AA8,
    secondaryColor: 0xFF7A3A5A,
    accentColor: 0xFFFFF3D6,
    glowColor: 0xFFE8FF7A,
    preferredRange: 280,
    difficulty: 1,
    maxMana: 130,
    manaRegen: 5.0,
  );

  static const sumi = HeroDef(
    id: 'sumi',
    classes: [HeroClass.mage, HeroClass.assassin],
    positions: [MobaPosition.mid, MobaPosition.jungle],
    name: 'Sumi',
    title: 'L\'Encre vive',
    attackSpeedPerLevel: 0.02,
    damageType: DamageType.magic,
    armor: 24,
    mr: 28,
    armorPerLevel: 2.5,
    mrPerLevel: 1.1,
    role: 'Mage assassin',
    description:
        'Scelle sa cible, surgit dans une éclaboussure d\'encre, la vide d\'un trait et repart.',
    maxHp: 990,
    speed: 202,
    vision: 440,
    passive: PassiveDef(
      kind: PassiveKind.inkStain,
      name: 'Tache d\'encre',
      description:
          'Ses sorts tachent les héros touchés pendant 4 s. Son attaque de base fait éclater la tache : '
          '+55 dégâts magiques.',
      a: 55, // burst damage
      b: 4, // stain duration
    ),
    basic: Spells.inkDart,
    spell1: Spells.quill,
    spell2: Spells.seal,
    spell3: Spells.inkStep,
    ultimate: Spells.blackTide,
    primaryColor: 0xFFF2EEE6,
    secondaryColor: 0xFF16161C,
    accentColor: 0xFFE0303A,
    glowColor: 0xFF5A5F7A,
    preferredRange: 260,
    difficulty: 3,
    maxMana: 120,
    manaRegen: 4.8,
    monsterDamage: 0.9,
  );

  static const List<HeroDef> all = [
    pyra, glacius, sylve, umbra, brann, kael, vesper, hakon, morga, rikko, vhar, nyx,
    // 5v5 roster (appended)
    dombart, zekka, lioba, sumi,
  ];

  /// Spell index -> (owner's damage type, slot: 0 basic, 3 ultimate, 1 other).
  static final Map<int, (DamageType, int)> _owner = () {
    final m = <int, (DamageType, int)>{};
    for (final hd in all) {
      m[hd.spell1.index] = (hd.damageType, 1);
      m[hd.spell2.index] = (hd.damageType, 1);
      m[hd.spell3.index] = (hd.damageType, 1);
      m[hd.ultimate.index] = (hd.damageType, 3);
      m[hd.basic.index] = (DamageType.physical, 0);
      if (hd.formBasic != null) m[hd.formBasic!.index] = (DamageType.physical, 0);
    }
    return m;
  }();

  /// Wild Rift damage type of [s]: basic attacks are physical, spells take
  /// their hero's type unless the spell sets its own.
  static DamageType typeOf(SpellDef s) => s.damageType ?? (_owner[s.index]?.$1 ?? DamageType.magic);

  /// Share of bonus AD (physical) or AP (magic) added to [s]'s damage.
  static double ratioOf(SpellDef s) {
    if (s.ratio >= 0) return s.ratio;
    final o = _owner[s.index];
    if (o != null && o.$2 == 0) return 1.0;
    final ult = o != null && o.$2 == 3;
    return (typeOf(s) == DamageType.physical ? 0.8 : 0.6) + (ult ? 0.2 : 0);
  }

  static HeroDef byIndex(int i) => all[i.clamp(0, all.length - 1)];
}
