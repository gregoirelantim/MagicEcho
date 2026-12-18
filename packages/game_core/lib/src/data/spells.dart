import 'dart:math' as math;

/// How a spell behaves in the simulation.
enum SpellKind {
  /// A travelling projectile (may apply a status on hit, may pierce).
  projectile,

  /// Short instant hit in front of the caster (may lunge forward).
  melee,

  /// Instant cone in front of the caster.
  cone,

  /// Fast movement in a direction; may leave a trail or hit what it crosses.
  dash,

  /// Instant short teleport (may be recast to come back).
  blink,

  /// Delayed explosion at a point.
  blast,

  /// Persistent damaging area at a point (ticks).
  rain,

  /// Persistent healing area at a point (ticks), may grow a temporary bush.
  heal,

  /// Temporary wall blocking movement and projectiles (may be recast to
  /// shatter it).
  wall,

  /// Caster becomes invisible; first strike out of stealth is empowered.
  stealth,

  /// Caster gets a temporary buff (speed + damage reduction).
  buff,

  /// Fan of several projectiles.
  volley,

  /// Caster transforms (new basic attack, speed, damage reduction).
  transform,

  /// Frontal barrier that destroys enemy projectiles.
  barrier,

  /// Vesper: becomes invisible and sends a running double that shatters.
  decoy,

  /// Hidden ground trap (invisible to enemies).
  trap,

  /// Smoke cloud: blinds enemies inside, hides allies inside.
  smoke,
}

/// Shape of the aiming indicator shown on the ground.
enum AimShape { line, circle, cone, wall, self }

/// Wild Rift damage types: physical (armor), magic (magic resist), true.
enum DamageType { physical, magic, pure }

/// Status applied on hit.
enum StatusEffect { none, slow, root, freeze, mark, stun }

/// Special behaviour of a new-hero spell on top of its [SpellKind] (see
/// sim/world_heroes.dart). Append only.
enum SpellMech {
  none,

  /// Projectile: pulls the first enemy in front of the caster; on a wall,
  /// pulls the caster there and refunds half the cooldown (Morga).
  hook,

  /// Projectile: swaps places with the first enemy, monster or decoy hit
  /// (Nyx), then damage reduction for [SpellDef.duration].
  swap,

  /// Projectile: bounces, stops at its range (or on an enemy) and explodes
  /// [SpellDef.delay] seconds after the throw (Rikko).
  grenade,

  /// Dash: an airborne jump over walls; blast at the launch point (Rikko).
  leap,

  /// Blast: after the delay, a ring wall around the caster (Morga).
  arena,

  /// Buff: cannot drop below 1 HP for [SpellDef.duration] (Vhar).
  undying,

  /// Buff: immune to displacement (Morga).
  unstoppable,

  /// Dash: leaves a jaw trap at the start point (Hakon).
  trapDrop,

  /// Trap: [SpellDef.count] traps on a ring of radius [SpellDef.length].
  trapRing,

  /// Buff: a timed shield of [SpellDef.amount] for [SpellDef.duration]
  /// (no buff slot). Aim self without radius: the caster; aim self with a
  /// radius: every ally around (plus [SpellDef.healPerHit] healed, and the
  /// status on enemies); aim circle: the ally closest to the point.
  shield,

  /// Buff: allies within [SpellDef.radius] get the same speed buff and
  /// [SpellDef.healPerHit] health (Lioba).
  rally,

  /// Blink: slashes around the landing point ([SpellDef.blastRadius]);
  /// +[SpellDef.amount] damage to targets under 40 % health (Zekka).
  pounce,
}

class SpellDef {
  final String id;
  final String name;
  final String description;
  final SpellKind kind;
  final AimShape aim;

  /// Cooldown in seconds (ignored for ultimates, which use the charge).
  final double cooldown;

  /// Max travel distance (projectile) / cast range (point) / reach (melee,
  /// cone) / distance (dash, blink).
  final double range;

  /// Damage per hit (projectile, melee, cone, blast, dash) or per tick (rain).
  final double damage;

  /// Projectile radius or area radius.
  final double radius;

  /// Projectile speed (units / s).
  final double speed;

  /// Delay before an area becomes active.
  final double delay;

  /// Duration of the area / wall / dash / buff / stealth / transform.
  final double duration;

  /// Tick interval for persistent areas.
  final double tick;

  /// Full aperture of cones and barriers (radians).
  final double angle;

  /// Wall length.
  final double length;

  /// Generic amount: heal per second (heal), speed bonus (buff, stealth,
  /// transform), base detonation damage (mark).
  final double amount;

  /// Second generic amount: damage reduction (buff, transform, barrier),
  /// fraction of stored damage (mark), first-strike bonus damage (stealth).
  final double amount2;

  final StatusEffect effect;

  /// Slow fraction for [StatusEffect.slow].
  final double effectPower;
  final double effectDuration;

  /// Projectile goes through enemies.
  final bool pierce;

  /// Dash trail: damage per second and lifetime of the trail.
  final double trailDps;
  final double trailDuration;

  /// Number of projectiles (volley).
  final int count;

  /// Recast window (blink: return to the shadow, wall: shatter it).
  final double recast;
  final double recastDamage;
  final double recastRadius;

  /// Hold to charge (basic attack): up to [chargeTime] seconds for
  /// +[chargeDamage] damage and +[chargeRange] range.
  final bool chargeable;
  final double chargeTime;
  final double chargeDamage;
  final double chargeRange;

  /// Melee lunge distance.
  final double lunge;

  /// Telegraph: the spell fires this long after the button (hard CC).
  final double windup;

  /// Wild Rift-style empowered basics granted by this ability: +damage
  /// fraction on the next [empowerCharges] basic attacks within 3 s, and a
  /// slow (power, seconds) on those hits.
  final double empowerBasic;

  /// Frenzy (ADC steroid): for [frenzyTime] s, basic attacks are
  /// [frenzySpeed] faster and all ranges [frenzyRange] longer.
  final double frenzyTime, frenzySpeed, frenzyRange;
  final int empowerCharges;

  /// Damage type (null: basic attacks physical, spells the hero's type).
  final DamageType? damageType;

