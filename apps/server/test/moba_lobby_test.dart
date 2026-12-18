import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:game_core/game_core.dart';
import 'package:magic_echo_server/server.dart';
import 'package:test/test.dart';

class Client {
  final WebSocket ws;
  final String user;
  final List<Map<String, dynamic>> json = [];
  final List<Uint8List> bin = [];
  final List<Map<String, dynamic>> drafts = [];
  final _ctl = StreamController<void>.broadcast();
  void Function(Map<String, dynamic>)? onDraft;
  Client(this.ws, this.user) {
    ws.listen((d) {
      if (d is String) {
        final m = jsonDecode(d) as Map<String, dynamic>;
        json.add(m);
        if (m['t'] == 'draft') {
          drafts.add(m);
          onDraft?.call(m);
        }
      }
      if (d is List<int>) bin.add(Uint8List.fromList(d));
      _ctl.add(null);
    });
  }
  void send(Map<String, Object?> m) => ws.add(jsonEncode({...m, 'v': protocolVersion}));

  Future<Map<String, dynamic>> wait(String t, {bool Function(Map<String, dynamic>)? where, int secs = 60}) async {
    final end = DateTime.now().add(Duration(seconds: secs));
    var seen = 0;
    while (DateTime.now().isBefore(end)) {
      for (; seen < json.length; seen++) {
        final m = json[seen];
        if (m['t'] == t && (where == null || where(m))) {
          json.removeRange(0, seen + 1);
          return m;
        }
      }
      await _ctl.stream.first.timeout(const Duration(seconds: 1), onTimeout: () {});
    }
    throw TimeoutException('$user: no "$t" (got ${json.map((m) => m['t']).toList()})');
  }

