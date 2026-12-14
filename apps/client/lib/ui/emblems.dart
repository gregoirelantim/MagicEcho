import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:game_core/data.dart';

import 'theme.dart';

/// Parsed rank label ("Or II · 45 LP", "Maître · 1532 Elo", "Or I").
class RankLabel {
  final int tier;

  /// Division 0 (IV) .. 3 (I); -1 for Master or unknown.
  final int division;
  final int points;
  final bool elo;
  final bool unranked;
  const RankLabel(this.tier, this.division, this.points, {this.elo = false, this.unranked = false});

  static RankLabel parse(String s) {
    final t = s.trim();
    if (t.isEmpty) return const RankLabel(0, -1, 0, unranked: true);
    var tier = -1;
    for (var i = 0; i < Ranks.tiers.length; i++) {
      if (t.toLowerCase().startsWith(Ranks.tiers[i].toLowerCase())) tier = i;
    }
    if (tier < 0) return const RankLabel(0, -1, 0, unranked: true);
    final rest = t.substring(Ranks.tiers[tier].length).trim();
    var div = -1;
    for (var d = 0; d < Ranks.divisions.length; d++) {
      if (rest.startsWith('${Ranks.divisions[d]} ') ||
          rest == Ranks.divisions[d] ||
          rest.startsWith('${Ranks.divisions[d]}·')) {
        div = d;
      }
    }
    final m = RegExp(r'(\d+)\s*(LP|Elo)').firstMatch(rest);
    return RankLabel(tier, div, int.tryParse(m?.group(1) ?? '') ?? 0, elo: m?.group(2) == 'Elo');
  }

  /// "OR II" / "MAÎTRE".
  String get short => unranked
      ? 'NON CLASSÉ'
      : '${Ranks.tiers[tier]}${division >= 0 ? ' ${Ranks.divisions[division]}' : ''}'.toUpperCase();

  String get pointsLabel => unranked ? '' : (elo ? '$points Elo' : '$points LP');

  Color get color => Color(Ranks.colors[tier]);

  /// Comparable position on the ladder (tier, division).
  int get step => tier * 4 + math.max(0, division);
}

int tierColor(int tier) => Ranks.colors[tier.clamp(0, Ranks.colors.length - 1)];

// =============================================================================

/// Procedural rank crest, from Fer (plain iron shield) to Maître (crowned,
/// winged violet crest).
class RankEmblem extends StatelessWidget {
  final int tier;
  final double size;
  final ValueListenable<double>? time;
  final bool dim;
  const RankEmblem({super.key, required this.tier, this.size = 40, this.time, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(painter: RankEmblemPainter(tier, time: time, dim: dim));
    return SizedBox(width: size, height: size, child: time == null ? paint : RepaintBoundary(child: paint));
  }
}

class RankEmblemPainter extends CustomPainter {
  final int tier;
  final ValueListenable<double>? time;
  final bool dim;
  RankEmblemPainter(this.tier, {this.time, this.dim = false}) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) =>
      paintRankEmblem(canvas, Offset.zero & size, tier, t: time?.value ?? -1, dim: dim);

  @override
  bool shouldRepaint(covariant RankEmblemPainter oldDelegate) =>
      oldDelegate.tier != tier || oldDelegate.dim != dim || oldDelegate.time != time;
}

class _Metal {
  final Color light, mid, dark, deep, gem, trim;
  const _Metal(this.light, this.mid, this.dark, this.deep, this.gem, this.trim);
}

