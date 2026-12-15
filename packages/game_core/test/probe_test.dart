import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Echo probe: crosses the map, reveals enemies near its path, no damage,
/// goes on cooldown, and the snapshot carries it.
void main() {
  test('probe reveals along its line and cools down', () {
    final map = MapGenerator.generate(5, size: GameMode.solo.mapSize);
    final w = World(map: map, mode: GameMode.solo, seed: 5);
    final a = w.addPlayer('A', 0, Heroes.pyra, isBot: true);
    final b = w.addPlayer('B', 1, Heroes.kael, isBot: true);
    w.time = 1; // past the countdown
    // B far away on A's right, on the probe line.
    final (ax, ay) = map.pushOut(map.width * 0.2, map.height * 0.5, a.radius);
    a
      ..x = ax
      ..y = ay
      ..probeCooldown = 0;
    final (bx, by) = map.pushOut(map.width * 0.2 + 1500, map.height * 0.5, b.radius);
    b
      ..x = bx
      ..y = by;
    final hp = b.hp;
    w.beginTick();
    w.applyInput(a, PlayerInput(probe: true, aimX: 1000, aimY: (by - ay) / (bx - ax) * 1000));
    w.applyInput(b, PlayerInput());
    w.update();
    expect(a.probeCooldown, GameConfig.probeCooldown);
    expect(w.probes.length, 1);
    var revealed = false;
    for (var t = 0; t < 30 * 4 && !revealed; t++) {
      w.beginTick();
      w.applyInput(a, PlayerInput());
      w.applyInput(b, PlayerInput());
      w.update();
      revealed = (b.teamReveal[a.team] ?? 0) > 0;
    }
    expect(revealed, isTrue);
    expect(b.hp, hp);
    // Snapshot round trip carries the wave and the probe cooldown.
    final snap = SnapshotCodec.decode(SnapshotCodec.encode(w, a, 0, recipientId: a.id), (id) => w.byId(id)!);
    expect(snap.probes, isNotEmpty);
    expect(snap.self!.probeCooldown, greaterThan(70));
    // A second probe while cooling down does nothing.
    w.beginTick();
    w.applyInput(a, PlayerInput(probe: true, aimX: 0, aimY: 1000));
    w.update();
    expect(w.probes.length, lessThanOrEqualTo(1));
  });
}
