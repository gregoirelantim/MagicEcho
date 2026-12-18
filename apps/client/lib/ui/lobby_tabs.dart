import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:game_core/data.dart';

import '../app/display.dart';
import '../app/settings.dart';
import '../audio/sound.dart';
import '../game/art/base_art.dart';
import '../game/art/icons.dart';
import '../game/art/monster_art.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'glyphs.dart';
import 'hero_tips.dart';
import 'match_stats.dart' show portraitIcon;
import 'moba_ui.dart';
import 'home_screen.dart' show SpellIcon;
import 'play_pages.dart' show HeroCardArt, PageHeader;
import 'splash.dart';
import 'shop.dart';
import 'theme.dart';
import 'widgets.dart';

const _slotLabels = ['ATTAQUE', 'SORT 1', 'SORT 2', 'ULTIME', 'ÉCHO', 'SORT 3'];

/// Glowing rune obelisk (used for the echo stones).
void paintRunestoneIcon(Canvas c, Rect r) {
  final w = r.width, h = r.height;
  final cx = r.center.dx;
  c.drawOval(
      Rect.fromCenter(center: Offset(cx, r.top + h * 0.86), width: w * 0.8, height: h * 0.2),
      Paint()
        ..color = const Color(0x885CF2E6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
  final stone = Path()
    ..moveTo(cx - w * 0.2, r.top + h * 0.86)
    ..lineTo(cx - w * 0.24, r.top + h * 0.3)
    ..lineTo(cx - w * 0.06, r.top + h * 0.1)
    ..lineTo(cx + w * 0.16, r.top + h * 0.18)
    ..lineTo(cx + w * 0.22, r.top + h * 0.86)
    ..close();
  c.drawPath(
      stone, Paint()..shader = const LinearGradient(colors: [Color(0xFF55607A), Color(0xFF252A3C)]).createShader(r));
  c.drawPath(
      stone,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF14172A));
  final glyph = Path()
    ..moveTo(cx, r.top + h * 0.28)
    ..lineTo(cx, r.top + h * 0.72)
    ..moveTo(cx - w * 0.1, r.top + h * 0.4)
    ..lineTo(cx, r.top + h * 0.5)
    ..lineTo(cx + w * 0.1, r.top + h * 0.4)
    ..moveTo(cx - w * 0.08, r.top + h * 0.64)
    ..lineTo(cx + w * 0.08, r.top + h * 0.64);
  final g = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = w * 0.06
    ..color = const Color(0xFF5CF2E6)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
  c.drawPath(glyph, g);
  c.drawPath(
      glyph,
      g
        ..maskFilter = null
        ..strokeWidth = w * 0.03
        ..color = const Color(0xFFE8FFFD));
}

/// Shrinking zone icon.
void paintZoneIcon(Canvas c, Rect r) {
  final cx = r.center;
  final rad = r.shortestSide * 0.42;
  c.drawCircle(cx, rad, Paint()..color = const Color(0xFF6A2BB8));
  c.drawCircle(cx, rad * 0.62, Paint()..color = const Color(0xFF2F6B3A));
  c.drawCircle(
      cx,
      rad * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFE6C8FF));
  final dash = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = Colors.white;
  for (var i = 0; i < 12; i++) {
    final a = i * math.pi / 6;
    c.drawArc(Rect.fromCircle(center: cx + const Offset(4, -3), radius: rad * 0.32), a, 0.3, false, dash);
  }
}

Widget _icon(double size, void Function(Canvas, Rect) art) => SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: FnPainter(art)),
    );

// =============================================================================
// HÉROS

/// Collection: a gallery of tall portrait cards, then a hero detail page.
class HeroesTab extends StatelessWidget {
  final double u;
  final ValueNotifier<double> time;
  final ValueChanged<int> onSelect;
  final int? detail;
  final ValueChanged<int?> onDetail;
  const HeroesTab(
      {super.key, required this.u, required this.time, required this.onSelect, this.detail, required this.onDetail});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Profile?>(
      valueListenable: OnlineService.I.profile,
      builder: (context, prof, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child: detail == null
            ? KeyedSubtree(key: const ValueKey('gallery'), child: _gallery(prof))
            : HeroDetailView(
                key: const ValueKey('detail'),
                u: u,
                time: time,
                hero: detail!,
                profile: prof,
                onBack: () => onDetail(null),
                onHero: onDetail,
                onSelect: onSelect,
              ),
      ),
    );
  }

  Widget _gallery(Profile? prof) {
    final n = Heroes.all.length;
    final owned = prof == null
        ? n
        : [
            for (var i = 0; i < n; i++)
              if (prof.owns(i)) i
          ].length;
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 12 * u),
      child: Column(children: [
        PageHeader(
          u: u,
          title: 'COLLECTION',
          subtitle: prof == null ? 'TOUS LES HÉROS SONT JOUABLES HORS LIGNE' : '$owned / $n HÉROS DÉBLOQUÉS',
        ),
        SizedBox(height: 10 * u),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final gap = 8 * u;
            // One row up to 7 heroes, then two rows.
            final rows = n > 7 ? 2 : 1;
            final per = (n + rows - 1) ~/ rows;
            final w = (c.maxWidth - gap * (per - 1)) / per;
            Widget row(int from) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = from; i < math.min(n, from + per); i++) ...[
                    if (i > from) SizedBox(width: gap),
                    SizedBox(
                      width: w,
                      child: _HeroCard(
                        u: u,
                        hero: i,
                        selected: i == Settings.hero,
                        locked: prof != null && !prof.owns(i),
                        onTap: () => onDetail(i),
                      ),
                    ),
                  ],
                ]);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var r = 0; r < rows; r++) ...[
                if (r > 0) SizedBox(height: gap),
                Expanded(child: row(r * per)),
              ],
            ]);
          }),
        ),
      ]),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final double u;
  final int hero;
  final bool selected, locked;
  final VoidCallback onTap;
  const _HeroCard(
      {required this.u, required this.hero, required this.selected, required this.onTap, this.locked = false});

  @override
  Widget build(BuildContext context) {
    final h = Heroes.byIndex(hero);
    final glow = Color(h.glowColor);
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      sound: Sfx.uiSelect,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          boxShadow: [
            const BoxShadow(color: Color(0x99000000), blurRadius: 14, offset: Offset(0, 5)),
            if (selected) BoxShadow(color: glow.withOpacity(0.3), blurRadius: 16),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: FiligreePainter(
              color: selected ? MagicColors.goldLight : MagicColors.gold, opacity: selected ? 1.6 : 0.7),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: locked
                        ? const [Color(0xFF151922), Color(0xFF080B12)]
                        : [
                            Color.lerp(Color(h.secondaryColor), const Color(0xFF0A0E18), 0.35)!,
                            const Color(0xFF080B12)
                          ],
                  ),
                ),
              ),
              Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: 52 * u,
                  child: HeroCardArt(hero: hero, locked: locked, focusY: 0.4)),
              if (locked) const ColoredBox(color: Color(0x5905070C)),
              Positioned(
                left: 6 * u,
                right: 6 * u,
                bottom: 9 * u,
                child: Column(children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(h.name.toUpperCase(),
                        style: titleStyle(14 * u, color: locked ? MagicColors.textDim : Colors.white, spacing: 2 * u)),
                  ),
                  SizedBox(height: 2 * u),
                  Text(h.role.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: capsStyle(7.5 * u, color: locked ? MagicColors.textFaint : glow, spacing: 1.2)),
                  SizedBox(height: 5 * u),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        width: 5 * u,
                        height: 5 * u,
                        margin: EdgeInsets.symmetric(horizontal: 1.5 * u),
                        transform: Matrix4.rotationZ(math.pi / 4),
                        transformAlignment: Alignment.center,
                        color: i < h.difficulty
                            ? (locked ? MagicColors.textFaint : MagicColors.gold)
                            : const Color(0x26FFFFFF),
                      ),
                  ]),
                ]),
              ),
              if (locked)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: 52 * u,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 34 * u,
                        height: 34 * u,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xCC05070C),
                          border: Border.all(color: MagicColors.gold.withOpacity(0.5)),
                        ),
                        child: Center(child: GlyphIcon(Glyph.lock, size: 17 * u, color: MagicColors.goldLight)),
                      ),
                      SizedBox(height: 6 * u),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8 * u, vertical: 3 * u),
                        decoration: BoxDecoration(
                          color: const Color(0xCC05070C),
                          borderRadius: BorderRadius.circular(10 * u),
                          border: Border.all(color: MagicColors.gold.withOpacity(0.35)),
                        ),
                        child: GoldAmount(HeroShop.price(hero), size: 11.5 * u),
                      ),
                    ]),
                  ),
                ),
              if (selected)
                Positioned(
                  top: 6 * u,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 7 * u, vertical: 2 * u),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [MagicColors.goldLight, MagicColors.gold]),
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 6)],
                      ),
                      child: Text('ACTUEL', style: capsStyle(7.5 * u, color: const Color(0xFF1C1408), spacing: 1.6)),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One hero: splash, lore, stats and abilities (Wild Rift-style tabs).
