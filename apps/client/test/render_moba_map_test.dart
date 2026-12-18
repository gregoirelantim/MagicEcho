// Whole 5v5 map overview (terrain, brushes, structures, fountains):
// MAP_OUT=dir flutter test test/render_moba_map_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/art/env_art.dart';
import 'package:magic_echo/game/art/rift_art.dart';

void main() {
  final out = Platform.environment['MAP_OUT'];
  test('5v5 map overview', () async {
    if (out == null) return;
    final seed = int.tryParse(Platform.environment['MAP_SEED'] ?? '') ?? 11;
    final map = MobaMapGenerator.generate(seed);
    final env = EnvArt(seed: seed);
    final rift = RiftArt(map);
    const px = 1600.0;
    final k = px / map.width;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(k);
    final view = Rect.fromLTWH(0, 0, map.width, map.height);
    rift.drawGround(c, view, 0, animated: false);
    rift.drawWalls(c, view, env, 0);
    for (final b in map.bushes) {
      env.drawBush(c, b.x, b.y, b.r, b.variant, 0);
    }
    final dot = Paint();
    for (final t in map.towers) {
      dot.color = t.team == 0 ? const Color(0xFF3A8CFF) : const Color(0xFFFF4A4A);
      c.drawCircle(Offset(t.x, t.y), t.kind == TowerKind.nexus ? 160 : 90, dot);
    }
    for (final b in map.bases) {
      dot.color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset(b.x, b.y), 120, dot);
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(px.toInt(), px.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/moba_map_$seed.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
