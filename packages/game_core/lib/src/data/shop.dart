/// In-match shop (Wild Rift style): components, completed items, default
/// builds per hero. Gold is earned by farming, kills, chests and time.
library;

/// Summed stats of an inventory (completed items include their
/// components' stats; nothing stacks twice).
class ItemStats {
  // Wild Rift stats.
  double ad = 0; // bonus attack damage (basics + physical spells)
  double ap = 0; // ability power (magic spells)
  double hp = 0;
  double speed = 0; // move speed fraction
  double abilityHaste = 0; // cooldowns x 100 / (100 + haste)
  double armor = 0; // vs physical damage: x 100 / (100 + armor)
  double mr = 0; // magic resist, vs magic damage
  double lethality = 0; // flat armor ignored
  double armorPen = 0; // armor fraction ignored
  double magicPen = 0; // flat magic resist ignored
  double omnivamp = 0; // heal from all damage dealt
  double lifesteal = 0; // heal from basic attacks
  double range = 0; // spell range fraction
  double crit = 0;
  double mana = 0;
  double manaRegen = 0;
  double monsterDamage = 0;
  double monsterReward = 0; // gold and XP from monsters
  double execute = 0; // bonus damage to heroes under 40 % HP
  double regenOutOfCombat = 0; // HP/s
  double lowHpShield = 0; // shield under 40 % HP, fraction of max HP
  double immolate = 0; // in combat: max HP fraction per second to enemies around
  double hpOnHit = 0; // basic attacks: + max HP fraction
  double attackSpeed = 0; // basic attack cooldown divided by (1 + this)
  double thirdHit = 0; // every third basic attack: + this fraction
  double basicSlow = 0; // basic attacks slow by this for 1 s
  double critDamage = 0; // extra crit bonus
  double pctOnHit = 0; // basic attacks: + target max HP fraction
  double splash = 0; // basic attacks also hit the nearest other enemy for this share
  double opener = 0; // first hit on a hero every 8 s: + this
  double stealthOnKill = 0; // seconds of stealth after a takedown
  double spellblade = 0; // after a spell, next basic: + this
  double amplify = 0; // multiplies all damage bonuses
  double spellSlow = 0; // spells slow by this for 1.5 s
  double spellPctHp = 0; // spells: + target max HP fraction (once a second)
  double thorns = 0; // basic damage taken sent back
  double antiBurst = 0; // a hit above 10 % max HP is cut by this beyond
  double firstHitReduction = 0; // first hero hit taken out of combat
  double speedOutOfCombat = 0;
  double ultCooldown = 0; // seconds
  bool secondWind = false; // once per match: a lethal hit leaves 1 HP
  bool blink = false; // active: short teleport
  double overhealShield = 0; // lifesteal beyond max HP becomes a shield (cap: max HP fraction)
  double spellBurn = 0; // spells burn heroes: max HP fraction per second for 3 s
  double manaPower = 0; // + damage per max mana point (capped at 20 %)
  double ultRefund = 0; // casting the ultimate cuts the spells' cooldowns by this
  double thornSlow = 0; // thorns also slow the attacker by this for 1 s
  double trophyStacks = 0; // max power from monster kills (+1 %) and takedowns (+3 %)

  void clear() {
    ad = ap = hp = speed = abilityHaste = armor = mr = lethality = armorPen = magicPen = omnivamp = lifesteal = range = crit = 0;
    mana = manaRegen = monsterDamage = monsterReward = execute = 0;
    regenOutOfCombat = lowHpShield = firstHitReduction = speedOutOfCombat = ultCooldown = 0;
    immolate = hpOnHit = attackSpeed = thirdHit = basicSlow = 0;
    critDamage = pctOnHit = splash = opener = stealthOnKill = spellblade = amplify = spellSlow = spellPctHp = thorns = antiBurst = 0;
    secondWind = false;
    blink = false;
    overhealShield = spellBurn = manaPower = ultRefund = thornSlow = trophyStacks = 0;
  }

  void add(ShopItemDef d) {
    ad += d.ad;
    ap += d.ap;
    hp += d.hp;
    speed += d.speed;
    abilityHaste += d.abilityHaste;
    armor += d.armor;
    mr += d.mr;
    lethality += d.lethality;
    armorPen += d.armorPen;
    magicPen += d.magicPen;
    omnivamp += d.omnivamp;
    lifesteal += d.lifesteal;
    range += d.range;
    crit += d.crit;
    mana += d.mana;
    manaRegen += d.manaRegen;
    monsterDamage += d.monsterDamage;
    monsterReward += d.monsterReward;
    execute += d.execute;
    regenOutOfCombat += d.regenOutOfCombat;
    lowHpShield += d.lowHpShield;
    immolate += d.immolate;
    hpOnHit += d.hpOnHit;
    attackSpeed += d.attackSpeed;
    thirdHit += d.thirdHit;
    basicSlow += d.basicSlow;
    critDamage += d.critDamage;
    pctOnHit += d.pctOnHit;
    splash += d.splash;
    opener += d.opener;
    stealthOnKill += d.stealthOnKill;
    spellblade += d.spellblade;
    amplify += d.amplify;
    spellSlow += d.spellSlow;
    spellPctHp += d.spellPctHp;
    thorns += d.thorns;
    antiBurst += d.antiBurst;
    firstHitReduction += d.firstHitReduction;
    speedOutOfCombat += d.speedOutOfCombat;
    ultCooldown += d.ultCooldown;
    secondWind |= d.secondWind;
    blink |= d.blink;
    overhealShield += d.overhealShield;
    spellBurn += d.spellBurn;
    manaPower += d.manaPower;
    ultRefund += d.ultRefund;
    thornSlow += d.thornSlow;
    trophyStacks += d.trophyStacks;
  }
}

class ShopItemDef {
  final String id;
  final String name;

