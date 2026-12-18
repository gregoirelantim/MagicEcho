part of 'world.dart';

/// A minion or turret shot in flight: homing, lands after [time] seconds on
/// a hero ([player] >= 0) or a minion / structure ([mon] >= 0).
class _MobaShot {
  final int src;
  final int team;
  final int player;
  final int mon;
  final double damage;
  final bool turret;
  double time;
  _MobaShot(this.src, this.team, this.player, this.mon, this.damage, this.turret, this.time);
}

/// 5v5 arena state.
class _MobaState {
  /// Structure entity per [TowerSpot] id (null once destroyed).
  final List<Monster?> towers = [];

  /// Destroyed structures by spot id.
  final List<bool> down = [];

  /// Inhibitor respawn countdown per spot id (0 = standing or not one).
  final List<double> inhibTimer = [];
  double waveTimer = 0;
  int waves = 0;
  final List<_MobaShot> shots = [];

  /// Last time each hero damaged an enemy hero (minions and turrets answer
  /// a call for help), and where.
  final Map<int, double> heroAggro = {};
}

extension _Moba on World {
  // ================================================================ setup

  void _mobaInit() {
    zoneEnabled = false;
    final st = _moba;
    for (final t in map.towers) {
      final m = Monster(
          id: nextId(), def: MobaConfig.towerDef(t.kind), camp: MobaConfig.structureCamp, homeX: t.x, homeY: t.y, scale: 1)
        ..team = t.team
        ..lane = t.lane
        ..tower = t.id
        ..aim = t.team == 0 ? -math.pi / 4 : math.pi * 3 / 4;
      monsters.add(m);
      st.towers.add(m);
      st.down.add(false);
      st.inhibTimer.add(0);
    }
    st.waveTimer = MobaConfig.firstWave;
    for (var i = 0; i < campTimers.length; i++) {
      final type = map.camps[i].type;
      campTimers[i] = type == MobaConfig.campCrab ? MobaConfig.crabFirstSpawn : MobaConfig.campFirstSpawn;
    }
    for (var i = 0; i < epicTimers.length; i++) {
      epicTimers[i] = map.lairs[i].type == 1 ? MobaConfig.drakeFirstSpawn : MobaConfig.colossusFirstSpawn;
    }
  }

  // ================================================================ tick

  void _updateMoba() {
    final st = _moba;
    // Waves.
    st.waveTimer -= World.dt;
    if (st.waveTimer <= 0) {
      st.waveTimer += MobaConfig.waveInterval;
      st.waves++;
      _spawnWave(st.waves);
    }
    // Inhibitors come back.
    for (var i = 0; i < st.inhibTimer.length; i++) {
      if (st.inhibTimer[i] <= 0) continue;
      st.inhibTimer[i] -= World.dt;
      if (st.inhibTimer[i] <= 0) {
        st.inhibTimer[i] = 0;
        final t = map.towers[i];
        final m = Monster(
            id: nextId(), def: Monsters.inhibitor, camp: MobaConfig.structureCamp, homeX: t.x, homeY: t.y, scale: 1)
          ..team = t.team
          ..lane = t.lane
          ..tower = t.id;
        monsters.add(m);
        st.towers[i] = m;
        st.down[i] = false;
        events.add(GameEvent(EventType.structureDown, a: t.id, x: t.x, y: t.y, extra: t.team, value: -1));
      }
    }
    for (final m in List.of(monsters)) {
      if (m.team < 0 || m.hp <= 0) continue;
      if (m.hitFlash > 0) m.hitFlash = math.max(0, m.hitFlash - World.dt * 5);
      if (m.def.isMinion) {
        _minionThink(m);
      } else if (m.def.attacks) {
        _turretThink(m);
      }
    }
    _separateMinions();
    _updateShots();
  }

  // ================================================================ waves