class HeroDetailView extends StatefulWidget {
  final double u;
  final ValueNotifier<double> time;
  final int hero;
  final Profile? profile;
  final VoidCallback onBack;
  final ValueChanged<int> onHero;
  final ValueChanged<int> onSelect;
  const HeroDetailView({
    super.key,
    required this.u,
    required this.time,
    required this.hero,
    required this.profile,
    required this.onBack,
    required this.onHero,
    required this.onSelect,
  });

  @override
  State<HeroDetailView> createState() => _HeroDetailViewState();
}

class _HeroDetailViewState extends State<HeroDetailView> {
  /// -1 = passive, else spell slot.
  int _tab = 1;

  static const _slots = [0, 1, 2, 5, 3];

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final i = widget.hero;
    final h = Heroes.byIndex(i);
    final glow = Color(h.glowColor);
    final prof = widget.profile;
    final locked = prof != null && !prof.owns(i);
    final n = Heroes.all.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(4 * u, 0, 14 * u, 12 * u),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          flex: 5,
          child: Stack(children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: HeroSplash(
                  key: ValueKey(i),
                  hero: i,
                  time: widget.time,
                  locked: locked,
                  center: const Offset(0.5, 0.42),
                  radius: 0.4,
                ),
              ),
            ),
            Positioned(
              left: 10 * u,
              top: 0,
              child: RoundGlyphButton(Glyph.back,
                  size: 32 * u, color: MagicColors.goldLight, onTap: widget.onBack, tooltip: 'Collection'),
            ),
            // looping sprite preview (walk, attack, spells)
            Positioned(
              right: 4 * u,
              top: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0x99070A12),
                  borderRadius: BorderRadius.circular(8 * u),
                  border: Border.all(color: glow.withOpacity(0.45)),
                ),
                child: Column(children: [
                  HeroPreview(hero: i, time: widget.time, size: 96 * u),
                  Padding(
                    padding: EdgeInsets.only(bottom: 4 * u),
                    child: Text('EN JEU', style: capsStyle(7.5 * u, spacing: 1.6)),
                  ),
                ]),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  RoundGlyphButton(Glyph.chevronLeft,
                      size: 28 * u, color: MagicColors.goldLight, onTap: () => widget.onHero((i - 1 + n) % n)),
                  SizedBox(width: 14 * u),
                  GoldText(h.name.toUpperCase(),
                      style: titleStyle(30 * u, spacing: 7 * u)
                          .copyWith(shadows: [Shadow(color: glow.withOpacity(0.5), blurRadius: 20)]),
                      colors: const [Color(0xFFFFFBEF), Color(0xFFF1DFAF), Color(0xFFC9A35E)]),
                  SizedBox(width: 14 * u),
                  RoundGlyphButton(Glyph.chevronRight,
                      size: 28 * u, color: MagicColors.goldLight, onTap: () => widget.onHero((i + 1) % n)),
                ]),
                Text(h.title.toUpperCase(), style: capsStyle(10.5 * u, color: Color(h.accentColor), spacing: 4 * u)),
              ]),
            ),
          ]),
        ),
        SizedBox(width: 10 * u),
        Expanded(
          flex: 6,
          child: GlassPanel(
            accent: glow,
            padding: EdgeInsets.fromLTRB(16 * u, 12 * u, 16 * u, 12 * u),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Tag(h.role.toUpperCase(), color: glow),
                SizedBox(width: 10 * u),
                Text('DIFFICULTÉ', style: capsStyle(8.5 * u, spacing: 1.4)),
                SizedBox(width: 3 * u),
                for (var k = 0; k < 3; k++)
                  Container(
                    width: 7 * u,
                    height: 7 * u,
                    margin: EdgeInsets.only(left: 3 * u),
                    transform: Matrix4.rotationZ(math.pi / 4),
                    transformAlignment: Alignment.center,
                    color: k < h.difficulty ? MagicColors.gold : const Color(0x33FFFFFF),
                  ),
                const Spacer(),
                if (prof != null) GoldAmount(prof.gold, size: 13 * u),
              ]),
              SizedBox(height: 8 * u),
              Text(h.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: uiStyle(12.5 * u, color: MagicColors.text, weight: FontWeight.w500, height: 1.3)),
              SizedBox(height: 9 * u),
              Row(children: [
                _stat('POINTS DE VIE', '${h.maxHp.round()}', h.maxHp / 1400, glow),
                _stat('VITESSE', '${h.speed.round()}', (h.speed - 200) / 60, glow),
                _stat('VISION', '${h.vision.round()}', (h.vision - 380) / 110, glow),
                _stat('MANA', '${h.maxMana.round()}', (h.maxMana - 60) / 70, const Color(0xFF6A9BFF)),
              ]),
              SizedBox(height: 10 * u),
              SectionTitle('COMPÉTENCES', size: 9.5 * u),
              SizedBox(height: 8 * u),
              Row(children: [
                _tabButton(-1, h, u),
                for (final s in _slots) ...[SizedBox(width: 6 * u), _tabButton(s, h, u)],
                SizedBox(width: 6 * u),
                _tipsButton(h, u),
                SizedBox(width: 6 * u),
                _buildButton(u),
              ]),
              SizedBox(height: 8 * u),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: KeyedSubtree(key: ValueKey('$i/$_tab'), child: _ability(h, u)),
                ),
              ),
              SizedBox(height: 6 * u),
              _action(i, prof, u),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _tabButton(int slot, HeroDef h, double u) {
    final on = _tab == slot;
    final size = 34 * u;
    return Pressable(
      onTap: () => setState(() => _tab = slot),
      scale: 0.92,
      sound: Sfx.uiSelect,
      child: slot < 0
          ? Container(
              width: size,
              height: size,
              decoration: ShapeDecoration(
                gradient: RadialGradient(colors: [Color(h.glowColor).withOpacity(0.35), const Color(0xFF070A12)]),
                shape: BeveledRectangleBorder(
                  borderRadius: BorderRadius.circular(size * 0.2),
                  side: BorderSide(color: on ? MagicColors.goldLight : const Color(0x66C9B98E), width: on ? 1.6 : 1),
                ),
                shadows: [if (on) const BoxShadow(color: Color(0x88D7B26A), blurRadius: 10)],
              ),
              child: Center(child: GlyphIcon(Glyph.sparkle, size: size * 0.5, color: Color(h.accentColor))),
            )
          : SpellIcon(spell: h.spells[slot].index, size: size, ultimate: slot == 3, selected: on),
    );
  }

  /// Item build tab (edited here, used by quick buy in matches).
  Widget _buildButton(double u) {
    final on = _tab == -3;
    final size = 34 * u;
    return Pressable(
      onTap: () => setState(() => _tab = -3),
      scale: 0.92,
      sound: Sfx.uiSelect,
      child: Container(
        height: size,
        padding: EdgeInsets.symmetric(horizontal: 9 * u),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: on ? const Color(0x33D7B26A) : const Color(0xFF070A12),
          shape: BeveledRectangleBorder(
            borderRadius: BorderRadius.circular(size * 0.2),
            side: BorderSide(color: on ? MagicColors.goldLight : const Color(0x66C9B98E), width: on ? 1.6 : 1),
          ),
        ),
        child: Text('BUILD', style: capsStyle(8.5 * u, color: on ? MagicColors.goldLight : MagicColors.text)),
      ),
    );
  }

  /// "Comment le jouer" tab.
  Widget _tipsButton(HeroDef h, double u) {
    final on = _tab == -2;
    final size = 34 * u;
    return Pressable(
      onTap: () => setState(() => _tab = -2),
      scale: 0.92,
      sound: Sfx.uiSelect,
      child: Container(
        height: size,
        padding: EdgeInsets.symmetric(horizontal: 9 * u),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: on ? const Color(0x33D7B26A) : const Color(0xFF070A12),
          shape: BeveledRectangleBorder(
            borderRadius: BorderRadius.circular(size * 0.2),
            side: BorderSide(color: on ? MagicColors.goldLight : const Color(0x66C9B98E), width: on ? 1.6 : 1),
          ),
        ),
        child: Text('CONSEILS', style: capsStyle(8.5 * u, color: on ? MagicColors.goldLight : MagicColors.text)),
      ),
    );
  }

  Widget _tips(HeroDef h, double u) {
    final t = HeroTips.all[h.index.clamp(0, HeroTips.all.length - 1)];
    Widget side(String label, List<int> heroes, String why, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: capsStyle(8 * u, color: c, spacing: 1.4)),
            SizedBox(height: 3 * u),
            Row(children: [
              for (final o in heroes) ...[
                portraitIcon(o, 22 * u, c),
                SizedBox(width: 3 * u),
                Text(Heroes.byIndex(o).name, style: uiStyle(10.5 * u, weight: FontWeight.w700)),
                SizedBox(width: 8 * u),
              ],
            ]),
            SizedBox(height: 2 * u),
            Text(why, style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.25)),
          ]),
        );
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('COMMENT LE JOUER', style: capsStyle(8.5 * u, color: MagicColors.gold, spacing: 1.6)),
        SizedBox(height: 3 * u),
        for (final b in t.howTo)
          Padding(
            padding: EdgeInsets.only(bottom: 3 * u),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: EdgeInsets.only(top: 4 * u, right: 6 * u),
                child: Container(
                  width: 5 * u,
                  height: 5 * u,
                  transform: Matrix4.rotationZ(math.pi / 4),
                  transformAlignment: Alignment.center,
                  color: MagicColors.gold,
                ),
              ),
              Expanded(
                child: Text(b, style: uiStyle(11 * u, color: MagicColors.text, weight: FontWeight.w500, height: 1.25)),
              ),
            ]),
          ),
        SizedBox(height: 5 * u),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          side('FORT CONTRE', t.strong, t.strongWhy, MagicColors.success),
          SizedBox(width: 10 * u),
          side('FAIBLE CONTRE', t.weak, t.weakWhy, MagicColors.danger),
        ]),
      ]),
    );
  }

  /// Key numbers of a spell, read live from its definition.
  Widget _numbers(HeroDef h, int slot, double u) {
    final s = h.spells[slot];
    final dmg = s.damage;
    final items = <(String, String)>[
      if (dmg > 0)
        ('DÉGÂTS', s.kind == SpellKind.rain ? '${dmg.round()} / ${s.tick.toString().replaceAll('.', ',')} s'
            : (s.count > 1 ? '${s.count} × ${dmg.round()}' : '${dmg.round()}')),
      if (s.trailDps > 0) ('TRAÎNÉE', '${s.trailDps.round()} / s'),
      if (s.kind == SpellKind.heal && s.amount > 0) ('SOIN', '${s.amount.round()} / s'),
      if (s.range > 0) ('PORTÉE', '${s.range.round()}'),
      if (s.radius > 0 && (s.targetsPoint || s.aim == AimShape.self || s.kind == SpellKind.blast)) ('RAYON', '${s.radius.round()}'),
      if (slot == 3) ('DÉLAI', '${GameConfig.ultCooldown.round()} s') else if (slot > 0) ('DÉLAI', '${_n(s.cooldown)} s')
      else ('CADENCE', '${_n(s.cooldown)} s'),
      if (s.mana > 0) ('MANA', '${s.mana.round()}'),
      if (s.effectDuration > 0 && s.effect != StatusEffect.none && s.effect != StatusEffect.mark)
        (switch (s.effect) {
          StatusEffect.slow => 'RALENTI',
          StatusEffect.root => 'IMMOBILISE',
          StatusEffect.freeze => 'GÈLE',
          StatusEffect.stun => 'ÉTOURDIT',
          _ => 'EFFET',
        }, '${_n(s.effectDuration)} s'),
    ];
    return Wrap(spacing: 6 * u, runSpacing: 4 * u, children: [
      for (final (k, v) in items)
        Container(
          padding: EdgeInsets.symmetric(horizontal: 7 * u, vertical: 3 * u),
          decoration: BoxDecoration(
            color: const Color(0x66090D17),
            borderRadius: BorderRadius.circular(4 * u),
            border: Border.all(color: MagicColors.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(k, style: capsStyle(7.5 * u, spacing: 1.2)),
            SizedBox(width: 5 * u),
            Text(v, style: uiStyle(10.5 * u, weight: FontWeight.w800, color: Colors.white)),
          ]),
        ),
    ]);
  }

  static String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(v < 1 ? 2 : 1).replaceAll('.', ',');

  Widget _ability(HeroDef h, double u) {
    if (_tab == -2) return _tips(h, u);
    if (_tab == -3) return SingleChildScrollView(child: BuildEditor(hero: h.index, u: u));
    final String name, kicker, text;
    if (_tab < 0) {
      name = h.passive.name;
      kicker = 'PASSIF';
      text = h.passive.description;
    } else {
      final s = h.spells[_tab];
      name = s.name;
      kicker = _slotLabels[_tab];
      text = s.description;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(name, style: titleStyle(14 * u, color: Colors.white, spacing: 0.6)),
        SizedBox(width: 8 * u),
        Flexible(
          child: Text(kicker.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: capsStyle(8.5 * u, color: _tab == 3 ? MagicColors.gold : MagicColors.textDim, spacing: 1.2)),
        ),
      ]),
      SizedBox(height: 4 * u),
      if (_tab >= 0) ...[_numbers(h, _tab, u), SizedBox(height: 5 * u)],
      Expanded(
        child: SingleChildScrollView(
          child: Text(text, style: uiStyle(12 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3)),
        ),
      ),
    ]);
  }

  Widget _action(int i, Profile? prof, double u) {
    if (prof != null && !prof.owns(i)) {
      final price = HeroShop.price(i);
      final enough = prof.gold >= price;
      return Row(children: [
        Expanded(
          child: Text(
              enough
                  ? 'Débloque ce héros avec ton or.'
                  : 'Il te manque ${price - prof.gold} or. Gagne de l\'or en jouant.',
              style: uiStyle(11 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ),
        MagicButton(
          label: 'DÉBLOQUER',
          glyph: Glyph.lock,
          height: 38 * u,
          enabled: enough,
          trailing: GoldAmount(price, size: 13 * u, color: enough ? const Color(0xFF1C1408) : MagicColors.textFaint),
          sound: Sfx.uiBuy,
          onTap: () => OnlineService.I.buy(i),
        ),
      ]);
    }
    final current = Settings.hero == i;
    return Row(children: [
      Expanded(
        child: Text(current ? 'Ton héros pour les prochaines parties.' : 'Héros débloqué.',
            style: uiStyle(11 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
      ),
      MagicButton(
        label: current ? 'HÉROS ACTUEL' : 'CHOISIR CE HÉROS',
        glyph: current ? Glyph.check : Glyph.heroes,
        height: 38 * u,
        secondary: current,
        sound: Sfx.uiSelect,
        onTap: () {
          widget.onSelect(i);
          setState(() {});
        },
      ),
    ]);
  }

  Widget _stat(String label, String value, double v, Color c) {
    final u = widget.u;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(right: 10 * u),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child:
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: capsStyle(7.5 * u, spacing: 1))),
            Text(value, style: uiStyle(10 * u, weight: FontWeight.w700, color: MagicColors.text)),
          ]),
          SizedBox(height: 3 * u),
          ThinBar(value: v.clamp(0.08, 1.0), color: c, height: 3 * u),
        ]),
      ),
    );
  }
}