  /// Scaling: damage + ratio x bonus AD (physical) or AP (magic); < 0 =
  /// default (physical 0.8, magic 0.6, ultimates +0.2).
  final double ratio;
  final double empowerSlow;
  final double empowerSlowTime;

  /// Heal: radius and lifetime of the temporary bush it grows.
  final double bushRadius;
  final double bushDuration;

  /// Silence applied by the first strike out of stealth.
  final double silence;

  /// Life steal fraction of damage dealt (transform basic).
  final double lifeSteal;

  /// Mana cost when cast from slot 1 or 2.
  final double mana;

  // ---- new heroes (see sim/world_heroes.dart)

  /// Special behaviour (hook, swap, grenade...).
  final SpellMech mech;

  /// Health cost: fraction of the current HP paid on cast.
  final double hpCost;

  /// Pull toward the area centre (blast once, rain per tick) or the final
  /// distance in front of the caster (hook).
  final double pull;

  /// Knockback distance (cone, leap blast).
  final double knock;

  /// Projectile bounces off walls, rocks and ice walls.
  final int bounces;

  /// Pierce: damage lost per later hit (0.25 = -25 % per target hit before).
  final double falloff;

  /// Volley: projectiles of one cast that may hit the same target.
  final int hitCap;

  /// Explosion radius (spike mine, grenade, leap launch blast).
  final double blastRadius;

  /// Damage dealt to everyone still inside when a persistent area ends.
  final double endDamage;

  /// Heal per enemy hero hit.
  final double healPerHit;

  const SpellDef({
    required this.id,
    required this.name,
    required this.description,
    required this.kind,
    required this.aim,
    this.cooldown = 0,
    this.range = 0,
    this.damage = 0,
    this.radius = 0,
    this.speed = 0,
    this.delay = 0,
    this.duration = 0,
    this.tick = 0.5,
    this.angle = 0,
    this.length = 0,
    this.amount = 0,
    this.amount2 = 0,
    this.effect = StatusEffect.none,
    this.effectPower = 0,
    this.effectDuration = 0,
    this.pierce = false,
    this.trailDps = 0,
    this.trailDuration = 0,
    this.count = 1,
    this.recast = 0,
    this.recastDamage = 0,
    this.recastRadius = 0,
    this.chargeable = false,
    this.chargeTime = 0,
    this.chargeDamage = 0,
    this.chargeRange = 0,
    this.lunge = 0,
    this.windup = 0,
    this.empowerBasic = 0,
    this.frenzyTime = 0,
    this.frenzySpeed = 0,
    this.frenzyRange = 0,
    this.empowerCharges = 1,
    this.damageType,
    this.ratio = -1,
    this.empowerSlow = 0,
    this.empowerSlowTime = 0,
    this.bushRadius = 0,
    this.bushDuration = 0,
    this.silence = 0,
    this.lifeSteal = 0,
    this.mana = 0,
    this.mech = SpellMech.none,
    this.hpCost = 0,
    this.pull = 0,
    this.knock = 0,
    this.bounces = 0,
    this.falloff = 0,
    this.hitCap = 3,
    this.blastRadius = 0,
    this.endDamage = 0,
    this.healPerHit = 0,
  });

  /// Spells whose range is a target point on the ground.
  bool get targetsPoint => aim == AimShape.circle || aim == AimShape.wall;

  /// Spells that need an aim direction (shown as an indicator).
  bool get needsAim => aim != AimShape.self;

  int get index => Spells.indexOf(this);
}

/// All spells of the game. The order defines the network index: append only.
class Spells {
  // ---------------------------------------------------------------- Pyra
  static const fireball = SpellDef(
    id: 'fireball',
    name: 'Boule de feu',
    description: 'Projectile enflammé. Applique Brûlure.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.2,
    range: 290,
    damage: 78,
    radius: 13,
    speed: 780,
  );
  static const flameDash = SpellDef(
    id: 'flame_dash',
    name: 'Traînée ardente',
    description: 'Dash qui laisse une traînée de feu.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 8,
    mana: 22,
    range: 225,
    duration: 0.2,
    radius: 36,
    trailDps: 90,
    trailDuration: 2.5,
  );
  static const nova = SpellDef(
    id: 'nova',
    name: 'Nova',
    description: 'Explosion en cercle après 0,7 s. Applique Brûlure.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    cooldown: 6.5,
    mana: 30,
    range: 420,
    radius: 125,
    delay: 0.7,
    damage: 210,
  );
  static const meteorRain = SpellDef(
    id: 'meteor_rain',
    name: 'Pluie de météores',
    description: 'Une zone bombardée de météores pendant 3 s.',
    kind: SpellKind.rain,
    aim: AimShape.circle,
    range: 465,
    radius: 195,
    delay: 0.4,
    duration: 3,
    tick: 0.5,
    damage: 72,
  );

  // ------------------------------------------------------------- Glacius
  static const iceShard = SpellDef(
    id: 'ice_shard',
    name: 'Éclat de glace',
    description: 'Projectile rapide. Applique Givre.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.2,
    range: 300,
    damage: 84,
    radius: 10,
    speed: 1080,
  );
  static const iceWall = SpellDef(
    id: 'ice_wall',
    name: 'Mur de glace',
    description:
        'Crée un mur qui bloque tout. Relancer : le mur explose et applique Givre.',
    kind: SpellKind.wall,
    aim: AimShape.wall,
    cooldown: 10,
    mana: 25,
    range: 345,
    length: 300,
    radius: 22,
    duration: 4,
    recast: 4,
    recastDamage: 120,
    recastRadius: 80,
  );
  static const frostCone = SpellDef(
    id: 'frost_cone',
    name: 'Gel',
    description: 'Cône glacial qui ralentit fortement. Applique Givre.',
    kind: SpellKind.cone,
    aim: AimShape.cone,
    cooldown: 7,
    mana: 28,
    range: 320,
    angle: 70 * math.pi / 180,
    damage: 220,
    effect: StatusEffect.slow,
    effectPower: 0.5,
    effectDuration: 2,
  );
  static const frostTomb = SpellDef(
    id: 'frost_tomb',
    name: 'Tombeau de givre',
    description: 'Gèle sur place le premier ennemi touché (1,5 s).',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    range: 540,
    radius: 28,
    speed: 1150,
    damage: 280,
    effect: StatusEffect.freeze,
    effectDuration: 1.5,
    windup: 0.2,
  );

