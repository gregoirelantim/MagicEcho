import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:game_core/game_core.dart';

import 'accounts.dart';
import 'mailer.dart';
import 'oauth.dart';

part 'lobby.dart';
part 'moba_lobby.dart';

void log(String m) {
  final t = DateTime.now().toIso8601String().substring(11, 19);
  stdout.writeln('[$t] $m');
}

class ServerConfig {
  final int port;
  final String? webDir;

  /// Artificial one-way latency in ms (testing).
  final int latencyMs;

  /// Where accounts are saved.
  final String dataDir;

  /// Accounts are usable right away, without the email code (private betas
  /// without an SMTP account).
  final bool skipVerify;

  /// Older app versions are proxied to a server on this local port (0: off).
  final int legacyPort;

  /// Older protocol version -> local port of a server speaking it (falls back
  /// to [legacyPort]).
  final Map<int, int> legacyPorts;

  const ServerConfig(
      {this.port = 8080,
      this.webDir,
      this.latencyMs = 0,
      this.dataDir = 'data',
      this.skipVerify = false,
      this.legacyPort = 0,
      this.legacyPorts = const {}});
}

enum ClientState { idle, queued, playing }

class ClientConn {
  final int id;
  final WebSocket socket;
  final GameServer server;
  String name = 'Mage';
  int hero = 0;
  GameMode mode = GameMode.solo;
  String party = '';
  ClientState state = ClientState.idle;
  MatchRoom? room;
  int playerId = -1;

  // Accounts / lobby (JSON messages).
  Account? account;
  String token = '';
  Party? lobbyParty;
  Draft? draft;

  ClientConn(this.id, this.socket, this.server);

  void sendJson(Map<String, Object?> m) {
    if (socket.readyState != WebSocket.open) return;
    try {
      socket.add(jsonEncode(m));
    } catch (_) {}
  }

  void send(Uint8List data) {
    final lat = server.config.latencyMs;
    if (lat > 0) {
      Future<void>.delayed(Duration(milliseconds: lat), () => _raw(data));
    } else {
      _raw(data);
    }
  }

  void _raw(Uint8List data) {
    if (socket.readyState != WebSocket.open) return;
    try {
      socket.add(data);
    } catch (_) {}
  }
}

/// A running match on the server.
class MatchRoom {
  final int id;
  final GameRoom room;
  final List<ClientConn> clients;
  final DateTime started = DateTime.now();
  final bool ranked;

  /// Accounts playing (results at the end).
  final List<MatchSeat> seats;

  MatchRoom(this.id, this.room, this.clients, {this.ranked = false, this.seats = const []});

  void step() {
    room.step();
    for (final c in clients) {
      if (c.room != this) continue;
      c.send(room.snapshotFor(c.playerId));
      final end = room.endFor(c.playerId);
      if (end != null) c.send(end);
    }
  }
}

class Queue {
  final GameMode mode;

  /// Group code ('' = public matchmaking).
  final String party;
  final List<ClientConn> clients = [];
  double waited = 0;
  Queue(this.mode, [this.party = '']);

  bool get private => party.isNotEmpty;
}

class GameServer {
  final ServerConfig config;
  final Map<String, Queue> _queues = {};
  late final AccountStore accounts = AccountStore(config.dataDir);
  late final Mailer mailer = Mailer.fromEnv(log);
  late final OAuthVerifier oauth = OAuthVerifier.fromEnv();

  /// Provider identities waiting for their player to choose a username.
  final Map<String, (OAuthIdentity, DateTime)> _oauthPending = {};
  final Map<String, ClientConn> _online = {};
  final Map<int, Party> _parties = {};
  final Map<String, List<Ticket>> _tickets = {};
  final List<Draft> _drafts = [];
  int _nextParty = 1;
  int _nextDraft = 1;
  double _metaTimer = 0;
  double _saveTimer = 0;

  Queue _queueOf(ClientConn c) =>
      _queues.putIfAbsent('${c.mode.index}:${c.party}', () => Queue(c.mode, c.party));
  final List<MatchRoom> _rooms = [];

  /// Running matches (tests and tools).
  List<MatchRoom> get rooms => List.unmodifiable(_rooms);
  final Set<ClientConn> _clients = {};
  int _nextClient = 1;
  int _nextRoom = 1;
  final _rng = math.Random();
  final Stopwatch _clock = Stopwatch();
  double _nextTick = 0;
  double _queueTimer = 0;