const _metals = [
  _Metal(
      Color(0xFFA7ACB2), Color(0xFF686E76), Color(0xFF383C42), Color(0xFF1A1D21), Color(0xFF7D8C9C), Color(0xFF8D9399)),
  _Metal(
      Color(0xFFF0C394), Color(0xFFB57D4B), Color(0xFF6E4527), Color(0xFF341F10), Color(0xFFE0782E), Color(0xFFD9A06A)),
  _Metal(
      Color(0xFFF7FAFD), Color(0xFFBAC4CF), Color(0xFF6C7784), Color(0xFF323A44), Color(0xFF8FD0FF), Color(0xFFE6ECF2)),
  _Metal(
      Color(0xFFFFF2C2), Color(0xFFE5B95E), Color(0xFF9A6E26), Color(0xFF4A3210), Color(0xFFE8473C), Color(0xFFFFE6A0)),
  _Metal(
      Color(0xFFDDFFF9), Color(0xFF74D5C9), Color(0xFF2C7C76), Color(0xFF113634), Color(0xFFE9FFFC), Color(0xFFBFF5EE)),
  _Metal(
      Color(0xFFD2FFE0), Color(0xFF4CC583), Color(0xFF1C6A3F), Color(0xFF0B301C), Color(0xFF3CF08E), Color(0xFFE8D79A)),
  _Metal(
      Color(0xFFEAF4FF), Color(0xFF8FB9FF), Color(0xFF3A5DAA), Color(0xFF16254F), Color(0xFFDDF0FF), Color(0xFFCFE2FF)),
  _Metal(
      Color(0xFFF2DEFF), Color(0xFFAF7BF0), Color(0xFF58319A), Color(0xFF241247), Color(0xFFFFD36B), Color(0xFFF5D486)),
];

Shader _metalShader(Rect r, _Metal m) => ui.Gradient.linear(
      r.topLeft,
      r.bottomRight,
      [m.light, m.mid, m.dark, m.mid, m.deep],
      const [0, 0.3, 0.55, 0.75, 1],
    );

Path _shieldPath(double l, double t, double w, double h) {
  // Crest in a 48 x 76 box, scaled.
  double x(double v) => l + v / 48 * w;
  double y(double v) => t + v / 76 * h;
  return Path()
    ..moveTo(x(0), y(12))
    ..lineTo(x(16), y(8))
    ..lineTo(x(24), y(0))
    ..lineTo(x(32), y(8))
    ..lineTo(x(48), y(12))
    ..lineTo(x(48), y(38))
    ..cubicTo(x(48), y(54), x(36), y(66), x(24), y(76))
    ..cubicTo(x(12), y(66), x(0), y(54), x(0), y(38))
    ..close();
}

Path _blade(Offset root, double angle, double len, double width) {
  final dir = Offset(math.cos(angle), math.sin(angle));
  final nrm = Offset(-dir.dy, dir.dx);
  final tip = root + dir * len;
  return Path()
    ..moveTo(root.dx + nrm.dx * width * 0.5, root.dy + nrm.dy * width * 0.5)
    ..quadraticBezierTo(
        root.dx + dir.dx * len * 0.55 + nrm.dx * width, root.dy + dir.dy * len * 0.55 + nrm.dy * width, tip.dx, tip.dy)
    ..quadraticBezierTo(
        root.dx + dir.dx * len * 0.5 - nrm.dx * width * 0.2,
        root.dy + dir.dy * len * 0.5 - nrm.dy * width * 0.2,
        root.dx - nrm.dx * width * 0.5,
        root.dy - nrm.dy * width * 0.5)
    ..close();
}

