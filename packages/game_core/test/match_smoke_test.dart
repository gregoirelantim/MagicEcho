import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

World runMatch(int seed, GameMode mode, {int maxTicks = 30 * 60 * 18}) {
  final map = MapGenerator.generate(seed, size: mode.mapSize, spawns: mode.teamCount > 10 ? mode.teamCount : 10);
  final w = World(map: map, mode: mode, seed: seed);
  final brains = <BotBrain>[];
  for (var i = 0; i < mode.maxPlayers; i++) {
    final p = w.addPlayer('Bot$i', i ~/ mode.teamSize, Heroes.all[i % Heroes.all.length], isBot: true);
    brains.add(BotBrain(p.id, seed * 31 + i, skill: 0.5 + (i % 3) * 0.2));
  }
  for (var t = 0; t < maxTicks && !w.ended; t++) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, brains[p.id].think(w, p));
    }
    w.update();
  }
  return w;
}

void main() {
  test('a solo match between 8 bots ends with a winner', () {
    final sw = Stopwatch()..start();
    final w = runMatch(42, GameMode.solo);
    sw.stop();
    print('solo: ended=${w.ended} winnerTeam=${w.winnerTeam} '
        'time=${w.time.toStringAsFixed(1)}s ticks=${w.tick} '
        'cpu=${sw.elapsedMilliseconds}ms '
        'kills=${w.players.map((p) => '${p.hero.name}:${p.kills}/#${p.placement}').join(' ')}');
    expect(w.ended, isTrue);
  });

  test('determinism: same seed, same result', () {
    final a = runMatch(7, GameMode.solo, maxTicks: 30 * 60);
    final b = runMatch(7, GameMode.solo, maxTicks: 30 * 60);
    for (var i = 0; i < a.players.length; i++) {
      expect(a.players[i].x, b.players[i].x);
      expect(a.players[i].hp, b.players[i].hp);
    }
  });

  test('duos and squads end', () {
    for (final m in [GameMode.duos, GameMode.squads, GameMode.quick]) {
      final w = runMatch(99, m);
      print('${m.name}: ended=${w.ended} winner=${w.winnerTeam} time=${w.time.toStringAsFixed(1)}s');
      expect(w.ended, isTrue);
    }
  });
}
