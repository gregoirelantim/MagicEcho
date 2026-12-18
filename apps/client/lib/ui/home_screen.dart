import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:game_core/data.dart';
import 'package:game_core/game_core.dart' show BotBrain, protocolVersion;

import '../app/settings.dart';
import '../audio/sound.dart';
import '../game/art/icons.dart';
import '../game/match_controller.dart';
import '../net/online.dart';
import 'account_screen.dart';
import 'draft_screen.dart';
import 'emblems.dart';
import 'game_screen.dart';
import 'glyphs.dart';
import 'lobby_tabs.dart';
import 'moba_ui.dart';
import 'play_pages.dart';
import 'splash.dart';
import 'server_screen.dart';
import 'theme.dart';
import 'training.dart';
import 'widgets.dart';

/// Lobby pages (the rail shows home, heroes, guide, profile, settings).
enum LobbyPage { home, modes, party, heroes, guide, profile, settings }

/// Main lobby: nav rail, top bar, hero splash, play flow, collection,
/// profile.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final TextEditingController _name = TextEditingController(text: Settings.name);
  LobbyPage _page = LobbyPage.home;
  int _guideFocus = -1;
  int? _heroDetail;
  final OnlineService _svc = OnlineService.I;
  late final Listenable _net = Listenable.merge([_svc.profile, _svc.party, _svc.searching, _svc.state]);
  bool _rankedPref = false;

  /// Mode-select choices: 0 normal, 1 ranked, 2 training.
  int _queue = 0;
  GameMode _pickMode = Settings.mode;

  void _onNet() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => ambientTick(_time, d))..start();
    _net.addListener(_onNet);
    if (kIsWeb) _captureParams();
  }

  /// Web URL parameters (invite links, demos and screenshot captures).
  void _captureParams() {
    final q = Uri.base.queryParameters;
    final t = int.tryParse(q['tab'] ?? '');
    if (t != null) _page = const [LobbyPage.home, LobbyPage.heroes, LobbyPage.guide, LobbyPage.profile][t.clamp(0, 3)];
    for (final p in LobbyPage.values) {
      if (p.name == q['page']) _page = p;
    }
    final hq = int.tryParse(q['hero'] ?? '');
    if (hq != null) Settings.hero = hq.clamp(0, Heroes.all.length - 1);
    final hd = int.tryParse(q['herodetail'] ?? '');
    if (hd != null) {
      _heroDetail = hd.clamp(0, Heroes.all.length - 1);
      _page = LobbyPage.heroes;
    }
    final nq = q['name'];
    if (nq != null && nq.trim().isNotEmpty) Settings.name = nq.trim();
    final mq = q['mode']?.trim().toLowerCase();
    if (mq != null && mq.isNotEmpty) {
      // name, label or index; "duo", "squad", "escouade" also work
      final idx = int.tryParse(mq);
      for (final m in GameMode.values) {
        final l = m.label.toLowerCase();
        if (m.name == mq || l == mq || m.index == idx || mq.startsWith(m.name.substring(0, 3)) || l.startsWith(mq)) {
          Settings.mode = m;
          break;
        }
      }
    }
    _pickMode = Settings.mode;
    // Invite link: ?party=CODE joins a friend's group.
    final pq = q['party'];
    if (pq != null && pq.trim().isNotEmpty) Settings.party = _cleanCode(pq);
    if (q.containsKey('online') || (pq != null && pq.trim().isNotEmpty && q.containsKey('go'))) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _openPlay());
    }
    // ?demo=1[&hero=n&mode=solo|duos|squads]: a bot plays a training match.
    // ?freetrain=1: the free training ground (captures).
    if (q.containsKey('freetrain')) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final ds = [for (final t in (q['freetrain'] ?? '').split(',')) int.tryParse(t) ?? -1]
            .where((h) => h >= 0 && h < Heroes.all.length)
            .toList();
        final c = MatchController.training(
            name: Settings.name, hero: Settings.hero, dummies: ds.isEmpty ? const [1, 3, 4] : ds.take(4).toList());
        Navigator.of(context).push(magicRoute<void>(GameScreen(controller: c)));
      });
    }
    // ?play=1: the same training match, played by the controls (captures).
    if (q.containsKey('demo') || q.containsKey('play')) {
      final skip = double.tryParse(q['skip'] ?? '') ?? 0;
      final bot = q.containsKey('demo');
      SchedulerBinding.instance.addPostFrameCallback((_) => _training(autopilot: bot, skip: skip));
    }
    // Captures of the online screens.
    if (q.containsKey('account')) {
      SchedulerBinding.instance.addPostFrameCallback((_) => AccountScreen.open(context));
    }
    final demo = q.containsKey('lobbydemo') ||
        q.containsKey('modesdemo') ||
        q.containsKey('partydemo') ||
        q.containsKey('resultdemo') ||
        q.containsKey('invitedemo');
    if (demo) {
      final squad = q['party5'] != null;
      _svc.profile.value = Profile.fromJson({
        'user': 'Toi',
        'email': 'toi@exemple.fr',
        'gold': 820,
        'owned': [0, 1, 4, 5],
        'rp': 1310,
        'elo': 1290,
        'rank': Ranks.label(1310, 1290),
        'games': 42,
        'wins': 6,
        'top3': 15,
        'kills': 120,
        'ranked': 18,
      });
      _svc.party.value = PartyInfo.fromJson({
        'id': 1,
        'leader': 'Toi',
        'mode': squad ? GameMode.squads.index : GameMode.duos.index,
        'ranked': true,
        'searching': q.containsKey('searching'),
        'members': [
          {'user': 'Toi', 'rank': Ranks.shortLabel(1310), 'rp': 1310, 'hero': Settings.hero},
          {'user': 'Lyra_77', 'rank': Ranks.shortLabel(900), 'rp': 900, 'hero': 4},
          if (squad) ...[
            {'user': 'Morwen', 'rank': Ranks.shortLabel(1620), 'rp': 1620, 'hero': 1},
            {'user': 'Krag', 'rank': Ranks.shortLabel(760), 'rp': 760, 'hero': 6},
          ],
        ],
      });
      _rankedPref = true;
      if (q.containsKey('searching')) _svc.searching.value = 23;
      if (q.containsKey('modesdemo')) {
        _page = LobbyPage.modes;
        _queue = 1;
        _pickMode = GameMode.duos;
      }
      if (q.containsKey('partydemo')) _page = LobbyPage.party;
      if (q.containsKey('board')) {
        _svc.board.value = BoardInfo.fromJson({
          'top': [
            for (final (u, rp, elo) in const [
              ('Seraphine', 3120, 1688),
              ('Nyx_Arcana', 2950, 1590),
              ('Valdrek', 2610, 1400),
              ('Morwen', 2260, 1350),
              ('Ilyan', 1880, 1320),
              ('Toi', 1310, 1290),
              ('Krag', 1150, 1210),
              ('Lyra_77', 900, 1180),
              ('Ombrelune', 620, 1100),
              ('Tharos', 240, 1000),
            ])
              {
                'user': u,
                'rp': rp,
                'elo': elo,
                'rank': Ranks.label(math.min(rp, Ranks.masterPoints), elo),
                'games': 20
              },
          ],
          'me': {'rank': Ranks.label(1310, 1290), 'pos': 6},
        });
      }
      if (q.containsKey('resultdemo')) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _svc.result.value = ResultInfo.fromJson({
            'placement': 2,
            'places': 5,
            'gold': 64,
            'ranked': true,
            'lp': 27,
            'before': 'Or I · 83 LP',
            'after': 'Platine IV · 10 LP',
          });
        });
      }
      if (q.containsKey('invitedemo')) {
        SchedulerBinding.instance.addPostFrameCallback((_) => _svc.invite.value = const InviteInfo(7, 'Lyra_77'));
      }
    }
    if (q.containsKey('draftdemo')) {
      _svc.draft.value = DraftInfo.fromJson({
        'time': 17,
        'mode': GameMode.duos.index,
        'ranked': true,
        'players': 10,
        'owned': [0, 1, 4, 5],
        'team': [
          {'user': 'Toi', 'hero': 1, 'locked': false, 'me': true},
          {'user': 'Lyra_77', 'hero': 4, 'locked': true, 'me': false},
        ],
      });
      SchedulerBinding.instance
          .addPostFrameCallback((_) => Navigator.of(context).push(magicRoute<void>(const DraftScreen())));
    }
    // ?tuto=step[&hero=n]: opens the tutorial at a given step (captures).
    // ?tuto=step[&chapter=2]
    final tuto = int.tryParse(q['tuto'] ?? '');
    if (tuto != null) {
      final ch = int.tryParse(q['chapter'] ?? '') == 2 ? 2 : 1;
      SchedulerBinding.instance.addPostFrameCallback((_) => _tutorial(step: tuto, chapter: ch));
    }
  }

  @override
  void dispose() {
    _net.removeListener(_onNet);
    _ticker.dispose();
    _time.dispose();
    _name.dispose();
    super.dispose();
  }

  HeroDef get hero => Heroes.byIndex(Settings.hero);

  void _saveName() {
    Settings.name = _name.text.trim().isEmpty ? 'Mage' : _name.text.trim();
    Settings.save();
  }

  void _setHero(int i) => setState(() {
        Settings.hero = (i + Heroes.all.length) % Heroes.all.length;
        Settings.save();
      });

  void _go(LobbyPage p) => setState(() {
        _page = p;
        if (p != LobbyPage.guide) _guideFocus = -1;
        if (p != LobbyPage.heroes) _heroDetail = null;
      });

  /// Mode shown in the play panel (the party's when online).
  GameMode get _mode => _svc.party.value?.mode ?? Settings.mode;
  bool get _ranked => (_svc.party.value?.ranked ?? _rankedPref) && _mode != GameMode.quick;

  // ---------------------------------------------------------------- actions

  void _training({bool autopilot = false, double skip = 0}) {
    _saveName();
    MatchController make() {
      final seed = (DateTime.now().millisecondsSinceEpoch ^ math.Random().nextInt(1 << 30)) & 0x7FFFFFFF;
      final c = MatchController.offline(seed: seed, mode: Settings.mode, name: Settings.name, hero: Settings.hero);
      if (autopilot) c.autopilot = BotBrain(c.myId, seed, skill: 0.9);
      if (skip > 0) c.fastForward(skip);
      return c;
    }

    void open(NavigatorState nav, {bool replace = false}) {
      final route = magicRoute<void>(Builder(
        builder: (ctx) => GameScreen(
          controller: make(),
          onReplay: () => open(Navigator.of(ctx), replace: true),
        ),
      ));
      if (replace) {
        nav.pushReplacement(route);
      } else {
        nav.push(route);
      }
    }

    open(Navigator.of(context));
  }

  /// Free training: dummies picked in a dialog, optional no cooldowns.
  Future<void> _freeTraining() async {
    final r = await showTrainingSetup(context);
    if (r == null || !mounted) return;
    _saveName();
    final c = MatchController.training(name: Settings.name, hero: Settings.hero, dummies: r.$1)..noCooldowns = r.$2;
    Navigator.of(context).push(magicRoute<void>(GameScreen(controller: c)));
  }

  void _tutorial({int step = 0, int chapter = 1}) {
    _saveName();
    final c = MatchController.tutorialMatch(name: Settings.name, hero: Settings.hero, chapter: chapter);
    if (step > 0) {
      c.fastForward(3.5);
      c.tutorial?.jumpTo(step);
      c.fastForward(0.5);
    }
    Navigator.of(context).push(magicRoute<void>(GameScreen(controller: c))).then((_) {
      if (mounted) setState(() {});
    });
  }

  /// JOUER on the home page: the party lobby when grouped or searching,
  /// the mode select otherwise.
  void _openPlay() {
    final p = _svc.party.value;
    if (_svc.loggedIn && (_svc.searching.value != null || (p != null && p.members.length > 1))) {
      _go(LobbyPage.party);
      return;
    }
    setState(() {
      _pickMode = _mode;
      _queue = _ranked ? 1 : 0;
    });
    _go(LobbyPage.modes);
  }

  /// CONFIRMER on the mode select.
  Future<void> _confirmMode() async {
    Settings.lastQueue = _queue;
    if (_queue == 2) {
      Settings.mode = _pickMode;
      Settings.save();
      _training();
      return;
    }
    final ranked = _queue == 1 && _pickMode != GameMode.quick;
    _saveName();
    final reachable = Settings.server.isNotEmpty &&
        await _svc.connect().timeout(const Duration(seconds: 8), onTimeout: () => false);
    if (!reachable) {
      if (!mounted) return;
      final ok = await ServerScreen.open(context, unreachable: Settings.server.isNotEmpty);
      if (!ok) return;
    }
    if (!mounted) return;
    if (!_svc.loggedIn) {
      final ok = await AccountScreen.open(context);
      if (!ok || !mounted) return;
    }
    Settings.mode = _pickMode;
    Settings.save();
    _rankedPref = ranked;
    if (_svc.isLeader) {
      _svc.setMode(_pickMode, ranked);
    } else {
      _svc.messages.add((true, 'Seul le chef du groupe choisit le mode.'));
    }
    _go(LobbyPage.party);
  }

  void _search() {
    if (!_svc.loggedIn) {
      AccountScreen.open(context);
      return;
    }
    if (_svc.searching.value != null) {
      _svc.cancel();
      return;
    }
    if (!_svc.isLeader) {
      _svc.messages.add((false, 'Le chef du groupe lance la recherche.'));
      return;
    }
    _svc.search();
  }

  Future<void> _inviteDialog() async {
    final ctl = TextEditingController();
    final user = await showMagicDialog<String>(
      context,
      title: 'INVITER UN AMI',
      width: 400,
      body: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Entre le pseudo exact de ton ami. Il recevra une invitation à rejoindre ton groupe.',
            style: uiStyle(13, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.3)),
        const SizedBox(height: 12),
        TextField(
          controller: ctl,
          autofocus: true,
          style: uiStyle(15, weight: FontWeight.w600),
          decoration: const InputDecoration(
            hintText: 'Pseudo',
            prefixIcon: Padding(
                padding: EdgeInsets.all(11), child: GlyphIcon(Glyph.userPlus, size: 18, color: MagicColors.goldDark)),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
      ]),
      actions: (ctx) => [
        MagicButton(label: 'ANNULER', secondary: true, height: 38, onTap: () => Navigator.pop(ctx)),
        MagicButton(label: 'INVITER', glyph: Glyph.userPlus, height: 38, onTap: () => Navigator.pop(ctx, ctl.text)),
      ],
    );
    if (user != null && user.trim().isNotEmpty) _svc.inviteUser(user.trim());
  }

  Future<void> _serverDialog() async {
    await ServerScreen.open(context);
    if (mounted) setState(() {});
  }

  void _openGuide(int section) => setState(() {
        _page = LobbyPage.guide;
        _guideFocus = section;
      });

  static String _cleanCode(String c) {
    final s = c.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return s.length > 8 ? s.substring(0, 8) : s;
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final u = (size.height / 400).clamp(0.8, 1.3).toDouble();
    final tint = _page == LobbyPage.modes && _queue == 1
        ? MagicColors.gold
        : (_page == LobbyPage.home || _page == LobbyPage.heroes ? Color(hero.glowColor) : MagicColors.violet);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          MagicBackdrop(time: _time, tint: tint, focus: const Alignment(-0.25, -0.05)),
          SafeArea(
            child: Row(children: [
              _rail(u),
              Expanded(
                child: Column(children: [
                  _topBar(u),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0.025, 0), end: Offset.zero).animate(a),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(key: ValueKey(_page), child: _body(u)),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _body(double u) {
    switch (_page) {
      case LobbyPage.home:
        return _home(u);
      case LobbyPage.modes:
        return ModesPage(
          u: u,
          time: _time,
          queue: _queue,
          mode: _pickMode,
          loggedIn: _svc.loggedIn,
          onQueue: (q) => setState(() {
            _queue = q;
            if (q == 1 && _pickMode == GameMode.quick) _pickMode = GameMode.solo;
          }),
          onMode: (m) => setState(() => _pickMode = m),
          onBack: () => _go(LobbyPage.home),
          onConfirm: _confirmMode,
          onTutorial: _tutorial,
        );
      case LobbyPage.party:
        return PartyPage(
          u: u,
          time: _time,
          onBack: () => _go(LobbyPage.home),
          onChangeMode: () {
            setState(() {
              _pickMode = _mode;
              _queue = _ranked ? 1 : 0;
            });
            _go(LobbyPage.modes);
          },
          onInvite: _inviteDialog,
          onSearch: _search,
        );
      case LobbyPage.heroes:
        return HeroesTab(
          u: u,
          time: _time,
          onSelect: _setHero,
          detail: _heroDetail,
          onDetail: (h) => setState(() => _heroDetail = h),
        );
      case LobbyPage.guide:
        return GuideTab(
            u: u, focus: _guideFocus, onTutorial: _tutorial, onAdvancedTutorial: () => _tutorial(chapter: 2));
      case LobbyPage.profile:
        return ProfileTab(
          u: u,
          time: _time,
          name: _name,
          onNameChanged: _saveName,
          onLogin: () => AccountScreen.open(context),
          onSettings: () => _go(LobbyPage.settings),
        );
      case LobbyPage.settings:
        return SettingsTab(
          u: u,
          onEditServer: _serverDialog,
          onLogin: () => AccountScreen.open(context),
          onTutorial: _tutorial,
          onAdvancedTutorial: () => _tutorial(chapter: 2),
          version: 'v0.1 · protocole $protocolVersion',
        );
    }
  }

  // ---------------------------------------------------------------- rail

  Widget _rail(double u) {
    const items = [
      (LobbyPage.home, Glyph.home, 'ACCUEIL'),
      (LobbyPage.heroes, Glyph.heroes, 'HÉROS'),
      (LobbyPage.guide, Glyph.guide, 'GUIDE'),
      (LobbyPage.profile, Glyph.profile, 'PROFIL'),
    ];
    final current = switch (_page) {
      LobbyPage.modes || LobbyPage.party => LobbyPage.home,
      final p => p,
    };
    return Container(
      width: 64 * u,
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xF2070A12), Color(0xCC070A12)]),
        border: Border(right: BorderSide(color: Color(0x1FD7B26A))),
      ),
      child: Column(children: [
        SizedBox(height: 10 * u),
        _monogram(u),
        SizedBox(height: 14 * u),
        for (final (p, g, label) in items) _railItem(u, p, g, label, current == p),
        const Spacer(),
        _railItem(u, LobbyPage.settings, Glyph.settings, 'RÉGLAGES', current == LobbyPage.settings),
        SizedBox(height: 6 * u),
      ]),
    );
  }

  Widget _monogram(double u) {
    return SizedBox(
      width: 38 * u,
      height: 38 * u,
      child: CustomPaint(
        painter: FnPainter((c, r) {
          final ctr = r.center;
          final rad = r.width / 2;
          final dia = Path()
            ..moveTo(ctr.dx, ctr.dy - rad)
            ..lineTo(ctr.dx + rad, ctr.dy)
            ..lineTo(ctr.dx, ctr.dy + rad)
            ..lineTo(ctr.dx - rad, ctr.dy)
            ..close();
          c.drawPath(
              dia,
              Paint()
                ..shader =
                    ui.Gradient.linear(r.topCenter, r.bottomCenter, const [Color(0xFF1A2236), Color(0xFF0A0E18)]));
          c.drawPath(
              dia,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2
                ..color = MagicColors.gold.withOpacity(0.8));
          final inner = Path()
            ..moveTo(ctr.dx, ctr.dy - rad * 0.78)
            ..lineTo(ctr.dx + rad * 0.78, ctr.dy)
            ..lineTo(ctr.dx, ctr.dy + rad * 0.78)
            ..lineTo(ctr.dx - rad * 0.78, ctr.dy)
            ..close();
          c.drawPath(
              inner,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.6
                ..color = MagicColors.gold.withOpacity(0.35));
          final tp = TextPainter(
            text: TextSpan(text: 'ME', style: titleStyle(rad * 0.62, color: MagicColors.goldLight, spacing: 0.5)),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(c, ctr - Offset(tp.width / 2, tp.height / 2));
        }),
      ),
    );
  }

  Widget _railItem(double u, LobbyPage p, Glyph g, String label, bool active) {
    return Pressable(
      onTap: () => _go(p),
      scale: 0.94,
      sound: Sfx.uiSelect,
      child: SizedBox(
        height: 56 * u,
        width: 64 * u,
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: active ? 1 : 0,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0x2ED7B26A), Color(0x00D7B26A)]),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 12 * u,
            bottom: 12 * u,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: active ? 2.5 : 0,
              decoration: const BoxDecoration(
                color: MagicColors.gold,
                boxShadow: [BoxShadow(color: Color(0xAAD7B26A), blurRadius: 6)],
              ),
            ),
          ),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              GlyphIcon(g, size: 21 * u, color: active ? MagicColors.goldLight : MagicColors.textDim),
              SizedBox(height: 4 * u),
              Text(label,
                  style: capsStyle(8.5 * u, color: active ? MagicColors.goldLight : MagicColors.textDim, spacing: 1.1)),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- top bar

  Widget _topBar(double u) {
    final prof = _svc.profile.value;
    return SizedBox(
      height: 52 * u,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12 * u, 6 * u, 12 * u, 4 * u),
        child: Stack(children: [
          Align(alignment: Alignment.centerLeft, child: _identity(u)),
          Align(
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                    position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(a), child: c),
              ),
              child: _svc.searching.value != null
                  ? SearchPill(
                      key: const ValueKey('pill'),
                      u: u,
                      time: _time,
                      seconds: _svc.searching.value!,
                      label: '${_ranked ? 'CLASSÉE' : 'NORMALE'} · ${_mode.label.toUpperCase()}',
                      canCancel: _svc.isLeader,
                      onTap: () => _go(LobbyPage.party),
                      onCancel: _svc.cancel,
                    )
                  : (_page == LobbyPage.home ? _brand(u) : const SizedBox.shrink(key: ValueKey('none'))),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (prof != null) ...[
                Tooltip(
                  message: 'Or : débloque des héros',
                  child: Pressable(
                    onTap: () => _go(LobbyPage.heroes),
                    child: _capsule(u, GoldAmount(prof.gold, size: 13.5 * u)),
                  ),
                ),
                SizedBox(width: 8 * u),
                Tooltip(
                  message: _mode.isMoba ? (prof.moba.unranked ? 'Arène 5c5 : non classé' : prof.moba.label) : prof.rank,
                  child: Pressable(
                    onTap: () => _go(LobbyPage.profile),
                    child: _capsule(
                      u,
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        RankEmblem(
                            tier: _mode.isMoba ? prof.moba.tier : Ranks.tierOf(prof.rp),
                            size: 24 * u,
                            dim: _mode.isMoba && prof.moba.unranked),
                        SizedBox(width: 4 * u),
                        Text(_mode.isMoba ? mobaRankShort(prof.moba) : RankLabel.parse(prof.rank).short,
                            style: capsStyle(11 * u,
                                color: Color(tierColor(_mode.isMoba ? prof.moba.tier : Ranks.tierOf(prof.rp))),
                                spacing: 1.2)),
                      ]),
                      left: 4 * u,
                    ),
                  ),
                ),
              ] else
                MagicChip('SE CONNECTER',
                    glyph: Glyph.login,
                    height: 28 * u,
                    color: MagicColors.gold,
                    onTap: () => AccountScreen.open(context)),
              SizedBox(width: 8 * u),
              _statusButton(u),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _capsule(double u, Widget child, {double? left}) => Container(
        height: 30 * u,
        padding: EdgeInsets.fromLTRB(left ?? 10 * u, 0, 12 * u, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15 * u),
          gradient: const LinearGradient(colors: [Color(0xE6111828), Color(0xCC0A0E18)]),
          border: Border.all(color: const Color(0x40D7B26A)),
        ),
        alignment: Alignment.center,
        child: child,
      );

  Widget _brand(double u) {
    return Column(key: const ValueKey('brand'), mainAxisSize: MainAxisSize.min, children: [
      GoldText('MAGIC ECHO', style: titleStyle(17 * u, spacing: 5 * u)),
      SizedBox(height: 2 * u),
      Text('SAISON 1 · ÉVEIL DES ÉCHOS', style: capsStyle(7.5 * u, color: MagicColors.textDim, spacing: 2.6 * u)),
    ]);
  }

  Widget _identity(double u) {
    final prof = _svc.profile.value;
    final name = prof?.user ?? Settings.name;
    final rank = prof == null ? null : RankLabel.parse(prof.rank);
    return Pressable(
      onTap: () => prof != null ? _go(LobbyPage.profile) : AccountScreen.open(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 42 * u,
          height: 42 * u,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: CustomPaint(
                painter: FnPainter((c, r) {
                  final p = Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 2 * u
                    ..strokeCap = StrokeCap.round;
                  c.drawCircle(r.center, r.width / 2 - u, p..color = const Color(0x33FFFFFF));
                  c.drawArc(Rect.fromCircle(center: r.center, radius: r.width / 2 - u), -math.pi / 2,
                      math.pi * 2 * Settings.levelProgress.clamp(0.04, 1.0), false, p..color = MagicColors.gold);
                }),
              ),
            ),
            Center(child: HeroPortrait(hero: Settings.hero, size: 34 * u)),
            Positioned(
              bottom: -4 * u,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 5 * u, vertical: 0.5 * u),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B101C),
                    borderRadius: BorderRadius.circular(6 * u),
                    border: Border.all(color: MagicColors.gold.withOpacity(0.8), width: 0.8),
                  ),
                  child: Text('${Settings.level}',
                      style: uiStyle(8.5 * u, weight: FontWeight.w700, color: MagicColors.goldLight)),
                ),
              ),
            ),
          ]),
        ),
        SizedBox(width: 9 * u),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              style: uiStyle(15 * u, weight: FontWeight.w700, color: MagicColors.text, spacing: 0.6, height: 1.1)),
          SizedBox(height: 1 * u),
          if (rank != null)
            Text('NIVEAU ${Settings.level} · ${_mode.isMoba ? mobaRankShort(prof!.moba) : rank.short}',
                style: capsStyle(8.5 * u, color: MagicColors.textDim, spacing: 1.4))
          else
            Text('INVITÉ · NIVEAU ${Settings.level}',
                style: capsStyle(8.5 * u, color: MagicColors.textDim, spacing: 1.4)),
        ]),
      ]),
    );
  }

  Widget _statusButton(double u) {
    final st = _svc.state.value;
    final c = switch (st) {
      NetState.online => MagicColors.success,
      NetState.connecting => const Color(0xFFE8C06A),
      NetState.offline => const Color(0xFF7D7A8E),
    };
    final label = switch (st) {
      NetState.online => 'Serveur : en ligne',
      NetState.connecting => 'Serveur : connexion…',
      NetState.offline => 'Serveur : hors ligne',
    };
    return Stack(clipBehavior: Clip.none, children: [
      RoundGlyphButton(Glyph.settings,
          size: 32 * u, color: MagicColors.textDim, tooltip: label, onTap: () => _go(LobbyPage.settings)),
      Positioned(
        right: 0,
        top: 0,
        child: Container(
          width: 8 * u,
          height: 8 * u,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c,
            border: Border.all(color: const Color(0xFF0A0E18), width: 1.5),
            boxShadow: [BoxShadow(color: c.withOpacity(0.7), blurRadius: 5)],
          ),
        ),
      ),
    ]);
  }

  // ------------------------------------------------------------------ home

  Widget _home(double u) {
    return LayoutBuilder(builder: (context, c) {
      final rightW = (c.maxWidth * 0.33).clamp(240.0, 330.0);
      return Padding(
        padding: EdgeInsets.fromLTRB(4 * u, 0, 14 * u, 12 * u),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _showcase(u)),
          SizedBox(width: 10 * u),
          SizedBox(width: rightW, child: _playColumn(u)),
        ]),
      );
    });
  }

  Widget _showcase(double u) {
    final h = hero;
    final accent = Color(h.accentColor);
    final glow = Color(h.glowColor);
    final locked = _svc.profile.value != null && !_svc.profile.value!.owns(Settings.hero);
    return Stack(children: [
      Positioned.fill(
        child: Pressable(
          scale: 0.99,
          sound: Sfx.uiSelect,
          onTap: () => setState(() {
            _page = LobbyPage.heroes;
            _heroDetail = Settings.hero;
          }),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            child: HeroSplash(
              key: ValueKey(Settings.hero),
              hero: Settings.hero,
              time: _time,
              locked: locked,
              center: const Offset(0.56, 0.44),
              radius: 0.42,
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        top: 0,
        bottom: 60 * u,
        child: Center(
            child: RoundGlyphButton(Glyph.chevronLeft,
                size: 34 * u, color: MagicColors.goldLight, onTap: () => _setHero(Settings.hero - 1))),
      ),
      Positioned(
        right: 0,
        top: 0,
        bottom: 60 * u,
        child: Center(
            child: RoundGlyphButton(Glyph.chevronRight,
                size: 34 * u, color: MagicColors.goldLight, onTap: () => _setHero(Settings.hero + 1))),
      ),
      // name plate
      Positioned(
        left: 14 * u,
        bottom: 0,
        right: 40 * u,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Column(
            key: ValueKey(Settings.hero),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Tag(h.role.toUpperCase(), color: glow),
                SizedBox(width: 8 * u),
                Text('DIFFICULTÉ', style: capsStyle(8 * u, color: MagicColors.textDim, spacing: 1.4)),
                SizedBox(width: 4 * u),
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 7 * u,
                    height: 7 * u,
                    margin: EdgeInsets.only(left: 2.5 * u),
                    transform: Matrix4.rotationZ(math.pi / 4),
                    transformAlignment: Alignment.center,
                    color: i < h.difficulty ? MagicColors.gold : const Color(0x33FFFFFF),
                  ),
                if (locked) ...[
                  SizedBox(width: 10 * u),
                  MagicChip('${HeroShop.price(Settings.hero)}',
                      leading: GoldCoin(size: 12 * u), glyph: Glyph.lock, height: 20 * u, color: MagicColors.gold),
                ],
              ]),
              SizedBox(height: 4 * u),
              GoldText(h.name.toUpperCase(),
                  style: titleStyle(38 * u, spacing: 8 * u).copyWith(
                    shadows: [Shadow(color: glow.withOpacity(0.5), blurRadius: 24)],
                  ),
                  colors: const [Color(0xFFFFFBEF), Color(0xFFF1DFAF), Color(0xFFC9A35E)]),
              Text(h.title.toUpperCase(), style: capsStyle(11 * u, color: accent, spacing: 4 * u)),
              SizedBox(height: 8 * u),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final slot in const [0, 1, 2, 5, 3])
                  Padding(
                    padding: EdgeInsets.only(right: 5 * u),
                    child: Tooltip(
                      message: h.spells[slot].name,
                      child: SpellIcon(spell: h.spells[slot].index, size: 28 * u, ultimate: slot == 3),
                    ),
                  ),
              ]),
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _playColumn(double u) {
    final logged = _svc.loggedIn;
    final searching = _svc.searching.value;
    final p = _svc.party.value;
    String fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    final (label, sub) = searching != null
        ? ('EN RECHERCHE', '${fmt(searching)} / ~${fmt(queueEstimate(_mode, searching))} · VOIR LE SALON')
        : (logged && p != null && p.members.length > 1)
            ? ('JOUER', 'SALON · ${p.members.length} JOUEURS')
            : ('JOUER', '${_ranked && logged ? 'CLASSÉE' : 'NORMALE'} · ${_mode.label.toUpperCase()}');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 2 * u),
      NewsBanner(
        u: u,
        time: _time,
        onTutorial: _tutorial,
        onGuide: _openGuide,
        onHeroes: () => _go(LobbyPage.heroes),
      ),
      const Spacer(),
      _partyStrip(u),
      if (Settings.playedOnce && searching == null) ...[
        SizedBox(height: 6 * u),
        _quickReplay(u),
      ],
      SizedBox(height: 10 * u),
      PlayButton(
        u: u,
        time: _time,
        label: label,
        sub: sub,
        searching: searching != null,
        onTap: _openPlay,
      ),
      SizedBox(height: 8 * u),
      Row(children: [
        Expanded(
          flex: 3,
          child: MagicButton(
            label: 'ENTRAÎNER',
            secondary: true,
            height: 38 * u,
            onTap: _training,
          ),
        ),
        SizedBox(width: 8 * u),
        Expanded(
          flex: 2,
          child: Tooltip(
            message: 'Entraînement libre (mannequins)',
            child: MagicButton(label: 'LIBRE', secondary: true, height: 38 * u, onTap: _freeTraining),
          ),
        ),
        SizedBox(width: 8 * u),
        Tooltip(
          message: 'Tutoriel',
          child: SizedBox(
            width: 46 * u,
            child: MagicButton(label: '', glyph: Glyph.guide, secondary: true, height: 38 * u, onTap: _tutorial),
          ),
        ),
      ]),
    ]);
  }

  /// One tap to queue again the last mode played.
  Widget _quickReplay(double u) {
    final q = Settings.lastQueue;
    final m = Settings.mode;
    final queue = q == 2 ? 'ENTRAÎNEMENT' : (q == 1 && m != GameMode.quick ? 'CLASSÉE' : 'NORMALE');
    return Pressable(
      onTap: () {
        if (q == 2) {
          _training();
          return;
        }
        setState(() {
          _queue = q;
          _pickMode = m;
        });
        _confirmMode();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10 * u, vertical: 6 * u),
        decoration: BoxDecoration(
          color: const Color(0x66090D17),
          borderRadius: BorderRadius.circular(6 * u),
          border: Border.all(color: MagicColors.line),
        ),
        child: Row(children: [
          GlyphIcon(Glyph.play, size: 13 * u, color: MagicColors.gold),
          SizedBox(width: 8 * u),
          Expanded(
            child: Text('Relancer : $queue · ${m.label.toUpperCase()}',
                style: uiStyle(11 * u, weight: FontWeight.w700, color: MagicColors.text)),
          ),
          GlyphIcon(Glyph.chevronRight, size: 12 * u, color: MagicColors.gold),
        ]),
      ),
    );
  }

  Widget _partyStrip(double u) {
    if (!_svc.loggedIn) {
      return Pressable(
        onTap: () => AccountScreen.open(context),
        child: Row(children: [
          GlyphIcon(Glyph.users2, size: 18 * u, color: MagicColors.goldDark),
          SizedBox(width: 8 * u),
          Expanded(
            child: Text('Connecte-toi pour jouer en ligne et inviter tes amis',
                style: uiStyle(11.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
          ),
          GlyphIcon(Glyph.chevronRight, size: 14 * u, color: MagicColors.gold),
        ]),
      );
    }
    final p = _svc.party.value;
    final members = p?.members ?? const <PartyMember>[];
    final cap = math.max(_mode.teamSize, members.length);
    return Row(children: [
      for (var i = 0; i < math.min(5, math.max(cap, 1)); i++)
        Padding(
          padding: EdgeInsets.only(right: 6 * u),
          child: i < members.length
              ? Tooltip(
                  message: members[i].user,
                  child: Stack(clipBehavior: Clip.none, children: [
                    HeroPortrait(hero: members[i].hero, size: 30 * u, selected: members[i].user == _svc.me),
                    if (members[i].user == p?.leader && members.length > 1)
                      Positioned(
                          top: -6 * u,
                          left: 0,
                          right: 0,
                          child: Center(child: GlyphIcon(Glyph.crown, size: 11 * u, color: MagicColors.goldLight))),
                  ]),
                )
              : Pressable(
                  onTap: _inviteDialog,
                  child: Container(
                    width: 30 * u,
                    height: 30 * u,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0x66070A12),
                      border: Border.all(color: const Color(0x59D7B26A)),
                    ),
                    child: Center(child: GlyphIcon(Glyph.plus, size: 13 * u, color: MagicColors.gold)),
                  ),
                ),
        ),
      SizedBox(width: 2 * u),
      Expanded(
        child: Text(
          members.length > 1
              ? 'GROUPE · ${members.length}/${math.max(cap, 1)}'
              : (cap > 1 ? 'INVITE DES AMIS' : 'EN SOLO'),
          overflow: TextOverflow.ellipsis,
          style: capsStyle(9.5 * u, color: MagicColors.textDim, spacing: 1.4),
        ),
      ),
      if (members.length < GameMode.squads.teamSize)
        RoundGlyphButton(Glyph.userPlus,
            size: 28 * u, color: MagicColors.gold, tooltip: 'Inviter', onTap: _inviteDialog),
    ]);
  }
}

