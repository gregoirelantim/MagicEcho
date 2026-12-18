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
      if (!p.alive) continue;
      if (p.soulCd > 0) p.soulCd -= World.dt;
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
