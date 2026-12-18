import 'dart:math' as math;

import '../data/config.dart';
import '../data/heroes.dart';
import '../data/items.dart';
import '../data/monsters.dart';
import '../data/props.dart';
import '../data/shop.dart';
import '../map/game_map.dart';
import '../data/spells.dart';
import '../sim/entities.dart';
import '../sim/input.dart';
import '../sim/vision.dart';
import '../sim/world.dart';
import '../util/geom.dart';
import '../util/rng.dart';
import 'hero_bots.dart';
import 'nav_grid.dart';

part 'bot_moba.dart';

/// Bot that plays like a good player: loots, farms, flees the zone, revives
/// teammates, and in fights orb-walks (ranged heroes hit from the edge of
/// their reach and step back or sideways between attacks), commits its basic
/// wind-ups, focuses the enemy it kills fastest, chains CC into damage and
/// uses each hero's kit as designed (see [HeroBots]). Bots only use what
/// their team sees.
class BotBrain {
  final int playerId;
  final Rng rng;

  /// 0..1: aim precision and reaction speed.
  final double skill;

  int _seq = 0;

  /// Last decision (debug / tools).
  String debugState = '';
  List<double> _path = const [];
  int _pathIdx = 0;
  double _repath = 0;
  double _goalX = 0, _goalY = 0;
  bool _hasGoal = false;
  double _wanderTimer = 0;

  int _targetId = -1;
  double _spellGap = 0, _basicGap = 0;
  double _reaction = 0;
  double _strafeDir = 1;
  double _strafeTimer = 0;
  int _chargeTicks = 0;
  int _chargeGoal = 0;

  double _lastX = 0, _lastY = 0;
  double _stuck = 0;
  double _unstuck = 0;
  double _unstuckAngle = 0;

  final Map<int, (double, double)> _lastPos = {};
  final Map<int, (double, double)> _vel = {};

  /// [build]: completed item indexes to buy in order (default: one of the
  /// hero's presets).
  BotBrain(this.playerId, int seed, {this.skill = 0.6, List<int>? build}) : rng = Rng(seed) {
    _drakeDrive = rng.chance(0.55);
    _build = build;
    aggression = rng.range(0.2, 0.85);
  }

  /// Play style, like players differ: 0 careful .. 1 reckless. Shifts when
  /// fights are taken, how long they last and when to back off.
  late final double aggression;

  /// Last read of the fight: our side's strength / theirs (noisier for
  /// weaker bots, refreshed a few times a second).
  double _ratio = 1;
  double _assessTimer = 0;
  bool _engaged = false;

  /// Melee: a target that kept out of reach is dropped for a while.
  int _giveUpId = -1;
  double _giveUpTimer = 0;
  double _outOfReach = 0;

  /// Ultimate: held for a good moment (decided a few times a second).
  double _ultCheck = 0;
  bool _ultOk = false;

  /// Projectile dodge in progress.
  final Set<int> _seenProj = {};
  double _dodgeTimer = 0;
  double _dodgeX = 0, _dodgeY = 0;

  /// This bot contests the drake (about half of them).
  bool _drakeDrive = false;

  /// Is (x, y) in reach of an enemy fountain (MOBA phase)? [margin] extra.
  static bool _nearEnemyBase(World w, int team, double x, double y, double margin) {
    if (!w.basesOn) return false;
    for (final b in w.map.bases) {
      if (b.id == team || b.id >= w.baseActive.length || !w.baseActive[b.id]) continue;
      if (dist2(x, y, b.x, b.y) < sqr(GameConfig.fountainRange + margin)) return true;
    }
    return false;
  }