/// Thin progress bar with a bright head.
class ThinBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  const ThinBar({super.key, required this.value, required this.color, this.height = 3});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(height)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height),
            gradient: LinearGradient(colors: [color.withOpacity(0.55), color]),
            boxShadow: [BoxShadow(color: color.withOpacity(0.5), blurRadius: 4)],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// GUIDE

class GuideTab extends StatefulWidget {
  final double u;
  final int focus;
  final VoidCallback? onTutorial;
  final VoidCallback? onAdvancedTutorial;
  const GuideTab({super.key, required this.u, this.focus = -1, this.onTutorial, this.onAdvancedTutorial});

  @override
  State<GuideTab> createState() => _GuideTabState();
}

class _GuideTabState extends State<GuideTab> {
  final _keys = List.generate(_guide.length, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    if (widget.focus >= 0) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[widget.focus].currentContext;
        if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.2);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 0),
      child: Column(children: [
        PageHeader(
          u: u,
          title: 'GRIMOIRE',
          subtitle: 'LES RÈGLES DE L\'ARÈNE',
          trailing: widget.onTutorial == null
              ? null
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  if (widget.onAdvancedTutorial != null) ...[
                    MagicButton(
                        label: 'TUTORIEL AVANCÉ',
                        glyph: Glyph.guide,
                        secondary: true,
                        height: 34 * u,
                        onTap: widget.onAdvancedTutorial!),
                    SizedBox(width: 8 * u),
                  ],
                  MagicButton(label: 'TUTORIEL INTERACTIF', glyph: Glyph.play, height: 34 * u, onTap: widget.onTutorial!),
                ]),
        ),
        SizedBox(height: 10 * u),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 1000 ? 4 : (c.maxWidth > 620 ? 3 : 2);
            final gap = 10 * u;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return SingleChildScrollView(
              padding: EdgeInsets.only(bottom: 12 * u),
              child: Column(children: [
                for (var row = 0; row < _guide.length; row += cols)
                  Padding(
                    padding: EdgeInsets.only(bottom: gap),
                    child: IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (var i = row; i < row + cols; i++) ...[
                          if (i > row) SizedBox(width: gap),
                          SizedBox(
                            key: i < _guide.length ? _keys[i] : null,
                            width: w,
                            child: i < _guide.length ? _card(_guide[i], i == widget.focus) : null,
                          ),
                        ],
                      ]),
                    ),
                  ),
              ]),
            );
          }),
        ),
      ]),
    );
  }

  Widget _card(_GuideEntry e, bool focused) {
    final u = widget.u;
    return CustomPaint(
      foregroundPainter: FiligreePainter(color: focused ? e.color : MagicColors.gold, opacity: focused ? 1.6 : 0.7),
      child: Container(
        padding: EdgeInsets.all(11 * u),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(e.color, const Color(0xFF0C1220), 0.86)!, const Color(0xF0090D17)],
          ),
          boxShadow: [
            const BoxShadow(color: Color(0x80000000), blurRadius: 12, offset: Offset(0, 4)),
            if (focused) BoxShadow(color: e.color.withOpacity(0.35), blurRadius: 16),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 36 * u,
              height: 36 * u,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x99000000),
                border: Border.all(color: e.color.withOpacity(0.55)),
                boxShadow: [BoxShadow(color: e.color.withOpacity(0.25), blurRadius: 10)],
              ),
              child: e.art != null
                  ? ClipOval(child: _icon(36 * u, e.art!))
                  : Center(child: GlyphIcon(e.icon!, color: e.color, size: 19 * u)),
            ),
            SizedBox(width: 10 * u),
            Expanded(
              child: Text(e.title.toUpperCase(),
                  style: uiStyle(13 * u, weight: FontWeight.w700, color: Colors.white, spacing: 1.4)),
            ),
          ]),
          SizedBox(height: 8 * u),
          Text(e.text, style: uiStyle(11.5 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.32)),
        ]),
      ),
    );
  }
}

