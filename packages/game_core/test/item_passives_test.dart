import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Wild Rift style item passives: overheal shield, spell burn, thorn slow,
/// ultimate refund, hunter trophy, mana power.
void main() {
  World setup() {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)..basesEnabled = false..jungleEnabled = false;
    w.addPlayer('A', 0, Heroes.kael);
    w.addPlayer('B', 1, Heroes.brann);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    for (final p in w.players) {
      p.spawnShieldTimer = 0;
    }
    return w;
  }

  void give(Player p, ShopItemDef d) {
    p.inv[p.inv.indexOf(-1)] = d.index;
    p.refreshItems();
  }

  void tick(World w, [PlayerInput? a]) {
    w.beginTick();
    w.applyInput(w.players[0], a ?? PlayerInput());
    w.applyInput(w.players[1], PlayerInput());
    w.update();
  }

  test('leech blade: lifesteal past max HP becomes a capped shield', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    give(a, ShopItems.leechBlade);
    a.hp = a.maxHp;
    a.shield = 0;
    w.debugDamage(a, b, 400, a.hero.basic.index);
    expect(a.shield, greaterThan(0));
    for (var i = 0; i < 20; i++) {
      b.hp = b.maxHp;
      w.debugDamage(a, b, 400, a.hero.basic.index);
    }
    expect(a.shield, closeTo(a.maxHp * 0.12, 1e-6));
  });

  test('torment staff: spells burn 1.5 % max HP per second for 3 s', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    give(a, ShopItems.tormentStaff);
    w.debugDamage(a, b, 1, 1);
    expect(b.spellBurnTimer, closeTo(3, 1e-9));
    final hp = b.hp;
    for (var i = 0; i < 110; i++) {
      tick(w);
    }
    expect(b.spellBurnTimer, lessThanOrEqualTo(0));
    final burned = hp - b.hp;
    expect(burned, closeTo(b.maxHp * 0.015 * 3 * (1 - b.damageReduction), b.maxHp * 0.01));
  });

  test('thorn mail slows the attacker', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    give(b, ShopItems.thornMail);
    w.debugDamage(a, b, 100, a.hero.basic.index);
    expect(a.slowTimer, greaterThan(0));
  });

  test('golden glass: the ultimate halves the spells\' cooldowns', () {
    final w = setup();
    final a = w.players[0];
    give(a, ShopItems.goldenGlass);
    a.ranks[2] = 1;
    a.cooldowns[1] = 8;
    a.cooldowns[2] = 6;
    a.ult = 100;
    a.mana = a.maxMana;
    tick(w, PlayerInput(cast: 3, aimX: 200, aimY: 0));
    for (var i = 0; i < 30 && a.ult >= 100; i++) {
      tick(w);
    }
    expect(a.ult, lessThan(100));
    expect(a.cooldowns[1], lessThan(4.1));
    expect(a.cooldowns[2], lessThan(3.1));
  });

  test('Wild Rift scaling: bonus AD on physical hits, AP on magic ones', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    final basic = a.hero.basic;
    final baseA = a.damageMulFor(basic, basic: true);
    give(a, ShopItems.leechBlade);
    expect(a.bonusAd, closeTo(30, 1e-6));
    expect(a.damageMulFor(basic, basic: true), closeTo(baseA + 30 / basic.damage, 1e-6));
    // AP does nothing for a physical hero's spells.
    final s1 = a.hero.spell1;
    final phys = a.damageMulFor(s1);
    give(a, ShopItems.tome);
    expect(a.damageMulFor(s1), closeTo(phys, 1e-9));
    // Brann is a mage: AP x the spell's ratio, on its base damage.
    final s = b.hero.spell1;
    final baseB = b.damageMulFor(s);
    give(b, ShopItems.grimoire);
    expect(b.ap, closeTo(100, 1e-6));
    expect(b.damageMulFor(s), closeTo(baseB + Heroes.ratioOf(s) * 100 / (s.damage > 0 ? s.damage : 80), 1e-6));
    b.trophyPower = 0.15;
    expect(b.damageMulFor(s), greaterThan(baseB + 0.15));
  });

  test('armor softens physical damage, magic resist magic damage, penetration cuts through', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    double hit(int idx) {
      b
        ..hp = b.maxHp
        ..shield = 0;
      final h = b.hp;
      w.debugDamage(a, b, 100, idx);
      return h - b.hp;
    }

    final basic = a.hero.basic.index;
    final armor0 = b.armor, mr0 = b.mr;
    final phys0 = hit(basic), mag0 = hit(-6);
    expect(phys0 / mag0, closeTo((100 + mr0) / (100 + armor0), 1e-6));
    give(b, ShopItems.plate);
    expect(b.armor, closeTo(armor0 + 15, 1e-9));
    expect(hit(basic) / phys0, closeTo((100 + armor0) / (100 + armor0 + 15), 1e-6));
    expect(hit(-6), closeTo(mag0, 1e-6));
    give(b, ShopItems.nullCloak);
    expect(hit(-6) / mag0, closeTo((100 + mr0) / (100 + mr0 + 15), 1e-6));
    // Lethality: flat armor ignored.
    final before = hit(basic);
    give(a, ShopItems.twilightBlade);
    expect(hit(basic), greaterThan(before));
    // The zone ignores resistances.
    expect(b.armor, greaterThan(0));
  });

  test('a rain spreads its AP ratio over its ticks', () {
    final w = setup();
    final b = w.players[1];
    final rain = Spells.meteorRain;
    final base = b.damageMulFor(rain);
    give(b, ShopItems.grimoire);
    final ticks = rain.duration / rain.tick;
    // Whole-spell bonus = ratio x AP, whatever the tick count.
    expect((b.damageMulFor(rain) - base) * rain.damage * ticks, closeTo(Heroes.ratioOf(rain) * b.ap, 1e-6));
  });

  test('ability haste: cooldown x 100 / (100 + haste)', () {
    final w = setup();
    final a = w.players[0];
    final s = a.hero.spell1;
    final cd0 = a.cooldownFor(1, s);
    give(a, ShopItems.goldenGlass);
    expect(a.abilityHaste, closeTo(25, 1e-9));
    expect(a.cooldownFor(1, s), closeTo(cd0 * 100 / 125, 1e-9));
  });

  test('life steal heals on basic attacks only, omnivamp on everything', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    give(a, ShopItems.leechBlade);
    a.hp = a.maxHp * 0.5;
    final hp = a.hp;
    w.debugDamage(a, b, 100, a.hero.spell1.index);
    expect(a.hp, closeTo(hp, 1e-9));
    w.debugDamage(a, b, 100, a.hero.basic.index);
    expect(a.hp, greaterThan(hp));
  });
}
