/// Equipment categories (one slot each) and consumables.
enum ItemCategory { armor, vision, aim, power, speed, cooldown, consumable, augment }

enum Rarity { common, rare, epic }

enum ConsumableEffect { none, heal, shield, mana }

class ItemDef {
  final String id;
  final String name;
  final String description;
  final ItemCategory category;
  final Rarity rarity;

  /// Higher is better within a category.
  final int tier;

  /// Armor: shield points. Vision/aim/power/speed/cooldown: bonus fraction.
  /// Consumables: amount healed / shield given.
  final double value;

  final ConsumableEffect effect;

  /// Augments: index in [Items.augments] (-1 otherwise).
  final int aug;

  /// Signature augment of one hero (hero index), -1 = any hero.
  final int hero;

  /// Relic: one pick per match, offered at level 5 (choose 1 of 3).
  final bool relic;

  /// Levels this augment can reach.
  final int maxLevel;

  const ItemDef({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.rarity,
    required this.tier,
    required this.value,
    this.effect = ConsumableEffect.none,
    this.aug = -1,
    this.hero = -1,
    this.relic = false,
    this.maxLevel = 3,
  });

  bool get isConsumable => category == ItemCategory.consumable;
  bool get isAugment => category == ItemCategory.augment;

  int get index => Items.indexOf(this);
}

class Items {
  static const robe = ItemDef(
      id: 'robe',
      name: 'Robe enchantée',
      description: 'Bouclier de 120.',
      category: ItemCategory.armor,
      rarity: Rarity.common,
      tier: 1,
      value: 120);
  static const runicMail = ItemDef(
      id: 'runic_mail',
      name: 'Cotte runique',
      description: 'Bouclier de 240.',
      category: ItemCategory.armor,
      rarity: Rarity.rare,
      tier: 2,
      value: 240);
  static const aegis = ItemDef(
      id: 'aegis',
      name: 'Égide arcanique',
      description: 'Bouclier de 360.',
      category: ItemCategory.armor,
      rarity: Rarity.epic,
      tier: 3,
      value: 360);
  static const owlEye = ItemDef(
      id: 'owl_eye',
      name: 'Œil du hibou',
      description: 'Vision +15 %.',
      category: ItemCategory.vision,
      rarity: Rarity.rare,
      tier: 1,
      value: 0.15);
  static const astralLens = ItemDef(
      id: 'astral_lens',
      name: 'Lunette astrale',
      description: 'Vision +30 %.',
      category: ItemCategory.vision,
      rarity: Rarity.epic,
      tier: 2,
      value: 0.30);
  static const focus = ItemDef(
      id: 'focus',
      name: 'Focaliseur',
      description: 'Portée des sorts +15 %.',
      category: ItemCategory.aim,
      rarity: Rarity.rare,
      tier: 1,
      value: 0.15);
  static const precisionCrystal = ItemDef(
      id: 'precision_crystal',
      name: 'Cristal de précision',
      description: 'Portée des sorts +25 %.',
      category: ItemCategory.aim,
      rarity: Rarity.epic,
      tier: 2,
      value: 0.25);
  static const grimoire1 = ItemDef(
      id: 'grimoire_1',
      name: 'Grimoire I',
      description: 'Force adaptative : +15 dégâts d\'attaque ou +30 puissance.',
      category: ItemCategory.power,
      rarity: Rarity.common,
      tier: 1,
      value: 0.10);
  static const grimoire2 = ItemDef(
      id: 'grimoire_2',
      name: 'Grimoire II',
      description: 'Force adaptative : +30 dégâts d\'attaque ou +60 puissance.',
      category: ItemCategory.power,
      rarity: Rarity.rare,
      tier: 2,
      value: 0.20);
  static const grimoire3 = ItemDef(
      id: 'grimoire_3',
      name: 'Grimoire III',
      description: 'Force adaptative : +45 dégâts d\'attaque ou +90 puissance.',
      category: ItemCategory.power,
      rarity: Rarity.epic,
      tier: 3,
      value: 0.30);
  static const windBoots = ItemDef(
      id: 'wind_boots',
      name: 'Bottes de vent',
      description: 'Vitesse +8 %.',
      category: ItemCategory.speed,
      rarity: Rarity.common,
      tier: 1,
      value: 0.08);
  static const stormBoots = ItemDef(
      id: 'storm_boots',
      name: 'Bottes de tempête',
      description: 'Vitesse +15 %.',
      category: ItemCategory.speed,
      rarity: Rarity.rare,
      tier: 2,
      value: 0.15);
  static const hourglass = ItemDef(
      id: 'hourglass',
      name: 'Sablier',
      description: 'Accélération de compétence +14.',
      category: ItemCategory.cooldown,
      rarity: Rarity.rare,
      tier: 1,
      value: 1.0);
  static const goldenHourglass = ItemDef(
      id: 'golden_hourglass',
      name: 'Sablier doré',
      description: 'Accélération de compétence +28.',
      category: ItemCategory.cooldown,
      rarity: Rarity.epic,
      tier: 2,
      value: 2.0);
  static const healPotion = ItemDef(
      id: 'heal_potion',
      name: 'Potion de soin',
      description: 'Rend 300 PV.',
      category: ItemCategory.consumable,
      rarity: Rarity.common,
      tier: 1,
      value: 300,
      effect: ConsumableEffect.heal);
  static const shieldPotion = ItemDef(
      id: 'shield_potion',
      name: 'Potion de bouclier',
      description: 'Donne 200 de bouclier.',
      category: ItemCategory.consumable,
      rarity: Rarity.rare,
      tier: 1,
      value: 200,
      effect: ConsumableEffect.shield);