// =============================================================================
// PROFIL

class ProfileTab extends StatefulWidget {
  final double u;
  final ValueNotifier<double> time;
  final TextEditingController name;
  final VoidCallback onNameChanged;
  final VoidCallback onLogin;
  final VoidCallback onSettings;
  const ProfileTab({
    super.key,
    required this.u,
    required this.time,
    required this.name,
    required this.onNameChanged,
    required this.onLogin,
    required this.onSettings,
  });

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final _svc = OnlineService.I;

  /// Ladder shown: the 5v5 arena (main mode) or the battle royale.
  bool _moba = true;

  @override
  void initState() {
    super.initState();
    if (_svc.loggedIn && _svc.board.value == null) _svc.requestBoard();
    if (_svc.loggedIn) _svc.requestBoard(moba: true);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final prof = _svc.profile.value;
    final games = prof?.games ?? Settings.games;
    final wins = prof?.wins ?? Settings.wins;
    final winRate = games == 0 ? 0 : (wins * 100 / games).round();
    final stats = [
      (Glyph.swords, 'PARTIES', '$games', const Color(0xFF9C8CFF)),
      (Glyph.trophy, 'VICTOIRES', '$wins', MagicColors.gold),
      (Glyph.star, 'TOP 3', '${prof?.top3 ?? Settings.top3}', MagicColors.teal),
      (Glyph.skull, 'ÉLIMINATIONS', '${prof?.kills ?? Settings.kills}', const Color(0xFFE07A8C)),
      (Glyph.flame, 'DÉGÂTS', _short(Settings.damage), const Color(0xFFE89A50)),
      (Glyph.percent, 'TAUX DE VICTOIRE', '$winRate %', MagicColors.success),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 12 * u),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 220 * u, child: _identity(prof)),
        SizedBox(width: 12 * u),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle('STATISTIQUES', size: 10 * u),
            SizedBox(height: 8 * u),
            Expanded(
              child: LayoutBuilder(builder: (context, c) {
                final gap = 8 * u;
                final w = (c.maxWidth - gap) / 2;
                final th = (c.maxHeight - gap * 2) / 3;
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final s in stats) SizedBox(width: w, height: th, child: _statTile(s.$1, s.$2, s.$3, s.$4)),
                ]);
              }),
            ),
          ]),
        ),
        SizedBox(width: 12 * u),
        SizedBox(width: 250 * u, child: _board(prof)),
      ]),
    );
  }

  Widget _identity(Profile? prof) {
    final u = widget.u;
    final rank = prof == null ? null : RankLabel.parse(prof.rank);
    final mr = prof?.moba;
    final moba = _moba && mr != null;
    final tier = prof == null ? 0 : (moba ? mr.tier : Ranks.tierOf(prof.rp));
    final master = prof != null && Ranks.isMaster(prof.rp);
    return GlassPanel(
      accent: prof == null ? null : Color(tierColor(tier)),
      padding: EdgeInsets.fromLTRB(14 * u, 8 * u, 14 * u, 12 * u),
      child: Column(children: [
        MagicTabs(
            labels: const ['ARÈNE 5C5', 'BATTLE ROYALE'],
            index: _moba ? 0 : 1,
            height: 22 * u,
            onChanged: (i) => setState(() => _moba = i == 0)),
        SizedBox(height: 4 * u),
        RankEmblem(
            tier: tier,
            size: 80 * u,
            time: prof == null ? null : widget.time,
            dim: prof == null || (moba && mr.unranked)),
        SizedBox(height: 4 * u),
        GoldText(moba ? mobaRankShort(mr) : (rank?.short ?? 'NON CLASSÉ'),
            style: titleStyle(16 * u, spacing: 2.5 * u),
            colors: prof == null
                ? const [MagicColors.textDim, MagicColors.textDim]
                : [Colors.white, Color(tierColor(tier)), Color.lerp(Color(tierColor(tier)), Colors.black, 0.35)!]),
        SizedBox(height: 5 * u),
        if (moba) ...[
          SizedBox(height: 14 * u, child: Center(child: MarksRow(rank: mr, size: 8 * u))),
          SizedBox(height: 3 * u),
          Row(children: [
            Text(mr.shields > 0 ? '${mr.shields} BOUCLIER${mr.shields > 1 ? 'S' : ''}' : 'MARQUES',
                style: capsStyle(8 * u, spacing: 1.2, color: mr.shields > 0 ? MagicColors.teal : MagicColors.textDim)),
            const Spacer(),
            Text('${mr.ranked} CLASSÉES · ${mr.wins} V', style: capsStyle(8 * u, spacing: 1.2)),
          ]),
        ] else if (prof != null) ...[
          ThinBar(value: master ? 1 : (prof.rp % 100) / 100, color: Color(tierColor(tier)), height: 4 * u),
          SizedBox(height: 3 * u),
          Row(children: [
            Text(rank!.pointsLabel, style: uiStyle(10 * u, weight: FontWeight.w700, color: MagicColors.text)),
            const Spacer(),
            Text('${prof.ranked} CLASSÉES', style: capsStyle(8 * u, spacing: 1.2)),
          ]),
        ] else
          Text('Joue en classée pour obtenir un rang', style: uiStyle(10.5 * u, color: MagicColors.textDim)),
        SizedBox(height: 10 * u),
        GoldDivider(width: 120 * u),
        SizedBox(height: 10 * u),
        if (prof != null) ...[
          Text(prof.user, style: uiStyle(18 * u, weight: FontWeight.w700, color: Colors.white, spacing: 0.6)),
          Text(prof.email, style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ] else
          // no guest name: an account is required to play
          Text(Settings.name, style: uiStyle(18 * u, weight: FontWeight.w700, color: Colors.white, spacing: 0.6)),
        SizedBox(height: 8 * u),
        Row(children: [
          Text('NIVEAU ${Settings.level}', style: capsStyle(9 * u, color: MagicColors.goldLight, spacing: 1.4)),
          const Spacer(),
          Text('${(Settings.levelProgress * 500).round()} / 500 XP',
              style: uiStyle(9.5 * u, color: MagicColors.textDim)),
        ]),
        SizedBox(height: 4 * u),
        ThinBar(value: Settings.levelProgress.clamp(0.02, 1.0), color: MagicColors.gold, height: 4 * u),
        const Spacer(),
        if (prof != null)
          Row(children: [
            Expanded(
              child: MagicButton(
                  label: 'DÉCONNEXION', glyph: Glyph.logout, secondary: true, height: 30 * u, onTap: _svc.logout),
            ),
            SizedBox(width: 6 * u),
            RoundGlyphButton(Glyph.settings,
                size: 30 * u, color: MagicColors.textDim, onTap: widget.onSettings, tooltip: 'Réglages'),
          ])
        else
          MagicButton(label: 'SE CONNECTER', glyph: Glyph.login, height: 34 * u, onTap: widget.onLogin),
      ]),
    );
  }

  Widget _board(Profile? prof) {
    final u = widget.u;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(_moba ? 'CLASSEMENT 5C5' : 'CLASSEMENT BATTLE ROYALE', size: 10 * u),
      SizedBox(height: 8 * u),
      Expanded(
        child: GlassPanel(
          ornate: false,
          padding: EdgeInsets.symmetric(vertical: 6 * u),
          child: prof == null
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(14 * u),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      GlyphIcon(Glyph.trophy, size: 28 * u, color: MagicColors.goldDark),
                      SizedBox(height: 8 * u),
                      Text('Connecte-toi pour apparaître au classement.',
                          textAlign: TextAlign.center, style: uiStyle(12 * u, color: MagicColors.textDim)),
                    ]),
                  ),
                )
              : ValueListenableBuilder<BoardInfo?>(
                  valueListenable: _moba ? _svc.mobaBoard : _svc.board,
                  builder: (context, b, _) {
                    if (b == null) {
                      return const Center(
                          child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
                    }
                    if (b.top.isEmpty) {
                      return Center(
                        child: Text('Personne n\'a encore joué en classée.',
                            style: uiStyle(12 * u, color: MagicColors.textDim)),
                      );
                    }
                    return ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: b.top.length,
                      itemBuilder: (context, i) => _boardRow(i, b.top[i], b.top[i].user == _svc.me),
                    );
                  },
                ),
        ),
      ),
    ]);
  }

  Widget _boardRow(int i, BoardEntry e, bool mine) {
    final u = widget.u;
    final tier = e.mobaTier >= 0 ? e.mobaTier.clamp(0, Ranks.tiers.length - 1) : Ranks.tierOf(e.rp);
    final rank = RankLabel.parse(e.rank);
    return Container(
      height: 30 * u,
      padding: EdgeInsets.symmetric(horizontal: 10 * u),
      decoration: BoxDecoration(
        gradient: mine ? const LinearGradient(colors: [Color(0x40D7B26A), Color(0x08D7B26A)]) : null,
        border: Border(
          left: BorderSide(color: mine ? MagicColors.gold : Colors.transparent, width: 2),
          bottom: const BorderSide(color: Color(0x0FFFFFFF)),
        ),
      ),
      child: Row(children: [
        SizedBox(
          width: 24 * u,
          child: Text('${i + 1}',
              style: titleStyle(11.5 * u, color: i < 3 ? MagicColors.goldLight : MagicColors.textDim, spacing: 0)),
        ),
        RankEmblem(tier: tier, size: 22 * u),
        SizedBox(width: 6 * u),
        Expanded(
          child: Text(e.user,
              overflow: TextOverflow.ellipsis,
              style:
                  uiStyle(12.5 * u, weight: FontWeight.w700, color: mine ? MagicColors.goldLight : MagicColors.text)),
        ),
        Text(e.mobaTier >= 0 ? e.rank.split(' · ').first.toUpperCase() : (rank.elo ? '${rank.points} ELO' : rank.short),
            style: capsStyle(9 * u, color: Color(tierColor(tier)), spacing: 0.8)),
      ]),
    );
  }

  static String _short(double v) {
    if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(1)} M';
    if (v >= 1e4) return '${(v / 1e3).toStringAsFixed(0)} k';
    return v.toStringAsFixed(0);
  }

  Widget _statTile(Glyph g, String label, String value, Color c) {
    final u = widget.u;
    return CustomPaint(
      foregroundPainter: FiligreePainter(color: MagicColors.gold, corners: false),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12 * u),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color.lerp(c, const Color(0xFF0C1220), 0.84)!, const Color(0xE6090D17)],
          ),
        ),
        child: Row(children: [
          Container(
            width: 34 * u,
            height: 34 * u,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: c.withOpacity(0.45)),
              gradient: RadialGradient(colors: [c.withOpacity(0.22), c.withOpacity(0.02)]),
            ),
            child: Center(child: GlyphIcon(g, size: 17 * u, color: c)),
          ),
          SizedBox(width: 10 * u),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value, style: titleStyle(20 * u, color: Colors.white, spacing: 0.5)),
                  ),
                  SizedBox(height: 2 * u),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(label, maxLines: 1, style: capsStyle(8 * u, spacing: 1.4))),
                ]),
          ),
        ]),
      ),
    );
  }
}

