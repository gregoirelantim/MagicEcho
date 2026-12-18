import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../game/game_view.dart';
import '../game/match_controller.dart';
import '../game/portrait_cache.dart';
import 'controls.dart';
import 'hud.dart';
import 'moba_scoreboard.dart';
import 'match_stats.dart';
import 'shop.dart';
import 'tutorial_overlay.dart';
import 'theme.dart';
import 'training.dart';

/// In-game screen: game view + HUD + controls + overlays.
class GameScreen extends StatefulWidget {
  final MatchController controller;

  /// Called by "Rejouer" (null hides the button).
  final VoidCallback? onReplay;

  const GameScreen({super.key, required this.controller, this.onReplay});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  bool _hideEnd = false;

  MatchController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.end.addListener(_onEnd);
    c.endOverlay = c.end.value != null;
    if (c.tutorial == null && !c.training && c.autopilot == null && !Settings.playedOnce) {
      Settings.playedOnce = true;
      Settings.save();
    }
  }

  void _onEnd() {
    final e = c.end.value;
    final cover = e != null && !_hideEnd;
    if (cover != c.endOverlay) {
      c.endOverlay = cover;
      // rebuild the feed / banner layers (hidden under the end screen)
      if (mounted) setState(() {});
    }
    if (e == null || _recorded) return;
    _recorded = true;
    Settings.recordMatch(placement: e.placement, kills: e.kills, damage: e.damage, won: e.won);
    if (c.tutorial == null) {
      MatchStats.last = MatchStats(
          hero: c.session.entry(c.myId)?.hero ?? 0,
          kills: e.kills,
          damage: e.damage,
          bySpell: Map.of(c.dealtBySpell));
    }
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
          GameView(controller: c),
          // The HUD and the controls repaint every frame: their own layers,
          // so the widgets above (feed, banners, shop) are not re-recorded
          // and re-rasterised with them each frame.
          RepaintBoundary(child: HudOverlay(controller: c)),
          RepaintBoundary(child: ControlsOverlay(controller: c)),
          // kill feed: the 2 latest lines, at 60 % (the fight stays readable)
          Positioned(
            left: 14,
            top: (c.training ? 150 : 50) * (MediaQuery.of(context).size.height / 400).clamp(0.75, 1.5),
            child: IgnorePointer(
              child: ValueListenableBuilder<List<FeedItem>>(
                valueListenable: c.feed,
                builder: (_, items, __) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!c.endOverlay)
                      for (final f in items.length > 2 ? items.sublist(items.length - 2) : items)
                        Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: EdgeInsets.fromLTRB(f.heroA >= 0 ? 4 : 10, 3, f.heroB >= 0 ? 4 : 10, 3),
                          decoration: BoxDecoration(
                            color: const Color(0x600B1118),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (f.heroA >= 0) ...[_FeedPortrait(f.heroA, f.ringA), const SizedBox(width: 6)],
                            Text(f.text,
                                style: TextStyle(
                                    color: Color(f.color).withOpacity(0.6), fontSize: 12, fontWeight: FontWeight.w700)),
                            if (f.heroB >= 0) ...[const SizedBox(width: 6), _FeedPortrait(f.heroB, f.ringB)],
                          ]),
                        ),
                  ],
                ),
              ),
            ),
          ),
          // kill announcement (first blood, multi-kills, streaks)
          Positioned(
            left: 0,
            right: 0,
            top: MediaQuery.of(context).size.height * 0.1,
            child: IgnorePointer(
              child: ValueListenableBuilder<KillAnnounce?>(
                valueListenable: c.announce,
                builder: (_, a, __) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (w, anim) => ScaleTransition(
                    scale: Tween(begin: 1.35, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
                    child: FadeTransition(opacity: anim, child: w),
                  ),
                  child: a == null || c.endOverlay
                      ? const SizedBox.shrink()
                      : _Baked(key: ValueKey(a), child: _AnnounceView(a)),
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
                  child: text == null || c.endOverlay
                      ? const SizedBox.shrink()
                      : _Baked(
                          key: ValueKey(text),
                          child: Text(
                            text,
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
          if (c.training)
            Positioned(
              left: 12,
              top: 50 * (MediaQuery.of(context).size.height / 400).clamp(0.75, 1.5) + 4,
              child: TrainingPanel(controller: c),
            ),
          // shop: quick buy, gold, full shop
          RepaintBoundary(child: ShopHud(controller: c)),
          if (c.mode == GameMode.moba) MobaScoreboard(controller: c),
          // end of match
          ValueListenableBuilder<MatchEndMsg?>(
            valueListenable: c.end,
            builder: (_, end, __) {
              if (end == null || _hideEnd) return const SizedBox.shrink();
              return _EndOverlay(
                end: end,
                mode: c.mode,
                controller: c,
                onMenu: _quit,
                onReplay: widget.onReplay,
                onWatch: c.session.ended
                    ? null
                    : () => setState(() {
                          _hideEnd = true;
                          c.endOverlay = false;
                        }),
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

/// Rasterises [child] once into an image and shows that image afterwards.
/// For the banners over the match: their blurred text shadows would be
/// blurred again on the GPU every frame while they are on screen (the
/// renderer keeps no raster cache). [pad]: room for the shadows around the
/// child (the child stays where it would be without this widget).
class _Baked extends StatefulWidget {
  final Widget child;
  static const double pad = 36;
  const _Baked({super.key, required this.child});

  @override
  State<_Baked> createState() => _BakedState();
}

class _BakedState extends State<_Baked> {
  final SnapshotController _snapshot = SnapshotController(allowSnapshotting: true);

  @override
  void dispose() {
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: const Offset(0, -_Baked.pad),
        child: SnapshotWidget(
          controller: _snapshot,
          mode: SnapshotMode.permissive,
          child: Padding(padding: const EdgeInsets.all(_Baked.pad), child: widget.child),
        ),
      );
}

/// Centre kill announcement: killer ⚔ victim portraits, title, details.
class _AnnounceView extends StatelessWidget {
  final KillAnnounce a;
  const _AnnounceView(this.a);

  @override
  Widget build(BuildContext context) {
    final col = Color(a.color);
    final big = a.rank >= 2;
    final portrait = big ? 34.0 : 24.0;
    Widget face(int hero) => hero < 0
        ? const SizedBox.shrink()
        : SizedBox(width: portrait, height: portrait, child: CustomPaint(painter: _PortraitPainter(hero, col)));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (a.objective)
        face(a.killerHero)
      else
      Row(mainAxisSize: MainAxisSize.min, children: [
        face(a.killerHero),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Icon(Icons.close_rounded, size: big ? 22 : 16, color: col),
        ),
        face(a.victimHero),
      ]),
      const SizedBox(height: 4),
      Text(
        a.title,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: big ? 30 : 18,
          fontWeight: FontWeight.w900,
          color: col,
          letterSpacing: 2,
          shadows: const [
            Shadow(color: Colors.black, blurRadius: 6, offset: Offset(0, 2)),
            Shadow(color: Color(0x99000000), blurRadius: 16),
          ],
        ),
      ),
      if (a.sub.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            a.sub,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: big ? 13 : 11.5,
              fontWeight: FontWeight.w700,
              color: Colors.white.withOpacity(0.92),
              shadows: const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 1))],
            ),
          ),
        ),
    ]);
  }
}

