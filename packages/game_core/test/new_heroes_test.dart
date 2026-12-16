import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Hakon, Morga, Rikko, Vhar and Nyx: the mechanics that are new to the sim.
void main() {
  late World w;
  late Player a, e;
  var seq = 0;
  var sx = 0.0, sy = 0.0;

  void tick([PlayerInput? forA, PlayerInput? forE]) {
    w.beginTick();
    w.applyInput(a, forA ?? PlayerInput(seq: ++seq));
    w.applyInput(e, forE ?? PlayerInput(seq: ++seq));
    w.update();
  }

  void run(double seconds) {
    for (var i = 0; i < (seconds * 30).round(); i++) {
      tick();
    }
  }

  void cast(int slot, double dx, double dy) =>
      tick(PlayerInput(seq: ++seq, cast: slot, aimX: dx, aimY: dy));

  void setup(HeroDef hero, {HeroDef enemy = Heroes.brann, double gap = 300}) {
    final map = MapGenerator.generate(5);
    w = World(map: map, mode: GameMode.solo, seed: 5)..basesEnabled = false
      ..zoneEnabled = false
      ..endless = true;
    a = w.addPlayer('A', 0, hero)..ranks.fillRange(0, 4, 1);
    e = w.addPlayer('E', 1, enemy)..ranks.fillRange(0, 4, 1);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    search:
    for (var y = 400.0; y < map.height - 400; y += 37) {
      for (var x = 400.0; x < map.width - 900; x += 41) {
        var ok = true;
        for (var k = -200.0; k <= 560 && ok; k += 20) {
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
    a
      ..x = sx
      ..y = sy;
    e
      ..x = sx + gap
      ..y = sy;
  }

  test('Hakon: traps hidden past 120 units, root, trophies, broken by swings', () {
    setup(Heroes.hakon, gap: 500);
    cast(1, 200, 0);
    final trap = w.areas.firstWhere((x) => x.kind == AreaKind.trap);
    bool seen() => SnapshotCodec.decode(SnapshotCodec.encode(w, e, 0, recipientId: e.id), (id) => w.byId(id)!)
        .areas
        .any((x) => x.kind == AreaKind.trap.index);
    expect(seen(), isFalse);
    e.x = trap.x + 120;
    expect(seen(), isTrue);
    run(1.0);
    e.x = trap.x + 10;
    run(0.2);
    expect(e.rootTimer, greaterThan(0));
    // Kill credit: +3 trophies, +3 x passive.b HP.
    final hp0 = a.maxHp;
    e.hp = 1;
    cast(0, e.x - a.x, e.y - a.y);
    run(1.0);
    expect(e.alive, isFalse);
    expect(a.runes, 3);
    expect(a.maxHp, closeTo(hp0 + 3 * Heroes.hakon.passive.b, 0.01));
    // A Brann swing over a trap destroys it.
    final b = w.addPlayer('B', 2, Heroes.brann)..ranks.fillRange(0, 4, 1);
    a.cooldowns[1] = 0;
    cast(1, 200, 0);
    final t2 = w.areas.lastWhere((x) => x.kind == AreaKind.trap);
    b
      ..x = t2.x - 60
      ..y = t2.y;
    w.beginTick();
    w.applyInput(b, PlayerInput(seq: 1, cast: 0, aimX: 60, aimY: 0));
    w.update();
    for (var k = 0; k < 10 && b.windupTimer > 0; k++) {
      w.beginTick();
      w.applyInput(b, PlayerInput(seq: 2 + k));
      w.update();
    }
    run(0.5);
    expect(w.areas.contains(t2) && t2.remaining > 0, isFalse);
  });

  test('Morga: hook pulls the target in front of her, arena raises walls', () {
    setup(Heroes.morga, gap: 420);
    cast(1, e.x - a.x, 0);
    run(1.2);
    expect(e.x - a.x, lessThan(160));
    a.ult = 100;
    cast(3, 0, 0);
    run(0.7);
    expect(w.collider.walls.length, greaterThanOrEqualTo(10));
    run(4.0);
    expect(w.collider.walls, isEmpty);
  });

  test('Rikko: every third basic ricochets to the enemy closest to the target', () {
    setup(Heroes.rikko, gap: 300);
    final f = w.addPlayer('F', 2, Heroes.brann)
      ..x = e.x + 150
      ..y = e.y;
    var hitsOnE = 0;
    var fHit = false;
    for (var i = 0; i < 30 * 6 && !fHit; i++) {
      for (final p in [e, f]) {
        p
          ..hp = p.maxHp
          ..spawnShieldTimer = 0
          ..x = p == e ? sx + 300 : sx + 450
          ..y = sy;
      }
      final f0 = f.hp;
      if (a.cooldowns[0] <= 0 && a.windupTimer <= 0) {
        cast(0, e.x - a.x, e.y - a.y);
      } else {
        tick();
      }
      if (w.events.any((ev) => ev.type == EventType.hit && ev.a == e.id)) hitsOnE++;
      if (f.hp < f0) fHit = true;
    }
    expect(fHit, isTrue);
    expect(hitsOnE, greaterThanOrEqualTo(3));
  });

  test('Vhar: HP costs, blood pact, undying floor', () {
    setup(Heroes.vhar, gap: 120);
    final hp = a.hp;
    cast(1, 200, 0);
    expect(a.hp, lessThan(hp));
    run(0.5);
    a.ult = 100;
    cast(3, 0, 0);
    expect(a.undyingTimer, greaterThan(0));
    a.hp = 5;
    for (var i = 0; i < 20; i++) {
      tick(null, PlayerInput(seq: ++seq, cast: 0, aimX: a.x - e.x, aimY: 0));
      e.cooldowns[0] = 0;
    }
    expect(a.alive, isTrue);
    expect(a.hp, greaterThanOrEqualTo(1));
  });

  test('Nyx: transposition swaps places with the enemy hit', () {
    setup(Heroes.nyx, gap: 400);
    final ax = a.x, ex = e.x;
    cast(1, ex - ax, 0);
    run(1.0);
    expect((a.x - ex).abs(), lessThan(40));
    expect((e.x - ax).abs(), lessThan(40));
  });
}