  static const manaPotion = ItemDef(
      id: 'mana_potion',
      name: 'Potion de mana',
      description: 'Rend 70 de mana.',
      category: ItemCategory.consumable,
      rarity: Rarity.common,
      tier: 1,
      value: 70,
      effect: ConsumableEffect.mana);

  // Augments: permanent upgrades for the match, levels I to III. Value is per
  // level. Chosen (1 among 3) each time the orb gauge is full; picking one
  // you already own raises its level.
  static const augVamp = ItemDef(
      id: 'aug_vamp',
      name: 'Vampirisme',
      description: 'Omnivampirisme : soigne de 6 % des dégâts infligés, par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.06,
      aug: 0);
  static const augPower = ItemDef(
      id: 'aug_power',
      name: 'Fureur arcanique',
      description: 'Force adaptative : +12 dégâts d\'attaque ou +24 puissance par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.08,
      aug: 1);
  static const augHaste = ItemDef(
      id: 'aug_haste',
      name: 'Célérité des arcanes',
      description: 'Accélération de compétence +10 par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.72,
      aug: 2);
  static const augVitality = ItemDef(
      id: 'aug_vitality',
      name: 'Cœur de pierre',
      description: 'PV max +130 par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 130,
      aug: 3);
  static const augSwift = ItemDef(
      id: 'aug_swift',
      name: "Pas de l'ombre",
      description: 'Vitesse +5 % par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.05,
      aug: 4);
  static const augUlt = ItemDef(
      id: 'aug_ult',
      name: 'Résonance',
      description: "Délai de l'ultime -15 s par niveau.",
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 15,
      aug: 5);
  static const augRegen = ItemDef(
      id: 'aug_regen',
      name: 'Sève vive',
      description: 'Hors combat, régénère 12 PV/s par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 12,
      aug: 6);
  static const augWard = ItemDef(
      id: 'aug_ward',
      name: 'Égide réactive',
      description: 'Sous 40 % PV ou après une élimination : bouclier de 110 par niveau (40 s).',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 110,
      aug: 7);
  static const augMana = ItemDef(
      id: 'aug_mana',
      name: 'Source arcanique',
      description: 'Mana max +25 et régénération +30 % par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 25,
      aug: 8);
  static const augVision = ItemDef(
      id: 'aug_vision',
      name: 'Œil du faucon',
      description: 'Vision +12 % par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.12,
      aug: 9);
  static const augCrit = ItemDef(
      id: 'aug_crit',
      name: 'Lame affûtée',
      description: 'Chance de coup critique +10 % par niveau (attaques de base).',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.10,
      aug: 10);
  static const augHunter = ItemDef(
      id: 'aug_hunter',
      name: 'Instinct du chasseur',
      description: 'Dégâts contre les monstres +20 % et expérience +15 % par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.20,
      aug: 11);

