// Frame cost benchmark (CPU record + software raster) of a busy match.
// PERF_OUT=/some/dir flutter test test/perf_bench_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/match_controller.dart';
import 'package:magic_echo/game/world_renderer.dart';
import 'package:magic_echo/net/connection.dart';
import 'package:magic_echo/ui/hud.dart';

/// Forwards to [inner]; counts calls per caller function and per kind.
class ProbeCanvas implements Canvas {
  final Canvas inner;
  final bool attribute;
  final bool stripBlur;
  final String? drop;

  /// Attribute only the rare expensive draws (blurs, saveLayers) to callers.
  final bool attributeHeavy;
  ProbeCanvas(this.inner, {this.attribute = false, this.stripBlur = false, this.drop, this.attributeHeavy = false});
  int clipTotal = 0, saveTotal = 0;

  bool _skip() {
    if (drop == null) return false;
    final st = StackTrace.current.toString();
    return st.contains(drop!);
  }

  static final Paint _none = Paint()..color = const Color(0x00000000);
  final Map<String, int> calls = {};
  final Map<String, int> blurs = {};
  final Map<String, int> layers = {};
  final Map<String, int> shaders = {};
  final Map<String, int> paths = {};
  int total = 0, blurTotal = 0, layerTotal = 0, shaderTotal = 0, imageTotal = 0, textTotal = 0, pathTotal = 0;

  static final _frame = RegExp(r'#\d+\s+(\S+) \(package:magic_echo/([^:]+)');
  String _who({bool force = false}) {
    if (!attribute && !force) return '';
    final st = StackTrace.current.toString().split('\n');
    for (final l in st) {
      final m = _frame.firstMatch(l);
      if (m == null) continue;
      final fn = m.group(1)!;
      if (fn.startsWith('ProbeCanvas')) continue;
      // inner-most app frame and its app caller
      final i = st.indexOf(l);
      for (final l2 in st.skip(i + 1)) {
        final m2 = _frame.firstMatch(l2);
        if (m2 != null) return '$fn  <  ${m2.group(1)}';
      }
      return fn;
    }
    return '?';
  }

  final Stopwatch _gap = Stopwatch()..start();
  final List<String> gaps = [];

  /// Called for every draw with its kind (draw, path) and paint.
  void Function(String kind, Paint? paint)? onDraw;

  Paint _p(Paint p, {String kind = 'draw'}) {
    if (_skip()) return _none;
    total++;
    onDraw?.call(kind, p);
    final g0 = _gap.elapsedMicroseconds;
    final w = _who();
    if (attribute && g0 > 4000) gaps.add('${(g0 / 1000).toStringAsFixed(1)}ms before $w');
    _gap
      ..reset()
      ..start();
    if (attribute) calls[w] = (calls[w] ?? 0) + 1;
    if (p.maskFilter != null) {
      blurTotal++;
      if (attribute) blurs[w] = (blurs[w] ?? 0) + 1;
      if (attributeHeavy && !attribute) {
        final w2 = _who(force: true);
        blurs[w2] = (blurs[w2] ?? 0) + 1;
      }
      if (stripBlur) {
        return Paint()
          ..color = p.color
          ..blendMode = p.blendMode
          ..style = p.style
          ..strokeWidth = p.strokeWidth
          ..strokeCap = p.strokeCap
          ..shader = p.shader;
      }
    }
    if (p.shader != null) {
      shaderTotal++;
      if (attribute) shaders[w] = (shaders[w] ?? 0) + 1;
    }
    if (kind == 'path') {
      pathTotal++;
      if (attribute) paths[w] = (paths[w] ?? 0) + 1;
    }
    return p;
  }

  void _layer() {
    layerTotal++;
    if (attribute || attributeHeavy) {
      final w = _who(force: true);
      layers[w] = (layers[w] ?? 0) + 1;
    }
  }

  @override
  void save() {
    saveTotal++;
    inner.save();
  }
  @override
  void saveLayer(Rect? bounds, Paint paint) {
    if (drop == null) _layer();
    inner.saveLayer(bounds, paint);
  }

