part of 'world.dart';

/// 5v5 objectives (Wild Rift's timeline with our own creatures):
/// - drake pit: three elemental drakes from 6:00 (each element once, random
///   order, 4:30 apart); a team slaying all three earns the soul of the
///   first; then the elder drake (also from 18:30), every 6:00.
/// - colossus pit: the ruin ram at 6:00 (once; slain, it marches for the
///   team and charges enemy turrets), the colossus from 11:00, every 3:30.
class _MobaEpics {
  final List<MonsterDef> drakeOrder = [];
  final List<int> drakeKillers = [];
  bool ramDone = false;
  bool colossusOnce = false;
}

extension _MobaEpic on World {
  static const double _drakeRespawn = 270;
  static const double _elderRespawn = 360;
  static const double _elderTime = 1110;
  static const double _ramGone = 645;
  static const double _colossusRespawn = 210;
  static const double _elderBuff = 150;
  static const double _elderBurn = 720; // true damage over 3 s
  static const double _auraRange = 480;

  void _mobaEpicInit() {
    final order = List.of(Monsters.drakeElements);
    for (var i = order.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final t = order[i];
      order[i] = order[j];
      order[j] = t;
    }
    _epics.drakeOrder.addAll(order);
    for (var i = 0; i < epicTimers.length; i++) {
      // Both pits open at 6:00 (drake / ram).
      epicTimers[i] = MobaConfig.drakeFirstSpawn;
    }
  }

  MonsterDef get _nextDrake =>
      _epics.drakeKillers.length >= 3 || time >= _elderTime
          ? Monsters.elderDrake
          : _epics.drakeOrder[_epics.drakeKillers.length % 3];

  void _mobaSpawnEpic(int lair) {
    final l = map.lairs[lair];
    MonsterDef def;
    if (isDrakeLair(lair)) {
      def = _nextDrake;
      drakeSpawns++;
      _drakeWarned = false;
    } else if (!_epics.ramDone) {
      def = Monsters.ruinRam;
      _epics.ramDone = true;
      epicTimers[lair] = MobaConfig.colossusFirstSpawn - time;
    } else {
      // The ram leaves the pit to the colossus.
      monsters.removeWhere((m) => m.camp == -1 - lair);
      def = Monsters.riftColossus;
    }
    monsters.add(Monster(id: nextId(), def: def, camp: -1 - lair, homeX: l.x, homeY: l.y, scale: _monsterScale)
      ..aim = math.atan2(map.centerY - l.y, map.centerX - l.x));
    events.add(GameEvent(EventType.epicSpawn, x: l.x, y: l.y, extra: l.type, value: def.index.toDouble(), y2: 2));
  }

  /// The ram, still in its pit at 10:45, goes away.
  void _mobaEpicTick() {
    if (time >= _ramGone && time < _ramGone + World.dt * 1.5) {
      monsters.removeWhere((m) => m.def == Monsters.ruinRam);
    }
    for (final p in players) {
      // The jungler carries Smite in the echo slot: 1 charge, +1 every 45 s
      // (2 max), 10 s between casts.
      if (p.position == MobaPosition.jungle.index && !p.hasSmite) {
        p
          ..echoSpell = Spells.smite.index
          ..smiteCharges = 1;
      }
      // The others carry the summoner spell picked in the champion select
      // (by position when none).
      if (p.echoSpell < 0 && p.position != MobaPosition.jungle.index) {
        if (p.summoner < 0 || p.summoner == Spells.smite.index) p.summoner = MobaConfig.defaultSummoner(p.position).index;
        p.echoSpell = p.summoner;
      }
      if (p.flashCd > 0) p.flashCd = math.max(0, p.flashCd - World.dt);
      if (p.sumCd > 0) p.sumCd = math.max(0, p.sumCd - World.dt);
      if (p.woundTimer > 0) p.woundTimer -= World.dt;
      if (p.sumShieldTimer > 0) {
        p.sumShieldTimer -= World.dt;
        if (p.sumShieldTimer <= 0) {
          p
            ..shield = math.max(0, p.shield - math.min(p.shield, p.sumShield))
            ..sumShield = 0;
        }
      }
      if (p.hasSmite) {
        if (p.smiteCd > 0) p.smiteCd -= World.dt;
        if (p.smiteCharges < 2) {
          p.smiteRecharge += World.dt;
          if (p.smiteRecharge >= 45) {
            p
              ..smiteRecharge = 0
              ..smiteCharges += 1;
          }
        } else {
          p.smiteRecharge = 0;
        }
      }
      if (!p.alive) continue;
      if (p.soulCd > 0) p.soulCd -= World.dt;
      // Ignite: true damage over 5 s.
      if (p.igniteTimer > 0) {
        final dt = math.min(p.igniteTimer, World.dt);
        p.igniteTimer -= dt;
        final src = _byId[p.igniteSrc];
        if (p.active) _damage(src, p, p.igniteDps * dt / (src != null ? GameConfig.heroDamageScale : 1), -11, passive: true);
      }
      // Abyss drakes: 2.8 % of missing HP every 5 s.
      final tide = p.drakeStacks(2);
      if (tide > 0 && p.active && p.hp < p.maxHp) p.hp += (p.maxHp - p.hp) * 0.0056 * tide * World.dt;
      // Abyss soul: the heal after a hit, over 4 s.
      if (p.soulHeal > 0 && p.active) {
        final h = math.min(p.soulHeal, 100 * World.dt * MobaConfig.k);
        p.soulHeal -= h;
        p.hp = math.min(p.maxHp, p.hp + h);
      }
      // Stone soul: a shield after 5 s out of combat.
      if (p.drakeSoul == 2 && p.active && p.combatTimer <= 0) p.shield = math.max(p.shield, 350 * MobaConfig.k);
      // Elder burn.
      if (p.elderBurn > 0 && p.active) {
        final dt = math.min(p.elderBurn, World.dt);
        p.elderBurn -= dt;
        _damage(_byId[p.elderBurnSrc], p, _elderBurn / 3 * dt / GameConfig.heroDamageScale, -9, passive: true);
      }
    }
  }