  // ---- signature augments (one per hero, build-defining, one level)
  static const sigPyra = ItemDef(
      id: 'sig_pyra', name: 'Cœur de braise', description: 'Embrasement se déclenche à 2 brûlures au lieu de 3.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 12, hero: 0, maxLevel: 1);
  static const sigGlacius = ItemDef(
      id: 'sig_glacius', name: 'Hiver éternel', description: 'Le gel dure 0,5 s de plus et les cibles gelées subissent +15 % de dégâts.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 13, hero: 1, maxLevel: 1);
  static const sigSylve = ItemDef(
      id: 'sig_sylve', name: 'Racines profondes', description: 'Forme sauvage +4 s, et les racines immobilisent 0,4 s de plus.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 14, hero: 2, maxLevel: 1);
  static const sigUmbra = ItemDef(
      id: 'sig_umbra', name: 'Ombre affamée', description: 'Pas de l\'ombre recharge instantanément le Kunaï du néant.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 15, hero: 3, maxLevel: 1);
  static const sigBrann = ItemDef(
      id: 'sig_brann', name: 'Tambour runique', description: 'Le coup runique se charge en 2 runes au lieu de 3.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 16, hero: 4, maxLevel: 1);
  static const sigKael = ItemDef(
      id: 'sig_kael', name: 'Flèche clouante', description: 'Une attaque de base sur cinq immobilise 0,5 s.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 17, hero: 5, maxLevel: 1);
  static const sigVesper = ItemDef(
      id: 'sig_vesper', name: 'Éclats miroirs', description: 'Le double de Mirage explose 60 % plus fort et ralentit davantage.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 18, hero: 6, maxLevel: 1);

  static const sigHakon = ItemDef(
      id: 'sig_hakon', name: 'Mâchoires d\'acier', description: 'Tes pièges immobilisent 0,4 s de plus.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 22, hero: 7, maxLevel: 1);
  static const sigMorga = ItemDef(
      id: 'sig_morga', name: 'Chaînes lestées', description: 'Balayage ralentit aussi de 40 % pendant 1,5 s.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 23, hero: 8, maxLevel: 1);
  static const sigRikko = ItemDef(
      id: 'sig_rikko', name: 'Ricochet affûté', description: 'Le ricochet inflige 90 % des dégâts au lieu de 60 %.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 24, hero: 9, maxLevel: 1);
  static const sigVhar = ItemDef(
      id: 'sig_vhar', name: 'Soif de sang', description: 'Tournoiement soigne 60 PV par héros touché au lieu de 30.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 25, hero: 10, maxLevel: 1);
  static const sigNyx = ItemDef(
      id: 'sig_nyx', name: 'Pli du vide', description: 'Transposition se recharge 4 s plus vite.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 26, hero: 11, maxLevel: 1);

  static const sigDombart = ItemDef(
      id: 'sig_dombart', name: 'Bourdon', description: 'Résonance monte à 5 cumuls au lieu de 4.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 27, hero: 12, maxLevel: 1);
  static const sigZekka = ItemDef(
      id: 'sig_zekka', name: 'Faim de la mante', description: 'Charognarde rend deux fois plus de PV.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 28, hero: 13, maxLevel: 1);
  static const sigLioba = ItemDef(
      id: 'sig_lioba', name: 'Lanterne mère', description: 'Cocon de lumière protège de 30 % en plus et dure 1,5 s de plus.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 29, hero: 14, maxLevel: 1);
  static const sigSumi = ItemDef(
      id: 'sig_sumi', name: 'Encre de minuit', description: 'La Tache d\'encre éclate 50 % plus fort.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 30, hero: 15, maxLevel: 1);

  // ---- relics (choose 1 of 3 at level 5)
  static const relicHunter = ItemDef(
      id: 'relic_hunter', name: 'Trophée du chasseur', description: 'Relique : +25 % de dégâts contre les monstres et les boss.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 0.25, aug: 19, relic: true, maxLevel: 1);
  static const relicWatcher = ItemDef(
      id: 'relic_watcher', name: 'Œil du guetteur', description: 'Relique : la sonde se recharge 40 % plus vite.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 0.4, aug: 20, relic: true, maxLevel: 1);
  static const relicSecondWind = ItemDef(
      id: 'relic_second_wind', name: 'Second souffle', description: 'Relique : une fois par partie, un coup mortel te laisse à 1 PV.',
      category: ItemCategory.augment, rarity: Rarity.epic, tier: 1, value: 1, aug: 21, relic: true, maxLevel: 1);

  static const List<ItemDef> augments = [
    augVamp,
    augPower,
    augHaste,
    augVitality,
    augSwift,
    augUlt,
    augRegen,
    augWard,
    augMana,
    augVision,
    augCrit,
    augHunter,
    sigPyra,
    sigGlacius,
    sigSylve,
    sigUmbra,
    sigBrann,
    sigKael,
    sigVesper,
    relicHunter,
    relicWatcher,
    relicSecondWind,
    sigHakon,
    sigMorga,
    sigRikko,
    sigVhar,
    sigNyx,
    sigDombart,
    sigZekka,
    sigLioba,
    sigSumi,
  ];
  static const int maxAugLevel = 3;

  /// Network order: append only.
  static const List<ItemDef> all = [
    robe,
    runicMail,
    aegis,
    owlEye,
    astralLens,
    focus,
    precisionCrystal,
    grimoire1,
    grimoire2,
    grimoire3,
    windBoots,
    stormBoots,
    hourglass,
    goldenHourglass,
    healPotion,
    shieldPotion,
    manaPotion,
    augVamp,
    augPower,
    augHaste,
    augVitality,
    augSwift,
    augUlt,
    augRegen,
    augWard,
    augMana,
    augVision,
    augCrit,
    augHunter,
    sigPyra,
    sigGlacius,
    sigSylve,
    sigUmbra,
    sigBrann,
    sigKael,
    sigVesper,
    relicHunter,
    relicWatcher,
    relicSecondWind,
    sigHakon,
    sigMorga,
    sigRikko,
    sigVhar,
    sigNyx,
    sigDombart,
    sigZekka,
    sigLioba,
    sigSumi,
  ];

  static final Map<String, int> _index = {
    for (var i = 0; i < all.length; i++) all[i].id: i,
  };

  static int indexOf(ItemDef d) => _index[d.id]!;
  static ItemDef byIndex(int i) => all[i];

  /// Drop weight of each item on a regular loot spot (same order as [all]).
  /// Gear no longer drops (the shop replaced it): potions only.
  static const List<int> groundWeights = [
    0, 0, 0, // armor
    0, 0, // vision
    0, 0, // aim
    0, 0, 0, // power
    0, 0, // speed
    0, 0, // cooldown
    20, 8, // heal, shield potions
    16, // mana potion
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // augments: chosen with orbs
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // signature augments and relics
    0, 0, 0, 0, // signature augments of the 5v5 roster
  ];

  /// Drop weight inside chests: better odds for rare / epic.
  static const List<int> chestWeights = [
    0, 0, 0, // armor
    0, 0, // vision
    0, 0, // aim
    0, 0, 0, // power
    0, 0, // speed
    0, 0, // cooldown
    10, 8, // heal, shield potions
    10, // mana potion
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // augments: chosen with orbs
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // signature augments and relics
    0, 0, 0, 0, // signature augments of the 5v5 roster
  ];

  /// Item indexes of the augments.
  static List<int> get augmentIndexes => [for (final a in augments) indexOf(a)];

  /// Number of equipment categories (all but consumables).
  static const int equipSlots = 6;
}