/// Paints the crest of [tier] in [r]; [t] >= 0 animates the shine.
void paintRankEmblem(Canvas c, Rect r, int tier, {double t = -1, bool dim = false}) {
  final ti = tier.clamp(0, 7);
  final m = _metals[ti];
  final s = r.shortestSide / 100;
  c.save();
  c.translate(r.center.dx - 50 * s, r.center.dy - 50 * s);
  c.scale(s);
  if (dim) {
    c.saveLayer(const Rect.fromLTWH(-10, -10, 120, 120), Paint()..color = const Color(0x8CFFFFFF));
  }
  const box = Rect.fromLTWH(0, 0, 100, 100);
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 1.6
    ..color = const Color(0xE6050608);
  final trim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 1.1
    ..color = m.trim.withOpacity(0.85);

  // halo
  if (ti >= 3) {
    final pulse = t < 0 ? 0.5 : 0.5 + 0.5 * math.sin(t * 2);
    c.drawCircle(
        const Offset(50, 50),
        50,
        Paint()
          ..shader = ui.Gradient.radial(
              const Offset(50, 48), 50, [m.gem.withOpacity(0.16 + 0.10 * pulse + ti * 0.02), m.gem.withOpacity(0)]));
  }

  // crystal shards (Diamant+)
  if (ti >= 6) {
    final shard = Paint()..shader = _metalShader(box, ti == 7 ? _metals[6] : m);
    for (final (a, l) in [(-2.2, 44.0), (-0.94, 44.0), (-1.9, 36.0), (-1.24, 36.0)]) {
      final p = _blade(const Offset(50, 46), a, l, 9);
      c.drawPath(p, shard);
      c.drawPath(p, edge);
    }
  }

  // wings (Argent+)
  if (ti >= 2) {
    final n = ti >= 7 ? 4 : (ti >= 3 ? 3 : 2);
    final len = 18.0 + ti * 2.2;
    final wing = Paint()..shader = _metalShader(box, m);
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < n; i++) {
        final base = side < 0 ? math.pi : 0.0;
        final a = base + side * (-0.55 + i * 0.36);
        final root = Offset(50 + side * 20, 38 + i * 7.0);
        final p = _blade(root, a, len - i * 3.2, 8.5 - i * 0.8);
        c.drawPath(p, wing);
        c.drawPath(p, edge);
        c.drawPath(p, trim..strokeWidth = 0.7);
      }
    }
  }

  // laurels (Émeraude+)
  if (ti >= 5) {
    final leaf = Paint()..color = ti == 5 ? const Color(0xFFE8D79A) : m.trim;
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 5; i++) {
        final a = math.pi / 2 + side * (0.35 + i * 0.3);
        final p = Offset(50 + math.cos(a) * 34, 56 + math.sin(a) * 30);
        c.save();
        c.translate(p.dx, p.dy);
        c.rotate(a + side * 1.25);
        c.drawOval(const Rect.fromLTWH(-5, -2, 10, 4), leaf);
        c.drawOval(const Rect.fromLTWH(-5, -2, 10, 4), edge..strokeWidth = 0.9);
        c.restore();
      }
    }
    edge.strokeWidth = 1.6;
  }

  // crown (Platine+)
  if (ti >= 4) {
    final crown = Paint()..shader = _metalShader(box, ti == 7 ? _metals[3] : m);
    final spikes = ti >= 7 ? 5 : 3;
    final path = Path()..moveTo(34, 19);
    for (var i = 0; i < spikes; i++) {
      final x0 = 34 + i * 32 / spikes;
      final x1 = x0 + 16 / spikes;
      final mid = (i - (spikes - 1) / 2).abs();
      path
        ..lineTo(x1, 4 + mid * 3.5)
        ..lineTo(x0 + 32 / spikes, 14);
    }
    path
      ..lineTo(66, 19)
      ..close();
    c.drawPath(path, crown);
    c.drawPath(path, edge);
    for (var i = 0; i < spikes; i++) {
      final x1 = 34 + i * 32 / spikes + 16 / spikes;
      final mid = (i - (spikes - 1) / 2).abs();
      c.drawCircle(Offset(x1, 4 + mid * 3.5), 2, Paint()..color = m.gem);
    }
  }

  // shield body
  final shield = _shieldPath(26, 12, 48, 76);
  c.drawPath(shield.shift(const Offset(0, 2.5)), Paint()..color = const Color(0x8C000000));
  c.drawPath(shield, Paint()..shader = _metalShader(box, m));
  c.drawPath(shield, edge);
  // bevel highlight
  c.drawPath(
      _shieldPath(28.5, 15, 43, 70),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = m.light.withOpacity(0.55));

  // inner field
  final inner = _shieldPath(33, 22, 34, 55);
  c.drawPath(
      inner,
      Paint()
        ..shader = ui.Gradient.linear(const Offset(50, 22), const Offset(50, 77),
            [Color.lerp(m.deep, Colors.black, 0.25)!, Color.lerp(m.dark, m.deep, 0.5)!]));
  c.drawPath(inner, trim..strokeWidth = ti >= 3 ? 1.3 : 0.9);
  if (ti >= 1) {
    for (final p in const [Offset(31, 27), Offset(69, 27), Offset(50, 82)]) {
      c.drawCircle(p, 1.6, Paint()..color = m.light);
    }
  }

  // central gem / boss
  final g = Path()
    ..moveTo(50, 33)
    ..lineTo(58.5, 46)
    ..lineTo(50, 62)
    ..lineTo(41.5, 46)
    ..close();
  if (ti >= 2) {
    c.drawCircle(
        const Offset(50, 47),
        14,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(50, 47), 14, [m.gem.withOpacity(0.55), m.gem.withOpacity(0)]));
  }
  c.drawPath(
      g,
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(44, 35),
            const Offset(56, 60),
            [Color.lerp(m.gem, Colors.white, 0.65)!, m.gem, Color.lerp(m.gem, Colors.black, 0.55)!],
            const [0, 0.5, 1]));
  c.drawPath(
      Path()
        ..moveTo(50, 33)
        ..lineTo(50, 62)
        ..moveTo(41.5, 46)
        ..lineTo(58.5, 46),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = Colors.white.withOpacity(0.35));
  c.drawPath(g, edge..strokeWidth = 1.2);
  c.drawCircle(const Offset(47.5, 41), 1.4, Paint()..color = Colors.white.withOpacity(0.85));

  // moving shine
  if (t >= 0) {
    final ph = (t * 0.35) % 1.6;
    if (ph < 1) {
      c.save();
      c.clipPath(shield);
      final x = -30 + ph * 160;
      c.drawPath(
          Path()
            ..moveTo(x, 0)
            ..lineTo(x + 14, 0)
            ..lineTo(x - 16, 100)
            ..lineTo(x - 30, 100)
            ..close(),
          Paint()..color = Colors.white.withOpacity(0.22));
      c.restore();
    }
  }
  if (dim) c.restore();
  c.restore();
}

