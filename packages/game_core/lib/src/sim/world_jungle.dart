part of 'world.dart';

/// Ranged monster attack in flight (unavoidable, short travel).
/// Ranged monster bolt: homing (always hits its target, Wild Rift style).
class _Bolt {
  final int monster;
  final int target;
  final double damage;
  double time;
  _Bolt(this.monster, this.target, this.damage, this.time);
}

/// Jungle (camps, epic monsters), experience, levels and augment offers.
extension _Jungle on World {
  double get _monsterScale =>
      math.min(2.2, 1 + GameConfig.monsterScalePerMinute * math.max(0, time) / 60);

  /// (hp/damage multiplier, reward multiplier, respawn seconds) of a camp:
  /// richer and tougher toward the centre.
  (double, double, double) campTier(int i) {
    final c = map.camps[i];
    final f = dist(c.x, c.y, map.centerX, map.centerY) / map.width;
    if (c.home) return (1.0, 1.0, 45);
    if (f < 0.25) return (1.5, 1.9, 90);
    if (f < 0.345) return (1.25, 1.4, 75);
    return (1.0, 1.0, 60);
  }

  // ================================================================ spawning

  void _updateJungle() {
    for (var i = 0; i < campTimers.length; i++) {
      if (campTimers[i] <= 0) continue;
      campTimers[i] -= World.dt;
      if (campTimers[i] <= 0) _spawnCamp(i);
    }
    for (var i = 0; i < epicTimers.length; i++) {
      if (epicTimers[i] <= 0) continue;
      epicTimers[i] -= World.dt;
      if (epicTimers[i] <= 0) _spawnEpic(i);
    }
    for (final m in List.of(monsters)) {
      _monsterThink(m);
    }
    for (var i = _bolts.length - 1; i >= 0; i--) {
      final b = _bolts[i];
      b.time -= World.dt;
      if (b.time > 0) continue;
      _bolts.removeAt(i);
      final t = _byId[b.target];
      if (t != null && t.active) _damage(null, t, b.damage, -3);
    }
  }

  void _spawnCamp(int i) {
    final c = map.camps[i];
    final defs = c.home ? Monsters.homeCamp : Monsters.camps[c.type % Monsters.camps.length];
    for (var k = 0; k < defs.length; k++) {
      final a = k == 0 ? 0.0 : rng.angle();
      final d = k == 0 ? 0.0 : 70.0;
      final (x, y) = map.pushOut(c.x + math.cos(a) * d, c.y + math.sin(a) * d, defs[k].radius);
      monsters.add(Monster(
          id: nextId(), def: defs[k], camp: i, homeX: x, homeY: y, scale: _monsterScale * campTier(i).$1)
        ..aim = rng.angle());
    }
  }

  void _spawnEpic(int lair) {
    final l = map.lairs[lair];
    final def = Monsters.epics[l.type % Monsters.epics.length];
    // Bosses: tuned for squads; solo fights get a lighter one.
    final teamScale = switch (mode.teamSize) { 1 => 0.62, 2 => 0.78, _ => 1.0 };
    monsters.add(Monster(
        id: nextId(),
        def: def,
        camp: -1 - lair,
        homeX: l.x,
        homeY: l.y,
        scale: _monsterScale * teamScale));
    events.add(GameEvent(EventType.epicSpawn, x: l.x, y: l.y, extra: l.type));
  }

  // ================================================================ AI

