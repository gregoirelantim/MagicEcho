// Card portraits of the 5v5 roster heroes (Dombart, Zekka, Lioba, Sumi), in
// the painted bust style of portrait_art.dart (same kit, same 100x100 box).
part of 'portrait_art.dart';

void _pFill(Canvas c, Path p, int col) => PortraitArt._fill(c, p, col);
void _pLin(Canvas c, Path p, Offset a, Offset b, List<int> cols, [List<double>? st]) =>
    PortraitArt._lin(c, p, a, b, cols, st);
void _pRad(Canvas c, Path p, Offset o, double r, List<int> cols, [List<double>? st]) =>
    PortraitArt._rad(c, p, o, r, cols, st);
void _pLine(Canvas c, Path p, int col, double w, [double blur = 0]) => PortraitArt._line(c, p, col, w, blur);
void _pInk(Canvas c, Path p, [double w = 0.7]) => PortraitArt._ink(c, p, w);
void _pBloom(Canvas c, double x, double y, double r, int col, [double a = 1]) => PortraitArt._bloom(c, x, y, r, col, a);
void _pRim(Canvas c, Path p, double dx, double dy, int col, double w, [double blur = 0.6]) =>
    PortraitArt._rim(c, p, dx, dy, col, w, blur);
void _pHaze(Canvas c, double x, double y, double rx, double ry, int col, double blur) =>
    PortraitArt._haze(c, x, y, rx, ry, col, blur);
void _pSkin(Canvas c, Path p, Offset light, double r, List<int> ramp, {int rim = 0}) =>
    PortraitArt._skin(c, p, light, r, ramp, rim: rim);
Path _pBox() => PortraitArt._box();
Path _pShoulders([double top = 74]) => PortraitArt._shoulders(top);

/// A painted eye: white almond, iris, pupil, catch light, upper lid.
void _pEye(Canvas c, double ex, double ey, double s, int iris, {double w = 3.6, double h = 2.2, double tilt = 0.3}) {
  final eye = Path()
    ..moveTo(ex - w, ey + s * tilt)
    ..quadraticBezierTo(ex, ey - h, ex + w, ey - s * tilt)
    ..quadraticBezierTo(ex, ey + h * 0.8, ex - w, ey + s * tilt)
    ..close();
  _pFill(c, eye, 0xFFF8F2EA);
  c.save();
  c.clipPath(eye);
  _pFill(c, Bk.circle(ex + s * 0.3, ey, h * 0.95), iris);
  _pFill(c, Bk.circle(ex + s * 0.3, ey, h * 0.45), 0xFF0A0608);
  _pFill(c, Bk.circle(ex + s * 0.3 - 0.6, ey - 0.6, 0.5), 0xFFFFFFFF);
  _pHaze(c, ex, ey - h, w, h * 0.6, 0x70201018, 0.6);
  c.restore();
  _pLine(c, Path()..moveTo(ex - w, ey + s * tilt)..quadraticBezierTo(ex, ey - h, ex + w, ey - s * tilt), 0xF0180C10, 0.7);
}

