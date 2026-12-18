import 'dart:math' as math;

import 'heroes.dart';

/// Hero shop: free heroes and prices in gold.
class HeroShop {
  /// Gold given to a new account.
  static const int startGold = 250;

  /// Price by hero index (0 = free from the start).
  static const List<int> prices = [
    0, // Pyra
    450, // Glacius
    450, // Sylve
    600, // Umbra
    0, // Brann
    0, // Kael
    750, // Vesper
    750, // Hakon
    600, // Morga
    600, // Rikko
    600, // Vhar
    750, // Nyx
    600, // Dombart
    750, // Zekka
    600, // Lioba
    750, // Sumi
  ];

  static int price(int hero) => hero >= 0 && hero < prices.length ? prices[hero] : 900;
  static bool free(int hero) => price(hero) == 0;
  static List<int> get freeHeroes => [for (var i = 0; i < Heroes.all.length; i++) if (free(i)) i];
}

/// Match rewards.
class Rewards {
  /// Daily first-win bonus (gold).
  static const int firstWinGold = 100;

  /// Placement score 0 (last) .. 1 (first).
  static double score(int placement, int places) =>
      places <= 1 ? 1 : ((places - placement) / (places - 1)).clamp(0.0, 1.0);

  /// Gold earned for a match.
  static int gold({required int placement, required int places, required int kills, required bool ranked}) {
    final f = score(placement, places);
    var g = 15 + (45 * f).round() + 5 * math.min(kills, 8).toInt();
    if (placement == 1) g += 25;
    if (ranked) g = (g * 1.2).round();
    return g;
  }
}

/// Ranked ladder: Fer IV .. Diamant I (100 LP per division), then Maître
/// with an Elo leaderboard.
class Ranks {
  static const List<String> tiers = ['Fer', 'Bronze', 'Argent', 'Or', 'Platine', 'Émeraude', 'Diamant', 'Maître'];
  static const List<int> colors = [
    0xFF8A8A8A, 0xFFB07A4A, 0xFFC9D2DC, 0xFFFFC94D, 0xFF4FD1C5, 0xFF3FD07A, 0xFF7FB2FF, 0xFFC77DFF,
  ];
  static const List<String> divisions = ['IV', 'III', 'II', 'I'];

  /// Rank points of the first Master rank (7 tiers x 4 divisions x 100).
  static const int masterPoints = 2800;

  /// Elo given on reaching Master; dropping under [masterFloor] demotes.
  static const int masterStartElo = 1500;
  static const int masterFloor = 1400;

  static int tierOf(int points) => math.min(7, points ~/ 400);
  static bool isMaster(int points) => points >= masterPoints;

  /// "Or II · 45 LP" / "Maître · 1532 Elo".
  static String label(int points, int elo) {
    if (isMaster(points)) return 'Maître · $elo Elo';
    final t = tierOf(points);
    final div = (points % 400) ~/ 100;
    return '${tiers[t]} ${divisions[div]} · ${points % 100} LP';
  }

  static String shortLabel(int points) {
    if (isMaster(points)) return 'Maître';
    final t = tierOf(points);
    return '${tiers[t]} ${divisions[(points % 400) ~/ 100]}';
  }

  /// LP change for a ranked match.
  static int lpDelta({required int placement, required int places, required int kills, required double eloGap}) {
    final f = Rewards.score(placement, places);
    var d = (-20 + 50 * f).round() + math.min(kills, 4).toInt() * 2;
    // Better than the lobby (hidden Elo): a bit more, worse: a bit less.
    d += (eloGap / 60).round().clamp(-5, 5);
    return d;
  }

  /// Elo change: placement vs expectation from the lobby average.
  static int eloDelta({required int placement, required int places, required double mine, required double lobby}) {
    final expected = 1 / (1 + math.pow(10, (lobby - mine) / 400));
    final actual = Rewards.score(placement, places);
    return (40 * (actual - expected)).round();
  }
}
