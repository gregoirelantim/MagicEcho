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

  /// Base turret respawn countdown per spot id (0 = standing or not one).
  final List<double> respawn = [];

  /// Respawned base turrets cannot shoot (Wild Rift).
  final List<bool> disarmed = [];

  /// Plates still on each turret (5, the last one falls with it).
  final List<int> plates = [];

  /// Armor bonus after a plate fell, and its time left.
  final List<double> plateArmor = [];
  final List<double> plateArmorTimer = [];

  /// Last shot of each structure on a hero (damage ramp resets after 3.5 s).
  final List<double> lastHeroShot = [];
  final List<int> rampTarget = [];

  /// Damage the nexus shield of each team has absorbed.
  final List<double> shieldUsed = [0, 0];
  bool firstTurret = false;
  double burnTimer = 0;
  double waveTimer = 0;
  int waves = 0;
  final List<_MobaShot> shots = [];

  /// Last time each hero damaged an enemy hero (minions and turrets answer
  /// a call for help), and where.
  final Map<int, double> heroAggro = {};

  /// Surrender vote per team: time left (0: none), cooldown after a failed
  /// one, ballots by player id.
  final List<double> voteTimer = [0, 0];
  final List<double> voteCd = [0, 0];
  final List<Map<int, bool>> votes = [{}, {}];
}

extension _Moba on World {
  // ================================================================ setup

  void _mobaInit() {
    // No storm: a circle wider than the map (bots and checks read it).
    zoneEnabled = false;
    zone
      ..x = zone.toX = zone.fromX = map.centerX
      ..y = zone.toY = zone.fromY = map.centerY
      ..r = zone.toR = zone.fromR = map.width * 2
      ..timer = 1e9;
    final st = _moba;
    for (final t in map.towers) {
      final m = _spawnStructure(t);
      st.towers.add(m);
      st.down.add(false);
      st.respawn.add(0);
      st.disarmed.add(false);
      st.plates.add(t.isTurret ? 5 : 0);
      st.plateArmor.add(0);
      st.plateArmorTimer.add(0);
      st.lastHeroShot.add(-99);
      st.rampTarget.add(-1);
    }
    st.waveTimer = MobaConfig.firstWave;
    for (var i = 0; i < campTimers.length; i++) {
      final type = map.camps[i].type;
      campTimers[i] = type == MobaConfig.campCrab ? MobaConfig.crabFirstSpawn : MobaConfig.campFirstSpawn;
    }
    this._mobaEpicInit();
  }

  Monster _spawnStructure(TowerSpot t) {
    final m = Monster(
        id: nextId(), def: MobaConfig.towerDef(t.kind), camp: MobaConfig.structureCamp, homeX: t.x, homeY: t.y, scale: 1)
      ..team = t.team
      ..lane = t.lane
      ..tower = t.id
      ..aim = t.team == 0 ? -math.pi / 4 : math.pi * 3 / 4;
    monsters.add(m);
    return m;
  }

  // ================================================================ tick

  void _updateMoba() {
    final st = _moba;
    // Waves.
    st.waveTimer -= World.dt;
    if (st.waveTimer <= 0) {
      st.waveTimer += MobaConfig.waveInterval(time);
      st.waves++;
      _spawnWave(st.waves);
    }
    for (var i = 0; i < st.respawn.length; i++) {
      // Base turrets come back, unable to shoot.
      if (st.respawn[i] > 0) {
        st.respawn[i] -= World.dt;
        if (st.respawn[i] <= 0) {
          st.respawn[i] = 0;
          final t = map.towers[i];
          st.towers[i] = _spawnStructure(t);
          st.down[i] = false;
          st.disarmed[i] = true;
          st.plates[i] = 0;
          events.add(GameEvent(EventType.structureDown, a: t.id, x: t.x, y: t.y, extra: t.team, value: -1));
        }
      }
      if (st.plateArmorTimer[i] > 0) {
        st.plateArmorTimer[i] -= World.dt;
        if (st.plateArmorTimer[i] <= 0) st.plateArmor[i] = 0;
      }
    }
    _burnTurrets();
    this._mobaEpicTick();
    _mobaVoteTick();
    // Alternate the order every tick: no side strikes first all the time.
    final list = List.of(monsters);
    final flip = (time * 30).round().isOdd;
    for (var i = 0; i < list.length; i++) {
      final m = list[flip ? list.length - 1 - i : i];
      if (m.team < 0 || m.hp <= 0) continue;
      if (m.hitFlash > 0) m.hitFlash = math.max(0, m.hitFlash - World.dt * 5);
      if (m.def.isMinion) {
        _minionThink(m);
      } else if (m.def.attacks && !(m.tower >= 0 && st.disarmed[m.tower])) {
        _turretThink(m);
      }
    }
    _separateMinions();
    _updateShots();
  }