// ================================================================ Dombart
void _rosterDombart(Canvas c) {
  const verd = 0x6FD8B8;
  _pRad(c, _pBox(), const Offset(50, 40), 92, const [0xFF6A3A1C, 0xFF2A140A, 0xFF080403], const [0, 0.45, 1]);
  // the great bell behind him, mouth down, lit from the left
  final bell = Path()
    ..moveTo(50, 2)
    ..cubicTo(72, 4, 80, 30, 84, 62)
    ..quadraticBezierTo(88, 74, 96, 80)
    ..lineTo(4, 80)
    ..quadraticBezierTo(12, 74, 16, 62)
    ..cubicTo(20, 30, 28, 4, 50, 2)
    ..close();
  _pLin(c, bell, const Offset(10, 0), const Offset(92, 0), const [0xFFE8B45A, 0xFF9A6A22, 0xFF3A2208], const [0, 0.4, 1]);
  c.save();
  c.clipPath(bell);
  for (final y in const [22.0, 58.0]) {
    _pLine(c, Path()..moveTo(0, y)..quadraticBezierTo(50, y + 6, 100, y), 0xFF2E6A5C, 3.4);
    _pLine(c, Path()..moveTo(0, y - 0.8)..quadraticBezierTo(50, y + 5.2, 100, y - 0.8), 0xAA6FD8B8, 0.8);
  }
  final rng = ArtRng(71);
  for (var k = 0; k < 14; k++) {
    _pHaze(c, 12 + rng.next() * 76, 26 + rng.next() * 46, 1.2, 4 + rng.next() * 5, 0x556FD8B8, 1.0);
  }
  c.restore();
  _pRim(c, bell, -1.6, -0.6, 0xFFFFE0A0, 1.4);
  _pBloom(c, 26, 26, 30, 0xFFC27A, 0.35);

  // bronze shoulders with verdigris rims, rope across the chest
  final sh = _pShoulders(72);
  _pInk(c, sh, 0.9);
  _pLin(c, sh, const Offset(0, 70), const Offset(0, 100), const [0xFF6A4A38, 0xFF3A2620, 0xFF140C0A]);
  for (final s in const [-1.0, 1.0]) {
    final pad = Bk.oval(50 + s * 34, 86, 19, 15);
    _pInk(c, pad, 0.9);
    _pRad(c, pad, Offset(50 + s * 34 - 6, 78), 24, const [0xFFF4CC78, 0xFFB8862E, 0xFF4A2E0C], const [0, 0.5, 1]);
    _pLine(c, Bk.oval(50 + s * 34, 86, 14.5, 11), 0xFF2E6A5C, 2.2);
    _pLine(c, Bk.oval(50 + s * 34, 86, 14.5, 11), 0xAA6FD8B8, 0.6);
    _pFill(c, Bk.circle(50 + s * 34, 86, 3), 0xFFC06A3A);
    _pFill(c, Bk.circle(50 + s * 34 - 1, 85, 1), 0xCCFFE0C0);
  }
  final rope = Path()..moveTo(22, 78)..quadraticBezierTo(50, 96, 80, 80);
  _pLine(c, rope, 0xE0100804, 4.6);
  _pLine(c, rope, 0xFFD8C49A, 3.2);
  for (var k = 0; k < 12; k++) {
    final x = 25.0 + k * 4.6;
    final y = 79.5 + math.sin((x - 22) / 58 * math.pi) * 8.4;
    _pLine(c, Path()..moveTo(x - 0.8, y - 1.6)..lineTo(x + 0.8, y + 1.6), 0xAA7A6238, 0.6);
  }

  // head: weathered skin, heavy brow
  final face = Path()
    ..moveTo(33, 40)
    ..cubicTo(32, 54, 38, 64, 50, 66)
    ..cubicTo(62, 64, 68, 54, 67, 40)
    ..cubicTo(66, 30, 60, 26, 50, 26)
    ..cubicTo(40, 26, 34, 30, 33, 40)
    ..close();
  _pSkin(c, face, const Offset(42, 40), 30, const [0xFFE8B088, 0xFFB87850, 0xFF5A3020], rim: 0xFFFFD8A0);
  _pHaze(c, 50, 47.5, 3.6, 5, 0x40502010, 1.2);
  final nose = Bk.oval(50, 49, 3.6, 4.4);
  _pRad(c, nose, const Offset(48.6, 47.4), 5.4, const [0xFFF0BC94, 0xFFC08058, 0xFF8A4A30]);
  for (final s in const [-1.0, 1.0]) {
    _pEye(c, 50 + s * 8.2, 42.6, s, 0xFF5A8A7A, w: 3.2, h: 1.7, tilt: 0.5);
    // white bushy brow
    final brow = Path()
      ..moveTo(50 + s * 2.6, 39.6)
      ..quadraticBezierTo(50 + s * 9, 35, 50 + s * 15.6, 39.4)
      ..quadraticBezierTo(50 + s * 9, 38.4, 50 + s * 2.6, 41.4)
      ..close();
    _pInk(c, brow, 0.4);
    _pFill(c, brow, 0xFFF4EEE2);
    _pLine(c, Path()..moveTo(50 + s * 5, 55)..quadraticBezierTo(50 + s * 9, 53, 50 + s * 13, 56), 0x60502010, 0.7, 0.5);
  }
  // beard: three thick braids, verdigris beads
  final beard = Path()
    ..moveTo(31.5, 48)
    ..cubicTo(30, 66, 36, 84, 44, 93)
    ..lineTo(50, 88)
    ..lineTo(56, 93)
    ..cubicTo(64, 84, 70, 66, 68.5, 48)
    ..cubicTo(64, 57, 58, 58, 50, 56)
    ..cubicTo(42, 58, 36, 57, 31.5, 48)
    ..close();
  _pInk(c, beard, 0.9);
  _pRad(c, beard, const Offset(42, 60), 40, const [0xFFFFFFFF, 0xFFE2DACA, 0xFF8A8072], const [0, 0.5, 1]);
  c.save();
  c.clipPath(beard);
  for (final x in const [38.0, 44.0, 50.0, 56.0, 62.0]) {
    _pLine(c, Path()..moveTo(x, 58)..quadraticBezierTo(x + (x - 50) * 0.1, 76, 50 + (x - 50) * 0.5, 94), 0x809A9082, 0.9, 0.4);
  }
  c.restore();
  final lip = Path()..moveTo(44, 57.4)..quadraticBezierTo(50, 55, 56, 57.4)..quadraticBezierTo(50, 60.6, 44, 57.4)..close();
  _pFill(c, lip, 0xFFF4EEE2);
  _pLine(c, Path()..moveTo(45, 58.4)..quadraticBezierTo(50, 60, 55, 58.4), 0x90706458, 0.6);
  for (final b in const [Offset(40.5, 88), Offset(50, 86.5), Offset(59.5, 88)]) {
    final bead = Bk.oval(b.dx, b.dy, 2.6, 2.0);
    _pInk(c, bead, 0.4);
    _pRad(c, bead, Offset(b.dx - 0.8, b.dy - 0.8), 3, const [0xFFC8FFF0, 0xFF6FD8B8, 0xFF2A6A5A]);
  }
  _pRim(c, beard, -1.4, -0.2, 0xFFFFE8C0, 1.0);

  // copper skullcap: seams, verdigris brow band, rivets
  final cap = Path()
    ..moveTo(31.5, 41)
    ..cubicTo(29, 22, 40, 13, 50, 13)
    ..cubicTo(60, 13, 71, 22, 68.5, 41)
    ..quadraticBezierTo(50, 32, 31.5, 41)
    ..close();
  _pInk(c, cap, 0.9);
  _pRad(c, cap, const Offset(41, 20), 32, const [0xFFFFB888, 0xFFC06A3A, 0xFF4A200E], const [0, 0.45, 1]);
  c.save();
  c.clipPath(cap);
  _pLine(c, Path()..moveTo(50, 12)..lineTo(50, 36), 0x90401A08, 0.9);
  _pLine(c, Path()..moveTo(38, 16)..quadraticBezierTo(36, 26, 38, 38), 0x70401A08, 0.8);
  _pLine(c, Path()..moveTo(62, 16)..quadraticBezierTo(64, 26, 62, 38), 0x70401A08, 0.8);
  final band = Path()..moveTo(30, 40)..quadraticBezierTo(50, 30.5, 70, 40);
  _pLine(c, band, 0xF0101810, 5.2);
  _pLine(c, band, 0xFF3E9A84, 3.8);
  _pLine(c, band.shift(const Offset(0, -0.8)), 0xCC9AF0D8, 0.7);
  c.restore();
  for (var k = 0; k < 7; k++) {
    final t = k / 6;
    final x = 34 + t * 32, y = 38.6 - math.sin(t * math.pi) * 4.6;
    _pFill(c, Bk.circle(x, y, 0.9), 0xFFFFE0B0);
  }
  _pRim(c, cap, -1.4, -0.4, 0xFFFFE0B0, 1.2);
  final knob = Bk.oval(50, 12, 4.4, 3.2);
  _pInk(c, knob, 0.5);
  _pRad(c, knob, const Offset(48.6, 10.6), 5, const [0xFFFFE8A8, 0xFFB8862E, 0xFF5A3A10]);
  PortraitArt._particles(c, 73, 9, verd, 50, 52, 44, rise: 10);
}