  void _monsterThink(Monster m) {
    const dt = World.dt;
    final def = m.def;
    if (m.hitFlash > 0) m.hitFlash = math.max(0, m.hitFlash - dt * 5);
    final homeD = dist(m.x, m.y, m.homeX, m.homeY);

    if (m.returning) {
      _monsterMove(m, m.homeX, m.homeY, def.speed * 1.5);
      m.hp = math.min(m.maxHp, m.hp + m.maxHp * 0.3 * dt);
      if (homeD < 12) {
        m.returning = false;
        m.hp = m.maxHp;
      }
      return;
    }

    final t = m.target >= 0 ? _byId[m.target] : null;
    final leash = GameConfig.monsterLeash + (def.epic ? 260 : 0);
    final lost = t == null ||
        !t.active ||
        dist(t.x, t.y, m.homeX, m.homeY) > leash + GameConfig.monsterReach ||
        (t.stealthed && dist(t.x, t.y, m.x, m.y) > 140);
    if (lost) {
      // Before giving up, turn on whoever is still hitting it inside the leash.
      Player? next;
      var nd = double.infinity;
      for (final o in players) {
        if (!o.active || o.id == m.target) continue;
        if (time - m.lastHitTime > 2 || dist(o.x, o.y, m.homeX, m.homeY) > leash + GameConfig.monsterReach) continue;
        final od = dist(o.x, o.y, m.x, m.y);
        if (od < nd && od < 700) {
          nd = od;
          next = o;
        }
      }
      if (next != null) {
        m.target = next.id;
        return;
      }
      if (m.target >= 0) _resetMonster(m);
      return;
    }

    final d = dist(m.x, m.y, t.x, t.y);
    if (m.specialWindup > 0) {
      m.specialWindup -= dt;
      if (m.specialWindup <= 0) _resolveSpecial(m);
      return;
    }
    if (m.windup > 0) {
      m.windup -= dt;
      if (m.windup <= 0) {
        m.attackTimer = def.attackCooldown;
        if (def.attack == MonsterAttack.melee) {
          if (d <= def.range + t.radius + 35) _damage(null, t, m.damage, -3);
        } else {
          final travel = d / 650;
          _bolts.add(_Bolt(m.id, t.id, m.damage, travel));
          events.add(GameEvent(EventType.monsterBolt,
              a: m.id & 0x7FFF, b: t.id, x: m.x, y: m.y, x2: t.x, y2: t.y, value: travel, extra: def.index));
        }
      }
      return;
    }
    m.aim = math.atan2(t.y - m.y, t.x - m.x);
    if (m.attackTimer > 0) m.attackTimer -= dt;

    if (def.epic) {
      m.specialTimer -= dt;
      if (m.specialTimer <= 0 && d < def.specialRadius + 120) {
        m.specialTimer = def.specialCooldown;
        m.specialWindup = def.specialWindup;
        if (def == Monsters.colossus) {
          m.specialX = t.x;
          m.specialY = t.y;
        } else {
          m.specialX = m.x + math.cos(m.aim) * def.specialRadius;
          m.specialY = m.y + math.sin(m.aim) * def.specialRadius;
        }
        events.add(GameEvent(EventType.monsterSpecial,
            a: m.id & 0x7FFF, x: m.x, y: m.y, x2: m.specialX, y2: m.specialY,
            value: def.specialWindup, extra: def.index));
        return;
      }
    }

    if (d <= def.range + t.radius) {
      if (m.attackTimer <= 0) {
        m.windup = def.attack == MonsterAttack.melee ? 0.35 : 0.45;
        events.add(GameEvent(EventType.monsterAttack,
            a: m.id & 0x7FFF, b: t.id, x: m.x, y: m.y, extra: def.index));
      }
    } else {
      _monsterMove(m, t.x, t.y, def.speed);
    }
  }

  void _monsterMove(Monster m, double tx, double ty, double speed) {
    final dx = tx - m.x, dy = ty - m.y;
    final l = math.sqrt(dx * dx + dy * dy);
    if (l < 1) return;
    final step = math.min(l, speed * World.dt);
    final (nx, ny) = collider.resolve(m.x + dx / l * step, m.y + dy / l * step, m.radius * 0.8);
    m.x = nx;
    m.y = ny;
    m.aim = math.atan2(dy, dx);
  }

  void _resetMonster(Monster m) {
    m.target = -1;
    m.windup = 0;
    m.specialWindup = 0;
    m.returning = true;
  }

  void _resolveSpecial(Monster m) {
    final def = m.def;
    final colossus = def == Monsters.colossus;
    events.add(GameEvent(EventType.explosion,
        x: colossus ? m.specialX : m.x,
        y: colossus ? m.specialY : m.y,
        value: colossus ? def.specialRadius : def.specialRadius * 0.5,
        extra: colossus ? Spells.earthquake.index : Spells.meteorRain.index));
    final ang = math.atan2(m.specialY - m.y, m.specialX - m.x);
    for (final t in players) {
      if (!t.active) continue;
      final hit = colossus
          ? dist2(t.x, t.y, m.specialX, m.specialY) <= sqr(def.specialRadius + t.radius)
          : inCone(m.x, m.y, ang, 75 * math.pi / 180, def.specialRadius, t.x, t.y, t.radius);
      if (!hit) continue;
      _damage(null, t, def.specialDamage * (m.damage / def.damage), -3);
      if (colossus) {
        t.stunTimer = math.max(t.stunTimer, 0.6);
      } else {
        if (t.slowTimer <= 0 || 0.35 >= t.slowAmount) t.slowAmount = 0.35;
        t.slowTimer = math.max(t.slowTimer, 1.5);
      }
    }
  }

