import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../audio/sound.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'glyphs.dart';
import 'match_stats.dart';
import 'moba_ui.dart';
import 'theme.dart';

/// Post-match rewards: placement, gold, LP and the rank crest (with a
/// promotion / demotion animation when the rank changed).
class ResultView extends StatefulWidget {
  final ResultInfo result;
  final VoidCallback onClose;
  const ResultView({super.key, required this.result, required this.onClose});

  @override
  State<ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<ResultView> with TickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))
    ..forward();
  late final Ticker _ticker = createTicker((d) => ambientTick(_t, d));
  final ValueNotifier<double> _t = ValueNotifier(0);

  late final RankLabel _before = RankLabel.parse(widget.result.before);
  late final RankLabel _after = RankLabel.parse(widget.result.after);
  bool get _changed => widget.result.ranked && !_after.unranked && _before.step != _after.step;
  bool get _promoted => _after.step > _before.step;

  /// 5v5: the division changed.
  bool get _mobaChanged {
    final b = widget.result.mobaBefore, a = widget.result.mobaAfter;
    return widget.result.ranked && b != null && a != null && (b.tier != a.tier || b.division != a.division);
  }

  @override
  void initState() {
    super.initState();
    _ticker.start();
    if (widget.result.ranked && widget.result.lp > 0) {
      Future<void>.delayed(Duration(milliseconds: _changed || _mobaChanged ? 1500 : 900), () {
        if (mounted) Sound.I.play(Sfx.uiRankUp);
      });
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  double _iv(double from, double to, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((_a.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final size = MediaQuery.sizeOf(context);
    final u = (size.height / 400).clamp(0.8, 1.3).toDouble();
    final win = r.moba ? r.won : r.placement == 1;
    final accent = win ? MagicColors.gold : (!r.moba && r.placement <= 3 ? MagicColors.teal : MagicColors.violet);
    final title = win
        ? 'VICTOIRE'
        : r.moba
            ? (r.abandoned ? 'PARTIE ABANDONNÉE' : 'DÉFAITE')
            : (r.placement <= 3 ? 'TOP ${r.placement}' : 'FIN DE PARTIE');
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: _a,
        builder: (context, _) {
          return Stack(fit: StackFit.expand, children: [
            RepaintBoundary(child: CustomPaint(painter: _ResultBack(_t, accent))),
            SafeArea(
              child: Column(children: [
                SizedBox(height: 14 * u),
                Opacity(
                  opacity: _iv(0, 0.12),
                  child: Text(r.ranked ? 'PARTIE CLASSÉE TERMINÉE' : 'PARTIE TERMINÉE',
                      style: capsStyle(10 * u, color: MagicColors.textDim, spacing: 4 * u)),
                ),
                SizedBox(height: 6 * u),
                Transform.scale(
                  scale: 1.25 - 0.25 * _iv(0, 0.2, Curves.easeOutBack),
                  child: Opacity(
                    opacity: _iv(0, 0.15),
                    child: GoldText(title,
                        style: titleStyle(38 * u, spacing: 9 * u)
                            .copyWith(shadows: [Shadow(color: accent.withOpacity(0.6), blurRadius: 26)]),
                        colors: win
                            ? const [Color(0xFFFFFBEA), Color(0xFFF0D088), Color(0xFFB08236)]
                            : [Colors.white, Color.lerp(accent, Colors.white, 0.5)!, accent]),
                  ),
                ),
                SizedBox(height: 4 * u),
                Opacity(
                  opacity: _iv(0.08, 0.22),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const GoldDivider(width: 70),
                    SizedBox(width: 10 * u),
                    if (r.moba)
                      Text('ARÈNE 5C5 · ${r.ranked ? 'CLASSÉE' : 'NORMALE'}',
                          style: capsStyle(10 * u, color: MagicColors.text, spacing: 2.4))
                    else ...[
                      Text('#${r.placement}', style: titleStyle(18 * u, color: Colors.white, spacing: 1)),
                      Text('  SUR ${r.places}', style: capsStyle(10 * u, color: MagicColors.textDim, spacing: 2)),
                    ],
                    SizedBox(width: 10 * u),
                    const GoldDivider(width: 70),
                  ]),
                ),
                Expanded(
                  child: Center(
                    child:
                        Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                      if (MatchStats.last != null) ...[_statsCard(u, MatchStats.last!, accent), SizedBox(width: 18 * u)],
                      _goldCard(u),
                      if (r.ranked) ...[
                        SizedBox(width: 18 * u),
                        r.moba && r.mobaAfter != null ? _mobaRankCard(u) : _rankCard(u),
                      ],
                    ]),
                  ),
                ),
                Opacity(
                  opacity: _iv(0.55, 0.75),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(
                      width: 200 * u,
                      child: MagicButton(
                          label: 'CONTINUER', height: 42 * u, secondary: true, sound: Sfx.uiConfirm, onTap: widget.onClose),
                    ),
                    if (OnlineService.I.isLeader) ...[
                      SizedBox(width: 12 * u),
                      SizedBox(
                        width: 200 * u,
                        child: MagicButton(
                            label: 'REJOUER',
                            height: 42 * u,
                            sound: Sfx.uiConfirm,
                            onTap: () {
                              widget.onClose();
                              OnlineService.I.search();
                            }),
                      ),
                    ],
                  ]),
                ),
                SizedBox(height: 16 * u),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _cardShell(double u, double w, double h, Color accent, Widget child, double appear) {
    return Opacity(
      opacity: appear,
      child: Transform.translate(
        offset: Offset(0, 24 * (1 - appear)),
        child: SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            foregroundPainter: FiligreePainter(color: accent, opacity: 1.2),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.lerp(accent, const Color(0xFF0C1220), 0.82)!, const Color(0xF0080B14)],
                ),
                boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 20, offset: Offset(0, 8))],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  /// Kills, damage and damage by spell of the match.
  Widget _statsCard(double u, MatchStats st, Color accent) {
    return _cardShell(
      u,
      270 * u,
      190 * u,
      accent,
      Padding(
        padding: EdgeInsets.fromLTRB(12 * u, 10 * u, 12 * u, 8 * u),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(children: [
                Text('${st.kills}', style: titleStyle(22 * u, color: Colors.white, spacing: 1)),
                Text('ÉLIMINATIONS', style: capsStyle(8 * u, spacing: 1.6)),
              ]),
            ),
            Expanded(
              child: Column(children: [
                Text('${st.damage.round()}', style: titleStyle(22 * u, color: Colors.white, spacing: 1)),
                Text('DÉGÂTS', style: capsStyle(8 * u, spacing: 1.6)),
              ]),
            ),
          ]),
          SizedBox(height: 8 * u),
          SpellBreakdown(u: u, bySpell: st.bySpell, accent: accent, max: 4, width: 246),
        ]),
      ),
      _iv(0.06, 0.25),
    );
  }

  Widget _goldCard(double u) {
    final g = (widget.result.gold * _iv(0.25, 0.55)).round();
    return _cardShell(
      u,
      170 * u,
      190 * u,
      MagicColors.gold,
      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('BUTIN', style: capsStyle(9 * u, color: MagicColors.textDim, spacing: 2.4)),
        SizedBox(height: 10 * u),
        Transform.rotate(angle: (1 - _iv(0.2, 0.5)) * math.pi, child: GoldCoin(size: 56 * u)),
        SizedBox(height: 10 * u),
        GoldText('+$g', style: titleStyle(28 * u, spacing: 1)),
        Text('OR', style: capsStyle(10 * u, color: MagicColors.goldLight, spacing: 3)),
      ]),
      _iv(0.12, 0.3),
    );
  }

  Widget _rankCard(double u) {
    final r = widget.result;
    final after = _after;
    final before = _before;
    final lpUp = r.lp >= 0;
    final lpColor = lpUp ? MagicColors.success : MagicColors.danger;
    // LP bar: from the old points to the new ones (wrapping on a rank change)
    final p = _iv(0.35, 0.7);
    double bar;
    if (!_changed) {
      bar = (before.points + (after.points - before.points) * p) / 100;
    } else if (_promoted) {
      bar = p < 0.5 ? (before.points + (100 - before.points) * p * 2) / 100 : after.points / 100 * (p - 0.5) * 2;
    } else {
      bar = p < 0.5 ? before.points / 100 * (1 - p * 2) : 1 - (1 - after.points / 100) * (p - 0.5) * 2;
    }
    final swap = _iv(0.45, 0.62);
    final burst = _changed ? math.sin(swap * math.pi) : 0.0;
    final shown = _changed && swap > 0.5 ? after : before;
    final tierColor = Color(tierColorOf(shown));
    return _cardShell(
      u,
      260 * u,
      190 * u,
      tierColor,
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 16 * u),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(
              _changed
                  ? (_promoted && swap > 0.5 ? 'PROMOTION !' : (!_promoted && swap > 0.5 ? 'RELÉGATION' : 'RANG'))
                  : 'RANG',
              style: capsStyle(9 * u, color: _changed && swap > 0.5 ? tierColor : MagicColors.textDim, spacing: 2.4)),
          SizedBox(height: 4 * u),
          SizedBox(
            width: 84 * u,
            height: 84 * u,
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              if (burst > 0)
                Transform.scale(
                  scale: 1 + burst * 0.8,
                  child: Container(
                    width: 84 * u,
                    height: 84 * u,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        Colors.white.withOpacity(0.7 * burst),
                        tierColor.withOpacity(0.4 * burst),
                        tierColor.withOpacity(0),
                      ]),
                    ),
                  ),
                ),
              Transform.scale(
                scale: _changed ? (swap < 0.5 ? 1 - swap * 0.6 : 0.7 + (swap - 0.5) * 0.6 + 0.12 * burst) : 1,
                child: RankEmblem(tier: shown.tier, size: 84 * u, time: _t),
              ),
            ]),
          ),
          SizedBox(height: 4 * u),
          Text(shown.short, style: titleStyle(15 * u, color: tierColor, spacing: 2)),
          SizedBox(height: 8 * u),
          _LpBar(value: bar.clamp(0.0, 1.0), color: tierColor, height: 5 * u),
          SizedBox(height: 5 * u),
          Row(children: [
            Text(after.elo ? after.pointsLabel : '${(bar.clamp(0.0, 1.0) * 100).round()} / 100 PL',
                style: uiStyle(10.5 * u, weight: FontWeight.w600, color: MagicColors.textDim)),
            const Spacer(),
            Opacity(
              opacity: _iv(0.3, 0.45),
              child: Text('${lpUp ? '+' : ''}${r.lp} PL',
                  style: uiStyle(15 * u, weight: FontWeight.w700, color: lpColor, spacing: 0.6)),
            ),
          ]),
        ]),
      ),
      _iv(0.2, 0.38),
    );
  }

  /// 5v5 rank: emblem, division, marks; the mark won or lost.
  Widget _mobaRankCard(double u) {
    final r = widget.result;
    final before = r.mobaBefore ?? r.mobaAfter!;
    final after = r.mobaAfter!;
    final changed = _mobaChanged;
    final up = after.steps > before.steps;
    final swap = _iv(0.45, 0.62);
    final burst = changed ? math.sin(swap * math.pi) : 0.0;
    final shown = swap > 0.5 ? after : before;
    final color = Color(tierColor(shown.tier));
    final (note, noteColor) = r.lp > 0
        ? ('+1 MARQUE', MagicColors.success)
        : r.lp < 0
            ? ('−1 MARQUE', MagicColors.danger)
            : r.won
                ? ('RANG INCHANGÉ', MagicColors.textDim)
                : r.shield
                    ? ('BOUCLIER : MARQUE PROTÉGÉE', MagicColors.teal)
                    : ('AUCUNE MARQUE PERDUE', MagicColors.textDim);
    return _cardShell(
      u,
      260 * u,
      190 * u,
      color,
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 16 * u),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(changed && swap > 0.5 ? (up ? 'PROMOTION !' : 'RELÉGATION') : 'RANG 5C5',
              style: capsStyle(9 * u, color: changed && swap > 0.5 ? color : MagicColors.textDim, spacing: 2.4)),
          SizedBox(height: 4 * u),
          SizedBox(
            width: 78 * u,
            height: 78 * u,
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              if (burst > 0)
                Transform.scale(
                  scale: 1 + burst * 0.8,
                  child: Container(
                    width: 78 * u,
                    height: 78 * u,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        Colors.white.withOpacity(0.7 * burst),
                        color.withOpacity(0.4 * burst),
                        color.withOpacity(0),
                      ]),
                    ),
                  ),
                ),
              RankEmblem(tier: shown.tier.clamp(0, 7), size: 78 * u, time: _t),
            ]),
          ),
          SizedBox(height: 4 * u),
          Text(shown.short.toUpperCase(), style: titleStyle(15 * u, color: color, spacing: 2)),
          SizedBox(height: 8 * u),
          SizedBox(
              height: 14 * u,
              child: Center(
                  child: MarksRow(
                      rank: shown, size: 9 * u, appear: shown == after && up && !changed ? _iv(0.5, 0.7) : 1))),
          SizedBox(height: 8 * u),
          Opacity(
            opacity: _iv(0.3, 0.45),
            child: Text(note, style: uiStyle(13 * u, weight: FontWeight.w700, color: noteColor, spacing: 0.8)),
          ),
          if (r.shieldEarned) ...[
            SizedBox(height: 3 * u),
            Opacity(
              opacity: _iv(0.5, 0.65),
              child: Text('SÉRIE DE VICTOIRES : BOUCLIER GAGNÉ',
                  style: capsStyle(7.5 * u, color: MagicColors.teal, spacing: 1.2)),
            ),
          ],
        ]),
      ),
      _iv(0.2, 0.38),
    );
  }

  static int tierColorOf(RankLabel r) => tierColor(r.tier);
}