  GameServer(this.config);

  Future<void> start() async {
    final http = await HttpServer.bind(InternetAddress.anyIPv4, config.port);
    log('Magic Echo server on http://0.0.0.0:${config.port}  (ws: /ws)'
        '${config.webDir != null ? '  web: ${config.webDir}' : ''}'
        '${config.latencyMs > 0 ? '  latency: ${config.latencyMs} ms' : ''}');
    log('comptes : ${accounts.file.path}');
    if (config.legacyPort > 0) log('anciennes versions -> ws://127.0.0.1:${config.legacyPort}/ws');
    config.legacyPorts.forEach((v, port) => log('protocole $v -> ws://127.0.0.1:$port/ws'));
    log('${accounts.count} compte(s) · email ${config.skipVerify ? 'vérification désactivée (bêta)' : mailer.configured ? 'SMTP ${mailer.host}' : 'non configuré (codes dans ce journal)'}');
    _clock.start();
    Timer.periodic(const Duration(milliseconds: 4), (_) => _loop());
    await for (final req in http) {
      _handleHttp(req);
    }
  }

  // ------------------------------------------------------------------ HTTP

  Future<void> _handleHttp(HttpRequest req) async {
    try {
      final path = req.uri.path;
      if (path == '/ws') {
        if (!WebSocketTransformer.isUpgradeRequest(req)) {
          req.response
            ..statusCode = HttpStatus.badRequest
            ..close();
          return;
        }
        final ws = await WebSocketTransformer.upgrade(req);
        _onSocket(ws);
        return;
      }
      if (path == '/health') {
        req.response
          ..headers.contentType = ContentType.json
          ..write('{"ok":true,"rooms":${_rooms.length},"clients":${_clients.length}}')
          ..close();
        return;
      }
      await _serveStatic(req);
    } catch (e) {
      log('http error: $e');
      try {
        req.response
          ..statusCode = 500
          ..close();
      } catch (_) {}
    }
  }

  static const _mime = {
    'html': 'text/html; charset=utf-8',
    'js': 'application/javascript',
    'mjs': 'application/javascript',
    'json': 'application/json',
    'wasm': 'application/wasm',
    'css': 'text/css',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'svg': 'image/svg+xml',
    'ico': 'image/x-icon',
    'ttf': 'font/ttf',
    'otf': 'font/otf',
    'woff2': 'font/woff2',
    'bin': 'application/octet-stream',
    'wav': 'audio/wav',
    'mp3': 'audio/mpeg',
    'ogg': 'audio/ogg',
    'frag': 'application/octet-stream',
  };

  Future<void> _serveStatic(HttpRequest req) async {
    final root = config.webDir;
    if (root == null) {
      req.response
        ..headers.contentType = ContentType.text
        ..write('Magic Echo server. Web client not configured (--web=<dir>).')
        ..close();
      return;
    }
    var rel = Uri.decodeComponent(req.uri.path);
    if (rel.contains('..')) {
      req.response
        ..statusCode = HttpStatus.forbidden
        ..close();
      return;
    }
    if (rel == '/' || rel.isEmpty) rel = '/index.html';
    var file = File('$root$rel');
    if (!await file.exists()) file = File('$root/index.html');
    final ext = file.path.split('.').last.toLowerCase();
    final res = req.response;
    // Always revalidate so a rebuilt client reaches players immediately.
    final modified = (await file.lastModified()).toUtc();
    final since = req.headers.ifModifiedSince;
    res.headers.set('Cache-Control', 'no-cache');
    res.headers.set(HttpHeaders.lastModifiedHeader, HttpDate.format(modified));
    if (since != null && modified.difference(since).inSeconds < 1) {
      res.statusCode = HttpStatus.notModified;
      await res.close();
      return;
    }
    res.headers.set('Content-Type', _mime[ext] ?? 'application/octet-stream');
    await res.addStream(file.openRead());
    await res.close();
  }

  // ------------------------------------------------------------- WebSocket