  // --------------------------------------------------------------- Sylve
  static const thorn = SpellDef(
    id: 'thorn',
    name: 'Épine',
    description: 'Projectile végétal.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.2,
    range: 290,
    damage: 72,
    radius: 11,
    speed: 880,
  );
  static const roots = SpellDef(
    id: 'roots',
    name: 'Racines',
    description: 'Immobilise tous les ennemis sur une ligne.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 9,
    mana: 28,
    range: 420,
    damage: 125,
    radius: 22,
    speed: 900,
    pierce: true,
    effect: StatusEffect.root,
    effectDuration: 1.4,
    windup: 0.2,
  );
  static const bloom = SpellDef(
    id: 'bloom',
    name: 'Floraison',
    description: 'Zone de soin qui fait pousser un buisson pour se cacher.',
    kind: SpellKind.heal,
    aim: AimShape.circle,
    cooldown: 14,
    mana: 22,
    range: 315,
    radius: 165,
    duration: 4,
    tick: 0.5,
    amount: 70,
    bushRadius: 95,
    bushDuration: 7,
  );
  static const wildForm = SpellDef(
    id: 'wild_form',
    name: 'Forme sauvage',
    description:
        'Devient une bête pendant 8 s : griffes qui volent 20 % des dégâts, +25 % de vitesse, -20 % de dégâts subis, et soigne 10 % des PV.',
    kind: SpellKind.transform,
    aim: AimShape.self,
    duration: 8,
    amount: 0.25,
    amount2: 0.2,
  );

  // --------------------------------------------------------------- Umbra
  static const shadowBlade = SpellDef(
    id: 'shadow_blade',
    name: "Lame d'ombre",
    description: 'Attaque de mêlée rapide qui vole 15 % des dégâts. Dans le dos : +30 %.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 1.0,
    range: 100,
    angle: 120 * math.pi / 180,
    damage: 112,
    lifeSteal: 0.15,
  );
  static const shadowStep = SpellDef(
    id: 'shadow_step',
    name: "Pas de l'ombre",
    description:
        'Téléportation courte qui laisse une ombre (après un Kunai : dans le dos de la cible). '
        'La prochaine attaque de base inflige +40 % et ralentit de 30 % pendant 1,2 s. '
        'Relancer : revenir à l\'ombre.',
    kind: SpellKind.blink,
    aim: AimShape.circle,
    cooldown: 6.5,
    mana: 20,
    range: 270,
    radius: 30,
    recast: 3,
    empowerBasic: 0.4,
    empowerSlow: 0.3,
    empowerSlowTime: 1.2,
  );
  static const veil = SpellDef(
    id: 'veil',
    name: 'Voile',
    description:
        'Invisible 4 s, +25 % de vitesse. La première attaque depuis l\'invisibilité '
        'inflige +25 dégâts, rend muet 0,8 s et inflige +50 % en dégâts bruts.',
    kind: SpellKind.stealth,
    aim: AimShape.self,
    cooldown: 13,
    mana: 25,
    duration: 4,
    amount: 0.4,
    amount2: 25,
    silence: 0.8,
  );
  static const mark = SpellDef(
    id: 'mark',
    name: 'Marque fatale',
    description:
        'Marque une cible. Après 3 s la marque explose : 120 + 35 % des dégâts subis entre-temps.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    range: 490,
    radius: 16,
    speed: 1000,
    damage: 50,
    amount: 120,
    amount2: 0.35,
    effect: StatusEffect.mark,
    effectDuration: 3,
  );

  // --------------------------------------------------------------- Brann
  static const hammerSwing = SpellDef(
    id: 'hammer_swing',
    name: 'Coup de marteau',
    description: 'Coup de marteau sur une cible. À 3 runes : onde de choc étourdissante autour de lui.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 1.2,
    range: 110,
    angle: 140 * math.pi / 180,
    damage: 85,
  );
  static const runicCharge = SpellDef(
    id: 'runic_charge',
    name: 'Charge runique',
    description: 'Fonce et étourdit les ennemis percutés.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 9,
    mana: 20,
    range: 255,
    duration: 0.3,
    radius: 44,
    damage: 80,
    effect: StatusEffect.stun,
    effectDuration: 0.5,
    windup: 0.2,
  );
  static const bulwark = SpellDef(
    id: 'bulwark',
    name: 'Rempart',
    description:
        'Pendant 3 s : barrière frontale qui détruit les projectiles ennemis, dégâts subis réduits de 30 % '
        'et 50 % des dégâts subis renvoyés aux héros qui le frappent, mais Brann est ralenti de 20 %. '
        'Les 2 prochaines attaques de base infligent +40 % et ralentissent de 25 % pendant 1 s.',
    kind: SpellKind.barrier,
    aim: AimShape.self,
    cooldown: 11,
    mana: 18,
    duration: 3,
    angle: 125 * math.pi / 180,
    amount2: 0.3,
    empowerBasic: 0.4,
    empowerCharges: 2,
    empowerSlow: 0.25,
    empowerSlowTime: 1.0,
  );
  static const earthquake = SpellDef(
    id: 'earthquake',
    name: 'Séisme',
    description: 'Frappe le sol : dégâts et étourdissement de zone.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    range: 195,
    radius: 210,
    delay: 0.35,
    damage: 135,
    effect: StatusEffect.stun,
    effectDuration: 1.3,
  );

