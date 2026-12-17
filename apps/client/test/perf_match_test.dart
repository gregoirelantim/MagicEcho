// Whole-match scan: a full squads (or duos / solo) match at 60 fps with the
// local hero driven by a bot and kept inside the fights. Per-frame Dart time
// and draw statistics, bucketed per minute of match and per number of heroes
// on screen, plus the sizes of the renderer / VFX lists and caches, the time
// per section of the world render and the draws attributed to their section.
//
// PERF_OUT=/some/dir [PERF_MODE=squads] [PERF_HERO=5] [PERF_MINUTES=11]
//   [PERF_SEED=21] [PERF_TAG=before] flutter test test/perf_match_test.dart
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
import 'package:magic_echo/ui/text_cache.dart';

import 'perf_bench_test.dart' show ProbeCanvas;

class _Bucket {
  int n = 0;
  int upd = 0, rec = 0, ui2 = 0;
  final List<int> all = [];
  int draws = 0, paths = 0, images = 0, shaders = 0, saves = 0, layers = 0, blurs = 0, clips = 0, texts = 0;
  int heroes = 0, particles = 0, effects = 0, shots = 0, areas = 0;
  int rasterUs = 0, rasterN = 0;
  final List<int> sections = List.filled(16, 0);
  int attrN = 0;
  final Map<String, int> drawsBy = {}, pathsBy = {}, shadersBy = {}, imagesBy = {};
  final Map<String, int> shadersIn = {}, pathsIn = {}, drawsIn = {};

  String line(String label) {
    if (n == 0) return '${label.padRight(9)} -';
    final s = [...all]..sort();
    double q(double p) => s[((s.length - 1) * p).round()] / 1000;
    String f(int v, [int w = 6]) => (v / n).toStringAsFixed(v / n >= 100 ? 0 : 1).padLeft(w);
    String ms(int v) => (v / n / 1000).toStringAsFixed(2).padLeft(5);
    return '${label.padRight(9)}${n.toString().padLeft(6)} ${ms(upd)} ${ms(rec)} ${ms(ui2)} '
        '${q(0.5).toStringAsFixed(2).padLeft(5)} ${q(0.95).toStringAsFixed(2).padLeft(5)} ${q(0.99).toStringAsFixed(2).padLeft(5)} '
        '${f(draws)} ${f(paths)} ${f(images)} ${f(shaders)} ${f(saves)} ${f(clips, 5)} ${f(layers, 5)} ${f(blurs, 5)} '
        '${f(heroes, 5)} ${f(particles)} ${f(effects, 5)} ${f(shots, 5)} ${f(areas, 5)} '
        '${rasterN == 0 ? '    -' : (rasterUs / rasterN / 1000).toStringAsFixed(1).padLeft(5)}';
  }

  static const header =
      'bucket   frames   upd   rec  hud+c  p50   p95   p99  draws  paths images shader  saves clips layer  blur heroes partic   eff shots areas raster';
}

