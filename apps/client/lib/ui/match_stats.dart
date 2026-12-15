import 'package:flutter/material.dart';
import 'package:game_core/data.dart';

import '../game/art/icons.dart';
import '../game/match_controller.dart';
import '../game/palette.dart';
import '../game/portrait_cache.dart';
import 'theme.dart';
import 'widgets.dart';

/// Stats of the last match played (kept for the online result screen).
class MatchStats {
  final int hero;
  final int kills;
  final double damage;
  final Map<int, double> bySpell;
  const MatchStats({required this.hero, required this.kills, required this.damage, required this.bySpell});

  static MatchStats? last;
}

/// Round icon of a damage source: spell icon, flame (burn), crystal...
Widget sourceIcon(int spell, double size) => SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: CustomPaint(
          painter: FnPainter((c, r) {
            if (spell >= 0 && spell < Spells.all.length) {
              SpellIcons.paint(c, r, spell);
            } else {
              c.drawCircle(r.center, r.width / 2, Paint()..color = const Color(0xFF1A1226));
              final col = switch (spell) {
                -2 => const Color(0xFFFF8A3D),
                -1 => const Color(0xFFB98CFF),
                _ => const Color(0xFFE8A93A),
              };
              c.drawCircle(r.center, r.width * 0.22, Paint()..color = col);
            }
          }),
        ),
      ),
    );

/// Hero portrait in a coloured ring.
Widget portraitIcon(int hero, double size, Color ring) => SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: FnPainter((c, r) => PortraitCache.medallion(c, r.center, r.width / 2 - 1.5, hero, ring)),
      ),
    );

/// Damage dealt by spell, as bars (top [max] sources).
class SpellBreakdown extends StatelessWidget {
  final double u;
  final Map<int, double> bySpell;
  final Color accent;
  final int max;
  final double width;
  const SpellBreakdown(
      {super.key, required this.u, required this.bySpell, required this.accent, this.max = 5, this.width = 260});

  @override
  Widget build(BuildContext context) {
    final rows = bySpell.entries.where((e) => e.value >= 1).toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = rows.isEmpty ? 1.0 : rows.first.value;
    return SizedBox(
      width: width * u,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('DÉGÂTS PAR SORT', style: capsStyle(8.5 * u, spacing: 1.8)),
        SizedBox(height: 5 * u),
        if (rows.isEmpty)
          Text('Aucun dégât infligé aux héros.',
              style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        for (final e in rows.take(max))
          Padding(
            padding: EdgeInsets.only(bottom: 4 * u),
            child: Row(children: [
              sourceIcon(e.key, 18 * u),
              SizedBox(width: 6 * u),
              SizedBox(
                width: 92 * u,
                child: Text(damageSourceName(e.key),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(10.5 * u, weight: FontWeight.w600, color: MagicColors.text)),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3 * u),
                  child: LinearProgressIndicator(
                    value: (e.value / top).clamp(0.0, 1.0),
                    minHeight: 6 * u,
                    backgroundColor: const Color(0x22FFFFFF),
                    valueColor: AlwaysStoppedAnimation(accent),
                  ),
                ),
              ),
              SizedBox(width: 6 * u),
              SizedBox(
                width: 40 * u,
                child: Text('${e.value.round()}',
                    textAlign: TextAlign.right,
                    style: uiStyle(10.5 * u, weight: FontWeight.w700, color: Colors.white)),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// Who took me down: the killer, then each source with its spells.
class DeathRecapView extends StatelessWidget {
  final double u;
  final DeathRecap recap;
  final double width;
  const DeathRecapView({super.key, required this.u, required this.recap, this.width = 300});

  @override
  Widget build(BuildContext context) {
    final r = recap;
    return SizedBox(
      width: width * u,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          if (r.killerHero >= 0) ...[portraitIcon(r.killerHero, 26 * u, TeamColors.enemy), SizedBox(width: 8 * u)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ÉLIMINÉ PAR', style: capsStyle(8 * u, spacing: 1.8)),
              Text(r.killer >= 0 ? r.killerName : (r.sources.isNotEmpty ? r.sources.first.name : 'Inconnu'),
                  maxLines: 2,
                  softWrap: true,
                  style: uiStyle(13 * u, weight: FontWeight.w800, color: Colors.white)),
            ]),
          ),
          Text('${r.total.round()} dégâts en ${MatchController.recapWindow.round()} s',
              style: uiStyle(9.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ]),
        SizedBox(height: 6 * u),
        for (final src in r.sources.take(3))
          Padding(
            padding: EdgeInsets.only(bottom: 4 * u),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              if (src.hero >= 0)
                portraitIcon(src.hero, 18 * u, TeamColors.enemy)
              else
                sourceIcon(src.spells.keys.first, 18 * u),
              SizedBox(width: 6 * u),
              // full source name (e.g. "Créatures et pièges"), wraps if long
              ConstrainedBox(
                constraints: BoxConstraints(minWidth: 70 * u, maxWidth: 128 * u),
                child: Text(src.name,
                    maxLines: 2,
                    softWrap: true,
                    style: uiStyle(10.5 * u, weight: FontWeight.w700, color: MagicColors.text)),
              ),
              SizedBox(width: 4 * u),
              Expanded(
                child: Wrap(spacing: 6 * u, runSpacing: 2 * u, children: [
                  for (final sp in (src.spells.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(3))
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      sourceIcon(sp.key, 13 * u),
                      SizedBox(width: 3 * u),
                      Text('${sp.value.round()}',
                          style: uiStyle(9.5 * u, color: MagicColors.textDim, weight: FontWeight.w600)),
                    ]),
                ]),
              ),
              SizedBox(width: 4 * u),
              SizedBox(
                width: 34 * u,
                child: Text('${src.total.round()}',
                    textAlign: TextAlign.right, style: uiStyle(11 * u, weight: FontWeight.w800, color: Colors.white)),
              ),
            ]),
          ),
        if (r.sources.isEmpty)
          Text('Aucun dégât enregistré.', style: uiStyle(10 * u, color: MagicColors.textDim)),
      ]),
    );
  }
}

/// Dark framed panel used by the end-of-match boxes.
Widget statPanel(double u, Color accent, Widget child) => CustomPaint(
      foregroundPainter: FiligreePainter(color: accent, corners: true, opacity: 0.8),
      child: Container(
        padding: EdgeInsets.fromLTRB(12 * u, 10 * u, 12 * u, 8 * u),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(accent, const Color(0xFF0C1220), 0.88)!, const Color(0xE6080B14)],
          ),
        ),
        child: child,
      ),
    );
