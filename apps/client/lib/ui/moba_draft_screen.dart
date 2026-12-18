import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import '../game/art/summoner_art.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'glyphs.dart';
import 'home_screen.dart' show SpellIcon;
import 'moba_ui.dart';
import 'play_pages.dart' show HeroCardArt;
import 'shop.dart' show BuildEditor;
import 'theme.dart';
import 'widgets.dart';

/// 5v5 champion select. Normal games: blind pick (everyone at once, the
/// enemies stay hidden). Ranked: ban phase, then the two teams pick in
/// turns (1-2-2-2-2-1), then a short preparation phase.
///
/// Layout: my team on the left with each player's position, the hero grid
/// with its class tabs in the centre, the enemy team on the right.
class MobaDraftScreen extends StatefulWidget {
  /// Fixed champion select state (tests, captures) instead of the server's.
  final ValueNotifier<DraftInfo?>? source;
  const MobaDraftScreen({super.key, this.source});

  @override
  State<MobaDraftScreen> createState() => _MobaDraftScreenState();
}

class _MobaDraftScreenState extends State<MobaDraftScreen> with SingleTickerProviderStateMixin {
  final _svc = OnlineService.I;
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);

  /// Hero shown in the detail bar (-1: mine).
  int _preview = -1;

  /// Class tab: 0 all, then [HeroClass.values].
  int _tab = 0;
  String _phaseKey = '';

  /// The saved summoner spell was sent for this select.
  bool _spellSent = false;

  /// Sends the saved second summoner spell once (the server starts from
  /// the position's default).
  void _syncSpell(DraftInfo d) {
    final me = d.me;
    if (_spellSent || me == null || widget.source != null) return;
    _spellSent = true;
    final want = Spells.summoners.where((s) => s.id == Settings.summoner && s != Spells.smite).firstOrNull;
    if (want == null || want.index == me.spell || me.position == MobaPosition.jungle.index) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _svc.summoner(want.index));
  }

  Widget _spellChip(double u, DraftInfo d) {
    final me = d.me;
    if (me == null) return const SizedBox.shrink();
    _syncSpell(d);
    final spell = me.spell >= 0 ? me.spell : MobaConfig.defaultSummoner(me.position).index;
    Widget icon(int s) => Padding(
          padding: EdgeInsets.symmetric(horizontal: 1.5 * u),
          child: Tooltip(
            message: Spells.byIndex(s).name,
            child: SizedBox(width: 24 * u, height: 24 * u, child: CustomPaint(painter: _SummonerPainter(s))),
          ),
        );
    return Pressable(
      onTap: () => _spellSheet(u, me),
      sound: Sfx.uiSelect,
      child: Container(
        padding: EdgeInsets.all(3 * u),
        decoration: BoxDecoration(
          color: const Color(0x33000000),
          borderRadius: BorderRadius.circular(20 * u),
          border: Border.all(color: MagicColors.gold.withOpacity(0.7)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [icon(Spells.flash.index), icon(spell)]),
      ),
    );
  }

  /// Second summoner spell picker (Flash is always there).
  void _spellSheet(double u, DraftSeatInfo me) {
    final jungle = me.position == MobaPosition.jungle.index;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xF20E141E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16 * u))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16 * u, 12 * u, 16 * u, 12 * u),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('SORTS D\'INVOCATEUR', style: capsStyle(10 * u, color: MagicColors.goldLight, spacing: 2)),
            SizedBox(height: 4 * u),
            Text(
                jungle
                    ? 'Saut éclair et Châtiment : le jungler garde toujours Châtiment.'
                    : 'Saut éclair est toujours équipé. Choisis le second sort.',
                style: uiStyle(11 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
            SizedBox(height: 8 * u),
            for (final s in [Spells.flash, if (jungle) Spells.smite else ...Spells.summoners.where((x) => x != Spells.smite)])
              Pressable(
                onTap: s == Spells.flash || jungle
                    ? null
                    : () {
                        Settings.summoner = s.id;
                        Settings.save();
                        _svc.summoner(s.index);
                        Navigator.of(ctx).pop();
                      },
                sound: Sfx.uiSelect,
                child: Container(
                  margin: EdgeInsets.only(bottom: 6 * u),
                  padding: EdgeInsets.all(6 * u),
                  decoration: BoxDecoration(
                    color: s.index == me.spell ? const Color(0x33D7B26A) : const Color(0x22000000),
                    borderRadius: BorderRadius.circular(6 * u),
                    border: Border.all(
                        color: s.index == me.spell ? MagicColors.gold : const Color(0x33D7B26A)),
                  ),
                  child: Row(children: [
                    SizedBox(width: 34 * u, height: 34 * u, child: CustomPaint(painter: _SummonerPainter(s.index))),
                    SizedBox(width: 10 * u),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${s.name.toUpperCase()}  ·  ${s.cooldown.round()} s',
                            style: capsStyle(9 * u, color: SummonerArt.accent(s.index), spacing: 1.2)),
                        SizedBox(height: 2 * u),
                        Text(s.description, style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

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

  bool _banning(DraftInfo d) {
    final me = d.me;
    return d.phase == 'ban' && me != null && me.banner && !me.banLocked;
  }

  void _tap(DraftInfo d, int hero) {
    final me = d.me;
    Sound.I.play(Sfx.uiSelect);
    setState(() => _preview = hero);
    if (me == null || d.phase == 'finalize') return;
    if (_banning(d)) {
      _svc.pick(hero);
      return;
    }
    if (d.phase == 'ban' && me.banner) return;
    if (me.locked || d.taken.contains(hero) || !d.owned.contains(hero)) return;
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
          valueListenable: widget.source ?? _svc.draft,
          builder: (context, d, _) {
            if (d == null) {
              return const Center(
                  child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2, color: MagicColors.gold)));
            }
            // A new phase or turn: back to my own choice.
            final key = '${d.phase}:${d.turnTeam}:${d.me?.acting}';
            if (key != _phaseKey) {
              _phaseKey = key;
              _preview = -1;
            }
            final me = d.me;
            final mine = _banning(d) ? (me?.ban ?? -1) : (me?.hero ?? -1);
            final shown = _preview >= 0 ? _preview : mine;
            final tint = shown >= 0
                ? Color(Heroes.byIndex(shown).glowColor)
                : (d.phase == 'ban' ? MagicColors.danger : MagicColors.gold);
            final side = (size.width * 0.19).clamp(132.0, 230.0);
            return Stack(children: [
              Positioned.fill(child: MagicBackdrop(time: _time, tint: tint, focus: const Alignment(0, -0.1))),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12 * u, 6 * u, 12 * u, 8 * u),
                  child: Column(children: [
                    _header(u, d),
                    SizedBox(height: 6 * u),
                    Expanded(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SizedBox(width: side, child: _teamColumn(u, d, d.team, ally: true)),
                        SizedBox(width: 10 * u),
                        Expanded(child: _center(u, d, shown)),
                        SizedBox(width: 10 * u),
                        SizedBox(width: side, child: _teamColumn(u, d, d.enemy, ally: false)),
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

  // ---------------------------------------------------------------- header

  (String, String) _titles(DraftInfo d) {
    final me = d.me;
    final queue = '${d.ranked ? 'CLASSÉE' : 'NORMALE'} · 5C5 · ${d.blind ? 'CHOIX SIMULTANÉ' : 'DRAFT'}';
    switch (d.phase) {
      case 'ban':
        return (
          'BANNISSEMENTS',
          _banning(d) ? 'CHOISIS UN HÉROS À INTERDIRE POUR LES DEUX ÉQUIPES' : 'LES DEUX ÉQUIPES BANNISSENT · $queue'
        );
      case 'finalize':
        return ('PRÉPARATION', 'VÉRIFIE TON BUILD · LA PARTIE COMMENCE');
      default:
        if (d.blind) return (me?.locked == true ? 'EN ATTENTE DES AUTRES' : 'CHOISIS TON HÉROS', queue);
        if (me?.acting == true) return ('À TOI DE CHOISIR', queue);
        if (d.turnTeam == d.side) return ('TON ÉQUIPE CHOISIT', queue);
        return ('L\'ÉQUIPE ADVERSE CHOISIT', queue);
    }
  }

  Widget _header(double u, DraftInfo d) {
    final (title, sub) = _titles(d);
    final urgent = d.time <= 5 && d.phase != 'finalize';
    final hot = d.me?.acting == true || _banning(d);
    final c = urgent ? MagicColors.danger : (hot ? MagicColors.goldLight : MagicColors.gold);
    final total = math.max(1, d.total);
    return SizedBox(
      height: 46 * u,
      child: Row(children: [
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: GoldText(title, style: titleStyle(17 * u, spacing: 3.2 * u))),
                SizedBox(height: 3 * u),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: capsStyle(8 * u, color: d.ranked ? MagicColors.goldLight : MagicColors.teal, spacing: 1.6)),
              ]),
        ),
        if (d.bansPerTeam > 0) _banRow(u, d, d.side, ally: true),
        SizedBox(width: 10 * u),
        SizedBox(
          width: 46 * u,
          height: 46 * u,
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
                  math.pi * 2 * (d.time / total).clamp(0.0, 1.0), false, p..color = c);
            }),
            child: Center(
              child: Text('${math.max(0, d.time)}',
                  style: titleStyle(18 * u, color: urgent ? const Color(0xFFFFA696) : Colors.white, spacing: 0)),
            ),
          ),
        ),
        SizedBox(width: 10 * u),
        if (d.bansPerTeam > 0) _banRow(u, d, 1 - d.side, ally: false),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(d.side == 0 ? 'ÉQUIPE AZUR' : 'ÉQUIPE POURPRE',
                      style: capsStyle(9.5 * u,
                          color: d.side == 0 ? const Color(0xFF8CC8FF) : const Color(0xFFFF9C8C), spacing: 2)),
                  SizedBox(height: 3 * u),
                  Text(
                      d.blind
                          ? 'UN HÉROS PAR ÉQUIPE'
                          : (d.side == 0 ? 'TON ÉQUIPE CHOISIT EN PREMIER' : 'TON ÉQUIPE CHOISIT EN DERNIER'),
                      style: capsStyle(7.5 * u, spacing: 1.4)),
                ]),
          ),
        ),
      ]),
    );
  }

  /// A team's bans: one square per ban, crossed hero art once known.
  Widget _banRow(double u, DraftInfo d, int team, {required bool ally}) {
    final list = d.bansOf(team);
    final hidden = d.phase == 'ban' && !ally;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < d.bansPerTeam; i++)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 2 * u),
          child: Tooltip(
            message: i < list.length
                ? '${Heroes.byIndex(list[i]).name} banni'
                : (hidden ? 'Ban adverse caché' : 'Aucun ban'),
            child: _BanSlot(size: 30 * u, hero: i < list.length ? list[i] : -1, hidden: hidden),
          ),
        ),
    ]);
  }

  // ----------------------------------------------------------------- teams

  Widget _teamColumn(double u, DraftInfo d, List<DraftSeatInfo> seats, {required bool ally}) {
    final color = (ally ? d.side : 1 - d.side) == 0 ? const Color(0xFF8CC8FF) : const Color(0xFFFF9C8C);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(width: 3 * u, height: 10 * u, color: color),
        SizedBox(width: 6 * u),
        Text(ally ? 'TON ÉQUIPE' : 'ADVERSAIRES', style: capsStyle(9 * u, color: MagicColors.text, spacing: 2)),
      ]),
      SizedBox(height: 5 * u),
      if (ally || !d.blind)
        for (final s in seats)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: 4 * u),
              child: _Seat(u: u, seat: s, draft: d, ally: ally, color: color),
            ),
          )
      else
        for (var i = 0; i < 5; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: 4 * u),
              child: _HiddenSeat(u: u),
            ),
          ),
    ]);
  }

  // ---------------------------------------------------------------- centre

  static const _tabs = ['TOUS', 'COMBATTANT', 'TANK', 'MAGE', 'ASSASSIN', 'TIREUR', 'SOUTIEN'];

  Widget _center(double u, DraftInfo d, int shown) {
    final me = d.me;
    final pos = me != null && me.position >= 0 ? MobaPosition.values[me.position] : null;
    final cls = _tab == 0 ? null : HeroClass.values[_tab - 1];
    // Heroes made for my position first.
    final heroes = [
      for (var i = 0; i < Heroes.all.length; i++)
        if (cls == null || Heroes.byIndex(i).hasClass(cls)) i
    ]..sort((a, b) {
        final fa = pos != null && Heroes.byIndex(a).fits(pos) ? 0 : 1;
        final fb = pos != null && Heroes.byIndex(b).fits(pos) ? 0 : 1;
        return fa != fb ? fa.compareTo(fb) : a.compareTo(b);
      });
    final allyBans = {for (final s in d.team) if (s.banner && s.ban >= 0) s.ban};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MagicTabs(labels: _tabs, index: _tab, height: 26 * u, onChanged: (i) => setState(() => _tab = i)),
      SizedBox(height: 6 * u),
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final cols = (c.maxWidth / (62 * u)).floor().clamp(4, 8);
          return heroes.isEmpty
              ? Center(child: Text('Aucun héros de cette classe pour l\'instant.', style: uiStyle(12 * u, color: MagicColors.textDim)))
              : GridView.count(
                  crossAxisCount: cols,
                  mainAxisSpacing: 5 * u,
                  crossAxisSpacing: 5 * u,
                  childAspectRatio: 0.8,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final i in heroes)
                      _HeroCell(
                        u: u,
                        hero: i,
                        selected: i == shown,
                        mine: me != null && (me.hero == i && d.phase != 'ban' || _banning(d) && me.ban == i),
                        owned: d.owned.contains(i) || (me?.locked ?? false),
                        banned: d.banned(i) || (d.phase == 'ban' && allyBans.contains(i)),
                        taken: d.taken.contains(i) && !d.banned(i) && !(me?.locked == true && me?.hero == i),
                        wantedBy: d.team.where((s) => !s.me && !s.locked && s.hero == i).length,
                        fits: pos != null && Heroes.byIndex(i).fits(pos),
                        position: me?.position ?? -1,
                        banMode: d.phase == 'ban',
                        onTap: () => _tap(d, i),
                      ),
                  ],
                );
        }),
      ),
      SizedBox(height: 6 * u),
      _detailBar(u, d, shown),
    ]);
  }

  /// Selected hero (name, classes, spells, build) and the main button.
  Widget _detailBar(double u, DraftInfo d, int shown) {
    final h = shown >= 0 ? Heroes.byIndex(shown) : null;
    return LayoutBuilder(builder: (context, box) => _detailRow(u, d, shown, h, wide: box.maxWidth >= 560 * u, narrow: box.maxWidth < 400 * u));
  }

  Widget _detailRow(double u, DraftInfo d, int shown, HeroDef? h, {required bool wide, required bool narrow}) {
    return Container(
      height: 52 * u,
      padding: EdgeInsets.symmetric(horizontal: 8 * u),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: const LinearGradient(colors: [Color(0xD90C1220), Color(0xB30A0E18)]),
        border: Border.all(color: const Color(0x33D7B26A)),
      ),
      child: Row(children: [
        if (h == null)
          Expanded(
            child: Text(
                d.phase == 'ban' ? 'Touche un héros pour le bannir.' : 'Touche un héros pour voir ses sorts et le choisir.',
                style: uiStyle(12 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
          )
        else ...[
          SizedBox(
            width: 40 * u,
            height: 40 * u,
            child: ClipRRect(borderRadius: BorderRadius.circular(3), child: HeroCardArt(hero: shown, focusY: 0.4)),
          ),
          SizedBox(width: 8 * u),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(h.name.toUpperCase(),
                            maxLines: 1, style: titleStyle(15 * u, color: Colors.white, spacing: 2 * u)),
                      ),
                    ),
                    SizedBox(width: 6 * u),
                    for (final p in narrow ? const <MobaPosition>[] : h.positions)
                      Padding(
                        padding: EdgeInsets.only(right: 3 * u),
                        child: Tooltip(
                            message: 'Conseillé : ${p.label}',
                            child: PositionIcon(p.index, size: 13 * u, color: Color(h.accentColor))),
                      ),
                  ]),
                  SizedBox(height: 2 * u),
                  Text(h.classes.map((c) => c.label).join(' · ').toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: capsStyle(8 * u, color: Color(h.accentColor), spacing: 1.8)),
                ]),
          ),
          if (wide)
            for (final slot in const [0, 1, 2, 5, 3])
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 1.5 * u),
                child: Tooltip(
                    message: h.spells[slot].name,
                    child: SpellIcon(spell: h.spells[slot].index, size: 22 * u, ultimate: slot == 3)),
              ),
          SizedBox(width: 6 * u),
          Pressable(
            onTap: () => _buildSheet(shown, u),
            sound: Sfx.uiSelect,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 10 * u, vertical: 6 * u),
              decoration: BoxDecoration(
                color: const Color(0x33000000),
                borderRadius: BorderRadius.circular(20 * u),
                border: Border.all(color: MagicColors.gold.withOpacity(0.7)),
              ),
              child: Text('BUILD', style: capsStyle(8.5 * u, color: MagicColors.goldLight, spacing: 1.5)),
            ),
          ),
        ],
        SizedBox(width: 6 * u),
        if (d.phase != 'ban') _spellChip(u, d),
        SizedBox(width: 8 * u),
        SizedBox(width: (narrow ? 132 : 158) * u, child: _action(u, d, shown, glyphs: !narrow)),
      ]),
    );
  }

  Widget _action(double u, DraftInfo d, int shown, {bool glyphs = true}) {
    final me = d.me;
    Widget note(String text, {Glyph? glyph, Color color = MagicColors.goldLight}) => Container(
          height: 38 * u,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color.withOpacity(0), color.withOpacity(0.22), color.withOpacity(0)]),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (glyph != null) ...[GlyphIcon(glyph, size: 13 * u, color: color), SizedBox(width: 5 * u)],
            Flexible(
              child: Text(text,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: capsStyle(8.5 * u, color: color, spacing: 1.3)),
            ),
          ]),
        );
    Widget off(String label, {Widget? trailing}) =>
        MagicButton(label: label, enabled: false, height: 38 * u, trailing: trailing, onTap: () {});
    if (me == null) return note('SPECTATEUR');
    if (d.phase == 'finalize') return note('LA PARTIE VA COMMENCER', glyph: Glyph.hourglass);
    if (d.phase == 'ban') {
      if (!me.banner) return note('TES ALLIÉS BANNISSENT', glyph: Glyph.hourglass, color: MagicColors.textDim);
      if (me.banLocked) return note('BAN VALIDÉ', glyph: Glyph.check);
      final can = me.ban >= 0 && me.ban == shown;
      return MagicButton(
        label: can ? 'BANNIR' : 'CHOISIS UN BAN',
        glyph: can && glyphs ? Glyph.close : null,
        enabled: can,
        height: 38 * u,
        sound: Sfx.uiLock,
        onTap: _svc.lock,
      );
    }
    if (me.locked) return note('VERROUILLÉ', glyph: Glyph.lock);
    if (shown < 0) return off(me.acting ? 'CHOISIS UN HÉROS' : 'PRÉPARE TON CHOIX');
    if (d.banned(shown)) return off('BANNI');
    if (d.taken.contains(shown)) return off('DÉJÀ PRIS');
    if (!d.owned.contains(shown)) {
      return off('NON POSSÉDÉ', trailing: GoldAmount(HeroShop.price(shown), size: 11 * u, color: MagicColors.textFaint));
    }
    if (me.hero != shown) {
      return MagicButton(label: 'CHOISIR', glyph: glyphs ? Glyph.check : null, height: 38 * u, sound: null, onTap: () => _tap(d, shown));
    }
    if (!me.acting) return note('PRÊT · ATTENDS TON TOUR', glyph: Glyph.hourglass);
    return MagicButton(label: 'VERROUILLER', glyph: glyphs ? Glyph.lock : null, height: 38 * u, sound: Sfx.uiLock, onTap: _svc.lock);
  }

  /// Build editor for [hero] in a bottom sheet (set it up before the match).
  void _buildSheet(int hero, double u) {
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
}