  void _onSocket(WebSocket ws) {
    // With a legacy server, the first message decides: older app versions
    // are piped to it untouched (e.g. a build still in App Store review).
    final routed = config.legacyPort > 0 || config.legacyPorts.isNotEmpty;
    ClientConn? c = routed ? null : _newConn(ws);
    var first = c == null;
    List<dynamic>? pending; // non-null: this socket is proxied
    WebSocket? legacy;
    void done() {
      if (pending != null) {
        legacy?.close();
      } else if (c != null) {
        _onClose(c!);
      }
    }

    ws.listen((dynamic data) {
      if (first) {
        first = false;
        final port = _legacyPort(data);
        if (port > 0) {
          pending = [data];
          WebSocket.connect('ws://127.0.0.1:$port/ws').then((l) {
            legacy = l;
            for (final p in pending!) {
              l.add(p);
            }
            l.listen(ws.add, onDone: () => ws.close(), onError: (Object _) => ws.close(), cancelOnError: true);
          }, onError: (Object _) => ws.close());
          return;
        }
        c = _newConn(ws);
      }
      if (pending != null) {
        final l = legacy;
        if (l == null) {
          pending!.add(data);
        } else {
          l.add(data);
        }
        return;
      }
      _dispatch(c!, data);
    }, onDone: done, onError: (Object _) => done(), cancelOnError: true);
  }

  ClientConn _newConn(WebSocket ws) {
    final c = ClientConn(_nextClient++, ws, this);
    _clients.add(c);
    return c;
  }

  /// Port of the server for an older app version's first message (account
  /// JSON or hello), 0 = handled here.
  int _legacyPort(dynamic data) {
    int? v;
    try {
      if (data is String) {
        final j = (jsonDecode(data) as Map<String, dynamic>)['v'];
        if (j is num) v = j.toInt();
      } else if (data is List<int>) {
        final b = data is Uint8List ? data : Uint8List.fromList(data);
        if (Msg.typeOf(b) == Msg.hello) v = HelloMsg.decode(b).version;
      }
    } catch (_) {}
    if (v == null || v >= protocolVersion) return 0;
    return config.legacyPorts[v] ?? config.legacyPort;
  }

  void _dispatch(ClientConn c, dynamic data) {
    if (data is String) {
      _onJson(c, data);
    } else if (data is List<int>) {
      final bytes = data is Uint8List ? data : Uint8List.fromList(data);
      final lat = config.latencyMs;
      if (lat > 0) {
        Future<void>.delayed(Duration(milliseconds: lat), () => _onMessage(c, bytes));
      } else {
        _onMessage(c, bytes);
      }
    }
  }

  void _onMessage(ClientConn c, Uint8List m) {
    try {
      switch (Msg.typeOf(m)) {
        case Msg.hello:
          final h = HelloMsg.decode(m);
          if (h.version != protocolVersion) {
            c.send(const ErrorMsg('Version du jeu différente du serveur : mettez à jour.').encode());
            return;
          }
          c
            ..name = _cleanName(h.name)
            ..hero = h.hero.clamp(0, Heroes.all.length - 1)
            ..mode = h.mode
            ..party = _cleanParty(h.party);
          c.send(WelcomeMsg(c.id, 'Magic Echo').encode());
          _enqueue(c);
        case Msg.input:
          final room = c.room;
          if (room != null && c.state == ClientState.playing) {
            room.room.pushInput(c.playerId, InputCodec.decode(m));
          }
        case Msg.startNow:
          if (c.state == ClientState.queued) _startMatch(_queueOf(c));
        case Msg.ping:
          c.send(PingMsg.encode(Msg.pong, PingMsg.decode(m)));
        case Msg.leave:
          _leave(c);
        default:
          break;
      }
    } catch (e) {
      log('bad message from #${c.id}: $e');
    }
  }

  String _cleanParty(String p) {
    final s = p.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return s.length > 8 ? s.substring(0, 8) : s;
  }

  String _cleanName(String n) {
    final s = n.replaceAll(RegExp(r'[\x00-\x1F]'), '').trim();
    if (s.isEmpty) return 'Mage';
    return s.length > 14 ? s.substring(0, 14) : s;
  }

  void _onClose(ClientConn c) {
    _leave(c);
    _unbind(c);
    _clients.remove(c);
  }

