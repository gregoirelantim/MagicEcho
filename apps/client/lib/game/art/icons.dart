// Item and spell icons, painterly dark-fantasy style.
//
// Each icon is recorded once into a ui.Picture in a 100x100 design space.
// Small and medium sizes are served from a rasterised copy (one per size
// bucket), so the soft blurs and glows cost a single drawImageRect per frame;
// very large sizes replay the vector picture.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:game_core/data.dart';

import 'art_kit.dart';

part 'icons_legacy_roster.dart';
part 'icons_roster.dart';

const double _pi = math.pi;
// (up to 512 px: the attack button is ~270-300 px on a phone at 3x and grows
// while held; above the last bucket the icon is drawn as vectors with all
// its blurs, every frame)
const List<int> _buckets = [48, 96, 160, 256, 384, 512];

class _IconCache {
  final Map<int, ui.Picture> pics = {};
  final Map<int, ui.Image> imgs = {};
}

final Paint _imgPaint = Paint()..filterQuality = FilterQuality.medium;

double _pxScale(Canvas c) {
  final m = c.getTransform();
  final s = math.sqrt(m[0] * m[0] + m[1] * m[1]);
  final dpr = ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1.0;
  return s * dpr;
}

void _drawCached(_IconCache cache, int key, Canvas c, Rect r, void Function(Canvas) rec) {
  final pic = cache.pics[key] ??= () {
    final pr = ui.PictureRecorder();
    rec(Canvas(pr));
    return pr.endRecording();
  }();
  final px = math.max(r.width, r.height) * _pxScale(c);
  if (px > _buckets.last * 1.1) {
    c.save();
    c.translate(r.left, r.top);
    c.scale(r.width / 100, r.height / 100);
    c.drawPicture(pic);
    c.restore();
    return;
  }
  var b = 0;
  while (b < _buckets.length - 1 && _buckets[b] < px) {
    b++;
  }
  final n = _buckets[b];
  final img = cache.imgs[key * 8 + b] ??= () {
    final pr = ui.PictureRecorder();
    final cc = Canvas(pr);
    cc.scale(n / 100);
    cc.drawPicture(pic);
    final p2 = pr.endRecording();
    final im = p2.toImageSync(n, n);
    p2.dispose();
    return im;
  }();
  c.drawImageRect(img, Rect.fromLTWH(0, 0, n.toDouble(), n.toDouble()), r, _imgPaint);
}

// ============================================================== paint kit
final Paint _f = Paint()..isAntiAlias = true;
final Paint _s = Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Paint _ad = Paint()
  ..isAntiAlias = true
  ..blendMode = BlendMode.plus;

void _fill(Canvas c, Path p, int col, [double blur = 0]) {
  _f
    ..shader = null
    ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null
    ..color = Color(col);
  c.drawPath(p, _f);
  _f.maskFilter = null;
}

void _addFill(Canvas c, Path p, int col, [double blur = 0]) {
  _ad
    ..shader = null
    ..style = PaintingStyle.fill
    ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null
    ..color = Color(col);
  c.drawPath(p, _ad);
  _ad.maskFilter = null;
}

void _lin(Canvas c, Path p, double x1, double y1, double x2, double y2, List<int> cols,
    [List<double>? st]) {
  _f
    ..maskFilter = null
    ..color = const Color(0xFFFFFFFF)
    ..shader = lg(Offset(x1, y1), Offset(x2, y2), [for (final k in cols) Color(k)], st);
  c.drawPath(p, _f);
  _f.shader = null;
}

void _rad(Canvas c, Path p, double cx, double cy, double r, List<int> cols, [List<double>? st]) {
  _f
    ..maskFilter = null
    ..color = const Color(0xFFFFFFFF)
    ..shader = rg(Offset(cx, cy), r, [for (final k in cols) Color(k)], st);
  c.drawPath(p, _f);
  _f.shader = null;
}

void _line(Canvas c, Path p, int col, double w, [double blur = 0]) {
  _s
    ..shader = null
    ..blendMode = BlendMode.srcOver
    ..strokeWidth = w
    ..color = Color(col)
    ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
  c.drawPath(p, _s);
  _s.maskFilter = null;
}

void _seg(Canvas c, double x1, double y1, double x2, double y2, int col, double w, [double blur = 0]) {
  _s
    ..shader = null
    ..blendMode = BlendMode.srcOver
    ..strokeWidth = w
    ..color = Color(col)
    ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
  c.drawLine(Offset(x1, y1), Offset(x2, y2), _s);
  _s.maskFilter = null;
}

/// Additive glowing stroke: soft halo, body and hot core.
void _glowLine(Canvas c, Path p, int col, double w, [double a = 1, int? core]) {
  _s
    ..shader = null
    ..blendMode = BlendMode.plus
    ..strokeWidth = w * 3.4
    ..color = Color(withA(col, 0.2 * a))
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 1.3);
  c.drawPath(p, _s);
  _s
    ..strokeWidth = w
    ..color = Color(withA(col, 0.85 * a))
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.22);
  c.drawPath(p, _s);
  _s
    ..strokeWidth = w * 0.42
    ..color = Color(withA(core ?? lightC(col, 0.75), a))
    ..maskFilter = null;
  c.drawPath(p, _s);
  _s.blendMode = BlendMode.srcOver;
}

void _glow(Canvas c, double x, double y, double r, int col, [double a = 1]) =>
    Fx.glow(c, x, y, r, col & 0xFFFFFF, a);

void _haze(Canvas c, double x, double y, double r, int col, [double a = 0.5]) =>
    Bk.bakeGlow(c, x, y, r, col & 0xFFFFFF, a);

void _hazeOval(Canvas c, double x, double y, double rx, double ry, int col, [double a = 0.5]) {
  c.save();
  c.translate(x, y);
  c.scale(1, ry / rx);
  Bk.bakeGlow(c, 0, 0, rx, col & 0xFFFFFF, a);
  c.restore();
}

Path _sc(Path p, double cx, double cy, double s) {
  final m = Float64List(16)
    ..[0] = s
    ..[5] = s
    ..[10] = 1
    ..[15] = 1
    ..[12] = cx * (1 - s)
    ..[13] = cy * (1 - s);
  return p.transform(m);
}

Path _rr(double l, double t, double r, double b, double rad) =>
    Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));

/// Painterly shaded volume: drop shadow, key-lit gradient, soft inner
/// occlusion, lit top-left rim, coloured back rim and a thin tinted edge.
void _form(Canvas c, Path p, int base,
    {double hi = 0.38,
    double lo = 0.72,
    int rim = 0,
    double rimA = 0.7,
    bool shadow = true,
    double ox = 0.3,
    double oy = 0.22,
    double occ = 0.55}) {
  final b = p.getBounds();
  if (shadow) Bk.ao(c, p, blur: 2.6, a: 0.7, dx: 2.2, dy: 3.2, color: 0xFF020304);
  _rad(c, p, b.left + b.width * ox, b.top + b.height * oy, b.longestSide * 0.95,
      [lightC(base, hi), base, darkC(base, lo)], const [0, 0.45, 1]);
  if (occ > 0) Bk.inner(c, p, math.max(1.6, b.shortestSide * 0.08), 0xFF020406, occ);
  Bk.rim(c, p, 1.1, 1.3, withA(lightC(base, 0.7), 0.7), 1.1, 0.45);
  if (rim != 0) Bk.rim(c, p, -1.3, -1.1, withA(rim, rimA), 1.4, 0.8);
  Bk.edge(c, p, withA(darkC(base, 0.85), 0.75), 0.8);
}

/// Brushed / forged metal: banded linear sheen + rims.
void _metal(Canvas c, Path p, int base, {int rim = 0, bool shadow = true, double occ = 0.45}) {
  final b = p.getBounds();
  if (shadow) Bk.ao(c, p, blur: 2.4, a: 0.7, dx: 2, dy: 3, color: 0xFF020304);
  _lin(c, p, b.left, b.top, b.right, b.bottom, [
    lightC(base, 0.55),
    base,
    darkC(base, 0.55),
    lightC(base, 0.28),
    base,
    darkC(base, 0.72),
  ], const [
    0,
    0.22,
    0.45,
    0.58,
    0.74,
    1
  ]);
  if (occ > 0) Bk.inner(c, p, math.max(1.2, b.shortestSide * 0.07), 0xFF020406, occ);
  Bk.rim(c, p, 0.9, 1.1, withA(lightC(base, 0.85), 0.9), 1.0, 0.3);
  if (rim != 0) Bk.rim(c, p, -1.1, -1.0, withA(rim, 0.7), 1.2, 0.7);
  Bk.edge(c, p, withA(darkC(base, 0.85), 0.8), 0.7);
}

/// Thin embossed trim (gold / silver piping).
void _trim(Canvas c, Path p, int col, [double w = 2.2]) {
  _line(c, p.shift(const Offset(0.6, 0.9)), 0x99020304, w + 0.8, 0.6);
  _line(c, p, darkC(col, 0.25), w);
  _line(c, p.shift(const Offset(-0.35, -0.45)), withA(lightC(col, 0.55), 0.85), w * 0.38);
}

void _rivet(Canvas c, double x, double y, double r, [int base = 0xFF8A8E96]) {
  final p = Bk.circle(x, y, r);
  _fill(c, Bk.circle(x + 0.5, y + 0.7, r), 0x88000000, 0.5);
  _rad(c, p, x - r * 0.35, y - r * 0.4, r * 1.5, [lightC(base, 0.7), base, darkC(base, 0.6)]);
}

void _gem(Canvas c, double x, double y, double r, int col, [double glowA = 0.6]) {
  final g = Bk.poly([x, y - r, x + r * 0.85, y - r * 0.2, x + r * 0.55, y + r, x - r * 0.55, y + r, x - r * 0.85, y - r * 0.2]);
  _glow(c, x, y, r * 3, col, glowA);
  _rad(c, g, x - r * 0.3, y - r * 0.35, r * 1.5, [lightC(col, 0.7), col, darkC(col, 0.65)]);
  _fill(c, Bk.poly([x, y - r, x + r * 0.85, y - r * 0.2, x, y]), withA(lightC(col, 0.6), 0.35));
  _fill(c, Bk.poly([x - r * 0.55, y + r, x + r * 0.55, y + r, x, y]), 0x33000000);
  Bk.edge(c, g, withA(darkC(col, 0.7), 0.8), 0.6);
  Fx.flare(c, x - r * 0.3, y - r * 0.45, r * 0.9, 0xFFFFFF, 0.7);
}

void _sparks(Canvas c, ArtRng rng, int n, double cx, double cy, double rad, int col, [double len = 4]) {
  _s
    ..shader = null
    ..maskFilter = null
    ..blendMode = BlendMode.plus;
  for (var i = 0; i < n; i++) {
    final a = rng.next() * _pi * 2;
    final d = rad * (0.35 + rng.next() * 0.65);
    final x = cx + math.cos(a) * d, y = cy + math.sin(a) * d;
    final l = len * (0.5 + rng.next());
    _s
      ..strokeWidth = 0.8 + rng.next() * 0.7
      ..color = Color(withA(col, 0.5 + rng.next() * 0.5));
    c.drawLine(Offset(x, y), Offset(x + math.cos(a) * l, y + math.sin(a) * l), _s);
  }
  _s.blendMode = BlendMode.srcOver;
}

void _motes(Canvas c, ArtRng rng, int n, double cx, double cy, double rad, int col) {
  for (var i = 0; i < n; i++) {
    final a = rng.next() * _pi * 2;
    final d = rad * (0.4 + rng.next() * 0.6);
    final x = cx + math.cos(a) * d, y = cy + math.sin(a) * d;
    final r = 0.7 + rng.next() * 1.1;
    _glow(c, x, y, r * 3.2, col, 0.55);
    _addFill(c, Bk.circle(x, y, r * 0.55), withA(lightC(col, 0.7), 0.9));
  }
}

void _smoke(Canvas c, ArtRng rng, int n, double x, double y, double spread, int col, double a) {
  for (var i = 0; i < n; i++) {
    final r = 4 + rng.next() * 7;
    _fill(c, Bk.circle(x + rng.signed() * spread, y + rng.signed() * spread, r),
        withA(col, a * (0.4 + rng.next() * 0.6)), r * 0.7);
  }
}

/// Glowing carved rune glyph.
void _rune(Canvas c, double x, double y, double r, int col, [double a = 1, int kind = 0]) {
  final p = Path();
  switch (kind % 3) {
    case 0:
      p
        ..moveTo(x, y - r)
        ..lineTo(x, y + r)
        ..moveTo(x, y - r * 0.35)
        ..lineTo(x + r * 0.6, y - r * 0.85)
        ..moveTo(x, y + r * 0.1)
        ..lineTo(x - r * 0.6, y - r * 0.4);
    case 1:
      p
        ..moveTo(x - r * 0.55, y + r)
        ..lineTo(x - r * 0.55, y - r)
        ..lineTo(x + r * 0.5, y - r * 0.2)
        ..lineTo(x - r * 0.55, y + r * 0.3);
    default:
      p
        ..moveTo(x - r * 0.6, y - r)
        ..lineTo(x + r * 0.6, y + r)
        ..moveTo(x + r * 0.6, y - r)
        ..lineTo(x - r * 0.6, y + r)
        ..moveTo(x - r * 0.7, y)
        ..lineTo(x + r * 0.7, y);
  }
  _line(c, p.shift(const Offset(0.4, 0.6)), 0xAA000000, r * 0.36, 0.4);
  _glowLine(c, p, col, r * 0.24, a);
}

// --- shared painterly shapes for spells
Path? _flameP;
Path _flamePath() => _flameP ??= Path()
  ..moveTo(0, -0.5)
  ..cubicTo(0.3, -0.95, 0.62, -0.22, 1, 0)
  ..cubicTo(0.62, 0.3, 0.3, 0.9, 0, 0.5)
  ..quadraticBezierTo(-0.45, 0, 0, -0.5)
  ..close();

/// Flame tongue whose round base sits at (x,y) and whose tip points along [ang].
void _flame(Canvas c, double x, double y, double ang, double len, double wid,
    {int outer = 0xFFB0281A, int mid = 0xFFFF7A24, int core = 0xFFFFE6A8}) {
  final base = _flamePath();
  final ca = math.cos(ang), sa = math.sin(ang);
  Float64List m(double sx, double sy, double ox) => Float64List(16)
    ..[0] = ca * sx
    ..[1] = sa * sx
    ..[4] = -sa * sy
    ..[5] = ca * sy
    ..[10] = 1
    ..[15] = 1
    ..[12] = x + ca * ox
    ..[13] = y + sa * ox;
  _fill(c, base.transform(m(len, wid, 0)), withA(outer, 0.85), math.max(0.6, wid * 0.09));
  _addFill(c, base.transform(m(len * 0.8, wid * 0.62, -len * 0.04)), withA(mid, 0.9), math.max(0.5, wid * 0.1));
  _addFill(c, base.transform(m(len * 0.5, wid * 0.32, -len * 0.08)), core, math.max(0.4, wid * 0.06));
}

/// Soft painterly brush strokes (backdrop texture).
void _brush(Canvas c, int seed, int light) {
  final rng = ArtRng(seed);
  for (var k = 0; k < 5; k++) {
    final x = 15 + rng.next() * 70, y = 15 + rng.next() * 70;
    final a = -0.7 + rng.signed() * 0.35;
    final l = 22 + rng.next() * 30;
    final p = Path()
      ..moveTo(x - math.cos(a) * l / 2, y - math.sin(a) * l / 2)
      ..quadraticBezierTo(x + rng.signed() * 6, y + rng.signed() * 6, x + math.cos(a) * l / 2, y + math.sin(a) * l / 2);
    _line(c, p, k.isEven ? withA(light, 0.035) : 0x22000000, 7 + rng.next() * 9, 3.5);
  }
}

/// Faceted ice crystal from base (x1,y1) to tip (x2,y2).
void _ice(Canvas c, double x1, double y1, double x2, double y2, double w,
    {int col = 0xFF8CCCEE, double glowA = 0.45, bool shadow = true}) {
  final dx = x2 - x1, dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  final nx = -dy / len, ny = dx / len;
  final mx = x1 + dx * 0.3, my = y1 + dy * 0.3;
  final bx = x1 - dx * 0.07, by = y1 - dy * 0.07;
  final full = Bk.poly([bx, by, mx + nx * w, my + ny * w, x2, y2, mx - nx * w, my - ny * w]);
  if (shadow) Bk.ao(c, full, blur: 2.2, a: 0.6, dx: 2, dy: 3);
  _fill(c, full, withA(darkC(col, 0.45), 0.95));
  final a = Bk.poly([bx, by, mx + nx * w, my + ny * w, x2, y2]);
  final b = Bk.poly([bx, by, mx - nx * w, my - ny * w, x2, y2]);
  final lightSide = (nx * -0.6 + ny * -0.8) > 0;
  _lin(c, lightSide ? a : b, bx, by, x2, y2, [lightC(col, 0.65), lightC(col, 0.2), col]);
  _lin(c, lightSide ? b : a, bx, by, x2, y2, [col, darkC(col, 0.35), darkC(col, 0.6)]);
  _seg(c, bx, by, x2, y2, withA(0xFFFFFFFF, 0.55), 0.8);
  Bk.edge(c, full, withA(lightC(col, 0.8), 0.75), 0.7);
  _glow(c, x1 + dx * 0.55, y1 + dy * 0.55, w * 2.4, col, glowA);
  _glow(c, x2, y2, w * 0.9, 0xFFFFFFFF, 0.6);
}