  /// A hero of [src] damaged the enemy hero [t] (5v5 drake effects).
  void _mobaOnHeroHit(Player src, Player t) {
    if (src.team == t.team) return;
    if (src.epicBuff[1] > 0 && t.elderBurn <= 0) {
      t
        ..elderBurn = 3
        ..elderBurnSrc = src.id;
    }
    if (src.soulCd > 0) return;
    switch (src.drakeSoul) {
      case 1:
        // Ember soul: a blast around the target.
        src.soulCd = 5;
        final dmg = (180 + 8.0 * src.level) * MobaConfig.k;
        for (final o in players) {
          if (o.team != src.team && o.active && dist2(o.x, o.y, t.x, t.y) < sqr(150)) {
            _damage(src, o, dmg, -4, passive: true);
          }
        }
      case 3:
        // Abyss soul: heals over 4 s.
        src
          ..soulCd = 6
          ..soulHeal = (250 + 0.1 * src.maxHp / MobaConfig.k) * MobaConfig.k;
    }
  }

  void _mobaEpicKilled(Monster m, Player killer) {
    final lair = -1 - m.camp;
    final def = m.def;
    final team = killer.team;
    // Everyone in the team gets its share of gold.
    for (final p in players) {
      if (p.team == team && p != killer) p.gold += def.gold;
    }
    if (def == Monsters.ruinRam) {
      _summonRam(team, m.x, m.y);
    } else if (def == Monsters.riftColossus) {
      epicTimers[lair] = _colossusRespawn;
      final dur = _epics.colossusOnce ? 120.0 : 90.0;
      _epics.colossusOnce = true;
      for (final p in players) {
        if (p.team == team && p.alive) p.epicBuff[0] = dur;
      }
    } else if (def == Monsters.elderDrake) {
      epicTimers[lair] = _elderRespawn;
      for (final p in players) {
        if (p.team == team && p.alive) p.epicBuff[1] = _elderBuff;
      }
    } else {
      final element = Monsters.drakeElements.indexOf(def);
      _epics.drakeKillers.add(team);
      epicTimers[lair] = _drakeRespawn;
      for (final p in players) {
        if (p.team != team) continue;
        final n = math.min(3, p.drakeStacks(element) + 1);
        p.mobaDrakes = (p.mobaDrakes & ~(3 << (element * 2))) | (n << (element * 2));
      }
      final k = _epics.drakeKillers;
      if (k.length == 3 && k.every((t) => t == team)) {
        final soul = Monsters.drakeElements.indexOf(_epics.drakeOrder[0]) + 1;
        for (final p in players) {
          if (p.team == team) p.mobaDrakes |= soul << 6;
        }
      }
    }
    events.add(GameEvent(EventType.epicKilled,
        b: killer.id, x: m.x, y: m.y, extra: map.lairs[lair].type, value: team.toDouble(), x2: def.index.toDouble()));
  }

