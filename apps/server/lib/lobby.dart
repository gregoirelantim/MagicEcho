part of 'server.dart';

/// Group of friends (every logged-in player is in a party, alone or not).
class Party {
  final int id;
  ClientConn leader;
  final List<ClientConn> members = [];
  GameMode mode = GameMode.duos;
  bool ranked = false;
  final Set<String> invited = {};
  Ticket? ticket;
  Party(this.id, this.leader) {
    members.add(leader);
  }
  int get size => members.length;
}

/// A party waiting in a matchmaking queue.
class Ticket {
  final Party party;
  final GameMode mode;
  final bool ranked;
  double waited = 0;
  Ticket(this.party, this.mode, this.ranked);
}

class DraftSeat {
  final ClientConn conn;
  final Account account;
  final int team;
  int hero = -1;
  bool locked = false;
  DraftSeat(this.conn, this.account, this.team);
}

/// Champion select once a match is found.
class Draft {
  final int id;
  final GameMode mode;
  final bool ranked;
  final List<DraftSeat> seats;
  double timer;
  double _broadcast = 0;
  bool done = false;

  /// A new player's first matches: alone with easy bots.
  bool newcomer = false;
  Draft(this.id, this.mode, this.ranked, this.seats, this.timer);

  DraftSeat? seatOf(ClientConn c) {
    for (final s in seats) {
      if (s.conn == c) return s;
    }
    return null;
  }
}

/// Seat of an account in a running match (for the results).
class MatchSeat {
  final int playerId;
  final Account account;
  bool done = false;
  MatchSeat(this.playerId, this.account);
}

extension _Lobby on GameServer {
  static const double draftTime = 25;
  static const int maxPartySize = 5;

  /// Accounts with fewer games get bot-only starter matches.
  static const int newcomerGames = 2;

  // ------------------------------------------------------------- messages

