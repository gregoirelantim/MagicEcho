// Bespoke shop item icons (items without a matching item art), in the
// painterly style of ItemIcons: soft vignette backdrop, shaded volumes,
// dark edges, one accent glow. Drawn in a 100x100 design space.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'art_kit.dart';

const double _pi = math.pi;
const int _common = 0xFFAEB8C4;
// (up to 512 px: the attack button is ~270-300 px on a phone at 3x and grows
// while held; above the last bucket the icon is drawn as vectors with all
// its blurs, every frame)
const List<int> _buckets = [48, 96, 160, 256, 384, 512];

/// Bespoke icons for shop items that have no matching item art (drawn in a
/// 100x100 box, scaled to [r]). Keyed by ShopItemDef.id.
class ShopItemArt {
  static final Map<String, void Function(Canvas c)> _painters = {
    'dagger': _dagger,
    'storm_bow': _stormBow,
    'twilight_blade': _twilightBlade,
    'crit_gem': _critGem,
    'mana_pearl': _manaPearl,
    'dawn_edge': _dawnEdge,
    'ruin_bow': _ruinBow,
    'gale_bow': _galeBow,
    'night_fang': _nightFang,
    'stalker_veil': _stalkerVeil,
    'rune_blade': _runeBlade,
    'arch_crown': _archCrown,
    'frost_scepter': _frostScepter,
    'torment_staff': _tormentStaff,
    'thorn_mail': _thornMail,
    'colossus_aegis': _colossusAegis,
    'iron_greaves': _ironGreaves,
    'mystic_treads': _mysticTreads,
    'waking_boots': _wakingBoots,
    'fury_boots': _furyBoots,
    'arcane_boots': _arcaneBoots,
    'glutton_boots': _gluttonBoots,
    'void_scepter': _voidScepter,
    'cascade_staff': _cascadeStaff,
    'soul_lantern': _soulLantern,
    'dawn_censer': _dawnCenser,
    'warden_locket': _wardenLocket,
    'titan_hammer': _titanHammer,
    'blood_axe': _bloodAxe,
    'warlord_pike': _warlordPike,
    'spirit_veil': _spiritVeil,
    'frost_bastion': _frostBastion,
    'long_sword': _longSword,
    'null_cloak': _nullCloak,
  };

  static final Map<String, ui.Picture> _pics = {};
  static final Map<String, ui.Image> _imgs = {};
  static final Paint _imgPaint = Paint()..filterQuality = FilterQuality.medium;

  static bool has(String id) => _painters.containsKey(id);

  /// Recorded once; small and medium sizes are served from a rasterised copy
  /// per size bucket (the blurs cost one drawImageRect per frame).
  static void paint(Canvas c, Rect r, String id) {
    final f = _painters[id];
    if (f == null) return;
    final pic = _pics[id] ??= () {
      final pr = ui.PictureRecorder();
      f(Canvas(pr));
      return pr.endRecording();
    }();
    final m = c.getTransform();
    final dpr = ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1.0;
    final px = math.max(r.width, r.height) * math.sqrt(m[0] * m[0] + m[1] * m[1]) * dpr;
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
    final img = _imgs['$id@$n'] ??= () {
      final pr = ui.PictureRecorder();
      Canvas(pr)
        ..scale(n / 100)
        ..drawPicture(pic);
      final p2 = pr.endRecording();
      final im = p2.toImageSync(n, n);
      p2.dispose();
      return im;
    }();
    c.drawImageRect(img, Rect.fromLTWH(0, 0, n.toDouble(), n.toDouble()), r, _imgPaint);
  }
}

// ============================================================== paint kit
// (small copies of the private ItemIcons helpers, same look)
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