  void _spawnWave(int n) {
    final minute = math.max(0.0, time) / 60;
    final siege = n % MobaConfig.siegeEvery == 0;
    for (var team = 0; team < 2; team++) {
      for (var lane = 0; lane < map.lanes.length; lane++) {
        final defs = <MonsterDef>[
          if (_enemyInhibDown(team, lane)) Monsters.minionSuper,
          Monsters.minionMelee, Monsters.minionMelee, Monsters.minionMelee,
          if (siege) Monsters.minionSiege,
          Monsters.minionCaster, Monsters.minionCaster, Monsters.minionCaster,
        ];
        final pts = map.lanes[lane];
        final sx = team == 0 ? pts[0] : pts[pts.length - 2];
        final sy = team == 0 ? pts[1] : pts[pts.length - 1];
        final nx = team == 0 ? pts[2] : pts[pts.length - 4];
        final ny = team == 0 ? pts[3] : pts[pts.length - 3];
        final d = math.max(1.0, dist(sx, sy, nx, ny));
        final ux = (nx - sx) / d, uy = (ny - sy) / d;
        for (var k = 0; k < defs.length; k++) {
          // In a column behind the nexus edge, melee first.
          final back = MobaConfig.waveStartOffset - k * 46.0;
          final side = (k % 2 == 0 ? 1 : -1) * 18.0;
          final x = sx + ux * back - uy * side, y = sy + uy * back + ux * side;
          final scale = 1 + MobaConfig.minionGrowthPerMinute * minute;
          final m = Monster(id: nextId(), def: defs[k], camp: MobaConfig.minionCamp, homeX: x, homeY: y, scale: scale)
            ..team = team
            ..lane = lane
            ..waypoint = team == 0 ? 1 : pts.length ~/ 2 - 2
            ..aim = math.atan2(uy, ux);
          monsters.add(m);
        }
      }
    }
  }

  bool _enemyInhibDown(int team, int lane) {
    for (final t in map.towers) {
      if (t.team != team && t.lane == lane && t.kind == TowerKind.inhibitor && _moba.down[t.id]) return true;
    }
    return false;
  }

  // ================================================================ minions

  /// Lane waypoint the minion walks to.
  (double, double) _laneTarget(Monster m) {
    final pts = map.lanes[m.lane];
    final i = m.waypoint.clamp(0, pts.length ~/ 2 - 1);
    return (pts[i * 2], pts[i * 2 + 1]);
  }

  void _minionThink(Monster m) {
    const dt = World.dt;
    final def = m.def;
    if (m.attackTimer > 0) m.attackTimer -= dt;
    if (m.windup > 0) {
      m.windup -= dt;
      if (m.windup <= 0) _minionStrike(m);
      return;
    }
    _minionAcquire(m);
    final (tx, ty, tr) = _mobaTargetPos(m);
    if (tx != null) {
      final d = dist(m.x, m.y, tx, ty!);
      if (d <= def.range + m.radius + tr + 4) {
        m.aim = math.atan2(ty - m.y, tx - m.x);
        if (m.attackTimer <= 0) {
          m.windup = def.attack == MonsterAttack.melee ? 0.22 : 0.3;
          m.attackTimer = def.attackCooldown;
        }
        return;
      }
      _monsterStep(m, tx, ty, def.speed);
      return;
    }
    // Walk the lane.
    final (wx, wy) = _laneTarget(m);
    if (dist(m.x, m.y, wx, wy) < 50) {
      final last = map.lanes[m.lane].length ~/ 2 - 1;
      m.waypoint = (m.waypoint + (m.team == 0 ? 1 : -1)).clamp(0, last);
    }
    final (gx, gy) = _laneTarget(m);
    _monsterStep(m, gx, gy, def.speed);
  }

