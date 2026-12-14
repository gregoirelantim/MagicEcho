// Multiplayer probe: N real WebSocket clients join the server, play for a
// while and report what each one sees.
//   dart run tool/probe.dart [url] [mode] [players] [party] [seconds]
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:game_core/game_core.dart';

class Probe {
  final String name;
  final int hero;
  late final WebSocket ws;
  ClientSession? session;
  QueueMsg? lastQueue;
  int snapshots = 0;
  int bytes = 0;
  final Set<int> seenPlayers = {};
  MatchEndMsg? end;
  int _seq = 0;
  final rng = math.Random();
  double angle = 0;

  Probe(this.name, this.hero);

  Future<void> connect(String url, GameMode mode, String party) async {
    ws = await WebSocket.connect(url);
    ws.listen((dynamic d) {
      final m = d is Uint8List ? d : Uint8List.fromList(d as List<int>);
      bytes += m.length;
      switch (Msg.typeOf(m)) {
        case Msg.queue:
          lastQueue = QueueMsg.decode(m);
        case Msg.matchStart:
          session = ClientSession(MatchStartMsg.decode(m));
        case Msg.snapshot:
          final s = session;
          if (s == null) return;
          s.onSnapshotBytes(m);
          snapshots++;
          for (final v in s.latest!.players) {
            seenPlayers.add(v.id);
          }
        case Msg.matchEnd:
          end = MatchEndMsg.decode(m);
        case Msg.error:
          print('$name: ERROR ${ErrorMsg.decode(m).message}');
      }
    });
    ws.add(HelloMsg(name, hero, mode, party: party).encode());
  }

  void sendInput() {
    final s = session;
    if (s == null || !s.started) return;
    angle += (rng.nextDouble() - 0.5) * 0.6;
    final inp = PlayerInput(
      seq: ++_seq,
      moveX: math.cos(angle),
      moveY: math.sin(angle),
      cast: rng.nextDouble() < 0.1 ? 0 : -1,
      aimX: math.cos(angle),
      aimY: math.sin(angle),
    );
    ws.add(InputCodec.encode(inp));
  }
}

Future<void> main(List<String> args) async {
  final url = args.isNotEmpty ? args[0] : 'ws://localhost:8080/ws';
  final mode = GameMode.values.firstWhere((m) => m.name == (args.length > 1 ? args[1] : 'duos'));
  final n = args.length > 2 ? int.parse(args[2]) : 2;
  final party = args.length > 3 ? args[3] : '';
  final secs = args.length > 4 ? int.parse(args[4]) : 15;
  final noStart = args.length > 5 && args[5] == 'nostart';
  // 'delayN': wait N seconds, then launch (lets another client join first).
  final delay = args.length > 5 && args[5].startsWith('delay') ? int.parse(args[5].substring(5)) : 0;
  const names = ['Léa', 'Malik', 'Inès', 'Tom', 'Sacha', 'Yanis', 'Jade'];

  final probes = [
    for (var i = 0; i < n; i++)
      Probe(noStart || delay > 0 ? names[i % names.length] : 'Joueur${i + 1}', (i * 3 + 1) % Heroes.all.length)
  ];
  for (final p in probes) {
    await p.connect(url, mode, party);
  }
  await Future<void>.delayed(const Duration(seconds: 1));
  final q = probes.first.lastQueue;
  print('queue: ${q?.humans}/${q?.needed} party="${q?.party}" '
      'secondsLeft=${q?.secondsLeft.toStringAsFixed(1)} names=${q?.names} heroes=${q?.heroes}');
  if (delay > 0) {
    // Launch as soon as one more (real) player has joined, or after [delay] s.
    for (var i = 0; i < delay * 10 && (probes.first.lastQueue?.humans ?? 0) <= n; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  if (!noStart) probes.first.ws.add(SimpleMsg.encode(Msg.startNow));
  for (var i = 0; i < 50 && probes.any((p) => p.session == null); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  final timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
    for (final p in probes) {
      p.sendInput();
    }
  });
  await Future<void>.delayed(Duration(seconds: secs));
  timer.cancel();
  for (final p in probes) {
    final s = p.session;
    if (s == null) {
      print('${p.name}: no match');
      continue;
    }
    final me = s.roster[s.myId]!;
    final mates = s.roster.values.where((e) => e.team == me.team && e.id != me.id).toList();
    final humans = s.roster.values.where((e) => !e.bot).map((e) => '${e.name}(t${e.team})').join(', ');
    final self = s.latest?.self;
    print('${p.name}: id=${s.myId} team=${me.team} hero=${Heroes.byIndex(me.hero).name} '
        'mates=[${mates.map((e) => '${e.name}${e.bot ? '·bot' : ''}').join(', ')}] '
        'humans=[$humans] snapshots=${p.snapshots} kB=${(p.bytes / 1024).toStringAsFixed(0)} '
        'pos=(${self?.x.round()},${self?.y.round()}) hp=${self?.hp.round()} '
        'sawPlayers=${p.seenPlayers.length} matchTime=${s.latest?.time.toStringAsFixed(1)}');
  }
  for (final p in probes) {
    await p.ws.close();
  }
  exit(0);
}