/// Arrow with silver shaft, fletching and a glowing head (tail -> tip).
void _arrow(Canvas c, double x1, double y1, double x2, double y2, int glow, {double s = 1, bool trail = true}) {
  final dx = x2 - x1, dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  final ux = dx / len, uy = dy / len;
  final nx = -uy, ny = ux;
  if (trail) {
    final tp = Path()
      ..moveTo(x1 - ux * 16 * s, y1 - uy * 16 * s)
      ..lineTo(x2 - ux * 8 * s, y2 - uy * 8 * s);
    _glowLine(c, tp, glow, 2.2 * s, 0.55);
  }
  _seg(c, x1 + 1, y1 + 1.5, x2 + 1, y2 + 1.5, 0x88000000, 3.2 * s, 1);
  _seg(c, x1, y1, x2 - ux * 6 * s, y2 - uy * 6 * s, 0xFF3A3430, 2.6 * s);
  _seg(c, x1, y1, x2 - ux * 6 * s, y2 - uy * 6 * s, 0xFFB8BEC4, 1.3 * s);
  // fletching
  for (final sd in [-1.0, 1.0]) {
    final f = Path()
      ..moveTo(x1 + ux * 2 * s, y1 + uy * 2 * s)
      ..lineTo(x1 + ux * 11 * s + nx * sd * 0.8 * s, y1 + uy * 11 * s + ny * sd * 0.8 * s)
      ..lineTo(x1 + ux * 6 * s + nx * sd * 5 * s, y1 + uy * 6 * s + ny * sd * 5 * s)
      ..lineTo(x1 - ux * 1 * s + nx * sd * 5.5 * s, y1 - uy * 1 * s + ny * sd * 5.5 * s)
      ..close();
    _form(c, f, 0xFF2E5A5C, shadow: false, occ: 0.3);
  }
  // head
  final hx = x2 - ux * 9 * s, hy = y2 - uy * 9 * s;
  final head = Bk.poly([x2, y2, hx + nx * 4.2 * s, hy + ny * 4.2 * s, hx + ux * 2 * s, hy + uy * 2 * s, hx - nx * 4.2 * s, hy - ny * 4.2 * s]);
  _glow(c, x2 - ux * 4 * s, y2 - uy * 4 * s, 12 * s, glow, 0.75);
  _fill(c, head, lightC(glow, 0.55));
  _addFill(c, head, withA(glow, 0.6));
  Bk.edge(c, head, withA(0xFFFFFFFF, 0.8), 0.6);
}

// ============================================================== items
class ItemIcons {
  static final _IconCache _cache = _IconCache();

  static void paint(Canvas c, Rect r, int itemIndex) {
    final ok = itemIndex >= 0 && itemIndex < Items.all.length;
    final key = ok ? itemIndex : -1;
    _drawCached(_cache, key, c, r, (cc) => _item(cc, key));
  }

  static const List<int> _rar = [0xFFAEB8C4, 0xFF4A8CFF, 0xFFA45CFF];

  static final Paint _pp = Paint()..isAntiAlias = true;
  static final Paint _ps = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt;

  /// Small roman-numeral level pips (I / II / III) in the bottom-right corner.
  static void paintAugmentLevel(Canvas c, Rect r, int level) {
    if (level <= 0) return;
    final n = level.clamp(1, 3);
    final u = r.shortestSide / 100;
    final gap = 9.5 * u;
    final pw = (12 + (n - 1) * 9.5) * u + 9 * u;
    final ph = 27 * u;
    final pr = Rect.fromLTWH(r.right - pw - 2 * u, r.bottom - ph - 2 * u, pw, ph);
    final rr = RRect.fromRectAndRadius(pr, Radius.circular(6 * u));
    _pp
      ..shader = null
      ..color = const Color(0x99000000);
    c.drawRRect(rr.shift(Offset(0, 1.6 * u)), _pp);
    _pp.color = const Color(0xF0120E0A);
    c.drawRRect(rr, _pp);
    _pp.color = const Color(0xFF2A2116);
    c.drawRRect(rr.deflate(2.2 * u), _pp);
    _ps
      ..strokeWidth = math.max(0.8, 1.6 * u)
      ..color = const Color(0xFFB8924A);
    c.drawRRect(rr.deflate(0.8 * u), _ps);
    final x0 = pr.center.dx - (n - 1) * gap / 2;
    final top = pr.top + 7 * u, bot = pr.bottom - 7 * u;
    // shadow pass then gold pass
    for (var pass = 0; pass < 2; pass++) {
      final o = pass == 0 ? 1.0 * u : 0.0;
      _ps
        ..color = pass == 0 ? const Color(0xCC000000) : const Color(0xFFF2CE7A)
        ..strokeWidth = math.max(1.0, 4.2 * u);
      for (var i = 0; i < n; i++) {
        final x = x0 + i * gap;
        c.drawLine(Offset(x + o, top + o), Offset(x + o, bot + o), _ps);
      }
      _ps.strokeWidth = math.max(0.8, 2.2 * u);
      final sl = x0 - 3.8 * u, sr = x0 + (n - 1) * gap + 3.8 * u;
      c.drawLine(Offset(sl + o, top + o), Offset(sr + o, top + o), _ps);
      c.drawLine(Offset(sl + o, bot + o), Offset(sr + o, bot + o), _ps);
    }
    _ps
      ..color = const Color(0xAAFFF4D0)
      ..strokeWidth = math.max(0.6, 1.2 * u);
    for (var i = 0; i < n; i++) {
      final x = x0 + i * gap - 1.0 * u;
      c.drawLine(Offset(x, top + 1.5 * u), Offset(x, bot - 1.5 * u), _ps);
    }
  }

  static void _item(Canvas c, int i) {
    final it = i >= 0 && i < Items.all.length ? Items.all[i] : null;
    final id = it?.id ?? '';
    final rar = _rar[(it?.rarity.index ?? 0).clamp(0, 2)];
    if (it != null && (it.isAugment || id.startsWith('aug_'))) {
      _augment(c, id);
      return;
    }
    final rng = ArtRng(i * 31 + 7);
    switch (id) {
      case 'robe':
        _bg(c, rar, 0xFF8C6CD8);
        _robe(c, rar);
      case 'runic_mail':
        _bg(c, rar, 0xFF4A9CFF);
        _mail(c, rar);
      case 'aegis':
        _bg(c, rar, 0xFFA45CFF);
        _aegis(c, rar);
      case 'owl_eye':
        _bg(c, rar, 0xFFFFA030);
        _owlEye(c, rar);
      case 'astral_lens':
        _bg(c, rar, 0xFF5A8CFF);
        _lens(c, rar);
      case 'focus':
        _bg(c, rar, 0xFFB8D0E0);
        _focus(c, rar, false);
      case 'precision_crystal':
        _bg(c, rar, 0xFF3A86FF);
        _focus(c, rar, true);
      case 'grimoire_1':
        _bg(c, rar, 0xFFD8A04A);
        _book(c, rar, 0xFF4A3628, 0xFF7A7068, 0xFFD8A04A, 1);
      case 'grimoire_2':
        _bg(c, rar, 0xFF4A9CFF);
        _book(c, rar, 0xFF1C2A44, 0xFFA8B0BC, 0xFF4A9CFF, 2);
      case 'grimoire_3':
        _bg(c, rar, 0xFFB05CFF);
        _book(c, rar, 0xFF20161E, 0xFFB8924A, 0xFFB45CFF, 3);
      case 'wind_boots':
        _bg(c, rar, 0xFFB8C8D0);
        _boot(c, rar, false);
      case 'storm_boots':
        _bg(c, rar, 0xFF4A9CFF);
        _boot(c, rar, true);
      case 'hourglass':
        _bg(c, rar, 0xFFD8C090);
        _hourglass(c, rar, false);
      case 'golden_hourglass':
        _bg(c, rar, 0xFFFFC24A);
        _hourglass(c, rar, true);
      case 'heal_potion':
        _bg(c, rar, 0xFFFF3030);
        _healPotion(c, rar);
      case 'shield_potion':
        _bg(c, rar, 0xFFF0E8D0);
        _shieldPotion(c, rar);
      case 'mana_potion':
        _bg(c, rar, 0xFF3D7BFF);
        _manaPotion(c, rar);
      default:
        _bg(c, rar, 0xFF5CF2E6);
        _relic(c, rar);
    }
    final ri = it?.rarity.index ?? 0;
    if (ri >= 1) _motes(c, rng, 2 + ri * 2, 50, 50, 42, rar);
  }

  /// Soft round dark vignette backdrop (no hard frame), rarity-tinted.
  static void _bg(Canvas c, int rar, int acc) {
    final p = Bk.circle(50, 50, 50);
    final mid = mixC(0xF41A2026, (acc & 0xFFFFFF) | 0xF4000000, 0.1);
    _rad(c, p, 48, 46, 50, [mid, 0xEE0C1014, 0x8A080B0E, 0x00060809], const [0, 0.55, 0.82, 1]);
    c.save();
    c.clipPath(Bk.circle(50, 50, 44));
    _brush(c, acc & 0xFFFF, lightC(acc, 0.5));
    c.restore();
    _haze(c, 32, 26, 40, 0xFFC8D2DC, 0.07);
    _haze(c, 52, 50, 36, acc, 0.24);
    _hazeOval(c, 50, 82, 34, 9, rar, rar == _rar[0] ? 0.16 : 0.32);
  }

  // -------------------------------------------------------------- armour
  static void _robe(Canvas c, int rar) {
    final p = Path()
      ..moveTo(41, 16)
      ..quadraticBezierTo(50, 22, 59, 16)
      ..lineTo(71, 20)
      ..quadraticBezierTo(81, 24, 85, 37)
      ..lineTo(90, 60)
      ..lineTo(78, 63)
      ..lineTo(71, 44)
      ..lineTo(75, 85)
      ..quadraticBezierTo(63, 90, 51, 86)
      ..quadraticBezierTo(38, 90, 25, 85)
      ..lineTo(29, 44)
      ..lineTo(22, 63)
      ..lineTo(10, 60)
      ..lineTo(15, 37)
      ..quadraticBezierTo(19, 24, 29, 20)
      ..close();
    _form(c, p, 0xFF403650, rim: rar, hi: 0.32);
    c.save();
    c.clipPath(p);
    const folds = [
      [40.0, 52.0, 35.0, 88.0],
      [50.0, 57.0, 51.0, 90.0],
      [60.0, 52.0, 66.0, 88.0],
      [21.0, 42.0, 16.0, 62.0],
      [79.0, 42.0, 84.0, 62.0],
      [44.0, 22.0, 40.0, 44.0],
    ];
    for (final f in folds) {
      final fp = Path()
        ..moveTo(f[0], f[1])
        ..quadraticBezierTo((f[0] + f[2]) / 2 + 3, (f[1] + f[3]) / 2, f[2], f[3]);
      _line(c, fp, 0x80050608, 4.6, 2.0);
      _line(c, fp.shift(const Offset(-2.8, -0.5)), 0x30D8D0EA, 1.6, 0.9);
    }
    Bk.grain(c, p, ArtRng(4), 160, 0.3, 0.9, 0xFF000000, 0.2);
    c.restore();
    const gold = 0xFF8E7446;
    _trim(c, Path()
      ..moveTo(41, 16)
      ..lineTo(50, 36)
      ..lineTo(59, 16), gold);
    _trim(c, Path()
      ..moveTo(26, 82)
      ..quadraticBezierTo(38, 87, 51, 83)
      ..quadraticBezierTo(63, 87, 74.5, 82), gold);
    _trim(c, Path()
      ..moveTo(11, 57.5)
      ..lineTo(22.5, 60.5), gold);
    _trim(c, Path()
      ..moveTo(77.5, 60.5)
      ..lineTo(89, 57.5), gold);
    final belt = Path()
      ..moveTo(28.6, 46)
      ..quadraticBezierTo(50, 51, 71.4, 46)
      ..lineTo(71.8, 52.5)
      ..quadraticBezierTo(50, 57.5, 28.2, 52.5)
      ..close();
    _form(c, belt, 0xFF2C2119, shadow: false, hi: 0.25, occ: 0.3);
    final buckle = _rr(45.5, 48.5, 54.5, 56, 1.4);
    _metal(c, buckle, 0xFF8E7446, shadow: false, occ: 0);
    _fill(c, _rr(48, 50.6, 52, 54, 0.8), 0xFF2C2119);
    _rune(c, 50, 70, 6.5, 0xFFB49CFF, 0.85, 1);
  }

  static void _mail(Canvas c, int rar) {
    const steel = 0xFF5C6570;
    final plate = Path()
      ..moveTo(31, 25)
      ..quadraticBezierTo(50, 34, 69, 25)
      ..lineTo(78, 33)
      ..lineTo(77, 54)
      ..quadraticBezierTo(73, 77, 50, 87)
      ..quadraticBezierTo(27, 77, 23, 54)
      ..lineTo(22, 33)
      ..close();
    // chain mail skirt peeking below
    final skirt = Path()
      ..moveTo(30, 70)
      ..lineTo(70, 70)
      ..lineTo(73, 86)
      ..quadraticBezierTo(50, 94, 27, 86)
      ..close();
    _form(c, skirt, 0xFF3A4048, occ: 0.4);
    c.save();
    c.clipPath(skirt);
    for (var y = 70.0; y < 94; y += 3) {
      for (var x = 26.0 + (y % 6 == 1 ? 1.5 : 0); x < 76; x += 3) {
        _line(c, Bk.circle(x, y, 1.2), 0x66A8B4C0, 0.5);
      }
    }
    c.restore();
    _metal(c, plate, steel, rim: rar);
    c.save();
    c.clipPath(plate);
    _seg(c, 50.6, 33, 50.6, 86, 0x77000000, 2.2, 0.8);
    _seg(c, 49.4, 33, 49.4, 86, 0x40E8F0F8, 0.8);
    for (final y in [61.0, 71.0]) {
      final lp = Path()
        ..moveTo(20, y)
        ..quadraticBezierTo(50, y + 9, 80, y);
      _line(c, lp, 0x99050608, 1.8);
      _line(c, lp.shift(const Offset(0, 1.4)), 0x44D8E4EE, 0.8);
    }
    final rng = ArtRng(9);
    for (var k = 0; k < 9; k++) {
      final x = 26 + rng.next() * 48, y = 34 + rng.next() * 44;
      _seg(c, x, y, x + rng.signed() * 4, y + rng.next() * 3, 0x33E8F0F8, 0.5);
    }
    Bk.grain(c, plate, ArtRng(3), 90, 0.3, 0.9, 0xFF000000, 0.22);
    c.restore();
    _rune(c, 39, 46, 5.2, 0xFF4A9CFF, 1, 0);
    _rune(c, 61, 46, 5.2, 0xFF4A9CFF, 1, 1);
    _rune(c, 50, 64, 4.4, 0xFF4A9CFF, 0.9, 2);
    for (final sx in [-1.0, 1.0]) {
      final cx = 50 + sx * 27;
      final pp = Path()..addOval(Rect.fromCenter(center: Offset(cx, 30), width: 28, height: 21));
      _metal(c, pp, 0xFF68717C, rim: rar);
      final pp2 = Path()..addArc(Rect.fromCenter(center: Offset(cx, 34), width: 24, height: 16), 0.25, _pi - 0.5);
      _line(c, pp2, 0x99050608, 1.5);
      _line(c, pp2.shift(const Offset(0, 1.2)), 0x40E0E8F0, 0.7);
      _rivet(c, cx - sx * 7, 27, 1.5);
      _rivet(c, cx + sx * 6, 27, 1.5);
    }
  }

  static void _aegis(Canvas c, int rar) {
    final sh = Path()
      ..moveTo(50, 11)
      ..quadraticBezierTo(66, 18, 82, 17)
      ..quadraticBezierTo(85, 50, 76, 66)
      ..quadraticBezierTo(66, 82, 50, 91)
      ..quadraticBezierTo(34, 82, 24, 66)
      ..quadraticBezierTo(15, 50, 18, 17)
      ..quadraticBezierTo(34, 18, 50, 11)
      ..close();
    _metal(c, sh, 0xFF4E525E, rim: rar);
    final inner = _sc(sh, 50, 50, 0.8);
    _form(c, inner, 0xFF2A2036, shadow: false, hi: 0.3, occ: 0.7);
    c.save();
    c.clipPath(inner);
    Bk.grain(c, inner, ArtRng(21), 120, 0.3, 1.0, 0xFF000000, 0.25);
    _haze(c, 50, 50, 26, 0xFF9A4CFF, 0.3);
    c.restore();
    _trim(c, _sc(sh, 50, 50, 0.72), 0xFFA08450, 1.6);
    // radiant star emblem
    final star = Bk.star(50, 50, 22, 5.5, -_pi / 2, 4);
    _metal(c, star, 0xFFA8864A, occ: 0.25);
    final star2 = Bk.star(50, 50, 13, 4, -_pi / 4, 4);
    _metal(c, star2, 0xFF8A6C3A, shadow: false, occ: 0.2);
    _gem(c, 50, 50, 6, 0xFF9A4CFF, 0.85);
    for (final p in [const Offset(30, 24), const Offset(70, 24), const Offset(50, 82)]) {
      _rivet(c, p.dx, p.dy, 1.8);
    }
    // battle scratches
    _seg(c, 30, 60, 40, 54, 0x55E0E4EA, 0.6);
    _seg(c, 62, 30, 68, 38, 0x55E0E4EA, 0.6);
  }