  @override
  void restore() => inner.restore();
  @override
  void restoreToCount(int count) => inner.restoreToCount(count);
  @override
  int getSaveCount() => inner.getSaveCount();
  @override
  void translate(double dx, double dy) => inner.translate(dx, dy);
  @override
  void scale(double sx, [double? sy]) => inner.scale(sx, sy);
  @override
  void rotate(double radians) => inner.rotate(radians);
  @override
  void skew(double sx, double sy) => inner.skew(sx, sy);
  @override
  void transform(Float64List matrix4) => inner.transform(matrix4);
  @override
  Float64List getTransform() => inner.getTransform();
  @override
  void clipRect(Rect rect, {ui.ClipOp clipOp = ui.ClipOp.intersect, bool doAntiAlias = true}) {
    clipTotal++;
    inner.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias);
  }

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) {
    clipTotal++;
    inner.clipRRect(rrect, doAntiAlias: doAntiAlias);
  }

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) {
    clipTotal++;
    inner.clipPath(path, doAntiAlias: doAntiAlias);
  }

  @override
  Rect getLocalClipBounds() => inner.getLocalClipBounds();
  @override
  Rect getDestinationClipBounds() => inner.getDestinationClipBounds();
  @override
  void drawColor(Color color, BlendMode blendMode) {
    total++;
    inner.drawColor(color, blendMode);
  }

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => inner.drawLine(p1, p2, _p(paint));
  @override
  void drawPaint(Paint paint) => inner.drawPaint(_p(paint));
  @override
  void drawRect(Rect rect, Paint paint) => inner.drawRect(rect, _p(paint));
  @override
  void drawRRect(RRect rrect, Paint paint) => inner.drawRRect(rrect, _p(paint));
  @override
  void drawDRRect(RRect outer, RRect inner2, Paint paint) => inner.drawDRRect(outer, inner2, _p(paint));
  @override
  void drawOval(Rect rect, Paint paint) => inner.drawOval(rect, _p(paint));
  @override
  void drawCircle(Offset c, double radius, Paint paint) => inner.drawCircle(c, radius, _p(paint));
  @override
  void drawArc(Rect rect, double startAngle, double sweepAngle, bool useCenter, Paint paint) =>
      inner.drawArc(rect, startAngle, sweepAngle, useCenter, _p(paint));
  @override
  void drawPath(Path path, Paint paint) => inner.drawPath(path, _p(paint, kind: 'path'));
  @override
  void drawImage(ui.Image image, Offset offset, Paint paint) {
    imageTotal++;
    inner.drawImage(image, offset, _p(paint));
  }

  @override
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint paint) {
    if (_skip()) return;
    imageTotal++;
    inner.drawImageRect(image, src, dst, _p(paint));
  }

  @override
  void drawImageNine(ui.Image image, Rect center, Rect dst, Paint paint) {
    imageTotal++;
    inner.drawImageNine(image, center, dst, _p(paint));
  }

  @override
  void drawPicture(ui.Picture picture) {
    total++;
    inner.drawPicture(picture);
  }

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    if (_skip()) return;
    total++;
    textTotal++;
    if (attribute) {
      final w = _who();
      calls[w] = (calls[w] ?? 0) + 1;
    }
    inner.drawParagraph(paragraph, offset);
  }

  @override
  void drawPoints(ui.PointMode pointMode, List<Offset> points, Paint paint) =>
      inner.drawPoints(pointMode, points, _p(paint));
  @override
  void drawRawPoints(ui.PointMode pointMode, Float32List points, Paint paint) =>
      inner.drawRawPoints(pointMode, points, _p(paint));
  @override
  void drawVertices(ui.Vertices vertices, BlendMode blendMode, Paint paint) =>
      inner.drawVertices(vertices, blendMode, _p(paint));
  @override
  void drawAtlas(ui.Image atlas, List<RSTransform> transforms, List<Rect> rects, List<Color>? colors,
      BlendMode? blendMode, Rect? cullRect, Paint paint) {
    imageTotal++;
    inner.drawAtlas(atlas, transforms, rects, colors, blendMode, cullRect, _p(paint));
  }

  @override
  void drawRawAtlas(ui.Image atlas, Float32List rstTransforms, Float32List rects, Int32List? colors,
      BlendMode? blendMode, Rect? cullRect, Paint paint) {
    if (_skip()) return;
    imageTotal++;
    inner.drawRawAtlas(atlas, rstTransforms, rects, colors, blendMode, cullRect, _p(paint));
  }

  @override
  void drawShadow(Path path, Color color, double elevation, bool transparentOccluder) {
    total++;
    blurTotal++;
    inner.drawShadow(path, color, elevation, transparentOccluder);
  }
}