  // ---------------------------------------------------------------- Kael
  static const astralArrow = SpellDef(
    id: 'astral_arrow',
    name: 'Flèche astrale',
    description: 'Flèche à cible unique.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.15,
    range: 310,
    damage: 98,
    radius: 10,
    speed: 1280,
  );
  static const volley = SpellDef(
    id: 'volley',
    name: 'Volée',
    description: 'Tire cinq flèches en éventail.',
    kind: SpellKind.volley,
    aim: AimShape.cone,
    cooldown: 7,
    mana: 28,
    range: 420,
    angle: 44 * math.pi / 180,
    damage: 70,
    radius: 10,
    speed: 1150,
    count: 5,
  );
  static const tumble = SpellDef(
    id: 'tumble',
    name: 'Roulade',
    description: 'Esquive rapide. L\'attaque suivante inflige +50 % de dégâts, puis Frénésie 3 s : '
        '+35 % de vitesse d\'attaque et +12 % de portée.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 7,
    mana: 16,
    range: 160,
    duration: 0.18,
    empowerBasic: 0.5,
    frenzyTime: 3,
    frenzySpeed: 0.35,
    frenzyRange: 0.12,
  );
  static const zenithArrow = SpellDef(
    id: 'zenith_arrow',
    name: 'Flèche du zénith',
    description:
        'Flèche géante qui traverse tout, ralentit et révèle les ennemis touchés.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    range: 1125,
    radius: 26,
    speed: 1650,
    damage: 340,
    pierce: true,
    effect: StatusEffect.slow,
    effectPower: 0.45,
    effectDuration: 1.6,
  );

  // ---------------------------------------------------- Sylve beast form
  static const claw = SpellDef(
    id: 'claw',
    name: 'Griffes',
    description: 'Coup de griffes qui vole 20 % des dégâts.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 0.95,
    range: 115,
    angle: 110 * math.pi / 180,
    damage: 100,
    lifeSteal: 0.2,
  );

  // -------------------------------------------------------------- Vesper
  static const glassDagger = SpellDef(
    id: 'glass_dagger',
    name: 'Dague de verre',
    description: 'Lance une dague de verre rapide.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.05,
    range: 300,
    damage: 94,
    radius: 11,
    speed: 1250,
  );
  static const mirage = SpellDef(
    id: 'mirage',
    name: 'Mirage',
    description:
        'Devient invisible 1,5 s et envoie un double qui court droit devant. '
        'Le double éclate au contact : 100 dégâts et ralentit de 40 %.',
    kind: SpellKind.decoy,
    aim: AimShape.line,
    cooldown: 11,
    mana: 30,
    range: 560,
    duration: 1.5,
    amount: 3,
    radius: 130,
    damage: 100,
    effect: StatusEffect.slow,
    effectPower: 0.4,
    effectDuration: 1.5,
  );
  static const shadowTrap = SpellDef(
    id: 'shadow_trap',
    name: "Piège d'ombre",
    description:
        'Pose un piège invisible (2 max). Il immobilise 1,2 s, inflige 122 dégâts '
        'et révèle la cible 3 s.',
    kind: SpellKind.trap,
    aim: AimShape.circle,
    cooldown: 7,
    mana: 25,
    range: 315,
    radius: 52,
    delay: 0.8,
    duration: 45,
    damage: 122,
    effect: StatusEffect.root,
    effectDuration: 1.2,
    count: 2,
  );
  static const smokeVeil = SpellDef(
    id: 'smoke_veil',
    name: "Nuée d'ombre",
    description:
        'Un nuage de fumée pendant 7 s : les ennemis dedans sont aveuglés, '
        'les alliés dedans sont invisibles de l\'extérieur.',
    kind: SpellKind.smoke,
    aim: AimShape.circle,
    range: 390,
    radius: 270,
    duration: 7,
    delay: 0.3,
  );

  // ------------------------------------------------ third spells (slot 5)
  static const emberOrb = SpellDef(
    id: 'ember_orb',
    name: 'Orbe de cendres',
    description: 'Orbe lente qui traverse les ennemis et applique Brûlure à chacun.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 8,
    mana: 30,
    range: 540,
    damage: 135,
    radius: 28,
    speed: 650,
    pierce: true,
  );
  static const frostLance = SpellDef(
    id: 'frost_lance',
    name: 'Lance de givre',
    description: 'Lance longue et précise : étourdit 0,9 s la cible touchée.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 9,
    mana: 35,
    range: 600,
    damage: 230,
    radius: 26,
    speed: 1150,
    effect: StatusEffect.stun,
    effectDuration: 0.9,
    windup: 0.2,
  );
  static const brambles = SpellDef(
    id: 'brambles',
    name: 'Ronces',
    description: 'Des ronces jaillissent après 0,5 s : dégâts et ralentissement de 45 %.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    cooldown: 8,
    mana: 28,
    range: 450,
    radius: 150,
    delay: 0.5,
    damage: 175,
    effect: StatusEffect.slow,
    effectPower: 0.45,
    effectDuration: 2,
  );
  static const voidKunai = SpellDef(
    id: 'void_kunai',
    name: 'Kunaï du néant',
    description: 'Lame lancée très vite : ralentit de 30 %. Idéal pour engager.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 6,
    mana: 18,
    range: 465,
    damage: 150,
    radius: 14,
    speed: 1400,
    effect: StatusEffect.slow,
    effectPower: 0.3,
    effectDuration: 1.5,
  );
  static const shockwave = SpellDef(
    id: 'shockwave',
    name: 'Onde de choc',
    description: 'Frappe le sol devant lui : dégâts et ralentissement de 40 %.',
    kind: SpellKind.cone,
    aim: AimShape.cone,
    cooldown: 8,
    mana: 25,
    range: 225,
    angle: 80 * math.pi / 180,
    damage: 95,
    effect: StatusEffect.slow,
    effectPower: 0.4,
    effectDuration: 1.5,
  );
  static const bindingArrow = SpellDef(
    id: 'binding_arrow',
    name: "Flèche d'entrave",
    description: 'Flèche lointaine qui immobilise 1,1 s la première cible.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 10,
    mana: 28,
    range: 615,
    damage: 90,
    radius: 16,
    speed: 1300,
    effect: StatusEffect.root,
    effectDuration: 1.1,
    windup: 0.2,
  );
  static const glassStep = SpellDef(
    id: 'glass_step',
    name: 'Pas de verre',
    description: 'Glissade éclair. Combinée au camouflage, garde la furtivité.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 7,
    mana: 20,
    range: 210,
    duration: 0.16,
  );