  /// Unique effect text (stats are listed from the fields).
  final String unique;

  /// Own price: the total is this plus the components' totals.
  final int cost;

  /// Component ids (empty for a component).
  final List<String> from;

  final double ad, ap, hp, speed, abilityHaste, armor, mr, lethality, armorPen, magicPen, omnivamp, lifesteal, range, crit;
  final double mana, manaRegen, monsterDamage, monsterReward, execute;
  final double regenOutOfCombat, lowHpShield, firstHitReduction, speedOutOfCombat, ultCooldown;
  final double immolate, hpOnHit, attackSpeed, thirdHit, basicSlow;
  final double critDamage, pctOnHit, splash, opener, stealthOnKill, spellblade, amplify, spellSlow, spellPctHp, thorns, antiBurst;
  final bool secondWind, blink;
  final double overhealShield, spellBurn, manaPower, ultRefund, thornSlow, trophyStacks;

  /// Icon colour (ARGB) and glyph kind for the client.
  final int color;
  final int glyph;

  const ShopItemDef({
    required this.id,
    required this.name,
    this.unique = '',
    required this.cost,
    this.from = const [],
    this.ad = 0,
    this.ap = 0,
    this.hp = 0,
    this.speed = 0,
    this.abilityHaste = 0,
    this.armor = 0,
    this.mr = 0,
    this.lethality = 0,
    this.armorPen = 0,
    this.magicPen = 0,
    this.omnivamp = 0,
    this.lifesteal = 0,
    this.range = 0,
    this.crit = 0,
    this.mana = 0,
    this.manaRegen = 0,
    this.monsterDamage = 0,
    this.monsterReward = 0,
    this.execute = 0,
    this.regenOutOfCombat = 0,
    this.lowHpShield = 0,
    this.firstHitReduction = 0,
    this.speedOutOfCombat = 0,
    this.ultCooldown = 0,
    this.immolate = 0,
    this.hpOnHit = 0,
    this.attackSpeed = 0,
    this.thirdHit = 0,
    this.basicSlow = 0,
    this.critDamage = 0,
    this.pctOnHit = 0,
    this.splash = 0,
    this.opener = 0,
    this.stealthOnKill = 0,
    this.spellblade = 0,
    this.amplify = 0,
    this.spellSlow = 0,
    this.spellPctHp = 0,
    this.thorns = 0,
    this.antiBurst = 0,
    this.secondWind = false,
    this.blink = false,
    this.overhealShield = 0,
    this.spellBurn = 0,
    this.manaPower = 0,
    this.ultRefund = 0,
    this.thornSlow = 0,
    this.trophyStacks = 0,
    required this.color,
    required this.glyph,
  });

  bool get component => from.isEmpty;

  /// Shop sections this item is listed in (ItemRole bits).
  int get roles => ShopItems.roleOf[id] ?? ItemRole.other;
  int get index => ShopItems.indexOf(this);

  /// Total price (with components).
  int get total => cost + from.fold(0, (s, id) => s + ShopItems.byId(id).total);

  List<ShopItemDef> get components => [for (final id in from) ShopItems.byId(id)];

  /// Stat lines, French, for tooltips and the shop.
  List<String> get statLines {
    String pct(double v) => '${(v * 100).round()} %';
    return [
      if (ad > 0) '+${ad.round()} dégâts d\'attaque',
      if (ap > 0) '+${ap.round()} puissance',
      if (attackSpeed > 0) '+${pct(attackSpeed)} de vitesse d\'attaque',
      if (crit > 0) '+${pct(crit)} de chances de coup critique',
      if (hp > 0) '+${hp.round()} PV',
      if (armor > 0) '+${armor.round()} armure',
      if (mr > 0) '+${mr.round()} résistance magique',
      if (abilityHaste > 0) '+${abilityHaste.round()} accélération de compétence',
      if (lethality > 0) '+${lethality.round()} létalité',
      if (armorPen > 0) '${pct(armorPen)} de pénétration d\'armure',
      if (magicPen > 0) '+${magicPen.round()} pénétration magique',
      if (lifesteal > 0) '${pct(lifesteal)} de vol de vie',
      if (omnivamp > 0) '${pct(omnivamp)} d\'omnivampirisme',
      if (speed > 0) '+${pct(speed)} de vitesse de déplacement',
      if (range > 0) '+${pct(range)} de portée',
      if (mana > 0) '+${mana.round()} mana',
      if (manaRegen > 0) '+${pct(manaRegen)} de régénération de mana',
      if (ultCooldown > 0) '-${ultCooldown.round()} s de délai de l\'ultime',
    ];
  }
}

/// Glyphs drawn by the client item icons.
/// Shop sections (bit flags: an item can sit in several).
abstract final class ItemRole {
  static const adc = 1, assassin = 2, mage = 4, tank = 8, other = 16;
  static const List<(int, String)> sections = [
    (adc, 'TIREURS'),
    (assassin, 'ASSASSINS'),
    (mage, 'MAGES'),
    (tank, 'TANKS'),
    (other, 'DIVERS'),
  ];
}

abstract final class ItemGlyph {
  static const tome = 0, crystal = 1, boots = 2, hourglass = 3, plate = 4, fang = 5;
  static const grimoire = 6, blade = 7, lens = 8, heart = 9, cuirass = 10, cloak = 11;
  static const stormBoots = 12, goldenGlass = 13, staff = 14, trophy = 15, wings = 16, shard = 17;
}

