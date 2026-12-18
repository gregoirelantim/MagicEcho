part of 'server.dart';

/// One of the ten places of a 5v5 champion select (a player or a bot).
class MobaSeat {
  final int team;
  final ClientConn? conn;
  final Account? account;
  final String name;

  /// [MobaPosition] index.
  int position = -1;

  /// Place in the team's pick order (0 picks first).
  int order = 0;

  /// Hero shown next to the seat: an intent until [locked].
  int hero = -1;

  /// Second summoner spell picked (spell index, -1: by position).
  int spell = -1;
  bool locked = false;

  /// This seat bans for its team (ranked).
  bool banner = false;
  int ban = -1;
  bool banLocked = false;

  /// Bots act this long after their turn starts.
  double botAt = 0;

  MobaSeat(this.team, this.name, {this.conn, this.account});

  bool get isBot => conn == null;
}

enum MobaPhase { ban, pick, finalize }

/// 5v5 champion select: blind pick (normal) or bans + alternating draft
/// (ranked). [seats] holds the humans, [all] the ten places.
class MobaDraft extends Draft {
  final List<MobaSeat> all;

  /// Blind pick: everyone at once, mirror picks allowed across teams.
  final bool blind;
  final int bansPerTeam;
  MobaPhase phase = MobaPhase.pick;

  /// Index in [MobaDraftRules.turns] (draft pick phase).
  int turn = 0;

  /// Length of the current phase or turn, and time spent in it.
  double phaseTime = 0;
  double elapsed = 0;

  /// Bans revealed after the ban phase, per team.
  final List<List<int>> bans = [[], []];

  MobaDraft(int id, bool ranked, List<DraftSeat> humans, this.all, {required this.blind, required this.bansPerTeam})
      : super(id, GameMode.moba, ranked, humans, 0);

  MobaSeat? mobaSeatOf(ClientConn c) {
    for (final s in all) {
      if (s.conn == c) return s;
    }
    return null;
  }

  Iterable<MobaSeat> team(int t) => all.where((s) => s.team == t);

  /// Seats expected to act now.
  List<MobaSeat> get acting {
    switch (phase) {
      case MobaPhase.ban:
        return [for (final s in all) if (s.banner && !s.banLocked) s];
      case MobaPhase.finalize:
        return const [];
      case MobaPhase.pick:
        if (blind) return [for (final s in all) if (!s.locked) s];
        return [for (final s in turnSeats) if (!s.locked) s];
    }
  }

  /// Seats of the current draft turn (locked or not).
  List<MobaSeat> get turnSeats {
    if (blind || phase != MobaPhase.pick || turn >= MobaDraftRules.turns.length) return const [];
    final (team, n) = MobaDraftRules.turns[turn];
    var start = 0;
    for (var i = 0; i < turn; i++) {
      if (MobaDraftRules.turns[i].$1 == team) start += MobaDraftRules.turns[i].$2;
    }
    return [for (final s in all) if (s.team == team && s.order >= start && s.order < start + n) s];
  }

  bool banned(int hero) => bans[0].contains(hero) || bans[1].contains(hero);

  /// [hero] can still be locked by [s] (ownership aside).
  bool available(MobaSeat s, int hero) {
    if (hero < 0 || hero >= Heroes.all.length) return false;
    if (banned(hero)) return false;
    for (final o in all) {
      if (o == s || !o.locked || o.hero != hero) continue;
      // Blind pick: once per team; draft: once per match.
      if (!blind || o.team == s.team) return false;
    }
    return true;
  }

  /// Heroes [s] may play: the owned ones still available; when none is
  /// left (small collection, late pick), any available hero is lent.
  List<int> playable(MobaSeat s) {
    final free = [for (var i = 0; i < Heroes.all.length; i++) if (available(s, i)) i];
    final a = s.account;
    if (a == null) return free;
    final owned = [for (final h in free) if (a.owns(h)) h];
    return owned.isEmpty ? free : owned;
  }
}

extension _MobaLobby on GameServer {
  // ----------------------------------------------------------- formation