  // -------------------------------------------------------------- Hakon
  static const crossbow = SpellDef(
    id: 'crossbow',
    name: 'Carreau',
    description: "Carreau d'arbalète rapide : 80 dégâts.",
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.1,
    range: 350,
    damage: 80,
    radius: 11,
    speed: 1200,
  );
  static const jawTrap = SpellDef(
    id: 'jaw_trap',
    name: 'Piège à mâchoires',
    description:
        "Pose un piège caché (3 au plus) qui s'arme en 0,8 s et dure 60 s : 85 dégâts et "
        "immobilise 1,2 s. Visible des ennemis à moins de 120 unités ; leurs zones et coups le brisent.",
    kind: SpellKind.trap,
    aim: AimShape.circle,
    cooldown: 6,
    mana: 20,
    range: 285,
    radius: 52,
    delay: 0.8,
    duration: 60,
    damage: 85,
    effect: StatusEffect.root,
    effectDuration: 1.2,
    count: 3,
  );
  static const spikeMine = SpellDef(
    id: 'spike_mine',
    name: 'Mine à épines',
    description:
        "Pose une mine cachée (2 au plus). Au passage d'un ennemi, elle explose dans un rayon "
        "de 130 : 130 dégâts et ralentit de 40 % pendant 2 s.",
    kind: SpellKind.trap,
    aim: AimShape.circle,
    cooldown: 9,
    mana: 28,
    range: 315,
    radius: 52,
    delay: 0.8,
    duration: 60,
    damage: 120,
    effect: StatusEffect.slow,
    effectPower: 0.4,
    effectDuration: 2,
    count: 2,
    blastRadius: 130,
  );
  static const slipAway = SpellDef(
    id: 'slip_away',
    name: 'Dérobade',
    description:
        "Bond de 195 unités qui laisse un piège à mâchoires au point de départ "
        "(armé en 0,3 s, dure 12 s).",
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 11,
    mana: 20,
    range: 195,
    duration: 0.2,
    mech: SpellMech.trapDrop,
  );
  static const greatHunt = SpellDef(
    id: 'great_hunt',
    name: 'Grande battue',
    description:
        "Six pièges en cercle (rayon 190) autour du point visé. Armés en 0,7 s, ils durent 8 s : "
        "90 dégâts et immobilisent 1 s chacun.",
    kind: SpellKind.trap,
    aim: AimShape.circle,
    range: 390,
    radius: 52,
    delay: 0.7,
    duration: 8,
    damage: 90,
    effect: StatusEffect.root,
    effectDuration: 1.0,
    count: 6,
    length: 190,
    mech: SpellMech.trapRing,
  );

  // -------------------------------------------------------------- Morga
  static const flail = SpellDef(
    id: 'flail',
    name: 'Fléau',
    description: 'Coup de fléau sur une cible : 100 dégâts.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 1.15,
    range: 125,
    angle: 100 * math.pi / 180,
    damage: 100,
  );
  static const grapple = SpellDef(
    id: 'grapple',
    name: 'Grappin',
    description:
        "Lance un crochet (après 0,25 s) : 90 dégâts et attire le premier ennemi devant elle. "
        "Sur un mur, c'est elle qui s'y hisse et le délai est réduit de moitié. "
        "Les monstres, les doubles et les barrières l'arrêtent.",
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 8,
    mana: 30,
    range: 420,
    damage: 90,
    radius: 16,
    speed: 1300,
    windup: 0.25,
    pull: 90,
    mech: SpellMech.hook,
  );
  static const chainSweep = SpellDef(
    id: 'chain_sweep',
    name: 'Balayage',
    description: 'Balaie un cône devant elle : 110 dégâts et repousse de 180 unités.',
    kind: SpellKind.cone,
    aim: AimShape.cone,
    cooldown: 9,
    mana: 25,
    range: 195,
    angle: 90 * math.pi / 180,
    damage: 110,
    knock: 180,
  );
  static const chainGuard = SpellDef(
    id: 'chain_guard',
    name: 'Garde enchaînée',
    description: 'Pendant 3 s : -40 % de dégâts subis et insensible aux déplacements forcés.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    cooldown: 12,
    duration: 3,
    amount2: 0.4,
    mech: SpellMech.unstoppable,
  );
  static const chainArena = SpellDef(
    id: 'chain_arena',
    name: 'Arène de chaînes',
    description:
        "Après 0,5 s, un cercle de chaînes (rayon 230) se dresse autour d'elle pendant 4 s. "
        "Il bloque les déplacements et les projectiles de tous ; seuls les sauts et les "
        "téléportations en sortent.",
    kind: SpellKind.blast,
    aim: AimShape.self,
    radius: 230,
    delay: 0.5,
    duration: 4,
    mech: SpellMech.arena,
  );

  // -------------------------------------------------------------- Rikko
  static const ricochetBolt = SpellDef(
    id: 'ricochet_bolt',
    name: 'Carreau ricochet',
    description: "Carreau de 104 dégâts sur 340 unités. Une attaque sur trois ricoche sur l'ennemi le plus proche.",
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.15,
    range: 340,
    damage: 104,
    radius: 10,
    speed: 1150,
  );
  static const bounceGrenade = SpellDef(
    id: 'bounce_grenade',
    name: 'Grenade rebondissante',
    description:
        "Grenade qui rebondit sur les murs et s'arrête au bout de 390 unités ou sur un ennemi. "
        "Elle explose 1 s après le lancer : 220 dégâts dans un rayon de 130.",
    kind: SpellKind.projectile,
    aim: AimShape.circle,
    cooldown: 6,
    mana: 28,
    range: 390,
    damage: 220,
    radius: 14,
    speed: 850,
    delay: 1.0,
    bounces: 4,
    blastRadius: 130,
    mech: SpellMech.grenade,
  );
  static const propulsor = SpellDef(
    id: 'propulsor',
    name: 'Propulseur',
    description:
        "S'envole sur 250 unités, par-dessus les murs. Au décollage : 90 dégâts et "
        "repousse de 150 dans un rayon de 110.",
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 10,
    mana: 25,
    range: 250,
    duration: 0.45,
    damage: 90,
    blastRadius: 110,
    knock: 150,
    mech: SpellMech.leap,
  );
  static const sawDisc = SpellDef(
    id: 'saw_disc',
    name: 'Disque scie',
    description:
        "Disque perçant sur 675 unités qui rebondit jusqu'à 3 fois : 125 dégâts, "
        "-25 % à chaque cible suivante.",
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 8,
    mana: 30,
    range: 675,
    damage: 125,
    radius: 18,
    speed: 900,
    pierce: true,
    bounces: 3,
    falloff: 0.25,
  );
  static const echoChamber = SpellDef(
    id: 'echo_chamber',
    name: "Chambre d'échos",
    description:
        "Tire 12 carreaux tout autour de lui (portée 525), qui rebondissent 2 fois : "
        "110 dégâts chacun, 4 au plus par cible.",
    kind: SpellKind.volley,
    aim: AimShape.self,
    range: 525,
    angle: 2 * math.pi * 11 / 12,
    damage: 110,
    radius: 14,
    speed: 1100,
    count: 12,
    bounces: 2,
    hitCap: 4,
  );