class ShopItems {
  // ---- components
  static const tome = ShopItemDef(
      id: 'tome',
      name: "Tome d'apprenti",
      cost: 170,
      ap: 30,
      color: 0xFFB06CFF,
      glyph: ItemGlyph.tome);
  static const crystal = ShopItemDef(
      id: 'crystal',
      name: 'Cristal de vie',
      cost: 150,
      hp: 160,
      color: 0xFFFF5C7A,
      glyph: ItemGlyph.crystal);
  static const boots = ShopItemDef(
      id: 'boots', name: 'Bottes', cost: 140, speed: 0.05, color: 0xFFC9A26A, glyph: ItemGlyph.boots);
  static const glass = ShopItemDef(
      id: 'glass',
      name: 'Sablier fêlé',
      cost: 160,
      abilityHaste: 8,
      color: 0xFF7FD8FF,
      glyph: ItemGlyph.hourglass);
  static const plate = ShopItemDef(
      id: 'plate',
      name: 'Plaque runique',
      cost: 170,
      armor: 15,
      color: 0xFF9DB4CC,
      glyph: ItemGlyph.plate);
  static const fang = ShopItemDef(
      id: 'fang',
      name: 'Croc',
      cost: 160,
      lifesteal: 0.06,
      color: 0xFFE8E0C8,
      glyph: ItemGlyph.fang);

  // ---- completed items
  static const grimoire = ShopItemDef(
      id: 'grimoire',
      name: 'Grimoire du brasier',
      unique: '+25 % de dégâts contre les héros sous 40 % de PV.',
      cost: 220,
      from: ['tome', 'tome'],
      ap: 100,
      execute: 0.25,
      color: 0xFFFF7A3C,
      glyph: ItemGlyph.grimoire);
  static const leechBlade = ShopItemDef(
      id: 'leech_blade',
      name: 'Lame sangsue',
      unique: 'Le vol de vie au-delà de tes PV max devient un bouclier (jusqu\'à 12 % de tes PV max).',
      cost: 210,
      from: ['long_sword', 'fang'],
      ad: 30,
      lifesteal: 0.15,
      attackSpeed: 0.12,
      overhealShield: 0.12,
      color: 0xFFE0344F,
      glyph: ItemGlyph.blade);
  static const lynxLens = ShopItemDef(
      id: 'lynx_lens',
      name: 'Lunette du lynx',
      unique: '+20 % de portée : tu touches de plus loin que tout le monde.',
      cost: 220,
      from: ['long_sword', 'boots'],
      ad: 20,
      speed: 0.05,
      range: 0.2,
      crit: 0.2,
      attackSpeed: 0.2,
      color: 0xFF5CF2C8,
      glyph: ItemGlyph.lens);
  static const golemHeart = ShopItemDef(
      id: 'golem_heart',
      name: 'Cœur de golem',
      unique: 'Hors combat, régénère 25 PV/s.',
      cost: 220,
      from: ['crystal', 'crystal'],
      hp: 550,
      regenOutOfCombat: 25,
      color: 0xFF8FD16A,
      glyph: ItemGlyph.heart);
  static const runicCuirass = ShopItemDef(
      id: 'runic_cuirass',
      name: 'Cuirasse runique',
      unique: 'Sous 40 % de PV : bouclier de 25 % de tes PV max (toutes les 30 s). Tes attaques de base infligent +3 % de tes PV max.',
      cost: 220,
      from: ['plate', 'crystal'],
      armor: 40,
      hp: 280,
      lowHpShield: 0.25,
      hpOnHit: 0.03,
      color: 0xFF6FA8FF,
      glyph: ItemGlyph.cuirass);
  static const watcherCloak = ShopItemDef(
      id: 'watcher_cloak',
      name: 'Manteau de braise',
      unique: 'En combat, brûle les ennemis autour de toi (220) : 3,5 % de tes PV max par seconde.',
      cost: 200,
      from: ['crystal', 'null_cloak'],
      mr: 40,
      hp: 420,
      immolate: 0.035,
      color: 0xFF8C7BFF,
      glyph: ItemGlyph.cloak);
  static const stormBoots = ShopItemDef(
      id: 'storm_boots',
      name: 'Bottes de tempête',
      unique: '+15 % de vitesse supplémentaire hors combat.',
      cost: 180,
      from: ['boots', 'boots'],
      speed: 0.16,
      speedOutOfCombat: 0.15,
      color: 0xFF4FC3FF,
      glyph: ItemGlyph.stormBoots);
  static const goldenGlass = ShopItemDef(
      id: 'golden_glass',
      name: 'Sablier doré',
      unique: 'Lancer ton ultime réduit de moitié le délai restant de tes sorts.',
      cost: 220,
      from: ['glass', 'glass'],
      abilityHaste: 25,
      ultCooldown: 20,
      ultRefund: 0.5,
      color: 0xFFFFD45C,
      glyph: ItemGlyph.goldenGlass);
  static const springStaff = ShopItemDef(
      id: 'spring_staff',
      name: 'Bâton de source',
      unique: 'Ton mana max te donne de la puissance : +5 % de ton mana max.',
      cost: 200,
      from: ['glass', 'tome'],
      ap: 50,
      abilityHaste: 12,
      mana: 60,
      manaRegen: 0.4,
      manaPower: 0.05,
      color: 0xFF5C9DFF,
      glyph: ItemGlyph.staff);
  static const hunterTrophy = ShopItemDef(
      id: 'hunter_trophy',
      name: 'Trophée du chasseur',
      unique: '+40 % de dégâts contre les monstres, +30 % d\'or et d\'XP des monstres. Chaque monstre tué : +1 % de dégâts, chaque élimination : +3 % (15 % max).',
      cost: 170,
      from: ['fang', 'boots'],
      monsterDamage: 0.4,
      monsterReward: 0.3,
      lifesteal: 0.06,
      speed: 0.05,
      trophyStacks: 0.15,
      color: 0xFFD9A441,
      glyph: ItemGlyph.trophy);
  static const secondWind = ShopItemDef(
      id: 'second_wind',
      name: 'Second souffle',
      unique: 'Une fois par partie, un coup mortel te laisse à 30 % de PV avec un bouclier de 300.',
      cost: 280,
      from: ['crystal', 'plate'],
      hp: 250,
      armor: 20,
      secondWind: true,
      color: 0xFFF2F2F2,
      glyph: ItemGlyph.wings);
  static const blinkShard = ShopItemDef(
      id: 'blink_shard',
      name: 'Éclat de translocation',
      unique: 'Actif : téléportation de 300 (délai 40 s).',
      cost: 260,
      from: ['boots', 'glass'],
      speed: 0.06,
      abilityHaste: 8,
      blink: true,
      color: 0xFFB8F1FF,
      glyph: ItemGlyph.shard);