  /// Creates the champion select for [parties] (party, team) and tells the
  /// players. Empty seats are bots.
  MobaDraft _newMobaDraft(List<(Party, int)> parties, {required bool ranked, bool newcomer = false}) {
    final humans = <DraftSeat>[];
    final all = <MobaSeat>[];
    // Random side for the humans (blue picks first).
    final flip = _rng.nextBool();
    for (final (p, t) in parties) {
      final team = flip ? 1 - t : t;
      for (final m in p.members) {
        final a = m.account;
        if (a == null) continue;
        humans.add(DraftSeat(m, a, team));
        all.add(MobaSeat(team, a.username, conn: m, account: a));
      }
    }
    final names = List.of(GameRoom.botNames)..shuffle(_rng);
    names.removeWhere((n) => all.any((s) => s.name == n));
    for (var t = 0; t < 2; t++) {
      while (all.where((s) => s.team == t).length < GameMode.moba.teamSize) {
        all.add(MobaSeat(t, names.removeLast()));
      }
    }
    final bansPerTeam = ranked ? MobaDraftRules.bansPerTeam() : 0;
    for (var t = 0; t < 2; t++) {
      final team = [for (final s in all) if (s.team == t) s];
      // Positions: humans from their preferences, bots take what is left.
      final people = [for (final s in team) if (!s.isBot) s]..shuffle(_rng);
      final got = MobaDraftRules.assignPositions([for (final s in people) s.account!.positions], _rng);
      for (var i = 0; i < people.length; i++) {
        people[i].position = got[i];
      }
      final left = [for (var p = 0; p < MobaPosition.values.length; p++) if (!got.contains(p)) p]..shuffle(_rng);
      for (final s in team) {
        if (s.isBot) s.position = left.removeLast();
      }
      // Pick order, and who bans (players before bots).
      team.shuffle(_rng);
      for (var i = 0; i < team.length; i++) {
        team[i].order = i;
      }
      final banners = [...team.where((s) => !s.isBot), ...team.where((s) => s.isBot)];
      for (var i = 0; i < bansPerTeam && i < banners.length; i++) {
        banners[i].banner = true;
      }
    }
    // Shown by team, then by position (top of the map to the bottom).
    all.sort((a, b) => a.team != b.team ? a.team.compareTo(b.team) : a.position.compareTo(b.position));
    final d = MobaDraft(_nextDraft++, ranked, humans, all, blind: !ranked, bansPerTeam: bansPerTeam)
      ..newcomer = newcomer;
    _drafts.add(d);
    for (final s in humans) {
      s.conn.draft = d;
    }
    // Each player starts on the hero they played last, when they own it.
    for (final s in all) {
      final c = s.conn;
      if (c == null || !s.account!.owns(c.hero)) continue;
      if (!d.team(s.team).any((o) => o != s && o.hero == c.hero)) s.hero = c.hero;
    }
    _mobaEnter(d, bansPerTeam > 0 ? MobaPhase.ban : MobaPhase.pick);
    log('sélection 5c5 ${ranked ? 'classée (draft, $bansPerTeam ban/équipe)' : 'normale (blind)'} : '
        '${humans.length} humain(s), ${all.length - humans.length} bot(s)');
    return d;
  }

  /// Starts [phase] (or the current draft turn) and its timer.
  void _mobaEnter(MobaDraft d, MobaPhase phase) {
    d
      ..phase = phase
      ..elapsed = 0
      ..phaseTime = switch (phase) {
        MobaPhase.ban => MobaDraftRules.banTime,
        MobaPhase.pick => d.blind ? MobaDraftRules.blindTime : MobaDraftRules.turnTime,
        MobaPhase.finalize => MobaDraftRules.finalTime,
      };
    d.timer = d.phaseTime;
    // Bots answer after a short, human-like delay.
    for (final s in d.acting) {
      if (s.isBot) s.botAt = phase == MobaPhase.pick && d.blind ? 1.5 + _rng.nextDouble() * 6 : 2 + _rng.nextDouble() * 4;
    }
    _broadcastMobaDraft(d);
  }

  // -------------------------------------------------------------- actions

  void _mobaPick(ClientConn c, MobaDraft d, int hero) {
    final s = d.mobaSeatOf(c);
    if (s == null || d.done) return;
    if (hero < 0 || hero >= Heroes.all.length) return;
    if (d.phase == MobaPhase.ban && s.banner) {
      if (s.banLocked) return;
      if (d.team(s.team).any((o) => o != s && o.banLocked && o.ban == hero)) {
        throw AccountError('Ton équipe bannit déjà ce héros.');
      }
      s.ban = hero;
      _broadcastMobaDraft(d);
      return;
    }
    if (d.phase == MobaPhase.finalize || s.locked) return;
    if (!d.available(s, hero)) {
      throw AccountError(d.banned(hero) ? 'Ce héros est banni.' : 'Ce héros est déjà pris.');
    }
    if (!d.playable(s).contains(hero)) throw AccountError('Achète ce héros dans la boutique pour le jouer.');
    s.hero = hero;
    c.hero = hero;
    _broadcastMobaDraft(d);
  }

