// Server load estimate: dart run tool/load_bench.dart [players=10]
// Runs one match (bots think like server bots) and encodes a snapshot for
// every player each tick, like the real server, then reports the cost.
import 'package:game_core/game_core.dart';

void main(List<String> args) {
  final players = args.isNotEmpty ? int.parse(args[0]) : 10;
  final mode = GameMode.solo;
  final map = MapGenerator.generate(77, size: mode.mapSize, spawns: mode.teamCount > 10 ? mode.teamCount : 10);
  final w = World(map: map, mode: mode, seed: 77);
  final brains = <BotBrain>[];
  for (var i = 0; i < players; i++) {
    final p = w.addPlayer('P$i', i, Heroes.all[i % Heroes.all.length], isBot: true);
    brains.add(BotBrain(p.id, 7 + i, skill: 0.7));
  }
  final sim = Stopwatch(), enc = Stopwatch();
  var ticks = 0, bytes = 0;
  var worst = 0;
  final tickSw = Stopwatch();
  while (!w.ended && ticks < 30 * 60 * 12) {
    tickSw
      ..reset()
      ..start();
    sim.start();
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, brains[p.id].think(w, p));
    }
    w.update();
    sim.stop();
    enc.start();
    for (final p in w.players) {
      if (!p.alive && p.placement > 0) continue;
      bytes += SnapshotCodec.encode(w, p, ticks, recipientId: p.id).length;
    }
    enc.stop();
    ticks++;
    if (tickSw.elapsedMicroseconds > worst) worst = tickSw.elapsedMicroseconds;
  }
  final perTick = (sim.elapsedMicroseconds + enc.elapsedMicroseconds) / ticks;
  print('players=$players ticks=$ticks (${(ticks / 30).round()} s of game)');
  print('per tick: sim ${(sim.elapsedMicroseconds / ticks / 1000).toStringAsFixed(2)} ms + '
      'snapshots ${(enc.elapsedMicroseconds / ticks / 1000).toStringAsFixed(2)} ms = '
      '${(perTick / 1000).toStringAsFixed(2)} ms (worst ${(worst / 1000).toStringAsFixed(1)} ms)');
  print('one core budget at 30 Hz: 33.3 ms -> ~${(33300 * 0.6 / perTick).floor()} matches at 60% load');
  print('upload per player: ${(bytes / ticks / players * 30 / 1024).toStringAsFixed(1)} KB/s');
}
