// 5v5 bot arena: full bot matches on the Wild Rift-like map, with pacing
// telemetry to compare with Wild Rift (game length, levels and gold by
// position at fixed times, CS, first turret, objectives, kills) and hero
// win rates.
//
//   dart run tool/moba_arena.dart <games> [jobs=6] [seed0=1] [verbose=0]
import 'dart:isolate';
import 'dart:math' as math;

import 'package:game_core/game_core.dart';

class Stats {
  final Map<String, List<double>> s = {};
  void add(String k, num v) => (s[k] ??= []).add(v.toDouble());
  void merge(Stats o) => o.s.forEach((k, v) => (s[k] ??= []).addAll(v));
  double mean(String k) {
    final l = s[k];
    if (l == null || l.isEmpty) return double.nan;
    return l.reduce((a, b) => a + b) / l.length;
  }

  int n(String k) => s[k]?.length ?? 0;
}

Stats runGame(int seed, bool verbose) {
  final st = Stats();
  final map = MobaMapGenerator.generate(seed);
  final w = World(map: map, mode: GameMode.moba, seed: seed);
  final rng = math.Random(seed);
  final brains = <PlayerInput Function(World, Player)>[];
  final heroes = <int>[];
  for (var team = 0; team < 2; team++) {
    final deck = List.generate(Heroes.all.length, (i) => i)..shuffle(rng);
    for (var pos = 0; pos < 5; pos++) {
      final h = deck[pos];
      final p = w.addPlayer('B${team}_$pos', team, Heroes.all[h], isBot: true)..position = pos;
      brains.add(BotBrain(p.id, seed * 131 + p.id, skill: 0.65).think);
      heroes.add(h);
    }
  }
  final checks = <double, String>{195: 'L5', 300: '5m', 465: 'L9', 600: '10m', 830: 'L13', 900: '15m', 1020: '17m'};
  var firstTurret = -1.0;
  var bytes = 0.0, frames = 0;
  final structuresAt = <int, int>{};
  const maxT = 30 * 60 * 35;
  for (var tick = 0; tick < maxT && !w.ended; tick++) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, brains[p.id](w, p));
    }
    w.update();
    if (tick % 10 == 0) {
      bytes += SnapshotCodec.encode(w, w.players[0], 0, recipientId: 0).length;
      frames++;
    }
    for (final e in w.events) {
      if (e.type == EventType.structureDown && e.value >= 0) {
        if (firstTurret < 0) firstTurret = w.time;
        final minute = (w.time / 60).floor();
        structuresAt[minute] = (structuresAt[minute] ?? 0) + 1;
      }
      if (e.type == EventType.epicKilled) {
        st.add('epic.${Monsters.byIndex(e.x2.round()).id}', w.time / 60);
      }
      if (e.type == EventType.cast && (Spells.byIndex(e.extra) == Spells.flash || (Spells.summoners.contains(Spells.byIndex(e.extra)) && Spells.byIndex(e.extra) != Spells.smite))) {
        st.add('sum.${Spells.byIndex(e.extra).id}', w.time / 60);
      }
    }
    for (final c in checks.entries) {
      if ((w.time - c.key).abs() < World.dt / 2) {
        for (final p in w.players) {
          final pos = MobaPosition.values[p.position].name;
          st.add('${c.value}.level.$pos', p.level);
          st.add('${c.value}.gold.$pos', p.gold + _invValue(p));
          st.add('${c.value}.cs.$pos', p.cs);
        }
        st.add('${c.value}.kills', w.players.fold(0, (s, p) => s + p.kills));
      }
    }
  }
  st.add('len', w.time / 60);
  if (w.ended) st.add('team0wins', w.winnerTeam == 0 ? 1 : 0);
  st.add('ended', w.ended ? 1 : 0);
  st.add('firstTurret', firstTurret / 60);
  st.add('kills', w.players.fold(0, (s, p) => s + p.kills));
  st.add('bytes', bytes / math.max(1, frames));
  for (final p in w.players) {
    final won = w.ended && p.team == w.winnerTeam ? 1 : 0;
    st.add('hero.${Heroes.all[heroes[p.id]].name}', won);
    st.add('pos.${MobaPosition.values[p.position].name}.kda',
        (p.kills + p.assists) / math.max(1, p.deaths));
    st.add('end.cs.${MobaPosition.values[p.position].name}', p.cs);
  }
  if (verbose) {
    final down = [for (final t in map.towers) if (w.towerDown(t.id)) '${t.team}${t.kind.name[0]}${t.lane}'];
    print('seed $seed: ${(w.time / 60).toStringAsFixed(1)} min ended=${w.ended} winner=${w.winnerTeam} '
        'kills=${w.players.fold(0, (s, p) => s + p.kills)} firstTurret=${(firstTurret / 60).toStringAsFixed(1)} '
        'down=$down');
    for (final p in w.players) {
      print('  t${p.team} ${MobaPosition.values[p.position].name.padRight(8)} ${p.hero.name.padRight(8)} '
          'L${p.level} ${p.kills}/${p.deaths}/${p.assists} cs=${p.cs} gold=${(p.gold + _invValue(p)).round()}');
    }
  }
  return st;
}

