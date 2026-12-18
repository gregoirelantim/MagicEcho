import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Dombart, Zekka, Lioba and Sumi: the mechanics that are new to the sim.
void main() {
  late World w;
  late Player a, e;
  Player? ally;
  var seq = 0;
  var sx = 0.0, sy = 0.0;

  void tick([PlayerInput? forA]) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, p == a && forA != null ? forA : PlayerInput(seq: ++seq));
    }
    w.update();
  }

  void run(double seconds) {
    for (var i = 0; i < (seconds * 30).round(); i++) {
      tick();
    }
  }

  void cast(int slot, double dx, double dy) => tick(PlayerInput(seq: ++seq, cast: slot, aimX: dx, aimY: dy));

  void setup(HeroDef hero, {HeroDef enemy = Heroes.brann, double gap = 300, bool withAlly = false}) {
    final map = MapGenerator.generate(5);
    w = World(map: map, mode: withAlly ? GameMode.duos : GameMode.solo, seed: 5)
      ..basesEnabled = false
      ..zoneEnabled = false
      ..endless = true;
    a = w.addPlayer('A', 0, hero)..ranks.fillRange(0, 4, 1);
    ally = withAlly ? (w.addPlayer('B', 0, Heroes.kael)..ranks.fillRange(0, 4, 1)) : null;
    e = w.addPlayer('E', 1, enemy)..ranks.fillRange(0, 4, 1);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    search:
    for (var y = 400.0; y < map.height - 400; y += 37) {
      for (var x = 400.0; x < map.width - 900; x += 41) {
        var ok = true;
        for (var k = -260.0; k <= 560 && ok; k += 20) {
          for (var j = -100.0; j <= 100 && ok; j += 50) {
            if (map.circleBlocked(x + k, y + j, 30) || map.bushAt(x + k, y + j) >= 0) ok = false;
          }
        }
        if (ok) {
          sx = x;
          sy = y;
          break search;
        }
      }
    }
    w.loot.clear();
    w.monsters.clear();
    w.propTimers.fillRange(0, w.propTimers.length, 1e9);
    expect(sx, greaterThan(0));
    for (final p in w.players) {
      p
        ..spawnShieldTimer = 0
        ..ult = 100;
    }
    a
      ..x = sx
      ..y = sy;
    ally
      ?..x = sx - 150
      ..y = sy;
    e
      ..x = sx + gap
      ..y = sy;
  }

  test('roster: 16 heroes, 3 bans per team, append-only order', () {
    expect(Heroes.all.length, 16);
    expect(MobaDraftRules.bansPerTeam(), 3);
    expect(Heroes.all.sublist(0, 12).map((h) => h.id).last, 'nyx');
    expect(Heroes.all.sublist(12).map((h) => h.id), ['dombart', 'zekka', 'lioba', 'sumi']);
    expect(Spells.all.last.id, 'black_tide');
    expect(Spells.smite.index, 61);
    for (final h in Heroes.all) {
      expect(h.classes, isNotEmpty);
      expect(h.positions, isNotEmpty);
      for (final s in h.kit) {
        expect(Spells.all.contains(s), isTrue, reason: s.id);
      }
      expect(ShopItems.presetsFor(h.index).length, 3, reason: h.id);
      expect(HeroShop.price(h.index), lessThan(900));
    }
  });

  test('Dombart: Résonance stacks, heals on basics and fades; shield is timed; Tocsin pulls and stuns', () {
    setup(Heroes.dombart, gap: 120);
    a.hp = a.maxHp * 0.5;
    cast(1, 1, 0); // Glas
    expect(a.runes, 1);
    expect(e.slowTimer, greaterThan(0));
    final hp0 = a.hp;
    for (var i = 0; i < 60 && a.runes < 2; i++) {
      tick(PlayerInput(seq: ++seq, cast: 0, aimX: 1, aimY: 0));
    }
    expect(a.runes, 2);
    expect(a.hp, greaterThan(hp0));
    expect(a.damageMulFor(Spells.knell), closeTo(1 + 2 * 0.05, 0.02));
    cast(5, 1, 0); // Chape d'airain
    expect(a.shield, closeTo(170 * (1 + a.runes * 0.05), 1));
    expect(a.buffTimer, 0);
    run(4.2);
    expect(a.shield, 0);
    run(1.5);
    expect(a.runes, 0);

    e
      ..x = a.x + 220
      ..stunTimer = 0
      ..ccResistTimer = 0;
    final d0 = e.x - a.x;
    cast(3, 1, 0);
    run(0.9);
    expect(e.x - a.x, lessThan(d0 - 80));
    expect(e.stunTimer > 0 || e.hp < e.maxHp, isTrue);
  });

  test('Zekka: Curée lands on the point and hits harder under 40 %; kills refresh her dashes', () {
    setup(Heroes.zekka, gap: 300);
    e.hp = e.maxHp;
    cast(3, 300, 0);
    expect((a.x - (sx + 300)).abs(), lessThan(60));
    final full = e.maxHp - e.hp - 0;
    expect(full, greaterThan(50));

    setup(Heroes.zekka, gap: 300);
    e.hp = e.maxHp * 0.39;
    final before = e.hp;
    cast(3, 300, 0);
    expect(before - e.hp, closeTo(full * 1.5, full * 0.08));

    setup(Heroes.zekka, gap: 90);
    cast(1, 1, 0);
    run(0.4);
    expect(a.cooldowns[1], greaterThan(3));
    a.hp = a.maxHp * 0.5;
    e
      ..hp = 5
      ..shield = 0
      ..x = a.x + 80
      ..y = a.y;
    final hp0 = a.hp;
    for (var i = 0; i < 60 && e.alive; i++) {
      tick(PlayerInput(seq: ++seq, cast: 0, aimX: e.x - a.x, aimY: e.y - a.y));
    }
    expect(e.alive, isFalse);
    expect(a.cooldowns[1], 0);
    expect(a.hp, greaterThan(hp0 + a.maxHp * 0.1));
  });

  test('Lioba: cocoon shields the aimed ally, Envol speeds allies up, the swarm heals and shields', () {
    setup(Heroes.lioba, gap: 500, withAlly: true);
    final b = ally!;
    cast(1, b.x - a.x, b.y - a.y);
    expect(b.shield, closeTo(140, 1));
    expect(a.shield, 0);
    run(3.7);
    expect(b.shield, 0);
    // No ally near the point: herself.
    a.cooldowns[1] = 0;
    cast(1, 0, 400);
    run(0.1);
    expect(b.shield, 0);
    expect(a.shield, closeTo(140, 1));

    final v0 = b.moveSpeed();
    b.hp = b.maxHp * 0.5;
    final hp0 = b.hp;
    cast(2, 1, 0);
    expect(b.moveSpeed(), closeTo(v0 * 1.3, 1));
    expect(b.hp, closeTo(hp0 + 55, 1));
    run(2.7);
    expect(b.moveSpeed(), closeTo(v0, 1));

    a.shield = 0;
    a
      ..wardShield = 0
      ..wardTimer = 0;
    final hp1 = b.hp;
    cast(3, 1, 0);
    expect(b.hp, closeTo(hp1 + 150, 2));
    expect(b.shield, closeTo(160, 1));
    expect(a.shield, closeTo(160, 1));
  });

  test('Lioba: basic hits heal the most wounded ally in reach', () {
    setup(Heroes.lioba, gap: 250, withAlly: true);
    final b = ally!;
    b.hp = b.maxHp * 0.5;
    var healed = 0.0;
    for (var i = 0; i < 60 && healed == 0; i++) {
      tick(PlayerInput(seq: ++seq, cast: 0, aimX: 1, aimY: 0));
      for (final ev in w.events) {
        if (ev.type == EventType.heal && ev.a == b.id) healed = ev.value;
      }
    }
    expect(healed, closeTo(30, 1));
  });

  test('Sumi: spells stain, the basic bursts the stain once; the step comes back', () {
    setup(Heroes.sumi, gap: 250);
    cast(1, 1, 0); // Trait vif
    run(0.4);
    expect(e.inkTimer, greaterThan(0));
    final hp0 = e.hp;
    for (var i = 0; i < 60 && e.inkTimer > 0; i++) {
      tick(PlayerInput(seq: ++seq, cast: 0, aimX: 1, aimY: 0));
    }
    final burst = hp0 - e.hp;
    run(1.5);
    final hp1 = e.hp;
    for (var i = 0; i < 60 && e.hp == hp1; i++) {
      tick(PlayerInput(seq: ++seq, cast: 0, aimX: 1, aimY: 0));
    }
    final plain = hp1 - e.hp;
    expect(plain, greaterThan(0));
    expect(burst, greaterThan(plain * 1.4));

    final x0 = a.x;
    cast(5, -200, 0);
    expect(a.x, closeTo(x0 - 200, 30));
    run(0.5);
    cast(5, 1, 0);
    expect(a.x, closeTo(x0, 5));
  });

  test('bots play the four new heroes (5v5 smoke)', () {
    final map = MobaMapGenerator.generate(3);
    final w = World(map: map, mode: GameMode.moba, seed: 3);
    final brains = <PlayerInput Function(World, Player)>[];
    const picks = [12, 13, 14, 15, 0, 12, 13, 14, 15, 5];
    for (var i = 0; i < 10; i++) {
      final p = w.addPlayer('B$i', i ~/ 5, Heroes.all[picks[i]], isBot: true)..position = i % 5;
      brains.add(BotBrain(p.id, 77 + i, skill: 0.65).think);
    }
    final casts = <int>{};
    for (var t = 0; t < 30 * 240; t++) {
      w.beginTick();
      for (final p in w.players) {
        w.applyInput(p, brains[p.id](w, p));
      }
      w.update();
      for (final ev in w.events) {
        if (ev.type == EventType.cast) casts.add(ev.extra);
      }
    }
    for (final h in Heroes.all.sublist(12)) {
      expect(casts.contains(h.basic.index), isTrue, reason: h.basic.id);
      expect(casts.contains(h.spell1.index) || casts.contains(h.spell2.index), isTrue, reason: h.id);
    }
  });
}
