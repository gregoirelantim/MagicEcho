import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../game/art/icons.dart';
import '../game/match_controller.dart';

/// Wild Rift style augment choice: three cards at the top of the screen
/// when enough orbs were collected. Tapping one sends the pick.
class AugmentPicker extends StatefulWidget {
  final MatchController controller;
  const AugmentPicker({super.key, required this.controller});

  @override
  State<AugmentPicker> createState() => _AugmentPickerState();
}

class _AugmentPickerState extends State<AugmentPicker> {
  /// augPicks value for which a card was already tapped (hide until the
  /// server confirms).
  int _sentFor = -1;

  MatchController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c.frame,
      builder: (context, _) {
        if (!c.session.alive) return const SizedBox.shrink();
        final me = c.me;
        if (me.augChoices.isEmpty || _sentFor == me.augPicks) return const SizedBox.shrink();
        final u = (MediaQuery.of(context).size.height / 400).clamp(0.75, 1.5);
        final relics = me.augChoices.every((a) => a >= 0 && a < Items.augments.length && Items.augments[a].relic);
        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: 58 * u),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12 * u, vertical: 3 * u),
                decoration: BoxDecoration(
                  color: const Color(0xE61A1226),
                  borderRadius: BorderRadius.circular(10 * u),
                  border: Border.all(color: const Color(0xFFC9A24A), width: 1),
                ),
                child: Text(relics ? 'RELIQUE : CHOISIS-EN UNE' : 'CHOISIS UN AUGMENT',
                    style: TextStyle(
                        fontSize: 10 * u,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFFFE2A0))),
              ),
              SizedBox(height: 5 * u),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < me.augChoices.length; i++) _card(i, me.augChoices[i], me, u),
              ]),
            ]),
          ),
        );
      },
    );
  }

  Widget _card(int i, int aug, Player me, double u) {
    final def = Items.augments[aug.clamp(0, Items.augments.length - 1)];
    final lvl = me.augLevels[aug];
    final next = lvl + 1;
    final sig = def.hero >= 0;
    final tierColor = def.relic
        ? const Color(0xFF7FE3FF)
        : sig
            ? const Color(0xFFFF9F43)
            : const [Color(0xFF9BD1FF), Color(0xFFC77DFF), Color(0xFFFFC94D)][(next - 1).clamp(0, 2)];
    final tag = def.relic ? 'RELIQUE' : (sig ? 'SIGNATURE' : (lvl == 0 ? 'NOUVEAU' : 'NIVEAU $lvl → $next'));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        c.input.pick = i;
        setState(() => _sentFor = me.augPicks);
      },
      child: Container(
        width: 128 * u,
        margin: EdgeInsets.symmetric(horizontal: 4 * u),
        padding: EdgeInsets.fromLTRB(7 * u, 6 * u, 7 * u, 7 * u),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: sig
                ? const [Color(0xF0402010), Color(0xF0140C08)]
                : def.relic
                    ? const [Color(0xF0102A36), Color(0xF00A1218)]
                    : const [Color(0xF0281A3A), Color(0xF0120C1A)],
          ),
          borderRadius: BorderRadius.circular(10 * u),
          border: Border.all(color: tierColor.withOpacity(0.9), width: sig || def.relic ? 2.2 : 1.4),
          boxShadow: [BoxShadow(color: tierColor.withOpacity(0.35), blurRadius: 10 * u)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            SizedBox(
              width: 26 * u,
              height: 26 * u,
              child: CustomPaint(painter: _IconPainter(Items.indexOf(def))),
            ),
            SizedBox(width: 6 * u),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(def.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10 * u, fontWeight: FontWeight.w900, color: Colors.white)),
                Text(tag,
                    style: TextStyle(fontSize: 8 * u, fontWeight: FontWeight.w800, color: tierColor)),
              ]),
            ),
          ]),
          SizedBox(height: 4 * u),
          Text(def.description,
              maxLines: 3,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 8.5 * u, height: 1.15, color: const Color(0xFFD8D0E6))),
          SizedBox(height: 4 * u),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < def.maxLevel; k++)
              Container(
                width: 14 * u,
                height: 3.5 * u,
                margin: EdgeInsets.symmetric(horizontal: 1.5 * u),
                decoration: BoxDecoration(
                  color: k < lvl
                      ? const Color(0xFFFFD45C)
                      : (k == lvl ? tierColor : const Color(0x33FFFFFF)),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  final int item;
  _IconPainter(this.item);
  @override
  void paint(Canvas canvas, Size size) => ItemIcons.paint(canvas, Offset.zero & size, item);
  @override
  bool shouldRepaint(covariant _IconPainter old) => old.item != item;
}
