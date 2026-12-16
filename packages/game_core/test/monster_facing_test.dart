import 'dart:math' as math;

import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Wild Rift style monsters: planted and facing kept after a strike,
/// capped turn rate; Umbra's backstab works on them.
void main() {
  World setup(HeroDef hero) {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)
      ..zoneEnabled = false
      ..basesEnabled = false
      ..endless = true;
    w.addPlayer('A', 0, hero);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    for (var i = 0; i < 5; i++) {
      w.beginTick();
      w.update();
    }
    w.players[0].spawnShieldTimer = 0;
    return w;
  }

  void tick(World w, [PlayerInput? a]) {
    w.beginTick();
    w.applyInput(w.players[0], a ?? PlayerInput());
    w.update();
  }

  Monster wolfOf(World w) =>
      w.monsters.firstWhere((m) => m.camp >= 0 && m.def.attack == MonsterAttack.melee && !m.def.epic);

  test('a monster stays planted and keeps its facing after a strike, and turns at a capped rate', () {
    final w = setup(Heroes.brann);
    final a = w.players[0];
    final m = wolfOf(w);
    w.debugTeleport(a, m.x + 60, m.y);
    // aggro it
    m.target = a.id;
    var struck = false;
    for (var i = 0; i < 90 && !struck; i++) {
      a.hp = a.maxHp;
      tick(w);
      struck = m.recover > 0;
    }
    expect(struck, isTrue, reason: 'the wolf struck');
    final (mx, my, aim) = (m.x, m.y, m.aim);
    // walk behind it while it recovers: it neither moves nor turns
    w.debugTeleport(a, m.x - 60, m.y + 5);
    tick(w);
    tick(w);
    expect(m.x, mx);
    expect(m.y, my);
    expect(m.aim, aim);
    // then it turns towards A gradually (not in one tick)
    while (m.recover > 0) {
      tick(w);
    }
    final before = m.aim;
    tick(w);
    final turned = wrapAngle(m.aim - before).abs();
    expect(turned, greaterThan(0));
    expect(turned, lessThanOrEqualTo(GameConfig.monsterTurnRate / 30 + 1e-6));
  });

  test("Umbra's basic attacks backstab monsters (+30 % from behind)", () {
    double hitFrom(double side) {
      final w = setup(Heroes.umbra);
      final a = w.players[0];
      final m = wolfOf(w);
      m
        ..aim = 0
        ..recover = 5 // stays planted facing +x
        ..target = a.id;
      w.debugTeleport(a, m.x + side * 70, m.y);
      final hp0 = m.hp;
      for (var i = 0; i < 40 && m.hp == hp0; i++) {
        a
          ..hp = a.maxHp
          ..cooldowns[0] = 0;
        m.recover = 5;
        tick(w, PlayerInput(cast: 0, aimX: m.x - a.x, aimY: m.y - a.y));
      }
      return hp0 - m.hp;
    }

    final front = hitFrom(1), back = hitFrom(-1);
    expect(front, greaterThan(0));
    expect(back / front, closeTo(1.3, 0.05));
  });

  test('angle helper sanity', () => expect(wrapAngle(math.pi * 3).abs(), closeTo(math.pi, 1e-9)));
}