  /// From 25:00 the outermost standing turret of each lane burns (Wild Rift's
  /// anti-stall): 3 % max HP every 3 s, base turrets stop at 25 %.
  void _burnTurrets() {
    if (time < MobaConfig.burnStart) return;
    final st = _moba;
    st.burnTimer -= World.dt;
    if (st.burnTimer > 0) return;
    st.burnTimer = MobaConfig.burnInterval;
    for (var team = 0; team < 2; team++) {
      for (var lane = 0; lane < map.lanes.length; lane++) {
        final m = _outermostTurret(team, lane);
        if (m == null) continue;
        final floor = map.towers[m.tower].kind == TowerKind.inhibTurret ? m.maxHp * 0.25 : 0.0;
        final cut = math.min(m.maxHp * MobaConfig.burnShare, m.hp - floor);
        if (cut <= 0) continue;
        m
          ..hp -= cut
          ..hitFlash = 1;
        if (m.hp <= 0) _mobaKill(m, null);
      }
    }
  }

  Monster? _outermostTurret(int team, int lane) {
    Monster? best;
    var bestKind = -1;
    for (final t in map.towers) {
      if (t.team != team || t.lane != lane || !t.isTurret) continue;
      final m = _moba.towers[t.id];
      if (m == null) continue;
      final rank = switch (t.kind) { TowerKind.outer => 3, TowerKind.inner => 2, _ => 1 };
      if (rank > bestKind) {
        bestKind = rank;
        best = m;
      }
    }
    return best;
  }

  bool _burning(Monster m) => time >= MobaConfig.burnStart && m.tower >= 0 && _outermostTurret(m.team, m.lane) == m;

  // ================================================================ waves