  // ================================================================ damage

  void _monstersCircle(Player src, double x, double y, double r, double dmg, SpellDef spell) {
    if (monsters.isEmpty) return;
    for (final m in List.of(monsters)) {
      if (dist2(x, y, m.x, m.y) <= sqr(r + m.radius)) _hitMonster(src, m, dmg, spell);
    }
  }

  void _monstersCone(Player src, double angle, double aperture, double range, double dmg,
      SpellDef spell, {bool basic = false}) {
    if (monsters.isEmpty) return;
    for (final m in List.of(monsters)) {
      if (inCone(src.x, src.y, angle, aperture, range, m.x, m.y, m.radius)) {
        _hitMonster(src, m, dmg, spell, basic: basic);
      }
    }
  }

  void _hitMonster(Player src, Monster m, double amount, SpellDef spell, {bool basic = false}) {
    if (m.hp <= 0 || m.returning || !src.alive) return;
    var amt = amount * GameConfig.damageScale * (1 + src.augValue(Items.augHunter) + src.augValue(Items.relicHunter));
    if (basic && rng.nextDouble() < src.critChance) amt *= 1 + GameConfig.critBonus;
    if (basic && _empowerNow >= 0) amt *= 1 + Spells.byIndex(_empowerNow).empowerBasic;
    m.hp -= amt;
    m.lastHitBy = src.id;
    m.lastHitTime = time;
    m.hitFlash = 1;
    src.combatTimer = GameConfig.outOfCombatDelay;
    src.ult = math.min(100, src.ult + amt * GameConfig.ultPerDamageDealt * 0.4);
    final steal = src.augValue(Items.augVamp) + HeroMech.bloodSteal(src);
    if (steal > 0 && src.active) src.hp = math.min(src.maxHp, src.hp + amt * steal);
    events.add(GameEvent(EventType.monsterHit,
        a: m.id & 0x7FFF, b: src.id, x: m.x, y: m.y, value: amt, extra: spell.index));
    // The whole camp answers.
    if (m.target != src.id) {
      for (final o in monsters) {
        if (o.camp == m.camp && (o.target < 0 || o == m)) o.target = src.id;
      }
    }
    if (m.hp <= 0) _killMonster(m, src);
  }

  void _killMonster(Monster m, Player killer) {
    monsters.remove(m);
    final def = m.def;
    events.add(GameEvent(EventType.monsterKilled,
        a: m.id & 0x7FFF, b: killer.id, x: m.x, y: m.y, extra: def.index));
    _grantXp(killer, def.xp * (0.85 + 0.15 * _monsterScale) * (def.epic ? 1 : campTier(m.camp).$2), share: true);
    _dropOrbs(m.x, m.y, def.orbs, 35);
    this._heroMonsterKill(killer, def);

    final drops = <int>[];
    if (def.lootTier == 0) {
      if (rng.chance(0.35)) drops.add(rng.weighted(Items.groundWeights));
    } else if (def.lootTier == 1) {
      drops.add(rng.weighted(Items.chestWeights));
    } else {
      drops
        ..add(rng.weighted(Items.chestWeights))
        ..add(rng.weighted(Items.chestWeights))
        ..add(Items.indexOf(rng.chance(0.5) ? Items.aegis : Items.grimoire3));
    }
    final base = rng.angle();
    for (var k = 0; k < drops.length; k++) {
      final a = base + k * tau / math.max(1, drops.length);
      final (x, y) = map.pushOut(m.x + math.cos(a) * 60, m.y + math.sin(a) * 60, 16);
      loot.add(LootDrop(nextId(), LootDrop.item, drops[k], x, y));
    }

    if (def.epic) {
      final lair = -1 - m.camp;
      final type = map.lairs[lair].type;
      epicTimers[lair] = GameConfig.epicRespawn;
      for (final p in players) {
        if (p.team == killer.team && p.alive) p.epicBuff[type] = GameConfig.epicBuffDuration;
      }
      events.add(GameEvent(EventType.epicKilled,
          b: killer.id, x: m.x, y: m.y, extra: type, value: killer.team.toDouble()));
    } else if (!monsters.any((o) => o.camp == m.camp)) {
      campTimers[m.camp] = campTier(m.camp).$3;
    }
  }