// ================================================================== Zekka
void _rosterZekka(Canvas c) {
  const glow = 0xD4FF4A;
  _pRad(c, _pBox(), const Offset(54, 40), 92, const [0xFF3A5A1E, 0xFF142410, 0xFF030604], const [0, 0.45, 1]);
  _pBloom(c, 70, 30, 40, 0x8AC82A, 0.35);
  // a sickle raised on each side: dark haft, bright crescent hooking inward
  for (final s in const [-1.0, 1.0]) {
    final haft = Path()..moveTo(50 + s * 44, 104)..lineTo(50 + s * 40, 40);
    _pLine(c, haft, 0xE0080604, 4.0);
    _pLine(c, haft, 0xFF5A4E3E, 2.4);
    final cx = 50 + s * 31, cy = 36.0;
    final blade = Path.combine(PathOperation.difference, Bk.circle(cx, cy, 15), Bk.circle(cx + s * 3, cy + 6.5, 13.6));
    _pInk(c, blade, 0.8);
    _pLin(c, blade, Offset(cx, cy - 15), Offset(cx, cy + 6), const [0xFFFFFFFF, 0xFFD4E0C4, 0xFF6A7A5E]);
    _pRim(c, blade, 0, -1.0, 0xFFE8FF9A, 0.9);
  }

  // shoulders: charcoal jerkin, lime wrap in an X
  final sh = _pShoulders(76);
  _pInk(c, sh, 0.8);
  _pLin(c, sh, const Offset(0, 74), const Offset(0, 100), const [0xFF41564C, 0xFF23302A, 0xFF0A100E]);
  c.save();
  c.clipPath(sh);
  for (final s in const [-1.0, 1.0]) {
    final w = Bk.poly([50 + s * 30, 74, 50 + s * 20, 74, 50 - s * 12, 102, 50 - s * 2, 102]);
    _pInk(c, w, 0.5);
    _pLin(c, w, const Offset(0, 74), const Offset(0, 100), const [0xFFD0F060, 0xFFA8D82A, 0xFF5A7A12]);
  }
  c.restore();
  _pRim(c, sh, 1.4, -0.8, 0xFFE4FF8A, 1.0);

  // hood: charcoal with a lime crest, pointed like a mantis head
  final hood = Path()
    ..moveTo(50, 8)
    ..cubicTo(72, 10, 80, 34, 76, 58)
    ..cubicTo(74, 70, 66, 80, 60, 84)
    ..lineTo(40, 84)
    ..cubicTo(34, 80, 26, 70, 24, 58)
    ..cubicTo(20, 34, 28, 10, 50, 8)
    ..close();
  _pInk(c, hood, 0.9);
  _pRad(c, hood, const Offset(62, 26), 60, const [0xFF5A7466, 0xFF2A3A32, 0xFF0C1410], const [0, 0.45, 1]);
  final crest = Path()
    ..moveTo(50, 8)
    ..quadraticBezierTo(57, 18, 55, 34)
    ..lineTo(45, 34)
    ..quadraticBezierTo(43, 18, 50, 8)
    ..close();
  _pInk(c, crest, 0.5);
  _pLin(c, crest, const Offset(44, 0), const Offset(57, 0), const [0xFF7AA018, 0xFFA8D82A, 0xFFE4FF8A]);
  _pRim(c, hood, 1.6, -0.4, 0xFFC8F060, 1.2);
  // antenna ribbons
  for (final s in const [-1.0, 1.0]) {
    final an = Path()
      ..moveTo(50 + s * 10, 16)
      ..cubicTo(50 + s * 24, 2, 50 + s * 40, 6, 50 + s * 46, 22);
    _pLine(c, an, 0xE0080A06, 2.8);
    _pLine(c, an, 0xFF41564C, 1.6);
    final tip = Bk.leaf(50 + s * 46, 22, math.pi / 2 - s * 0.2, 8, 4);
    _pInk(c, tip, 0.4);
    _pFill(c, tip, 0xFFA8D82A);
  }
  // opening shadow + bone wedge mask
  final open = Path()
    ..moveTo(50, 30)
    ..cubicTo(64, 30, 69, 44, 67, 56)
    ..cubicTo(65, 68, 56, 80, 50, 84)
    ..cubicTo(44, 80, 35, 68, 33, 56)
    ..cubicTo(31, 44, 36, 30, 50, 30)
    ..close();
  _pFill(c, open, 0xFF060A08);
  final mask = Path()
    ..moveTo(50, 34)
    ..cubicTo(61, 34, 65.5, 44, 64, 54)
    ..cubicTo(62, 65, 55, 77, 50, 81)
    ..cubicTo(45, 77, 38, 65, 36, 54)
    ..cubicTo(34.5, 44, 39, 34, 50, 34)
    ..close();
  _pInk(c, mask, 0.6);
  _pRad(c, mask, const Offset(57, 42), 34, const [0xFFFFFFFF, 0xFFE4E8D4, 0xFF8A927A], const [0, 0.5, 1]);
  c.save();
  c.clipPath(mask);
  _pLine(c, Path()..moveTo(50, 36)..lineTo(50, 80), 0x50606A54, 0.7, 0.4);
  _pHaze(c, 42, 62, 4, 8, 0x40606A54, 2.0);
  for (final s in const [-1.0, 1.0]) {
    // long slanted slit eyes with a lime glow deep inside
    final ex = 50 + s * 7.2;
    final eye = Path()
      ..moveTo(ex - s * 4.6, 52.6)
      ..quadraticBezierTo(ex, 46.6, ex + s * 5.2, 46.2)
      ..quadraticBezierTo(ex + s * 1.2, 51.6, ex - s * 4.6, 52.6)
      ..close();
    _pFill(c, eye, 0xFF0C140A);
    c.save();
    c.clipPath(eye);
    _pBloom(c, ex, 49.6, 6, glow, 0.95);
    _pFill(c, Bk.oval(ex + s * 0.4, 49.4, 1.6, 1.0), 0xFFF4FFC0);
    c.restore();
    _pLine(c, Path()..moveTo(50 + s * 3, 60)..lineTo(50 + s * 11, 57), 0xFFA8D82A, 1.0);
    _pLine(c, Path()..moveTo(50 + s * 3, 64)..lineTo(50 + s * 9, 62.4), 0xFFA8D82A, 0.8);
  }
  c.restore();
  _pRim(c, mask, 1.2, -0.3, 0xFFF4FFC0, 0.9);
  _pBloom(c, 50, 50, 18, glow, 0.2);
  PortraitArt._particles(c, 77, 8, glow, 50, 56, 42, rise: 8);
}