double _invValue(Player p) {
  var v = 0.0;
  for (final i in p.inv) {
    if (i >= 0) v += ShopItems.byIndex(i).total;
  }
  return v;
}

Future<void> main(List<String> args) async {
  final games = args.isNotEmpty ? int.parse(args[0]) : 4;
  final jobs = args.length > 1 ? int.parse(args[1]) : 6;
  final seed0 = args.length > 2 ? int.parse(args[2]) : 1;
  final verbose = args.length > 3 && args[3] == '1';
  final all = Stats();
  var next = 0;
  final sw = Stopwatch()..start();
  Future<void> worker() async {
    while (next < games) {
      final seed = seed0 + next++;
      final r = await Isolate.run(() => runGame(seed, verbose));
      all.merge(r);
    }
  }

  await Future.wait([for (var j = 0; j < jobs; j++) worker()]);
  String f(double v, [int d = 1]) => v.isNaN ? '-' : v.toStringAsFixed(d);
  print('\n== $games games in ${sw.elapsed.inSeconds}s');
  print('length ${f(all.mean('len'))} min (ended ${f(all.mean('ended') * 100, 0)} %), kills ${f(all.mean('kills'), 0)}, '
      'first turret ${f(all.mean('firstTurret'))} min, snapshot ${f(all.mean('bytes'), 0)} B, '
      'team 0 wins ${f(all.mean('team0wins') * 100, 0)} %');
  for (final c in ['L5', '5m', 'L9', '10m', 'L13', '15m', '17m']) {
    final parts = [
      for (final pos in MobaPosition.values)
        '${pos.name} L${f(all.mean('$c.level.${pos.name}'))} ${f(all.mean('$c.gold.${pos.name}'), 0)}g cs${f(all.mean('$c.cs.${pos.name}'), 0)}'
    ];
    if (all.n('$c.level.solo') == 0) continue;
    print('$c: ${parts.join(' | ')}  kills ${f(all.mean('$c.kills'), 0)}');
  }
  for (final k in all.s.keys.where((k) => k.startsWith('epic.')).toList()..sort()) {
    print('$k: ${all.n(k)} kills, at ${f(all.mean(k))} min avg');
  }
  print([
    for (final k in all.s.keys.where((k) => k.startsWith('sum.')).toList()..sort())
      '${k.substring(4)} ${f(all.n(k) / games, 1)}/game'
  ].join(', '));
  for (final pos in MobaPosition.values) {
    print('${pos.name}: KDA ${f(all.mean('pos.${pos.name}.kda'), 2)} end CS ${f(all.mean('end.cs.${pos.name}'), 0)}');
  }
  final hs = all.s.keys.where((k) => k.startsWith('hero.')).toList()
    ..sort((a, b) => all.mean(b).compareTo(all.mean(a)));
  print(hs.map((k) => '${k.substring(5)} ${f(all.mean(k) * 100, 0)}% (${all.n(k)})').join(', '));
}