String _top(Map<String, int> m, [int n = 25]) {
  final e = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return e.take(n).map((x) => '  ${x.value.toString().padLeft(5)}  ${x.key}').join('\n');
}

double _pct(List<int> v, double q) {
  final s = [...v]..sort();
  return s[((s.length - 1) * q).round()] / 1000;
}

void main() {
  final out = Platform.environment['PERF_OUT'];
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final mode in [GameMode.solo, GameMode.duos]) test('frame cost of a busy match (${mode.name})', () async {
    if (out == null) return;
    final log = StringBuffer();
    void say(String s) {
      log.writeln(s);
      // ignore: avoid_print
      print(s);
    }

    final c = MatchController.offline(seed: 7, mode: mode, name: 'Test', hero: 0);
    final host = (c.connection as LocalConnection).host;
    final w = host.room.world;
    final me = w.byId(host.humanId)!;
    final ctor = Stopwatch()..start();
    final r = WorldRenderer(c);
    say('renderer setup (warm-up): ${ctor.elapsedMilliseconds} ms');
    final hud = debugHudPainter(c);
    const size = Size(1170 / 3 * 2.2, 2532 / 3 * 2.2 * 0.46); // ~ iPhone landscape in logical px x2.2
    final logical = Size(844, 390); // iPhone 15 landscape (logical points)
    say('== ${mode.name}: screen ${logical.width}x${logical.height}');
    // Fast-forward the match (bots fighting), me idle in base.
    for (var i = 0; i < 30 * 200; i++) {
      c.update(1 / 30);
      if (i % 2 == 0) r.update(1 / 15);
    }
    // Jump into the densest fight.
    double bx = me.x, by = me.y;
    var best = -1;
    for (final p in w.players) {
      if (!p.alive || p == me) continue;
      var n = 0;
      for (final o in w.players) {
        if (o.alive && dist2(o.x, o.y, p.x, p.y) < 700 * 700) n++;
      }
      if (n > best) {
        best = n;
        bx = p.x;
        by = p.y;
      }
    }
    final (px, py) = w.map.pushOut(bx + 120, by, me.radius);
    me
      ..x = px
      ..y = py;
    say('t=${w.time.toStringAsFixed(0)}s heroes near the camera: $best, monsters ${w.monsters.length}');
    for (var i = 0; i < 60; i++) {
      c.update(1 / 60);
      r.update(1 / 60);
    }

    r.render(Canvas(ui.PictureRecorder()), logical);
    say('path detail atlas: ${r.env.detailAtlasInfo}');
    final upd = <int>[], rec = <int>[], hudT = <int>[], ras = <int>[], rasNoBlur = <int>[];
    final sw = Stopwatch();
    ProbeCanvas? probe;
    final seen = <String>{};
    for (var f = 0; f < 600; f++) {
      // keep me in the fight
      sw
        ..reset()
        ..start();
      c.update(1 / 60);
      r.update(1 / 60);
      upd.add(sw.elapsedMicroseconds);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final attribute = f == 300;
      final pc = ProbeCanvas(canvas, attribute: attribute);
      sw
        ..reset()
        ..start();
      r.render(pc, logical);
      rec.add(sw.elapsedMicroseconds);
      sw
        ..reset()
        ..start();
      hud.paint(pc, logical);
      hudT.add(sw.elapsedMicroseconds);
      final pic = recorder.endRecording();
      if (f == 300) probe = pc;
      if (f >= 150 && f <= 195) {
        final fresh = pc.calls.keys.where((k) => !seen.contains(k)).toList();
        seen.addAll(pc.calls.keys);
        if (f > 150 && fresh.isNotEmpty) say('f$f new callers: ${fresh.join(' | ')}');
        if (pc.gaps.isNotEmpty) say('f$f gaps: ${pc.gaps.join(' | ')}');
      }
      if (f % 60 == 0) {
        sw
          ..reset()
          ..start();
        final img = await pic.toImage(logical.width.toInt(), logical.height.toInt());
        ras.add(sw.elapsedMicroseconds);
        img.dispose();
        if (f == 300) {
          final bytes = await (await pic.toImage(logical.width.toInt(), logical.height.toInt()))
              .toByteData(format: ui.ImageByteFormat.png);
          File('$out/perf_scene_${mode.name}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        }
        // Same frame without blur mask filters.
        final rec2 = ui.PictureRecorder();
        final pc2 = ProbeCanvas(Canvas(rec2), stripBlur: true);
        r.render(pc2, logical);
        hud.paint(pc2, logical);
        final pic2 = rec2.endRecording();
        sw
          ..reset()
          ..start();
        final img2 = await pic2.toImage(logical.width.toInt(), logical.height.toInt());
        rasNoBlur.add(sw.elapsedMicroseconds);
        img2.dispose();
        pic2.dispose();
      }
      pic.dispose();
    }
    String st(List<int> v) =>
        'avg ${(v.reduce((a, b) => a + b) / v.length / 1000).toStringAsFixed(2)} ms  p50 ${_pct(v, 0.5)}  p95 ${_pct(v, 0.95)}  max ${_pct(v, 1)}';
    final tot = [for (var i = 0; i < upd.length; i++) (i, upd[i] + rec[i] + hudT[i])]..sort((a, b) => b.$2.compareTo(a.$2));
    say('slowest frames (update/record/hud, ms): ${tot.take(8).map((e) => 'f${e.$1}:${(upd[e.$1] / 1000).toStringAsFixed(1)}/${(rec[e.$1] / 1000).toStringAsFixed(1)}/${(hudT[e.$1] / 1000).toStringAsFixed(1)}').join('  ')}');
    say('update (sim + renderer):  ${st(upd)}');
    say('record world:             ${st(rec)}');
    say('record HUD:               ${st(hudT)}');
    say('software raster (1x):     ${st(ras)}');
    say('raster without blurs:     ${st(rasNoBlur)}');
    final p = probe!;
    say('per frame: ${p.total} draws, ${p.pathTotal} paths, ${p.blurTotal} blurred, ${p.layerTotal} saveLayers, '
        '${p.shaderTotal} shaders, ${p.imageTotal} images, ${p.textTotal} texts');
    say('\nDRAWS by caller:\n${_top(p.calls, 40)}');
    say('\nBLURS by caller:\n${_top(p.blurs)}');
    say('\nSAVELAYERS by caller:\n${_top(p.layers)}');
    say('\nSHADERS by caller:\n${_top(p.shaders)}');
    say('\nPATHS by caller:\n${_top(p.paths)}');
    // Ablations: raster time of the same frame without one caller's draws.
    Future<double> rasterOf(String? drop) async {
      var best = 1e9;
      for (var k = 0; k < 3; k++) {
        final rec3 = ui.PictureRecorder();
        final pc3 = ProbeCanvas(Canvas(rec3), drop: drop);
        r.render(pc3, logical);
        hud.paint(pc3, logical);
        final pic3 = rec3.endRecording();
        sw
          ..reset()
          ..start();
        final img3 = await pic3.toImage(logical.width.toInt(), logical.height.toInt());
        final t = sw.elapsedMicroseconds / 1000;
        if (t < best) best = t;
        img3.dispose();
        pic3.dispose();
      }
      return best;
    }

    final base = await rasterOf(null);
    say('\nABLATION (software raster of one frame, ms; base ${base.toStringAsFixed(2)}):');
    for (final d in [
      'EnvArt.drawPaths',
      'EnvArt.drawGround',
      'EnvArt.drawDecor',
      'Fx.glow',
      'WorldRenderer._drawFog',
      'WorldRenderer._drawVignette',
      'WorldRenderer._drawZone',
      'BaseArt.',
      'Sprite.draw',
      'WorldRenderer._drawHero',
      'MonsterArt.',
      'EnvArt.drawCanopy',
      'EnvArt.drawBush',
      'EnvArt.drawObstacle',
      '_HudPainter',
    ]) {
      final t = await rasterOf(d);
      say('  ${(base - t).toStringAsFixed(2).padLeft(6)} ms  $d');
    }
    File('$out/perf_${mode.name}.txt').writeAsStringSync(log.toString());
    // keep the analyzer quiet about the unused helper size
    expect(size.width, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 10)));
}
