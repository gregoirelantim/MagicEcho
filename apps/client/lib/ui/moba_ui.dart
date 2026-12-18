import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../audio/sound.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'theme.dart';
import 'widgets.dart';

/// Short names of the five 5v5 positions (chips, seats).
const List<String> positionShort = ['COLOSSE', 'JUNGLE', 'MILIEU', 'DRAKE', 'SOUTIEN'];

String positionName(int p) =>
    p >= 0 && p < MobaPosition.values.length ? MobaPosition.values[p].label : 'Position libre';

/// Position pictogram: the arena seen from above with the player's lane
/// lit (side lanes, middle), a leaf for the jungle, a guardian wing shield
/// for the support.
class PositionIcon extends StatelessWidget {
  final int position;
  final double size;
  final Color color;
  const PositionIcon(this.position, {super.key, this.size = 18, this.color = MagicColors.goldLight});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _PositionPainter(position, color)));
}

class _PositionPainter extends CustomPainter {
  final int position;
  final Color color;
  _PositionPainter(this.position, this.color);

  @override
  void paint(Canvas canvas, Size size) => paintPosition(canvas, Offset.zero & size, position, color);

  @override
  bool shouldRepaint(covariant _PositionPainter old) => old.position != position || old.color != color;
}

void paintPosition(Canvas c, Rect rect, int position, Color color) {
  final s = rect.shortestSide;
  final r = Rect.fromCenter(center: rect.center, width: s * 0.78, height: s * 0.78);
  final dim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * 0.07
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = color.withOpacity(0.28);
  final lit = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * 0.15
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = color;
  final fill = Paint()..color = color;
  switch (position) {
    case 0: // top-left lane
      c.drawRect(r, dim);
      c.drawPath(
          Path()
            ..moveTo(r.left, r.bottom - s * 0.12)
            ..lineTo(r.left, r.top)
            ..lineTo(r.right - s * 0.12, r.top),
          lit);
      c.drawCircle(r.bottomRight, s * 0.07, fill..color = color.withOpacity(0.4));
    case 2: // middle lane
      c.drawRect(r, dim);
      c.drawLine(r.bottomLeft + Offset(s * 0.1, -s * 0.1), r.topRight + Offset(-s * 0.1, s * 0.1), lit);
    case 3: // bottom-right lane
      c.drawRect(r, dim);
      c.drawPath(
          Path()
            ..moveTo(r.left + s * 0.12, r.bottom)
            ..lineTo(r.right, r.bottom)
            ..lineTo(r.right, r.top + s * 0.12),
          lit);
      c.drawCircle(r.topLeft, s * 0.07, fill..color = color.withOpacity(0.4));
    case 1: // jungle: a leaf
      final a = Offset(r.left + s * 0.04, r.bottom - s * 0.02);
      final b = Offset(r.right - s * 0.02, r.top + s * 0.02);
      final leaf = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(r.left - s * 0.02, r.top + s * 0.06, b.dx, b.dy)
        ..quadraticBezierTo(r.right - s * 0.04, r.bottom + s * 0.04, a.dx, a.dy)
        ..close();
      c.drawPath(leaf, Paint()..color = color.withOpacity(0.9));
      c.drawLine(
          a,
          Offset.lerp(a, b, 0.72)!,
          Paint()
            ..strokeWidth = s * 0.06
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xCC0A0E18));
    case 4: // support: a shield with a cross
      final sh = Path()
        ..moveTo(r.center.dx, r.top - s * 0.02)
        ..lineTo(r.right, r.top + s * 0.14)
        ..quadraticBezierTo(r.right, r.bottom - s * 0.12, r.center.dx, r.bottom + s * 0.04)
        ..quadraticBezierTo(r.left, r.bottom - s * 0.12, r.left, r.top + s * 0.14)
        ..close();
      c.drawPath(sh, Paint()..color = color.withOpacity(0.9));
      final cut = Paint()
        ..strokeWidth = s * 0.1
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xCC0A0E18);
      final m = r.center + Offset(0, s * 0.02);
      c.drawLine(m - Offset(s * 0.16, 0), m + Offset(s * 0.16, 0), cut);
      c.drawLine(m - Offset(0, s * 0.16), m + Offset(0, s * 0.16), cut);
    default: // unknown: a dot
      c.drawRect(r, dim);
      c.drawCircle(r.center, s * 0.1, fill);
  }
}

/// The player's position preference as a row of numbered chips (most
/// wanted first); tap to reorder.
class PositionPrefsStrip extends StatelessWidget {
  final double u;
  final List<int> order;
  final VoidCallback? onEdit;
  const PositionPrefsStrip({super.key, required this.u, required this.order, this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onEdit,
      scale: 0.98,
      sound: Sfx.uiSelect,
      child: Container(
        height: 34 * u,
        padding: EdgeInsets.symmetric(horizontal: 10 * u),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: const LinearGradient(colors: [Color(0xB30C1220), Color(0x800A0E18)]),
          border: Border.all(color: const Color(0x40D7B26A)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('POSITIONS', style: capsStyle(8.5 * u, color: MagicColors.textDim, spacing: 1.8)),
          SizedBox(width: 10 * u),
          for (var i = 0; i < order.length; i++) ...[
            if (i > 0)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4 * u),
                child: Text('›', style: uiStyle(12 * u, color: MagicColors.textFaint)),
              ),
            PositionIcon(order[i],
                size: (i == 0 ? 19 : 15) * u, color: i == 0 ? MagicColors.goldLight : MagicColors.textDim),
            if (i == 0) ...[
              SizedBox(width: 5 * u),
              Text(positionShort[order[i]], style: capsStyle(9.5 * u, color: MagicColors.goldLight, spacing: 1.4)),
            ],
          ],
          if (onEdit != null) ...[
            SizedBox(width: 10 * u),
            Text('MODIFIER', style: capsStyle(8 * u, color: MagicColors.gold, spacing: 1.4)),
          ],
        ]),
      ),
    );
  }
}

