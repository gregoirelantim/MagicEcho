part of 'bot_brain.dart';

/// 5v5 play, like a decent Wild Rift player: lanes by position (solo in the
/// colossus lane, mid, duo + support in the drake lane, jungler in the
/// jungle), last hits behind the wave, never tanks an enemy turret for
/// free, hits structures while the minions tank, backs to the fountain to
/// heal and spend, contests drakes / ram / colossus as a team, groups and
/// pushes later on, defends its structures.
extension _MobaBrain on BotBrain {
  /// Lane of a position: 0 solo (colossus lane), 1 mid, 2 drake lane, -1
  /// jungle.
  static int laneOf(int pos) => switch (pos) { 0 => 0, 2 => 1, 3 || 4 => 2, _ => -1 };

  int _mobaPos(World w, Player me) {
    if (me.position >= 0) return me.position;
    var i = 0;
    for (final p in w.players) {
      if (p == me) break;
      if (p.team == me.team) i++;
    }
    return i % 5;
  }

  /// How far along [lane] (0 at [team]'s nexus, 1 at the enemy's) a point is.
  static double laneProgress(World w, int team, int lane, double x, double y) {
    final pts = w.map.lanes[lane];
    final n = pts.length ~/ 2;
    var best = double.infinity, at = 0.0, acc = 0.0, total = 0.0;
    for (var i = 0; i < n - 1; i++) {
      total += dist(pts[i * 2], pts[i * 2 + 1], pts[i * 2 + 2], pts[i * 2 + 3]);
    }
    for (var i = 0; i < n - 1; i++) {
      final ax = pts[i * 2], ay = pts[i * 2 + 1], bx = pts[i * 2 + 2], by = pts[i * 2 + 3];
      final len = dist(ax, ay, bx, by);
      final t = len < 1 ? 0.0 : (((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / (len * len)).clamp(0.0, 1.0);
      final d = dist2(x, y, ax + (bx - ax) * t, ay + (by - ay) * t);
      if (d < best) {
        best = d;
        at = acc + len * t;
      }
      acc += len;
    }
    final f = total <= 0 ? 0.0 : at / total;
    return team == 0 ? f : 1 - f;
  }

  /// Point at fraction [f] of [lane] from [team]'s nexus.
  static (double, double) lanePoint(World w, int team, int lane, double f) {
    final pts = w.map.lanes[lane];
    final n = pts.length ~/ 2;
    var total = 0.0;
    for (var i = 0; i < n - 1; i++) {
      total += dist(pts[i * 2], pts[i * 2 + 1], pts[i * 2 + 2], pts[i * 2 + 3]);
    }
    var want = (team == 0 ? f : 1 - f).clamp(0.0, 1.0) * total;
    for (var i = 0; i < n - 1; i++) {
      final ax = pts[i * 2], ay = pts[i * 2 + 1], bx = pts[i * 2 + 2], by = pts[i * 2 + 3];
      final len = dist(ax, ay, bx, by);
      if (want <= len || i == n - 2) {
        final t = len < 1 ? 0.0 : (want / len).clamp(0.0, 1.0);
        return (ax + (bx - ax) * t, ay + (by - ay) * t);
      }
      want -= len;
    }
    return (pts[0], pts[1]);
  }

  /// The enemy structure that would shoot at (x, y) (in range, armed).
  Monster? _enemyGun(World w, Player me, double x, double y, {double margin = 40}) {
    for (final m in w.monsters) {
      if (!m.def.isStructure || !m.def.attacks || m.team == me.team || m.hp <= 0 || w.towerDisarmed(m)) continue;
      if (dist2(x, y, m.x, m.y) < sqr(m.def.range + me.radius + margin)) return m;
    }
    return null;
  }

  /// Our minions under [gun] (they take its shots).
  bool _minionsTank(World w, Player me, Monster gun) {
    for (final m in w.monsters) {
      if (m.def.isMinion && m.team == me.team && m.hp > 0 && dist2(m.x, m.y, gun.x, gun.y) < sqr(gun.def.range - 20)) {
        return true;
      }
    }
    return false;
  }

  double _basicDamage(Player me) {
    final b = me.spellFor(0);
    return b.damage * me.damageMulFor(b, basic: true);
  }

  PlayerInput _mobaThink(World w, Player me, PlayerInput inp, List<Player> team, Player? enemy, double ed,
      bool engage, bool flee, double hpFrac) {
    const dt = GameConfig.dt;
    final pos = _mobaPos(w, me);
    final lane = laneOf(pos);

    // Early laning: trades, not all-ins (a fight only when clearly ahead or
    // for a kill).
    if (engage && enemy != null && lane >= 0 && w.time < 360) {
      final eFrac = enemy.hp / enemy.maxHp;
      final hitRecently = w.time - me.lastDamageTime < 1.2 && me.lastHitBy == enemy.id;
      if (!(eFrac < 0.3 && _ratio > 0.9) && _ratio < 1.6 && !(hitRecently && _ratio > 1.1)) engage = false;
    }

    // ---- turret safety
    final gunOnMe = _enemyGun(w, me, me.x, me.y, margin: 10);
    final shotAt = gunOnMe != null && gunOnMe.target == me.id;
    if (enemy != null && engage) {
      final gunOnThem = _enemyGun(w, me, enemy.x, enemy.y);
      final eFrac = enemy.hp / enemy.maxHp;
      if (gunOnThem != null) {
        // A dive only for a sure kill while the turret shoots minions.
        final sure = eFrac < 0.2 && hpFrac > 0.55 && gunOnThem.target < 0 && ed < 350;
        if (!sure && _ratio < 2.4) {
          engage = false;
          flee = flee || shotAt;
        }
      }
    }
    if (shotAt && !(enemy != null && engage && enemy.hp / enemy.maxHp < 0.12 && ed < 250)) {
      // Step out of the turret's reach, toward home.
      engage = false;
      final ax = me.x - gunOnMe.x, ay = me.y - gunOnMe.y;
      final l = math.max(1.0, math.sqrt(ax * ax + ay * ay));
      _dodge(w, me, inp);
      _moveDir(w, me, inp, ax / l, ay / l);
      debugState = 'turret-out';
      return _finish(me, inp);
    }
    // In lane a healthy hero keeps farming at range instead of running from
    // the enemy laner; it backs off when hurt or when the trade turns.
    if (flee && enemy != null && lane >= 0) {
      final hitRecently = w.time - me.lastDamageTime < 1.5 && me.lastHitBy >= 0;
      if (hpFrac > 0.4 && !(hitRecently && _ratio < 0.8) && ed > 260) flee = false;
    }
    _engaged = engage;
    _dodge(w, me, inp);
    if (flee && enemy != null) {
      _retreat(w, me, team, enemy, ed, inp, hpFrac);
      debugState = 'flee';
      return _finish(me, inp);
    }
    if (engage && enemy != null) {
      _fight(w, me, enemy, ed, inp, hpFrac, dt);
      debugState = 'fight';
      return _finish(me, inp);
    }
    _chargeTicks = 0;

    // ---- fountain: heal up and shop (the shop works only there)
    final home = w.map.bases[me.team];
    if (w.inOwnBase(me)) {
      if ((hpFrac < 0.95 || me.mana < me.maxMana * 0.85) && me.channel == Channel.none) {
        debugState = 'fountain';
        return _finish(me, inp);
      }
    } else if (me.channel == Channel.none) {
      // Back: low, or rich enough for the next item, when nobody is close.
      final next = ShopItems.nextFor(_build ??= ShopItems.presetBuild(me.hero.index, me.id), me.inv, me.gold);
      final rich = next != null && me.gold >= ShopItems.costFor(next, me.inv) + 40 && me.gold > 160;
      final low = hpFrac < 0.3 + 0.12 * (1 - aggression) || (hpFrac < 0.5 && me.mana < me.maxMana * 0.12);
      final calm = low
          ? (enemy == null || ed > 700) && w.time - me.lastDamageTime > 1.0
          : (enemy == null || ed > 900) && w.time - me.lastDamageTime > 1.5;
      final far = dist(me.x, me.y, home.x, home.y) > 1800;
      if (calm && far && (low || (rich && rng.chance(0.01)))) {
        inp.recall = true;
        debugState = low ? 'recall-low' : 'recall-rich';
        return _finish(me, inp);
      }
    }
    if (me.channel != Channel.none) {
      debugState = 'channel';
      return _finish(me, inp);
    }
    if (hpFrac < 0.3) {
      // Too low to stay: walk home, recalling once out of reach.
      if ((enemy == null || ed > 1000) && w.time - me.lastDamageTime > 0.6 &&
          dist(me.x, me.y, home.x, home.y) > 2500) {
        inp.recall = true;
        debugState = 'recall-low';
        return _finish(me, inp);
      }
      debugState = 'walk-home';
      _moveTo(w, me, inp, home.x, home.y, dt);
      return _finish(me, inp);
    }

    // ---- objectives and defence (team calls)
    final call = _teamCall(w, me, team, pos);
    if (call != null) {
      final (cx, cy, epic) = call;
      debugState = epic != null ? 'call-epic' : 'call-defend';
      if (epic != null) {
        if (dist(me.x, me.y, epic.x, epic.y) < 1100 || epic.target >= 0) {
          _fightMonster(w, me, epic, inp, hpFrac, dt, enemy != null && ed < 1100);
        } else {
          _moveTo(w, me, inp, epic.x, epic.y, dt);
        }
        return _finish(me, inp);
      }
      if (dist(me.x, me.y, cx, cy) > 500) {
        _moveTo(w, me, inp, cx, cy, dt);
        return _finish(me, inp);
      }
    }

    // ---- jungle
    if (lane < 0) {
      // Gank: an enemy laner in sight, hurt or pushed up, near our side.
      if (enemy != null && ed < 2200 && enemy.hp / enemy.maxHp < 0.65 && me.level >= 3 && hpFrac > 0.5) {
        if (_enemyGun(w, me, enemy.x, enemy.y) == null) {
          _moveTo(w, me, inp, enemy.x, enemy.y, dt);
          return _finish(me, inp);
        }
      }
      final prey = _pickMonster(w, me, team, w.zone, hpFrac);
      if (prey != null) {
        _fightMonster(w, me, prey, inp, hpFrac, dt, enemy != null && ed < 1100);
        return _finish(me, inp);
      }
      if (_hasGoal && dist(me.x, me.y, _goalX, _goalY) > 60) {
        _moveTo(w, me, inp, _goalX, _goalY, dt);
        return _finish(me, inp);
      }
      // Nothing up: help the closest lane.
      final (lx, ly) = lanePoint(w, me.team, 1, 0.45);
      _moveTo(w, me, inp, lx, ly, dt);
      return _finish(me, inp);
    }

    // ---- lane
    final pushLane = w.time > 840 && pos != 0 ? _pushLane(w, me) : lane;
    _laneWork(w, me, inp, team, pushLane, pos == 4, enemy, ed, hpFrac);
    return _finish(me, inp);
  }

  static double laneLength(World w, int lane) {
    final pts = w.map.lanes[lane];
    var total = 0.0;
    for (var i = 0; i < pts.length ~/ 2 - 1; i++) {
      total += dist(pts[i * 2], pts[i * 2 + 1], pts[i * 2 + 2], pts[i * 2 + 3]);
    }
    return math.max(1, total);
  }

  /// Lane play: last hits (waiting for them), wave push, structures while
  /// the minions tank, never tanking the enemy wave alone.
  void _laneWork(World w, Player me, PlayerInput inp, List<Player> team, int lane, bool support, Player? enemy,
      double ed, double hpFrac) {
    const dt = GameConfig.dt;
    // Our deepest minion, and the enemy minion closest to our side.
    Monster? front, foe;
    var fp = -1.0, ep = 2.0;
    for (final m in w.monsters) {
      if (!m.def.isMinion || m.lane != lane || m.hp <= 0) continue;
      final p = laneProgress(w, me.team, lane, m.x, m.y);
      if (m.team == me.team && p > fp) {
        fp = p;
        front = m;
      }
      if (m.team != me.team && p < ep) {
        ep = p;
        foe = m;
      }
    }
    final len = laneLength(w, lane);
    final melee = me.spellFor(0).kind == SpellKind.melee;
    final reach = me.spellFor(0).range * me.rangeMul;
    final dmg = _basicDamage(me);
    final cd = me.cooldownLeft(0);
    final busy = me.windupTimer > 0 && me.windupSlot == 0;
    final ready = cd <= 0 && !busy;

    // Supports leave the minions to the carry next to them.
    final carryNear = support && team.any((p) => p != me && p.active && dist2(p.x, p.y, me.x, me.y) < sqr(900));
    Monster? lastHit, soon, weakest;
    var lowHp = double.infinity;
    var near = 0;
    for (final m in w.monsters) {
      if (!m.def.isMinion || m.team == me.team || m.hp <= 0) continue;
      final d = dist(me.x, me.y, m.x, m.y);
      if (d > reach + m.radius + 220) continue;
      if (_enemyGun(w, me, m.x, m.y, margin: -10) != null && !_safeUnderGun(w, me, m)) continue;
      near++;
      if (m.hp <= dmg * 1.05) {
        if (lastHit == null || m.def.gold > lastHit.def.gold || m.hp < lastHit.hp) lastHit = m;
      } else if (m.hp <= dmg * 2.1 && (soon == null || m.hp < soon.hp)) {
        soon = m;
      }
      if (m.hp < lowHp) {
        lowHp = m.hp;
        weakest = m;
      }
    }
    if (lastHit != null && !carryNear && !busy && cd < 0.12) {
      _attackUnit(w, me, inp, lastHit, reach, dt);
      debugState = 'lasthit';
      return;
    }
    // A vulnerable enemy structure that our minions tank: hit it.
    for (final s in w.monsters) {
      if (!s.def.isStructure || s.team == me.team || s.hp <= 0 || !w.structureVulnerable(s)) continue;
      if (dist(me.x, me.y, s.x, s.y) > 900) continue;
      final armed = s.def.attacks && !w.towerDisarmed(s);
      if (armed && (!_minionsTank(w, me, s) || s.target >= 0)) continue;
      if (soon != null && !carryNear) break; // a last hit first
      _attackUnit(w, me, inp, s, reach, dt);
      debugState = 'structure';
      return;
    }
    // Taking minion hits with none of ours around: step back.
    final allies = w.monsters.any((m) => m.def.isMinion && m.team == me.team && dist2(m.x, m.y, me.x, me.y) < sqr(450));
    if (!allies && w.time - me.lastDamageTime < 0.5 && me.lastHitBy < 0 && foe != null) {
      final (bx, by) = lanePoint(w, me.team, lane, ep - (reach + 260) / len);
      _moveTo(w, me, inp, bx, by, dt);
      debugState = 'wave-back';
      return;
    }
    // Harass the enemy laner when it is safe.
    if (enemy != null && ed < reach + 120 && hpFrac > 0.5 && _enemyGun(w, me, enemy.x, enemy.y) == null &&
        soon == null && rng.chance(0.25 + 0.4 * aggression)) {
      if (ready && ed < _BotBrainStatics.basicReach(me, enemy)) {
        inp
          ..cast = 0
          ..aimX = enemy.x - me.x
          ..aimY = enemy.y - me.y;
        debugState = 'harass';
        return;
      }
    }
    // Spells on a pack of minions (mana to spare).
    if (weakest != null && near >= 3 && !carryNear && me.level >= 3 && rng.chance(0.04) &&
        (enemy == null || ed > 800 || w.time > 600)) {
      for (final slot in const [1, 2, 5]) {
        if (me.cooldownLeft(slot) > 0 || !me.learned(slot)) continue;
        final sp = me.spellFor(slot);
        if (sp.damage <= 0 || me.mana < me.manaCost(slot) + me.maxMana * 0.45) continue;
        if (sp.kind != SpellKind.projectile && sp.kind != SpellKind.blast && sp.kind != SpellKind.cone &&
            sp.kind != SpellKind.rain && sp.kind != SpellKind.volley) {
          continue;
        }
        if (dist(me.x, me.y, weakest.x, weakest.y) > sp.range * me.rangeMul) continue;
        inp
          ..cast = slot
          ..aimX = weakest.x - me.x
          ..aimY = weakest.y - me.y;
        debugState = 'farm-spell';
        return;
      }
    }
    // Waiting for a last hit: stay in reach, hands off the wave.
    if (soon != null && !carryNear) {
      final d = dist(me.x, me.y, soon.x, soon.y);
      if (d > reach + soon.radius) _moveTo(w, me, inp, soon.x, soon.y, dt);
      debugState = 'wait-lasthit';
      return;
    }
    // Push: hit the healthy minions (the dying ones are for last hits).
    if (weakest != null && ready && !carryNear) {
      _attackUnit(w, me, inp, weakest, reach, dt);
      debugState = 'push';
      return;
    }
    debugState = foe != null ? 'hold-wave' : (front != null ? 'follow-wave' : 'turret-line');
    // Where to stand: in reach behind the enemy wave's front, not ahead of
    // ours; behind our wave when there is no enemy one; else by our turret.
    double gx, gy;
    if (foe != null) {
      var f = ep - (melee ? 60 : reach - 30) / len;
      if (front != null) f = math.min(f, fp + 0.004);
      (gx, gy) = lanePoint(w, me.team, lane, math.max(0.04, f));
    } else if (front != null) {
      (gx, gy) = lanePoint(w, me.team, lane, math.max(0.05, fp - (melee ? 80 : 160) / len));
    } else {
      (gx, gy) = lanePoint(w, me.team, lane, _ownTurretLine(w, me, lane));
    }
    // Never stand under an armed enemy structure without minions.
    final gun = _enemyGun(w, me, gx, gy, margin: 60);
    if (gun != null && !_minionsTank(w, me, gun)) {
      (gx, gy) = lanePoint(w, me.team, lane, laneProgress(w, me.team, lane, gun.x, gun.y) - (gun.def.range + 120) / len);
    }
    if (dist(me.x, me.y, gx, gy) > 50) {
      _moveTo(w, me, inp, gx, gy, dt);
    } else if (weakest == null) {
      HeroBots.idleCast(w, me, inp, rng);
    }
  }

  /// Last-hitting under the enemy turret is fine while it shoots minions.
  bool _safeUnderGun(World w, Player me, Monster m) {
    final gun = _enemyGun(w, me, m.x, m.y, margin: -10)!;
    return gun.target < 0 && _minionsTank(w, me, gun) && me.hp / me.maxHp > 0.45;
  }

  void _attackUnit(World w, Player me, PlayerInput inp, Monster m, double reach, double dt) {
    final d = dist(me.x, me.y, m.x, m.y);
    final r = me.spellFor(0).kind == SpellKind.melee ? me.spellFor(0).range + m.radius + 20 : reach + m.radius + 15;
    if (d > r) {
      _moveTo(w, me, inp, m.x, m.y, dt);
      return;
    }
    if (me.cooldownLeft(0) <= 0) {
      inp
        ..cast = 0
        ..aimX = m.x - me.x
        ..aimY = m.y - me.y;
    }
  }

  /// Progress of our outermost standing turret in [lane] (minus a step).
  double _ownTurretLine(World w, Player me, int lane) {
    var best = 0.08;
    for (final m in w.monsters) {
      if (!m.def.isStructure || m.team != me.team || m.lane != lane) continue;
      best = math.max(best, laneProgress(w, me.team, lane, m.x, m.y) - 0.03);
    }
    return best;
  }

  /// Late game: the lane where our wave is deepest.
  int _pushLane(World w, Player me) {
    var best = 1;
    var bp = -1.0;
    for (final m in w.monsters) {
      if (!m.def.isMinion || m.team != me.team || m.lane < 0) continue;
      final p = laneProgress(w, me.team, m.lane, m.x, m.y);
      if (p > bp) {
        bp = p;
        best = m.lane;
      }
    }
    return best;
  }

  /// What the team goes for now: an epic monster to slay (with the point to
  /// gather), or a structure of ours to defend. Same inputs for every bot of
  /// the team: they agree.
  (double, double, Monster?)? _teamCall(World w, Player me, List<Player> team, int pos) {
    final alive = team.where((p) => p.active).length;
    var enemiesUp = 0;
    var levels = 0.0;
    for (final p in w.players) {
      if (p.team != me.team && (p.active || p.respawnTimer < 8)) enemiesUp++;
      if (p.team == me.team) levels += p.level;
    }
    final avgLevel = levels / math.max(1, team.length);
    final hpFrac = me.hp / me.maxHp;
    for (final m in w.monsters) {
      if (!m.def.epic || m.hp <= 0) continue;
      final colossus = m.def == Monsters.riftColossus;
      final elder = m.def == Monsters.elderDrake;
      // The jungler takes drakes and the ram with whoever is around; the
      // colossus and the elder are team fights.
      final need = colossus || elder ? 4 : 2;
      final edge = alive - enemiesUp;
      final strong = colossus ? avgLevel >= 9 && edge >= 1 : (elder ? edge >= 0 : avgLevel >= 4 && edge >= -1);
      if (alive < need || !strong || hpFrac < 0.55) continue;
      // Drake and ram: the jungler and the support, the others if close.
      final d = dist(me.x, me.y, m.x, m.y);
      final goes = pos == 1 || pos == 4 || colossus || elder || w.time > 840 || d < (pos == 2 ? 2200 : 1200);
      if (!goes) continue;
      if (d > (colossus || elder ? 6000 : 3800)) continue;
      return (m.x, m.y, m);
    }
    // Defend a structure under siege by heroes nearby.
    for (final s in w.monsters) {
      if (!s.def.isStructure || s.team != me.team || s.hp <= 0) continue;
      if (s.hitFlash <= 0.2 || dist(me.x, me.y, s.x, s.y) > 2600) continue;
      final heroes = w.players.where((p) => p.active && p.team != me.team && dist2(p.x, p.y, s.x, s.y) < sqr(700));
      if (heroes.isEmpty) continue;
      return (s.x, s.y, null);
    }
    return null;
  }
  // ---------------------------------------------------------------- summoners

  /// Flash and the second summoner spell in a fight with [e] (or fleeing
  /// along [fleeX], [fleeY]). Sets the cast and returns true when one goes.
  bool _mobaSummoners(World w, Player me, Player e, double d, PlayerInput inp, double hpFrac,
      {double? fleeX, double? fleeY}) {
    if (!me.hasFlash || inp.cast >= 0) return false;
    // Human reaction: not every tick.
    if (!rng.chance(0.1 + 0.2 * skill)) return false;
    final fleeing = fleeX != null && fleeY != null;
    final hurt = w.time - me.lastDamageTime < 1.2;
    final ef = e.hp / e.maxHp;
    final s = me.echoSpell >= 0 && !me.hasSmite && me.sumCd <= 0 ? Spells.byIndex(me.echoSpell) : null;
    void cast(int slot, double ax, double ay) => inp
      ..cast = slot
      ..aimX = ax
      ..aimY = ay;
    // Defensive first.
    if (s == Spells.barrierSpell && hurt && hpFrac < 0.22) {
      cast(4, 0, 0);
      return true;
    }
    if (s == Spells.healSpell) {
      var low = hurt && hpFrac < 0.25;
      if (!low) {
        for (final o in w.players) {
          if (o != me && o.team == me.team && o.active && o.hp < o.maxHp * 0.15 &&
              dist2(o.x, o.y, me.x, me.y) < sqr(Spells.healSpell.range) && w.time - o.lastDamageTime < 1) {
            low = true;
          }
        }
      }
      if (low) {
        cast(4, 0, 0);
        return true;
      }
    }
    if (s == Spells.exhaust && d < Spells.exhaust.range + e.radius &&
        ((hurt && hpFrac < 0.45 && d < 300) || (ef < 0.35 && !fleeing))) {
      cast(4, e.x - me.x, e.y - me.y);
      return true;
    }
    if (fleeing) {
      if (s == Spells.ghost && hpFrac < 0.35 && d < 500) {
        cast(4, 0, 0);
        return true;
      }
      // Flash out when about to die with them on us.
      if (me.flashCd <= 0 && hurt && hpFrac < 0.16 && d < 360 && ef > hpFrac) {
        cast(6, fleeX * 300, fleeY * 300);
        return true;
      }
      return false;
    }
    // Offensive: Ignite a target in kill range, chase with Ghost, Flash in
    // for the last hits on a low enemy.
    if (s == Spells.ignite && d < Spells.ignite.range + e.radius && e.igniteTimer <= 0 &&
        (ef < 0.3 || (ef < 0.45 && hpFrac > 0.5 && w.time - e.lastDamageTime < 1.5))) {
      cast(4, e.x - me.x, e.y - me.y);
      return true;
    }
    final reach = BotBrain._basicReach(me, e);
    if (s == Spells.ghost && ef < 0.3 && d > reach && d < reach + 500 && hpFrac > 0.35) {
      cast(4, 0, 0);
      return true;
    }
    if (me.flashCd <= 0 && ef < 0.15 && hpFrac > 0.3 && d > reach && d < reach + Spells.flash.range * 0.9 &&
        rng.chance(0.3 + 0.5 * skill)) {
      cast(6, e.x - me.x, e.y - me.y);
      return true;
    }
    return false;
  }
}

/// Static helpers reachable from the extension.
class _BotBrainStatics {
  static double basicReach(Player me, Player e) => BotBrain._basicReach(me, e);

}