void _lin(Canvas c, Path p, double x1, double y1, double x2, double y2, List<int> cols, [List<double>? st]) {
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

/// Painterly shaded volume (see ItemIcons).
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

void _rivet(Canvas c, double x, double y, double r, [int base = 0xFF8A8E96]) {
  final p = Bk.circle(x, y, r);
  _fill(c, Bk.circle(x + 0.5, y + 0.7, r), 0x88000000, 0.5);
  _rad(c, p, x - r * 0.35, y - r * 0.4, r * 1.5, [lightC(base, 0.7), base, darkC(base, 0.6)]);
}

void _gem(Canvas c, double x, double y, double r, int col, [double glowA = 0.6]) {
  final g = Bk.poly(
      [x, y - r, x + r * 0.85, y - r * 0.2, x + r * 0.55, y + r, x - r * 0.55, y + r, x - r * 0.85, y - r * 0.2]);
  _glow(c, x, y, r * 3, col, glowA);
  _rad(c, g, x - r * 0.3, y - r * 0.35, r * 1.5, [lightC(col, 0.7), col, darkC(col, 0.65)]);
  _fill(c, Bk.poly([x, y - r, x + r * 0.85, y - r * 0.2, x, y]), withA(lightC(col, 0.6), 0.35));
  _fill(c, Bk.poly([x - r * 0.55, y + r, x + r * 0.55, y + r, x, y]), 0x33000000);
  Bk.edge(c, g, withA(darkC(col, 0.7), 0.8), 0.6);
  Fx.flare(c, x - r * 0.3, y - r * 0.45, r * 0.9, 0xFFFFFF, 0.7);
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

/// Soft painterly brush strokes (backdrop texture).
void _brush(Canvas c, int seed, int light) {
  final rng = ArtRng(seed);
  for (var k = 0; k < 5; k++) {
    final x = 15 + rng.next() * 70, y = 15 + rng.next() * 70;
    final a = -0.7 + rng.signed() * 0.35;
    final l = 22 + rng.next() * 30;
    final p = Path()
      ..moveTo(x - math.cos(a) * l / 2, y - math.sin(a) * l / 2)
      ..quadraticBezierTo(
          x + rng.signed() * 6, y + rng.signed() * 6, x + math.cos(a) * l / 2, y + math.sin(a) * l / 2);
    _line(c, p, k.isEven ? withA(light, 0.035) : 0x22000000, 7 + rng.next() * 9, 3.5);
  }
}

/// Soft round dark vignette backdrop, tinted by the accent (as ItemIcons).
void _bg(Canvas c, int rar, int acc) {
  final p = Bk.circle(50, 50, 50);
  final mid = mixC(0xF41A2026, (acc & 0xFFFFFF) | 0xF4000000, 0.1);
  _rad(c, p, 48, 46, 50, [mid, 0xEE0C1014, 0x8A080B0E, 0x00060809], const [0, 0.55, 0.82, 1]);
  c.save();
  c.clipPath(Bk.circle(50, 50, 44));
  _brush(c, acc & 0xFFFF, lightC(acc, 0.5));
  c.restore();
  _haze(c, 32, 26, 40, 0xFFC8D2DC, 0.07);
  _haze(c, 52, 50, 36, acc, 0.24);
  _hazeOval(c, 50, 82, 34, 9, rar, rar == _common ? 0.16 : 0.32);
}

/// Sharp four-point glint.
void _glint(Canvas c, double x, double y, double r, int col, [double a = 1]) {
  _glow(c, x, y, r * 0.9, col, 0.6 * a);
  _addFill(c, Bk.star(x, y, r, r * 0.16, -_pi / 2, 4), withA(lightC(col, 0.6), 0.9 * a), 0.3);
  _addFill(c, Bk.star(x, y, r * 0.55, r * 0.1, -_pi / 4, 4), withA(0xFFFFFFFF, 0.6 * a));
}

/// Local frame: u along [a] from (ox, oy), v to its right; [k] scales.
class _Xf {
  final double ox, oy, ca, sa;
  _Xf(this.ox, this.oy, double a, [double k = 1])
      : ca = math.cos(a) * k,
        sa = math.sin(a) * k;
  Offset o(double u, double v) => Offset(ox + ca * u - sa * v, oy + sa * u + ca * v);
  Path p(Path q) => q.transform(Float64List(16)
    ..[0] = ca
    ..[1] = sa
    ..[4] = -sa
    ..[5] = ca
    ..[10] = 1
    ..[15] = 1
    ..[12] = ox
    ..[13] = oy);
  Path poly(List<double> uv, {bool close = true}) => p(Bk.poly(uv, close: close));
}

Offset _bez(List<Offset> q, double t) {
  final m = 1 - t;
  return q[0] * (m * m * m) + q[1] * (3 * m * m * t) + q[2] * (3 * m * t * t) + q[3] * (t * t * t);
}

Offset _bezD(List<Offset> q, double t) {
  final m = 1 - t;
  final d = (q[1] - q[0]) * (3 * m * m) + (q[2] - q[1]) * (6 * m * t) + (q[3] - q[2]) * (3 * t * t);
  final l = d.distance;
  return l == 0 ? const Offset(1, 0) : d / l;
}

/// Closed band along a cubic, width tapering from [w0] to [w1] (half widths).
Path _taper(List<Offset> q, double w0, double w1, [int n = 20]) {
  final l = <Offset>[], r = <Offset>[];
  for (var i = 0; i <= n; i++) {
    final t = i / n;
    final p = _bez(q, t), d = _bezD(q, t);
    final w = w0 + (w1 - w0) * t;
    final nn = Offset(-d.dy * w, d.dx * w);
    l.add(p + nn);
    r.add(p - nn);
  }
  final p = Path()..moveTo(l[0].dx, l[0].dy);
  for (final o in l.skip(1)) {
    p.lineTo(o.dx, o.dy);
  }
  for (final o in r.reversed) {
    p.lineTo(o.dx, o.dy);
  }
  return p..close();
}

Path _cubic(List<Offset> q) => Path()
  ..moveTo(q[0].dx, q[0].dy)
  ..cubicTo(q[1].dx, q[1].dy, q[2].dx, q[2].dy, q[3].dx, q[3].dy);

/// Wrapped grip + pommel below a guard at the local origin (u < 0).
void _hilt(Canvas c, _Xf t, double len, double w, int wrap, int metal, int gemCol) {
  final grip = t.p(_rr(-len, -w, 0, w, w * 0.7));
  _form(c, grip, wrap, hi: 0.3, occ: 0.35);
  for (var k = 1; k < 4; k++) {
    final u = -len * k / 4;
    final a = t.o(u - 1.4, -w), b = t.o(u + 1.4, w);
    _seg(c, a.dx, a.dy, b.dx, b.dy, withA(lightC(wrap, 0.45), 0.6), 0.9);
  }
  final pc = t.o(-len - w * 1.1, 0);
  _metal(c, Bk.circle(pc.dx, pc.dy, w * 1.5), metal, occ: 0.2);
  if (gemCol != 0) _gem(c, pc.dx, pc.dy, w * 0.75, gemCol, 0.45);
}

/// Steel blade in two lit halves (v < 0 side lit) + ridge and edge.
void _bladeShade(Canvas c, _Xf t, Path blade, Path litHalf, double tipU, int light, int dark, int edge) {
  final b0 = t.o(0, 0), b1 = t.o(tipU, 0);
  Bk.ao(c, blade, blur: 2.4, a: 0.7, dx: 2, dy: 3, color: 0xFF020304);
  _lin(c, blade, b0.dx, b0.dy, b1.dx, b1.dy, [darkC(dark, 0.2), dark, lightC(dark, 0.15)]);
  _lin(c, litHalf, b0.dx, b0.dy, b1.dx, b1.dy, [light, lightC(light, 0.35), light]);
  Bk.inner(c, blade, 1.4, 0xFF020406, 0.35);
  Bk.edge(c, blade, withA(edge, 0.9), 0.8);
}

// ============================================================== blades
/// Short quick dagger thrust up-right, gold hilt, speed streaks + afterimages.
void _dagger(Canvas c) {
  const acc = 0xFFF2C14E;
  _bg(c, _common, acc);
  final t = _Xf(44, 58, -_pi / 4);
  // motion lines trailing the thrust
  for (final s in const [
    [-15.0, -36.0, -14.0, 0.8],
    [15.0, -32.0, -10.0, 0.8],
    [-25.0, -24.0, -8.0, 0.55],
  ]) {
    final a = t.o(s[1], s[0]), b = t.o(s[2], s[0]);
    _glowLine(c, Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy), acc, 1.6, s[3]);
  }
  final blade = Path()
    ..moveTo(0, -5.6)
    ..quadraticBezierTo(18, -7.6, 40, 0)
    ..quadraticBezierTo(18, 7.6, 0, 5.6)
    ..close();
  final lit = Path()
    ..moveTo(0, -5.6)
    ..quadraticBezierTo(18, -7.6, 40, 0)
    ..lineTo(0, 0)
    ..close();
  // afterimages
  for (var k = 2; k >= 1; k--) {
    final d = k * 6.0;
    _addFill(c, t.p(blade).shift(Offset(-d, d)), withA(acc, 0.24 / k), 1.0);
  }
  final bp = t.p(blade);
  _bladeShade(c, t, bp, t.p(lit), 40, 0xFFF4F2EA, 0xFF7C8490, 0xFF1A1C22);
  final r0 = t.o(1, 0), r1 = t.o(37, 0);
  _seg(c, r0.dx, r0.dy, r1.dx, r1.dy, 0x88FFFFFF, 0.8);
  // golden gleam on the edge
  final e = t.p(Path()
    ..moveTo(6, -6.2)
    ..quadraticBezierTo(20, -6.8, 37, -0.8));
  _glowLine(c, e, acc, 0.8, 0.75);
  _hilt(c, t, 15, 3.2, 0xFF3A2A1E, 0xFFC8962E, acc);
  final guard = t.p(Path()
    ..moveTo(-2.8, -12)
    ..quadraticBezierTo(1, -13.6, 3.6, -11)
    ..lineTo(2.8, 11)
    ..quadraticBezierTo(1, 13.6, -2.8, 12)
    ..close());
  _metal(c, guard, 0xFFD6A23A, rim: acc);
  final g = t.o(0.4, 0);
  _gem(c, g.dx, g.dy, 2.6, 0xFFFFE08A, 0.5);
  final tip = t.o(39, 0);
  _glint(c, tip.dx, tip.dy, 10, acc);
}

/// Curved saber, blade fading violet -> rose -> orange (dusk), crescent guard.
void _twilightBlade(Canvas c) {
  const acc = 0xFF9B6BFF;
  const dusk = 0xFFFF9A44;
  _bg(c, acc, acc);
  final t = _Xf(35, 68, -1.02);
  _hazeOval(c, 56, 42, 30, 26, dusk, 0.16);
  final blade = Path()
    ..moveTo(0, -5.4)
    ..cubicTo(22, -8.8, 44, -7, 62, 7)
    ..cubicTo(50, 13, 28, 11, 0, 5.6)
    ..close();
  final lit = Path()
    ..moveTo(0, -5.4)
    ..cubicTo(22, -8.8, 44, -7, 62, 7)
    ..cubicTo(46, 3, 26, 1.5, 0, 0)
    ..close();
  final bp = t.p(blade);
  final b0 = t.o(0, 0), b1 = t.o(62, 7);
  Bk.ao(c, bp, blur: 2.4, a: 0.7, dx: 2, dy: 3, color: 0xFF020304);
  _lin(c, bp, b0.dx, b0.dy, b1.dx, b1.dy, [0xFF2A1A5E, 0xFF5E3AB8, 0xFFB0408A, 0xFFE0682E, 0xFFFFB45A],
      const [0, 0.3, 0.6, 0.85, 1]);
  _lin(c, t.p(lit), b0.dx, b0.dy, b1.dx, b1.dy, [0xFF6A4AD8, 0xFFA680FF, 0xFFF080B0, 0xFFFFB070, 0xFFFFE0A8],
      const [0, 0.3, 0.6, 0.85, 1]);
  Bk.inner(c, bp, 1.4, 0xFF020406, 0.3);
  // glowing cutting edge
  final edge = t.p(Path()
    ..moveTo(4, 6.2)
    ..cubicTo(28, 11.2, 50, 12.8, 61, 7.4));
  _glowLine(c, edge, 0xFFFF8A5A, 0.9, 0.85, 0xFFFFE4C0);
  final back = t.p(Path()
    ..moveTo(3, -5.2)
    ..cubicTo(22, -8.2, 42, -6.6, 58, 4.4));
  _line(c, back, 0x66FFFFFF, 0.7);
  Bk.edge(c, bp, 0xCC140A24, 0.8);
  _hilt(c, t, 17, 3.1, 0xFF2A1E3A, 0xFF8A80B0, dusk);
  // crescent-moon guard
  final cg = Path.combine(PathOperation.difference, t.p(Bk.circle(0.5, 0, 9.5)), t.p(Bk.circle(-4.5, 0, 8.4)));
  _metal(c, cg, 0xFF8E84B8, rim: acc);
  final g = t.o(2.6, 0);
  _gem(c, g.dx, g.dy, 2.4, acc, 0.6);
  final tip = t.o(60, 6.5);
  _glow(c, tip.dx, tip.dy, 12, dusk, 0.55);
  _motes(c, ArtRng(23), 5, 52, 44, 40, acc);
}

/// Broad straight sword, point up, before a white-gold sunburst.
void _dawnEdge(Canvas c) {
  const acc = 0xFFFFD27A;
  _bg(c, acc, acc);
  const cx = 50.0, cy = 34.0;
  _glow(c, cx, cy, 34, acc, 0.55);
  for (var k = 0; k < 16; k++) {
    final a = k * _pi / 8 + _pi / 16;
    final long = k.isEven;
    final r1 = 9.0, r2 = long ? 45.0 : 31.0;
    final w = long ? 0.12 : 0.09;
    final ray = Bk.poly([
      cx + math.cos(a - w) * r1,
      cy + math.sin(a - w) * r1,
      cx + math.cos(a) * r2,
      cy + math.sin(a) * r2,
      cx + math.cos(a + w) * r1,
      cy + math.sin(a + w) * r1,
    ]);
    _addFill(c, ray, withA(long ? 0xFFFFE8A8 : acc, long ? 0.5 : 0.32), 1.1);
  }
  _rad(c, Bk.circle(cx, cy, 16), cx, cy, 16, [0xCCFFFFF0, 0x99FFE8A0, 0x00FFD27A], const [0, 0.5, 1]);
  // blade
  final blade = Bk.poly([43, 64, 43.6, 22, 50, 7, 56.4, 22, 57, 64]);
  final lit = Bk.poly([43, 64, 43.6, 22, 50, 7, 50, 64]);
  Bk.ao(c, blade, blur: 2.4, a: 0.7, dx: 2, dy: 3, color: 0xFF020304);
  _lin(c, blade, 50, 7, 50, 64, [0xFFE8D8A8, 0xFFB89A5A, 0xFF7A6436]);
  _lin(c, lit, 44, 7, 44, 64, [0xFFFFFFF4, 0xFFF6EAC4, 0xFFD8C080]);
  Bk.inner(c, blade, 1.3, 0xFF020406, 0.3);
  // gold fuller
  _seg(c, 50, 58, 50, 22, 0xFF7A5A22, 2.6);
  _glowLine(c, Path()..moveTo(50, 57)..lineTo(50, 23), acc, 1.1, 0.9, 0xFFFFF6D8);
  Bk.edge(c, blade, 0xCC2A2010, 0.8);
  // grip + pommel
  final grip = _rr(46.6, 69, 53.4, 86, 2.4);
  _form(c, grip, 0xFF5A3A24, hi: 0.3, occ: 0.35);
  for (final y in [73.0, 77.5, 82.0]) {
    _seg(c, 46.8, y + 1.2, 53.2, y - 1.2, 0x99E8C880, 0.9);
  }
  _metal(c, Bk.circle(50, 89.5, 4.6), 0xFFD8A848, occ: 0.2);
  _gem(c, 50, 89.5, 2.4, 0xFFFFF0B0, 0.5);
  // winged crossguard
  final guard = Path()
    ..moveTo(24, 57)
    ..quadraticBezierTo(37, 65, 50, 62.5)
    ..quadraticBezierTo(63, 65, 76, 57)
    ..lineTo(73, 66.5)
    ..quadraticBezierTo(62, 72, 50, 70.5)
    ..quadraticBezierTo(38, 72, 27, 66.5)
    ..close();
  _metal(c, guard, 0xFFDDAA48, rim: 0xFFFFF0C0);
  _gem(c, 50, 66.5, 3.4, 0xFFFFE6A0, 0.7);
  _glint(c, 50, 8, 10, 0xFFFFF0C0);
}

/// Dark steel sword pointing up-left, cyan runes glowing along the blade.
void _runeBlade(Canvas c) {
  const acc = 0xFF5CE0FF;
  _bg(c, acc, acc);
  const a = -_pi * 0.75;
  final t = _Xf(65, 66, a);
  _hazeOval(c, 42, 42, 30, 30, acc, 0.18);
  final blade = t.poly([0, -7.2, 47, -7.2, 59, 0, 47, 7.2, 0, 7.2]);
  final lit = t.poly([0, 0, 59, 0, 47, 7.2, 0, 7.2]);
  _bladeShade(c, t, blade, lit, 59, 0xFF5A7890, 0xFF1E2A38, 0xFF070A10);
  // glowing edges
  _glowLine(c, t.p(Bk.poly([2, -7.5, 47, -7.5, 59, 0, 47, 7.5, 2, 7.5], close: false)), acc, 0.8, 0.75);
  // fuller groove with runes
  final f0 = t.o(4, 0), f1 = t.o(47, 0);
  _seg(c, f0.dx, f0.dy, f1.dx, f1.dy, 0xDD03060A, 5.4);
  for (var k = 0; k < 3; k++) {
    final p = t.o(11 + k * 14.5, 0);
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(a - _pi / 2);
    _rune(c, 0, 0, 5, acc, 1, k);
    c.restore();
  }
  _hilt(c, t, 16, 3.1, 0xFF1E2630, 0xFF5A6878, acc);
  final guard = t.poly([-3, -15, 2.6, -11, 4, 0, 2.6, 11, -3, 15, -1.5, 0]);
  _metal(c, guard, 0xFF5E6E82, rim: acc);
  final g = t.o(0.6, 0);
  _gem(c, g.dx, g.dy, 2.8, acc, 0.8);
  _motes(c, ArtRng(41), 6, 44, 44, 40, acc);
}

// ============================================================== bows
/// Bow limbs (upper, lower) in a local frame: grip at the origin (deepest
/// point), string on the line u = [depth], tips at v = -half / +half; [curl]
/// > 0 flicks the tips back (recurve).
List<List<Offset>> _limbs(_Xf t, double depth, double half, double curl) {
  List<Offset> limb(double s) =>
      [t.o(0, s * 6), t.o(-1.5, s * half * 0.5), t.o(depth * 0.7 + curl, s * half * 0.8), t.o(depth, s * half)];
  return [limb(-1), limb(1)];
}

/// Steel recurve bow, the string a crackling lightning bolt.
void _stormBow(Canvas c) {
  const acc = 0xFF6FD3FF;
  _bg(c, acc, acc);
  const depth = 30.0;
  final t = _Xf(34, 50, 0);
  final ls = _limbs(t, depth, 42, 12);
  _glow(c, 62, 50, 30, acc, 0.4);
  // lightning string
  final bolt = t.poly([
    depth, -42, depth + 6, -29, depth - 3, -18, depth + 8, -4, depth - 4, 8, depth + 6, 22, depth - 2, 32, depth, 42
  ], close: false);
  _glowLine(c, bolt, acc, 1.8, 1, 0xFFF2FBFF);
  final fork = t.poly([depth + 8, -4, depth + 15, 3, depth + 12, 9], close: false);
  _glowLine(c, fork, acc, 1.0, 0.8, 0xFFF2FBFF);
  for (final q in ls) {
    final limb = _taper(q, 5.2, 1.8);
    _metal(c, limb, 0xFF3A5878, rim: acc);
    c.save();
    c.clipPath(limb);
    _glowLine(c, _cubic(q), acc, 0.9, 0.85);
    c.restore();
    _metal(c, Bk.circle(q[3].dx, q[3].dy, 2.6), 0xFFB8C8D8, occ: 0);
  }
  final grip = t.p(_rr(-4.5, -9, 4.5, 9, 3));
  _form(c, grip, 0xFF2A2420, hi: 0.3, occ: 0.4);
  for (final v in [-7.0, 7.0]) {
    _metal(c, t.p(_rr(-5, v - 1.4, 5, v + 1.4, 1)), 0xFFB8C8D8, shadow: false, occ: 0);
  }
  _gem(c, t.o(0, 0).dx, t.o(0, 0).dy, 2.4, acc, 0.6);
  for (final q in ls) {
    _glint(c, q[3].dx, q[3].dy, 7, acc, 0.8);
  }
}

/// Black jagged bow cracked with smouldering red, barbs on its back.
void _ruinBow(Canvas c) {
  const red = 0xFFE0302A;
  _bg(c, red, 0xFFB01E24);
  const depth = 28.0;
  final t = _Xf(46, 45, _pi / 4);
  final ls = _limbs(t, depth, 44, 2);
  _glow(c, 44, 44, 26, 0xFFB01E24, 0.2);
  // dull red string
  final s0 = ls[0][3], s1 = ls[1][3];
  _seg(c, s0.dx, s0.dy, s1.dx, s1.dy, 0xFF1A0608, 1.6);
  _glowLine(c, Path()..moveTo(s0.dx, s0.dy)..lineTo(s1.dx, s1.dy), 0xFFB0202A, 0.6, 0.7);
  final u = Offset(t.ca, t.sa);
  for (final q in ls) {
    // barbs along the back
    for (final tt in const [0.22, 0.48, 0.74]) {
      final p = _bez(q, tt), d = _bezD(q, tt);
      var n = Offset(-d.dy, d.dx);
      if (n.dx * u.dx + n.dy * u.dy > 0) n = -n;
      final w = 6.6 + (2.2 - 6.6) * tt;
      final b0 = p + d * 3.4 + n * (w - 1), b1 = p - d * 3.4 + n * (w - 1);
      final ap = p + n * (w + 8) - d * 4;
      final barb = Bk.poly([b0.dx, b0.dy, ap.dx, ap.dy, b1.dx, b1.dy]);
      _form(c, barb, 0xFF2A1C20, rim: red, rimA: 0.6, occ: 0.2);
    }
  }
  for (var i = 0; i < 2; i++) {
    final q = ls[i];
    final limb = _taper(q, 6.6, 2.2);
    _form(c, limb, 0xFF221A1E, rim: red, rimA: 0.7, hi: 0.3, lo: 0.85);
    // molten fissures: a broken main crack with side branches
    final rng = ArtRng(5 + i * 9);
    final cr = Path();
    Offset at(double tt, double f) {
      final p = _bez(q, tt), d = _bezD(q, tt);
      return p + Offset(-d.dy, d.dx) * ((6.6 + (2.2 - 6.6) * tt) * f);
    }

    var first = true;
    for (var tt = 0.08; tt < 0.95; tt += 0.07 + rng.next() * 0.05) {
      final o = at(tt, rng.signed() * 0.45);
      if (first || rng.next() < 0.18) {
        cr.moveTo(o.dx, o.dy);
        first = false;
      } else {
        cr.lineTo(o.dx, o.dy);
      }
      if (rng.next() < 0.35) {
        final sd = rng.next() < 0.5 ? -1.0 : 1.0;
        final b = at(tt + 0.03, sd * 0.95);
        cr
          ..lineTo(b.dx, b.dy)
          ..moveTo(o.dx, o.dy);
      }
    }
    c.save();
    c.clipPath(limb);
    _glowLine(c, cr, 0xFFFF3A24, 1.25, 1, 0xFFFFD0A0);
    c.restore();
    _glow(c, q[3].dx, q[3].dy, 6, red, 0.5);
  }
  final grip = t.p(_rr(-5, -9.5, 5, 9.5, 2.6));
  _form(c, grip, 0xFF4A1416, hi: 0.3, occ: 0.4);
  final gm = t.o(0, 0);
  _gem(c, gm.dx, gm.dy, 3, 0xFFFF2A2A, 0.8);
  _motes(c, ArtRng(64), 6, 50, 50, 40, 0xFFFF5030);
}

/// Gust of wind: a stroke from (x0,y0) to (x1,y1) ending in a spiral curl of
/// radius [r] above (up = true) or below the end point.
Path _gust(double x0, double y0, double x1, double y1, double r, {bool up = true}) {
  final p = Path()
    ..moveTo(x0, y0)
    ..quadraticBezierTo((x0 + x1) / 2, (y0 + y1) / 2 + (up ? 2.5 : -2.5), x1, y1);
  final cy = y1 + (up ? -r : r);
  final a0 = math.atan2(y1 - cy, 0);
  final right = x1 > x0;
  final sg = (right == up) ? -1.0 : 1.0;
  for (var i = 1; i <= 26; i++) {
    final a = a0 + sg * i * 0.22;
    final rr = r * (1 - i / 26 * 0.6);
    p.lineTo(x1 + math.cos(a) * rr, cy + math.sin(a) * rr);
  }
  return p;
}

/// Pale slender bow with feathered tips, wrapped in wind gusts.
void _galeBow(Canvas c) {
  const acc = 0xFFB8F0FF;
  const mint = 0xFFC8FFE0;
  _bg(c, acc, mint);
  const depth = 26.0;
  final t = _Xf(44, 58, -_pi / 4);
  final ls = _limbs(t, depth, 41, 0);
  // wind gusts
  _glowLine(c, _gust(46, 26, 74, 22, 6.5), mint, 1.5, 0.9, 0xFFFFFFFF);
  _glowLine(c, _gust(12, 84, 46, 84, 6), mint, 1.5, 0.9, 0xFFFFFFFF);
  _glowLine(c, Path()..moveTo(56, 92)..quadraticBezierTo(70, 88, 86, 90), mint, 1.0, 0.55);
  _glowLine(c, Path()..moveTo(8, 40)..quadraticBezierTo(16, 37, 24, 38), mint, 1.0, 0.55);
  // string
  final s0 = ls[0][3], s1 = ls[1][3];
  _seg(c, s0.dx, s0.dy, s1.dx, s1.dy, 0xDDF4FFFA, 1.0);
  final u = Offset(t.ca, t.sa);
  for (final q in ls) {
    final limb = _taper(q, 5.4, 1.8);
    _form(c, limb, 0xFFCFE4DA, rim: mint, rimA: 0.8, hi: 0.5, lo: 0.6);
    c.save();
    c.clipPath(limb);
    _line(c, _cubic(q), 0x5578A090, 0.7);
    c.restore();
    // feathers fanning off the tip, on the back side
    final d = _bezD(q, 0.86);
    final base = _bez(q, 0.84);
    var n = Offset(-d.dy, d.dx);
    if (n.dx * u.dx + n.dy * u.dy > 0) n = -n;
    final na = math.atan2(n.dy, n.dx);
    var dd = math.atan2(d.dy, d.dx) - na;
    while (dd > _pi) {
      dd -= 2 * _pi;
    }
    while (dd < -_pi) {
      dd += 2 * _pi;
    }
    for (var k = 0; k < 3; k++) {
      final fa = na + dd * (0.15 + k * 0.28);
      final lf = Bk.leaf(base.dx, base.dy, fa, 17 - k * 2.5, 3.8);
      _form(c, lf, 0xFFEAF6F2, rim: mint, rimA: 0.7, shadow: k == 0, occ: 0.2);
      _seg(c, base.dx, base.dy, base.dx + math.cos(fa) * (14 - k * 2.0), base.dy + math.sin(fa) * (14 - k * 2.0),
          0x6670908A, 0.6);
    }
  }
  final grip = t.p(_rr(-4.5, -8.5, 4.5, 8.5, 3));
  _form(c, grip, 0xFF5A8A78, hi: 0.4, occ: 0.4);
  final gm = t.o(0, 0);
  _gem(c, gm.dx, gm.dy, 2.4, mint, 0.6);
  _motes(c, ArtRng(77), 4, 50, 50, 40, mint);
}

// ============================================================== components
/// Brilliant-cut coral gem with sharp glints.
void _critGem(Canvas c) {
  const acc = 0xFFFF8A5C;
  _bg(c, _common, acc);
  const a = Offset(33, 30), m = Offset(50, 30), cc = Offset(67, 30);
  const d = Offset(16, 45), p = Offset(36, 45), q = Offset(64, 45), h = Offset(84, 45);
  const b = Offset(50, 86);
  Path tri(List<Offset> o) => Bk.poly([for (final k in o) ...[k.dx, k.dy]]);
  final outline = tri([a, cc, h, b, d]);
  _glow(c, 50, 52, 36, acc, 0.45);
  Bk.ao(c, outline, blur: 3, a: 0.7, dx: 2.2, dy: 3.2, color: 0xFF020304);
  final facets = <(Path, int, int)>[
    (tri([a, d, p]), lightC(acc, 0.55), lightC(acc, 0.25)),
    (tri([a, p, m]), lightC(acc, 0.7), lightC(acc, 0.4)),
    (tri([m, p, q]), lightC(acc, 0.35), acc),
    (tri([m, q, cc]), lightC(acc, 0.2), acc),
    (tri([cc, q, h]), acc, darkC(acc, 0.3)),
    (tri([d, p, b]), acc, darkC(acc, 0.45)),
    (tri([p, q, b]), lightC(acc, 0.25), darkC(acc, 0.25)),
    (tri([q, h, b]), darkC(acc, 0.3), darkC(acc, 0.65)),
  ];
  for (final f in facets) {
    final bb = f.$1.getBounds();
    _lin(c, f.$1, bb.left, bb.top, bb.right, bb.bottom, [f.$2, f.$3]);
  }
  for (final s in [
    [a, p],
    [p, m],
    [m, q],
    [q, cc],
    [p, q],
    [d, h],
    [p, b],
    [q, b],
  ]) {
    _seg(c, s[0].dx, s[0].dy, s[1].dx, s[1].dy, 0x66FFF0E0, 0.7);
  }
  Bk.inner(c, outline, 2, 0xFF2A0A04, 0.4);
  Bk.edge(c, outline, 0xEE3A1408, 1.0);
  _glint(c, 37, 33, 11, 0xFFFFE0C8);
  _glint(c, 75, 24, 9, acc, 0.9);
  _glint(c, 26, 70, 6, acc, 0.7);
}

/// Glowing blue pearl resting in an open clam shell.
void _manaPearl(Canvas c) {
  const acc = 0xFF6A9BFF;
  _bg(c, _common, acc);
  Path scallop(double cx, double cy, double rx, double ry, double a0, double a1, int n) {
    final p = Path();
    for (var i = 0; i <= n; i++) {
      final a = a0 + (a1 - a0) * i / n;
      final x = cx + math.cos(a) * rx, y = cy + math.sin(a) * ry;
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        final am = a - (a1 - a0) / n / 2;
        p.quadraticBezierTo(cx + math.cos(am) * rx * 1.09, cy + math.sin(am) * ry * 1.09, x, y);
      }
    }
    return p..close();
  }

  // open lid (inside visible)
  final lid = scallop(50, 60, 35, 44, _pi, _pi * 2, 7);
  _form(c, lid, 0xFF46507A, hi: 0.3, occ: 0.6);
  c.save();
  c.clipPath(lid);
  _rad(c, _sc(lid, 50, 60, 0.86), 44, 34, 40, [0xFF8A98D0, 0xFF5A6498, 0xFF2A3058]);
  for (var k = 0; k < 7; k++) {
    final a = _pi + (k + 0.5) * _pi / 7;
    _seg(c, 50, 60, 50 + math.cos(a) * 40, 60 + math.sin(a) * 48, 0x55101830, 1.6, 0.6);
  }
  c.restore();
  // pearl
  _glow(c, 50, 54, 36, acc, 0.75);
  final pearl = Bk.circle(50, 54, 16.5);
  Bk.ao(c, pearl, blur: 2.6, a: 0.6, dx: 1.5, dy: 3, color: 0xFF020304);
  _rad(c, pearl, 44, 47, 24, [0xFFFFFFFF, 0xFFCFE0FF, acc, 0xFF1E3A8A], const [0, 0.2, 0.6, 1]);
  Bk.rim(c, pearl, -1.2, -1.2, withA(0xFF9FD8FF, 0.8), 1.4, 0.8);
  Bk.spec(c, 44, 47, 5, 3.6, 0.95);
  // lower shell (front)
  final shell = scallop(50, 64, 39, 28, 0, _pi, 8);
  _form(c, shell, 0xFF7484AA, hi: 0.42, occ: 0.45, rim: acc, oy: 0.1);
  c.save();
  c.clipPath(shell);
  for (var k = 0; k < 8; k++) {
    final a = (k + 0.5) * _pi / 8;
    final x = 50 + math.cos(a) * 42, y = 64 + math.sin(a) * 31;
    _seg(c, 50, 58, x, y, 0x77141C34, 1.8, 0.6);
    _seg(c, 50 - 1.2, 58, x - 1.2, y, 0x33E0E8FF, 0.7);
  }
  c.restore();
  _seg(c, 12, 64, 88, 64, 0xAA0C1022, 1.2);
  _motes(c, ArtRng(19), 5, 50, 46, 40, acc);
}

