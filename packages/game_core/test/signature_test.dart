import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Every hero gets exactly one signature augment at level 6.
void main() {
  test('one signature augment per hero, appended in network order', () {
    for (final h in Heroes.all) {
      final sigs = Items.augments.where((a) => a.hero == h.index).toList();
      expect(sigs.length, 1, reason: h.name);
      expect(Items.augments[sigs.single.aug], sigs.single, reason: h.name);
      expect(Items.byIndex(Items.indexOf(sigs.single)), sigs.single);
    }
  });

  test('Nyx signature: Transposition recharges 4 s faster', () {
    final map = MapGenerator.generate(3, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 3)..basesEnabled = false..jungleEnabled = false;
    final p = w.addPlayer('N', 0, Heroes.nyx);
    final slot = [1, 2, 5].firstWhere((s) => p.spellFor(s) == Spells.transposition);
    final cd0 = p.cooldownFor(slot, Spells.transposition);
    p.augLevels[Items.sigNyx.aug] = 1;
    expect(cd0 - p.cooldownFor(slot, Spells.transposition), closeTo(4 * 100 / (100 + p.abilityHaste), 1e-9));
  });
}
