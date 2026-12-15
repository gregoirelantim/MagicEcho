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

  test('écho de ralliement: 2 s channel, once per player, enemies deny it', () {
    final map = MapGenerator.generate(9, size: GameMode.duos.mapSize, spawns: 16);
    final w = World(map: map, mode: GameMode.duos, seed: 9)..jungleEnabled = false;
    final a = w.addPlayer('A', 0, Heroes.glacius);
    final b = w.addPlayer('B', 0, Heroes.pyra);
    final c = w.addPlayer('C', 1, Heroes.kael);
    void step() {
      w.beginTick();
      for (final p in w.players) {
        w.applyInput(p, PlayerInput());
      }
      w.update();
    }

    while (!w.started) {
      step();
    }
    LootDrop echoOf(Player owner, double x, double y) {
      final l = LootDrop(w.nextId(), LootDrop.echo, owner.hero.ultimate.index, x, y, hero: owner.hero.index, owner: owner.id);
      w.loot.add(l);
      return l;
    }

    b
      ..alive = false
      ..respawnTimer = 0;
    final l = echoOf(b, a.x, a.y);
    for (var i = 0; i < 30; i++) {
      step(); // 1 s: not yet
    }
    expect(b.alive, isFalse);
    expect(w.loot.contains(l), isTrue);
    for (var i = 0; i < 35; i++) {
      step();
    }
    expect(b.alive, isTrue);
    expect(b.rallyUsed, isTrue);
    expect(w.loot.contains(l), isFalse);

    // Once per match: a second echo is a plain echo pickup.
    b
      ..alive = false
      ..respawnTimer = 0;
    echoOf(b, a.x, a.y);
    step();
    expect(b.alive, isFalse);
    expect(a.echoSpell, b.hero.ultimate.index);

    // An enemy already holding an echo destroys an ally echo in 1 s.
    final d = w.addPlayer('D', 0, Heroes.sylve);
    d
      ..alive = false
      ..respawnTimer = 0;
    c.echoSpell = Heroes.kael.ultimate.index;
    final l2 = echoOf(d, c.x, c.y);
    for (var i = 0; i < 35; i++) {
      step();
    }
    expect(w.loot.contains(l2), isFalse);
    expect(d.alive, isFalse);
  });
}