  PlayerInput think(World w, Player me) {
    final inp = PlayerInput(seq: ++_seq);
    // 5v5: the dead shop (the fountain shop is open to them).
    if (!me.alive && w.moba) _progress(me, inp);
    if (!me.alive || !w.started) return inp;
    const dt = GameConfig.dt;

    _trackVelocities(w);
    _progress(me, inp);

    final team = [for (final p in w.players) if (p.team == me.team) p];

    // Downed: crawl to the closest teammate.
    if (me.downed) {
      final mate = _closest(me, team.where((p) => p.active && p != me));
      if (mate != null) _moveTo(w, me, inp, mate.x, mate.y, dt);
      return _finish(me, inp);
    }

    // Visible enemies.
    Player? enemy;
    var ed = double.infinity;
    var bestScore = double.infinity;
    for (final p in w.players) {
      if (!p.alive || p.team == me.team) continue;
      // Never chase into an enemy fountain.
      if (_nearEnemyBase(w, me.team, p.x, p.y, 40)) continue;
      if (!Vision.teamSees(team, me.team, p, w.map)) continue;
      final d = dist(me.x, me.y, p.x, p.y);
      if (_giveUpTimer > 0 && p.id == _giveUpId && d > 260) continue;
      // Focus fire: the enemy killed fastest (effective HP: health, shield,
      // tankiness) is worth a few more steps; so is one that cannot move.
      // The current target is kept unless another is clearly better.
      var score = d + (p.hp + p.shield) / (1 - p.hero.damageReduction) * (0.07 + 0.2 * skill);
      if (!p.canMove) score -= 90 * skill;
      if (p.id == _targetId) score -= 70;
      if (p.downed) score += 150;
      if (score < bestScore) {
        bestScore = score;
        ed = d;
        enemy = p;
      }
    }
    if (_giveUpTimer > 0) _giveUpTimer -= dt;
    if (enemy == null || enemy.id != _targetId) {
      _targetId = enemy?.id ?? -1;
      // Human reaction to a new target: ~0.25 s (sharp) to ~0.6 s.
      _reaction = 0.5 - skill * 0.3 + rng.range(0, 0.2);
      _outOfReach = 0;
    } else {
      _reaction -= dt;
    }
    if (enemy == null) _engaged = false;

    // Echo probe: when nobody is in sight, scan towards the zone centre (or
    // across the map) to find prey. Better bots use it more often.
    if (enemy == null && me.probeCooldown <= 0 && w.time > 35 && rng.nextDouble() < 0.004 + skill * 0.01) {
      var px = w.zone.x - me.x, py = w.zone.y - me.y;
      if (px * px + py * py < 400 * 400) {
        final a = rng.range(0, math.pi * 2);
        px = math.cos(a);
        py = math.sin(a);
      }
      final l = math.sqrt(px * px + py * py);
      inp
        ..probe = true
        ..aimX = (px / l * 1000).roundToDouble()
        ..aimY = (py / l * 1000).roundToDouble();
    }

    final hpFrac = me.hp / me.maxHp;
    final zone = w.zone;
    final outside = dist(me.x, me.y, zone.x, zone.y) > zone.r - 50;
    final zoneSoon = zone.shrinking || zone.timer < 14;
    final outsideNext =
        zoneSoon && dist(me.x, me.y, zone.toX, zone.toY) > zone.toR - 60;

    // Loot first: early on, or when outgeared, only fight when forced to
    // (enemy very close, we were just hit, or an easy finish).
    // Like a player: read the fight (who is around, their health, levels,
    // items, ultimates), take it when it looks good for this play style,
    // stay in a fight already taken, back off when it turns.
    var engage = false;
    var flee = false;
    if (enemy != null && ed < 900 && !(outside && ed > 350)) {
      _assess(w, me, team, enemy);
      final hitByThem = w.time - me.lastDamageTime < 2.5 && me.lastHitBy == enemy.id;
      final eFrac = enemy.hp / enemy.maxHp;
      final early = w.gamePhase == 0 && w.time < 150 * w.mode.pace;
      final endgame = w.gamePhase >= 2;
      var need = 1.3 - 0.55 * aggression + (early ? 0.25 : 0) + (endgame ? 0.15 : 0);
      if (_engaged) need -= 0.35;
      final finish = eFrac < 0.25 && ed < 550 && _ratio > 0.55;
      // Good players back off earlier when a fight turns; beginners tunnel.
      // Vhar with Refus de mourir up (or on) fights on instead of running.
      final undying = me.undyingTimer > 0 ||
          (me.hero.ultimate.mech == SpellMech.undying && me.ult >= 100 && me.cooldownLeft(3) <= 0);
      final hurt = !undying && hpFrac < 0.14 + 0.2 * (1 - aggression) + 0.14 * skill && eFrac > hpFrac * 0.9;
      final wants = _ratio >= need && ed < (early ? 450 : 700);
      engage = !hurt &&
          (wants || finish || (hitByThem && _ratio >= need - 0.25) || (hitByThem && ed < 230 && _ratio > 0.6));
      // A melee hero that cannot catch its target lets it go.
      if (engage && !finish && _giveUpTimer > 0 && enemy.id == _giveUpId) engage = false;
      flee = !engage && (hurt || hitByThem || (ed < 450 && _ratio < need - 0.42 + 0.3 * skill));
    }
    if (w.moba) return this._mobaThink(w, me, inp, team, enemy, ed, engage, flee, hpFrac);
    _engaged = engage;
    _dodge(w, me, inp);
    if (flee && enemy != null) {
      _retreat(w, me, team, enemy, ed, inp, hpFrac);
      return _finish(me, inp);
    }
    if (engage && enemy != null) {
      _fight(w, me, enemy, ed, inp, hpFrac, dt);
      // Low in a fight: drink a heal potion (a cast would cancel it).
      if (hpFrac < 0.35 && me.channel == Channel.none && me.healPotionCooldown <= 0) {
        final slot = _potionSlot(me, ConsumableEffect.heal);
        if (slot >= 0 && Items.byIndex(me.consumables[slot]).effect == ConsumableEffect.heal) {
          inp
            ..use = slot
            ..cast = -1;
        }
      } else if (me.channel == Channel.potion) {
        inp.cast = -1;
      }
      return _finish(me, inp);
    }
    _chargeTicks = 0;

    // Downed teammate: go revive.
    final downedMate = _closest(me, team.where((p) => p.alive && p.downed));
    if (downedMate != null) {
      _moveTo(w, me, inp, downedMate.x, downedMate.y, dt);
      return _finish(me, inp);
    }

    // Low and safe: recall to the base (MOBA phase), heal up, come back.
    if (w.basesOn && me.channel == Channel.none && !w.inOwnBase(me)) {
      final low = hpFrac < 0.28 + 0.17 * (1 - aggression) || (hpFrac < 0.5 && me.mana < me.maxMana * 0.15);
      if (low && (enemy == null || ed > 1000) && w.time - me.lastDamageTime > 1.2) {
        inp.recall = true;
        return _finish(me, inp);
      }
    }
    if (w.inOwnBase(me) && (hpFrac < 0.92 || me.mana < me.maxMana * 0.6) && me.channel == Channel.none) {
      return _finish(me, inp); // heal at the fountain
    }

    // Mana potion when calm and dry.
    if (me.mana < me.maxMana * 0.3 && w.time - me.lastDamageTime > 2 && me.channel == Channel.none) {
      final slot = _potionSlot(me, ConsumableEffect.mana);
      if (slot >= 0 && Items.byIndex(me.consumables[slot]).effect == ConsumableEffect.mana) {
        inp.use = slot;
        return _finish(me, inp);
      }
    }

    // Potion when calm.
    if (hpFrac < 0.7 && w.time - me.lastDamageTime > 2 && me.channel == Channel.none) {
      final slot = _potionSlot(me, hpFrac < 0.7 ? ConsumableEffect.heal : ConsumableEffect.shield);
      if (slot >= 0) {
        inp.use = slot;
        return _finish(me, inp);
      }
    }
    if (me.channel != Channel.none) return _finish(me, inp); // stand still

    if (outside || outsideNext) {
      final tx = zone.toX, ty = zone.toY;
      _setGoal(tx + rng.range(-1, 1) * zone.toR * 0.3,
          ty + rng.range(-1, 1) * zone.toR * 0.3,
          force: !_hasGoal || dist(_goalX, _goalY, tx, ty) > zone.toR);
      _moveTo(w, me, inp, _goalX, _goalY, dt);
      return _finish(me, inp);
    }

    // Stay close to the team.
    if (team.length > 1) {
      final mate = _closest(me, team.where((p) => p.active && p != me));
      if (mate != null && dist(me.x, me.y, mate.x, mate.y) > 650) {
        _moveTo(w, me, inp, mate.x, mate.y, dt);
        return _finish(me, inp);
      }
    }

    // Chest to open?
    final chest = w.chestNear(me.x, me.y);
    if (chest >= 0) {
      inp.interact = true;
      return _finish(me, inp);
    }
    // Echo stone ready next to us and enemies may be around.
    final stone = w.runestoneNear(me.x, me.y);
    if (stone >= 0 && rng.chance(0.02)) {
      inp.interact = true;
      return _finish(me, inp);
    }

    // Hurt and calm: break a sap fruit shrub (the fruits are then looted).
    if (hpFrac < 0.6 && w.map.props.isNotEmpty) {
      PropSpot? shrub;
      var sd = 650.0;
      for (final pr in w.map.props) {
        if (pr.type != PropType.sapFruit.index || w.propTimers[pr.id] > 0) continue;
        final d = dist(me.x, me.y, pr.x, pr.y);
        if (d < sd) {
          sd = d;
          shrub = pr;
        }
      }
      if (shrub != null) {
        if (sd > 70) {
          _moveTo(w, me, inp, shrub.x, shrub.y, dt);
        } else if (me.cooldowns[0] <= 0) {
          inp
            ..cast = 0
            ..aimX = shrub.x - me.x
            ..aimY = shrub.y - me.y;
        }
        return _finish(me, inp);
      }
    }

    // Écho de ralliement: go and stand on a fallen teammate's echo.
    if (w.mode.teamSize > 1) {
      for (final l in w.loot) {
        if (l.kind != LootDrop.echo || l.owner < 0) continue;
        final o = w.byId(l.owner);
        if (o == null || o.team != me.team || o.alive || o.respawnTimer > 0 || o.placement != 0 || o.rallyUsed) {
          continue;
        }
        if (dist(me.x, me.y, l.x, l.y) > 1600) continue;
        _setGoal(l.x, l.y, force: dist(_goalX, _goalY, l.x, l.y) > 10);
        _moveTo(w, me, inp, l.x, l.y, dt);
        return _finish(me, inp);
      }
    }

    // Loot / chests in sight.
    final vr = me.visionRadius;
    double bestD = vr;
    double? lx, ly;
    // Not near an enemy base: the move steering slides along the edge of its
    // reach (up to fountainRange + 190) and the bot would hover there.
    const baseShy = 190.0;
    for (final l in w.loot) {
      final d = dist(me.x, me.y, l.x, l.y);
      if (d >= bestD || !_wants(me, l)) continue;
      if (_nearEnemyBase(w, me.team, l.x, l.y, baseShy)) continue;
      bestD = d;
      lx = l.x;
      ly = l.y;
    }
    for (final ch in w.map.chests) {
      if (w.chestOpened[ch.id]) continue;
      if (_nearEnemyBase(w, me.team, ch.x, ch.y, baseShy)) continue;
      final d = dist(me.x, me.y, ch.x, ch.y);
      if (d < bestD) {
        bestD = d;
        lx = ch.x;
        ly = ch.y;
      }
    }
    if (lx != null && ly != null) {
      _setGoal(lx, ly, force: dist(_goalX, _goalY, lx, ly) > 10);
      _moveTo(w, me, inp, lx, ly, dt);
      return _finish(me, inp);
    }

    // Farm the jungle: camps nearby, epics when strong enough.
    final prey = _pickMonster(w, me, team, zone, hpFrac);
    if (prey != null) {
      _fightMonster(w, me, prey, inp, hpFrac, dt, enemy != null && ed < 1100);
      return _finish(me, inp);
    }

    // The drake comes soon: some bots go and wait at the pit.
    if (_drakeDrive && hpFrac > 0.7 && w.map.lairs.isNotEmpty) {
      for (var i = 0; i < w.map.lairs.length; i++) {
        if (!w.isDrakeLair(i)) continue;
        final t = w.epicTimerView(i);
        final l = w.map.lairs[i];
        if (t > 0 && t < 25 && dist(me.x, me.y, l.x, l.y) > 450 && me.level + _gearScore(me) * 0.5 >= 6) {
          _setGoal(l.x + 380, l.y, force: dist(_goalX, _goalY, l.x + 380, l.y) > 60);
          _moveTo(w, me, inp, _goalX, _goalY, dt);
          return _finish(me, inp);
        }
      }
    }

    // Wander inside the zone.
    _wanderTimer -= dt;
    if (!_hasGoal || _wanderTimer <= 0 || dist(me.x, me.y, _goalX, _goalY) < 60) {
      final cx = zone.shrinking || zone.phase > 0 ? zone.toX : zone.x;
      final cy = zone.shrinking || zone.phase > 0 ? zone.toY : zone.y;
      final r = (zone.shrinking || zone.phase > 0 ? zone.toR : zone.r) * 0.7;
      final a = rng.angle();
      final d = math.sqrt(rng.nextDouble()) * math.min(r, 1200);
      _setGoal(clampD(cx + math.cos(a) * d, 100, w.map.width - 100),
          clampD(cy + math.sin(a) * d, 100, w.map.height - 100),
          force: true);
      _wanderTimer = rng.range(6, 12);
    }
    _moveTo(w, me, inp, _goalX, _goalY, dt);
    HeroBots.idleCast(w, me, inp, rng);
    return _finish(me, inp);
  }

