// Card portraits of the heroes added after the painted seven (Hakon, Morga,
// Rikko, Vhar, Nyx): the in-game rig drawn big over an element backdrop,
// turned three-quarters toward the viewer, with a key light and rim bloom.
import 'dart:math' as math;
import 'dart:ui';

import 'art_kit.dart';
import 'hero_art.dart' show HeroVisual;
import 'hero_looks.dart';
import 'hero_rig.dart';

class NewPortraits {
  // backdrop: centre / edge colours and the element light (rgb)
  static const Map<int, (int, int, int)> _bg = {
    7: (0xFF4A3018, 0xFF120A04, 0xFFB347),
    8: (0xFF3A2220, 0xFF0A0608, 0xFF7A2A),
    9: (0xFF1E3A40, 0xFF06100F, 0x5CF0FF),
    10: (0xFF4A1014, 0xFF0C0304, 0xFF3A2A),
    11: (0xFF1A2456, 0xFF04061A, 0x8C9CFF),
    12: (0xFF4A2A16, 0xFF100805, 0xFFC27A),
    13: (0xFF2A3A1A, 0xFF080C06, 0xD4FF4A),
    14: (0xFF5A2A44, 0xFF14060E, 0xE8FF7A),
    15: (0xFF8A8478, 0xFF1A1A20, 0xE0303A),
  };

  static void paint(Canvas c, int i) {
    final b = _bg[i] ?? (0xFF202020, 0xFF050505, 0xFFFFFF);
    final f = Paint()
      ..shader = rg(const Offset(52, 40), 80, [Color(b.$1), Color(b.$2)], const [0, 1]);
    c.drawRect(const Rect.fromLTWH(0, 0, 100, 100), f);
    // drifting element motes
    final rng = ArtRng(i * 17 + 3);
    for (var k = 0; k < 16; k++) {
      Fx.glow(c, rng.next() * 100, rng.next() * 100, 2 + rng.next() * 3, b.$3, 0.25 + rng.next() * 0.35);
    }
    Fx.glow(c, 62, 34, 46, b.$3, 0.22);
    final look = HeroLooks.of(i);
    if (look == null) return;
    final v = HeroVisual()
      ..heroIndex = i
      ..aim = math.pi * 0.36
      ..time = 0.4
      ..trophies = 30
      ..hpFrac = 0.35;
    c.save();
    c.translate(50, 46);
    c.scale(1.85);
    HeroRig.paint(c, 0, 0, v, look, ambient: false, ground: false);
    c.restore();
    // floor shadow + bottom fade into the frame
    c.drawRect(
        const Rect.fromLTWH(0, 70, 100, 30),
        Paint()
          ..shader = lg(const Offset(0, 70), const Offset(0, 100), const [Color(0x00000000), Color(0xB0000000)]));
  }
}