// =============================================================================

/// Framed spell icon.
class SpellIcon extends StatelessWidget {
  final int spell;
  final double size;
  final bool ultimate;
  final bool selected;
  final bool echo;
  const SpellIcon(
      {super.key,
      required this.spell,
      this.size = 28,
      this.ultimate = false,
      this.selected = false,
      this.echo = false});

  @override
  Widget build(BuildContext context) {
    final ring = selected ? MagicColors.goldLight : (ultimate ? MagicColors.gold : const Color(0x66C9B98E));
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.05),
      decoration: ShapeDecoration(
        color: const Color(0xFF070A12),
        shape: BeveledRectangleBorder(
          borderRadius: BorderRadius.circular(size * 0.2),
          side: BorderSide(color: ring, width: selected ? 1.6 : 1),
        ),
        shadows: [
          if (selected) const BoxShadow(color: Color(0x88D7B26A), blurRadius: 10),
        ],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: BeveledRectangleBorder(borderRadius: BorderRadius.circular(size * 0.16))),
        child: CustomPaint(
          painter: FnPainter((c, r) => echo ? SpellIcons.paintEcho(c, r, spell) : SpellIcons.paint(c, r, spell)),
        ),
      ),
    );
  }
}

/// Big chamfered gold call to action with a sweeping sheen.
class PlayButton extends StatelessWidget {
  final double u;
  final ValueNotifier<double> time;
  final String label, sub;
  final bool searching;
  final bool enabled;
  final VoidCallback onTap;
  final double height;
  const PlayButton({
    super.key,
    required this.u,
    required this.time,
    required this.label,
    required this.sub,
    required this.onTap,
    this.searching = false,
    this.enabled = true,
    this.height = 66,
  });

