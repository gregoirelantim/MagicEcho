// 5v5 lobby, champion select and result screens on small and large phones
// (landscape): no overflow in every phase, class tabs filter the grid.
// ART_OUT=/dir also saves captures.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/net/online.dart';
import 'package:magic_echo/ui/moba_draft_screen.dart';
import 'package:magic_echo/ui/moba_ui.dart';
import 'package:magic_echo/ui/play_pages.dart';
import 'package:magic_echo/ui/result_screen.dart';
import 'package:magic_echo/ui/theme.dart';

Map<String, dynamic> seat(String user, int pos,
        {int hero = -1,
        bool locked = false,
        bool me = false,
        bool bot = false,
        bool acting = false,
        bool banner = false,
        int ban = -1}) =>
    {
      'user': user,
      'hero': hero,
      'locked': locked,
      'me': me,
      'pos': pos,
      'bot': bot,
      'acting': acting,
      'banner': banner,
      'ban': ban,
      'banLocked': false,
    };

final blind = DraftInfo.fromJson({
  't': 'draft', 'moba': true, 'kind': 'blind', 'phase': 'pick', 'time': 24, 'total': 30,
  'mode': GameMode.moba.index, 'ranked': false, 'players': 10, 'side': 1, 'turnTeam': -1, 'bansPerTeam': 0,
  'bans': [<int>[], <int>[]],
  'team': [
    seat('Morgane', 0, hero: 8, locked: true, bot: true),
    seat('Toi', 1, hero: 3, me: true, acting: true),
    seat('Lyra_77_longpseudo', 2, hero: 0, acting: true),
    seat('Torvald', 3, bot: true, acting: true),
    seat('Selene', 4, hero: 4, locked: true, bot: true),
  ],
  'enemy': <Object>[],
  'owned': [0, 3, 5],
  'taken': [8, 4],
});

final ban = DraftInfo.fromJson({
  't': 'draft', 'moba': true, 'kind': 'draft', 'phase': 'ban', 'time': 4, 'total': 20,
  'mode': GameMode.moba.index, 'ranked': true, 'players': 10, 'side': 0, 'turnTeam': -1, 'bansPerTeam': 1,
  'bans': [
    [7],
    <int>[]
  ],
  'team': [
    seat('Morgane', 0, bot: true),
    seat('Krag', 1),
    seat('Toi', 2, me: true, banner: true, ban: 7),
    seat('Torvald', 3, bot: true),
    seat('Selene', 4, bot: true),
  ],
  'enemy': [for (final n in ['Ignis', 'Faelan', 'Orin', 'Bram', 'Mira']) seat(n, -1, bot: true)],
  'owned': [0, 1, 4, 5],
  'taken': <int>[],
});

final turn = DraftInfo.fromJson({
  't': 'draft', 'moba': true, 'kind': 'draft', 'phase': 'pick', 'time': 17, 'total': 20,
  'mode': GameMode.moba.index, 'ranked': true, 'players': 10, 'side': 0, 'turnTeam': 0, 'bansPerTeam': 1,
  'bans': [
    [7],
    [11]
  ],
  'team': [
    seat('Morgane', 0, hero: 10, locked: true, bot: true),
    seat('Krag', 1, hero: 3, acting: true),
    seat('Toi', 2, hero: 0, me: true, acting: true),
    seat('Torvald', 3, bot: true),
    seat('Selene', 4, bot: true),
  ],
  'enemy': [
    seat('Ignis', -1, hero: 5, locked: true, bot: true),
    seat('Faelan', -1, hero: 8, locked: true, bot: true),
    for (final n in ['Orin', 'Bram', 'Mira']) seat(n, -1, bot: true),
  ],
  'owned': [0, 1, 4],
  'taken': [7, 11, 10, 5, 8],
});

