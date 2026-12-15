import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import '../game/match_controller.dart';
import '../net/online.dart';
import 'account_screen.dart';
import 'game_screen.dart';
import 'online_flow.dart';
import 'server_screen.dart';
import 'theme.dart';

/// An account is mandatory: without a session the account screen is the
/// only way forward (no guest or offline play). After logout / account
/// deletion it comes back. Also offers the basic tutorial to new players.
class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _svc = OnlineService.I;

  /// A saved token is being resumed (spinner instead of the form).
  bool _resuming = false;
  Timer? _resumeTimer;
  bool _wasIn = false;

  /// Capture builds: web query parameters open the lobby / demo matches.
  static bool get _bypass =>
      kIsWeb &&
      Settings.captures &&
      Uri.base.queryParameters.isNotEmpty &&
      !Uri.base.queryParameters.containsKey('loggedout');

  @override
  void initState() {
    super.initState();
    _wasIn = _svc.loggedIn;
    _svc.profile.addListener(_onProfile);
    _svc.lastError.addListener(_onError);
    _svc.sessions.addListener(_onSession);
    if (!_svc.loggedIn && _svc.hasToken) {
      _resuming = true;
      _resumeTimer = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _resuming = false);
      });
    }
    // Captures: ?tutoprompt=1 shows the prompt.
    if (_bypass && Uri.base.queryParameters.containsKey('tutoprompt')) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _prompt());
    }
  }

  @override
  void dispose() {
    _svc.profile.removeListener(_onProfile);
    _svc.lastError.removeListener(_onError);
    _svc.sessions.removeListener(_onSession);
    _resumeTimer?.cancel();
    super.dispose();
  }

  void _onProfile() {
    final inNow = _svc.loggedIn;
    if (_wasIn && !inNow) {
      // logged out / deleted / kicked: back to the account screen
      navKey.currentState?.popUntil((r) => r.isFirst);
    }
    _wasIn = inNow;
    if (inNow) _resuming = false;
    if (mounted) setState(() {});
  }

  void _onError() {
    if (_resuming && _svc.lastError.value?.$1 == 'auth' && mounted) setState(() => _resuming = false);
  }

  /// New session: "Faire le tutoriel ?" right after creating an account, or
  /// at login with 0 games played and the tutorial never done here.
  void _onSession() {
    final p = _svc.profile.value;
    if (p == null || Settings.wasTutoPrompted(p.user)) return;
    final ask = _svc.sessionIsNew || (p.games == 0 && !Settings.tutorialDone);
    if (!ask) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && _svc.loggedIn) _prompt();
    });
  }

  Future<void> _prompt() async {
    if (!mounted) return;
    final nav = Navigator.of(context);
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xB3000000),
      builder: (_) => const _TutorialPrompt(),
    );
    final user = _svc.me;
    Settings.markTutoPrompted(user);
    if (yes != true) return;
    final c = MatchController.tutorialMatch(name: Settings.name, hero: Settings.hero);
    nav.push(magicRoute<void>(GameScreen(controller: c)));
  }

  @override
  Widget build(BuildContext context) {
    if (_bypass || _svc.loggedIn) return widget.child;
    if (_resuming && _svc.hasToken) return const ConnectingScreen();
    return const AccountScreen(gate: true);
  }
}

/// "Faire le tutoriel ?" dialog: OUI / NON, PLUS TARD.
class _TutorialPrompt extends StatelessWidget {
  const _TutorialPrompt();

  @override
  Widget build(BuildContext context) {
    final u = (MediaQuery.sizeOf(context).height / 400).clamp(0.8, 1.3).toDouble();
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 380 * u),
        child: GlassPanel(
          padding: EdgeInsets.fromLTRB(22 * u, 18 * u, 22 * u, 16 * u),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: GoldText('FAIRE LE TUTORIEL ?', style: titleStyle(18 * u, spacing: 3))),
            SizedBox(height: 10 * u),
            Text('Apprends les bases en 3 minutes.',
                textAlign: TextAlign.center,
                style: uiStyle(13.5 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3)),
            SizedBox(height: 16 * u),
            Row(children: [
              Expanded(
                child: MagicButton(
                    label: 'NON, PLUS TARD',
                    secondary: true,
                    height: 40 * u,
                    onTap: () => Navigator.of(context).pop(false)),
              ),
              SizedBox(width: 10 * u),
              Expanded(
                child: MagicButton(
                    label: 'OUI', height: 40 * u, sound: Sfx.uiConfirm, onTap: () => Navigator.of(context).pop(true)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