  // ================================================================ summoners

  /// Enemy hero in reach of [p] nearest the aimed point (Ignite, Exhaust).
  Player? _summonerTarget(Player p, SpellDef s, double tx, double ty) {
    Player? best;
    var bd = double.infinity;
    for (final e in players) {
      if (e.team == p.team || !e.active || !_teamSees(p.team, e)) continue;
      if (dist(p.x, p.y, e.x, e.y) > s.range + e.radius + 30) continue;
      final d = dist(e.x, e.y, tx, ty);
      if (d < bd) {
        bd = d;
        best = e;
      }
    }
    return best;
  }

  /// Flash and the second summoner spell. True when [c] was one.
  bool _mobaSummoner(Player p, CastInfo c) {
    final s = c.spell;
    final f = ((p.level - 1) / 14).clamp(0.0, 1.0);
    if (s == Spells.flash) {
      events.add(GameEvent(EventType.blink, a: p.id, x: c.originX, y: c.originY, x2: p.x, y2: p.y));
      return true;
    }
    if (s == Spells.ignite || s == Spells.exhaust) {
      final t = _summonerTarget(p, s, c.targetX, c.targetY);
      if (t == null) {
        p.sumCd = 0; // nobody in reach: not spent
        return true;
      }
      if (s == Spells.ignite) {
        t
          ..igniteTimer = 5
          ..igniteSrc = p.id
          ..igniteDps = (70 + 340 * f) * MobaConfig.k / 5
          ..woundTimer = 5;
      } else {
        t.exhaustTimer = 2.5;
        _applyEffect(p, t, StatusEffect.slow, 0.3, 2.5);
      }
      events.add(GameEvent(EventType.summonerHit, a: t.id, b: p.id, x: t.x, y: t.y, extra: s.index));
      return true;
    }
    if (s == Spells.healSpell) {
      final amt = (90 + 255 * f) * MobaConfig.k;
      Player? ally;
      for (final o in players) {
        if (o == p || o.team != p.team || !o.active || dist2(o.x, o.y, p.x, p.y) > sqr(s.range)) continue;
        if (ally == null || o.hp / o.maxHp < ally.hp / ally.maxHp) ally = o;
      }
      for (final o in [p, if (ally != null) ally]) {
        _heal(o, amt);
        o.sumHasteTimer = 1;
      }
      return true;
    }
    if (s == Spells.barrierSpell) {
      final v = (105 + 306 * f) * MobaConfig.k;
      p
        ..shield += v
        ..sumShield = v
        ..sumShieldTimer = 2;
      events.add(GameEvent(EventType.summonerHit, a: p.id, b: p.id, x: p.x, y: p.y, extra: s.index));
      return true;
    }
    if (s == Spells.ghost) {
      p.ghostTimer = 6;
      events.add(GameEvent(EventType.summonerHit, a: p.id, b: p.id, x: p.x, y: p.y, extra: s.index));
      return true;
    }
    return false;
  }

  // ================================================================ smite

  double _smiteDamage(Player p) => (p.smiteStacks >= 20 ? 1400.0 : (p.smiteStacks >= 8 ? 1000.0 : 600.0)) * MobaConfig.k;

  /// Smite lands on the monster or enemy minion nearest the aimed point.
  void _mobaSmite(Player p, double tx, double ty) {
    Monster? best;
    var bd = double.infinity;
    for (final m in monsters) {
      if (m.hp <= 0 || m.def.isStructure || (m.team >= 0 && (m.team == p.team || !m.def.isMinion))) continue;
      if (dist(p.x, p.y, m.x, m.y) > Spells.smite.range + m.radius + 60) continue;
      final d = dist(tx, ty, m.x, m.y) - m.radius;
      if (d < bd && d < Spells.smite.radius + 40) {
        bd = d;
        best = m;
      }
    }
    if (best == null) return;
    final dmg = _smiteDamage(p);
    events.add(GameEvent(EventType.monsterHit, a: best.id & 0x7FFF, b: p.id, x: best.x, y: best.y, value: dmg, extra: Spells.smite.index));
    if (best.team >= 0) {
      this._damageStructureOrMinion(best, dmg, p);
      return;
    }
    best
      ..hp -= dmg
      ..lastHitBy = p.id
      ..lastHitTime = time
      ..hitFlash = 1;
    if (best.target < 0) {
      for (final o in monsters) {
        if (o.camp == best.camp && o.target < 0) o.target = p.id;
      }
    }
    if (best.hp <= 0) this._killMonster(best, p);
  }

