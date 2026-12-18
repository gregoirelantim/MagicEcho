import 'dart:math' as math;

import '../data/heroes.dart';
import '../data/spells.dart';
import '../sim/entities.dart';
import '../sim/hero_mech.dart';
import '../sim/input.dart';
import '../sim/world.dart';
import '../util/geom.dart';
import '../util/rng.dart';

/// Bot answer for one spell: an aim vector, or [skip] (do not cast now).
class HeroAim {
  final double x, y;
  final bool skip;
  const HeroAim(this.x, this.y) : skip = false;
  const HeroAim._skip()
      : x = 0,
        y = 0,
        skip = true;
  static const no = HeroAim._skip();
}

/// Per-hero bot rules: combo order and the spells whose good use is not
/// the generic one of their kind. BotBrain asks here first; null means "use
/// the generic rule for this spell kind".
class HeroBots {
  static bool _is(SpellDef s, SpellDef o) => s.id == o.id;

  static const _default = [4, 3, 5, 2, 1];
  static const _ccFirst51 = [4, 5, 3, 2, 1];
  static const _sylve = [4, 1, 5, 3, 2];
  static const _brann = [4, 1, 3, 5, 2];
  static const _kael = [4, 2, 5, 3, 1];
  static const _vesper = [4, 2, 3, 1, 5];
  static const _nyx = [4, 2, 3, 1, 5];
  static const _hakon = [4, 1, 3, 2, 5];
  static const _dombart = [4, 2, 3, 1, 5];
  static const _zekka = [4, 1, 3, 2, 5];
  static const _lioba = [4, 3, 1, 5, 2];
  static const _sumi = [4, 2, 5, 3, 1];

  /// Slots in combo order (4 = echo, 3 = ultimate, 5 = third spell): the
  /// control first, then what profits from it.
  static List<int> order(Player me) {
    final h = me.hero;
    if (identical(h, Heroes.pyra) || identical(h, Heroes.glacius)) return _ccFirst51;
    if (identical(h, Heroes.sylve)) return _sylve;
    if (identical(h, Heroes.brann)) return _brann;
    if (identical(h, Heroes.kael)) return _kael;
    if (identical(h, Heroes.vesper)) return _vesper;
    if (identical(h, Heroes.nyx)) return _nyx;
    if (identical(h, Heroes.hakon)) return _hakon;
    if (identical(h, Heroes.dombart)) return _dombart;
    if (identical(h, Heroes.zekka)) return _zekka;
    if (identical(h, Heroes.lioba)) return _lioba;
    if (identical(h, Heroes.sumi)) return _sumi;
    return _default;
  }

  /// Recast now? Glacius shatters his wall when the enemy stands by it.
  static bool recast(World w, Player me, Player e) {
    final s = me.spellFor(me.recastSlot);
    if (_is(s, Spells.inkStep)) {
      // Sumi goes back to her puddle when hurt, or once the burst is spent
      // and the target is still standing next to her.
      final hp = me.hp / math.max(1.0, me.maxHp);
      if (hp < 0.4) return true;
      final spent = me.cooldownLeft(1) > 1 && me.cooldownLeft(2) > 1 && me.cooldownLeft(3) > 0;
      final back = dist(me.recastX, me.recastY, e.x, e.y);
      return spent && me.recastTimer < 2.6 && dist(me.x, me.y, e.x, e.y) < 230 && back > 240;
    }
    if (s.kind != SpellKind.wall) return false;
    for (final x in w.walls) {
      if (x.id != me.recastRef) continue;
      return segPointDist2(x.x1, x.y1, x.x2, x.y2, e.x, e.y) <= sqr(s.recastRadius + e.radius - 8);
    }
    return false;
  }

