import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Wild Rift basic attacks: one target in reach, no charge, nothing hit
/// without a target.
void main() {
  late World w;
  late Player a, e;
  var seq = 0;
  var sx = 0.0, sy = 0.0;

  void tick([PlayerInput? forA]) {
    w.beginTick();
    w.applyInput(a, forA ?? PlayerInput(seq: ++seq));
    w.applyInput(e, PlayerInput(seq: ++seq));
    w.update();
  }

  void setup(HeroDef hero, double gap) {
    final map = MapGenerator.generate(5);
    w = World(map: map, mode: GameMode.solo, seed: 5)
      ..basesEnabled = false
      ..zoneEnabled = false
      ..endless = true;
    a = w.addPlayer('A', 0, hero)..ranks.fillRange(0, 4, 1);
    e = w.addPlayer('E', 1, Heroes.brann)..ranks.fillRange(0, 4, 1);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    search:
    for (var y = 400.0; y < map.height - 400; y += 37) {
      for (var x = 400.0; x < map.width - 1200; x += 41) {
        var ok = true;
        for (var k = -200.0; k <= 1000 && ok; k += 20) {
          for (var j = -150.0; j <= 150 && ok; j += 50) {
            if (map.circleBlocked(x + k, y + j, 30) || map.bushAt(x + k, y + j) >= 0) ok = false;
          }
        }
        if (ok) {
          sx = x;
          sy = y;
          break search;
        }
      }
    }
    w.loot.clear();
    w.monsters.clear();
    w.propTimers.fillRange(0, w.propTimers.length, 1e9);
    a
      ..x = sx
      ..y = sy;
    e
      ..x = sx + gap
      ..y = sy
      ..spawnShieldTimer = 0;
  }

  test('no basic attack can be charged', () {
    for (final h in Heroes.all) {
      expect(h.basic.chargeable, isFalse, reason: h.name);
      expect(h.basic.pierce, isFalse, reason: h.name);
      expect(h.basic.bounces, 0, reason: h.name);
    }
  });

  test('no basic attack into the void: no wind-up, no projectile, no cooldown', () {
    setup(Heroes.kael, 900);
    tick(PlayerInput(seq: ++seq, cast: 0, aimX: 300, aimY: 0));
    expect(a.windupTimer, 0);
    for (var i = 0; i < 12; i++) {
      tick();
    }
    expect(w.projectiles, isEmpty);
    expect(a.cooldowns[0], lessThanOrEqualTo(0));
  });

  test('a launched ranged basic always reaches its target (dash, stealth)', () {
    setup(Heroes.kael, 250);
    final hp0 = e.hp + e.shield;
    tick(PlayerInput(seq: ++seq, cast: 0, aimX: 250, aimY: 0));
    expect(a.windupTimer, greaterThan(0));
    // During the wind-up the target steps away, out of range.
    e.y = sy + 200;
    for (var i = 0; i < 12 && w.projectiles.isEmpty; i++) {
      tick();
    }
    expect(w.projectiles, isNotEmpty);
    // In flight it dashes further and vanishes.
    e
      ..x = sx + 500
      ..y = sy - 150
      ..stealthTimer = 3;
    for (var i = 0; i < 40 && w.projectiles.isNotEmpty; i++) {
      tick();
    }
    expect(e.hp + e.shield, lessThan(hp0));
  });

  test('a started melee basic lands on its target even after a step back', () {
    setup(Heroes.vhar, 100);
    final hp0 = e.hp + e.shield;
    tick(PlayerInput(seq: ++seq, cast: 0, aimX: 100, aimY: 0));
    expect(a.windupTimer, greaterThan(0));
    e.x = sx + 330;
    for (var i = 0; i < 12; i++) {
      tick();
    }
    expect(e.hp + e.shield, lessThan(hp0));
  });

  test('a melee basic whose target got away hits one enemy, not the whole arc', () {
    setup(Heroes.vhar, 95);
    final f = w.addPlayer('F', 2, Heroes.brann)..spawnShieldTimer = 0;
    final g = w.addPlayer('G', 3, Heroes.brann)..spawnShieldTimer = 0;
    tick(PlayerInput(seq: ++seq, cast: 0, aimX: 95, aimY: 0));
    // The locked target leaves; two others stand in the swing.
    e.x = sx + 900;
    f
      ..x = sx + 80
      ..y = sy - 45;
    g
      ..x = sx + 80
      ..y = sy + 45;
    final f0 = f.hp, g0 = g.hp;
    for (var i = 0; i < 20; i++) {
      tick(i < 10 ? PlayerInput(seq: ++seq, cast: 0, aimX: 95, aimY: 0) : null);
    }
    final hit = (f.hp < f0 ? 1 : 0) + (g.hp < g0 ? 1 : 0);
    expect(hit, 1);
  });
}