  void _onJson(ClientConn c, String text) {
    Map<String, dynamic> m;
    try {
      m = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final t = m['t'] as String? ?? '';
    String s(String k) => (m[k] as String? ?? '').trim();
    int i(String k) => (m[k] as num? ?? -1).toInt();
    try {
      if (const {'register', 'verify', 'login', 'auth', 'oauth'}.contains(t) && m['v'] != protocolVersion) {
        throw AccountError('Version du jeu dépassée : mets à jour l\'application.');
      }
      switch (t) {
        case 'register':
          final (a, code) = accounts.register(s('email'), s('user'), m['pass'] as String? ?? '');
          if (config.skipVerify) {
            final (va, token) = accounts.verifyWithoutCode(a.email);
            accounts.flush();
            _bind(c, va, token);
          } else {
            accounts.flush();
            mailer.sendCode(a.email, a.username, code);
            c.sendJson({'t': 'needVerify', 'email': a.email, 'mail': mailer.configured});
          }
        case 'resend':
          final (a, code) = accounts.resend(s('email'));
          mailer.sendCode(a.email, a.username, code);
          c.sendJson({'t': 'needVerify', 'email': a.email, 'mail': mailer.configured});
        case 'oauth':
          // Sign in with Apple / Google: the ID token is checked against the
          // provider's keys (async), then the account is found or created.
          unawaited(_oauthSignIn(c, s('provider'), m['token'] as String? ?? '', s('name')));
        case 'oauthName':
          _oauthPending.removeWhere((_, v) => DateTime.now().difference(v.$2).inMinutes > 15);
          final pending = _oauthPending[s('ticket')];
          if (pending == null) throw AccountError('Session expirée : reconnecte-toi avec Apple ou Google.');
          final id = pending.$1;
          final (a, token) = accounts.oauthRegister(id.provider, id.subject, id.email, s('user'));
          _oauthPending.remove(s('ticket'));
          accounts.flush();
          log('nouveau compte ${a.username} via ${id.provider}');
          _bind(c, a, token);
        case 'verify':
          final (a, token) = accounts.verify(s('email'), s('code'));
          accounts.flush();
          _bind(c, a, token);
        case 'login':
          try {
            final (a, token) = accounts.login(s('login'), m['pass'] as String? ?? '');
            accounts.flush();
            _bind(c, a, token);
          } on AccountError catch (e) {
            if (e.message.startsWith('verify:') && config.skipVerify) {
              final (va, token) = accounts.verifyWithoutCode(e.message.substring(7));
              accounts.flush();
              _bind(c, va, token);
            } else if (e.message.startsWith('verify:')) {
              c.sendJson({'t': 'needVerify', 'email': e.message.substring(7), 'mail': mailer.configured});
            } else {
              rethrow;
            }
          }
        case 'auth':
          final a = accounts.byToken(s('token'));
          if (a == null) throw AccountError('Session expirée : reconnecte-toi.');
          _bind(c, a, s('token'));
        case 'logout':
          final a = c.account;
          if (a != null) accounts.logout(a, c.token);
          _unbind(c);
          c.sendJson({'t': 'loggedOut'});
        case 'deleteAccount':
          final a = c.account;
          if (a == null) throw AccountError('Connecte-toi d\'abord.');
          if (c.state == ClientState.playing || c.draft != null) {
            throw AccountError('Termine ta partie avant de supprimer ton compte.');
          }
          final p = c.lobbyParty;
          if (p != null) _cancelSearch(p, by: c);
          _unbind(c);
          accounts.delete(a);
          accounts.flush();
          log('compte ${a.username} supprimé');
          c.sendJson({'t': 'deleted'});
        case 'profile':
          _sendProfile(c);
        case 'buy':
          accounts.buy(_acc(c), i('hero'));
          accounts.flush();
          _sendProfile(c);
          c.sendJson({'t': 'info', 'msg': '${Heroes.byIndex(i('hero')).name} rejoint ta collection !'});
        case 'board':
          _sendBoard(c, moba: m['moba'] == true);
        case 'positions':
          // 5v5 position preference, most wanted first (kept on the account).
          final a = _acc(c);
          a.positions = MobaDraftRules.cleanPrefs(m['order']);
          accounts.markDirty();
          _sendProfile(c);
          final p = c.lobbyParty;
          if (p != null) _broadcastParty(p);
        case 'invite':
          _invite(c, s('user'));
        case 'accept':
          _accept(c, i('party'));
        case 'decline':
          final p = _parties[i('party')];
          if (p != null) {
            p.invited.remove(_acc(c).id);
            p.leader.sendJson({'t': 'info', 'msg': '${c.name} a refusé l\'invitation.'});
          }
        case 'leaveParty':
          _leaveParty(c);
        case 'kick':
          final p = _partyOf(c);
          if (p.leader != c) throw AccountError('Seul le chef du groupe peut exclure.');
          final target = p.members.where((o) => o.name.toLowerCase() == s('user').toLowerCase()).firstOrNull;
          if (target != null && target != c) _leaveParty(target, kicked: true);
        case 'mode':
          final p = _partyOf(c);
          if (p.leader != c) throw AccountError('Seul le chef du groupe choisit le mode.');
          _cancelSearch(p);
          p
            ..mode = GameMode.values[i('mode').clamp(0, GameMode.values.length - 1)]
            ..ranked = m['ranked'] == true;
          _broadcastParty(p);
        case 'search':
          _search(c);
        case 'cancel':
          _cancelSearch(_partyOf(c), by: c);
        case 'pick':
          final md = c.draft;
          if (md is MobaDraft) {
            _mobaPick(c, md, i('hero'));
          } else {
            _pick(c, i('hero'));
          }
        case 'spell':
          final md = c.draft;
          if (md is MobaDraft) _mobaSpell(c, md, i('spell'));
        case 'lock':
          final d = c.draft;
          if (d is MobaDraft) {
            _mobaLock(c, d);
            return;
          }
          final seat = d?.seatOf(c);
          if (d == null || seat == null || seat.hero < 0) return;
          seat.locked = true;
          if (d.seats.every((x) => x.locked || x.conn.socket.readyState != WebSocket.open)) {
            d.timer = math.min(d.timer, 1.5);
          }
          _broadcastDraft(d);
        default:
          break;
      }
    } on AccountError catch (e) {
      c.sendJson({'t': 'err', 'for': t, 'msg': e.message});
    }
  }

  Account _acc(ClientConn c) {
    final a = c.account;
    if (a == null) throw AccountError('Connecte-toi d\'abord.');
    return a;
  }

  Party _partyOf(ClientConn c) {
    _acc(c);
    return c.lobbyParty ??= _newParty(c);
  }

  Party _newParty(ClientConn c) {
    final p = Party(_nextParty++, c)..mode = c.lobbyParty?.mode ?? GameMode.duos;
    _parties[p.id] = p;
    c.lobbyParty = p;
    return p;
  }

  // ------------------------------------------------------------- sessions

  Future<void> _oauthSignIn(ClientConn c, String provider, String idToken, String name) async {
    try {
      final id = await oauth.verify(provider, idToken);
      final found = accounts.oauthLogin(id.provider, id.subject, id.email, id.emailVerified);
      if (found != null) {
        accounts.flush();
        _bind(c, found.$1, found.$2);
        return;
      }
      final sec = math.Random.secure();
      final ticket = base64Url.encode(List<int>.generate(18, (_) => sec.nextInt(256)));
      _oauthPending[ticket] = (id, DateTime.now());
      c.sendJson({'t': 'needUsername', 'ticket': ticket, 'suggest': _suggestName(name.isNotEmpty ? name : (id.name ?? id.email ?? ''))});
    } on OAuthError catch (e) {
      c.sendJson({'t': 'err', 'for': 'oauth', 'msg': e.message});
    } catch (e) {
      log('oauth $provider : $e');
      c.sendJson({'t': 'err', 'for': 'oauth', 'msg': 'Connexion impossible pour le moment, réessaie.'});
    }
  }

  /// A free username close to the player's name (letters, digits, _).
  String _suggestName(String raw) {
    var base = raw.split('@').first.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
    if (base.length < 3) base = 'Mage';
    if (base.length > 12) base = base.substring(0, 12);
    var name = base;
    for (var i = 0; i < 50 && accounts.byName(name) != null; i++) {
      name = '$base${_rng.nextInt(900) + 100}';
    }
    return name;
  }

  void _bind(ClientConn c, Account a, String token) {
    final old = _online[a.id];
    if (old != null && old != c) {
      old.sendJson({'t': 'kicked', 'msg': 'Compte connecté sur un autre appareil.'});
      _unbind(old);
    }
    c
      ..account = a
      ..token = token
      ..name = a.username;
    _online[a.id] = c;
    _newParty(c);
    c.sendJson({'t': 'session', 'token': token, 'profile': a.profile()});
    _broadcastParty(c.lobbyParty!);
    log('${a.username} connecté (${_online.length} en ligne)');
  }

  void _unbind(ClientConn c) {
    final a = c.account;
    if (a == null) return;
    if (_online[a.id] == c) _online.remove(a.id);
    _leaveParty(c, closing: true);
    c.account = null;
  }

  void _sendProfile(ClientConn c) {
    final a = c.account;
    if (a != null) c.sendJson({'t': 'profile', 'profile': a.profile()});
  }

  void _sendBoard(ClientConn c, {bool moba = false}) {
    final me = c.account;
    if (moba) {
      final top = accounts.mobaLeaderboard();
      c.sendJson({
        't': 'board',
        'moba': true,
        'top': [
          for (final a in top)
            {
              'user': a.username,
              'steps': a.mobaRank,
              'tier': MobaRanks.tierOf(a.mobaRank),
              'rank': MobaRanks.label(a.mobaRank),
              'games': a.mobaRankedGames,
              'wins': a.mobaWins,
            }
        ],
        if (me != null) 'me': {'rank': MobaRanks.label(me.mobaRank), 'pos': top.indexOf(me) + 1},
      });
      return;
    }
    final top = accounts.leaderboard();
    c.sendJson({
      't': 'board',
      'top': [
        for (final a in top)
          {'user': a.username, 'rp': a.rankPoints, 'elo': a.elo, 'rank': Ranks.label(a.rankPoints, a.elo), 'games': a.rankedGames}
      ],
      if (me != null) 'me': {'rank': Ranks.label(me.rankPoints, me.elo), 'pos': top.indexOf(me) + 1},
    });
  }

  // --------------------------------------------------------------- party

  void _broadcastParty(Party p) {
    final msg = {
      't': 'party',
      'id': p.id,
      'leader': p.leader.name,
      'mode': p.mode.index,
      'ranked': p.ranked,
      'searching': p.ticket != null,
      'members': [
        for (final m in p.members)
          {
            'user': m.name,
            'rank': m.account == null ? '' : Ranks.shortLabel(m.account!.rankPoints),
            'rp': m.account?.rankPoints ?? 0,
            'hero': m.hero,
            if (m.account != null) ...{
              'mrank': MobaRanks.shortLabel(m.account!.mobaRank),
              'mtier': MobaRanks.tierOf(m.account!.mobaRank),
              'mgames': m.account!.mobaRankedGames,
              'pos': m.account!.positions,
            },
          }
      ],
    };
    for (final m in p.members) {
      m.sendJson(msg);
    }
  }

  void _invite(ClientConn c, String user) {
    final me = _acc(c);
    final p = _partyOf(c);
    final target = accounts.byName(user);
    if (target == null || !target.verified) throw AccountError('Joueur introuvable : $user');
    if (target == me) throw AccountError('Tu ne peux pas t\'inviter toi-même.');
    final tc = _online[target.id];
    if (tc == null) throw AccountError('${target.username} n\'est pas en ligne.');
    if (p.members.contains(tc)) throw AccountError('${target.username} est déjà dans ton groupe.');
    if (p.size >= maxPartySize) throw AccountError('Groupe complet ($maxPartySize joueurs max).');
    if (tc.state == ClientState.playing || tc.draft != null) {
      throw AccountError('${target.username} est en partie.');
    }
    p.invited.add(target.id);
    tc.sendJson({'t': 'invite', 'party': p.id, 'from': me.username});
    c.sendJson({'t': 'info', 'msg': 'Invitation envoyée à ${target.username}.'});
  }

  void _accept(ClientConn c, int partyId) {
    final a = _acc(c);
    final p = _parties[partyId];
    if (p == null || !p.invited.contains(a.id)) throw AccountError('Invitation expirée.');
    if (p.size >= maxPartySize) throw AccountError('Groupe complet.');
    if (p.ticket != null) throw AccountError('Le groupe est déjà en recherche.');
    p.invited.remove(a.id);
    final old = c.lobbyParty;
    if (old != null && old != p) _removeFromParty(old, c);
    p.members.add(c);
    c.lobbyParty = p;
    _broadcastParty(p);
  }

  void _removeFromParty(Party p, ClientConn c) {
    _cancelSearch(p, silent: true);
    p.members.remove(c);
    if (p.members.isEmpty) {
      _parties.remove(p.id);
      return;
    }
    if (p.leader == c) p.leader = p.members.first;
    _broadcastParty(p);
  }

  void _leaveParty(ClientConn c, {bool kicked = false, bool closing = false}) {
    final p = c.lobbyParty;
    if (p == null) return;
    if (p.size == 1 && !closing) return; // already alone
    _removeFromParty(p, c);
    c.lobbyParty = null;
    if (!closing) {
      _newParty(c);
      _broadcastParty(c.lobbyParty!);
      if (kicked) c.sendJson({'t': 'info', 'msg': 'Tu as été exclu du groupe.'});
    }
  }

  // ---------------------------------------------------------- matchmaking

  String _qKey(GameMode m, bool ranked) => '${m.index}:$ranked';

  void _search(ClientConn c) {
    final p = _partyOf(c);
    if (p.leader != c) throw AccountError('Seul le chef du groupe lance la recherche.');
    if (p.ticket != null) return;
    if (p.size > p.mode.teamSize) {
      throw AccountError('Groupe trop grand pour ${p.mode.label} (${p.mode.teamSize} max par équipe).');
    }
    if (p.mode.isMoba && p.ranked && !MobaDraftRules.rankedPartyOk(p.size)) {
      throw AccountError('En classée 5c5, on joue seul, à 2, à 3 ou à 5 (pas à ${p.size}).');
    }
    for (final m in p.members) {
      if (m.state == ClientState.playing || m.draft != null) throw AccountError('${m.name} est encore en partie.');
    }
    final t = Ticket(p, p.mode, p.ranked);
    p.ticket = t;
    _tickets.putIfAbsent(_qKey(t.mode, t.ranked), () => []).add(t);
    for (final m in p.members) {
      m.sendJson({'t': 'searching', 'secs': 0, 'mode': p.mode.index, 'ranked': p.ranked});
    }
    _broadcastParty(p);
    log('${p.leader.name} recherche ${p.mode.label}${p.ranked ? ' classée' : ''} (${p.size} joueur(s))');
  }

  void _cancelSearch(Party p, {ClientConn? by, bool silent = false}) {
    final t = p.ticket;
    if (t == null) return;
    _tickets[_qKey(t.mode, t.ranked)]?.remove(t);
    p.ticket = null;
    if (silent) return;
    for (final m in p.members) {
      m.sendJson({'t': 'idle', if (by != null && by != m) 'msg': '${by.name} a annulé la recherche.'});
    }
    _broadcastParty(p);
  }

  /// Called every second: forms matches, then runs the drafts.
  void _matchmake(double dt) {
    // Newcomers (fewer than 2 games, alone, unranked) start at once against
    // easy bots, so the first matches teach rather than punish.
    for (final list in _tickets.values) {
      for (final t in List.of(list)) {
        final a = t.party.leader.account;
        if (t.ranked || t.party.size != 1 || a == null || a.games >= newcomerGames) continue;
        list.remove(t);
        t.party.ticket = null;
        if (t.mode.isMoba) {
          log('partie d\'initiation 5c5 pour ${a.username} (${a.games} partie(s) jouée(s))');
          _newMobaDraft([(t.party, 0)], ranked: false, newcomer: true);
          continue;
        }
        final d = Draft(_nextDraft++, t.mode, false, [DraftSeat(t.party.leader, a, 0)], draftTime)..newcomer = true;
        _drafts.add(d);
        t.party.leader.draft = d;
        if (a.owns(t.party.leader.hero)) d.seats.first.hero = t.party.leader.hero;
        log('partie d\'initiation pour ${a.username} (${a.games} partie(s) jouée(s))');
        _broadcastDraft(d);
      }
    }
    for (final list in _tickets.values) {
      if (list.isEmpty) continue;
      for (final t in list) {
        t.waited += dt;
      }
      final mode = list.first.mode;
      final ranked = list.first.ranked;
      final humans = list.fold<int>(0, (s, t) => s + t.party.size);
      // 5v5: bots fill the empty seats after the same wait in both queues.
      final limit = ranked && !mode.isMoba ? GameConfig.queueWait * 1.5 : GameConfig.queueWait;
      if (humans < mode.maxPlayers && list.first.waited < limit) {
        for (final t in list) {
          for (final m in t.party.members) {
            m.sendJson({'t': 'searching', 'secs': t.waited.round(), 'mode': mode.index, 'ranked': ranked});
          }
        }
        continue;
      }
      // Pack parties into teams (largest first).
      final order = List.of(list)..sort((a, b) => b.party.size.compareTo(a.party.size));
      final fill = List<int>.filled(mode.teamCount, 0);
      final chosen = <(Ticket, int)>[];
      for (final t in order) {
        // 5v5: humans are spread over both teams (smallest first).
        final teams = [for (var k = 0; k < fill.length; k++) k];
        if (mode.isMoba) teams.sort((a, b) => fill[a].compareTo(fill[b]));
        for (final k in teams) {
          if (fill[k] + t.party.size <= mode.teamSize) {
            fill[k] += t.party.size;
            chosen.add((t, k));
            break;
          }
        }
      }
      if (chosen.isEmpty) continue;
      if (mode.isMoba) {
        for (final (t, _) in chosen) {
          list.remove(t);
          t.party.ticket = null;
        }
        _newMobaDraft([for (final (t, team) in chosen) (t.party, team)], ranked: ranked);
        continue;
      }
      final seats = <DraftSeat>[];
      for (final (t, team) in chosen) {
        list.remove(t);
        t.party.ticket = null;
        for (final m in t.party.members) {
          final a = m.account;
          if (a != null) seats.add(DraftSeat(m, a, team));
        }
      }
      final d = Draft(_nextDraft++, mode, ranked, seats, draftTime);
      _drafts.add(d);
      for (final s in seats) {
        s.conn.draft = d;
        // Pre-select the last hero used if owned and free in the team.
        if (s.account.owns(s.conn.hero) && !seats.any((o) => o != s && o.team == s.team && o.hero == s.conn.hero)) {
          s.hero = s.conn.hero;
        }
      }
      log('partie trouvée : ${mode.label}${ranked ? ' classée' : ''}, ${seats.length} humain(s)');
      _broadcastDraft(d);
    }
    _tickets.removeWhere((_, l) => l.isEmpty);
  }

  void _pick(ClientConn c, int hero) {
    final d = c.draft;
    final seat = d?.seatOf(c);
    if (d == null || seat == null || seat.locked) return;
    if (hero < 0 || hero >= Heroes.all.length) return;
    if (!seat.account.owns(hero)) throw AccountError('Achète ce héros dans la boutique pour le jouer.');
    if (d.seats.any((o) => o != seat && o.team == seat.team && o.hero == hero)) {
      throw AccountError('Un allié a déjà choisi ce héros.');
    }
    seat.hero = hero;
    c.hero = hero;
    _broadcastDraft(d);
  }

  void _broadcastDraft(Draft d) {
    if (d is MobaDraft) return _broadcastMobaDraft(d);
    for (final s in d.seats) {
      s.conn.sendJson({
        't': 'draft',
        'time': d.timer.ceil(),
        'mode': d.mode.index,
        'ranked': d.ranked,
        'newcomer': d.newcomer,
        'players': d.mode.maxPlayers,
        'team': [
          for (final o in d.seats)
            if (o.team == s.team) {'user': o.account.username, 'hero': o.hero, 'locked': o.locked, 'me': o == s}
        ],
        'owned': [for (var i = 0; i < Heroes.all.length; i++) if (s.account.owns(i)) i],
      });
    }
  }

  void _updateDrafts(double dt) {
    for (final d in List.of(_drafts)) {
      if (d is MobaDraft) {
        _updateMobaDraft(d, dt);
        continue;
      }
      d.timer -= dt;
      d._broadcast += dt;
      if (d.timer <= 0) {
        _drafts.remove(d);
        _launch(d);
      } else if (d._broadcast >= 1) {
        d._broadcast = 0;
        _broadcastDraft(d);
      }
    }
  }

  void _launch(Draft d) {
    d.done = true;
    final room = GameRoom(seed: _rng.nextInt(1 << 30), mode: d.mode);
    final seats = <MatchSeat>[];
    final conns = <ClientConn>[];
    for (final s in d.seats) {
      if (s.hero < 0) {
        final taken = {for (final o in d.seats) if (o.team == s.team) o.hero};
        final pool = [for (var i = 0; i < Heroes.all.length; i++) if (s.account.owns(i) && !taken.contains(i)) i];
        s.hero = pool.isEmpty ? 0 : pool[_rng.nextInt(pool.length)];
      }
      final id = room.addHuman(s.account.username, s.hero, clientId: s.conn.id, team: s.team);
      s.conn.playerId = id;
      seats.add(MatchSeat(id, s.account));
    }
    if (d.newcomer) room.botSkill = 0.35;
    room.fillWithBots();
    final mr = MatchRoom(_nextRoom++, room, conns, ranked: d.ranked, seats: seats);
    _rooms.add(mr);
    for (final s in d.seats) {
      s.conn.draft = null;
      if (s.conn.socket.readyState == WebSocket.open && _online[s.account.id] == s.conn) {
        conns.add(s.conn);
        s.conn
          ..room = mr
          ..state = ClientState.playing
          ..send(room.matchStartFor(s.conn.playerId));
      } else {
        room.disconnect(s.conn.playerId);
      }
    }
    log('room ${mr.id} lancée : ${d.mode.label}${d.ranked ? ' classée' : ''}, '
        '${d.seats.map((s) => '${s.account.username}/${Heroes.byIndex(s.hero).name}').join(', ')}');
  }

  // -------------------------------------------------------------- results

  /// Rewards each account once its player is out for good (or the match
  /// ends / the room closes).
  void _applyResults(MatchRoom r, {bool closing = false}) {
    if (r.seats.isEmpty) return;
    if (r.room.mode.isMoba) return _applyMobaResults(r, closing: closing);
    final w = r.room.world;
    final ready = [
      for (final s in r.seats)
        if (!s.done && (closing || w.ended || (w.byId(s.playerId)?.placement ?? 1) != 0)) s
    ];
    if (ready.isEmpty) return;
    final mode = r.room.mode;
    final places = mode.teamSize == 1 ? mode.maxPlayers : mode.teamCount;
    // Lobby strength: accounts' Elo, bots count as 1150.
    final elos = <double>[
      for (final p in w.players) r.seats.where((s) => s.playerId == p.id).firstOrNull?.account.elo.toDouble() ?? 1150
    ];
    final lobby = elos.reduce((a, b) => a + b) / elos.length;
    for (final s in ready) {
      s.done = true;
      final p = w.byId(s.playerId);
      if (p == null) continue;
      final a = s.account;
      // Left while still alive = abandon: last place, no gold.
      final abandoned = p.placement == 0 && !w.ended;
      final placement = abandoned
          ? places
          : p.placement == 0
              ? (w.winnerTeam == p.team ? 1 : math.max(1, w.aliveTeams().length))
              : p.placement;
      final won = w.ended && w.winnerTeam == p.team;
      final gold = abandoned ? 0 : Rewards.gold(placement: placement, places: places, kills: p.kills, ranked: r.ranked);
      final before = Ranks.label(a.rankPoints, a.elo);
      // Daily first win: +100 gold once per (UTC) day.
      final today = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000;
      final firstWin = won && !abandoned && a.lastFirstWinDay != today;
      if (firstWin) a.lastFirstWinDay = today;
      final bonus = firstWin ? Rewards.firstWinGold : 0;
      a
        ..gold += gold + bonus
        ..games += 1
        ..wins += won ? 1 : 0
        ..top3 += placement <= 3 ? 1 : 0
        ..kills += p.kills;
      final hs = a.heroStats.putIfAbsent(p.hero.index, () => [0, 0, 0, 0]);
      hs[0] += 1;
      hs[1] += won ? 1 : 0;
      hs[2] += p.kills;
      hs[3] += p.damageDealt.round();
      var lp = 0;
      if (r.ranked) {
        final de = Ranks.eloDelta(placement: placement, places: places, mine: a.elo.toDouble(), lobby: lobby);
        if (Ranks.isMaster(a.rankPoints)) {
          a.elo += de;
          if (a.elo < Ranks.masterFloor) a.rankPoints = Ranks.masterPoints - 50;
        } else {
          lp = Ranks.lpDelta(placement: placement, places: places, kills: p.kills, eloGap: a.elo - lobby);
          final humans = r.seats.length / math.max(1, w.players.length);
          if (lp > 0) lp = (lp * (0.4 + 0.6 * humans)).round();
          a.elo += de;
          a.rankPoints = math.max(0, a.rankPoints + lp);
          if (a.rankPoints >= Ranks.masterPoints) {
            a
              ..rankPoints = Ranks.masterPoints
              ..elo = math.max(a.elo, Ranks.masterStartElo);
          }
        }
        a.rankedGames++;
      }
      final c = _online[a.id];
      c?.sendJson({
        't': 'result',
        'placement': placement,
        'places': places,
        'gold': gold,
        'firstWin': bonus,
        'kills': p.kills,
        'damage': p.damageDealt.round(),
        'hero': p.hero.index,
        'ranked': r.ranked,
        'lp': lp,
        'before': before,
        'after': Ranks.label(a.rankPoints, a.elo),
        'profile': a.profile(),
      });
    }
    accounts.markDirty();
    accounts.flush();
  }
}
