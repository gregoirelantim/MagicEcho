import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'glyphs.dart';
import 'home_screen.dart' show SpellIcon;
import 'play_pages.dart' show HeroCardArt, modeBlurb;
import 'shop.dart' show BuildEditor;
import 'splash.dart';
import 'theme.dart';
import 'widgets.dart';

/// Champion select: your team only, owned heroes, pick then lock.
class DraftScreen extends StatefulWidget {
  const DraftScreen({super.key});

  @override
  State<DraftScreen> createState() => _DraftScreenState();
}

class _DraftScreenState extends State<DraftScreen> with SingleTickerProviderStateMixin {
  final _svc = OnlineService.I;
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  int _preview = -1;

  /// Longest timer value seen (for the countdown ring).
  int _maxTime = 1;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  void _pick(DraftInfo d, int hero) {
    final me = d.me;
    if (me == null || me.locked) return;
    Sound.I.play(Sfx.uiSelect);
    setState(() => _preview = hero);
    final takenBy = d.team.where((s) => !s.me && s.hero == hero).firstOrNull;
    if (!d.owned.contains(hero) || takenBy != null) return;
    Settings.hero = hero;
    Settings.save();
    _svc.pick(hero);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final u = (size.height / 400).clamp(0.8, 1.3).toDouble();
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: MagicColors.bgDeep,
        body: ValueListenableBuilder<DraftInfo?>(
          valueListenable: _svc.draft,
          builder: (context, d, _) {
            if (d == null) {
              return const Center(
                  child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2, color: MagicColors.gold)));
            }
            _maxTime = math.max(_maxTime, d.time);
            final me = d.me;
            final shown = _preview >= 0 ? _preview : (me != null && me.hero >= 0 ? me.hero : Settings.hero);
            final h = Heroes.byIndex(shown);
            return Stack(children: [
              Positioned.fill(
                  child: MagicBackdrop(time: _time, tint: Color(h.glowColor), focus: const Alignment(0, -0.1))),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16 * u, 8 * u, 16 * u, 12 * u),
                  child: Column(children: [
                    _header(u, d),
                    SizedBox(height: 6 * u),
                    Expanded(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SizedBox(width: (size.width * 0.22).clamp(170.0, 260.0), child: _team(u, d)),
                        Expanded(child: _center(u, d, shown)),
                        SizedBox(width: (size.width * 0.29).clamp(230.0, 340.0), child: _grid(u, d, shown)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _header(double u, DraftInfo d) {
    final urgent = d.time <= 5;
    final c = urgent ? MagicColors.danger : MagicColors.gold;
    return Row(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        GoldText('CHOISIS TON HÉROS', style: titleStyle(19 * u, spacing: 4 * u)),
        SizedBox(height: 3 * u),
        Text('${d.ranked ? 'CLASSÉE' : 'NORMALE'} · ${d.mode.label.toUpperCase()} · ${modeBlurb(d.mode).toUpperCase()}',
            style: capsStyle(8.5 * u, color: d.ranked ? MagicColors.goldLight : MagicColors.teal, spacing: 1.8)),
      ]),
      const Spacer(),
      SizedBox(
        width: 54 * u,
        height: 54 * u,
        child: CustomPaint(
          painter: FnPainter((cv, r) {
            final ctr = r.center;
            final rad = r.width / 2 - 3;
            cv.drawCircle(ctr, rad, Paint()..color = const Color(0xE6070A12));
            final p = Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5
              ..strokeCap = StrokeCap.round;
            cv.drawCircle(ctr, rad, p..color = c.withOpacity(0.18));
            cv.drawArc(Rect.fromCircle(center: ctr, radius: rad), -math.pi / 2,
                math.pi * 2 * (d.time / _maxTime).clamp(0.0, 1.0), false, p..color = c);
            cv.drawCircle(
                ctr,
                rad + 3,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 0.8
                  ..color = c.withOpacity(0.35));
          }),
          child: Center(
            child: Text('${math.max(0, d.time)}',
                style: titleStyle(20 * u, color: urgent ? const Color(0xFFFFA696) : Colors.white, spacing: 0)),
          ),
        ),
      ),
    ]);
  }

  Widget _team(double u, DraftInfo d) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('TON ÉQUIPE', size: 9.5 * u),
      SizedBox(height: 8 * u),
      for (final s in d.team)
        Padding(
          padding: EdgeInsets.only(bottom: 7 * u),
          child: SizedBox(
            height: 58 * u,
            child: CustomPaint(
              foregroundPainter: FiligreePainter(
                  color: s.locked ? MagicColors.goldLight : MagicColors.gold,
                  corners: s.me,
                  opacity: s.locked || s.me ? 1.4 : 0.7),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      s.hero >= 0
                          ? Color.lerp(Color(Heroes.byIndex(s.hero).secondaryColor), const Color(0xFF0A0E18), 0.5)!
                          : const Color(0xFF0E1422),
                      const Color(0xF0090D17),
                    ]),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      width: 62 * u,
                      child: s.hero >= 0
                          ? HeroCardArt(hero: s.hero, focusY: 0.45)
                          : Center(child: GlyphIcon(Glyph.heroes, size: 22 * u, color: MagicColors.textFaint)),
                    ),
                    SizedBox(width: 8 * u),
                    Expanded(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.user,
                                overflow: TextOverflow.ellipsis,
                                style: uiStyle(13.5 * u,
                                    weight: FontWeight.w700, color: s.me ? MagicColors.goldLight : Colors.white)),
                            SizedBox(height: 1 * u),
                            Text(
                              s.hero < 0 ? 'CHOISIT…' : Heroes.byIndex(s.hero).name.toUpperCase(),
                              style: capsStyle(9 * u,
                                  color: s.hero < 0 ? MagicColors.textDim : Color(Heroes.byIndex(s.hero).glowColor),
                                  spacing: 1.6),
                            ),
                          ]),
                    ),
                    Padding(
                      padding: EdgeInsets.only(right: 9 * u),
                      child: Center(
                          child: s.locked
                              ? GlyphIcon(Glyph.lock, size: 15 * u, color: MagicColors.goldLight)
                              : SizedBox(
                                  width: 12 * u,
                                  height: 12 * u,
                                  child:
                                      const CircularProgressIndicator(strokeWidth: 1.5, color: MagicColors.textDim))),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      const Spacer(),
      Row(children: [
        GlyphIcon(Glyph.dummy, size: 13 * u, color: MagicColors.textDim),
        SizedBox(width: 5 * u),
        Expanded(
          child: Text('Les places libres seront prises par des bots.',
              style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ),
      ]),
    ]);
  }

  Widget _center(double u, DraftInfo d, int shown) {
    final h = Heroes.byIndex(shown);
    final me = d.me;
    final owned = d.owned.contains(shown);
    final takenBy = d.team.where((s) => !s.me && s.hero == shown).firstOrNull;
    final locked = me?.locked ?? false;
    final canLock = !locked && me != null && me.hero == shown && owned && takenBy == null;
    return Column(children: [
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: HeroSplash(
            key: ValueKey(shown),
            hero: shown,
            time: _time,
            locked: !owned,
            center: const Offset(0.5, 0.5),
            radius: 0.44,
          ),
        ),
      ),
      GoldText(h.name.toUpperCase(),
          style: titleStyle(26 * u, spacing: 6 * u)
              .copyWith(shadows: [Shadow(color: Color(h.glowColor).withOpacity(0.5), blurRadius: 18)]),
          colors: const [Color(0xFFFFFBEF), Color(0xFFF1DFAF), Color(0xFFC9A35E)]),
      Text('${h.title} · ${h.role}'.toUpperCase(), style: capsStyle(9 * u, color: Color(h.accentColor), spacing: 2.6)),
      SizedBox(height: 6 * u),
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (final slot in const [0, 1, 2, 5, 3])
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 2.5 * u),
            child: Tooltip(
                message: h.spells[slot].name,
                child: SpellIcon(spell: h.spells[slot].index, size: 24 * u, ultimate: slot == 3)),
          ),
      ]),
      SizedBox(height: 6 * u),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _buildSheet(shown, u),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12 * u, vertical: 5 * u),
          decoration: BoxDecoration(
            color: const Color(0x33000000),
            borderRadius: BorderRadius.circular(20 * u),
            border: Border.all(color: MagicColors.gold.withOpacity(0.7)),
          ),
          child: Text(Settings.autoBuy ? 'BUILD · ACHAT AUTO' : 'BUILD',
              style: capsStyle(9 * u, color: MagicColors.goldLight, spacing: 1.5)),
        ),
      ),
      SizedBox(height: 6 * u),
      SizedBox(
        width: 240 * u,
        child: locked
            ? Container(
                height: 42 * u,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0x00D7B26A), Color(0x40D7B26A), Color(0x00D7B26A)]),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  GlyphIcon(Glyph.lock, size: 15 * u, color: MagicColors.goldLight),
                  SizedBox(width: 6 * u),
                  Text('VERROUILLÉ · EN ATTENTE', style: capsStyle(11 * u, color: MagicColors.goldLight, spacing: 2)),
                ]),
              )
            : !owned
                ? MagicButton(
                    label: 'NON POSSÉDÉ',
                    glyph: Glyph.lock,
                    enabled: false,
                    trailing: GoldAmount(HeroShop.price(shown), size: 12 * u, color: MagicColors.textFaint),
                    height: 42 * u,
                    onTap: () {},
                  )
                : takenBy != null
                    ? MagicButton(
                        label: 'PRIS PAR ${takenBy.user.toUpperCase()}', enabled: false, height: 42 * u, onTap: () {})
                    : MagicButton(
                        label: canLock ? 'VERROUILLER' : 'CHOISIR',
                        glyph: canLock ? Glyph.lock : Glyph.check,
                        height: 42 * u,
                        sound: canLock ? Sfx.uiLock : null,
                        onTap: () => canLock ? _svc.lock() : _pick(d, shown),
                      ),
      ),
    ]);
  }

  /// Build editor for [hero] in a bottom sheet (set it up before the match).
  void _buildSheet(int hero, double u) {
    Sound.I.play(Sfx.uiSelect);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xF20E141E),
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16 * u))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16 * u, 12 * u, 16 * u, 12 * u),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('BUILD · ${Heroes.byIndex(hero).name.toUpperCase()}',
                  style: capsStyle(10 * u, color: MagicColors.goldLight, spacing: 2)),
              SizedBox(height: 8 * u),
              BuildEditor(hero: hero, u: u),
            ]),
          ),
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  Widget _grid(double u, DraftInfo d, int shown) {
    final me = d.me;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('TES HÉROS', size: 9.5 * u),
      SizedBox(height: 8 * u),
      Expanded(
        child: GridView.count(
          crossAxisCount: 4,
          mainAxisSpacing: 6 * u,
          crossAxisSpacing: 6 * u,
          childAspectRatio: 0.72,
          children: [
            for (var i = 0; i < Heroes.all.length; i++) _heroCell(u, d, i, selected: i == shown, mine: me?.hero == i),
          ],
        ),
      ),
    ]);
  }

  Widget _heroCell(double u, DraftInfo d, int i, {required bool selected, required bool mine}) {
    final owned = d.owned.contains(i);
    final taken = d.team.any((s) => !s.me && s.hero == i);
    final h = Heroes.byIndex(i);
    final dim = !owned || taken;
    return Pressable(
      onTap: () => _pick(d, i),
      sound: null,
      scale: 0.95,
      child: CustomPaint(
        foregroundPainter: FiligreePainter(
            color: selected ? MagicColors.goldLight : MagicColors.gold,
            corners: selected,
            opacity: selected ? 1.6 : 0.6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Stack(fit: StackFit.expand, children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    dim ? const Color(0xFF151922) : Color.lerp(Color(h.secondaryColor), const Color(0xFF0A0E18), 0.35)!,
                    const Color(0xFF080B12),
                  ],
                ),
              ),
            ),
            Positioned(
                left: 0, right: 0, top: 0, bottom: 16 * u, child: HeroCardArt(hero: i, locked: dim, focusY: 0.45)),
            if (mine) ColoredBox(color: MagicColors.gold.withOpacity(0.10)),
            Positioned(
              left: 2,
              right: 2,
              bottom: 4 * u,
              child: Text(h.name.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: capsStyle(8.5 * u, color: dim ? MagicColors.textFaint : MagicColors.text, spacing: 1.2)),
            ),
            if (!owned)
              Positioned(
                top: 4 * u,
                right: 4 * u,
                child: GlyphIcon(Glyph.lock, size: 12 * u, color: MagicColors.goldLight),
              ),
            if (taken)
              Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 5 * u, vertical: 1.5 * u),
                  color: const Color(0xCC3A1414),
                  child: Text('PRIS', style: capsStyle(8 * u, color: const Color(0xFFFFA696), spacing: 1.6)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
