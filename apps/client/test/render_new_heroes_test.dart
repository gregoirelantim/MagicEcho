// Dev tool: renders the 5v5 roster heroes (Dombart, Zekka, Lioba, Sumi) to
// PNG sheets for visual iteration: rig poses, portraits, spell icons.
// NEW_HEROES_OUT=/some/dir flutter test test/render_new_heroes_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/data.dart';
import 'package:magic_echo/game/art/hero_art.dart';
import 'package:magic_echo/game/art/icons.dart';
import 'package:magic_echo/game/art/portrait_art.dart';

Future<void> _save(ui.Picture pic, int w, int h, String path) async {
  final img = await pic.toImage(w, h);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Platform.environment['NEW_HEROES_OUT'];
  final from = int.parse(Platform.environment['FROM'] ?? '12');

  test('rig sheet', () async {
    if (out == null) return;
    const cell = 230.0, cols = 7;
    final n = Heroes.all.length - from;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, cell * cols, cell * n), Paint()..color = const Color(0xFF4E7A48));
    for (var r = 0; r < n; r++) {
      final h = from + r;
      for (var k = 0; k < cols; k++) {
        final v = HeroVisual()
          ..heroIndex = h
          ..aim = const [0.0, 0.9, 2.4, -0.7, 3.6, 1.57, -1.57][k]
          ..time = 2.1 + k * 0.41
          ..ring = 1 + k % 3
          ..basicCd = 0.6
          ..meleeBasic = Heroes.all[h].basic.kind == SpellKind.melee
          ..runes = h == 12 ? k % 5 : 0
          ..spawn = 1;
        switch (k) {
          case 1:
            v
              ..moveAmount = 1
              ..walkPhase = 2.1;
          case 2:
            v
              ..castSlot = 0
              ..castTime = 0.1;
          case 3:
            v
              ..castSlot = 1
              ..castTime = 0.14;
          case 4:
            v
              ..castSlot = 2
              ..castTime = 0.14;
          case 5:
            v
              ..castSlot = 3
              ..castTime = 0.2;
          case 6:
            v
              ..castSlot = 5
              ..castTime = 0.14
              ..buffed = true;
        }
        c.save();
        c.translate(k * cell + cell / 2, r * cell + cell / 2);
        c.scale(2.4);
        HeroArt.paint(c, 0, 0, v);
        c.restore();
      }
    }
    await _save(rec.endRecording(), (cell * cols).toInt(), (cell * n).toInt(), '$out/rig.png');
  });

  test('roster line-up (all heroes, play size)', () async {
    if (out == null) return;
    const cell = 120.0;
    final n = Heroes.all.length;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, cell * 8, cell * 2), Paint()..color = const Color(0xFF4E7A48));
    for (var h = 0; h < n; h++) {
      final v = HeroVisual()
        ..heroIndex = h
        ..aim = 0.6
        ..time = 1.3
        ..ring = 1
        ..spawn = 1;
      c.save();
      c.translate((h % 8) * cell + cell / 2, (h ~/ 8) * cell + cell / 2);
      c.scale(1.25);
      HeroArt.paint(c, 0, 0, v);
      c.restore();
    }
    await _save(rec.endRecording(), (cell * 8).toInt(), (cell * 2).toInt(), '$out/lineup.png');
  });

  test('portraits and icons', () async {
    if (out == null) return;
    const s = 220.0;
    final n = Heroes.all.length - from;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, s * 6, s * n), Paint()..color = const Color(0xFF101018));
    for (var r = 0; r < n; r++) {
      final hd = Heroes.all[from + r];
      c.save();
      c.translate(0, r * s);
      c.scale(s / 100);
      PortraitArt.paintRaw(c, from + r);
      c.restore();
      final spells = [hd.basic, hd.spell1, hd.spell2, hd.spell3, hd.ultimate];
      for (var k = 0; k < 5; k++) {
        SpellIcons.paint(c, Rect.fromLTWH((k + 1) * s + 20, r * s + 20, s - 40, s - 40), spells[k].index);
      }
    }
    await _save(rec.endRecording(), (s * 6).toInt(), (s * n).toInt(), '$out/portraits_icons.png');
  });
}
