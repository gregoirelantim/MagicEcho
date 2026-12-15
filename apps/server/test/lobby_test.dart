import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:game_core/game_core.dart';
import 'package:magic_echo_server/server.dart';
import 'package:test/test.dart';

class Client {
  final WebSocket ws;
  final List<Map<String, dynamic>> json = [];
  final List<Uint8List> bin = [];
  final _ctl = StreamController<void>.broadcast();
  Client(this.ws) {
    ws.listen((d) {
      if (d is String) json.add(jsonDecode(d) as Map<String, dynamic>);
      if (d is List<int>) bin.add(Uint8List.fromList(d));
      _ctl.add(null);
    });
  }
  static Future<Client> connect(int port) async => Client(await WebSocket.connect('ws://127.0.0.1:$port/ws'));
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
    throw TimeoutException('no "$t" (got ${json.map((m) => m['t']).toList()})');
  }
}

void main() {
  test('accounts, party, search, draft, match start', () async {
    final dir = await Directory.systemTemp.createTemp('me_accounts');
    final server = GameServer(ServerConfig(port: 18093, dataDir: dir.path));
    unawaited(server.start());
    await Future<void>.delayed(const Duration(milliseconds: 300));

    Future<Client> account(String email, String user) async {
      final c = await Client.connect(18093);
      c.send({'t': 'register', 'email': email, 'user': user, 'pass': 'secret1'});
      await c.wait('needVerify');
      c.send({'t': 'verify', 'email': email, 'code': '000000'});
      expect((await c.wait('err'))['msg'], contains('incorrect'));
      final code = server.accounts.byName(user)!.code;
      c.send({'t': 'verify', 'email': email, 'code': code});
      final s = await c.wait('session');
      expect(s['profile']['user'], user);
      expect(s['profile']['gold'], HeroShop.startGold);
      return c;
    }

    final a = await account('alice@test.fr', 'Alice');
    final b = await account('bob@test.fr', 'Bob');

    // Unique username / email.
    final x = await Client.connect(18093);
    x.send({'t': 'register', 'email': 'other@test.fr', 'user': 'alice', 'pass': 'secret1'});
    expect((await x.wait('err'))['msg'], contains('pris'));

    // Login by username, token auth.
    x.send({'t': 'login', 'login': 'bob', 'pass': 'secret1'});
    final tok = (await x.wait('session'))['token'] as String;
    expect((await b.wait('kicked'))['msg'], contains('autre appareil'));
    final b2 = await Client.connect(18093);
    b2.send({'t': 'auth', 'token': tok});
    await b2.wait('session');

    // Shop: not enough gold.
    a.send({'t': 'buy', 'hero': 6});
    expect((await a.wait('err'))['msg'], contains('or'));

    // Party.
    a.send({'t': 'invite', 'user': 'Bob'});
    final inv = await b2.wait('invite');
    b2.send({'t': 'accept', 'party': inv['party']});
    await a.wait('party', where: (m) => (m['members'] as List).length == 2);
    a.send({'t': 'mode', 'mode': GameMode.duos.index, 'ranked': true});
    a.send({'t': 'search'});
    await b2.wait('searching');

    // Draft: same team, no duplicates.
    final d = await a.wait('draft', secs: 40);
    expect((d['team'] as List).length, 2);
    a.send({'t': 'pick', 'hero': 4});
    a.send({'t': 'lock'});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    b2.send({'t': 'pick', 'hero': 4});
    expect((await b2.wait('err'))['msg'], contains('allié'));
    b2.send({'t': 'pick', 'hero': 5});
    b2.send({'t': 'lock'});
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (a.bin.isEmpty && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final start = MatchStartMsg.decode(a.bin.firstWhere((m) => Msg.typeOf(m) == Msg.matchStart));
    expect(start.mode, GameMode.duos);
    final mine = start.roster.firstWhere((r) => r.id == start.yourId);
    final mate = start.roster.firstWhere((r) => r.name == 'Bob');
    expect(mate.team, mine.team);
    expect(mine.hero, 4);
    expect(mate.hero, 5);
    expect(start.roster.length, GameMode.duos.maxPlayers);

    // Both leave: the room closes and each account gets its rewards.
    a.ws.add(SimpleMsg.encode(Msg.leave));
    b2.ws.add(SimpleMsg.encode(Msg.leave));
    final res = await a.wait('result', secs: 10);
    // Leaving alive = abandon: last place, no gold, LP lost.
    expect(res['ranked'], true);
    expect(res['gold'], 0);
    expect(res['placement'], res['places']);
    expect(res['lp'] as int, lessThanOrEqualTo(0));
    expect((res['profile'] as Map)['games'], 1);
    await b2.wait('result', secs: 10);
    // Back in the lobby on the same socket.
    a.send({'t': 'profile'});
    expect(((await a.wait('profile'))['profile'] as Map)['games'], 1);

    // Account deletion: gone from the store, the name and email are free again.
    a.send({'t': 'deleteAccount'});
    await a.wait('deleted');
    expect(server.accounts.byName('Alice'), isNull);
    final again = await Client.connect(18093);
    again.send({'t': 'login', 'login': 'alice', 'pass': 'secret1'});
    await again.wait('err');
    again.send({'t': 'register', 'email': 'alice@test.fr', 'user': 'Alice', 'pass': 'secret1'});
    await again.wait('needVerify');
    await dir.delete(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 120)));
}
