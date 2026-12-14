import 'dart:io';

import 'package:magic_echo_server/server.dart';

/// Usage: dart run bin/server.dart [--port=8080] [--web=../client/build/web]
///        [--latency=100]
Future<void> main(List<String> args) async {
  String? arg(String name) {
    for (final a in args) {
      if (a.startsWith('--$name=')) return a.substring(name.length + 3);
    }
    return null;
  }

  final port = int.tryParse(arg('port') ?? Platform.environment['PORT'] ?? '') ?? 8080;
  var web = arg('web') ?? Platform.environment['WEB_DIR'];
  if (web == null) {
    final guess = Directory('${File.fromUri(Platform.script).parent.parent.path}/../client/build/web');
    if (guess.existsSync()) web = guess.absolute.path;
  }
  final latency = int.tryParse(arg('latency') ?? '') ?? 0;
  final data = arg('data') ?? Platform.environment['MAGICECHO_DATA'] ??
      '${File.fromUri(Platform.script).parent.parent.path}/data';
  await GameServer(ServerConfig(port: port, webDir: web, latencyMs: latency, dataDir: data)).start();
}
