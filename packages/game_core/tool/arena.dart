// Bot arena: thousands of bot matches with gameplay telemetry.
//
//   dart compile exe tool/arena.dart -o arena
//   arena run <games> <outDir> [jobs=14] [seed0=1] [randomBuilds=0.3] [modes=solo:4,duos:3,squads:2,quick:1]
//   arena ab <games> <outDir> [...same]   A/B: half of the teams play the frozen
//       legacy brain (tool/legacy_bot_brain.dart); report starts with new vs old
//   arena report <outDir>          (re-renders report.md from agg.json)
//
// Every match is all bots, heroes dealt from shuffled decks, skill drawn from
// {0.4, 0.65, 0.9}, builds = one of the hero's presets or (randomBuilds share)
// five random completed items. Workers aggregate into sums (agg.json), so the
// report covers balance (heroes, builds, items, augments, skill), economy
// (gold sources, levels, item timings), fights (count, length, kills, TTK,
// burst), pacing (combat share, longest quiet gap, timeline per minute) and
// snowball (gold leader at 5:00/8:00, drakes).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:game_core/game_core.dart';

import 'legacy_bot_brain.dart';

// ------------------------------------------------------------------ aggregate

class Agg {
  /// key -> [sum, sumSq, n].
  final Map<String, List<double>> s = {};

  /// key -> bucket -> count.
  final Map<String, Map<String, int>> h = {};

  void add(String k, num v) {
    final e = s.putIfAbsent(k, () => [0, 0, 0]);
    e[0] += v;
    e[1] += v * v;
    e[2] += 1;
  }

  void hist(String k, num bucket) {
    final m = h.putIfAbsent(k, () => {});
    final b = bucket.toString();
    m[b] = (m[b] ?? 0) + 1;
  }

  void merge(Map<String, dynamic> o) {
    (o['s'] as Map).forEach((k, v) {
      final e = s.putIfAbsent(k as String, () => [0, 0, 0]);
      final l = v as List;
      for (var i = 0; i < 3; i++) {
        e[i] += (l[i] as num).toDouble();
      }
    });
    (o['h'] as Map).forEach((k, v) {
      final m = h.putIfAbsent(k as String, () => {});
      (v as Map).forEach((b, c) => m[b as String] = (m[b] ?? 0) + (c as int));
    });
  }

  Map<String, dynamic> toJson() => {'s': s, 'h': h};

  double mean(String k) {
    final e = s[k];
    return e == null || e[2] == 0 ? double.nan : e[0] / e[2];
  }

  double n(String k) => s[k]?[2] ?? 0;
  double sum(String k) => s[k]?[0] ?? 0;

  double sd(String k) {
    final e = s[k];
    if (e == null || e[2] < 2) return double.nan;
    final m = e[0] / e[2];
    return math.sqrt(math.max(0, e[1] / e[2] - m * m));
  }

  /// Quantile of a histogram (buckets are numbers).
  double q(String k, double p) {
    final m = h[k];
    if (m == null || m.isEmpty) return double.nan;
    final keys = m.keys.map(double.parse).toList()..sort();
    final total = m.values.fold<int>(0, (a, b) => a + b);
    var acc = 0;
    for (final b in keys) {
      acc += m[_bk(b)] ?? m[b.toString()] ?? 0;
      if (acc >= p * total) return b;
    }
    return keys.last;
  }

  String _bk(double b) => b == b.roundToDouble() ? b.toInt().toString() : b.toString();
}

// --------------------------------------------------------------------- match

const _skills = [0.4, 0.65, 0.9];

/// Damage sources that are not spells (negative indexes in World._damage).
String _srcName(int sp) => switch (sp) {
      -1 => 'zone',
      -2 => 'brûlure (passif)',
      -3 => 'passif / cristal',
      -4 => 'immolation',
      -5 => 'épines',
      -6 => 'brûlure de sort',
      _ => 'other$sp',
    };
final _heroNames = [for (final hd in Heroes.all) hd.name];

class _Fight {
  double x, y, start, last;
  final Set<int> who = {};
  final Set<int> teams = {};
  int kills = 0, hits = 0;
  double dmg = 0;
  _Fight(this.x, this.y, this.start) : last = start;
}

