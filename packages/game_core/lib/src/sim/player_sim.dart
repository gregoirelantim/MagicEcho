import 'dart:math' as math;

import '../data/config.dart';
import '../data/heroes.dart';
import '../data/items.dart';
import '../data/spells.dart';
import '../util/geom.dart';
import 'entities.dart';
import 'hero_mech.dart';
import 'input.dart';

/// Resolves collisions of a moving circle (static map + dynamic walls).
abstract class Collider {
  (double, double) resolve(double x, double y, double r);
  bool blocked(double x, double y, double r);
}

/// Receives the side effects of a cast (the authoritative world spawns
/// projectiles, areas...). Client prediction passes null or a visual sink.
abstract class CastSink {
  void onCast(Player p, CastInfo cast);

  /// A basic attack wants to start its wind-up: the world locks its target
  /// and returns false when nothing can be attacked in reach (Wild Rift: no
  /// attack into the void; the input then does nothing, no cooldown).
  bool onBasicWindup(Player p, double aimX, double aimY);

  /// A basic attack's wind-up ended: the world checks the lock (re-picks if
  /// the target died or vanished), turns the attack towards it and returns
  /// false to drop the attack (no cooldown) when nothing is left to hit.
  bool onBasicRelease(Player p);
  void onRecast(Player p, int slot, SpellDef spell, double fromX, double fromY);
  void onDashStep(Player p, double fromX, double fromY);
  void onInteract(Player p);
}

class CastInfo {
  final int slot;
  final SpellDef spell;
  final double dirX;
  final double dirY;
  final double targetX;
  final double targetY;
  final double originX;
  final double originY;
  final double charge;
  final bool empowered;
  final int seq;

  const CastInfo({
    required this.slot,
    required this.spell,
    required this.dirX,
    required this.dirY,
    required this.targetX,
    required this.targetY,
    required this.originX,
    required this.originY,
    required this.charge,
    required this.empowered,
    required this.seq,
  });

  double get angle => math.atan2(dirY, dirX);
}

/// Per-player simulation step: everything that depends only on the player's
/// own input. Runs on the server and, for prediction, on the client.
class PlayerSim {
  static const double dt = GameConfig.dt;

  /// Wind-up of a basic attack, Wild Rift style: a share of the base attack
  /// interval, shortened by bonus attack speed at half rate (so stacking
  /// attack speed does not make kiting free), 0.09 to 0.26 s.
  static double basicWindup(Player p, SpellDef basic) =>
      clampD(GameConfig.basicWindupShare * basic.cooldown / (1 + p.attackSpeed * 0.5), 0.09, 0.26);

