import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:game_core/game_core.dart';
import 'package:magic_echo_server/server.dart';
import 'package:test/test.dart';

/// With --skip-verify, sign-up opens a session at once (no email code).
void main() {
  test('register without email code', () async {
    final dir = await Directory.systemTemp.createTemp('me_skip');
    final server = GameServer(ServerConfig(port: 18097, dataDir: dir.path, skipVerify: true));
    unawaited(server.start());
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final ws = await WebSocket.connect('ws://localhost:18097/ws');
    final msgs = ws.where((m) => m is String).map((m) => jsonDecode(m as String) as Map<String, dynamic>);
    final first = msgs.firstWhere((m) => m['t'] == 'session' || m['t'] == 'needVerify' || m['t'] == 'err');
    ws.add(jsonEncode({'t': 'register', 'email': 'ami@example.com', 'user': 'Ami_1', 'pass': 'secret123', 'v': protocolVersion}));
    final m = await first.timeout(const Duration(seconds: 5));
    expect(m['t'], 'session');
    expect(server.accounts.byName('Ami_1')!.verified, isTrue);
    await ws.close();
  });
}