// =============================================================================

class _BanSlot extends StatelessWidget {
  final double size;
  final int hero;
  final bool hidden;
  const _BanSlot({required this.size, required this.hero, required this.hidden});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        color: const Color(0xCC0A0E18),
        border: Border.all(color: hero >= 0 ? MagicColors.danger.withOpacity(0.8) : const Color(0x40E0705E)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Stack(fit: StackFit.expand, children: [
          if (hero >= 0) HeroCardArt(hero: hero, locked: true, focusY: 0.4),
          if (hero < 0)
            Center(
                child: Text(hidden ? '?' : '–',
                    style: titleStyle(size * 0.45, color: MagicColors.danger.withOpacity(0.6), spacing: 0))),
          if (hero >= 0) CustomPaint(painter: FnPainter(_slash)),
        ]),
      ),
    );
  }
}

void _slash(Canvas c, Rect r) {
  c.drawLine(
      r.bottomLeft + Offset(r.width * 0.12, -r.height * 0.12),
      r.topRight + Offset(-r.width * 0.12, r.height * 0.12),
      Paint()
        ..strokeWidth = math.max(1.5, r.width * 0.07)
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xE6E0705E));
}

/// One player of a team: position, hero, state.
class _Seat extends StatelessWidget {
  final double u;
  final DraftSeatInfo seat;
  final DraftInfo draft;
  final bool ally;
  final Color color;
  const _Seat({required this.u, required this.seat, required this.draft, required this.ally, required this.color});

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _build(context, narrow: box.maxWidth < 160 * u));

  Widget _build(BuildContext context, {required bool narrow}) {
    final s = seat;
    final d = draft;
    final banPhase = d.phase == 'ban';
    final banning = banPhase && ally && s.banner && !s.banLocked;
    final active = s.acting || banning;
    final h = s.hero >= 0 ? Heroes.byIndex(s.hero) : null;
    final String state;
    Color stateColor = MagicColors.textDim;
    if (banPhase && ally && s.banner) {
      state = s.ban >= 0 ? '${s.banLocked ? 'BANNI' : 'BAN'} : ${Heroes.byIndex(s.ban).name.toUpperCase()}' : 'BANNIT…';
      stateColor = const Color(0xFFFFA696);
    } else if (h != null) {
      state = s.locked ? h.name.toUpperCase() : 'VEUT ${h.name.toUpperCase()}';
      stateColor = s.locked ? Color(h.glowColor) : MagicColors.textDim;
    } else if (s.acting) {
      state = 'CHOISIT…';
      stateColor = MagicColors.goldLight;
    } else {
      state = s.locked ? 'PRÊT' : 'EN ATTENTE';
    }
    final art = SizedBox(
      width: (narrow ? 34 : 46) * u,
      height: double.infinity,
      child: h != null
          ? Opacity(opacity: s.locked ? 1 : 0.55, child: HeroCardArt(hero: s.hero, focusY: 0.4))
          : Center(
              child: Text('?', style: titleStyle(18 * u, color: MagicColors.textFaint, spacing: 0)),
            ),
    );
    final posIcon = s.position >= 0
        ? Tooltip(
            message: positionName(s.position),
            child: PositionIcon(s.position, size: 17 * u, color: s.me ? MagicColors.goldLight : MagicColors.text))
        : null;
    final text = Expanded(
      child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: ally ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(s.user,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(12 * u,
                        weight: FontWeight.w700, color: s.me ? MagicColors.goldLight : Colors.white)),
              ),
              if (s.bot && !narrow) ...[
                SizedBox(width: 4 * u),
                Text('BOT', style: capsStyle(6.5 * u, color: MagicColors.textFaint, spacing: 1)),
              ],
            ]),
            SizedBox(height: 1.5 * u),
            Text(
                s.position >= 0 && !(banPhase && s.banner) && h == null && !s.acting
                    ? positionShort[s.position]
                    : state,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: capsStyle(7.5 * u, color: stateColor, spacing: 1.2)),
          ]),
    );
    final mark = s.locked
        ? GlyphIcon(Glyph.lock, size: 12 * u, color: MagicColors.goldLight)
        : (active
            ? SizedBox(
                width: 10 * u,
                height: 10 * u,
                child: const CircularProgressIndicator(strokeWidth: 1.5, color: MagicColors.goldLight))
            : SizedBox(width: 10 * u));
    final row = ally
        ? [
            art,
            SizedBox(width: 6 * u),
            if (posIcon != null) ...[posIcon, SizedBox(width: 6 * u)],
            text,
            SizedBox(width: 4 * u),
            mark,
            SizedBox(width: 7 * u),
          ]
        : [
            SizedBox(width: 7 * u),
            mark,
            SizedBox(width: 4 * u),
            text,
            SizedBox(width: 6 * u),
            art,
          ];
    return CustomPaint(
      foregroundPainter: FiligreePainter(
          color: active ? MagicColors.goldLight : (s.me ? MagicColors.gold : color),
          corners: s.me,
          opacity: active ? 1.5 : (s.me ? 1.2 : 0.5)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: ally ? Alignment.centerLeft : Alignment.centerRight,
              end: ally ? Alignment.centerRight : Alignment.centerLeft,
              colors: [
                h != null && s.locked
                    ? Color.lerp(Color(h.secondaryColor), const Color(0xFF0A0E18), 0.5)!
                    : (active ? const Color(0xFF2A2416) : const Color(0xFF0E1422)),
                const Color(0xF0090D17),
              ],
            ),
          ),
          child: Row(children: row),
        ),
      ),
    );
  }
}

