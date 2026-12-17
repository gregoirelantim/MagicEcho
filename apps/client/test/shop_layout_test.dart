// Shop layout on small and large phones (landscape): no overflow with the
// Wild Rift stat sheet. ART_OUT=/dir also saves a capture.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_echo/game/match_controller.dart';
import 'package:magic_echo/ui/shop.dart';

void main() {
  for (final size in const [Size(667, 375), Size(932, 430)]) {
    testWidgets('shop panel fits ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final c = MatchController.training(name: 'T', hero: 5, dummies: const [1]);
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          home: RepaintBoundary(
              key: key, child: Scaffold(body: ShopPanel(controller: c, onClose: () {}, onBuy: (_) {})))));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final out = Platform.environment['ART_OUT'];
      if (out != null) {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await tester.runAsync(() => b.toImage(pixelRatio: 1.5));
        final bytes = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
        File('$out/shop_${size.width.toInt()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      }
    });
  }
}
