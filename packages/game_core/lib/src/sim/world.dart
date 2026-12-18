import 'dart:math' as math;

import '../data/config.dart';
import '../data/heroes.dart';
import '../data/items.dart';
import '../data/shop.dart';
import '../data/moba.dart';
import '../data/monsters.dart';
import '../data/props.dart';
import '../data/spells.dart';
import '../map/game_map.dart';
import '../util/geom.dart';
import 'vision.dart';
import '../util/rng.dart';
import 'collider.dart';
import 'entities.dart';
import 'events.dart';
import 'hero_mech.dart';
import 'input.dart';
import 'player_sim.dart';

part 'world_bases.dart';
part 'world_heroes.dart';
part 'world_jungle.dart';
part 'world_moba.dart';
part 'world_moba_epic.dart';
part 'world_props.dart';

/// Authoritative simulation of a match. Deterministic for a given seed and
/// input sequence.
class World implements CastSink {
  static const double dt = GameConfig.dt;

  final GameMap map;
  final GameMode mode;
  final int seed;
  final Rng rng;

  int tick = 0;
  double time = -GameConfig.startCountdown;

  final List<Player> players = [];
  final Map<int, Player> _byId = {};
  final List<Projectile> projectiles = [];
  final List<AreaEffect> areas = [];
  final List<IceWall> walls = [];
  final List<TempBush> tempBushes = [];
  final List<Decoy> decoys = [];
  final List<LootDrop> loot = [];
  late final List<bool> chestOpened;
  final Map<int, double> runestoneCooldown = {};
  final ZoneState zone = ZoneState();
  final List<GameEvent> events = [];
  late final SimCollider collider;

  int _nextId = 1;
  bool ended = false;
  int winnerTeam = -1;
  double _zoneAcc = 0;

  /// Tutorial switches: no shrinking zone, no victory check.
  bool zoneEnabled = true;
  bool endless = false;

  /// Tutorial: this player never drops below 1 HP (-1 = nobody).
  int protectedId = -1;

  /// Jungle camps and epic monsters (off in the tutorial).
  bool jungleEnabled = true;

  /// Team bases (barrier, fountain, recall); off in the tutorial and in
  /// mechanics tests.
  bool basesEnabled = true;

  /// Training ground: these players are dummies that never die (they reset),
  /// and with [trainingNoCooldowns] the others cast without cooldowns or mana.
  final Set<int> trainingDummies = {};
  bool trainingNoCooldowns = false;
  final List<Monster> monsters = [];

  /// Seconds before each camp (re)spawns (<= 0: alive).
  late final List<double> campTimers;

  /// Seconds before each epic lair spawns its monster (<= 0: alive / waiting).
  late final List<double> epicTimers;
  final List<_Bolt> _bolts = [];

  /// Map props: regrowth countdown (0 = ripe), crystal fuse and its owner.
  late final List<double> propTimers;
  late final List<double> propFuse;
  late final List<int> propFuseOwner;
  final List<RevealZone> reveals = [];
  final List<ProbeWave> probes = [];

  /// Wind runes: time before each player can be launched again.
  final Map<int, double> runeCooldown = {};
  final Map<int, Set<int>> _dashHits = {};

  /// New heroes' world state (see world_heroes.dart).
  final _HeroState _heroes = _HeroState();

  /// Bases (see world_bases.dart): base i belongs to team i and is active
  /// when that team has players; fountain shot timers; drake progress.
  late final List<bool> baseActive = List.filled(map.bases.length, false);
  late final List<double> _fountainTimers = List.filled(map.bases.length, 0);
  bool _basesWereOn = false;

  /// Drakes spawned so far (0..3); teams that killed one (in order).
  int drakeSpawns = 0;
  bool _drakeWarned = false;
  final List<int> drakeKills = [];
  /// Heroes fighting the current drake (hit it or were hit by it), and those
  /// who died during that fight (no bonus for them).
  final Set<int> drakeFighters = {}, drakeFallen = {};

  /// The drake pit (map centre) is the wyrm-type lair.
  bool isDrakeLair(int i) => map.lairs[i].type == 1;

  /// Distance of the bases from the centre (jungle rings).
  double get baseRing => map.bases.isEmpty
      ? map.width / 2 - GameConfig.baseEdgeMargin
      : dist(map.bases[0].x, map.bases[0].y, map.centerX, map.centerY);

  /// Epic timer as shown to clients: 0 = up, else seconds before it comes
  /// (a very large value: no more drake).
  double epicTimerView(int i) {
    if (!isDrakeLair(i)) return math.max(0, epicTimers[i]);
    if (monsters.any((m) => m.camp == -1 - i)) return 0;
    return epicTimers[i] > 0 ? epicTimers[i] : 99999;
  }

  World({required this.map, required this.mode, required this.seed})
      : rng = Rng(seed ^ 0x5EED) {
    chestOpened = List.filled(map.chests.length, false);
    collider = SimCollider(map, walls);
    for (final id in map.runestones) {
      runestoneCooldown[id] = 0;
    }
    zone.phases = mode.zonePhases;
    _initZone();
    _spawnGroundLoot();
    campTimers = List.filled(map.camps.length, 0.01);
    propTimers = List.filled(map.props.length, 0);
    propFuse = List.filled(map.props.length, 0);
    propFuseOwner = List.filled(map.props.length, -1);
    epicTimers = [
      for (final l in map.lairs)
        GameConfig.epicFirstSpawn[l.type % GameConfig.epicFirstSpawn.length] * mode.pace
    ];
    if (map.isMoba) this._mobaInit();
  }

  /// 5v5 arena (lanes, minions, structures) instead of a battle royale.
  bool get moba => map.isMoba;
  final _MobaState _moba = _MobaState();
  final _MobaEpics _epics = _MobaEpics();

  /// 5v5: is this structure spot destroyed? / base turret respawn timer /
  /// plates left / waves sent / nexus shield left (0..1).
  bool towerDown(int spot) => _moba.down.length > spot && _moba.down[spot];
  double baseTurretRespawn(int spot) => _moba.respawn.length > spot ? _moba.respawn[spot] : 0;
  bool towerDisarmed(Monster m) => m.tower >= 0 && _moba.disarmed.length > m.tower && _moba.disarmed[m.tower];
  int platesLeft(int spot) => _moba.plates.length > spot ? _moba.plates[spot] : 0;
  int get wavesSent => _moba.waves;
  double nexusShieldLeft(int team, double maxHp) =>
      math.max(0.0, maxHp * MobaConfig.nexusShield(time) - _moba.shieldUsed[team]) / maxHp;

  /// 5v5: what a team's minions and structures see (x, y, radius triples).
  List<double> mobaEyes(int team) => this._mobaEyes(team);

  /// 5v5: can this structure be damaged now (the one before it fell)?
  bool structureVulnerable(Monster m) => this._structureVulnerable(m);

  bool get started => time >= 0;
  Player? byId(int id) => _byId[id];
  int nextId() => _nextId++;

  // ================================================================ setup

  Player addPlayer(String name, int team, HeroDef hero, {bool isBot = false}) {
    final id = players.length;
    final members = players.where((p) => p.team == team).length;
    final spawnCount = map.spawns.length ~/ 2;
    final step = math.max(1, spawnCount ~/ math.max(1, mode.teamCount));
    final si = spawnCount == 0
        ? 0
        : mode.teamCount <= spawnCount
        ? (team * spawnCount ~/ math.max(1, mode.teamCount)) % spawnCount
        : (team * step) % spawnCount;
    var x = team < map.bases.length ? map.bases[team].x : map.spawns[si * 2],
        y = team < map.bases.length ? map.bases[team].y : map.spawns[si * 2 + 1];
    if (team < baseActive.length) {
      baseActive[team] = true;
      collider.activeBases = baseActive;
      // Around the fountain, on the side of the map centre.
      final a = math.atan2(map.centerY - y, map.centerX - x) + (members - (mode.teamSize - 1) / 2) * 0.75;
      x += math.cos(a) * 110;
      y += math.sin(a) * 110;
    } else if (members > 0) {
      final a = members * tau / 4;
      x += math.cos(a) * 70;
      y += math.sin(a) * 70;
    }
    final (px, py) = map.pushOut(x, y, hero.radius);
    final p = Player(
        id: id,
        name: name,
        team: team,
        hero: hero,
        x: px,
        y: py,
        isBot: isBot);
    if (moba) {
      p
        ..useRules(Levels.moba)
        ..gold = MobaConfig.startGold;
    }
    p.aim = math.atan2(map.centerY - py, map.centerX - px);
    players.add(p);
    _byId[id] = p;
    return p;
  }

  /// Ground loot: gold piles and a few potions (power comes from the shop).
  void _spawnGroundLoot() {
    final spots = map.lootSpots.length ~/ 2;
    final step = math.max(1, (spots / GameConfig.groundLootSpots).ceil());
    for (var k = rng.nextInt(step); k < spots; k += step) {
      final x = map.lootSpots[k * 2], y = map.lootSpots[k * 2 + 1];
      // Gold piles only: no consumables in the game any more.
      final g = GameConfig.goldPileMin + rng.nextInt(GameConfig.goldPileMax - GameConfig.goldPileMin + 1);
      loot.add(LootDrop(nextId(), LootDrop.gold, g, x, y));
    }
  }

  /// Gold to [p] (and [share] of it to teammates near [p]).
  void _grantGold(Player p, double amount, {double share = 0}) {
    if (amount <= 0) return;
    p.gold += amount;
    if (share <= 0 || mode.teamSize <= 1) return;
    for (final o in players) {
      if (o == p || o.team != p.team || !o.active) continue;
      if (dist2(o.x, o.y, p.x, p.y) > sqr(GameConfig.assistRange)) continue;
      o.gold += amount * share;
    }
  }

  /// Shop purchase (or sale) from [PlayerInput.buy]; out of combat only.
  void _shop(Player p, int code) {
    // Also while waiting to respawn (the natural moment to shop).
    if (code == 0 || !started || ended || p.downed || (!p.alive && !p.respawning)) return;
    if (code < 0) {
      final slot = -code - 1;
      if (slot >= ShopItems.slots || p.inv[slot] < 0) return;
      if (moba && p.alive && !inOwnBase(p)) return;
      final d = ShopItems.byIndex(p.inv[slot]);
      p.inv[slot] = -1;
      p.gold += (d.total * ShopItems.sellRefund).roundToDouble();
      p.refreshItems();
      // Hunter trophy stacks belong to the trophy.
      if (p.items.trophyStacks <= 0) p.trophyPower = 0;
      p.hp = math.min(p.hp, p.maxHp);
      return;
    }
    if (p.alive && p.combatTimer > 0 && !inOwnBase(p)) return;
    // 5v5: the shop is at the fountain (or while dead), as on Wild Rift.
    if (moba && p.alive && !inOwnBase(p)) return;
    // No consumables in the shop any more.
    if (code == ShopItems.buyHeal || code == ShopItems.buyShield) return;
    final i = code - 1;
    if (!ShopItems.valid(i)) return;
    final d = ShopItems.all[i];
    final cost = ShopItems.costFor(d, p.inv);
    if (p.gold < cost || !ShopItems.canHold(d, p.inv)) return;
    final hpFrac = p.hp / math.max(1, p.maxHp);
    // Consume owned components, then place the item.
    for (final comp in d.components) {
      final k = p.inv.indexOf(comp.index);
      if (k >= 0) p.inv[k] = -1;
    }
    p.inv[p.inv.indexOf(-1)] = i;
    p.gold -= cost;
    final before = p.maxHp;
    p.refreshItems();
    // New max HP comes in full (Wild Rift): keep the missing HP.
    p.hp = math.min(p.maxHp, p.hp + math.max(0.0, p.maxHp - before));
    if (p.maxHp < before) p.hp = math.min(p.hp, p.maxHp * hpFrac + 1);
    events.add(GameEvent(EventType.itemBought, a: p.id, x: p.x, y: p.y, extra: i + 1));
  }

  /// Éclat de translocation: blink toward the aim.
  void _itemActive(Player p, double ax, double ay) {
    if (!p.items.blink || p.blinkCooldown > 0 || !p.canAct || !started || ended) return;
    final l = math.sqrt(ax * ax + ay * ay);
    final nx = l > 1e-3 ? ax / l : math.cos(p.aim), ny = l > 1e-3 ? ay / l : math.sin(p.aim);
    final d = math.min(ShopItems.blinkRange, l > 1e-3 ? math.max(80.0, l) : ShopItems.blinkRange);
    final fx = p.x, fy = p.y;
    final (x, y) = map.pushOut(p.x + nx * d, p.y + ny * d, p.radius);
    p
      ..x = x
      ..y = y
      ..blinkCooldown = ShopItems.blinkCooldown;
    events.add(GameEvent(EventType.blink, a: p.id, x: fx, y: fy, x2: x, y2: y));
  }

  // ================================================================ tick

  /// Clears the events of the previous tick. Call before applying inputs.
  void beginTick() => events.clear();