/// Blind pick: the enemies are not shown before the match.
class _HiddenSeat extends StatelessWidget {
  final double u;
  const _HiddenSeat({required this.u});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        color: const Color(0x990A0E18),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Row(children: [
        const Spacer(),
        Text('MASQUÉ', style: capsStyle(7.5 * u, color: MagicColors.textFaint, spacing: 1.6)),
        SizedBox(width: 8 * u),
        SizedBox(
            width: 46 * u,
            child: Center(child: Text('?', style: titleStyle(18 * u, color: MagicColors.textFaint, spacing: 0)))),
      ]),
    );
  }
}

class _HeroCell extends StatelessWidget {
  final double u;
  final int hero, wantedBy, position;
  final bool selected, mine, owned, banned, taken, fits, banMode;
  final VoidCallback onTap;
  const _HeroCell({
    required this.u,
    required this.hero,
    required this.selected,
    required this.mine,
    required this.owned,
    required this.banned,
    required this.taken,
    required this.wantedBy,
    required this.fits,
    required this.position,
    required this.banMode,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final h = Heroes.byIndex(hero);
    final dim = banned || taken || (!owned && !banMode);
    return Pressable(
      onTap: onTap,
      sound: null,
      scale: 0.95,
      child: CustomPaint(
        foregroundPainter: FiligreePainter(
            color: mine ? (banMode ? MagicColors.danger : MagicColors.goldLight) : MagicColors.gold,
            corners: selected,
            opacity: selected || mine ? 1.5 : 0.55),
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
                left: 0, right: 0, top: 0, bottom: 13 * u, child: HeroCardArt(hero: hero, locked: dim, focusY: 0.42)),
            if (mine) ColoredBox(color: (banMode ? MagicColors.danger : MagicColors.gold).withOpacity(0.14)),
            Positioned(
              left: 2,
              right: 2,
              bottom: 3 * u,
              child: Text(h.name.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: capsStyle(7.5 * u, color: dim ? MagicColors.textFaint : MagicColors.text, spacing: 1)),
            ),
            if (fits && !dim)
              Positioned(
                top: 3 * u,
                left: 3 * u,
                child: Container(
                  padding: EdgeInsets.all(1.5 * u),
                  decoration: BoxDecoration(color: const Color(0xB3070A12), borderRadius: BorderRadius.circular(2)),
                  child: PositionIcon(position, size: 10 * u, color: MagicColors.goldLight),
                ),
              ),
            if (!owned && !banned && !taken)
              Positioned(
                  top: 3 * u, right: 3 * u, child: GlyphIcon(Glyph.lock, size: 10 * u, color: MagicColors.goldLight)),
            if (wantedBy > 0 && !dim)
              Positioned(
                top: 3 * u,
                right: 3 * u,
                child: Container(
                  width: 7 * u,
                  height: 7 * u,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: MagicColors.teal),
                ),
              ),
            if (banned) CustomPaint(painter: FnPainter(_slash)),
            if (banned || taken)
              Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 4 * u, vertical: 1.5 * u),
                  color: const Color(0xCC3A1414),
                  child: Text(banned ? 'BANNI' : 'PRIS',
                      style: capsStyle(7 * u, color: const Color(0xFFFFA696), spacing: 1.4)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _SummonerPainter extends CustomPainter {
  final int spell;
  _SummonerPainter(this.spell);

  @override
  void paint(Canvas canvas, Size size) => SummonerArt.paint(canvas, Offset.zero & size, spell);

  @override
  bool shouldRepaint(covariant _SummonerPainter old) => old.spell != spell;
}
