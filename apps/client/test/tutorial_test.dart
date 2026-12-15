import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:magic_echo/game/input_state.dart';
import 'package:magic_echo/game/match_controller.dart';

/// Plays the whole tutorial with scripted inputs (teleporting to targets to
/// avoid pathfinding) and checks that every step can be completed.
void main() {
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

      // Augment then echo.
      expect(waitStep(5, 5, () {
        if (me.augChoices.isNotEmpty) c.input.pick = 0;
        if (t.targetX != null) goTo(t.targetX!, t.targetY!);
      }), isTrue, reason: 'augment');
      expect(waitStep(6, 5, () {
        if (t.targetX != null) goTo(t.targetX!, t.targetY!);
      }), isTrue, reason: 'echo pickup');
      expect(
          waitStep(7, 6, () {
            if (c.input.casts.isEmpty) c.input.casts.add(QueuedCast(4, false, 0, 0));
          }),
          isTrue,
          reason: 'echo cast');

      // Potion: pick it up, then drink.
      expect(
          waitStep(8, 10, () {
            final slot = me.consumables.indexOf(Items.indexOf(Items.healPotion));
            if (slot >= 0) {
              c.input.use = slot;
            } else if (t.targetX != null) {
              goTo(t.targetX!, t.targetY!);
            }
          }),
          isTrue,
          reason: 'potion');

      // Chest.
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
      }), isTrue, reason: 'chest loot');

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

class TutorialDirectorSteps {
  static const last = 14;
}