  // ----------------------------------------------------------- progression

  void _progress(Player me, PlayerInput inp) {
    if (me.skillPoints > 0) {
      if (me.canRankUp(3)) {
        inp.upgrade = 3;
      } else {
        // Lowest-ranked spell first.
        final order = [1, 2, 5]..sort((a, b) => me.rankOf(a).compareTo(me.rankOf(b)));
        for (final s in order) {
          if (me.canRankUp(s)) {
            inp.upgrade = s;
            break;
          }
        }
      }
    }
    // Shop (out of combat): follow the hero's default build.
    if (me.combatTimer <= 0 && !me.downed && rng.chance(0.25)) {
      final next = ShopItems.nextFor(_build ??= ShopItems.presetBuild(me.hero.index, me.id), me.inv, me.gold);
      if (next != null && ShopItems.costFor(next, me.inv) <= me.gold && ShopItems.canHold(next, me.inv)) {
        inp.buy = next.index + 1;
      }
    }
    if (me.augChoices.isNotEmpty && rng.chance(0.05)) {
      // Prefer stacking an augment already owned, otherwise random.
      var best = rng.nextInt(me.augChoices.length);
      var bestLvl = -1;
      for (var i = 0; i < me.augChoices.length; i++) {
        final l = me.augLevels[me.augChoices[i]];
        if (l > bestLvl && rng.chance(0.7)) {
          bestLvl = l;
          best = i;
        }
      }
      // The hero's signature augment always wins.
      for (var i = 0; i < me.augChoices.length; i++) {
        if (Items.augments[me.augChoices[i]].hero == me.hero.index) best = i;
      }
      inp.pick = best;
    }
  }

  // ---------------------------------------------------------------- jungle

  int _preyId = -1;

  /// Camp we backed off from, left alone until [_bailUntil].
  int _bailCamp = -999;
  double _bailUntil = 0;

  Monster? _pickMonster(World w, Player me, List<Player> team, ZoneState zone, double hpFrac) {
    if (w.monsters.isEmpty) return null;
    Monster? cur;
    for (final m in w.monsters) {
      if (m.id == _preyId) cur = m;
    }
    bool inZone(Monster m) => dist(m.x, m.y, zone.toX, zone.toY) < zone.toR - 80;
    // Keep fighting what we started unless very hurt.
    if (cur != null && !cur.returning && inZone(cur) && cur.team < 0) {
      final epicOk = !cur.def.epic || hpFrac > 0.3;
      // Like a player, back off a camp that is winning the race (skilled
      // bots read it sooner); the monster leashes back.
      final losing = hpFrac < 0.3 + 0.2 * skill && cur.hp / cur.maxHp > hpFrac * (1.8 - 0.6 * skill);
      if (hpFrac > 0.25 && epicOk && !losing) return cur;
      if (losing) {
        _bailCamp = cur.camp;
        _bailUntil = w.time + 20;
      }
    }
    _preyId = -1;
    if (hpFrac < 0.5) return null;
    final strength = me.level + _gearScore(me) * 0.5;
    Monster? best;
    var bestScore = double.infinity;
    for (final m in w.monsters) {
      if (m.returning || !inZone(m) || m.team >= 0) continue;
      if (m.camp == _bailCamp && w.time < _bailUntil) continue;
      final d = dist(me.x, me.y, m.x, m.y);
      final known = m.def.epic || Vision.pointVisible(team, m.x, m.y, m.def.radius);
      if (!known) continue;
      if (m.def.epic) {
        final allies = team.where((p) => p.active && dist(p.x, p.y, m.x, m.y) < 900).length;
        final drake = m.def == Monsters.wyrm;
        final need = drake && _drakeDrive ? 7 : 9;
        if (strength + allies * 2 < need || hpFrac < (drake ? 0.6 : 0.75) || d > (drake && _drakeDrive ? 3600 : 2200)) continue;
      } else if (d > me.visionRadius + 200) {
        continue;
      }
      // Prefer close and weak.
      final score = d + m.hp / m.maxHp * 200 + (m.def.epic ? 300 : 0);
      if (score < bestScore) {
        bestScore = score;
        best = m;
      }
    }
    // No monster in sight: walk to the closest living camp.
    if (best == null) {
      var cd = w.moba ? 9000.0 : 1900.0;
      int? camp;
      for (var i = 0; i < w.map.camps.length; i++) {
        if (w.campTimers[i] > 0 || (i == _bailCamp && w.time < _bailUntil)) continue;
        final c = w.map.camps[i];
        // 5v5: our side of the jungle first, the river crabs too.
        if (w.moba && w.time < 600) {
          // Team 0 holds the half below the river (y > x), team 1 the other.
          final side = (c.y - c.x).abs() < 300 ? -1 : (c.y > c.x ? 0 : 1);
          if (side >= 0 && side != me.team) continue;
        }
        if (dist(c.x, c.y, zone.toX, zone.toY) > zone.toR - 100) continue;
        final d = dist(me.x, me.y, c.x, c.y);
        if (d < cd) {
          cd = d;
          camp = i;
        }
      }
      if (camp != null) {
        final c = w.map.camps[camp];
        _setGoal(c.x, c.y, force: dist(_goalX, _goalY, c.x, c.y) > 40);
        _wanderTimer = 3;
      }
      return null;
    }
    _preyId = best.id;
    return best;
  }