// =============================================================================
// RÉGLAGES

class SettingsTab extends StatelessWidget {
  final double u;
  final VoidCallback onEditServer;
  final VoidCallback onLogin;
  final VoidCallback onTutorial;
  final VoidCallback? onAdvancedTutorial;
  final String version;
  const SettingsTab({
    super.key,
    required this.u,
    required this.onEditServer,
    required this.onLogin,
    required this.onTutorial,
    this.onAdvancedTutorial,
    required this.version,
  });

  Future<void> _confirmDelete(BuildContext context, OnlineService svc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16112A),
        title: const Text('Supprimer ton compte ?', style: TextStyle(color: Colors.white)),
        content: const Text(
            'Ton compte, ton or, tes héros et ton rang seront effacés définitivement. Cette action est irréversible.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Supprimer', style: TextStyle(color: Color(0xFFE07070)))),
        ],
      ),
    );
    if (ok == true) svc.deleteAccount();
  }

  @override
  Widget build(BuildContext context) {
    final svc = OnlineService.I;
    final prof = svc.profile.value;
    final st = svc.state.value;
    final (stLabel, stColor) = switch (st) {
      NetState.online => ('EN LIGNE', MagicColors.success),
      NetState.connecting => ('CONNEXION…', const Color(0xFFE8C06A)),
      NetState.offline => ('HORS LIGNE', const Color(0xFF8C88A0)),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 12 * u),
      child: Column(children: [
        PageHeader(u: u, title: 'RÉGLAGES', subtitle: version.toUpperCase()),
        SizedBox(height: 10 * u),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionTitle('SERVEUR DE JEU', size: 10 * u),
                SizedBox(height: 8 * u),
                GlassPanel(
                  ornate: false,
                  padding: EdgeInsets.all(12 * u),
                  child: Row(children: [
                    GlyphIcon(Glyph.server, size: 22 * u, color: MagicColors.teal),
                    SizedBox(width: 12 * u),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(
                            width: 7 * u,
                            height: 7 * u,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: stColor,
                              boxShadow: [BoxShadow(color: stColor, blurRadius: 5)],
                            ),
                          ),
                          SizedBox(width: 5 * u),
                          Text(stLabel, style: capsStyle(8.5 * u, color: stColor, spacing: 1.4)),
                        ]),
                        SizedBox(height: 2 * u),
                        Text(Settings.server.isEmpty ? 'Non configuré (entraînement seulement)' : Settings.server,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: uiStyle(13 * u, weight: FontWeight.w600, color: Colors.white)),
                      ]),
                    ),
                    SizedBox(width: 8 * u),
                    MagicButton(
                        label: 'MODIFIER', glyph: Glyph.edit, secondary: true, height: 32 * u, onTap: onEditServer),
                  ]),
                ),
                SizedBox(height: 14 * u),
                SectionTitle('COMPTE', size: 10 * u),
                SizedBox(height: 8 * u),
                GlassPanel(
                  ornate: false,
                  padding: EdgeInsets.all(12 * u),
                  child: Row(children: [
                    GlyphIcon(Glyph.profile, size: 22 * u, color: MagicColors.gold),
                    SizedBox(width: 12 * u),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(prof?.user ?? 'Invité',
                            style: uiStyle(14 * u, weight: FontWeight.w700, color: Colors.white)),
                        Text(prof?.email ?? 'Crée un compte pour garder ta progression en ligne.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: uiStyle(11 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
                      ]),
                    ),
                    SizedBox(width: 8 * u),
                    prof != null
                        ? MagicButton(
                            label: 'SE DÉCONNECTER',
                            glyph: Glyph.logout,
                            secondary: true,
                            height: 32 * u,
                            onTap: svc.logout)
                        : MagicButton(label: 'SE CONNECTER', glyph: Glyph.login, height: 32 * u, onTap: onLogin),
                  ]),
                ),
                if (prof != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _confirmDelete(context, svc),
                      child: Text('Supprimer mon compte',
                          style: uiStyle(10.5 * u, color: const Color(0xFFE07070), weight: FontWeight.w600)),
                    ),
                  ),
                SizedBox(height: 10 * u),
                SectionTitle('COMMANDES', size: 10 * u),
                SizedBox(height: 6 * u),
                PercentSlider(
                    u: u,
                    label: 'TAILLE DES BOUTONS',
                    min: 0.85,
                    max: 1.2,
                    value: Settings.buttonScale,
                    onChanged: (v) => Settings.buttonScale = v),
                PercentSlider(
                    u: u,
                    label: 'SENSIBILITÉ DE VISÉE',
                    min: 0.6,
                    max: 1.5,
                    value: Settings.aimSensitivity,
                    onChanged: (v) => Settings.aimSensitivity = v),
                ChoiceRow(
                    u: u,
                    label: 'JOYSTICK',
                    options: const ['FLOTTANT', 'FIXE'],
                    value: Settings.fixedJoystick ? 1 : 0,
                    onChanged: (v) => Settings.fixedJoystick = v == 1),
                SettingSwitch(
                    u: u,
                    label: 'MODE GAUCHER',
                    help: 'Joystick à droite, boutons à gauche.',
                    value: Settings.leftHanded,
                    onChanged: (v) => Settings.leftHanded = v),
                SettingSwitch(
                    u: u,
                    label: 'VIBRATIONS',
                    help: 'Coups reçus et éliminations.',
                    value: Settings.haptics,
                    onChanged: (v) => Settings.haptics = v),
                SettingSwitch(
                    u: u,
                    label: 'AMÉLIORER AUTOMATIQUEMENT',
                    help: 'Si tu n\'as pas choisi après 6 s : ultime d\'abord, puis sort 1, 2 et 3.',
                    value: Settings.autoUpgrade,
                    onChanged: (v) => Settings.autoUpgrade = v),
              ]),
              ),
            ),
            SizedBox(width: 16 * u),
            Expanded(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SectionTitle('AUDIO', size: 10 * u),
                  SizedBox(height: 8 * u),
                  GlassPanel(
                    ornate: false,
                    padding: EdgeInsets.fromLTRB(12 * u, 6 * u, 12 * u, 6 * u),
                    child: Column(children: [
                      VolumeSlider(
                          u: u,
                          glyph: Glyph.volume,
                          label: 'GÉNÉRAL',
                          value: Settings.masterVolume,
                          onChanged: (v) => Settings.masterVolume = v),
                      VolumeSlider(
                          u: u,
                          glyph: Glyph.music,
                          label: 'MUSIQUE',
                          value: Settings.musicVolume,
                          onChanged: (v) => Settings.musicVolume = v),
                      VolumeSlider(
                          u: u,
                          glyph: Glyph.sparkle,
                          label: 'EFFETS',
                          value: Settings.sfxVolume,
                          onChanged: (v) => Settings.sfxVolume = v),
                    ]),
                  ),
                  SizedBox(height: 10 * u),
                  SectionTitle('AFFICHAGE', size: 10 * u),
                  SizedBox(height: 6 * u),
                  FpsSelector(u: u),
                  SizedBox(height: 6 * u),
                  ChoiceRow(
                      u: u,
                      label: 'ZOOM CAMÉRA',
                      options: const ['PROCHE', 'STANDARD', 'LARGE'],
                      value: Settings.cameraZoom,
                      onChanged: (v) => Settings.cameraZoom = v),
                  ChoiceRow(
                      u: u,
                      label: 'QUALITÉ GRAPHIQUE',
                      options: const ['BASSE', 'HAUTE'],
                      value: Settings.graphics,
                      onChanged: (v) => Settings.graphics = v,
                      help: 'Basse : sans effets persistants au sol ni lumières d\'ambiance.'),
                  SettingSwitch(
                      u: u,
                      label: 'MODE DALTONIEN',
                      help: 'Alliés en bleu, ennemis en orange.',
                      value: Settings.colorBlind,
                      onChanged: (v) => Settings.colorBlind = v),
                  SizedBox(height: 10 * u),
                  SectionTitle('CIBLAGE AUTOMATIQUE', size: 10 * u),
                  SizedBox(height: 6 * u),
                  TargetPrioritySelector(u: u),
                  SizedBox(height: 10 * u),
                  SectionTitle('AIDE', size: 10 * u),
                  SizedBox(height: 8 * u),
                  Row(children: [
                    Expanded(
                      child: MagicButton(
                          label: 'REVOIR LE TUTORIEL',
                          glyph: Glyph.guide,
                          secondary: true,
                          height: 34 * u,
                          onTap: onTutorial),
                    ),
                    if (onAdvancedTutorial != null) ...[
                      SizedBox(width: 8 * u),
                      Expanded(
                        child: MagicButton(
                            label: 'TUTORIEL AVANCÉ',
                            glyph: Glyph.play,
                            secondary: true,
                            height: 34 * u,
                            onTap: onAdvancedTutorial!),
                      ),
                    ],
                  ]),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Frame-rate cap for the whole game: 30 (battery), 60, 120 (fast phones).
class FpsSelector extends StatefulWidget {
  final double u;
  const FpsSelector({super.key, required this.u});

  @override
  State<FpsSelector> createState() => _FpsSelectorState();
}

class _FpsSelectorState extends State<FpsSelector> {
  static const _options = [(30, 'ÉCONOMIE'), (60, 'STANDARD'), (120, 'ULTRA')];

  void _pick(int fps) {
    if (fps == Settings.fps) return;
    setState(() => Settings.fps = fps);
    Settings.save();
    applyDisplayMode();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (fps, label) in _options) ...[
          if (fps != 30) SizedBox(width: 8 * u),
          Expanded(
            child: Pressable(
              onTap: () => _pick(fps),
              sound: Sfx.uiSelect,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 40 * u,
                decoration: BoxDecoration(
                  color: fps == Settings.fps ? const Color(0x33D7B26A) : const Color(0x66090D17),
                  borderRadius: BorderRadius.circular(6 * u),
                  border: Border.all(
                      color: fps == Settings.fps ? MagicColors.gold : MagicColors.line,
                      width: fps == Settings.fps ? 1.4 : 1),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$fps FPS',
                      style: uiStyle(14 * u,
                          weight: FontWeight.w700,
                          color: fps == Settings.fps ? MagicColors.goldLight : MagicColors.text)),
                  Text(label, style: capsStyle(7.5 * u, spacing: 1.2)),
                ]),
              ),
            ),
          ),
        ],
      ]),
      SizedBox(height: 5 * u),
      Row(children: [
        Expanded(child: Text('AFFICHER LES FPS EN PARTIE', style: capsStyle(9 * u, spacing: 1.4))),
        Transform.scale(
          scale: 0.8,
          child: Switch(
            value: Settings.showFps,
            activeColor: MagicColors.gold,
            onChanged: (v) {
              setState(() => Settings.showFps = v);
              Settings.save();
            },
          ),
        ),
      ]),
      Text(
        Settings.fps >= 120
            ? '120 FPS : pour les téléphones puissants à écran 120 Hz (consomme plus de batterie).'
            : Settings.fps <= 30
                ? '30 FPS : économise la batterie et chauffe moins.'
                : '60 FPS : le bon équilibre fluidité / batterie.',
        style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500),
      ),
    ]);
  }
}