  /// Smite's passive on a jungler's basic hit on a camp: true damage, heal.
  double _smiteBurn(Player p) {
    final heal = (5 + 2.1 * (p.level - 1)) * MobaConfig.k;
    p.hp = math.min(p.maxHp, p.hp + heal);
    return (18 + 10.0 * (p.level - 1)) * MobaConfig.k;
  }

  /// A camp cleared by the jungler: Smite grows, a little gold and health.
  void _jungleCampCleared(Player p) {
    if (!p.hasSmite) return;
    p
      ..smiteStacks += 1
      ..gold += 30 * MobaConfig.goldScale
      ..hp = math.min(p.maxHp, p.hp + (100 + 11.0 * (p.level - 1)) * MobaConfig.k);
  }

  // ================================================================ the ram

  /// The slain ram marches for [team] down the lane whose next enemy
  /// structure is closest to where it fell.
  void _summonRam(int team, double x, double y) {
    var bestLane = 0, bestWp = 0;
    var bd = double.infinity;
    for (var lane = 0; lane < map.lanes.length; lane++) {
      final pts = map.lanes[lane];
      for (var i = 0; i < pts.length ~/ 2; i++) {
        final d = dist2(x, y, pts[i * 2], pts[i * 2 + 1]);
        if (d < bd) {
          bd = d;
          bestLane = lane;
          bestWp = i;
        }
      }
    }
    final pts = map.lanes[bestLane];
    final (sx, sy) = map.pushOut(pts[bestWp * 2], pts[bestWp * 2 + 1], Monsters.allyRam.radius);
    monsters.add(Monster(id: nextId(), def: Monsters.allyRam, camp: MobaConfig.minionCamp, homeX: sx, homeY: sy, scale: 1)
      ..team = team
      ..lane = bestLane
      ..waypoint = bestWp);
  }

  void _ramThink(Monster m) {
    if (m.attackTimer > 0) m.attackTimer -= World.dt;
    // The next enemy structure it may hit.
    Monster? goal;
    var bd = double.infinity;
    for (final o in monsters) {
      if (!o.def.isStructure || o.team == m.team || o.hp <= 0 || !this._structureVulnerable(o)) continue;
      final d = dist2(m.x, m.y, o.x, o.y);
      if (d < bd && (o.lane == m.lane || o.def == Monsters.nexus)) {
        bd = d;
        goal = o;
      }
    }
    if (goal != null && bd < sqr(700)) {
      final reach = m.radius + goal.radius + 20;
      if (bd > reach * reach) {
        this._monsterStep(m, goal.x, goal.y, m.def.speed);
        return;
      }
      if (m.attackTimer > 0) return;
      m.attackTimer = 2.5;
      double dmg;
      if (goal.def == Monsters.nexus) {
        dmg = goal.maxHp * 0.25;
        m.hp = 0;
      } else if (m.streak == 0) {
        dmg = (2000 + 50 * _averageLevel) * MobaConfig.k;
        m.hp -= math.max(m.hp * 0.7, m.maxHp * 0.3);
      } else {
        dmg = goal.maxHp * 0.4;
        m.hp = 0;
      }
      m.streak++;
      events.add(GameEvent(EventType.monsterHit, a: goal.id & 0x7FFF, x: goal.x, y: goal.y, value: dmg, extra: -10));
      this._damageStructureOrMinion(goal, dmg, null);
      if (m.hp <= 0) {
        monsters.remove(m);
        events.add(GameEvent(EventType.monsterKilled, a: m.id & 0x7FFF, x: m.x, y: m.y, extra: m.def.index));
      }
      return;
    }
    // Walk the lane toward the enemy.
    final (wx, wy) = this._laneTarget(m);
    if (dist(m.x, m.y, wx, wy) < 50) {
      final last = map.lanes[m.lane].length ~/ 2 - 1;
      m.waypoint = (m.waypoint + (m.team == 0 ? 1 : -1)).clamp(0, last);
    }
    final (gx, gy) = this._laneTarget(m);
    this._monsterStep(m, gx, gy, m.def.speed);
  }

  // ================================================================ colossus aura

  /// A minion near an ally under the colossus blessing is empowered.
  bool _empowered(Monster m) {
    if (!m.def.isMinion || m.team < 0) return false;
    for (final p in players) {
      if (p.team == m.team && p.active && p.epicBuff[0] > 0 && dist2(p.x, p.y, m.x, m.y) < sqr(_auraRange)) {
        return true;
      }
    }
    return false;
  }
}