  /// [watched]: an enemy hero is in sight: basics only, the spells and the
  /// mana are kept for the fight.
  void _fightMonster(World w, Player me, Monster m, PlayerInput inp, double hpFrac, double dt, bool watched) {
    final d = dist(me.x, me.y, m.x, m.y);
    final pref = math.min(math.max(me.hero.preferredRange, 90.0 + m.def.radius), 360.0);
    final dx = (m.x - me.x) / math.max(d, 1), dy = (m.y - me.y) / math.max(d, 1);
    final homeD = dist(me.x, me.y, m.homeX, m.homeY);
    final leash = GameConfig.monsterLeash + (m.def.epic ? 260 : 0) - 90;
    // Step out of epic specials.
    if (m.specialWindup > 0 && dist(me.x, me.y, m.specialX, m.specialY) < m.def.specialRadius + 40) {
      final ax = me.x - m.specialX, ay = me.y - m.specialY;
      final l = math.max(1.0, math.sqrt(ax * ax + ay * ay));
      _moveDir(w, me, inp, ax / l, ay / l);
    } else if (homeD > leash) {
      // Never pull a monster past its leash (it would reset and heal).
      _moveTo(w, me, inp, m.homeX, m.homeY, dt);
    } else if (d >
        (pref > 200
            // Never stop between the basic's reach (cast below 95 % of it)
            // and pref + 40: short ranged basics (330-380) would idle there.
            ? math.min(pref + 40, me.spellFor(0).range * me.rangeMul * 0.9)
            : me.spellFor(0).range + m.def.radius - 25)) {
      _moveTo(w, me, inp, m.x, m.y, dt);
    } else if (d < pref - 80 && pref > 200) {
      var kx = -dx, ky = -dy;
      if (dist(me.x + kx * 70, me.y + ky * 70, m.homeX, m.homeY) > leash) {
        // Kite along the leash circle instead of out of it.
        final hx = (me.x - m.homeX) / math.max(homeD, 1), hy = (me.y - m.homeY) / math.max(homeD, 1);
        final side = (-hy * kx + hx * ky) >= 0 ? 1.0 : -1.0;
        kx = -hy * side - hx * 0.25;
        ky = hx * side - hy * 0.25;
      }
      _moveDir(w, me, inp, kx, ky);
    }
    final aimX = m.x - me.x, aimY = m.y - me.y;
    // 5v5 jungler: Smite to secure the kill (buffs and epics first; a full
    // stock is spent on camps).
    if (me.hasSmite && me.smiteCharges > 0 && me.smiteCd <= 0 && d < Spells.smite.range + m.def.radius + 40) {
      final dmg = (me.smiteStacks >= 20 ? 1400.0 : (me.smiteStacks >= 8 ? 1000.0 : 600.0)) * 1.6;
      final big = m.def.epic || m.def.buff > 0;
      if (m.hp <= dmg && (big || me.smiteCharges >= 2 || m.hp > dmg * 0.6)) {
        inp
          ..cast = 4
          ..aimX = aimX
          ..aimY = aimY;
        return;
      }
    }
    if (me.windupTimer > 0 && me.windupSlot == 0) return;
    if (!watched && HeroBots.farmCast(w, me, m, inp, d)) return;
    for (final slot in const [5, 2, 1, 0]) {
      if (me.cooldownLeft(slot) > 0) continue;
      if (watched && slot != 0) continue;
      final s = me.spellFor(slot);
      if (!HeroBots.farmOk(me, s)) continue;
      final range = s.range * me.rangeMul;
      var ok = false;
      switch (s.kind) {
        case SpellKind.projectile:
        case SpellKind.volley:
        case SpellKind.cone:
          ok = d < range * 0.95;
        case SpellKind.melee:
          ok = d < s.range + m.def.radius;
        case SpellKind.blast:
        case SpellKind.rain:
          ok = d < range + s.radius * 0.4;
        default:
          ok = false;
      }
      // Save mana on small monsters.
      if (ok && slot > 0 && !m.def.epic && me.mana < me.maxMana * 0.5) ok = false;
      if (!ok) continue;
      inp.cast = slot;
      inp.aimX = aimX;
      inp.aimY = aimY;
      return;
    }
  }

  // ---------------------------------------------------------------- combat