/// Who auto-aim shoots first when several enemies are in reach.
class TargetPrioritySelector extends StatefulWidget {
  final double u;
  const TargetPrioritySelector({super.key, required this.u});

  @override
  State<TargetPrioritySelector> createState() => _TargetPrioritySelectorState();
}

class _TargetPrioritySelectorState extends State<TargetPrioritySelector> {
  static const _options = [(0, 'AUTO'), (1, '% PV LE + BAS'), (2, 'LE + PROCHE')];
  static const _help = [
    'Vise l\'ennemi le plus proche, reste sur celui que tu frappes et achève les ennemis presque morts.',
    'Vise l\'ennemi le plus entamé en proportion de sa vie.',
    'Vise l\'ennemi le plus proche de toi.',
  ];

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final cur = Settings.targetPriority;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (v, label) in _options) ...[
          if (v != 0) SizedBox(width: 8 * u),
          Expanded(
            child: Pressable(
              onTap: () {
                if (v == cur) return;
                setState(() => Settings.targetPriority = v);
                Settings.save();
              },
              sound: Sfx.uiSelect,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 32 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v == cur ? const Color(0x33D7B26A) : const Color(0x66090D17),
                  borderRadius: BorderRadius.circular(6 * u),
                  border: Border.all(color: v == cur ? MagicColors.gold : MagicColors.line, width: v == cur ? 1.4 : 1),
                ),
                child: Text(label,
                    style: uiStyle(11 * u,
                        weight: FontWeight.w700, color: v == cur ? MagicColors.goldLight : MagicColors.text)),
              ),
            ),
          ),
        ],
      ]),
      SizedBox(height: 5 * u),
      Text('${_help[cur]} Maintiens le bouton d\'attaque, puis glisse sur le portrait d\'un ennemi pour le verrouiller.',
          style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
    ]);
  }
}

/// Labelled on / off switch, saved on change.
class SettingSwitch extends StatefulWidget {
  final double u;
  final String label;
  final String? help;
  final bool value;
  final ValueChanged<bool> onChanged;
  const SettingSwitch(
      {super.key, required this.u, required this.label, this.help, required this.value, required this.onChanged});

  @override
  State<SettingSwitch> createState() => _SettingSwitchState();
}

class _SettingSwitchState extends State<SettingSwitch> {
  late bool _v = widget.value;

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.label, style: capsStyle(9 * u, spacing: 1.4)),
          if (widget.help != null)
            Text(widget.help!, style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ]),
      ),
      Transform.scale(
        scale: 0.8,
        child: Switch(
          value: _v,
          activeColor: MagicColors.gold,
          onChanged: (v) {
            setState(() => _v = v);
            widget.onChanged(v);
            Settings.save();
            Sound.I.play(Sfx.uiSelect);
          },
        ),
      ),
    ]);
  }
}

/// A row of exclusive choices (segmented), saved on change.
class ChoiceRow extends StatefulWidget {
  final double u;
  final String label;
  final List<String> options;
  final int value;
  final ValueChanged<int> onChanged;
  final String? help;
  const ChoiceRow(
      {super.key,
      required this.u,
      required this.label,
      required this.options,
      required this.value,
      required this.onChanged,
      this.help});

  @override
  State<ChoiceRow> createState() => _ChoiceRowState();
}

