// Dev tool: renders the spell icons of given heroes to PNG sheets (one sheet
// per hero: the 5 icons large, then the same at button size).
// SPELL_ICONS_OUT=/some/dir [HEROES=7,8,9,10,11] flutter test test/render_spell_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/data.dart';
import 'package:magic_echo/game/art/icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Platform.environment['SPELL_ICONS_OUT'];
  final heroes = [for (final s in (Platform.environment['HEROES'] ?? '7,8,9,10,11').split(',')) int.parse(s)];

  test('spell icon sheets', () async {
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    const s = 256.0, sm = 60.0;
    for (final h in heroes) {
      final hd = Heroes.all[h];
      final spells = [hd.basic, hd.spell1, hd.spell2, hd.spell3, hd.ultimate];
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawRect(const Rect.fromLTWH(0, 0, s * 5, s + sm + 30), Paint()..color = const Color(0xFF2A3A2E));
      for (var k = 0; k < 5; k++) {
        SpellIcons.paint(c, Rect.fromLTWH(k * s + 8, 8, s - 16, s - 16), spells[k].index);
        SpellIcons.paint(c, Rect.fromLTWH(k * s + (s - sm) / 2, s + 12, sm, sm), spells[k].index);
      }
      final img = await rec.endRecording().toImage((s * 5).toInt(), (s + sm + 30).toInt());
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/${hd.id}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }
  });
}
