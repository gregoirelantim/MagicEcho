import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import '../game/match_controller.dart';
import '../net/online.dart';
import 'draft_screen.dart';
import 'game_screen.dart';
import 'moba_draft_screen.dart';
import 'result_screen.dart';
import 'theme.dart';

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

Route<void>? _draftRoute;
bool _inviteOpen = false;

/// Connects the online service to screens: draft, match, toasts, invites,
/// results.
void installOnlineFlow() {
  final svc = OnlineService.I;

  svc.onDraft = (first) {
    // Matchmaking wait, for the queue time estimate.
    final waited = svc.searching.value;
    if (waited != null && waited > 0) {
      Settings.queueAvg = Settings.queueAvg <= 0 ? waited.toDouble() : Settings.queueAvg * 0.7 + waited * 0.3;
      Settings.save();
    }
    final nav = navKey.currentState;
    if (nav == null) return;
    Sound.I.play(Sfx.uiMatchFound);
    // Close dialogs / sub-pages so the draft sits right above the menus.
    nav.popUntil((r) => r.isFirst);
    final route = magicRoute<void>(first.moba ? const MobaDraftScreen() : const DraftScreen());
    _draftRoute = route;
    nav.push(route);
  };

  // Champion select called off: back to the menus.
  svc.onDraftCancel = () {
    final d = _draftRoute;
    _draftRoute = null;
    if (d != null && d.isActive) navKey.currentState?.removeRoute(d);
  };

  svc.onMatch = (MatchStartMsg start, conn) {
    final nav = navKey.currentState;
    if (nav == null) return;
    final controller = MatchController(conn, start);
    final route = magicRoute<void>(Builder(
      builder: (ctx) => GameScreen(
        controller: controller,
        onReplay: () {
          svc.searchAfterMatch = true;
          Navigator.of(ctx).pop();
        },
      ),
    ));
    final d = _draftRoute;
    _draftRoute = null;
    if (d != null && d.isCurrent) {
      nav.pushReplacement(route);
    } else {
      if (d != null && d.isActive) nav.removeRoute(d);
      nav.push(route);
    }
  };

  svc.onLobby = () => Future<void>.delayed(const Duration(milliseconds: 300), _showResult);

  svc.messages.stream.listen((m) {
    final (error, text) = m;
    if (text.isEmpty) return;
    if (error) Sound.I.play(Sfx.uiError);
    messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: ToastCard(text: text, error: error),
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        behavior: SnackBarBehavior.floating,
        width: 440,
        duration: const Duration(seconds: 3),
      ));
  });

  svc.invite.addListener(() {
    final inv = svc.invite.value;
    final ctx = navKey.currentState?.overlay?.context;
    if (inv == null || ctx == null || _inviteOpen || svc.inMatch) return;
    _inviteOpen = true;
    Sound.I.play(Sfx.uiInvite);
    showGeneralDialog<bool>(
      context: ctx,
      barrierDismissible: true,
      barrierLabel: 'Invitation',
      barrierColor: const Color(0x66020306),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (c, _, __) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: InviteCard(
              from: inv.from,
              onAccept: () => Navigator.pop(c, true),
              onDecline: () => Navigator.pop(c, false),
            ),
          ),
        ),
      ),
      transitionBuilder: (_, a, __, child) {
        final cv = CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
        return FadeTransition(
          opacity: a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, -0.25), end: Offset.zero).animate(cv), child: child),
        );
      },
    ).then((yes) {
      _inviteOpen = false;
      svc.answerInvite(yes == true);
    });
  });

  svc.result.addListener(() {
    if (!svc.inMatch) _showResult();
  });
}

void _showResult() {
  final svc = OnlineService.I;
  final r = svc.result.value;
  final ctx = navKey.currentState?.overlay?.context;
  if (r == null || ctx == null || svc.inMatch) return;
  svc.result.value = null;
  showGeneralDialog<void>(
    context: ctx,
    barrierDismissible: false,
    barrierLabel: 'Résultats',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (c, _, __) => ResultView(result: r, onClose: () => Navigator.pop(c)),
    transitionBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  );
}