class _ChoiceRowState extends State<ChoiceRow> {
  late int _v = widget.value;

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 3 * u),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SizedBox(width: 92 * u, child: Text(widget.label, style: capsStyle(9 * u, spacing: 1.4))),
          for (var i = 0; i < widget.options.length; i++) ...[
            if (i > 0) SizedBox(width: 6 * u),
            Expanded(
              child: Pressable(
                onTap: () {
                  if (i == _v) return;
                  setState(() => _v = i);
                  widget.onChanged(i);
                  Settings.save();
                },
                sound: Sfx.uiSelect,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 28 * u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == _v ? const Color(0x33D7B26A) : const Color(0x66090D17),
                    borderRadius: BorderRadius.circular(6 * u),
                    border: Border.all(color: i == _v ? MagicColors.gold : MagicColors.line, width: i == _v ? 1.4 : 1),
                  ),
                  child: Text(widget.options[i],
                      style: uiStyle(10 * u,
                          weight: FontWeight.w700, color: i == _v ? MagicColors.goldLight : MagicColors.text)),
                ),
              ),
            ),
          ],
        ]),
        if (widget.help != null)
          Padding(
            padding: EdgeInsets.only(top: 3 * u),
            child: Text(widget.help!, style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
          ),
      ]),
    );
  }
}

/// Gold slider between [min] and [max], shown as a percentage, saved on
/// release.
class PercentSlider extends StatefulWidget {
  final double u;
  final String label;
  final double min, max, value;
  final ValueChanged<double> onChanged;
  const PercentSlider(
      {super.key,
      required this.u,
      required this.label,
      required this.min,
      required this.max,
      required this.value,
      required this.onChanged});

  @override
  State<PercentSlider> createState() => _PercentSliderState();
}

class _PercentSliderState extends State<PercentSlider> {
  late double _v = widget.value.clamp(widget.min, widget.max);

  double get _frac => (_v - widget.min) / (widget.max - widget.min);

  void _set(double x, double w) {
    final f = (x / w).clamp(0.0, 1.0);
    final v = ((widget.min + f * (widget.max - widget.min)) * 100 / 5).round() * 5 / 100;
    if (v == _v) return;
    setState(() => _v = v);
    widget.onChanged(v);
  }

  void _done() {
    Settings.save();
    Sound.I.play(Sfx.uiSelect);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2 * u),
      child: Row(children: [
        SizedBox(width: 92 * u, child: Text(widget.label, style: capsStyle(9 * u, spacing: 1.4))),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _set(d.localPosition.dx, w),
              onHorizontalDragUpdate: (d) => _set(d.localPosition.dx, w),
              onHorizontalDragEnd: (_) => _done(),
              onTapUp: (_) => _done(),
              child: SizedBox(
                height: 26 * u,
                child: Stack(alignment: Alignment.centerLeft, children: [
                  ThinBar(value: _frac, color: MagicColors.gold, height: 3 * u),
                  Positioned(
                    left: (w - 12 * u) * _frac,
                    child: Transform.rotate(
                      angle: math.pi / 4,
                      child: Container(
                        width: 12 * u,
                        height: 12 * u,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [MagicColors.goldLight, MagicColors.goldDark]),
                          border: Border.all(color: const Color(0xFF3E2E12)),
                          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 4)],
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            );
          }),
        ),
        SizedBox(width: 10 * u),
        SizedBox(
            width: 40 * u,
            child: Text('${(_v * 100).round()} %',
                textAlign: TextAlign.right, style: uiStyle(12 * u, weight: FontWeight.w700, color: MagicColors.text))),
      ]),
    );
  }
}

/// Gold volume slider (0..100). Applies and saves through [Sound].
class VolumeSlider extends StatefulWidget {
  final double u;
  final Glyph glyph;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  const VolumeSlider(
      {super.key,
      required this.u,
      required this.glyph,
      required this.label,
      required this.value,
      required this.onChanged});

  @override
  State<VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<VolumeSlider> {
  late double _v = widget.value.clamp(0.0, 1.0);

  void _set(double x, double w) {
    final v = ((x / w).clamp(0.0, 1.0) * 100).round() / 100;
    if (v == _v) return;
    setState(() => _v = v);
    widget.onChanged(v);
    Sound.I.volumesChanged();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4 * u),
      child: Row(children: [
        GlyphIcon(widget.glyph, size: 16 * u, color: _v == 0 ? MagicColors.textFaint : MagicColors.goldLight),
        SizedBox(width: 8 * u),
        SizedBox(width: 62 * u, child: Text(widget.label, style: capsStyle(9 * u, spacing: 1.4))),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _set(d.localPosition.dx, w),
              onHorizontalDragUpdate: (d) => _set(d.localPosition.dx, w),
              onHorizontalDragEnd: (_) => Sound.I.play(Sfx.uiSelect),
              onTapUp: (_) => Sound.I.play(Sfx.uiSelect),
              child: SizedBox(
                height: 26 * u,
                child: Stack(alignment: Alignment.centerLeft, children: [
                  ThinBar(value: _v, color: MagicColors.gold, height: 3 * u),
                  Positioned(
                    left: (w - 12 * u) * _v,
                    child: Transform.rotate(
                      angle: math.pi / 4,
                      child: Container(
                        width: 12 * u,
                        height: 12 * u,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [MagicColors.goldLight, MagicColors.goldDark]),
                          border: Border.all(color: const Color(0xFF3E2E12)),
                          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 4)],
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            );
          }),
        ),
        SizedBox(width: 10 * u),
        SizedBox(
            width: 30 * u,
            child: Text('${(_v * 100).round()}',
                textAlign: TextAlign.right, style: uiStyle(12 * u, weight: FontWeight.w700, color: MagicColors.text))),
      ]),
    );
  }
}

// =============================================================================
// Guide entries

class _GuideEntry {
  final String title;
  final String text;
  final Color color;
  final void Function(Canvas, Rect)? art;
  final Glyph? icon;
  const _GuideEntry(this.title, this.text, this.color, {this.art, this.icon});
}

/// Guide art: a team base (platform + fountain), scaled into [r].
void paintBaseIcon(Canvas c, Rect r) {
  c.save();
  c.translate(r.center.dx, r.center.dy + r.height * 0.06);
  c.scale(r.width / 560);
  BaseArt.platform(c, 0, 0, BaseArt.ownRgb, 1.2, active: true);
  BaseArt.fountain(c, 0, 0, BaseArt.ownRgb, 1.2, active: true);
  c.restore();
}

/// Guide art: the drake.
void paintDrakeIcon(Canvas c, Rect r) {
  c.save();
  c.translate(r.center.dx, r.center.dy);
  c.scale(r.width / 210);
  MonsterArt.paint(c, Monsters.wyrm.index, 0, 0, math.pi / 2, 0.5);
  c.restore();
}

String _pct(double v) => '${(v * 100).round()} %';

/// "1,5 s", "4 s".
String _secs(double v) => '${v == v.roundToDouble() ? v.round() : v.toString().replaceAll('.', ',')} s';

int _itemWhere(bool Function(ItemDef) f) {
  final i = Items.all.indexWhere(f);
  return i < 0 ? 0 : i;
}