  @override
  Widget build(BuildContext context) {
    final dark = enabled ? const Color(0xFF1C1408) : MagicColors.textDim;
    final big = label.length <= 6;
    return Pressable(
      onTap: enabled ? onTap : null,
      scale: 0.975,
      sound: Sfx.uiConfirm,
      child: SizedBox(
        height: height * u,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _PlayPainter(time, searching: searching, enabled: enabled),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18 * u),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: titleStyle(big ? 25 * u : 19 * u,
                            color: searching ? const Color(0xFFE9FFFB) : dark, spacing: big ? 7 * u : 3 * u)),
                  ),
                ),
                SizedBox(height: 3 * u),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: capsStyle(9 * u,
                        color: searching
                            ? const Color(0xCCD6FFF8)
                            : (enabled ? const Color(0xB31C1408) : MagicColors.textFaint),
                        spacing: 1.8)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayPainter extends CustomPainter {
  final ValueNotifier<double> time;
  final bool searching, enabled;
  _PlayPainter(this.time, {required this.searching, required this.enabled}) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final r = Offset.zero & size;
    final cut = size.height * 0.26;
    final path = chamferPath(r, cut);
    final pulse = 0.5 + 0.5 * math.sin(t * (searching ? 4 : 2.2));
    final glowC = searching ? MagicColors.teal : const Color(0xFFE2B45C);
    if (enabled) {
      // glow: two expanded outlines, no blur
      for (var i = 3; i >= 1; i--) {
        canvas.drawPath(
            chamferPath(r.inflate(i * 2.5), cut + i * 1.2),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5
              ..color = glowC.withOpacity((0.05 + 0.06 * pulse) * (4 - i) / 3));
      }
    }
    final colors = !enabled
        ? const [Color(0xFF232A38), Color(0xFF151A25), Color(0xFF0E121A)]
        : searching
            ? const [Color(0xFF7ADCD2), Color(0xFF34867F), Color(0xFF16413F)]
            : const [Color(0xFFF8E6AE), Color(0xFFD9B266), Color(0xFFA67C3A), Color(0xFF7A5824)];
    canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
              r.topCenter, r.bottomCenter, colors, colors.length == 4 ? const [0, 0.38, 0.78, 1] : const [0, 0.55, 1]));
    canvas.save();
    canvas.clipPath(path);
    // engraved filigree lines
    final fil = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = (searching || !enabled ? Colors.white : const Color(0xFF5A3E14)).withOpacity(0.18);
    final mid = size.height / 2;
    canvas.drawLine(Offset(cut * 0.6, mid), Offset(size.width * 0.22, mid), fil);
    canvas.drawLine(Offset(size.width * 0.78, mid), Offset(size.width - cut * 0.6, mid), fil);
    // top sheen
    canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height * 0.45),
        Paint()
          ..shader = ui.Gradient.linear(
              Offset.zero, Offset(0, size.height * 0.45), [const Color(0x40FFFFFF), const Color(0x00FFFFFF)]));
    // sweeping light band
    if (enabled) {
      final ph = (t * 0.32) % 1.0;
      final x = -size.width * 0.3 + ph * size.width * 2.2;
      canvas.drawPath(
          Path()
            ..moveTo(x, 0)
            ..lineTo(x + size.height * 0.5, 0)
            ..lineTo(x, size.height)
            ..lineTo(x - size.height * 0.5, size.height)
            ..close(),
          Paint()
            ..shader = ui.Gradient.linear(Offset(x - size.height * 0.5, 0), Offset(x + size.height * 0.5, 0),
                [const Color(0x00FFFFFF), const Color(0x55FFFFFF), const Color(0x00FFFFFF)], const [0, 0.5, 1]));
    }
    canvas.restore();
    canvas.drawPath(
        chamferPath(r.deflate(2.5), cut - 1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Colors.white.withOpacity(enabled ? 0.35 : 0.08));
    canvas.drawPath(
        chamferPath(r.deflate(0.6), cut),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = !enabled
              ? const Color(0x40C9A45C)
              : searching
                  ? const Color(0xFFBFF5EE)
                  : const Color(0xFFFCEFC8));
  }

  @override
  bool shouldRepaint(covariant _PlayPainter oldDelegate) =>
      oldDelegate.searching != searching || oldDelegate.enabled != enabled;
}

