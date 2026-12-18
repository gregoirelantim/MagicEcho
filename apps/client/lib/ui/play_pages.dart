import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/settings.dart';
import 'package:game_core/data.dart';

import '../audio/sound.dart';
import '../game/art/hero_art.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'glyphs.dart';
import 'home_screen.dart' show PlayButton;
import 'moba_ui.dart';
import 'theme.dart';

/// Back button + Cinzel title + subtitle.
class PageHeader extends StatelessWidget {
  final double u;
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  const PageHeader({super.key, required this.u, required this.title, this.subtitle, this.onBack, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      if (onBack != null) ...[
        RoundGlyphButton(Glyph.back, size: 32 * u, color: MagicColors.goldLight, onTap: onBack, tooltip: 'Retour'),
        SizedBox(width: 12 * u),
      ],
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        GoldText(title, style: titleStyle(19 * u, spacing: 3.5 * u)),
        if (subtitle != null) ...[
          SizedBox(height: 2 * u),
          Text(subtitle!, style: capsStyle(8.5 * u, color: MagicColors.textDim, spacing: 1.8)),
        ],
      ]),
      const Spacer(),
      if (trailing != null) trailing!,
    ]);
  }
}

String modeBlurb(GameMode m) => switch (m) {
      GameMode.solo => '${GameMode.solo.maxPlayers} joueurs · chacun pour soi',
      GameMode.duos => '${GameMode.duos.teamCount} équipes de ${GameMode.duos.teamSize}',
      GameMode.squads => '${GameMode.squads.teamCount} escouades de ${GameMode.squads.teamSize}',
      GameMode.quick => '${GameMode.quick.maxPlayers} joueurs · environ 5 min',
      GameMode.moba => '5 contre 5 · voies, tourelles et nexus',
    };

/// Modes in menu order: the 5v5 arena first, then the battle royale ones.
const List<GameMode> menuModes = [GameMode.moba, GameMode.solo, GameMode.duos, GameMode.squads, GameMode.quick];

/// Name of a mode in the menus.
String modeTitle(GameMode m) => m.isMoba ? 'Arène 5c5' : m.label;

/// Expected matchmaking wait (s): the local average when known, else a
/// guess per mode; pushed back once [elapsed] goes past it.
int queueEstimate(GameMode m, int elapsed) {
  var est = Settings.queueAvg > 0
      ? Settings.queueAvg.round()
      : switch (m) { GameMode.solo => 40, GameMode.duos => 50, GameMode.squads => 60, GameMode.quick => 25, GameMode.moba => 25 };
  if (elapsed >= est) est = ((elapsed + 15) / 5).ceil() * 5;
  return est;
}

Glyph modeGlyph(GameMode m) => switch (m) {
      GameMode.solo => Glyph.user,
      GameMode.duos => Glyph.users2,
      GameMode.squads => Glyph.users5,
      GameMode.quick => Glyph.bolt,
      GameMode.moba => Glyph.swords,
    };

// =============================================================================
// Mode select

class ModesPage extends StatelessWidget {
  final double u;
  final ValueNotifier<double> time;

  /// 0 normal, 1 ranked, 2 training.
  final int queue;
  final GameMode mode;
  final bool loggedIn;
  final ValueChanged<int> onQueue;
  final ValueChanged<GameMode> onMode;
  final VoidCallback onBack;
  final VoidCallback onConfirm;
  final VoidCallback onTutorial;

  const ModesPage({
    super.key,
    required this.u,
    required this.time,
    required this.queue,
    required this.mode,
    required this.loggedIn,
    required this.onQueue,
    required this.onMode,
    required this.onBack,
    required this.onConfirm,
    required this.onTutorial,
  });

