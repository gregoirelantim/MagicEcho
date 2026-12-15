import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/settings.dart';
import '../net/online.dart';
import 'glyphs.dart';
import 'theme.dart';
import 'widgets.dart';

const _unreachable = 'Serveur injoignable. Vérifie l\'adresse, et que le serveur et le tunnel tournent sur le PC.';
const _offlineFixed =
    'Le serveur de jeu ne répond pas pour le moment (il est peut-être éteint). Réessaie dans un instant.';

/// The build ships its server and the player did not pick another one.
bool get _fixedServer => Settings.builtInServer.isNotEmpty && !Settings.serverCustom;

/// First thing shown on phones: the game server must be known (and
/// reachable) before signing in. The web build is served by the server
/// itself, so it skips this.
class StartupGate extends StatefulWidget {
  final Widget child;
  const StartupGate({super.key, required this.child});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  // 0 checking, 1 needs a server, 2 ready
  int _phase = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Captures: ?servergate=1 shows the screen on the web too.
    if (kIsWeb && !Uri.base.queryParameters.containsKey('servergate')) {
      _phase = 2;
    } else if (kIsWeb) {
      _phase = 1;
      _error = Uri.base.queryParameters['servergate'] == '2' ? _unreachable : null;
    } else if (Settings.server.isEmpty) {
      _phase = 1;
    } else {
      _check();
    }
  }

  Future<void> _check() async {
    final ok = await OnlineService.I.connect().timeout(const Duration(seconds: 8), onTimeout: () => false);
    if (!mounted) return;
    setState(() {
      _phase = ok ? 2 : 1;
      _error = ok ? null : (_fixedServer ? _offlineFixed : _unreachable);
    });
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case 2:
        return widget.child;
      case 1:
        return ServerScreen(
          error: _error,
          onConnected: () => setState(() => _phase = 2),
          onOffline: () => setState(() => _phase = 2),
        );
      default:
        return const _Connecting();
    }
  }
}

class _Connecting extends StatelessWidget {
  const _Connecting();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MagicColors.bgDeep,
      body: Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: BackdropPainter(_still, MagicColors.violet)),
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('MAGIC ECHO', style: titleStyle(34, color: MagicColors.goldLight, spacing: 8)),
            const SizedBox(height: 22),
            const SizedBox(
                width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: MagicColors.gold)),
            const SizedBox(height: 14),
            Text('CONNEXION AU SERVEUR…', style: capsStyle(12)),
          ]),
        ),
      ]),
    );
  }
}

final _still = ValueNotifier<double>(0);

/// Asks for the game server address and checks that it answers.
class ServerScreen extends StatefulWidget {
  final String? error;

  /// Startup mode: called once connected / when the player goes offline.
  final VoidCallback? onConnected;
  final VoidCallback? onOffline;

  const ServerScreen({super.key, this.error, this.onConnected, this.onOffline});

  /// Opened from the menus; resolves to true once connected.
  static Future<bool> open(BuildContext context, {bool unreachable = false}) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ServerScreen(error: unreachable ? _unreachable : null)),
    );
    return ok ?? false;
  }

  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  late final TextEditingController _ctl = TextEditingController(text: Settings.server);
  bool _busy = false;
  String? _error;

  /// Built-in server at startup: no address field unless asked for.
  late bool _simple = _startup && _fixedServer;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await OnlineService.I.connect().timeout(const Duration(seconds: 8), onTimeout: () => false);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : _offlineFixed;
    });
    if (ok) widget.onConnected!();
  }

  bool get _startup => widget.onConnected != null;

  @override
  void initState() {
    super.initState();
    _error = widget.error;
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isNotEmpty) setState(() => _ctl.text = t);
  }

  Future<void> _connect() async {
    if (_busy) return;
    final url = _ctl.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Colle d\'abord l\'adresse du serveur.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await OnlineService.I.setServer(url);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : _unreachable;
    });
    if (!ok) return;
    if (_startup) {
      widget.onConnected!();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MagicColors.bgDeep,
      resizeToAvoidBottomInset: true,
      body: Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: BackdropPainter(_still, MagicColors.violet)),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child:
                    Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    if (!_startup)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: MagicButton(
                            label: '',
                            glyph: Glyph.back,
                            secondary: true,
                            height: 38,
                            onTap: () => Navigator.of(context).pop(false)),
                      ),
                    Expanded(
                        child: Text('MAGIC ECHO', style: titleStyle(30, color: MagicColors.goldLight, spacing: 7))),
                  ]),
                  const SizedBox(height: 6),
                  Text('CONNEXION AU SERVEUR', style: capsStyle(12, color: MagicColors.gold, spacing: 3)),
                  const SizedBox(height: 14),
                  if (!_simple) ...[
                    Text(
                      'Pour jouer en ligne et te connecter à ton compte, colle l\'adresse du serveur '
                      '(par exemple https://xxxx.trycloudflare.com).',
                      style: uiStyle(14, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (!_simple)
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _ctl,
                          enabled: !_busy,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          style: uiStyle(15, weight: FontWeight.w600),
                          decoration: const InputDecoration(
                            hintText: 'https://…',
                            prefixIcon: Padding(
                                padding: EdgeInsets.all(11),
                                child: GlyphIcon(Glyph.server, size: 18, color: MagicColors.goldDark)),
                          ),
                          onSubmitted: (_) => _connect(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      MagicButton(label: 'COLLER', secondary: true, height: 44, onTap: _paste),
                    ]),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2, right: 8),
                        child: GlyphIcon(Glyph.warning, size: 16, color: MagicColors.danger),
                      ),
                      Expanded(
                          child: Text(_error!,
                              style: uiStyle(13, color: MagicColors.danger, weight: FontWeight.w600, height: 1.25))),
                    ]),
                  ],
                  const SizedBox(height: 18),
                  Row(children: [
                    if (_startup) ...[
                      Expanded(
                        child: MagicButton(
                            label: 'HORS LIGNE',
                            secondary: true,
                            height: 48,
                            enabled: !_busy,
                            onTap: () => widget.onOffline!()),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      flex: 2,
                      child: _busy
                          ? const SizedBox(
                              height: 48,
                              child: Center(
                                  child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(strokeWidth: 2.4, color: MagicColors.gold))))
                          : MagicButton(
                              label: _simple ? 'RÉESSAYER' : 'SE CONNECTER',
                              height: 48,
                              onTap: _simple ? _retry : _connect),
                    ),
                  ]),
                  if (_startup) ...[
                    const SizedBox(height: 10),
                    Text('Hors ligne : entraînement contre des bots et tutoriel uniquement.',
                        textAlign: TextAlign.center, style: uiStyle(12, color: MagicColors.textFaint)),
                  ],
                  if (_simple) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton(
                        onPressed: () => setState(() => _simple = false),
                        child: Text('Utiliser un autre serveur', style: uiStyle(12, color: MagicColors.textDim)),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