  void _leave(ClientConn c) {
    if (c.state == ClientState.queued) {
      final q = _queueOf(c);
      q.clients.remove(c);
      _broadcastQueue(q);
      if (q.clients.isEmpty && q.private) _queues.remove('${q.mode.index}:${q.party}');
    }
    final r = c.room;
    if (r != null) {
      r.room.disconnect(c.playerId);
      log('#${c.id} ${c.name} left room ${r.id}');
    }
    c.room = null;
    c.state = ClientState.idle;
  }

  // ------------------------------------------------------------ matchmaking

  void _enqueue(ClientConn c) {
    final q = _queueOf(c);
    if (q.clients.isEmpty) q.waited = 0;
    q.clients.add(c);
    c.state = ClientState.queued;
    log('#${c.id} ${c.name} (${Heroes.byIndex(c.hero).name}) queued for ${c.mode.label}'
        '${q.private ? ' [groupe ${q.party}]' : ''} '
        '(${q.clients.length}/${c.mode.maxPlayers})');
    if (q.clients.length >= c.mode.maxPlayers) {
      _startMatch(q);
    } else {
      _broadcastQueue(q);
    }
  }

  void _broadcastQueue(Queue q) {
    final msg = QueueMsg(
      q.mode,
      q.clients.length,
      q.mode.maxPlayers,
      q.private ? -1 : math.max(0, GameConfig.queueWait - q.waited),
      [for (final c in q.clients) c.name],
      heroes: [for (final c in q.clients) c.hero],
      party: q.party,
    ).encode();
    for (final c in q.clients) {
      c.send(msg);
    }
  }

  void _startMatch(Queue q) {
    if (q.clients.isEmpty) return;
    final players = q.clients.take(q.mode.maxPlayers).toList();
    q.clients.removeRange(0, players.length);
    if (q.private && q.clients.isEmpty) _queues.remove('${q.mode.index}:${q.party}');
    q.waited = 0;
    final seed = _rng.nextInt(1 << 30);
    final room = GameRoom(seed: seed, mode: q.mode);
    for (final c in players) {
      c.playerId = room.addHuman(c.name, c.hero, clientId: c.id);
    }
    room.fillWithBots();
    final mr = MatchRoom(_nextRoom++, room, players);
    _rooms.add(mr);
    for (final c in players) {
      c
        ..room = mr
        ..state = ClientState.playing
        ..send(room.matchStartFor(c.playerId));
    }
    log('room ${mr.id} started: ${q.mode.label}, ${players.length} humans '
        '(${players.map((c) => c.name).join(', ')}), seed $seed');
    if (q.clients.isNotEmpty) _broadcastQueue(q);
  }

  // ------------------------------------------------------------------ loop

  void _loop() {
    final now = _clock.elapsedMicroseconds / 1e6;
    if (_nextTick == 0) _nextTick = now;
    var steps = 0;
    while (now >= _nextTick && steps < 5) {
      _nextTick += GameConfig.dt;
      steps++;
      _tick();
    }
    if (now - _nextTick > 0.5) _nextTick = now; // way behind: resync
  }

  void _tick() {
    for (final r in List.of(_rooms)) {
      r.step();
      _applyResults(r);
      if (r.room.finished || r.room.connectedHumans == 0) {
        _rooms.remove(r);
        _applyResults(r, closing: true);
        for (final c in r.clients) {
          if (c.room == r) {
            c.room = null;
            c.state = ClientState.idle;
          }
        }
        log('room ${r.id} closed (${r.room.world.ended ? 'finished' : 'empty'}, '
            '${DateTime.now().difference(r.started).inSeconds}s)');
      }
    }
    _metaTimer += GameConfig.dt;
    if (_metaTimer >= 1) {
      _matchmake(_metaTimer);
      _metaTimer = 0;
    }
    _updateDrafts(GameConfig.dt);
    _saveTimer += GameConfig.dt;
    if (_saveTimer >= 10) {
      _saveTimer = 0;
      accounts.flush();
    }
    _queueTimer += GameConfig.dt;
    for (final q in List.of(_queues.values)) {
      if (q.clients.isEmpty || q.private) continue;
      q.waited += GameConfig.dt;
      if (q.waited >= GameConfig.queueWait) _startMatch(q);
    }
    if (_queueTimer >= 1) {
      _queueTimer = 0;
      for (final q in _queues.values) {
        if (q.clients.isNotEmpty) _broadcastQueue(q);
      }
    }
  }
}