  @override
  Widget build(BuildContext context) {
    final prof = OnlineService.I.profile.value;
    final arena = mode.isMoba;
    final tier = prof == null ? 3 : (arena ? prof.moba.tier : Ranks.tierOf(prof.rp));
    final cards = [
      (
        0,
        'NORMALE',
        arena
            ? 'Sans enjeu de rang. Tout le monde choisit son héros en même temps.'
            : 'Parties sans enjeu de rang. Idéal pour tester un héros.',
        loggedIn ? 'EN LIGNE' : 'COMPTE REQUIS',
        MagicColors.teal
      ),
      (
        1,
        'CLASSÉE',
        arena
            ? 'Grimpe de Fer à Maître : une marque par victoire. Bannissements, puis choix à tour de rôle.'
            : 'Grimpe de Fer à Maître. Gagne des PL à chaque partie.',
        prof == null ? 'COMPTE REQUIS' : (arena ? (prof.moba.unranked ? 'NON CLASSÉ' : prof.moba.label) : prof.rank),
        MagicColors.gold
      ),
      (2, 'ENTRAÎNEMENT', 'Contre des bots, sur ton appareil. Sans classement ni récompenses.', 'BOTS', MagicColors.violet),
    ];
    final label = switch (queue) {
      2 => 'ENTRAÎNEMENT · ${mode.label.toUpperCase()}',
      1 => 'CLASSÉE · ${mode.label.toUpperCase()}',
      _ => 'NORMALE · ${mode.label.toUpperCase()}',
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 12 * u),
      child: Column(children: [
        PageHeader(u: u, title: 'JOUER', subtitle: 'CHOISIS TA FILE ET TON FORMAT', onBack: onBack),
        SizedBox(height: 10 * u),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, title, text, badge, color) in cards) ...[
                  if (i > 0) SizedBox(width: 10 * u),
                  Expanded(
                    child: QueueCard(
                      u: u,
                      time: time,
                      kind: i,
                      tier: tier,
                      title: title,
                      text: text,
                      badge: badge,
                      color: color,
                      selected: queue == i,
                      onTap: () => onQueue(i),
                    ),
                  ),
                ],
              ]),
            ),
            SizedBox(width: 14 * u),
            SizedBox(
              width: 236 * u,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionTitle('FORMAT', size: 10 * u),
                SizedBox(height: 6 * u),
                // Rows shrink a little on short screens (five formats).
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final m in menuModes)
                      Flexible(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 4 * u),
                          child: _FormatRow(
                            u: u,
                            mode: m,
                            selected: m == mode,
                            disabled: queue == 1 && m == GameMode.quick,
                            onTap: () => onMode(m),
                          ),
                        ),
                      ),
                  ]),
                ),
                if (queue == 2)
                  Pressable(
                    onTap: onTutorial,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 6 * u),
                      child: Row(children: [
                        GlyphIcon(Glyph.guide, size: 15 * u, color: MagicColors.violet),
                        SizedBox(width: 6 * u),
                        Text('Ou suis le tutoriel interactif', style: uiStyle(11.5 * u, color: MagicColors.textDim)),
                        const Spacer(),
                        GlyphIcon(Glyph.chevronRight, size: 12 * u, color: MagicColors.textDim),
                      ]),
                    ),
                  ),
                PlayButton(
                  u: u,
                  time: time,
                  height: 58,
                  label: queue == 2 ? 'LANCER' : 'CONFIRMER',
                  sub: label,
                  onTap: onConfirm,
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class QueueCard extends StatelessWidget {
  final double u;
  final ValueNotifier<double> time;
  final int kind, tier;
  final String title, text, badge;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const QueueCard({
    super.key,
    required this.u,
    required this.time,
    required this.kind,
    required this.tier,
    required this.title,
    required this.text,
    required this.badge,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      sound: Sfx.uiSelect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        margin: EdgeInsets.symmetric(vertical: selected ? 0 : 8 * u),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          boxShadow: [
            const BoxShadow(color: Color(0x99000000), blurRadius: 16, offset: Offset(0, 6)),
            if (selected) BoxShadow(color: color.withOpacity(0.28), blurRadius: 22),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: FiligreePainter(color: selected ? color : MagicColors.gold, opacity: selected ? 1.4 : 0.6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(color, const Color(0xFF0A0E18), 0.78)!, const Color(0xFF080B14)],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: 70 * u,
                child:
                    RepaintBoundary(child: CustomPaint(painter: _QueueArt(kind, tier, color, selected ? time : null))),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 110 * u,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00080B14), Color(0xF2080B14), Color(0xFF080B14)],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12 * u,
                right: 12 * u,
                bottom: 12 * u,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(badge.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: capsStyle(8 * u, color: color, spacing: 1.6)),
                  SizedBox(height: 4 * u),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(title,
                        style: titleStyle(17 * u, color: selected ? Colors.white : MagicColors.text, spacing: 2.2 * u)),
                  ),
                  SizedBox(height: 5 * u),
                  Text(text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.25)),
                ]),
              ),
              if (selected)
                Positioned(
                  top: 8 * u,
                  right: 8 * u,
                  child: Container(
                    width: 20 * u,
                    height: 20 * u,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                    child: Center(
                        child: GlyphIcon(Glyph.check, size: 12 * u, color: const Color(0xFF0A0E18), stroke: 2.6)),
                  ),
                ),
              IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: selected ? 0 : 0.4,
                  child: const ColoredBox(color: Color(0xFF05070C)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _QueueArt extends CustomPainter {
  final int kind, tier;
  final Color color;
  final ValueNotifier<double>? time;
  _QueueArt(this.kind, this.tier, this.color, this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time?.value ?? 0;
    final c = Offset(size.width / 2, size.height * 0.52);
    final r = math.min(size.width * 0.42, size.height * 0.40);
    // glow + rays
    canvas.drawCircle(
        c, r * 2, Paint()..shader = ui.Gradient.radial(c, r * 2, [color.withOpacity(0.30), color.withOpacity(0)]));
    final ray = Paint();
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6 + t * 0.05;
      final w = i.isEven ? 0.08 : 0.04;
      ray.shader = ui.Gradient.radial(
          c, r * 2.2, [color.withOpacity(0.0), color.withOpacity(0.12), color.withOpacity(0)], const [0.2, 0.45, 1]);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + math.cos(a - w) * r * 2.2, c.dy + math.sin(a - w) * r * 2.2)
            ..lineTo(c.dx + math.cos(a + w) * r * 2.2, c.dy + math.sin(a + w) * r * 2.2)
            ..close(),
          ray);
    }
    // sigil rings
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withOpacity(0.45);
    canvas.drawCircle(c, r, ring);
    canvas.drawCircle(c, r * 0.82, ring..color = color.withOpacity(0.2));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * 0.15);
    for (var i = 0; i < 36; i++) {
      final a = i * math.pi * 2 / 36;
      final l = i % 3 == 0 ? 0.1 : 0.05;
      canvas.drawLine(
          Offset(math.cos(a), math.sin(a)) * r * 0.86,
          Offset(math.cos(a), math.sin(a)) * r * (0.86 + l),
          Paint()
            ..strokeWidth = 1
            ..color = color.withOpacity(0.5));
    }
    // hexagram
    final hex = Path();
    for (var k = 0; k < 2; k++) {
      for (var i = 0; i < 3; i++) {
        final a = -math.pi / 2 + k * math.pi / 3 + i * math.pi * 2 / 3;
        final p = Offset(math.cos(a), math.sin(a)) * r * 0.8;
        if (i == 0) {
          hex.moveTo(p.dx, p.dy);
        } else {
          hex.lineTo(p.dx, p.dy);
        }
      }
      hex.close();
    }
    canvas.drawPath(hex, ring..color = color.withOpacity(0.16));
    canvas.restore();

    // emblem
    switch (kind) {
      case 1:
        paintRankEmblem(canvas, Rect.fromCircle(center: c, radius: r * 0.95), tier, t: time == null ? -1 : t);
      case 2:
        _paintTarget(canvas, c, r * 0.62);
      default:
        _paintSwords(canvas, c, r * 0.72);
    }
  }

  /// Two crossed steel blades with gold guards over a round buckler.
  static void _paintSwords(Canvas canvas, Offset c, double r) {
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xE6050608);
    // buckler
    canvas.drawCircle(
        c,
        r * 0.62,
        Paint()
          ..shader = ui.Gradient.linear(c - Offset(r, r), c + Offset(r, r),
              const [Color(0xFF2B6E68), Color(0xFF103230), Color(0xFF1C4E4A)], const [0, 0.5, 1]));
    canvas.drawCircle(c, r * 0.62, edge);
    canvas.drawCircle(
        c,
        r * 0.54,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = MagicColors.gold.withOpacity(0.8));
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(side * math.pi / 4);
      final blade = Path()
        ..moveTo(0, -r * 1.05)
        ..lineTo(r * 0.09, -r * 0.88)
        ..lineTo(r * 0.08, r * 0.42)
        ..lineTo(-r * 0.08, r * 0.42)
        ..lineTo(-r * 0.09, -r * 0.88)
        ..close();
      canvas.drawPath(
          blade,
          Paint()
            ..shader = ui.Gradient.linear(Offset(-r * 0.1, 0), Offset(r * 0.1, 0),
                const [Color(0xFFF4FBFF), Color(0xFFA8C4CC), Color(0xFF5E7A84)], const [0, 0.5, 1]));
      canvas.drawPath(blade, edge);
      canvas.drawLine(
          Offset(0, -r * 0.85),
          Offset(0, r * 0.38),
          Paint()
            ..strokeWidth = 0.8
            ..color = const Color(0x8CFFFFFF));
      final guard = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(0, r * 0.46), width: r * 0.5, height: r * 0.09), Radius.circular(r * 0.04));
      final gold = Paint()
        ..shader =
            ui.Gradient.linear(Offset(0, r * 0.4), Offset(0, r * 0.55), const [Color(0xFFFFF0B8), Color(0xFFB8893A)]);
      canvas.drawRRect(guard, gold);
      canvas.drawRRect(guard, edge);
      final grip = Rect.fromCenter(center: Offset(0, r * 0.66), width: r * 0.09, height: r * 0.32);
      canvas.drawRect(grip, Paint()..color = const Color(0xFF3A2414));
      canvas.drawRect(grip, edge);
      canvas.drawCircle(Offset(0, r * 0.86), r * 0.07, gold);
      canvas.drawCircle(Offset(0, r * 0.86), r * 0.07, edge);
      canvas.restore();
    }
  }

  /// Violet practice target with an arrow in the bullseye.
  static void _paintTarget(Canvas canvas, Offset c, double r) {
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xE6050608);
    const rings = [Color(0xFF2E2252), Color(0xFFB9A6F0), Color(0xFF3B2A6B), Color(0xFFD9CCFF), Color(0xFFE2B866)];
    for (var i = 0; i < rings.length; i++) {
      final rr = r * (1 - i * 0.19);
      canvas.drawCircle(
          c,
          rr,
          Paint()
            ..shader = ui.Gradient.radial(
                c - Offset(rr * 0.3, rr * 0.3),
                rr * 1.4,
                [Color.lerp(rings[i], Colors.white, 0.25)!, rings[i], Color.lerp(rings[i], Colors.black, 0.45)!],
                const [0, 0.5, 1]));
      canvas.drawCircle(c, rr, edge);
    }
    canvas.drawCircle(
        c,
        r * 1.06,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = MagicColors.gold.withOpacity(0.7));
    // arrow
    const a = -math.pi * 0.78;
    final dir = Offset(math.cos(a), math.sin(a));
    final tail = c + dir * r * 1.25;
    canvas.drawLine(
        c + dir * r * 0.05,
        tail,
        Paint()
          ..strokeWidth = r * 0.06
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF5A3A1E));
    final nrm = Offset(-dir.dy, dir.dx);
    for (final s in [-1.0, 1.0]) {
      final f = Path()
        ..moveTo(tail.dx - dir.dx * r * 0.02, tail.dy - dir.dy * r * 0.02)
        ..lineTo(
            tail.dx + dir.dx * r * 0.12 + nrm.dx * s * r * 0.14, tail.dy + dir.dy * r * 0.12 + nrm.dy * s * r * 0.14)
        ..lineTo(
            tail.dx - dir.dx * r * 0.22 + nrm.dx * s * r * 0.05, tail.dy - dir.dy * r * 0.22 + nrm.dy * s * r * 0.05)
        ..close();
      canvas.drawPath(f, Paint()..color = const Color(0xFFE8E0FF));
      canvas.drawPath(f, edge..strokeWidth = 0.8);
    }
  }

  @override
  bool shouldRepaint(covariant _QueueArt oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.tier != tier || oldDelegate.time != time || oldDelegate.color != color;
}

