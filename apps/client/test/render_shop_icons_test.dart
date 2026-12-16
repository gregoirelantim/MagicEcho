// Dev tool: renders every shop item icon to contact sheets (96 px and 32 px,
// plus the 32 px sheet blown up x3 without smoothing) for visual checks.
// ART_OUT=/some/dir flutter test test/render_shop_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/art/shop_item_art.dart';
import 'package:magic_echo/ui/shop.dart';

const int _cols = 9;

Future<ui.Image> _sheet(double s) async {
  final n = ShopItems.all.length;
  final rows = (n + _cols - 1) ~/ _cols;
  final pad = (s * 0.12).roundToDouble();
  final cell = s + pad * 2;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, cell * _cols, cell * rows), Paint()..color = const Color(0xFF101018));
  for (var i = 0; i < n; i++) {
    final x = (i % _cols) * cell, y = (i ~/ _cols) * cell;
    final tile = Rect.fromLTWH(x + pad * 0.5, y + pad * 0.5, s + pad, s + pad);
    c.drawRRect(RRect.fromRectAndRadius(tile, Radius.circular(s * 0.16)), Paint()..color = const Color(0xCC0B1118));
    // bespoke icons get a cyan frame, mapped ones a grey one
    final bespoke = ShopItemArt.has(ShopItems.byIndex(i).id);
    c.drawRRect(
        RRect.fromRectAndRadius(tile, Radius.circular(s * 0.16)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = bespoke ? const Color(0xFF3AD0FF) : const Color(0x557F93AA));
    ShopIcons.paint(c, Rect.fromLTWH(x + pad, y + pad, s, s), i);
  }
  return rec.endRecording().toImage((cell * _cols).toInt(), (cell * rows).toInt());
}

Future<void> _save(ui.Image img, String path) async {
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  final out = Platform.environment['ART_OUT'];
  test('render shop icons', () async {
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    await _save(await _sheet(96), '$out/shop_icons_96.png');
    final small = await _sheet(32);
    await _save(small, '$out/shop_icons_32.png');
    // x3 nearest-neighbour blow-up of the 32 px sheet (pixel check)
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawImageRect(small, Rect.fromLTWH(0, 0, small.width.toDouble(), small.height.toDouble()),
        Rect.fromLTWH(0, 0, small.width * 3.0, small.height * 3.0), Paint()..filterQuality = FilterQuality.none);
    await _save(await rec.endRecording().toImage(small.width * 3, small.height * 3), '$out/shop_icons_32x3.png');
    // bespoke icons only, large (detail check)
    final ids = [for (var i = 0; i < ShopItems.all.length; i++) if (ShopItemArt.has(ShopItems.byIndex(i).id)) i];
    const big = 240.0;
    final rec2 = ui.PictureRecorder();
    final c2 = Canvas(rec2);
    c2.drawRect(const Rect.fromLTWH(0, 0, big * 8, big * 2), Paint()..color = const Color(0xFF101018));
    for (var k = 0; k < ids.length; k++) {
      ShopIcons.paint(c2, Rect.fromLTWH((k % 8) * big, (k ~/ 8) * big, big, big), ids[k]);
    }
    await _save(await rec2.endRecording().toImage((big * 8).toInt(), (big * 2).toInt()), '$out/shop_icons_bespoke.png');
    for (var i = 0; i < ShopItems.all.length; i++) {
      // ignore: avoid_print
      print('$i ${ShopItems.byIndex(i).id}');
    }
  });
}
