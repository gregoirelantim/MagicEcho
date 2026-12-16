import 'dart:math' as math;

import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Regressions found reviewing the respawn / basic attack / item / base /
/// drake changes.
void main() {
  World world({bool jungle = false}) {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    return World(map: map, mode: GameMode.solo, seed: 9)
      ..basesEnabled = false
      ..jungleEnabled = jungle
      ..zoneEnabled = false
      ..endless = true;
  }

  void start(World w) {
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    for (final p in w.players) {
      p.spawnShieldTimer = 0;
    }
    w.loot.clear();
    w.propTimers.fillRange(0, w.propTimers.length, 1e9);
  }

  final events = <GameEvent>[];
  void tick(World w, [Map<int, PlayerInput>? ins]) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, ins?[p.id] ?? PlayerInput());
    }
    w.update();
    events.addAll(w.events);
  }

  /// An open stretch of ground (no obstacle, no bush) 600 wide.
  (double, double) openGround(World w) {
    final map = w.map;
    for (var y = 400.0; y < map.height - 400; y += 37) {
      for (var x = 400.0; x < map.width - 900; x += 41) {
        var ok = true;
        for (var k = -200.0; k <= 600 && ok; k += 20) {
          for (var j = -100.0; j <= 100 && ok; j += 50) {
            if (map.circleBlocked(x + k, y + j, 30) || map.bushAt(x + k, y + j) >= 0) ok = false;
          }
        }
        if (ok) return (x, y);
      }
    }
    fail('no open ground');
  }

  test('a fully charged basic pierces its locked target and flies on to the next enemy', () {
    final w = world();
    final a = w.addPlayer('A', 0, Heroes.kael);
    final b = w.addPlayer('B', 1, Heroes.pyra);
    final c = w.addPlayer('C', 1, Heroes.pyra);
    start(w);
    final (x, y) = openGround(w);
    a
      ..x = x
      ..y = y
      ..fullCharge = true;
    b
      ..x = x + 200
      ..y = y;
    c
      ..x = x + 330
      ..y = y;
    events.clear();
    tick(w, {a.id: PlayerInput(cast: 0, aimX: 200, aimY: 0)});
    expect(w.projectiles.length, 1);
    for (var i = 0; i < 45; i++) {
      tick(w);
    }
    expect(b.hp, lessThan(b.maxHp), reason: 'locked target hit');
    expect(c.hp, lessThan(c.maxHp), reason: 'the piercing arrow goes on to the enemy behind');
    expect(w.projectiles, isEmpty, reason: 'no arrow left hovering on its first target');
  });

  Monster spawnDrake(World w) {
    final lair = [for (var i = 0; i < w.map.lairs.length; i++) i].firstWhere(w.isDrakeLair);
    w.epicTimers[lair] = 0.01;
    tick(w);
    final d = w.monsters.firstWhere((m) => m.def == Monsters.wyrm);
    d.specialTimer = 1e9; // no breath: only its regular (ranged) attacks
    return d;
  }

  void near(World w, Player p, Monster m, double ang, double d) {
    w.debugTeleport(p, m.x + math.cos(ang) * d, m.y + math.sin(ang) * d);
  }

  test('the drake\'s regular attacks make their target a drake fighter', () {
    final w = world(jungle: true);
    final a = w.addPlayer('A', 0, Heroes.brann);
    start(w);
    final drake = spawnDrake(w);
    near(w, a, drake, 0, 250);
    a.hp = a.maxHp;
    drake.target = a.id;
    events.clear();
    var hit = false;
    for (var i = 0; i < 30 * 4 && !hit; i++) {
      a.hp = a.maxHp;
      tick(w);
      hit = events.any((e) => e.type == EventType.damage && e.a == a.id && e.extra == -3);
    }
    expect(hit, isTrue, reason: 'the drake shot A');
    expect(w.drakeFighters.contains(a.id), isTrue, reason: 'hit by it = fighting it');
  });

  test('a drake that resets (leash) ends the fight: old fighters and fallen are forgotten', () {
    final w = world(jungle: true);
    final a = w.addPlayer('A', 0, Heroes.kael);
    final b = w.addPlayer('B', 1, Heroes.kael);
    start(w);
    final drake = spawnDrake(w);
    near(w, a, drake, 0, 250);
    near(w, b, drake, math.pi, 250);
    for (var i = 0; i < 20; i++) {
      for (final p in [a, b]) {
        p
          ..hp = p.maxHp
          ..cooldowns[0] = 0;
      }
      tick(w, {
        for (final p in [a, b]) p.id: PlayerInput(cast: 0, aimX: drake.x - p.x, aimY: drake.y - p.y),
      });
    }
    expect(w.drakeFighters, containsAll([a.id, b.id]));
    // B dies in that fight; A walks away: the drake resets.
    w.debugDamage(a, b, 1e6, -1);
    expect(w.drakeFallen.contains(b.id), isTrue);
    w.debugTeleport(a, w.map.bases[0].x, w.map.bases[0].y);
    for (var i = 0; i < 30 * 12 && (!b.alive || drake.returning || drake.target >= 0 || drake.hp < drake.maxHp); i++) {
      tick(w);
    }
    expect(drake.returning, isFalse);
    expect(drake.hp, drake.maxHp);
    expect(b.alive, isTrue);
    // A new fight: B (back from the dead) finishes the drake alone.
    near(w, b, drake, math.pi, 250);
    drake.hp = 1;
    for (var i = 0; i < 60 && w.monsters.contains(drake); i++) {
      b
        ..hp = b.maxHp
        ..cooldowns[0] = 0;
      tick(w, {b.id: PlayerInput(cast: 0, aimX: drake.x - b.x, aimY: drake.y - b.y)});
    }
    expect(w.monsters.contains(drake), isFalse);
    expect(b.hasDrakeTier(1), isTrue, reason: 'B fought and survived the fight that killed the drake');
    expect(a.hasDrake, isFalse, reason: 'A left the previous, abandoned fight');
  });

  test('a death clears a pending basic wind-up (no stale attack after the respawn)', () {
    final w = world();
    final a = w.addPlayer('A', 0, Heroes.pyra);
    final b = w.addPlayer('B', 1, Heroes.brann);
    start(w);
    final (x, y) = openGround(w);
    a
      ..x = x
      ..y = y;
    b
      ..x = x + 250
      ..y = y;
    tick(w, {a.id: PlayerInput(cast: 0, aimX: 250, aimY: 0)});
    expect(a.windupSlot, 0);
    expect(a.windupTimer, greaterThan(0));
    w.debugDamage(b, a, 1e6, -1);
    expect(a.alive, isFalse);
    expect(a.windupTimer, 0);
    events.clear();
    for (var i = 0; i < 30 * 4 && !a.alive; i++) {
      tick(w);
    }
    expect(a.alive, isTrue);
    for (var i = 0; i < 15; i++) {
      tick(w);
    }
    expect(events.any((e) => e.type == EventType.cast && e.a == a.id), isFalse);
    expect(a.moveSpeed(), greaterThan(0), reason: 'not planted by an old wind-up');
  });

  test('a death puts out the torment staff burn', () {
    final w = world();
    final a = w.addPlayer('A', 0, Heroes.kael);
    final b = w.addPlayer('B', 1, Heroes.brann);
    start(w);
    a.inv[0] = ShopItems.tormentStaff.index;
    a.refreshItems();
    w.debugDamage(a, b, 1, 1);
    expect(b.spellBurnTimer, greaterThan(0));
    w.debugDamage(a, b, 1e6, 1);
    expect(b.alive, isFalse);
    expect(b.spellBurnTimer, lessThanOrEqualTo(0));
  });

  test('selling the hunter trophy drops its stacks', () {
    final w = world();
    final a = w.addPlayer('A', 0, Heroes.kael);
    w.addPlayer('B', 1, Heroes.brann);
    start(w);
    final base = a.damageMul;
    a.inv[0] = ShopItems.hunterTrophy.index;
    a.refreshItems();
    a.trophyPower = a.items.trophyStacks;
    expect(a.damageMul, greaterThan(base));
    tick(w, {a.id: PlayerInput(buy: -1)});
    expect(a.inv[0], -1);
    expect(a.damageMul, closeTo(base, 1e-9));
  });

  test('a spell released at the end of its wind-up cancels a recall', () {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)
      ..jungleEnabled = false
      ..zoneEnabled = false
      ..endless = true;
    final a = w.addPlayer('A', 0, Heroes.glacius);
    w.addPlayer('B', 1, Heroes.pyra);
    start(w);
    final (x, y) = openGround(w);
    a
      ..x = x
      ..y = y
      ..mana = a.maxMana;
    tick(w, {a.id: PlayerInput(cast: 5, aimX: 400, aimY: 0)});
    expect(a.windupTimer, greaterThan(0));
    tick(w, {a.id: PlayerInput(recall: true)});
    expect(a.channel, Channel.recall);
    for (var i = 0; i < 8; i++) {
      tick(w);
    }
    expect(w.projectiles.where((pr) => pr.spell == Spells.frostLance.index), isNotEmpty);
    expect(a.channel, Channel.none, reason: 'casting cancels the recall');
  });

  test('bots do not hover at an enemy fountain after loot they cannot reach', () {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)
      ..jungleEnabled = false
      ..zoneEnabled = false
      ..endless = true;
    final a = w.addPlayer('A', 0, Heroes.brann, isBot: true);
    final b = w.addPlayer('B', 1, Heroes.pyra);
    start(w);
    final brain = BotBrain(a.id, 3, skill: 0.6);
    // B waits at its fountain; a gold pile lies inside its fountain's reach.
    final base = w.map.bases[1];
    final ang = math.atan2(w.map.centerY - base.y, w.map.centerX - base.x);
    final (gx, gy) = w.map.pushOut(base.x + math.cos(ang) * 470, base.y + math.sin(ang) * 470, 16);
    w.loot.add(LootDrop(w.nextId(), LootDrop.gold, 30, gx, gy));
    w.debugTeleport(a, base.x + math.cos(ang) * 720, base.y + math.sin(ang) * 720);
    var near = 0;
    for (var i = 0; i < 30 * 20; i++) {
      tick(w, {a.id: brain.think(w, a), b.id: PlayerInput()});
      // Bots slide along the edge of an enemy base's reach (up to ~710).
      if (dist(a.x, a.y, base.x, base.y) < GameConfig.fountainRange + 200) near++;
    }
    expect(a.alive, isTrue);
    expect(near, lessThan(30 * 8), reason: 'the bot went on with its life instead of circling the fountain');
  });

  test('a melee basic locked at the wind-up misses a target that vanished into stealth', () {
    final w = world();
    final a = w.addPlayer('A', 0, Heroes.brann);
    final b = w.addPlayer('B', 1, Heroes.umbra);
    start(w);
    final (x, y) = openGround(w);
    a
      ..x = x
      ..y = y
      ..lungeCooldown = 99; // no opener hop
    b
      ..x = x + 100
      ..y = y;
    tick(w, {a.id: PlayerInput(cast: 0, aimX: 100, aimY: 0)});
    expect(a.basicTarget, b.id);
    // Umbra slips into stealth and steps out of the swing (still within the
    // commit leeway), unseen by A.
    b
      ..stealthTimer = 3
      ..x = x + Heroes.brann.basic.range + b.radius + 60;
    expect(Vision.teamSees([a], a.team, b, w.map), isFalse);
    final hp = b.hp;
    for (var i = 0; i < 10; i++) {
      tick(w, {a.id: PlayerInput(cast: 0, aimX: 100, aimY: 0)});
    }
    expect(b.hp, hp);
  });
}