  static void step(Player p, PlayerInput inp, Collider col, CastSink? sink,
      {required bool started}) {
    _advanceOwnTimers(p);
    if (!p.alive) return;
    p.moveX = inp.moveX;
    p.moveY = inp.moveY;
    p.aiming = inp.aiming;
    // Progression choices (allowed even while disabled or in the countdown).
    if (p.canRankUp(inp.upgrade)) p.rankUp(inp.upgrade);
    if (inp.pick >= 0 && inp.pick < p.augChoices.length && !p.downed) {
      final a = p.augChoices[inp.pick];
      if (p.augLevels[a] < Items.maxAugLevel) {
        p.augLevels[a]++;
        final def = Items.augments[a];
        if (def.id == Items.augVitality.id) p.hp += def.value;
        if (def.id == Items.augMana.id) p.mana += def.value;
      }
      p.augChoices.clear();
    }
    if (!started) return;

    final canAct = p.canAct;

    // Telegraphed spell: fires when the wind-up ends (cancelled by CC).
    // A basic attack's wind-up (Wild Rift): letting go of the attack while
    // moving, or casting a spell, cancels it for free; once it ends the hit
    // is committed.
    if (p.windupTimer > 0) {
      final basicWu = p.windupSlot == 0;
      final moving = inp.moveX * inp.moveX + inp.moveY * inp.moveY > 0.09;
      if (!canAct ||
          (p.silenceTimer > 0 && !basicWu) ||
          (basicWu && ((inp.cast != 0 && moving) || (inp.cast > 0 && inp.cast <= 6)))) {
        p
          ..windupTimer = 0
          ..windupSlot = -1;
      } else {
        p.windupTimer -= dt;
        if (p.windupTimer <= 0) {
          final keep = !basicWu || sink == null || sink.onBasicRelease(p);
          final w = PlayerInput(cast: p.windupSlot, aimX: p.windupAimX, aimY: p.windupAimY);
          p
            ..windupTimer = 0
            ..windupSlot = -1;
          if (keep) _tryCast(p, w, col, sink, released: true);
        }
      }
    }

    // Charging (hold basic attack).
    final basic = p.spellFor(0);
    if (basic.chargeable && inp.charging && canAct && p.cooldowns[0] <= 0) {
      p.chargeTime = math.min(p.chargeTime + dt, basic.chargeTime);
    } else if (!inp.charging && inp.cast != 0) {
      p.chargeTime = 0;
    }

    if (inp.aiming && (inp.aimX != 0 || inp.aimY != 0) && canAct) {
      p.aim = math.atan2(inp.aimY, inp.aimX);
    }

    // Consumables.
    if (inp.use >= 0 &&
        inp.use < p.consumables.length &&
        canAct &&
        p.channel == Channel.none &&
        p.consumables[inp.use] >= 0 &&
        !(p.healPotionCooldown > 0 && Items.byIndex(p.consumables[inp.use]).effect == ConsumableEffect.heal)) {
      p.channel = Channel.potion;
      p.channelTime = 0;
      p.channelTotal = GameConfig.potionTime;
      p.channelRef = inp.use;
    }

    if (inp.interact && canAct && p.channel == Channel.none) {
      sink?.onInteract(p);
    }

    // Recall: any cast or movement cancels it.
    if (p.channel == Channel.recall && (inp.cast >= 0 || inp.use >= 0 || inp.probe)) p.channel = Channel.none;

    if (inp.cast >= 0 && inp.cast <= 6 && canAct && p.dashTimer <= 0 && p.windupTimer <= 0) {
      _tryCast(p, inp, col, sink);
    }

    final bx = p.x, by = p.y;
    _move(p, inp, col, sink);
    if (p.channel == Channel.recall && (p.x - bx).abs() + (p.y - by).abs() > 0.5) p.channel = Channel.none;
  }

