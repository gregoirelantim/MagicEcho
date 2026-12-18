// 5v5 scoreboard (Wild Rift: tap the score at the top): both teams side by
// side, hero, level, K / D / A, creep score and items; the dead show their
// respawn time. One painter, repainted with the match frame while open.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../game/match_controller.dart';
import '../game/portrait_cache.dart';
import 'shop.dart';
import 'text_cache.dart';
import 'theme.dart';

/// Hit area over the score pill and the board itself.
class MobaScoreboard extends StatelessWidget {
  final MatchController controller;
  const MobaScoreboard({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final size = MediaQuery.of(context).size;
    final u = (size.height / 400).clamp(0.75, 1.5);
    return ValueListenableBuilder<bool>(
      valueListenable: c.scoreboard,
      builder: (_, open, __) => Stack(children: [
        Positioned(
          left: size.width / 2 - 80 * u,
          top: 4 * u,
          width: 160 * u,
          height: 36 * u,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => c.scoreboard.value = !open,
          ),
        ),
        if (open)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => c.scoreboard.value = false,
              child: RepaintBoundary(child: CustomPaint(painter: _BoardPainter(c))),
            ),
          ),
        if (open && c.canStartVote)
          Positioned(
            left: 0,
            right: 0,
            bottom: 10 * u,
            child: Center(
              child: _VoteButton('ABANDONNER', const Color(0xFFFF7A7A), u, () {
                c.vote(true);
                c.scoreboard.value = false;
              }),
            ),
          ),
        // surrender vote in progress (my team)
        Positioned(
          left: 12 * u,
          top: size.height * 0.3,
          child: AnimatedBuilder(
            animation: c.frame,
            builder: (_, __) {
              final me = c.session.predicted;
              if (me.voteTimer <= 0 || c.endOverlay) return const SizedBox.shrink();
              final n = c.session.roster.values.where((e) => e.team == c.myTeam).length;
              final need = (n * 0.7).ceil();
              return Container(
                width: 170 * u,
                padding: EdgeInsets.all(8 * u),
                decoration: BoxDecoration(
                  color: const Color(0xE00C1220),
                  borderRadius: BorderRadius.circular(6 * u),
                  border: Border.all(color: const Color(0x88FF7A7A)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('ABANDONNER ?  ${me.voteTimer.ceil()} s', style: capsStyle(9 * u, color: const Color(0xFFFF9A9A), spacing: 1.2)),
                  SizedBox(height: 4 * u),
                  Text('Oui ${me.voteYes} · Non ${me.voteNo} · $need requis',
                      style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w600)),
                  if (me.myVote < 0) ...[
                    SizedBox(height: 6 * u),
                    Row(children: [
                      _VoteButton('OUI', const Color(0xFF7CFF9B), u, () => c.vote(true)),
                      SizedBox(width: 6 * u),
                      _VoteButton('NON', const Color(0xFFFF7A7A), u, () => c.vote(false)),
                    ]),
                  ],
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _VoteButton extends StatelessWidget {
  final String label;
  final Color color;
  final double u;
  final VoidCallback onTap;
  const _VoteButton(this.label, this.color, this.u, this.onTap);

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 14 * u, vertical: 6 * u),
          decoration: BoxDecoration(
            color: color.withOpacity(0.18),
            borderRadius: BorderRadius.circular(14 * u),
            border: Border.all(color: color.withOpacity(0.8)),
          ),
          child: Text(label, style: capsStyle(9 * u, color: color, spacing: 1.5)),
        ),
      );
}

class _BoardPainter extends CustomPainter {
  final MatchController c;
  static final TextCache _t = TextCache();
  static final Paint _f = Paint();
  static final Paint _s = Paint()..style = PaintingStyle.stroke;
  _BoardPainter(this.c) : super(repaint: c.frame);

  @override
  void paint(Canvas canvas, Size size) {
    final snap = c.session.latest;
    final scores = snap?.scores;
    if (snap == null || scores == null) return;
    final u = (size.height / 400).clamp(0.75, 1.5);
    canvas.drawRect(Offset.zero & size, _f..color = const Color(0x99000000));
    final w = math.min(size.width - 40 * u, 760 * u);
    final colW = (w - 12 * u) / 2;
    const rows = 5;
    final rowH = 46 * u;
    final top = 52 * u;
    final left = (size.width - w) / 2;
    final mine = <MobaScore>[], theirs = <MobaScore>[];
    for (final sc in scores) {
      final e = c.session.entry(sc.id);
      if (e == null) continue;
      (e.team == c.myTeam ? mine : theirs).add(sc);
    }
    int byPos(MobaScore a, MobaScore b) => a.position.compareTo(b.position);
    mine.sort(byPos);
    theirs.sort(byPos);
    for (var side = 0; side < 2; side++) {
      final list = side == 0 ? mine : theirs;
      final x0 = left + side * (colW + 12 * u);
      final ally = side == 0;
      final accent = ally ? const Color(0xFF6CC8FF) : const Color(0xFFFF6B5E);
      final panel = RRect.fromRectAndRadius(
          Rect.fromLTWH(x0, top - 26 * u, colW, 26 * u + rowH * rows + 6 * u), Radius.circular(10 * u));
      canvas.drawRRect(panel, _f..color = const Color(0xE60B1118));
      canvas.drawRRect(panel, _s
        ..strokeWidth = 1.4 * u
        ..color = accent.withOpacity(0.6));
      var kills = 0;
      for (final sc in list) {
        kills += sc.kills;
      }
      final head = _t.get(ally ? 'MON ÉQUIPE  ·  $kills' : 'ADVERSAIRES  ·  $kills', 10 * u, accent,
          weight: FontWeight.w900);
      head.paint(canvas, Offset(x0 + 12 * u, top - 20 * u));
      for (var i = 0; i < list.length && i < rows; i++) {
        final sc = list[i];
        final e = c.session.entry(sc.id)!;
        final y = top + i * rowH;
        final me = sc.id == c.myId;
        if (me) {
          canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTWH(x0 + 4 * u, y + 2 * u, colW - 8 * u, rowH - 4 * u),
                  Radius.circular(8 * u)),
              _f..color = const Color(0x33FFD36A));
        }
        final pc = Offset(x0 + 24 * u, y + rowH / 2);
        PortraitCache.medallion(canvas, pc, 15 * u, e.hero, accent, ringWidth: 1.6 * u,
            alpha: sc.respawn > 0 ? 0.45 : 1);
        if (sc.respawn > 0) {
          _t.get('${sc.respawn}', 12 * u, const Color(0xFFFFFFFF)).paint(canvas, pc - const Offset(6, 7));
        }
        // level badge
        final lb = pc + Offset(11 * u, 11 * u);
        canvas.drawCircle(lb, 7 * u, _f..color = const Color(0xFF1A1420));
        final lv = _t.get('${sc.level}', 8 * u, const Color(0xFFFFE9A8), weight: FontWeight.w900);
        lv.paint(canvas, lb - Offset(lv.width / 2, lv.height / 2));
        final hero = Heroes.byIndex(e.hero).name;
        final name = _t.get(e.name.length > 12 ? '${e.name.substring(0, 12)}…' : e.name, 9.5 * u,
            me ? const Color(0xFFFFE9A8) : const Color(0xFFECE6D6),
            weight: FontWeight.w800);
        name.paint(canvas, Offset(x0 + 46 * u, y + 7 * u));
        _t.get(hero, 8 * u, const Color(0x99ECE6D6), weight: FontWeight.w600)
            .paint(canvas, Offset(x0 + 46 * u, y + 20 * u));
        final kda = _t.get('${sc.kills} / ${sc.deaths} / ${sc.assists}', 10 * u, const Color(0xFFFFFFFF));
        kda.paint(canvas, Offset(x0 + 128 * u, y + 8 * u));
        _t.get('${sc.cs} cs', 8.5 * u, const Color(0xFFE8D8A8), weight: FontWeight.w700)
            .paint(canvas, Offset(x0 + 128 * u, y + 22 * u));
        // items
        final isz = math.min(18 * u, (colW - 196 * u) / 6 - 2 * u);
        for (var k = 0; k < sc.inv.length; k++) {
          final r = Rect.fromLTWH(x0 + 190 * u + k * (isz + 2 * u), y + (rowH - isz) / 2, isz, isz);
          canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(3 * u)), _f..color = const Color(0xFF151A22));
          if (sc.inv[k] >= 0) ShopIcons.paint(canvas, r.deflate(1), sc.inv[k]);
        }
      }
    }
    final hint = _t.get('Toucher pour fermer', 8 * u, const Color(0x88FFFFFF), weight: FontWeight.w600);
    hint.paint(canvas, Offset(size.width / 2 - hint.width / 2, top + rowH * rows + 14 * u));
  }

  @override
  bool shouldRepaint(_BoardPainter old) => false;
}