  // -------------------------------------------------------------- vision / aim
  static void _owlEye(Canvas c, int rar) {
    // chain loop
    _line(c, Bk.circle(50, 18, 5), 0xFF2A2018, 3.4);
    _line(c, Bk.circle(50, 18, 5), 0xFF8A6C42, 1.8);
    _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(50, 18), radius: 5), 3.4, 1.4), 0xAAFFE6B0, 0.7);
    for (final sx in [-1.0, 1.0]) {
      final tuft = Path()
        ..moveTo(50 + sx * 10, 36)
        ..quadraticBezierTo(50 + sx * 24, 24, 50 + sx * 31, 10)
        ..quadraticBezierTo(50 + sx * 28, 30, 50 + sx * 24, 42)
        ..close();
      _form(c, tuft, 0xFF3E3024, rim: rar);
      c.save();
      c.clipPath(tuft);
      for (var k = 0; k < 4; k++) {
        _seg(c, 50 + sx * (14 + k * 3.0), 36, 50 + sx * (24 + k * 2.0), 18 + k * 3.0, 0x44000000, 0.8);
      }
      c.restore();
    }
    final d = Bk.circle(50, 57, 27);
    _metal(c, d, 0xFF725634, rim: rar);
    final d2 = Bk.circle(50, 57, 21);
    _form(c, d2, 0xFF2C2218, shadow: false, occ: 0.6);
    for (var k = 0; k < 24; k++) {
      final a = k / 24 * _pi * 2;
      _seg(c, 50 + math.cos(a) * 15.5, 57 + math.sin(a) * 15.5, 50 + math.cos(a + 0.12) * 20.5,
          57 + math.sin(a + 0.12) * 20.5, k.isEven ? 0x664A3A2A : 0x40000000, 1.4);
    }
    final eye = Path()
      ..moveTo(32, 57)
      ..quadraticBezierTo(50, 40, 68, 57)
      ..quadraticBezierTo(50, 74, 32, 57)
      ..close();
    _fill(c, eye, 0xFF0E0906);
    _glow(c, 50, 57, 24, 0xFFFF9A20, 0.5);
    final iris = Bk.circle(50, 57, 10.5);
    _rad(c, iris, 47, 53, 13, [0xFFFFE89A, 0xFFE89A2A, 0xFF8A3A0C, 0xFF3A1404], const [0, 0.35, 0.75, 1]);
    _fill(c, Bk.oval(50, 57, 2.3, 8.6), 0xFF080404);
    Bk.spec(c, 46.5, 52.5, 2.8, 2.0, 0.95);
    Bk.edge(c, eye, 0x885A3A1A, 0.8);
  }

  static void _lens(Canvas c, int rar) {
    final h = Bk.poly([58, 60, 64, 55, 89, 82, 83, 88]);
    _form(c, h, 0xFF3A2A20, rim: rar);
    for (final t in [0.3, 0.75]) {
      final x = 61 + 25 * t, y = 57.5 + 27.5 * t;
      final band = Bk.poly([x - 4.5, y + 3.5, x + 2.5, y - 4.0, x + 4.5, y - 2.0, x - 2.5, y + 5.5]);
      _metal(c, band, 0xFF9A7C46, shadow: false, occ: 0);
    }
    final outer = Bk.circle(42, 42, 27);
    final inner = Bk.circle(42, 42, 20.5);
    final ring = Path.combine(PathOperation.difference, outer, inner);
    _metal(c, ring, 0xFF8E7442, rim: rar);
    _rad(c, inner, 35, 35, 27, [0xFF4A86D0, 0xFF183462, 0xFF060C1C], const [0, 0.5, 1]);
    c.save();
    c.clipPath(inner);
    _haze(c, 47, 47, 15, 0xFF7A5CFF, 0.35);
    final rng = ArtRng(8);
    for (var k = 0; k < 22; k++) {
      final x = 22 + rng.next() * 40, y = 22 + rng.next() * 40;
      _addFill(c, Bk.circle(x, y, 0.4 + rng.next() * 0.6), withA(0xFFDDEEFF, 0.4 + rng.next() * 0.6));
    }
    Fx.flare(c, 46, 38, 10, 0xD8ECFF, 0.95);
    Fx.flare(c, 36, 50, 5, 0xA8C8FF, 0.7, 0.4);
    _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(42, 42), radius: 17), 3.5, 1.3), 0x66FFFFFF, 1.6, 0.6);
    Bk.inner(c, inner, 3, 0xFF000000, 0.7);
    c.restore();
  }

  static void _focus(Canvas c, int rar, bool precision) {
    final col = precision ? 0xFF3A7CD8 : 0xFFA8B8C6;
    final gl = precision ? 0xFF4A9CFF : 0xFFCFE4F0;
    // targeting ring behind
    final ring = Bk.circle(50, 46, 31);
    if (precision) {
      _glowLine(c, ring, gl, 1.1, 0.55);
      for (var k = 0; k < 4; k++) {
        final a = k * _pi / 2;
        final p = Path()
          ..moveTo(50 + math.cos(a) * 26, 46 + math.sin(a) * 26)
          ..lineTo(50 + math.cos(a) * 38, 46 + math.sin(a) * 38);
        _glowLine(c, p, gl, 1.5, 0.8);
      }
    } else {
      _line(c, ring, 0x55B8C8D4, 1.0);
      for (var k = 0; k < 8; k++) {
        final a = k * _pi / 4;
        _seg(c, 50 + math.cos(a) * 29, 46 + math.sin(a) * 29, 50 + math.cos(a) * 33, 46 + math.sin(a) * 33,
            0x77B8C8D4, 1.0);
      }
    }
    // claw stand
    final base = Bk.oval(50, 83, 15, 5);
    _metal(c, base, 0xFF4A4C52);
    for (final sx in [-1.0, 1.0]) {
      final pr = Path()
        ..moveTo(50 + sx * 10, 82)
        ..quadraticBezierTo(50 + sx * 17, 70, 50 + sx * 12, 60);
      _line(c, pr, 0xFF16181C, 4.2);
      _line(c, pr, 0xFF5A5E66, 2.6);
      _line(c, pr.shift(const Offset(-0.6, -0.4)), 0x66E0E4EA, 0.7);
    }
    // crystal
    final cr = Bk.poly([50, 10, 62, 28, 61, 64, 50, 76, 39, 64, 38, 28]);
    Bk.ao(c, cr, blur: 3, a: 0.6, dx: 2, dy: 3);
    _fill(c, cr, withA(darkC(col, 0.5), 0.96));
    _lin(c, Bk.poly([50, 10, 38, 28, 39, 64, 50, 76]), 38, 10, 50, 76, [lightC(col, 0.7), lightC(col, 0.2), col]);
    _lin(c, Bk.poly([50, 10, 62, 28, 61, 64, 50, 76]), 50, 10, 62, 76, [lightC(col, 0.2), col, darkC(col, 0.5)]);
    _fill(c, Bk.poly([50, 10, 44, 22, 50, 70, 56, 22]), withA(0xFFFFFFFF, 0.14));
    _glow(c, 50, 48, 20, gl, precision ? 0.7 : 0.45);
    _seg(c, 50, 12, 50, 74, 0x66FFFFFF, 0.7);
    Bk.edge(c, cr, withA(lightC(col, 0.8), 0.75), 0.8);
    Bk.rim(c, cr, -1.2, -1.0, withA(rar, 0.7), 1.3, 0.7);
    // front prong
    final fp = Path()
      ..moveTo(50, 85)
      ..quadraticBezierTo(51, 76, 50, 68);
    _line(c, fp, 0xFF16181C, 4.4);
    _line(c, fp, 0xFF62666E, 2.8);
    Fx.flare(c, 46, 20, 8, 0xFFFFFF, 0.9);
    if (precision) {
      _seg(c, 50, 38, 50, 58, withA(gl, 0.6), 0.8);
      _seg(c, 40, 48, 60, 48, withA(gl, 0.6), 0.8);
      _glow(c, 50, 48, 5, 0xFFFFFFFF, 0.8);
    }
  }

  // -------------------------------------------------------------- power
  static void _book(Canvas c, int rar, int leather, int corner, int glow, int tier) {
    final pages = Bk.poly([72, 16, 79, 21, 86, 80, 80, 78]);
    _lin(c, pages, 72, 16, 86, 80, [0xFFC8B894, 0xFF7A6C50]);
    c.save();
    c.clipPath(pages);
    for (var k = 0; k < 10; k++) {
      final t = k / 10;
      _seg(c, 72 + 7 * t, 16 + 5 * t, 80 + 6 * t, 78 + 2 * t, 0x30000000, 0.5);
    }
    c.restore();
    final spine = Bk.poly([24, 22, 17, 27, 25, 91, 32, 86]);
    _form(c, spine, darkC(leather, 0.25), shadow: true, occ: 0.4);
    final cover = Bk.poly([24, 22, 72, 16, 80, 78, 32, 86]);
    _form(c, cover, leather, rim: rar, hi: 0.3);
    c.save();
    c.clipPath(cover);
    Bk.grain(c, cover, ArtRng(tier * 13), 200, 0.3, 1.0, 0xFF000000, 0.22);
    Bk.grain(c, cover, ArtRng(tier * 7), 40, 0.4, 1.2, 0xFFFFFFFF, 0.05);
    c.restore();
    final inset = _sc(cover, 52, 51, 0.8);
    _line(c, inset.shift(const Offset(0.6, 0.8)), 0x55FFFFFF, 0.7);
    _line(c, inset, 0xAA050505, 1.3);
    if (tier >= 2) _trim(c, _sc(cover, 52, 51, 0.86), corner, 1.2);
    // metal corners
    for (final cc in const [
      [24.0, 22.0, 1.0, 0.0],
      [72.0, 16.0, -1.0, 0.0],
      [80.0, 78.0, -1.0, 1.0],
      [32.0, 86.0, 1.0, 1.0],
    ]) {
      final x = cc[0], y = cc[1];
      final dx = cc[2] * 10, dy = cc[3] == 0 ? 10.0 : -10.0;
      final tri = Bk.poly([x, y, x + dx, y + (cc[3] == 0 ? -1.2 : 1.0), x + (cc[2] > 0 ? 1.2 : -1.2), y + dy]);
      _metal(c, tri, corner, shadow: false, occ: 0);
    }
    // clasp
    final clasp = Bk.poly([73, 45, 84, 44, 84.6, 53, 74, 54]);
    _metal(c, clasp, corner, occ: 0.2);
    _rivet(c, 80, 48.8, 1.3, corner);
    // emblem
    const ex = 52.0, ey = 51.0;
    _glow(c, ex, ey, 16 + tier * 5.0, glow, 0.25 + tier * 0.15);
    final medal = Bk.circle(ex, ey, 12);
    _metal(c, medal, corner, shadow: false, occ: 0.3);
    final well = Bk.circle(ex, ey, 9);
    _rad(c, well, ex, ey, 10, [withA(glow, 0.5 + tier * 0.1), 0xFF0A0A0E], const [0, 1]);
    switch (tier) {
      case 1:
        _rune(c, ex, ey, 5.5, glow, 0.75, 0);
      case 2:
        _glowLine(c, Bk.circle(ex, ey, 5.5), glow, 1.1, 0.9);
        _rune(c, ex, ey, 4.0, glow, 1, 2);
      default:
        final eye = Path()
          ..moveTo(ex - 7, ey)
          ..quadraticBezierTo(ex, ey - 6.5, ex + 7, ey)
          ..quadraticBezierTo(ex, ey + 6.5, ex - 7, ey)
          ..close();
        _addFill(c, eye, withA(glow, 0.7));
        _fill(c, Bk.oval(ex, ey, 1.5, 4.2), 0xFF0A0610);
        _glowLine(c, eye, glow, 0.9, 1);
        for (var k = 0; k < 8; k++) {
          final a = k * _pi / 4;
          final p = Path()
            ..moveTo(ex + math.cos(a) * 14, ey + math.sin(a) * 14)
            ..lineTo(ex + math.cos(a) * 19, ey + math.sin(a) * 19);
          _glowLine(c, p, glow, 0.9, 0.6);
        }
    }
  }

  // -------------------------------------------------------------- speed
  static void _boot(Canvas c, int rar, bool storm) {
    final leather = storm ? 0xFF2C2A34 : 0xFF4E3A2A;
    if (!storm) {
      // wind streaks behind
      for (var k = 0; k < 3; k++) {
        final y = 38.0 + k * 14;
        final p = Path()
          ..moveTo(8, y + 4)
          ..quadraticBezierTo(18, y - 2, 30, y);
        _glowLine(c, p, 0xFFB8D0DC, 1.1, 0.45);
      }
    } else {
      final bolt = Bk.poly([14, 20, 26, 40, 21, 42, 32, 62, 18, 44, 23, 42], close: false);
      _glowLine(c, bolt, 0xFF5AA8FF, 1.6, 1, 0xFFEAF6FF);
      final bolt2 = Bk.poly([86, 16, 80, 28, 84, 29, 76, 40], close: false);
      _glowLine(c, bolt2, 0xFF5AA8FF, 1.2, 0.8, 0xFFEAF6FF);
    }
    final boot = Path()
      ..moveTo(33, 15)
      ..lineTo(60, 15)
      ..lineTo(60.5, 52)
      ..quadraticBezierTo(62, 60, 72, 62)
      ..lineTo(82, 66)
      ..quadraticBezierTo(91, 70, 89, 80)
      ..lineTo(87, 84)
      ..lineTo(30, 84)
      ..quadraticBezierTo(27, 74, 32, 64)
      ..close();
    _form(c, boot, leather, rim: rar, hi: 0.3);
    c.save();
    c.clipPath(boot);
    Bk.grain(c, boot, ArtRng(storm ? 2 : 5), 160, 0.3, 1.0, 0xFF000000, 0.2);
    for (final f in const [
      [36.0, 30.0, 40.0, 60.0],
      [54.0, 28.0, 56.0, 50.0],
    ]) {
      final fp = Path()
        ..moveTo(f[0], f[1])
        ..quadraticBezierTo(f[0] - 2, (f[1] + f[3]) / 2, f[2], f[3]);
      _line(c, fp, 0x66000000, 2.6, 1.2);
      _line(c, fp.shift(const Offset(-1.6, 0)), 0x22FFFFFF, 1.0, 0.6);
    }
    c.restore();
    // cuff fold
    final cuff = Bk.poly([31, 13, 62, 13, 62.5, 24, 31.5, 25]);
    _form(c, cuff, lightC(leather, 0.08), shadow: true, hi: 0.35, occ: 0.4);
    // sole + heel
    final sole = Path()
      ..moveTo(29.5, 80)
      ..lineTo(88.5, 80)
      ..lineTo(87, 86)
      ..lineTo(30, 86)
      ..close();
    _form(c, sole, 0xFF1A1512, shadow: false, occ: 0.2);
    // laces
    for (var k = 0; k < 4; k++) {
      final y = 30.0 + k * 7;
      _seg(c, 55, y, 62, y + 5, 0xFFB8A88A, 1.0);
      _seg(c, 62, y, 55, y + 5, 0xFF8A7A5E, 1.0);
    }
    if (storm) {
      final greave = Path()
        ..moveTo(38, 26)
        ..lineTo(61, 26)
        ..lineTo(61.5, 54)
        ..quadraticBezierTo(50, 60, 40, 56)
        ..close();
      _metal(c, greave, 0xFF5E6874, rim: rar);
      _rune(c, 50, 41, 6, 0xFF5AA8FF, 1, 2);
      final cap = Path()
        ..moveTo(70, 63)
        ..lineTo(82, 66.5)
        ..quadraticBezierTo(90, 70, 88.6, 79.5)
        ..lineTo(72, 79.5)
        ..close();
      _metal(c, cap, 0xFF5E6874, shadow: false);
      _glow(c, 26, 42, 16, 0xFF5AA8FF, 0.35);
    } else {
      // feather at the heel
      for (var k = 0; k < 3; k++) {
        final lf = Bk.leaf(33, 30 + k * 5.0, _pi + 0.5 - k * 0.35, 22 - k * 3.0, 4.2);
        _form(c, lf, 0xFF9AA2A8, shadow: k == 0, rim: rar, occ: 0.25);
        final a = _pi + 0.5 - k * 0.35;
        _seg(c, 33, 30 + k * 5.0, 33 + math.cos(a) * 18, 30 + k * 5.0 + math.sin(a) * 18, 0x66303438, 0.6);
      }
    }
  }

  // -------------------------------------------------------------- cooldown
  static void _hourglass(Canvas c, int rar, bool golden) {
    final frame = golden ? 0xFFA8843E : 0xFF4A3424;
    final sand = golden ? 0xFFFFCE6A : 0xFFC8B08A;
    // back posts
    _seg(c, 50, 22, 50, 80, darkC(frame, 0.5), 3);
    final glass = Path()
      ..moveTo(34, 23)
      ..cubicTo(32, 40, 46, 46, 47.5, 51)
      ..cubicTo(46, 56, 32, 62, 34, 79)
      ..lineTo(66, 79)
      ..cubicTo(68, 62, 54, 56, 52.5, 51)
      ..cubicTo(54, 46, 68, 40, 66, 23)
      ..close();
    _fill(c, glass, 0x3A8AA8C8);
    c.save();
    c.clipPath(glass);
    final top = Path()
      ..moveTo(30, 37)
      ..quadraticBezierTo(50, 41, 70, 37)
      ..lineTo(70, 60)
      ..lineTo(30, 60)
      ..close();
    final topSand = Path.combine(PathOperation.intersect, top, Path()..addRect(const Rect.fromLTRB(0, 0, 100, 51)));
    _lin(c, topSand, 50, 37, 50, 51, [lightC(sand, 0.2), darkC(sand, 0.25)]);
    final pile = Path()
      ..moveTo(30, 80)
      ..quadraticBezierTo(50, 58, 70, 80)
      ..close();
    _lin(c, pile, 50, 62, 50, 80, [lightC(sand, 0.25), darkC(sand, 0.3)]);
    _seg(c, 50, 50, 50, 70, sand, 1.1);
    if (golden) {
      _glow(c, 50, 72, 16, 0xFFFFB040, 0.55);
      _glow(c, 50, 44, 12, 0xFFFFC860, 0.4);
      _glow(c, 50, 60, 8, 0xFF7FE8FF, 0.35);
    }
    c.restore();
    // glass highlights
    _line(c, Path()
      ..moveTo(37, 27)
      ..quadraticBezierTo(36, 38, 43, 45), 0x88FFFFFF, 1.4, 0.4);
    _line(c, Path()
      ..moveTo(37, 75)
      ..quadraticBezierTo(37, 64, 43, 58), 0x66FFFFFF, 1.2, 0.4);
    Bk.edge(c, glass, 0x88C8DCEC, 0.7);
    // caps
    for (final y in [14.0, 79.0]) {
      final cap = _rr(25, y, 75, y + 8, 2.5);
      if (golden) {
        _metal(c, cap, frame, rim: rar);
      } else {
        _form(c, cap, frame, rim: rar, occ: 0.4);
      }
      _seg(c, 27, y + 2.2, 73, y + 2.2, withA(lightC(frame, 0.5), 0.4), 0.6);
    }
    // front posts
    for (final x in [28.5, 71.5]) {
      final post = _rr(x - 2.2, 21, x + 2.2, 80, 1.5);
      if (golden) {
        _metal(c, post, frame, shadow: false, occ: 0.2);
      } else {
        _form(c, post, frame, shadow: false, occ: 0.25);
      }
      for (final y in [36.0, 51.0, 66.0]) {
        _fill(c, Bk.oval(x, y, 3.0, 1.6), golden ? lightC(frame, 0.2) : darkC(frame, 0.2));
      }
    }
    if (golden) Fx.flare(c, 34, 16, 8, 0xFFF0C0, 0.8);
  }

  // -------------------------------------------------------------- potions
  static void _healPotion(Canvas c, int rar) {
    final bulb = Bk.circle(50, 62, 25);
    final neck = _rr(43, 25, 57, 44, 2);
    final glass = Path.combine(PathOperation.union, bulb, neck);
    Bk.ao(c, glass, blur: 3, a: 0.7, dx: 2.4, dy: 3.4);
    _fill(c, glass, 0x7A12060A);
    final liquid = Path.combine(PathOperation.intersect, bulb, Path()..addRect(const Rect.fromLTRB(0, 48, 100, 100)));
    _glow(c, 50, 66, 34, 0xFFFF2A2A, 0.4);
    _rad(c, liquid, 45, 64, 30, [0xFFFF6A58, 0xFFC0182A, 0xFF5A0610, 0xFF2A0206], const [0, 0.35, 0.75, 1]);
    _fill(c, Bk.oval(50, 48.5, 23.6, 3.4), 0xCCE84250);
    _fill(c, Bk.oval(50, 48.5, 20, 2.2), 0x66FFA0A0);
    c.save();
    c.clipPath(liquid);
    final rng = ArtRng(12);
    for (var k = 0; k < 4; k++) {
      final x = 38 + rng.next() * 24, y = 58 + rng.next() * 20;
      _line(c, Bk.circle(x, y, 0.5 + rng.next() * 0.8), 0x55FFB0B0, 0.45);
    }
    Bk.inner(c, liquid, 4, 0xFF1A0004, 0.6);
    c.restore();
    _glow(c, 48, 64, 12, 0xFFFF6040, 0.45);
    // glass rim / highlights
    Bk.edge(c, glass, 0x99E8C8D0, 0.8);
    _line(c, Path()..addArc(Rect.fromCircle(center: const Offset(50, 62), radius: 20.5), 3.35, 1.25), 0xAAFFFFFF, 2.2, 0.8);
    Bk.spec(c, 39, 52, 2.6, 2.0, 0.95);
    _seg(c, 45.5, 29, 45.5, 41, 0x66FFFFFF, 1.2, 0.3);
    // lip
    final lip = _rr(40.5, 23, 59.5, 28, 2);
    _form(c, lip, 0xFF8A7C80, shadow: false, occ: 0.2);
    // cork
    final cork = Path()
      ..moveTo(43.5, 24)
      ..lineTo(56.5, 24)
      ..lineTo(57.5, 12.5)
      ..quadraticBezierTo(50, 10, 42.5, 12.5)
      ..close();
    _form(c, cork, 0xFF7A5A3A, rim: rar, occ: 0.35);
    Bk.grain(c, cork, ArtRng(3), 30, 0.3, 0.8, 0xFF000000, 0.35);
    _seg(c, 43, 19, 57, 19, 0xAA2A1A10, 1.6);
  }

  static void _shieldPotion(Canvas c, int rar) {
    final body = Bk.poly([38, 34, 62, 34, 71, 45, 71, 80, 62, 89, 38, 89, 29, 80, 29, 45]);
    final neck = _rr(44, 22, 56, 36, 1.5);
    final glass = Path.combine(PathOperation.union, body, neck);
    Bk.ao(c, glass, blur: 3, a: 0.7, dx: 2.4, dy: 3.4);
    _fill(c, glass, 0x66101418);
    _glow(c, 50, 64, 34, 0xFFE8EEF8, 0.35);
    final liquid = Path.combine(PathOperation.intersect, body, Path()..addRect(const Rect.fromLTRB(0, 46, 100, 100)));
    _lin(c, liquid, 29, 46, 71, 89, [0xFFFFFFFF, 0xFFDCE2EA, 0xFF9AA4B4, 0xFF5A6070], const [0, 0.3, 0.7, 1]);
    c.save();
    c.clipPath(liquid);
    // pearlescent gold shimmer
    _addFill(c, Path()
      ..moveTo(30, 60)
      ..quadraticBezierTo(50, 50, 72, 62)
      ..lineTo(72, 66)
      ..quadraticBezierTo(50, 56, 30, 65)
      ..close(), 0x55FFD890, 1.5);
    _addFill(c, Path()
      ..moveTo(30, 76)
      ..quadraticBezierTo(52, 68, 72, 78)
      ..lineTo(72, 80)
      ..quadraticBezierTo(52, 72, 30, 80)
      ..close(), 0x40FFE8B0, 1.2);
    Bk.inner(c, liquid, 4, 0xFF20242C, 0.55);
    c.restore();
    _fill(c, Bk.poly([29.5, 46, 70.5, 46, 70.5, 48, 29.5, 48]), 0xAAFFFFFF);
    // facet lines
    for (final x in [38.0, 62.0]) {
      _seg(c, x, 35, x, 88, 0x55FFFFFF, 0.7);
    }
    _fill(c, Bk.poly([29.5, 45.5, 38, 35, 38, 88, 29.5, 79.5]), 0x1AFFFFFF);
    _fill(c, Bk.poly([70.5, 45.5, 62, 35, 62, 88, 70.5, 79.5]), 0x22000000);
    // gold shield emblem
    final em = Path()
      ..moveTo(50, 58)
      ..quadraticBezierTo(55, 60, 58, 59.5)
      ..quadraticBezierTo(58.5, 70, 50, 76)
      ..quadraticBezierTo(41.5, 70, 42, 59.5)
      ..quadraticBezierTo(45, 60, 50, 58)
      ..close();
    _metal(c, em, 0xFFC8A458, shadow: false, occ: 0.15);
    _seg(c, 50, 61, 50, 73, 0x88FFF4D0, 0.8);
    Bk.edge(c, glass, 0xAAF0F4F8, 0.8);
    _seg(c, 32.5, 49, 32.5, 76, 0x99FFFFFF, 1.6, 0.5);
    Bk.spec(c, 34, 48, 2.2, 3.0, 0.9);
    // gold stopper (faceted)
    final lip = _rr(41, 20, 59, 25, 2);
    _metal(c, lip, 0xFFB89048, shadow: false, occ: 0.1);
    final stop = Bk.poly([50, 4, 58, 10, 56, 20, 44, 20, 42, 10]);
    _metal(c, stop, 0xFFD8B060, rim: rar, occ: 0.2);
    _fill(c, Bk.poly([50, 4, 42, 10, 50, 13]), 0x44FFFFFF);
    Fx.flare(c, 46, 9, 7, 0xFFF4D0, 0.8);
  }

  static void _manaPotion(Canvas c, int rar) {
    final body = Path()
      ..moveTo(44, 33)
      ..lineTo(56, 33)
      ..lineTo(56.5, 45)
      ..lineTo(78, 81)
      ..quadraticBezierTo(81, 89, 73, 89)
      ..lineTo(27, 89)
      ..quadraticBezierTo(19, 89, 22, 81)
      ..lineTo(43.5, 45)
      ..close();
    Bk.ao(c, body, blur: 3, a: 0.7, dx: 2.4, dy: 3.4);
    _fill(c, body, 0x700A1028);
    _glow(c, 50, 74, 34, 0xFF3D7BFF, 0.5);
    final liquid = Path.combine(PathOperation.intersect, body, Path()..addRect(const Rect.fromLTRB(0, 56, 100, 100)));
    _lin(c, liquid, 50, 56, 50, 89, [0xFF5A9CFF, 0xFF2448C0, 0xFF0C1650], const [0, 0.45, 1]);
    c.save();
    c.clipPath(liquid);
    // swirling arcane light
    final sw = Path();
    for (var k = 0; k <= 40; k++) {
      final t = k / 40 * _pi * 3.2;
      final r = 3 + t * 2.6;
      final x = 50 + math.cos(t) * r, y = 80 - t * 1.6 + math.sin(t) * r * 0.32;
      if (k == 0) {
        sw.moveTo(x, y);
      } else {
        sw.lineTo(x, y);
      }
    }
    _glowLine(c, sw, 0xFF6AD8FF, 1.4, 0.9, 0xFFE8FBFF);
    Bk.inner(c, liquid, 4, 0xFF02061A, 0.6);
    c.restore();
    _fill(c, Bk.oval(50, 56.5, 9.6, 1.6), 0xCC8AC8FF);
    _glow(c, 50, 72, 14, 0xFF8AE0FF, 0.5);
    Bk.edge(c, body, 0x99B8D4F8, 0.8);
    _line(c, Path()
      ..moveTo(42, 50)
      ..lineTo(27.5, 76), 0x88FFFFFF, 1.6, 0.5);
    Bk.spec(c, 45.5, 40, 1.6, 3.2, 0.8);
    // stopper: dark silver collar + blue crystal
    final lip = _rr(41, 28, 59, 34, 2);
    _metal(c, lip, 0xFF6A7080, shadow: false, occ: 0.15);
    final cr = Bk.poly([50, 6, 56, 16, 54, 28, 46, 28, 44, 16]);
    Bk.ao(c, cr, blur: 2, a: 0.5, dx: 1.5, dy: 2);
    _lin(c, cr, 44, 6, 56, 28, [0xFFB8D8FF, 0xFF3D7BFF, 0xFF142A70]);
    _fill(c, Bk.poly([50, 6, 44, 16, 50, 20]), 0x44FFFFFF);
    Bk.edge(c, cr, 0xAAB8D8FF, 0.6);
    _glow(c, 50, 16, 10, 0xFF3D7BFF, 0.6);
    Fx.flare(c, 48, 11, 6, 0xD8ECFF, 0.8);
    final rng = ArtRng(31);
    _motes(c, rng, 4, 50, 60, 30, 0xFF6AD8FF);
    Bk.rim(c, body, -1.3, -1.1, withA(rar, 0.6), 1.3, 0.8);
  }

  /// Fallback for unknown items: a carved rune stone.
  static void _relic(Canvas c, int rar) {
    final st = Bk.poly([50, 14, 74, 28, 72, 74, 50, 88, 28, 74, 26, 28]);
    _form(c, st, 0xFF3A3E46, rim: rar);
    Bk.grain(c, st, ArtRng(77), 120, 0.3, 1.0, 0xFF000000, 0.25);
    _rune(c, 50, 51, 12, 0xFF5CF2E6, 1, 0);
  }

  // -------------------------------------------------------------- augments
  static int _augCol(String id) => switch (id) {
        'aug_vamp' => 0xFFE8283C,
        'aug_power' => 0xFFB262FF,
        'aug_haste' => 0xFF40DCFF,
        'aug_vitality' => 0xFFB8E048,
        'aug_swift' => 0xFFA6B8E0,
        'aug_ult' => 0xFFFFC24A,
        'aug_regen' => 0xFF7CE05A,
        'aug_ward' => 0xFF5CE6D2,
        'aug_mana' => 0xFF6A70FF,
        'aug_vision' => 0xFFF2DC9A,
        'aug_crit' => 0xFFFF2E64,
        'aug_hunter' => 0xFFFF8A2A,
        // signature augments: the hero's colour; relics: their theme
        'sig_pyra' => 0xFFFF7A30,
        'sig_glacius' => 0xFF8FE3FF,
        'sig_sylve' => 0xFF7CE05A,
        'sig_umbra' => 0xFFB262FF,
        'sig_brann' => 0xFF5CF2E6,
        'sig_kael' => 0xFFFFD45C,
        'sig_vesper' => 0xFFF08CC0,
        'sig_hakon' => 0xFFD9A55A,
        'sig_morga' => 0xFFB8C4D6,
        'sig_rikko' => 0xFFFF9A3C,
        'sig_vhar' => 0xFFE8283C,
        'sig_nyx' => 0xFF8A6CFF,
        'sig_dombart' => 0xFF6FD8B8,
        'sig_zekka' => 0xFFB8F03A,
        'sig_lioba' => 0xFFE8FF7A,
        'sig_sumi' => 0xFFE0303A,
        'relic_hunter' => 0xFFFF8A2A,
        'relic_watcher' => 0xFFF2DC9A,
        'relic_second_wind' => 0xFFFF5A7A,
        _ => 0xFF5CF2E6,
      };

  /// Glyph drawn for augments without their own (relics reuse a close one).
  static String _glyphOf(String id) => switch (id) {
        'relic_hunter' => 'aug_hunter',
        'relic_watcher' => 'aug_vision',
        'relic_second_wind' => 'aug_vitality',
        _ => id,
      };

  static void _augment(Canvas c, String id) {
    final core = _augCol(id);
    _bg(c, _rar[2], core);
    // light shaft behind the shard
    _hazeOval(c, 50, 50, 22, 50, core, 0.22);
    final tab = Bk.poly([50, 6, 76, 21, 78, 73, 50, 94, 22, 73, 24, 21]);
    _form(c, tab, 0xFF262A33, rim: core, rimA: 0.85, hi: 0.3, lo: 0.8, occ: 0.6);
    c.save();
    c.clipPath(tab);
    _fill(c, Bk.poly([50, 6, 24, 21, 22, 73, 50, 50]), 0x16FFFFFF);
    _fill(c, Bk.poly([50, 6, 76, 21, 78, 73, 50, 50]), 0x26000000);
    _fill(c, Bk.poly([22, 73, 50, 94, 78, 73, 50, 50]), 0x38000000);
    Bk.grain(c, tab, ArtRng(11), 150, 0.3, 1.1, 0xFF000000, 0.28);
    Bk.grain(c, tab, ArtRng(12), 40, 0.3, 0.8, 0xFFFFFFFF, 0.06);
    // chipped edge
    _fill(c, Bk.poly([76, 21, 70, 22, 74, 30, 78, 30]), 0x30000000);
    c.restore();
    // carved border groove with faint core light
    final inset = _sc(tab, 50, 50, 0.84);
    _line(c, inset.shift(const Offset(0.5, 0.7)), 0x26FFFFFF, 0.7);
    _line(c, inset, 0xAA000000, 1.8);
    _glowLine(c, inset, core, 0.55, 0.35);
    // rune ticks at the border
    const tick = [
      [50.0, 13.0],
      [70.0, 27.0],
      [71.0, 66.0],
      [50.0, 87.0],
      [29.0, 66.0],
      [30.0, 27.0],
    ];
    for (var k = 0; k < tick.length; k++) {
      _rune(c, tick[k][0], tick[k][1], 2.4, core, 0.55, k);
    }
    // recessed coloured core
    final hex = <double>[];
    for (var k = 0; k < 6; k++) {
      final a = -_pi / 2 + k * _pi / 3;
      hex
        ..add(50 + math.cos(a) * 23)
        ..add(51 + math.sin(a) * 25);
    }
    final coreP = Bk.poly(hex);
    _fill(c, coreP.shift(const Offset(-0.6, -0.8)), 0x40FFFFFF, 0.4);
    _rad(c, coreP, 50, 52, 26, [lightC(core, 0.2), darkC(core, 0.25), darkC(core, 0.7), 0xFF050608],
        const [0, 0.35, 0.75, 1]);
    Bk.inner(c, coreP, 4.5, 0xFF000000, 0.75);
    for (var k = 0; k < 6; k++) {
      _seg(c, 50, 51, hex[k * 2], hex[k * 2 + 1], withA(lightC(core, 0.5), 0.12), 0.7);
    }
    _glow(c, 50, 52, 26, core, 0.45);
    c.save();
    c.clipPath(coreP);
    _augGlyph(c, _glyphOf(id), core);
    c.restore();
    Fx.flare(c, 35, 25, 7, lightC(core, 0.6) & 0xFFFFFF, 0.75, 0.35);
    _motes(c, ArtRng(id.length * 17), 5, 50, 50, 46, core);
  }

  /// Bright glyph with a dark contact shadow (legible on the glowing core).
  static void _glyph(Canvas c, Path p, int core, {bool stroke = false, double w = 3}) {
    if (stroke) {
      _line(c, p.shift(const Offset(0.8, 1.2)), 0xCC000000, w + 1.6, 0.9);
      _glowLine(c, p, core, w, 1, lightC(core, 0.85));
    } else {
      _fill(c, p.shift(const Offset(0.8, 1.2)), 0xCC000000, 0.9);
      final b = p.getBounds();
      _lin(c, p, b.left, b.top, b.right, b.bottom, [lightC(core, 0.9), lightC(core, 0.45), core]);
      _glowLine(c, p, core, 0.8, 0.7);
    }
  }

  static void _augGlyph(Canvas c, String id, int core) {
    switch (id) {
      case 'aug_vamp':
        final gum = Path()
          ..moveTo(33, 38)
          ..quadraticBezierTo(50, 46, 67, 38);
        _glyph(c, gum, core, stroke: true, w: 2.6);
        final fl = Path()
          ..moveTo(38, 40)
          ..quadraticBezierTo(39, 55, 44.5, 64)
          ..quadraticBezierTo(46.5, 53, 46.5, 42.5)
          ..close();
        final fr = Path()
          ..moveTo(62, 40)
          ..quadraticBezierTo(61, 55, 55.5, 64)
          ..quadraticBezierTo(53.5, 53, 53.5, 42.5)
          ..close();
        for (final f in [fl, fr]) {
          _fill(c, f.shift(const Offset(0.8, 1.2)), 0xCC000000, 0.9);
          _lin(c, f, 40, 40, 48, 64, [0xFFFFF4EC, 0xFFE8D4CC, 0xFFB89890]);
          Bk.edge(c, f, 0xAA3A0408, 0.6);
        }
        final drop = Path()
          ..moveTo(50, 58)
          ..quadraticBezierTo(55.5, 66, 50, 70)
          ..quadraticBezierTo(44.5, 66, 50, 58)
          ..close();
        _glyph(c, drop, core);
      case 'aug_power':
        final tri = Bk.poly([31, 36, 69, 36, 50, 69]);
        _glyph(c, tri, core, stroke: true, w: 2.4);
        final fl = Path()
          ..moveTo(50, 27)
          ..cubicTo(59, 37, 61, 46, 57, 53)
          ..cubicTo(54.5, 59, 45.5, 59, 43, 53)
          ..cubicTo(39.5, 46, 44, 40, 47, 35)
          ..quadraticBezierTo(48, 42, 51, 44)
          ..quadraticBezierTo(53, 37, 50, 27)
          ..close();
        _glyph(c, fl, core);
        _glow(c, 50, 50, 8, 0xFFFFFFFF, 0.5);
      case 'aug_haste':
        final hg = Path()
          ..moveTo(40, 35)
          ..lineTo(60, 35)
          ..lineTo(50, 51)
          ..lineTo(60, 67)
          ..lineTo(40, 67)
          ..lineTo(50, 51)
          ..close();
        _glyph(c, hg, core, stroke: true, w: 2.4);
        final sp = Path()..addArc(Rect.fromCircle(center: const Offset(50, 51), radius: 19), -0.6, 4.6);
        _glyph(c, sp, core, stroke: true, w: 2.0);
        const a = -0.6 + 4.6;
        final hx = 50 + math.cos(a) * 19, hy = 51 + math.sin(a) * 19;
        final head = Bk.poly([hx + 5, hy - 1, hx - 2, hy - 5, hx - 1, hy + 4]);
        _glyph(c, head, core);
      case 'aug_vitality':
        final heart = Path()
          ..moveTo(50, 68)
          ..cubicTo(33, 57, 29, 46, 33.5, 39)
          ..cubicTo(38, 32, 47, 33, 50, 41)
          ..cubicTo(53, 33, 62, 32, 66.5, 39)
          ..cubicTo(71, 46, 67, 57, 50, 68)
          ..close();
        _form(c, heart, 0xFF6A6456, rim: core, rimA: 0.9, hi: 0.35, occ: 0.5);
        Bk.grain(c, heart, ArtRng(5), 50, 0.3, 0.9, 0xFF000000, 0.3);
        final cr1 = Bk.poly([50, 41, 47, 48, 52.5, 53, 48.5, 61], close: false);
        final cr2 = Bk.poly([38, 44, 43, 49, 41.5, 54], close: false);
        _glowLine(c, cr1, core, 1.3, 1, 0xFFFFFFE0);
        _glowLine(c, cr2, core, 1.0, 0.9, 0xFFFFFFE0);
        _glow(c, 50, 52, 9, core, 0.6);
      case 'aug_swift':
        for (var k = 0; k < 3; k++) {
          final y = 56.0 + k * 6;
          _glyph(c, Path()
            ..moveTo(30 - k * 2.0, y)
            ..lineTo(40 - k * 2.0, y - 4), core, stroke: true, w: 1.1);
        }
        final vane = Path()
          ..moveTo(35, 69)
          ..cubicTo(33, 52, 46, 34, 69, 28)
          ..cubicTo(68, 38, 64, 44, 60, 47)
          ..lineTo(63, 48)
          ..cubicTo(58, 56, 50, 62, 44, 63)
          ..lineTo(46, 66)
          ..cubicTo(42, 68, 38, 69, 35, 69)
          ..close();
        _fill(c, vane.shift(const Offset(0.8, 1.2)), 0xCC000000, 0.9);
        _lin(c, vane, 35, 69, 69, 28, [0xFF141218, 0xFF2C2A3C, 0xFF545872]);
        c.save();
        c.clipPath(vane);
        for (var k = 0; k < 9; k++) {
          final t = 0.15 + k * 0.09;
          final x = 33 + 34 * t, y = 72 - 42 * t;
          _seg(c, x, y, x - 10, y - 2, 0x55A6B8E0, 0.6);
          _seg(c, x, y, x + 3, y + 10, 0x40A6B8E0, 0.6);
        }
        c.restore();
        _glowLine(c, vane, core, 0.7, 0.8);
        _glyph(c, Path()
          ..moveTo(31, 74)
          ..quadraticBezierTo(44, 54, 67, 30), core, stroke: true, w: 1.4);
      case 'aug_ult':
        for (var k = 1; k <= 3; k++) {
          final r = 8.0 + k * 6;
          for (final a0 in [-0.55, _pi - 0.55]) {
            final arc = Path()..addArc(Rect.fromCircle(center: const Offset(50, 48), radius: r), a0, 1.1);
            _glyph(c, arc, core, stroke: true, w: 2.0 - k * 0.3);
          }
        }
        final fork = Path()
          ..moveTo(44.5, 33)
          ..lineTo(44.5, 47)
          ..quadraticBezierTo(44.5, 54, 50, 54)
          ..quadraticBezierTo(55.5, 54, 55.5, 47)
          ..lineTo(55.5, 33)
          ..moveTo(50, 54)
          ..lineTo(50, 69);
        _glyph(c, fork, core, stroke: true, w: 2.8);
      case 'aug_regen':
        final lf = Bk.leaf(35, 66, -0.95, 34, 11);
        _glyph(c, lf, core);
        _line(c, Path()
          ..moveTo(36, 65)
          ..quadraticBezierTo(46, 52, 54, 39), withA(darkC(core, 0.6), 0.8), 1.0);
        final drop = Path()
          ..moveTo(62, 50)
          ..quadraticBezierTo(69, 60, 62, 65)
          ..quadraticBezierTo(55, 60, 62, 50)
          ..close();
        _glyph(c, drop, 0xFFFFB43A);
        _glow(c, 62, 59, 8, 0xFFFFB43A, 0.6);
      case 'aug_ward':
        final sh = Path()
          ..moveTo(50, 31)
          ..quadraticBezierTo(59, 35, 66, 34)
          ..quadraticBezierTo(67, 56, 50, 70)
          ..quadraticBezierTo(33, 56, 34, 34)
          ..quadraticBezierTo(41, 35, 50, 31)
          ..close();
        _glyph(c, sh, core, stroke: true, w: 2.6);
        final crack = Bk.poly([51, 31, 47, 42, 53, 48, 47.5, 58, 51, 70], close: false);
        _line(c, crack, 0xFF050608, 2.6);
        _glowLine(c, crack, 0xFFFFFFFF, 0.6, 0.5);
        _rune(c, 57.5, 45, 4.2, core, 1, 1);
      case 'aug_mana':
        final basin = Path()
          ..moveTo(35, 62)
          ..quadraticBezierTo(50, 73, 65, 62);
        _glyph(c, basin, core, stroke: true, w: 2.6);
        final jets = Path()
          ..moveTo(50, 63)
          ..lineTo(50, 33)
          ..moveTo(49, 60)
          ..quadraticBezierTo(41, 38, 34, 46)
          ..moveTo(51, 60)
          ..quadraticBezierTo(59, 38, 66, 46);
        _glyph(c, jets, core, stroke: true, w: 2.0);
        for (final p in const [
          [50.0, 30.0],
          [33.0, 49.0],
          [67.0, 49.0],
        ]) {
          _glyph(c, Bk.circle(p[0], p[1], 2.2), core);
        }
        _glow(c, 50, 33, 7, 0xFFFFFFFF, 0.6);
      case 'aug_vision':
        final eye = Path()
          ..moveTo(30, 52)
          ..quadraticBezierTo(50, 34, 70, 52)
          ..quadraticBezierTo(50, 70, 30, 52)
          ..close();
        _fill(c, eye.shift(const Offset(0.8, 1.2)), 0xCC000000, 0.9);
        _fill(c, eye, 0xFF0C0A08);
        _glowLine(c, eye, core, 1.6, 1, lightC(core, 0.85));
        final iris = Bk.circle(50, 52, 8);
        _rad(c, iris, 48, 50, 10, [0xFFFFFFF0, lightC(core, 0.3), darkC(core, 0.5)]);
        _fill(c, Bk.oval(50, 52, 1.8, 5.6), 0xFF080604);
        Bk.spec(c, 47.5, 49, 2, 1.5, 0.9);
        for (var j = 0; j < 5; j++) {
          final a = -_pi / 2 + (j - 2) * 0.42;
          final p = Path()
            ..moveTo(50 + math.cos(a) * 19, 51 + math.sin(a) * 19)
            ..lineTo(50 + math.cos(a) * 25, 51 + math.sin(a) * 25);
          _glyph(c, p, core, stroke: true, w: 1.4);
        }
      case 'aug_crit':
        final gem = Bk.poly([50, 30, 64, 46, 50, 72, 36, 46]);
        _fill(c, gem.shift(const Offset(0.8, 1.2)), 0xCC000000, 0.9);
        _lin(c, gem, 36, 30, 64, 72, [lightC(core, 0.7), core, darkC(core, 0.6)]);
        _fill(c, Bk.poly([50, 30, 36, 46, 50, 50]), 0x55FFFFFF);
        _fill(c, Bk.poly([64, 46, 50, 72, 50, 50]), 0x44000000);
        _glowLine(c, gem, core, 0.8, 0.8);
        final crack = Bk.poly([46, 34, 52, 44, 47, 52, 54, 62], close: false);
        _line(c, crack, 0xFF140406, 1.6);
        _glowLine(c, crack, 0xFFFFFFFF, 0.5, 0.6);
        final strike = Path()
          ..moveTo(30, 68)
          ..lineTo(70, 30);
        _glyph(c, strike, 0xFFFFE0E8, stroke: true, w: 1.6);
        Fx.flare(c, 50, 49, 9, 0xFFFFFF, 0.9, 0.78);
      case 'aug_hunter':
        _glyph(c, Bk.circle(50, 51, 18), core, stroke: true, w: 1.8);
        for (var j = 0; j < 4; j++) {
          final a = j * _pi / 2;
          final p = Path()
            ..moveTo(50 + math.cos(a) * 15, 51 + math.sin(a) * 15)
            ..lineTo(50 + math.cos(a) * 22, 51 + math.sin(a) * 22);
          _glyph(c, p, core, stroke: true, w: 1.6);
        }
        for (var j = 0; j < 3; j++) {
          final o = (j - 1) * 7.0;
          final sl = Path()
            ..moveTo(59 + o, 34)
            ..quadraticBezierTo(50 + o, 50, 41 + o, 68);
          _line(c, sl.shift(const Offset(0.8, 1.2)), 0xCC000000, 3.8, 0.8);
          _line(c, sl, 0xFF1A0E06, 3.4);
          _glowLine(c, sl, core, 1.5, 1, 0xFFFFF4E0);
        }
      default:
        _rune(c, 50, 51, 12, core, 1, 0);
    }
  }
}

