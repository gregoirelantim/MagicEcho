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
      description: 'Dégâts +10 %.',
      category: ItemCategory.power,
      rarity: Rarity.common,
      tier: 1,
      value: 0.10);
  static const grimoire2 = ItemDef(
      id: 'grimoire_2',
      name: 'Grimoire II',
      description: 'Dégâts +20 %.',
      category: ItemCategory.power,
      rarity: Rarity.rare,
      tier: 2,
      value: 0.20);
  static const grimoire3 = ItemDef(
      id: 'grimoire_3',
      name: 'Grimoire III',
      description: 'Dégâts +30 %.',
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
      description: 'Délai des sorts -1 s.',
      category: ItemCategory.cooldown,
      rarity: Rarity.rare,
      tier: 1,
      value: 1.0);
  static const goldenHourglass = ItemDef(
      id: 'golden_hourglass',
      name: 'Sablier doré',
      description: 'Délai des sorts -2 s.',
      category: ItemCategory.cooldown,
      rarity: Rarity.epic,
      tier: 2,
      value: 2.0);
  static const healPotion = ItemDef(
      id: 'heal_potion',
      name: 'Potion de soin',
      description: 'Rend 400 PV.',
      category: ItemCategory.consumable,
      rarity: Rarity.common,
      tier: 1,
      value: 400,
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
      description: 'Vol de vie : 6 % des dégâts infligés par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.06,
      aug: 0);
  static const augPower = ItemDef(
      id: 'aug_power',
      name: 'Fureur arcanique',
      description: 'Dégâts +8 % par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.08,
      aug: 1);
  static const augHaste = ItemDef(
      id: 'aug_haste',
      name: 'Célérité des arcanes',
      description: 'Délai des sorts -0,75 s par niveau.',
      category: ItemCategory.augment,
      rarity: Rarity.epic,
      tier: 1,
      value: 0.75,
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
  ];

  static final Map<String, int> _index = {
    for (var i = 0; i < all.length; i++) all[i].id: i,
  };

  static int indexOf(ItemDef d) => _index[d.id]!;
  static ItemDef byIndex(int i) => all[i];

  /// Drop weight of each item on a regular loot spot (same order as [all]).
  static const List<int> groundWeights = [
    14, 6, 2, // armor
    5, 2, // vision
    5, 2, // aim
    10, 5, 2, // power
    8, 4, // speed
    5, 2, // cooldown
    20, 8, // heal, shield potions
    16, // mana potion
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // augments: chosen with orbs
  ];

  /// Drop weight inside chests: better odds for rare / epic.
  static const List<int> chestWeights = [
    4, 10, 6, // armor
    6, 4, // vision
    6, 4, // aim
    3, 8, 5, // power
    4, 6, // speed
    6, 4, // cooldown
    10, 8, // heal, shield potions
    10, // mana potion
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // augments: chosen with orbs
  ];

  /// Item indexes of the augments.
  static List<int> get augmentIndexes => [for (final a in augments) indexOf(a)];

  /// Number of equipment categories (all but consumables).
  static const int equipSlots = 6;
}