final fin = DraftInfo.fromJson({
  't': 'draft', 'moba': true, 'kind': 'draft', 'phase': 'finalize', 'time': 8, 'total': 10,
  'mode': GameMode.moba.index, 'ranked': true, 'players': 10, 'side': 1, 'turnTeam': -1, 'bansPerTeam': 1,
  'bans': [
    [7],
    [11]
  ],
  'team': [
    for (final (i, h) in const [10, 3, 0, 9, 2].indexed) seat(['Morgane', 'Krag', 'Toi', 'Torvald', 'Selene'][i], i, hero: h, locked: true, me: i == 2),
  ],
  'enemy': [
    for (final (i, h) in const [8, 6, 1, 5, 4].indexed) seat(['Ignis', 'Faelan', 'Orin', 'Bram', 'Mira'][i], -1, hero: h, locked: true, bot: true),
  ],
  'owned': [0],
  'taken': [7, 11, 10, 3, 9, 2, 8, 6, 1, 5, 4],
});

Map<String, Object?> mrank(int steps, {int ranked = 12, int wins = 7, int shields = 1}) {
  final r = MobaRanks.of(steps);
  return {
    'steps': steps, 'tier': r.tier, 'div': r.division, 'marks': r.marks, 'need': r.need,
    'label': MobaRanks.label(steps), 'short': MobaRanks.shortLabel(steps),
    'games': 20, 'wins': wins, 'ranked': ranked, 'streak': 0, 'shields': shields,
  };
}

