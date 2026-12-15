import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../app/oauth_config.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import '../net/online.dart';
import 'emblems.dart';
import 'glyphs.dart';
import 'splash.dart';
import 'theme.dart';
import 'widgets.dart';

/// Sign in / create an account / enter the email code.
class AccountScreen extends StatefulWidget {
  /// Startup gate (an account is mandatory): no way back, the gate swaps
  /// to the lobby once signed in.
  final bool gate;
  const AccountScreen({super.key, this.gate = false});

  /// Opens the screen; completes with true once signed in.
  static Future<bool> open(BuildContext context) async {
    if (OnlineService.I.loggedIn) return true;
    final r = await Navigator.of(context).push<bool>(magicRoute<bool>(const AccountScreen()));
    return r == true;
  }

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> with SingleTickerProviderStateMixin {
  final _svc = OnlineService.I;
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  bool _create = false;
  bool _busy = false;
  final _login = TextEditingController();
  final _email = TextEditingController();
  final _user = TextEditingController(text: Settings.name.startsWith('Mage') ? '' : Settings.name);
  final _pass = TextEditingController();
  final _code = TextEditingController();
  String? _localError;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => ambientTick(_time, d))..start();
    _svc.profile.addListener(_onProfile);
    _svc.lastError.addListener(_onError);
    _svc.verifyEmail.addListener(_onVerify);
    _svc.oauthPending.addListener(_onOAuthPending);
    _svc.connect();
  }

  @override
  void dispose() {
    _svc.profile.removeListener(_onProfile);
    _svc.lastError.removeListener(_onError);
    _svc.verifyEmail.removeListener(_onVerify);
    _svc.oauthPending.removeListener(_onOAuthPending);
    _ticker.dispose();
    _time.dispose();
    for (final c in [_login, _email, _user, _pass, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onProfile() {
    if (widget.gate) return;
    if (_svc.profile.value != null && mounted) Navigator.of(context).pop(true);
  }

  void _onError() {
    if (_svc.lastError.value != null) Sound.I.play(Sfx.uiError);
    setState(() => _busy = false);
  }

  void _onOAuthPending() => setState(() {
        _busy = false;
        final p = _svc.oauthPending.value;
        if (p != null) _user.text = p.$2;
      });

  /// Sign in with Apple (iPhone): the identity token goes to the server.
  Future<void> _apple() async {
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      final cred = await SignInWithApple.getAppleIDCredential(
          scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName]);
      final token = cred.identityToken;
      if (token == null) throw Exception('no token');
      await _svc.oauth('apple', token, name: cred.givenName ?? '');
    } on SignInWithAppleAuthorizationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.code != AuthorizationErrorCode.canceled) _localError = 'Connexion Apple impossible, réessaie.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _localError = 'Connexion Apple impossible, réessaie.';
      });
    }
  }

  static bool get _appleAvailable => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get _googleAvailable =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  static final GoogleSignIn _google = GoogleSignIn(
    scopes: const ['email', 'profile'],
    clientId: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS ? OAuthConfig.googleIosClientId : null,
    serverClientId: OAuthConfig.googleServerClientId,
  );

  /// Google Sign-In (Android / iPhone): the ID token goes to the server.
  Future<void> _googleSignIn() async {
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      await _google.signOut(); // always let the player pick the account
      final account = await _google.signIn();
      if (account == null) {
        if (mounted) setState(() => _busy = false); // cancelled
        return;
      }
      final token = (await account.authentication).idToken;
      if (token == null) throw Exception('no id token');
      await _svc.oauth('google', token, name: account.displayName ?? '');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _localError = 'Connexion Google impossible, réessaie.';
      });
    }
  }

  Widget _googleButton(double u) => SizedBox(
        height: 42 * u,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8 * u),
          child: InkWell(
            borderRadius: BorderRadius.circular(8 * u),
            onTap: _busy ? null : _googleSignIn,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('G',
                  style: TextStyle(
                      fontSize: 19 * u, fontWeight: FontWeight.w800, color: const Color(0xFF4285F4), height: 1)),
              SizedBox(width: 10 * u),
              Text('Continuer avec Google',
                  style: TextStyle(fontSize: 15 * u, fontWeight: FontWeight.w600, color: const Color(0xFF1F1F1F))),
            ]),
          ),
        ),
      );

  Widget _oauthButtons(double u) {
    if (!_appleAvailable && !_googleAvailable) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 12 * u),
      Row(children: [
        const Expanded(child: Divider(color: MagicColors.line)),
        Padding(
            padding: EdgeInsets.symmetric(horizontal: 10 * u),
            child: Text('OU', style: capsStyle(9 * u, spacing: 2))),
        const Expanded(child: Divider(color: MagicColors.line)),
      ]),
      SizedBox(height: 10 * u),
      if (_appleAvailable) ...[
        SizedBox(
          height: 42 * u,
          child: SignInWithAppleButton(
            text: 'Continuer avec Apple',
            style: SignInWithAppleButtonStyle.white,
            borderRadius: BorderRadius.circular(8 * u),
            onPressed: _busy ? () {} : _apple,
          ),
        ),
        SizedBox(height: 8 * u),
      ],
      if (_googleAvailable) _googleButton(u),
      _errorLine(u, 'oauth'),
    ]);
  }

  /// First Apple / Google sign-in: choose the unique username.
  Widget _usernameForm(double u) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: GlyphIcon(Glyph.user, size: 30 * u, color: MagicColors.gold)),
      SizedBox(height: 6 * u),
      Center(child: GoldText('CHOISIS TON PSEUDO', style: titleStyle(15 * u, spacing: 3))),
      SizedBox(height: 10 * u),
      Text('C\'est le nom que les autres joueurs verront. Il est unique et définitif.',
          textAlign: TextAlign.center,
          style: uiStyle(12 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3)),
      SizedBox(height: 12 * u),
      TextField(
        controller: _user,
        style: uiStyle(15, weight: FontWeight.w600),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_]')), LengthLimitingTextInputFormatter(16)],
        decoration: _deco('Pseudo (unique)', Glyph.user),
        onSubmitted: (_) => _chooseName(),
      ),
      _errorLine(u, 'oauthName'),
      SizedBox(height: 14 * u),
      _busy
          ? SizedBox(height: 42 * u, child: const Center(child: CircularProgressIndicator(strokeWidth: 2, color: MagicColors.gold)))
          : MagicButton(label: 'VALIDER', height: 42 * u, sound: Sfx.uiConfirm, onTap: _chooseName),
      TextButton(onPressed: () => _svc.oauthPending.value = null, child: const Text('RETOUR')),
    ]);
  }

  void _chooseName() {
    final name = _user.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_]{3,16}$').hasMatch(name)) {
      setState(() => _localError = 'Pseudo : 3 à 16 caractères (lettres, chiffres, _).');
      return;
    }
    setState(() {
      _busy = true;
      _localError = null;
    });
    _svc.oauthName(name);
  }

  void _onVerify() => setState(() {
        _busy = false;
        _code.clear();
      });

  void _submit() {
    setState(() => _localError = null);
    if (_svc.verifyEmail.value != null) {
      final code = _code.text.trim();
      if (code.length != 6) return setState(() => _localError = 'Le code fait 6 chiffres.');
      setState(() => _busy = true);
      _svc.verify(code);
      return;
    }
    if (_create) {
      final email = _email.text.trim();
      final user = _user.text.trim();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        return setState(() => _localError = 'Adresse email invalide.');
      }
      if (!RegExp(r'^[A-Za-z0-9_]{3,16}$').hasMatch(user)) {
        return setState(() => _localError = 'Pseudo : 3 à 16 caractères (lettres, chiffres, _).');
      }
      if (_pass.text.length < 6) return setState(() => _localError = 'Mot de passe : 6 caractères minimum.');
      setState(() => _busy = true);
      _svc.register(email, user, _pass.text);
    } else {
      if (_login.text.trim().isEmpty || _pass.text.isEmpty) {
        return setState(() => _localError = 'Entre ton email (ou pseudo) et ton mot de passe.');
      }
      setState(() => _busy = true);
      _svc.login(_login.text.trim(), _pass.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final u = (size.height / 400).clamp(0.8, 1.3).toDouble();
    final hero = Settings.hero;
    final formW = (size.width * 0.42).clamp(300.0, 440.0);
    return Scaffold(
      backgroundColor: MagicColors.bgDeep,
      resizeToAvoidBottomInset: true,
      body: Stack(children: [
        Positioned.fill(
            child: MagicBackdrop(time: _time, tint: MagicColors.violet, focus: const Alignment(-0.45, -0.2))),
        SafeArea(
          child: Row(children: [
            // ---- pitch
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  bottom: 120 * u,
                  child: HeroSplash(hero: hero, time: _time, center: const Offset(0.5, 0.52), radius: 0.4),
                ),
                if (!widget.gate)
                  Positioned(
                    left: 14 * u,
                    top: 10 * u,
                    child: RoundGlyphButton(Glyph.back,
                        size: 34 * u,
                        color: MagicColors.goldLight,
                        tooltip: 'Retour',
                        onTap: () => Navigator.pop(context, false)),
                  ),
                Positioned(
                  left: 20 * u,
                  right: 20 * u,
                  bottom: 16 * u,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    GoldText('MAGIC ECHO', style: titleStyle(26 * u, spacing: 7 * u)),
                    SizedBox(height: 3 * u),
                    Text('TON COMPTE GARDE TA PROGRESSION', style: capsStyle(8.5 * u, spacing: 2.6 * u)),
                    SizedBox(height: 10 * u),
                    Row(children: [
                      _perk(u, GoldCoin(size: 20 * u), 'De l\'or à chaque partie', 'pour débloquer des héros'),
                      _perk(u, RankEmblem(tier: 3, size: 26 * u), 'Parties classées', 'de Fer à Maître'),
                      _perk(u, GlyphIcon(Glyph.users2, size: 20 * u, color: MagicColors.goldLight),
                          'Joue avec tes amis', 'invite-les par pseudo'),
                    ]),
                  ]),
                ),
              ]),
            ),
            // ---- form
            SizedBox(
              width: formW,
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(8 * u, 12 * u, 20 * u, 12 * u),
                  child: GlassPanel(
                    padding: EdgeInsets.fromLTRB(20 * u, 14 * u, 20 * u, 16 * u),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: ValueListenableBuilder<String?>(
                        valueListenable: _svc.verifyEmail,
                        builder: (context, email, _) => _svc.oauthPending.value != null
                            ? _usernameForm(u)
                            : email != null
                                ? _verifyForm(u, email)
                                : _mainForm(u),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _perk(double u, Widget icon, String a, String b) {
    return Expanded(
      child: Row(children: [
        Container(
          width: 34 * u,
          height: 34 * u,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xB3070A12),
            border: Border.all(color: MagicColors.gold.withOpacity(0.35)),
          ),
          child: Center(child: icon),
        ),
        SizedBox(width: 7 * u),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(a,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: uiStyle(11.5 * u, weight: FontWeight.w700, color: MagicColors.text)),
            Text(b,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
          ]),
        ),
      ]),
    );
  }

  void _setCreate(bool v) => setState(() {
        _create = v;
        _localError = null;
      });

  InputDecoration _deco(String label, Glyph g) => InputDecoration(
        labelText: label,
        prefixIcon:
            Padding(padding: const EdgeInsets.all(11), child: GlyphIcon(g, size: 18, color: MagicColors.goldDark)),
      );

  Widget _submitButton(double u, String label) => _busy
      ? SizedBox(
          height: 42 * u,
          child: const Center(
              child: SizedBox(
                  width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: MagicColors.gold))))
      : MagicButton(label: label, height: 42 * u, sound: Sfx.uiConfirm, onTap: _submit);

  Widget _mainForm(double u) {
    final fs = uiStyle(15, weight: FontWeight.w600);
    return Column(
        key: ValueKey(_create),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MagicTabs(
              labels: const ['CONNEXION', 'CRÉER UN COMPTE'],
              index: _create ? 1 : 0,
              onChanged: (i) => _setCreate(i == 1)),
          SizedBox(height: 14 * u),
          if (_create) ...[
            TextField(
              controller: _email,
              style: fs,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: _deco('Adresse email', Glyph.mail),
            ),
            SizedBox(height: 9 * u),
            TextField(
              controller: _user,
              style: fs,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_]')),
                LengthLimitingTextInputFormatter(16)
              ],
              decoration: _deco('Pseudo (unique)', Glyph.user),
            ),
          ] else
            TextField(
              controller: _login,
              style: fs,
              autofillHints: const [AutofillHints.username],
              decoration: _deco('Email ou pseudo', Glyph.user),
            ),
          SizedBox(height: 9 * u),
          TextField(
            controller: _pass,
            style: fs,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: _deco('Mot de passe', Glyph.key),
            onSubmitted: (_) => _submit(),
          ),
          _errorLine(u, _create ? 'register' : 'login'),
          SizedBox(height: 14 * u),
          _submitButton(u, _create ? 'CRÉER MON COMPTE' : 'SE CONNECTER'),
          _oauthButtons(u),
          SizedBox(height: 9 * u),
          Text(
              _create
                  ? 'Un code de vérification sera envoyé à ton adresse email.'
                  : 'Pas encore de compte ? Crée-le en quelques secondes.',
              textAlign: TextAlign.center,
              style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ]);
  }

  Widget _verifyForm(double u, String email) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: GlyphIcon(Glyph.mail, size: 30 * u, color: MagicColors.gold)),
      SizedBox(height: 6 * u),
      Center(child: GoldText('VÉRIFIE TON EMAIL', style: titleStyle(15 * u, spacing: 3))),
      SizedBox(height: 4 * u),
      const Center(child: GoldDivider(width: 120)),
      SizedBox(height: 10 * u),
      Text(
        _svc.mailConfigured
            ? 'Un code à 6 chiffres a été envoyé à\n$email'
            : 'Serveur de test sans email configuré : le code est affiché dans la console du serveur.',
        textAlign: TextAlign.center,
        style: uiStyle(12.5 * u, color: MagicColors.text, weight: FontWeight.w500, height: 1.3),
      ),
      SizedBox(height: 12 * u),
      TextField(
        controller: _code,
        autofocus: true,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: titleStyle(22 * u, spacing: 12 * u, color: MagicColors.goldLight),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        decoration: const InputDecoration(hintText: '······'),
        onChanged: (v) {
          if (v.length == 6) _submit();
        },
      ),
      _errorLine(u, 'verify'),
      SizedBox(height: 12 * u),
      _submitButton(u, 'VALIDER'),
      SizedBox(height: 6 * u),
      Row(children: [
        TextButton(onPressed: _svc.resend, child: const Text('RENVOYER LE CODE')),
        const Spacer(),
        TextButton(onPressed: () => _svc.verifyEmail.value = null, child: const Text('RETOUR')),
      ]),
    ]);
  }

  Widget _errorLine(double u, String forType) {
    return ValueListenableBuilder<(String, String)?>(
      valueListenable: _svc.lastError,
      builder: (context, err, _) {
        final msg = _localError ?? ((err != null && (err.$1 == forType || err.$1 == 'resend')) ? err.$2 : null);
        if (msg == null) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(top: 9 * u),
          child: Row(children: [
            GlyphIcon(Glyph.warning, size: 14 * u, color: MagicColors.danger),
            SizedBox(width: 6 * u),
            Expanded(
                child: Text(msg, style: uiStyle(11.5 * u, color: const Color(0xFFFFA696), weight: FontWeight.w600))),
          ]),
        );
      },
    );
  }
}