// ============================================================== assassin
/// Ivory fang before a violet crescent moon, venom drop at the tip.
void _nightFang(Canvas c) {
  const acc = 0xFF8E5CFF;
  _bg(c, acc, acc);
  final moon = Path.combine(PathOperation.difference, Bk.circle(44, 48, 33), Bk.circle(58, 38, 29));
  _glow(c, 34, 60, 30, acc, 0.5);
  _rad(c, moon, 30, 66, 36, [0xFFD8C8FF, acc, 0xFF3A2478], const [0, 0.4, 1]);
  _glowLine(c, moon, acc, 0.9, 0.7);
  for (final s in const [
    [74.0, 66.0, 4.0],
    [82.0, 46.0, 2.6],
    [66.0, 80.0, 2.4],
  ]) {
    _glint(c, s[0], s[1], s[2] * 1.8, 0xFFD8C8FF, 0.8);
  }
  final fang = Path()
    ..moveTo(52, 17)
    ..quadraticBezierTo(66, 9, 80, 16)
    ..cubicTo(81, 44, 70, 68, 44, 86)
    ..cubicTo(57, 64, 61, 42, 52, 17)
    ..close();
  Bk.ao(c, fang, blur: 2.8, a: 0.75, dx: 2.2, dy: 3.2, color: 0xFF020304);
  _lin(c, fang, 54, 14, 76, 60, [0xFFFFFAF0, 0xFFE8DCC8, 0xFF9A88B0], const [0, 0.45, 1]);
  c.save();
  c.clipPath(fang);
  _fill(c, Path()..moveTo(70, 14)..cubicTo(82, 30, 76, 60, 48, 88)..lineTo(90, 88)..lineTo(90, 10)..close(),
      0x553A2468, 2);
  c.restore();
  Bk.rim(c, fang, 1.2, 1.0, 0x88FFFFFF, 1.2, 0.6);
  Bk.rim(c, fang, -1.3, -0.8, withA(acc, 0.75), 1.4, 0.8);
  Bk.edge(c, fang, 0xCC1A1028, 0.9);
  // silver root cap
  final cap = Path()
    ..moveTo(51, 16)
    ..quadraticBezierTo(66, 7, 81, 15)
    ..lineTo(80.6, 24)
    ..quadraticBezierTo(66, 18, 53, 25.5)
    ..close();
  _metal(c, cap, 0xFF7A6A9A, rim: acc);
  _gem(c, 66, 18.5, 2.6, acc, 0.7);
  // venom drop
  final drop = Path()
    ..moveTo(43, 88)
    ..quadraticBezierTo(47, 94, 43, 96)
    ..quadraticBezierTo(39, 94, 43, 88)
    ..close();
  _glow(c, 43, 92, 7, acc, 0.8);
  _fill(c, drop, lightC(acc, 0.3));
}