  void _dropOrbs(double x, double y, int count, double spread) {
    var left = count;
    var k = 0;
    while (left > 0) {
      final n = math.min(3, left);
      left -= n;
      final a = rng.angle();
      final d = k == 0 ? 0.0 : spread + rng.range(0, spread);
      final (px, py) = map.pushOut(x + math.cos(a) * d, y + math.sin(a) * d, 12);
      loot.add(LootDrop(nextId(), LootDrop.orb, n, px, py));
      k++;
    }
  }

  // ================================================================ progression

  void _grantXp(Player p, double amount, {bool share = false}) {
    if (!p.alive) return;
    p.xp += amount * (1 + 0.15 * p.aug(Items.augHunter));
    if (!share) return;
    for (final o in players) {
      if (o == p || o.team != p.team || !o.active) continue;
      if (dist2(o.x, o.y, p.x, p.y) <= sqr(GameConfig.xpShareRange)) {
        o.xp += amount * 0.5 * (1 + 0.15 * o.aug(Items.augHunter));
      }
    }
  }

  void _updateProgression() {
    for (final p in players) {
      if (!p.alive) continue;
      for (var i = 0; i < p.epicBuff.length; i++) {
        if (p.epicBuff[i] > 0) p.epicBuff[i] = math.max(0, p.epicBuff[i] - World.dt);
      }
      if (!p.active) continue;
      p.xp += GameConfig.passiveXpPerSecond * World.dt;
      final lvl = Levels.levelFor(p.xp);
      while (p.level < lvl) {
        final before = p.maxHp;
        p.level++;
        p.hp += p.maxHp - before;
        p.orbs += GameConfig.orbsOnLevelUp;
        events.add(GameEvent(EventType.levelUp, a: p.id, x: p.x, y: p.y, value: p.level.toDouble()));
      }
      if (p.augChoices.isEmpty && !p.relicOffered && p.level >= 5 && !p.downed) {
        _offerRelics(p);
      } else if (p.augChoices.isEmpty && p.orbs >= p.orbsNeeded) {
        _offerAugments(p);
      }
    }
  }

  void _offerAugments(Player p) {
    final pool = <int>[];
    var signature = -1;
    for (var a = 0; a < p.augLevels.length; a++) {
      final def = Items.augments[a];
      if (def.relic || p.augLevels[a] >= def.maxLevel) continue;
      if (def.hero >= 0) {
        if (def.hero == p.hero.index) signature = a;
        continue;
      }
      // Umbra's strikes never roll crits (backstab / stealth instead).
      if (def.id == Items.augCrit.id && p.hero.passive.kind == PassiveKind.execute) continue;
      pool.add(a);
    }
    if (pool.isEmpty && signature < 0) return;
    p.orbs -= p.orbsNeeded;
    p.augPicks++;
    // The hero's signature augment is one of the three cards until taken
    // (from the second offer on, so the first pick stays a stat choice).
    if (signature >= 0 && p.augPicks >= 2) p.augChoices.add(signature);
    while (p.augChoices.length < 3 && pool.isNotEmpty) {
      p.augChoices.add(pool.removeAt(rng.nextInt(pool.length)));
    }
    events.add(GameEvent(EventType.augOffer, a: p.id, x: p.x, y: p.y));
  }

  /// Relic choice (1 of 3), once, from level 5.
  void _offerRelics(Player p) {
    p.relicOffered = true;
    for (var a = 0; a < Items.augments.length; a++) {
      if (Items.augments[a].relic) p.augChoices.add(a);
    }
    events.add(GameEvent(EventType.augOffer, a: p.id, x: p.x, y: p.y));
  }
}