/// Small hero medallion of the kill feed.
class _FeedPortrait extends StatelessWidget {
  final int hero;
  final int ring;
  const _FeedPortrait(this.hero, this.ring);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 20,
        height: 20,
        // faded in the painter: an Opacity widget is an offscreen layer per
        // portrait, rasterised again every frame
        child: CustomPaint(painter: _PortraitPainter(hero, Color(ring), alpha: 0.6)),
      );
}

class _PortraitPainter extends CustomPainter {
  final int hero;
  final Color ring;
  final double alpha;
  _PortraitPainter(this.hero, this.ring, {this.alpha = 1});

  @override
  void paint(Canvas canvas, Size size) => PortraitCache.medallion(
      canvas, size.center(Offset.zero), size.shortestSide / 2 - 1.5, hero, ring,
      ringWidth: 1.5, alpha: alpha);

  @override
  bool shouldRepaint(covariant _PortraitPainter old) => old.hero != hero || old.ring != ring || old.alpha != alpha;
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
  final MatchController controller;
  final VoidCallback onMenu;
  final VoidCallback? onReplay;
  final VoidCallback? onWatch;

  const _EndOverlay({
    required this.end,
    required this.mode,
    required this.controller,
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
        padding: EdgeInsets.symmetric(vertical: 8 * u),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: _iv(0.05, 0.3),
              child: Text(won ? (widget.mode == GameMode.solo ? 'DERNIER MAGE DEBOUT' : 'VOTRE ÉQUIPE TRIOMPHE') : (widget.mode.isMoba ? 'VOTRE NEXUS EST TOMBÉ' : 'TU AS ÉTÉ ÉLIMINÉ'),
                  style: capsStyle(10 * u, color: MagicColors.textDim, spacing: 4 * u)),
            ),
            SizedBox(height: 4 * u),
            Transform.scale(
              scale: 1.2 - 0.2 * _iv(0, 0.35, Curves.easeOutBack),
              child: Opacity(
                opacity: _iv(0, 0.25),
                child: GoldText(
                  won ? 'VICTOIRE' : 'ÉLIMINÉ',
                  style: titleStyle(38 * u, spacing: 9 * u).copyWith(shadows: [Shadow(color: accent.withOpacity(0.6), blurRadius: 28)]),
                  colors: won
                      ? const [Color(0xFFFFFBEA), Color(0xFFF0D088), Color(0xFFB08236)]
                      : const [Color(0xFFFFE6EE), Color(0xFFE0A0B8), Color(0xFF8A4A66)],
                ),
              ),
            ),
            SizedBox(height: 4 * u),
            Opacity(opacity: _iv(0.15, 0.4), child: GoldDivider(width: 200 * u, color: accent)),
            SizedBox(height: 12 * u),
            Opacity(
              opacity: _iv(0.25, 0.55),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _Stat(u: u, label: 'CLASSEMENT', value: '#${end.placement}', sub: 'sur ${end.teams}', accent: accent),
                _Stat(u: u, label: 'ÉLIMINATIONS', value: '${end.kills}', accent: accent),
                _Stat(u: u, label: 'DÉGÂTS', value: '${end.damage.round()}', accent: accent),
              ]),
            ),
            SizedBox(height: 10 * u),
            Opacity(
              opacity: _iv(0.35, 0.65),
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                statPanel(u, accent, SpellBreakdown(u: u, bySpell: widget.controller.dealtBySpell, accent: accent, max: 4)),
                if (!won && widget.controller.recap != null) ...[
                  SizedBox(width: 10 * u),
                  statPanel(u, const Color(0xFFB56A8A), DeathRecapView(u: u, recap: widget.controller.recap!)),
                ],
              ]),
            ),
            SizedBox(height: 14 * u),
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
