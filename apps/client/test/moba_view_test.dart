// 5v5 captures: an offline match driven by bots (my hero on autopilot),
// frames saved at a few moments. MOBA_OUT=/dir flutter test test/moba_view_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/match_controller.dart';
import 'package:magic_echo/game/world_renderer.dart';
import 'package:magic_echo/net/connection.dart';
import 'package:magic_echo/ui/controls.dart';
import 'package:magic_echo/ui/hud.dart';

void main() {
  final out = Platform.environment['MOBA_OUT'];
  final shots = (Platform.environment['MOBA_AT'] ?? '75,110,400,720').split(',').map(double.parse).toList();
  final hero = int.parse(Platform.environment['MOBA_HERO'] ?? '0');
  final seed = int.parse(Platform.environment['MOBA_SEED'] ?? '11');
  TestWidgetsFlutterBinding.ensureInitialized();
  test('5v5 captures', () async {
    if (out == null) return;
    // The game's fonts (also as the default family: the test font draws
    // boxes).
    Future<ByteData> file(String f) => File('assets/fonts/$f').readAsBytes().then((b) => ByteData.sublistView(b));
    await (FontLoader('Cinzel')..addFont(file('Cinzel.ttf'))).load();
    for (final family in const ['Barlow', 'Roboto', 'FlutterTest', 'Ahem', 'sans-serif', '.SF UI Text']) {
      await (FontLoader(family)
            ..addFont(file('BarlowCondensed-Medium.ttf'))
            ..addFont(file('BarlowCondensed-SemiBold.ttf'))
            ..addFont(file('BarlowCondensed-Bold.ttf')))
          .load();
    }
    final c = MatchController.offline(seed: seed, mode: GameMode.moba, name: 'Toi', hero: hero);
    final host = (c.connection as LocalConnection).host;
    final w = host.room.world;
    c.autopilot = BotBrain(c.myId, 5, skill: 0.9);
    final r = WorldRenderer(c);
    const logical = Size(844, 390);
    final scale = double.parse(Platform.environment['MOBA_SCALE'] ?? '2');
    final hud = debugHudPainter(c);
    final ctl = debugControlsPainter(c, logical);
    var next = 0;
    for (var f = 0; next < shots.length && f < 30 * 60 * 30; f++) {
      c.update(1 / 30);
      r.update(1 / 30);
      if (w.time < shots[next]) continue;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..scale(scale);
      r.render(canvas, logical);
      hud.paint(canvas, logical);
      ctl.paint(canvas, logical);
      final img = await rec.endRecording().toImage((logical.width * scale).toInt(), (logical.height * scale).toInt());
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/moba_h${hero}_${shots[next].round()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      final me = w.byId(c.myId)!;
      // ignore: avoid_print
      print('t=${w.time.round()} me L${me.level} cs ${me.cs} pos ${me.position} at ${me.x.round()},${me.y.round()} snap ${c.session.latest?.units.length} units');
      next++;
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