/// [ab]: A/B run, half of the teams (random, by seed) play the frozen legacy
/// brain; placements are recorded per group under `ab.*`.
void playMatch(Agg A, int seed, GameMode mode, double randomBuilds, {bool ab = false}) {
  final rng = math.Random(seed * 7919 + 13);
  final M = mode.name;
  final map = MapGenerator.generate(seed, size: mode.mapSize, spawns: mode.teamCount);
  final w = World(map: map, mode: mode, seed: seed);
  final n = mode.maxPlayers;
  final deck = <int>[];
  while (deck.length < n) {
    deck.addAll(List.generate(Heroes.all.length, (i) => i)..shuffle(rng));
  }
  final completed = [for (final d in ShopItems.completed) ShopItems.indexOf(d)];
  final brains = <PlayerInput Function(World, Player)>[];
  // A/B: exactly half of the teams on each brain, which half is random.
  final abOrder = List.generate(mode.teamCount, (i) => i)..shuffle(math.Random(seed * 31 + 7));
  final legacyTeam = List<bool>.filled(mode.teamCount, false);
  if (ab) {
    for (var k = 0; k < mode.teamCount ~/ 2; k++) {
      legacyTeam[abOrder[k]] = true;
    }
  }
  final hero = <int>[], skillOf = <double>[], buildName = <String>[];
  for (var i = 0; i < n; i++) {
    final h = deck[i];
    final sk = _skills[rng.nextInt(_skills.length)];
    List<int> build;
    String bn;
    if (rng.nextDouble() < randomBuilds) {
      build = (List.of(completed)..shuffle(rng)).take(5).toList();
      bn = 'random';
    } else {
      final k = rng.nextInt(ShopItems.presetsFor(h).length);
      build = ShopItems.presetBuild(h, k);
      bn = ShopItems.presetsFor(h)[k].$1;
    }
    final p = w.addPlayer('Bot$i', i ~/ mode.teamSize, Heroes.all[h], isBot: true);
    brains.add(legacyTeam[p.team]
        ? LegacyBotBrain(p.id, seed * 131 + i, skill: sk, build: build).think
        : BotBrain(p.id, seed * 131 + i, skill: sk, build: build).think);
    hero.add(h);
    skillOf.add(sk);
    buildName.add(bn);
  }

  // per-player trackers
  final lastCombat = List<double>.filled(n, -100), lastFarm = List<double>.filled(n, -100);
  final combatT = List<double>.filled(n, 0), farmT = List<double>.filled(n, 0), aliveT = List<double>.filled(n, 0);
  final quietStart = List<double>.filled(n, 0), maxQuiet = List<double>.filled(n, 0);
  final firstCombat = List<double>.filled(n, -1), firstKill = List<double>.filled(n, -1), firstDeath = List<double>.filled(n, -1);
  final dmgHero = List<double>.filled(n, 0), dmgTakenHero = List<double>.filled(n, 0), dmgTakenMon = List<double>.filled(n, 0);
  final dmgTakenZone = List<double>.filled(n, 0), dmgTakenFountain = List<double>.filled(n, 0), dmgMon = List<double>.filled(n, 0);
  final healed = List<double>.filled(n, 0);
  final kills = List<int>.filled(n, 0), deaths = List<int>.filled(n, 0), recalls = List<int>.filled(n, 0);
  final prevGold = List<double>.filled(n, 0), earned = List<double>.filled(n, 0);
  final phaseAlive = List.generate(3, (_) => List<double>.filled(n, 0));
  final goldSrc = List.generate(n, (_) => List<double>.filled(4, 0));
  final spellDmg = List.generate(n, (_) => <int, double>{});
  final casts = List.generate(n, (_) => <int, int>{});
  final itemTimes = List.generate(n, (_) => <double>[]);
  final engageStart = List<double>.filled(n, -1), lastHeroHit = List<double>.filled(n, -100);
  final engageFull = List<bool>.filled(n, false);
  final recent = List.generate(n, (_) => <(double, double, int)>[]); // (time, amount, cat 0 hero 1 monster 2 zone 3 fountain)
  final levelAt = List.generate(n, (_) => <int>[]);
  final completedAt = List.generate(n, (_) => <int>[]);
  final checkpoints = [180.0, 360.0, 540.0, 720.0].map((t) => t * mode.pace).toList();
  var nextCheck = 0;
  final teamGold = List<double>.filled(mode.teamCount, 0);
  int? leader5, leader8;
  final t5 = 300 * mode.pace, t8 = 480 * mode.pace;
  final fights = <_Fight>[];
  var fightCount = 0, realFights = 0, firstBlood = -1.0;
  final drakeTeam = <int>[];
  var colossusKills = 0;
  final finalPhase = GameConfig.respawnCutoff * mode.pace;
  var aliveAtFinal = -1;
  final minuteDmg = <int, double>{}, minuteKills = <int, int>{};
  bool isPlayer(int id) => id >= 0 && id < n;

  void closeFight(_Fight f) {
    fightCount++;
    final dur = f.last - f.start;
    A.add('$M.fight.all.dur', dur);
    var hpSum = 0.0;
    for (final id in f.who) {
      hpSum += w.players[id].maxHp;
    }
    final real = f.hits >= 3 && f.dmg >= 0.3 * hpSum / f.who.length;
    if (!real) return;
    realFights++;
    A.add('$M.fight.dur', dur);
    A.hist('$M.h.fightDur', (dur).round());
    A.add('$M.fight.size', f.who.length);
    A.add('$M.fight.teams', f.teams.length);
    A.add('$M.fight.kills', f.kills);
    A.add('$M.fight.killRate', f.kills > 0 ? 1 : 0);
    A.add('$M.fight.dmgPerHp', f.dmg / hpSum * f.who.length);
    A.add('$M.fight.thirdParty', f.teams.length >= 3 ? 1 : 0);
  }

  final dt = World.dt;
  const maxT = 30 * 60 * 18;
  for (var tick = 0; tick < maxT && !w.ended; tick++) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, brains[p.id](w, p));
    }
    w.update();
    final t = w.time;
    for (final e in w.events) {
      switch (e.type) {
        case EventType.damage:
          final a = e.a, b = e.b;
          if (!isPlayer(a)) break;
          final cat = isPlayer(b) ? 0 : (e.extra == -1 ? 2 : (e.extra == -6 ? 3 : 1));
          recent[a].add((t, e.value, cat));
          if (cat == 2) dmgTakenZone[a] += e.value;
          if (cat == 3) dmgTakenFountain[a] += e.value;
          if (cat == 1) dmgTakenMon[a] += e.value;
          if (cat == 0 && b != a && w.players[a].team != w.players[b].team) {
            dmgHero[b] += e.value;
            dmgTakenHero[a] += e.value;
            A.add('all.ph${w.gamePhase}.dmg.${_heroNames[hero[b]]}', e.value);
            spellDmg[b][e.extra] = (spellDmg[b][e.extra] ?? 0) + e.value;
            for (final id in [a, b]) {
              if (t - lastCombat[id] > 3) {
                final gap = t - quietStart[id];
                if (gap > maxQuiet[id]) maxQuiet[id] = gap;
              }
              if (firstCombat[id] < 0) firstCombat[id] = t;
              lastCombat[id] = t;
              quietStart[id] = t;
            }
            if (t - lastHeroHit[a] > 4) {
              engageStart[a] = t;
              final pa = w.players[a];
              engageFull[a] = pa.hp + e.value >= pa.maxHp * 0.8;
            }
            lastHeroHit[a] = t;
            final mi = (t / 60).floor();
            minuteDmg[mi] = (minuteDmg[mi] ?? 0) + e.value;
            // fight clustering
            _Fight? f;
            for (final c in fights) {
              if (t - c.last <= 5 && (c.x - e.x) * (c.x - e.x) + (c.y - e.y) * (c.y - e.y) < 900 * 900) {
                f = c;
                break;
              }
            }
            if (f == null) {
              f = _Fight(e.x, e.y, t);
              fights.add(f);
            }
            f
              ..x = f.x * 0.8 + e.x * 0.2
              ..y = f.y * 0.8 + e.y * 0.2
              ..last = t
              ..dmg += e.value
              ..hits += 1;
            f.who
              ..add(a)
              ..add(b);
            f.teams
              ..add(w.players[a].team)
              ..add(w.players[b].team);
          }
        case EventType.heal:
          if (isPlayer(e.a)) healed[e.a] += e.value;
        case EventType.monsterHit:
          if (isPlayer(e.b)) {
            dmgMon[e.b] += e.value;
            lastFarm[e.b] = t;
          }
        case EventType.cast:
          if (isPlayer(e.a)) casts[e.a][e.extra] = (casts[e.a][e.extra] ?? 0) + 1;
        case EventType.goldGain:
          if (isPlayer(e.a) && e.extra >= 0 && e.extra < 4) {
            goldSrc[e.a][e.extra] += e.value;
            teamGold[w.players[e.a].team] += e.value;
          }
        case EventType.itemBought:
          if (isPlayer(e.a) && e.extra > 0 && e.extra <= ShopItems.all.length) {
            final d = ShopItems.byIndex(e.extra - 1);
            if (!d.component) itemTimes[e.a].add(t);
          }
        case EventType.recall:
          if (isPlayer(e.a)) recalls[e.a]++;
        case EventType.eliminated:
          final v = e.a, k = e.b;
          if (!isPlayer(v)) break;
          deaths[v]++;
          A.add('all.ph${w.gamePhase}.deaths.${_heroNames[hero[v]]}', 1);
          if (firstDeath[v] < 0) firstDeath[v] = t;
          final mi = (t / 60).floor();
          minuteKills[mi] = (minuteKills[mi] ?? 0) + 1;
          // cause: the biggest damage category in the last 3 s
          final cats = List<double>.filled(4, 0);
          var burst = 0.0;
          for (final r in recent[v]) {
            if (t - r.$1 <= 3) {
              cats[r.$3] += r.$2;
              burst += r.$2;
            }
          }
          var cause = 0;
          for (var c = 1; c < 4; c++) {
            if (cats[c] > cats[cause]) cause = c;
          }
          if (isPlayer(k) && w.players[k].team != w.players[v].team) {
            cause = 0;
            kills[k]++;
            A.add('all.ph${w.gamePhase}.kills.${_heroNames[hero[k]]}', 1);
            if (firstKill[k] < 0) firstKill[k] = t;
            if (firstBlood < 0) firstBlood = t;
            if (engageStart[v] >= 0) {
              final ttk = t - engageStart[v];
              A.add('$M.ttk', ttk);
              A.hist('$M.h.ttk', (ttk * 2).round() / 2);
              A.add('$M.heroTtkVictim.${_heroNames[hero[v]]}', ttk);
              A.add('$M.heroTtkKiller.${_heroNames[hero[k]]}', ttk);
              if (engageFull[v]) {
                A.add('$M.ttkFull', ttk);
                A.hist('$M.h.ttkFull', (ttk * 2).round() / 2);
              }
            }
            A.add('$M.burst3s', burst / w.players[v].maxHp);
            A.hist('$M.h.burst3s', (burst / w.players[v].maxHp * 10).round() / 10);
            for (final f in fights) {
              if (f.who.contains(v) && t - f.last <= 5) f.kills++;
            }
          }
          A.add('$M.deathCause.${['hero', 'monster', 'zone', 'fountain'][cause]}', 1);
          recent[v].clear();
        case EventType.epicKilled:
          if (e.extra == 1) {
            drakeTeam.add(e.value.round());
          } else {
            colossusKills++;
          }
        default:
          break;
      }
    }
    // per-tick
    for (final p in w.players) {
      final i = p.id;
      if (p.gold > prevGold[i]) earned[i] += p.gold - prevGold[i];
      prevGold[i] = p.gold;
      final rc = recent[i];
      while (rc.isNotEmpty && t - rc.first.$1 > 3) {
        rc.removeAt(0);
      }
      if (!p.alive) continue;
      aliveT[i] += dt;
      phaseAlive[w.gamePhase][i] += dt;
      if (t - lastCombat[i] <= 3) {
        combatT[i] += dt;
      } else if (t - lastFarm[i] <= 2) {
        farmT[i] += dt;
      }
    }
    fights.removeWhere((f) {
      if (t - f.last > 5) {
        closeFight(f);
        return true;
      }
      return false;
    });
    if (nextCheck < checkpoints.length && t >= checkpoints[nextCheck]) {
      for (final p in w.players) {
        levelAt[p.id].add(p.level);
        completedAt[p.id].add(itemTimes[p.id].length);
      }
      nextCheck++;
    }
    if (leader5 == null && t >= t5) leader5 = _argMax(teamGold);
    if (leader8 == null && t >= t8) leader8 = _argMax(teamGold);
    if (aliveAtFinal < 0 && t >= finalPhase) aliveAtFinal = w.players.where((p) => p.alive).length;
  }
  for (final f in fights) {
    closeFight(f);
  }

  // ---------------------------------------------------------- per game
  final dur = w.time;
  A.add('$M.games', 1);
  A.add('$M.duration', dur);
  A.hist('$M.h.duration', (dur / 30).round() * 30);
  A.add('$M.ended', w.ended ? 1 : 0);
  A.add('$M.fights', realFights);
  A.add('$M.contacts', fightCount);
  A.add('$M.kills', kills.fold<int>(0, (a, b) => a + b));
  A.add('$M.firstBlood', firstBlood < 0 ? dur : firstBlood);
  A.add('$M.drakes', drakeTeam.length);
  A.add('$M.colossus', colossusKills);
  if (aliveAtFinal >= 0) {
    A.add('$M.aliveAtFinal', aliveAtFinal);
    A.add('$M.finalPhaseLen', dur - finalPhase);
  }
  final win = w.winnerTeam;
  if (leader5 != null) A.add('$M.snow.leader5Wins', leader5 == win ? 1 : 0);
  if (leader8 != null) A.add('$M.snow.leader8Wins', leader8 == win ? 1 : 0);
  for (var i = 0; i < drakeTeam.length && i < 3; i++) {
    A.add('$M.snow.drake${i + 1}TeamWins', drakeTeam[i] == win ? 1 : 0);
  }
  final teams = mode.teamCount;
  for (var mi = 0; mi * 60 < dur; mi++) {
    A.add('$M.tl.$mi.dmg', minuteDmg[mi] ?? 0);
    A.add('$M.tl.$mi.kills', minuteKills[mi] ?? 0);
  }

  // ---------------------------------------------------------- per player
  for (final p in w.players) {
    final i = p.id;
    final hn = _heroNames[hero[i]];
    final won = win == p.team;
    final place = won ? 1 : (p.placement > 0 ? p.placement : teams);
    final pn = teams > 1 ? (place - 1) / (teams - 1) : 0.0;
    void both(String k, num v) {
      A.add('$M.$k', v);
      A.add('all.$k', v);
    }

    if (ab) {
      final g = legacyTeam[p.team] ? 'old' : 'new';
      A.add('ab.$g.place', pn);
      A.add('ab.$g.win', won ? 1 : 0);
      A.add('ab.$g.kills', kills[i]);
      A.add('ab.$g.deaths', deaths[i]);
      A.add('ab.$g.dmgMin', dmgHero[i] / math.max(1.0, aliveT[i] / 60));
      A.add('ab.$g.$M.place', pn);
      A.add('ab.$g.hero.$hn.place', pn);
      A.add('ab.$g.hero.$hn.kills', kills[i]);
      A.add('ab.$g.hero.$hn.deaths', deaths[i]);
      A.add('ab.$g.hero.$hn.dmgMin', dmgHero[i] / math.max(1.0, aliveT[i] / 60));
      A.add('ab.$g.skill.${skillOf[i]}.place', pn);
    }
    both('hero.$hn.win', won ? 1 : 0);
    both('hero.$hn.place', pn);
    both('skill.${skillOf[i]}.place', pn);
    both('skill.${skillOf[i]}.win', won ? 1 : 0);
    if (skillOf[i] == 0.9) both('hero9.$hn.place', pn);
    both('build.$hn.${buildName[i]}.place', pn);
    both('build.$hn.${buildName[i]}.win', won ? 1 : 0);
    final mins = math.max(1.0, aliveT[i] / 60);
    both('skill.${skillOf[i]}.kills', kills[i]);
    both('skill.${skillOf[i]}.deaths', deaths[i]);
    both('skill.${skillOf[i]}.dmgMin', dmgHero[i] / mins);
    final hs = '$M.hero.$hn';
    A.add('$hs.kills', kills[i]);
    A.add('$hs.deaths', deaths[i]);
    A.add('$hs.dmgHero', dmgHero[i]);
    A.add('$hs.dmgHeroPerMin', dmgHero[i] / mins);
    A.add('$hs.dmgTakenHero', dmgTakenHero[i]);
    A.add('$hs.dmgTakenMon', dmgTakenMon[i]);
    A.add('$hs.dmgTakenZone', dmgTakenZone[i]);
    A.add('$hs.dmgTakenFountain', dmgTakenFountain[i]);
    A.add('$hs.dmgMon', dmgMon[i]);
    A.add('$hs.healed', healed[i]);
    A.add('$hs.recalls', recalls[i]);
    A.add('$hs.level', p.level);
    A.add('$hs.alive', aliveT[i]);
    A.add('$hs.combatShare', aliveT[i] > 0 ? combatT[i] / aliveT[i] : 0);
    A.add('$hs.farmShare', aliveT[i] > 0 ? farmT[i] / aliveT[i] : 0);
    final quietTail = p.alive ? dur - quietStart[i] : 0.0;
    A.add('$hs.maxQuiet', math.max(maxQuiet[i], quietTail));
    A.add('$M.maxQuiet', math.max(maxQuiet[i], quietTail));
    A.hist('$M.h.maxQuiet', (math.max(maxQuiet[i], quietTail) / 15).round() * 15);
    A.add('$M.combatShare', aliveT[i] > 0 ? combatT[i] / aliveT[i] : 0);
    A.add('$M.farmShare', aliveT[i] > 0 ? farmT[i] / aliveT[i] : 0);
    if (firstCombat[i] >= 0) A.add('$M.firstCombat', firstCombat[i]);
    if (firstKill[i] >= 0) A.add('$hs.firstKill', firstKill[i]);
    final g = goldSrc[i];
    final gt = earned[i];
    A.add('$hs.gold', gt);
    A.add('$hs.goldPerMin', gt / mins);
    for (var s = 0; s < 3; s++) {
      A.add('$M.gold.${['monster', 'kill', 'epic'][s]}', g[s]);
    }
    A.add('$M.gold.other', gt - g[0] - g[1] - g[2]);
    A.add('$M.gold.total', gt);
    final it = itemTimes[i];
    A.add('$hs.items', it.length);
    for (var k = 0; k < 5; k++) {
      if (k < it.length) A.add('$M.itemTime.${k + 1}', it[k]);
      A.add('$M.itemReached.${k + 1}', k < it.length ? 1 : 0);
    }
    for (var c = 0; c < levelAt[i].length; c++) {
      A.add('$M.levelAt.$c', levelAt[i][c]);
      A.add('$M.itemsAt.$c', completedAt[i][c]);
    }
    final dk = [for (var k = 0; k < 3; k++) if (p.drakeTier & (1 << k) != 0) k].length;
    A.add('$M.drakeBuffs.$dk.place', pn);
    A.add('$M.drakeBuffs.$dk.win', won ? 1 : 0);
    // damage by spell
    spellDmg[i].forEach((sp, v) {
      final name = sp >= 0 && sp < Spells.all.length ? Spells.all[sp].name : _srcName(sp);
      A.add('$M.spell.$hn.$name', v);
      A.add('all.spellDmg.$hn.$name', v);
    });
    casts[i].forEach((sp, c) {
      final name = sp >= 0 && sp < Spells.all.length ? Spells.all[sp].name : _srcName(sp);
      A.add('all.casts.$hn.$name', c);
    });
    A.add('all.spellDmgTotal.$hn', dmgHero[i]);
    for (var ph = 0; ph < 3; ph++) {
      A.add('all.ph$ph.alive.$hn', phaseAlive[ph][i]);
    }
    // items held at the end
    final bk = buildName[i] == 'random' ? 'rand' : 'preset';
    for (final ii in p.inv) {
      if (ii < 0) continue;
      final d = ShopItems.byIndex(ii);
      if (d.component) continue;
      both('item.$bk.${d.id}.place', pn);
      both('item.$bk.${d.id}.win', won ? 1 : 0);
    }
    both('itemCount.${p.inv.where((x) => x >= 0 && !ShopItems.byIndex(x).component).length}.place', pn);
    for (var a = 0; a < p.augLevels.length; a++) {
      if (p.augLevels[a] > 0) both('aug.${Items.augments[a].name}.place', pn);
    }
  }
}