  /// Network order: append only.
  static const dagger = ShopItemDef(
      id: 'dagger',
      name: 'Dague véloce',
      cost: 150,
      attackSpeed: 0.18,
      color: 0xFFF2C14E,
      glyph: ItemGlyph.blade);
  static const stormBow = ShopItemDef(
      id: 'storm_bow',
      name: 'Arc-tempête',
      unique: 'Une attaque de base sur trois inflige +80 % de dégâts.',
      cost: 230,
      from: ['dagger', 'dagger'],
      ad: 15,
      attackSpeed: 0.45,
      crit: 0.25,
      thirdHit: 0.8,
      color: 0xFF6FD3FF,
      glyph: ItemGlyph.lens);
  static const twilightBlade = ShopItemDef(
      id: 'twilight_blade',
      name: 'Lame du crépuscule',
      unique: 'Tes attaques de base ralentissent de 30 % pendant 1 s.',
      cost: 220,
      from: ['dagger', 'long_sword'],
      ad: 35,
      lethality: 10,
      attackSpeed: 0.12,
      basicSlow: 0.3,
      color: 0xFF9B6BFF,
      glyph: ItemGlyph.blade);

  static const critGem = ShopItemDef(
      id: 'crit_gem',
      name: 'Gemme acérée',
      cost: 160,
      crit: 0.12,
      color: 0xFFFF8A5C,
      glyph: ItemGlyph.shard);
  static const manaPearl = ShopItemDef(
      id: 'mana_pearl',
      name: 'Perle de mana',
      cost: 140,
      mana: 60,
      manaRegen: 0.25,
      color: 0xFF6A9BFF,
      glyph: ItemGlyph.crystal);
  static const dawnEdge = ShopItemDef(
      id: 'dawn_edge',
      name: "Lame de l'aube",
      unique: 'Tes coups critiques infligent +35 % de dégâts.',
      cost: 230,
      from: ['crit_gem', 'long_sword'],
      ad: 35,
      crit: 0.3,
      critDamage: 0.35,
      color: 0xFFFFD27A,
      glyph: ItemGlyph.blade);
  static const ruinBow = ShopItemDef(
      id: 'ruin_bow',
      name: 'Arc de la ruine',
      unique: 'Attaques de base : +4 % des PV max de la cible (40 max contre les monstres). Fait fondre les tanks.',
      cost: 220,
      from: ['dagger', 'fang'],
      attackSpeed: 0.35,
      lifesteal: 0.1,
      armorPen: 0.25,
      pctOnHit: 0.04,
      color: 0xFFE0302A,
      glyph: ItemGlyph.fang);
  static const galeBow = ShopItemDef(
      id: 'gale_bow',
      name: 'Arc des rafales',
      unique: "Tes attaques de base touchent aussi l'ennemi le plus proche de la cible (50 % des dégâts).",
      cost: 210,
      from: ['dagger', 'boots'],
      attackSpeed: 0.35,
      crit: 0.2,
      speed: 0.07,
      splash: 0.5,
      color: 0xFFB8F0FF,
      glyph: ItemGlyph.wings);
  static const nightFang = ShopItemDef(
      id: 'night_fang',
      name: 'Croc de minuit',
      unique: 'Ton premier coup sur un héros inflige +60 % de dégâts (toutes les 8 s).',
      cost: 230,
      from: ['crit_gem', 'long_sword'],
      ad: 40,
      lethality: 12,
      crit: 0.12,
      opener: 0.6,
      color: 0xFF8E5CFF,
      glyph: ItemGlyph.fang);
  static const stalkerVeil = ShopItemDef(
      id: 'stalker_veil',
      name: 'Voile du traqueur',
      unique: "Après une élimination : invisible 3 s, et l'Écho de mort ne te révèle pas.",
      cost: 210,
      from: ['fang', 'boots'],
      ad: 30,
      lethality: 8,
      speed: 0.08,
      lifesteal: 0.05,
      stealthOnKill: 3,
      color: 0xFF5C6B8A,
      glyph: ItemGlyph.cloak);
  static const runeBlade = ShopItemDef(
      id: 'rune_blade',
      name: 'Lame runique',
      unique: 'Après un sort, ta prochaine attaque de base (dans les 3 s) inflige +100 % de dégâts.',
      cost: 220,
      from: ['tome', 'glass'],
      ad: 15,
      ap: 40,
      abilityHaste: 10,
      spellblade: 1.0,
      color: 0xFF5CE0FF,
      glyph: ItemGlyph.blade);
  static const archCrown = ShopItemDef(
      id: 'arch_crown',
      name: "Couronne de l'archimage",
      unique: 'Ta puissance totale est augmentée de 20 %.',
      cost: 250,
      from: ['tome', 'mana_pearl'],
      ap: 80,
      mana: 60,
      amplify: 0.2,
      color: 0xFFFFB347,
      glyph: ItemGlyph.grimoire);
  static const frostScepter = ShopItemDef(
      id: 'frost_scepter',
      name: 'Sceptre de givre',
      unique: 'Tes sorts ralentissent de 30 % pendant 1,5 s.',
      cost: 220,
      from: ['crystal', 'tome'],
      ap: 50,
      hp: 240,
      spellSlow: 0.3,
      color: 0xFF9BE8FF,
      glyph: ItemGlyph.staff);
  static const tormentStaff = ShopItemDef(
      id: 'torment_staff',
      name: 'Bâton du tourment',
      unique: 'Tes sorts brûlent les héros : 1,5 % de leurs PV max par seconde pendant 3 s.',
      cost: 220,
      from: ['tome', 'mana_pearl'],
      ap: 60,
      magicPen: 12,
      manaRegen: 0.3,
      spellBurn: 0.015,
      color: 0xFFE0603A,
      glyph: ItemGlyph.staff);
  static const thornMail = ShopItemDef(
      id: 'thorn_mail',
      name: "Cotte d'épines",
      unique: "Renvoie 40 % des dégâts d'attaque de base reçus à l'attaquant et le ralentit de 15 % pendant 1 s.",
      cost: 220,
      from: ['plate', 'plate'],
      hp: 200,
      armor: 55,
      thorns: 0.4,
      thornSlow: 0.15,
      color: 0xFF6FA86A,
      glyph: ItemGlyph.cuirass);
  static const colossusAegis = ShopItemDef(
      id: 'colossus_aegis',
      name: 'Égide du colosse',
      unique: 'Un coup qui dépasse 10 % de tes PV max est réduit de 45 % au-delà.',
      cost: 220,
      from: ['plate', 'crystal'],
      hp: 420,
      armor: 20,
      mr: 20,
      antiBurst: 0.45,
      color: 0xFFC9B27A,
      glyph: ItemGlyph.heart);