// =============================================================================

/// Gold coin icon.
class GoldCoin extends StatelessWidget {
  final double size;
  const GoldCoin({super.key, this.size = 18});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: const CustomPaint(painter: _CoinPainter()));
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter();
  @override
  void paint(Canvas canvas, Size size) => paintCoin(canvas, Offset.zero & size);
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void paintCoin(Canvas c, Rect r) {
  final ctr = r.center;
  final rad = r.shortestSide / 2;
  c.drawCircle(ctr + Offset(0, rad * 0.08), rad, Paint()..color = const Color(0x99000000));
  c.drawCircle(
      ctr,
      rad,
      Paint()
        ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, const [
          Color(0xFFFFF0B5),
          Color(0xFFE0B252),
          Color(0xFF8E6020),
        ], const [
          0,
          0.5,
          1
        ]));
  c.drawCircle(
      ctr,
      rad * 0.74,
      Paint()
        ..shader = ui.Gradient.linear(r.bottomRight, r.topLeft, const [
          Color(0xFFF8DA8A),
          Color(0xFFC8973E),
          Color(0xFF946623),
        ], const [
          0,
          0.5,
          1
        ]));
  c.drawCircle(
      ctr,
      rad * 0.74,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, rad * 0.08)
        ..color = const Color(0xFF6E4A16));
  // embossed four-point star
  final k = rad * 0.42;
  final star = Path()
    ..moveTo(ctr.dx, ctr.dy - k)
    ..quadraticBezierTo(ctr.dx + k * 0.16, ctr.dy - k * 0.16, ctr.dx + k, ctr.dy)
    ..quadraticBezierTo(ctr.dx + k * 0.16, ctr.dy + k * 0.16, ctr.dx, ctr.dy + k)
    ..quadraticBezierTo(ctr.dx - k * 0.16, ctr.dy + k * 0.16, ctr.dx - k, ctr.dy)
    ..quadraticBezierTo(ctr.dx - k * 0.16, ctr.dy - k * 0.16, ctr.dx, ctr.dy - k)
    ..close();
  c.drawPath(star.shift(Offset(rad * 0.05, rad * 0.06)), Paint()..color = const Color(0xFF6E4A16));
  c.drawPath(star, Paint()..color = const Color(0xFFFFF3C6));
  c.drawCircle(
      ctr,
      rad - 0.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, rad * 0.07)
        ..color = const Color(0xFF5A3C12));
  c.drawArc(
      Rect.fromCircle(center: ctr, radius: rad * 0.86),
      math.pi * 1.05,
      math.pi * 0.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(0.6, rad * 0.1)
        ..color = const Color(0x99FFFFFF));
}

/// Coin + amount.
class GoldAmount extends StatelessWidget {
  final int amount;
  final double size;
  final Color color;
  final String prefix;
  const GoldAmount(this.amount, {super.key, this.size = 14, this.color = MagicColors.goldLight, this.prefix = ''});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      GoldCoin(size: size * 1.15),
      SizedBox(width: size * 0.35),
      Text('$prefix$amount', style: uiStyle(size, weight: FontWeight.w700, color: color, spacing: 0.6)),
    ]);
  }
}