  void _fight(World w, Player me, Player e, double d, PlayerInput inp,
      double hpFrac, double dt) {
    final hero = me.hero;
    final (evx, evy) = _vel[e.id] ?? (0.0, 0.0);

    // Movement.
    final away = hpFrac < 0.28 && e.hp / e.maxHp > hpFrac + 0.1;
    _strafeTimer -= dt;
    if (_strafeTimer <= 0) {
      _strafeTimer = rng.range(0.6, 1.6);
      _strafeDir = rng.chance(0.5) ? 1 : -1;
    }
    final dx = (e.x - me.x) / math.max(d, 1), dy = (e.y - me.y) / math.max(d, 1);
    // Melee: chasing a target that stays out of reach (kiting, faster) is
    // a lost cause without a gap closer.
    if (me.spellFor(0).kind == SpellKind.melee) {
      if (d > me.spellFor(0).range + e.radius + 60) {
        _outOfReach += dt;
      } else {
        _outOfReach = 0;
      }
      if (_outOfReach > 2.5 + aggression * 2.5 && !_gapCloserReady(me)) {
        _giveUpId = e.id;
        _giveUpTimer = 5;
        _outOfReach = 0;
      }
    }
    if (_dodgeTimer > 0) {
      _moveDir(w, me, inp, _dodgeX, _dodgeY);
      _fightCasts(w, me, e, d, inp, hpFrac, evx, evy);
      return;
    }
    // Step out of a pending enemy blast / rain (skilled bots react faster),
    // and walk out of a burning rain or trail like a player would (reaction
    // about 0.2 to 0.6 s).
    for (final a in w.areas) {
      if (a.team == me.team) continue;
      final ad = dist(me.x, me.y, a.x, a.y);
      if (ad >= a.radius + me.radius + 10) continue;
      final pending = a.delay > 0 && a.delay < a.def.delay - (0.4 - 0.2 * skill) && rng.nextDouble() < 0.2 + skill * 0.5;
      final burning = a.delay <= 0 &&
          (a.kind == AreaKind.rain || a.kind == AreaKind.trail) &&
          a.remaining > 0.4 &&
          rng.nextDouble() < 0.06 + 0.2 * skill;
      if (pending || burning) {
        final ox = (me.x - a.x) / math.max(ad, 1), oy = (me.y - a.y) / math.max(ad, 1);
        if (burning) {
          _dodgeX = ox == 0 && oy == 0 ? 1 : ox;
          _dodgeY = oy;
          _dodgeTimer = math.min(0.8, (a.radius + me.radius + 20 - ad) / math.max(1, me.moveSpeed()));
        }
        _moveDir(w, me, inp, ox == 0 && oy == 0 ? 1 : ox, oy);
        _fightCasts(w, me, e, d, inp, hpFrac, evx, evy);
        return;
      }
    }
    // Strafe out of the line of a telegraphed spell (wind-up) aimed at us.
    if (e.windupTimer > 0 && e.windupSlot >= 0) {
      final al = math.sqrt(e.windupAimX * e.windupAimX + e.windupAimY * e.windupAimY);
      if (al > 1) {
        final lx = e.windupAimX / al, ly = e.windupAimY / al;
        final rx = me.x - e.x, ry = me.y - e.y;
        final along = rx * lx + ry * ly;
        final perp = rx * -ly + ry * lx;
        final reach = e.spellFor(e.windupSlot).range + 60;
        if (along > 0 && along < reach && perp.abs() < 110 && rng.nextDouble() < 0.02 + skill * 0.08) {
          final side = perp >= 0 ? 1.0 : -1.0;
          _moveDir(w, me, inp, -ly * side, lx * side);
          _fightCasts(w, me, e, d, inp, hpFrac, evx, evy);
          return;
        }
      }
    }
    // Assassin: do not walk in visibly; open with Veil or a Kunai.
    final assassin = hero.passive.kind == PassiveKind.execute;
    final opener = me.stealthTimer > 0 || me.stepMarkTimer > 0;
    if (assassin && !opener && d > 220 && d < 560 && hpFrac > 0.4 &&
        (me.cooldownLeft(2) <= 0 || me.cooldownLeft(5) <= 0)) {
      _moveDir(w, me, inp, -dy * _strafeDir, dx * _strafeDir);
      _fightCasts(w, me, e, d, inp, hpFrac, evx, evy);
      return;
    }
    final basic = me.spellFor(0);
    final ranged = basic.kind != SpellKind.melee;
    final reach = _basicReach(me, e);
    if (away) {
      _moveDir(w, me, inp, -dx + -dy * 0.4 * _strafeDir, -dy + dx * 0.4 * _strafeDir);
    } else if (ranged) {
      // Orb-walk: be inside the reach when the attack is ready, and use the
      // time between two attacks to move: back to the edge of the reach
      // when the enemy hits from closer (melee, shorter range), sideways
      // otherwise. Never inside a melee's reach for free.
      final eb = e.spellFor(0);
      final eMelee = eb.kind == SpellKind.melee;
      final eReach = eMelee ? eb.range + me.radius + 90 : eb.range * e.rangeMul + me.radius + 40;
      final cd = me.cooldownLeft(0);
      final outrange = reach > eReach + 6;
      // Where to stand: at the edge of our reach (Kael: longshot bonus).
      final want = reach - (outrange ? 6 : 22);
      // Seconds to walk back into reach from the spot we are kiting to.
      final speed = math.max(60.0, me.moveSpeed());
      final ready = cd <= 0.06 + (1 - skill) * 0.15;
      final fleeing = evx * dx + evy * dy > 60 && e.hp / e.maxHp < hpFrac;
      if (d > reach) {
        // Chase: cut the corner on a moving target.
        if (ready || d > reach + 40 || fleeing || !outrange) {
          _moveTo(w, me, inp, e.x, e.y, dt);
        } else {
          _moveDir(w, me, inp, -dy * _strafeDir, dx * _strafeDir);
        }
      } else if (ready) {
        // The attack goes out this tick (wind-up plants the hero); drift
        // sideways meanwhile.
        _moveDir(w, me, inp, -dy * _strafeDir + dx * 0.1, dx * _strafeDir + dy * 0.1);
      } else if (d < want - 14 && (outrange || eMelee) && !fleeing) {
        // Back off between attacks, but not further than we can walk back
        // before the next attack is ready.
        final room = want - d;
        final back = room > speed * cd * 0.9 ? 0.5 : 1.0;
        _moveDir(w, me, inp, -dx * back - dy * 0.45 * _strafeDir, -dy * back + dx * 0.45 * _strafeDir);
      } else if (d > want + 10 && cd < (d - want) / speed + 0.1) {
        _moveDir(w, me, inp, dx - dy * 0.3 * _strafeDir, dy + dx * 0.3 * _strafeDir);
      } else {
        final inOut = d < want - 30 ? -0.35 : (d > want ? 0.25 : 0.0);
        _moveDir(w, me, inp, -dy * _strafeDir + dx * inOut, dx * _strafeDir + dy * inOut);
      }
    } else {
      // Melee: stick to the target (run where it is going), circle only
      // when well inside the reach.
      if (d > reach - 90) {
        final lead = clampD((d - reach) / math.max(60.0, me.moveSpeed()), 0, 0.5) * skill;
        _moveTo(w, me, inp, e.x + evx * lead, e.y + evy * lead, dt);
      } else if (d < 45) {
        _moveDir(w, me, inp, -dy * _strafeDir - dx * 0.3, dx * _strafeDir - dy * 0.3);
      } else {
        _moveDir(w, me, inp, -dy * _strafeDir + dx * 0.6, dx * _strafeDir + dy * 0.6);
      }
    }

    _fightCasts(w, me, e, d, inp, hpFrac, evx, evy);
  }

  void _fightCasts(World w, Player me, Player e, double d, PlayerInput inp, double hpFrac, double evx, double evy) {
    // A basic attack in its wind-up is committed (moving or casting would
    // cancel it for nothing): _finish keeps the button held.
    if (me.windupTimer > 0 && me.windupSlot == 0) return;
    if (_reaction > 0) return;
    if (w.moba && this._mobaSummoners(w, me, e, d, inp, hpFrac)) return;
    final dx = e.x - me.x, dy = e.y - me.y;

    // Aim with lead and error.
    double aimAt(SpellDef s, double extraDelay) {
      final t = (s.speed > 0 ? d / s.speed : 0) + extraDelay;
      return t;
    }

    (double, double) predicted(SpellDef s, [double extraDelay = 0]) {
      // Humanised aim: imperfect lead, angular spread, occasional whiff.
      final lead = (0.35 + skill * 0.55) + rng.spread() * (0.45 - skill * 0.3);
      final t = aimAt(s, extraDelay) * lead;
      var px = e.x + evx * t - me.x, py = e.y + evy * t - me.y;
      var sigma = (11 - 8 * skill) * math.pi / 180;
      if (rng.chance(0.16 - 0.1 * skill)) sigma *= 3.5; // whiff
      final a = (rng.spread() + rng.spread()) * 0.5 * sigma * 1.7;
      final ca = math.cos(a), sa = math.sin(a);
      return (px * ca - py * sa, px * sa + py * ca);
    }

    final basic = me.spellFor(0);
    _spellGap -= GameConfig.dt;
    _basicGap -= GameConfig.dt;
    // Recast (Glacius shatters his wall on the enemy).
    if (_spellGap <= 0 && me.recastSlot >= 0 && me.recastTimer > 0 && HeroBots.recast(w, me, e)) {
      inp
        ..cast = me.recastSlot
        ..aimX = dx
        ..aimY = dy;
      _spellGap = 0.15;
      return;
    }
    // A basic that is ready and kills goes first.
    final reach = _basicReach(me, e);
    final lethal = d <= reach && me.cooldownLeft(0) <= 0 && e.hp + e.shield < basic.damage * 0.8;
    // Spells first, in the hero's combo order (CC before damage), then the
    // basic attack.
    final hardCc = math.max(e.rootTimer, math.max(e.stunTimer, e.freezeTimer));
    final order = HeroBots.order(me);
    for (final slot in order) {
      if (_spellGap > 0 || lethal) break; // humans do not chain every spell on one frame
      if (slot == 4 && me.hasSmite) continue; // Smite is for monsters
      if (me.cooldownLeft(slot) > 0) continue;
      final s = me.spellFor(slot);
      if (slot != 3 && slot != 4 && me.manaCost(slot) > me.mana) continue;
      if (slot == 3 && !_ultWorth(w, me, e, d, hpFrac)) continue;
      final cc = s.effect == StatusEffect.root || s.effect == StatusEffect.stun || s.effect == StatusEffect.freeze;
      // Chain CC: the next one lands as the current one ends, not on top.
      if (cc && s.damage < e.hp) {
        final land = s.windup + s.delay + (s.speed > 0 ? d / s.speed : 0);
        if (hardCc > land + 0.3) continue;
      }
      final aim = _spellAim(w, me, e, d, s, hpFrac, predicted);
      if (aim == null) continue;

      inp.cast = slot;
      inp.aimX = aim.$1;
      inp.aimY = aim.$2;
      _chargeTicks = 0;
      _chargeGoal = 0;
      // A combo is quick for a good player, slower for a beginner.
      _spellGap = 0.15 + 0.35 * (1 - skill) + rng.range(0, 0.2);
      if (slot == 3) _ultOk = false;
      return;
    }

    // Kael-like charge: only worth it at long range or right after a dodge.
    final recentDodge = me.spellFor(2).kind == SpellKind.dash && me.cooldownLeft(2) > me.spellFor(2).cooldown - 1.2;
    if (basic.chargeable && me.cooldowns[0] <= 0 && d < basic.range * 1.2 && (d > 450 || recentDodge || _chargeTicks > 0)) {
      if (_chargeGoal == 0) _chargeGoal = 14 + rng.nextInt(12);
      if (_chargeTicks < _chargeGoal && !me.fullCharge) {
        _chargeTicks++;
        inp.charging = true;
        inp.aiming = true;
        final (ax, ay) = predicted(basic);
        inp.aimX = ax;
        inp.aimY = ay;
        return;
      }
    }

    for (final slot in const [0]) {
      if (me.cooldownLeft(slot) > 0 || _basicGap > 0) continue;
      // Only with the target in reach (nothing is gained by attacking the
      // void); the attack locks on, so it is aimed straight at the target.
      if (d > reach) continue;
      // Attack rhythm is not frame perfect.
      if (rng.chance(0.14 * (1 - skill))) {
        _basicGap = rng.range(0.05, 0.25);
        continue;
      }
      inp.cast = slot;
      inp.aimX = dx;
      inp.aimY = dy;
      _chargeTicks = 0;
      _chargeGoal = 0;
      return;
    }
  }