  static const longSword = ShopItemDef(
      id: 'long_sword',
      name: 'Épée longue',
      cost: 160,
      ad: 15,
      color: 0xFFE8D7B0,
      glyph: ItemGlyph.blade);
  static const nullCloak = ShopItemDef(
      id: 'null_cloak',
      name: 'Cape anti-magie',
      cost: 170,
      mr: 15,
      color: 0xFF9C8CFF,
      glyph: ItemGlyph.cloak);

  // New items go at the end (item indices are on the wire).

  // ---- 5v5 additions: class boots, mage, support, fighter and tank items
  static const ironGreaves = ShopItemDef(
      id: 'iron_greaves', name: 'Grèves de fer', cost: 300, from: ['boots'],
      speed: 0.11, armor: 25, color: 0xFF9DB4CC, glyph: ItemGlyph.boots);
  static const mysticTreads = ShopItemDef(
      id: 'mystic_treads', name: 'Semelles mystiques', cost: 300, from: ['boots'],
      speed: 0.11, mr: 25, color: 0xFF8C7CFF, glyph: ItemGlyph.boots);
  static const wakingBoots = ShopItemDef(
      id: 'waking_boots', name: "Bottes d'éveil", cost: 300, from: ['boots'],
      speed: 0.11, abilityHaste: 15, color: 0xFF7FD8FF, glyph: ItemGlyph.boots);
  static const furyBoots = ShopItemDef(
      id: 'fury_boots', name: 'Bottes de furie', cost: 300, from: ['boots'],
      speed: 0.11, attackSpeed: 0.25, color: 0xFFFFB347, glyph: ItemGlyph.boots);
  static const arcaneBoots = ShopItemDef(
      id: 'arcane_boots', name: 'Bottes arcaniques', cost: 300, from: ['boots'],
      speed: 0.11, magicPen: 12, color: 0xFFC77DFF, glyph: ItemGlyph.boots);
  static const gluttonBoots = ShopItemDef(
      id: 'glutton_boots', name: 'Bottes voraces', cost: 300, from: ['boots'],
      speed: 0.11, omnivamp: 0.06, color: 0xFFE0344F, glyph: ItemGlyph.boots);
  static const voidScepter = ShopItemDef(
      id: 'void_scepter',
      name: 'Sceptre du néant',
      unique: 'Ignore 25 de résistance magique : fait pour percer les tanks.',
      cost: 210,
      from: ['tome', 'null_cloak'],
      ap: 70,
      magicPen: 25,
      color: 0xFF7A4CFF,
      glyph: ItemGlyph.staff);
  static const cascadeStaff = ShopItemDef(
      id: 'cascade_staff',
      name: 'Bâton des cascades',
      unique: 'Tes sorts infligent +3 % des PV max de la cible (une fois par seconde).',
      cost: 230,
      from: ['tome', 'mana_pearl'],
      ap: 75,
      mana: 60,
      manaRegen: 0.25,
      abilityHaste: 10,
      spellPctHp: 0.03,
      color: 0xFF4FD8E8,
      glyph: ItemGlyph.staff);
  static const soulLantern = ShopItemDef(
      id: 'soul_lantern',
      name: 'Lanterne des âmes',
      unique: 'Tes dégâts te soignent : 8 % d\'omnivampirisme.',
      cost: 230,
      from: ['tome', 'crystal'],
      ap: 60,
      hp: 200,
      abilityHaste: 10,
      omnivamp: 0.08,
      color: 0xFF5AE0A0,
      glyph: ItemGlyph.goldenGlass);
  static const dawnCenser = ShopItemDef(
      id: 'dawn_censer',
      name: "Encensoir de l'aube",
      unique: 'Pour les soutiens : sorts plus fréquents et mana abondant.',
      cost: 200,
      from: ['tome', 'glass'],
      ap: 45,
      abilityHaste: 20,
      manaRegen: 0.5,
      speed: 0.05,
      color: 0xFFFFE08A,
      glyph: ItemGlyph.goldenGlass);
  static const wardenLocket = ShopItemDef(
      id: 'warden_locket',
      name: 'Médaillon du gardien',
      unique: 'Robuste contre tous les dégâts, pour protéger l\'équipe en première ligne.',
      cost: 220,
      from: ['plate', 'null_cloak'],
      hp: 200,
      armor: 25,
      mr: 25,
      abilityHaste: 10,
      color: 0xFFE8C860,
      glyph: ItemGlyph.cuirass);
  static const titanHammer = ShopItemDef(
      id: 'titan_hammer',
      name: 'Marteau du titan',
      unique: 'Après un sort, ta prochaine attaque de base (dans les 3 s) inflige +60 % de dégâts.',
      cost: 230,
      from: ['long_sword', 'glass'],
      ad: 30,
      hp: 250,
      abilityHaste: 15,
      spellblade: 0.6,
      color: 0xFFB0B8C8,
      glyph: ItemGlyph.blade);
  static const bloodAxe = ShopItemDef(
      id: 'blood_axe',
      name: 'Hache sanglante',
      unique: 'Tes dégâts te soignent : 8 % d\'omnivampirisme.',
      cost: 230,
      from: ['long_sword', 'crystal'],
      ad: 40,
      hp: 250,
      omnivamp: 0.08,
      color: 0xFFC83030,
      glyph: ItemGlyph.blade);
  static const warlordPike = ShopItemDef(
      id: 'warlord_pike',
      name: 'Pique du seigneur de guerre',
      unique: 'Tes attaques de base infligent +2 % de tes PV max.',
      cost: 220,
      from: ['long_sword', 'plate'],
      ad: 25,
      hp: 300,
      armor: 25,
      hpOnHit: 0.02,
      color: 0xFFD08A3A,
      glyph: ItemGlyph.blade);
  static const spiritVeil = ShopItemDef(
      id: 'spirit_veil',
      name: 'Voile spirituel',
      unique: 'Hors combat, régénère 20 PV/s.',
      cost: 230,
      from: ['crystal', 'null_cloak'],
      hp: 380,
      mr: 45,
      abilityHaste: 10,
      regenOutOfCombat: 20,
      color: 0xFF6CE0C8,
      glyph: ItemGlyph.cloak);
  static const frostBastion = ShopItemDef(
      id: 'frost_bastion',
      name: 'Bastion de givre',
      unique: 'Renvoie 15 % des dégâts d\'attaque de base reçus et ralentit l\'attaquant de 20 % pendant 1 s.',
      cost: 240,
      from: ['plate', 'mana_pearl'],
      armor: 60,
      mana: 80,
      abilityHaste: 20,
      thorns: 0.15,
      thornSlow: 0.2,
      color: 0xFF9FE0FF,
      glyph: ItemGlyph.cuirass);

