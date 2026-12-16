// Dev tool: renders card portraits to PNG for quick visual iteration.
// ART_OUT=/some/dir flutter test test/render_art_test.dart [--dart-define=HEROES=7,8]
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_echo/game/art/portrait_art.dart';

void main() {
  final out = Platform.environment['ART_OUT'];
  final only = Platform.environment['HEROES'];
  test('render portraits', () async {
    if (out == null) return;
    final ids = only == null ? List.generate(12, (i) => i) : only.split(',').map(int.parse).toList();
    const s = 400.0;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, s * ids.length, s), Paint()..color = const Color(0xFF101018));
    for (var k = 0; k < ids.length; k++) {
      c.save();
      c.translate(k * s, 0);
      c.scale(s / 100);
      PortraitArt.paintRaw(c, ids[k]);
      c.restore();
    }
    final img = await rec.endRecording().toImage((s * ids.length).toInt(), s.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/portraits_${ids.join('_')}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
