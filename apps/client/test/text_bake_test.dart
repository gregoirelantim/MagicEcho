// A number drawn from the shared glyph atlas must look like the same string
// baked as one image (shadow included).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_echo/game/adaptive_quality.dart';
import 'package:magic_echo/ui/text_cache.dart';

Future<Uint8List> _render(void Function(Canvas c) paint, int w, int h) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = const Color(0xFF3A6A48));
  c.scale(3);
  paint(c);
  final img = await rec.endRecording().toImage(w, h);
  final out = Platform.environment['PERF_OUT'];
  if (out != null) {
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/text_${paint.hashCode}.png').writeAsBytesSync(png!.buffer.asUint8List());
  }
  return (await img.toByteData())!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('glyph run matches the whole-string bake', () async {
    // the game font (the test font is all boxes: nothing like digits)
    final font = FontLoader('Barlow')
      ..addFont(File('assets/fonts/BarlowCondensed-Bold.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    await font.load();
    const text = '128 / 1460';
    const style = TextStyle(fontFamily: 'Barlow', fontSize: 14, color: Color(0xFFFFFFFF), fontWeight: FontWeight.w800, letterSpacing: 0.3);
    const shadows = [Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1))];
    final whole = BakedText(
        TextPainter(text: TextSpan(text: text, style: style.copyWith(shadows: shadows)), textDirection: TextDirection.ltr)
          ..layout(),
        pad: 9,
        res: 3);
    final run = BakedText.run(text, 'test', style, shadows, pad: 9, res: 3);
    expect(run.width, closeTo(whole.width, 0.5)); // kerning aside
    expect(run.height, closeTo(whole.height, 0.01));
    final a = await _render((c) => whole.paint(c, const Offset(12, 12)), 480, 120);
    final b = await _render((c) => run.paint(c, const Offset(12, 12)), 480, 120);
    var sum = 0, worst = 0, changed = 0;
    final bg = [0x3A, 0x6A, 0x48];
    for (var i = 0; i < a.length; i += 4) {
      for (var k = 0; k < 3; k++) {
        final d = (a[i + k] - b[i + k]).abs();
        sum += d;
        if (d > worst) worst = d;
      }
      if (a[i] != bg[0] || a[i + 1] != bg[1] || a[i + 2] != bg[2]) changed++;
    }
    // the text and its shadow are there, and the two renders agree
    expect(changed, greaterThan(1500));
    // ignore: avoid_print
    print('text bake: mean diff ${(sum / (a.length * 0.75)).toStringAsFixed(3)}, worst $worst, drawn px $changed');
    // (glyph edges move by a fraction of a pixel: each one is snapped)
    expect(sum / (a.length * 0.75), lessThan(2.0));
  });

  test('adaptive quality: steps down when slow, back up when steady', () {
    AdaptiveQuality.reset();
    for (var i = 0; i < 10; i++) {
      AdaptiveQuality.sample(20, 60); // warm-up windows are ignored
    }
    expect(AdaptiveQuality.level, 0);
    for (var i = 0; i < 5; i++) {
      AdaptiveQuality.sample(45, 60);
    }
    expect(AdaptiveQuality.level, 0);
    AdaptiveQuality.sample(45, 60);
    expect(AdaptiveQuality.level, 1);
    // a short dip does not count, nor does a middling rate restore
    for (var i = 0; i < 100; i++) {
      AdaptiveQuality.sample(54, 60);
    }
    expect(AdaptiveQuality.level, 1);
    for (var i = 0; i < 6; i++) {
      AdaptiveQuality.sample(40, 60);
    }
    expect(AdaptiveQuality.level, 2);
    for (var i = 0; i < 39; i++) {
      AdaptiveQuality.sample(60, 60);
    }
    expect(AdaptiveQuality.level, 2);
    AdaptiveQuality.sample(60, 60);
    expect(AdaptiveQuality.level, 1);
    // dropping again right after a recovery doubles the wait
    for (var i = 0; i < 6; i++) {
      AdaptiveQuality.sample(40, 60);
    }
    expect(AdaptiveQuality.level, 2);
    for (var i = 0; i < 79; i++) {
      AdaptiveQuality.sample(60, 60);
    }
    expect(AdaptiveQuality.level, 2);
    AdaptiveQuality.sample(60, 60);
    expect(AdaptiveQuality.level, 1);
    AdaptiveQuality.reset();
  });
}