  void applyInput(Player p, PlayerInput input) {
    if (trainingNoCooldowns && !trainingDummies.contains(p.id)) {
      for (var i = 0; i < p.cooldowns.length; i++) {
        p.cooldowns[i] = 0;
      }
      p
        ..mana = p.maxMana
        ..ult = 100
        ..probeCooldown = 0;
    }
    final pick = input.pick >= 0 && input.pick < p.augChoices.length ? p.augChoices[input.pick] : -1;
    if (input.buy != 0) _shop(p, input.buy);
    if (input.use == PlayerInput.itemActive) _itemActive(p, input.aimX, input.aimY);
    if (input.recall) this._startRecall(p);
    collider
      ..team = p.team
      ..basesOn = basesOn;
    PlayerSim.step(p, input, collider, this, started: started && !ended);
    collider.team = -2;
    if (input.probe && input.cast < 0 && started && !ended) _launchProbe(p, input.aimX, input.aimY);
    if (p.pingCooldown > 0) p.pingCooldown -= dt;
    if (input.ping > 0 && input.ping <= 4 && p.pingCooldown <= 0 && p.alive) {
      p.pingCooldown = 0.8;
      events.add(GameEvent(EventType.teamPing, a: p.id, x: input.pingX, y: input.pingY, extra: input.ping, value: p.team.toDouble()));
    }
    // 5v5 surrender vote (5 yes / start, 6 no).
    if (moba && (input.ping == 5 || input.ping == 6)) this._mobaVote(p, input.ping == 5);
    if (pick >= 0 && p.augChoices.isEmpty) {
      events.add(GameEvent(EventType.augPicked,
          a: p.id, x: p.x, y: p.y, extra: pick, value: p.augLevels[pick].toDouble()));
    }
  }

  /// Echo probe: a wave along the aim that crosses the whole map, leaving a
  /// short trail of reveal zones (no damage).
  void _launchProbe(Player p, double ax, double ay) {
    if (!p.canAct || p.probeCooldown > 0) return;
    final l = math.sqrt(ax * ax + ay * ay);
    final dx = l < 1 ? math.cos(p.aim) : ax / l, dy = l < 1 ? math.sin(p.aim) : ay / l;
    p.probeCooldown = GameConfig.probeCooldown * (1 - p.augValue(Items.relicWatcher));
    probes.add(ProbeWave(nextId(), p.team, p.id, p.x, p.y, dx, dy));
    events.add(GameEvent(EventType.probeCast, a: p.id, x: p.x, y: p.y, value: math.atan2(dy, dx), extra: p.team));
  }

  void _updateProbes() {
    for (var i = probes.length - 1; i >= 0; i--) {
      final w = probes[i];
      final step = GameConfig.probeSpeed * dt;
      w
        ..x += w.dirX * step
        ..y += w.dirY * step
        ..toNextZone -= step
        ..traveled += step;
      if (w.toNextZone <= 0) {
        w.toNextZone = GameConfig.probeZoneSpacing;
        reveals.add(RevealZone(w.team, w.x, w.y, GameConfig.probeZoneRadius, GameConfig.probeRevealTime, kind: 1));
      }
      if (w.traveled > GameConfig.probeRange ||
          w.x < -200 ||
          w.y < -200 ||
          w.x > map.width + 200 ||
          w.y > map.height + 200) {
        probes.removeAt(i);
      }
    }
  }

  /// Advances everything that is not driven by player input.
  void update() {
    if (started && !ended) {
      _updateProjectiles();
      _updateProbes();
      _updateDecoys();
      if (moba) this._updateMoba();
      if (jungleEnabled) this._updateJungle();
      if (map.props.isNotEmpty) this._updateProps();
      this._updateReveals();
      _updateAreas();
      _updateWalls();
      _updateStatuses();
      _updateChannels();
      this._updateBases();
      this._updateHeroes();
      if (zoneEnabled) _updateZone();
      _updateImmolate();
      _updatePickups();
      _updateDowned();
      this._updateProgression();
      _updateLives();
      if (!endless) _checkWin();
    }
    tick++;
    time += dt;
  }

  // ================================================================ casts

  /// Spell whose "empowered basic" bonus applies to the hits being resolved
  /// right now (-1 none): one charge is spent per swing / projectile, then
  /// every target of that swing gets the bonus.
  int _empowerNow = -1;

  int _takeEmpower(Player p) {
    if (p.empowerCharges <= 0 || p.empowerTimer <= 0 || p.empowerSpell < 0) return -1;
    p.empowerCharges--;
    final s = p.empowerSpell;
    // A frenzy (Kael's Roulade) keeps running after its empowered shot.
    if (p.empowerCharges <= 0 && Spells.byIndex(s).frenzyTime <= 0) p.empowerTimer = 0;
    return s;
  }