  static void _advanceOwnTimers(Player p) {
    for (var i = 0; i < p.cooldowns.length; i++) {
      if (p.cooldowns[i] > 0) p.cooldowns[i] = math.max(0, p.cooldowns[i] - dt);
    }
    if (p.ghostTimer > 0) p.ghostTimer = math.max(0, p.ghostTimer - dt);
    if (p.sumHasteTimer > 0) p.sumHasteTimer = math.max(0, p.sumHasteTimer - dt);
    if (p.exhaustTimer > 0) p.exhaustTimer = math.max(0, p.exhaustTimer - dt);
    if (p.probeCooldown > 0) p.probeCooldown = math.max(0, p.probeCooldown - dt);
    if (p.underdogTimer > 0) p.underdogTimer = math.max(0, p.underdogTimer - dt);
    if (p.spawnShieldTimer > 0) p.spawnShieldTimer = math.max(0, p.spawnShieldTimer - dt);
    if (p.lungeCooldown > 0) p.lungeCooldown = math.max(0, p.lungeCooldown - dt);
    if (p.empowerTimer > 0) {
      p.empowerTimer -= dt;
      if (p.empowerTimer <= 0) p.empowerCharges = 0;
    }
    if (p.attackSlowTimer > 0) p.attackSlowTimer = math.max(0, p.attackSlowTimer - dt);
    if (p.ccResistTimer > 0) p.ccResistTimer = math.max(0, p.ccResistTimer - dt);
    if (p.healPotionCooldown > 0) p.healPotionCooldown = math.max(0, p.healPotionCooldown - dt);
    p.castAnim += dt;
    if (p.combatTimer > 0) p.combatTimer -= dt;
    if (p.active && p.mana < p.maxMana) {
      p.mana = math.min(p.maxMana, p.mana + p.manaRegen * dt);
    }
    if (p.stealthTimer > 0) {
      p.stealthTimer -= dt;
      if (p.stealthTimer <= 0 && p.hero.passive.kind == PassiveKind.execute) p.veilArmorTimer = 1.5;
    }
    if (p.veilArmorTimer > 0) p.veilArmorTimer = math.max(0, p.veilArmorTimer - dt);
    if (p.undyingTimer > 0) p.undyingTimer = math.max(0, p.undyingTimer - dt);
    if (p.stepMarkTimer > 0) p.stepMarkTimer = math.max(0, p.stepMarkTimer - dt);
    if (p.strikeWindow > 0) p.strikeWindow -= dt;
    if (p.hero.passive.kind == PassiveKind.camouflage && p.camo < 30) {
      p.camo += dt;
    }
    if (p.buffTimer > 0) p.buffTimer -= dt;
    if (p.formTimer > 0) p.formTimer -= dt;
    if (p.barrierTimer > 0) p.barrierTimer -= dt;
    if (p.revealTimer > 0) p.revealTimer -= dt;
    if (p.recastTimer > 0) {
      p.recastTimer -= dt;
      if (p.recastTimer <= 0) {
        p.recastSlot = -1;
        p.recastRef = -1;
      }
    }
  }

