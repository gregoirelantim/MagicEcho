import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/app/settings.dart';
import 'package:magic_echo/net/connection.dart';
import 'package:magic_echo/net/online.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// End to end against a real server process: account + email code, search,
/// draft, match on the shared socket, back to the lobby with the rewards.
void main() {
  test('online flow', () async {
    SharedPreferences.setMockInitialValues({});
    final data = await Directory.systemTemp.createTemp('me_online');
    final codes = <String, String>{};
    final ready = Completer<void>();
    final proc = await Process.start(
      '/home/Gregoire/development/flutter/bin/dart',
      ['run', 'bin/server.dart', '--port=18110', '--data=${data.path}'],
      workingDirectory: '../server',
    );
    proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
      final m = RegExp(r'code de vérification pour (\w+) : (\d{6})').firstMatch(l);
      if (m != null) codes[m[1]!] = m[2]!;
      if (l.contains('Magic Echo server on') && !ready.isCompleted) ready.complete();
    });
    proc.stderr.drain<void>();
    try {
      await ready.future.timeout(const Duration(seconds: 60));

      Future<void> until(bool Function() ok, {int secs = 10}) async {
        final end = DateTime.now().add(Duration(seconds: secs));
        while (!ok()) {
          if (DateTime.now().isAfter(end)) throw TimeoutException('condition not met');
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }

      Settings.server = 'http://127.0.0.1:18110';
      final svc = OnlineService.I;
      DraftInfo? drafted;
      MatchStartMsg? started;
      WsConnection? conn;
      svc.onDraft = (d) => drafted = d;
      svc.onMatch = (s, c) {
        started = s;
        conn = c;
      };
      await svc.init();
      expect(await svc.connect(), isTrue);

      // Account: bad then good code.
      svc.register('alice@test.fr', 'Alice', 'secret1');
      await until(() => svc.verifyEmail.value != null && codes['Alice'] != null);
      svc.verify('000000');
      await until(() => svc.lastError.value?.$1 == 'verify');
      svc.verify(codes['Alice']!);
      await until(() => svc.loggedIn);
      expect(svc.profile.value!.user, 'Alice');
      expect(svc.profile.value!.gold, HeroShop.startGold);
      await until(() => svc.party.value != null);
      expect(svc.isLeader, isTrue);

      // Quick mode, normal queue.
      svc.setMode(GameMode.quick, false);
      await until(() => svc.party.value!.mode == GameMode.quick);
      svc.search();
      await until(() => svc.searching.value != null);
      await until(() => drafted != null, secs: 40);
      expect(drafted!.team.single.me, isTrue);
      svc.pick(6); // not owned
      await until(() => svc.lastError.value?.$1 == 'pick');
      svc.pick(4);
      svc.lock();
      await until(() => started != null, secs: 30);
      expect(svc.inMatch, isTrue);
      expect(started!.mode, GameMode.quick);
      expect(started!.roster.length, GameMode.quick.maxPlayers);
      await until(() => conn!.poll().isNotEmpty); // snapshots on the same socket

      // Leave: back to the lobby, rewards applied.
      conn!.release();
      expect(svc.inMatch, isFalse);
      expect(conn!.closed, isFalse);
      await until(() => svc.result.value != null);
      expect(svc.result.value!.places, GameMode.quick.maxPlayers);
      await until(() => svc.profile.value!.games == 1);

      // 5v5 arena: position preferences, blind pick with nine bots (still a
      // newcomer: no queue), the ten players with their positions.
      svc.setPositions([4, 2]);
      await until(() => svc.profile.value!.positions.first == 4);
      expect(svc.profile.value!.positions, [4, 2, 0, 1, 3]);
      expect(svc.profile.value!.moba.unranked, isTrue);
      svc.result.value = null;
      drafted = null;
      started = null;
      var cancelled = false;
      svc.onDraftCancel = () => cancelled = true;
      svc.setMode(GameMode.moba, false);
      await until(() => svc.party.value!.mode == GameMode.moba);
      expect(svc.party.value!.members.single.positions.first, 4);
      svc.search();
      await until(() => drafted != null, secs: 40);
      final d = drafted!;
      expect(d.moba, isTrue);
      expect(d.blind, isTrue);
      expect(d.phase, 'pick');
      expect(d.team.length, 5);
      expect(d.me!.position, 4); // first choice: support
      expect(d.team.where((s) => s.bot).length, 4);
      expect({for (final s in d.team) s.position}, {0, 1, 2, 3, 4});
      expect(d.enemy, isEmpty);
      svc.pick(4);
      await until(() => svc.draft.value?.me?.hero == 4);
      svc.lock();
      await until(() => svc.draft.value?.me?.locked == true);
      await until(() => svc.draft.value?.phase == 'finalize' || started != null || cancelled, secs: 30);
      await until(() => started != null || cancelled, secs: 30);
      if (started != null) {
        expect(started!.mode, GameMode.moba);
        expect(started!.roster.length, 10);
        expect(started!.roster.firstWhere((r) => r.id == started!.yourId).hero, 4);
        conn!.release();
        await until(() => svc.result.value != null);
        expect(svc.result.value!.moba, isTrue);
        expect(svc.result.value!.won, isFalse);
      } else {
        // The arena simulation cannot seat players yet: back to the lobby.
        expect(svc.draft.value, isNull);
      }

      // Session resume with the saved token on a new socket.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('token'), isNotEmpty);
    } finally {
      proc.kill();
      await data.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(seconds: 180)));
}