int _argMax(List<double> v) {
  var b = 0;
  for (var i = 1; i < v.length; i++) {
    if (v[i] > v[b]) b = i;
  }
  return b;
}

// -------------------------------------------------------------------- driver

Map<String, dynamic> _work(List<int> seeds, List<String> modes, double randomBuilds, bool ab) {
  final a = Agg();
  for (var k = 0; k < seeds.length; k++) {
    playMatch(a, seeds[k], GameMode.values.byName(modes[k]), randomBuilds, ab: ab);
  }
  return a.toJson();
}

Future<void> main(List<String> args) async {
  // Worker process: arena work <randomBuilds> <seed:mode,...> -> agg JSON on stdout.
  if (args.isNotEmpty && args[0] == 'work') {
    final items = args[2].split(',').map((x) => x.split(':')).toList();
    stdout.write(jsonEncode(_work([for (final x in items) int.parse(x[0])], [for (final x in items) x[1]], double.parse(args[1]), args.length > 3 && args[3] == 'ab')));
    return;
  }
  if (args.isNotEmpty && args[0] == 'report') {
    final dir = args[1];
    final a = Agg()..merge(jsonDecode(File('$dir/agg.json').readAsStringSync()) as Map<String, dynamic>);
    File('$dir/report.md').writeAsStringSync(report(a));
    stdout.writeln('wrote $dir/report.md');
    return;
  }
  final games = int.parse(args[1]);
  final dir = args[2];
  final jobs = args.length > 3 ? int.parse(args[3]) : 14;
  final seed0 = args.length > 4 ? int.parse(args[4]) : 1;
  final rb = args.length > 5 ? double.parse(args[5]) : 0.3;
  final mix = (args.length > 6 ? args[6] : 'solo:4,duos:3,squads:2,quick:1').split(',').map((s) {
    final p = s.split(':');
    return (p[0], int.parse(p[1]));
  }).toList();
  final ab = args[0] == 'ab';
  final wsum = mix.fold<int>(0, (a, b) => a + b.$2);
  final modeOf = <String>[];
  for (var g = 0; g < games; g++) {
    var r = g % wsum;
    for (final m in mix) {
      if (r < m.$2) {
        modeOf.add(m.$1);
        break;
      }
      r -= m.$2;
    }
  }
  Directory(dir).createSync(recursive: true);
  final total = Agg();
  const chunk = 20;
  var next = 0, done = 0;
  final sw = Stopwatch()..start();
  Future<void> worker() async {
    while (next < games) {
      final from = next;
      next = math.min(games, next + chunk);
      final seeds = [for (var g = from; g < next; g++) seed0 + g];
      final modes = modeOf.sublist(from, next);
      // Separate processes: isolates share one heap and stall on each
      // other's garbage collections.
      final pr = await Process.run(Platform.resolvedExecutable,
          ['work', '$rb', [for (var k = 0; k < seeds.length; k++) '${seeds[k]}:${modes[k]}'].join(','), if (ab) 'ab']);
      if (pr.exitCode != 0) {
        stderr.writeln('worker failed: ${pr.stderr}');
        continue;
      }
      total.merge(jsonDecode(pr.stdout as String) as Map<String, dynamic>);
      done += seeds.length;
      if (done % 200 < chunk || done == games) {
        final el = sw.elapsed.inSeconds;
        stderr.writeln('$done/$games (${el}s, eta ${done > 0 ? ((games - done) * el / done).round() : 0}s)');
        File('$dir/agg.json').writeAsStringSync(jsonEncode(total.toJson()));
      }
    }
  }

  await Future.wait([for (var j = 0; j < jobs; j++) worker()]);
  File('$dir/agg.json').writeAsStringSync(jsonEncode(total.toJson()));
  File('$dir/report.md').writeAsStringSync(report(total));
  stdout.writeln('done: $games games in ${sw.elapsed.inSeconds}s -> $dir/report.md');
}

