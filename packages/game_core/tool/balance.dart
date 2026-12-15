// Bot-vs-bot balance report: dart run tool/balance.dart [matches] [mode]
//
// Heroes and bot skill levels rotate across slots so every hero meets every
// seat and skill equally often; prints win rate, average placement, kills,
// damage and survival time per hero.
import 'dart:io';

import 'package:game_core/game_core.dart';

class _Stat {
  int games = 0, wins = 0, top3 = 0, kills = 0;
  double place = 0, damage = 0, alive = 0;
}

void main(List<String> args) {
  final n = args.isNotEmpty ? int.parse(args[0]) : 70;
  final mode = args.length > 1 ? GameMode.values.byName(args[1]) : GameMode.solo;
  final heroes = Heroes.all;
  final stats = [for (final _ in heroes) _Stat()];
  final sw = Stopwatch()..start();
  for (var m = 0; m < n; m++) {
    final seed = 1000 + m;
    final map = MapGenerator.generate(seed, size: mode.mapSize, spawns: mode.teamCount > 10 ? mode.teamCount : 10);
    final w = World(map: map, mode: mode, seed: seed);
    final brains = <BotBrain>[];
    final heroOf = <int>[];
    for (var i = 0; i < mode.maxPlayers; i++) {
      final h = (i + m) % heroes.length;
      final p = w.addPlayer('Bot$i', i ~/ mode.teamSize, heroes[h], isBot: true);
      // skill rotates independently of the hero
      brains.add(BotBrain(p.id, seed * 31 + i, skill: 0.5 + ((i + m ~/ heroes.length) % 3) * 0.2));
      heroOf.add(h);
    }
    final death = List<double>.filled(w.players.length, -1);
    for (var t = 0; t < 30 * 60 * 18 && !w.ended; t++) {
      w.beginTick();
      for (final p in w.players) {
        w.applyInput(p, brains[p.id].think(w, p));
      }
      w.update();
      for (final p in w.players) {
        if (!p.alive && death[p.id] < 0 && p.placement > 0) death[p.id] = w.time;
      }
    }
    final teams = mode.maxPlayers ~/ mode.teamSize;
    for (final p in w.players) {
      final s = stats[heroOf[p.id]];
      final won = w.winnerTeam == p.team;
      final place = won ? 1 : (p.placement > 0 ? p.placement : teams);
      s
        ..games += 1
        ..wins += won ? 1 : 0
        ..top3 += place <= 3 ? 1 : 0
        ..kills += p.kills
        ..place += place
        ..damage += p.damageDealt
        ..alive += death[p.id] < 0 ? w.time : death[p.id];
    }
    if ((m + 1) % 10 == 0) stderr.writeln('${m + 1}/$n matches (${sw.elapsed.inSeconds}s)');
  }
  final fair = 100 / (mode.maxPlayers / mode.teamSize);
  print('${mode.name}: $n matches, fair win rate ${fair.toStringAsFixed(1)}%');
  print('hero        win%   top3%  place  kills  damage  alive(s)');
  final order = List.generate(heroes.length, (i) => i)
    ..sort((a, b) => stats[b].wins / stats[b].games.clamp(1, 1 << 30) > stats[a].wins / stats[a].games.clamp(1, 1 << 30) ? 1 : -1);
  for (final i in order) {
    final s = stats[i];
    final g = s.games.clamp(1, 1 << 30);
    print('${heroes[i].name.padRight(10)} ${(100 * s.wins / g).toStringAsFixed(1).padLeft(5)}  '
        '${(100 * s.top3 / g).toStringAsFixed(1).padLeft(5)}  ${(s.place / g).toStringAsFixed(2).padLeft(5)}  '
        '${(s.kills / g).toStringAsFixed(2).padLeft(5)}  ${(s.damage / g).round().toString().padLeft(6)}  '
        '${(s.alive / g).round().toString().padLeft(7)}');
  }
}
