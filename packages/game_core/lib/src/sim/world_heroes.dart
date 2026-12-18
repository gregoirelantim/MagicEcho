part of 'world.dart';

/// Area seen by a team for trap detection (echo-stone scans).
class _TrapScan {
  final int team;
  final double x, y, r;
  double remaining;
  _TrapScan(this.team, this.x, this.y, this.r, this.remaining);
}

/// World-side state of the new heroes' mechanics.
class _HeroState {
  final List<_TrapScan> scans = [];
}

/// Mechanics of the new heroes: Hakon (traps, trophies), Morga (hook, chain
/// arena), Rikko (bounces, grenade, jump), Vhar (HP costs, undying, blood
/// rage) and Nyx (swap, gravity). The World only calls the `_hero*` hooks.
extension WorldHeroes on World {
  // ================================================================ per tick

  void _updateHeroes() {
    final scans = _heroes.scans;
    for (var i = scans.length - 1; i >= 0; i--) {
      scans[i].remaining -= World.dt;
      if (scans[i].remaining <= 0) scans.removeAt(i);
    }
    // Echo-stone scans also reveal traps (the scan event carries the team).
    for (final e in events) {
      if (e.type == EventType.scan) {
        scans.add(_TrapScan(e.extra, e.x, e.y, e.value, GameConfig.scanDuration));
      }
    }
    for (final p in players) {
      // Dombart: Résonance fades all at once.
      if (p.stackTimer > 0) {
        p.stackTimer -= World.dt;
        if (p.stackTimer <= 0 || !p.alive) {
          p
            ..stackTimer = 0
            ..runes = 0;
        }
      }
      // Timed spell shields: what is left of them goes at the end.
      if (p.wardTimer > 0) {
        p.wardTimer -= World.dt;
        if (p.wardTimer <= 0 || !p.alive) {
          p
            ..shield = math.max(0, p.shield - p.wardShield)
            ..wardShield = 0
            ..wardTimer = 0;
        }
      }
      if (p.inkTimer > 0) p.inkTimer = math.max(0, p.inkTimer - World.dt);
    }
  }

  /// A spell shield of [amount] on [t] for [time] seconds (the strongest
  /// running one is replaced, never stacked).
  void _wardShield(Player t, double amount, double time) {
    if (!t.active) return;
    final left = math.min(t.shield, t.wardShield);
    if (t.wardTimer > 0 && left >= amount) {
      t.wardTimer = math.max(t.wardTimer, time);
      return;
    }
    t
      ..shield = t.shield - left + amount
      ..wardShield = amount
      ..wardTimer = time;
    events.add(GameEvent(EventType.heal, a: t.id, x: t.x, y: t.y, value: 0));
  }

  /// Can [team] (whose members are [viewers]) see the enemy trap [a]?
  /// Within [HeroMech.trapSight] of a living viewer, or inside one of the
  /// team's reveal zones (seer bloom, echo probe, echo stone).
  bool trapSeenBy(AreaEffect a, List<Player> viewers, int team) {
    if (a.team == team) return true;
    if (!HeroMech.counterableTrap(a.spell)) return false;
    for (final v in viewers) {
      if (!v.alive) continue;
      if (dist2(v.x, v.y, a.x, a.y) <= sqr(HeroMech.trapSight + a.radius)) return true;
    }
    for (final z in reveals) {
      if (z.team == team && dist2(z.x, z.y, a.x, a.y) <= sqr(z.r + a.radius * 0.5)) return true;
    }
    for (final z in _heroes.scans) {
      if (z.team == team && dist2(z.x, z.y, a.x, a.y) <= sqr(z.r)) return true;
    }
    return false;
  }

  // ================================================================ casts

