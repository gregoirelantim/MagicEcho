import 'dart:math' as math;

import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// Interactive map props: bulb, fruit, bloom, crystal, wind rune.
void main() {
  late World w;
  late Player b, e;
  var seq = 0;

  void tick([PlayerInput? forB, PlayerInput? forE]) {
    w.beginTick();
    w.applyInput(b, forB ?? PlayerInput(seq: ++seq));
    w.applyInput(e, forE ?? PlayerInput(seq: ++seq));
    w.update();
  }

  void run(double seconds) {
    for (var i = 0; i < (seconds * 30).round(); i++) {
      tick();
    }
  }

  PropSpot prop(PropType t) => w.map.props.firstWhere((p) => p.type == t.index);

  /// Free spot at [d] from (x, y), returns the angle used.
  double place(Player p, double x, double y, double d) {
    for (var k = 0; k < 32; k++) {
      final a = k * math.pi / 16;
      final px = x + math.cos(a) * d, py = y + math.sin(a) * d;
      if (!w.map.circleBlocked(px, py, p.radius + 2)) {
        p
          ..x = px
          ..y = py;
        return a;
      }
    }
    fail('no free spot');
  }

  /// [b] strikes the prop with Brann's hammer.
  void strike(PropSpot pr) {
    tick(PlayerInput(seq: ++seq, cast: 0, aimX: pr.x - b.x, aimY: pr.y - b.y));
    // basic attack wind-up, then the hit
    for (var k = 0; k < 10 && b.windupTimer > 0; k++) {
      tick();
    }
  }

  setUp(() {
    final map = MapGenerator.generate(7);
    w = World(map: map, mode: GameMode.solo, seed: 7)
      ..zoneEnabled = false
      ..endless = true
      ..jungleEnabled = false;
    b = w.addPlayer('B', 0, Heroes.brann)..ranks.fillRange(0, 4, 1);
    e = w.addPlayer('E', 1, Heroes.pyra)..ranks.fillRange(0, 4, 1);
    while (!w.started) {
      w.beginTick();
      w.update();
    }
    w.loot.clear();
  });

  test('every prop type is on the map', () {
    for (final t in PropType.values) {
      expect(w.map.props.where((p) => p.type == t.index), isNotEmpty, reason: t.name);
    }
  });

  test('blast bulb throws nearby players over walls, then regrows', () {
    final pr = prop(PropType.blastBulb);
    final a = place(b, pr.x, pr.y, 55);
    place(e, pr.x, pr.y, 70);
    e
      ..x = pr.x - math.cos(a) * 70
      ..y = pr.y - math.sin(a) * 70;
    if (w.map.circleBlocked(e.x, e.y, e.radius)) place(e, pr.x, pr.y, 80);
    strike(pr);
    final i = w.map.props.indexOf(pr);
    expect(w.propTimers[i], greaterThan(0));
    expect(b.knockTimer, greaterThan(0));
    run(1);
    expect(dist(e.x, e.y, pr.x, pr.y), greaterThan(250));
    expect(dist(b.x, b.y, pr.x, pr.y), greaterThan(250));
    expect(w.map.circleBlocked(b.x, b.y, b.radius - 1), isFalse);
    run(Props.regrow[0] + 1);
    expect(w.propTimers[i], 0);
  });

  test('unstable crystal: fuse, damage to enemies, knockback', () {
    final pr = prop(PropType.unstableCrystal);
    place(b, pr.x, pr.y, 55);
    place(e, pr.x, pr.y, 90);
    final hp = e.hp + e.shield;
    final myHp = b.hp;
    strike(pr);
    final i = w.map.props.indexOf(pr);
    expect(w.propFuse[i], greaterThan(0));
    run(Props.crystalFuse + 0.5);
    expect(w.propFuse[i], 0);
    expect(e.hp + e.shield, lessThan(hp));
    expect(b.hp, myHp); // the striker's team is spared
    expect(dist(e.x, e.y, pr.x, pr.y), greaterThan(150));
  });

  test('sap fruit drops fruits that heal', () {
    final pr = prop(PropType.sapFruit);
    place(b, pr.x, pr.y, 55);
    e
      ..x = pr.x + 900
      ..y = pr.y;
    strike(pr);
    final fruits = [for (final l in w.loot) if (l.kind == LootDrop.fruit) l];
    expect(fruits.length, Props.fruitCount);
    b.hp = b.maxHp * 0.4;
    final before = b.hp;
    b
      ..x = fruits.first.x
      ..y = fruits.first.y;
    tick();
    expect(b.hp, greaterThan(before + b.maxHp * 0.08));
    expect(w.loot.where((l) => l.kind == LootDrop.fruit).length, Props.fruitCount - 1);
  });

  test('seer bloom reveals enemies in the struck direction', () {
    final pr = prop(PropType.seerBloom);
    final a = place(b, pr.x, pr.y, 55);
    // Strike direction: from Brann toward the bloom (opposite of a).
    final dir = a + math.pi;
    e
      ..x = pr.x + math.cos(dir) * Props.bloomDistance
      ..y = pr.y + math.sin(dir) * Props.bloomDistance;
    strike(pr);
    tick();
    expect(w.reveals, isNotEmpty);
    expect((e.teamReveal[b.team] ?? 0), greaterThan(0));
  });

  test('wind rune launches the player along its arrow', () {
    final pr = prop(PropType.windRune);
    e
      ..x = pr.x
      ..y = pr.y;
    b
      ..x = pr.x + 900
      ..y = pr.y + 900;
    tick();
    expect(e.knockTimer, greaterThan(0));
    run(1);
    final d = dist(e.x, e.y, pr.x, pr.y);
    expect(d, greaterThan(Props.runeLaunch * 0.75));
    final along = (e.x - pr.x) * math.cos(pr.angle) + (e.y - pr.y) * math.sin(pr.angle);
    expect(along, greaterThan(Props.runeLaunch * 0.7));
    expect(w.map.circleBlocked(e.x, e.y, e.radius - 1), isFalse);
  });

  test('props survive a snapshot round trip', () {
    final pr = prop(PropType.blastBulb);
    place(b, pr.x, pr.y, 55);
    strike(pr);
    final bytes = SnapshotCodec.encode(w, b, 0, recipientId: b.id);
    final snap = SnapshotCodec.decode(
        bytes, (id) => SnapshotCodec.playerFor(RosterEntry(b.id, b.name, b.hero.index, b.team, false)));
    expect(snap.propGrow.length, w.map.props.length);
    expect(snap.propGrow[w.map.props.indexOf(pr)], lessThan(1));
    final bw = BinWriter(4096);
    MapCodec.write(bw, w.map);
    final back = MapCodec.read(BinReader(bw.bytes()));
    expect(back.props.length, w.map.props.length);
    expect(back.props.first.angle, closeTo(w.map.props.first.angle, 1e-4));
  });
}