  void _mobaSpell(ClientConn c, MobaDraft d, int spell) {
    final s = d.mobaSeatOf(c);
    if (s == null || d.done) return;
    s.spell = spell;
    _broadcastMobaDraft(d);
  }

  void _mobaLock(ClientConn c, MobaDraft d) {
    final s = d.mobaSeatOf(c);
    if (s == null || d.done || !d.acting.contains(s)) return;
    if (d.phase == MobaPhase.ban) {
      if (s.ban < 0) return;
      s.banLocked = true;
    } else {
      if (s.hero < 0) return;
      if (!d.available(s, s.hero) || !d.playable(s).contains(s.hero)) {
        s.hero = -1;
        _broadcastMobaDraft(d);
        throw AccountError('Ce héros n\'est plus disponible.');
      }
      _mobaLockHero(d, s);
    }
    if (d.acting.isEmpty) {
      _mobaNext(d);
    } else {
      _broadcastMobaDraft(d);
    }
  }

  /// Locks the seat's hero and clears the intents it makes impossible.
  void _mobaLockHero(MobaDraft d, MobaSeat s) {
    s.locked = true;
    for (final o in d.all) {
      if (o != s && !o.locked && o.hero == s.hero && (!d.blind || o.team == s.team)) o.hero = -1;
    }
  }

  // ----------------------------------------------------------------- bots

  /// Weighted choice for a bot: heroes made for its position first.
  int _mobaBotHero(MobaDraft d, MobaSeat s) {
    final pool = d.playable(s);
    if (pool.isEmpty) return 0;
    final pos = MobaPosition.values[s.position.clamp(0, MobaPosition.values.length - 1)];
    // A hero a teammate is about to take is left to them.
    final wanted = {for (final o in d.team(s.team)) if (o != s && !o.locked) o.hero};
    final weights = <double>[
      for (final h in pool)
        (switch (Heroes.byIndex(h).positions.indexOf(pos)) { 0 => 8.0, -1 => 0.15, _ => 3.0 }) *
            (wanted.contains(h) ? 0.1 : 1)
    ];
    var r = _rng.nextDouble() * weights.reduce((a, b) => a + b);
    for (var i = 0; i < pool.length; i++) {
      r -= weights[i];
      if (r <= 0) return pool[i];
    }
    return pool.last;
  }

  /// A bot bans a hero nobody in its team wants or already bans.
  int _mobaBotBan(MobaDraft d, MobaSeat s) {
    final mates = d.team(s.team);
    final skip = {for (final o in mates) o.hero, for (final o in mates) if (o != s) o.ban};
    final pool = [for (var i = 0; i < Heroes.all.length; i++) if (!skip.contains(i)) i];
    return pool.isEmpty ? -1 : pool[_rng.nextInt(pool.length)];
  }

  /// Hero locked for a player who let the timer run out: the hero shown if
  /// it is still valid, else their most played one for the position.
  int _mobaAutoHero(MobaDraft d, MobaSeat s) {
    final pool = d.playable(s);
    if (pool.isEmpty) return 0;
    if (pool.contains(s.hero)) return s.hero;
    final a = s.account;
    if (a == null) return _mobaBotHero(d, s);
    final pos = MobaPosition.values[s.position.clamp(0, MobaPosition.values.length - 1)];
    final fit = [for (final h in pool) if (Heroes.byIndex(h).fits(pos)) h];
    final from = fit.isEmpty ? pool : fit;
    from.shuffle(_rng);
    var best = from.first;
    for (final h in from) {
      if ((a.heroStats[h]?[0] ?? 0) > (a.heroStats[best]?[0] ?? 0)) best = h;
    }
    return best;
  }

  // ---------------------------------------------------------------- phases

  void _updateMobaDraft(MobaDraft d, double dt) {
    d.timer -= dt;
    d.elapsed += dt;
    d._broadcast += dt;
    var changed = false;
    for (final s in d.acting) {
      // A player who left the app is played like a bot.
      final away = !s.isBot && s.conn!.socket.readyState != WebSocket.open;
      if (!(s.isBot || away) || d.elapsed < (away ? 3 : s.botAt)) continue;
      if (d.phase == MobaPhase.ban) {
        s
          ..ban = _mobaBotBan(d, s)
          ..banLocked = true;
      } else {
        s.hero = away ? _mobaAutoHero(d, s) : _mobaBotHero(d, s);
        _mobaLockHero(d, s);
      }
      changed = true;
    }
    if (d.timer <= 0 || (d.phase != MobaPhase.finalize && d.acting.isEmpty)) {
      _mobaNext(d);
    } else if (changed || d._broadcast >= 1) {
      _broadcastMobaDraft(d);
    }
  }

