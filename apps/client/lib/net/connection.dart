import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:game_core/game_core.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Link between the client and a match host (local or remote).
abstract class Connection {
  void send(Uint8List data);

  /// Messages received since the last call.
  List<Uint8List> poll();

  /// Offline only: advance the host by one tick (after sending the input).
  void hostTick() {}

  bool get isLocal;
  bool get closed;
  String? get error;
  void close();

  /// Called when a match screen is done with the link. A shared online
  /// connection (account session) stays open and just leaves the match.
  void release() => close();
}

/// Offline match: the room runs in the app.
class LocalConnection extends Connection {
  final LocalHost host;
  final List<Uint8List> _inbox = [];

  LocalConnection(this.host);

  @override
  bool get isLocal => true;
  @override
  bool get closed => false;
  @override
  String? get error => null;

  @override
  void send(Uint8List data) => host.sendInput(data);

  @override
  void hostTick() => _inbox.addAll(host.step());

  @override
  List<Uint8List> poll() {
    if (_inbox.isEmpty) return const [];
    final out = List<Uint8List>.of(_inbox);
    _inbox.clear();
    return out;
  }

  @override
  void close() {}
}

/// WebSocket connection to the dedicated server.
class WsConnection extends Connection {
  final WebSocketChannel _ch;
  final List<Uint8List> _inbox = [];
  StreamSubscription<dynamic>? _sub;
  bool _closed = false;
  String? _error;
  final StreamController<void> _notify = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _json = StreamController.broadcast();

  /// Set by the online service: the socket outlives a match.
  void Function()? onRelease;

  WsConnection._(this._ch) {
    _sub = _ch.stream.listen((dynamic m) {
      if (m is String) {
        try {
          final v = jsonDecode(m);
          if (v is Map<String, dynamic>) _json.add(v);
        } catch (_) {}
        return;
      }
      if (m is Uint8List) {
        _inbox.add(m);
      } else if (m is List<int>) {
        _inbox.add(Uint8List.fromList(m));
      }
      _notify.add(null);
    }, onError: (Object e) {
      _error = 'Connexion perdue';
      _closed = true;
      _notify.add(null);
    }, onDone: () {
      _closed = true;
      _notify.add(null);
    });
  }

  static Future<WsConnection> connect(String url) async {
    final ch = WebSocketChannel.connect(Uri.parse(url));
    await ch.ready.timeout(const Duration(seconds: 8));
    return WsConnection._(ch);
  }

  /// Fires when messages arrive (used by menus outside the game loop).
  Stream<void> get onMessage => _notify.stream;

  /// Lobby / account messages (JSON text frames).
  Stream<Map<String, dynamic>> get onJson => _json.stream;

  void sendJson(Map<String, Object?> m) {
    if (_closed) return;
    try {
      _ch.sink.add(jsonEncode(m));
    } catch (_) {
      _closed = true;
    }
  }

  @override
  void release() {
    final r = onRelease;
    if (r == null) {
      close();
    } else {
      send(SimpleMsg.encode(Msg.leave));
      r();
    }
  }

  @override
  bool get isLocal => false;
  @override
  bool get closed => _closed;
  @override
  String? get error => _error;

  @override
  void send(Uint8List data) {
    if (_closed) return;
    try {
      _ch.sink.add(data);
    } catch (_) {
      _closed = true;
    }
  }

  @override
  List<Uint8List> poll() {
    if (_inbox.isEmpty) return const [];
    final out = List<Uint8List>.of(_inbox);
    _inbox.clear();
    return out;
  }

  /// Puts messages back at the front of the inbox (hand-over between
  /// screens).
  void requeue(List<Uint8List> msgs) => _inbox.insertAll(0, msgs);

  @override
  void close() {
    if (_notify.isClosed) return;
    _closed = true;
    _sub?.cancel();
    _ch.sink.close();
    _notify.add(null);
    _notify.close();
    _json.close();
  }
}

/// Builds the WebSocket URL from what the user typed (http(s) or ws(s)).
/// Cleans a server address typed by the player: scheme added, path and
/// trailing slash removed ("abc.trycloudflare.com/" -> "https://abc...").
String normalizeServer(String raw) {
  var b = raw.trim();
  if (b.isEmpty) return b;
  if (!b.contains('://')) b = 'https://$b';
  final uri = Uri.tryParse(b);
  if (uri == null || uri.host.isEmpty) return '';
  return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
}

String wsUrlFrom(String base) {
  var b = base.trim();
  if (b.isEmpty) return b;
  if (!b.contains('://')) b = 'https://$b';
  b = b.replaceFirst(RegExp(r'^http://'), 'ws://');
  b = b.replaceFirst(RegExp(r'^https://'), 'wss://');
  if (b.endsWith('/')) b = b.substring(0, b.length - 1);
  if (!b.endsWith('/ws')) b = '$b/ws';
  return b;
}
