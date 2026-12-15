/// In-match shop (Wild Rift style): components, completed items, default
/// builds per hero. Gold is earned by farming, kills, chests and time.
library;

/// Summed stats of an inventory (completed items include their
/// components' stats; nothing stacks twice).
class ItemStats {
  double power = 0; // additive damage multiplier
  double hp = 0;
  double speed = 0; // move speed fraction
  double haste = 0; // flat seconds off spell cooldowns
  double reduction = 0; // damage taken reduction (capped with the hero's)
  double lifesteal = 0;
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
  double firstHitReduction = 0; // first hero hit taken out of combat
  double speedOutOfCombat = 0;
  double ultCooldown = 0; // seconds
  bool secondWind = false; // once per match: a lethal hit leaves 1 HP
  bool blink = false; // active: short teleport

  void clear() {
    power = hp = speed = haste = reduction = lifesteal = range = crit = 0;
    mana = manaRegen = monsterDamage = monsterReward = execute = 0;
    regenOutOfCombat = lowHpShield = firstHitReduction = speedOutOfCombat = ultCooldown = 0;
    immolate = hpOnHit = attackSpeed = thirdHit = basicSlow = 0;
    secondWind = false;
    blink = false;
  }

  void add(ShopItemDef d) {
    power += d.power;
    hp += d.hp;
    speed += d.speed;
    haste += d.haste;
    reduction += d.reduction;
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
    firstHitReduction += d.firstHitReduction;
    speedOutOfCombat += d.speedOutOfCombat;
    ultCooldown += d.ultCooldown;
    secondWind |= d.secondWind;
    blink |= d.blink;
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

  final double power, hp, speed, haste, reduction, lifesteal, range, crit;
  final double mana, manaRegen, monsterDamage, monsterReward, execute;
  final double regenOutOfCombat, lowHpShield, firstHitReduction, speedOutOfCombat, ultCooldown;
  final double immolate, hpOnHit, attackSpeed, thirdHit, basicSlow;
  final bool secondWind, blink;

  /// Icon colour (ARGB) and glyph kind for the client.
  final int color;
  final int glyph;

  const ShopItemDef({
    required this.id,
    required this.name,
    this.unique = '',
    required this.cost,
    this.from = const [],
    this.power = 0,
    this.hp = 0,
    this.speed = 0,
    this.haste = 0,
    this.reduction = 0,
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
    this.secondWind = false,
    this.blink = false,
    required this.color,
    required this.glyph,
  });

  bool get component => from.isEmpty;
  int get index => ShopItems.indexOf(this);

  /// Total price (with components).
  int get total => cost + from.fold(0, (s, id) => s + ShopItems.byId(id).total);

  List<ShopItemDef> get components => [for (final id in from) ShopItems.byId(id)];

  /// Stat lines, French, for tooltips and the shop.
  List<String> get statLines {
    String pct(double v) => '${(v * 100).round()} %';
    String sec(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1).replaceAll('.', ',');
    return [
      if (power > 0) '+${pct(power)} de puissance',
      if (attackSpeed > 0) '+${pct(attackSpeed)} de vitesse d\'attaque',
      if (hp > 0) '+${hp.round()} PV',
      if (speed > 0) '+${pct(speed)} de vitesse',
      if (haste > 0) '-${sec(haste)} s de délai des sorts',
      if (reduction > 0) '${pct(reduction)} de réduction des dégâts',
      if (lifesteal > 0) '${pct(lifesteal)} de vol de vie',
      if (range > 0) '+${pct(range)} de portée des sorts',
      if (crit > 0) '+${pct(crit)} de coups critiques',
      if (mana > 0) '+${mana.round()} mana',
      if (manaRegen > 0) '+${pct(manaRegen)} de régénération de mana',
      if (ultCooldown > 0) '-${ultCooldown.round()} s de délai de l\'ultime',
    ];
  }
}

/// Glyphs drawn by the client item icons.
abstract final class ItemGlyph {
  static const tome = 0, crystal = 1, boots = 2, hourglass = 3, plate = 4, fang = 5;
  static const grimoire = 6, blade = 7, lens = 8, heart = 9, cuirass = 10, cloak = 11;
  static const stormBoots = 12, goldenGlass = 13, staff = 14, trophy = 15, wings = 16, shard = 17;
}

class ShopItems {
  // ---- components
  static const tome = ShopItemDef(
      id: 'tome', name: "Tome d'apprenti", cost: 170, power: 0.07, color: 0xFFB06CFF, glyph: ItemGlyph.tome);
  static const crystal = ShopItemDef(
      id: 'crystal', name: 'Cristal de vie', cost: 150, hp: 110, color: 0xFFFF5C7A, glyph: ItemGlyph.crystal);
  static const boots = ShopItemDef(
      id: 'boots', name: 'Bottes', cost: 140, speed: 0.05, color: 0xFFC9A26A, glyph: ItemGlyph.boots);
  static const glass = ShopItemDef(
      id: 'glass', name: 'Sablier fêlé', cost: 160, haste: 0.4, color: 0xFF7FD8FF, glyph: ItemGlyph.hourglass);
  static const plate = ShopItemDef(
      id: 'plate', name: 'Plaque runique', cost: 170, reduction: 0.05, color: 0xFF9DB4CC, glyph: ItemGlyph.plate);
  static const fang = ShopItemDef(
      id: 'fang', name: 'Croc', cost: 160, lifesteal: 0.05, color: 0xFFE8E0C8, glyph: ItemGlyph.fang);

