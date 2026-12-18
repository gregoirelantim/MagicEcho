import 'package:flutter/foundation.dart';
import 'package:game_core/data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent player settings.
class Settings {
  static SharedPreferences? _p;

  static String name = 'Mage';
  static int hero = 0;
  static GameMode mode = GameMode.moba;
  static String server = '';

  /// Group code (play with friends, same team). Not persisted.
  static String party = '';
  static bool tutorialDone = false;

  /// Accounts that answered (or completed) the "Faire le tutoriel ?"
  /// prompt on this device: it is not shown to them again.
  static final Set<String> tutoPrompted = {};

  static bool wasTutoPrompted(String user) => tutoPrompted.contains(user.toLowerCase());

  static void markTutoPrompted(String user) {
    if (user.isEmpty || !tutoPrompted.add(user.toLowerCase())) return;
    save();
  }

  /// Capture builds only (`--dart-define=ME_CAPTURES=true`): web query
  /// parameters may open matches without an account. Never in a shipped
  /// build: an account is mandatory to play.
  static const bool captures = bool.fromEnvironment('ME_CAPTURES');

  // Audio (0..1).
  static double masterVolume = 0.9;
  static double musicVolume = 0.6;
  static double sfxVolume = 0.9;

  /// Frame-rate cap: 30 (battery), 60 or 120 (fast phones, 120 Hz screens).
  static int fps = 60;

  /// Shows the measured frame rate in matches.
  static bool showFps = false;

  /// Auto-aim priority: 0 auto (nearest, sticky), 1 lowest HP %, 2 closest.
  static int targetPriority = 0;

  /// Custom item builds by hero id (ShopItems indexes, in order).
  static final Map<String, List<int>> builds = {};

  /// The build used by quick buy for [hero] (custom, else the default).
  static List<int> buildFor(int hero) {
    final id = Heroes.byIndex(hero).id;
    final b = builds[id];
    if (b != null && b.isNotEmpty && b.every(ShopItems.valid)) return b;
    return ShopItems.defaultBuild(hero);
  }

  static void setBuild(int hero, List<int>? build) {
    final id = Heroes.byIndex(hero).id;
    if (build == null) {
      builds.remove(id);
    } else {
      builds[id] = List.of(build);
    }
    save();
  }

  // Controls.
  /// Size of the ability buttons (0.85..1.2).
  static double buttonScale = 1.0;

  /// Joystick fixed at its home position (else it follows the thumb).
  static bool fixedJoystick = false;

  /// Left-handed: joystick on the right, buttons on the left.
  static bool leftHanded = false;

  /// Manual aim sensitivity (0.6..1.5): higher = shorter drag for full range.
  static double aimSensitivity = 1.0;

  /// Vibrations on hits and eliminations.
  static bool haptics = true;

  /// Spends skill points automatically (ultimate first, then spell 1, 2, 3).
  static bool autoUpgrade = false;

  /// Buys the next item of the build as soon as it is affordable.
  static bool autoBuy = false;

  // Display.
  /// Camera zoom: 0 close, 1 standard, 2 wide.
  static int cameraZoom = 1;

  /// 5v5: second summoner spell (spell id; empty: by position).
  static String summoner = '';

  /// Graphics quality: 0 low (no lingering ground effects nor ambient
  /// particles), 1 high.
  static int graphics = 1;

  /// Colour-blind palette: allies blue, enemies orange (instead of red).
  static bool colorBlind = false;

  /// Last queue played from the mode select: 0 normal, 1 ranked, 2 training.
  static int lastQueue = 0;

  /// Whether a match was played at least once (shows the quick replay).
  static bool playedOnce = false;

  /// Average matchmaking wait (s), 0 = no data yet.
  static double queueAvg = 0;

  /// View height multiplier of [cameraZoom]: 560 / 630 / 760 world units
  /// of view height (kViewHeight = 630 is the default).
  static double get zoomFactor => const [640 / 720, 1.0, 840 / 720][cameraZoom.clamp(0, 2)];

  // Local career stats (shown in the profile).
  static int games = 0;
  static int wins = 0;
  static int top3 = 0;
  static int kills = 0;
  static double damage = 0;

  static int get xp => games * 20 + kills * 50 + wins * 200 + top3 * 40;
  static int get level => 1 + xp ~/ 500;
  static double get levelProgress => (xp % 500) / 500;

