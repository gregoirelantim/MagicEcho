import 'dart:math' as math;

import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// MOBA phase: team bases (barrier, fountain, regen), recall, the drake.
void main() {
  World setup({bool jungle = false}) {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)
      ..jungleEnabled = jungle
      ..zoneEnabled = false
      ..endless = true;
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

  final events = <GameEvent>[];
  void tick(World w, [Map<int, PlayerInput>? ins]) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, ins?[p.id] ?? PlayerInput());
    }
    w.update();
    events.addAll(w.events);
  }

  test('players start in their base; one base per team on a ring', () {
    final w = setup();
    expect(w.map.bases.length, 16);
    final a = w.players[0], b = w.players[1];
    expect(w.inOwnBase(a), isTrue);
    expect(w.inOwnBase(b), isTrue);
    final r0 = dist(w.map.bases[0].x, w.map.bases[0].y, w.map.centerX, w.map.centerY);
    for (final base in w.map.bases) {
      expect(dist(base.x, base.y, w.map.centerX, w.map.centerY), closeTo(r0, 1));
    }
    // Camps stay out of every fountain's reach.
    for (final c in w.map.camps) {
      for (final base in w.map.bases) {
        expect(dist(c.x, c.y, base.x, base.y), greaterThan(GameConfig.fountainRange));
      }
    }
  });

  test('enemy heroes are blocked by the base barrier and projectiles stop at it', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    final base = w.map.bases[0];
    // B walks straight at A's fountain from outside the platform.
    final ang = math.atan2(w.map.centerY - base.y, w.map.centerX - base.x);
    b
      ..x = base.x + math.cos(ang) * 330
      ..y = base.y + math.sin(ang) * 330
      ..hp = 1e6; // survive the fountain for this test
    var closest = double.infinity;
    for (var i = 0; i < 45; i++) {
      tick(w, {b.id: PlayerInput(moveX: -math.cos(ang), moveY: -math.sin(ang))});
      closest = math.min(closest, dist(b.x, b.y, base.x, base.y));
    }
    expect(closest, greaterThanOrEqualTo(GameConfig.baseRadius + b.radius - 1));
    // A, inside, takes no damage from B.
    final hp = a.hp;
    expect(w.debugDamage(b, a, 500, Spells.byIndex(0).index), 0);
    expect(a.hp, hp);
  });

  test('the fountain kills a diver', () {
    final w = setup();
    final b = w.players[1];
    final base = w.map.bases[0];
    events.clear();
    b
      ..x = base.x + 300
      ..y = base.y;
    final (x, y) = w.map.pushOut(b.x, b.y, b.radius);
    b
      ..x = x
      ..y = y
      ..hp = b.maxHp;
    var died = false;
    for (var i = 0; i < 60 && !died; i++) {
      tick(w);
      died = !b.alive;
    }
    expect(events.where((e) => e.type == EventType.fountainShot && e.a == b.id).length, greaterThanOrEqualTo(3));
    expect(died, isTrue);
    expect(b.respawning, isTrue); // before 9:00: comes back
    for (var i = 0; i < 30 * 4; i++) {
      tick(w);
    }
    expect(b.alive, isTrue);
    expect(w.inOwnBase(b), isTrue); // respawned in its own base
  });

  test('allies heal fast in their base and may shop in combat', () {
    final w = setup();
    final a = w.players[0];
    a
      ..hp = a.maxHp * 0.2
      ..mana = 0
      ..combatTimer = 4
      ..lastDamageTime = w.time;
    for (var i = 0; i < 30 * 3; i++) {
      tick(w);
    }
    expect(a.hp, greaterThan(a.maxHp * 0.45));
    expect(a.mana, greaterThan(a.maxMana * 0.25));
    a.combatTimer = 4;
    a.gold = 5000;
    tick(w, {a.id: PlayerInput(buy: ShopItems.crystal.index + 1)});
    expect(a.inv.contains(ShopItems.crystal.index), isTrue);
  });

  test('recall: back to base after 3 s, cancelled by damage or movement', () {
    final w = setup();
    final a = w.players[0], b = w.players[1];
    final (cx, cy) = w.map.pushOut(w.map.centerX + 700, w.map.centerY, a.radius);
    a
      ..x = cx
      ..y = cy;
    events.clear();
    tick(w, {a.id: PlayerInput(recall: true)});
    expect(a.channel, Channel.recall);
    for (var i = 0; i < 30 * 2.5; i++) {
      tick(w);
    }
    expect(w.inOwnBase(a), isFalse);
    for (var i = 0; i < 30 * 0.6; i++) {
      tick(w);
    }
    expect(w.inOwnBase(a), isTrue);
    expect(events.any((e) => e.type == EventType.recall && e.a == a.id), isTrue);

    // Damage cancels it.
    a
      ..x = cx
      ..y = cy;
    tick(w, {a.id: PlayerInput(recall: true)});
    for (var i = 0; i < 30; i++) {
      tick(w);
    }
    expect(a.channel, Channel.recall);
    w.debugDamage(b, a, 50, Spells.byIndex(0).index);
    expect(a.channel, Channel.none);
    for (var i = 0; i < 30 * 3; i++) {
      tick(w);
    }
    expect(w.inOwnBase(a), isFalse);

    // Moving cancels it.
    tick(w, {a.id: PlayerInput(recall: true)});
    expect(a.channel, Channel.recall);
    tick(w, {a.id: PlayerInput(moveX: 1)});
    expect(a.channel, Channel.none);
  });

  test('drake spawns at its three fixed times, stronger each time, with a growing bonus', () {
    final w = setup(jungle: true);
    final a = w.players[0];
    events.clear();
    Monster? drake() => w.monsters.where((m) => m.def == Monsters.wyrm).firstOrNull;
    final dt = GameConfig.drakeTimes;
    while (w.time < dt[0] - 1) {
      tick(w);
    }
    expect(drake(), isNull);
    expect(events.any((e) => e.type == EventType.drakeSoon && e.value == 1), isTrue);
    while (w.time < dt[0] + 1) {
      tick(w);
    }
    final d1 = drake()!;
    expect(d1.tier, 1);
    expect(dist(d1.x, d1.y, w.map.centerX, w.map.centerY), lessThan(5));
    final hp1 = d1.maxHp, dmg1 = d1.damage;

    // Kill the first one: tier 1 bonus for A's team.
    final (px, py) = w.map.pushOut(d1.x + 160, d1.y, a.radius);
    a
      ..x = px
      ..y = py
      ..hp = a.maxHp
      ..alive = true;
    d1.hp = 1;
    for (var i = 0; i < 60 && w.monsters.contains(d1); i++) {
      a.cooldowns[0] = 0;
      tick(w, {a.id: PlayerInput(cast: 0, aimX: d1.x - a.x, aimY: d1.y - a.y)});
    }
    expect(w.monsters.contains(d1), isFalse);
    expect(a.drakeTier, 1); // tier 1 bonus bit
    expect(a.hasDrake, isTrue);
    expect(events.any((e) => e.type == EventType.epicKilled && e.x2 == 1), isTrue);
    expect(w.epicTimerView(0), greaterThan(dt[1] - dt[0] - 40)); // next one

    // Send A home so it does not fight the next drakes.
    w.debugTeleport(a, w.map.bases[0].x, w.map.bases[0].y);
    while (w.time < dt[1] + 1) {
      tick(w);
    }
    final d2 = drake()!;
    expect(d2.tier, 2);
    expect(d2.maxHp, greaterThan(hp1 * 1.6));
    expect(d2.damage, greaterThan(dmg1 * 1.3));
    final hp2 = d2.maxHp;
    // Uncontested: the second drake evolves in place at the third time.
    while (w.time < dt[2] + 1) {
      tick(w);
    }
    final d3 = drake()!;
    expect(identical(d3, d2), isTrue);
    expect(d3.tier, 3);
    expect(d3.maxHp, greaterThan(hp2 * 1.3));
    print('drake max HP (solo): ${hp1.round()} / ${hp2.round()} / ${d3.maxHp.round()}, '
        'damage ${dmg1.round()} / ${d3.damage.round()}');
    expect(events.where((e) => e.type == EventType.epicSpawn && e.extra == 1).map((e) => e.value).toList(), [1, 2, 3]);
    while (w.time < dt[2] + 120) {
      tick(w);
    }
    expect(w.monsters.where((m) => m.def == Monsters.wyrm).length, 1); // no 4th spawn
  });

  test('bases switch off at the respawn cutoff', () {
    final w = setup();
    final b = w.players[1];
    final base = w.map.bases[0];
    events.clear();
    while (w.time < GameConfig.respawnCutoff + 0.5) {
      tick(w);
    }
    expect(w.basesOn, isFalse);
    expect(events.any((e) => e.type == EventType.basesDown), isTrue);
    // An enemy may now walk in, unharmed.
    final (x, y) = w.map.pushOut(base.x + 330, base.y, b.radius);
    b
      ..x = x
      ..y = y;
    final hp = b.hp;
    for (var i = 0; i < 45; i++) {
      tick(w, {b.id: PlayerInput(moveX: -1)});
    }
    expect(dist(b.x, b.y, base.x, base.y), lessThan(GameConfig.baseRadius));
    expect(b.hp, greaterThanOrEqualTo(hp));
    // Recall is gone too.
    tick(w, {b.id: PlayerInput(recall: true)});
    expect(b.channel, Channel.none);
  });

  test('drake bonus: every surviving fighter (any team), for good, stacking', () {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)
      ..jungleEnabled = true
      ..zoneEnabled = false
      ..endless = true;
    final a = w.addPlayer('A', 0, Heroes.kael);
    final b = w.addPlayer('B', 1, Heroes.kael);
    final c = w.addPlayer('C', 0, Heroes.brann);
    final d = w.addPlayer('D', 2, Heroes.kael);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    while (w.time < GameConfig.drakeTimes[0] + 1) {
      tick(w);
    }
    final drake = w.monsters.firstWhere((m) => m.def == Monsters.wyrm);
    void place(Player p, double ang) {
      final (px, py) = w.map.pushOut(drake.x + math.cos(ang) * 260, drake.y + math.sin(ang) * 260, p.radius);
      p
        ..x = px
        ..y = py
        ..spawnShieldTimer = 0;
    }

    place(a, 0);
    place(b, math.pi / 2);
    place(d, math.pi);
    // A, B and D hit the drake (players far from each other: no hero fights).
    for (var i = 0; i < 45; i++) {
      for (final p in [a, b, d]) {
        p
          ..hp = p.maxHp
          ..cooldowns[0] = 0;
      }
      drake.hp = drake.maxHp;
      tick(w, {
        for (final p in [a, b, d]) p.id: PlayerInput(cast: 0, aimX: drake.x - p.x, aimY: drake.y - p.y),
      });
    }
    expect(w.drakeFighters, containsAll([a.id, b.id, d.id]));
    expect(w.drakeFighters.contains(c.id), isFalse);
    // D dies during the fight: no bonus, even after coming back.
    w.debugDamage(b, d, 1e6, -1);
    expect(w.drakeFallen.contains(d.id), isTrue);
    drake.hp = 1;
    for (var i = 0; i < 60 && w.monsters.contains(drake); i++) {
      a
        ..hp = a.maxHp
        ..cooldowns[0] = 0;
      tick(w, {a.id: PlayerInput(cast: 0, aimX: drake.x - a.x, aimY: drake.y - a.y)});
    }
    expect(w.monsters.contains(drake), isFalse);
    expect(a.hasDrakeTier(1), isTrue);
    expect(b.hasDrakeTier(1), isTrue, reason: 'enemy fighter who survived');
    expect(c.hasDrake, isFalse, reason: 'teammate who did not fight');
    expect(d.hasDrake, isFalse, reason: 'died during the fight');
    // Kept for good, through deaths, and stacking with the next tier.
    final mul1 = a.damageMul;
    a.drakeTier |= 1 << 1;
    expect(a.damageMul, greaterThan(mul1));
    w.debugDamage(b, a, 1e6, -1);
    for (var i = 0; i < 30 * 5; i++) {
      tick(w);
    }
    expect(a.alive, isTrue);
    expect(a.hasDrakeTier(1) && a.hasDrakeTier(2), isTrue);
  });
}
