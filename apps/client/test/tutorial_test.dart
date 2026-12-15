import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/input_state.dart';
import 'package:magic_echo/game/match_controller.dart';

/// Plays the whole tutorial with scripted inputs (teleporting to targets to
/// avoid pathfinding) and checks that every step can be completed.
void main() {
  chapterTwo();
  for (var hero = 0; hero < Heroes.all.length; hero++) {
    test('tutorial completes with ${Heroes.all[hero].name}', () {
      final c = MatchController.tutorialMatch(name: 'Test', hero: hero);
      final t = c.tutorial!;
      final me = t.me;
      final log = <String>[];

      void tick(double s, [void Function()? each]) {
        final n = (s * 30).round();
        for (var i = 0; i < n; i++) {
          each?.call();
          c.update(1 / 30);
        }
      }

      bool clear(double x1, double y1, double x2, double y2) {
        for (var i = 1; i < 20; i++) {
          final k = i / 20;
          if (t.w.collider.blocked(x1 + (x2 - x1) * k, y1 + (y2 - y1) * k, 10)) return false;
        }
        return true;
      }

      // Teleports next to (x, y); with [back], at that distance with a clear
      // line of fire (turning around the target if a tree is in the way).
      void goTo(double x, double y, {double back = 0}) {
        final a0 = math.atan2(y - me.y, x - me.x);
        var best = t.w.map.pushOut(x - math.cos(a0) * back, y - math.sin(a0) * back, me.radius);
        if (back > 0) {
          for (var k = 0; k < 12; k++) {
            final a = a0 + (k.isEven ? 1 : -1) * ((k + 1) ~/ 2) * 0.5;
            final p = t.w.map.pushOut(x - math.cos(a) * back, y - math.sin(a) * back, me.radius);
            if (clear(p.$1, p.$2, x, y)) {
              best = p;
              break;
            }
          }
        }
        me
          ..x = best.$1
          ..y = best.$2;
      }

      bool waitStep(int s, double maxSec, [void Function()? each]) {
        for (var i = 0; i < maxSec * 30 && t.step.value <= s; i++) {
          each?.call();
          c.update(1 / 30);
        }
        log.add('step $s -> ${t.step.value}');
        return t.step.value > s;
      }

      tick(3.5);
      expect(t.step.value, 0);
      t.next();
      tick(0.1);
      expect(t.step.value, 1, reason: 'manual continue');

      goTo(t.targetX!, t.targetY!);
      expect(waitStep(1, 1), isTrue, reason: 'move');

      // Attack the dummy with basic attacks (auto-aim), in range.
      final reach = math.min(180.0, me.hero.basic.range * 0.6 + 30);
      void attack() {
        if (c.input.casts.isEmpty) c.input.casts.add(QueuedCast(0, false, 0, 0));
      }

      expect(
          waitStep(2, 12, () {
            goTo(t.dummyA.x, t.dummyA.y, back: reach);
            attack();
          }),
          isTrue,
          reason: 'attack $log');

      // Spell.
      expect(
          waitStep(3, 8, () {
            if (c.input.casts.isEmpty) c.input.casts.add(QueuedCast(1, false, 0, 0));
          }),
          isTrue,
          reason: 'spell');

      // Kill it.
      expect(
          waitStep(4, 40, () {
            goTo(t.dummyA.x, t.dummyA.y, back: reach);
            attack();
          }),
          isTrue,
          reason: 'kill');

      // Echo.
      expect(waitStep(5, 5, () {
        if (t.targetX != null) goTo(t.targetX!, t.targetY!);
      }), isTrue, reason: 'echo pickup');
      expect(
          waitStep(6, 6, () {
            if (c.input.casts.isEmpty) c.input.casts.add(QueuedCast(4, false, 0, 0));
          }),
          isTrue,
          reason: 'echo cast');

      // Jungle: clear the home camp.
      tick(0.1);
      final campX = t.targetX!, campY = t.targetY!;
      final reach2 = math.min(160.0, me.hero.basic.range * 0.6 + 30);
      var focus = -1;
      expect(
          waitStep(7, 150, () {
            // One monster at a time (switching every frame leaves the
            // queued swing aimed at the other one).
            Monster? m;
            for (final o in t.w.monsters) {
              if (o.id == focus) m = o;
            }
            if (m == null) {
              for (final o in t.w.monsters) {
                if (dist2(o.x, o.y, campX, campY) > 700 * 700) continue;
                if (m == null || dist2(o.x, o.y, me.x, me.y) < dist2(m.x, m.y, me.x, me.y)) m = o;
              }
              focus = m?.id ?? -1;
            }
            if (m == null) {
              goTo(campX, campY);
              return;
            }
            // Stand on the camp side so that the monster is not dragged off its leash.
            if (dist2(m.x, m.y, m.homeX, m.homeY) > 40 * 40) {
              me
                ..x = m.homeX
                ..y = m.homeY;
            }
            goTo(m.x, m.y, back: reach2);
            me.hp = me.maxHp;
            // Manual aim from the server position (teleports confuse the
            // client prediction that auto-aim uses).
            if (c.input.casts.isEmpty) c.input.casts.add(QueuedCast(0, true, (m.x - me.x) / me.hero.basic.range, (m.y - me.y) / me.hero.basic.range));
          }),
          isTrue,
          reason: 'jungle $log');
      expect(me.gold, greaterThan(0), reason: 'camp gold');

      // Shop: quick-buy the next item of the build, out of combat.
      expect(
          waitStep(8, 10, () {
            final next = ShopItems.nextFor(ShopItems.defaultBuild(me.hero.index), me.inv, me.gold);
            if (next != null && me.combatTimer <= 0) c.input.buy = next.index + 1;
          }),
          isTrue,
          reason: 'shop');
      expect(me.itemCount, 1);

      // Chest, then its gold pile (often picked up on the way).
      final gold0 = me.gold;
      expect(
          waitStep(9, 6, () {
            if (t.targetX == null) return;
            goTo(t.targetX!, t.targetY!, back: 60);
            c.input.interact = true;
          }),
          isTrue,
          reason: 'chest');
      expect(waitStep(10, 16, () {
        if (t.targetX != null) goTo(t.targetX!, t.targetY!);
      }), isTrue, reason: 'chest gold');
      expect(me.gold, greaterThan(gold0 + 10), reason: 'chest gold pile');

      // Bush.
      expect(waitStep(11, 3, () {
        if (t.targetX != null) goTo(t.targetX!, t.targetY!);
      }), isTrue, reason: 'bush');

      // Runestone.
      expect(
          waitStep(12, 6, () {
            if (t.targetX == null) return;
            goTo(t.targetX!, t.targetY!, back: 80);
            c.input.interact = true;
          }),
          isTrue,
          reason: 'stone');

      // Final fight.
      expect(
          waitStep(13, 60, () {
            goTo(t.dummyB.x, t.dummyB.y, back: reach);
            attack();
          }),
          isTrue,
          reason: 'fight $log');
      expect(me.alive, isTrue);

      expect(t.step.value, TutorialDirectorSteps.last);
      t.next();
      tick(0.1);
      expect(t.finished, isTrue);
    });
  }
}