// ============================================================== spells
class _Pal {
  final int bg, bg2, magic, core, metal;
  const _Pal(this.bg, this.bg2, this.magic, this.core, this.metal);
}

class SpellIcons {
  static final _IconCache _cache = _IconCache();
  static final _IconCache _echoCache = _IconCache();

  static void paint(Canvas c, Rect r, int spellIndex) {
    final key = (spellIndex >= 0 && spellIndex < Spells.all.length) ? spellIndex : -1;
    _drawCached(_cache, key, c, r, (cc) => _button(cc, key, false));
  }

  /// Same as [paint] with a spectral "echo" treatment.
  static void paintEcho(Canvas c, Rect r, int spellIndex) {
    final key = (spellIndex >= 0 && spellIndex < Spells.all.length) ? spellIndex : -1;
    _drawCached(_echoCache, key, c, r, (cc) => _button(cc, key, true));
  }

  static String _id(int i) => (i >= 0 && i < Spells.all.length) ? Spells.all[i].id : '';

  static const List<_Pal> _pals = [
    _Pal(0xFF3A1610, 0xFF0C0605, 0xFFFF6A1A, 0xFFFFE6A8, 0xFF8A6446), // Pyra: ember
    _Pal(0xFF16283A, 0xFF05090E, 0xFF7FD4FF, 0xFFF0FCFF, 0xFFA8B4C2), // Glacius: ice
    _Pal(0xFF1E2614, 0xFF070A06, 0xFFFFB43A, 0xFFFFEBB0, 0xFF8A7A50), // Sylve: sap amber
    _Pal(0xFF22172E, 0xFF07050C, 0xFFA864FF, 0xFFEAD8FF, 0xFF6C6680), // Umbra: violet
    _Pal(0xFF152624, 0xFF060A09, 0xFF3FE8D8, 0xFFD0FFF8, 0xFFAA7E4A), // Brann: teal runes / bronze
    _Pal(0xFF11252C, 0xFF05090C, 0xFFA8E8FF, 0xFFFFFFFF, 0xFFC4CCD4), // Kael: starlight / silver
    _Pal(0xFF262028, 0xFF08070A, 0xFFE05A9A, 0xFFFFD6EA, 0xFF6E6A74), // Vesper: ash smoke / rose illusion
    _Pal(0xFF2A2012, 0xFF0A0805, 0xFFE8C36A, 0xFFFFF2CC, 0xFF8A5A2B), // Hakon: amber / leather
    _Pal(0xFF2A1A16, 0xFF0A0606, 0xFFFF7A2A, 0xFFFFE0B8, 0xFF6A6466), // Morga: forge ember / iron
    _Pal(0xFF2A2410, 0xFF0A0904, 0xFF5CF0FF, 0xFFE8FFFF, 0xFFC89A3A), // Rikko: cyan spark / brass
    _Pal(0xFF2E1214, 0xFF0C0506, 0xFFE0303A, 0xFFFFD0C8, 0xFF8A7E74), // Vhar: blood / ash
    _Pal(0xFF141A36, 0xFF05060E, 0xFF8C9CFF, 0xFFF0F2FF, 0xFFE8C060), // Nyx: void blue / gold
    _Pal(0xFF2A1C14, 0xFF0A0705, 0xFF6FD8B8, 0xFFE8FFF4, 0xFFC06A3A), // Dombart: verdigris hum / bell bronze
    _Pal(0xFF1C2612, 0xFF070A05, 0xFFB8F03A, 0xFFF4FFD0, 0xFF8A9A7A), // Zekka: mantis lime / bone
    _Pal(0xFF2E1A26, 0xFF0C060A, 0xFFE8FF7A, 0xFFFFFFE0, 0xFFE88AA8), // Lioba: firefly / rose
    _Pal(0xFF22222A, 0xFF07070A, 0xFFE0303A, 0xFFFFE8E0, 0xFFD8D4CC), // Sumi: red seal / paper
  ];
  static const _Pal _neutral = _Pal(0xFF18242A, 0xFF06080A, 0xFF5CF2E6, 0xFFE6FFFC, 0xFF8A949E);

