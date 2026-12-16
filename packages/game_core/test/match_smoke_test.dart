import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Event counts of the last [runMatch] (kills, recalls, fountain shots...).
final Map<String, int> lastStats = {};

/// One line about the last match: length, kills, recalls, drakes.
String statsLine(World w) =>
    'time=${GameConfig.clock(w.time)} kills=${lastStats['kills'] ?? 0} '
    '(before cutoff ${lastStats['earlyKills'] ?? 0}) recalls=${lastStats['recalls'] ?? 0} '
    'fountainShots=${lastStats['fountain'] ?? 0} drakes=${w.drakeSpawns} drakeKills=${w.drakeKills.length} '
    'colossusKills=${lastStats['colossus'] ?? 0} monsterKills=${lastStats['monsters'] ?? 0}';

World runMatch(int seed, GameMode mode, {int maxTicks = 30 * 60 * 18}) {
  lastStats.clear();
  void count(String k) => lastStats[k] = (lastStats[k] ?? 0) + 1;
  final map = MapGenerator.generate(seed, size: mode.mapSize, spawns: mode.teamCount);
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
    for (final e in w.events) {
      switch (e.type) {
        case EventType.eliminated:
          count('kills');
          if (e.value >= 1) count('earlyKills');
        case EventType.recall:
          count('recalls');
        case EventType.fountainShot:
          count('fountain');
        case EventType.monsterKilled:
          count('monsters');
        case EventType.epicKilled:
          if (e.extra == 0) count('colossus');
        default:
      }
    }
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
    print('solo: ${statsLine(w)}');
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
      print('${m.name}: ended=${w.ended} winner=${w.winnerTeam} ${statsLine(w)}');
      expect(w.ended, isTrue);
    }
  });
}