  /// New-hero cast handling. Returns true when the cast is fully handled
  /// (the generic code is skipped).
  bool _heroCast(Player p, CastInfo c, double mul, int emp) {
    final spell = c.spell;
    switch (spell.kind) {
      case SpellKind.trap:
        if (spell.mech == SpellMech.trapRing) {
          // Grande battue: a ring of traps (not counted in the trap caps).
          for (var k = 0; k < spell.count; k++) {
            final a = k * tau / spell.count;
            final (rx, ry) = map.pushOut(
                c.targetX + math.cos(a) * spell.length, c.targetY + math.sin(a) * spell.length, 10);
            _addTrap(p, spell, rx, ry, spell.delay, spell.duration + spell.delay, spell.damage * mul);
          }
          return true;
        }
        if (!HeroMech.hasTrophies(p) && spell.blastRadius <= 0) return false; // Vesper: generic
        // Hakon: a cap per trap kind (the Dérobade traps are not counted).
        final mine = [
          for (final a in areas)
            if (a.owner == p.id && a.kind == AreaKind.trap && a.spell == spell.index && a.duration >= spell.duration) a
        ];
        if (mine.length >= spell.count) areas.remove(mine.first);
        _addTrap(p, spell, c.targetX, c.targetY, spell.delay, spell.duration, spell.damage * mul);
        return true;
      case SpellKind.dash:
        if (spell.mech == SpellMech.trapDrop) {
          // Dérobade: a quick jaw trap where Hakon stood.
          final t = Spells.jawTrap;
          _addTrap(p, t, c.originX, c.originY, 0.3, 12, t.damage * p.damageMulFor(t) * p.rankMul(1));
          return false;
        }
        if (spell.mech == SpellMech.leap) {
          // Propulseur: blast at the launch point (the jump itself is in PlayerSim).
          final r = spell.blastRadius;
          events.add(GameEvent(EventType.explosion, x: c.originX, y: c.originY, value: r, extra: spell.index));
          for (final t in players) {
            if (!_isEnemy(p, t)) continue;
            final d = dist(c.originX, c.originY, t.x, t.y);
            if (d > r + t.radius) continue;
            _hit(p, t, spell, spell.damage * mul);
            final a = d < 4 ? c.angle + math.pi : math.atan2(t.y - c.originY, t.x - c.originX);
            this._knock(t, math.cos(a), math.sin(a), spell.knock, 0.25);
            events.add(GameEvent(EventType.hit, a: t.id, x: t.x, y: t.y, extra: spell.index));
          }
          this._monstersCircle(p, c.originX, c.originY, r, spell.damage * mul, spell);
          this._propsCircle(p, c.originX, c.originY, r);
          return true;
        }
        return false;
      case SpellKind.cone:
        if (spell.knock <= 0 && spell.healPerHit <= 0) return false;
        // Balayage (knockback) and Tourbillon (heal per hero hit).
        final range = spell.range * p.rangeMul;
        var heal = 0.0;
        for (final t in players) {
          if (!_isEnemy(p, t)) continue;
          if (!inCone(p.x, p.y, c.angle, spell.angle, range, t.x, t.y, t.radius)) continue;
          _hit(p, t, spell, spell.damage * mul);
          _applyEffect(p, t, spell.effect, spell.effectPower, spell.effectDuration);
          if (spell == Spells.chainSweep && p.has(Items.sigMorga)) _applyEffect(p, t, StatusEffect.slow, 0.4, 1.5);
          if (spell.knock > 0) {
            final d = dist(p.x, p.y, t.x, t.y);
            final a = d < 4 ? c.angle : math.atan2(t.y - p.y, t.x - p.x);
            this._knock(t, math.cos(a), math.sin(a), spell.knock, 0.3);
          }
          heal += spell.healPerHit * (spell == Spells.whirlwind && p.has(Items.sigVhar) ? 2 : 1);
          events.add(GameEvent(EventType.hit, a: t.id, x: t.x, y: t.y, extra: spell.index));
        }
        if (heal > 0) _heal(p, heal);
        this._monstersCone(p, c.angle, spell.angle, range, spell.damage * mul, spell);
        this._propsCone(p, c.angle, spell.angle, range);
        return true;
      case SpellKind.projectile:
        if (spell.mech != SpellMech.grenade) return false;
        // Grenade: the path length is the aimed distance (up to the range).
        _spawnProjectile(p, spell, c.dirX, c.dirY, mul, 0, c.seq);
        final pr = projectiles.last;
        pr.remaining = math.max(60.0, math.min(pr.remaining, dist(c.originX, c.originY, c.targetX, c.targetY)));
        return true;
      case SpellKind.buff:
        if (spell.mech == SpellMech.shield) {
          var amount = spell.amount * p.damageMulFor(spell, base: spell.amount) * p.rankMul(c.slot);
          if (spell.aim == AimShape.circle) {
            final sig = p.has(Items.sigLioba);
            if (sig) amount *= 1.3;
            // Cocon: the ally closest to the aimed point, else the caster.
            Player best = p;
            var bd = sqr(spell.radius);
            for (final t in players) {
              if (t == p || !t.active || t.team != p.team) continue;
              final d = dist2(c.targetX, c.targetY, t.x, t.y);
              if (d < bd) {
                bd = d;
                best = t;
              }
            }
            _wardShield(best, amount, spell.duration + (sig ? 1.5 : 0));
            events.add(GameEvent(EventType.explosion, x: best.x, y: best.y, value: 46, extra: spell.index));
            return true;
          }
          if (spell.radius <= 0) {
            _wardShield(p, amount, spell.duration);
            return true;
          }
          // Nuée: every ally around (shield and heal), enemies slowed.
          events.add(GameEvent(EventType.explosion, x: p.x, y: p.y, value: spell.radius, extra: spell.index));
          final heal = spell.healPerHit * p.damageMulFor(spell, base: spell.healPerHit) * p.rankMul(c.slot);
          for (final t in players) {
            if (!t.active || dist2(p.x, p.y, t.x, t.y) > sqr(spell.radius + t.radius)) continue;
            if (t.team == p.team) {
              _wardShield(t, amount, spell.duration);
              if (heal > 0 && !t.downed) _heal(t, heal);
            } else {
              _applyEffect(p, t, spell.effect, spell.effectPower, spell.effectDuration);
            }
          }
          return true;
        }
        if (spell.mech == SpellMech.rally) {
          // Envol: allies around share the speed buff (never over their own
          // running buff) and get a little health.
          events.add(GameEvent(EventType.explosion, x: p.x, y: p.y, value: spell.radius, extra: spell.index));
          final heal = spell.healPerHit * p.damageMulFor(spell, base: spell.healPerHit) * p.rankMul(c.slot);
          for (final t in players) {
            if (!t.active || t.downed || t.team != p.team) continue;
            if (dist2(p.x, p.y, t.x, t.y) > sqr(spell.radius + t.radius)) continue;
            if (t != p && t.buffTimer <= 0) {
              t
                ..buffTimer = spell.duration
                ..buffSpell = spell.index;
            }
            _heal(t, heal);
          }
          return true;
        }
        return false;
      case SpellKind.blink:
        if (spell.mech != SpellMech.pounce) return false;
        // Curée: a slash all around the landing point.
        events.add(GameEvent(EventType.blink, a: p.id, x: c.originX, y: c.originY, x2: p.x, y2: p.y));
        final r = spell.blastRadius;
        events.add(GameEvent(EventType.explosion, x: p.x, y: p.y, value: r, extra: spell.index));
        for (final t in players) {
          if (!_isEnemy(p, t)) continue;
          if (dist2(p.x, p.y, t.x, t.y) > sqr(r + t.radius)) continue;
          final low = t.hp < t.maxHp * 0.4;
          _hit(p, t, spell, spell.damage * mul * (low ? 1 + spell.amount : 1));
          events.add(GameEvent(EventType.hit, a: t.id, x: t.x, y: t.y, extra: spell.index));
        }
        this._monstersCircle(p, p.x, p.y, r, spell.damage * mul, spell);
        this._propsCircle(p, p.x, p.y, r);
        return true;
      case SpellKind.blast:
        if (spell.mech != SpellMech.arena) return false;
        // Arène de chaînes: telegraphed around the caster, walls on detonation.
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.blast,
            x: c.originX,
            y: c.originY,
            radius: spell.radius,
            delay: spell.delay,
            remaining: spell.delay,
            duration: spell.delay,
            damage: 0));
        return true;
      default:
        return false;
    }
  }

  void _addTrap(Player p, SpellDef s, double x, double y, double delay, double life, double damage) {
    areas.add(AreaEffect(
        id: nextId(),
        owner: p.id,
        team: p.team,
        spell: s.index,
        kind: AreaKind.trap,
        x: x,
        y: y,
        radius: s.radius,
        delay: delay,
        remaining: life,
        duration: life,
        damage: damage));
  }

  // ================================================================ projectiles

  bool _projBlocked(double x, double y, double r) =>
      map.circleBlocked(x, y, r) || collider.wallAt(x, y, r) != null;

  /// Damage of a hit by [pr] (bounce bonus, pierce falloff).
  double _projDamage(Player owner, Projectile pr) {
    var dmg = pr.damage;
    final def = pr.def;
    if (def.falloff > 0) dmg *= math.pow(1 - def.falloff, pr.hits.length).toDouble();
    return dmg;
  }

  /// Wall bounce: reflects on the blocked axis (X-only / Y-only test).
  void _reflect(Projectile pr, double ox, double oy, double sub) {
    final r = pr.radius * 0.5;
    final bx = _projBlocked(ox + pr.dirX * sub, oy, r);
    final by = _projBlocked(ox, oy + pr.dirY * sub, r);
    if (bx && !by) {
      pr.dirX = -pr.dirX;
    } else if (by && !bx) {
      pr.dirY = -pr.dirY;
    } else {
      pr.dirX = -pr.dirX;
      pr.dirY = -pr.dirY;
    }
    pr
      ..x = ox
      ..y = oy
      ..bounces -= 1
      ..bounced += 1;
    events.add(GameEvent(EventType.projectileEnd, x: ox, y: oy, extra: pr.spell, value: 2));
  }

  /// Moves a new-hero projectile one tick. Returns true when it is gone.
  bool _stepHeroProjectile(Projectile pr) {
    final def = pr.def;
    final owner = _byId[pr.owner]!;
    final stepLen = pr.speed * World.dt;
    final n = math.max(1, (stepLen / 12).ceil());
    final sub = stepLen / n;
    for (var s = 0; s < n; s++) {
      final ox = pr.x, oy = pr.y;
      pr.x += pr.dirX * sub;
      pr.y += pr.dirY * sub;
      pr.remaining -= sub;
      pr.traveled += sub;
      if (_projBlocked(pr.x, pr.y, pr.radius * 0.5)) {
        if (def.mech == SpellMech.hook) {
          _hookWall(owner, ox, oy);
          events.add(GameEvent(EventType.projectileEnd, x: ox, y: oy, extra: pr.spell));
          return true;
        }
        if (pr.bounces > 0) {
          _reflect(pr, ox, oy, sub);
          continue;
        }
        if (def.mech == SpellMech.grenade) {
          pr
            ..x = ox
            ..y = oy;
          _grenadeLand(owner, pr);
          return true;
        }
        events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell));
        return true;
      }
      if (def.mech == SpellMech.grenade) {
        var stop = pr.remaining <= 0;
        if (!stop) {
          for (final t in players) {
            if (_isEnemy(owner, t) && dist2(pr.x, pr.y, t.x, t.y) <= sqr(t.radius + pr.radius)) {
              stop = true;
              break;
            }
          }
        }
        if (stop) {
          _grenadeLand(owner, pr);
          return true;
        }
        continue;
      }
      for (final t in players) {
        if (!t.alive || t.team == pr.team || pr.hits.contains(t.id)) continue;
        if (t.barrierTimer > 0 && !t.downed) {
          final d = dist(pr.x, pr.y, t.x, t.y);
          if (d <= t.radius + 34 + pr.radius) {
            final a = math.atan2(pr.y - t.y, pr.x - t.x);
            if (wrapAngle(a - t.aim).abs() <= Spells.bulwark.angle / 2) {
              events.add(GameEvent(EventType.blockProjectile, a: t.id, x: pr.x, y: pr.y));
              _gainRune(t);
              return true;
            }
          }
        }
        if (dist2(pr.x, pr.y, t.x, t.y) > sqr(t.radius + pr.radius)) continue;
        if (def.kind == SpellKind.volley) {
          if (t.volleySeq != pr.castSeq || t.volleyOwner != pr.owner) {
            t
              ..volleySeq = pr.castSeq
              ..volleyOwner = pr.owner
              ..volleyHits = 0;
          }
          if (t.volleyHits >= def.hitCap) continue;
          t.volleyHits++;
        }
        final dmg = _projDamage(owner, pr);
        _empowerNow = pr.empower;
        _hit(owner, t, def, dmg);
        _empowerNow = -1;
        _applyEffect(owner, t, def.effect, def.effectPower, def.effectDuration);
        events.add(GameEvent(EventType.hit, a: t.id, x: pr.x, y: pr.y, extra: pr.spell));
        if (def.mech == SpellMech.hook) {
          _hookPull(owner, t, def);
          return true;
        }
        if (def.mech == SpellMech.swap) {
          if (t.alive && !HeroMech.unstoppable(t)) {
            final tx = t.x, ty = t.y;
            _teleport(t, owner.x, owner.y);
            _teleport(owner, tx, ty);
            t
              ..dashTimer = 0
              ..channel = Channel.none
              ..chargeTime = 0;
          }
          _swapGuard(owner, def);
          return true;
        }
        if (pr.pierce && pr.hits.length + 1 < pr.maxHits) {
          pr.hits.add(t.id);
        } else {
          return true;
        }
      }
      for (var mi = monsters.length - 1; mi >= 0; mi--) {
        if (mi >= monsters.length) continue;
        final m = monsters[mi];
        if (pr.hits.contains(m.id)) continue;
        if (dist2(pr.x, pr.y, m.x, m.y) > sqr(m.radius + pr.radius)) continue;
        final dmg = _projDamage(owner, pr);
        final mx = m.x, my = m.y;
        _empowerNow = pr.empower;
        this._hitMonster(owner, m, dmg, def, basic: def.index == owner.hero.basic.index);
        _empowerNow = -1;
        events.add(GameEvent(EventType.hit, a: -1, x: pr.x, y: pr.y, extra: pr.spell));
        if (def.mech == SpellMech.swap) {
          if (m.hp > 0) {
            final (nx, ny) = collider.resolve(owner.x, owner.y, m.radius * 0.8);
            m
              ..x = nx
              ..y = ny;
          }
          _teleport(owner, mx, my);
          _swapGuard(owner, def);
          return true;
        }
        if (pr.pierce && def.mech == SpellMech.none) {
          pr.hits.add(m.id);
        } else {
          return true;
        }
      }
      if (map.props.isNotEmpty && this._propsProjectile(owner, pr.x, pr.y, pr.radius, pr.dirX, pr.dirY)) {
        events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell));
        if (!pr.pierce || def.mech != SpellMech.none) return true;
      }
      for (var k = 0; k < decoys.length; k++) {
        final d = decoys[k];
        if (d.team == pr.team) continue;
        if (dist2(pr.x, pr.y, d.x, d.y) > sqr(26 + pr.radius)) continue;
        events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell));
        if (def.mech == SpellMech.swap) {
          _teleport(owner, d.x, d.y);
          _swapGuard(owner, def);
        }
        _shatterDecoy(k);
        return true;
      }
      if (pr.remaining <= 0) {
        events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell, value: 1));
        return true;
      }
    }
    return false;
  }

  /// Instant move to (x, y) (pushed out of obstacles), with blink effects.
  void _teleport(Player p, double x, double y) {
    final fx = p.x, fy = p.y;
    final (nx, ny) = collider.resolve(x, y, p.radius);
    p
      ..x = nx
      ..y = ny
      ..knockTimer = 0;
    events.add(GameEvent(EventType.blink, a: p.id, x: fx, y: fy, x2: nx, y2: ny));
  }

  /// Transposition: damage reduction after the swap (buff slot).
  void _swapGuard(Player p, SpellDef s) {
    if (s.duration <= 0) return;
    p
      ..buffTimer = s.duration
      ..buffSpell = s.index;
  }

  /// Grappin hit: the target is dragged to [SpellDef.pull] in front of her.
  void _hookPull(Player owner, Player t, SpellDef s) {
    if (!t.alive || HeroMech.unstoppable(t)) return;
    final d = dist(owner.x, owner.y, t.x, t.y);
    final go = d - math.max(s.pull, owner.radius + t.radius + 8);
    if (go <= 4) return;
    final ux = (owner.x - t.x) / math.max(d, 1), uy = (owner.y - t.y) / math.max(d, 1);
    this._knock(t, ux, uy, go, math.max(0.12, go / 1700));
  }

  /// Grappin on a wall: Morga pulls herself to it; half the cooldown back.
  void _hookWall(Player owner, double wx, double wy) {
    if (!owner.active) return;
    final d = dist(owner.x, owner.y, wx, wy);
    final go = d - owner.radius * 0.5;
    if (go > 20) {
      final ux = (wx - owner.x) / math.max(d, 1), uy = (wy - owner.y) / math.max(d, 1);
      this._knock(owner, ux, uy, go, math.max(0.12, go / 1500));
    }
    for (final slot in const [1, 2, 5]) {
      if (owner.spellFor(slot).mech == SpellMech.hook) {
        owner.cooldowns[slot] = math.max(0, owner.cooldowns[slot] - owner.cooldownFor(slot, owner.spellFor(slot)) * 0.5);
      }
    }
  }

  /// The grenade stops: it explodes [SpellDef.delay] s after the throw.
  void _grenadeLand(Player owner, Projectile pr) {
    final s = pr.def;
    final flight = pr.traveled / math.max(1, pr.speed);
    final fuse = math.max(0.15, s.delay - flight);
    events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell, value: 3));
    areas.add(AreaEffect(
        id: nextId(),
        owner: owner.id,
        team: owner.team,
        spell: s.index,
        kind: AreaKind.blast,
        x: pr.x,
        y: pr.y,
        radius: s.blastRadius,
        delay: fuse,
        remaining: fuse,
        duration: fuse,
        damage: pr.damage));
  }

  // ================================================================ areas

  /// Blast detonation. Returns true when fully handled here.
  bool _heroBlast(AreaEffect a, Player owner) {
    final s = a.def;
    if (s.mech == SpellMech.arena) {
      _chainArena(a, owner);
      return true;
    }
    if (s.pull <= 0) return false;
    // Puits de gravité: damage, slow and a pull toward the centre.
    events.add(GameEvent(EventType.explosion, x: a.x, y: a.y, value: a.radius, extra: a.spell));
    for (final t in players) {
      if (!_isEnemy(owner, t)) continue;
      final d = dist(a.x, a.y, t.x, t.y);
      if (d > a.radius + t.radius) continue;
      _hit(owner, t, s, a.damage);
      _applyEffect(owner, t, s.effect, s.effectPower, s.effectDuration);
      _pullTo(t, a.x, a.y, s.pull, 0.25);
    }
    this._monstersCircle(owner, a.x, a.y, a.radius, a.damage, s);
    this._propsCircle(owner, a.x, a.y, a.radius);
    return true;
  }

  /// Pulls [t] up to [amount] toward (x, y), stopping near the centre.
  void _pullTo(Player t, double x, double y, double amount, double time) {
    if (!t.alive) return;
    final d = dist(x, y, t.x, t.y);
    final go = math.min(amount, d - 12);
    if (go <= 4) return;
    this._knock(t, (x - t.x) / d, (y - t.y) / d, go, time);
  }

  /// Persistent area tick (Singularité). Returns true when handled here.
  bool _heroRainTick(AreaEffect a, Player owner) {
    final s = a.def;
    if (s.pull <= 0) return false;
    // First pulse one tick after the area opens, then every [s.tick].
    if (a.hits.isEmpty) {
      a.hits.add(-1);
      a.tickTimer = s.tick;
      return true;
    }
    a.tickTimer += s.tick;
    _singularityPulse(a, owner, a.damage, pull: s.pull);
    return true;
  }

  void _singularityPulse(AreaEffect a, Player owner, double damage, {double pull = 0}) {
    final s = a.def;
    events.add(GameEvent(EventType.explosion, x: a.x, y: a.y, value: a.radius * (pull > 0 ? 0.55 : 1), extra: a.spell));
    for (final t in players) {
      if (!_isEnemy(owner, t)) continue;
      if (dist2(a.x, a.y, t.x, t.y) > sqr(a.radius + t.radius)) continue;
      _hit(owner, t, s, damage);
      if (pull > 0) _pullTo(t, a.x, a.y, pull, 0.3);
      events.add(GameEvent(EventType.hit, a: t.id, x: t.x, y: t.y, extra: a.spell));
    }
    this._monstersCircle(owner, a.x, a.y, a.radius, damage, s);
    this._propsCircle(owner, a.x, a.y, a.radius);
  }

  /// A persistent area ends (Singularité's final collapse).
  void _heroAreaEnd(AreaEffect a, Player owner) {
    final s = a.def;
    if (a.kind != AreaKind.rain || s.endDamage <= 0 || a.delay > 0) return;
    _singularityPulse(a, owner, s.endDamage * (a.damage / math.max(1, s.damage)));
  }

  /// Arène de chaînes: a ring of wall segments around the cast point.
  void _chainArena(AreaEffect a, Player owner) {
    final s = a.def;
    const n = HeroMech.chainWallSegments;
    events.add(GameEvent(EventType.explosion, x: a.x, y: a.y, value: a.radius, extra: a.spell));
    for (var k = 0; k < n; k++) {
      final a0 = k * tau / n, a1 = (k + 1) * tau / n;
      walls.add(IceWall(
          id: nextId(),
          owner: owner.id,
          team: owner.team,
          x1: a.x + math.cos(a0) * a.radius,
          y1: a.y + math.sin(a0) * a.radius,
          x2: a.x + math.cos(a1) * a.radius,
          y2: a.y + math.sin(a1) * a.radius,
          radius: HeroMech.chainWallRadius,
          remaining: s.duration));
    }
    // Nobody stays stuck inside a chain: push to the nearest side.
    for (final p in players) {
      if (!p.alive) continue;
      final (nx, ny) = collider.resolve(p.x, p.y, p.radius);
      p
        ..x = nx
        ..y = ny;
    }
  }

  // ================================================================ traps

  /// Hakon's traps (and any trap gone): monsters trigger them, mines
  /// explode in an area. Returns true when handled here.
  bool _heroTrapTick(AreaEffect a, Player owner) {
    if (a.remaining <= 0) return true; // broken this tick
    final s = a.def;
    final hunter = HeroMech.hasTrophies(owner);
    if (!hunter && s.blastRadius <= 0) return false; // Vesper: generic
    Player? victim;
    for (final t in players) {
      if (!t.active || t.team == a.team) continue;
      if (dist2(a.x, a.y, t.x, t.y) <= sqr(a.radius + t.radius * 0.5)) {
        victim = t;
        break;
      }
    }
    Monster? beast;
    if (victim == null && hunter) {
      for (final m in monsters) {
        if (m.returning || m.hp <= 0) continue;
        if (dist2(a.x, a.y, m.x, m.y) <= sqr(a.radius + m.radius * 0.5)) {
          beast = m;
          break;
        }
      }
    }
    if (victim == null && beast == null) return true;
    events.add(GameEvent(EventType.trapTrigger,
        a: victim?.id ?? -1, b: owner.id, x: a.x, y: a.y, value: s.blastRadius > 0 ? s.blastRadius : a.radius));
    final monMul = hunter ? 2.0 : 1.0;
    // Mâchoires d'acier (Hakon's signature): longer roots.
    final hold = s.effectDuration + (s.effect == StatusEffect.root && owner.has(Items.sigHakon) ? 0.4 : 0);
    if (s.blastRadius > 0) {
      events.add(GameEvent(EventType.explosion, x: a.x, y: a.y, value: s.blastRadius, extra: a.spell));
      for (final t in players) {
        if (!t.active || t.team == a.team) continue;
        if (dist2(a.x, a.y, t.x, t.y) > sqr(s.blastRadius + t.radius)) continue;
        _hit(owner, t, s, a.damage);
        _applyEffect(owner, t, s.effect, s.effectPower, hold);
        t.teamReveal[owner.team] = 3;
      }
      if (owner.alive) this._monstersCircle(owner, a.x, a.y, s.blastRadius, a.damage * monMul, s);
    } else if (victim != null) {
      _hit(owner, victim, s, a.damage);
      _applyEffect(owner, victim, s.effect, s.effectPower, hold);
      victim.teamReveal[owner.team] = 3;
    } else if (beast != null && owner.alive) {
      this._hitMonster(owner, beast, a.damage * monMul, s);
    }
    a.remaining = 0;
    return true;
  }

  /// Enemy areas overlapping a trap destroy it.
  void _breakTraps(Player src, double x, double y, double r) {
    for (final a in areas) {
      if (a.kind != AreaKind.trap || a.team == src.team || a.remaining <= 0) continue;
      if (!HeroMech.counterableTrap(a.spell)) continue;
      if (dist2(x, y, a.x, a.y) > sqr(r + a.radius * 0.5)) continue;
      _breakTrap(a, src);
    }
  }

  /// Enemy cones and melee swings overlapping a trap destroy it.
  void _breakTrapsCone(Player src, double angle, double arc, double range) {
    for (final a in areas) {
      if (a.kind != AreaKind.trap || a.team == src.team || a.remaining <= 0) continue;
      if (!HeroMech.counterableTrap(a.spell)) continue;
      if (!inCone(src.x, src.y, angle, arc, range, a.x, a.y, a.radius * 0.5)) continue;
      _breakTrap(a, src);
    }
  }

  void _breakTrap(AreaEffect a, Player src) {
    a.remaining = 0;
    events.add(GameEvent(EventType.projectileEnd, a: src.id, x: a.x, y: a.y, extra: a.spell, value: 4));
  }

  // ================================================================ combat

  /// A spell / basic of [src] hit [t] (passives that are not damage).
  void _heroSpellHit(Player src, Player t, SpellDef spell) {
    final ps = src.hero.passive;
    final basic = spell.index == src.hero.basic.index;
    switch (ps.kind) {
      case PassiveKind.resonance:
        // Dombart: one stack per hit (per swing for an area), and his basics
        // heal him per stack.
        if (src.runeGate <= 0) {
          src
            ..runeGate = 0.2
            ..runes = math.min(HeroMech.resonanceMax(src), src.runes + 1);
        }
        src.stackTimer = ps.b;
        if (basic) _heal(src, src.maxHp * ps.c * src.runes);
      case PassiveKind.kindle:
        if (!basic) break;
        // Lioba: the most wounded ally in reach, else herself (a share).
        Player? best;
        var low = 0.999;
        for (final a in players) {
          if (a == src || !a.active || a.downed || a.team != src.team) continue;
          if (dist2(src.x, src.y, a.x, a.y) > sqr(ps.b)) continue;
          final f = a.hp / math.max(1.0, a.maxHp);
          if (f < low) {
            low = f;
            best = a;
          }
        }
        final heal = ps.a * src.damageMul;
        if (best != null) {
          _heal(best, heal);
        } else {
          _heal(src, heal * ps.c);
        }
      case PassiveKind.inkStain:
        if (!basic) {
          t
            ..inkTimer = ps.b
            ..inkOwner = src.id;
        } else if (t.inkTimer > 0 && t.inkOwner == src.id) {
          t.inkTimer = 0;
          events.add(GameEvent(EventType.explosion, x: t.x, y: t.y, value: 60, extra: src.hero.basic.index));
          _damage(src, t, ps.a * src.damageMul * (src.has(Items.sigSumi) ? 1.5 : 1), -3, passive: true);
        }
      default:
        break;
    }
    if (ps.kind == PassiveKind.voidEcho && spell.index == src.hero.basic.index) {
      // Nyx: basics on heroes speed up Puits de gravité and Pli.
      src.cooldowns[2] = math.max(0, src.cooldowns[2] - ps.a);
      src.cooldowns[5] = math.max(0, src.cooldowns[5] - ps.a);
    }
  }

  /// Damage modifiers of the attacker's passive (direct hits only).
  double _heroDamageMod(Player src, Player t, double amt, bool basic) {
    final ps = src.hero.passive;
    if (ps.kind == PassiveKind.jailer && basic) {
      final controlled = t.slowTimer > 0 ||
          t.rootTimer > 0 ||
          t.stunTimer > 0 ||
          t.freezeTimer > 0 ||
          t.knockTimer > 0 ||
          t.chillStacks > 0;
      if (controlled) return amt * (1 + ps.a);
    }
    return amt;
  }

  /// After damage: Vhar's blood life steal, Refus de mourir.
  void _heroAfterDamage(Player? src, Player t, double amt, bool passive) {
    if (src != null && src != t && !passive && src.team != t.team && amt > 0) {
      final steal = HeroMech.bloodSteal(src);
      if (steal > 0 && src.active) _heal(src, amt * steal);
    }
    if (t.undyingTimer > 0 && !t.downed && t.hp < 1) t.hp = 1;
  }

  /// Hakon: +3 trophies per elimination. Zekka: health and her dashes back.
  void _heroKill(Player killer, Player victim) {
    _addTrophies(killer, 3);
    final ps = killer.hero.passive;
    if (ps.kind == PassiveKind.predator && killer.active) {
      _heal(killer, killer.maxHp * ps.b * (killer.has(Items.sigZekka) ? 2 : 1));
      killer.cooldowns[1] = 0;
      killer.cooldowns[5] = 0;
    }
  }

  /// Hakon: trophies from monsters (+1 small, +2 alpha / golem, +6 epic).
  /// Zekka: health and part of her dash cooldowns per jungle monster.
  void _heroMonsterKill(Player killer, MonsterDef def) {
    _addTrophies(killer, def.epic ? 6 : (def.lootTier > 0 ? 2 : 1));
    final ps = killer.hero.passive;
    if (ps.kind == PassiveKind.predator && killer.active && def.role == MonsterRole.jungle) {
      _heal(killer, killer.maxHp * ps.a * (killer.has(Items.sigZekka) ? 2 : 1));
      killer.cooldowns[1] *= 1 - ps.c;
      killer.cooldowns[5] *= 1 - ps.c;
    }
  }

  void _addTrophies(Player p, int n) {
    if (!HeroMech.hasTrophies(p) || !p.alive) return;
    final cap = p.hero.passive.c.round();
    if (p.runes >= cap) return;
    final before = p.maxHp;
    p.runes = math.min(cap, p.runes + n);
    p.hp += p.maxHp - before;
  }
}
