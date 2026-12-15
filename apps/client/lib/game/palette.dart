import 'dart:ui';

import '../app/settings.dart';

/// Team colours of rings, bars, minimap dots and outlines. The colour-blind
/// palette swaps the enemy red for orange (allies stay blue).
abstract final class TeamColors {
  static const Color self = Color(0xFF5BE37D);
  static const Color ally = Color(0xFF4DB3FF);
  static const Color allyLight = Color(0xFFBFE6FF);

  static Color get enemy => Settings.colorBlind ? const Color(0xFFFF9A1F) : const Color(0xFFFF4D5E);
  static Color get enemyLight => Settings.colorBlind ? const Color(0xFFFFDDB0) : const Color(0xFFFFD6D6);

  /// Downed heroes (kept apart from the enemy colour).
  static Color get downed => Settings.colorBlind ? const Color(0xFFF4F0E0) : const Color(0xFFFF7A3D);

  /// Ring colour of a hero: 1 = me, 2 = ally, 3 = enemy.
  static Color ofRing(int ring) => ring == 1 ? self : (ring == 2 ? ally : enemy);
}