  static const List<ShopItemDef> all = [
    tome, crystal, boots, glass, plate, fang, //
    grimoire, leechBlade, lynxLens, golemHeart, runicCuirass, watcherCloak,
    stormBoots, goldenGlass, springStaff, hunterTrophy, secondWind, blinkShard,
    dagger, stormBow, twilightBlade,
    critGem, manaPearl, dawnEdge, ruinBow, galeBow, nightFang, stalkerVeil, runeBlade, archCrown, frostScepter,
    tormentStaff, thornMail, colossusAegis,
    longSword, nullCloak,
    ironGreaves, mysticTreads, wakingBoots, furyBoots, arcaneBoots, gluttonBoots,
    voidScepter, cascadeStaff, soulLantern, dawnCenser, wardenLocket,
    titanHammer, bloodAxe, warlordPike, spiritVeil, frostBastion,
  ];

  /// Shop sections of the completed items (default: DIVERS).
  static const Map<String, int> roleOf = {
    'grimoire': ItemRole.mage,
    'leech_blade': ItemRole.adc | ItemRole.assassin,
    'lynx_lens': ItemRole.adc,
    'golem_heart': ItemRole.tank,
    'runic_cuirass': ItemRole.tank,
    'watcher_cloak': ItemRole.tank,
    'golden_glass': ItemRole.mage,
    'spring_staff': ItemRole.mage,
    'storm_bow': ItemRole.adc,
    'twilight_blade': ItemRole.assassin,
    'dawn_edge': ItemRole.adc | ItemRole.assassin,
    'ruin_bow': ItemRole.adc,
    'gale_bow': ItemRole.adc,
    'night_fang': ItemRole.assassin,
    'stalker_veil': ItemRole.assassin,
    'rune_blade': ItemRole.assassin | ItemRole.mage,
    'arch_crown': ItemRole.mage,
    'frost_scepter': ItemRole.mage | ItemRole.tank,
    'torment_staff': ItemRole.mage,
    'thorn_mail': ItemRole.tank,
    'colossus_aegis': ItemRole.tank,
    'iron_greaves': ItemRole.tank | ItemRole.other,
    'mystic_treads': ItemRole.tank | ItemRole.other,
    'waking_boots': ItemRole.mage | ItemRole.other,
    'fury_boots': ItemRole.adc | ItemRole.other,
    'arcane_boots': ItemRole.mage | ItemRole.other,
    'glutton_boots': ItemRole.assassin | ItemRole.other,
    'void_scepter': ItemRole.mage,
    'cascade_staff': ItemRole.mage,
    'soul_lantern': ItemRole.mage,
    'dawn_censer': ItemRole.mage | ItemRole.other,
    'warden_locket': ItemRole.tank | ItemRole.other,
    'titan_hammer': ItemRole.assassin | ItemRole.tank,
    'blood_axe': ItemRole.assassin | ItemRole.tank,
    'warlord_pike': ItemRole.tank | ItemRole.assassin,
    'spirit_veil': ItemRole.tank,
    'frost_bastion': ItemRole.tank,
  };

  static final Map<String, int> _index = {for (var i = 0; i < all.length; i++) all[i].id: i};
  static int indexOf(ShopItemDef d) => _index[d.id]!;
  static ShopItemDef byIndex(int i) => all[i.clamp(0, all.length - 1)];
  static ShopItemDef byId(String id) => all[_index[id]!];
  static bool valid(int i) => i >= 0 && i < all.length;