  static int _heroOf(String id) {
    switch (id) {
      case 'fireball' || 'flame_dash' || 'nova' || 'meteor_rain':
        return 0;
      case 'ice_shard' || 'ice_wall' || 'frost_cone' || 'frost_tomb':
        return 1;
      case 'thorn' || 'roots' || 'bloom' || 'wild_form' || 'claw':
        return 2;
      case 'shadow_blade' || 'shadow_step' || 'veil' || 'mark':
        return 3;
      case 'hammer_swing' || 'runic_charge' || 'bulwark' || 'earthquake':
        return 4;
      case 'astral_arrow' || 'volley' || 'tumble' || 'zenith_arrow':
        return 5;
      case 'glass_dagger' || 'mirage' || 'shadow_trap' || 'smoke_veil' || 'glass_step':
        return 6;
      case 'ember_orb':
        return 0;
      case 'frost_lance':
        return 1;
      case 'brambles':
        return 2;
      case 'void_kunai':
        return 3;
      case 'shockwave':
        return 4;
      case 'binding_arrow':
        return 5;
    }
    if (id.isEmpty) return -1;
    for (var h = 0; h < Heroes.all.length; h++) {
      final hd = Heroes.all[h];
      if (hd.spells.any((s) => s.id == id) || hd.formBasic?.id == id) return h;
    }
    return -1;
  }

  static void _button(Canvas c, int idx, bool echo) {
    final id = _id(idx);
    final h = _heroOf(id);
    final pal = h >= 0 && h < _pals.length ? _pals[h] : _neutral;
    final disc = Bk.circle(50, 50, 46.5);
    _rad(c, disc, 40, 36, 60, [lightC(pal.bg, 0.1), pal.bg, pal.bg2], const [0, 0.5, 1]);
    c.save();
    c.clipPath(disc);
    _brush(c, idx * 7 + 3, lightC(pal.magic, 0.4));
    _haze(c, 30, 24, 44, 0xFFC8D0D8, 0.07);
    _haze(c, 52, 54, 40, pal.magic, 0.2);
    if (echo) {
      for (var k = 1; k <= 3; k++) {
        final ring = Bk.circle(50, 50, 12.0 * k + 4);
        _glowLine(c, ring, 0xFF5CF2E6, 0.8, 0.35 - k * 0.07);
      }
      c.saveLayer(null, Paint()..colorFilter = const ColorFilter.mode(Color(0x665CF2E6), BlendMode.srcIn));
      c.translate(-5, 4);
      _subject(c, id, pal);
      c.restore();
    }
    _subject(c, id, pal);
    _rad(c, disc, 50, 48, 47, [0x00000000, 0x00000000, 0xA0000000], const [0, 0.6, 1]);
    Bk.inner(c, disc, 3.5, 0xFF000000, 0.55);
    c.restore();
    _frame(c, pal, echo);
  }