  // ------------------------------------------------------- human decisions

  /// Fighting strength of [p] as a player would read it: health, level,
  /// items, augments, drake buffs, ultimate up.
  double _power(Player p) {
    final hp = (p.hp + p.shield * 0.7) / p.maxHp;
    var gold = 0;
    for (final i in p.inv) {
      if (i >= 0) gold += ShopItems.byIndex(i).total;
    }
    final gear = 1 + 0.07 * (p.level - 1) + gold / 4000 + p.augmentCount * 0.03 + (p.hasDrake ? 0.08 : 0);
    return math.max(0.05, hp) * gear * (p.ult >= 100 ? 1.15 : 1.0);
  }

  /// Our side's strength around us / the enemies' around the target. Weak
  /// bots misjudge it and only count who is next to the target.
  void _assess(World w, Player me, List<Player> team, Player target) {
    _assessTimer -= GameConfig.dt;
    if (_assessTimer > 0) return;
    _assessTimer = 0.45 + rng.range(0, 0.3);
    var mine = 0.0, theirs = 0.0;
    final reach = 600 + 500 * skill;
    for (final p in w.players) {
      if (!p.alive || p.downed) continue;
      if (p.team == me.team) {
        if (dist2(p.x, p.y, me.x, me.y) < 750 * 750) mine += _power(p);
      } else if (dist2(p.x, p.y, target.x, target.y) < reach * reach && Vision.teamSees(team, me.team, p, w.map)) {
        theirs += _power(p);
      }
    }
    _ratio = mine / math.max(0.05, theirs) * math.exp(rng.spread() * (1 - skill) * 0.5);
  }

  /// Is the ultimate worth it now? Players keep it for several enemies, a
  /// kill, a close fight or to survive; beginners fire it on sight more.
  bool _ultWorth(World w, Player me, Player e, double d, double hpFrac) {
    _ultCheck -= GameConfig.dt;
    if (_ultCheck > 0) return _ultOk;
    _ultCheck = 0.35 + rng.range(0, 0.2);
    final s = me.spellFor(3);
    final eFrac = e.hp / e.maxHp;
    switch (s.kind) {
      case SpellKind.blast:
      case SpellKind.rain:
      case SpellKind.cone:
      case SpellKind.volley:
      case SpellKind.projectile:
      case SpellKind.melee:
      case SpellKind.trap:
      case SpellKind.wall:
        final r = math.max(s.radius, 200.0) * 1.1;
        var n = 0;
        for (final p in w.players) {
          if (p.alive && p.team != me.team && dist2(p.x, p.y, e.x, e.y) < r * r) n++;
        }
        _ultOk = n >= 2 ||
            eFrac < 0.45 ||
            hpFrac < 0.35 ||
            (_ratio > 0.7 && _ratio < 1.5 && eFrac < 0.75 && rng.chance(0.3 + 0.4 * skill)) ||
            rng.chance(0.5 - 0.45 * skill);
      default:
        // Utility ultimates (forms, stealth, buffs...): their own rules.
        _ultOk = true;
    }
    return _ultOk;
  }

  /// Centre distance within which our basic attack can start on [e] (and
  /// then always lands): the sim's lock reach (range + target radius + 40),
  /// less a small margin, like a player's client.
  static double _basicReach(Player me, Player e) {
    final b = me.spellFor(0);
    return b.kind == SpellKind.melee ? b.range + e.radius + 25 : b.range * me.rangeMul + e.radius + 25;
  }

  bool _gapCloserReady(Player me) {
    for (final slot in const [1, 2, 5]) {
      if (slot >= me.cooldowns.length || me.cooldownLeft(slot) > 0) continue;
      final s = me.spellFor(slot);
      if (s.kind == SpellKind.blink || (s.kind == SpellKind.dash && s.damage > 0)) return true;
    }
    return false;
  }

