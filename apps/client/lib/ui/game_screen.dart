import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../game/magic_game.dart';
import '../game/match_controller.dart';
import 'augment_picker.dart';
import 'controls.dart';
import 'hud.dart';
import 'tutorial_overlay.dart';
import 'theme.dart';

/// In-game screen: Flame game + HUD + controls + overlays.
class GameScreen extends StatefulWidget {
  final MatchController controller;

  /// Called by "Rejouer" (null hides the button).
  final VoidCallback? onReplay;

  const GameScreen({super.key, required this.controller, this.onReplay});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final MagicGame game = MagicGame(widget.controller);
  bool _hideEnd = false;

  MatchController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.end.addListener(_onEnd);
  }

  void _onEnd() {
    final e = c.end.value;
    if (e == null || _recorded) return;
    _recorded = true;
    Settings.recordMatch(placement: e.placement, kills: e.kills, damage: e.damage, won: e.won);
  }

  bool _recorded = false;

  @override
  void dispose() {
    c.end.removeListener(_onEnd);
    c.dispose();
    super.dispose();
  }

  void _quit() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GameWidget(game: game),
          HudOverlay(controller: c),
          ControlsOverlay(controller: c),
          AugmentPicker(controller: c),
          // kill feed
          Positioned(
            left: 14,
            top: 50 * (MediaQuery.of(context).size.height / 400).clamp(0.75, 1.5),
            child: IgnorePointer(
              child: ValueListenableBuilder<List<FeedItem>>(
                valueListenable: c.feed,
                builder: (_, items, __) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final f in items)
                      Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xA00B1118),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(f.text,
                            style: TextStyle(
                                color: Color(f.color), fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // banner
          Positioned(
            left: 0,
            right: 0,
            top: MediaQuery.of(context).size.height * 0.22,
            child: IgnorePointer(
              child: ValueListenableBuilder<String?>(
                valueListenable: c.banner,
                builder: (_, text, __) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: text == null
                      ? const SizedBox.shrink()
                      : Text(
                          text,
                          key: ValueKey(text),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: text.length <= 2 ? 64 : 26,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 1.5,
                            shadows: const [
                              Shadow(color: Color(0xFFB24BFF), blurRadius: 18),
                              Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 2)),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
          // pause / quit
          Positioned(
            left: MediaQuery.of(context).size.width / 2 - 140,
            top: 8,
            child: _RoundIcon(
              icon: Icons.close_rounded,
              onTap: () => _confirmQuit(context),
            ),
          ),
          if (c.tutorial != null) TutorialOverlay(controller: c, onExit: _quit),
          // end of match
          ValueListenableBuilder<MatchEndMsg?>(
            valueListenable: c.end,
            builder: (_, end, __) {
              if (end == null || _hideEnd) return const SizedBox.shrink();
              return _EndOverlay(
                end: end,
                mode: c.mode,
                onMenu: _quit,
                onReplay: widget.onReplay,
                onWatch: c.session.ended ? null : () => setState(() => _hideEnd = true),
              );
            },
          ),
          ValueListenableBuilder<bool>(
            valueListenable: c.disconnected,
            builder: (_, off, __) => off
                ? Container(
                    color: const Color(0xC0000000),
                    alignment: Alignment.center,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Connexion au serveur perdue',
                          style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 16),
                      MagicButton(label: 'MENU', onTap: _quit),
                    ]),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmQuit(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16112A),
        title: const Text('Quitter la partie ?', style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Continuer')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitter')),
        ],
      ),
    );
    if (ok == true && mounted) _quit();
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIcon({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: const Color(0x990B1118),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x55FFFFFF)),
        ),
        child: Icon(icon, color: Colors.white70, size: 20),
      ),
    );
  }
}

class _EndOverlay extends StatefulWidget {
  final MatchEndMsg end;
  final GameMode mode;
  final VoidCallback onMenu;
  final VoidCallback? onReplay;
  final VoidCallback? onWatch;

  const _EndOverlay({
    required this.end,
    required this.mode,
    required this.onMenu,
    this.onReplay,
    this.onWatch,
  });