void main() {
  final out = Platform.environment['PERF_OUT'];
  final mode = GameMode.values.byName(Platform.environment['PERF_MODE'] ?? 'squads');
  final hero = int.parse(Platform.environment['PERF_HERO'] ?? '5');
  final minutes = double.parse(Platform.environment['PERF_MINUTES'] ?? '11');
  final seed = int.parse(Platform.environment['PERF_SEED'] ?? '21');
  final tag = Platform.environment['PERF_TAG'] ?? 'run';
  // PERF_SKIP=render|raster: memory experiments (no world render / no software raster).
  final skip = Platform.environment['PERF_SKIP'] ?? '';
  // PERF_SNAP_T=52: the saved frame is the busiest of that second of match (else of the whole match).
  final snapT = int.parse(Platform.environment['PERF_SNAP_T'] ?? '-1');
  TestWidgetsFlutterBinding.ensureInitialized();
  test('whole match scan (${mode.name}, hero $hero)', () async {
    if (out == null) return;
    final log = StringBuffer();
    void say(String s) {
      log.writeln(s);
      // ignore: avoid_print
      print(s);
    }

    final c = MatchController.offline(seed: seed, mode: mode, name: 'Test', hero: hero);
    final host = (c.connection as LocalConnection).host;
    final w = host.room.world;
    final me = w.byId(host.humanId)!;
    c.autopilot = BotBrain(c.myId, 5, skill: 0.9);
    final r = WorldRenderer(c);
    const logical = Size(844, 390);
    final hud = debugHudPainter(c);
    final ctl = debugControlsPainter(c, logical);

    // Moves me next to the biggest group of living heroes.
    void joinFight() {
      double bx = me.x, by = me.y;
      var best = -1;
      for (final p in w.players) {
        if (!p.alive || p == me) continue;
        var n = 0;
        var foes = false;
        for (final o in w.players) {
          if (o.alive && o != me && dist2(o.x, o.y, p.x, p.y) < 700 * 700) {
            n++;
            if (o.team != p.team) foes = true;
          }
        }
        if (foes) n += 3;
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

    final byMinute = <int, _Bucket>{};
    final byHeroes = <int, _Bucket>{};
    final sizesAt = <int, Map<String, int>>{};
    final aliveAt = <int, int>{};
    final frameRe = RegExp(r'#\d+\s+(\S+) \(package:magic_echo/');
    final sw = Stopwatch();
    final rss0 = ProcessInfo.currentRss;
    var worst = 0;
    ui.Picture? worstPic;
    var worstInfo = '';
    WorldRenderer.debugProfile = true;
    final bakes = <String, int>{};
    BakedText.debugOnBake = (t) {
      final st = StackTrace.current.toString().split('\n');
      var who = '?';
      for (final l in st) {
        final m = frameRe.firstMatch(l);
        if (m == null) continue;
        final fn = m.group(1)!;
        if (fn.startsWith('BakedText') || fn.startsWith('TextCache') || fn.contains('<anonymous')) continue;
        who = fn;
        break;
      }
      final k = '${t.replaceAll(RegExp('[0-9]'), '#')}  <  $who';
      bakes[k] = (bakes[k] ?? 0) + 1;
    };
    final sec = WorldRenderer.debugSectionUs;
    final totalFrames = (minutes * 60 * 60).round();
    for (var f = 0; f < totalFrames; f++) {
      if (f % 240 == 0) {
        var foes = 0;
        for (final p in w.players) {
          if (p != me && p.alive && p.team != me.team && dist2(p.x, p.y, me.x, me.y) < 650 * 650) foes++;
        }
        if (foes == 0 && me.alive) joinFight();
      }
      // The camera hero stays alive: the scan follows fights to the end.
      if (me.alive && me.hp < me.maxHp * 0.35) me.hp = me.maxHp * 0.8;
      sw
        ..reset()
        ..start();
      c.update(1 / 60);
      r.update(1 / 60);
      final tu = sw.elapsedMicroseconds;
      final attr = f % 97 == 0 && f > 600;
      final recorder = ui.PictureRecorder();
      final pc = ProbeCanvas(Canvas(recorder), attribute: attr);
      Map<String, int>? dBy, pBy, sBy;
      if (attr) {
        dBy = {};
        pBy = {};
        sBy = {};
        pc.onDraw = (kind, paint) {
          final st = StackTrace.current.toString().split('\n');
          String? prev;
          var root = 'ui';
          for (final l in st) {
            final m = frameRe.firstMatch(l);
            if (m == null) continue;
            final fn = m.group(1)!;
            if (fn.startsWith('ProbeCanvas')) continue;
            if (fn.startsWith('WorldRenderer.render')) {
              root = prev ?? 'render';
              break;
            }
            prev = fn;
          }
          dBy![root] = (dBy[root] ?? 0) + 1;
          if (kind == 'path') pBy![root] = (pBy[root] ?? 0) + 1;
          if (paint?.shader != null) sBy![root] = (sBy[root] ?? 0) + 1;
        };
      }
      for (var i = 0; i < sec.length; i++) {
        sec[i] = 0;
      }
      sw
        ..reset()
        ..start();
      if (skip != 'render') r.render(pc, logical);
      final tr = sw.elapsedMicroseconds;
      final secNow = [...sec];
      sw
        ..reset()
        ..start();
      hud.paint(pc, logical);
      ctl.paint(pc, logical);
      final th = sw.elapsedMicroseconds;
      final pic = recorder.endRecording();
      final minute = (w.time / 60).floor();
      final heroesOn = r.debugHeroesDrawn;
      final sizes = r.debugSizes();
      int? rasterUs;
      if (f % 240 == 120 && skip != 'raster') {
        sw
          ..reset()
          ..start();
        final img = await pic.toImage(logical.width.toInt() * 2, logical.height.toInt() * 2);
        rasterUs = sw.elapsedMicroseconds;
        img.dispose();
      }
      if (f >= 120) {
        for (final b in [
          byMinute.putIfAbsent(minute, () => _Bucket()),
          byHeroes.putIfAbsent(heroesOn > 8 ? 8 : heroesOn, () => _Bucket())
        ]) {
          if (attr) {
            b.attrN++;
            dBy!.forEach((k, v) => b.drawsBy[k] = (b.drawsBy[k] ?? 0) + v);
            pBy!.forEach((k, v) => b.pathsBy[k] = (b.pathsBy[k] ?? 0) + v);
            sBy!.forEach((k, v) => b.shadersBy[k] = (b.shadersBy[k] ?? 0) + v);
            pc.calls.forEach((k, v) => b.drawsIn[k] = (b.drawsIn[k] ?? 0) + v);
            pc.shaders.forEach((k, v) => b.shadersIn[k] = (b.shadersIn[k] ?? 0) + v);
            pc.paths.forEach((k, v) => b.pathsIn[k] = (b.pathsIn[k] ?? 0) + v);
            continue; // attributed frames are slow: counts only
          }
          b.n++;
          b.upd += tu;
          b.rec += tr;
          b.ui2 += th;
          b.all.add(tu + tr + th);
          b.draws += pc.total;
          b.paths += pc.pathTotal;
          b.images += pc.imageTotal;
          b.shaders += pc.shaderTotal;
          b.saves += pc.saveTotal;
          b.layers += pc.layerTotal;
          b.blurs += pc.blurTotal;
          b.clips += pc.clipTotal;
          b.texts += pc.textTotal;
          b.heroes += heroesOn;
          b.particles += sizes['vfx.particles']!;
          b.effects += sizes['vfx.effects']!;
          b.shots += c.session.projectiles.length;
          b.areas += c.session.display?.areas.length ?? 0;
          for (var i = 0; i < secNow.length; i++) {
            b.sections[i] += secNow[i];
          }
          if (rasterUs != null) {
            b.rasterUs += rasterUs;
            b.rasterN++;
          }
        }
      }
      if (f % 1800 == 1799) say('rss t=${w.time.toStringAsFixed(0)}s ${(ProcessInfo.currentRss - rss0) ~/ (1 << 20)} MB');
      if (f % 3600 == 3599) {
        sizesAt[minute] = sizes..['rssMB'] = (ProcessInfo.currentRss - rss0) ~/ (1 << 20);
        aliveAt[minute] = w.players.where((p) => p.alive).length;
      }
      if (!attr && f >= 120 && (snapT < 0 ? pc.total > worst : (w.time.floor() == snapT && pc.total > worst))) {
        worst = pc.total;
        worstPic?.dispose();
        worstPic = pic;
        worstInfo = 't=${w.time.toStringAsFixed(0)}s heroes $heroesOn draws ${pc.total}';
      } else {
        pic.dispose();
      }
      if (w.ended && f % 600 == 0) say('match ended at t=${w.time.toStringAsFixed(0)}s (frame $f)');
    }
    WorldRenderer.debugProfile = false;

    say('== $tag: ${mode.name}, hero $hero (${Heroes.all[hero].name}), seed $seed, $totalFrames frames, t=${w.time.toStringAsFixed(0)}s, ended=${w.ended}');
    say('times in ms (JIT, desktop CPU); raster = software raster of 1 frame in 240 at 2x');
    say('\nPER MINUTE OF MATCH\n${_Bucket.header}');
    for (final k in byMinute.keys.toList()..sort()) {
      say(byMinute[k]!.line('min $k'));
    }
    say('\nPER HEROES ON SCREEN\n${_Bucket.header}');
    for (final k in byHeroes.keys.toList()..sort()) {
      say(byHeroes[k]!.line(k == 8 ? '8+ heroes' : '$k heroes'));
    }
    say('\nALIVE PLAYERS at the end of each minute: ${(aliveAt.keys.toList()..sort()).map((k) => '$k:${aliveAt[k]}').join('  ')}');
    say('\nSIZES at the end of each minute');
    final keys = sizesAt.values.expand((m) => m.keys).toSet().toList();
    final mins = sizesAt.keys.toList()..sort();
    for (final k in keys) {
      say('${k.padRight(16)} ${mins.map((m) => (sizesAt[m]![k] ?? 0).toString().padLeft(5)).join()}');
    }
    String secs(_Bucket b) => [
          for (var i = 0; i < 16; i++)
            if (b.n > 0) '${WorldRenderer.debugSections[i]} ${(b.sections[i] / b.n / 1000).toStringAsFixed(2)}'
        ].join(' | ');
    say('\nRENDER SECTIONS (ms per frame)');
    for (final k in byHeroes.keys.toList()..sort()) {
      say('$k heroes: ${secs(byHeroes[k]!)}');
    }
    String top(Map<String, int> m, int n, [int k = 14]) {
      if (n == 0) return '  -';
      final e = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return e.take(k).map((x) => '  ${(x.value / n).toStringAsFixed(1).padLeft(7)}  ${x.key}').join('\n');
    }

    final few = _Bucket(), many = _Bucket();
    for (final e in byHeroes.entries) {
      final t = e.key <= 2 ? few : (e.key >= 5 ? many : null);
      if (t == null) continue;
      t.attrN += e.value.attrN;
      for (final (src, dst) in [
        (e.value.drawsBy, t.drawsBy),
        (e.value.pathsBy, t.pathsBy),
        (e.value.shadersBy, t.shadersBy),
        (e.value.drawsIn, t.drawsIn),
        (e.value.shadersIn, t.shadersIn),
        (e.value.pathsIn, t.pathsIn),
      ]) {
        src.forEach((k, v) => dst[k] = (dst[k] ?? 0) + v);
      }
    }
    for (final (name, b) in [('0-2 HEROES', few), ('5+ HEROES', many)]) {
      say('\n== $name on screen (${b.attrN} attributed frames), per frame');
      say('DRAWS by section:\n${top(b.drawsBy, b.attrN, 22)}');
      say('PATHS by section:\n${top(b.pathsBy, b.attrN)}');
      say('SHADERS by section:\n${top(b.shadersBy, b.attrN)}');
      say('DRAWS by function:\n${top(b.drawsIn, b.attrN, 40)}');
      say('PATHS by function:\n${top(b.pathsIn, b.attrN, 25)}');
      say('SHADERS by function:\n${top(b.shadersIn, b.attrN, 30)}');
    }
    BakedText.debugOnBake = null;
    say('\nTEXT BAKES (whole match):\n${top(bakes, 1, 30)}');
    say('\nworst frame: $worstInfo');
    if (worstPic != null) {
      final img = await worstPic.toImage(logical.width.toInt() * 2, logical.height.toInt() * 2);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/match_${tag}_worst.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }
    File('$out/match_$tag.txt').writeAsStringSync(log.toString());
  }, timeout: const Timeout(Duration(minutes: 60)));
}
