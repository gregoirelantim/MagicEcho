// Long scan of played matches (the local hero is driven by a bot): per-frame
// Dart time and draw statistics over thousands of frames, with every blur
// and saveLayer attributed to its caller.
// PERF_OUT=/some/dir [PERF_HEROES=5,0] flutter test test/perf_scan_test.dart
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

String _st(List<int> v, [double div = 1]) {
  final s = [...v]..sort();
  double q(double p) => s[((s.length - 1) * p).round()] / div;
  final avg = v.reduce((a, b) => a + b) / v.length / div;
  String f(double x) => div == 1 ? x.toStringAsFixed(0) : x.toStringAsFixed(2);
  return 'avg ${div == 1 ? avg.toStringAsFixed(1) : avg.toStringAsFixed(2)}  p50 ${f(q(0.5))}  p95 ${f(q(0.95))}  p99 ${f(q(0.99))}  max ${f(q(1))}';
}

void main() {
  final out = Platform.environment['PERF_OUT'];
  final heroes = (Platform.environment['PERF_HEROES'] ?? '5,0,3,10').split(',').map(int.parse).toList();
  final frames = int.parse(Platform.environment['PERF_FRAMES'] ?? '3000');
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final hero in heroes) {
    test('scan of a played match (hero $hero)', () async {
      if (out == null) return;
      final log = StringBuffer();
      void say(String s) {
        log.writeln(s);
        // ignore: avoid_print
        print(s);
      }

      final c = MatchController.offline(seed: 11 + hero, mode: GameMode.solo, name: 'Test', hero: hero);
      final host = (c.connection as LocalConnection).host;
      final w = host.room.world;
      final me = w.byId(host.humanId)!;
      c.autopilot = BotBrain(c.myId, 5, skill: 0.9);
      final r = WorldRenderer(c);
      const logical = Size(844, 390);
      final hud = debugHudPainter(c);
      final ctl = debugControlsPainter(c, logical);
      for (var i = 0; i < 30 * 150; i++) {
        c.update(1 / 30);
        if (i % 2 == 0) r.update(1 / 15);
      }
      void joinFight() {
        double bx = me.x, by = me.y;
        var best = -1;
        for (final p in w.players) {
          if (!p.alive || p == me) continue;
          var n = 0;
          for (final o in w.players) {
            if (o.alive && o != me && dist2(o.x, o.y, p.x, p.y) < 700 * 700) n++;
          }
          if (n > best) {
            best = n;
            bx = p.x;
            by = p.y;
          }
        }
        final (px, py) = w.map.pushOut(bx + 160, by, me.radius);
        me
          ..x = px
          ..y = py;
      }

      final upd = <int>[], rec = <int>[], hudT = <int>[], ctlT = <int>[], all = <int>[];
      final draws = <int>[], paths = <int>[], blurs = <int>[], layers = <int>[], texts = <int>[], clips = <int>[];
      final images = <int>[], shaders = <int>[], saves = <int>[];
      final blurBy = <String, int>{}, layerBy = <String, int>{};
      final sw = Stopwatch();
      var worst = 0;
      ui.Picture? worstPic;
      for (var f = 0; f < frames; f++) {
        if (f % 300 == 0) {
          var near = false;
          for (final p in w.players) {
            if (p != me && p.alive && dist2(p.x, p.y, me.x, me.y) < 600 * 600) near = true;
          }
          if (!near || !me.alive) joinFight();
        }
        sw
          ..reset()
          ..start();
        c.update(1 / 60);
        r.update(1 / 60);
        final tu = sw.elapsedMicroseconds;
        final recorder = ui.PictureRecorder();
        final pc = ProbeCanvas(Canvas(recorder), attributeHeavy: true);
        sw
          ..reset()
          ..start();
        r.render(pc, logical);
        final tr = sw.elapsedMicroseconds;
        sw
          ..reset()
          ..start();
        hud.paint(pc, logical);
        final th = sw.elapsedMicroseconds;
        sw
          ..reset()
          ..start();
        ctl.paint(pc, logical);
        final tc = sw.elapsedMicroseconds;
        final pic = recorder.endRecording();
        if (f >= 60) {
          upd.add(tu);
          rec.add(tr);
          hudT.add(th);
          ctlT.add(tc);
          all.add(tu + tr + th + tc);
          draws.add(pc.total);
          paths.add(pc.pathTotal);
          blurs.add(pc.blurTotal);
          layers.add(pc.layerTotal);
          texts.add(pc.textTotal);
          clips.add(pc.clipTotal);
          images.add(pc.imageTotal);
          shaders.add(pc.shaderTotal);
          saves.add(pc.saveTotal);
          pc.blurs.forEach((k, v) => blurBy[k] = (blurBy[k] ?? 0) + v);
          pc.layers.forEach((k, v) => layerBy[k] = (layerBy[k] ?? 0) + v);
        }
        if (f >= 60 && pc.total > worst) {
          worst = pc.total;
          worstPic?.dispose();
          worstPic = pic;
        } else {
          pic.dispose();
        }
      }
      String top(Map<String, int> m) {
        final e = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        return e.take(30).map((x) => '  ${(x.value / all.length).toStringAsFixed(3).padLeft(8)} /frame  ${x.key}').join('\n');
      }

      say('== hero $hero (${Heroes.all[hero].name}), ${all.length} frames, t=${w.time.toStringAsFixed(0)}s');
      say('dart total (ms):   ${_st(all, 1000)}');
      say('  update:          ${_st(upd, 1000)}');
      say('  record world:    ${_st(rec, 1000)}');
      say('  record HUD:      ${_st(hudT, 1000)}');
      say('  record controls: ${_st(ctlT, 1000)}');
      say('draws:      ${_st(draws)}');
      say('paths:      ${_st(paths)}');
      say('images:     ${_st(images)}');
      say('shaders:    ${_st(shaders)}');
      say('texts:      ${_st(texts)}');
      say('saves:      ${_st(saves)}');
      say('clips:      ${_st(clips)}');
      say('blurs:      ${_st(blurs)}');
      say('saveLayers: ${_st(layers)}');
      say('BLURS by caller:\n${top(blurBy)}');
      say('SAVELAYERS by caller:\n${top(layerBy)}');
      if (worstPic != null) {
        final img = await worstPic.toImage(logical.width.toInt() * 2, logical.height.toInt() * 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/scan_worst_$hero.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      }
      File('$out/scan_$hero.txt').writeAsStringSync(log.toString());
    }, timeout: const Timeout(Duration(minutes: 15)));
  }
}
