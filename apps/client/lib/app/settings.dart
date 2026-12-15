import 'package:flutter/foundation.dart';
import 'package:game_core/data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent player settings.
class Settings {
  static SharedPreferences? _p;

  static String name = 'Mage';
  static int hero = 0;
  static GameMode mode = GameMode.solo;
  static String server = '';

  /// Group code (play with friends, same team). Not persisted.
  static String party = '';
  static bool tutorialDone = false;

  // Audio (0..1).
  static double masterVolume = 0.9;
  static double musicVolume = 0.6;
  static double sfxVolume = 0.9;

  /// Frame-rate cap: 30 (battery), 60 or 120 (fast phones, 120 Hz screens).
  static int fps = 60;

  /// Shows the measured frame rate in matches.
  static bool showFps = false;

  /// Auto-aim priority: 0 lowest HP, 1 lowest HP %, 2 closest.
  static int targetPriority = 0;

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
    mode = GameMode.values[(p?.getInt('mode') ?? 0).clamp(0, GameMode.values.length - 1)];
    server = p?.getString('server') ?? '';
    serverCustom = p?.getBool('serverCustom') ?? false;
    // The address baked into the build wins unless the player chose another.
    if (builtInServer.isNotEmpty && !serverCustom) server = builtInServer;
    tutorialDone = p?.getBool('tutorialDone') ?? false;
    masterVolume = p?.getDouble('volMaster') ?? 0.9;
    musicVolume = p?.getDouble('volMusic') ?? 0.6;
    sfxVolume = p?.getDouble('volSfx') ?? 0.9;
    fps = const [30, 60, 120].contains(p?.getInt('fps')) ? p!.getInt('fps')! : 60;
    showFps = p?.getBool('showFps') ?? false;
    targetPriority = (p?.getInt('targetPriority') ?? 0).clamp(0, 2);
    games = p?.getInt('games') ?? 0;
    wins = p?.getInt('wins') ?? 0;
    top3 = p?.getInt('top3') ?? 0;
    kills = p?.getInt('kills') ?? 0;
    damage = p?.getDouble('damage') ?? 0;
    if (server.isEmpty) server = defaultServer;
    // Captures: ?showfps=1
    if (kIsWeb && Uri.base.queryParameters.containsKey('showfps')) showFps = true;
  }

  static Future<void> save() async {
    final p = _p;
    if (p == null) return;
    await p.setString('name', name);
    await p.setInt('hero', hero);
    await p.setInt('mode', mode.index);
    await p.setString('server', server);
    await p.setBool('serverCustom', serverCustom);
    await p.setBool('tutorialDone', tutorialDone);
    await p.setDouble('volMaster', masterVolume);
    await p.setDouble('volMusic', musicVolume);
    await p.setDouble('volSfx', sfxVolume);
    await p.setInt('fps', fps);
    await p.setBool('showFps', showFps);
    await p.setInt('targetPriority', targetPriority);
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