  @override
  State<_EndOverlay> createState() => _EndOverlayState();
}

class _EndOverlayState extends State<_EndOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  double _iv(double f, double t, [Curve c = Curves.easeOutCubic]) => c.transform(((_a.value - f) / (t - f)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final end = widget.end;
    final won = end.won;
    final accent = won ? MagicColors.gold : const Color(0xFFB56A8A);
    final u = (MediaQuery.sizeOf(context).height / 400).clamp(0.8, 1.3).toDouble();
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) => Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 1.1,
            colors: [
              Color.lerp(accent, const Color(0xFF05070C), 0.72)!.withOpacity(0.9 * _iv(0, 0.3)),
              const Color(0xF205070C).withOpacity(0.95 * _iv(0, 0.3)),
            ],
          ),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: _iv(0.05, 0.3),
              child: Text(won ? (widget.mode == GameMode.solo ? 'DERNIER MAGE DEBOUT' : 'VOTRE ÉQUIPE TRIOMPHE') : 'TU AS ÉTÉ ÉLIMINÉ',
                  style: capsStyle(10 * u, color: MagicColors.textDim, spacing: 4 * u)),
            ),
            SizedBox(height: 6 * u),
            Transform.scale(
              scale: 1.2 - 0.2 * _iv(0, 0.35, Curves.easeOutBack),
              child: Opacity(
                opacity: _iv(0, 0.25),
                child: GoldText(
                  won ? 'VICTOIRE' : 'ÉLIMINÉ',
                  style: titleStyle(44 * u, spacing: 10 * u).copyWith(shadows: [Shadow(color: accent.withOpacity(0.6), blurRadius: 28)]),
                  colors: won
                      ? const [Color(0xFFFFFBEA), Color(0xFFF0D088), Color(0xFFB08236)]
                      : const [Color(0xFFFFE6EE), Color(0xFFE0A0B8), Color(0xFF8A4A66)],
                ),
              ),
            ),
            SizedBox(height: 6 * u),
            Opacity(opacity: _iv(0.15, 0.4), child: GoldDivider(width: 200 * u, color: accent)),
            SizedBox(height: 18 * u),
            Opacity(
              opacity: _iv(0.25, 0.55),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _Stat(u: u, label: 'CLASSEMENT', value: '#${end.placement}', sub: 'sur ${end.teams}', accent: accent),
                _Stat(u: u, label: 'ÉLIMINATIONS', value: '${end.kills}', accent: accent),
                _Stat(u: u, label: 'DÉGÂTS', value: '${end.damage.round()}', accent: accent),
              ]),
            ),
            SizedBox(height: 22 * u),
            Opacity(
              opacity: _iv(0.45, 0.8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.onWatch != null) ...[
                  MagicButton(label: 'OBSERVER', onTap: widget.onWatch!, secondary: true, height: 42 * u),
                  SizedBox(width: 12 * u),
                ],
                MagicButton(label: 'MENU', onTap: widget.onMenu, secondary: true, height: 42 * u),
                if (widget.onReplay != null) ...[
                  SizedBox(width: 12 * u),
                  MagicButton(label: 'REJOUER', onTap: widget.onReplay!, height: 42 * u),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final double u;
  final String label;
  final String value;
  final String? sub;
  final Color accent;
  const _Stat({required this.u, required this.label, required this.value, required this.accent, this.sub});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130 * u,
      margin: EdgeInsets.symmetric(horizontal: 6 * u),
      child: CustomPaint(
        foregroundPainter: FiligreePainter(color: accent, corners: true, opacity: 0.9),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12 * u),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(accent, const Color(0xFF0C1220), 0.85)!, const Color(0xE6080B14)],
            ),
          ),
          child: Column(children: [
            Text(value, style: titleStyle(24 * u, color: Colors.white, spacing: 1)),
            if (sub != null) Text(sub!, style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
            SizedBox(height: 3 * u),
            Text(label, style: capsStyle(8.5 * u, spacing: 1.8)),
          ]),
        ),
      ),
    );
  }
}