  static void _tryCast(Player p, PlayerInput inp, Collider col, CastSink? sink, {bool released = false}) {
    final slot = inp.cast;
    if (slot == 4 && p.echoSpell < 0) return;
    if (slot == 4 && p.hasSmite && (p.smiteCharges <= 0 || p.smiteCd > 0)) return;
    if (slot == 4 && !p.hasSmite && p.hasFlash && p.sumCd > 0) return;
    if (slot == 6 && (!p.hasFlash || p.flashCd > 0)) return;
    if (!p.learned(slot)) return;
    final spell = p.spellFor(slot);
    if (p.silenceTimer > 0 && slot != 0) return;

    // Recast (blink return / wall shatter).
    if (slot == p.recastSlot && p.recastTimer > 0) {
      final fx = p.x, fy = p.y;
      if (spell.kind == SpellKind.blink) {
        final (nx, ny) = col.resolve(p.recastX, p.recastY, p.radius);
        p.x = nx;
        p.y = ny;
      }
      p.recastTimer = 0;
      p.recastSlot = -1;
      p.castAnim = 0;
      p.castSlot = slot;
      sink?.onRecast(p, slot, spell, fx, fy);
      p.recastRef = -1;
      return;
    }

    if (slot == 3) {
      if (p.ult < 100) return;
    } else if ((slot < 3 || slot == 5) && p.cooldowns[slot] > 0) {
      return;
    }
    final manaCost = p.manaCost(slot);
    if (manaCost > p.mana) return;

    if (slot == 0 && !released && !spell.chargeable) {
      final ax = inp.aimX, ay = inp.aimY;
      // Nothing to attack in reach: no wind-up, no cooldown.
      if (sink != null && !sink.onBasicWindup(p, ax, ay)) return;
      final wu = basicWindup(p, spell);
      final l = math.sqrt(ax * ax + ay * ay);
      if (l >= 1) p.aim = math.atan2(ay, ax);
      p
        ..windupTimer = wu
        ..windupSlot = 0
        ..windupAimX = ax
        ..windupAimY = ay
        ..castAnim = 0
        ..castSlot = 0;
      // Melee opener: hop toward the target at the start of the swing.
      if (spell.kind == SpellKind.melee && spell.lunge > 0 && p.lungeCooldown <= 0 && l >= 1) {
        final step = math.min(spell.lunge, math.max(0.0, l - p.radius - 34));
        if (step > 8) {
          p.lungeCooldown = spell.cooldown < 0.6 ? 2.5 : 3.0;
          final (nx, ny) = col.resolve(p.x + ax / l * step, p.y + ay / l * step, p.radius);
          p.x = nx;
          p.y = ny;
        }
      }
      return;
    }
    if (spell.windup > 0 && !released) {
      p
        ..windupTimer = spell.windup
        ..windupSlot = slot
        ..windupAimX = inp.aimX
        ..windupAimY = inp.aimY
        ..castAnim = 0
        ..castSlot = slot;
      final l = math.sqrt(inp.aimX * inp.aimX + inp.aimY * inp.aimY);
      if (l >= 1) p.aim = math.atan2(inp.aimY, inp.aimX);
      return;
    }

    // Aim.
    final ax = inp.aimX, ay = inp.aimY;
    final len = math.sqrt(ax * ax + ay * ay);
    double dirX, dirY;
    if (len < 1) {
      dirX = math.cos(p.aim);
      dirY = math.sin(p.aim);
    } else {
      dirX = ax / len;
      dirY = ay / len;
    }
    final maxRange = spell.range * p.rangeMul;
    final dist = spell.targetsPoint
        ? (len < 1 ? maxRange : math.min(len, maxRange))
        : maxRange;
    final tx = p.x + dirX * dist, ty = p.y + dirY * dist;
    p.aim = math.atan2(dirY, dirX);
    if (slot == 0) {
      p.attackSlowTimer = spell.kind == SpellKind.melee ? GameConfig.meleeAttackPause : GameConfig.attackSlowTime;
    }
    final committedBasic = slot == 0 && released && !spell.chargeable;

    // Costs.
    if (slot == 3) {
      p.ult = 0;
      // Sablier doré: the ultimate refunds part of the spells' cooldowns.
      if (p.items.ultRefund > 0) {
        for (final i in const [1, 2, 5]) {
          if (i < p.cooldowns.length) p.cooldowns[i] *= 1 - p.items.ultRefund;
        }
      }
    } else if (slot == 4) {
      if (p.hasSmite) {
        p
          ..smiteCharges -= 1
          ..smiteCd = spell.cooldown;
      } else if (p.hasFlash) {
        p.sumCd = spell.cooldown;
      } else {
        p.echoSpell = -1;
      }
    } else if (slot == 6) {
      p.flashCd = spell.cooldown;
    } else {
      p.cooldowns[slot] = p.cooldownFor(slot, spell);
      // The basic's wind-up was part of its attack interval.
      if (committedBasic) p.cooldowns[0] = math.max(0.05, p.cooldowns[0] - basicWindup(p, spell));
      p.mana -= manaCost;
    }
    // Vhar: spells paid in health (a share of the current HP, never lethal).
    if (spell.hpCost > 0 && slot != 4 && slot != 6) p.hp -= p.hp * spell.hpCost;
    p.castAnim = 0;
    p.castSlot = slot;
    p.revealTimer = GameConfig.castRevealTime;
    if (spell.empowerBasic > 0) {
      p
        ..empowerTimer = spell.kind == SpellKind.buff ? math.max(3.0, spell.duration) : 3
        ..empowerCharges = spell.empowerCharges
        ..empowerSpell = spell.index;
    }
    if (spell.frenzyTime > 0) {
      p
        ..empowerTimer = spell.frenzyTime
        ..empowerCharges = spell.empowerBasic > 0 ? spell.empowerCharges : 0
        ..empowerSpell = spell.index;
    }
    // Casting cancels a potion or a recall (also a spell released at the end
    // of its wind-up).
    if (p.channel == Channel.potion || p.channel == Channel.recall) p.channel = Channel.none;

    final keepsStealth =
        spell.kind == SpellKind.stealth || spell.kind == SpellKind.decoy;
    if (!keepsStealth && p.stealthTimer > 0) {
      p.stealthTimer = 0;
      p.strikeWindow = 1.0;
      if (p.hero.passive.kind == PassiveKind.execute) p.veilArmorTimer = 1.5;
    }
    // Vesper's glass step keeps the camouflage: reposition, then ambush.
    final keepsCamo = spell.id == Spells.glassStep.id;
    if (!keepsCamo) {
      if (p.camouflaged) p.strikeWindow = 1.0;
      p.camo = 0;
    }

    var charge = 0.0;
    if (slot == 0 && spell.chargeable) {
      charge = p.fullCharge
          ? 1.0
          : clampD(p.chargeTime / spell.chargeTime, 0, 1);
      p.chargeTime = 0;
      p.fullCharge = false;
    }
    var empowered = false;
    if (slot == 0 &&
        p.hero.passive.kind == PassiveKind.runes &&
        p.runes >= PassiveDef.maxStacks - (p.has(Items.sigBrann) ? 1 : 0)) {
      empowered = true;
      p.runes = 0;
    }

    final ox = p.x, oy = p.y;
    switch (spell.kind) {
      case SpellKind.dash when spell.mech == SpellMech.leap:
        // Rikko's Propulseur: airborne jump over walls (lands out of them).
        p
          ..knockTimer = spell.duration
          ..knockDirX = dirX
          ..knockDirY = dirY
          ..knockSpeed = spell.range / spell.duration
          ..knockAir = true;
      case SpellKind.dash:
        p.dashTimer = spell.duration;
        p.dashDirX = dirX;
        p.dashDirY = dirY;
        p.dashSpeed = spell.range / spell.duration;
        p.dashSpell = spell.index;
        p.trailAcc = 0;
      case SpellKind.blink:
        if (spell.id == Spells.shadowStep.id && p.has(Items.sigUmbra)) p.cooldowns[5] = 0;
        var bx = tx, by = ty;
        // Umbra: after a Void Kunai hit, Shadow Step lands behind the target.
        if (spell.id == Spells.shadowStep.id &&
            p.stepMarkTimer > 0 &&
            math.sqrt((p.stepMarkX - p.x) * (p.stepMarkX - p.x) + (p.stepMarkY - p.y) * (p.stepMarkY - p.y)) <= 465) {
          bx = p.stepMarkX;
          by = p.stepMarkY;
          p.aim = math.atan2(by - p.y, bx - p.x);
          p.stepMarkTimer = 0;
        }
        for (var i = 0; i < 40 && col.blocked(bx, by, p.radius); i++) {
          bx -= dirX * 10;
          by -= dirY * 10;
        }
        final (nx, ny) = col.resolve(bx, by, p.radius);
        p.x = nx;
        p.y = ny;
        if (spell.recast > 0) {
          p.recastSlot = slot;
          p.recastTimer = spell.recast;
          p.recastX = ox;
          p.recastY = oy;
        }
      case SpellKind.stealth:
      case SpellKind.decoy:
        p.stealthTimer = spell.duration;
        p.strikeWindow = 0;
      case SpellKind.buff when spell.mech == SpellMech.undying:
        p.undyingTimer = spell.duration;
      case SpellKind.buff when HeroMech.noBuffSlot(spell):
        break; // timed shields: handled by the world
      case SpellKind.buff:
        p.buffTimer = spell.duration;
        p.buffSpell = spell.index;
      case SpellKind.transform:
        p.formTimer = spell.duration + (p.has(Items.sigSylve) ? 4 : 0);
        // Sylve's beast form: a burst of sap on the way in.
        p.hp = math.min(p.maxHp, p.hp + p.maxHp * 0.10);
      case SpellKind.barrier:
        p.barrierTimer = spell.duration;
      case SpellKind.melee:
        if (spell.lunge > 0 && p.lungeCooldown <= 0) {
          // Hop towards the aimed target, stopping at contact range; only the
          // opening hit of an engagement hops (then 2.5-3 s cooldown).
          final step = len >= 1 ? math.min(spell.lunge, math.max(0.0, len - p.radius - 34)) : 0.0;
          if (step > 8) p.lungeCooldown = spell.cooldown < 0.6 ? 2.5 : 3.0;
          final (nx, ny) = col.resolve(
              p.x + dirX * step, p.y + dirY * step, p.radius);
          p.x = nx;
          p.y = ny;
        }
      case SpellKind.wall:
        if (spell.recast > 0 && slot != 4) {
          p.recastSlot = slot;
          p.recastTimer = spell.recast;
        }
      default:
        break;
    }

    sink?.onCast(
        p,
        CastInfo(
          slot: slot,
          spell: spell,
          dirX: dirX,
          dirY: dirY,
          targetX: tx,
          targetY: ty,
          originX: ox,
          originY: oy,
          charge: charge,
          empowered: empowered,
          seq: inp.seq,
        ));
  }