  /// Back off like a player: away from the enemies, towards the team or
  /// home, with an escape spell when they are close.
  void _retreat(World w, Player me, List<Player> team, Player enemy, double ed, PlayerInput inp, double hpFrac) {
    var ex = 0.0, ey = 0.0, k = 0;
    for (final p in w.players) {
      if (!p.alive || p.team == me.team || dist2(p.x, p.y, me.x, me.y) > 900 * 900) continue;
      if (!Vision.teamSees(team, me.team, p, w.map)) continue;
      ex += p.x;
      ey += p.y;
      k++;
    }
    if (k == 0) {
      ex = enemy.x;
      ey = enemy.y;
    } else {
      ex /= k;
      ey /= k;
    }
    var ax = me.x - ex, ay = me.y - ey;
    final al = math.max(1.0, math.sqrt(ax * ax + ay * ay));
    ax /= al;
    ay /= al;
    // Lean towards a teammate or the base when they are not towards the enemy.
    final mate = _closest(me, team.where((p) => p.active && p != me));
    double? hx, hy;
    if (mate != null && dist(mate.x, mate.y, me.x, me.y) < 1400) {
      hx = mate.x;
      hy = mate.y;
    } else if (w.basesOn && me.team < w.map.bases.length && w.baseActive[me.team]) {
      hx = w.map.bases[me.team].x;
      hy = w.map.bases[me.team].y;
    }
    if (hx != null && hy != null) {
      var bx = hx - me.x, by = hy - me.y;
      final bl = math.max(1.0, math.sqrt(bx * bx + by * by));
      bx /= bl;
      by /= bl;
      if (bx * ax + by * ay > -0.2) {
        ax = ax * 0.6 + bx * 0.4;
        ay = ay * 0.6 + by * 0.4;
      }
    }
    if (_dodgeTimer <= 0) _moveDir(w, me, inp, ax, ay);
    // 5v5 summoner spells on the way out (Flash, Ghost, Barrier, Heal...).
    if (w.moba && _reaction <= 0) this._mobaSummoners(w, me, enemy, ed, inp, hpFrac, fleeX: ax, fleeY: ay);
    // Escape spell when they are on us (after the usual reaction time).
    if (ed < 380 && _reaction <= 0 && rng.chance(0.08 + 0.12 * skill)) {
      for (final slot in const [2, 1, 5, 3]) {
        if (slot >= me.cooldowns.length || me.cooldownLeft(slot) > 0) continue;
        final s = me.spellFor(slot);
        final escape = s.kind == SpellKind.blink ||
            s.kind == SpellKind.stealth ||
            s.kind == SpellKind.decoy ||
            (s.kind == SpellKind.dash && (s.damage <= 0 || hpFrac < 0.3));
        if (!escape) continue;
        inp
          ..cast = slot
          ..aimX = ax * 300
          ..aimY = ay * 300;
        break;
      }
    }
    // Peel: slow / root / stun the closest pursuer on the way out.
    if (inp.cast < 0 && ed < 420 && _reaction <= 0 && enemy.canMove && rng.chance(0.1 + 0.25 * skill)) {
      for (final slot in const [5, 1, 2]) {
        if (slot >= me.cooldowns.length || me.cooldownLeft(slot) > 0 || me.manaCost(slot) > me.mana) continue;
        final s = me.spellFor(slot);
        if (s.effect == StatusEffect.none || s.effect == StatusEffect.mark || s.mech != SpellMech.none) continue;
        if (s.kind != SpellKind.projectile && s.kind != SpellKind.cone && s.kind != SpellKind.blast) continue;
        final r = s.range * me.rangeMul;
        if (ed > (s.kind == SpellKind.blast ? r + s.radius * 0.3 : r * 0.85)) continue;
        final (vx, vy) = _vel[enemy.id] ?? (0.0, 0.0);
        final t = (s.speed > 0 ? ed / s.speed : 0) + s.windup + s.delay;
        inp
          ..cast = slot
          ..aimX = enemy.x + vx * t * 0.8 - me.x
          ..aimY = enemy.y + vy * t * 0.8 - me.y;
        break;
      }
    }
    // Ranged heroes still shoot back when the target is in reach and the
    // stop costs nothing (a ranged pursuer, or a melee one still far).
    final eb = enemy.spellFor(0);
    if (inp.cast < 0 && me.spellFor(0).kind != SpellKind.melee && _reaction <= 0 && me.cooldownLeft(0) <= 0 &&
        ed < _basicReach(me, enemy) &&
        (eb.kind != SpellKind.melee || ed > eb.range + 200 || !enemy.canMove) &&
        rng.chance(0.3 * skill)) {
      inp
        ..cast = 0
        ..aimX = enemy.x - me.x
        ..aimY = enemy.y - me.y;
    }
    // Heal potion on the way out.
    if (inp.cast < 0 && hpFrac < 0.45 && me.channel == Channel.none && me.healPotionCooldown <= 0) {
      final slot = _potionSlot(me, ConsumableEffect.heal);
      if (slot >= 0 && Items.byIndex(me.consumables[slot]).effect == ConsumableEffect.heal) inp.use = slot;
    }
  }

  /// Sidestep enemy skillshots in flight once they are noticed (human
  /// reaction time; sharper bots dodge more often). Guided basics cannot be
  /// dodged.
  void _dodge(World w, Player me, PlayerInput inp) {
    if (_dodgeTimer > 0) {
      _dodgeTimer -= GameConfig.dt;
      _moveDir(w, me, inp, _dodgeX, _dodgeY);
      return;
    }
    if (_seenProj.length > 300) _seenProj.clear();
    final react = 0.22 + 0.25 * (1 - skill);
    for (final pr in w.projectiles) {
      if (pr.team == me.team || pr.guided || pr.homing >= 0 || pr.speed <= 0) continue;
      if (_seenProj.contains(pr.id)) continue;
      final rx = me.x - pr.x, ry = me.y - pr.y;
      final along = rx * pr.dirX + ry * pr.dirY;
      if (along <= 0 || along > pr.remaining + me.radius) continue;
      final perp = -rx * pr.dirY + ry * pr.dirX;
      final hitW = pr.radius + me.radius + 6;
      if (perp.abs() > hitW + 25) continue;
      if (pr.traveled / pr.speed < react) continue; // not noticed yet
      _seenProj.add(pr.id);
      final tti = along / pr.speed;
      if (tti < 0.12 || !rng.chance(0.15 + 0.55 * skill)) continue;
      final side = perp >= 0 ? 1.0 : -1.0;
      _dodgeX = -pr.dirY * side;
      _dodgeY = pr.dirX * side;
      _dodgeTimer = math.min(tti + 0.05, 0.45);
      _moveDir(w, me, inp, _dodgeX, _dodgeY);
      return;
    }
  }

  (double, double)? _spellAim(World w, Player me, Player e, double d,
      SpellDef s, double hpFrac,
      (double, double) Function(SpellDef, [double]) predicted) {
    final hero = HeroBots.aim(w, me, e, d, s, hpFrac, predicted, rng);
    if (hero != null) return hero.skip ? null : (hero.x, hero.y);
    final range = s.range * me.rangeMul;
    final dx = e.x - me.x, dy = e.y - me.y;
    switch (s.kind) {
      case SpellKind.projectile:
      case SpellKind.volley:
        if (d > range * 0.92) return null;
        if (s.effect == StatusEffect.mark && e.hp < 200) return null;
        // A very long shot (Kael's ultimate) is for a target that cannot
        // sidestep it: close enough, held, slowed, or running in a line.
        if (range > 700 && d > 620 && e.canMove && e.slowTimer <= 0 && rng.chance(0.8)) return null;
        return predicted(s, s.windup);
      case SpellKind.melee:
        if (d > s.range + e.radius) return null;
        return (dx, dy);
      case SpellKind.cone:
        if (d > range * 0.95) return null;
        return (dx, dy);
      case SpellKind.blast:
      case SpellKind.rain:
        if (d > range + s.radius * 0.4) return null;
        final (px, py) = predicted(s, s.delay);
        return (px, py);
      case SpellKind.heal:
        if (hpFrac > 0.75) return null;
        return (math.cos(me.aim), math.sin(me.aim));
      case SpellKind.wall:
        // On the enemy: it is cut off, then the wall is shattered on it.
        if (d > range + 30) return null;
        return predicted(s, 0.15);
      case SpellKind.dash:
        if (s.damage > 0) {
          if (d > range + 30 || d < 80) return null;
          return (dx, dy);
        }
        if (hpFrac < 0.4 || d < 160) return (-dx + dy * 0.5, -dy - dx * 0.5);
        if (s.trailDps > 0 && d < 260) return (dy, -dx);
        return null;
      case SpellKind.blink:
        if (me.recastSlot >= 0) return hpFrac < 0.35 ? (1, 0) : null;
        // Assassin: step behind a kunai'd target, or out when low.
        if (me.stepMarkTimer > 0) return (dx, dy);
        if (me.hero.passive.kind == PassiveKind.execute && hpFrac < 0.4) return (-dx, -dy);
        if (d < 130 || d > range + 40) return null;
        return (dx, dy);
      case SpellKind.stealth:
        // Escape tool as well: vanish when low.
        if (hpFrac < 0.35) return (-dx, -dy);
        if (d < 250 || d > 650) return null;
        return (dx, dy);
      case SpellKind.transform:
        if (d > 450 && hpFrac > 0.5) return null;
        return (dx, dy);
      case SpellKind.buff:
        if (d > 320) return null;
        return (dx, dy);
      case SpellKind.barrier:
        // Brann: the guard also empowers his next basics, so it opens the
        // melee exchange; at range it is kept for when he is being shot.
        if (d > 600 || (hpFrac > 0.85 && d > 190)) return null;
        return (dx, dy);
      case SpellKind.decoy:
        // Escape: the double runs away from the enemy; ambush: toward it.
        if (hpFrac < 0.45) return (-dx + dy * 0.6, -dy - dx * 0.6);
        if (d > 480) return null;
        return (dx, dy);
      case SpellKind.trap:
        if (d > range) return null;
        return predicted(s, s.delay + 0.3);
      case SpellKind.smoke:
        // On the enemy: blinded, it loses us at range.
        if (d > 480) return null;
        return (dx, dy);
    }
  }

