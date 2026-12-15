import 'package:flutter/foundation.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';

import 'settings.dart';

/// Asks Android for the screen refresh rate matching [Settings.fps]: the
/// fastest mode for 120, the mode closest to 60 Hz otherwise (many phones
/// keep apps at 60 Hz unless asked). iOS follows the app's Info.plist
/// (ProMotion allowed); lower caps are applied by the game loop itself.
Future<void> applyDisplayMode() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    if (Settings.fps >= 120) {
      await FlutterDisplayMode.setHighRefreshRate();
      return;
    }
    final active = await FlutterDisplayMode.active;
    final modes = (await FlutterDisplayMode.supported)
        .where((m) => m.width == active.width && m.height == active.height && m.refreshRate >= 59)
        .toList()
      ..sort((a, b) => (a.refreshRate - 60).abs().compareTo((b.refreshRate - 60).abs()));
    if (modes.isNotEmpty) await FlutterDisplayMode.setPreferredMode(modes.first);
  } catch (_) {}
}
