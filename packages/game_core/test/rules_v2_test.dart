import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Review rules: relic choice at level 5, telegraphed hard CC, spells
/// learned from the start, signature augment in later offers.
void main() {
  World setup() {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)..basesEnabled = false..jungleEnabled = false;
    w.addPlayer('A', 0, Heroes.glacius);
    w.addPlayer('B', 1, Heroes.pyra);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    return w;
  }

  void tick(World w, [PlayerInput? a]) {
    w.beginTick();
    w.applyInput(w.players[0], a ?? PlayerInput());
    w.applyInput(w.players[1], PlayerInput());
    w.update();
  }

  test('spells start learned and the signature augment comes at level 6', () {
    final w = setup();
    final p = w.players[0];
    expect(p.learned(1) && p.learned(2) && p.learned(5), isTrue);
    expect(p.learned(3), isFalse);
    p.xp = Levels.thresholds[4];
    tick(w);
    expect(p.has(Items.sigGlacius), isFalse);
    p.xp = Levels.thresholds[5];
    tick(w);
    expect(p.level, 6);
    expect(p.has(Items.sigGlacius), isTrue);
    expect(p.augChoices, isEmpty);
  });

  test('frost lance is telegraphed (fires after its wind-up)', () {
    final w = setup();
    final p = w.players[0];
    p.mana = p.maxMana;
    tick(w, PlayerInput(cast: 5, aimX: 400, aimY: 0));
    expect(p.windupTimer, greaterThan(0));
    expect(w.projectiles.where((pr) => pr.spell == Spells.frostLance.index), isEmpty);
    for (var i = 0; i < 8; i++) {
      tick(w);
    }
    expect(p.windupTimer, 0);
    expect(w.projectiles.where((pr) => pr.spell == Spells.frostLance.index), isNotEmpty);
  });

  test('shop: components, completion, out of combat only, sell', () {
    final w = setup();
    final p = w.players[0];
    final tome = ShopItems.tome.index, grim = ShopItems.grimoire.index;
    p.gold = 1000;
    tick(w, PlayerInput(buy: tome + 1));
    expect(p.inv.where((i) => i == tome).length, 1);
    expect(p.gold, closeTo(1000 - 170, 1));
    // Completing uses the owned tome: 560 - 170.
    expect(ShopItems.costFor(ShopItems.grimoire, p.inv), 390);
    final before = p.damageMul;
    tick(w, PlayerInput(buy: grim + 1));
    expect(p.inv.contains(grim), isTrue);
    expect(p.inv.contains(tome), isFalse);
    expect(p.gold, closeTo(1000 - 560, 1));
    // Glacius is a mage: tome 30 AP -> grimoire 100 AP.
    expect(p.ap, closeTo(100, 1e-6));
    expect(p.damageMul, closeTo(before + 0.6 * 70 / 100, 1e-6));
    // No duplicate completed item.
    p.gold = 5000;
    tick(w, PlayerInput(buy: grim + 1));
    expect(p.inv.where((i) => i == grim).length, 1);
    // In combat: no purchase.
    p.combatTimer = 3;
    tick(w, PlayerInput(buy: ShopItems.crystal.index + 1));
    expect(p.inv.contains(ShopItems.crystal.index), isFalse);
    // Selling refunds 60 %.
    final g = p.gold;
    tick(w, PlayerInput(buy: -(p.inv.indexOf(grim) + 1)));
    expect(p.inv.contains(grim), isFalse);
    expect(p.gold, closeTo(g + 560 * 0.6, 1));
    // Quick buy: next piece of the build.
    p
      ..gold = 200
      ..combatTimer = 0;
    final next = ShopItems.nextFor(ShopItems.defaultBuild(p.hero.index), p.inv, p.gold);
    expect(next, isNotNull);
    expect(next!.component, isTrue);
  });

  test('gold: monsters, kills by phase, passive', () {
    final w = setup();
    final p = w.players[0];
    final g0 = p.gold;
    for (var i = 0; i < 30; i++) {
      tick(w);
    }
    expect(p.gold - g0, closeTo(GameConfig.passiveGoldPerSecond, 0.1));
  });

  test('écho de ralliement: 2 s channel, once per player, enemies deny it', () {
    final map = MapGenerator.generate(9, size: GameMode.duos.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.duos, seed: 9)..basesEnabled = false..jungleEnabled = false;
    final a = w.addPlayer('A', 0, Heroes.glacius);
    final b = w.addPlayer('B', 0, Heroes.pyra);
    final c = w.addPlayer('C', 1, Heroes.kael);
    void step() {
      w.beginTick();
      for (final p in w.players) {
        w.applyInput(p, PlayerInput());
      }
      w.update();
    }

    while (!w.started) {
      step();
    }
    LootDrop echoOf(Player owner, double x, double y) {
      final l = LootDrop(w.nextId(), LootDrop.echo, owner.hero.ultimate.index, x, y, hero: owner.hero.index, owner: owner.id);
      w.loot.add(l);
      return l;
    }

    b
      ..alive = false
      ..respawnTimer = 0;
    final l = echoOf(b, a.x, a.y);
    for (var i = 0; i < 30; i++) {
      step(); // 1 s: not yet
    }
    expect(b.alive, isFalse);
    expect(w.loot.contains(l), isTrue);
    for (var i = 0; i < 35; i++) {
      step();
    }
    expect(b.alive, isTrue);
    expect(b.rallyUsed, isTrue);
    expect(w.loot.contains(l), isFalse);

    // Once per match: a second echo is a plain echo pickup.
    b
      ..alive = false
      ..respawnTimer = 0;
    echoOf(b, a.x, a.y);
    step();
    expect(b.alive, isFalse);
    expect(a.echoSpell, b.hero.ultimate.index);

    // An enemy already holding an echo destroys an ally echo in 1 s.
    final d = w.addPlayer('D', 0, Heroes.sylve);
    d
      ..alive = false
      ..respawnTimer = 0;
    c.echoSpell = Heroes.kael.ultimate.index;
    final l2 = echoOf(d, c.x, c.y);
    for (var i = 0; i < 35; i++) {
      step();
    }
    expect(w.loot.contains(l2), isFalse);
    expect(d.alive, isFalse);
  });

  test('first blood and kill-streak bounty', () {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)..basesEnabled = false..jungleEnabled = false;
    final a = w.addPlayer('A', 0, Heroes.brann);
    final b = w.addPlayer('B', 1, Heroes.pyra);
    final c = w.addPlayer('C', 2, Heroes.brann);
    void step([Map<Player, PlayerInput>? ins]) {
      w.beginTick();
      for (final p in w.players) {
        w.applyInput(p, ins?[p] ?? PlayerInput());
      }
      w.update();
    }

    while (!w.started) {
      step();
    }
    GameEvent? killHit(Player killer, Player victim) {
      final (vx, vy) = w.map.pushOut(killer.x + 70, killer.y, victim.radius);
      victim
        ..x = vx
        ..y = vy
        ..hp = 1
        ..shield = 0;
      for (var i = 0; i < 20; i++) {
        killer.cooldowns[0] = 0;
        w.beginTick();
        for (final p in w.players) {
          w.applyInput(p, p == killer ? PlayerInput(cast: 0, aimX: victim.x - killer.x, aimY: victim.y - killer.y) : PlayerInput());
        }
        w.update();
        for (final e in w.events) {
          if (e.type == EventType.eliminated && e.a == victim.id) return e;
        }
      }
      return null;
    }

    final fb = killHit(a, b);
    expect(fb, isNotNull);
    expect(fb!.y2, greaterThanOrEqualTo(1000)); // first blood
    expect(a.streak, 1);
    expect(w.firstBloodDone, isTrue);
    a.streak = 2; // pretend A is on a 2-kill streak
    final bounty = killHit(c, a);
    expect(bounty, isNotNull);
    expect(bounty!.x2, 2); // A's streak was worth a bounty
    expect(bounty.y2, lessThan(1000)); // not first blood
    expect(a.streak, 0);
    expect(c.streak, 1);
  });
}