  // ------------------------------------------------------------ navigation

  void _setGoal(double x, double y, {bool force = false}) {
    if (!force && _hasGoal) return;
    _goalX = x;
    _goalY = y;
    _hasGoal = true;
    _repath = 0;
  }

  void _moveTo(World w, Player me, PlayerInput inp, double gx, double gy, double dt) {
    final grid = NavGrid.of(w.map);
    _repath -= dt;
    final goalMoved = _path.isEmpty ||
        dist(_path[_path.length - 2], _path[_path.length - 1], gx, gy) > 80;
    if (_repath <= 0 || goalMoved) {
      _repath = 0.8 + rng.range(0, 0.4);
      if (grid.lineClear(me.x, me.y, gx, gy, me.radius - 4)) {
        _path = [gx, gy];
      } else {
        _path = grid.findPath(me.x, me.y, gx, gy) ?? [gx, gy];
      }
      _pathIdx = 0;
    }
    // Skip reached / visible waypoints.
    while (_pathIdx < _path.length - 2) {
      final nx = _path[_pathIdx + 2], ny = _path[_pathIdx + 3];
      if (dist(me.x, me.y, _path[_pathIdx], _path[_pathIdx + 1]) < 30 ||
          grid.lineClear(me.x, me.y, nx, ny, me.radius - 6)) {
        _pathIdx += 2;
      } else {
        break;
      }
    }
    final tx = _path[_pathIdx], ty = _path[_pathIdx + 1];
    _moveDir(w, me, inp, tx - me.x, ty - me.y);
  }

  void _moveDir(World w, Player me, PlayerInput inp, double x, double y) {
    final l = math.sqrt(x * x + y * y);
    if (l < 1e-3) return;
    var mx = x / l, my = y / l;
    // Avoid walking out of the zone while fighting.
    final z = w.zone;
    final nx = me.x + mx * 60, ny = me.y + my * 60;
    if (!w.moba && dist(nx, ny, z.x, z.y) > z.r - 30 && dist(me.x, me.y, z.x, z.y) < z.r) {
      final zx = z.x - me.x, zy = z.y - me.y;
      final zl = math.max(1.0, math.sqrt(zx * zx + zy * zy));
      mx = mx * 0.3 + zx / zl * 0.7;
      my = my * 0.3 + zy / zl * 0.7;
    }
    if (_unstuck > 0) {
      mx = math.cos(_unstuckAngle);
      my = math.sin(_unstuckAngle);
    }
    // Walk around enemy bases (barrier + fountain) in the MOBA phase.
    if (w.basesOn) {
      // (5v5 included: the enemy fountain kills.)
      for (final b in w.map.bases) {
        if (b.id == me.team || b.id >= w.baseActive.length || !w.baseActive[b.id]) continue;
        final bx = me.x - b.x, by = me.y - b.y;
        final bd = math.sqrt(bx * bx + by * by);
        const keep = GameConfig.fountainRange + 70;
        if (bd > keep + 120 || bd < 1) continue;
        final ox = bx / bd, oy = by / bd;
        final into = -(mx * ox + my * oy); // > 0: heading toward the base
        if (bd < GameConfig.fountainRange + 30) {
          // Inside the fountain's reach: straight out.
          mx = ox;
          my = oy;
        } else if (bd < keep && into > -0.2) {
          mx = ox * 0.8 + mx * 0.2;
          my = oy * 0.8 + my * 0.2;
        } else if (into > 0) {
          // Slide along the edge instead of walking in.
          final side = (-oy * mx + ox * my) >= 0 ? 1.0 : -1.0;
          mx = -oy * side;
          my = ox * side;
        }
      }
    }
    inp.moveX = mx;
    inp.moveY = my;
  }

  PlayerInput _finish(Player me, PlayerInput inp) {
    const dt = GameConfig.dt;
    final moving = inp.moveX * inp.moveX + inp.moveY * inp.moveY > 0.1;
    if (moving && me.canMove && me.dashTimer <= 0) {
      if (dist(me.x, me.y, _lastX, _lastY) < me.moveSpeed() * dt * 0.25) {
        _stuck += dt;
      } else {
        _stuck = 0;
      }
    } else {
      _stuck = 0;
    }
    if (_unstuck > 0) _unstuck -= dt;
    if (_stuck > 0.4) {
      _stuck = 0;
      _unstuck = 0.35;
      _unstuckAngle = rng.angle();
      _repath = 0;
    }
    _lastX = me.x;
    _lastY = me.y;
    // A started basic attack is finished: releasing the button while moving
    // would cancel the wind-up (the hero is planted during it anyway).
    if (me.windupTimer > 0 && me.windupSlot == 0 && inp.cast < 0 && inp.use < 0 && !inp.recall) {
      inp
        ..cast = 0
        ..aimX = me.windupAimX
        ..aimY = me.windupAimY;
    }
    inp.quantize();
    return inp;
  }

  // ---------------------------------------------------------------- helpers

  void _trackVelocities(World w) {
    for (final p in w.players) {
      final last = _lastPos[p.id];
      if (last != null) {
        final vx = (p.x - last.$1) / GameConfig.dt;
        final vy = (p.y - last.$2) / GameConfig.dt;
        final old = _vel[p.id] ?? (vx, vy);
        _vel[p.id] = (old.$1 * 0.7 + vx * 0.3, old.$2 * 0.7 + vy * 0.3);
      }
      _lastPos[p.id] = (p.x, p.y);
    }
  }

  Player? _closest(Player me, Iterable<Player> list) {
    Player? best;
    var bd = double.infinity;
    for (final p in list) {
      final d = dist2(me.x, me.y, p.x, p.y);
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  int _potionSlot(Player me, ConsumableEffect pref) {
    var any = -1;
    for (var i = 0; i < me.consumables.length; i++) {
      final c = me.consumables[i];
      if (c < 0) continue;
      final item = Items.byIndex(c);
      if (item.effect == pref) return i;
      if (item.effect == ConsumableEffect.shield && me.shield < me.maxShield * 0.5) {
        any = i;
      }
    }
    return any;
  }

  List<int>? _build;

  /// Strength estimate: levels, item gold, signature (2 levels = outgeared).
  int _gearScore(Player p) {
    var g = 0;
    for (final i in p.inv) {
      if (i >= 0) g += ShopItems.byIndex(i).total;
    }
    return 2 * p.level + g ~/ 250 + p.augmentCount;
  }

  bool _wants(Player me, LootDrop l) {
    if (l.kind == LootDrop.echo) return me.echoSpell < 0;
    if (l.kind == LootDrop.fruit) return me.hp < me.maxHp * 0.92 || me.mana < me.maxMana * 0.5;
    if (l.kind == LootDrop.orb || l.kind == LootDrop.gold) return true;
    final item = Items.byIndex(l.index);
    if (item.isAugment) return me.augLevels[item.aug] < Items.maxAugLevel;
    if (item.isConsumable) return me.consumables.contains(-1);
    return me.equipTier(item.category) < item.tier;
  }
}