class _LpBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  const _LpBar({required this.value, required this.color, required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: const Color(0x26FFFFFF),
        borderRadius: BorderRadius.circular(height),
        border: Border.all(color: const Color(0x14FFFFFF)),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height),
            gradient: LinearGradient(colors: [color.withOpacity(0.6), Color.lerp(color, Colors.white, 0.4)!]),
            boxShadow: [BoxShadow(color: color.withOpacity(0.6), blurRadius: 6)],
          ),
        ),
      ),
    );
  }
}

class _ResultBack extends CustomPainter {
  final ValueNotifier<double> time;
  final Color accent;
  _ResultBack(this.time, this.accent) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = const Color(0xF205070C));
    final c = Offset(size.width / 2, size.height * 0.5);
    final big = math.max(size.width, size.height);
    canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, big * 0.6,
              [accent.withOpacity(0.22), accent.withOpacity(0.05), accent.withOpacity(0)], const [0, 0.45, 1]));
    final ray = Paint();
    for (var i = 0; i < 18; i++) {
      final a = i * math.pi / 9 + t * 0.04;
      final w = i.isEven ? 0.05 : 0.025;
      ray.shader = ui.Gradient.radial(
          c, big * 0.7, [accent.withOpacity(0), accent.withOpacity(0.09), accent.withOpacity(0)], const [0.08, 0.3, 1]);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + math.cos(a - w) * big, c.dy + math.sin(a - w) * big)
            ..lineTo(c.dx + math.cos(a + w) * big, c.dy + math.sin(a + w) * big)
            ..close(),
          ray);
    }
    final p = Paint();
    for (var k = 0; k < 40; k++) {
      final seed = k * 7919 + 31;
      final x = (seed % 1000) / 1000 * size.width;
      final sp = 12 + (seed % 9) * 3.0;
      final y = size.height - ((t * sp + (seed % 613)) % (size.height + 20));
      p.color = (k.isEven ? MagicColors.goldLight : accent).withOpacity(0.25 + 0.25 * math.sin(t * 2 + k));
      canvas.drawCircle(Offset(x, y), 0.8 + (k % 3) * 0.5, p);
    }
  }

  @override
  bool shouldRepaint(covariant _ResultBack oldDelegate) => oldDelegate.accent != accent;
}

