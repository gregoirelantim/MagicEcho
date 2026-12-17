// The batched hero rig (parts drawn from one atlas per hero) must paint the
// same picture as one draw per sprite, in every pose and state.
// HERO_OUT=/some/dir writes the two sheets and their difference.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/data.dart';
import 'package:magic_echo/game/art/cel_kit.dart';
import 'package:magic_echo/game/art/hero_art.dart';

const double _cell = 150;
const int _cols = 10;

ui.Picture _sheet(bool batching) {
  Rig.batching = batching;
  final n = Heroes.all.length;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, _cell * _cols, _cell * n), Paint()..color = const Color(0xFF3A5A40));
  for (var h = 0; h < n; h++) {
    for (var k = 0; k < _cols; k++) {
      final v = HeroVisual()
        ..heroIndex = h
        ..aim = -0.6 + k * 0.7
        ..time = 3.3 + k * 0.37
        ..ring = 1 + k % 3
        ..basicCd = 0.6
        ..meleeBasic = h % 2 == 0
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
            ..castSlot = 3
            ..castTime = 0.2
            ..hitFlash = 0.7;
        case 5:
          v
            ..castSlot = 2
            ..castTime = 0.12
            ..mirror = true
            ..ring = 3;
        case 6:
          v
            ..frozen = true
            ..castSlot = 5
            ..castTime = 0.16;
        case 7:
          v
            ..downed = true
            ..reviveProgress = 0.4;
        case 8:
          v
            ..dashing = true
            ..moveAmount = 1
            ..walkPhase = 4
            ..slowed = true;
        case 9:
          v
            ..idleT = 0.4
            ..idleKind = k % 2
            ..empowered = true
            ..buffed = true;
      }
      c.save();
      c.translate(k * _cell + _cell / 2, h * _cell + _cell / 2);
      c.scale(1.7);
      HeroArt.paint(c, 0, 0, v);
      c.restore();
    }
  }
  Rig.batching = true;
  return rec.endRecording();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('batched hero rig matches one draw per sprite', () async {
    final w = (_cell * _cols).toInt(), h = (_cell * Heroes.all.length).toInt();
    final ia = await _sheet(false).toImage(w, h);
    final ib = await _sheet(true).toImage(w, h);
    final a = (await ia.toByteData())!.buffer.asUint8List();
    final b = (await ib.toByteData())!.buffer.asUint8List();
    var sum = 0, big = 0;
    final diff = Uint8List(a.length);
    for (var i = 0; i < a.length; i += 4) {
      var m = 0;
      for (var k = 0; k < 3; k++) {
        final d = (a[i + k] - b[i + k]).abs();
        sum += d;
        if (d > m) m = d;
      }
      if (m > 48) big++;
      diff[i] = diff[i + 1] = diff[i + 2] = (m * 4).clamp(0, 255);
      diff[i + 3] = 255;
    }
    final mean = sum / (a.length * 0.75);
    // ignore: avoid_print
    print('hero batch: mean diff ${mean.toStringAsFixed(4)} / 255, pixels off by more than 48: $big of ${a.length ~/ 4}');
    final out = Platform.environment['HERO_OUT'];
    if (out != null) {
      Future<void> save(ui.Image img, String name) async {
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      }

      await save(ia, 'hero_ref');
      await save(ib, 'hero_batched');
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(diff, w, h, ui.PixelFormat.rgba8888, done.complete);
      await save(await done.future, 'hero_diff');
    }
    expect(mean, lessThan(0.35));
    expect(big, lessThan(a.length ~/ 4 ~/ 400));
  });
}