// ================================================================== Lioba
void _rosterLioba(Canvas c) {
  const fly = 0xE8FF7A;
  _pRad(c, _pBox(), const Offset(46, 40), 92, const [0xFF8A3E66, 0xFF3A1630, 0xFF0C040C], const [0, 0.45, 1]);
  _pBloom(c, 50, 14, 40, 0xC8E060, 0.4);
  // robe shoulders, cream collar, plum sash knot
  final sh = _pShoulders(77);
  _pInk(c, sh, 0.8);
  _pLin(c, sh, const Offset(0, 75), const Offset(0, 100), const [0xFFFFB0C8, 0xFFE88AA8, 0xFF8A3A5A]);
  final collar = Bk.poly([34, 77, 50, 96, 66, 77, 60, 75, 50, 86, 40, 75]);
  _pInk(c, collar, 0.5);
  _pLin(c, collar, const Offset(0, 75), const Offset(0, 96), const [0xFFFFFFFF, 0xFFFFF3D6, 0xFFC8B088]);
  _pRim(c, sh, -1.4, -0.8, 0xFFFFE0EA, 1.0);
  // dark plum bob behind the face
  final hair = Path()
    ..moveTo(28, 44)
    ..cubicTo(26, 62, 30, 76, 38, 80)
    ..lineTo(62, 80)
    ..cubicTo(70, 76, 74, 62, 72, 44)
    ..cubicTo(70, 30, 30, 30, 28, 44)
    ..close();
  _pInk(c, hair, 0.8);
  _pRad(c, hair, const Offset(40, 44), 40, const [0xFF8A4A6E, 0xFF4A1E3A, 0xFF1A0816], const [0, 0.5, 1]);
  _pFill(c, Bk.poly([45, 70, 55, 70, 56, 79, 44, 79]), 0xFFE0A888);
  // round soft face
  final face = Path()
    ..moveTo(33.5, 50)
    ..cubicTo(33, 63, 40, 73, 50, 73.5)
    ..cubicTo(60, 73, 67, 63, 66.5, 50)
    ..cubicTo(66, 40, 60, 36, 50, 36)
    ..cubicTo(40, 36, 34, 40, 33.5, 50)
    ..close();
  _pSkin(c, face, const Offset(43, 50), 28, const [0xFFFFE8D6, 0xFFF4C0A0, 0xFFB87058], rim: 0xFFFFF4C0);
  _pHaze(c, 39.5, 61, 4.4, 2.8, 0x70FF7A8A, 1.6);
  _pHaze(c, 60.5, 61, 4.4, 2.8, 0x70FF7A8A, 1.6);
  for (final s in const [-1.0, 1.0]) {
    _pEye(c, 50 + s * 8, 54, s, 0xFF6A8A2A, w: 3.9, h: 3.2, tilt: -0.2);
    _pLine(c, Path()..moveTo(50 + s * 4.6, 48.6)..quadraticBezierTo(50 + s * 8.6, 46.6, 50 + s * 12.6, 48.8), 0xD04A1E3A, 0.8);
  }
  _pFill(c, Bk.oval(50, 60.4, 1.4, 0.9), 0x60A05040);
  final smile = Path()..moveTo(45.4, 64.6)..quadraticBezierTo(50, 68.6, 54.6, 64.6)..quadraticBezierTo(50, 66.2, 45.4, 64.6)..close();
  _pFill(c, smile, 0xFFB8424E);
  // fringe
  final fringe = Path()
    ..moveTo(32.5, 50)
    ..cubicTo(34, 40, 42, 36, 50, 37)
    ..cubicTo(58, 36, 66, 40, 67.5, 50)
    ..cubicTo(62, 44.6, 57, 43.4, 52, 45.4)
    ..cubicTo(46, 43, 38, 44.6, 32.5, 50)
    ..close();
  _pInk(c, fringe, 0.5);
  _pLin(c, fringe, const Offset(34, 36), const Offset(66, 50), const [0xFF9A5A7E, 0xFF5A2646, 0xFF2A0E20]);

  // wide straw sun hat tilted back: brim ellipse, crown, rose band + bow
  final brim = Bk.oval(50, 36, 46, 13.5);
  _pInk(c, brim, 0.9);
  _pRad(c, brim, const Offset(36, 30), 52, const [0xFFFFF6CC, 0xFFE8D29A, 0xFF8A6A30], const [0, 0.5, 1]);
  c.save();
  c.clipPath(brim);
  for (final k in const [0.55, 0.78]) {
    _pLine(c, Bk.oval(50, 36, 46 * k, 13.5 * k), 0x70A8843C, 0.6);
  }
  _pHaze(c, 50, 46, 30, 4, 0x70402010, 2.4);
  c.restore();
  _pRim(c, brim, -1.2, -0.6, 0xFFFFFFE8, 1.0);
  final crown = Path()
    ..moveTo(30, 33)
    ..cubicTo(30, 12, 40, 6, 50, 6)
    ..cubicTo(60, 6, 70, 12, 70, 33)
    ..quadraticBezierTo(50, 40, 30, 33)
    ..close();
  _pInk(c, crown, 0.8);
  _pRad(c, crown, const Offset(41, 14), 34, const [0xFFFFFFFF, 0xFFFFF3D6, 0xFFB89858], const [0, 0.5, 1]);
  final band = Path()
    ..moveTo(29.6, 26)
    ..quadraticBezierTo(50, 34, 70.4, 26)
    ..lineTo(70.2, 33)
    ..quadraticBezierTo(50, 40.5, 29.8, 33)
    ..close();
  _pInk(c, band, 0.5);
  _pLin(c, band, const Offset(30, 0), const Offset(70, 0), const [0xFFFFB0C8, 0xFFE88AA8, 0xFF9A4A6C]);
  for (final s in const [-1.0, 1.0]) {
    final bow = Bk.leaf(68, 31, s > 0 ? -0.5 : 0.9, 11, 7);
    _pInk(c, bow, 0.5);
    _pLin(c, bow, const Offset(66, 26), const Offset(80, 36), const [0xFFFFC8D8, 0xFFB85A7C]);
  }
  _pFill(c, Bk.circle(68, 31, 2.2), 0xFFE88AA8);
  // lantern bud on the crown
  _pBloom(c, 50, 9, 20, fly, 0.8);
  final bud = Bk.oval(50, 9, 5, 5.6);
  _pInk(c, bud, 0.5);
  _pRad(c, bud, const Offset(49, 8), 6.4, const [0xFFFFFFFF, 0xFFF4FFB0, 0xFFA8C83A]);
  // fireflies
  final rng = ArtRng(91);
  for (final o in const [Offset(14, 62), Offset(86, 56), Offset(80, 82), Offset(20, 86), Offset(90, 20)]) {
    _pBloom(c, o.dx, o.dy, 9 + rng.next() * 4, fly, 0.9);
    for (final s in const [-1.0, 1.0]) {
      _pFill(c, Bk.leaf(o.dx, o.dy - 0.6, -math.pi / 2 + s * 0.8, 3.6, 2.0), 0xB0F4FFF0);
    }
    _pFill(c, Bk.oval(o.dx, o.dy, 1.5, 2.0), 0xFFFAFFD0);
  }
  PortraitArt._particles(c, 93, 8, fly, 50, 56, 44, rise: 14);
}

