import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/settings.dart';
import '../net/online.dart';
import '../game/match_controller.dart';
import '../game/tutorial.dart';
import 'controls.dart';
import 'shop.dart';
import 'theme.dart';

/// Instruction card, highlighted control and completion panel.
class TutorialOverlay extends StatelessWidget {
  final MatchController controller;
  final VoidCallback onExit;
  const TutorialOverlay({super.key, required this.controller, required this.onExit});

  @override
  Widget build(BuildContext context) {
    final t = controller.tutorial!;
    final size = MediaQuery.of(context).size;
    final u = (size.height / 400).clamp(0.75, 1.4);
    return ValueListenableBuilder<int>(
      valueListenable: t.step,
      builder: (context, i, _) {
        if (i < 0) return const SizedBox.shrink();
        if (t.finished) return _done(context, u, t.chapter);
        final st = t.list[i];
        return Stack(children: [
          // pulsing ring on the control to use
          if (st.highlight != TutHighlight.none)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _HighlightPainter(controller, st.highlight)),
              ),
            ),
          Positioned(
            top: 8 * u,
            left: 0,
            right: 0,
            child: Center(child: _card(context, t, st, i, u)),
          ),
        ]);
      },
    );
  }

  Widget _card(BuildContext context, TutorialDirector t, TutStep st, int i, double u) {
    final n = t.list.length;
    return Container(
      width: math.min(470 * u, MediaQuery.of(context).size.width * 0.5),
      padding: EdgeInsets.fromLTRB(14 * u, 9 * u, 14 * u, 10 * u),
      decoration: BoxDecoration(
        color: const Color(0xE60C0A14),
        borderRadius: BorderRadius.circular(6 * u),
        border: Border.all(color: const Color(0x99C9A86A)),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 18)],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${t.chapter == 2 ? 'TUTORIEL AVANCÉ' : 'TUTORIEL'} · ${i + 1}/$n',
              style: TextStyle(fontSize: 8.5 * u, letterSpacing: 2, color: const Color(0xFFC9A86A), fontWeight: FontWeight.w800)),
          const Spacer(),
          GestureDetector(
            onTap: t.skip,
            child: Text('PASSER',
                style: TextStyle(fontSize: 8.5 * u, letterSpacing: 1.5, color: MagicColors.textDim, fontWeight: FontWeight.w800)),
          ),
        ]),
        SizedBox(height: 3 * u),
        Text(st.title.toUpperCase(),
            style: TextStyle(fontSize: 14 * u, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Colors.white)),
        SizedBox(height: 3 * u),
        Text(st.text, style: TextStyle(fontSize: 10.5 * u, height: 1.35, color: const Color(0xFFE3DCCB))),
        SizedBox(height: 6 * u),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: (i + 1) / n,
            minHeight: 2.5 * u,
            backgroundColor: const Color(0x22FFFFFF),
            valueColor: const AlwaysStoppedAnimation(Color(0xFFC9A86A)),
          ),
        ),
        if (st.manual) ...[
          SizedBox(height: 8 * u),
          Align(
            alignment: Alignment.centerRight,
            child: MagicButton(
              label: i == n - 1 ? 'TERMINER' : 'CONTINUER',
              height: 32 * u,
              onTap: t.next,
            ),
          ),
        ],
      ]),
    );
  }

  Widget _done(BuildContext context, double u, int chapter) {
    if (!Settings.tutorialDone) {
      Settings.tutorialDone = true;
      Settings.save();
    }
    // no "Faire le tutoriel ?" prompt for this account any more
    if (chapter == 1) Settings.markTutoPrompted(OnlineService.I.me);
    return Container(
      color: const Color(0xB3000000),
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(chapter == 2 ? 'TUTORIEL AVANCÉ TERMINÉ' : 'TUTORIEL TERMINÉ',
            style: TextStyle(
                fontSize: 30 * u, fontWeight: FontWeight.w900, letterSpacing: 4, color: const Color(0xFFE9D3A0))),
        SizedBox(height: 6 * u),
        Text(chapter == 2 ? "Tu connais les secrets de l'arène. À toi de jouer !" : "Tu connais les bases. L'arène t'attend.",
            style: TextStyle(fontSize: 13 * u, color: MagicColors.textDim)),
        SizedBox(height: 18 * u),
        MagicButton(label: 'RETOUR AU MENU', onTap: onExit, height: 42 * u),
      ]),
    );
  }
}

class _HighlightPainter extends CustomPainter {
  final MatchController c;
  final TutHighlight h;
  _HighlightPainter(this.c, this.h) : super(repaint: c.frame);

  @override
  void paint(Canvas canvas, Size size) {
    final l = ControlsLayout(size);
    final u = l.unit;
    final pts = <(Offset, double)>[];
    switch (h) {
      case TutHighlight.none:
        break;
      case TutHighlight.joystick:
        pts.add((l.joyHome, l.joyRadius));
      case TutHighlight.attack:
        pts.add((l.attack, l.attackR));
      case TutHighlight.spell1:
        pts.add((l.spells[0], l.spellR));
        pts.add((l.spells[1], l.spellR));
      case TutHighlight.spell2:
        pts.add((l.spells[1], l.spellR));
      case TutHighlight.echo:
        pts.add((l.spells[3], l.spellR));
      case TutHighlight.potions:
        for (final p in l.potions) {
          pts.add((p, l.potionR));
        }
      case TutHighlight.interact:
        if (c.interaction != 0) pts.add((l.interact, 32 * u));
      case TutHighlight.upgrade:
        for (final slot in const [3, 1, 2, 5]) {
          if (c.me.canRankUp(slot)) pts.add((l.upgradeOf(slot), 11 * l.bu));
        }
      case TutHighlight.probe:
        pts.add((l.probe, l.probeR));
      case TutHighlight.shop:
        pts.add(ShopHud.quickBuy(size));
    }
    final t = c.time;
    final pulse = 0.5 + 0.5 * math.sin(t * 5);
    for (final (p, r) in pts) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * u
        ..color = Color.fromRGBO(255, 214, 130, 0.55 + 0.4 * pulse);
      canvas.drawCircle(p, r + (8 + 6 * pulse) * u, ring);
      final glow = Paint()
        ..color = Color.fromRGBO(255, 200, 100, 0.12 + 0.1 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
      canvas.drawCircle(p, r + 12 * u, glow);
    }
  }

  @override
  bool shouldRepaint(covariant _HighlightPainter oldDelegate) => oldDelegate.h != h;
}