  Future<MatchStartMsg> matchStart({int secs = 150}) async {
    final end = DateTime.now().add(Duration(seconds: secs));
    while (DateTime.now().isBefore(end)) {
      for (final m in bin) {
        if (Msg.typeOf(m) == Msg.matchStart) return MatchStartMsg.decode(m);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw TimeoutException('$user: no match start');
  }

  /// Plays the champion select: bans and locks as soon as it is our turn.
  void autoDraft({int? want}) {
    var sent = '';
    onDraft = (d) {
      final me = (d['team'] as List).cast<Map<String, dynamic>>().firstWhere((s) => s['me'] == true);
      if (me['acting'] != true) return;
      final key = '${d['phase']}';
      if (sent == key) return;
      sent = key;
      if (d['phase'] == 'ban') {
        send({'t': 'pick', 'hero': 11});
      } else {
        final owned = (d['owned'] as List).cast<int>();
        send({'t': 'pick', 'hero': want != null && owned.contains(want) ? want : owned.first});
      }
      send({'t': 'lock'});
    };
  }
}

/// The arena simulation can seat players (false while it is being built:
/// the champion select is then checked up to the launch).
bool simReady() {
  try {
    final r = GameRoom(seed: 1, mode: GameMode.moba);
    r.addHuman('a', 0, team: 0);
    r.addBot(heroIndex: 1, team: 1, name: 'b');
    return true;
  } catch (_) {
    return false;
  }
}

void main() {
  test('5v5: positions, blind pick, draft with bans, marks', () async {
    const port = 18094;
    final dir = await Directory.systemTemp.createTemp('me_moba');
    final server = GameServer(ServerConfig(port: port, dataDir: dir.path, skipVerify: true));
    unawaited(server.start());
    await Future<void>.delayed(const Duration(milliseconds: 300));

    Future<Client> account(String user) async {
      final c = Client(await WebSocket.connect('ws://127.0.0.1:$port/ws'), user);
      c.send({'t': 'register', 'email': '${user.toLowerCase()}@test.fr', 'user': user, 'pass': 'secret1'});
      final s = await c.wait('session');
      expect((s['profile'] as Map)['moba'], isNotNull);
      // Past the bot-only starter matches.
      server.accounts.byName(user)!.games = 5;
      return c;
    }

    final a = await account('Alice');
    final b = await account('Bob');
    final c = await account('Chloe');
    final d = await account('Dan');
    final e = await account('Eve');

    // Position preferences are kept on the account.
    a.send({'t': 'positions', 'order': [2, 0, 1, 3, 4]});
    expect(((await a.wait('profile'))['profile'] as Map)['positions'], [2, 0, 1, 3, 4]);
    b.send({'t': 'positions', 'order': [2, 4]});
    expect(((await b.wait('profile'))['profile'] as Map)['positions'], [2, 4, 0, 1, 3]);

    // Ranked 5v5: no party of four.
    for (final x in [b, d, e]) {
      a.send({'t': 'invite', 'user': x.user});
      x.send({'t': 'accept', 'party': (await x.wait('invite'))['party']});
    }
    await a.wait('party', where: (m) => (m['members'] as List).length == 4);
    a.send({'t': 'mode', 'mode': GameMode.moba.index, 'ranked': true});
    a.send({'t': 'search'});
    expect((await a.wait('err'))['msg'], contains('pas à 4'));
    d.send({'t': 'leaveParty'});
    e.send({'t': 'leaveParty'});
    final party = await a.wait('party', where: (m) => (m['members'] as List).length == 2);
    expect(((party['members'] as List).first as Map)['pos'], [2, 0, 1, 3, 4]);

    // Normal: Alice + Bob, blind pick. Ranked: Chloe alone, draft.
    a.send({'t': 'mode', 'mode': GameMode.moba.index, 'ranked': false});
    a.send({'t': 'search'});
    c.send({'t': 'mode', 'mode': GameMode.moba.index, 'ranked': true});
    c.send({'t': 'search'});
    await b.wait('searching');

    final da = await a.wait('draft', secs: 40);
    expect(da['moba'], true);
    expect(da['kind'], 'blind');
    expect(da['phase'], 'pick');
    expect(da['enemy'], isEmpty);
    final team = (da['team'] as List).cast<Map<String, dynamic>>();
    expect(team.length, 5);
    expect({for (final s in team) s['pos']}, {0, 1, 2, 3, 4});
    // Both wanted mid: one has it, the other their second choice.
    final pa = team.firstWhere((s) => s['user'] == 'Alice')['pos'];
    final pb = team.firstWhere((s) => s['user'] == 'Bob')['pos'];
    expect([pa, pb], anyOf(equals([2, 4]), equals([0, 2])));
    expect(team.where((s) => s['bot'] == true).length, 3);

    // No duplicate in a team.
    a.send({'t': 'pick', 'hero': 4});
    a.send({'t': 'lock'});
    await a.wait('draft', where: (m) => (m['team'] as List).any((s) => s['me'] == true && s['locked'] == true));
    b.send({'t': 'pick', 'hero': 4});
    expect((await b.wait('err'))['msg'], contains('pris'));
    b.send({'t': 'pick', 'hero': 6});
    expect((await b.wait('err'))['msg'], contains('boutique'));
    b.send({'t': 'pick', 'hero': 5});
    b.send({'t': 'lock'});

    if (!simReady()) {
      // The match cannot start yet: the select ends cleanly, nobody is stuck.
      print('5v5 simulation not ready: champion select checked up to the launch only');
      final fin = await a.wait('draft', where: (m) => m['phase'] == 'finalize', secs: 30);
      final t = (fin['team'] as List).cast<Map<String, dynamic>>();
      expect(t.every((s) => s['locked'] == true && (s['hero'] as int) >= 0), isTrue);
      expect({for (final s in t) s['hero']}.length, 5);
      expect((await a.wait('draftCancel', secs: 30))['msg'], contains('Relance'));
      c.autoDraft(want: 0);
      for (final m in List.of(c.drafts)) {
        c.onDraft?.call(m);
      }
      await c.wait('draftCancel', secs: 150);
      final last = c.drafts.last;
      expect(last['kind'], 'draft');
      expect(last['phase'], 'finalize');
      final picks = [
        for (final s in [...last['team'] as List, ...last['enemy'] as List]) (s as Map)['hero'] as int
      ];
      expect(picks.toSet().length, 10, reason: 'draft: each hero once per match');
      final banned = [...(last['bans'] as List)[0] as List, ...(last['bans'] as List)[1] as List];
      expect(picks.any(banned.contains), isFalse);
      // Back in the lobby: a new search is accepted.
      a.send({'t': 'search'});
      await a.wait('searching');
      await dir.delete(recursive: true);
      return;
    }

    final sa = await a.matchStart();
    expect(sa.mode, GameMode.moba);
    expect(sa.roster.length, 10);
    expect(sa.roster.where((r) => r.team == 0).length, 5);
    expect(sa.roster.where((r) => r.team == 1).length, 5);
    final mine = sa.roster.firstWhere((r) => r.id == sa.yourId);
    final mate = sa.roster.firstWhere((r) => r.name == 'Bob');
    expect(mine.hero, 4);
    expect(mate.hero, 5);
    expect(mate.team, mine.team);
    for (final t in [0, 1]) {
      final heroes = [for (final r in sa.roster) if (r.team == t) r.hero];
      expect(heroes.toSet().length, 5, reason: 'unique heroes in team $t');
    }
    final roomA = server.rooms.firstWhere((r) => r.room.world.players.any((p) => p.name == 'Alice'));
    for (final t in [0, 1]) {
      expect({for (final p in roomA.room.world.players) if (p.team == t) p.position}, {0, 1, 2, 3, 4});
    }
    expect(roomA.room.world.players.firstWhere((p) => p.name == 'Alice').position, pa);
    // Bot names announced in the champion select are the ones in the match.
    for (final s in team.where((s) => s['bot'] == true)) {
      expect(sa.roster.any((r) => r.name == s['user'] && r.bot && r.team == mine.team), isTrue);
    }

    // Ranked draft.
    c.autoDraft(want: 0);
    final dc = c.drafts.isNotEmpty ? c.drafts.first : await c.wait('draft', secs: 40);
    expect(dc['kind'], 'draft');
    expect(dc['bansPerTeam'], MobaDraftRules.bansPerTeam());
    expect(dc['phase'], MobaDraftRules.bansPerTeam() > 0 ? 'ban' : 'pick');
    expect((dc['enemy'] as List).length, 5);
    // Replay what was already received, then follow.
    for (final m in List.of(c.drafts)) {
      c.onDraft?.call(m);
    }
    final sc = await c.matchStart();
    expect(sc.roster.length, 10);
    expect({for (final r in sc.roster) r.hero}.length, 10, reason: 'draft: each hero once per match');
    final last = c.drafts.last;
    expect(last['phase'], 'finalize');
    final banned = [...(last['bans'] as List)[0] as List, ...(last['bans'] as List)[1] as List];
    expect(banned.length, lessThanOrEqualTo(2 * MobaDraftRules.bansPerTeam()));
    if (MobaDraftRules.bansPerTeam() > 0) expect(banned, contains(11));
    for (final r in sc.roster) {
      expect(banned.contains(r.hero), isFalse);
    }
    // The pick order was respected: a turn never has more than two seats.
    for (final m in c.drafts.where((m) => m['phase'] == 'pick')) {
      final acting = [...m['team'] as List, ...m['enemy'] as List].where((s) => s['acting'] == true).length;
      expect(acting, lessThanOrEqualTo(2));
    }

    // Chloe's team wins: +1 mark.
    final roomC = server.rooms.firstWhere((r) => r.room.world.players.any((p) => p.name == 'Chloe'));
    final wc = roomC.room.world;
    wc
      ..winnerTeam = wc.players.firstWhere((p) => p.name == 'Chloe').team
      ..ended = true;
    final res = await c.wait('result', secs: 10);
    expect(res['moba'], true);
    expect(res['won'], true);
    expect(res['ranked'], true);
    expect(res['lp'], 1);
    expect((res['mafter'] as Map)['marks'], 1);
    expect((res['mafter'] as Map)['label'], 'Fer IV · 1/2 marques');
    expect(((res['profile'] as Map)['moba'] as Map)['ranked'], 1);

    // Alice and Bob leave their normal game: a loss, no gold, no marks.
    a.ws.add(SimpleMsg.encode(Msg.leave));
    b.ws.add(SimpleMsg.encode(Msg.leave));
    final ra = await a.wait('result', secs: 10);
    expect(ra['moba'], true);
    expect(ra['won'], false);
    expect(ra['gold'], 0);
    expect(ra['lp'], 0);
    await dir.delete(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 240)));
}