  /// Closes the current phase or turn (forcing what was not done) and opens
  /// the next one.
  void _mobaNext(MobaDraft d) {
    switch (d.phase) {
      case MobaPhase.ban:
        for (final s in d.all) {
          if (!s.banner) continue;
          // A ban left unconfirmed still counts; no choice = no ban.
          if (s.ban >= 0 && !d.bans[s.team].contains(s.ban)) d.bans[s.team].add(s.ban);
          s.banLocked = true;
        }
        for (final s in d.all) {
          if (d.banned(s.hero)) s.hero = -1;
        }
        _mobaEnter(d, MobaPhase.pick);
      case MobaPhase.pick:
        for (final s in d.acting) {
          s.hero = _mobaAutoHero(d, s);
          _mobaLockHero(d, s);
        }
        if (!d.blind && d.turn + 1 < MobaDraftRules.turns.length) {
          d.turn++;
          _mobaEnter(d, MobaPhase.pick);
        } else {
          _mobaEnter(d, MobaPhase.finalize);
        }
      case MobaPhase.finalize:
        _drafts.remove(d);
        try {
          _launchMoba(d);
        } catch (e, st) {
          // Never leave ten players stuck in the champion select.
          log('lancement 5c5 impossible : $e\n$st');
          d.done = true;
          for (final s in d.all) {
            final c = s.conn;
            if (c == null) continue;
            c
              ..draft = null
              ..room = null
              ..state = ClientState.idle
              ..sendJson({'t': 'draftCancel', 'msg': 'La partie n\'a pas pu démarrer. Relance une recherche.'});
          }
        }
    }
  }

  void _broadcastMobaDraft(MobaDraft d) {
    final turnTeam = d.phase == MobaPhase.pick && !d.blind ? MobaDraftRules.turns[d.turn].$1 : -1;
    final acting = d.acting;
    d._broadcast = 0;
    for (final s in d.all) {
      final c = s.conn;
      if (c == null) continue;
      final inBan = d.phase == MobaPhase.ban;
      c.sendJson({
        't': 'draft',
        'moba': true,
        'kind': d.blind ? 'blind' : 'draft',
        'phase': d.phase.name,
        'time': d.timer.ceil(),
        'total': d.phaseTime.round(),
        'mode': d.mode.index,
        'ranked': d.ranked,
        'newcomer': d.newcomer,
        'players': d.mode.maxPlayers,
        'side': s.team,
        'turnTeam': turnTeam,
        'bansPerTeam': d.bansPerTeam,
        // During the ban phase a team only sees its own choices.
        'bans': [
          for (var t = 0; t < 2; t++)
            inBan
                ? (t == s.team ? [for (final o in d.team(t)) if (o.banner && o.ban >= 0) o.ban] : const <int>[])
                : d.bans[t]
        ],
        'team': [
          for (final o in d.team(s.team))
            {
              'user': o.name,
              'hero': o.hero,
              'locked': o.locked,
              'me': o == s,
              'pos': o.position,
              'spell': MobaConfig.summonerFor(o.position, o.spell),
              'bot': o.isBot,
              'acting': acting.contains(o),
              'banner': o.banner,
              'ban': o.ban,
              'banLocked': o.banLocked,
            }
        ],
        // Blind pick hides the enemies; the draft shows their locked picks.
        'enemy': [
          if (!d.blind)
            for (final o in d.team(1 - s.team))
              {
                'user': o.name,
                'hero': o.locked ? o.hero : -1,
                'locked': o.locked,
                'bot': o.isBot,
                'acting': d.phase == MobaPhase.pick && acting.contains(o),
              }
        ],
        'owned': s.locked ? [s.hero] : d.playable(s),
        'taken': [for (var i = 0; i < Heroes.all.length; i++) if (!d.available(s, i)) i],
      });
    }
  }

  // ---------------------------------------------------------------- launch