/// Matchmaking pill shown at the top on every lobby page.
class SearchPill extends StatelessWidget {
  final double u;
  final ValueNotifier<double> time;
  final int seconds;
  final String label;
  final bool canCancel;
  final VoidCallback onTap;
  final VoidCallback onCancel;
  const SearchPill({
    super.key,
    required this.u,
    required this.time,
    required this.seconds,
    required this.label,
    required this.canCancel,
    required this.onTap,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final mm = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        height: 36 * u,
        padding: EdgeInsets.fromLTRB(6 * u, 0, canCancel ? 4 * u : 14 * u, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18 * u),
          gradient: const LinearGradient(colors: [Color(0xF00E2A2C), Color(0xF00A1220), Color(0xF00E2A2C)]),
          border: Border.all(color: MagicColors.teal.withOpacity(0.6)),
          boxShadow: [BoxShadow(color: MagicColors.teal.withOpacity(0.25), blurRadius: 14)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 26 * u,
            height: 26 * u,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: FnPainter((c, r) {
                  final t = time.value;
                  final ctr = r.center;
                  final rad = r.width / 2 - 2;
                  final p = Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.6
                    ..strokeCap = StrokeCap.round;
                  c.drawCircle(ctr, rad, p..color = MagicColors.teal.withOpacity(0.2));
                  c.drawArc(Rect.fromCircle(center: ctr, radius: rad), t * 4, 1.6, false, p..color = MagicColors.teal);
                  c.drawArc(Rect.fromCircle(center: ctr, radius: rad * 0.6), -t * 3, 1.2, false,
                      p..color = MagicColors.goldLight.withOpacity(0.8));
                  c.drawCircle(ctr, 1.8, Paint()..color = MagicColors.goldLight);
                }, repaintOn: time),
              ),
            ),
          ),
          SizedBox(width: 8 * u),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('RECHERCHE DE PARTIE', style: capsStyle(9 * u, color: const Color(0xFFBFF5EE), spacing: 1.6)),
            Text(label, style: capsStyle(7.5 * u, color: MagicColors.textDim, spacing: 1.2)),
          ]),
          SizedBox(width: 12 * u),
          Text(mm, style: uiStyle(17 * u, weight: FontWeight.w700, color: Colors.white, spacing: 1)),
          if (canCancel) ...[
            SizedBox(width: 8 * u),
            Tooltip(
              message: 'Annuler la recherche',
              child: Pressable(
                onTap: onCancel,
                scale: 0.9,
                child: Container(
                  width: 28 * u,
                  height: 28 * u,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0x33E0705E),
                    border: Border.all(color: MagicColors.danger.withOpacity(0.6)),
                  ),
                  child: Center(child: GlyphIcon(Glyph.close, size: 13 * u, color: const Color(0xFFFFB4A8))),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

// =============================================================================

class _News {
  final String kicker, title, text;
  final Color accent;
  final void Function(Canvas, Rect)? art;
  final List<int>? portraits;
  final VoidCallback onTap;
  const _News(this.kicker, this.title, this.text, this.accent, this.onTap, {this.art, this.portraits});
}

/// One elegant rotating news banner.
class NewsBanner extends StatefulWidget {
  final double u;
  final ValueNotifier<double> time;
  final VoidCallback onTutorial;
  final ValueChanged<int> onGuide;
  final VoidCallback onHeroes;
  const NewsBanner(
      {super.key,
      required this.u,
      required this.time,
      required this.onTutorial,
      required this.onGuide,
      required this.onHeroes});

  @override
  State<NewsBanner> createState() => _NewsBannerState();
}

class _NewsBannerState extends State<NewsBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(vsync: this, duration: const Duration(seconds: 7))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _next(1);
    })
    ..forward();
  int _i = 0;

  List<_News> get _items => [
        if (!Settings.tutorialDone)
          _News('NOUVEAU JOUEUR', 'Tutoriel interactif', 'Les bases en quelques minutes : combat, farm, or et boutique, Échos.',
              const Color(0xFFE2B866), widget.onTutorial,
              art: (c, r) => SpellIcons.paint(c, r, Spells.zenithArrow.index)),
        _News('MÉCANIQUE', 'Les Échos', "Ramasse l'écho d'un ennemi éliminé et lance son ultime.",
            const Color(0xFFB48CFF), () => widget.onGuide(3),
            art: (c, r) => SpellIcons.paintEcho(c, r, Spells.meteorRain.index)),
        _News('CARTE', "Pierres d'écho", 'Canalise ${GameConfig.runestoneChannel.toString().replaceAll('.', ',')} s pour révéler les ennemis proches à ton équipe.',
            const Color(0xFF5CE0D6), () => widget.onGuide(4),
            art: paintRunestoneIcon),
        _News('NOUVEAUX HÉROS', 'Brann & Kael', "Le gardien runique et l'archer astral rejoignent l'arène.",
            MagicColors.gold, widget.onHeroes,
            portraits: const [4, 5]),
      ];

  void _next(int d) {
    if (!mounted) return;
    setState(() => _i = (_i + d) % _items.length);
    _progress.forward(from: 0);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final items = _items;
    final n = items[_i % items.length];
    return Pressable(
      onTap: n.onTap,
      scale: 0.985,
      child: SizedBox(
        height: 118 * u,
        child: CustomPaint(
          foregroundPainter: FiligreePainter(color: n.accent),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 700),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: CurvedAnimation(parent: a, curve: const Interval(0.5, 1, curve: Curves.easeOut)),
                child: SlideTransition(
                  position: Tween(begin: const Offset(0.04, 0), end: Offset.zero)
                      .animate(CurvedAnimation(parent: a, curve: const Interval(0.5, 1, curve: Curves.easeOutCubic))),
                  child: child,
                ),
              ),
              child: Container(
                key: ValueKey(_i),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                    colors: [Color.lerp(n.accent, const Color(0xFF0A0E18), 0.72)!, const Color(0xF20A0E18)],
                  ),
                ),
                child: Stack(children: [
                  Positioned(
                    right: -30 * u,
                    top: -20 * u,
                    bottom: -20 * u,
                    width: 170 * u,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(colors: [n.accent.withOpacity(0.28), n.accent.withOpacity(0)]),
                      ),
                    ),
                  ),
                  Positioned(right: 10 * u, top: 0, bottom: 8 * u, child: Center(child: _art(n, 80 * u))),
                  Padding(
                    padding: EdgeInsets.fromLTRB(14 * u, 12 * u, 100 * u, 14 * u),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.kicker, style: capsStyle(8.5 * u, color: n.accent, spacing: 2)),
                      SizedBox(height: 3 * u),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(n.title,
                            maxLines: 1, style: titleStyle(14 * u, color: MagicColors.text, spacing: 0.4)),
                      ),
                      SizedBox(height: 5 * u),
                      Expanded(
                        child: Text(n.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style:
                                uiStyle(11.5 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.25)),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ).withIndicator(u, items.length, _i, _progress, n.accent);
  }

  Widget _art(_News n, double s) {
    final p = n.portraits;
    if (p != null) {
      return SizedBox(
        width: s,
        height: s,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: -s * 0.28, top: s * 0.08, child: HeroPortrait(hero: p[0], size: s * 0.74)),
          Positioned(left: s * 0.26, top: s * 0.2, child: HeroPortrait(hero: p[1], size: s * 0.74, selected: true)),
        ]),
      );
    }
    return Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: n.accent.withOpacity(0.35), blurRadius: 18)],
      ),
      child: CustomPaint(painter: FnPainter(n.art!)),
    );
  }
}

extension on Widget {
  Widget withIndicator(double u, int count, int index, Animation<double> progress, Color accent) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      this,
      SizedBox(height: 6 * u),
      Row(children: [
        for (var i = 0; i < count; i++)
          Expanded(
            child: Container(
              height: 2,
              margin: EdgeInsets.only(right: i < count - 1 ? 4 * u : 0),
              color: const Color(0x22FFFFFF),
              alignment: Alignment.centerLeft,
              child: i == index
                  ? RepaintBoundary(
                      child: AnimatedBuilder(
                      animation: progress,
                      builder: (_, __) => FractionallySizedBox(
                        widthFactor: progress.value,
                        child: Container(color: accent),
                      ),
                    ))
                  : (i < index ? Container(color: accent.withOpacity(0.45)) : null),
            ),
          ),
      ]),
    ]);
  }
}