class _FormatRow extends StatelessWidget {
  final double u;
  final GameMode mode;
  final bool selected, disabled;
  final VoidCallback onTap;
  const _FormatRow(
      {required this.u, required this.mode, required this.selected, required this.disabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final on = selected && !disabled;
    return Pressable(
      onTap: disabled ? null : onTap,
      scale: 0.98,
      sound: Sfx.uiSelect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: double.infinity,
        constraints: BoxConstraints(maxHeight: 44 * u),
        padding: EdgeInsets.symmetric(horizontal: 10 * u),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: LinearGradient(
            colors: on ? const [Color(0x40D7B26A), Color(0x0FD7B26A)] : const [Color(0xB30C1220), Color(0x800A0E18)],
          ),
          border: Border.all(color: on ? MagicColors.gold.withOpacity(0.75) : const Color(0x26D7B26A)),
        ),
        child: Opacity(
          opacity: disabled ? 0.38 : 1,
          child: Row(children: [
            GlyphIcon(modeGlyph(mode), size: 20 * u, color: on ? MagicColors.goldLight : MagicColors.textDim),
            SizedBox(width: 10 * u),
            Expanded(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(modeTitle(mode).toUpperCase(),
                        style: uiStyle(12.5 * u,
                            weight: FontWeight.w700, color: on ? Colors.white : MagicColors.text, spacing: 1.4)),
                    Text(disabled ? 'Non disponible en classée' : modeBlurb(mode),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
                  ]),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: on ? 1 : 0,
              child: GlyphIcon(Glyph.check, size: 14 * u, color: MagicColors.gold, stroke: 2.2),
            ),
          ]),
        ),
      ),
    );
  }
}