  @override
  void onCast(Player p, CastInfo c) {
    final spell = c.spell;
    final emp = c.slot == 0 ? _takeEmpower(p) : -1;
    events.add(GameEvent(EventType.cast,
        a: p.id,
        x: c.originX,
        y: c.originY,
        x2: c.targetX,
        y2: c.targetY,
        value: c.angle,
        extra: spell.index));
    if (spell == Spells.smite) {
      this._mobaSmite(p, c.targetX, c.targetY);
      return;
    }
    if (moba && (c.slot == 4 || c.slot == 6) && this._mobaSummoner(p, c)) return;
    final mul = p.damageMulFor(spell, basic: c.slot == 0) * p.rankMul(c.slot);
    if (p.items.spellblade > 0 && Player.isSpell(c.slot)) p.spellbladeTimer = 3;
    if (this._heroCast(p, c, mul, emp)) return;
    switch (spell.kind) {
      case SpellKind.projectile:
        _spawnProjectile(p, spell, c.dirX, c.dirY, mul, c.charge, c.seq);
        if (emp >= 0) projectiles.last.empower = emp;
        if (c.slot == 0) {
          final pr = projectiles.last;
          _lockBasic(p, pr, c.angle);
          if (pr.homing >= 0 && !HeroMech.special(pr.def)) {
            pr
              ..guided = true
              ..speed = math.max(pr.speed, GameConfig.guidedSpeed);
          }
        }
      case SpellKind.volley:
        final n = math.max(1, spell.count);
        for (var i = 0; i < n; i++) {
          final a = c.angle + (n == 1 ? 0 : -spell.angle / 2 + spell.angle * i / (n - 1));
          _spawnProjectile(p, spell, math.cos(a), math.sin(a), mul, 0, c.seq);
        }
      case SpellKind.melee:
        var range = spell.range;
        var dmg = spell.damage * mul;
        if (c.empowered) {
          range *= p.hero.passive.c;
          dmg += p.hero.passive.b * mul;
          events.add(GameEvent(EventType.runeStrike,
              a: p.id, x: p.x, y: p.y, value: c.angle));
        }
        _empowerNow = emp;
        // Basic attack locked at the wind-up: the hit lands on that target
        // if it is still within reach (no whiff on a dodge step).
        if (c.slot == 0 && !c.empowered && p.basicTarget >= 0 && _meleeCommit(p, spell, dmg, range)) {
          _empowerNow = -1;
          this._propsCone(p, c.angle, spell.angle, range);
          break;
        }
        // Wild Rift: a basic attack hits one target. Without a lock, the
        // closest enemy in reach (a hero before a monster); only the
        // passive-empowered strike (Brann's runes) hits all around.
        final single = c.slot == 0 && !c.empowered;
        Player? one;
        if (single) {
          var bd = double.infinity;
          for (final t in players) {
            if (!_isEnemy(p, t) || !inCone(p.x, p.y, c.angle, spell.angle, range, t.x, t.y, t.radius)) continue;
            final d = dist2(p.x, p.y, t.x, t.y);
            if (d < bd) {
              bd = d;
              one = t;
            }
          }
        }
        for (final t in players) {
          if (!_isEnemy(p, t)) continue;
          if (single && t != one) continue;
          if (!inCone(p.x, p.y, c.angle, spell.angle, range, t.x, t.y, t.radius)) {
            continue;
          }
          final dealt = _hit(p, t, spell, dmg);
          // Melee "contact" effect (e.g. a slow) so close fighters can stick.
          if (spell.effect != StatusEffect.none) {
            _applyEffect(p, t, spell.effect, spell.effectPower, spell.effectDuration);
          }
          if (c.empowered) _applyEffect(p, t, StatusEffect.stun, 0, p.hero.passive.a);
          if (spell.lifeSteal > 0 && dealt > 0) _heal(p, dealt * spell.lifeSteal);
          events.add(GameEvent(EventType.hit,
              a: t.id, x: t.x, y: t.y, extra: spell.index));
        }
        if (!single) {
          this._monstersCone(p, c.angle, spell.angle, range, dmg, spell, basic: c.slot == 0);
        } else if (one == null) {
          this._monsterClosestInCone(p, c.angle, spell.angle, range, dmg, spell);
        }
        _empowerNow = -1;
        this._propsCone(p, c.angle, spell.angle, range);
      case SpellKind.cone:
        for (final t in players) {
          if (!_isEnemy(p, t)) continue;
          if (!inCone(p.x, p.y, c.angle, spell.angle, spell.range * p.rangeMul,
              t.x, t.y, t.radius)) {
            continue;
          }
          _hit(p, t, spell, spell.damage * mul);
          _applyEffect(p, t, spell.effect, spell.effectPower, spell.effectDuration);
          events.add(GameEvent(EventType.hit,
              a: t.id, x: t.x, y: t.y, extra: spell.index));
        }
        this._monstersCone(p, c.angle, spell.angle, spell.range * p.rangeMul, spell.damage * mul, spell);
        this._propsCone(p, c.angle, spell.angle, spell.range * p.rangeMul);
      case SpellKind.blast:
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.blast,
            x: c.targetX,
            y: c.targetY,
            radius: spell.radius,
            delay: spell.delay,
            remaining: spell.delay,
            duration: spell.delay,
            damage: spell.damage * mul));
      case SpellKind.rain:
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.rain,
            x: c.targetX,
            y: c.targetY,
            radius: spell.radius,
            delay: spell.delay,
            remaining: spell.duration + spell.delay,
            duration: spell.duration + spell.delay,
            damage: spell.damage * mul));
      case SpellKind.heal:
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.heal,
            x: c.targetX,
            y: c.targetY,
            radius: spell.radius,
            delay: 0,
            remaining: spell.duration,
            duration: spell.duration,
            damage: spell.amount));
        if (spell.bushRadius > 0) {
          tempBushes.add(TempBush(nextId(), p.id, c.targetX, c.targetY,
              spell.bushRadius, spell.bushDuration));
        }
      case SpellKind.wall:
        final px = -c.dirY, py = c.dirX;
        final half = spell.length / 2;
        final w = IceWall(
            id: nextId(),
            owner: p.id,
            team: p.team,
            x1: c.targetX - px * half,
            y1: c.targetY - py * half,
            x2: c.targetX + px * half,
            y2: c.targetY + py * half,
            radius: spell.radius,
            remaining: spell.duration);
        walls.add(w);
        if (p.recastSlot == c.slot) p.recastRef = w.id;
      case SpellKind.dash:
        _dashHits[p.id] = <int>{};
      case SpellKind.blink:
        events.add(GameEvent(EventType.blink,
            a: p.id, x: c.originX, y: c.originY, x2: p.x, y2: p.y));
      case SpellKind.transform:
        events.add(GameEvent(EventType.transform, a: p.id, x: p.x, y: p.y));
      case SpellKind.decoy:
        decoys.add(Decoy(
            id: nextId(),
            owner: p.id,
            team: p.team,
            x: c.originX,
            y: c.originY,
            dirX: c.dirX,
            dirY: c.dirY,
            speed: spell.range / spell.amount,
            remaining: spell.amount,
            hp: p.hp,
            maxHp: p.maxHp));
      case SpellKind.trap:
        final mine = [
          for (final a in areas)
            if (a.owner == p.id && a.kind == AreaKind.trap) a
        ];
        if (mine.length >= spell.count) areas.remove(mine.first);
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.trap,
            x: c.targetX,
            y: c.targetY,
            radius: spell.radius,
            delay: spell.delay,
            remaining: spell.duration,
            duration: spell.duration,
            damage: spell.damage * mul));
      case SpellKind.smoke:
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.smoke,
            x: c.targetX,
            y: c.targetY,
            radius: spell.radius,
            delay: spell.delay,
            remaining: spell.duration + spell.delay,
            duration: spell.duration + spell.delay,
            damage: 0));
      case SpellKind.stealth:
      case SpellKind.buff:
      case SpellKind.barrier:
        break;
    }
  }

  // ================================================================ decoys

  void _updateDecoys() {
    for (var i = decoys.length - 1; i >= 0; i--) {
      final d = decoys[i];
      final owner = _byId[d.owner]!;
      d.remaining -= dt;
      if (d.speed > 0) {
        final ex = d.dirX * d.speed * dt, ey = d.dirY * d.speed * dt;
        final (nx, ny) = collider.resolve(d.x + ex, d.y + ey, owner.radius);
        if (dist(d.x, d.y, nx, ny) < math.sqrt(ex * ex + ey * ey) * 0.3) {
          d.speed = 0;
        }
        d.x = nx;
        d.y = ny;
      }
      var trigger = d.remaining <= 0;
      if (!trigger) {
        for (final t in players) {
          if (!t.active || t.team == d.team) continue;
          if (dist2(d.x, d.y, t.x, t.y) < sqr(70 + t.radius)) {
            trigger = true;
            break;
          }
        }
      }
      if (trigger) _shatterDecoy(i);
    }
  }

  void _shatterDecoy(int index) {
    final d = decoys.removeAt(index);
    final owner = _byId[d.owner]!;
    final spell = Spells.mirage;
    events.add(GameEvent(EventType.decoyShatter,
        a: d.owner, x: d.x, y: d.y, value: spell.radius));
    for (final t in players) {
      if (!_isEnemy(owner, t)) continue;
      if (dist2(d.x, d.y, t.x, t.y) > sqr(spell.radius + t.radius)) continue;
      final sig = owner.has(Items.sigVesper);
      _hit(owner, t, spell, spell.damage * owner.damageMulFor(spell) * (sig ? 1.6 : 1));
      _applyEffect(owner, t, spell.effect, spell.effectPower * (sig ? 1.4 : 1), spell.effectDuration);
    }
  }

  @override
  void onRecast(Player p, int slot, SpellDef spell, double fromX, double fromY) {
    if (spell.kind == SpellKind.blink) {
      events.add(GameEvent(EventType.blink,
          a: p.id, x: fromX, y: fromY, x2: p.x, y2: p.y));
      return;
    }
    if (spell.kind == SpellKind.wall) {
      final idx = walls.indexWhere((w) => w.id == p.recastRef);
      if (idx < 0) return;
      final w = walls.removeAt(idx);
      events.add(GameEvent(EventType.wallShatter,
          a: p.id, x: w.x1, y: w.y1, x2: w.x2, y2: w.y2));
      for (final t in players) {
        if (!_isEnemy(p, t)) continue;
        if (segPointDist2(w.x1, w.y1, w.x2, w.y2, t.x, t.y) <=
            sqr(spell.recastRadius + t.radius)) {
          _hit(p, t, spell, spell.recastDamage * p.damageMulFor(spell, base: spell.recastDamage));
        }
      }
    }
  }

  @override
  void onDashStep(Player p, double fromX, double fromY) {
    final spell = Spells.byIndex(p.dashSpell);
    if (spell.trailDps > 0) {
      p.trailAcc += dist(fromX, fromY, p.x, p.y);
      if (p.trailAcc >= 30 || p.dashTimer <= 0) {
        p.trailAcc = 0;
        areas.add(AreaEffect(
            id: nextId(),
            owner: p.id,
            team: p.team,
            spell: spell.index,
            kind: AreaKind.trail,
            x: p.x,
            y: p.y,
            radius: spell.radius,
            delay: 0,
            remaining: spell.trailDuration,
            duration: spell.trailDuration,
            damage: spell.trailDps * p.damageMulFor(spell, base: spell.trailDps, hits: 3)));
      }
    }
    if (spell.damage > 0) {
      final hits = _dashHits.putIfAbsent(p.id, () => <int>{});
      for (final t in players) {
        if (!_isEnemy(p, t) || hits.contains(t.id)) continue;
        if (dist2(p.x, p.y, t.x, t.y) <= sqr(spell.radius + t.radius)) {
          hits.add(t.id);
          _hit(p, t, spell, spell.damage * p.damageMulFor(spell));
          _applyEffect(p, t, spell.effect, spell.effectPower, spell.effectDuration);
          events.add(GameEvent(EventType.hit,
              a: t.id, x: t.x, y: t.y, extra: spell.index));
        }
      }
      for (final m in List.of(monsters)) {
        if (hits.contains(m.id)) continue;
        if (dist2(p.x, p.y, m.x, m.y) <= sqr(spell.radius + m.radius)) {
          hits.add(m.id);
          this._hitMonster(p, m, spell.damage * p.damageMulFor(spell), spell);
        }
      }
    }
  }

  @override
  void onInteract(Player p) {
    // Closest closed chest in range.
    var best = -1;
    var bestD = GameConfig.chestRange;
    for (final ch in map.chests) {
      if (chestOpened[ch.id]) continue;
      final d = dist(p.x, p.y, ch.x, ch.y);
      if (d < bestD) {
        bestD = d;
        best = ch.id;
      }
    }
    if (best >= 0) {
      p.channel = Channel.chest;
      p.channelTime = 0;
      p.channelTotal = GameConfig.chestOpenTime;
      p.channelRef = best;
      return;
    }
    final stone = runestoneNear(p.x, p.y);
    if (stone >= 0) {
      p.channel = Channel.runestone;
      p.channelTime = 0;
      p.channelTotal = GameConfig.runestoneChannel;
      p.channelRef = stone;
    }
  }

  /// Ready echo stone in interaction range, or -1.
  int runestoneNear(double x, double y) {
    for (final id in map.runestones) {
      if ((runestoneCooldown[id] ?? 0) > 0) continue;
      if (map.obstacle(id).distTo(x, y) <= GameConfig.chestRange - 20) return id;
    }
    return -1;
  }

  /// Closed chest in interaction range, or -1.
  int chestNear(double x, double y) {
    for (final ch in map.chests) {
      if (!chestOpened[ch.id] &&
          dist(x, y, ch.x, ch.y) < GameConfig.chestRange) {
        return ch.id;
      }
    }
    return -1;
  }

  void _spawnProjectile(Player p, SpellDef spell, double dx, double dy,
      double mul, double charge, int seq) {
    final range = spell.range * p.rangeMul * (1 + charge * spell.chargeRange);
    projectiles.add(Projectile(
      id: nextId(),
      owner: p.id,
      team: p.team,
      spell: spell.index,
      x: p.x + dx * (p.radius * 0.8),
      y: p.y + dy * (p.radius * 0.8),
      dirX: dx,
      dirY: dy,
      speed: spell.speed * (1 + charge * 0.3),
      radius: spell.radius * (1 + charge * 0.4),
      remaining: range,
      damage: spell.damage * mul * (1 + charge * spell.chargeDamage),
      castSeq: seq,
      pierce: spell.pierce || (spell.chargeable && charge >= 1),
      maxHits: spell.pierce ? 99 : (spell.chargeable && charge >= 1 ? 2 : 1),
    ));
  }

  /// Rikko: the bolt bounces from the target ([fromId]) to the closest other
  /// enemy of the same kind nearby, guided, for a share of the damage.
  void _ricochet(Player owner, Projectile pr, double x, double y, int fromId, bool monster) {
    final ps = owner.hero.passive;
    var best = ps.c * ps.c;
    var to = -1;
    if (monster) {
      for (final m in monsters) {
        if (m.id == fromId || m.hp <= 0 || m.returning) continue;
        final d = dist2(x, y, m.x, m.y);
        if (d < best) {
          best = d;
          to = m.id;
        }
      }
    } else {
      for (final t in players) {
        if (t.id == fromId || !_isEnemy(owner, t) || (t.stealthed && !_teamSees(owner.team, t))) continue;
        final d = dist2(x, y, t.x, t.y);
        if (d < best) {
          best = d;
          to = t.id;
        }
      }
    }
    if (to < 0) return;
    final p2 = Projectile(
      id: nextId(),
      owner: owner.id,
      team: owner.team,
      spell: pr.spell,
      x: x,
      y: y,
      dirX: pr.dirX,
      dirY: pr.dirY,
      speed: GameConfig.guidedSpeed,
      radius: pr.radius,
      remaining: ps.c + 200,
      damage: pr.damage * (ps.b + (owner.has(Items.sigRikko) ? 0.3 : 0)),
      castSeq: pr.castSeq,
      pierce: false,
      maxHits: 1,
    )
      ..homing = to
      ..homingMonster = monster
      ..guided = true
      ..bounced = 1;
    projectiles.add(p2);
  }

  /// Melee basic on the target locked at the wind-up: it always lands
  /// (Wild Rift) unless the target died, vanished or flashed beyond the
  /// leash. Returns false (the regular swing then applies) in that case.
  bool _meleeCommit(Player p, SpellDef spell, double dmg, double range) {
    final id = p.basicTarget;
    p.basicTarget = -1;
    if (p.basicTargetMonster) {
      for (final m in monsters) {
        if (m.id != id || m.hp <= 0) continue;
        if (dist(p.x, p.y, m.x, m.y) > range + m.radius + GameConfig.meleeCommitLeeway + GameConfig.basicLeash) {
          return false;
        }
        p.aim = math.atan2(m.y - p.y, m.x - p.x);
        this._hitMonster(p, m, dmg, spell, basic: true);
        events.add(GameEvent(EventType.hit, a: -1, x: m.x, y: m.y, extra: spell.index));
        return true;
      }
      return false;
    }
    final t = _byId[id];
    if (t == null || !_isEnemy(p, t)) return false;
    // Vanished into stealth during the wind-up: the lock is lost.
    if (t.stealthed && !_teamSees(p.team, t)) return false;
    if (dist(p.x, p.y, t.x, t.y) > range + t.radius + GameConfig.meleeCommitLeeway + GameConfig.basicLeash) {
      return false;
    }
    p.aim = math.atan2(t.y - p.y, t.x - p.x);
    final dealt = _hit(p, t, spell, dmg);
    if (spell.effect != StatusEffect.none) {
      _applyEffect(p, t, spell.effect, spell.effectPower, spell.effectDuration);
    }
    if (spell.lifeSteal > 0 && dealt > 0) _heal(p, dealt * spell.lifeSteal);
    events.add(GameEvent(EventType.hit, a: t.id, x: t.x, y: t.y, extra: spell.index));
    return true;
  }

  /// Reach of [p]'s basic attack for the wind-up lock (centre to edge).
  double _basicReach(Player p) {
    final spell = p.spellFor(0);
    final melee = spell.kind == SpellKind.melee;
    return spell.range * (melee ? 1 : p.rangeMul) + (melee ? GameConfig.meleeCommitLeeway : 40);
  }

  /// What a basic attack aimed at [angle] goes for: a hero or monster aimed
  /// at, else a prop aimed at, else (Wild Rift tap) the best hero or monster
  /// anywhere in reach, else any prop in reach. Returns (id, monster, prop):
  /// id -1 with prop >= 0 for a prop, both -1 for nothing.
  (int, bool, int) _basicPick(Player p, double angle) {
    final melee = p.spellFor(0).kind == SpellKind.melee;
    final reach = _basicReach(p);
    final cone = melee ? GameConfig.meleeLockAngle : GameConfig.basicLockAngle;
    final aimed = _pickBasicTarget(p, angle, reach, cone);
    if (aimed.$1 >= 0) return (aimed.$1, aimed.$2, -1);
    final prop = _basicProp(p, angle, cone);
    if (prop >= 0) return (-1, false, prop);
    final any = _pickBasicTarget(p, angle, reach, math.pi);
    if (any.$1 >= 0) return (any.$1, any.$2, -1);
    return (-1, false, _basicProp(p, angle, math.pi));
  }

  /// Ripe prop in basic reach within [maxDev] of the aim (closest to it), or -1.
  int _basicProp(Player p, double angle, double maxDev) {
    final reach = _basicReach(p);
    final props = map.props;
    var best = -1;
    var bestDev = maxDev;
    for (var i = 0; i < props.length; i++) {
      final pr = props[i];
      if (pr.type == PropType.windRune.index || propTimers[i] > 0) continue;
      if (dist(p.x, p.y, pr.x, pr.y) > reach + Props.radius[pr.type]) continue;
      final dev = wrapAngle(math.atan2(pr.y - p.y, pr.x - p.x) - angle).abs();
      if (dev <= bestDev) {
        bestDev = dev;
        best = i;
      }
    }
    return best;
  }

  /// Is the basic-attack lock of [p] still good: target alive, seen and not
  /// beyond the leash (a flash gets away, a step does not)?
  bool _basicLockValid(Player p) {
    final id = p.basicTarget;
    if (id < 0) return false;
    final leash = _basicReach(p) + GameConfig.basicLeash;
    if (p.basicTargetMonster) {
      for (final m in monsters) {
        if (m.id != id) continue;
        return m.hp > 0 && dist(p.x, p.y, m.x, m.y) <= leash + m.radius;
      }
      return false;
    }
    final t = _byId[id];
    if (t == null || !t.alive || !_isEnemy(p, t)) return false;
    if (t.stealthed && !_teamSees(p.team, t)) return false;
    return dist(p.x, p.y, t.x, t.y) <= leash + t.radius;
  }

  @override
  bool onBasicWindup(Player p, double aimX, double aimY) {
    final l = math.sqrt(aimX * aimX + aimY * aimY);
    final angle = l >= 1 ? math.atan2(aimY, aimX) : p.aim;
    final (id, mon, prop) = _basicPick(p, angle);
    p
      ..basicTarget = id
      ..basicTargetMonster = mon;
    return id >= 0 || prop >= 0;
  }

  @override
  bool onBasicRelease(Player p) {
    final angle = p.aim;
    var prop = -1;
    if (!_basicLockValid(p)) {
      final (id, mon, pr) = _basicPick(p, angle);
      p
        ..basicTarget = id
        ..basicTargetMonster = mon;
      prop = pr;
    }
    double tx, ty;
    if (p.basicTarget >= 0) {
      if (p.basicTargetMonster) {
        final m = monsters.firstWhere((m) => m.id == p.basicTarget);
        tx = m.x;
        ty = m.y;
      } else {
        final t = _byId[p.basicTarget]!;
        tx = t.x;
        ty = t.y;
      }
    } else {
      if (prop < 0) return false;
      tx = map.props[prop].x;
      ty = map.props[prop].y;
    }
    // Face what is attacked (the cast reads this aim).
    final dx = tx - p.x, dy = ty - p.y;
    if (dx * dx + dy * dy >= 1) {
      p
        ..windupAimX = dx
        ..windupAimY = dy
        ..aim = math.atan2(dy, dx);
    }
    return true;
  }

  void _lockBasic(Player p, Projectile pr, double angle) {
    // Locked at the start of the wind-up: keep that target if still valid.
    if (p.basicTarget >= 0) {
      final ok = p.basicTargetMonster
          ? monsters.any((m) => m.id == p.basicTarget && m.hp > 0)
          : (_byId[p.basicTarget]?.alive ?? false);
      if (ok) {
        pr
          ..homing = p.basicTarget
          ..homingMonster = p.basicTargetMonster;
        p.basicTarget = -1;
        return;
      }
    }
    final (id, mon) = _pickBasicTarget(p, angle, pr.remaining + 40, GameConfig.basicLockAngle);
    pr
      ..homing = id
      ..homingMonster = mon;
  }

  /// Does [team] see [t]? Only that team's heroes look (with every player
  /// as a viewer, a stealthed target would always see itself).
  bool _teamSees(int team, Player t) =>
      Vision.teamSees([for (final o in players) if (o.team == team) o], team, t, map);

  (int, bool) _pickBasicTarget(Player p, double angle, double reach, double maxDev) {
    var best = -1, bestMon = false;
    var bestScore = double.infinity;
    for (final t in players) {
      if (!t.alive || t.team == p.team) continue;
      final d = dist(p.x, p.y, t.x, t.y);
      if (d > reach + t.radius) continue;
      final dev = wrapAngle(math.atan2(t.y - p.y, t.x - p.x) - angle).abs();
      if (dev > maxDev) continue;
      if (t.stealthed && !_teamSees(p.team, t)) continue;
      final score = dev * 400 + d * 0.2 - 15;
      if (score < bestScore) {
        bestScore = score;
        best = t.id;
      }
    }
    {
      for (final m in monsters) {
        if (m.hp <= 0 || (m.team >= 0 && m.team == p.team)) continue;
        final d = dist(p.x, p.y, m.x, m.y);
        if (d > reach + m.radius) continue;
        final dev = wrapAngle(math.atan2(m.y - p.y, m.x - p.x) - angle).abs();
        if (dev > maxDev) continue;
        final score = dev * 400 + d * 0.2;
        if (score < bestScore) {
          bestScore = score;
          best = m.id;
          bestMon = true;
        }
      }
    }
    return (best, bestMon);
  }

  void _steerHoming(Projectile pr) {
    double? tx, ty;
    if (pr.homingMonster) {
      for (final m in monsters) {
        if (m.id == pr.homing && m.hp > 0) {
          tx = m.x;
          ty = m.y;
          break;
        }
      }
    } else {
      final t = _byId[pr.homing];
      if (t != null && t.alive) {
        tx = t.x;
        ty = t.y;
      }
    }
    if (tx == null || ty == null) {
      pr.homing = -1;
      return;
    }
    final d = dist(pr.x, pr.y, tx, ty);
    if (d < 1) return;
    if (pr.guided) {
      // A launched basic always reaches its target (Wild Rift), even into
      // stealth; only a teleport-scale jump loses it.
      if (d > GameConfig.guidedLoseRange) {
        pr
          ..homing = -1
          ..guided = false;
        return;
      }
    } else if (d > pr.remaining + 260) {
      // Flashed/dashed far away: the attack is lost.
      pr.homing = -1;
      return;
    }
    pr
      ..dirX = (tx - pr.x) / d
      ..dirY = (ty - pr.y) / d
      ..remaining = math.max(pr.remaining, d + 30);
  }

  // ================================================================ systems

  void _updateProjectiles() {
    for (var i = projectiles.length - 1; i >= 0; i--) {
      final pr = projectiles[i];
      if (pr.homing >= 0 && pr.bounced == 0) _steerHoming(pr);
      if (HeroMech.special(pr.def)) {
        if (this._stepHeroProjectile(pr)) projectiles.removeAt(i);
        continue;
      }
      final stepLen = pr.speed * dt;
      final n = math.max(1, (stepLen / 12).ceil());
      final sub = stepLen / n;
      var dead = false;
      for (var s = 0; s < n && !dead; s++) {
        pr.x += pr.dirX * sub;
        pr.y += pr.dirY * sub;
        pr.remaining -= sub;
        pr.traveled += sub;
        final guided = pr.guided && pr.homing >= 0;
        if (!guided &&
            (map.circleBlocked(pr.x, pr.y, pr.radius * 0.5) ||
                collider.wallAt(pr.x, pr.y, pr.radius * 0.5) != null)) {
          events.add(GameEvent(EventType.projectileEnd,
              x: pr.x, y: pr.y, extra: pr.spell));
          dead = true;
          break;
        }
        if (map.bases.isNotEmpty && this._barrierStops(pr.x, pr.y, pr.radius, pr.team)) {
          events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell));
          dead = true;
          break;
        }
        final owner = _byId[pr.owner]!;
        // Wild Rift: a basic attack needs a target in reach; one fired at
        // nothing (or whose target got away) only breaks map props.
        final stray = !guided && _isBasic(owner, pr.def) && pr.bounced == 0;
        for (final t in players) {
          if (stray) break;
          if (!t.alive || t.team == pr.team || pr.hits.contains(t.id)) continue;
          // Frontal barrier.
          if (t.barrierTimer > 0 && !t.downed) {
            final d = dist(pr.x, pr.y, t.x, t.y);
            if (d <= t.radius + 34 + pr.radius) {
              final a = math.atan2(pr.y - t.y, pr.x - t.x);
              if (wrapAngle(a - t.aim).abs() <= Spells.bulwark.angle / 2) {
                events.add(GameEvent(EventType.blockProjectile,
                    a: t.id, x: pr.x, y: pr.y));
                _gainRune(t);
                dead = true;
                break;
              }
            }
          }
          // A guided basic only hits its own target (a barrier still blocks it).
          if (guided && (pr.homingMonster || t.id != pr.homing)) continue;
          if (dist2(pr.x, pr.y, t.x, t.y) > sqr(t.radius + pr.radius)) continue;
          if (pr.def.kind == SpellKind.volley) {
            if (t.volleySeq != pr.castSeq || t.volleyOwner != pr.owner) {
              t
                ..volleySeq = pr.castSeq
                ..volleyOwner = pr.owner
                ..volleyHits = 0;
            }
            if (t.volleyHits >= 3) continue; // point-blank volleys cap at 3 arrows
            t.volleyHits++;
          }
          var dmg = pr.damage;
          final passive = owner.hero.passive;
          if (passive.kind == PassiveKind.longshot && pr.traveled >= passive.a) {
            dmg *= 1 + passive.b;
          }
          final spell = pr.def;
          _empowerNow = pr.empower;
          _hit(owner, t, spell, dmg);
          _empowerNow = -1;
          final bonus = spell.effect == StatusEffect.root && owner.has(Items.sigSylve) ? 0.4 : 0.0;
          _applyEffect(owner, t, spell.effect, spell.effectPower, spell.effectDuration + bonus);
          if (guided && _isBasic(owner, spell) && pr.bounced == 0) {
            owner.basicStreak++;
            if (owner.has(Items.sigKael) && owner.basicStreak % 5 == 0) _applyEffect(owner, t, StatusEffect.root, 0, 0.5);
            if (passive.kind == PassiveKind.ricochet && owner.basicStreak % passive.a.round() == 0) {
              _ricochet(owner, pr, t.x, t.y, t.id, false);
            }
          }
          if (identical(spell, Spells.zenithArrow) || spell.id == Spells.zenithArrow.id) {
            t.teamReveal[owner.team] = 4;
          }
          if (spell.id == Spells.voidKunai.id) {
            owner
              ..stepMarkTarget = t.id
              ..stepMarkTimer = 3;
          }
          events.add(GameEvent(EventType.hit,
              a: t.id, x: pr.x, y: pr.y, extra: pr.spell));
          if (pr.pierce && pr.hits.length + 1 < pr.maxHits) {
            pr.hits.add(t.id);
            // Through its locked target: flies on straight (else it would
            // keep circling a target it can no longer hit).
            if (!pr.homingMonster && pr.homing == t.id) {
              pr
                ..homing = -1
                ..guided = false;
            }
          } else {
            dead = true;
            break;
          }
        }
        if (!dead && !stray && monsters.isNotEmpty) {
          // Reverse index loop: a kill removes only the monster just hit, so
          // no per-sub-step copy of the list is needed.
          for (var mi = monsters.length - 1; mi >= 0; mi--) {
            if (mi >= monsters.length) continue;
            final m = monsters[mi];
            if (pr.hits.contains(m.id)) continue;
            if (guided && (!pr.homingMonster || m.id != pr.homing)) continue;
            // 5v5: own minions / structures let it through; spells pass over
            // structures (only basics and minions damage them).
            if (m.team >= 0 && (m.team == pr.team || (m.def.isStructure && !_isBasic(owner, pr.def)))) continue;
            if (dist2(pr.x, pr.y, m.x, m.y) > sqr(m.radius + pr.radius)) continue;
            var dmg = pr.damage;
            final passive = owner.hero.passive;
            if (passive.kind == PassiveKind.longshot && pr.traveled >= passive.a) {
              dmg *= 1 + passive.b;
            }
            _empowerNow = pr.empower;
            this._hitMonster(owner, m, dmg, pr.def, basic: pr.def.index == owner.hero.basic.index);
            _empowerNow = -1;
            if (guided && _isBasic(owner, pr.def) && pr.bounced == 0 && passive.kind == PassiveKind.ricochet &&
                ++owner.basicStreak % passive.a.round() == 0) {
              _ricochet(owner, pr, m.x, m.y, m.id, true);
            }
            events.add(GameEvent(EventType.hit, a: -1, x: pr.x, y: pr.y, extra: pr.spell));
            if (pr.pierce) {
              pr.hits.add(m.id);
              if (pr.homingMonster && pr.homing == m.id) {
                pr
                  ..homing = -1
                  ..guided = false;
              }
            } else {
              dead = true;
              break;
            }
          }
        }
        if (!dead && map.props.isNotEmpty && this._propsProjectile(owner, pr.x, pr.y, pr.radius, pr.dirX, pr.dirY)) {
          events.add(GameEvent(EventType.projectileEnd, x: pr.x, y: pr.y, extra: pr.spell));
          if (!pr.pierce) dead = true;
        }
        if (!dead) {
          for (var k = 0; k < decoys.length; k++) {
            final d = decoys[k];
            if (d.team == pr.team) continue;
            if (dist2(pr.x, pr.y, d.x, d.y) > sqr(26 + pr.radius)) continue;
            events.add(GameEvent(EventType.projectileEnd,
                x: pr.x, y: pr.y, extra: pr.spell));
            _shatterDecoy(k);
            dead = true;
            break;
          }
        }
        if (!dead && pr.remaining <= 0) {
          events.add(GameEvent(EventType.projectileEnd,
              x: pr.x, y: pr.y, extra: pr.spell, value: 1));
          dead = true;
        }
      }
      if (dead) projectiles.removeAt(i);
    }
  }

  void _updateAreas() {
    for (var i = areas.length - 1; i >= 0; i--) {
      final a = areas[i];
      final owner = _byId[a.owner]!;
      final spell = a.def;
      if (a.delay > 0) {
        a.delay -= dt;
        a.remaining -= dt;
        if (a.delay > 0) continue;
        if (a.kind == AreaKind.blast && this._heroBlast(a, owner)) {
          areas.removeAt(i);
          continue;
        }
        if (a.kind == AreaKind.blast) {
          events.add(GameEvent(EventType.explosion,
              x: a.x, y: a.y, value: a.radius, extra: a.spell));
          for (final t in players) {
            if (!_isEnemy(owner, t)) continue;
            if (dist2(a.x, a.y, t.x, t.y) > sqr(a.radius + t.radius)) continue;
            _hit(owner, t, spell, a.damage);
            _applyEffect(owner, t, spell.effect, spell.effectPower, spell.effectDuration);
          }
          this._monstersCircle(owner, a.x, a.y, a.radius, a.damage, spell);
          this._propsCircle(owner, a.x, a.y, a.radius);
          areas.removeAt(i);
          continue;
        }
      } else {
        a.remaining -= dt;
      }
      a.tickTimer -= dt;
      if (a.tickTimer <= 0) {
        switch (a.kind) {
          case AreaKind.rain:
            if (this._heroRainTick(a, owner)) break;
            a.tickTimer += spell.tick;
            for (var k = 0; k < 3; k++) {
              final ang = rng.angle();
              final d = math.sqrt(rng.nextDouble()) * a.radius * 0.9;
              events.add(GameEvent(EventType.meteor,
                  x: a.x + math.cos(ang) * d, y: a.y + math.sin(ang) * d));
            }
            for (final t in players) {
              if (!_isEnemy(owner, t)) continue;
              if (dist2(a.x, a.y, t.x, t.y) > sqr(a.radius + t.radius)) continue;
              _hit(owner, t, spell, a.damage);
            }
            this._monstersCircle(owner, a.x, a.y, a.radius, a.damage, spell);
            this._propsCircle(owner, a.x, a.y, a.radius);
          case AreaKind.trail:
            const interval = 0.25;
            a.tickTimer += interval;
            for (final t in players) {
              if (!_isEnemy(owner, t)) continue;
              if (dist2(a.x, a.y, t.x, t.y) > sqr(a.radius + t.radius * 0.5)) {
                continue;
              }
              _hit(owner, t, spell, a.damage * interval);
            }
            this._monstersCircle(owner, a.x, a.y, a.radius, a.damage * interval, spell);
          case AreaKind.heal:
            a.tickTimer += spell.tick;
            for (final t in players) {
              if (!t.active || t.team != a.team) continue;
              if (dist2(a.x, a.y, t.x, t.y) > sqr(a.radius + t.radius)) continue;
              _heal(t, a.damage * spell.tick);
            }
          case AreaKind.trap:
            a.tickTimer = 0;
            if (this._heroTrapTick(a, owner)) break;
            for (final t in players) {
              if (!t.active || t.team == a.team) continue;
              if (dist2(a.x, a.y, t.x, t.y) > sqr(a.radius + t.radius * 0.5)) {
                continue;
              }
              events.add(GameEvent(EventType.trapTrigger,
                  a: t.id, b: owner.id, x: a.x, y: a.y, value: a.radius));
              _hit(owner, t, spell, a.damage);
              _applyEffect(owner, t, spell.effect, spell.effectPower, spell.effectDuration);
              t.teamReveal[owner.team] = 3;
              a.remaining = 0;
              break;
            }
          case AreaKind.smoke:
          case AreaKind.blast:
            a.tickTimer = 99;
        }
      }
      if (a.remaining <= 0) {
        this._heroAreaEnd(a, owner);
        areas.removeAt(i);
      }
    }
  }

  void _updateWalls() {
    for (var i = walls.length - 1; i >= 0; i--) {
      walls[i].remaining -= dt;
      if (walls[i].remaining <= 0) walls.removeAt(i);
    }
    for (var i = tempBushes.length - 1; i >= 0; i--) {
      tempBushes[i].remaining -= dt;
      if (tempBushes[i].remaining <= 0) tempBushes.removeAt(i);
    }
    for (final id in map.runestones) {
      final cd = runestoneCooldown[id] ?? 0;
      if (cd > 0) runestoneCooldown[id] = cd - dt;
    }
  }

  void _updateStatuses() {
    for (final p in players) {
      if (!p.alive) continue;
      if (p.slowTimer > 0) p.slowTimer -= dt;
      if (p.rootTimer > 0) p.rootTimer -= dt;
      if (p.freezeTimer > 0) p.freezeTimer -= dt;
      if (p.stunTimer > 0) p.stunTimer -= dt;
      if (p.silenceTimer > 0) p.silenceTimer -= dt;
      if (p.burnGate > 0) p.burnGate -= dt;
      if (p.meteorBurnGate > 0) p.meteorBurnGate -= dt;
      if (p.chillGate > 0) p.chillGate -= dt;
      if (p.chillImmune > 0) p.chillImmune -= dt;
      if (p.runeGate > 0) p.runeGate -= dt;
      if (p.wardCooldown > 0) p.wardCooldown -= dt;
      if (p.blinkCooldown > 0) p.blinkCooldown -= dt;
      if (p.itemShieldCooldown > 0) p.itemShieldCooldown -= dt;
      if (p.openerCd > 0) p.openerCd -= dt;
      if (p.spellbladeTimer > 0) p.spellbladeTimer -= dt;
      if (p.tormentCd > 0) p.tormentCd -= dt;
      if (p.spellBurnTimer > 0) {
        p.spellBurnTimer -= dt;
        p.spellBurnTick += dt;
        if (p.spellBurnTick >= 0.5) {
          p.spellBurnTick -= 0.5;
          final src = _byId[p.spellBurnSrc];
          if (src != null && src.items.spellBurn > 0) {
            _damage(src, p, p.maxHp * src.items.spellBurn * 0.5 / GameConfig.heroDamageScale, -6, passive: true);
          }
        }
        if (!p.alive) continue;
      }

      if (p.burnStacks > 0) {
        p.burnTimer -= dt;
        p.burnTick += dt;
        if (p.burnTick >= 0.5) {
          p.burnTick -= 0.5;
          final src = _byId[p.burnOwner];
          final dps = Heroes.pyra.passive.a * p.burnStacks;
          _damage(src, p, dps * 0.5 * (src?.damageMul ?? 1), -2, passive: true);
        }
        if (p.burnTimer <= 0) {
          p.burnStacks = 0;
          p.burnTick = 0;
        }
      }
      if (p.chillStacks > 0) {
        p.chillTimer -= dt;
        if (p.chillTimer <= 0) p.chillStacks = 0;
      }
      if (p.markTimer > 0) {
        p.markTimer -= dt;
        if (p.markTimer <= 0 && p.markOwner >= 0) {
          final src = _byId[p.markOwner];
          final m = Spells.mark;
          // The stored damage was already scaled when it was dealt.
          final dmg = m.amount * (src?.damageMulFor(m) ?? 1) + p.markStored * m.amount2;
          p.markOwner = -1;
          p.markStored = 0;
          events.add(GameEvent(EventType.markDetonate, a: p.id, x: p.x, y: p.y));
          if (p.alive) _damage(src, p, dmg, m.index, passive: true);
        }
      }
      if (p.teamReveal.isNotEmpty) {
        p.teamReveal.updateAll((k, v) => v - dt);
        p.teamReveal.removeWhere((k, v) => v <= 0);
      }

      // Bush membership.
      var patch = map.bushAt(p.x, p.y);
      if (patch < 0) {
        for (final b in tempBushes) {
          if (dist2(p.x, p.y, b.x, b.y) < b.r * b.r * 0.85) {
            patch = b.patch;
            break;
          }
        }
      }
      p.bushPatch = patch;

      // Smoke clouds.
      var smoke = -1;
      for (final a in areas) {
        if (a.kind != AreaKind.smoke || a.delay > 0) continue;
        if (dist2(p.x, p.y, a.x, a.y) < a.radius * a.radius) {
          smoke = a.team;
          if (smoke == p.team) break;
        }
      }
      p.smokeTeam = smoke;

      if (p.active) {
        if (patch >= 0 && p.hero.passive.kind == PassiveKind.sap) {
          final inCombat = time - p.lastDamageTime < GameConfig.outOfCombatDelay;
          if (!inCombat) p.hp = math.min(p.maxHp, p.hp + p.maxHp * p.hero.passive.a * dt);
        }
        // Umbra's Shadow Step target (behind the kunai'd enemy).
        if (p.stepMarkTimer > 0) {
          final t = _byId[p.stepMarkTarget];
          if (t == null || !t.alive) {
            p.stepMarkTimer = 0;
          } else {
            final back = t.radius + p.radius + 14;
            final (bx, by) = map.pushOut(t.x - math.cos(t.aim) * back, t.y - math.sin(t.aim) * back, p.radius);
            p
              ..stepMarkX = bx
              ..stepMarkY = by;
          }
        }
        p.ult = math.min(100, p.ult + p.ultRate * dt);
        if (p.hp < p.maxHp) {
          final calm = time - p.lastDamageTime;
          var regen = 0.0;
          if (calm > GameConfig.hpRegenDelay) regen += p.maxHp * GameConfig.hpRegenRate;
          if (p.hasDrakeTier(3)) regen += p.maxHp * GameConfig.drakeSoulRegen;
          if (calm > GameConfig.outOfCombatDelay) regen += p.augValue(Items.augRegen) + p.items.regenOutOfCombat;
          if (regen > 0) p.hp = math.min(p.maxHp, p.hp + regen * dt);
        }
      }
    }
  }

  void _updateChannels() {
    for (final p in players) {
      if (!p.active || p.channel == Channel.none) continue;
      p.channelTime += dt;
      if (p.channelTime < p.channelTotal) continue;
      final kind = p.channel;
      p.channel = Channel.none;
      switch (kind) {
        case Channel.potion:
          final slot = p.channelRef;
          if (slot < 0 || slot >= p.consumables.length) break;
          final idx = p.consumables[slot];
          if (idx < 0) break;
          final item = Items.byIndex(idx);
          p.consumables[slot] = -1;
          if (item.effect == ConsumableEffect.heal) {
            p.healPotionCooldown = GameConfig.healPotionCooldown;
            _heal(p, item.value);
          } else if (item.effect == ConsumableEffect.shield) {
            final cap = math.max(p.maxShield, item.value);
            p.shield = math.min(cap, p.shield + item.value);
          } else if (item.effect == ConsumableEffect.mana) {
            p.mana = math.min(p.maxMana, p.mana + item.value);
          }
          events.add(GameEvent(EventType.consume, a: p.id, x: p.x, y: p.y, extra: idx));
        case Channel.chest:
          _openChest(p.channelRef);
        case Channel.runestone:
          _activateRunestone(p, p.channelRef);
        case Channel.recall:
          this._finishRecall(p);
      }
    }
  }

  void _openChest(int id) {
    if (id < 0 || id >= chestOpened.length || chestOpened[id]) return;
    chestOpened[id] = true;
    final ch = map.chests[id];
    events.add(GameEvent(EventType.chestOpen, x: ch.x, y: ch.y, extra: id));
    // Two gold piles.
    final base = rng.angle();
    for (final a in [base, base + math.pi]) {
      final (gx, gy) = map.pushOut(ch.x + math.cos(a) * 55, ch.y + math.sin(a) * 55, 16);
      loot.add(LootDrop(nextId(), LootDrop.gold, (GameConfig.chestGold / 2).round(), gx, gy));
    }
  }

  void _activateRunestone(Player p, int id) {
    if ((runestoneCooldown[id] ?? 0) > 0) return;
    runestoneCooldown[id] = GameConfig.runestoneCooldown;
    final o = map.obstacle(id);
    events.add(GameEvent(EventType.scan,
        a: p.id, x: o.x, y: o.y, value: GameConfig.scanRadius, extra: p.team));
    for (final t in players) {
      if (!t.alive || t.team == p.team) continue;
      if (dist(o.x, o.y, t.x, t.y) <= GameConfig.scanRadius) {
        t.teamReveal[p.team] = GameConfig.scanDuration;
      }
    }
  }

  void _initZone() {
    zone.x = zone.fromX = map.centerX;
    zone.y = zone.fromY = map.centerY;
    zone.r = zone.fromR = map.width * GameConfig.zoneInitialFraction;
    zone.phase = 0;
    zone.shrinking = false;
    zone.timer = zone.phases[0].wait;
    _pickNextZone();
  }

  void _pickNextZone() {
    final ph = zone.phases[zone.phase];
    final r0 = map.width * GameConfig.zoneInitialFraction;
    final nextR = r0 * ph.radiusFraction;
    final maxOff = math.max(0.0, zone.r - nextR) * 0.8;
    final a = rng.angle();
    final d = rng.range(0, zone.phase == 0 ? maxOff * 0.4 : maxOff);
    final lim = math.min(nextR, map.width / 2);
    // The map centre (drake pit) stays well inside every circle.
    var tx = zone.x + math.cos(a) * d, ty = zone.y + math.sin(a) * d;
    final off = dist(tx, ty, map.centerX, map.centerY);
    if (map.bases.isNotEmpty && off > nextR * 0.55) {
      final k = nextR * 0.55 / off;
      tx = map.centerX + (tx - map.centerX) * k;
      ty = map.centerY + (ty - map.centerY) * k;
    }
    zone.toX = clampD(tx, lim, map.width - lim);
    zone.toY = clampD(ty, lim, map.height - lim);
    zone.toR = nextR;
  }

  void _updateZone() {
    if (!zone.finished) {
      final ph = zone.phases[zone.phase];
      zone.timer -= dt;
      if (!zone.shrinking) {
        if (zone.timer <= 0) {
          zone.shrinking = true;
          zone.timer = ph.shrink;
          zone.fromX = zone.x;
          zone.fromY = zone.y;
          zone.fromR = zone.r;
          events.add(GameEvent(EventType.zoneShrink, extra: zone.phase));
        }
      } else {
        final t = clampD(1 - zone.timer / ph.shrink, 0, 1);
        zone.x = lerpD(zone.fromX, zone.toX, t);
        zone.y = lerpD(zone.fromY, zone.toY, t);
        zone.r = lerpD(zone.fromR, zone.toR, t);
        if (zone.timer <= 0) {
          zone.phase++;
          zone.shrinking = false;
          if (!zone.finished) {
            zone.timer = zone.phases[zone.phase].wait;
            _pickNextZone();
          }
        }
      }
    }
    _zoneAcc += dt;
    if (_zoneAcc >= GameConfig.zoneDamageInterval) {
      _zoneAcc -= GameConfig.zoneDamageInterval;
      final dmg = zone.dps * GameConfig.zoneDamageInterval;
      for (final p in players) {
        if (!p.alive) continue;
        if (dist(p.x, p.y, zone.x, zone.y) > zone.r) {
          _damage(null, p, dmg, -1, passive: true, ignoreShield: true);
        }
      }
    }
  }

  /// Is [mate] (the owner of an echo) waiting for an Écho de ralliement?
  bool _rallyable(Player? mate) =>
      mate != null &&
      mode.teamSize > 1 &&
      !ended &&
      !mate.alive &&
      mate.respawnTimer <= 0 &&
      mate.placement == 0 &&
      !mate.rallyUsed;

  void _updateRallies() {
    for (var i = loot.length - 1; i >= 0; i--) {
      final l = loot[i];
      if (l.kind != LootDrop.echo || l.owner < 0) continue;
      final mate = _byId[l.owner];
      if (!_rallyable(mate)) {
        l
          ..rally = 0
          ..deny = 0;
        continue;
      }
      Player? helper;
      var denier = false;
      for (final p in players) {
        if (!p.active || dist2(p.x, p.y, l.x, l.y) > sqr(GameConfig.pickupRadius)) continue;
        if (p.team == mate!.team) {
          // Taking damage interrupts the channel.
          if (time - p.lastDamageTime > 0.3) helper ??= p;
        } else if (p.echoSpell >= 0) {
          denier = true;
        }
      }
      l.deny = denier ? l.deny + dt : 0;
      if (l.deny >= GameConfig.rallyDenyTime) {
        loot.removeAt(i);
        continue;
      }
      l.rally = helper != null ? l.rally + dt : 0;
      if (helper != null && l.rally >= GameConfig.rallyTime) {
        final m = mate!;
        _respawn(m);
        final (rx, ry) = map.pushOut(l.x, l.y, m.radius);
        m
          ..x = rx
          ..y = ry
          ..hp = m.maxHp * 0.4
          ..rallyUsed = true;
        events.add(GameEvent(EventType.revived, a: m.id, b: helper.id, x: rx, y: ry));
        loot.removeAt(i);
      }
    }
  }

  void _updatePickups() {
    _updateRallies();
    for (final p in players) {
      if (!p.active) continue;
      for (var i = loot.length - 1; i >= 0; i--) {
        final l = loot[i];
        if (dist2(p.x, p.y, l.x, l.y) > sqr(GameConfig.pickupRadius)) continue;
        if (_tryPickup(p, l)) loot.removeAt(i);
      }
    }
  }

  bool _tryPickup(Player p, LootDrop l) {
    if (l.kind == LootDrop.fruit) {
      _heal(p, p.maxHp * Props.fruitHeal);
      p.mana = math.min(p.maxMana, p.mana + p.maxMana * Props.fruitMana);
      events.add(GameEvent(EventType.fruitPickup, a: p.id, x: l.x, y: l.y));
      return true;
    }
    if (l.kind == LootDrop.gold) {
      p.gold += l.index;
      events.add(GameEvent(EventType.orbPickup, a: p.id, x: l.x, y: l.y, value: l.index.toDouble(), extra: 1));
      return true;
    }
    if (l.kind == LootDrop.orb) {
      p.orbs += l.index;
      events.add(GameEvent(EventType.orbPickup, a: p.id, x: l.x, y: l.y, value: l.index.toDouble()));
      return true;
    }
    if (l.kind == LootDrop.echo) {
      // Team modes: a fallen teammate's echo is channelled, not picked up
      // (Écho de ralliement, see _updateRallies).
      final mate = l.owner >= 0 ? _byId[l.owner] : null;
      if (mate != null && mate.team == p.team && _rallyable(mate)) return false;
      if (p.echoSpell >= 0) return false;
      p.echoSpell = l.index;
      events.add(GameEvent(EventType.echoPickup,
          a: p.id, x: l.x, y: l.y, extra: l.hero));
      return true;
    }
    final item = Items.byIndex(l.index);
    if (item.isAugment) {
      final lvl = p.augLevels[item.aug];
      if (lvl >= Items.maxAugLevel) return false;
      p.augLevels[item.aug] = lvl + 1;
      if (item == Items.augVitality) p.hp += item.value;
      if (item == Items.augMana) p.mana += item.value;
      events.add(GameEvent(EventType.pickup,
          a: p.id, x: l.x, y: l.y, extra: l.index, value: lvl + 1.0));
      return true;
    }
    if (item.isConsumable) {
      final slot = p.consumables.indexOf(-1);
      if (slot < 0) return false;
      p.consumables[slot] = l.index;
    } else {
      final cat = item.category.index;
      final cur = p.equip[cat];
      if (cur >= 0 && Items.byIndex(cur).tier >= item.tier) return false;
      if (cur >= 0) {
        loot.add(LootDrop(nextId(), LootDrop.item, cur, l.x, l.y));
      }
      p.equip[cat] = l.index;
      if (item.category == ItemCategory.armor) {
        final before = cur >= 0 ? Items.byIndex(cur).value : 0.0;
        p.shield = math.min(item.value, p.shield + math.max(0.0, item.value - before));
      }
    }
    events.add(GameEvent(EventType.pickup,
        a: p.id, x: l.x, y: l.y, extra: l.index));
    return true;
  }

  void _updateDowned() {
    for (final p in players) {
      if (!p.alive || !p.downed) continue;
      p.downedTimer -= dt;
      if (p.downedTimer <= 0) {
        _eliminate(p, _credit(p));
        continue;
      }
      final helped = players.any((m) =>
          m != p &&
          m.team == p.team &&
          m.active &&
          time - m.lastDamageTime > 0.6 && // taking damage interrupts the revive
          dist(m.x, m.y, p.x, p.y) <= GameConfig.reviveRange);
      if (helped) {
        p.reviveProgress += dt;
        if (p.reviveProgress >= GameConfig.reviveTime) {
          p.downed = false;
          p.reviveProgress = 0;
          p.hp = p.maxHp * GameConfig.reviveHpFraction;
          events.add(GameEvent(EventType.revived, a: p.id, x: p.x, y: p.y));
        }
      } else {
        p.reviveProgress = 0;
      }
    }
  }

  Set<int> aliveTeams() => {
        for (final p in players)
          if (p.alive || p.respawning) p.team
      };

  int get aliveCount => players.where((p) => p.alive || p.respawning).length;

  /// Respawns still possible (before the endgame cutoff).
  bool get respawnAllowed => moba || time < GameConfig.respawnCutoff * mode.pace;

  /// MOBA phase: bases (barrier, fountain, recall) work until the cutoff.
  bool get basesOn => basesEnabled && map.bases.isNotEmpty && respawnAllowed && !ended;

  /// Is [p] standing in its own active base?
  bool inOwnBase(Player p) =>
      basesOn &&
      p.team < map.bases.length &&
      baseActive[p.team] &&
      dist2(p.x, p.y, map.bases[p.team].x, map.bases[p.team].y) < sqr(GameConfig.baseRadius);

  /// Kill value phase: 0 early, 1 from the first drake, 2 from the endgame.
  int get gamePhase => time >= GameConfig.lateGameStart * mode.pace
      ? 2
      : (time >= GameConfig.midGameStart * mode.pace ? 1 : 0);
  bool _livesConverted = false;

  void _updateLives() {
    for (final p in players) {
      if (!p.respawning) continue;
      p.respawnTimer -= dt;
      if (p.respawnTimer <= 0) _respawn(p);
    }
    if (!_livesConverted && !respawnAllowed) {
      // Endgame: from now on every death is final (announced to everyone).
      _livesConverted = true;
      if (map.bases.isNotEmpty) events.add(GameEvent(EventType.basesDown, x: map.centerX, y: map.centerY));
      for (final p in players) {
        p.spareLives = 0;
        if (p.alive) events.add(GameEvent(EventType.lastStand, a: p.id, x: p.x, y: p.y));
      }
    }
  }

  /// Comes back far from the enemies, inside the zone.
  void _respawn(Player p) {
    if (basesOn && p.team < map.bases.length) {
      this._placeInBase(p);
      _afterRespawn(p);
      return;
    }
    final cx = zone.toR > 1 ? zone.toX : zone.x, cy = zone.toR > 1 ? zone.toY : zone.y;
    final r = math.max(120.0, math.min(zone.r, zone.toR > 1 ? zone.toR : zone.r) * 0.85);
    var bx = cx, by = cy, best = -1.0;
    for (var i = 0; i < 48; i++) {
      final a = rng.angle();
      final d = math.sqrt(rng.nextDouble()) * r;
      final (x, y) = map.pushOut(cx + math.cos(a) * d, cy + math.sin(a) * d, p.radius);
      var nearest = double.infinity;
      for (final o in players) {
        if (o == p || !o.alive || o.team == p.team) continue;
        nearest = math.min(nearest, dist(x, y, o.x, o.y));
      }
      for (final m in monsters) {
        nearest = math.min(nearest, dist(x, y, m.x, m.y) + 300);
      }
      if (nearest > best) {
        best = nearest;
        bx = x;
        by = y;
      }
    }
    p
      ..x = bx
      ..y = by;
    _afterRespawn(p);
  }

  void _afterRespawn(Player p) {
    p
      ..alive = true
      ..downed = false
      ..respawnTimer = 0
      // 5v5 (Wild Rift): back in the fountain at full health
      ..hp = p.maxHp * (moba ? 1 : GameConfig.respawnHp)
      ..mana = p.maxMana
      ..shield = 0
      ..slowTimer = 0
      ..rootTimer = 0
      ..freezeTimer = 0
      ..stunTimer = 0
      ..silenceTimer = 0
      ..stealthTimer = 0
      ..combatTimer = 0
      ..placement = 0
      ..underdogTimer = GameConfig.underdogTime
      ..spawnShieldTimer = GameConfig.spawnShield;
    // Cooldowns are kept: dying is a real setback.
    events.add(GameEvent(EventType.respawned, a: p.id, x: p.x, y: p.y));
  }

  void _checkWin() {
    if (ended || moba) return;
    final teams = aliveTeams();
    final initialTeams = {for (final p in players) p.team};
    if (initialTeams.length < 2) return;
    if (teams.length <= 1) {
      ended = true;
      winnerTeam = teams.isEmpty ? -1 : teams.first;
      for (final p in players) {
        if (p.team == winnerTeam) p.placement = 1;
      }
    }
  }

  // ================================================================ combat

  bool _isEnemy(Player src, Player t) => t.alive && t.team != src.team;

  /// A spell hit: damage plus the caster's passive.
  double _hit(Player src, Player t, SpellDef spell, double amount) {
    final dealt = _damage(src, t, amount, spell.index);
    if (t.alive) _onSpellHit(src, t, spell);
    return dealt;
  }

  bool _isBasic(Player src, SpellDef spell) =>
      spell.index == src.hero.basic.index || (src.hero.formBasic != null && spell.index == src.hero.formBasic!.index);

  void _onSpellHit(Player src, Player t, SpellDef spell) {
    this._heroSpellHit(src, t, spell);
    final passive = src.hero.passive;
    switch (passive.kind) {
      case PassiveKind.burn:
        // Pyra: basics only keep an existing burn alive; spells stack it.
        if (_isBasic(src, spell)) {
          if (t.burnStacks > 0 && t.burnOwner == src.id) t.burnTimer = passive.b;
          return;
        }
        if (spell.id == Spells.meteorRain.id) {
          if (t.meteorBurnGate > 0) return;
          t.meteorBurnGate = Spells.meteorRain.duration + 0.5;
        }
        if (t.burnGate > 0) return;
        t.burnGate = GameConfig.stackGate;
        t.burnStacks++;
        t.burnTimer = passive.b;
        t.burnOwner = src.id;
        if (t.burnStacks >= PassiveDef.maxStacks - (src.has(Items.sigPyra) ? 1 : 0)) {
          t.burnStacks = 0;
          t.burnTimer = 0;
          events.add(GameEvent(EventType.ignite, a: t.id, x: t.x, y: t.y));
          for (final e in players) {
            if (!_isEnemy(src, e)) continue;
            if (dist(e.x, e.y, t.x, t.y) > GameConfig.igniteRadius + e.radius) {
              continue;
            }
            _damage(src, e, passive.c * src.damageMul, -3, passive: true);
          }
        }
      case PassiveKind.chill:
        if (t.chillGate > 0 || t.chillImmune > 0) return;
        t.chillGate = GameConfig.stackGate;
        // Glacius: basics chill 1 stack at most; more needs spells.
        if (_isBasic(src, spell) && t.chillStacks >= 1) {
          t.chillTimer = passive.b;
          return;
        }
        t.chillStacks++;
        t.chillTimer = passive.b;
        if (t.chillStacks >= PassiveDef.maxStacks) {
          t.chillStacks = 0;
          t.chillImmune = GameConfig.chillImmunity;
          t.freezeTimer = math.max(t.freezeTimer, passive.c + (src.has(Items.sigGlacius) ? 0.5 : 0));
          t.dashTimer = 0;
          events.add(GameEvent(EventType.freeze, a: t.id, x: t.x, y: t.y));
        }
      case PassiveKind.runes:
        _gainRune(src);
      default:
        break;
    }
  }

  void _gainRune(Player p) {
    if (p.hero.passive.kind != PassiveKind.runes || p.runeGate > 0) return;
    p.runeGate = GameConfig.runeGainGate;
    if (p.runes < PassiveDef.maxStacks) p.runes++;
  }

  void _applyEffect(Player src, Player t, StatusEffect e, double power, double duration) {
    if (!t.alive || duration <= 0) return;
    switch (e) {
      case StatusEffect.none:
        break;
      case StatusEffect.slow:
        if (t.slowTimer <= 0 || power >= t.slowAmount) t.slowAmount = power;
        t.slowTimer = math.max(t.slowTimer, duration);
      case StatusEffect.root:
        final d = _ccDuration(t, duration);
        t.rootTimer = math.max(t.rootTimer, d);
        t.dashTimer = 0;
      case StatusEffect.freeze:
        final d = _ccDuration(t, duration);
        t.freezeTimer = math.max(t.freezeTimer, d);
        t.dashTimer = 0;
        if (t.channel != Channel.none) t.channel = Channel.none;
      case StatusEffect.stun:
        final d = _ccDuration(t, duration);
        t.stunTimer = math.max(t.stunTimer, d);
        t.dashTimer = 0;
        if (t.channel != Channel.none) t.channel = Channel.none;
      case StatusEffect.mark:
        t.markTimer = duration;
        t.markOwner = src.id;
        t.markStored = 0;
    }
  }

  /// Diminishing returns: hard CC landing during (or 1.5 s after) another
  /// one lasts half as long.
  double _ccDuration(Player t, double duration) {
    var d = duration;
    if (t.ccResistTimer > 0) {
      d *= 0.5;
      events.add(GameEvent(EventType.ccResisted, a: t.id, x: t.x, y: t.y, value: d));
    }
    t.ccResistTimer = math.max(t.ccResistTimer, d + GameConfig.ccResistTime);
    return d;
  }

  void _heal(Player t, double amount) {
    if (!t.active) return;
    // Grievous wounds (Ignite).
    if (t.woundTimer > 0) amount *= 0.5;
    final before = t.hp;
    t.hp = math.min(t.maxHp, t.hp + amount);
    if (t.hp > before + 0.5) {
      events.add(GameEvent(EventType.heal,
          a: t.id, x: t.x, y: t.y, value: t.hp - before));
    }
  }

  /// Applies damage. Returns the amount actually dealt.
  /// Manteau de braise: in combat, burns enemies around (heroes and
  /// monsters) twice a second.
  void _updateImmolate() {
    if (tick % 15 != 0) return;
    for (final p in players) {
      final f = p.items.immolate;
      if (f <= 0 || !p.alive || p.downed || p.combatTimer <= 0) continue;
      final dmg = p.maxHp * f * 0.5;
      for (final e in players) {
        if (e.team == p.team || !e.alive || dist2(e.x, e.y, p.x, p.y) > 220 * 220) continue;
        _damage(p, e, dmg, -4, passive: true);
      }
      for (final m in List.of(monsters)) {
        if (dist2(m.x, m.y, p.x, p.y) > 220 * 220) continue;
        _hitMonster(p, m, dmg, Spells.bulwark);
      }
    }
  }

  /// Tests: moves [p] (pushed out of obstacles).
  void debugTeleport(Player p, double x, double y) {
    final (px, py) = map.pushOut(x, y, p.radius);
    p
      ..x = px
      ..y = py;
  }

  /// Tests: deals [amount] from [src] to [t] like a spell hit.
  double debugDamage(Player src, Player t, double amount, int spellIdx) => _damage(src, t, amount, spellIdx);

  /// Wild Rift damage type of a hit. Negative [spellIdx]: -1 zone, -2 burn,
  /// -3 monsters (no source) or hero passives, -4 immolation, -5 thorns,
  /// -6 spell burn.
  DamageType _damageTypeOf(Player? src, int spellIdx, bool basicHit) {
    if (src == null) {
      // No source: the zone (pure), a monster (-3, physical), or a burn
      // whose caster left (magic).
      // 5v5 minions (-7) and turrets (-8) hit physical; -9 elder burn: pure.
      return switch (spellIdx) {
        -1 || -9 => DamageType.pure,
        -3 || -7 || -8 => DamageType.physical,
        _ => DamageType.magic,
      };
    }
    if (basicHit) return DamageType.physical;
    if (spellIdx >= 0) return Heroes.typeOf(Spells.byIndex(spellIdx));
    return switch (spellIdx) {
      -2 || -4 || -5 || -6 => DamageType.magic,
      -9 || -11 => DamageType.pure, // elder burn, Ignite
      _ => src.hero.damageType
    };
  }

  double _damage(Player? src, Player t, double amount, int spellIdx,
      {bool passive = false, bool ignoreShield = false}) {
    if (!t.alive || amount <= 0) return 0;
    if (src != null && src != t && src.team == t.team) return 0;
    // Spawn protection: no damage taken; dealing damage ends it.
    if (src != null && src != t) src.spawnShieldTimer = 0;
    if (t.spawnShieldTimer > 0 && src != t) return 0;
    // Inside its own base (MOBA phase) a hero is out of the enemies' reach.
    if (src != null && src != t && inOwnBase(t)) return 0;
    // 5v5: minions and turrets around answer the call for help.
    if (moba && src != null && src.team != t.team) {
      _moba.heroAggro[src.id] = time;
      if (!passive) this._mobaOnHeroHit(src, t);
    }
    if (t.channel == Channel.recall) t.channel = Channel.none;
    var amt = src != null ? amount * GameConfig.heroDamageScale : amount;
    if (src != null && src != t && time < GameConfig.pvpTruceTime) amt *= GameConfig.pvpTruceFactor;
    var trueBonus = 0.0;
    // Manteau du veilleur: the first hero hit taken out of combat is softened
    // and cannot silence.
    final cloaked = src != null && src != t && t.items.firstHitReduction > 0 && t.combatTimer <= 0;
    final basicHit = src != null &&
        (spellIdx == src.hero.basic.index || (src.hero.formBasic != null && spellIdx == src.hero.formBasic!.index));
    if (cloaked) amt *= 1 - t.items.firstHitReduction;
    if (src != null && !passive && src != t) {
      final sp = src.hero.passive;
      // Grimoire du brasier: execute bonus on heroes under 40 % HP.
      if (src.items.execute > 0 && t.hp < t.maxHp * 0.4) amt *= 1 + src.items.execute;
      // Critical strikes (basic attacks). Umbra out of stealth: more likely,
      // and the bonus is true damage.
      final basic = spellIdx == src.hero.basic.index ||
          (src.hero.formBasic != null && spellIdx == src.hero.formBasic!.index);
      // Cuirasse runique: basic attacks scale with max HP (tanks hurt over time).
      if (basic && src.items.hpOnHit > 0) amt += src.maxHp * src.items.hpOnHit * GameConfig.heroDamageScale;
      // Arc de la ruine: basics deal a share of the target's max HP.
      if (basic && src.items.pctOnHit > 0) amt += t.maxHp * src.items.pctOnHit * GameConfig.heroDamageScale;
      // Bâton du tourment: a spell hit deals a share of max HP, once a second.
      final spellHit = !basic && spellIdx >= 0;
      if (spellHit && src.items.spellPctHp > 0 && src.tormentCd <= 0) {
        amt += t.maxHp * src.items.spellPctHp * GameConfig.heroDamageScale;
        src.tormentCd = 1;
      }
      // Bâton du tourment: spells set the target burning (max HP share, 3 s).
      if (spellHit && src.items.spellBurn > 0) {
        if (t.spellBurnTimer <= 0) t.spellBurnTick = 0;
        t
          ..spellBurnTimer = 3
          ..spellBurnSrc = src.id;
      }
      // Sceptre de givre: spells slow.
      if (spellHit && src.items.spellSlow > 0) _applyEffect(src, t, StatusEffect.slow, src.items.spellSlow, 1.5);
      if (basic) {
        final assassin = sp.kind == PassiveKind.execute;
        final fromStealth = src.strikeWindow > 0;
        if (assassin) {
          // Umbra: no dice. Out of stealth = true-damage strike; from behind
          // (relative to where the target faces) = backstab +30%.
          if (fromStealth) {
            trueBonus = amt * sp.b;
            events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: trueBonus, extra: 1));
          } else {
            final toSrc = math.atan2(src.y - t.y, src.x - t.x);
            if (wrapAngle(toSrc - t.aim).abs() > 1.9) {
              final bonus = amt * 0.3;
              amt += bonus;
              events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: bonus, extra: 2));
            }
          }
        } else if (rng.nextDouble() < src.critChance) {
          final bonus = amt * (GameConfig.critBonus + src.items.critDamage);
          amt += bonus;
          events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: bonus, extra: 0));
        }
      }
      // Ability-empowered basic attack (Wild Rift style).
      if (basic && _empowerNow >= 0) {
        final e = Spells.byIndex(_empowerNow);
        final bonus = amt * e.empowerBasic;
        amt += bonus;
        if (e.empowerSlow > 0) _applyEffect(src, t, StatusEffect.slow, e.empowerSlow, e.empowerSlowTime);
        events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: bonus, extra: 3));
      }
      amt = this._heroDamageMod(src, t, amt, basic);
      if (basic && src.items.thirdHit > 0 && ++src.basicCount % 3 == 0) {
        final bonus = amt * src.items.thirdHit;
        amt += bonus;
        events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: bonus, extra: 3));
      }
      if (basic && src.items.basicSlow > 0) _applyEffect(src, t, StatusEffect.slow, src.items.basicSlow, 1.0);
      // Lame runique: the basic after a spell.
      if (basic && src.items.spellblade > 0 && src.spellbladeTimer > 0) {
        final bonus = amt * src.items.spellblade;
        amt += bonus;
        src.spellbladeTimer = 0;
        events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: bonus, extra: 3));
      }
      // Croc de minuit: the opening hit on a hero.
      if (src.items.opener > 0 && src.openerCd <= 0) {
        final bonus = amt * src.items.opener;
        amt += bonus;
        src.openerCd = 8;
        events.add(GameEvent(EventType.crit, a: t.id, b: src.id, x: t.x, y: t.y, value: bonus, extra: 3));
      }
      // Glacius: +20% to frozen targets.
      if (sp.kind == PassiveKind.chill && t.freezeTimer > 0) amt *= src.has(Items.sigGlacius) ? 1.35 : 1.2;
      // 61: Umbra's opener is reserved for the basic attack (a Kunai does not
      // waste the silence); Vesper's ambush works with any hit.
      if (src.strikeWindow > 0 && (sp.kind != PassiveKind.execute || basic)) {
        if (sp.kind == PassiveKind.camouflage) {
          // Embuscade: bonus damage and a slow.
          amt *= 1 + sp.b;
          if (t.slowTimer <= 0 || sp.c >= t.slowAmount) t.slowAmount = sp.c;
          t.slowTimer = math.max(t.slowTimer, 1.5);
        } else {
          amt += Spells.veil.amount2 * src.damageMul;
          if (!cloaked) t.silenceTimer = math.max(t.silenceTimer, Spells.veil.silence);
        }
        src.strikeWindow = 0;
      }
    }
    amt *= 1 - t.damageReduction;
    // Exhaust: 35 % less damage dealt.
    if (src != null && src != t && src.exhaustTimer > 0) amt *= 0.65;
    // Wild Rift resistances: armor against physical damage, magic resist
    // against magic damage (100 / (100 + resist)), after penetration.
    if (src != t) {
      final type = _damageTypeOf(src, spellIdx, basicHit);
      if (type != DamageType.pure) {
        var r = type == DamageType.physical ? t.armor : t.mr;
        if (src == null) {
          if (spellIdx == -3) amt *= GameConfig.monsterDamageVsArmor;
          // 5v5 turrets ignore half the armor (Wild Rift).
          if (spellIdx == -8) r *= 0.5;
        } else if (type == DamageType.physical) {
          r = r * (1 - src.items.armorPen) - src.items.lethality;
        } else {
          r -= src.items.magicPen;
        }
        amt *= 100 / (100 + math.max(0.0, r));
      }
    }
    if (t.veilArmorTimer > 0) amt *= 0.65;
    if (t.epicBuff[0] > 0) amt *= 0.9;
    if (t.transformed) amt *= 1 - Spells.wildForm.amount2;
    if (t.barrierTimer > 0) amt *= 1 - Spells.bulwark.amount2;
    if (t.buffTimer > 0 && t.buffSpell >= 0) {
      amt *= 1 - Spells.byIndex(t.buffSpell).amount2;
    }
    // Égide du colosse: big hits are cut beyond 10 % of max HP.
    if (src != null && src != t && t.items.antiBurst > 0) {
      final th = t.maxHp * 0.1;
      if (amt > th) amt = th + (amt - th) * (1 - t.items.antiBurst);
    }

    if (t.downed) {
      t.hp -= amt;
    } else {
      if (!ignoreShield && t.shield > 0) {
        final s = math.min(t.shield, amt);
        t.shield -= s;
        t.hp -= amt - s;
      } else {
        t.hp -= amt;
      }
    }
    // True damage: ignores shields and reductions.
    t.hp -= trueBonus;
    amt += trueBonus;

    if (t.markTimer > 0 && src != null && src.id == t.markOwner) {
      t.markStored += amt;
    }
    if (src != null && src != t) {
      src.damageDealt += amt;
      // The ultimate's own damage does not charge it again (AoE ultimates
      // would refill themselves in a teamfight).
      if (spellIdx != src.hero.ultimate.index) {
        final share = src.ultChargeTick == tick ? 0.5 : 1.0;
        src.ultChargeTick = tick;
        src.ult = math.min(100, src.ult + amt * GameConfig.ultPerDamageDealt * share);
      }
      src.combatTimer = GameConfig.outOfCombatDelay;
      t.lastHitBy = src.id;
      t.lastHitByTime = time;
      // Life steal: basic attacks only; omnivamp: all damage.
      final steal = (basicHit ? src.lifesteal : 0) + src.omnivamp;
      if (steal > 0 && src.active) {
        final heal = amt * steal * (passive ? 0.5 : 1);
        final over = src.hp + heal - src.maxHp;
        src.hp = math.min(src.maxHp, src.hp + heal);
        // Lame sangsue: overheal becomes a shield (capped).
        if (over > 0 && src.items.overhealShield > 0) {
          final cap = src.maxHp * src.items.overhealShield;
          if (src.shield < cap) src.shield = math.min(cap, src.shield + over);
        }
      }
    }
    t.combatTimer = GameConfig.outOfCombatDelay;
    t.ult = math.min(100, t.ult + amt * GameConfig.ultPerDamageTaken);
    t.lastDamageTime = time;
    if (src != null) {
      t.revealTimer = math.max(t.revealTimer, GameConfig.hitRevealTime);
      if (t.channel == Channel.chest || t.channel == Channel.runestone) {
        t.channel = Channel.none;
      }
      if (t.hero.passive.kind == PassiveKind.runes) _gainRune(t);
    }
    events.add(GameEvent(EventType.damage,
        a: t.id, b: src?.id ?? -1, x: t.x, y: t.y, value: amt, extra: spellIdx));
    // Rempart (Brann): part of the damage taken from heroes is sent back
    // (passive damage, so it never bounces back again).
    if (t.barrierTimer > 0 && identical(t.hero, Heroes.brann) && src != null && src != t && !passive && src.alive) {
      _damage(t, src, amt * GameConfig.bulwarkReflect / GameConfig.heroDamageScale, Spells.bulwark.index,
          passive: true);
    }

    if (src != null && src != t && !passive) {
      // Cotte d'épines: basic damage sent back.
      if (basicHit && t.items.thorns > 0 && src.alive) {
        _damage(t, src, amt * t.items.thorns / GameConfig.heroDamageScale, -5, passive: true);
        if (t.items.thornSlow > 0) _applyEffect(t, src, StatusEffect.slow, t.items.thornSlow, 1);
      }
      // Arc des rafales: the basic also hits the nearest other enemy.
      if (basicHit && src.items.splash > 0) {
        Player? o;
        var best = 200.0 * 200.0;
        for (final e in players) {
          if (e == t || !e.alive || e.team == src.team) continue;
          final d = dist2(e.x, e.y, t.x, t.y);
          if (d < best) {
            best = d;
            o = e;
          }
        }
        if (o != null) _damage(src, o, amount * src.items.splash, spellIdx, passive: true);
      }
    }
    this._heroAfterDamage(src, t, amt, passive);
    if (t.id == protectedId && t.hp < 1) t.hp = 1;
    if (t.hp < 1 && trainingDummies.contains(t.id)) {
      t
        ..hp = t.maxHp
        ..shield = 0;
      events.add(GameEvent(EventType.respawned, a: t.id, x: t.x, y: t.y));
    }
    if (t.hp <= 0 && !t.downed && (t.has(Items.relicSecondWind) || t.items.secondWind) && !t.secondWindUsed) {
      t
        ..secondWindUsed = true
        ..hp = t.maxHp * 0.30
        ..shield = math.max(t.shield, 300)
        ..veilArmorTimer = 1.5;
      events.add(GameEvent(EventType.lastStand, a: t.id, x: t.x, y: t.y, value: 1));
    }
    if (t.hp <= 0) {
      _onZeroHp(t, src);
    } else if (!t.downed && t.hp < t.maxHp * 0.4) {
      _triggerWard(t, 1);
      // Cuirasse runique: emergency shield.
      if (t.items.lowHpShield > 0 && t.itemShieldCooldown <= 0) {
        t
          ..itemShieldCooldown = ShopItems.shieldCooldown
          ..shield = math.max(t.shield, t.maxHp * t.items.lowHpShield);
        events.add(GameEvent(EventType.heal, a: t.id, x: t.x, y: t.y, value: 0));
      }
    }
    return amt;
  }

  /// Égide réactive: emergency shield (also granted on eliminations).
  void _triggerWard(Player p, double factor) {
    final v = p.augValue(Items.augWard) * factor;
    if (v <= 0 || p.wardCooldown > 0 || !p.active) return;
    p.wardCooldown = GameConfig.wardCooldown;
    p.shield = math.max(p.shield, v);
    events.add(GameEvent(EventType.heal, a: p.id, x: p.x, y: p.y, value: 0));
  }

  /// Who gets the kill for a death without a direct source (zone, monster,
  /// bleed-out): the last enemy hit, if recent.
  Player? _credit(Player t) =>
      time - t.lastHitByTime <= GameConfig.killCreditTime ? _byId[t.lastHitBy] : null;

  void _onZeroHp(Player t, Player? src) {
    if (drakeFighters.remove(t.id)) drakeFallen.add(t.id);
    final taker = src ?? _credit(t);
    if (taker != null &&
        !t.downed &&
        taker.team != t.team &&
        taker.hero.passive.kind == PassiveKind.execute) {
      // Assassin: a takedown resets Shadow Step (once per enemy).
      taker.cooldowns[1] = 0;
    }
    // Before the respawn cutoff a death is a quick respawn: no downed state.
    if (!t.downed &&
        mode.teamSize > 1 &&
        !(respawnAllowed && !ended) &&
        players.any((m) => m != t && m.team == t.team && m.active)) {
      t.downed = true;
      t.hp = GameConfig.downedHp;
      t.shield = 0;
      t.downedTimer = GameConfig.downedDuration;
      t.reviveProgress = 0;
      t.dashTimer = 0;
      t.stealthTimer = 0;
      t.formTimer = 0;
      t.barrierTimer = 0;
      t.channel = Channel.none;
      t.freezeTimer = 0;
      t.stunTimer = 0;
      t.rootTimer = 0;
      events.add(GameEvent(EventType.downed,
          a: t.id, b: src?.id ?? -1, x: t.x, y: t.y));
      return;
    }
    _eliminate(t, src ?? _credit(t));
  }

  /// The first player kill of the match happened (first blood).
  bool firstBloodDone = false;

  void _eliminate(Player t, Player? killer) {
    if (!t.alive) return;
    final victimStreak = t.streak;
    final victimDeaths = t.deathStreak;
    final comesBack = respawnAllowed && !ended;
    t.streak = 0;
    t.deathStreak++;
    t.deaths++;
    var firstBlood = false;
    t.alive = false;
    t.downed = false;
    t.hp = 0;
    t.shield = 0;
    t.channel = Channel.none;
    t.dashTimer = 0;
    // A wind-up in progress (basic or spell) dies with the hero: else it
    // fires after the respawn, planting it at the fountain.
    t.windupTimer = 0;
    t.windupSlot = -1;
    t.basicTarget = -1;
    t.burnStacks = 0;
    t.spellBurnTimer = 0;
    t.chillStacks = 0;
    t.markOwner = -1;
    t.markTimer = 0;
    if (killer != null && killer.team != t.team) {
      killer.kills++;
      killer.streak++;
      killer.deathStreak = 0;
      // An assist (teammate close by) also ends a bad run.
      for (final m in players) {
        if (m != killer && m.team == killer.team && m.alive && dist2(m.x, m.y, t.x, t.y) < sqr(GameConfig.assistRange)) {
          m.deathStreak = 0;
        }
      }
      final kp = gamePhase;
      var xp = GameConfig.killXpBaseByPhase[kp] + GameConfig.killXpPerLevelByPhase[kp] * t.level;
      var gold = GameConfig.killGoldBaseByPhase[kp] + GameConfig.killGoldPerLevelByPhase[kp] * t.level;
      // Victim's form: a rampaging hero is worth more (shutdown), one having
      // a bad game (deaths in a row) less; farming the same victim, half.
      var form = victimStreak >= 2
          ? GameConfig.killFormStreak[math.min(victimStreak, GameConfig.killFormStreak.length - 1)]
          : GameConfig.killFormDeaths[math.min(victimDeaths, GameConfig.killFormDeaths.length - 1)];
      if (t.lastKillerId == killer.id && time - t.lastKilledAt < GameConfig.repeatKillWindow) {
        form *= GameConfig.repeatKillFactor;
      }
      xp *= form;
      gold *= form;
      if (moba) {
        // Wild Rift: 300 g (more for a rampaging victim, less for one who
        // keeps dying), experience by the victim's level.
        gold = MobaConfig.killGold(victimStreak, victimDeaths);
        xp = MobaConfig.killXp(t.level);
        if (t.lastKillerId == killer.id && time - t.lastKilledAt < GameConfig.repeatKillWindow) gold *= 0.5;
      }
      t.lastKillerId = killer.id;
      t.lastKilledAt = time;
      // First blood pays extra (pushes early fights).
      if (!firstBloodDone) {
        firstBloodDone = true;
        firstBlood = true;
        xp += moba ? 0 : GameConfig.firstBloodXp;
        gold += moba ? MobaConfig.firstBloodGold : GameConfig.firstBloodGold;
      }
      // Final death: part of the victim's unspent gold.
      if (!comesBack) {
        gold += t.gold * GameConfig.killGoldSteal;
        t.gold *= 1 - GameConfig.killGoldSteal;
      }
      this._grantXp(killer, xp, share: true);
      this._heroKill(killer, t);
      if (killer.items.trophyStacks > 0) {
        killer.trophyPower = math.min(killer.items.trophyStacks, killer.trophyPower + 0.03);
      }
      gold = gold.roundToDouble();
      if (moba) {
        // Assisters split half the value (35 % for a lone one).
        final helpers = [
          for (final o in players)
            if (o != killer && o.team == killer.team && o.active && dist2(o.x, o.y, t.x, t.y) < sqr(GameConfig.assistRange)) o
        ];
        killer.gold += gold;
        for (final o in helpers) {
          o.gold += (gold * MobaConfig.assistPool(helpers.length) / helpers.length).roundToDouble();
          o.assists++;
        }
      } else {
        _grantGold(killer, gold, share: GameConfig.assistGoldShare);
      }
      events.add(GameEvent(EventType.goldGain, a: killer.id, x: t.x, y: t.y, value: gold, extra: 1));
      if (!comesBack) _heal(killer, killer.maxHp * GameConfig.killHeal);
      // "Écho de mort": the killer is revealed to every other team.
      for (final o in players) {
        if (o.team != killer.team) killer.teamReveal[o.team] = GameConfig.killRevealTime;
      }
      // Voile du traqueur: vanish after the takedown.
      if (killer.items.stealthOnKill > 0 && killer.alive) {
        killer.teamReveal.clear();
        killer.stealthTimer = math.max(killer.stealthTimer, killer.items.stealthOnKill);
      }
      _triggerWard(killer, 1);
    }
    // A quick respawn keeps everything (items, potions); a final death drops
    // the loot and the echo.
    if (!comesBack) _dropLoot(t);
    // x2 = the victim's streak (bounty), y2 = the killer's streak after the
    // kill, + 1000 if this was the first blood.
    events.add(GameEvent(EventType.eliminated,
        a: t.id,
        b: killer?.id ?? -1,
        x: t.x,
        y: t.y,
        x2: victimStreak.toDouble(),
        y2: (killer != null && killer.team != t.team ? killer.streak : 0) + (firstBlood ? 1000.0 : 0),
        extra: t.hero.index,
        value: comesBack ? 1 : 0));
    if (comesBack) {
      // Respawn: keeps level, ranks, items and gold.
      t.respawnTimer = moba ? this._mobaDeathTime(t) : GameConfig.respawnDelay;
      return;
    }

    final teamActive = players.any((m) => m.team == t.team && (m.active || m.respawning));
    if (!teamActive) {
      for (final m in players) {
        if (m.team == t.team && m.alive) _eliminate(m, _credit(m));
      }
      final place = aliveTeams().length + 1;
      for (final m in players) {
        if (m.team == t.team && m.placement == 0) m.placement = place;
      }
    }
  }

  void _dropLoot(Player t) {
    final drops = <(int, int, int)>[]; // kind, index, hero
    for (final e in t.equip) {
      if (e >= 0) drops.add((LootDrop.item, e, 0));
    }
    for (final c in t.consumables) {
      if (c >= 0) drops.add((LootDrop.item, c, 0));
    }
    // Items and gold stay with the player (the killer was paid in gold).
    drops.add((LootDrop.echo, t.hero.ultimate.index, t.hero.index));
    final echoOwner = t.id;
    final base = rng.angle();
    for (var i = 0; i < drops.length; i++) {
      final a = base + i * tau / drops.length;
      final d = drops[i].$1 == LootDrop.echo ? 0.0 : (i.isEven ? 55.0 : 90.0);
      final (x, y) = map.pushOut(t.x + math.cos(a) * d, t.y + math.sin(a) * d, 14);
      loot.add(LootDrop(nextId(), drops[i].$1, drops[i].$2, x, y,
          hero: drops[i].$3, owner: drops[i].$1 == LootDrop.echo ? echoOwner : -1));
    }
    for (var i = 0; i < t.equip.length; i++) {
      t.equip[i] = -1;
    }
    for (var i = 0; i < t.consumables.length; i++) {
      t.consumables[i] = -1;
    }
  }
}
