import 'dart:io';

import 'package:magic_echo_server/server.dart';

/// Usage: dart run bin/server.dart [--port=8080] [--web=../client/build/web]
///        [--latency=100] [--skip-verify] [--legacy=8081 | --legacy=10:8081,11:8082]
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
  // Accounts live in apps/server/data (git-ignored) unless told otherwise.
  // (Platform.script points into .dart_tool under `dart run`, so use the
  // package folder found from the working directory.)
  final here = Directory.current.path;
  final pkg = File('$here/pubspec.yaml').existsSync() ? here : '$here/apps/server';
  final data = arg('data') ?? Platform.environment['MAGICECHO_DATA'] ?? '$pkg/data';
  // MAGICECHO_SKIP_VERIFY=1 (or --skip-verify): no email code at sign-up.
  final skipVerify = args.contains('--skip-verify') || Platform.environment['MAGICECHO_SKIP_VERIFY'] == '1';
  await GameServer(
          ServerConfig(
              port: port,
              webDir: web,
              latencyMs: latency,
              dataDir: data,
              skipVerify: skipVerify,
              // --legacy=8081: older app versions are piped to that server;
              // --legacy=10:8081,11:8082: one server per older protocol.
              legacyPort: int.tryParse(arg('legacy') ?? '') ?? 0,
              legacyPorts: {
                for (final part in (arg('legacy') ?? '').split(','))
                  if (part.contains(':')) int.parse(part.split(':')[0]): int.parse(part.split(':')[1]),
              }))
      .start();
}
