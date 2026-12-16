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
    w.debugDamage(a, b, 400, 0);
    expect(a.shield, greaterThan(0));
    for (var i = 0; i < 20; i++) {
      b.hp = b.maxHp;
      w.debugDamage(a, b, 400, 0);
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

  test('item power multiplies, mana power is capped at 20 %', () {
    final w = setup();
    final a = w.players[0];
    final base = a.damageMul;
    give(a, ShopItems.grimoire);
    expect(a.damageMul, closeTo(base * 1.32, 1e-6));
    a.trophyPower = 0.15;
    expect(a.damageMul, greaterThan(base * 1.32));
  });
}
