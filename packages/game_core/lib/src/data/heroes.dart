import 'spells.dart';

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

  /// Difficulty 1..3 (shown in hero select).
  final int difficulty;

  /// Mana pool and regeneration per second (doubled out of combat).
  final double maxMana;
  final double manaRegen;

  /// Permanent damage reduction (tanks).
  final double damageReduction;

  /// Critical strike chance of basic attacks.
  final double critChance;

  const HeroDef({
    required this.id,
    required this.name,
    required this.title,
    required this.role,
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
  });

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
    name: 'Pyra',
    title: 'Mage de feu',
    role: 'Dégâts de zone',
    description:
        'Enchaîne ses sorts pour cumuler la Brûlure et faire exploser ses cibles.',
    maxHp: 1000,
    speed: 185,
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
    preferredRange: 420,
    difficulty: 1,
    maxMana: 130,
    manaRegen: 5.1,
  );

  static const glacius = HeroDef(
    id: 'glacius',
    name: 'Glacius',
    title: 'Mage de glace',
    role: 'Contrôle',
    description:
        'Ralentit, enferme et gèle. Le Givre cumulé finit par figer ses ennemis.',
    maxHp: 1220,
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
    preferredRange: 380,
    difficulty: 2,
    maxMana: 130,
    manaRegen: 4.8,
  );

  static const sylve = HeroDef(
    id: 'sylve',
    name: 'Sylve',
    title: 'Druidesse',
    role: 'Soutien / métamorphe',
    description:
        'Soigne, crée des buissons pour son équipe et se transforme en bête.',
    maxHp: 1050,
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
    preferredRange: 400,
    difficulty: 2,
    maxMana: 110,
    manaRegen: 4.0,
  );

  static const umbra = HeroDef(
    id: 'umbra',
    name: 'Umbra',
    title: "Assassin de l'ombre",
    role: 'Assassin',
    description:
        'Surgit de l\'invisibilité, marque sa proie et revient dans son ombre.',
    maxHp: 1150,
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
    name: 'Brann',
    title: 'Gardien runique',
    role: 'Tank',
    description:
        'Protège son équipe derrière sa barrière, charge et étourdit au marteau.',
    maxHp: 1250,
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
    damageReduction: 0.10,
  );

  static const kael = HeroDef(
    id: 'kael',
    name: 'Kael',
    title: 'Archer astral',
    role: 'Tireur',
    description:
        'Charge ses flèches et punit à très longue distance. Voit plus loin que tous.',
    maxHp: 950,
    speed: 198,
    vision: 480,
    passive: PassiveDef(
      kind: PassiveKind.longshot,
      name: 'Œil de lynx',
      description:
          'Les flèches qui touchent après 450 unités de vol infligent 30 % de dégâts en plus.',
      a: 450,
      b: 0.30,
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
    preferredRange: 520,
    difficulty: 2,
    maxMana: 95,
    manaRegen: 4.2,
    critChance: 0.12,
  );

  static const vesper = HeroDef(
    id: 'vesper',
    name: 'Vesper',
    title: "L'Illusionniste",
    role: 'Infiltratrice',
    description:
        'Disparaît hors combat, piège les passages et frappe depuis l\'invisible.',
    maxHp: 900,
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
    preferredRange: 340,
    difficulty: 3,
    maxMana: 100,
    manaRegen: 4.2,
  );

  static const List<HeroDef> all = [pyra, glacius, sylve, umbra, brann, kael, vesper];

  static HeroDef byIndex(int i) => all[i.clamp(0, all.length - 1)];
}