/// Deep hood, empty face with two pale eyes, dissolving into smoke.
void _stalkerVeil(Canvas c) {
  const acc = 0xFF5C6B8A;
  const eye = 0xFFBFE0FF;
  _bg(c, acc, 0xFF8A9AC8);
  final hood = Path()
    ..moveTo(48, 7)
    ..cubicTo(64, 12, 77, 28, 78, 48)
    ..cubicTo(79, 62, 86, 72, 92, 86)
    ..lineTo(8, 86)
    ..cubicTo(14, 72, 21, 62, 22, 48)
    ..cubicTo(23, 26, 34, 12, 48, 7)
    ..close();
  c.saveLayer(const Rect.fromLTWH(0, 0, 100, 100), Paint());
  _form(c, hood, 0xFF4A5672, rim: 0xFF9AAAD8, rimA: 0.8, hi: 0.34);
  c.save();
  c.clipPath(hood);
  for (final f in const [
    [40.0, 14.0, 30.0, 52.0, 24.0, 84.0],
    [58.0, 14.0, 70.0, 50.0, 76.0, 84.0],
    [50.0, 70.0, 46.0, 78.0, 44.0, 88.0],
  ]) {
    final fp = Path()
      ..moveTo(f[0], f[1])
      ..quadraticBezierTo(f[2], f[3], f[4], f[5]);
    _line(c, fp, 0x66050608, 3.4, 1.6);
    _line(c, fp.shift(const Offset(-2, 0)), 0x229AAAD8, 1.2, 0.8);
  }
  Bk.grain(c, hood, ArtRng(8), 140, 0.3, 0.9, 0xFF000000, 0.2);
  c.restore();
  // face opening
  final face = Path()
    ..moveTo(50, 26)
    ..cubicTo(64, 28, 67, 46, 63, 62)
    ..quadraticBezierTo(50, 71, 37, 62)
    ..cubicTo(33, 46, 36, 28, 50, 26)
    ..close();
  _rad(c, face, 50, 50, 26, [0xFF0A0E16, 0xFF05070C, 0xFF020306]);
  Bk.inner(c, face, 4, 0xFF000000, 0.8);
  _line(c, face.shift(const Offset(0, -1)), 0x449AAAD8, 1.2, 0.6);
  // fade the bottom into nothing
  c.drawRect(
      const Rect.fromLTWH(0, 60, 100, 40),
      Paint()
        ..blendMode = BlendMode.dstOut
        ..shader = lg(const Offset(0, 66), const Offset(0, 90), const [Color(0x00000000), Color(0xFF000000)]));
  c.restore();
  // smoke wisps
  final rng = ArtRng(31);
  for (var i = 0; i < 9; i++) {
    final x = 16 + rng.next() * 68, y = 72 + rng.next() * 14;
    final r = 3 + rng.next() * 5;
    _fill(c, Bk.circle(x, y, r), withA(0xFF6A7A9E, 0.18 + rng.next() * 0.18), r * 0.8);
  }
  // eyes
  for (final sx in [-1.0, 1.0]) {
    final x = 50 + sx * 6.5;
    final e = Path()
      ..moveTo(x - 4, 47 - sx * 0.8)
      ..quadraticBezierTo(x, 44.5, x + 4, 47 + sx * 0.8)
      ..quadraticBezierTo(x, 49, x - 4, 47 - sx * 0.8)
      ..close();
    _glow(c, x, 47, 9, eye, 0.8);
    _addFill(c, e, eye);
    _addFill(c, Bk.circle(x, 47, 1.0), 0xFFFFFFFF);
  }
}

