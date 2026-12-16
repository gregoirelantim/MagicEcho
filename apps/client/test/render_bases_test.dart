// Dev tool: renders in-game scenes of the MOBA phase (bases, fountain bolt,
// barrier, recall column, drake pit) to PNG for visual checks.
// ART_OUT=/some/dir flutter test test/render_bases_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/match_controller.dart';
import 'package:magic_echo/game/world_renderer.dart';
import 'package:magic_echo/net/connection.dart';
import 'package:magic_echo/ui/hud.dart';

void main() {
  final out = Platform.environment['ART_OUT'];
  TestWidgetsFlutterBinding.ensureInitialized();
  test('render bases scenes', () async {
    if (out == null) return;
    final c = MatchController.offline(seed: 5, mode: GameMode.solo, name: 'Test', hero: 1);
    final host = (c.connection as LocalConnection).host;
    final w = host.room.world;
    final me = w.byId(host.humanId)!;
    for (final m in host.room.members) {
      if (m.isBot) m.idle = true;
    }
    final r = WorldRenderer(c);
    void run(double s) {
      for (var i = 0; i < (s * 30).round(); i++) {
        c.update(1 / 30);
        r.update(1 / 30);
      }
    }

    const size = Size(1280, 720);
    Future<void> shot(String name) async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      r.render(canvas, size);
      final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/bases_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    void place(Player p, double x, double y) {
      final (px, py) = w.map.pushOut(x, y, p.radius);
      p
        ..x = px
        ..y = py;
    }

    run(4); // countdown
    // 1. My base: platform, runes, fountain.
    final mine = w.map.bases[me.team];
    place(me, mine.x + 120, mine.y + 60);
    run(0.5);
    await shot('1_my_base');

    // 2. Diving an enemy base: barrier + fountain bolt.
    final enemy = w.map.bases[(me.team + 1) % w.map.bases.length];
    final toC = math.atan2(w.map.centerY - enemy.y, w.map.centerX - enemy.x);
    place(me, enemy.x + math.cos(toC) * 330, enemy.y + math.sin(toC) * 330);
    me.hp = me.maxHp;
    var bolt = false;
    for (var i = 0; i < 40 && !bolt; i++) {
      run(1 / 30);
      bolt = r.debugBaseFx > 0;
      if (me.hp < me.maxHp * 0.5) me.hp = me.maxHp;
    }
    run(0.07);
    await shot('2_enemy_base_fountain');

    // 3. Recall channel out in the jungle.
    me.hp = me.maxHp;
    final camp = w.map.camps.first;
    place(me, camp.x + 260, camp.y);
    run(0.6);
    c.input.recall = true;
    run(2.2);
    await shot('3_recall');

    // 4. Drake pit with the drake up.
    me.channel = Channel.none;
    w.epicTimers[0] = 0.2;
    place(me, w.map.centerX + 420, w.map.centerY + 120);
    run(1.2);
    await shot('4_drake_pit');

    // 5. HUD: drake bonuses held (all three tiers).
    me.drakeTier = 7;
    run(0.3);
    {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      r.render(canvas, size);
      debugHudPainter(c).paint(canvas, size);
      final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/bases_5_hud_drake.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }
  });
}