  // ---- completed items
  static const grimoire = ShopItemDef(
      id: 'grimoire',
      name: 'Grimoire du brasier',
      unique: '+10 % de dégâts contre les héros sous 40 % de PV.',
      cost: 220,
      from: ['tome', 'tome'],
      power: 0.22,
      execute: 0.10,
      color: 0xFFFF7A3C,
      glyph: ItemGlyph.grimoire);
  static const leechBlade = ShopItemDef(
      id: 'leech_blade',
      name: 'Lame sangsue',
      cost: 210,
      from: ['tome', 'fang'],
      power: 0.12,
      lifesteal: 0.12,
      attackSpeed: 0.08,
      color: 0xFFE0344F,
      glyph: ItemGlyph.blade);
  static const lynxLens = ShopItemDef(
      id: 'lynx_lens',
      name: 'Lunette du lynx',
      cost: 220,
      from: ['tome', 'boots'],
      power: 0.10,
      speed: 0.05,
      range: 0.18,
      crit: 0.10,
      attackSpeed: 0.12,
      color: 0xFF5CF2C8,
      glyph: ItemGlyph.lens);
  static const golemHeart = ShopItemDef(
      id: 'golem_heart',
      name: 'Cœur de golem',
      unique: 'Hors combat, régénère 14 PV/s.',
      cost: 220,
      from: ['crystal', 'crystal'],
      hp: 340,
      regenOutOfCombat: 14,
      color: 0xFF8FD16A,
      glyph: ItemGlyph.heart);
  static const runicCuirass = ShopItemDef(
      id: 'runic_cuirass',
      name: 'Cuirasse runique',
      unique: 'Sous 40 % de PV : bouclier de 15 % de tes PV max (toutes les 30 s). '
          'Tes attaques de base infligent +2 % de tes PV max.',
      cost: 220,
      from: ['plate', 'crystal'],
      reduction: 0.12,
      hp: 200,
      lowHpShield: 0.15,
      hpOnHit: 0.02,
      color: 0xFF6FA8FF,
      glyph: ItemGlyph.cuirass);
  static const watcherCloak = ShopItemDef(
      id: 'watcher_cloak',
      name: 'Manteau de braise',
      unique: 'En combat, brûle les ennemis autour de toi (220) : 2,5 % de tes PV max par seconde.',
      cost: 200,
      from: ['crystal', 'plate'],
      reduction: 0.06,
      hp: 260,
      immolate: 0.025,
      color: 0xFF8C7BFF,
      glyph: ItemGlyph.cloak);
  static const stormBoots = ShopItemDef(
      id: 'storm_boots',
      name: 'Bottes de tempête',
      unique: '+8 % de vitesse supplémentaire hors combat.',
      cost: 180,
      from: ['boots', 'boots'],
      speed: 0.14,
      speedOutOfCombat: 0.08,
      color: 0xFF4FC3FF,
      glyph: ItemGlyph.stormBoots);
  static const goldenGlass = ShopItemDef(
      id: 'golden_glass',
      name: 'Sablier doré',
      cost: 220,
      from: ['glass', 'glass'],
      haste: 1.4,
      ultCooldown: 15,
      color: 0xFFFFD45C,
      glyph: ItemGlyph.goldenGlass);
  static const springStaff = ShopItemDef(
      id: 'spring_staff',
      name: 'Bâton de source',
      cost: 200,
      from: ['glass', 'tome'],
      power: 0.10,
      haste: 0.5,
      mana: 40,
      manaRegen: 0.4,
      color: 0xFF5C9DFF,
      glyph: ItemGlyph.staff);
  static const hunterTrophy = ShopItemDef(
      id: 'hunter_trophy',
      name: 'Trophée du chasseur',
      unique: '+30 % de dégâts contre les monstres, +20 % d\'or et d\'XP des monstres.',
      cost: 170,
      from: ['fang', 'boots'],
      monsterDamage: 0.30,
      monsterReward: 0.20,
      lifesteal: 0.06,
      speed: 0.05,
      color: 0xFFD9A441,
      glyph: ItemGlyph.trophy);
  static const secondWind = ShopItemDef(
      id: 'second_wind',
      name: 'Second souffle',
      unique: 'Une fois par partie, un coup mortel te laisse à 15 % de PV avec un bouclier de 200.',
      cost: 280,
      from: ['crystal', 'plate'],
      hp: 150,
      reduction: 0.06,
      secondWind: true,
      color: 0xFFF2F2F2,
      glyph: ItemGlyph.wings);
  static const blinkShard = ShopItemDef(
      id: 'blink_shard',
      name: 'Éclat de translocation',
      unique: 'Actif : téléportation de 240 (délai 50 s).',
      cost: 260,
      from: ['boots', 'glass'],
      speed: 0.05,
      haste: 0.4,
      blink: true,
      color: 0xFFB8F1FF,
      glyph: ItemGlyph.shard);