final List<_GuideEntry> _guide = [
  const _GuideEntry(
    'Contrôles',
    "Joystick à gauche pour bouger. Touchez un sort pour viser automatiquement un ennemi à portée "
        "(le moins de PV par défaut, réglable), ou faites-le glisser pour viser vous-même. "
        "Maintenez l'attaque puis glissez sur un portrait pour verrouiller un ennemi. Glissez sur la croix pour annuler. "
        'Certains sorts se relancent (RELANCER). L\'attaque de base frappe une seule cible à portée.',
    Color(0xFF8C7CFF),
    icon: Glyph.hand,
  ),
  _GuideEntry(
    'La zone',
    'La carte reste entière jusqu\'à ${GameConfig.clock(GameConfig.zonePhases[0].wait)} (phase MOBA). Puis le '
        'brouillard arcanique se referme en ${GameConfig.zonePhases.length} phases, de plus en plus vite, autour du centre. '
        'Hors de la zone vous perdez des PV toutes les ${_secs(GameConfig.zoneDamageInterval)}. Le cercle pointillé '
        'montre la prochaine zone, une flèche au bord de l\'écran indique le chemin quand vous en êtes dehors.',
    Color(0xFFB24BFF),
    art: paintZoneIcon,
  ),
  _GuideEntry(
    'Bases',
    'Chaque équipe démarre dans sa base, au bord de la carte : une plateforme gardée par une fontaine. '
        'Une barrière empêche les ennemis d\'entrer et arrête leurs tirs ; la fontaine foudroie tout ennemi à moins de '
        '${GameConfig.fountainRange.round()} unités (${_pct(GameConfig.fountainDamage)} de ses PV max par tir, '
        'deux tirs par seconde). Dans ta base, tu récupères ${_pct(GameConfig.baseRegen)} de tes PV et de ton mana '
        'par seconde, tu ne peux pas être touché et tu peux acheter même en combat. Tu réapparais dans ta base. '
        'À ${GameConfig.clock(GameConfig.respawnCutoff)} (${GameConfig.clock(GameConfig.respawnCutoff * 0.5)} en partie '
        'rapide), les bases s\'éteignent : fin des réapparitions, place au battle royale.',
    const Color(0xFF6CC8FF),
    art: paintBaseIcon,
  ),
  _GuideEntry(
    'Retour à la base',
    'Le bouton maison (touche B au clavier) te ramène à ta base après ${_secs(GameConfig.recallTime)} immobile : '
        'bouger, lancer un sort ou subir des dégâts l\'annule. Pratique après un combat pour te soigner, acheter '
        'et revenir. Indisponible une fois les bases éteintes.',
    const Color(0xFF8FD8FF),
    icon: Glyph.home,
  ),
  _GuideEntry(
    'Le drake',
    'Au centre de la carte, le drake apparaît à ${GameConfig.drakeTimes.map(GameConfig.clock).join(', ')} '
        '(deux fois plus tôt en partie rapide), plus fort à chaque fois ; s\'il n\'a pas été tué, il évolue. '
        'Quand il meurt, tous ceux qui l\'ont combattu (frappé ou été frappés) sans mourir pendant le combat, '
        'quelle que soit leur équipe, gagnent son bonus pour toute la partie, et les bonus s\'additionnent : '
        '${Monsters.drakeBuffNames[0]} (${Monsters.drakeBuffDescriptions[0]}), puis '
        '${Monsters.drakeBuffNames[1]} (${Monsters.drakeBuffDescriptions[1]}), enfin ${Monsters.drakeBuffNames[2]} '
        '(${Monsters.drakeBuffDescriptions[2]}). Il est annoncé 30 s avant. Les camps de la jungle sont plus forts '
        'et plus riches vers le centre : lisière près des bases, sous-bois, puis cœur.',
    const Color(0xFFC07CFF),
    art: paintDrakeIcon,
  ),
  _GuideEntry(
    'Or & boutique',
    "Tout s'achète avec l'or : créatures de la jungle, éliminations, coffres, tas d'or et un revenu passif. "
        "Les composants se combinent en objets complets (${ShopItems.slots} emplacements). L'objet suivant de ton build s'affiche "
        "à gauche : touche-le pour l'acheter, hors combat (ou dans ta base). Le sac ouvre la boutique complète (achat, vente). "
        'Prépare ton build par héros dans l\'onglet BUILD.',
    const Color(0xFFFFD45C),
    art: (c, r) => ShopIcons.paint(c, r, 6),
  ),
  _GuideEntry(
    'Les Échos',
    "Chaque joueur éliminé laisse un écho de sa magie. Ramassez-le : vous gagnez une utilisation "
        "unique de son ultime, dans un 5e emplacement. Volez l'ultime de vos ennemis !",
    const Color(0xFFC77DFF),
    art: (c, r) => SpellIcons.paintEcho(c, r, Spells.meteorRain.index),
  ),
  _GuideEntry(
    "Pierres d'écho",
    'Des pierres runiques parsèment la carte. Restez ${_secs(GameConfig.runestoneChannel)} à côté pour révéler '
        'pendant ${_secs(GameConfig.scanDuration)} tous les ennemis dans un grand rayon, pour toute votre équipe. '
        'Chaque pierre se recharge en ${_secs(GameConfig.runestoneCooldown)}.',
    Color(0xFF5CF2E6),
    art: paintRunestoneIcon,
  ),
  _GuideEntry(
    'Buissons & vision',
    "Caché dans un buisson, vous êtes invisible, sauf pour un ennemi collé à vous ou dans le même buisson. "
        "Les murs et rochers bloquent la vue : ce que votre équipe ne voit pas, le serveur ne l'envoie pas.",
    const Color(0xFF6BDB7B),
    art: (c, r) => SpellIcons.paint(c, r, Spells.bloom.index),
  ),
  _GuideEntry(
    'Équipes & réanimation',
    'En Duos (${GameMode.duos.teamCount} équipes de ${GameMode.duos.teamSize}) et en Escouades '
        '(${GameMode.squads.teamCount} équipes de ${GameMode.squads.teamSize}), un allié tombé à 0 PV est à terre '
        'pendant ${_secs(GameConfig.downedDuration)}. Restez ${_secs(GameConfig.reviveTime)} près de lui '
        'pour le relever. Éliminé, il laisse un écho : restez ${_secs(GameConfig.rallyTime)} sur l\'écho pour le '
        'rallier (une fois par partie, un coup reçu remet à zéro). Un ennemi qui porte déjà un écho le détruit en '
        "${_secs(GameConfig.rallyDenyTime)}. L'équipe gagne tant qu'un membre est debout. "
        "L'expérience (monstres, éliminations) est partagée avec toute l'équipe, où qu'elle soit : "
        "${(GameConfig.teamXpShare[2] * 100).round()} % chacun en Duos, ${(GameConfig.teamXpShare[4] * 100).round()} % "
        'chacun en Escouades.',
    const Color(0xFFFF6B8B),
    art: (c, r) => ItemIcons.paint(c, r, _itemWhere((i) => i.effect == ConsumableEffect.heal)),
  ),
  _GuideEntry(
    'Passifs & ultimes',
    'Chaque héros a un passif unique : brûlure, gel, sève, exécution, runes, tir lointain, camouflage, '
        'trophées, geôlier, ricochet, rage de sang, écho du vide. '
        "Les trois sorts sont connus dès le départ ; l'ultime se débloque au niveau ${Levels.ultRankLevel(1)}. "
        'Son délai en secondes raccourcit quand tu infliges ou subis des dégâts.',
    const Color(0xFFFF9F43),
    art: (c, r) => SpellIcons.paint(c, r, Spells.earthquake.index),
  ),
  _GuideEntry(
    'Rôles',
    'Assassin (Umbra) : chaque élimination réinitialise Pas de l\'ombre, il enchaîne les cibles. '
        'Tank (Brann) : subit toujours ${(Heroes.brann.damageReduction * 100).round()} % de dégâts en moins et protège son équipe. '
        "Infiltratrice (Vesper) : invisible hors combat, pièges cachés, doubles illusoires et nuée d'ombre qui aveugle.",
    const Color(0xFFE05A9A),
    art: (c, r) => SpellIcons.paint(c, r, Spells.mirage.index),
  ),
  _GuideEntry(
    'Augment signature',
    'Au niveau ${GameConfig.signatureLevel}, ton héros obtient son augment signature : un bonus unique qui '
        'renforce son style de jeu jusqu\'à la fin de la partie.',
    const Color(0xFFFFC94D),
    art: (c, r) => ItemIcons.paint(c, r, Items.indexOf(Items.augPower)),
  ),
  _GuideEntry(
    'Mana',
    'Les trois sorts coûtent du mana (barre bleue, coût affiché sous le bouton). Il se régénère, '
        'deux fois plus vite hors combat.',
    const Color(0xFF3D7BFF),
    art: (c, r) => ItemIcons.paint(c, r, Items.indexOf(Items.manaPotion)),
  ),
  _GuideEntry(
    'Vie',
    'Après ${GameConfig.hpRegenDelay.round()} s sans subir de dégâts, ta vie se régénère toute seule '
        '(${(GameConfig.hpRegenRate * 100).toStringAsFixed(1).replaceAll('.', ',')} % de tes PV max par seconde). '
        'Décroche d\'un combat pour te refaire une santé.',
    const Color(0xFF5CDC6A),
    art: (c, r) => ItemIcons.paint(c, r, Items.indexOf(Items.augRegen)),
  ),
  _GuideEntry(
    'Farmer ou combattre ?',
    "En début de partie, la jungle rapporte plus que les combats : farme pour prendre de l'or et "
        "des niveaux. Dès ${GameConfig.clock(GameConfig.midGameStart)}, les éliminations valent bien plus. Un ennemi de deux niveaux de plus est dangereux. "
        'Après une élimination, tu es révélé à tous pendant ${_secs(GameConfig.killRevealTime)} (Écho de mort).',
    Color(0xFFFF4D5E),
    icon: Glyph.warning,
  ),
  _GuideEntry(
    'Réapparition et primes',
    'Jusqu\'à ${GameConfig.clock(GameConfig.respawnCutoff)} (${GameConfig.clock(GameConfig.respawnCutoff * 0.5)} en partie rapide), '
        'chaque mort te fait réapparaître dans ta base après ${_secs(GameConfig.respawnDelay)}, protégé ${_secs(GameConfig.spawnShield)} '
        'tant que tu n\'attaques pas. Ensuite, chaque mort est définitive. Un kill rapporte or et XP selon la forme de la '
        'victime : jusqu\'à x${GameConfig.killFormStreak.last.toStringAsFixed(1).replaceAll('.', ',')} sur un joueur en série, '
        'jusqu\'à x${GameConfig.killFormDeaths.last.toStringAsFixed(1).replaceAll('.', ',')} sur un joueur qui enchaîne les morts, '
        'et moitié moins si tu tues la même personne deux fois en ${_secs(GameConfig.repeatKillWindow)}.',
    const Color(0xFFFFC94D),
    icon: Glyph.warning,
  ),
];