Future<void> shot(WidgetTester tester, GlobalKey key, String name) async {
  final out = Platform.environment['ART_OUT'];
  if (out == null) return;
  final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final img = await tester.runAsync(() => b.toImage(pixelRatio: 1.5));
  final bytes = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

/// The game's fonts (the test font is far wider: false overflows).
Future<void> loadFonts() async {
  Future<ByteData> file(String f) => File('assets/fonts/$f').readAsBytes().then((b) => ByteData.sublistView(b));
  await (FontLoader('Cinzel')..addFont(file('Cinzel.ttf'))).load();
  await (FontLoader('Barlow')
        ..addFont(file('BarlowCondensed-Medium.ttf'))
        ..addFont(file('BarlowCondensed-SemiBold.ttf'))
        ..addFont(file('BarlowCondensed-Bold.ttf')))
      .load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  const sizes = [Size(667, 375), Size(932, 430)];

  for (final size in sizes) {
    final tag = '${size.width.toInt()}';
    for (final (name, info) in [('blind', blind), ('ban', ban), ('turn', turn), ('final', fin)]) {
      testWidgets('champion select $name fits $tag', (tester) async {
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        final src = ValueNotifier<DraftInfo?>(info);
        await tester.pumpWidget(MaterialApp(
            theme: magicTheme(), home: RepaintBoundary(key: key, child: MobaDraftScreen(source: src))));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        // Five allies with their position, and the class tabs.
        expect(find.byType(PositionIcon), findsWidgets);
        for (final t in ['TOUS', 'COMBATTANT', 'TANK', 'MAGE', 'ASSASSIN', 'TIREUR', 'SOUTIEN']) {
          expect(find.descendant(of: find.byType(MagicTabs), matching: find.text(t)), findsOneWidget);
        }
        await shot(tester, key, 'draft_${name}_$tag');
        // The enemy team is hidden in blind pick, shown in draft.
        expect(find.text('MASQUÉ'), info.blind ? findsNWidgets(5) : findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('class tabs filter the grid $tag', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final src = ValueNotifier<DraftInfo?>(blind);
      await tester.pumpWidget(MaterialApp(theme: magicTheme(), home: MobaDraftScreen(source: src)));
      await tester.pump(const Duration(milliseconds: 400));
      Finder cell(HeroDef h) => find.descendant(of: find.byType(GridView), matching: find.text(h.name.toUpperCase()));
      expect(cell(Heroes.kael), findsOneWidget);
      expect(cell(Heroes.pyra), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(MagicTabs), matching: find.text('TIREUR')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      for (final h in Heroes.all) {
        expect(cell(h), h.hasClass(HeroClass.marksman) ? findsOneWidget : findsNothing, reason: h.name);
      }
      await tester.tap(find.descendant(of: find.byType(MagicTabs), matching: find.text('SOUTIEN')));
      await tester.pump(const Duration(milliseconds: 400));
      for (final h in Heroes.all) {
        expect(cell(h), h.hasClass(HeroClass.support) ? findsOneWidget : findsNothing, reason: h.name);
      }
      await tester.tap(find.descendant(of: find.byType(MagicTabs), matching: find.text('TOUS')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(cell(Heroes.vhar), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('mode select and 5v5 lobby fit $tag', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final svc = OnlineService.I;
      svc.profile.value = Profile.fromJson({
        'user': 'Toi', 'gold': 820, 'owned': [0, 4, 5], 'rank': 'Or II · 45 LP', 'rp': 1310,
        'moba': mrank(MobaRanks.tierStart(3) + 7),
        'positions': [2, 0, 1, 3, 4],
      });
      svc.party.value = PartyInfo.fromJson({
        'id': 1, 'leader': 'Toi', 'mode': GameMode.moba.index, 'ranked': true, 'searching': false,
        'members': [
          {'user': 'Toi', 'hero': 0, 'mrank': 'Or III', 'mtier': 3, 'mgames': 12, 'pos': [2, 0, 1, 3, 4]},
          {'user': 'Lyra_77', 'hero': 4, 'mrank': 'Fer IV', 'mtier': 0, 'mgames': 0, 'pos': [4, 3, 2, 1, 0]},
          {'user': 'Krag', 'hero': 5, 'mrank': 'Argent I', 'mtier': 2, 'mgames': 30, 'pos': [1, 0, 2, 3, 4]},
          {'user': 'Morwen', 'hero': 1, 'mrank': 'Maître', 'mtier': 7, 'mgames': 90, 'pos': [3, 2, 0, 1, 4]},
        ],
      });
      addTearDown(() {
        svc.profile.value = null;
        svc.party.value = null;
      });
      final u = (size.height / 400).clamp(0.8, 1.3).toDouble();
      final time = ValueNotifier<double>(0);
      final key = GlobalKey();
      Widget page(Widget w) => MaterialApp(
          theme: magicTheme(),
          home: RepaintBoundary(
              key: key,
              // the lobby's rail and top bar
              child: Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.only(left: 64 * u, top: 52 * u), child: w)))));
      for (final q in [0, 1, 2]) {
        await tester.pumpWidget(page(ModesPage(
            u: u, time: time, queue: q, mode: GameMode.moba, loggedIn: true,
            onQueue: (_) {}, onMode: (_) {}, onBack: () {}, onConfirm: () {}, onTutorial: () {})));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'modes queue $q');
        if (q == 1) await shot(tester, key, 'modes_$tag');
      }
      expect(find.text('ARÈNE 5C5'), findsWidgets);
      await tester.pumpWidget(page(PartyPage(
          u: u, time: time, onBack: () {}, onChangeMode: () {}, onInvite: () {}, onSearch: () {})));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      // Ranked 5v5: no party of four.
      expect(find.text('CLASSÉE : SEUL, À 2, À 3 OU À 5'), findsOneWidget);
      expect(find.byType(PositionPrefsStrip), findsOneWidget);
      await shot(tester, key, 'party_$tag');
      // Position preferences dialog.
      await tester.tap(find.byType(PositionPrefsStrip));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      for (final p in MobaPosition.values) {
        expect(find.text(p.label), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('5v5 result fits $tag', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final gold = MobaRanks.tierStart(3);
      for (final (name, json) in [
        ('win', {'won': true, 'lp': 1, 'mbefore': mrank(gold + 3), 'mafter': mrank(gold + 4), 'shieldEarned': true}),
        ('promo', {'won': true, 'lp': 1, 'mbefore': mrank(gold + 4), 'mafter': mrank(gold + 5)}),
        ('loss', {'won': false, 'lp': -1, 'mbefore': mrank(gold + 3), 'mafter': mrank(gold + 2)}),
        ('shield', {'won': false, 'lp': 0, 'shield': true, 'mbefore': mrank(gold + 3), 'mafter': mrank(gold + 3)}),
      ]) {
        final key = GlobalKey();
        final r = ResultInfo.fromJson({'moba': true, 'ranked': true, 'placement': 1, 'places': 2, 'gold': 96, ...json});
        await tester.pumpWidget(MaterialApp(
            theme: magicTheme(), home: RepaintBoundary(key: key, child: ResultView(result: r, onClose: () {}))));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 4));
        expect(tester.takeException(), isNull, reason: name);
        expect(find.text(json['won'] == true ? 'VICTOIRE' : 'DÉFAITE'), findsWidgets);
        await shot(tester, key, 'result_${name}_$tag');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      }
    });
  }
}