  /// Network order: append only.
  static const dagger = ShopItemDef(
      id: 'dagger', name: 'Dague véloce', cost: 150, attackSpeed: 0.12, color: 0xFFF2C14E, glyph: ItemGlyph.blade);
  static const stormBow = ShopItemDef(
      id: 'storm_bow',
      name: 'Arc-tempête',
      unique: 'Une attaque de base sur trois inflige +50 % de dégâts.',
      cost: 230,
      from: ['dagger', 'dagger'],
      power: 0.08,
      attackSpeed: 0.30,
      crit: 0.15,
      thirdHit: 0.5,
      color: 0xFF6FD3FF,
      glyph: ItemGlyph.lens);
  static const twilightBlade = ShopItemDef(
      id: 'twilight_blade',
      name: 'Lame du crépuscule',
      unique: 'Tes attaques de base ralentissent de 25 % pendant 1 s.',
      cost: 220,
      from: ['dagger', 'tome'],
      power: 0.18,
      attackSpeed: 0.08,
      basicSlow: 0.25,
      color: 0xFF9B6BFF,
      glyph: ItemGlyph.blade);

  // New items go at the end (item indices are on the wire).
  static const List<ShopItemDef> all = [
    tome, crystal, boots, glass, plate, fang, //
    grimoire, leechBlade, lynxLens, golemHeart, runicCuirass, watcherCloak,
    stormBoots, goldenGlass, springStaff, hunterTrophy, secondWind, blinkShard,
    dagger, stormBow, twilightBlade,
  ];

  static final Map<String, int> _index = {for (var i = 0; i < all.length; i++) all[i].id: i};
  static int indexOf(ShopItemDef d) => _index[d.id]!;
  static ShopItemDef byIndex(int i) => all[i.clamp(0, all.length - 1)];
  static ShopItemDef byId(String id) => all[_index[id]!];
  static bool valid(int i) => i >= 0 && i < all.length;

  static List<ShopItemDef> get completed => [for (final d in all) if (!d.component) d];

  /// Inventory size.
  static const int slots = 5;

  /// Blink active.
  static const double blinkRange = 240;
  static const double blinkCooldown = 50;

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

  /// Default builds by hero index (completed item ids, in order).
  static const List<List<String>> defaultBuilds = [
    ['spring_staff', 'grimoire', 'golden_glass', 'golem_heart', 'second_wind'], // Pyra
    ['spring_staff', 'golden_glass', 'grimoire', 'runic_cuirass', 'second_wind'], // Glacius
    ['hunter_trophy', 'golem_heart', 'golden_glass', 'leech_blade', 'runic_cuirass'], // Sylve
    ['twilight_blade', 'grimoire', 'storm_boots', 'leech_blade', 'second_wind'], // Umbra
    ['golem_heart', 'runic_cuirass', 'storm_boots', 'watcher_cloak', 'golden_glass'], // Brann
    ['hunter_trophy', 'storm_bow', 'lynx_lens', 'leech_blade', 'blink_shard'], // Kael
    ['hunter_trophy', 'twilight_blade', 'grimoire', 'storm_boots', 'second_wind'], // Vesper
    ['hunter_trophy', 'storm_bow', 'lynx_lens', 'golden_glass', 'golem_heart'], // Hakon
    ['golem_heart', 'runic_cuirass', 'watcher_cloak', 'storm_boots', 'second_wind'], // Morga
    ['storm_bow', 'lynx_lens', 'hunter_trophy', 'storm_boots', 'blink_shard'], // Rikko
    ['twilight_blade', 'golem_heart', 'runic_cuirass', 'watcher_cloak', 'storm_boots'], // Vhar
    ['spring_staff', 'grimoire', 'golden_glass', 'second_wind', 'blink_shard'], // Nyx
  ];
  static const List<String> fallbackBuild = ['grimoire', 'golem_heart', 'storm_boots', 'golden_glass', 'second_wind'];

  static List<int> defaultBuild(int hero) => [
        for (final id in hero >= 0 && hero < defaultBuilds.length ? defaultBuilds[hero] : fallbackBuild) _index[id]!
      ];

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
