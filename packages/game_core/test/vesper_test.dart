import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Vesper's kit and the assassin / tank identities.
void main() {
  late World w;
  late Player v, e;
  var seq = 0;

  void tick([PlayerInput? forV, PlayerInput? forE]) {
    w.beginTick();
    w.applyInput(v, forV ?? PlayerInput(seq: ++seq));
    w.applyInput(e, forE ?? PlayerInput(seq: ++seq));
    w.update();
  }

  void run(double seconds) {
    for (var i = 0; i < (seconds * 30).round(); i++) {
      tick();
    }
  }

  setUp(() {
    final map = MapGenerator.generate(5);
    w = World(map: map, mode: GameMode.solo, seed: 5)..basesEnabled = false
      ..zoneEnabled = false
      ..endless = true;
    v = w.addPlayer('V', 0, Heroes.vesper)..ranks.fillRange(0, 4, 1);
    e = w.addPlayer('E', 1, Heroes.pyra)..ranks.fillRange(0, 4, 1);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    // Find an open strip of ground, far from bushes.
    var sx = 0.0, sy = 0.0;
    search:
    for (var y = 400.0; y < map.height - 400; y += 37) {
      for (var x = 400.0; x < map.width - 700; x += 41) {
        var ok = true;
        for (var k = -60.0; k <= 340 && ok; k += 15) {
          if (map.circleBlocked(x + k, y, 50) || map.bushAt(x + k, y) >= 0) ok = false;
        }
        if (ok) {
          sx = x;
          sy = y;
          break search;
        }
      }
    }
    w.loot.clear();
    v
      ..x = sx
      ..y = sy;
    e
      ..x = sx + 260
      ..y = sy;
  });

  test('camouflage after 3 s out of combat, ambush bonus', () {
    expect(v.stealthed, isFalse);
    run(3.2);
    expect(v.camouflaged, isTrue);
    final viewers = [e];
    expect(Vision.teamSees(viewers, e.team, v), isFalse);
    final hp = e.hp;
    final dx = e.x - v.x, dy = e.y - v.y;
    tick(PlayerInput(seq: ++seq, cast: 0, aimX: dx, aimY: dy));
    for (var k = 0; k < 10 && v.windupTimer > 0; k++) {
      tick();
    }
    expect(v.camouflaged, isFalse);
    run(0.6);
    final dealt = hp - e.hp;
    expect(dealt, greaterThan(Spells.glassDagger.damage * GameConfig.heroDamageScale * 100 / (100 + e.armor) * 1.4));
    expect(e.slowTimer, greaterThan(0));
  });

  test('mirage: stealth + running double that shatters on an enemy', () {
    final dx = e.x - v.x, dy = e.y - v.y;
    tick(PlayerInput(seq: ++seq, cast: 1, aimX: dx, aimY: dy));
    expect(v.stealthTimer, greaterThan(0));
    expect(w.decoys.length, 1);
    run(1.5);
    expect(w.decoys, isEmpty);
    expect(e.slowTimer > 0 || e.hp < e.maxHp, isTrue);
  });

  test('trap: hidden from enemies, roots and reveals', () {
    final dx = e.x - v.x, dy = e.y - v.y;
    tick(PlayerInput(seq: ++seq, cast: 2, aimX: dx * 0.5, aimY: dy * 0.5));
    expect(w.areas.where((a) => a.kind == AreaKind.trap).length, 1);
    final snap = SnapshotCodec.decode(
        SnapshotCodec.encode(w, e, 0, recipientId: e.id), (id) => w.byId(id)!);
    expect(snap.areas.where((a) => a.kind == AreaKind.trap.index), isEmpty);
    run(1.0);
    // Walk the enemy onto the trap.
    for (var i = 0; i < 60 && e.rootTimer <= 0; i++) {
      tick(null, PlayerInput(seq: ++seq, moveX: -1));
    }
    expect(e.rootTimer, greaterThan(0));
    expect(e.teamReveal[v.team], greaterThan(0));
  });

  test('smoke: blinds enemies inside, hides allies inside', () {
    v.ult = 100;
    final dx = e.x - v.x, dy = e.y - v.y;
    tick(PlayerInput(seq: ++seq, cast: 3, aimX: dx * 0.5, aimY: dy * 0.5));
    run(0.5);
    expect(e.blinded, isTrue);
    expect(e.visionRadius, lessThanOrEqualTo(GameConfig.smokeVision));
    expect(v.smokeTeam, v.team);
  });

  test('brann takes less damage, umbra resets on takedown', () {
    final b = w.addPlayer('B', 2, Heroes.brann)..ranks.fillRange(0, 4, 1);
    expect(Heroes.brann.damageReduction, greaterThan(0));
    final u = w.addPlayer('U', 3, Heroes.umbra)..ranks.fillRange(0, 4, 1);
    u.cooldowns[1] = 9;
    u.cooldowns[2] = 9;
    e.hp = 1;
    e.lastHitBy = u.id;
    e.x = u.x + 70;
    e.y = u.y;
    b.x = 50;
    w.beginTick();
    w.applyInput(u, PlayerInput(seq: 1, cast: 0, aimX: 1, aimY: 0));
    w.update();
    for (var k = 0; k < 10 && u.windupTimer > 0; k++) {
      w.beginTick();
      w.applyInput(u, PlayerInput(seq: 2 + k));
      w.update();
    }
    expect(e.alive, isFalse);
    expect(u.cooldowns[1], 0);
  });
}