// ============================================================== mage
/// Gold five-spired crown with an amber heart gem and mana sapphires.
void _archCrown(Canvas c) {
  const acc = 0xFFFFB347;
  _bg(c, acc, acc);
  _glow(c, 50, 44, 34, acc, 0.45);
  // back of the crown (inside)
  final back = Bk.oval(50, 62, 30, 7);
  _fill(c, back, 0xFF3A1A10);
  final body = Path()
    ..moveTo(20, 68)
    ..lineTo(12, 33)
    ..lineTo(30, 49)
    ..lineTo(35, 24)
    ..lineTo(44, 45)
    ..lineTo(50, 12)
    ..lineTo(56, 45)
    ..lineTo(65, 24)
    ..lineTo(70, 49)
    ..lineTo(88, 33)
    ..lineTo(80, 68)
    ..quadraticBezierTo(50, 76, 20, 68)
    ..close();
  _metal(c, body, 0xFFE0A440, rim: 0xFFFFE6A8);
  c.save();
  c.clipPath(body);
  for (final p in const [
    [12.0, 33.0, 24.0, 60.0],
    [35.0, 24.0, 38.0, 58.0],
    [50.0, 12.0, 50.0, 60.0],
    [65.0, 24.0, 62.0, 58.0],
    [88.0, 33.0, 76.0, 60.0],
  ]) {
    _seg(c, p[0], p[1], p[2], p[3], 0x55FFF0C8, 1.2);
  }
  c.restore();
  // band
  final band = Path()
    ..moveTo(19, 62)
    ..quadraticBezierTo(50, 71, 81, 62)
    ..lineTo(80, 75)
    ..quadraticBezierTo(50, 84, 20, 75)
    ..close();
  _metal(c, band, 0xFFC8862E, rim: acc);
  // spire pearls
  for (final p in const [
    [12.0, 33.0],
    [35.0, 24.0],
    [65.0, 24.0],
    [88.0, 33.0],
  ]) {
    _glow(c, p[0], p[1], 7, acc, 0.5);
    _rad(c, Bk.circle(p[0], p[1], 3.2), p[0] - 1, p[1] - 1, 4.5, [0xFFFFFFFF, 0xFFFFE0A0, 0xFFB07020]);
  }
  _gem(c, 50, 13, 4.4, 0xFFFFE6A8, 0.8);
  _gem(c, 50, 72.5, 5.6, 0xFFFF8A2A, 0.8);
  _gem(c, 32, 70, 3.2, 0xFF6A9BFF, 0.6);
  _gem(c, 68, 70, 3.2, 0xFF6A9BFF, 0.6);
  _motes(c, ArtRng(52), 6, 50, 40, 40, acc);
}