/// Dialog: order the five positions from most to least wanted. Returns
/// the new order, or null when cancelled.
Future<List<int>?> showPositionPrefs(BuildContext context, List<int> current) {
  final order = List<int>.of(MobaDraftRules.cleanPrefs(current));
  return showMagicDialog<List<int>>(
    context,
    title: 'TES POSITIONS',
    width: 440,
    body: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      void move(int i, int d) {
        final j = i + d;
        if (j < 0 || j >= order.length) return;
        Sound.I.play(Sfx.uiSelect);
        setState(() {
          final v = order.removeAt(i);
          order.insert(j, v);
        });
      }

      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Classe les cinq positions, de celle que tu préfères à celle que tu veux le moins. '
            'Tu obtiens la plus haute encore libre dans ton équipe.',
            style: uiStyle(12.5, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3)),
        const SizedBox(height: 10),
        for (var i = 0; i < order.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(
                    colors: i == 0
                        ? const [Color(0x40D7B26A), Color(0x0FD7B26A)]
                        : const [Color(0xB30C1220), Color(0x800A0E18)]),
                border: Border.all(color: i == 0 ? MagicColors.gold.withOpacity(0.75) : const Color(0x26D7B26A)),
              ),
              child: Row(children: [
                SizedBox(
                    width: 18,
                    child: Text('${i + 1}', style: titleStyle(14, color: i == 0 ? MagicColors.goldLight : MagicColors.textDim, spacing: 0))),
                PositionIcon(order[i], size: 20, color: i == 0 ? MagicColors.goldLight : MagicColors.text),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(positionName(order[i]),
                        style: uiStyle(14, weight: FontWeight.w700, color: i == 0 ? Colors.white : MagicColors.text))),
                _ArrowButton(up: true, enabled: i > 0, onTap: () => move(i, -1)),
                const SizedBox(width: 6),
                _ArrowButton(up: false, enabled: i < order.length - 1, onTap: () => move(i, 1)),
              ]),
            ),
          ),
      ]);
    }),
    actions: (ctx) => [
      MagicButton(label: 'ANNULER', secondary: true, height: 38, onTap: () => Navigator.pop(ctx)),
      MagicButton(label: 'VALIDER', height: 38, onTap: () => Navigator.pop(ctx, order)),
    ],
  );
}

class _ArrowButton extends StatelessWidget {
  final bool up, enabled;
  final VoidCallback onTap;
  const _ArrowButton({required this.up, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = enabled ? MagicColors.goldLight : MagicColors.textFaint.withOpacity(0.4);
    return Pressable(
      onTap: enabled ? onTap : null,
      sound: null,
      child: Container(
        width: 30,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: color.withOpacity(0.5)),
          color: const Color(0x33000000),
        ),
        child: CustomPaint(
          painter: FnPainter((c, r) {
            final m = r.center;
            final k = up ? -1.0 : 1.0;
            c.drawPath(
                Path()
                  ..moveTo(m.dx - 5, m.dy - 2.5 * k)
                  ..lineTo(m.dx, m.dy + 2.5 * k)
                  ..lineTo(m.dx + 5, m.dy - 2.5 * k),
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2
                  ..strokeCap = StrokeCap.round
                  ..strokeJoin = StrokeJoin.round
                  ..color = color);
          }),
        ),
      ),
    );
  }
}

/// The marks of a 5v5 division: filled and empty diamonds (a number in
/// Maître, where marks are not capped).
class MarksRow extends StatelessWidget {
  final MobaRankInfo rank;
  final double size;
  final Color? color;

  /// 0..1: the last filled mark fades in (result screen).
  final double appear;
  const MarksRow({super.key, required this.rank, this.size = 10, this.color, this.appear = 1});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Color(tierColor(rank.tier));
    if (rank.master) {
      return Text('${rank.marks} MARQUE${rank.marks > 1 ? 'S' : ''}', style: capsStyle(size, color: c, spacing: 1.6));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < rank.need; i++)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: size * 0.22),
          child: Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: i < rank.marks
                    ? c.withOpacity(i == rank.marks - 1 ? appear.clamp(0.0, 1.0) : 1)
                    : const Color(0x22FFFFFF),
                border: Border.all(color: i < rank.marks ? Color.lerp(c, Colors.white, 0.4)! : c.withOpacity(0.45)),
                boxShadow: i < rank.marks ? [BoxShadow(color: c.withOpacity(0.5), blurRadius: size * 0.6)] : null,
              ),
            ),
          ),
        ),
    ]);
  }
}

/// "OR II" for a 5v5 rank ("NON CLASSÉ" before the first ranked game).
String mobaRankShort(MobaRankInfo r) => r.unranked ? 'NON CLASSÉ' : r.short.toUpperCase();