// =============================================================================
// Party lobby

class PartyPage extends StatelessWidget {
  final double u;
  final ValueNotifier<double> time;
  final VoidCallback onBack;
  final VoidCallback onChangeMode;
  final VoidCallback onInvite;
  final VoidCallback onSearch;
  const PartyPage({
    super.key,
    required this.u,
    required this.time,
    required this.onBack,
    required this.onChangeMode,
    required this.onInvite,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    final svc = OnlineService.I;
    final p = svc.party.value;
    final searching = svc.searching.value;
    final mode = p?.mode ?? GameMode.solo;
    final ranked = (p?.ranked ?? false) && mode != GameMode.quick;
    final members = p?.members ?? const <PartyMember>[];
    final leader = svc.isLeader;
    final cap = math.max(mode.teamSize, math.max(1, members.length));
    final arena = mode.isMoba;
    final badSize = arena && ranked && !MobaDraftRules.rankedPartyOk(members.length);
    final prefs = svc.profile.value?.positions ?? const [0, 1, 2, 3, 4];
    String fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    final (label, sub) = searching != null
        ? ('ANNULER', 'RECHERCHE EN COURS · ${fmt(searching)} · ESTIMÉ ~${fmt(queueEstimate(mode, searching))}')
        : leader
            ? (
                'TROUVER UNE PARTIE',
                badSize ? 'CLASSÉE : SEUL, À 2, À 3 OU À 5' : '${ranked ? 'CLASSÉE' : 'NORMALE'} · ${mode.label.toUpperCase()}'
              )
            : ('EN ATTENTE', 'LE CHEF ${p?.leader.toUpperCase() ?? ''} LANCE LA RECHERCHE');
    return Padding(
      padding: EdgeInsets.fromLTRB(14 * u, 0, 14 * u, 12 * u),
      child: Column(children: [
        PageHeader(
          u: u,
          title: '${ranked ? 'CLASSÉE' : 'NORMALE'} · ${mode.label.toUpperCase()}',
          subtitle: 'SALON DE GROUPE · ${modeBlurb(mode).toUpperCase()}',
          onBack: onBack,
          trailing: leader && searching == null
              ? MagicChip('CHANGER DE MODE', glyph: Glyph.edit, height: 28 * u, onTap: onChangeMode)
              : null,
        ),
        SizedBox(height: 8 * u),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final gap = 12 * u;
            final w = math.min(150 * u, (c.maxWidth - gap * (cap - 1)) / cap);
            final h = math.min(c.maxHeight, w * 1.75);
            return Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < cap; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  SizedBox(
                    width: w,
                    height: h,
                    child: i < members.length
                        ? MemberCard(
                            u: u,
                            member: members[i],
                            arena: arena,
                            leader: members[i].user == p?.leader,
                            me: members[i].user == svc.me,
                            canKick: leader && members[i].user != svc.me,
                          )
                        : _EmptySlot(u: u, onTap: onInvite),
                  ),
                ],
                if (cap == 1) ...[
                  SizedBox(width: 22 * u),
                  SizedBox(
                    width: 220 * u,
                    child:
                        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      GlyphIcon(Glyph.users2, size: 26 * u, color: MagicColors.goldDark),
                      SizedBox(height: 8 * u),
                      Text('Envie de jouer avec tes amis ?', style: titleStyle(13 * u, spacing: 0.5)),
                      SizedBox(height: 6 * u),
                      Text('Passe en Duos ou en Escouades, puis invite-les par leur pseudo.',
                          style: uiStyle(12 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3)),
                      SizedBox(height: 10 * u),
                      if (leader && searching == null)
                        MagicButton(
                            label: 'CHANGER DE MODE',
                            glyph: Glyph.edit,
                            secondary: true,
                            height: 32 * u,
                            onTap: onChangeMode),
                    ]),
                  ),
                ],
              ]),
            );
          }),
        ),
        if (arena) ...[
          SizedBox(height: 6 * u),
          // Position preference (ordered, as before every 5v5 queue).
          FittedBox(
            fit: BoxFit.scaleDown,
            child: PositionPrefsStrip(
              u: u,
              order: prefs,
              onEdit: searching != null
                  ? null
                  : () async {
                      final order = await showPositionPrefs(context, prefs);
                      if (order != null) svc.setPositions(order);
                    },
            ),
          ),
        ],
        SizedBox(height: 8 * u),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (members.length > 1)
            MagicButton(
                label: 'QUITTER LE GROUPE',
                glyph: Glyph.logout,
                secondary: true,
                height: 36 * u,
                onTap: svc.leaveParty),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: 8 * u, right: 14 * u, bottom: 6 * u),
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                Text('${mode.maxPlayers} JOUEURS', style: capsStyle(10 * u, color: MagicColors.text, spacing: 1.6)),
                SizedBox(height: 2 * u),
                Text(
                    arena
                        ? 'Après ${GameConfig.queueWait.round()} s, les places libres sont prises par des bots'
                        : 'Les places libres sont prises par des bots',
                    maxLines: 2,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
              ]),
            ),
          ),
          SizedBox(
            width: 280 * u,
            child: PlayButton(
              u: u,
              time: time,
              height: 60,
              label: label,
              sub: sub,
              searching: searching != null,
              enabled: leader || searching != null,
              onTap: onSearch,
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Portrait art filling a card (cover fit), fading out at the bottom.
class HeroCardArt extends StatelessWidget {
  final int hero;
  final bool locked;
  final double focusY;
  const HeroCardArt({super.key, required this.hero, this.locked = false, this.focusY = 0.42});

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: _CardArtPainter(hero, locked, focusY)));
}