  static void _move(Player p, PlayerInput inp, Collider col, CastSink? sink) {
    if (p.knockTimer > 0) {
      final step = math.min(dt, p.knockTimer);
      final nx = p.x + p.knockDirX * p.knockSpeed * step;
      final ny = p.y + p.knockDirY * p.knockSpeed * step;
      p.knockTimer -= dt;
      if (p.knockAir && p.knockTimer > 0) {
        // Airborne: over obstacles (resolved on landing).
        p.x = nx;
        p.y = ny;
      } else {
        final (rx, ry) = col.resolve(nx, ny, p.radius);
        p.x = rx;
        p.y = ry;
      }
      if (p.knockTimer <= 0) {
        p.knockTimer = 0;
        // Landing: never inside an obstacle.
        final (lx, ly) = col.resolve(p.x, p.y, p.radius);
        p.x = lx;
        p.y = ly;
      }
      return;
    }
    if (p.dashTimer > 0) {
      if (p.disabled) {
        p.dashTimer = 0;
        return;
      }
      final step = math.min(dt, p.dashTimer);
      final fx = p.x, fy = p.y;
      final ex = p.dashDirX * p.dashSpeed * step;
      final ey = p.dashDirY * p.dashSpeed * step;
      final (nx, ny) = col.resolve(p.x + ex, p.y + ey, p.radius);
      p.x = nx;
      p.y = ny;
      p.dashTimer -= dt;
      p.aim = math.atan2(p.dashDirY, p.dashDirX);
      sink?.onDashStep(p, fx, fy);
      final moved = dist(fx, fy, nx, ny);
      if (moved < math.sqrt(ex * ex + ey * ey) * 0.3) p.dashTimer = 0;
      return;
    }
    if (!p.canMove) return;
    var mx = inp.moveX, my = inp.moveY;
    final ml = math.sqrt(mx * mx + my * my);
    if (ml < 0.05) return;
    if (ml > 1) {
      mx /= ml;
      my /= ml;
    }
    final speed = p.moveSpeed();
    final (nx, ny) =
        col.resolve(p.x + mx * speed * dt, p.y + my * speed * dt, p.radius);
    p.x = nx;
    p.y = ny;
    // Facing returns to the move direction only some time after a cast:
    // 0.7 s after a basic (no 180° flip between kited attacks), never while
    // the attack is held.
    final hold = p.castSlot == 0 ? 0.7 : 0.4;
    if (!p.aiming && !inp.charging && p.castAnim > hold && p.chargeTime <= 0) {
      p.aim = math.atan2(my, mx);
    }
    if (ml > 0.2 &&
        (p.channel == Channel.chest || p.channel == Channel.runestone)) {
      p.channel = Channel.none;
    }
  }
}