/// Chapter 2 (advanced): levels, jungle, props, probe, target lock, dodge.
void chapterTwo() {
  for (var hero = 0; hero < Heroes.all.length; hero++) {
    test('advanced tutorial completes with ${Heroes.all[hero].name}', () {
      final c = MatchController.tutorialMatch(name: 'Test', hero: hero, chapter: 2);
      final t = c.tutorial!;
      final me = t.me;

      bool waitStep(int s, double maxSec, [void Function()? each]) {
        for (var i = 0; i < maxSec * 30 && t.step.value <= s; i++) {
          each?.call();
          c.update(1 / 30);
        }
        return t.step.value > s;
      }

      void near(double x, double y, double back) {
        final a = math.atan2(y - me.y, x - me.x);
        final p = t.w.map.pushOut(x - math.cos(a) * back, y - math.sin(a) * back, me.radius);
        me
          ..x = p.$1
          ..y = p.$2;
      }

      for (var i = 0; i < 105; i++) {
        c.update(1 / 30);
      }
      expect(t.step.value, 0);
      t.next();
      // Levels: spend a point (the ultimate opens at its level).
      expect(
          waitStep(1, 6, () {
            if (me.canRankUp(3)) {
              c.input.upgrade = 3;
            } else if (me.canRankUp(1)) {
              c.input.upgrade = 1;
            }
          }),
          isTrue,
          reason: 'upgrade');
      expect(me.rankOf(3), greaterThanOrEqualTo(1));
      // Camps: kill one creature of the camp.
      final reach = math.min(160.0, me.hero.basic.range * 0.6 + 30);
      var focus2 = -1;
      expect(
          waitStep(2, 150, () {
            Monster? m;
            for (final o in t.w.monsters) {
              if (o.id == focus2) m = o;
            }
            if (m == null) {
              for (final o in t.w.monsters) {
                if (m == null || dist2(o.x, o.y, me.x, me.y) < dist2(m.x, m.y, me.x, me.y)) m = o;
              }
              focus2 = m?.id ?? -1;
            }
            if (m == null) {
              if (t.targetX != null) near(t.targetX!, t.targetY!, 0);
              return;
            }
            if (dist2(m.x, m.y, m.homeX, m.homeY) > 40 * 40) {
              me
                ..x = m.homeX
                ..y = m.homeY;
            }
            near(m.x, m.y, reach);
            me.hp = me.maxHp;
            // Re-aimed every tick: the scripted position moves around the creature.
            c.input.casts
              ..clear()
              ..add(QueuedCast(0, true, (m.x - me.x) / me.hero.basic.range, (m.y - me.y) / me.hero.basic.range));
          }),
          isTrue,
          reason: 'jungle');
      t.next(); // epics (info)
      // Props: strike the blast bulb.
      expect(
          waitStep(4, 12, () {
            if (t.targetX == null) return;
            near(t.targetX!, t.targetY!, 90);
            final dx = t.targetX! - me.x, dy = t.targetY! - me.y;
            if (c.input.casts.isEmpty) c.input.casts.add(QueuedCast(0, true, dx / 200, dy / 200));
          }),
          isTrue,
          reason: 'prop');
      // Probe.
      expect(waitStep(5, 3, () => c.input.probeFire = true), isTrue, reason: 'probe');
      // Target lock through the picker.
      expect(
          waitStep(6, 3, () {
            c.input
              ..lockRelease = true
              ..lockCandidate = t.dummyA.id;
          }),
          isTrue,
          reason: 'lock');
      // Wind-up dodge: side-step out of the telegraphed line, twice.
      var dodged = false;
      expect(
          waitStep(7, 20, () {
            final d = t.dummyA;
            if (d.windupTimer > 0 && !dodged) {
              final a = math.atan2(me.y - d.y, me.x - d.x) + math.pi / 2;
              final p = t.w.map.pushOut(me.x + math.cos(a) * 160, me.y + math.sin(a) * 160, me.radius);
              me
                ..x = p.$1
                ..y = p.$2;
              dodged = true;
            } else if (d.windupTimer <= 0) {
              dodged = false;
            }
          }),
          isTrue,
          reason: 'dodge');
      t.next(); // rally (info)
      c.update(1 / 30);
      t.next(); // lives
      c.update(1 / 30);
      t.next(); // charged attacks
      c.update(1 / 30);
      expect(t.finished, isTrue);
    });
  }
}

class TutorialDirectorSteps {
  static const last = 14;
}