  static Future<void> load() async {
    try {
      _p = await SharedPreferences.getInstance();
    } catch (_) {
      _p = null;
    }
    final p = _p;
    name = p?.getString('name') ?? 'Mage${DateTime.now().millisecond % 100}';
    hero = (p?.getInt('hero') ?? 0).clamp(0, Heroes.all.length - 1);
    // The 5v5 arena is the main mode: selected once for everyone, then the
    // player's own choice is kept.
    mode = (p?.getBool('arenaDefault') ?? false)
        ? GameMode.values[(p?.getInt('mode') ?? 0).clamp(0, GameMode.values.length - 1)]
        : GameMode.moba;
    server = p?.getString('server') ?? '';
    serverCustom = p?.getBool('serverCustom') ?? false;
    // The address baked into the build wins unless the player chose another.
    if (builtInServer.isNotEmpty && !serverCustom) server = builtInServer;
    tutorialDone = p?.getBool('tutorialDone') ?? false;
    tutoPrompted
      ..clear()
      ..addAll(p?.getStringList('tutoPrompted') ?? const []);
    masterVolume = p?.getDouble('volMaster') ?? 0.9;
    musicVolume = p?.getDouble('volMusic') ?? 0.6;
    sfxVolume = p?.getDouble('volSfx') ?? 0.9;
    fps = const [30, 60, 120].contains(p?.getInt('fps')) ? p!.getInt('fps')! : 60;
    showFps = p?.getBool('showFps') ?? false;
    targetPriority = (p?.getInt('targetPriority') ?? 0).clamp(0, 2);
    builds.clear();
    for (final e in p?.getStringList('builds') ?? const <String>[]) {
      final k = e.indexOf(':');
      if (k <= 0) continue;
      final items = [for (final s in e.substring(k + 1).split(',')) int.tryParse(s) ?? -1];
      if (items.every(ShopItems.valid)) builds[e.substring(0, k)] = items;
    }
    buttonScale = (p?.getDouble('buttonScale') ?? 1.0).clamp(0.85, 1.2);
    fixedJoystick = p?.getBool('fixedJoystick') ?? false;
    leftHanded = p?.getBool('leftHanded') ?? false;
    aimSensitivity = (p?.getDouble('aimSensitivity') ?? 1.0).clamp(0.6, 1.5);
    haptics = p?.getBool('haptics') ?? true;
    autoUpgrade = p?.getBool('autoUpgrade2') ?? false;
    autoBuy = p?.getBool('autoBuy') ?? false;
    cameraZoom = (p?.getInt('cameraZoom') ?? 1).clamp(0, 2);
    summoner = p?.getString('summoner') ?? '';
    graphics = (p?.getInt('graphics') ?? 1).clamp(0, 1);
    colorBlind = p?.getBool('colorBlind') ?? false;
    lastQueue = (p?.getInt('lastQueue') ?? 0).clamp(0, 2);
    playedOnce = p?.getBool('playedOnce') ?? false;
    queueAvg = p?.getDouble('queueAvg') ?? 0;
    games = p?.getInt('games') ?? 0;
    wins = p?.getInt('wins') ?? 0;
    top3 = p?.getInt('top3') ?? 0;
    kills = p?.getInt('kills') ?? 0;
    damage = p?.getDouble('damage') ?? 0;
    if (server.isEmpty) server = defaultServer;
    // Captures: ?showfps=1
    if (kIsWeb) {
      final q = Uri.base.queryParameters;
      if (q.containsKey('showfps')) showFps = true;
      // Captures: ?lefty=1, ?cb=1, ?zoom=0..2, ?gfx=0..1, ?btn=85..120.
      if (q.containsKey('lefty')) leftHanded = q['lefty'] != '0';
      if (q.containsKey('cb')) colorBlind = q['cb'] != '0';
      cameraZoom = (int.tryParse(q['zoom'] ?? '') ?? cameraZoom).clamp(0, 2);
      graphics = (int.tryParse(q['gfx'] ?? '') ?? graphics).clamp(0, 1);
      final b = int.tryParse(q['btn'] ?? '');
      if (b != null) buttonScale = (b / 100).clamp(0.85, 1.2);
    }
  }

  static Future<void> save() async {
    final p = _p;
    if (p == null) return;
    await p.setString('name', name);
    await p.setInt('hero', hero);
    await p.setInt('mode', mode.index);
    await p.setBool('arenaDefault', true);
    await p.setString('server', server);
    await p.setBool('serverCustom', serverCustom);
    await p.setBool('tutorialDone', tutorialDone);
    await p.setStringList('tutoPrompted', tutoPrompted.toList());
    await p.setDouble('volMaster', masterVolume);
    await p.setDouble('volMusic', musicVolume);
    await p.setDouble('volSfx', sfxVolume);
    await p.setInt('fps', fps);
    await p.setBool('showFps', showFps);
    await p.setInt('targetPriority', targetPriority);
    await p.setStringList('builds', [for (final e in builds.entries) '${e.key}:${e.value.join(',')}']);
    await p.setDouble('buttonScale', buttonScale);
    await p.setBool('fixedJoystick', fixedJoystick);
    await p.setBool('leftHanded', leftHanded);
    await p.setDouble('aimSensitivity', aimSensitivity);
    await p.setBool('haptics', haptics);
    await p.setBool('autoUpgrade2', autoUpgrade);
    await p.setBool('autoBuy', autoBuy);
    await p.setInt('cameraZoom', cameraZoom);
    await p.setString('summoner', summoner);
    await p.setInt('graphics', graphics);
    await p.setBool('colorBlind', colorBlind);
    await p.setInt('lastQueue', lastQueue);
    await p.setBool('playedOnce', playedOnce);
    await p.setDouble('queueAvg', queueAvg);
    await p.setInt('games', games);
    await p.setInt('wins', wins);
    await p.setInt('top3', top3);
    await p.setInt('kills', kills);
    await p.setDouble('damage', damage);
  }

  static void recordMatch({required int placement, required int kills, required double damage, required bool won}) {
    games++;
    if (won) wins++;
    if (placement <= 3) top3++;
    Settings.kills += kills;
    Settings.damage += damage;
    save();
  }

  /// Server baked in at build time: --dart-define=SERVER=https://...
  static const String _builtInServer = String.fromEnvironment('SERVER');
  static String get builtInServer => _builtInServer;

  /// The player typed another server than the built-in one.
  static bool serverCustom = false;

  /// On the web the game is served by the game server itself.
  static String get defaultServer {
    if (_builtInServer.isNotEmpty) return _builtInServer;
    if (kIsWeb) {
      final b = Uri.base;
      return '${b.scheme}://${b.host}${b.hasPort && b.port != 80 && b.port != 443 ? ':${b.port}' : ''}';
    }
    return '';
  }
}