  void _monsterStep(Monster m, double tx, double ty, double speed) {
    final dx = tx - m.x, dy = ty - m.y;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 1) return;
    final step = math.min(d, speed * World.dt);
    m.aim = math.atan2(dy, dx);
    final (nx, ny) = map.pushOut(m.x + dx / d * step, m.y + dy / d * step, m.radius * 0.6);
    m.x = nx;
    m.y = ny;
  }

  /// Position and radius of what [m] fights (nulls: nothing).
  (double?, double?, double) _mobaTargetPos(Monster m) {
    if (m.target >= 0) {
      final p = _byId[m.target];
      if (p != null && p.active) return (p.x, p.y, p.radius);
      m.target = -1;
    }
    if (m.targetMon >= 0) {
      final o = _monById(m.targetMon);
      if (o != null && o.hp > 0) return (o.x, o.y, o.radius);
      m.targetMon = -1;
    }
    return (null, null, 0);
  }

  Monster? _monById(int id) {
    for (final o in monsters) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// Wild Rift-like minion targeting: answer a call for help (an enemy hero
  /// who hit one of our heroes nearby), else the closest enemy minion, else
  /// an enemy structure, else the closest enemy hero.
  void _minionAcquire(Monster m) {
    final aggro = MobaConfig.minionAggro;
    // Keep the current target while it stays close.
    final (cx, cy, _) = _mobaTargetPos(m);
    if (cx != null && dist(m.x, m.y, cx, cy!) <= aggro + 80) {
      if (m.target < 0) {
        final caller = _callForHelp(m.team, m.x, m.y, aggro);
        if (caller != null) {
          m
            ..target = caller.id
            ..targetMon = -1;
        }
      }
      return;
    }
    m
      ..target = -1
      ..targetMon = -1;
    final caller = _callForHelp(m.team, m.x, m.y, aggro);
    if (caller != null) {
      m.target = caller.id;
      return;
    }
    Monster? best;
    var bd = aggro * aggro;
    Monster? building;
    var bb = (aggro + 120) * (aggro + 120);
    for (final o in monsters) {
      if (o.team < 0 || o.team == m.team || o.hp <= 0) continue;
      final d2 = dist2(m.x, m.y, o.x, o.y);
      if (o.def.isMinion) {
        if (d2 < bd) {
          bd = d2;
          best = o;
        }
      } else if (d2 < bb && _structureVulnerable(o)) {
        bb = d2;
        building = o;
      }
    }
    if (best != null) {
      m.targetMon = best.id;
      return;
    }
    if (building != null) {
      m.targetMon = building.id;
      return;
    }
    Player? hero;
    var hd = aggro * aggro;
    for (final p in players) {
      if (!p.active || p.team == m.team || inOwnBase(p)) continue;
      if (p.stealthed && !_teamSees(m.team, p)) continue;
      final d2 = dist2(m.x, m.y, p.x, p.y);
      if (d2 < hd) {
        hd = d2;
        hero = p;
      }
    }
    if (hero != null) m.target = hero.id;
  }

  /// Enemy hero (of [team]) who damaged one of [team]'s heroes within
  /// [range] of (x, y) in the last 2 s.
  Player? _callForHelp(int team, double x, double y, double range) {
    Player? best;
    var bd = range * range;
    for (final p in players) {
      if (!p.active || p.team == team) continue;
      final at = _moba.heroAggro[p.id];
      if (at == null || time - at > 2) continue;
      final d2 = dist2(x, y, p.x, p.y);
      if (d2 < bd) {
        bd = d2;
        best = p;
      }
    }
    return best;
  }

  void _minionStrike(Monster m) {
    final (tx, ty, tr) = _mobaTargetPos(m);
    if (tx == null) return;
    if (m.def.attack == MonsterAttack.melee) {
      if (dist(m.x, m.y, tx, ty!) > m.def.range + m.radius + tr + 30) return;
      _mobaHit(m, m.target, m.targetMon, m.damage);
      return;
    }
    final d = dist(m.x, m.y, tx, ty!);
    final travel = d / MobaConfig.minionShotSpeed;
    _moba.shots.add(_MobaShot(m.id, m.team, m.target, m.targetMon, m.damage, false, travel));
    events.add(GameEvent(EventType.mobaShot, a: m.id & 0x7FFF, x: m.x, y: m.y, x2: tx, y2: ty, value: travel, extra: 0));
  }

  /// Keeps minions of a team from stacking on one spot.
  void _separateMinions() {
    final list = [for (final m in monsters) if (m.def.isMinion) m];
    for (var i = 0; i < list.length; i++) {
      final a = list[i];
      for (var j = i + 1; j < list.length; j++) {
        final b = list[j];
        final min = (a.radius + b.radius) * 0.9;
        final dx = b.x - a.x, dy = b.y - a.y;
        final d2 = dx * dx + dy * dy;
        if (d2 >= min * min || d2 < 1e-6) continue;
        final d = math.sqrt(d2);
        final push = (min - d) * 0.5;
        a
          ..x -= dx / d * push
          ..y -= dy / d * push;
        b
          ..x += dx / d * push
          ..y += dy / d * push;
      }
    }
  }

  // ================================================================ turrets

  /// Structures are protected until the one before them in the lane falls:
  /// outer -> inner -> inhibitor turret -> inhibitor; the nexus turrets need
  /// an inhibitor down, the nexus both nexus turrets.
  bool _structureVulnerable(Monster m) {
    if (!m.def.isStructure || m.tower < 0) return true;
    final spot = map.towers[m.tower];
    final down = _moba.down;
    bool fallen(TowerKind k, {int lane = -2}) {
      for (final t in map.towers) {
        if (t.team != spot.team || t.kind != k) continue;
        if (lane != -2 && t.lane != lane) continue;
        if (!down[t.id]) return false;
      }
      return true;
    }

    bool anyInhibDown() {
      for (final t in map.towers) {
        if (t.team == spot.team && t.kind == TowerKind.inhibitor && down[t.id]) return true;
      }
      return false;
    }

    return switch (spot.kind) {
      TowerKind.outer => true,
      TowerKind.inner => fallen(TowerKind.outer, lane: spot.lane),
      TowerKind.inhibTurret => fallen(TowerKind.inner, lane: spot.lane),
      TowerKind.inhibitor => fallen(TowerKind.inhibTurret, lane: spot.lane),
      TowerKind.nexusTurret => anyInhibDown(),
      TowerKind.nexus => fallen(TowerKind.nexusTurret),
    };
  }

  void _turretThink(Monster m) {
    const dt = World.dt;
    if (m.attackTimer > 0) m.attackTimer -= dt;
    final range = m.def.range + 6;
    // Current target still valid?
    var keep = false;
    if (m.target >= 0) {
      final p = _byId[m.target];
      keep = p != null && p.active && !inOwnBase(p) && dist(m.x, m.y, p.x, p.y) <= range + p.radius;
      if (!keep) {
        m
          ..target = -1
          ..streak = 0;
      }
    } else if (m.targetMon >= 0) {
      final o = _monById(m.targetMon);
      keep = o != null && o.hp > 0 && dist(m.x, m.y, o.x, o.y) <= range + o.radius;
      if (!keep) m.targetMon = -1;
    }
    // A hero hitting one of our heroes under the turret takes the aggro.
    final caller = _callForHelp(m.team, m.x, m.y, range);
    if (caller != null && caller.id != m.target) {
      m
        ..target = caller.id
        ..targetMon = -1
        ..streak = 0;
      keep = true;
    }
    if (!keep) {
      Monster? best;
      var bd = double.infinity;
      for (final o in monsters) {
        if (!o.def.isMinion || o.team == m.team || o.hp <= 0) continue;
        final d = dist(m.x, m.y, o.x, o.y);
        if (d <= range + o.radius && d < bd) {
          bd = d;
          best = o;
        }
      }
      if (best != null) {
        m.targetMon = best.id;
      } else {
        Player? hero;
        var hd = double.infinity;
        for (final p in players) {
          if (!p.active || p.team == m.team || inOwnBase(p)) continue;
          if (p.stealthed && !_teamSees(m.team, p)) continue;
          final d = dist(m.x, m.y, p.x, p.y);
          if (d <= range + p.radius && d < hd) {
            hd = d;
            hero = p;
          }
        }
        if (hero != null) {
          m
            ..target = hero.id
            ..streak = 0;
        }
      }
    }
    if (m.attackTimer > 0) return;
    final (tx, ty, _) = _mobaTargetPos(m);
    if (tx == null) return;
    m.attackTimer = m.def.attackCooldown;
    m.aim = math.atan2(ty! - m.y, tx - m.x);
    double dmg;
    if (m.target >= 0) {
      // Heroes: each consecutive shot hits harder.
      dmg = m.damage * (1 + math.min(MobaConfig.turretRampMax, MobaConfig.turretRamp * m.streak));
      m.streak++;
    } else {
      final o = _monById(m.targetMon)!;
      dmg = o.maxHp * MobaConfig.turretMinionShare(o.def);
    }
    final d = dist(m.x, m.y, tx, ty);
    final travel = d / MobaConfig.turretShotSpeed;
    _moba.shots.add(_MobaShot(m.id, m.team, m.target, m.targetMon, dmg, true, travel));
    events.add(GameEvent(EventType.mobaShot, a: m.id & 0x7FFF, x: m.x, y: m.y, x2: tx, y2: ty, value: travel, extra: 1));
  }

  void _updateShots() {
    final shots = _moba.shots;
    for (var i = shots.length - 1; i >= 0; i--) {
      final s = shots[i];
      s.time -= World.dt;
      if (s.time > 0) continue;
      shots.removeAt(i);
      final src = _monById(s.src);
      if (src == null && !s.turret) continue; // the shooter died: its shot fizzles
      _mobaHit(src, s.player, s.mon, s.damage, turret: s.turret, team: s.team);
    }
  }

  /// A minion / turret hit lands on a hero or a monster.
  void _mobaHit(Monster? src, int player, int mon, double damage, {bool turret = false, int team = -1}) {
    if (player >= 0) {
      final t = _byId[player];
      if (t == null || !t.active) return;
      _damage(null, t, damage, turret ? -8 : -7);
      return;
    }
    if (mon < 0) return;
    final o = _monById(mon);
    if (o == null || o.hp <= 0) return;
    _damageStructureOrMinion(o, damage * (o.def.isStructure ? MobaConfig.minionToStructure : 1), null);
  }

  /// Damage from a non-hero source (or a hero, see [_hitMonster]) to a
  /// minion or a structure; kills it at 0.
  void _damageStructureOrMinion(Monster o, double amount, Player? killer) {
    if (o.def.isStructure && !_structureVulnerable(o)) return;
    o
      ..hp -= amount
      ..hitFlash = 1;
    if (o.hp <= 0) _mobaKill(o, killer);
  }

  // ================================================================ vision

  /// What [team]'s minions and structures see: flattened x, y, radius.
  List<double> _mobaEyes(int team) => [
        for (final m in monsters)
          if (m.team == team && m.hp > 0) ...[
            m.x,
            m.y,
            m.def.isMinion ? MobaConfig.minionVision : MobaConfig.structureVision,
          ]
      ];

  // ================================================================ heroes

  /// A hero's hit on a minion or a structure (spells never reach
  /// structures; protected structures take nothing).
  void _heroHitsMobaUnit(Player src, Monster m, double amount, SpellDef spell, {bool basic = false}) {
    if (m.team == src.team) return;
    if (m.def.isStructure && (!basic || !_structureVulnerable(m))) return;
    var amt = amount * MobaConfig.heroToUnit;
    if (basic && rng.nextDouble() < src.critChance) {
      amt *= 1 + GameConfig.critBonus + src.items.critDamage;
    }
    if (basic && _empowerNow >= 0) amt *= 1 + Spells.byIndex(_empowerNow).empowerBasic;
    if (m.def.isStructure) amt *= (1 - m.def.toughness) * MobaConfig.heroToStructure;
    src.combatTimer = GameConfig.outOfCombatDelay;
    final steal = (basic ? src.lifesteal : 0) + src.omnivamp * 0.33;
    if (steal > 0 && src.active && m.def.isMinion) src.hp = math.min(src.maxHp, src.hp + amt * steal);
    events.add(GameEvent(EventType.monsterHit,
        a: m.id & 0x7FFF, b: src.id, x: m.x, y: m.y, value: amt, extra: spell.index));
    m
      ..lastHitBy = src.id
      ..lastHitTime = time;
    _damageStructureOrMinion(m, amt, src);
  }

  // ================================================================ rewards

  /// A minion or a structure dies ([killer] = the hero who landed the last
  /// hit, if any).
  void _mobaKill(Monster m, Player? killer) {
    monsters.remove(m);
    final minute = math.max(0.0, time) / 60;
    if (m.def.isMinion) {
      events.add(GameEvent(EventType.monsterKilled, a: m.id & 0x7FFF, b: killer?.id ?? -1, x: m.x, y: m.y, extra: m.def.index));
      if (killer != null) {
        final gold = (m.def.gold + MobaConfig.minionGoldPerMinute * minute * (m.def == Monsters.minionSiege ? 3 : 1))
            .roundToDouble();
        killer
          ..gold += gold
          ..cs += 1;
        events.add(GameEvent(EventType.goldGain, a: killer.id, x: m.x, y: m.y, value: gold, extra: 0));
      }
      // Experience to the nearby enemy heroes, split.
      final near = [
        for (final p in players)
          if (p.active && p.team != m.team && dist2(p.x, p.y, m.x, m.y) < sqr(MobaConfig.xpRange)) p
      ];
      if (near.isNotEmpty) {
        final each = m.def.xp * MobaConfig.xpShare(near.length) / near.length;
        for (final p in near) {
          p.xp += each;
        }
      }
      return;
    }
    // Structure.
    final spot = map.towers[m.tower];
    _moba.down[spot.id] = true;
    _moba.towers[spot.id] = null;
    events.add(GameEvent(EventType.structureDown,
        a: spot.id, b: killer?.id ?? -1, x: m.x, y: m.y, extra: spot.team, value: spot.kind.index.toDouble()));
    if (spot.kind == TowerKind.inhibitor) _moba.inhibTimer[spot.id] = MobaConfig.inhibitorRespawn;
    // Gold: the heroes around share the local gold, the whole team gets the
    // global part.
    final local = m.def.gold;
    final near = [
      for (final p in players)
        if (p.alive && p.team != spot.team && dist2(p.x, p.y, m.x, m.y) < sqr(MobaConfig.xpRange)) p
    ];
    for (final p in near) {
      p.gold += (local / near.length).roundToDouble();
    }
    for (final p in players) {
      if (p.team != spot.team) p.gold += MobaConfig.structureGlobalGold(spot.kind);
    }
    if (spot.kind == TowerKind.nexus) {
      ended = true;
      winnerTeam = 1 - spot.team;
      for (final p in players) {
        p.placement = p.team == winnerTeam ? 1 : 2;
      }
    }
  }

  /// MOBA death timer (grows with level and game time, as on Wild Rift).
  double _mobaDeathTime(Player p) {
    final minute = math.max(0.0, time) / 60;
    return MobaConfig.deathTime(p.level, minute);
  }
}