/// Faceted ice crystal from base (x1,y1) to tip (x2,y2).
void _ice(Canvas c, double x1, double y1, double x2, double y2, double w, {int col = 0xFF8CCCEE, double glowA = 0.45}) {
  final dx = x2 - x1, dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  final nx = -dy / len, ny = dx / len;
  final mx = x1 + dx * 0.3, my = y1 + dy * 0.3;
  final bx = x1 - dx * 0.07, by = y1 - dy * 0.07;
  final full = Bk.poly([bx, by, mx + nx * w, my + ny * w, x2, y2, mx - nx * w, my - ny * w]);
  Bk.ao(c, full, blur: 2.2, a: 0.6, dx: 2, dy: 3);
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

/// Silver scepter (up-right) crowned with an ice-crystal cluster.
void _frostScepter(Canvas c) {
  const acc = 0xFF9BE8FF;
  _bg(c, acc, acc);
  final t = _Xf(22, 87, math.atan2(48 - 87, 57 - 22));
  final len = math.sqrt(35 * 35 + 39 * 39.0);
  _hazeOval(c, 64, 34, 26, 22, acc, 0.3);
  final shaft = t.p(_rr(0, -2.6, len, 2.6, 2.2));
  _metal(c, shaft, 0xFFA8B8CC, rim: acc);
  final grip = t.p(_rr(len * 0.32, -3.1, len * 0.6, 3.1, 2.4));
  _form(c, grip, 0xFF34466A, hi: 0.35, occ: 0.35);
  for (var k = 0; k < 4; k++) {
    final u = len * (0.36 + k * 0.065);
    final a = t.o(u - 1.2, -3.1), b = t.o(u + 1.2, 3.1);
    _seg(c, a.dx, a.dy, b.dx, b.dy, 0x88B8D8F0, 0.9);
  }
  final kn = t.o(-1.5, 0);
  _metal(c, Bk.circle(kn.dx, kn.dy, 4.4), 0xFFB8C8DC, occ: 0.2);
  _gem(c, kn.dx, kn.dy, 2.2, acc, 0.5);
  // crystals
  _ice(c, 56, 47, 50, 16, 5, col: 0xFF8ED8F4, glowA: 0.35);
  _ice(c, 59, 48, 88, 37, 5, col: 0xFF8ED8F4, glowA: 0.35);
  _ice(c, 57, 48, 78, 10, 8, col: 0xFFA8E8FF, glowA: 0.5);
  // collar with claws
  final collar = t.poly([len - 7, -5.2, len - 1, -7.4, len + 1.6, 0, len - 1, 7.4, len - 7, 5.2]);
  _metal(c, collar, 0xFFB8C8DC, rim: acc);
  final cg = t.o(len - 3, 0);
  _gem(c, cg.dx, cg.dy, 2.2, acc, 0.6);
  // snowflake glints
  for (final s in const [
    [28.0, 30.0, 7.0],
    [80.0, 62.0, 6.0],
  ]) {
    final p = Path();
    for (var k = 0; k < 3; k++) {
      final a = k * _pi / 3;
      p
        ..moveTo(s[0] - math.cos(a) * s[2], s[1] - math.sin(a) * s[2])
        ..lineTo(s[0] + math.cos(a) * s[2], s[1] + math.sin(a) * s[2]);
    }
    _glowLine(c, p, acc, 0.9, 0.85, 0xFFFFFFFF);
  }
  _motes(c, ArtRng(13), 5, 62, 36, 34, acc);
}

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

/// Gnarled dark staff (up-left) topped by a burning skull.
void _tormentStaff(Canvas c) {
  const acc = 0xFFE0603A;
  _bg(c, acc, acc);
  // gnarled shaft
  final q = [const Offset(80, 92), const Offset(72, 76), const Offset(54, 66), const Offset(46, 48)];
  for (final k in const [0.22, 0.5, 0.78]) {
    final p = _bez(q, k), d = _bezD(q, k);
    final sd = k == 0.5 ? -1.0 : 1.0;
    final kn = p + Offset(-d.dy, d.dx) * (3.6 * sd);
    _form(c, Bk.oval(kn.dx, kn.dy, 3.2, 3.2), 0xFF3A2416, occ: 0.3);
  }
  final shaft = _taper(q, 4.0, 3.4);
  _form(c, shaft, 0xFF3E2818, hi: 0.32, occ: 0.45);
  c.save();
  c.clipPath(shaft);
  for (final o in const [-1.6, 1.2]) {
    _line(c, _cubic(q).shift(Offset(o, o * 0.4)), 0x66000000, 0.9, 0.4);
  }
  _line(c, _cubic(q).shift(const Offset(-0.8, -1)), 0x33E8C8A0, 0.7);
  c.restore();
  // flames behind the skull
  _glow(c, 38, 30, 32, acc, 0.75);
  _flame(c, 39, 26, -_pi / 2 - 0.12, 34, 26, outer: 0xFFA82414, mid: acc, core: 0xFFFFD090);
  _flame(c, 28, 32, -_pi / 2 - 0.75, 20, 13, outer: 0xFFA82414, mid: acc, core: 0xFFFFD090);
  _flame(c, 50, 32, -_pi / 2 + 0.65, 20, 13, outer: 0xFFA82414, mid: acc, core: 0xFFFFD090);
  // twisted claws holding the skull
  for (final cl in const [
    [46.0, 50.0, 28.0, 50.0, 23.0, 38.0],
    [47.0, 49.0, 56.0, 44.0, 55.0, 34.0],
  ]) {
    final p = Path()
      ..moveTo(cl[0], cl[1])
      ..quadraticBezierTo(cl[2], cl[3], cl[4], cl[5]);
    _line(c, p.shift(const Offset(1, 1.5)), 0x88000000, 5.2, 1);
    _line(c, p, 0xFF2A1A12, 4.8);
    _line(c, p, 0xFF5A3A26, 2.8);
  }
  // skull
  final cran = Path()
    ..addOval(Rect.fromCircle(center: const Offset(39, 33), radius: 14.5))
    ..addRRect(RRect.fromLTRBR(31.5, 38, 46.5, 51, const Radius.circular(4)));
  _form(c, cran, 0xFFDCCCAA, hi: 0.45, lo: 0.6, rim: acc, rimA: 0.9, occ: 0.4);
  for (final x in [33.2, 44.8]) {
    final so = Bk.oval(x, 35, 4.3, 3.8);
    _fill(c, so, 0xFF1A0804);
    _glow(c, x, 35, 7, acc, 0.95);
    _addFill(c, Bk.circle(x, 35.4, 1.7), 0xFFFFC070);
  }
  _fill(c, Bk.poly([39, 39.5, 37, 43.4, 41, 43.4]), 0xFF2A1208);
  for (var k = 0; k < 5; k++) {
    final x = 33.6 + k * 2.7;
    _seg(c, x, 46.4, x, 50.4, 0xAA3A2010, 0.9);
  }
  _motes(c, ArtRng(29), 6, 40, 30, 30, acc);
}

// ============================================================== tank
/// Green-steel cuirass over a mail shirt, bristling with spikes, a thorn vine
/// across it.
void _thornMail(Canvas c) {
  const acc = 0xFF6FA86A;
  _bg(c, acc, acc);
  // spikes (behind the plate)
  for (final s in const [
    [24.0, 28.0, -0.7, -0.72, 16.0, 4.8],
    [37.0, 22.0, -0.2, -0.98, 12.0, 4.2],
    [76.0, 28.0, 0.7, -0.72, 16.0, 4.8],
    [63.0, 22.0, 0.2, -0.98, 12.0, 4.2],
    [22.0, 52.0, -1.0, 0.05, 13.0, 4.4],
    [78.0, 52.0, 1.0, 0.05, 13.0, 4.4],
  ]) {
    final x = s[0], y = s[1], dx = s[2], dy = s[3], l = s[4], w = s[5];
    final sp = Bk.poly([x - dy * w, y + dx * w, x + dx * l, y + dy * l, x + dy * w, y - dx * w]);
    _metal(c, sp, 0xFF5E7A56, rim: 0xFFC8F0B0);
  }
  // mail shirt hem
  final skirt = Path()
    ..moveTo(29, 66)
    ..lineTo(71, 66)
    ..lineTo(75, 88)
    ..quadraticBezierTo(50, 95, 25, 88)
    ..close();
  _form(c, skirt, 0xFF3E4C3A, occ: 0.4);
  c.save();
  c.clipPath(skirt);
  for (var y = 66.0; y < 96; y += 3) {
    for (var x = 24.0 + ((y - 66) % 6 == 3 ? 1.5 : 0); x < 78; x += 3) {
      _line(c, Bk.circle(x, y, 1.2), 0x77B8D0A8, 0.55);
    }
  }
  c.restore();
  final plate = Path()
    ..moveTo(37, 19)
    ..quadraticBezierTo(50, 30, 63, 19)
    ..lineTo(79, 24)
    ..quadraticBezierTo(83, 32, 79, 39)
    ..quadraticBezierTo(70, 47, 72, 60)
    ..quadraticBezierTo(70, 76, 50, 82)
    ..quadraticBezierTo(30, 76, 28, 60)
    ..quadraticBezierTo(30, 47, 21, 39)
    ..quadraticBezierTo(17, 32, 21, 24)
    ..close();
  _metal(c, plate, 0xFF527650, rim: acc);
  c.save();
  c.clipPath(plate);
  _seg(c, 50.6, 27, 50.6, 84, 0x77000000, 2.2, 0.8);
  _seg(c, 49.4, 27, 49.4, 84, 0x40E8F8E0, 0.8);
  for (final y in [64.0, 72.0]) {
    final lp = Path()
      ..moveTo(26, y)
      ..quadraticBezierTo(50, y + 8, 74, y);
    _line(c, lp, 0x99050608, 1.6);
    _line(c, lp.shift(const Offset(0, 1.3)), 0x44D8E8D0, 0.7);
  }
  Bk.grain(c, plate, ArtRng(6), 90, 0.3, 0.9, 0xFF000000, 0.22);
  c.restore();
  // thorny vine
  final vine = Path()
    ..moveTo(24, 36)
    ..cubicTo(38, 30, 44, 52, 54, 48)
    ..cubicTo(64, 44, 64, 62, 75, 58);
  _line(c, vine.shift(const Offset(0.8, 1.2)), 0x99000000, 4.6, 1);
  _line(c, vine, 0xFF1E3418, 4.0);
  _line(c, vine, 0xFF5A8A42, 2.2);
  _line(c, vine.shift(const Offset(-0.5, -0.6)), 0x66C8F0A0, 0.7);
  for (final m in vine.computeMetrics()) {
    for (var k = 0; k < 7; k++) {
      final tg = m.getTangentForOffset(m.length * (0.08 + k * 0.135));
      if (tg == null) continue;
      final p = tg.position, d = tg.vector;
      final sd = k.isEven ? 1.0 : -1.0;
      final n = Offset(-d.dy * sd, d.dx * sd);
      final th = Bk.poly([
        p.dx + d.dx * 1.8,
        p.dy + d.dy * 1.8,
        p.dx + n.dx * 6 + d.dx * 2.5,
        p.dy + n.dy * 6 + d.dy * 2.5,
        p.dx - d.dx * 1.8,
        p.dy - d.dy * 1.8,
      ]);
      _fill(c, th, 0xFF2E4A24);
      Bk.edge(c, th, 0xAA0A1408, 0.5);
      _seg(c, p.dx, p.dy, p.dx + n.dx * 4.5, p.dy + n.dy * 4.5, 0x66D8F0C0, 0.5);
    }
  }
  _gem(c, 50, 31, 3.4, 0xFF8CE07A, 0.6);
}

/// Massive round bronze shield, riveted rim, heart-ruby on the boss.
void _colossusAegis(Canvas c) {
  const acc = 0xFFC9B27A;
  _bg(c, acc, acc);
  final outer = Bk.circle(50, 51, 40);
  final field = Bk.circle(50, 51, 32);
  final ring = Path.combine(PathOperation.difference, outer, field);
  _metal(c, outer, 0xFFB09460, rim: 0xFFFFE8B0);
  _form(c, field, 0xFF4A3C2C, hi: 0.3, occ: 0.65, shadow: false);
  c.save();
  c.clipPath(field);
  Bk.grain(c, field, ArtRng(17), 160, 0.3, 1.1, 0xFF000000, 0.25);
  _metal(c, _rr(45, 16, 55, 86, 1), acc, occ: 0.3);
  _metal(c, _rr(15, 46, 85, 56, 1), acc, occ: 0.3);
  c.restore();
  _metal(c, ring, 0xFFB89A62, shadow: false, occ: 0.2);
  _line(c, Bk.circle(50, 51, 32.6), 0xAA1A1208, 1.4);
  for (var k = 0; k < 12; k++) {
    final a = k * _pi / 6 + _pi / 12;
    _rivet(c, 50 + math.cos(a) * 36, 51 + math.sin(a) * 36, 1.9, 0xFFE0CC98);
  }
  // boss
  final boss = Bk.circle(50, 51, 13);
  _metal(c, boss, 0xFFD8C08A, rim: 0xFFFFF0C8);
  Bk.spec(c, 45, 45, 5, 3.5, 0.5);
  // heart ruby
  const s = 7.0;
  final heart = Path()
    ..moveTo(50, 51 + 0.85 * s)
    ..cubicTo(50 - 0.6 * s, 51 + 0.45 * s, 50 - 1.0 * s, 51 + 0.05 * s, 50 - 0.95 * s, 51 - 0.35 * s)
    ..cubicTo(50 - 0.9 * s, 51 - 0.8 * s, 50 - 0.3 * s, 51 - 0.95 * s, 50, 51 - 0.5 * s)
    ..cubicTo(50 + 0.3 * s, 51 - 0.95 * s, 50 + 0.9 * s, 51 - 0.8 * s, 50 + 0.95 * s, 51 - 0.35 * s)
    ..cubicTo(50 + 1.0 * s, 51 + 0.05 * s, 50 + 0.6 * s, 51 + 0.45 * s, 50, 51 + 0.85 * s)
    ..close();
  _glow(c, 50, 51, 16, 0xFFFF4A5A, 0.6);
  _rad(c, heart, 47, 47, 9, [0xFFFFC0C8, 0xFFE0344F, 0xFF6A0A1A], const [0, 0.45, 1]);
  Bk.edge(c, heart, 0xCC3A0408, 0.7);
  Bk.spec(c, 47, 48, 2, 1.4, 0.9);
  // battle scratches
  _seg(c, 26, 66, 34, 60, 0x66F0E0C0, 0.7);
  _seg(c, 64, 28, 70, 35, 0x66F0E0C0, 0.7);
  _seg(c, 66, 70, 72, 66, 0x55F0E0C0, 0.6);
}

// ============================================================== 5v5 items
/// Tier-2 boots: one boot shape, per-class metal, trim and emblem.
/// [emblem] 0 plates, 1 runes, 2 hourglass, 3 flames, 4 stars, 5 fangs.
void _boot(Canvas c, int leather, int trim, int acc, int emblem) {
  _bg(c, acc, acc);
  // speed streaks
  for (final y in const [40.0, 52.0, 64.0]) {
    _glowLine(c, Path()..moveTo(14, y)..lineTo(30, y - 2), acc, 1.4, 0.55);
  }
  final boot = Path()
    ..moveTo(40, 18)
    ..lineTo(64, 18)
    ..quadraticBezierTo(66, 40, 64, 56)
    ..quadraticBezierTo(78, 60, 86, 70)
    ..quadraticBezierTo(88, 80, 80, 82)
    ..lineTo(38, 82)
    ..quadraticBezierTo(32, 70, 38, 56)
    ..quadraticBezierTo(40, 36, 40, 18)
    ..close();
  _form(c, boot, leather, rim: acc, rimA: 0.5);
  // cuff and sole
  final cuff = _rr(37, 14, 67, 26, 4);
  _metal(c, cuff, trim, rim: acc);
  final sole = Path()
    ..moveTo(36, 78)
    ..lineTo(82, 78)
    ..quadraticBezierTo(90, 80, 84, 86)
    ..lineTo(36, 86)
    ..close();
  _metal(c, sole, darkC(trim, 0.3));
  // wing at the heel
  final wing = Path()
    ..moveTo(40, 40)
    ..quadraticBezierTo(22, 30, 16, 22)
    ..quadraticBezierTo(26, 38, 20, 46)
    ..quadraticBezierTo(30, 46, 40, 52)
    ..close();
  _form(c, wing, lightC(trim, 0.35), rim: acc, occ: 0.3);
  // emblem on the shin
  const ex = 52.0, ey = 44.0;
  switch (emblem) {
    case 0:
      for (var k = 0; k < 3; k++) {
        _metal(c, _rr(44, 32.0 + k * 9, 62, 38.0 + k * 9, 2), trim, rim: acc);
        _rivet(c, 47, 35.0 + k * 9, 1.3, trim);
        _rivet(c, 59, 35.0 + k * 9, 1.3, trim);
      }
    case 1:
      _rune(c, ex, ey, 7, acc, 1, 1);
      _motes(c, ArtRng(3), 6, ex, ey, 14, acc);
    case 2:
      final g = Bk.poly([ex - 6, ey - 9, ex + 6, ey - 9, ex, ey, ex + 6, ey + 9, ex - 6, ey + 9, ex, ey]);
      _metal(c, g, lightC(acc, 0.2), rim: 0xFFFFFFFF);
      _glow(c, ex, ey + 5, 6, acc, 0.7);
    case 3:
      for (final dx in const [-6.0, 0.0, 6.0]) {
        final f = Path()
          ..moveTo(ex + dx - 3, ey + 8)
          ..quadraticBezierTo(ex + dx - 4, ey - 2, ex + dx, ey - 10)
          ..quadraticBezierTo(ex + dx + 4, ey - 2, ex + dx + 3, ey + 8)
          ..close();
        _addFill(c, f, withA(acc, 0.85), 0.6);
        _addFill(c, _sc(f, ex + dx, ey + 6, 0.5), withA(0xFFFFF0C0, 0.9));
      }
    case 4:
      _addFill(c, Bk.star(ex, ey, 9, 3.5, -_pi / 2, 4), withA(acc, 0.9), 0.4);
      _glint(c, ex + 7, ey - 8, 4, acc);
      _glint(c, ex - 7, ey + 7, 3, acc);
    default:
      for (final dx in const [-4.0, 4.0]) {
        final fang = Bk.poly([ex + dx - 3, ey - 8, ex + dx + 3, ey - 8, ex + dx, ey + 8]);
        _form(c, fang, 0xFFF0E8D8, rim: acc, occ: 0.2);
      }
      _glow(c, ex, ey + 8, 5, acc, 0.8);
  }
  _glint(c, 70, 24, 4, acc, 0.7);
}

void _ironGreaves(Canvas c) => _boot(c, 0xFF5A6070, 0xFFA8B4C4, 0xFF9DB4CC, 0);
void _mysticTreads(Canvas c) => _boot(c, 0xFF3A2E5A, 0xFF8C7CFF, 0xFF8C7CFF, 1);
void _wakingBoots(Canvas c) => _boot(c, 0xFF2A4A5A, 0xFF7FD8FF, 0xFF7FD8FF, 2);
void _furyBoots(Canvas c) => _boot(c, 0xFF6A3A1E, 0xFFE0A040, 0xFFFFB347, 3);
void _arcaneBoots(Canvas c) => _boot(c, 0xFF40285A, 0xFFC77DFF, 0xFFC77DFF, 4);
void _gluttonBoots(Canvas c) => _boot(c, 0xFF5A1E22, 0xFFB04040, 0xFFE0344F, 5);

/// A staff (lower-left to upper-right) with a head drawn by [head].
void _staff(Canvas c, int wood, int acc, void Function(double x, double y) head) {
  final t = _Xf(22, 84, -_pi / 4);
  final shaft = t.p(_rr(0, -3.2, 70, 3.2, 3));
  _form(c, shaft, wood, rim: acc, rimA: 0.4, occ: 0.3);
  for (final u in const [14.0, 40.0]) {
    _metal(c, t.p(_rr(u, -4.2, u + 5, 4.2, 1.5)), 0xFFC8962E, rim: acc);
  }
  final top = t.o(74, 0);
  head(top.dx, top.dy);
}

void _voidScepter(Canvas c) {
  const acc = 0xFF7A4CFF;
  _bg(c, acc, acc);
  _staff(c, 0xFF2A2236, acc, (x, y) {
    for (final a in const [0.0, 2.1, 4.2]) {
      final p = Path()
        ..moveTo(x + math.cos(a) * 16, y + math.sin(a) * 16)
        ..quadraticBezierTo(x + math.cos(a + 0.9) * 22, y + math.sin(a + 0.9) * 22, x + math.cos(a + 1.6) * 13,
            y + math.sin(a + 1.6) * 13);
      _glowLine(c, p, acc, 1.6, 0.8);
    }
    _glow(c, x, y, 20, acc, 0.8);
    _fill(c, Bk.circle(x, y, 10), 0xFF05030A);
    Bk.edge(c, Bk.circle(x, y, 10), withA(lightC(acc, 0.5), 0.9), 1.4);
    _glow(c, x - 3, y - 3, 4, 0xFFB8A0FF, 0.6);
  });
  _motes(c, ArtRng(11), 7, 70, 30, 22, acc);
}

void _cascadeStaff(Canvas c) {
  const acc = 0xFF4FD8E8;
  _bg(c, acc, acc);
  // falling water arcs behind
  for (var k = 0; k < 3; k++) {
    final x0 = 58.0 + k * 7;
    final p = Path()
      ..moveTo(x0, 30)
      ..quadraticBezierTo(x0 + 10, 50, x0 + 4, 82);
    _glowLine(c, p, acc, 1.8 - k * 0.3, 0.7 - k * 0.15);
  }
  _staff(c, 0xFF3E5A6A, acc, (x, y) {
    _gem(c, x, y, 9, acc, 0.8);
    for (final a in const [-0.6, 0.9, 2.4, 3.9]) {
      _metal(c, Bk.poly([x + math.cos(a) * 9, y + math.sin(a) * 9, x + math.cos(a) * 17, y + math.sin(a) * 17,
          x + math.cos(a + 0.35) * 11, y + math.sin(a + 0.35) * 11]), 0xFFC8D8E0, rim: acc);
    }
  });
}

void _soulLantern(Canvas c) {
  const acc = 0xFF5AE0A0;
  _bg(c, acc, acc);
  // chain and handle
  _line(c, Path()..moveTo(50, 10)..quadraticBezierTo(50, 18, 50, 24), 0xFFA8B0B8, 2.2);
  _metal(c, Bk.circle(50, 26, 5), 0xFF8A8E96);
  _fill(c, Bk.circle(50, 26, 2.6), 0xFF0A0C10);
  final cap = Bk.poly([34, 36, 66, 36, 60, 28, 40, 28]);
  _metal(c, cap, 0xFF6A6E76, rim: acc);
  final glass = _rr(36, 36, 64, 74, 6);
  _rad(c, glass, 50, 56, 26, [withA(acc, 0.55), withA(darkC(acc, 0.4), 0.45), 0x55061410]);
  // ghostly flame
  final fl = Path()
    ..moveTo(42, 70)
    ..quadraticBezierTo(38, 52, 50, 40)
    ..quadraticBezierTo(52, 52, 58, 50)
    ..quadraticBezierTo(62, 62, 58, 70)
    ..close();
  _addFill(c, fl, withA(acc, 0.85), 0.8);
  _addFill(c, _sc(fl, 50, 66, 0.55), withA(0xFFE8FFF4, 0.9), 0.4);
  _glow(c, 50, 58, 22, acc, 0.6);
  for (final x in const [36.0, 64.0]) {
    _metal(c, _rr(x - 2, 34, x + 2, 76, 1.5), 0xFF6A6E76, rim: acc);
  }
  final base = Bk.poly([32, 74, 68, 74, 62, 82, 38, 82]);
  _metal(c, base, 0xFF6A6E76, rim: acc);
  _motes(c, ArtRng(5), 6, 50, 50, 30, acc);
}

void _dawnCenser(Canvas c) {
  const acc = 0xFFFFE08A;
  _bg(c, acc, acc);
  // rays
  for (var k = 0; k < 8; k++) {
    final a = k * _pi / 4 + 0.2;
    _glowLine(c, Path()..moveTo(50 + math.cos(a) * 26, 54 + math.sin(a) * 26)..lineTo(50 + math.cos(a) * 40, 54 + math.sin(a) * 40),
        acc, 1.3, 0.5);
  }
  _line(c, Path()..moveTo(50, 8)..lineTo(50, 30), 0xFFC8A040, 2);
  final bowl = Path()
    ..moveTo(30, 50)
    ..quadraticBezierTo(30, 76, 50, 78)
    ..quadraticBezierTo(70, 76, 70, 50)
    ..close();
  _metal(c, bowl, 0xFFD6A23A, rim: acc);
  final lid = Path()
    ..moveTo(32, 50)
    ..quadraticBezierTo(34, 32, 50, 30)
    ..quadraticBezierTo(66, 32, 68, 50)
    ..close();
  _metal(c, lid, 0xFFE8C060, rim: acc);
  for (final x in const [40.0, 50.0, 60.0]) {
    _fill(c, Bk.oval(x, 42, 2.2, 4), 0xFF3A2208);
    _glow(c, x, 42, 4, acc, 0.9);
  }
  _gem(c, 50, 64, 5, 0xFFFFF4C8, 0.7);
  // smoke
  final sm = Path()
    ..moveTo(50, 30)
    ..cubicTo(40, 22, 62, 16, 52, 6);
  _glowLine(c, sm, 0xFFFFF4D8, 1.6, 0.45);
}

void _wardenLocket(Canvas c) {
  const acc = 0xFFE8C860;
  _bg(c, acc, acc);
  _line(c, Path()..moveTo(26, 14)..quadraticBezierTo(50, 40, 74, 14), 0xFFC8A040, 2.2);
  final shield = Path()
    ..moveTo(50, 28)
    ..quadraticBezierTo(70, 30, 76, 36)
    ..quadraticBezierTo(76, 66, 50, 84)
    ..quadraticBezierTo(24, 66, 24, 36)
    ..quadraticBezierTo(30, 30, 50, 28)
    ..close();
  _metal(c, shield, 0xFFD6A23A, rim: acc);
  final inner = _sc(shield, 50, 54, 0.72);
  _form(c, inner, 0xFF2E4A7A, rim: 0xFF9DC8FF, occ: 0.4);
  _gem(c, 50, 52, 8, 0xFF8FD8FF, 0.7);
  for (final p in const [(36.0, 44.0), (64.0, 44.0), (50.0, 72.0)]) {
    _rivet(c, p.$1, p.$2, 2, 0xFFE8C060);
  }
}

void _titanHammer(Canvas c) {
  const acc = 0xFFB0C8FF;
  _bg(c, acc, acc);
  final t = _Xf(26, 82, -_pi / 4);
  _form(c, t.p(_rr(0, -3.6, 52, 3.6, 3)), 0xFF5A3E2A, occ: 0.3);
  _hilt(c, t, 10, 3.8, 0xFF3A2A1E, 0xFF9AA0AA, 0);
  final head = t.p(_rr(46, -20, 70, 20, 4));
  _metal(c, head, 0xFF8C94A4, rim: acc);
  final face = t.p(_rr(66, -18, 74, 18, 2));
  _metal(c, face, 0xFFB8C0CC, rim: acc);
  final band = t.p(_rr(54, -20, 60, 20, 1));
  _metal(c, band, 0xFFC8962E, rim: 0xFFFFE0A0);
  final g = t.o(57, 0);
  _gem(c, g.dx, g.dy, 4.5, acc, 0.8);
  // spellblade sparks
  final s0 = t.o(80, -14), s1 = t.o(86, 8);
  _glint(c, s0.dx, s0.dy, 6, acc);
  _glint(c, s1.dx, s1.dy, 4, acc, 0.8);
}

void _bloodAxe(Canvas c) {
  const acc = 0xFFE04040;
  _bg(c, acc, acc);
  final t = _Xf(24, 84, -_pi / 4);
  _form(c, t.p(_rr(0, -3.2, 64, 3.2, 3)), 0xFF4A2A1E, occ: 0.3);
  final blade = t.p(Path()
    ..moveTo(44, -4)
    ..quadraticBezierTo(50, -30, 70, -30)
    ..quadraticBezierTo(62, -14, 66, 4)
    ..quadraticBezierTo(56, 0, 44, 4)
    ..close());
  _metal(c, blade, 0xFF9AA0AA, rim: acc);
  final edge = t.p(Path()
    ..moveTo(50, -28)
    ..quadraticBezierTo(70, -30, 68, -8));
  _glowLine(c, edge, acc, 1.6, 0.9);
  // dripping blood
  for (final u in const [56.0, 63.0]) {
    final d = t.o(u, -6);
    final drop = Path()
      ..moveTo(d.dx, d.dy)
      ..quadraticBezierTo(d.dx + 3, d.dy + 8, d.dx, d.dy + 10)
      ..quadraticBezierTo(d.dx - 3, d.dy + 8, d.dx, d.dy)
      ..close();
    _form(c, drop, 0xFFB01822, rim: 0xFFFF8080, occ: 0.2);
  }
  _metal(c, t.p(_rr(40, -5, 46, 5, 1.5)), 0xFFC8962E);
}

void _warlordPike(Canvas c) {
  const acc = 0xFFD08A3A;
  _bg(c, acc, acc);
  final t = _Xf(16, 88, -_pi / 4);
  _form(c, t.p(_rr(0, -2.8, 76, 2.8, 2.5)), 0xFF5A3E2A, occ: 0.3);
  for (final u in const [10.0, 30.0, 50.0]) {
    _metal(c, t.p(_rr(u, -3.6, u + 4, 3.6, 1)), 0xFF9AA0AA);
  }
  final tip = t.p(Path()
    ..moveTo(72, -7)
    ..lineTo(98, 0)
    ..lineTo(72, 7)
    ..lineTo(76, 0)
    ..close());
  final lit = t.p(Path()
    ..moveTo(72, -7)
    ..lineTo(98, 0)
    ..lineTo(76, 0)
    ..close());
  _bladeShade(c, t, tip, lit, 98, 0xFFF4F2EA, 0xFF7C8490, 0xFF1A1C22);
  // banner
  final b0 = t.o(60, 3);
  final banner = Path()
    ..moveTo(b0.dx, b0.dy)
    ..lineTo(b0.dx + 4, b0.dy + 24)
    ..lineTo(b0.dx - 6, b0.dy + 18)
    ..lineTo(b0.dx - 14, b0.dy + 22)
    ..lineTo(b0.dx - 12, b0.dy + 2)
    ..close();
  _form(c, banner, 0xFF8A2A1E, rim: acc, occ: 0.3);
}

void _spiritVeil(Canvas c) {
  const acc = 0xFF6CE0C8;
  _bg(c, acc, acc);
  final veil = Path()
    ..moveTo(50, 16)
    ..quadraticBezierTo(72, 22, 76, 46)
    ..quadraticBezierTo(80, 70, 70, 86)
    ..quadraticBezierTo(60, 78, 50, 86)
    ..quadraticBezierTo(40, 78, 30, 86)
    ..quadraticBezierTo(20, 70, 24, 46)
    ..quadraticBezierTo(28, 22, 50, 16)
    ..close();
  _form(c, veil, 0xFF2A6A64, rim: acc, occ: 0.45);
  for (final x in const [38.0, 50.0, 62.0]) {
    _line(c, Path()..moveTo(x, 30)..quadraticBezierTo(x + 2, 58, x - 2, 82), withA(0xFF0A2A26, 0.6), 1.4);
  }
  // hood shadow and spirit eyes
  _fill(c, Bk.oval(50, 38, 12, 10), 0xFF081A18);
  _glow(c, 45, 38, 3.4, acc, 1);
  _glow(c, 55, 38, 3.4, acc, 1);
  _motes(c, ArtRng(17), 8, 50, 56, 34, acc);
}

void _frostBastion(Canvas c) {
  const acc = 0xFF9FE0FF;
  _bg(c, acc, acc);
  final plate = Path()
    ..moveTo(30, 20)
    ..lineTo(70, 20)
    ..lineTo(80, 34)
    ..quadraticBezierTo(76, 70, 50, 86)
    ..quadraticBezierTo(24, 70, 20, 34)
    ..close();
  _metal(c, plate, 0xFF6A8AA8, rim: acc);
  // ice crystals growing on the plate
  for (final s in const [
    [30.0, 30.0, 10.0, -0.5],
    [70.0, 30.0, 10.0, 0.5],
    [50.0, 26.0, 13.0, 0.0],
    [38.0, 60.0, 8.0, -0.3],
    [62.0, 60.0, 8.0, 0.3],
  ]) {
    final x = s[0], y = s[1], l = s[2], a = s[3];
    final cr = Bk.poly([x - 4, y, x + math.sin(a) * l, y - math.cos(a) * l, x + 4, y, x, y + 5]);
    _form(c, cr, 0xFFBFE8FF, rim: 0xFFFFFFFF, occ: 0.2);
  }
  _gem(c, 50, 48, 7, acc, 0.8);
  _glint(c, 72, 22, 5, acc);
}

/// Plain straight steel sword, diagonal, leather grip and brass guard.
void _longSword(Canvas c) {
  const acc = 0xFFE8D7B0;
  _bg(c, _common, acc);
  final t = _Xf(34, 66, -_pi / 4);
  final blade = Path()
    ..moveTo(0, -4.4)
    ..lineTo(44, -3.6)
    ..lineTo(52, 0)
    ..lineTo(44, 3.6)
    ..lineTo(0, 4.4)
    ..close();
  final lit = Path()
    ..moveTo(0, -4.4)
    ..lineTo(44, -3.6)
    ..lineTo(52, 0)
    ..lineTo(0, 0)
    ..close();
  _bladeShade(c, t, t.p(blade), t.p(lit), 52, 0xFFE6E8EC, 0xFF6E7682, 0xFF16181C);
  final r0 = t.o(2, 0), r1 = t.o(46, 0);
  _seg(c, r0.dx, r0.dy, r1.dx, r1.dy, 0x77FFFFFF, 0.9);
  _hilt(c, t, 14, 3.0, 0xFF4A3222, 0xFFB08A4A, 0);
  final guard = t.p(_rr(-2.6, -12, 2.6, 12, 2));
  _metal(c, guard, 0xFFB08A4A, rim: acc);
  final tip = t.o(50, 0);
  _glint(c, tip.dx, tip.dy, 8, acc, 0.8);
}

/// Folded violet cape with a silver clasp and a faint ward rune.
void _nullCloak(Canvas c) {
  const acc = 0xFF9C8CFF;
  _bg(c, _common, acc);
  final cape = Path()
    ..moveTo(36, 22)
    ..quadraticBezierTo(50, 28, 64, 22)
    ..quadraticBezierTo(72, 50, 82, 84)
    ..quadraticBezierTo(66, 90, 50, 84)
    ..quadraticBezierTo(34, 90, 18, 84)
    ..quadraticBezierTo(28, 50, 36, 22)
    ..close();
  _form(c, cape, 0xFF4A3A8A, rim: acc, occ: 0.5);
  c.save();
  c.clipPath(cape);
  for (final f in const [
    [42.0, 30.0, 36.0, 60.0, 30.0, 86.0],
    [58.0, 30.0, 64.0, 60.0, 70.0, 86.0],
    [50.0, 34.0, 50.0, 60.0, 50.0, 86.0],
  ]) {
    final fp = Path()
      ..moveTo(f[0], f[1])
      ..quadraticBezierTo(f[2], f[3], f[4], f[5]);
    _line(c, fp, 0x55050410, 3.2, 1.4);
    _line(c, fp.shift(const Offset(-2, 0)), 0x229C8CFF, 1.1, 0.6);
  }
  c.restore();
  final collar = Path()
    ..moveTo(32, 20)
    ..quadraticBezierTo(50, 30, 68, 20)
    ..lineTo(66, 15)
    ..quadraticBezierTo(50, 23, 34, 15)
    ..close();
  _form(c, collar, 0xFF5E4CA8, rim: acc, occ: 0.3);
  _rune(c, 50, 58, 9, acc, 0.6, 1);
  _metal(c, Bk.circle(50, 25, 5), 0xFFC4CAD6, rim: acc);
  _gem(c, 50, 25, 2.6, acc, 0.5);
}