  void _launchMoba(MobaDraft d) {
    d.done = true;
    final room = GameRoom(seed: _rng.nextInt(1 << 30), mode: d.mode);
    if (d.newcomer) room.botSkill = 0.35;
    final seats = <MatchSeat>[];
    final conns = <ClientConn>[];
    final ids = <MobaSeat, int>{};
    for (final s in d.all) {
      if (s.hero < 0) s.hero = _mobaAutoHero(d, s);
      final c = s.conn;
      final id = c != null
          ? room.addHuman(s.name, s.hero, clientId: c.id, team: s.team)
          : room.addBot(heroIndex: s.hero, team: s.team, name: s.name);
      room.world.byId(id)
        ?..position = s.position
        ..summoner = MobaConfig.summonerFor(s.position, s.spell);
      ids[s] = id;
      if (c != null) {
        c.playerId = id;
        seats.add(MatchSeat(id, s.account!));
      }
    }
    // The room is complete: only now do the players leave the select.
    final mr = MatchRoom(_nextRoom++, room, conns, ranked: d.ranked, seats: seats);
    _rooms.add(mr);
    for (final s in d.all) {
      final c = s.conn;
      if (c == null) continue;
      c.draft = null;
      if (c.socket.readyState == WebSocket.open && _online[s.account!.id] == c) {
        conns.add(c);
        c
          ..room = mr
          ..state = ClientState.playing
          ..send(room.matchStartFor(c.playerId));
      } else {
        room.disconnect(c.playerId);
      }
    }
    log('room ${mr.id} lancée : 5c5${d.ranked ? ' classée' : ''}, '
        '${d.all.map((s) => '${s.isBot ? '[bot]' : ''}${s.name}/${Heroes.byIndex(s.hero).name}/${MobaPosition.values[s.position].name}/t${s.team}').join(', ')}');
  }

  // --------------------------------------------------------------- results

  /// 5v5 results: win or loss for the whole team once the match is over
  /// (or the room closes: leaving it unfinished is a loss).
  void _applyMobaResults(MatchRoom r, {bool closing = false}) {
    final w = r.room.world;
    if (!w.ended && !closing) return;
    var any = false;
    for (final s in r.seats) {
      if (s.done) continue;
      s.done = true;
      any = true;
      final p = w.byId(s.playerId);
      if (p == null) continue;
      final a = s.account;
      final abandoned = !w.ended;
      final won = w.ended && w.winnerTeam == p.team;
      final gold = abandoned ? 0 : Rewards.gold(placement: won ? 1 : 2, places: 2, kills: p.kills, ranked: r.ranked);
      final today = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000;
      final firstWin = won && a.lastFirstWinDay != today;
      if (firstWin) a.lastFirstWinDay = today;
      final bonus = firstWin ? Rewards.firstWinGold : 0;
      a
        ..gold += gold + bonus
        ..games += 1
        ..wins += won ? 1 : 0
        ..kills += p.kills
        ..mobaGames += 1
        ..mobaWins += won ? 1 : 0;
      final hs = a.heroStats.putIfAbsent(p.hero.index, () => [0, 0, 0, 0]);
      hs[0] += 1;
      hs[1] += won ? 1 : 0;
      hs[2] += p.kills;
      hs[3] += p.damageDealt.round();
      final before = a.mobaProfile();
      var shield = false;
      var shieldEarned = false;
      if (r.ranked) {
        if (won) {
          a.mobaStreak++;
          if (a.mobaStreak % MobaRanks.streakForShield == 0 && a.mobaShields < MobaRanks.maxShields) {
            a.mobaShields++;
            shieldEarned = true;
          }
        } else {
          a.mobaStreak = 0;
          // A shield saves the mark of a played loss (not of an abandon).
          if (!abandoned && a.mobaShields > 0 && MobaRanks.tierOf(a.mobaRank) >= MobaRanks.safeTiers) {
            a.mobaShields--;
            shield = true;
          }
        }
        a
          ..mobaRank = MobaRanks.after(a.mobaRank, won: won, shield: shield)
          ..mobaRankedGames += 1;
      }
      final after = a.mobaProfile();
      _online[a.id]?.sendJson({
        't': 'result',
        'moba': true,
        'won': won,
        'abandoned': abandoned,
        'placement': won ? 1 : 2,
        'places': 2,
        'gold': gold,
        'firstWin': bonus,
        'kills': p.kills,
        'damage': p.damageDealt.round(),
        'hero': p.hero.index,
        'ranked': r.ranked,
        'lp': (after['steps'] as int) - (before['steps'] as int),
        'shield': shield,
        'shieldEarned': shieldEarned,
        'before': before['label'],
        'after': after['label'],
        'mbefore': before,
        'mafter': after,
        'profile': a.profile(),
      });
    }
    if (any) {
      accounts.markDirty();
      accounts.flush();
    }
  }
}