  // --------------------------------------------------------------- Vhar
  static const bloodAxes = SpellDef(
    id: 'blood_axes',
    name: 'Haches jumelles',
    description: 'Coup de haches sur une cible : 118 dégâts.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 1.05,
    range: 110,
    angle: 130 * math.pi / 180,
    damage: 118,
  );
  static const bloodLeap = SpellDef(
    id: 'blood_leap',
    name: 'Bond sanglant',
    description: 'Coûte 5 % des PV actuels. Bondit sur 240 unités : 140 dégâts et ralentit de 30 % pendant 1 s.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 7,
    range: 240,
    duration: 0.25,
    radius: 44,
    damage: 140,
    effect: StatusEffect.slow,
    effectPower: 0.3,
    effectDuration: 1,
    hpCost: 0.05,
  );
  static const whirlwind = SpellDef(
    id: 'whirlwind',
    name: 'Tourbillon',
    description: 'Coûte 5 % des PV actuels. Tournoie (rayon 150) : 160 dégâts, et soigne 30 PV par héros touché.',
    kind: SpellKind.cone,
    aim: AimShape.self,
    cooldown: 6,
    range: 150,
    angle: 2 * math.pi,
    damage: 160,
    healPerHit: 30,
    hpCost: 0.05,
  );
  static const bloodPact = SpellDef(
    id: 'blood_pact',
    name: 'Pacte',
    description:
        'Sacrifie 15 % des PV actuels. Pendant 4 s : +30 % de vitesse, et ses 3 prochaines '
        'attaques de base infligent +40 %.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    cooldown: 12,
    duration: 4,
    amount: 0.3,
    empowerBasic: 0.4,
    empowerCharges: 3,
    hpCost: 0.15,
  );
  static const deathDenied = SpellDef(
    id: 'death_denied',
    name: 'Refus de mourir',
    description: 'Pendant 4 s, ses PV ne peuvent pas tomber sous 1.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    duration: 4,
    mech: SpellMech.undying,
  );

  // ---------------------------------------------------------------- Nyx
  static const voidOrb = SpellDef(
    id: 'void_orb',
    name: 'Orbe du vide',
    description: 'Orbe de vide : 72 dégâts.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.2,
    range: 335,
    damage: 72,
    radius: 13,
    speed: 950,
  );
  static const transposition = SpellDef(
    id: 'transposition',
    name: 'Transposition',
    description:
        "Lance un éclat (après 0,2 s) : 120 dégâts, et échange sa place avec le premier ennemi, "
        "monstre ou double touché. Elle subit ensuite 25 % de dégâts en moins pendant 1,5 s.",
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 13,
    mana: 30,
    range: 490,
    damage: 120,
    radius: 16,
    speed: 1100,
    windup: 0.2,
    duration: 1.5,
    amount2: 0.25,
    mech: SpellMech.swap,
  );
  static const gravityWell = SpellDef(
    id: 'gravity_well',
    name: 'Puits de gravité',
    description:
        'Après 0,6 s, un puits (rayon 170) attire les ennemis de 150 unités vers son centre : '
        '220 dégâts et ralentit de 35 % pendant 1,5 s.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    cooldown: 8,
    mana: 28,
    range: 390,
    radius: 170,
    delay: 0.6,
    damage: 190,
    effect: StatusEffect.slow,
    effectPower: 0.35,
    effectDuration: 1.5,
    pull: 150,
  );
  static const fold = SpellDef(
    id: 'fold',
    name: 'Pli',
    description: "Se téléporte jusqu'à 180 unités.",
    kind: SpellKind.blink,
    aim: AimShape.circle,
    cooldown: 8,
    mana: 20,
    range: 180,
    radius: 30,
  );
  static const singularity = SpellDef(
    id: 'singularity',
    name: 'Singularité',
    description:
        'Ouvre une singularité (rayon 230) pendant 3 s. Chaque seconde, elle attire les ennemis '
        'de 90 unités et inflige 150 dégâts ; à la fin, 250 dégâts de plus à ceux restés dedans.',
    kind: SpellKind.rain,
    aim: AimShape.circle,
    range: 420,
    radius: 230,
    delay: 0.3,
    duration: 3,
    tick: 1.0,
    damage: 128,
    pull: 90,
    endDamage: 250,
  );

  /// 5v5 jungler (Wild Rift's Smite): true damage to a monster or a minion
  /// near the aimed point; 2 charges. Cast from the echo slot.
  static const smite = SpellDef(
    id: 'smite',
    name: 'Châtiment',
    description: 'Inflige de lourds dégâts bruts au monstre ou au sbire visé (960, puis 1600 et 2240 '
        'après 8 et 20 grands monstres) et soigne. 2 charges.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    range: 330,
    radius: 70,
    cooldown: 10,
  );

