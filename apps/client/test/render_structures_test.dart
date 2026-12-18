// Dev tool: renders the 5v5 structures (turret states, rubble, nexus) to PNG
// for visual checks.
// STRUCT_OUT=/some/dir flutter test test/render_structures_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_echo/game/art/moba_art.dart';

void main() {
  final out = Platform.environment['STRUCT_OUT'];
  TestWidgetsFlutterBinding.ensureInitialized();
  test('render structures', () async {
    if (out == null) return;
    const blue = 0x6CC8FF, red = 0xFF4D5E;
    Future<void> shot(String name, Size size, double zoom, void Function(Canvas c) paint) async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.scale(zoom);
      final w = size.width / zoom, h = size.height / zoom;
      c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF4F7A3A));
      // a few darker grass patches so the ground is not perfectly flat
      final p = Paint()..color = const Color(0x22203A18);
      for (var i = 0; i < 40; i++) {
        c.drawOval(Rect.fromCenter(center: Offset((i * 197) % w, (i * 131) % h), width: 120, height: 60), p);
      }
      paint(c);
      final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    void hero(Canvas c, double x, double y) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x - 28, y - 110, x + 28, y), const Radius.circular(20)),
          Paint()..color = const Color(0xCC20222A));
    }

    void turrets(Canvas c, int rgb, double y) {
      MobaArt.turret(c, 200, y, rgb, 0.4);
      hero(c, 360, y + 20);
      MobaArt.turret(c, 520, y, rgb, 1.1, hp: 0.5);
      MobaArt.turret(c, 820, y, rgb, 1.7, hp: 0.2);
      MobaArt.turret(c, 1120, y, rgb, 0.2, disarmed: true);
      MobaArt.turret(c, 1420, y, rgb, 0.9, shooting: true);
      MobaArt.rubble(c, 1720, y, rgb);
    }

    await shot('turrets', const Size(1920, 900), 1, (c) {
      turrets(c, blue, 380);
      turrets(c, red, 800);
    });
    await shot('turret_zoom', const Size(1800, 1000), 2.6, (c) {
      MobaArt.turret(c, 130, 320, blue, 0.4);
      MobaArt.turret(c, 400, 320, red, 0.4, hp: 0.2);
      hero(c, 560, 340);
    });
    await shot('turret_states_zoom', const Size(1800, 760), 2, (c) {
      MobaArt.turret(c, 130, 330, red, 0.4, hp: 0.5);
      MobaArt.turret(c, 380, 330, blue, 0.4, disarmed: true);
      MobaArt.rubble(c, 650, 300, red);
      hero(c, 810, 340);
    });
    await shot('nexus', const Size(1920, 620), 1, (c) {
      MobaArt.nexus(c, 330, 470, blue, 0.5, shield: 1);
      hero(c, 640, 490);
      MobaArt.nexus(c, 960, 470, blue, 1.6);
      MobaArt.nexus(c, 1590, 470, red, 2.4, hp: 0.4);
    });
    await shot('nexus_zoom', const Size(1700, 1300), 2.6, (c) {
      MobaArt.nexus(c, 320, 345, blue, 1.6);
    });
  });
}
