import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  test('Rempart sends damage back and slows Brann', () {
    final map = MapGenerator.generate(5, size: 3700, spawns: 10);
    final w = World(map: map, mode: GameMode.quick, seed: 5)..basesEnabled = false
      ..zoneEnabled = false
      ..jungleEnabled = false;
    final b = w.addPlayer('B', 0, Heroes.brann);
    final k = w.addPlayer('K', 1, Heroes.kael);
    final base = b.moveSpeed();
    b.barrierTimer = 3;
    expect(b.moveSpeed(), closeTo(base * (1 - GameConfig.bulwarkSlow), 0.01));
    final hp0 = k.hp;
    w.debugDamage(k, b, 100, Heroes.kael.basic.index);
    expect(k.hp, lessThan(hp0), reason: 'reflected');
    final hp1 = k.hp;
    b.barrierTimer = 0;
    w.debugDamage(k, b, 100, Heroes.kael.basic.index);
    expect(k.hp, hp1, reason: 'no reflect without the barrier');
  });
}