  /// Fight aim for [s] against [e] at distance [d].
  static HeroAim? aim(World w, Player me, Player e, double d, SpellDef s, double hpFrac,
      (double, double) Function(SpellDef, [double]) predicted, Rng rng) {
    final dx = e.x - me.x, dy = e.y - me.y;
    final range = s.range * me.rangeMul;
    final eFrac = e.hp / math.max(1.0, e.maxHp);
    HeroAim at((double, double) v) => HeroAim(v.$1, v.$2);
    HeroAim away() => HeroAim(-dx + dy * 0.4, -dy - dx * 0.4);

    final held = !e.canMove;
    final eMelee = e.spellFor(0).kind == SpellKind.melee;
    // ---- Kael
    if (_is(s, Spells.tumble)) {
      // Dodge out of a melee's reach, or between two arrows for the
      // empowered shot and the frenzy (sideways, staying at range).
      final l = math.max(d, 1.0);
      final ux = dx / l, uy = dy / l;
      final side = rng.chance(0.5) ? 1.0 : -1.0;
      if (d < (eMelee ? 210 : 150) || (hpFrac < 0.35 && d < 420)) return HeroAim(-ux - uy * 0.5 * side, -uy + ux * 0.5 * side);
      final cd = me.cooldownLeft(0);
      if (d < me.spellFor(0).range * me.rangeMul + 90 && cd > 0.3 && me.empowerCharges <= 0) {
        final back = d < 300 ? -0.6 : (d > 360 ? 0.5 : 0.0);
        return HeroAim(-uy * side + ux * back, ux * side + uy * back);
      }
      return HeroAim.no;
    }
    if (_is(s, Spells.volley)) {
      // The fan only stacks up close (3 arrows under ~190); at range it is
      // one arrow: kept for a held target, a finish or a full mana bar.
      if (d > range * 0.92) return HeroAim.no;
      // The roll (empowered arrow + frenzy) is his best use of mana: the
      // volley never takes its share.
      if (me.mana < s.mana + Spells.tumble.mana && eFrac > 0.2) return HeroAim.no;
      if (d < 200 || (held && d < 300) || eFrac < 0.3 || me.mana > me.maxMana * 0.85) return at(predicted(s));
      return HeroAim.no;
    }
    if (_is(s, Spells.bindingArrow)) {
      if (d > range * 0.92) return HeroAim.no;
      if (me.mana < s.mana + Spells.tumble.mana && eFrac > 0.3 && me.cooldownLeft(2) < 3) return HeroAim.no;
      return at(predicted(s, s.windup));
    }
    // ---- Vesper
    if (_is(s, Spells.shadowTrap)) {
      if (d > range + 120) return HeroAim.no;
      // A melee running at her walks into a trap laid at her feet side;
      // otherwise where the target is going.
      if (eMelee && d < 330) {
        final k = math.min(0.55, 150 / math.max(d, 1.0));
        return HeroAim(dx * k, dy * k);
      }
      if (d > range) return HeroAim.no;
      return at(predicted(s, held ? 0 : s.delay + 0.2));
    }
    if (_is(s, Spells.mirage)) {
      // Escape when hurt (the double runs off the other way), else the
      // double runs into the enemy: slow, and her next dagger strikes from
      // stealth (+60 %).
      if (hpFrac < 0.4) return HeroAim(dx - dy * 0.3, dy + dx * 0.3);
      if (d > 430) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.glassStep)) {
      if (d < (eMelee ? 190 : 120) || (hpFrac < 0.35 && d < 420)) return away();
      // Stealthed and a little short: slide into reach for the ambush.
      final reach = me.spellFor(0).range * me.rangeMul + e.radius;
      if (me.camouflaged && d > reach + 20 && d < reach + s.range * 0.9) return HeroAim(dx, dy);
      return HeroAim.no;
    }
    // ---- Umbra
    if (_is(s, Spells.voidKunai)) {
      if (d > range * 0.92) return HeroAim.no;
      return at(predicted(s));
    }
    // ---- Hakon
    if (_is(s, Spells.jawTrap) || _is(s, Spells.spikeMine)) {
      if (d > range) return HeroAim.no;
      // In the enemy's path: lead a little more than the arming time.
      return at(predicted(s, s.delay + 0.4));
    }
    if (_is(s, Spells.greatHunt)) {
      if (d > range || d < 120) return HeroAim.no;
      return at(predicted(s, s.delay));
    }
    if (_is(s, Spells.slipAway)) {
      if (d < 190 || (hpFrac < 0.45 && d < 420)) return away();
      return HeroAim.no;
    }
    // ---- Morga
    if (_is(s, Spells.grapple)) {
      if (d < 170 || d > range * 0.9 || hpFrac < 0.3) return HeroAim.no;
      return at(predicted(s, s.windup));
    }
    if (_is(s, Spells.chainSweep)) {
      // The knockback pushes the target away: point blank, inside her arena
      // (the chains stop it), or to peel when hurt.
      final arena = w.collider.walls.any((x) => x.radius == HeroMech.chainWallRadius && dist(x.x1, x.y1, me.x, me.y) < 520);
      if (d > (arena || hpFrac < 0.4 ? range * 0.9 : 140)) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.chainGuard)) {
      if (d > 260) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.chainArena)) {
      if (d > 170 || hpFrac < 0.35 || eFrac > hpFrac + 0.3) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    // ---- Rikko
    if (_is(s, Spells.bounceGrenade)) {
      if (d > range + 40) return HeroAim.no;
      return at(predicted(s, s.delay * 0.6));
    }
    if (_is(s, Spells.propulsor)) {
      if (d < 200 || (hpFrac < 0.35 && d < 450)) return away();
      return HeroAim.no;
    }
    if (_is(s, Spells.sawDisc)) {
      if (d > range * 0.7) return HeroAim.no;
      return at(predicted(s));
    }
    if (_is(s, Spells.echoChamber)) {
      // The ring is dense up close; walls bring the bolts back.
      if (d > 250) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    // ---- Vhar
    final undying = me.undyingTimer > 0;
    if (_is(s, Spells.deathDenied)) {
      if (hpFrac > 0.3 || d > 420) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.bloodPact)) {
      if (d > 230 || (hpFrac < 0.25 && !undying)) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.bloodLeap)) {
      if (hpFrac < 0.15 && !undying) return HeroAim.no;
      if (d > range + 30 || d < 90) return HeroAim.no;
      // Against a ranged hero the leap is what keeps him on it: not spent
      // when already in reach (unless it finishes).
      if (!eMelee && d < 165 && eFrac > 0.3 && e.canMove) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.whirlwind)) {
      if (d > s.range + e.radius - 6) return HeroAim.no;
      if (hpFrac < 0.12 && !undying) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    // ---- Nyx
    if (_is(s, Spells.transposition)) {
      if (d > range * 0.9 || d < 140) return HeroAim.no;
      // Swap the target into her own pending well / singularity.
      for (final a in w.areas) {
        if (a.owner != me.id) continue;
        if (a.spell != Spells.gravityWell.index && a.spell != Spells.singularity.index) continue;
        if (dist(a.x, a.y, me.x, me.y) < a.radius * 0.8) return at(predicted(s, s.windup));
      }
      // Pull a fleeing, wounded target back, or poke now and then.
      if (eFrac < 0.3 && hpFrac > 0.5) return at(predicted(s, s.windup));
      if (hpFrac > 0.6 && d > 320 && rng.chance(0.04)) return at(predicted(s, s.windup));
      return HeroAim.no;
    }
    if (_is(s, Spells.fold)) {
      if (d < 200 || (hpFrac < 0.4 && d < 450)) {
        final l = math.max(d, 1.0);
        return HeroAim(-dx / l * range + dy / l * 60, -dy / l * range - dx / l * 60);
      }
      return HeroAim.no;
    }
    // ---- Dombart
    if (_is(s, Spells.knell)) {
      if (d > s.range + e.radius - 10) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.bronzeStride)) {
      // His gap closer: the speed to reach the target, the heavy slowing
      // blow to keep it.
      if (d > 480 || hpFrac < 0.2) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.bronzeMantle)) {
      if (d > 330 || (hpFrac > 0.85 && d > 170)) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.tocsin)) {
      if (d > s.radius - 50) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    // ---- Zekka
    if (_is(s, Spells.mantisLeap)) {
      if (hpFrac < 0.25 && eFrac > 0.25) return d < 330 ? away() : HeroAim.no;
      if (d > range + 30 || d < 90) return HeroAim.no;
      if (!eMelee && d < 150 && eFrac > 0.3 && e.canMove) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.crescent)) {
      if (d > range + e.radius - 8) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.sidestep)) {
      if (hpFrac < 0.28 && eFrac > 0.25) return d < 360 ? away() : HeroAim.no;
      final reach = me.spellFor(0).range + e.radius;
      // Into reach when a little short, else a side step for the frenzy.
      if (d > reach && d < reach + range) return HeroAim(dx, dy);
      if (d <= reach) {
        final side = rng.chance(0.5) ? 1.0 : -1.0;
        return HeroAim(-dy * side + dx * 0.3, dx * side + dy * 0.3);
      }
      return HeroAim.no;
    }
    if (_is(s, Spells.quarry)) {
      if (d > range + s.blastRadius * 0.5 || hpFrac < 0.2) return HeroAim.no;
      // The dive finishes (bonus under 40 %) or opens on a far target.
      if (eFrac > 0.5 && d < 200) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    // ---- Lioba
    if (_is(s, Spells.cocoon)) {
      // The most wounded ally in a fight within reach, else herself.
      Player? best;
      var low = 0.9;
      for (final a in w.players) {
        if (a == me || !a.active || a.downed || a.team != me.team) continue;
        if (dist2(me.x, me.y, a.x, a.y) > sqr(range)) continue;
        if (a.combatTimer <= 0) continue;
        final f = a.hp / math.max(1.0, a.maxHp);
        if (f < low) {
          low = f;
          best = a;
        }
      }
      if (best != null && (low < hpFrac || hpFrac > 0.6)) return HeroAim(best.x - me.x, best.y - me.y);
      if (hpFrac < 0.85 && d < 480) return HeroAim(dx / math.max(d, 1.0) * 2, dy / math.max(d, 1.0) * 2);
      return HeroAim.no;
    }
    if (_is(s, Spells.flight)) {
      if (hpFrac < 0.5 && d < 400) return HeroAim(-dx, -dy);
      var allies = 0;
      for (final a in w.players) {
        if (a == me || !a.active || a.downed || a.team != me.team) continue;
        if (dist2(me.x, me.y, a.x, a.y) <= sqr(s.radius) && a.combatTimer > 0) allies++;
      }
      if (allies > 0 && d < 520) return HeroAim(dx, dy);
      if (eMelee && d < 200) return HeroAim(-dx, -dy);
      return HeroAim.no;
    }
    if (_is(s, Spells.lightBreath)) {
      if (d > range * 0.9) return HeroAim.no;
      if (!eMelee && d > 170 && hpFrac > 0.5) return HeroAim.no;
      return HeroAim(dx, dy);
    }
    if (_is(s, Spells.swarm)) {
      if (d > 650) return HeroAim.no;
      var hurt = 0, around = 0;
      for (final a in w.players) {
        if (!a.active || a.downed || a.team != me.team) continue;
        if (dist2(me.x, me.y, a.x, a.y) > sqr(s.radius)) continue;
        around++;
        if (a.hp < a.maxHp * 0.5) hurt++;
      }
      if (hurt >= 2 || (hurt >= 1 && (around == 1 || hpFrac < 0.45))) return HeroAim(dx, dy);
      for (final a in w.players) {
        if (a.active && !a.downed && a.team == me.team && a.hp < a.maxHp * 0.3 && dist2(me.x, me.y, a.x, a.y) <= sqr(s.radius)) {
          return HeroAim(dx, dy);
        }
      }
      return HeroAim.no;
    }
    // ---- Sumi
    if (_is(s, Spells.seal)) {
      if (d > range + 40) return HeroAim.no;
      return at(predicted(s, held ? 0 : s.delay));
    }
    if (_is(s, Spells.quill)) {
      if (d > range * 0.92) return HeroAim.no;
      return at(predicted(s));
    }
    if (_is(s, Spells.inkStep)) {
      if (me.recastSlot >= 0) return HeroAim.no;
      // In for the burst: on a held target, or to finish, with the
      // ultimate ready; never in when hurt.
      final burst = me.ult >= 100 || eFrac < 0.3;
      if (hpFrac > 0.5 && burst && (held || eFrac < 0.45) && d > 240 && d < range + 200) {
        final l = math.max(d, 1.0);
        final go = math.min(range, d - 170);
        return HeroAim(dx / l * go, dy / l * go);
      }
      if (d < (eMelee ? 180 : 110) && hpFrac < 0.6) {
        final l = math.max(d, 1.0);
        return HeroAim(-dx / l * range, -dy / l * range);
      }
      return HeroAim.no;
    }
    if (_is(s, Spells.blackTide)) {
      // A shotgun: three waves land only up close.
      if (d > (held ? 300 : 230)) return HeroAim.no;
      return held ? HeroAim(dx, dy) : at(predicted(s));
    }
    return null;
  }

  /// Whether [s] is worth using on a monster (no hooks, swaps, HP-costly spins).
  static bool farmOk(Player me, SpellDef s) {
    if (_is(s, Spells.grapple) || _is(s, Spells.transposition)) return false;
    if (s.hpCost > 0 && me.hp < me.maxHp * 0.6) return false;
    return true;
  }

  /// Hakon lays his traps under the monster he is farming (monsters trigger
  /// them and take double damage). Returns true when a cast was issued.
  static bool farmCast(World w, Player me, Monster m, PlayerInput inp, double d) {
    if (me.hero.basic.id != Spells.crossbow.id) return false;
    for (final slot in const [2, 1]) {
      if (me.cooldownLeft(slot) > 0) continue;
      final s = me.spellFor(slot);
      if (d > s.range * me.rangeMul) continue;
      if (me.mana < s.mana + me.maxMana * (m.def.epic ? 0.1 : 0.35)) continue;
      inp
        ..cast = slot
        ..aimX = m.x - me.x
        ..aimY = m.y - me.y;
      return true;
    }
    return false;
  }

  /// Out of combat: Hakon seeds jaw traps on the way (camps and paths).
  static void idleCast(World w, Player me, PlayerInput inp, Rng rng) {
    if (me.hero.basic.id != Spells.crossbow.id || inp.cast >= 0) return;
    if (me.cooldownLeft(1) > 0 || me.mana < me.maxMana * 0.75 || !rng.chance(0.03)) return;
    final s = me.spellFor(1);
    var own = 0;
    for (final a in w.areas) {
      if (a.owner == me.id && a.spell == s.index && a.duration >= s.duration) own++;
    }
    if (own >= s.count) return;
    // Near a camp: half-way to it, where the monster will chase him through.
    // Otherwise a little ahead on the path.
    for (final m in w.monsters) {
      final md = dist(me.x, me.y, m.homeX, m.homeY);
      if (md > 220 && md < s.range * me.rangeMul * 1.8) {
        inp
          ..cast = 1
          ..aimX = (m.homeX - me.x) * 0.5
          ..aimY = (m.homeY - me.y) * 0.5;
        return;
      }
    }
    final ml = math.sqrt(inp.moveX * inp.moveX + inp.moveY * inp.moveY);
    if (ml < 0.3) return;
    inp
      ..cast = 1
      ..aimX = inp.moveX / ml * 220
      ..aimY = inp.moveY / ml * 220;
  }
}
