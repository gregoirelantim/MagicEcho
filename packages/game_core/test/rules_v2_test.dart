import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Review rules: relic choice at level 5, telegraphed hard CC, spells
/// learned from the start, signature augment in later offers.
void main() {
  World setup() {
    final map = MapGenerator.generate(9, size: GameMode.solo.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.solo, seed: 9)..jungleEnabled = false;
    w.addPlayer('A', 0, Heroes.glacius);
    w.addPlayer('B', 1, Heroes.pyra);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    return w;
  }

  void tick(World w, [PlayerInput? a]) {
    w.beginTick();
    w.applyInput(w.players[0], a ?? PlayerInput());
    w.applyInput(w.players[1], PlayerInput());
    w.update();
  }

  test('spells start learned and the relic choice comes at level 5', () {
    final w = setup();
    final p = w.players[0];
    expect(p.learned(1) && p.learned(2) && p.learned(5), isTrue);
    expect(p.learned(3), isFalse);
    p.level = 5;
    tick(w);
    expect(p.augChoices.length, 3);
    expect(p.augChoices.every((a) => Items.augments[a].relic), isTrue);
    tick(w, PlayerInput(pick: 2));
    expect(p.has(Items.relicSecondWind), isTrue);
  });

  test('frost lance is telegraphed (fires after its wind-up)', () {
    final w = setup();
    final p = w.players[0];
    p.mana = p.maxMana;
    tick(w, PlayerInput(cast: 5, aimX: 400, aimY: 0));
    expect(p.windupTimer, greaterThan(0));
    expect(w.projectiles.where((pr) => pr.spell == Spells.frostLance.index), isEmpty);
    for (var i = 0; i < 8; i++) {
      tick(w);
    }
    expect(p.windupTimer, 0);
    expect(w.projectiles.where((pr) => pr.spell == Spells.frostLance.index), isNotEmpty);
  });

  test('the signature augment shows up from the second offer', () {
    final w = setup();
    final p = w.players[0]..relicOffered = true;
    var seen = false;
    for (var k = 0; k < 6 && !seen; k++) {
      p.orbs = p.orbsNeeded;
      tick(w);
      seen = p.augChoices.contains(Items.sigGlacius.aug);
      if (p.augChoices.isNotEmpty) tick(w, PlayerInput(pick: 0));
    }
    expect(seen, isTrue);
  });
}