// -------------------------------------------------------------------- report

String _f(double v, [int d = 1]) => v.isNaN ? '-' : v.toStringAsFixed(d);
String _pc(double v) => v.isNaN ? '-' : '${(v * 100).toStringAsFixed(1)}%';

String report(Agg a) {
  final b = StringBuffer();
  if (a.n('ab.new.place') > 0) {
    b.writeln('# A/B: new brain vs frozen legacy brain (half of the teams each)\n');
    for (final g in ['new', 'old']) {
      b.writeln('- $g: place ${_f(a.mean('ab.$g.place'), 3)} (n ${a.n('ab.$g.place').toInt()}, se ${_f(a.sd('ab.$g.place') / math.sqrt(a.n('ab.$g.place')), 4)}), win ${_pc(a.mean('ab.$g.win'))}, K/D ${_f(a.sum('ab.$g.kills') / math.max(1, a.sum('ab.$g.deaths')), 2)}, dmg/min ${_f(a.mean('ab.$g.dmgMin'), 0)}; by mode: ${[for (final m in GameMode.values) if (a.n('ab.$g.${m.name}.place') > 0) '${m.name} ${_f(a.mean('ab.$g.${m.name}.place'), 3)}'].join(', ')}; by skill: ${[for (final s in _skills) '$s ${_f(a.mean('ab.$g.skill.$s.place'), 3)}'].join(', ')}');
    }
    b.writeln('\n| hero | new place | old place | new K/D | old K/D | new dmg/min | old dmg/min |');
    b.writeln('|---|---|---|---|---|---|---|');
    for (final hn in _heroNames) {
      b.writeln('| $hn | ${_f(a.mean('ab.new.hero.$hn.place'), 3)} | ${_f(a.mean('ab.old.hero.$hn.place'), 3)} | ${_f(a.sum('ab.new.hero.$hn.kills') / math.max(1, a.sum('ab.new.hero.$hn.deaths')), 2)} | ${_f(a.sum('ab.old.hero.$hn.kills') / math.max(1, a.sum('ab.old.hero.$hn.deaths')), 2)} | ${_f(a.mean('ab.new.hero.$hn.dmgMin'), 0)} | ${_f(a.mean('ab.old.hero.$hn.dmgMin'), 0)} |');
    }
    b.writeln();
  }
  final modes = [for (final m in GameMode.values) if (a.n('${m.name}.games') > 0) m];
  b.writeln('# Arena report\n');
  b.writeln('Placement is normalised: 0 = winner, 1 = first out. Fair win rate = 1/teams.\n');
  for (final mode in modes) {
    final M = mode.name;
    final teams = mode.teamCount;
    b.writeln('## ${mode.label} ($M): ${a.n('$M.games').toInt()} games, $teams teams, fair win ${_pc(1 / teams)}\n');
    b.writeln('- duration ${_f(a.mean('$M.duration') / 60, 2)} min (p10 ${_f(a.q('$M.h.duration', .1) / 60)} / p90 ${_f(a.q('$M.h.duration', .9) / 60)}), ended ${_pc(a.mean('$M.ended'))}');
    b.writeln('- kills/game ${_f(a.mean('$M.kills'))}, first blood ${_f(a.mean('$M.firstBlood'))} s, first combat per player ${_f(a.mean('$M.firstCombat'))} s');
    b.writeln('- real fights/game ${_f(a.mean('$M.fights'))} (contacts incl. pokes ${_f(a.mean('$M.contacts'))}); fight length mean ${_f(a.mean('$M.fight.dur'))} s, median ${_f(a.q('$M.h.fightDur', .5))} s, p90 ${_f(a.q('$M.h.fightDur', .9))} s');
    b.writeln('- per fight: heroes ${_f(a.mean('$M.fight.size'), 2)}, teams ${_f(a.mean('$M.fight.teams'), 2)}, kills ${_f(a.mean('$M.fight.kills'), 2)}, ends with a kill ${_pc(a.mean('$M.fight.killRate'))}, third-party ${_pc(a.mean('$M.fight.thirdParty'))}, damage dealt / avg max HP ${_f(a.mean('$M.fight.dmgPerHp'), 2)}');
    b.writeln('- time to kill (first hero hit of the engagement -> death): mean ${_f(a.mean('$M.ttk'))} s, p10 ${_f(a.q('$M.h.ttk', .1))}, median ${_f(a.q('$M.h.ttk', .5))}, p90 ${_f(a.q('$M.h.ttk', .9))}; damage taken in the last 3 s / max HP: median ${_f(a.q('$M.h.burst3s', .5), 2)}; from >=80 % HP: mean ${_f(a.mean('$M.ttkFull'))} s, median ${_f(a.q('$M.h.ttkFull', .5))} (n ${a.n('$M.ttkFull').toInt()})');
    b.writeln('- time share (alive): in combat ${_pc(a.mean('$M.combatShare'))}, farming ${_pc(a.mean('$M.farmShare'))}; longest quiet stretch per player mean ${_f(a.mean('$M.maxQuiet'))} s (median ${_f(a.q('$M.h.maxQuiet', .5))}, p90 ${_f(a.q('$M.h.maxQuiet', .9))})');
    final dc = ['hero', 'monster', 'zone', 'fountain'];
    final dct = dc.fold<double>(0, (s, c) => s + a.sum('$M.deathCause.$c'));
    b.writeln('- deaths by: ${[for (final c in dc) '$c ${_pc(a.sum('$M.deathCause.$c') / dct)}'].join(', ')}');
    final gs = ['monster', 'kill', 'epic', 'other'];
    final gt = a.mean('$M.gold.total');
    b.writeln('- gold per player ${_f(gt, 0)}: ${[for (final g in gs) '$g ${_pc(a.mean('$M.gold.$g') / gt)}'].join(', ')}');
    b.writeln('- completed items: ${[for (var k = 1; k <= 5; k++) '#$k ${_pc(a.mean('$M.itemReached.$k'))} at ${_f(a.mean('$M.itemTime.$k') / 60, 1)} min'].join(', ')}');
    final cps = [180, 360, 540, 720].map((t) => '${_f(t * mode.pace / 60, 1)} min').toList();
    b.writeln('- level / completed items at ${[for (var c = 0; c < 4; c++) '${cps[c]}: L${_f(a.mean('$M.levelAt.$c'))} / ${_f(a.mean('$M.itemsAt.$c'), 2)}'].join(', ')}');
    b.writeln('- drakes/game ${_f(a.mean('$M.drakes'), 2)}, colossus ${_f(a.mean('$M.colossus'), 2)}; alive at final deaths ${_f(a.mean('$M.aliveAtFinal'))}, final phase ${_f(a.mean('$M.finalPhaseLen'))} s');
    b.writeln('- snowball: gold-leading team at 5:00 wins ${_pc(a.mean('$M.snow.leader5Wins'))}, at 8:00 ${_pc(a.mean('$M.snow.leader8Wins'))}; drake 1/2/3 team wins ${_pc(a.mean('$M.snow.drake1TeamWins'))} / ${_pc(a.mean('$M.snow.drake2TeamWins'))} / ${_pc(a.mean('$M.snow.drake3TeamWins'))}');
    b.writeln('- drake buffs held at the end -> placement: ${[for (var k = 0; k <= 3; k++) '$k: ${_f(a.mean('$M.drakeBuffs.$k.place'), 3)} (win ${_pc(a.mean('$M.drakeBuffs.$k.win'))}, n ${a.n('$M.drakeBuffs.$k.place').toInt()})'].join('; ')}');
    b.writeln('- skill -> placement: ${[for (final s in _skills) '$s: ${_f(a.mean('$M.skill.$s.place'), 3)} (win ${_pc(a.mean('$M.skill.$s.win'))}, K/D ${_f(a.sum('$M.skill.$s.kills') / math.max(1, a.sum('$M.skill.$s.deaths')), 2)}, dmg/min ${_f(a.mean('$M.skill.$s.dmgMin'), 0)})'].join(', ')}');
    b.write('- timeline (per minute: hero damage / kills): ');
    b.writeln([for (var mi = 0; a.n('$M.tl.$mi.dmg') > 0; mi++) '$mi:${_f(a.mean('$M.tl.$mi.dmg') / 1000, 1)}k/${_f(a.mean('$M.tl.$mi.kills'))}'].join(' '));
    b.writeln();
    b.writeln('| hero | win | place | kills | deaths | dmg→heroes/min | dmg taken heroes | dmg→monsters | gold/min | level | combat | farm | items | first kill s | TTK as victim | TTK as killer | quiet max s |');
    b.writeln('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|');
    final order = List.of(_heroNames)..sort((x, y) => a.mean('$M.hero.$x.place').compareTo(a.mean('$M.hero.$y.place')));
    for (final hn in order) {
      final hs = '$M.hero.$hn';
      b.writeln('| $hn | ${_pc(a.mean('$hs.win'))} | ${_f(a.mean('$hs.place'), 3)} | ${_f(a.mean('$hs.kills'), 2)} | ${_f(a.mean('$hs.deaths'), 2)} | ${_f(a.mean('$hs.dmgHeroPerMin'), 0)} | ${_f(a.mean('$hs.dmgTakenHero'), 0)} | ${_f(a.mean('$hs.dmgMon'), 0)} | ${_f(a.mean('$hs.goldPerMin'), 0)} | ${_f(a.mean('$hs.level'), 1)} | ${_pc(a.mean('$hs.combatShare'))} | ${_pc(a.mean('$hs.farmShare'))} | ${_f(a.mean('$hs.items'), 2)} | ${_f(a.mean('$hs.firstKill'), 0)} | ${_f(a.mean('$M.heroTtkVictim.$hn'), 1)} | ${_f(a.mean('$M.heroTtkKiller.$hn'), 1)} | ${_f(a.mean('$hs.maxQuiet'), 0)} |');
    }
    b.writeln();
  }

  b.writeln('## All modes\n');
  b.writeln('### Heroes (placement, all skills / skill 0.9 only)\n');
  final order = List.of(_heroNames)..sort((x, y) => a.mean('all.hero.$x.place').compareTo(a.mean('all.hero.$y.place')));
  for (final hn in order) {
    b.writeln('- $hn: ${_f(a.mean('all.hero.$hn.place'), 3)} (sd ${_f(a.sd('all.hero.$hn.place'), 3)}, n ${a.n('all.hero.$hn.place').toInt()}) / skill 0.9: ${_f(a.mean('all.hero9.$hn.place'), 3)}');
  }
  b.writeln('\n### Power curve by phase (0 early, 1 from the first drake, 2 final deaths): kills/deaths, hero damage per alive minute\n');
  for (final hn in order) {
    final role = Heroes.all[_heroNames.indexOf(hn)].role;
    b.writeln('- $hn ($role): ${[for (var ph = 0; ph < 3; ph++) 'P$ph K/D ${_f(a.sum('all.ph$ph.kills.$hn') / math.max(1, a.sum('all.ph$ph.deaths.$hn')), 2)} dmg/min ${_f(a.sum('all.ph$ph.dmg.$hn') / math.max(1, a.sum('all.ph$ph.alive.$hn') / 60), 0)}'].join(' · ')}');
  }
  b.writeln('\n### Builds per hero (placement, win)\n');
  for (final hn in _heroNames) {
    final hi = _heroNames.indexOf(hn);
    final names = [for (final p in ShopItems.presetsFor(hi)) p.$1, 'random'];
    b.writeln('- $hn: ${[for (final bn in names) '$bn ${_f(a.mean('all.build.$hn.$bn.place'), 3)} (${_pc(a.mean('all.build.$hn.$bn.win'))}, n ${a.n('all.build.$hn.$bn.place').toInt()})'].join(' · ')}');
  }
  b.writeln('\n### Items held at the end (placement when held; preset builds / random builds)\n');
  final items = [for (final d in ShopItems.completed) d]
    ..sort((x, y) => a.mean('all.item.rand.${x.id}.place').compareTo(a.mean('all.item.rand.${y.id}.place')));
  for (final d in items) {
    b.writeln('- ${d.id} (${d.name}, ${d.total} g): preset ${_f(a.mean('all.item.preset.${d.id}.place'), 3)} (n ${a.n('all.item.preset.${d.id}.place').toInt()}) / random ${_f(a.mean('all.item.rand.${d.id}.place'), 3)} (n ${a.n('all.item.rand.${d.id}.place').toInt()}, win ${_pc(a.mean('all.item.rand.${d.id}.win'))})');
  }
  b.writeln('\n### Completed items held at the end -> placement\n');
  b.writeln([for (var k = 0; k <= 5; k++) '$k: ${_f(a.mean('all.itemCount.$k.place'), 3)} (n ${a.n('all.itemCount.$k.place').toInt()})'].join(' · '));
  b.writeln('\n### Augments (placement when picked)\n');
  final augs = [for (final g in Items.augments) g.name]..sort((x, y) => a.mean('all.aug.$x.place').compareTo(a.mean('all.aug.$y.place')));
  b.writeln([for (final g in augs) '$g ${_f(a.mean('all.aug.$g.place'), 3)} (n ${a.n('all.aug.$g.place').toInt()})'].join(' · '));
  b.writeln('\n### Damage to heroes by spell (share of the hero\'s damage, casts per game)\n');
  for (final hn in _heroNames) {
    final tot = a.sum('all.spellDmgTotal.$hn');
    final keys = a.s.keys.where((k) => k.startsWith('all.spellDmg.$hn.')).toList()
      ..sort((x, y) => a.sum(y).compareTo(a.sum(x)));
    b.writeln('- $hn: ${[for (final k in keys) '${k.substring('all.spellDmg.$hn.'.length)} ${_pc(a.sum(k) / tot)}'].join(', ')}');
    final ck = a.s.keys.where((k) => k.startsWith('all.casts.$hn.')).toList()..sort();
    final games = a.n('all.spellDmgTotal.$hn');
    b.writeln('  - casts/game: ${[for (final k in ck) '${k.substring('all.casts.$hn.'.length)} ${_f(a.sum(k) / games, 1)}'].join(', ')}');
  }
  return b.toString();
}