  /// 5v5 summoner spells (Wild Rift): Flash for everyone (slot 6), one more
  /// in the echo slot (slot 4; Smite for the jungler). Values on the 5v5
  /// scales (distances x0.6, health and damage x1.6, by level).
  static const flash = SpellDef(
    id: 'flash',
    name: 'Saut éclair',
    description: 'Se téléporte sur une courte distance dans la direction visée.',
    kind: SpellKind.blink,
    aim: AimShape.circle,
    range: 240,
    radius: 30,
    cooldown: 150,
  );
  static const ignite = SpellDef(
    id: 'ignite',
    name: 'Embrasement',
    description: 'Enflamme le champion ennemi visé : 112 à 656 dégâts bruts en 5 s (selon le niveau) '
        'et soins reçus réduits de 50 %.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    range: 360,
    radius: 90,
    cooldown: 90,
  );
  static const healSpell = SpellDef(
    id: 'heal',
    name: 'Soin',
    description: 'Soigne le héros et l\'allié le plus blessé à proximité de 144 à 552 PV (selon le niveau), '
        '+30 % de vitesse pendant 1 s.',
    kind: SpellKind.blast,
    aim: AimShape.self,
    range: 510,
    cooldown: 120,
  );
  static const barrierSpell = SpellDef(
    id: 'barrier',
    name: 'Barrière',
    description: 'Bouclier de 168 à 658 PV (selon le niveau) pendant 2 s.',
    kind: SpellKind.blast,
    aim: AimShape.self,
    cooldown: 90,
  );
  static const exhaust = SpellDef(
    id: 'exhaust',
    name: 'Fatigue',
    description: 'Le champion ennemi visé est ralenti de 30 % et inflige 35 % de dégâts en moins pendant 2,5 s.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    range: 390,
    radius: 90,
    cooldown: 105,
  );
  static const ghost = SpellDef(
    id: 'ghost',
    name: 'Fantôme',
    description: '+50 % de vitesse de déplacement, qui décroît jusqu\'à +20 % en 6 s.',
    kind: SpellKind.blast,
    aim: AimShape.self,
    cooldown: 90,
  );

  /// Second summoner spells offered in the 5v5 champion select.
  static const List<SpellDef> summoners = [ignite, healSpell, barrierSpell, exhaust, ghost, smite];

  // ------------------------------------------------------------ Dombart
  static const bellStrike = SpellDef(
    id: 'bell_strike',
    name: 'Coup de battant',
    description: 'Lourd coup de cloche sur une cible : 128 dégâts.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 1.3,
    range: 120,
    angle: 130 * math.pi / 180,
    damage: 128,
  );
  static const knell = SpellDef(
    id: 'knell',
    name: 'Glas',
    description: 'Fait sonner la cloche autour de lui (rayon 175) : 135 dégâts et ralentit de 35 % pendant 1,5 s.',
    kind: SpellKind.cone,
    aim: AimShape.self,
    cooldown: 7,
    mana: 22,
    range: 175,
    angle: 2 * math.pi,
    damage: 135,
    effect: StatusEffect.slow,
    effectPower: 0.35,
    effectDuration: 1.5,
  );
  static const bronzeStride = SpellDef(
    id: 'bronze_stride',
    name: 'Pas de bronze',
    description:
        'Pendant 3,5 s : +30 % de vitesse. Sa prochaine attaque de base inflige +70 % et ralentit de 40 % pendant 1,5 s.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    cooldown: 11,
    mana: 18,
    duration: 3.5,
    amount: 0.3,
    empowerBasic: 0.7,
    empowerSlow: 0.4,
    empowerSlowTime: 1.5,
  );
  static const bronzeMantle = SpellDef(
    id: 'bronze_mantle',
    name: "Chape d'airain",
    description: 'Se couvre de bronze : un bouclier de 170 PV pendant 4 s.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    cooldown: 13,
    mana: 20,
    duration: 4,
    amount: 170,
    mech: SpellMech.shield,
  );
  static const tocsin = SpellDef(
    id: 'tocsin',
    name: 'Tocsin',
    description:
        'Plante sa cloche : après 0,6 s, elle attire de 150 unités les ennemis dans un rayon de 250, '
        'inflige 200 dégâts et étourdit 0,7 s.',
    kind: SpellKind.blast,
    aim: AimShape.self,
    radius: 250,
    delay: 0.6,
    damage: 200,
    pull: 150,
    effect: StatusEffect.stun,
    effectDuration: 0.7,
  );

  // -------------------------------------------------------------- Zekka
  static const sickles = SpellDef(
    id: 'sickles',
    name: 'Faucilles',
    description: 'Coup de faucilles rapide sur une cible : 104 dégâts.',
    kind: SpellKind.melee,
    aim: AimShape.cone,
    cooldown: 0.95,
    range: 105,
    angle: 130 * math.pi / 180,
    damage: 104,
  );
  static const mantisLeap = SpellDef(
    id: 'mantis_leap',
    name: 'Bond de mante',
    description: 'Bondit sur 250 unités : 115 dégâts aux ennemis traversés. Sa prochaine attaque de base inflige +35 %.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 7,
    mana: 20,
    range: 250,
    duration: 0.2,
    radius: 42,
    damage: 115,
    empowerBasic: 0.35,
  );
  static const crescent = SpellDef(
    id: 'crescent',
    name: 'Croissant',
    description:
        'Fauche un demi-cercle devant elle (portée 175) : 150 dégâts, ralentit de 30 % pendant 1,2 s '
        'et la soigne de 30 PV par héros touché.',
    kind: SpellKind.cone,
    aim: AimShape.cone,
    cooldown: 6.5,
    mana: 25,
    range: 175,
    angle: math.pi,
    damage: 150,
    effect: StatusEffect.slow,
    effectPower: 0.3,
    effectDuration: 1.2,
    healPerHit: 30,
  );
  static const sidestep = SpellDef(
    id: 'sidestep',
    name: 'Pas chassé',
    description: 'Glissade de 170 unités, puis Frénésie 3 s : +40 % de vitesse d\'attaque.',
    kind: SpellKind.dash,
    aim: AimShape.line,
    cooldown: 10,
    mana: 18,
    range: 170,
    duration: 0.15,
    frenzyTime: 3,
    frenzySpeed: 0.4,
  );
  static const quarry = SpellDef(
    id: 'quarry',
    name: 'Curée',
    description:
        "Fond sur un point à 320 unités, par-dessus les murs, et fauche tout autour (rayon 150) : "
        "240 dégâts, +50 % aux cibles sous 40 % de PV.",
    kind: SpellKind.blink,
    aim: AimShape.circle,
    range: 320,
    radius: 30,
    damage: 240,
    blastRadius: 150,
    amount: 0.5,
    mech: SpellMech.pounce,
  );