  static void _frame(Canvas c, _Pal pal, bool echo) {
    final ring = Bk.circle(50, 50, 46.3);
    _line(c, ring, 0xCC000000, 5.8);
    final metal = echo ? 0xFF6FC8C0 : pal.metal;
    _s
      ..blendMode = BlendMode.srcOver
      ..maskFilter = null
      ..strokeWidth = 2.8
      ..color = const Color(0xFFFFFFFF)
      ..shader = lg(const Offset(12, 6), const Offset(88, 94), [
        Color(lightC(metal, 0.6)),
        Color(metal),
        Color(darkC(metal, 0.55)),
        Color(lightC(metal, 0.25)),
        Color(darkC(metal, 0.7)),
      ], const [
        0,
        0.25,
        0.5,
        0.7,
        1
      ]);
    c.drawPath(ring, _s);
    _s.shader = null;
    _line(c, Bk.circle(50, 50, 43.7), withA(echo ? 0xFF5CF2E6 : pal.magic, 0.5), 0.8);
    _s
      ..blendMode = BlendMode.plus
      ..strokeWidth = 1.1
      ..color = const Color(0x66FFFFFF);
    c.drawArc(Rect.fromCircle(center: const Offset(50, 50), radius: 46.3), 3.55, 0.95, false, _s);
    _s.blendMode = BlendMode.srcOver;
    for (var k = 0; k < 4; k++) {
      final a = k * _pi / 2 + _pi / 4;
      final x = 50 + math.cos(a) * 46.3, y = 50 + math.sin(a) * 46.3;
      final d = Bk.poly([x, y - 2.6, x + 2.6, y, x, y + 2.6, x - 2.6, y]);
      _metal(c, d, lightC(metal, 0.1), shadow: false, occ: 0);
    }
    if (echo) {
      for (var k = 0; k < 16; k++) {
        final a = k / 16 * _pi * 2 + 0.2;
        final p = Path()
          ..moveTo(50 + math.cos(a) * 47.2, 50 + math.sin(a) * 47.2)
          ..lineTo(50 + math.cos(a) * 49.6, 50 + math.sin(a) * 49.6);
        _glowLine(c, p, 0xFF5CF2E6, k.isEven ? 1.0 : 0.6, 0.9);
      }
      _glowLine(c, Path()..addArc(Rect.fromCircle(center: const Offset(51.5, 48.5), radius: 46), 4.2, 2.2),
          0xFF7FFFF0, 0.7, 0.6);
    }
  }

