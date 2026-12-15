import 'package:flutter/material.dart';
import 'package:game_core/data.dart';

import '../game/match_controller.dart';
import 'match_stats.dart';
import 'theme.dart';

/// Free training setup: choose the dummies (1 to 4 heroes) and whether
/// cooldowns are off. Returns (dummies, noCooldowns) or null.
Future<(List<int>, bool)?> showTrainingSetup(BuildContext context) {
  return showDialog<(List<int>, bool)>(
    context: context,
    barrierColor: const Color(0xB3020306),
    builder: (ctx) => const _TrainingSetup(),
  );
}

class _TrainingSetup extends StatefulWidget {
  const _TrainingSetup();

  @override
  State<_TrainingSetup> createState() => _TrainingSetupState();
}

class _TrainingSetupState extends State<_TrainingSetup> {
  final List<int> _picked = [1, 3, 4];
  bool _noCd = false;

  @override
  Widget build(BuildContext context) {
    final u = (MediaQuery.sizeOf(context).height / 400).clamp(0.8, 1.3).toDouble();
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: 430 * u,
          padding: EdgeInsets.all(14 * u),
          decoration: BoxDecoration(
            color: const Color(0xF20C1220),
            borderRadius: BorderRadius.circular(6 * u),
            border: Border.all(color: MagicColors.line),
            boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 24)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('ENTRAÎNEMENT LIBRE', style: titleStyle(18 * u, color: MagicColors.goldLight, spacing: 3)),
            SizedBox(height: 4 * u),
            Text('Des mannequins immobiles et increvables, sans zone. Teste tes combos et mesure tes dégâts.',
                style: uiStyle(11 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
            SizedBox(height: 10 * u),
            Text('MANNEQUINS (1 À 4)', style: capsStyle(9 * u, spacing: 1.6)),
            SizedBox(height: 6 * u),
            Wrap(spacing: 6 * u, runSpacing: 6 * u, children: [
              for (var h = 0; h < Heroes.all.length; h++)
                GestureDetector(
                  onTap: () => setState(() {
                    if (_picked.contains(h)) {
                      if (_picked.length > 1) _picked.remove(h);
                    } else if (_picked.length < 4) {
                      _picked.add(h);
                    }
                  }),
                  child: Opacity(
                    opacity: _picked.contains(h) ? 1 : 0.45,
                    child: Column(children: [
                      portraitIcon(h, 40 * u, _picked.contains(h) ? MagicColors.gold : const Color(0x66FFFFFF)),
                      SizedBox(height: 2 * u),
                      Text(Heroes.all[h].name, style: uiStyle(9.5 * u, weight: FontWeight.w700)),
                    ]),
                  ),
                ),
            ]),
            SizedBox(height: 8 * u),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('SANS DÉLAIS', style: capsStyle(9 * u, spacing: 1.4)),
                  Text('Aucun délai de récupération, mana infini, ultime toujours prêt.',
                      style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
                ]),
              ),
              Switch(value: _noCd, activeColor: MagicColors.gold, onChanged: (v) => setState(() => _noCd = v)),
            ]),
            SizedBox(height: 10 * u),
            Row(children: [
              Expanded(
                child: MagicButton(
                    label: 'ANNULER', secondary: true, height: 38 * u, onTap: () => Navigator.pop(context)),
              ),
              SizedBox(width: 10 * u),
              Expanded(
                child: MagicButton(
                    label: 'LANCER', height: 38 * u, onTap: () => Navigator.pop(context, (List.of(_picked), _noCd))),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// In-match training panel: DPS over 5 s, no-cooldown toggle, dummies
/// back in front of the player.
class TrainingPanel extends StatefulWidget {
  final MatchController controller;
  const TrainingPanel({super.key, required this.controller});

  @override
  State<TrainingPanel> createState() => _TrainingPanelState();
}

class _TrainingPanelState extends State<TrainingPanel> {
  MatchController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final u = (MediaQuery.sizeOf(context).height / 400).clamp(0.75, 1.3).toDouble();
    return Container(
      width: 150 * u,
      padding: EdgeInsets.fromLTRB(9 * u, 6 * u, 9 * u, 7 * u),
      decoration: BoxDecoration(
        color: const Color(0xD80B1118),
        borderRadius: BorderRadius.circular(6 * u),
        border: Border.all(color: const Color(0x66C9A24A)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('ENTRAÎNEMENT LIBRE', style: capsStyle(8 * u, color: MagicColors.gold, spacing: 1.4)),
        SizedBox(height: 2 * u),
        ListenableBuilder(
          listenable: c.frame,
          builder: (_, __) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${c.dps.round()}', style: titleStyle(20 * u, color: Colors.white, spacing: 1)),
            SizedBox(width: 4 * u),
            Padding(
              padding: EdgeInsets.only(bottom: 3 * u),
              child: Text('DPS (5 s)', style: capsStyle(8 * u, spacing: 1.2)),
            ),
          ]),
        ),
        SizedBox(height: 4 * u),
        GestureDetector(
          onTap: () => setState(() => c.noCooldowns = !c.noCooldowns),
          child: Row(children: [
            Icon(c.noCooldowns ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                size: 15 * u, color: MagicColors.gold),
            SizedBox(width: 4 * u),
            Text('Sans délais', style: uiStyle(10.5 * u, weight: FontWeight.w700)),
          ]),
        ),
        SizedBox(height: 4 * u),
        GestureDetector(
          onTap: c.placeDummies,
          child: Row(children: [
            Icon(Icons.replay_rounded, size: 15 * u, color: MagicColors.gold),
            SizedBox(width: 4 * u),
            Text('Replacer les mannequins', style: uiStyle(10.5 * u, weight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}