  // -------------------------------------------------------------- Lioba
  static const firefly = SpellDef(
    id: 'firefly',
    name: 'Luciole',
    description: 'Envoie une luciole : 74 dégâts.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.2,
    range: 300,
    damage: 74,
    radius: 11,
    speed: 950,
  );
  static const cocoon = SpellDef(
    id: 'cocoon',
    name: 'Cocon de lumière',
    description:
        "Enveloppe l'allié le plus proche du point visé (elle-même sinon) : un bouclier de 140 PV pendant 3,5 s.",
    kind: SpellKind.buff,
    aim: AimShape.circle,
    cooldown: 8,
    mana: 28,
    range: 420,
    radius: 150,
    duration: 3.5,
    amount: 140,
    mech: SpellMech.shield,
  );
  static const flight = SpellDef(
    id: 'flight',
    name: 'Envol',
    description:
        'Elle et ses alliés à moins de 260 unités gagnent +30 % de vitesse pendant 2,5 s et récupèrent 55 PV.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    cooldown: 12,
    mana: 25,
    radius: 260,
    duration: 2.5,
    amount: 0.3,
    healPerHit: 55,
    mech: SpellMech.rally,
  );
  static const lightBreath = SpellDef(
    id: 'light_breath',
    name: 'Souffle de lumière',
    description: 'Souffle un cône devant elle : 85 dégâts, repousse de 170 unités et ralentit de 30 % pendant 1 s.',
    kind: SpellKind.cone,
    aim: AimShape.cone,
    cooldown: 10,
    mana: 25,
    range: 230,
    angle: 80 * math.pi / 180,
    damage: 85,
    knock: 170,
    effect: StatusEffect.slow,
    effectPower: 0.3,
    effectDuration: 1.0,
  );
  static const swarm = SpellDef(
    id: 'swarm',
    name: 'Nuée protectrice',
    description:
        'Sa nuée enveloppe les alliés à moins de 320 unités : 150 PV rendus et un bouclier de 160 PV '
        'pendant 4 s. Les ennemis dans la nuée sont ralentis de 40 % pendant 1,5 s.',
    kind: SpellKind.buff,
    aim: AimShape.self,
    radius: 320,
    duration: 4,
    amount: 160,
    healPerHit: 150,
    effect: StatusEffect.slow,
    effectPower: 0.4,
    effectDuration: 1.5,
    mech: SpellMech.shield,
  );

  // --------------------------------------------------------------- Sumi
  static const inkDart = SpellDef(
    id: 'ink_dart',
    name: "Goutte d'encre",
    description: "Projette une goutte d'encre : 76 dégâts. Fait éclater la Tache d'encre.",
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 1.15,
    range: 285,
    damage: 76,
    radius: 11,
    speed: 1050,
  );
  static const quill = SpellDef(
    id: 'quill',
    name: 'Trait vif',
    description: 'Un trait de pinceau qui traverse les ennemis sur 470 unités : 135 dégâts. Tache les héros.',
    kind: SpellKind.projectile,
    aim: AimShape.line,
    cooldown: 5.5,
    mana: 24,
    range: 470,
    damage: 135,
    radius: 18,
    speed: 1250,
    pierce: true,
  );
  static const seal = SpellDef(
    id: 'seal',
    name: 'Sceau',
    description: 'Appose un sceau (rayon 115) : après 0,6 s, 110 dégâts et immobilise 1 s. Tache les héros.',
    kind: SpellKind.blast,
    aim: AimShape.circle,
    cooldown: 11,
    mana: 30,
    range: 400,
    radius: 115,
    delay: 0.6,
    damage: 110,
    effect: StatusEffect.root,
    effectDuration: 1.0,
  );
  static const inkStep = SpellDef(
    id: 'ink_step',
    name: "Pas d'encre",
    description: "Se téléporte jusqu'à 250 unités en laissant une flaque. Relancer dans les 3,5 s : revenir à la flaque.",
    kind: SpellKind.blink,
    aim: AimShape.circle,
    cooldown: 13,
    mana: 22,
    range: 250,
    radius: 30,
    recast: 3.5,
  );
  static const blackTide = SpellDef(
    id: 'black_tide',
    name: 'Déferlante',
    description:
        "Cinq vagues d'encre en éventail (portée 400) : 105 dégâts chacune, 3 au plus par cible. Tache les héros.",
    kind: SpellKind.volley,
    aim: AimShape.cone,
    range: 400,
    angle: 36 * math.pi / 180,
    damage: 105,
    radius: 13,
    speed: 1200,
    count: 5,
  );

  static const List<SpellDef> all = [
    fireball,
    flameDash,
    nova,
    meteorRain,
    iceShard,
    iceWall,
    frostCone,
    frostTomb,
    thorn,
    roots,
    bloom,
    wildForm,
    shadowBlade,
    shadowStep,
    veil,
    mark,
    hammerSwing,
    runicCharge,
    bulwark,
    earthquake,
    astralArrow,
    volley,
    tumble,
    zenithArrow,
    claw,
    glassDagger,
    mirage,
    shadowTrap,
    smokeVeil,
    emberOrb,
    frostLance,
    brambles,
    voidKunai,
    shockwave,
    bindingArrow,
    glassStep,
    // new heroes (appended)
    crossbow,
    jawTrap,
    spikeMine,
    slipAway,
    greatHunt,
    flail,
    grapple,
    chainSweep,
    chainGuard,
    chainArena,
    ricochetBolt,
    bounceGrenade,
    propulsor,
    sawDisc,
    echoChamber,
    bloodAxes,
    bloodLeap,
    whirlwind,
    bloodPact,
    deathDenied,
    voidOrb,
    transposition,
    gravityWell,
    fold,
    singularity,
    smite,
    flash,
    ignite,
    healSpell,
    barrierSpell,
    exhaust,
    ghost,
    // 5v5 roster (appended): Dombart, Zekka, Lioba, Sumi
    bellStrike,
    knell,
    bronzeStride,
    bronzeMantle,
    tocsin,
    sickles,
    mantisLeap,
    crescent,
    sidestep,
    quarry,
    firefly,
    cocoon,
    flight,
    lightBreath,
    swarm,
    inkDart,
    quill,
    seal,
    inkStep,
    blackTide,
  ];

  static final Map<String, int> _index = {
    for (var i = 0; i < all.length; i++) all[i].id: i,
  };

  static int indexOf(SpellDef s) => _index[s.id]!;
  static SpellDef byIndex(int i) => all[i.clamp(0, all.length - 1)];
}
