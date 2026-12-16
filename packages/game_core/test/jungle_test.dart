import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  test('map has camps, the drake pit and two colossus lairs', () {
    final map = MapGenerator.generate(3);
    expect(map.camps.length, greaterThanOrEqualTo(12));
    expect(map.lairs.length, 3);
    expect(map.lairs.where((l) => l.type == 1).length, 1);
  });

  test('bots farm: levels, ranks, orbs and augments progress', () {
    final map = MapGenerator.generate(11);
    final w = World(map: map, mode: GameMode.solo, seed: 11);
    final brains = <BotBrain>[];
    for (var i = 0; i < 8; i++) {
      final p = w.addPlayer('Bot$i', i, Heroes.all[i % Heroes.all.length], isBot: true);
      brains.add(BotBrain(p.id, 100 + i, skill: 0.7));
    }
    var monsterKills = 0, epicSpawns = 0, levelUps = 0, picks = 0, respawns = 0;
    for (var t = 0; t < 30 * 360 && !w.ended; t++) {
      w.beginTick();
      for (final p in w.players) {
        w.applyInput(p, brains[p.id].think(w, p));
      }
      w.update();
      for (final e in w.events) {
        if (e.type == EventType.monsterKilled) monsterKills++;
        if (e.type == EventType.epicSpawn) epicSpawns++;
        if (e.type == EventType.levelUp) levelUps++;
        if (e.type == EventType.augPicked) picks++;
        if (e.type == EventType.respawned) respawns++;
      }
    }
    final best = w.players.reduce((a, b) => a.level >= b.level ? a : b);
    print('t=${w.time.toStringAsFixed(0)}s monsterKills=$monsterKills epics=$epicSpawns '
        'levelUps=$levelUps augPicks=$picks respawns=$respawns best=${best.hero.name} lvl ${best.level} '
        'ranks=${best.ranks} augs=${best.augmentCount}');
    expect(monsterKills, greaterThan(5));
    expect(levelUps, greaterThan(5));
    expect(picks, greaterThan(0));
    expect(respawns, greaterThan(0));
    expect(w.players.any((p) => p.ranks.any((r) => r > 1)), isTrue);
  });

  test('upgrade and pick inputs', () {
    final map = MapGenerator.generate(5);
    final w = World(map: map, mode: GameMode.solo, seed: 5)..jungleEnabled = false;
    final p = w.addPlayer('A', 0, Heroes.all[0]);
    w.addPlayer('B', 1, Heroes.all[1]);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    // Level 1: the three spells are learned, no point, ultimate locked.
    expect(p.skillPoints, 0);
    expect(p.learned(1), isTrue);
    expect(p.learned(2), isTrue);
    expect(p.learned(5), isTrue);
    expect(p.learned(3), isFalse);
    expect(p.canRankUp(3), isFalse);
    void up(int slot) {
      w.beginTick();
      w.applyInput(p, PlayerInput(seq: 1)..upgrade = slot);
      w.update();
    }

    p.level = 2;
    expect(p.canRankUp(3), isFalse); // ultimate from level 3
    up(1);
    expect(p.ranks[0], 2);
    p.level = 6;
    up(1);
    expect(p.ranks[0], 3);
    expect(p.canRankUp(1), isFalse); // max rank 3
    up(2);
    up(5);
    expect(p.ranks, [3, 2, 0, 2]);
    expect(p.canRankUp(3), isTrue);
    up(3);
    expect(p.ranks[2], 1);
    expect(p.canRankUp(3), isFalse); // rank 2 at level 7
    p.level = 7;
    expect(p.canRankUp(3), isTrue);
    p.relicOffered = true; // the level-5 relic choice is tested elsewhere
    p.augChoices
      ..clear()
      ..addAll([Items.augments.indexOf(Items.augVision), 0, 1]);
    w.beginTick();
    w.applyInput(p, PlayerInput(seq: 2)..pick = 0);
    w.update();
    expect(p.augChoices, isEmpty);
    expect(p.augLevels[Items.augments.indexOf(Items.augVision)], 1);
  });
}