class _CardArtPainter extends CustomPainter {
  final int hero;
  final bool locked;
  final double focusY;
  _CardArtPainter(this.hero, this.locked, this.focusY);

  static const _grey = ColorFilter.matrix([
    0.22, 0.5, 0.1, 0, -6, //
    0.22, 0.5, 0.1, 0, -6,
    0.22, 0.5, 0.1, 0, -2,
    0, 0, 0, 1, 0,
  ]);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final c = Offset(size.width / 2, size.height * focusY);
    final rad =
        // zoomed out a little (0.82) so hats, helms and hoods stay in frame;
        // the bottom fades out, so the circle may stop short of it
        (math.sqrt(math.pow(math.max(c.dx, size.width - c.dx), 2) + math.pow(math.max(c.dy, size.height - c.dy), 2)) + 6) *
            0.82;
    canvas.save();
    canvas.clipRect(r);
    final layer = Paint();
    if (locked) layer.colorFilter = _grey;
    canvas.saveLayer(r, layer);
    HeroArt.paintPortrait(canvas, Rect.fromCircle(center: c, radius: rad), hero);
    canvas.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
              Offset(0, size.height * 0.55), Offset(0, size.height), [Colors.white, Colors.white.withOpacity(0)]));
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CardArtPainter oldDelegate) =>
      oldDelegate.hero != hero || oldDelegate.locked != locked || oldDelegate.focusY != focusY;
}

