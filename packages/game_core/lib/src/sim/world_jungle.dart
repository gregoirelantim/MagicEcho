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
  double get _monsterScale => moba
      // 5v5 (Wild Rift): monsters follow the average hero level.
      ? math.min(2.4, 1 + 0.1 * (_averageLevel - 1))
      : math.min(2.2, 1 + GameConfig.monsterScalePerMinute * math.max(0, time) / 60);

  double get _averageLevel {
    if (players.isEmpty) return 1;
    var s = 0;
    for (final p in players) {
      s += p.level;
    }
    return s / players.length;
  }

  /// 5v5: the jungler (Smite) takes half damage from camps.
  double _campDamageTo(Player t, Monster? m) =>
      moba && t.position == MobaPosition.jungle.index && m != null && !m.def.epic ? 0.5 : 1.0;

  /// (hp/damage multiplier, reward multiplier, respawn seconds) of a camp:
  /// by jungle ring, richer and tougher toward the centre.
  (double, double, double) campTier(int i) {
    final c = map.camps[i];
    if (moba) return (1.0, 1.0, MobaConfig.campRespawn(c.type));
    if (c.home) return (1.0, 1.0, 45);
    final ring = Monsters.ringOf(dist(c.x, c.y, map.centerX, map.centerY), baseRing);
    return (Monsters.ringStats[ring], Monsters.ringRewards[ring], Monsters.ringRespawn[ring]);
  }

  /// Drake rewards and stats grow with its tier (1..3).
  double _drakeReward(int tier) => 1 + 0.3 * (tier - 1);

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
      if (isDrakeLair(i) && !_drakeWarned && epicTimers[i] <= 30) {
        _drakeWarned = true;
        final l = map.lairs[i];
        events.add(GameEvent(EventType.drakeSoon, x: l.x, y: l.y, value: drakeSpawns + 1.0, extra: i));
      }
      if (epicTimers[i] <= 0) moba ? this._mobaSpawnEpic(i) : _spawnEpic(i);
    }
    for (final m in List.of(monsters)) {
      if (m.team >= 0) continue; // 5v5 minions and structures: world_moba
      _monsterThink(m);
    }
    for (var i = _bolts.length - 1; i >= 0; i--) {
      final b = _bolts[i];
      b.time -= World.dt;
      if (b.time > 0) continue;
      _bolts.removeAt(i);
      final t = _byId[b.target];
      if (t != null && t.active) _damage(null, t, b.damage * _campDamageTo(t, this._monById(b.monster)), -3);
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
    if (isDrakeLair(lair)) {
      // Fixed schedule (4:00, 7:30, 10:30): each drake is stronger; one
      // still alive evolves in place.
      final tier = ++drakeSpawns;
      _drakeWarned = false;
      final times = GameConfig.drakeTimes;
      epicTimers[lair] = drakeSpawns < times.length ? (times[drakeSpawns] * mode.pace - time) : -1;
      final hpMul = GameConfig.drakeHpMul[tier - 1], dmgMul = GameConfig.drakeDamageMul[tier - 1];
      final base = _monsterScale * teamScale;
      final cur = monsters.where((m) => m.camp == -1 - lair).firstOrNull;
      final m = cur ??
          Monster(id: nextId(), def: def, camp: -1 - lair, homeX: l.x, homeY: l.y, scale: 1);
      final frac = cur == null ? 1.0 : (m.hp / math.max(1, m.maxHp));
      m
        ..tier = tier
        ..maxHp = def.hp * base * hpMul
        ..damage = def.damage * base * dmgMul;
      m.hp = m.maxHp * frac;
      if (cur == null) monsters.add(m);
      events.add(GameEvent(EventType.epicSpawn, x: l.x, y: l.y, extra: l.type, value: tier.toDouble(), y2: cur != null ? 1 : 0));
      return;
    }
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
        m.recover =
            def.attack == MonsterAttack.melee ? GameConfig.monsterRecoverMelee : GameConfig.monsterRecoverRanged;
        if (def.attack == MonsterAttack.melee) {
          if (d <= def.range + t.radius + 35) {
            if (_isDrake(m)) _drakeJoin(t);
            _damage(null, t, m.damage * _campDamageTo(t, m), -3);
          }
        } else {
          // The drake attacks from range and its bolts always land: shot at
          // = hit by it (counted now, while this fight is on).
          if (_isDrake(m)) _drakeJoin(t);
          final travel = d / 650;
          _bolts.add(_Bolt(m.id, t.id, m.damage, travel));
          events.add(GameEvent(EventType.monsterBolt,
              a: m.id & 0x7FFF, b: t.id, x: m.x, y: m.y, x2: t.x, y2: t.y, value: travel, extra: def.index));
        }
      }
      return;
    }
    if (m.attackTimer > 0) m.attackTimer -= dt;
    if (m.recover > 0) {
      // planted after its strike, still facing where it hit
      m.recover -= dt;
      return;
    }
    final want = math.atan2(t.y - m.y, t.x - m.x);
    _monsterTurn(m, want);
    final facing = wrapAngle(want - m.aim).abs() <= GameConfig.monsterFaceToStrike;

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
      if (m.attackTimer <= 0 && facing) {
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
    collider.team = -1; // monsters stay out of every base
    final (nx, ny) = collider.resolve(m.x + dx / l * step, m.y + dy / l * step, m.radius * 0.8);
    collider.team = -2;
    m.x = nx;
    m.y = ny;
    _monsterTurn(m, math.atan2(dy, dx));
  }

  /// Turns [m] towards [want] at the capped monster turn rate.
  void _monsterTurn(Monster m, double want) {
    final da = wrapAngle(want - m.aim);
    final maxStep = GameConfig.monsterTurnRate * World.dt;
    m.aim = wrapAngle(m.aim + (da.abs() <= maxStep ? da : da.sign * maxStep));
  }

  void _resetMonster(Monster m) {
    m.target = -1;
    m.windup = 0;
    m.recover = 0;
    m.specialWindup = 0;
    m.returning = true;
    // A drake going home (full heal) ends its fight: the next one starts
    // afresh (no bonus for who left, no ban for who fell).
    if (_isDrake(m)) {
      drakeFighters.clear();
      drakeFallen.clear();
    }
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
      if (_isDrake(m)) _drakeJoin(t);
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

  /// Can [src]'s spells (not basics) hurt [m]? Not own minions/structures,
  /// and spells do not damage structures (Wild Rift).
  bool _spellHits(Player src, Monster m) => m.team < 0 || (m.team != src.team && !m.def.isStructure);

  void _monstersCircle(Player src, double x, double y, double r, double dmg, SpellDef spell) {
    if (monsters.isEmpty) return;
    for (final m in List.of(monsters)) {
      if (!_spellHits(src, m)) continue;
      if (dist2(x, y, m.x, m.y) <= sqr(r + m.radius)) _hitMonster(src, m, dmg, spell);
    }
  }

  void _monstersCone(Player src, double angle, double aperture, double range, double dmg,
      SpellDef spell, {bool basic = false}) {
    if (monsters.isEmpty) return;
    for (final m in List.of(monsters)) {
      if (m.team >= 0 && (m.team == src.team || (m.def.isStructure && !basic))) continue;
      if (inCone(src.x, src.y, angle, aperture, range, m.x, m.y, m.radius)) {
        _hitMonster(src, m, dmg, spell, basic: basic);
      }
    }
  }

  /// A single-target basic swing with no locked target: the closest monster
  /// in reach.
  void _monsterClosestInCone(Player src, double angle, double aperture, double range, double dmg, SpellDef spell) {
    Monster? one;
    var bd = double.infinity;
    for (final m in monsters) {
      if (m.team >= 0 && m.team == src.team) continue;
      if (!inCone(src.x, src.y, angle, aperture, range, m.x, m.y, m.radius)) continue;
      final d = dist2(src.x, src.y, m.x, m.y);
      if (d < bd) {
        bd = d;
        one = m;
      }
    }
    if (one != null) _hitMonster(src, one, dmg, spell, basic: true);
  }

  bool _isDrake(Monster m) => m.camp < 0 && isDrakeLair(-1 - m.camp);

  /// [p] takes part in the drake fight (unless it already died in it).
  void _drakeJoin(Player p) {
    if (!drakeFallen.contains(p.id)) drakeFighters.add(p.id);
  }

  void _hitMonster(Player src, Monster m, double amount, SpellDef spell, {bool basic = false}) {
    if (m.hp <= 0 || m.returning || !src.alive) return;
    if (m.team >= 0) {
      this._heroHitsMobaUnit(src, m, amount, spell, basic: basic);
      return;
    }
    if (_isDrake(m)) _drakeJoin(src);
    // Monsters keep the gentler level curve (jungle pacing is tuned on it).
    final dm = src.damageMul;
    final levelFix =
        moba ? 1.0 : (dm - (src.rules.damagePerLevel - src.rules.monsterDamagePerLevel) * (src.level - 1)) / dm;
    var amt = amount *
        levelFix *
        GameConfig.damageScale *
        (1 + src.augValue(Items.augHunter) + src.augValue(Items.relicHunter) + src.items.monsterDamage);
    if (basic && rng.nextDouble() < src.critChance) {
      amt *= 1 + GameConfig.critBonus + src.items.critDamage;
      events.add(GameEvent(EventType.crit, a: m.id & 0x7FFF, b: src.id, x: m.x, y: m.y, value: amt, extra: 4));
    }
    // Umbra: from behind (where the monster faces) = backstab +30 %, as on
    // heroes.
    if (basic && src.hero.passive.kind == PassiveKind.execute) {
      final toSrc = math.atan2(src.y - m.y, src.x - m.x);
      if (wrapAngle(toSrc - m.aim).abs() > 1.9) {
        amt *= 1.3;
        events.add(GameEvent(EventType.crit, a: m.id & 0x7FFF, b: src.id, x: m.x, y: m.y, value: amt, extra: 4));
      }
    }
    if (basic) amt += src.maxHp * src.items.hpOnHit * GameConfig.damageScale;
    if (basic && src.items.thirdHit > 0 && ++src.basicCount % 3 == 0) amt *= 1 + src.items.thirdHit;
    if (basic && src.items.pctOnHit > 0) amt += math.min(40.0, m.maxHp * src.items.pctOnHit) * GameConfig.damageScale;
    if (!basic && src.items.spellPctHp > 0 && src.tormentCd <= 0) {
      amt += math.min(40.0, m.maxHp * src.items.spellPctHp) * GameConfig.damageScale;
      src.tormentCd = 1;
    }
    if (basic && src.items.spellblade > 0 && src.spellbladeTimer > 0) {
      amt *= 1 + src.items.spellblade;
      src.spellbladeTimer = 0;
    }
    if (basic && _empowerNow >= 0) amt *= 1 + Spells.byIndex(_empowerNow).empowerBasic;
    amt *= src.hero.monsterDamage;
    if (basic && moba && src.hasSmite) amt += this._smiteBurn(src);
    m.hp -= amt;
    m.lastHitBy = src.id;
    m.lastHitTime = time;
    m.hitFlash = 1;
    src.combatTimer = GameConfig.outOfCombatDelay;
    if (spell.index != src.hero.ultimate.index) src.ult = math.min(100, src.ult + amt * GameConfig.ultPerDamageDealt * 0.4);
    final steal = (basic ? src.lifesteal : 0) + src.omnivamp + HeroMech.bloodSteal(src);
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
    final tier = def.epic ? _drakeReward(math.max(1, m.tier)) : campTier(m.camp).$2;
    final reward = 1 + killer.items.monsterReward;
    if (moba) {
      // Camps: the killer only; laners get 50 % rising to 80 % at 12:00.
      final laner = killer.position != MobaPosition.jungle.index;
      final k = def.epic ? 1.0 : (laner ? 0.5 + 0.3 * (time / 720).clamp(0.0, 1.0) : 1.35);
      if (!def.epic) killer.cs++;
      _grantXp(killer, def.xp * (0.85 + 0.15 * _monsterScale) * reward * k, share: def.epic);
    } else {
      _grantXp(killer, def.xp * (0.85 + 0.15 * _monsterScale) * tier * reward, share: true);
    }
    // Gold: the killer; an epic also pays the nearby team.
    final gold = (def.gold * tier * reward).roundToDouble();
    _grantGold(killer, gold, share: def.epic && !moba ? GameConfig.assistGoldShare : 0);
    events.add(GameEvent(EventType.goldGain, a: killer.id, x: m.x, y: m.y, value: gold, extra: def.epic ? 2 : 0));
    this._heroMonsterKill(killer, def);
    if (killer.items.trophyStacks > 0) {
      killer.trophyPower = math.min(killer.items.trophyStacks, killer.trophyPower + 0.01);
    }

    // No consumables: gold is the reward.
    final drops = <int>[];
    final base = rng.angle();
    for (var k = 0; k < drops.length; k++) {
      final a = base + k * tau / math.max(1, drops.length);
      final (x, y) = map.pushOut(m.x + math.cos(a) * 60, m.y + math.sin(a) * 60, 16);
      loot.add(LootDrop(nextId(), LootDrop.item, drops[k], x, y));
    }

    if (def.epic && moba) {
      this._mobaEpicKilled(m, killer);
    } else if (def.epic) {
      final lair = -1 - m.camp;
      final type = map.lairs[lair].type;
      if (isDrakeLair(lair)) {
        // Bonus of this tier, for good, to every hero who fought this drake
        // and did not die in the fight (any team).
        final t = math.max(1, m.tier);
        _drakeJoin(killer);
        for (final p in players) {
          if (!p.alive || !drakeFighters.contains(p.id)) continue;
          p.drakeTier |= 1 << (t - 1);
          p.epicBuff[1] = 1e6;
        }
        drakeFighters.clear();
        drakeFallen.clear();
        drakeKills.add(killer.team);
        events.add(GameEvent(EventType.epicKilled,
            b: killer.id, x: m.x, y: m.y, extra: type, value: killer.team.toDouble(), x2: t.toDouble()));
        return;
      }
      epicTimers[lair] = GameConfig.epicRespawn;
      for (final p in players) {
        if (p.team == killer.team && p.alive) p.epicBuff[type] = GameConfig.epicBuffDuration;
      }
      events.add(GameEvent(EventType.epicKilled,
          b: killer.id, x: m.x, y: m.y, extra: type, value: killer.team.toDouble()));
    } else if (!monsters.any((o) => o.camp == m.camp)) {
      campTimers[m.camp] = campTier(m.camp).$3;
      if (moba) this._jungleCampCleared(killer);
    }
  }

  // ================================================================ progression

  void _grantXp(Player p, double amount, {bool share = false}) {
    if (!p.alive) return;
    if (!share) {
      p.xp += amount * (1 + 0.15 * p.aug(Items.augHunter));
      return;
    }
    // shared with every teammate still in the match, anywhere on the map
    // (5v5: with the allies around, as on Wild Rift)
    final team = [
      for (final o in players)
        if (o == p ||
            (o.team == p.team &&
                o.active &&
                (!moba || dist2(o.x, o.y, p.x, p.y) < sqr(GameConfig.assistRange))))
          o
    ];
    final k = moba
        ? MobaConfig.xpShare(team.length) / team.length
        : GameConfig.teamXpShare[math.min(team.length, GameConfig.teamXpShare.length - 1)];
    for (final o in team) {
      o.xp += amount * k * (1 + 0.15 * o.aug(Items.augHunter));
    }
  }

  void _updateProgression() {
    for (final p in players) {
      if (!p.alive) continue;
      for (var i = 0; i < p.epicBuff.length; i++) {
        if (p.epicBuff[i] > 0) p.epicBuff[i] = math.max(0, p.epicBuff[i] - World.dt);
      }
      if (!p.active) continue;
      if (moba) {
        // Wild Rift: passive gold from 0:20, no passive experience.
        if (time >= MobaConfig.passiveGoldStart) p.gold += MobaConfig.passiveGold * World.dt;
      } else {
        p.xp += GameConfig.passiveXpPerSecond * World.dt;
        if (started) p.gold += GameConfig.passiveGoldPerSecond * World.dt;
      }
      final lvl = p.rules.levelFor(p.xp);
      while (p.level < lvl) {
        final before = p.maxHp;
        p.level++;
        p.hp += p.maxHp - before;
        events.add(GameEvent(EventType.levelUp, a: p.id, x: p.x, y: p.y, value: p.level.toDouble()));
      }
      // Level 6: the hero's signature augment comes for free.
      if (p.level >= GameConfig.signatureLevel) _grantSignature(p);
    }
  }

  void _grantSignature(Player p) {
    for (var a = 0; a < p.augLevels.length; a++) {
      final def = Items.augments[a];
      if (def.hero != p.hero.index || p.augLevels[a] > 0) continue;
      p.augLevels[a] = 1;
      events.add(GameEvent(EventType.augPicked, a: p.id, x: p.x, y: p.y, extra: a, value: 1));
    }
  }
}