  static List<ShopItemDef> get completed => [for (final d in all) if (!d.component) d];

  /// Inventory size.
  static const int slots = 6;

  /// Blink active.
  static const double blinkRange = 300;
  static const double blinkCooldown = 40;

  /// Low-HP shield cooldown.
  static const double shieldCooldown = 30;

  /// Selling refunds this share of the total price.
  static const double sellRefund = 0.6;

  /// Potions bought in the shop (consumables): price, max carried.
  static const int healPotionCost = 90;
  static const int shieldPotionCost = 100;
  static const int maxPotions = 2;

  /// [PlayerInput.buy] codes: item index + 1; potions; -(slot + 1) sells.
  static const int buyHeal = 100;
  static const int buyShield = 101;

  /// Build styles by hero index: (name, completed item ids in order). The
  /// first one is the default; bots pick one per match.
  static const List<List<(String, List<String>)>> presets = [
    [ // Pyra
      ('Explosif', ['arch_crown', 'arcane_boots', 'grimoire', 'cascade_staff', 'void_scepter', 'second_wind']),
      ('Anti-tank', ['torment_staff', 'arcane_boots', 'void_scepter', 'arch_crown', 'spring_staff', 'golden_glass']),
      ('Contrôle', ['frost_scepter', 'waking_boots', 'spring_staff', 'golden_glass', 'colossus_aegis', 'arch_crown']),
    ],
    [ // Glacius
      ('Contrôle', ['frost_scepter', 'waking_boots', 'spring_staff', 'golden_glass', 'runic_cuirass', 'soul_lantern']),
      ('Explosif', ['arch_crown', 'arcane_boots', 'grimoire', 'cascade_staff', 'golden_glass', 'void_scepter']),
      ('Tenace', ['frost_scepter', 'mystic_treads', 'colossus_aegis', 'golden_glass', 'warden_locket', 'soul_lantern']),
    ],
    [ // Sylve
      ('Hybride', ['rune_blade', 'waking_boots', 'frost_scepter', 'golem_heart', 'golden_glass', 'runic_cuirass']),
      ('Soutien', ['dawn_censer', 'waking_boots', 'frost_scepter', 'warden_locket', 'spring_staff', 'golden_glass']),
      ('Sauvage', ['rune_blade', 'leech_blade', 'hunter_trophy', 'glutton_boots', 'golem_heart', 'runic_cuirass']),
    ],
    [ // Umbra
      ('Explosif', ['night_fang', 'glutton_boots', 'twilight_blade', 'dawn_edge', 'second_wind', 'stalker_veil']),
      ('Traque', ['twilight_blade', 'stalker_veil', 'storm_boots', 'leech_blade', 'colossus_aegis', 'night_fang']),
      ('Mixte', ['night_fang', 'blood_axe', 'stalker_veil', 'glutton_boots', 'second_wind', 'leech_blade']),
    ],
    [ // Brann
      ('Brûlure', ['watcher_cloak', 'iron_greaves', 'golem_heart', 'runic_cuirass', 'warden_locket', 'thorn_mail']),
      ('Anti-tireurs', ['thorn_mail', 'iron_greaves', 'frost_bastion', 'runic_cuirass', 'golem_heart', 'watcher_cloak']),
      ('Anti-assassins', ['colossus_aegis', 'mystic_treads', 'spirit_veil', 'runic_cuirass', 'warden_locket', 'second_wind']),
    ],
    [ // Kael
      ('Critique', ['storm_bow', 'fury_boots', 'dawn_edge', 'lynx_lens', 'leech_blade', 'second_wind']),
      ('Anti-tank', ['ruin_bow', 'fury_boots', 'storm_bow', 'lynx_lens', 'leech_blade', 'dawn_edge']),
      ('Rafales', ['gale_bow', 'fury_boots', 'storm_bow', 'dawn_edge', 'leech_blade', 'blink_shard']),
    ],
    [ // Vesper
      ('Embuscade', ['night_fang', 'glutton_boots', 'twilight_blade', 'dawn_edge', 'second_wind', 'stalker_veil']),
      ('Traque', ['twilight_blade', 'stalker_veil', 'rune_blade', 'storm_boots', 'second_wind', 'night_fang']),
      ('Critique', ['dawn_edge', 'fury_boots', 'storm_bow', 'lynx_lens', 'stalker_veil', 'second_wind']),
    ],
    [ // Hakon
      ('Critique', ['storm_bow', 'fury_boots', 'dawn_edge', 'lynx_lens', 'leech_blade', 'golem_heart']),
      ('Anti-tank', ['ruin_bow', 'fury_boots', 'storm_bow', 'lynx_lens', 'leech_blade', 'second_wind']),
      ('Rafales', ['gale_bow', 'fury_boots', 'dawn_edge', 'storm_bow', 'leech_blade', 'blink_shard']),
    ],
    [ // Morga
      ('Brûlure', ['watcher_cloak', 'iron_greaves', 'warlord_pike', 'golem_heart', 'runic_cuirass', 'colossus_aegis']),
      ('Anti-tireurs', ['thorn_mail', 'iron_greaves', 'frost_bastion', 'golem_heart', 'runic_cuirass', 'watcher_cloak']),
      ('Anti-assassins', ['colossus_aegis', 'mystic_treads', 'spirit_veil', 'golem_heart', 'runic_cuirass', 'thorn_mail']),
    ],
    [ // Rikko
      ('Anti-tank', ['ruin_bow', 'fury_boots', 'storm_bow', 'lynx_lens', 'blink_shard', 'leech_blade']),
      ('Rafales', ['gale_bow', 'fury_boots', 'storm_bow', 'leech_blade', 'second_wind', 'dawn_edge']),
      ('Hybride', ['rune_blade', 'ruin_bow', 'lynx_lens', 'titan_hammer', 'second_wind', 'storm_boots']),
    ],
    [ // Vhar
      ('Explosif', ['night_fang', 'glutton_boots', 'blood_axe', 'twilight_blade', 'second_wind', 'colossus_aegis']),
      ('Combattant', ['titan_hammer', 'iron_greaves', 'blood_axe', 'warlord_pike', 'colossus_aegis', 'runic_cuirass']),
      ('Traque', ['stalker_veil', 'night_fang', 'twilight_blade', 'glutton_boots', 'golem_heart', 'leech_blade']),
    ],
    [ // Nyx
      ('Explosif', ['arch_crown', 'arcane_boots', 'grimoire', 'cascade_staff', 'golden_glass', 'void_scepter']),
      ('Contrôle', ['frost_scepter', 'waking_boots', 'spring_staff', 'golden_glass', 'colossus_aegis', 'blink_shard']),
      ('Anti-tank', ['torment_staff', 'arcane_boots', 'void_scepter', 'arch_crown', 'spring_staff', 'golden_glass']),
    ],
    [ // Dombart
      ('Colosse', ['twilight_blade', 'golem_heart', 'runic_cuirass', 'storm_boots', 'colossus_aegis', 'leech_blade']),
      ('Anti-tireurs', ['thorn_mail', 'golem_heart', 'twilight_blade', 'storm_boots', 'runic_cuirass', 'second_wind']),
      ('Brûlure', ['watcher_cloak', 'golem_heart', 'runic_cuirass', 'storm_boots', 'twilight_blade', 'colossus_aegis']),
    ],
    [ // Zekka
      ('Traque', ['twilight_blade', 'night_fang', 'leech_blade', 'storm_boots', 'second_wind', 'stalker_veil']),
      ('Combattante', ['twilight_blade', 'leech_blade', 'colossus_aegis', 'runic_cuirass', 'storm_boots', 'golem_heart']),
      ('Explosif', ['night_fang', 'twilight_blade', 'dawn_edge', 'storm_boots', 'second_wind', 'stalker_veil']),
    ],
    [ // Lioba
      ('Soutien', ['spring_staff', 'golden_glass', 'frost_scepter', 'colossus_aegis', 'golem_heart', 'runic_cuirass']),
      ('Contrôle', ['frost_scepter', 'spring_staff', 'golden_glass', 'runic_cuirass', 'second_wind', 'golem_heart']),
      ('Pouvoir', ['arch_crown', 'spring_staff', 'golden_glass', 'grimoire', 'second_wind', 'frost_scepter']),
    ],
    [ // Sumi
      ('Explosif', ['arch_crown', 'grimoire', 'spring_staff', 'golden_glass', 'second_wind', 'torment_staff']),
      ('Lame runique', ['rune_blade', 'arch_crown', 'grimoire', 'golden_glass', 'second_wind', 'spring_staff']),
      ('Anti-tank', ['torment_staff', 'arch_crown', 'spring_staff', 'golden_glass', 'second_wind', 'grimoire']),
    ],
  ];

