import 'dart:math' as math;

import 'package:game_core/data.dart';
import 'package:test/test.dart';

void main() {
  test('bans leave ten heroes to pick', () {
    expect(MobaDraftRules.bansPerTeam(10), 0);
    expect(MobaDraftRules.bansPerTeam(12), 1);
    expect(MobaDraftRules.bansPerTeam(16), 3);
    expect(MobaDraftRules.bansPerTeam(40), 5);
    for (var n = 10; n < 60; n++) {
      expect(n - 2 * MobaDraftRules.bansPerTeam(n), greaterThanOrEqualTo(10));
    }
    expect(MobaDraftRules.turns.fold<int>(0, (s, t) => s + t.$2), 10);
  });

  test('every hero has classes and positions; every position has heroes', () {
    for (final h in Heroes.all) {
      expect(h.classes.length, inInclusiveRange(1, 2), reason: h.name);
      expect(h.positions, isNotEmpty, reason: h.name);
    }
    for (final p in MobaPosition.values) {
      expect(Heroes.all.where((h) => h.fits(p)).length, greaterThanOrEqualTo(2), reason: p.label);
    }
    for (final c in HeroClass.values) {
      expect(Heroes.all.any((h) => h.hasClass(c)), isTrue, reason: c.label);
    }
  });

  test('positions follow the preferences', () {
    final rng = math.Random(1);
    expect(MobaDraftRules.assignPositions([
      [2, 0, 1, 3, 4]
    ], rng), [2]);
    final two = MobaDraftRules.assignPositions([
      [2, 4, 0, 1, 3],
      [2, 0, 1, 3, 4]
    ], rng);
    expect(two.toSet().length, 2);
    expect(two.contains(2), isTrue);
    final five = MobaDraftRules.assignPositions([for (var i = 0; i < 5; i++) [0, 1, 2, 3, 4]], rng);
    expect(five.toSet(), {0, 1, 2, 3, 4});
    expect(MobaDraftRules.cleanPrefs([3, 3, 9, 'x', 1]), [3, 1, 0, 2, 4]);
  });

  test('marks ladder', () {
    expect(MobaRanks.label(0), 'Fer IV · 0/2 marques');
    // Fer: 2 marks per division, a third win promotes.
    expect(MobaRanks.shortLabel(2), 'Fer IV');
    expect(MobaRanks.shortLabel(3), 'Fer III');
    expect(MobaRanks.of(3).marks, 0);
    // No loss in Fer and Bronze.
    expect(MobaRanks.after(5, won: false), 5);
    final silver = MobaRanks.tierStart(2);
    expect(MobaRanks.shortLabel(silver), 'Argent IV');
    expect(MobaRanks.after(silver + 2, won: false), silver + 1);
    expect(MobaRanks.after(silver + 2, won: false, shield: true), silver + 2);
    expect(MobaRanks.after(silver + 2, won: true), silver + 3);
    // A loss at zero marks demotes to the full division below.
    final gold = MobaRanks.tierStart(3);
    final r = MobaRanks.of(MobaRanks.after(gold + 5, won: false));
    expect((r.tier, r.division, r.marks), (3, 0, 4));
    expect(MobaRanks.of(MobaRanks.masterStart).master, isTrue);
    expect(MobaRanks.label(MobaRanks.masterStart + 3), 'Maître · 3 marques');
  });
}
