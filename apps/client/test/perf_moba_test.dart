// 5v5 frame cost benchmark (CPU record + software raster) at a few moments of
// a bot-driven match, with ablations per drawing function.
// PERF_OUT=/some/dir flutter test test/perf_moba_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/match_controller.dart';
import 'package:magic_echo/game/world_renderer.dart';
import 'package:magic_echo/net/connection.dart';
import 'package:magic_echo/ui/controls.dart';
import 'package:magic_echo/ui/hud.dart';

import 'perf_bench_test.dart' show ProbeCanvas;

double _avg(List<int> v) => v.reduce((a, b) => a + b) / v.length / 1000;

void main() {
  final out = Platform.environment['PERF_OUT'];
  final shots = (Platform.environment['PERF_AT'] ?? '60,420,900').split(',').map(double.parse).toList();
  TestWidgetsFlutterBinding.ensureInitialized();
  test('5v5 frame cost', () async {
    if (out == null) return;
    final log = StringBuffer();
    void say(String s) {
      log.writeln(s);
      // ignore: avoid_print
      print(s);
    }

    final c = MatchController.offline(seed: 11, mode: GameMode.moba, name: 'Toi', hero: 7);
    final host = (c.connection as LocalConnection).host;
    final w = host.room.world;
    c.autopilot = BotBrain(c.myId, 5, skill: 0.9);
    final sw = Stopwatch()..start();
    final r = WorldRenderer(c);
    say('renderer setup: ${sw.elapsedMilliseconds} ms');
    const logical = Size(844, 390);
    final hud = debugHudPainter(c);
    final ctl = debugControlsPainter(c, logical);
    var next = 0;
    final totRec = <int>[], totRas = <int>[];
    for (var f = 0; next < shots.length && f < 30 * 60 * 30; f++) {
      c.update(1 / 30);
      r.update(1 / 30);
      if (w.time < shots[next]) continue;
      next++;
      final rec = <int>[], ras = <int>[];
      for (var k = 0; k < 40; k++) {
        c.update(1 / 60);
        r.update(1 / 60);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..scale(2);
        sw
          ..reset()
          ..start();
        r.render(canvas, logical);
        hud.paint(canvas, logical);
        ctl.paint(canvas, logical);
        rec.add(sw.elapsedMicroseconds);
        final pic = recorder.endRecording();
        if (k % 8 == 0) {
          sw
            ..reset()
            ..start();
          final img = await pic.toImage(logical.width.toInt() * 2, logical.height.toInt() * 2);
          ras.add(sw.elapsedMicroseconds);
          img.dispose();
        }
        pic.dispose();
      }
      totRec.addAll(rec.skip(5));
      totRas.addAll(ras.skip(1));
      final me = w.byId(c.myId)!;
      say('t=${w.time.round()} at ${me.x.round()},${me.y.round()}: record ${_avg(rec.skip(5).toList()).toStringAsFixed(2)} ms, '
          'raster(2x) ${_avg(ras.skip(1).toList()).toStringAsFixed(2)} ms');
      // per-call counts and ablations on this frame
      final rec2 = ui.PictureRecorder();
      final pc = ProbeCanvas(Canvas(rec2)..scale(2), attribute: true);
      r.render(pc, logical);
      rec2.endRecording().dispose();
      say('  per frame: ${pc.total} draws, ${pc.pathTotal} paths, ${pc.shaderTotal} shaders, ${pc.layerTotal} layers');
      Future<double> rasterOf(String? drop) async {
        var best = 1e9;
        for (var k = 0; k < 3; k++) {
          final rec3 = ui.PictureRecorder();
          final pc3 = ProbeCanvas(Canvas(rec3)..scale(2), drop: drop);
          r.render(pc3, logical);
          hud.paint(pc3, logical);
          final pic3 = rec3.endRecording();
          sw
            ..reset()
            ..start();
          final img3 = await pic3.toImage(logical.width.toInt() * 2, logical.height.toInt() * 2);
          final t = sw.elapsedMicroseconds / 1000;
          if (t < best) best = t;
          img3.dispose();
          pic3.dispose();
        }
        return best;
      }

      final base = await rasterOf(null);
      final parts = <String>[];
      for (final d in [
        'RiftArt.drawGround',
        'RiftArt.drawWalls',
        'EnvArt.drawGround',
        'EnvArt.drawDecor',
        'MobaArt.',
        'WorldRenderer._drawFog',
        'WorldRenderer._drawHero',
        'Fx.glow',
        '_HudPainter',
      ]) {
        final t = await rasterOf(d);
        parts.add('${d.replaceAll('WorldRenderer.', '')} ${(base - t).toStringAsFixed(1)}');
      }
      say('  raster ablations (ms of ${base.toStringAsFixed(1)}): ${parts.join(', ')}');
    }
    say('ALL: record ${_avg(totRec).toStringAsFixed(2)} ms, raster(2x) ${_avg(totRas).toStringAsFixed(2)} ms');
    File('$out/perf_moba.txt').writeAsStringSync(log.toString());
  }, timeout: const Timeout(Duration(minutes: 20)));
}