  void _spawnWave(int n) {
    final minute = math.max(0.0, time) / 60;
    // Cannon every 3rd wave, every 2nd once siege minions come (11:15),
    // every wave after 25:00.
    final every = time < MobaConfig.siegeTime ? MobaConfig.siegeEvery : (time < MobaConfig.burnStart ? 2 : 1);
    final siege = n % every == 0;
    for (var team = 0; team < 2; team++) {
      for (var lane = 0; lane < map.lanes.length; lane++) {
        final defs = <MonsterDef>[
          if (_enemyBaseTurretDown(team, lane)) Monsters.minionSuper,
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

  /// Super minions march in a lane while the enemy base turret there is down.
  bool _enemyBaseTurretDown(int team, int lane) {
    for (final t in map.towers) {
      if (t.team != team && t.lane == lane && t.kind == TowerKind.inhibTurret && _moba.down[t.id]) return true;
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
    if (m.def == Monsters.allyRam) {
      this._ramThink(m);
      return;
    }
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
      _monsterStep(m, tx, ty, def.speed + MobaConfig.minionSpeedBonus(time));
      return;
    }
    // Walk the lane.
    final (wx, wy) = _laneTarget(m);
    if (dist(m.x, m.y, wx, wy) < 50) {
      final last = map.lanes[m.lane].length ~/ 2 - 1;
      m.waypoint = (m.waypoint + (m.team == 0 ? 1 : -1)).clamp(0, last);
    }
    final (gx, gy) = _laneTarget(m);
    _monsterStep(m, gx, gy, def.speed + MobaConfig.minionSpeedBonus(time));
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

  /// Structures are protected until the one before them in the lane falls
  /// (outer -> inner -> base turret); the nexus while no base turret is down.
  bool _structureVulnerable(Monster m) {
    if (!m.def.isStructure || m.tower < 0) return true;
    final spot = map.towers[m.tower];
    final down = _moba.down;
    bool fallen(TowerKind k) {
      for (final t in map.towers) {
        if (t.team == spot.team && t.kind == k && t.lane == spot.lane && !down[t.id]) return false;
      }
      return true;
    }

    return switch (spot.kind) {
      TowerKind.outer => true,
      TowerKind.inner => fallen(TowerKind.outer),
      TowerKind.inhibTurret => fallen(TowerKind.inner),
      TowerKind.nexus => map.towers.any((t) => t.team == spot.team && t.kind == TowerKind.inhibTurret && down[t.id]),
      _ => true,
    };
  }

  bool _isNexus(Monster m) => m.def == Monsters.nexus;

  void _turretThink(Monster m) {
    const dt = World.dt;
    if (m.attackTimer > 0) m.attackTimer -= dt;
    final range = m.def.range + 6;
    // Current target still valid?
    var keep = false;
    if (m.target >= 0) {
      final p = _byId[m.target];
      keep = p != null && p.active && !inOwnBase(p) && dist(m.x, m.y, p.x, p.y) <= range + p.radius;
      if (!keep) m.target = -1;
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
        ..targetMon = -1;
      keep = true;
    }
    if (!keep) {
      // Minions first (siege, then melee, then casters), heroes only when
      // no minion is in range.
      Monster? best;
      var bd = double.infinity;
      for (final o in monsters) {
        if (!o.def.isMinion || o.team == m.team || o.hp <= 0) continue;
        final d = dist(m.x, m.y, o.x, o.y);
        if (d > range + o.radius) continue;
        final pri = d - (o.def == Monsters.minionSiege ? 600 : (o.def.attack == MonsterAttack.melee ? 300 : 0));
        if (pri < bd) {
          bd = pri;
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
        if (hero != null) m.target = hero.id;
      }
    }
    if (m.attackTimer > 0) return;
    final (tx, ty, _) = _mobaTargetPos(m);
    if (tx == null) return;
    final nexus = _isNexus(m);
    m.aim = math.atan2(ty! - m.y, tx - m.x);
    double dmg;
    if (m.target >= 0) {
      // Heroes: consecutive shots ramp up (100 / 150 / 210 / 270 %).
      final st = _moba;
      if (st.rampTarget[m.tower] != m.target || time - st.lastHeroShot[m.tower] > MobaConfig.turretRampKeep) {
        m.streak = 0;
      }
      final ramp = MobaConfig.turretRamp[m.streak.clamp(0, MobaConfig.turretRamp.length - 1)];
      m.streak++;
      st
        ..rampTarget[m.tower] = m.target
        ..lastHeroShot[m.tower] = time;
      dmg = (nexus ? MobaConfig.nexusDamage(time) : MobaConfig.turretDamage(time)) * ramp;
      m.attackTimer = nexus ? MobaConfig.nexusCooldown : MobaConfig.turretCooldownHero;
    } else {
      final o = _monById(m.targetMon)!;
      dmg = o.maxHp * MobaConfig.turretMinionShare(o.def);
      m.attackTimer = nexus ? MobaConfig.nexusCooldown : MobaConfig.turretCooldown;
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
    final boosted = !turret && src != null && this._empowered(src);
    if (player >= 0) {
      final t = _byId[player];
      if (t == null || !t.active) return;
      final dmg = turret ? damage : damage * MobaConfig.minionToHero * (boosted ? MobaConfig.empoweredDamage(src.def) : 1);
      _damage(null, t, dmg, turret ? -8 : -7);
      return;
    }
    if (mon < 0) return;
    final o = _monById(mon);
    if (o == null || o.hp <= 0) return;
    var amt = damage;
    if (boosted) amt *= MobaConfig.empoweredDamage(src.def);
    if (o.def.isMinion && this._empowered(o)) {
      amt *= turret ? MobaConfig.empoweredFromTurrets : MobaConfig.empoweredFromMinions(o.def);
    }
    if (o.def.isStructure && src != null) {
      // Cannons deal a fixed 84 %; the others go through the turret armor.
      amt *= src.def == Monsters.minionSiege ? MobaConfig.siegeToStructure : MobaConfig.armorMul(_structureArmor(o));
    }
    _damageStructureOrMinion(o, amt, null);
  }

  /// Turret armor now (outer turrets lose it from 5:00; a falling plate
  /// adds some for a while; burning turrets lose 25).
  double _structureArmor(Monster o) {
    if (o.tower < 0) return 0;
    final kind = map.towers[o.tower].kind;
    var a = kind == TowerKind.nexus ? 0.0 : MobaConfig.turretArmor(kind, time) + _moba.plateArmor[o.tower];
    if (_burning(o)) a -= MobaConfig.burnArmor;
    return math.max(0, a);
  }

  /// No enemy minion around: the structure takes 75 % less (nexus 80 %).
  bool _backdoor(Monster o) {
    final r2 = sqr(o.def.range + 60);
    for (final m in monsters) {
      if (m.def.isMinion && m.team >= 0 && m.team != o.team && m.hp > 0 && dist2(m.x, m.y, o.x, o.y) < r2) return false;
    }
    return true;
  }

  /// Damage from a non-hero source (or a hero, see [_hitMonster]) to a
  /// minion or a structure; plates fall, the nexus shield soaks first;
  /// kills it at 0.
  void _damageStructureOrMinion(Monster o, double amount, Player? killer) {
    if (o.def.isStructure && !_structureVulnerable(o)) return;
    var amt = amount;
    if (_isNexus(o)) {
      final st = _moba;
      final shield = math.max(0.0, o.maxHp * MobaConfig.nexusShield(time) - st.shieldUsed[o.team]);
      final soak = math.min(shield, amt);
      st.shieldUsed[o.team] += soak;
      amt -= soak;
    }
    final before = o.hp;
    o
      ..hp -= amt
      ..hitFlash = 1;
    if (o.def.isStructure && o.tower >= 0 && _moba.plates[o.tower] > 1) _platesFall(o, before);
    if (o.hp <= 0) _mobaKill(o, killer);
  }

  /// Plates fall at 90 / 75 / 55 / 30 % HP: local gold to the heroes
  /// around and a short armor boost.
  void _platesFall(Monster o, double before) {
    final st = _moba;
    final spot = map.towers[o.tower];
    for (final f in MobaConfig.plateAt) {
      final at = o.maxHp * f;
      if (before > at && o.hp <= at && st.plates[spot.id] > 1) {
        st.plates[spot.id]--;
        _shareLocalGold(o, MobaConfig.plateGold(spot.kind, time));
        var near = 0;
        for (final p in players) {
          if (p.alive && p.team != o.team && dist2(p.x, p.y, o.x, o.y) < sqr(MobaConfig.plateHeroRange)) near++;
        }
        st
          ..plateArmor[spot.id] = MobaConfig.plateArmor + MobaConfig.plateArmorPerHero * near
          ..plateArmorTimer[spot.id] = MobaConfig.plateArmorTime;
        events.add(GameEvent(EventType.structureDown,
            a: spot.id, x: o.x, y: o.y, extra: spot.team, value: -2 - st.plates[spot.id].toDouble()));
      }
    }
  }

  /// Splits [gold] between the enemy heroes near a structure.
  void _shareLocalGold(Monster o, double gold, {double range = MobaConfig.xpRange}) {
    final near = [
      for (final p in players)
        if (p.alive && p.team != o.team && dist2(p.x, p.y, o.x, o.y) < sqr(range)) p
    ];
    for (final p in near) {
      final g = (gold / near.length).roundToDouble();
      p.gold += g;
      events.add(GameEvent(EventType.goldGain, a: p.id, x: o.x, y: o.y, value: g, extra: 0));
    }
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
    var amt = amount;
    if (basic && rng.nextDouble() < src.critChance) {
      amt *= 1 + GameConfig.critBonus + src.items.critDamage;
    }
    if (basic && _empowerNow >= 0) amt *= 1 + Spells.byIndex(_empowerNow).empowerBasic;
    if (m.def.isMinion && this._empowered(m)) amt *= MobaConfig.empoweredFromHeroes(m.def, time);
    if (m.def.isStructure) {
      amt *= MobaConfig.armorMul(_structureArmor(m));
      if (src.hero.basic.range < 200) amt *= MobaConfig.meleeVsTurret;
      if (_backdoor(m)) amt *= _isNexus(m) ? MobaConfig.backdoorNexus : MobaConfig.backdoor;
    }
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

  /// Lane experience share of a hero: junglers get 30 % rising to 100 % at
  /// 15:00 (Wild Rift's Smite rule).
  double _laneXpShare(Player p) =>
      p.position == MobaPosition.jungle.index ? (0.3 + 0.7 * (time / 900)).clamp(0.3, 1.0) : 1.0;

  /// A minion or a structure dies ([killer] = the hero who landed the last
  /// hit, if any).
  void _mobaKill(Monster m, Player? killer) {
    monsters.remove(m);
    if (m.def.isMinion) {
      events.add(GameEvent(EventType.monsterKilled, a: m.id & 0x7FFF, b: killer?.id ?? -1, x: m.x, y: m.y, extra: m.def.index));
      final near = [
        for (final p in players)
          if (p.active && p.team != m.team && dist2(p.x, p.y, m.x, m.y) < sqr(MobaConfig.xpRange)) p
      ];
      // Gold: the last hitter takes it all, the others around a share.
      for (final p in near) {
        final share = p == killer ? 1.0 : MobaConfig.nearbyMinionGold * _laneXpShare(p);
        final gold = (m.def.gold * share).roundToDouble();
        if (gold <= 0) continue;
        p.gold += gold;
        if (p == killer) {
          events.add(GameEvent(EventType.goldGain, a: p.id, x: m.x, y: m.y, value: gold, extra: 0));
        }
      }
      if (killer != null) {
        killer.cs++;
        if (!near.contains(killer)) {
          killer.gold += m.def.gold;
          events.add(GameEvent(EventType.goldGain, a: killer.id, x: m.x, y: m.y, value: m.def.gold, extra: 0));
        }
      }
      // Experience to the nearby enemy heroes, split; a lone solo laner
      // gets more until 7:00.
      if (near.isNotEmpty) {
        var each = m.def.xp * MobaConfig.xpShare(near.length) / near.length;
        if (near.length == 1 && m.lane == 0 && time < 420) each *= 1.3;
        for (final p in near) {
          p.xp += each * _laneXpShare(p);
        }
      }
      return;
    }
    // Structure.
    final st = _moba;
    final spot = map.towers[m.tower];
    st.down[spot.id] = true;
    st.towers[spot.id] = null;
    events.add(GameEvent(EventType.structureDown,
        a: spot.id, b: killer?.id ?? -1, x: m.x, y: m.y, extra: spot.team, value: spot.kind.index.toDouble()));
    if (spot.kind == TowerKind.inhibTurret) {
      st
        ..respawn[spot.id] = MobaConfig.baseTurretRespawn(time)
        ..disarmed[spot.id] = false;
    }
    if (spot.isTurret) {
      // The last plate, the first turret bonus, then a little for everyone.
      if (st.plates[spot.id] > 0) _shareLocalGold(m, MobaConfig.plateGold(spot.kind, time));
      st.plates[spot.id] = 0;
      if (!st.firstTurret) {
        st.firstTurret = true;
        _shareLocalGold(m, MobaConfig.firstTurretGold);
      }
      for (final p in players) {
        if (p.team != spot.team) p.gold += MobaConfig.turretGlobalGold(spot.kind);
      }
    }
    if (spot.kind == TowerKind.nexus) {
      ended = true;
      winnerTeam = 1 - spot.team;
      for (final p in players) {
        p.placement = p.team == winnerTeam ? 1 : 2;
      }
    }
  }

  // ================================================================ surrender

  /// Wild Rift surrender vote: from 12:00, 30 s, 70 % of the team (4 of 5);
  /// 3 min before the team can vote again.
  void _mobaVote(Player p, bool yes) {
    final st = _moba;
    final t = p.team;
    if (t < 0 || t > 1 || ended || !started) return;
    if (st.voteTimer[t] <= 0) {
      if (!yes || time < MobaConfig.surrenderFrom || st.voteCd[t] > 0) return;
      st.voteTimer[t] = 30;
      st.votes[t]
        ..clear()
        ..[p.id] = true;
      // Bots go with the scoreboard: yes when clearly behind.
      final behind = _mobaBehind(t);
      for (final o in players) {
        if (o.team == t && o.isBot && o != p) st.votes[t][o.id] = behind;
      }
      events.add(GameEvent(EventType.surrenderVote, a: p.id, extra: t, value: 0));
    } else if (!st.votes[t].containsKey(p.id)) {
      st.votes[t][p.id] = yes;
    }
    _mobaVoteCheck(t);
  }

  /// Is [team] clearly behind (kills, structures)?
  bool _mobaBehind(int team) {
    var kills = 0, theirKills = 0;
    for (final p in players) {
      if (p.team == team) {
        kills += p.kills;
      } else {
        theirKills += p.kills;
      }
    }
    var lost = 0, taken = 0;
    for (final s in map.towers) {
      if (!_moba.down[s.id]) continue;
      if (s.team == team) {
        lost++;
      } else {
        taken++;
      }
    }
    return theirKills - kills >= 8 || lost - taken >= 3;
  }

  void _mobaVoteCheck(int t) {
    final st = _moba;
    if (st.voteTimer[t] <= 0 && st.votes[t].isEmpty) return;
    final n = players.where((o) => o.team == t).length;
    final need = (n * 0.7).ceil();
    final yes = st.votes[t].values.where((v) => v).length;
    final no = st.votes[t].length - yes;
    if (yes >= need) {
      ended = true;
      winnerTeam = 1 - t;
      for (final p in players) {
        p.placement = p.team == winnerTeam ? 1 : 2;
      }
      st.voteTimer[t] = 0;
      events.add(GameEvent(EventType.surrenderVote, extra: t, value: 1));
    } else if (no > n - need || st.voteTimer[t] <= 0) {
      st
        ..voteTimer[t] = 0
        ..voteCd[t] = 180;
      st.votes[t].clear();
      events.add(GameEvent(EventType.surrenderVote, extra: t, value: -1));
    }
  }

  void _mobaVoteTick() {
    final st = _moba;
    for (var t = 0; t < 2; t++) {
      if (st.voteCd[t] > 0) st.voteCd[t] -= World.dt;
      if (st.voteTimer[t] > 0) {
        st.voteTimer[t] -= World.dt;
        if (st.voteTimer[t] <= 0) _mobaVoteCheck(t);
      }
    }
    for (final p in players) {
      final t = p.team;
      if (t < 0 || t > 1) continue;
      final v = st.votes[t];
      p
        ..voteTimer = st.voteTimer[t]
        ..voteYes = v.values.where((x) => x).length
        ..voteNo = v.values.where((x) => !x).length
        ..myVote = v[p.id] == null ? -1 : (v[p.id]! ? 1 : 0)
        ..voteCd = st.voteCd[t];
    }
  }

  /// MOBA death timer (grows with level and game time, as on Wild Rift).
  double _mobaDeathTime(Player p) {
    final minute = math.max(0.0, time) / 60;
    return MobaConfig.deathTime(p.level, minute);
  }
}
