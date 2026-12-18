import 'dart:math' as math;

import 'heroes.dart';
import 'moba.dart';

/// 5v5 champion select rules (Wild Rift: blind pick in Normal, bans then an
/// alternating 1-2-2-2-2-1 draft in Ranked).
class MobaDraftRules {
  /// Seconds: blind pick, ban phase, one draft turn, final (loadout) phase.
  static const double blindTime = 30;
  static const double banTime = 20;
  static const double turnTime = 20;
  static const double finalTime = 10;

  /// Wild Rift's cap.
  static const int maxBansPerTeam = 5;

  /// Heroes kept in the pool beyond the 10 picks of a match.
  static const int spareHeroes = 0;

  /// Bans per team in Ranked for a roster of [roster] heroes: as many as
  /// possible (up to [maxBansPerTeam]) while 10 distinct heroes (plus
  /// [spareHeroes]) always remain. 12 heroes -> 1, 16 -> 3, 20+ -> 5.
  static int bansPerTeam([int? roster]) {
    final n = roster ?? Heroes.all.length;
    return ((n - 10 - spareHeroes) ~/ 2).clamp(0, maxBansPerTeam);
  }

  /// Draft turns: (team, number of picks). Team 0 (blue) picks first.
  static const List<(int, int)> turns = [(0, 1), (1, 2), (0, 2), (1, 2), (0, 2), (1, 1)];

  /// Party sizes allowed in the ranked queue (no groups of four).
  static const List<int> rankedPartySizes = [1, 2, 3, 5];
  static bool rankedPartyOk(int size) => rankedPartySizes.contains(size);

  /// Positions for a team from each player's preference order (most wanted
  /// first): the assignment with the lowest total rank, ties broken by
  /// [rng]. Players without a valid order take what is left.
  static List<int> assignPositions(List<List<int>> prefs, math.Random rng) {
    final n = prefs.length;
    const count = 5;
    assert(n <= count);
    int cost(int player, int pos) {
      final i = prefs[player].indexOf(pos);
      return i < 0 ? count : i;
    }

    var best = <int>[];
    var bestCost = 1 << 30;
    var ties = 0;
    final cur = List<int>.filled(n, -1);
    final used = List<bool>.filled(count, false);
    void go(int k, int c) {
      if (c > bestCost) return;
      if (k == n) {
        if (c < bestCost) {
          bestCost = c;
          best = List.of(cur);
          ties = 1;
        } else if (rng.nextInt(++ties) == 0) {
          best = List.of(cur);
        }
        return;
      }
      for (var p = 0; p < count; p++) {
        if (used[p]) continue;
        used[p] = true;
        cur[k] = p;
        // Squared: one player on their last choice is worse than two on
        // their second.
        final r = cost(k, p);
        go(k + 1, c + r * r);
        used[p] = false;
      }
    }

    go(0, 0);
    return best;
  }

  /// A valid preference order from client data (each position once).
  static List<int> cleanPrefs(Object? raw) {
    final out = <int>[];
    if (raw is List) {
      for (final v in raw) {
        if (v is num && v >= 0 && v < MobaPosition.values.length && !out.contains(v.toInt())) out.add(v.toInt());
      }
    }
    for (var p = 0; p < MobaPosition.values.length; p++) {
      if (!out.contains(p)) out.add(p);
    }
    return out;
  }
}

/// A place on the 5v5 ladder.
class MobaRank {
  /// 0 Fer .. 6 Diamant, 7 Maître.
  final int tier;

  /// 0 (IV) .. 3 (I); -1 in Maître.
  final int division;

  /// Marks held, and marks of the division (0 in Maître: no limit).
  final int marks, need;
  const MobaRank(this.tier, this.division, this.marks, this.need);

  bool get master => tier >= MobaRanks.masterTier;
}

/// Ranked 5v5 ladder, Wild Rift's marks: a win gives a mark, a loss takes
/// one (never in Fer and Bronze). A full division plus one more win
/// promotes; a loss at zero marks demotes. No promotion series.
///
/// The whole rank is one integer, the number of net wins since Fer IV
/// ("steps"): each division holds [marksPerDivision] + 1 steps.
class MobaRanks {
  static const List<String> tiers = ['Fer', 'Bronze', 'Argent', 'Or', 'Platine', 'Émeraude', 'Diamant', 'Maître'];
  static const List<String> divisions = ['IV', 'III', 'II', 'I'];

  /// Marks to fill in each division of a tier (Fer .. Diamant).
  static const List<int> marksPerDivision = [2, 3, 3, 4, 4, 5, 6];
  static const int masterTier = 7;

  /// Tiers where a loss costs nothing.
  static const int safeTiers = 2;

  /// A streak of this many wins gives a loss shield (at most [maxShields]).
  static const int streakForShield = 3;
  static const int maxShields = 2;

  static int _tierSteps(int tier) => 4 * (marksPerDivision[tier] + 1);

  /// First step of [tier].
  static int tierStart(int tier) {
    var s = 0;
    for (var t = 0; t < tier && t < marksPerDivision.length; t++) {
      s += _tierSteps(t);
    }
    return s;
  }

  static final int masterStart = tierStart(masterTier);

  static MobaRank of(int steps) {
    var s = math.max(0, steps);
    for (var t = 0; t < marksPerDivision.length; t++) {
      final per = marksPerDivision[t] + 1;
      if (s < per * 4) return MobaRank(t, s ~/ per, s % per, marksPerDivision[t]);
      s -= per * 4;
    }
    return MobaRank(masterTier, -1, s, 0);
  }

  static int tierOf(int steps) => of(steps).tier;

  /// "Or II" / "Maître".
  static String shortLabel(int steps) {
    final r = of(steps);
    return r.master ? tiers[r.tier] : '${tiers[r.tier]} ${divisions[r.division]}';
  }

  /// "Or II · 2/4 marques" / "Maître · 12 marques".
  static String label(int steps) {
    final r = of(steps);
    if (r.master) return '${tiers[r.tier]} · ${r.marks} marque${r.marks > 1 ? 's' : ''}';
    return '${tiers[r.tier]} ${divisions[r.division]} · ${r.marks}/${r.need} marques';
  }

  /// Steps after a ranked match. [shield] absorbs the loss.
  static int after(int steps, {required bool won, bool shield = false}) {
    if (won) return steps + 1;
    if (shield || tierOf(steps) < safeTiers) return steps;
    return math.max(0, steps - 1);
  }
}