  // -------------------------------------------------------------- subjects
  static void _subject(Canvas c, String id, _Pal pal) {
    final rng = ArtRng(id.length * 31 + (id.isEmpty ? 0 : id.codeUnitAt(0)));
    final m = pal.magic, k = pal.core;
    switch (id) {
      // ---------------- Pyra
      case 'fireball':
        _smoke(c, rng, 7, 30, 68, 12, 0xFF120806, 0.6);
        _glow(c, 46, 56, 34, m, 0.35);
        _flame(c, 60, 40, 2.36, 58, 30);
        _flame(c, 60, 40, 2.62, 40, 15);
        _flame(c, 60, 40, 2.1, 38, 14);
        _glow(c, 60, 40, 30, m, 0.8);
        _rad(c, Bk.circle(60, 40, 14), 58, 38, 15, [0xFFFFFFF0, 0xFFFFD070, 0xFFFF7A20, 0x00FF5010],
            const [0, 0.35, 0.75, 1]);
        _glow(c, 60, 40, 11, 0xFFFFF4D0, 0.95);
        _sparks(c, rng, 12, 50, 50, 34, 0xFFFFA040, 4);
      case 'flame_dash':
        _fill(c, Bk.oval(44, 76, 36, 9), 0xAA050302, 3);
        _smoke(c, rng, 5, 22, 70, 10, 0xFF140A08, 0.5);
        for (var j = 0; j < 4; j++) {
          final x = 20 + j * 13.0, y = 80 - j * 7.0;
          _flame(c, x, y, -_pi / 2 - 0.15 + rng.signed() * 0.2, 13 + j * 2.0, 8);
        }
        for (var j = 0; j < 3; j++) {
          final o = (j - 1) * 7.0;
          _glowLine(c, Path()
            ..moveTo(16 + o * 0.6, 62 + o)
            ..lineTo(48 + o * 0.6, 44 + o), m, 1.0, 0.5, k);
        }
        _flame(c, 74, 36, 2.6, 64, 22);
        _flame(c, 74, 36, 2.75, 44, 12);
        _glow(c, 74, 36, 20, m, 0.85);
        _rad(c, Bk.circle(74, 36, 8), 73, 35, 9, [0xFFFFFFF0, 0xFFFFD070, 0x00FF7A20]);
        _sparks(c, rng, 12, 56, 50, 32, 0xFFFFB050, 5);
      case 'nova':
        _glow(c, 50, 50, 42, m, 0.45);
        for (var j = 0; j < 14; j++) {
          final a = j / 14 * _pi * 2 + rng.signed() * 0.1;
          _flame(c, 50 + math.cos(a) * 14, 50 + math.sin(a) * 14, a, 18 + rng.next() * 10, 8);
        }
        _glowLine(c, Bk.circle(50, 50, 33), m, 1.6, 0.6, k);
        _glowLine(c, Bk.circle(50, 50, 17), k, 2.4, 0.9, 0xFFFFFFFF);
        _rad(c, Bk.circle(50, 50, 12), 50, 50, 12, [0xFFFFFFF4, 0xFFFFD070, 0x00FF7A20]);
        _sparks(c, rng, 16, 50, 50, 40, 0xFFFFC060, 5);
      case 'meteor_rain':
        _fill(c, Bk.oval(50, 82, 36, 10), 0xAA050302, 3);
        _glow(c, 50, 80, 26, m, 0.55);
        final cr = Bk.poly([30, 82, 40, 78, 50, 84, 62, 77, 72, 82], close: false);
        _glowLine(c, cr, m, 1.2, 0.8, k);
        for (final mt in const [
          [44.0, 60.0, 9.0],
          [70.0, 46.0, 6.5],
          [26.0, 38.0, 5.5],
        ]) {
          final x = mt[0], y = mt[1], r = mt[2];
          _flame(c, x, y, -0.95, r * 5.5, r * 2.2);
          _glow(c, x, y, r * 2.4, m, 0.7);
          final rock = Bk.blob(x, y, r * 0.8, rng, n: 7, wobble: 0.2);
          _rad(c, rock, x - r * 0.3, y - r * 0.3, r, [0xFFFFF0C0, 0xFFFF8A2A, 0xFF5A1A08]);
        }
        _sparks(c, rng, 12, 50, 70, 26, 0xFFFFA040, 4);
      // ---------------- Glacius
      case 'ice_shard':
        final trail = Path()
          ..moveTo(14, 86)
          ..lineTo(46, 54);
        _glowLine(c, trail, m, 5, 0.35, k);
        _smoke(c, rng, 5, 26, 74, 10, 0xFF9ACCE8, 0.12);
        _ice(c, 28, 72, 80, 20, 11, col: 0xFF8ACBEA, glowA: 0.5);
        _ice(c, 22, 60, 34, 50, 3.4, col: 0xFF8ACBEA, glowA: 0.2, shadow: false);
        _ice(c, 40, 82, 52, 72, 3.0, col: 0xFF8ACBEA, glowA: 0.2, shadow: false);
        _motes(c, rng, 7, 50, 50, 36, 0xFFBFEFFF);
      case 'ice_wall':
        _fill(c, Bk.oval(50, 76, 38, 9), 0x8A020406, 3);
        _hazeOval(c, 50, 74, 36, 8, m, 0.4);
        const xs = [24.0, 37.0, 50.0, 63.0, 76.0];
        const hs = [30.0, 42.0, 54.0, 40.0, 28.0];
        for (var j = 0; j < 5; j++) {
          final order = const [0, 4, 1, 3, 2][j];
          _ice(c, xs[order], 76, xs[order] + rng.signed() * 3, 76 - hs[order], 7.5 - (order == 2 ? -1.5 : 0),
              col: 0xFF84C2E4, glowA: 0.3);
        }
        _sparks(c, rng, 10, 50, 50, 30, 0xFFCFF4FF, 3);
      case 'frost_cone':
        final cone = Path()
          ..moveTo(18, 80)
          ..lineTo(56, 14)
          ..quadraticBezierTo(80, 24, 86, 50)
          ..close();
        _addFill(c, cone, withA(m, 0.18), 4);
        c.save();
        c.clipPath(cone);
        for (var j = 0; j < 9; j++) {
          final a = -1.05 + j / 8 * 0.95;
          final p = Path()
            ..moveTo(18, 80)
            ..lineTo(18 + math.cos(a) * 80, 80 + math.sin(a) * 80);
          _glowLine(c, p, m, 1.0 + rng.next(), 0.4);
        }
        c.restore();
        for (var j = 0; j < 7; j++) {
          final d = 26 + rng.next() * 40;
          final a = -1.02 + rng.next() * 0.9;
          final x = 18 + math.cos(a) * d, y = 80 + math.sin(a) * d;
          _ice(c, x - math.cos(a) * 5, y - math.sin(a) * 5, x + math.cos(a) * 6, y + math.sin(a) * 6, 2.4,
              col: 0xFFA8DCF4, glowA: 0.3, shadow: false);
        }
        _glow(c, 20, 78, 12, 0xFFFFFFFF, 0.6);
        _motes(c, rng, 8, 56, 44, 30, 0xFFDFF8FF);
      case 'frost_tomb':
        _smoke(c, rng, 6, 50, 80, 20, 0xFFA8D8F0, 0.12);
        final block = Bk.poly([32, 20, 64, 14, 77, 38, 73, 80, 38, 86, 23, 58]);
        Bk.ao(c, block, blur: 3, a: 0.7, dx: 2, dy: 3);
        _lin(c, block, 23, 14, 77, 86, [0xEEC8EEFF, 0xCC6AAAD8, 0xDD2A5A8A, 0xEE183A60], const [0, 0.35, 0.7, 1]);
        // frozen figure
        final fig = Path()
          ..addOval(Rect.fromCircle(center: const Offset(50, 38), radius: 6.5))
          ..moveTo(38, 70)
          ..quadraticBezierTo(38, 48, 50, 47)
          ..quadraticBezierTo(62, 48, 62, 70)
          ..close();
        _fill(c, fig, 0x88081420, 1.2);
        _fill(c, Bk.poly([32, 20, 64, 14, 50, 44]), 0x30FFFFFF);
        _fill(c, Bk.poly([77, 38, 73, 80, 52, 56]), 0x28001020);
        _fill(c, Bk.poly([23, 58, 38, 86, 46, 60]), 0x18FFFFFF);
        final cracks = Bk.poly([50, 44, 58, 52, 56, 62, 66, 70], close: false);
        _line(c, cracks, 0x99FFFFFF, 0.8);
        Bk.edge(c, block, 0xCCE0F8FF, 1.0);
        Bk.rim(c, block, 1.4, 1.6, 0xCCFFFFFF, 1.4, 0.5);
        _glow(c, 50, 50, 30, m, 0.35);
        Fx.flare(c, 40, 24, 9, 0xFFFFFF, 0.9);
      // ---------------- Sylve
      case 'thorn':
        final trail = Path()
          ..moveTo(12, 88)
          ..lineTo(40, 60);
        _glowLine(c, trail, m, 3, 0.4, k);
        final sp = Path()
          ..moveTo(19, 78)
          ..quadraticBezierTo(46, 48, 84, 16)
          ..quadraticBezierTo(56, 60, 29, 89)
          ..close();
        _form(c, sp, 0xFF4A3A26, rim: m, rimA: 0.9, hi: 0.35);
        c.save();
        c.clipPath(sp);
        Bk.grain(c, sp, ArtRng(4), 60, 0.3, 0.9, 0xFF000000, 0.35);
        c.restore();
        for (final t in const [0.3, 0.5, 0.7]) {
          final x = 22 + 60 * t, y = 80 - 62 * t;
          for (final sd in [-1.0, 1.0]) {
            final th = Bk.poly([x - 2, y + 2, x + 2, y - 2, x + sd * 7 - 4, y + sd * 7 - 4 + (sd > 0 ? 8 : -8)]);
            _form(c, th, 0xFF5A4630, shadow: false, occ: 0.2);
          }
        }
        final lf = Bk.leaf(44, 60, -2.4, 14, 5);
        _form(c, lf, 0xFF4E6A34, shadow: false, rim: m, occ: 0.3);
        _glow(c, 80, 20, 12, m, 0.8);
        _glow(c, 80, 20, 4, 0xFFFFFFFF, 0.8);
        _motes(c, rng, 6, 46, 54, 34, m);
      case 'roots':
        _fill(c, Bk.oval(50, 74, 34, 10), 0xAA040302, 3);
        _hazeOval(c, 50, 72, 30, 8, m, 0.45);
        for (var j = 0; j < 5; j++) {
          final a = -_pi / 2 + (j - 2) * 0.48;
          final bx = 50 + math.cos(a + _pi / 2) * 0 + (j - 2) * 12.0;
          final tip = Offset(50 + math.cos(a) * 34 + (j - 2) * 2, 52 + math.sin(a) * 34);
          final root = Path()
            ..moveTo(bx - 4.5, 78)
            ..quadraticBezierTo(bx + (j - 2) * 4 - 8, 58, tip.dx, tip.dy)
            ..quadraticBezierTo(bx + (j - 2) * 4 + 2, 58, bx + 4.5, 78)
            ..close();
          _form(c, root, 0xFF4A3828, rim: m, rimA: 0.75, hi: 0.32);
          c.save();
          c.clipPath(root);
          Bk.grain(c, root, ArtRng(j + 3), 40, 0.3, 0.8, 0xFF000000, 0.35);
          c.restore();
        }
        final cr = Bk.poly([24, 78, 36, 74, 50, 80, 62, 74, 76, 78], close: false);
        _glowLine(c, cr, m, 1.2, 0.8, k);
        _motes(c, rng, 6, 50, 56, 30, m);
      case 'bloom':
        _glow(c, 50, 50, 40, m, 0.35);
        for (var j = 0; j < 7; j++) {
          final a = j / 7 * _pi * 2 - _pi / 2;
          final pe = Bk.leaf(50, 50, a, 34, 11);
          _form(c, pe, j.isEven ? 0xFF5A6A44 : 0xFF4A5A3A, rim: m, rimA: 0.8, hi: 0.35, occ: 0.4);
          _line(c, Path()
            ..moveTo(50, 50)
            ..lineTo(50 + math.cos(a) * 26, 50 + math.sin(a) * 26), 0x44000000, 0.8);
        }
        for (var j = 0; j < 5; j++) {
          final a = j / 5 * _pi * 2;
          final pe = Bk.leaf(50, 50, a, 17, 6);
          _form(c, pe, 0xFF8A5A3A, shadow: false, rim: m, occ: 0.3);
        }
        _glow(c, 50, 50, 16, m, 0.9);
        _rad(c, Bk.circle(50, 50, 6.5), 49, 49, 7, [0xFFFFFFE0, 0xFFFFC860, 0xFFB06A1A]);
        _motes(c, rng, 10, 50, 50, 38, k);
      case 'wild_form':
        _smoke(c, rng, 6, 50, 82, 20, 0xFF2A3A20, 0.4);
        _glow(c, 50, 52, 36, m, 0.3);
        // spectral antlers
        for (final sd in [-1.0, 1.0]) {
          final ant = Path()
            ..moveTo(50 + sd * 10, 30)
            ..quadraticBezierTo(50 + sd * 20, 18, 50 + sd * 30, 10)
            ..moveTo(50 + sd * 18, 20)
            ..lineTo(50 + sd * 16, 8)
            ..moveTo(50 + sd * 25, 14)
            ..lineTo(50 + sd * 36, 18);
          _glowLine(c, ant, m, 1.6, 0.75, k);
        }
        final head = Path()
          ..moveTo(50, 31)
          ..lineTo(63, 27)
          ..lineTo(73, 13)
          ..lineTo(75, 37)
          ..quadraticBezierTo(81, 49, 72, 59)
          ..lineTo(60, 73)
          ..lineTo(54, 86)
          ..lineTo(46, 86)
          ..lineTo(40, 73)
          ..lineTo(28, 59)
          ..quadraticBezierTo(19, 49, 25, 37)
          ..lineTo(27, 13)
          ..lineTo(37, 27)
          ..close();
        _form(c, head, 0xFF262C2A, rim: m, rimA: 0.95, hi: 0.3, lo: 0.85);
        c.save();
        c.clipPath(head);
        for (var j = 0; j < 14; j++) {
          final x = 28 + rng.next() * 44, y = 32 + rng.next() * 40;
          _seg(c, x, y, x + rng.signed() * 2, y + 5, 0x33000000, 0.8);
        }
        _fill(c, Bk.poly([40, 62, 50, 58, 60, 62, 56, 86, 44, 86]), 0x24FFFFFF, 2);
        c.restore();
        for (final sd in [-1.0, 1.0]) {
          final eye = Path()
            ..moveTo(50 + sd * 5, 52)
            ..lineTo(50 + sd * 15, 46)
            ..lineTo(50 + sd * 13, 51)
            ..close();
          _glow(c, 50 + sd * 11, 50, 9, m, 0.9);
          _addFill(c, eye, withA(k, 1));
        }
        _fill(c, Bk.oval(50, 83, 3.2, 2.2), 0xFF050505);
      case 'claw':
        _glow(c, 50, 50, 34, m, 0.3);
        for (var j = 0; j < 3; j++) {
          final o = (j - 1) * 14.0;
          final sl = Path()
            ..moveTo(70 + o, 14 + o * 0.2)
            ..quadraticBezierTo(48 + o, 46, 28 + o, 84 + o * 0.2);
          _line(c, sl.shift(const Offset(1.5, 2)), 0xAA000000, 6, 2);
          _line(c, sl, 0xFF1A1208, 5.4);
          _glowLine(c, sl, m, 2.6, 1, 0xFFFFFFF0);
        }
        _sparks(c, rng, 12, 50, 50, 36, m, 5);
      // ---------------- Umbra
      case 'shadow_blade':
        final arc = Path()..addArc(Rect.fromCircle(center: const Offset(46, 54), radius: 32), 2.6, 2.6);
        _glowLine(c, arc, m, 3.2, 0.7, k);
        _smoke(c, rng, 6, 26, 40, 12, 0xFF2A1A40, 0.35);
        final blade = Path()
          ..moveTo(31, 69)
          ..quadraticBezierTo(42, 40, 85, 14)
          ..quadraticBezierTo(64, 46, 43, 79)
          ..close();
        _metal(c, blade, 0xFF77758A, rim: m);
        _line(c, Path()
          ..moveTo(35, 71)
          ..quadraticBezierTo(48, 44, 83, 16), 0x55000000, 1.4, 0.6);
        _glowLine(c, Path()
          ..moveTo(43, 78)
          ..quadraticBezierTo(64, 46, 84, 15), m, 1.5, 0.9, k);
        final guard = Bk.poly([29.9, 64.1, 47.1, 80.7, 44.1, 83.9, 26.9, 67.3]);
        _metal(c, guard, 0xFF5E5870, rim: m);
        final grip = Bk.poly([35.4, 75.6, 38.4, 78.4, 29.3, 87.6, 26.3, 84.8]);
        _form(c, grip, 0xFF201A24, shadow: false, occ: 0.3);
        _gem(c, 26.5, 87.5, 3, m, 0.6);
      case 'shadow_step':
        _smoke(c, rng, 8, 30, 58, 16, 0xFF2A1A40, 0.5);
        for (var j = 2; j >= 0; j--) {
          final ox = 26 + j * 15.0;
          final fig = Path()
            ..addOval(Rect.fromCircle(center: Offset(ox + 8, 36), radius: 8))
            ..moveTo(ox - 6, 80)
            ..quadraticBezierTo(ox - 6, 48, ox + 8, 46)
            ..quadraticBezierTo(ox + 22, 48, ox + 22, 80)
            ..close();
          if (j == 2) {
            _form(c, fig, 0xFF1E1A26, rim: m, rimA: 1, hi: 0.25, lo: 0.85);
            for (final sd in [-1.0, 1.0]) {
              _addFill(c, Bk.oval(ox + 8 + sd * 3, 37, 1.6, 0.9), withA(k, 1));
            }
            _glow(c, ox + 8, 37, 8, m, 0.6);
          } else {
            _addFill(c, fig, withA(m, 0.14 + j * 0.08), 2.5);
          }
        }
        final sw = Path()
          ..moveTo(14, 66)
          ..quadraticBezierTo(36, 74, 56, 62);
        _glowLine(c, sw, m, 2, 0.8, k);
        _motes(c, rng, 7, 40, 56, 30, m);
      case 'veil':
        final hood = Path()
          ..moveTo(50, 14)
          ..quadraticBezierTo(74, 18, 78, 48)
          ..quadraticBezierTo(82, 74, 88, 90)
          ..lineTo(12, 90)
          ..quadraticBezierTo(18, 74, 22, 48)
          ..quadraticBezierTo(26, 18, 50, 14)
          ..close();
        _form(c, hood, 0xFF2A2236, rim: m, rimA: 0.8, hi: 0.3, lo: 0.85);
        c.save();
        c.clipPath(hood);
        for (final f in const [
          [36.0, 44.0, 26.0, 90.0],
          [64.0, 44.0, 74.0, 90.0],
          [50.0, 70.0, 50.0, 92.0],
        ]) {
          final fp = Path()
            ..moveTo(f[0], f[1])
            ..quadraticBezierTo((f[0] + f[2]) / 2 + 2, (f[1] + f[3]) / 2, f[2], f[3]);
          _line(c, fp, 0x77000000, 4, 2);
          _line(c, fp.shift(const Offset(-2.4, 0)), 0x22D8C8F0, 1.4, 0.8);
        }
        c.restore();
        final face = Path()
          ..moveTo(50, 26)
          ..quadraticBezierTo(66, 30, 66, 54)
          ..quadraticBezierTo(58, 68, 50, 70)
          ..quadraticBezierTo(42, 68, 34, 54)
          ..quadraticBezierTo(34, 30, 50, 26)
          ..close();
        _fill(c, face, 0xFF050408);
        Bk.inner(c, face, 4, 0xFF000000, 0.8);
        for (final sd in [-1.0, 1.0]) {
          _glow(c, 50 + sd * 7, 48, 7, m, 0.9);
          _addFill(c, Bk.oval(50 + sd * 7, 48, 2.6, 1.2), withA(k, 1));
        }
        // veil of smoke over
        for (var j = 0; j < 3; j++) {
          final y = 58.0 + j * 10;
          final w = Path()
            ..moveTo(12, y + 6)
            ..quadraticBezierTo(34, y - 6, 52, y + 2)
            ..quadraticBezierTo(70, y + 10, 90, y - 2);
          _glowLine(c, w, m, 2.4, 0.3);
        }
      case 'mark':
        // silhouette of a target
        final fig = Path()
          ..addOval(Rect.fromCircle(center: const Offset(50, 44), radius: 11))
          ..moveTo(26, 92)
          ..quadraticBezierTo(26, 60, 50, 58)
          ..quadraticBezierTo(74, 60, 74, 92)
          ..close();
        _form(c, fig, 0xFF201A28, hi: 0.2, lo: 0.85, rim: m, rimA: 0.5);
        _glow(c, 50, 46, 30, 0xFFE04C8A, 0.4);
        final ring = Bk.circle(50, 46, 24);
        _glowLine(c, ring, 0xFFE04C8A, 1.6, 0.9, 0xFFFFD0EA);
        final tri = Bk.poly([50, 26, 67, 56, 33, 56]);
        _glowLine(c, tri, 0xFFE04C8A, 1.4, 0.9, 0xFFFFD0EA);
        for (var j = 0; j < 4; j++) {
          final a = j * _pi / 2;
          final p = Path()
            ..moveTo(50 + math.cos(a) * 26, 46 + math.sin(a) * 26)
            ..lineTo(50 + math.cos(a) * 34, 46 + math.sin(a) * 34);
          _glowLine(c, p, 0xFFE04C8A, 1.6, 0.9);
        }
        _glow(c, 50, 46, 6, 0xFFFFFFFF, 0.8);
      // ---------------- Brann
      case 'hammer_swing':
        final arc = Path()..addArc(Rect.fromCircle(center: const Offset(36, 66), radius: 40), -1.75, 1.4);
        _glowLine(c, arc, m, 3, 0.55, k);
        final handle = Bk.poly([22, 84, 26, 88, 60, 44, 56, 40]);
        _form(c, handle, 0xFF4A3424, occ: 0.3);
        for (final t in const [0.15, 0.35]) {
          final x = 24 + 34 * t, y = 86 - 44 * t;
          _metal(c, Bk.poly([x - 4, y - 1, x + 1, y - 5, x + 4, y - 1.5, x - 1, y + 3]), 0xFF9A7442, shadow: false, occ: 0);
        }
        final head = Bk.poly([44, 30, 62, 14, 82, 36, 64, 52]);
        _metal(c, head, 0xFF8A6A40, rim: m);
        final face = Bk.poly([62, 14, 68, 9, 88, 31, 82, 36]);
        _metal(c, face, 0xFF7A7C84, shadow: false);
        final face2 = Bk.poly([44, 30, 38, 35, 58, 57, 64, 52]);
        _metal(c, face2, 0xFF6A6C74, shadow: false);
        _rune(c, 63, 33, 6, m, 1, 0);
        _glow(c, 63, 33, 14, m, 0.45);
        _sparks(c, rng, 8, 62, 30, 28, m, 4);
      case 'runic_charge':
        _smoke(c, rng, 8, 22, 64, 14, 0xFF3A3028, 0.5);
        for (var j = 0; j < 3; j++) {
          final x = 30.0 + j * 16;
          final ch = Path()
            ..moveTo(x, 24)
            ..lineTo(x + 20, 50)
            ..lineTo(x, 76)
            ..lineTo(x + 7, 76)
            ..lineTo(x + 27, 50)
            ..lineTo(x + 7, 24)
            ..close();
          _metal(c, ch, j == 2 ? 0xFFAA7E4A : 0xFF8A6640, rim: m);
          _glowLine(c, Path()
            ..moveTo(x + 7, 24)
            ..lineTo(x + 27, 50)
            ..lineTo(x + 7, 76), m, 1.0, 0.4 + j * 0.25, k);
        }
        for (var j = 0; j < 4; j++) {
          final y = 34.0 + j * 10;
          _glowLine(c, Path()
            ..moveTo(8, y)
            ..lineTo(26, y), m, 1.0, 0.5);
        }
        _glow(c, 80, 50, 14, m, 0.7);
      case 'bulwark':
        final arc = Path()..addArc(Rect.fromCircle(center: const Offset(50, 60), radius: 36), -_pi + 0.4, _pi - 0.8);
        _glowLine(c, arc, m, 3.2, 0.8, k);
        for (var j = 0; j < 7; j++) {
          final a = -_pi + 0.5 + j * (_pi - 1.0) / 6;
          final p = Path()
            ..moveTo(50 + math.cos(a) * 32, 60 + math.sin(a) * 32)
            ..lineTo(50 + math.cos(a) * 40, 60 + math.sin(a) * 40);
          _glowLine(c, p, m, 1.0, 0.8);
        }
        final sh = Path()
          ..moveTo(32, 30)
          ..lineTo(68, 30)
          ..lineTo(70, 66)
          ..quadraticBezierTo(62, 82, 50, 88)
          ..quadraticBezierTo(38, 82, 30, 66)
          ..close();
        _metal(c, sh, 0xFF8E6A40, rim: m);
        final inner = _sc(sh, 50, 58, 0.78);
        _form(c, inner, 0xFF3A3A40, shadow: false, occ: 0.5);
        _rune(c, 50, 56, 10, m, 1, 1);
        _glow(c, 50, 56, 16, m, 0.4);
        for (final p in const [
          [35.0, 34.0],
          [65.0, 34.0],
          [50.0, 84.0],
        ]) {
          _rivet(c, p[0], p[1], 1.8, 0xFFB08A50);
        }
      case 'earthquake':
        _fill(c, Bk.circle(50, 50, 46), 0xFF1A1612);
        Bk.grain(c, Bk.circle(50, 50, 46), ArtRng(6), 140, 0.4, 1.4, 0xFF000000, 0.35);
        final slabs = [
          Bk.poly([16, 30, 40, 20, 46, 44, 22, 52]),
          Bk.poly([54, 16, 82, 26, 76, 46, 56, 42]),
          Bk.poly([58, 54, 84, 56, 76, 82, 54, 74]),
          Bk.poly([18, 60, 44, 58, 46, 84, 24, 80]),
        ];
        for (final s in slabs) {
          _form(c, s, 0xFF4A4036, rim: m, rimA: 0.5, hi: 0.35, occ: 0.4);
        }
        for (var j = 0; j < 6; j++) {
          final a = j / 6 * _pi * 2 + 0.3;
          final p = Path()..moveTo(50, 50);
          var x = 50.0, y = 50.0;
          for (var q = 1; q <= 4; q++) {
            x = 50 + math.cos(a + rng.signed() * 0.25) * q * 11;
            y = 50 + math.sin(a + rng.signed() * 0.25) * q * 11;
            p.lineTo(x, y);
          }
          _line(c, p, 0xFF020202, 3.4);
          _glowLine(c, p, m, 1.4, 0.9, k);
        }
        _glow(c, 50, 50, 18, m, 0.8);
        _sparks(c, rng, 10, 50, 50, 30, 0xFFC8B8A0, 4);
      // ---------------- Kael
      case 'astral_arrow':
        _motes(c, rng, 8, 40, 60, 26, m);
        _arrow(c, 18, 82, 80, 20, m, s: 1.6);
        Fx.flare(c, 80, 20, 14, k & 0xFFFFFF, 1);
      case 'volley':
        _arrow(c, 22, 84, 50, 14, m, s: 0.95);
        _arrow(c, 16, 76, 80, 30, m, s: 0.95);
        _arrow(c, 28, 88, 86, 58, m, s: 0.95);
        for (final p in const [
          [50.0, 14.0],
          [80.0, 30.0],
          [86.0, 58.0],
        ]) {
          Fx.flare(c, p[0], p[1], 9, k & 0xFFFFFF, 0.9);
        }
      case 'tumble':
        final sw = Path()..addArc(Rect.fromCircle(center: const Offset(50, 52), radius: 28), 2.4, 4.4);
        _glowLine(c, sw, m, 3.6, 0.8, k);
        const a = 2.4 + 4.4;
        final hx = 50 + math.cos(a) * 28, hy = 52 + math.sin(a) * 28;
        final head = Bk.poly([hx + 9, hy + 6, hx - 6, hy + 4, hx + 4, hy - 8]);
        _addFill(c, head, withA(k, 0.95));
        _glow(c, hx, hy, 10, m, 0.7);
        final sw2 = Path()..addArc(Rect.fromCircle(center: const Offset(50, 52), radius: 18), 3.0, 3.6);
        _glowLine(c, sw2, m, 1.6, 0.5);
        final cloak = Bk.circle(50, 52, 10);
        _form(c, cloak, 0xFF1E4A50, rim: m, hi: 0.35);
        _fill(c, Bk.poly([40, 52, 60, 52, 50, 66]), 0x44000000, 1.5);
        _smoke(c, rng, 5, 30, 78, 10, 0xFF8A9090, 0.2);
      case 'zenith_arrow':
        // descending beam
        _addFill(c, Bk.poly([46, 0, 54, 0, 58, 80, 42, 80]), withA(m, 0.16), 3);
        _addFill(c, Bk.poly([48.5, 0, 51.5, 0, 52.5, 76, 47.5, 76]), withA(k, 0.35), 1.2);
        _fill(c, Bk.oval(50, 80, 30, 8), 0x99020406, 2.5);
        _glowLine(c, Bk.oval(50, 80, 24, 6.5), m, 1.6, 0.9, k);
        _glowLine(c, Bk.oval(50, 80, 14, 3.8), m, 1.0, 0.7, k);
        _arrow(c, 50, 14, 50, 70, m, s: 1.2, trail: false);
        Fx.flare(c, 50, 74, 18, k & 0xFFFFFF, 1);
        _motes(c, rng, 10, 50, 50, 34, m);
      // ---------------- third spells
      case 'ember_orb':
        _smoke(c, rng, 6, 28, 70, 12, 0xFF140806, 0.55);
        for (var j = 0; j < 14; j++) {
          final t = j / 13;
          final x = 18 + t * 30 + rng.signed() * 5, y = 82 - t * 26 + rng.signed() * 5;
          final r = 0.8 + t * 1.6;
          _glow(c, x, y, r * 4, m, 0.5);
          _addFill(c, Bk.circle(x, y, r), withA(k, 0.8));
        }
        _glow(c, 58, 44, 36, m, 0.6);
        for (var j = 0; j < 8; j++) {
          final a = j / 8 * _pi * 2 + 0.4;
          _flame(c, 58 + math.cos(a) * 13, 44 + math.sin(a) * 13, a + 0.5, 13, 7);
        }
        final orb = Bk.circle(58, 44, 16);
        _rad(c, orb, 54, 40, 18, [0xFFFFF8E0, 0xFFFFC050, 0xFFE05A14, 0xFF6A1406], const [0, 0.3, 0.7, 1]);
        c.save();
        c.clipPath(orb);
        final sw = Path()..addArc(Rect.fromCircle(center: const Offset(58, 44), radius: 10), 0.6, 3.6);
        _glowLine(c, sw, 0xFFFFF0B0, 1.0, 0.6);
        Bk.inner(c, orb, 3, 0xFF3A0802, 0.5);
        c.restore();
        _glow(c, 55, 41, 8, 0xFFFFFFFF, 0.7);
        _sparks(c, rng, 10, 58, 44, 30, 0xFFFFB050, 4);
      case 'frost_lance':
        final trail = Path()
          ..moveTo(6, 94)
          ..lineTo(40, 60);
        _glowLine(c, trail, m, 4, 0.35, k);
        _smoke(c, rng, 5, 20, 80, 10, 0xFF9ACCE8, 0.12);
        _ice(c, 16, 84, 88, 12, 5.5, col: 0xFF94D2F0, glowA: 0.45);
        // stun burst at the tip
        _glowLine(c, Bk.circle(80, 20, 9), m, 1.0, 0.7, k);
        for (var j = 0; j < 6; j++) {
          final a = j / 6 * _pi * 2 + 0.3;
          final p = Path()
            ..moveTo(80 + math.cos(a) * 11, 20 + math.sin(a) * 11)
            ..lineTo(80 + math.cos(a) * 16, 20 + math.sin(a) * 16);
          _glowLine(c, p, m, 1.0, 0.8);
        }
        Fx.flare(c, 86, 14, 12, 0xF0FCFF, 1);
        _motes(c, rng, 6, 44, 56, 30, 0xFFDFF8FF);
      case 'brambles':
        _fill(c, Bk.oval(50, 66, 38, 15), 0xAA040302, 3);
        _hazeOval(c, 50, 64, 26, 10, m, 0.45);
        final order = [for (var j = 0; j < 9; j++) j]
          ..sort((x, y) => math.sin(x / 9 * _pi * 2).compareTo(math.sin(y / 9 * _pi * 2)));
        for (final j in order) {
          final a = j / 9 * _pi * 2 + 0.2;
          final bx = 50 + math.cos(a) * 31, by = 68 + math.sin(a) * 12;
          final back = math.sin(a) < 0;
          final h = back ? 30.0 : 40.0;
          final tx = bx + (50 - bx) * 0.55, ty = by - h;
          final cx = bx - (50 - bx) * 0.25, cy = by - h * 0.75;
          Offset q(double t) => Offset((1 - t) * (1 - t) * bx + 2 * (1 - t) * t * cx + t * t * tx,
              (1 - t) * (1 - t) * by + 2 * (1 - t) * t * cy + t * t * ty);
          final curlR = back ? 3.0 : 4.0;
          final side = tx < 50 ? 1.0 : -1.0;
          final vine = Path()
            ..moveTo(bx, by)
            ..quadraticBezierTo(cx, cy, tx, ty)
            ..arcTo(Rect.fromCircle(center: Offset(tx + side * curlR, ty), radius: curlR), side > 0 ? _pi : 0,
                side * 4.2, false);
          final w = back ? 3.4 : 4.8;
          _line(c, vine.shift(const Offset(1.2, 2)), 0x88000000, w + 1, 1.2);
          _line(c, vine, back ? 0xFF3A2C1E : 0xFF5A4430, w);
          _line(c, vine.shift(const Offset(-0.6, -0.6)), withA(0xFFB8986A, back ? 0.3 : 0.6), 1.1);
          for (final t in const [0.25, 0.5, 0.75]) {
            final p0 = q(t), p1 = q(t + 0.02);
            final dx = p1.dx - p0.dx, dy = p1.dy - p0.dy;
            final l = math.sqrt(dx * dx + dy * dy);
            final nx = -dy / l, ny = dx / l;
            for (final sd in [-1.0, 1.0]) {
              final th = Bk.poly([
                p0.dx - dx / l * 1.6, p0.dy - dy / l * 1.6,
                p0.dx + dx / l * 1.6, p0.dy + dy / l * 1.6,
                p0.dx + nx * sd * (w * 0.5 + 4) + dx / l * 2.5, p0.dy + ny * sd * (w * 0.5 + 4) + dy / l * 2.5,
              ]);
              _fill(c, th, back ? 0xFF6A5A42 : 0xFFC8AA78);
            }
          }
          if (!back) _glow(c, tx, ty, 5, m, 0.6);
        }
        _glow(c, 50, 62, 12, m, 0.6);
        _motes(c, rng, 6, 50, 50, 30, m);
      case 'void_kunai':
        for (var j = 0; j < 4; j++) {
          final o = (j - 1.5) * 7;
          _glowLine(c, Path()
            ..moveTo(10 + o * 0.7, 62 + o)
            ..lineTo(44 + o * 0.7, 38 + o), m, 1.0, 0.45 + (j.isEven ? 0.15 : 0));
        }
        _smoke(c, rng, 5, 28, 56, 10, 0xFF2A1A40, 0.4);
        // kunai pointing up-right (axis (0.78,-0.62))
        final blade = Bk.poly([84, 18, 70.8, 36.7, 62.2, 38.6, 59.0, 34.6, 62.8, 26.5]);
        final bl = Bk.poly([84, 18, 62.8, 26.5, 59.0, 34.6, 60.6, 36.6]);
        _glow(c, 68, 30, 16, m, 0.6);
        _metal(c, blade, 0xFF6E6A82, rim: m);
        _fill(c, bl, 0x30FFFFFF);
        _seg(c, 84, 18, 60.6, 36.6, 0x66FFFFFF, 0.7);
        _glowLine(c, Bk.poly([84, 18, 70.8, 36.7], close: false), m, 0.8, 0.9, k);
        final grip = Bk.poly([61.96, 38.3, 59.2, 34.9, 46.7, 44.8, 49.5, 48.2]);
        _form(c, grip, 0xFF221C2A, shadow: false, occ: 0.3);
        c.save();
        c.clipPath(grip);
        for (var q = 0; q < 5; q++) {
          final d = 2 + q * 3.2;
          final x = 60.6 - 0.78 * d, y = 36.6 + 0.62 * d;
          _seg(c, x - 1.5 - 0.78, y - 1.9 + 0.62, x + 1.5 + 0.78, y + 1.9 - 0.62, 0x77A090C8, 0.8);
        }
        c.restore();
        final ring = Bk.circle(44.5, 49.4, 4.6);
        _line(c, ring.shift(const Offset(0.6, 0.9)), 0x99000000, 2.6, 0.5);
        _line(c, ring, 0xFF6E6A82, 1.8);
        _line(c, ring.shift(const Offset(-0.3, -0.4)), 0x88E8E0F8, 0.6);
        Fx.flare(c, 84, 18, 9, k & 0xFFFFFF, 0.9);
      case 'shockwave':
        _fill(c, Bk.circle(50, 50, 46), 0x55000000);
        // wave cone toward top-right
        for (var j = 1; j <= 3; j++) {
          final r = 16.0 + j * 15;
          final arc = Path()..addArc(Rect.fromCircle(center: const Offset(26, 74), radius: r), -1.45, 1.3);
          _glowLine(c, arc, m, 2.6 - j * 0.4, 1.0 - j * 0.18, k);
          const am = -0.8;
          _rune(c, 26 + math.cos(am) * r, 74 + math.sin(am) * r, 3.2, m, 0.9 - j * 0.15, j);
        }
        for (var j = 0; j < 3; j++) {
          final a = -1.2 + j * 0.45;
          final p = Path()..moveTo(30, 72);
          for (var q = 1; q <= 2; q++) {
            p.lineTo(30 + math.cos(a + rng.signed() * 0.3) * q * 9, 72 + math.sin(a + rng.signed() * 0.3) * q * 9);
          }
          _line(c, p, 0xFF020202, 2.2);
          _glowLine(c, p, m, 0.7, 0.5);
        }
        // hammer head slamming
        final head = Bk.poly([12, 66, 30, 58, 38, 74, 20, 82]);
        _metal(c, head, 0xFF8A6A40, rim: m);
        _fill(c, Bk.poly([12, 66, 30, 58, 31.5, 61, 13.5, 69]), 0x33FFFFFF);
        final handle = Bk.poly([24, 64, 28, 62, 18, 40, 14, 42]);
        _form(c, handle, 0xFF4A3424, occ: 0.3);
        _rune(c, 25, 70, 4, m, 1, 0);
        _glow(c, 28, 74, 16, m, 0.6);
        _sparks(c, rng, 10, 30, 70, 18, 0xFFC8B8A0, 4);
      case 'binding_arrow':
        // binding sigil at the impact
        const ix = 66.0, iy = 36.0;
        _glow(c, ix, iy, 24, m, 0.45);
        _glowLine(c, Bk.oval(ix, iy, 18, 18), m, 1.2, 0.8, k);
        for (var j = 0; j < 8; j++) {
          final a = j / 8 * _pi * 2 + 0.2;
          final x = ix + math.cos(a) * 18, y = iy + math.sin(a) * 18;
          final link = Path()
            ..addOval(Rect.fromCenter(center: Offset(x, y), width: j.isOdd ? 4.2 : 7.5, height: j.isOdd ? 7.5 : 4.2));
          _line(c, link.shift(const Offset(0.6, 0.9)), 0x99000000, 2.4, 0.5);
          _line(c, link, 0xFF8A949E, 1.8);
          _line(c, link.shift(const Offset(-0.3, -0.4)), 0xAAF0F8FF, 0.6);
        }
        for (var j = 0; j < 3; j++) {
          final a = 1.6 + j * 0.6;
          final p = Path()
            ..moveTo(ix + math.cos(a) * 20, iy + math.sin(a) * 20)
            ..quadraticBezierTo(ix + math.cos(a + 0.4) * 30, iy + math.sin(a + 0.4) * 30, ix + math.cos(a) * 38,
                iy + math.sin(a) * 38);
          _glowLine(c, p, m, 0.9, 0.55);
        }
        _arrow(c, 14, 88, ix + 4, iy - 4, m, s: 1.2);
        Fx.flare(c, ix, iy, 12, k & 0xFFFFFF, 1);
      case 'glass_step':
        final dash = Path()
          ..moveTo(10, 74)
          ..quadraticBezierTo(36, 62, 60, 58);
        _glowLine(c, dash, m, 2.6, 0.75, k);
        // afterimage outline
        final ghost = Path()
          ..moveTo(26, 34)
          ..quadraticBezierTo(35, 38, 34, 50)
          ..quadraticBezierTo(38, 60, 39, 82)
          ..lineTo(13, 82)
          ..quadraticBezierTo(14, 60, 18, 50)
          ..quadraticBezierTo(17, 38, 26, 34)
          ..close();
        _glowLine(c, ghost, m, 0.8, 0.4);
        for (var j = 0; j < 12; j++) {
          final x = 14 + rng.next() * 46, y = 54 + rng.next() * 30;
          final r = 1.4 + rng.next() * 2.6;
          final a = rng.next() * _pi;
          final sh = Bk.poly([
            x + math.cos(a) * r, y + math.sin(a) * r,
            x + math.cos(a + 2.3) * r * 0.7, y + math.sin(a + 2.3) * r * 0.7,
            x + math.cos(a + 4.0) * r * 0.9, y + math.sin(a + 4.0) * r * 0.9,
          ]);
          _addFill(c, sh, withA(lightC(m, 0.5), 0.7));
          Bk.edge(c, sh, 0xAAFFFFFF, 0.4);
        }
        // Vesper arriving
        final me = Path()
          ..moveTo(70, 22)
          ..quadraticBezierTo(80, 26, 79, 40)
          ..quadraticBezierTo(85, 52, 86, 82)
          ..lineTo(56, 82)
          ..quadraticBezierTo(58, 54, 61, 40)
          ..quadraticBezierTo(60, 26, 70, 22)
          ..close();
        _form(c, me, 0xFF4A4552, rim: m, rimA: 0.9, hi: 0.32, lo: 0.85);
        final face = Bk.oval(70.5, 35, 5, 6.5);
        _fill(c, face, 0xFF060508);
        for (final sd in [-1.0, 1.0]) {
          _addFill(c, Bk.oval(70.5 + sd * 2.2, 35.5, 1.2, 0.6), withA(k, 1));
        }
        _glow(c, 70.5, 35.5, 6, m, 0.5);
        _sparks(c, rng, 8, 40, 66, 22, 0xFFF08CC0, 3);
      // ---------------- Vesper
      case 'glass_dagger':
        final trail = Path()
          ..moveTo(10, 90)
          ..quadraticBezierTo(22, 74, 38, 64);
        _glowLine(c, trail, m, 2.6, 0.6, k);
        _motes(c, rng, 6, 30, 70, 18, 0xFFF08CC0);
        // smoked-silver hilt
        final guard = Bk.poly([30.5, 57.5, 46.5, 73.5, 43.5, 76.5, 27.5, 60.5]);
        _metal(c, guard, 0xFF6E6A74, rim: m);
        final grip = Bk.poly([35.5, 69.5, 38.5, 72.5, 27, 84, 24, 81]);
        _form(c, grip, 0xFF221E26, shadow: false, occ: 0.3);
        _gem(c, 24.5, 83.5, 2.8, m, 0.6);
        // translucent glass blade
        final blade = Bk.poly([37, 62, 80, 17, 86, 13, 82, 20, 42, 67]);
        Bk.ao(c, blade, blur: 2.2, a: 0.5, dx: 2, dy: 3);
        _fill(c, blade, 0x55F4E4EE);
        _addFill(c, Bk.poly([37, 62, 86, 13, 39.5, 64.5]), 0x40FFE8F4);
        _fill(c, Bk.poly([39.5, 64.5, 86, 13, 42, 67]), 0x30402030);
        _seg(c, 39.5, 64.5, 85, 14, 0xCCFFFFFF, 0.7);
        _glowLine(c, Bk.poly([42, 67, 82, 20, 86, 13], close: false), m, 0.9, 0.8, 0xFFFFF0F8);
        Bk.edge(c, blade, 0xCCFFE0F0, 0.6);
        Fx.flare(c, 84, 15, 11, 0xFFE8F4, 1);
        Fx.flare(c, 60, 40, 5, 0xF08CC0, 0.7, 0.5);
      case 'mirage':
        Path fig(double ox) => Path()
          ..moveTo(ox + 1, 19)
          ..quadraticBezierTo(ox + 13, 24, ox + 11, 42)
          ..quadraticBezierTo(ox + 17, 54, ox + 18, 88)
          ..lineTo(ox - 18, 88)
          ..quadraticBezierTo(ox - 17, 54, ox - 11, 42)
          ..quadraticBezierTo(ox - 12, 24, ox + 1, 19)
          ..close();
        // translucent double, fracturing into rose glass
        final dbl = fig(64);
        _addFill(c, dbl, withA(m, 0.22), 1.2);
        c.save();
        c.clipPath(dbl);
        final cr = Path()
          ..moveTo(64, 26)
          ..lineTo(60, 44)
          ..lineTo(68, 56)
          ..lineTo(62, 70)
          ..moveTo(60, 44)
          ..lineTo(52, 52)
          ..moveTo(68, 56)
          ..lineTo(77, 62);
        _glowLine(c, cr, m, 0.8, 0.9, 0xFFFFF0F8);
        c.restore();
        _glowLine(c, dbl, m, 0.8, 0.55);
        for (var j = 0; j < 9; j++) {
          final x = 70 + rng.next() * 20, y = 24 + rng.next() * 54;
          final r = 1.6 + rng.next() * 2.6;
          final a = rng.next() * _pi;
          final sh = Bk.poly([
            x + math.cos(a) * r, y + math.sin(a) * r,
            x + math.cos(a + 2.3) * r * 0.7, y + math.sin(a + 2.3) * r * 0.7,
            x + math.cos(a + 4.0) * r * 0.9, y + math.sin(a + 4.0) * r * 0.9,
          ]);
          _addFill(c, sh, withA(lightC(m, 0.5), 0.75));
          Bk.edge(c, sh, 0xAAFFFFFF, 0.4);
        }
        // the real Vesper, solid ash
        final me = fig(36);
        _form(c, me, 0xFF4A4552, rim: m, rimA: 0.9, hi: 0.32, lo: 0.85);
        c.save();
        c.clipPath(me);
        for (final f in const [30.0, 42.0]) {
          final fp = Path()
            ..moveTo(f, 52)
            ..quadraticBezierTo(f - 2, 70, f + (f < 36 ? -4 : 4), 90);
          _line(c, fp, 0x66000000, 3, 1.4);
        }
        c.restore();
        final face = Bk.oval(36.5, 35, 6, 7.5);
        _fill(c, face, 0xFF060508);
        Bk.inner(c, face, 2, 0xFF000000, 0.8);
        for (final sd in [-1.0, 1.0]) {
          _addFill(c, Bk.oval(36.5 + sd * 2.6, 35.5, 1.4, 0.7), withA(k, 1));
        }
        _glow(c, 36.5, 35.5, 7, m, 0.55);
        _sparks(c, rng, 8, 78, 50, 18, 0xFFF08CC0, 3);
      case 'shadow_trap':
        _fill(c, Bk.oval(50, 66, 38, 15), 0x99040306, 3);
        _glowLine(c, Bk.oval(50, 66, 34, 13), m, 1.4, 0.85, k);
        _glowLine(c, Bk.oval(50, 66, 24, 9), m, 0.8, 0.6);
        for (var j = 0; j < 12; j++) {
          final a = j / 12 * _pi * 2;
          final p = Path()
            ..moveTo(50 + math.cos(a) * 26, 66 + math.sin(a) * 10)
            ..lineTo(50 + math.cos(a) * 31, 66 + math.sin(a) * 12);
          _glowLine(c, p, m, 0.7, 0.5);
        }
        // jaws of dark thorns snapping shut
        for (var j = 0; j < 7; j++) {
          final a = _pi + j / 6 * _pi;
          final bx = 50 + math.cos(a) * 31, by = 66 + math.sin(a) * 12 + 4;
          final tx = 50 + math.cos(a) * 9, ty = 40 + math.sin(a) * 4 - (j == 3 ? 6 : 0);
          final mx = (bx + tx) / 2 + math.cos(a) * 8, my = (by + ty) / 2 - 6;
          final sp = Path()
            ..moveTo(bx - 3, by)
            ..quadraticBezierTo(mx, my, tx, ty)
            ..quadraticBezierTo(mx + 1, my + 4, bx + 3, by)
            ..close();
          _form(c, sp, 0xFF4A4252, rim: m, rimA: 0.85, hi: 0.35, occ: 0.3);
        }
        // chain
        for (var j = 0; j < 5; j++) {
          final x = 12.0 + j * 8.5, y = 84 - j * 4.0;
          final link = Path()
            ..addOval(Rect.fromCenter(center: Offset(x, y), width: j.isOdd ? 5 : 10, height: j.isOdd ? 9 : 5.5));
          _line(c, link.shift(const Offset(0.6, 0.9)), 0xAA000000, 3, 0.6);
          _line(c, link, 0xFF5E5A66, 2.2);
          _line(c, link.shift(const Offset(-0.4, -0.5)), 0x99D8D0E0, 0.7);
        }
        _glow(c, 50, 64, 14, m, 0.5);
      case 'smoke_veil':
        _glow(c, 50, 52, 40, 0xFF7A3A9A, 0.4);
        for (var j = 15; j >= 0; j--) {
          final a = j / 16 * _pi * 3.2 + 0.6;
          final d = 4 + j * 2.0;
          final x = 50 + math.cos(a) * d, y = 54 + math.sin(a) * d * 0.8;
          final r = 9 + rng.next() * 6 - j * 0.15;
          final puff = Bk.circle(x, y, r);
          _fill(c, puff.shift(const Offset(1.5, 2.5)), 0x99000000, r * 0.35);
          _rad(c, puff, x - r * 0.35, y - r * 0.4, r * 1.3,
              [j.isEven ? 0xFF6E6084 : 0xFF5E5272, 0xFF2E2640, 0xFF120E18], const [0, 0.5, 1]);
          _addFill(c, Bk.circle(x + r * 0.35, y + r * 0.4, r * 0.5), withA(m, 0.1), r * 0.4);
        }
        final sw = Path();
        for (var j = 0; j <= 48; j++) {
          final t = j / 48 * _pi * 3.4;
          final r = 4 + t * 3.0;
          final x = 50 + math.cos(t) * r, y = 52 + math.sin(t) * r * 0.85;
          if (j == 0) {
            sw.moveTo(x, y);
          } else {
            sw.lineTo(x, y);
          }
        }
        _glowLine(c, sw, 0xFF9A5AC8, 0.8, 0.3);
        _glow(c, 50, 52, 14, m, 0.8);
        Fx.flare(c, 50, 52, 12, 0xFFC8E6, 1, 0.3);
        Fx.flare(c, 40, 44, 5, 0xF08CC0, 0.8);
        Fx.flare(c, 61, 60, 4, 0xF08CC0, 0.7, 0.6);
        _motes(c, rng, 6, 50, 52, 22, m);
      default:
        if (_legacySubject(c, id, pal, rng) || _rosterSubject(c, id, pal, rng)) return;
        _glow(c, 50, 50, 30, m, 0.4);
        final st = Bk.circle(50, 50, 22);
        _form(c, st, 0xFF2E363A, rim: m, occ: 0.5);
        _rune(c, 50, 50, 12, m, 1, 0);
    }
  }
}