class MemberCard extends StatelessWidget {
  final double u;
  final PartyMember member;
  final bool leader, me, canKick;

  /// 5v5 lobby: the 5v5 rank and the favourite position are shown.
  final bool arena;
  const MemberCard(
      {super.key,
      required this.u,
      required this.member,
      this.arena = false,
      required this.leader,
      required this.me,
      required this.canKick});

  @override
  Widget build(BuildContext context) {
    final h = Heroes.byIndex(member.hero);
    final glow = Color(h.glowColor);
    final tier = arena ? member.mobaTier.clamp(0, Ranks.tiers.length - 1) : Ranks.tierOf(member.rp);
    final rank = arena && member.mobaGames == 0 && member.mobaTier == 0
        ? const RankLabel(0, -1, 0, unranked: true)
        : RankLabel.parse(arena ? member.mobaRank : member.rank);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        boxShadow: [
          const BoxShadow(color: Color(0x99000000), blurRadius: 16, offset: Offset(0, 6)),
          if (me) BoxShadow(color: MagicColors.gold.withOpacity(0.18), blurRadius: 18),
        ],
      ),
      child: CustomPaint(
        foregroundPainter:
            FiligreePainter(color: me ? MagicColors.goldLight : MagicColors.gold, opacity: me ? 1.5 : 0.8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Stack(fit: StackFit.expand, children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.lerp(Color(h.secondaryColor), const Color(0xFF0A0E18), 0.4)!, const Color(0xFF080B14)],
                ),
              ),
            ),
            Positioned(left: 0, right: 0, top: 0, bottom: 64 * u, child: HeroCardArt(hero: member.hero)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(children: [
                Text(h.name.toUpperCase(), style: capsStyle(9 * u, color: glow, spacing: 2)),
                SizedBox(height: 2 * u),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6 * u),
                  child: Text(member.user,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          uiStyle(15 * u, weight: FontWeight.w700, color: me ? MagicColors.goldLight : Colors.white)),
                ),
                SizedBox(height: 3 * u),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  RankEmblem(tier: rank.unranked ? tier : rank.tier, size: 18 * u, dim: rank.unranked),
                  SizedBox(width: 3 * u),
                  Text(rank.unranked ? 'NON CLASSÉ' : rank.short,
                      style: capsStyle(9 * u, color: rank.unranked ? MagicColors.textDim : rank.color, spacing: 1)),
                ]),
                SizedBox(height: 7 * u),
                Container(
                  height: 20 * u,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: leader
                          ? const [Color(0x00D7B26A), Color(0x55D7B26A), Color(0x00D7B26A)]
                          : const [Color(0x0058B9B0), Color(0x4458B9B0), Color(0x0058B9B0)],
                    ),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    GlyphIcon(leader ? Glyph.crown : Glyph.check,
                        size: 11 * u, color: leader ? MagicColors.goldLight : const Color(0xFFB5F0E8), stroke: 2.2),
                    SizedBox(width: 4 * u),
                    Text(leader ? 'CHEF' : 'PRÊT',
                        style: capsStyle(9 * u,
                            color: leader ? MagicColors.goldLight : const Color(0xFFB5F0E8), spacing: 2)),
                  ]),
                ),
              ]),
            ),
            if (arena && member.positions.isNotEmpty)
              Positioned(
                top: 6 * u,
                left: 6 * u,
                child: Tooltip(
                  message: 'Position préférée : ${positionName(member.positions.first)}',
                  child: Container(
                    padding: EdgeInsets.all(4 * u),
                    decoration: BoxDecoration(
                      color: const Color(0xCC070A12),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: const Color(0x55D7B26A)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      PositionIcon(member.positions.first, size: 15 * u),
                      for (final p in member.positions.skip(1).take(1)) ...[
                        SizedBox(width: 4 * u),
                        PositionIcon(p, size: 11 * u, color: MagicColors.textDim),
                      ],
                    ]),
                  ),
                ),
              ),
            if (canKick)
              Positioned(
                top: 6 * u,
                right: 6 * u,
                child: RoundGlyphButton(Glyph.close,
                    size: 24 * u,
                    color: MagicColors.textDim,
                    tooltip: 'Exclure ${member.user}',
                    onTap: () => OnlineService.I.kick(member.user)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _EmptySlot extends StatelessWidget {
  final double u;
  final VoidCallback onTap;
  const _EmptySlot({required this.u, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      child: CustomPaint(
        painter: _DashedFrame(),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 46 * u,
            height: 46 * u,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(colors: [Color(0x33D7B26A), Color(0x08D7B26A)]),
              border: Border.all(color: MagicColors.gold.withOpacity(0.6)),
            ),
            child: Center(child: GlyphIcon(Glyph.plus, size: 20 * u, color: MagicColors.goldLight)),
          ),
          SizedBox(height: 10 * u),
          Text('INVITER', style: capsStyle(10 * u, color: MagicColors.goldLight, spacing: 2.4)),
          SizedBox(height: 3 * u),
          Text('un ami', style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ]),
      ),
    );
  }
}

class _DashedFrame extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(0.5);
    canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(3)),
        Paint()
          ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, const [Color(0x660C1220), Color(0x99080B14)]));
    final p = Paint()
      ..color = MagicColors.gold.withOpacity(0.35)
      ..strokeWidth = 1;
    const dash = 6.0, gap = 5.0;
    for (var x = r.left; x < r.right; x += dash + gap) {
      canvas.drawLine(Offset(x, r.top), Offset(math.min(x + dash, r.right), r.top), p);
      canvas.drawLine(Offset(x, r.bottom), Offset(math.min(x + dash, r.right), r.bottom), p);
    }
    for (var y = r.top; y < r.bottom; y += dash + gap) {
      canvas.drawLine(Offset(r.left, y), Offset(r.left, math.min(y + dash, r.bottom)), p);
      canvas.drawLine(Offset(r.right, y), Offset(r.right, math.min(y + dash, r.bottom)), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedFrame oldDelegate) => false;
}