// =================================================================== Sumi
void _rosterSumi(Canvas c) {
  _pRad(c, _pBox(), const Offset(46, 40), 92, const [0xFFD8D0C2, 0xFF8A8478, 0xFF24222A], const [0, 0.5, 1]);
  // ink wash behind: one great circular stroke and splashes
  final enso = Path()..addArc(const Rect.fromLTWH(12, 4, 76, 76), 0.6, 5.2);
  _pLine(c, enso, 0xD816161C, 7.5, 0.5);
  _pLine(c, enso.shift(const Offset(1.4, 1.2)), 0x5016161C, 3, 1.6);
  final rng = ArtRng(101);
  for (var k = 0; k < 16; k++) {
    final a = rng.next() * 6.28, r = 30 + rng.next() * 22;
    _pFill(c, Bk.circle(50 + math.cos(a) * r, 42 + math.sin(a) * r, 0.5 + rng.next() * 1.8), 0xC016161C);
  }
  // giant brush, tip up, on the right
  final handle = Path()..moveTo(92, 104)..lineTo(84, 40);
  _pLine(c, handle, 0xF0080608, 5.6);
  _pLine(c, handle, 0xFF3A302A, 4.0);
  _pLine(c, handle.shift(const Offset(-1, 0)), 0x80A89888, 0.8);
  final ferr = Bk.poly([80.4, 42, 87.6, 41, 86.6, 33, 80.2, 34]);
  _pInk(c, ferr, 0.5);
  _pLin(c, ferr, const Offset(80, 0), const Offset(88, 0), const [0xFFFFFFFF, 0xFFC4BEB4]);
  _pLine(c, Path()..moveTo(80.4, 38)..lineTo(87.2, 37), 0xFFE0303A, 1.2);
  final tip = Path()
    ..moveTo(80, 34)
    ..cubicTo(74, 24, 78, 12, 82, 2)
    ..cubicTo(88, 12, 92, 24, 87, 33)
    ..close();
  _pInk(c, tip, 0.7);
  _pLin(c, tip, const Offset(0, 34), const Offset(0, 2), const [0xFFE8E0D0, 0xFF2A2A34, 0xFF0A0A10], const [0, 0.35, 1]);
  _pLine(c, Path()..moveTo(82, 2)..quadraticBezierTo(80, 14, 82, 26), 0x40FFFFFF, 0.6, 0.4);

  // robe: paper white, black lapel, red cord
  final sh = _pShoulders(78);
  _pInk(c, sh, 0.8);
  _pLin(c, sh, const Offset(0, 76), const Offset(0, 100), const [0xFFFFFFFF, 0xFFE4DED2, 0xFF8A8478]);
  final lapel = Bk.poly([38, 77, 46, 77, 66, 102, 54, 102]);
  _pFill(c, lapel, 0xFF16161C);
  _pLine(c, Path()..moveTo(62, 78)..lineTo(44, 100), 0xFF2A2A34, 2.2);
  _pLine(c, Path()..moveTo(14, 94)..quadraticBezierTo(50, 86, 88, 96), 0xFFE0303A, 1.6);
  // black hair: two long locks framing the face
  for (final s in const [-1.0, 1.0]) {
    final lock = Path()
      ..moveTo(50 + s * 15, 40)
      ..cubicTo(50 + s * 22, 54, 50 + s * 20, 74, 50 + s * 24, 90)
      ..lineTo(50 + s * 15, 86)
      ..cubicTo(50 + s * 14, 70, 50 + s * 12, 56, 50 + s * 11, 44)
      ..close();
    _pInk(c, lock, 0.6);
    _pLin(c, lock, Offset(50 + s * 10, 0), Offset(50 + s * 24, 0), const [0xFF4A4A5E, 0xFF101016]);
  }
  _pFill(c, Bk.poly([45, 68, 55, 68, 56, 79, 44, 79]), 0xFFD8B8A4);
  // pale narrow face, calm, a red stroke under each eye
  final face = Path()
    ..moveTo(35.5, 46)
    ..cubicTo(35, 60, 42, 72, 50, 74)
    ..cubicTo(58, 72, 65, 60, 64.5, 46)
    ..cubicTo(64, 38, 36, 38, 35.5, 46)
    ..close();
  _pSkin(c, face, const Offset(43, 52), 28, const [0xFFFFF4EA, 0xFFECD0BC, 0xFFA07864], rim: 0xFFFFFFFF);
  for (final s in const [-1.0, 1.0]) {
    _pEye(c, 50 + s * 7.6, 54, s, 0xFF2A2A34, w: 3.8, h: 1.9, tilt: 0.7);
    _pLine(c, Path()..moveTo(50 + s * 5.4, 58)..quadraticBezierTo(50 + s * 8.6, 59.6, 50 + s * 11.6, 57.4), 0xFFE0303A, 1.1);
  }
  _pLine(c, Path()..moveTo(49.4, 56)..quadraticBezierTo(48.8, 61, 50.4, 62.6), 0x70A07864, 0.6, 0.3);
  _pLine(c, Path()..moveTo(46.6, 67)..quadraticBezierTo(50, 68.2, 53.4, 66.8), 0xFF9A3A40, 0.9);

  // conical hat low over the brow: white cone, ink stroke, red seal
  final hat = Path()
    ..moveTo(50, 4)
    ..cubicTo(64, 14, 88, 36, 97, 50)
    ..quadraticBezierTo(50, 40, 3, 50)
    ..cubicTo(12, 36, 36, 14, 50, 4)
    ..close();
  _pInk(c, hat, 0.9);
  _pRad(c, hat, const Offset(38, 22), 60, const [0xFFFFFFFF, 0xFFE8E2D6, 0xFF8A8478], const [0, 0.5, 1]);
  c.save();
  c.clipPath(hat);
  for (var k = -4; k <= 4; k++) {
    _pLine(c, Path()..moveTo(50, 4)..lineTo(50 + k * 11.5, 52), 0x38807868, 0.5);
  }
  final stroke = Path()
    ..moveTo(22, 46)
    ..cubicTo(34, 30, 54, 28, 60, 18)
    ..cubicTo(60, 28, 46, 38, 30, 47)
    ..close();
  _pFill(c, stroke, 0xF016161C);
  _pFill(c, Bk.circle(63, 14.6, 1.3), 0xF016161C);
  _pHaze(c, 50, 49, 44, 3.4, 0x80302820, 2.2);
  c.restore();
  _pRim(c, hat, -1.4, -0.8, 0xFFFFFFFF, 1.2);
  _pHaze(c, 50, 47, 16, 3.2, 0x70201418, 2.0);
  final seal = Path()..addRRect(RRect.fromLTRBR(66, 30, 76, 40, const Radius.circular(1.2)));
  _pInk(c, seal, 0.5);
  _pLin(c, seal, const Offset(66, 30), const Offset(76, 40), const [0xFFFF6A6A, 0xFFE0303A, 0xFF8A1018]);
  _pLine(c, Path()..moveTo(68.4, 32.4)..lineTo(73.6, 37.6)..moveTo(73.6, 32.4)..lineTo(68.4, 37.6), 0xE0FFF4EA, 0.9);
  _pBloom(c, 71, 35, 10, 0xE0303A, 0.45);
  // ink dripping from the brush
  for (final o in const [Offset(79, 44), Offset(77.6, 52), Offset(80.4, 58)]) {
    _pFill(c, Bk.oval(o.dx, o.dy, 1.0, 1.7), 0xF016161C);
  }
}