  /// Preset builds of [hero] (fallback when the hero has none).
  static List<(String, List<String>)> presetsFor(int hero) =>
      hero >= 0 && hero < presets.length ? presets[hero] : [('Standard', fallbackBuild)];

  /// Preset [k] of [hero] as item indexes.
  static List<int> presetBuild(int hero, int k) {
    final ps = presetsFor(hero);
    return [for (final id in ps[k % ps.length].$2) _index[id]!];
  }

  static const List<String> fallbackBuild = ['grimoire', 'golem_heart', 'storm_boots', 'golden_glass', 'second_wind', 'runic_cuirass'];

  static List<int> defaultBuild(int hero) => presetBuild(hero, 0);

  /// Gold still needed to buy [d] given the [inv] (owned components count).
  static int costFor(ShopItemDef d, List<int> inv) {
    if (d.component) return d.cost;
    final owned = [for (final i in inv) if (i >= 0) i];
    var c = d.cost;
    for (final comp in d.components) {
      final k = owned.indexOf(comp.index);
      if (k >= 0) {
        owned.removeAt(k);
      } else {
        c += comp.total;
      }
    }
    return c;
  }

  /// Slots used after buying [d] (owned components are consumed).
  static int slotsAfter(ShopItemDef d, List<int> inv) {
    var used = inv.where((i) => i >= 0).length;
    if (!d.component) {
      final owned = [for (final i in inv) if (i >= 0) i];
      for (final comp in d.components) {
        final k = owned.indexOf(comp.index);
        if (k >= 0) {
          owned.removeAt(k);
          used--;
        }
      }
    }
    return used + 1;
  }

  /// Can [d] be added to [inv] at all (slot room, no duplicate completed)?
  static bool canHold(ShopItemDef d, List<int> inv) =>
      slotsAfter(d, inv) <= slots && (d.component || !inv.contains(d.index));

  /// Quick buy: the next thing to buy for [build] given [inv] and [gold]
  /// (the whole next item when affordable, else its next missing
  /// component). Null when the build is complete.
  static ShopItemDef? nextFor(List<int> build, List<int> inv, double gold) {
    for (final b in build) {
      if (!valid(b) || inv.contains(b)) continue;
      final d = all[b];
      if (d.component) return d;
      if (costFor(d, inv) <= gold && canHold(d, inv)) return d;
      // Next missing component (room permitting), else the whole item.
      final owned = [for (final i in inv) if (i >= 0) i];
      for (final comp in d.components) {
        final k = owned.indexOf(comp.index);
        if (k >= 0) {
          owned.removeAt(k);
          continue;
        }
        if (canHold(comp, inv)) return comp;
        break;
      }
      return d;
    }
    return null;
  }
}