/// Invitation card that slides down from the top.
class InviteCard extends StatelessWidget {
  final String from;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  const InviteCard({super.key, required this.from, required this.onAccept, required this.onDecline});

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: SizedBox(
        width: 430,
        child: GlassPanel(
          accent: MagicColors.teal,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(colors: [Color(0x5558B9B0), Color(0x0858B9B0)]),
                border: Border.all(color: MagicColors.teal.withOpacity(0.7)),
              ),
              child: const Center(child: GlyphIcon(Glyph.users2, size: 26, color: Color(0xFFCFF7F2))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('INVITATION DE GROUPE', style: capsStyle(9.5, color: MagicColors.teal, spacing: 2.4)),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: from, style: uiStyle(16, weight: FontWeight.w700, color: Colors.white)),
                    TextSpan(
                        text: ' t\'invite dans son groupe.',
                        style: uiStyle(14, color: MagicColors.textDim, weight: FontWeight.w500)),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: MagicButton(label: 'REFUSER', secondary: true, height: 34, onTap: onDecline)),
                  const SizedBox(width: 10),
                  Expanded(
                      child: MagicButton(
                          label: 'REJOINDRE', glyph: Glyph.check, height: 34, sound: Sfx.uiConfirm, onTap: onAccept)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Toast content (dark plate, accent edge, glyph).
class ToastCard extends StatelessWidget {
  final String text;
  final bool error;
  const ToastCard({super.key, required this.text, required this.error});

  @override
  Widget build(BuildContext context) {
    final c = error ? MagicColors.danger : MagicColors.gold;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 16, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: LinearGradient(colors: [Color.lerp(c, const Color(0xFF0C1220), 0.8)!, const Color(0xF20A0E18)]),
        border: Border(
          left: BorderSide(color: c, width: 3),
          top: BorderSide(color: c.withOpacity(0.25)),
          right: BorderSide(color: c.withOpacity(0.25)),
          bottom: BorderSide(color: c.withOpacity(0.25)),
        ),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Row(children: [
        GlyphIcon(error ? Glyph.warning : Glyph.info, size: 18, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: uiStyle(14, weight: FontWeight.w600, color: MagicColors.text))),
      ]),
    );
  }
}
