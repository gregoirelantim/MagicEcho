import 'dart:math' as math;
import 'dart:typed_data';

import '../data/heroes.dart';
import '../data/monsters.dart';
import '../data/props.dart';
import '../data/shop.dart';
import '../data/spells.dart';
import '../sim/entities.dart';
import '../sim/events.dart';
import '../sim/hero_mech.dart';
import '../sim/vision.dart';
import '../sim/world.dart';
import '../util/geom.dart';
import 'binary.dart';
import 'protocol.dart';

/// Bit flags describing a player's visible state.
class PF {
  static const int alive = 1;
  static const int downed = 2;
  static const int stealth = 4;
  static const int frozen = 8;
  static const int stunned = 16;
  static const int rooted = 32;
  static const int slowed = 64;
  static const int silenced = 128;
  static const int marked = 256;
  static const int transformed = 512;
  static const int barrier = 1024;
  static const int dashing = 2048;
  static const int revealed = 4096;
  static const int inBush = 8192;
  static const int shadow = 16384;
  static const int buffed = 32768;
}

/// What a client knows about a player at one tick.
class PlayerView {
  int id = 0;
  double x = 0;
  double y = 0;
  double aim = 0;
  double hp = 0;
  double shield = 0;
  double maxShield = 0;
  double maxHp = 1000;
  double manaFrac = 1;
  int augCount = 0;
  double moveX = 0;
  double moveY = 0;
  double castAnim = 99;
  int castSlot = -1;
  int flags = 0;
  int burn = 0;
  int chill = 0;
  int runes = 0;
  double charge = 0;
  double downedTimer = 0;
  double reviveProgress = 0;
  double shadowX = 0;
  double shadowY = 0;
  int channel = 0;
  double channelProgress = 0;
  int level = 1;

  /// Bit 0: Colossus buff, bit 1: Wyrm buff.
  int flags2 = 0;

  bool has(int f) => flags & f != 0;
  bool hasEpic(int i) => flags2 & (1 << i) != 0;

  /// Thrown through the air (blast bulb / wind rune).
  bool get airborne => flags2 & 4 != 0;

  /// Preparing a telegraphed spell (flash the caster).
  bool get windingUp => flags2 & 8 != 0;

  /// Vhar's Refus de mourir is running.
  bool get undying => flags2 & HeroMech.undyingBit != 0;

  /// Hakon's trophies (tiers 5 / 15 / 30 exact, see HeroMech.trophiesToWire).
  int get trophies => HeroMech.trophiesFromWire(runes);

  void copyFrom(PlayerView o) {
    id = o.id;
    x = o.x;
    y = o.y;
    aim = o.aim;
    hp = o.hp;
    shield = o.shield;
    maxShield = o.maxShield;
    maxHp = o.maxHp;
    manaFrac = o.manaFrac;
    augCount = o.augCount;
    moveX = o.moveX;
    moveY = o.moveY;
    castAnim = o.castAnim;
    castSlot = o.castSlot;
    flags = o.flags;
    burn = o.burn;
    chill = o.chill;
    runes = o.runes;
    charge = o.charge;
    downedTimer = o.downedTimer;
    reviveProgress = o.reviveProgress;
    shadowX = o.shadowX;
    shadowY = o.shadowY;
    channel = o.channel;
    channelProgress = o.channelProgress;
    level = o.level;
    flags2 = o.flags2;
  }

  static PlayerView fromPlayer(Player p, bool revealed) {
    final v = PlayerView()
      ..id = p.id
      ..x = p.x
      ..y = p.y
      ..aim = p.aim
      ..hp = p.hp
      ..shield = p.shield
      ..maxShield = p.maxShield
      ..maxHp = p.maxHp
      ..manaFrac = p.maxMana > 0 ? (p.mana / p.maxMana).clamp(0.0, 1.0) : 0
      ..augCount = p.augmentCount
      ..moveX = p.moveX
      ..moveY = p.moveY
      ..castAnim = p.castAnim
      ..castSlot = p.castSlot
      ..burn = p.burnStacks
      ..chill = p.chillStacks
      ..runes = HeroMech.wireRunes(p)
      ..charge = p.chargeTime > 0 && p.hero.basic.chargeTime > 0
          ? (p.chargeTime / p.hero.basic.chargeTime).clamp(0.0, 1.0)
          : (p.fullCharge ? 1.0 : 0.0)
      ..downedTimer = p.downedTimer
      ..reviveProgress = p.reviveProgress
      ..shadowX = p.recastX
      ..shadowY = p.recastY
      ..channel = p.channel
      ..channelProgress =
          p.channelTotal > 0 ? (p.channelTime / p.channelTotal).clamp(0.0, 1.0) : 0;
    var f = 0;
    if (p.alive) f |= PF.alive;
    if (p.downed) f |= PF.downed;
    if (p.stealthed) f |= PF.stealth;
    if (p.freezeTimer > 0) f |= PF.frozen;
    if (p.stunTimer > 0) f |= PF.stunned;
    if (p.rootTimer > 0) f |= PF.rooted;
    if (p.slowTimer > 0) f |= PF.slowed;
    if (p.silenceTimer > 0) f |= PF.silenced;
    if (p.markTimer > 0) f |= PF.marked;
    if (p.transformed) f |= PF.transformed;
    if (p.barrierTimer > 0) f |= PF.barrier;
    if (p.dashTimer > 0) f |= PF.dashing;
    if (revealed) f |= PF.revealed;
    if (p.bushPatch >= 0) f |= PF.inBush;
    if (p.recastTimer > 0 && p.recastSlot >= 0 && p.recastX != 0) {
      final s = p.spellFor(p.recastSlot);
      if (s.recast > 0 && s.kind == SpellKind.blink) f |= PF.shadow;
    }
    if (p.buffTimer > 0) f |= PF.buffed;
    v.flags = f;
    v.level = p.level;
    v.flags2 = (p.epicBuff[0] > 0 ? 1 : 0) |
        (p.epicBuff[1] > 0 ? 2 : 0) |
        (p.knockTimer > 0 && p.knockAir ? 4 : 0) |
        (p.windupTimer > 0 ? 8 : 0) |
        (p.undyingTimer > 0 ? HeroMech.undyingBit : 0);
    return v;
  }
}

/// 5v5 scoreboard line.
class MobaScore {
  final int id, kills, deaths, assists, cs, level, position, respawn, drakes;
  final List<int> inv;
  const MobaScore({
    required this.id,
    required this.kills,
    required this.deaths,
    required this.assists,
    required this.cs,
    required this.level,
    required this.position,
    required this.respawn,
    required this.drakes,
    required this.inv,
  });
}

class ProjectileView {
  int id = 0;
  int spell = 0;
  int owner = 0;
  int team = 0;
  double x = 0;
  double y = 0;
  double dirX = 0;
  double dirY = 0;
  double speed = 0;
  double radius = 0;
  int castSeq = 0;
}

class AreaView {
  int id = 0;
  int spell = 0;
  int owner = 0;
  int team = 0;
  int kind = 0;
  double x = 0;
  double y = 0;
  double radius = 0;
  double delay = 0;
  double remaining = 0;
  double duration = 0;
}

class DecoyView {
  int id = 0;
  int owner = 0;
  double x = 0;
  double y = 0;
  double dirX = 0;
  double dirY = 0;
  double speed = 0;
  double hp = 0;
  double maxHp = 1;
  int aug = 0;
  double remaining = 0;
}

/// A jungle or epic monster as seen by a client.
class MonsterView {
  int id = 0;
  int type = 0;
  double x = 0;
  double y = 0;
  double aim = 0;
  double hp = 0;
  double maxHp = 1;

  /// Player being fought (-1 = none).
  int target = -1;

  /// Bit 0 returning, 1 attack wind-up, 2 special wind-up.
  int flags = 0;

  /// 5v5: owning team of a minion / structure (-1 neutral); a respawned
  /// base turret that cannot shoot.
  int team = -1;
  bool disarmed = false;
  double windup = 0;
  double specialWindup = 0;
  double specialX = 0;
  double specialY = 0;
  double hitFlash = 0;

  MonsterDef get def => Monsters.byIndex(type);
  bool get returning => flags & 1 != 0;
  bool get attacking => flags & 2 != 0;
  bool get charging => flags & 4 != 0;

  /// Drake tier (1..3), 0 for other monsters.
  int get tier => (flags >> 3) & 3;

  void copyFrom(MonsterView o) {
    id = o.id;
    type = o.type;
    team = o.team;
    disarmed = o.disarmed;
    x = o.x;
    y = o.y;
    aim = o.aim;
    hp = o.hp;
    maxHp = o.maxHp;
    target = o.target;
    flags = o.flags;
    windup = o.windup;
    specialWindup = o.specialWindup;
    specialX = o.specialX;
    specialY = o.specialY;
    hitFlash = o.hitFlash;
  }
}

class WallView {
  int id = 0;
  int owner = 0;
  int team = 0;
  double x1 = 0;
  double y1 = 0;
  double x2 = 0;
  double y2 = 0;
  double radius = 0;
  double remaining = 0;
}

class LootView {
  int id = 0;
  int kind = 0;
  int index = 0;
  int hero = 0;

  /// Echo: player it belongs to (-1 otherwise).
  int owner = -1;
  double x = 0;
  double y = 0;
}

class BushView {
  int id = 0;
  double x = 0;
  double y = 0;
  double r = 0;
  double remaining = 0;
}

class ZoneView {
  double x = 0;
  double y = 0;
  double r = 0;
  double toX = 0;
  double toY = 0;
  double toR = 0;
  int phase = 0;
  bool shrinking = false;
  double timer = 0;
  double dps = 0;
}

class RevealView {
  double x = 0, y = 0, r = 0, remaining = 0;

  /// 0 seer bloom, 1 echo probe trail.
  int kind = 0;
}

class ProbeView {
  double x = 0, y = 0, dirX = 1, dirY = 0;

  /// Fired by our team (else an enemy wave crossing our vision).
  bool mine = true;
}

/// Decoded snapshot as seen by one client.
class Snapshot {
  int tick = 0;
  int ackSeq = 0;
  int perspective = 0;
  double time = 0;
  int alive = 0;
  int teamsAlive = 0;
  bool ended = false;
  int winnerTeam = -1;
  final ZoneView zone = ZoneView();

  /// Full state of the perspective player (null if none).
  Player? self;

  final List<PlayerView> players = [];
  final List<ProjectileView> projectiles = [];
  final List<AreaView> areas = [];
  final List<DecoyView> decoys = [];
  final List<MonsterView> monsters = [];

  /// 5v5: lane units (minions, structures). On partial ticks
  /// ([unitsFull] false) only those near the recipient are sent: keep the
  /// far ones from the last full tick. Scoreboard, plates left and base
  /// turret respawns per tower spot, nexus shields: full ticks only.
  bool moba = false;
  bool unitsFull = true;
  final List<MonsterView> units = [];
  List<MobaScore>? scores;
  List<int> plates = const [];
  List<int> baseRespawn = const [];
  List<double> nexusShield = const [0, 0];

  /// Seconds before each camp respawns (0 = alive).
  List<int> campTimers = const [];

  /// Seconds before each epic spawns (0 = alive).
  List<double> epicTimers = const [];
  final List<WallView> walls = [];
  final List<LootView> loot = [];
  final List<BushView> bushes = [];
  List<bool> chestOpened = const [];
  List<double> runestones = const [];

  /// Map props: growth 0..1 (1 = ripe), crystal fuses (prop index -> 0..1
  /// left) and the areas revealed to the recipient's team.
  List<double> propGrow = const [];
  Map<int, double> propFuse = const {};
  final List<RevealView> reveals = [];
  final List<ProbeView> probes = [];
  final List<GameEvent> events = [];

  PlayerView? player(int id) {
    for (final p in players) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Builds and parses snapshots.
class SnapshotCodec {
  /// 5v5: lane units farther than [unitNear] from the recipient are sent
  /// one tick in [unitFullEvery].
  static const int unitFullEvery = 6;
  static const double unitNear = 1900;

  /// Encodes what [perspective]'s team sees of [w].
  static Uint8List encode(World w, Player perspective, int ackSeq,
      {required int recipientId}) {
    final team = perspective.team;
    final viewers = [for (final p in w.players) if (p.team == team) p];
    final eyes = w.moba ? w.mobaEyes(team) : null;
    final out = BinWriter(4096)
      ..u8(Msg.snapshot)
      ..u32(w.tick)
      ..u32(ackSeq)
      ..u8(perspective.id)
      ..f32(w.time)
      ..u8(w.aliveCount)
      ..u8(w.aliveTeams().length)
      ..boolean(w.ended)
      ..i8(w.winnerTeam);
    final z = w.zone;
    out
      ..f32(z.x)
      ..f32(z.y)
      ..f32(z.r)
      ..f32(z.toX)
      ..f32(z.toY)
      ..f32(z.toR)
      ..u8(z.phase)
      ..boolean(z.shrinking)
      ..f32(z.timer)
      ..f32(z.dps);

    _writeSelf(out, perspective);

    // players
    final visible = <Player>[];
    for (final p in w.players) {
      if (!p.alive && p.team != team) continue;
      if (Vision.teamSeesE(viewers, eyes, team, p, w.map)) visible.add(p);
    }
    out.u8(visible.length);
    for (final p in visible) {
      _writePlayerView(out, PlayerView.fromPlayer(p, (p.teamReveal[team] ?? 0) > 0));
    }

    // projectiles
    final projs = [
      for (final pr in w.projectiles)
        if (pr.team == team || Vision.pointVisibleE(viewers, eyes, pr.x, pr.y, 120)) pr
    ];
    out.u16(projs.length);
    for (final pr in projs) {
      out
        ..u32(pr.id)
        ..u8(pr.spell)
        ..u8(pr.owner)
        ..u8(pr.team)
        ..f32(pr.x)
        ..f32(pr.y)
        ..f32(pr.dirX)
        ..f32(pr.dirY)
        ..f32(pr.speed)
        ..f32(pr.radius)
        ..u32(pr.castSeq);
    }

    // areas
    final areas = [
      for (final a in w.areas)
        if (a.team == team ||
            (a.kind != AreaKind.trap
                ? Vision.pointVisibleE(viewers, eyes, a.x, a.y, a.radius)
                : w.trapSeenBy(a, viewers, team)))
          a
    ];
    out.u16(areas.length);
    for (final a in areas) {
      out
        ..u32(a.id)
        ..u8(a.spell)
        ..u8(a.owner)
        ..u8(a.team)
        ..u8(a.kind.index)
        ..f32(a.x)
        ..f32(a.y)
        ..f32(a.radius)
        ..f32(a.delay)
        ..f32(a.remaining)
        ..f32(a.duration);
    }

    // decoys (Mirage)
    final decoys = [
      for (final d in w.decoys)
        if (d.team == team || Vision.pointVisibleE(viewers, eyes, d.x, d.y, 30)) d
    ];
    out.u8(decoys.length);
    for (final d in decoys) {
      out
        ..u32(d.id)
        ..u8(d.owner)
        ..f32(d.x)
        ..f32(d.y)
        ..f32(d.dirX)
        ..f32(d.dirY)
        ..f32(d.speed)
        ..f32(d.hp)
        ..f32(d.maxHp)
        ..u8(w.byId(d.owner)?.augmentCount ?? 0)
        ..f32(d.remaining);
    }

    // monsters (epics always known: they are global objectives). 5v5 lane
    // units (minions, structures) go compact; the far ones only on full
    // ticks (5 a second: enough for the minimap).
    final fullUnits = !w.moba || w.tick % unitFullEvery == 0;
    final mons = <Monster>[];
    final units = <Monster>[];
    for (final m in w.monsters) {
      if (!(m.def.epic || m.def.isStructure || Vision.pointVisibleE(viewers, eyes, m.x, m.y, m.def.radius))) continue;
      if (!w.moba || !(m.def.isMinion || m.def.isStructure)) {
        mons.add(m);
      } else if (fullUnits || dist2(m.x, m.y, perspective.x, perspective.y) < unitNear * unitNear) {
        units.add(m);
      }
    }
    out.u16(mons.length);
    for (final m in mons) {
      final f = (m.returning ? 1 : 0) | (m.windup > 0 ? 2 : 0) | (m.specialWindup > 0 ? 4 : 0) | (m.tier.clamp(0, 3) << 3);
      out
        ..u32(m.id)
        ..u8(Monsters.all.indexOf(m.def))
        ..f32(m.x)
        ..f32(m.y)
        ..f32(m.aim)
        ..f32(m.hp)
        ..f32(m.maxHp)
        ..i16(m.target)
        ..u8(f)
        ..u8(m.team + 1)
        ..f32(m.windup)
        ..u8((m.hitFlash * 255).round().clamp(0, 255));
      if (m.specialWindup > 0) {
        out
          ..f32(m.specialWindup)
          ..f32(m.specialX)
          ..f32(m.specialY);
      }
    }
    out.boolean(w.moba);
    if (w.moba) {
      out
        ..boolean(fullUnits)
        ..u16(units.length);
      for (final m in units) {
        out
          ..u32(m.id)
          ..u8(Monsters.all.indexOf(m.def))
          ..u16((m.x * 4).round().clamp(0, 65535))
          ..u16((m.y * 4).round().clamp(0, 65535))
          ..u8(((m.aim % tau) / tau * 256).floor() & 255)
          ..u16(math.max(0, m.hp).round().clamp(0, 65535))
          ..u16(m.maxHp.round().clamp(1, 65535))
          ..u8((m.team & 1) | (m.windup > 0 ? 2 : 0) | (m.hitFlash > 0.4 ? 4 : 0) | (w.towerDisarmed(m) ? 8 : 0))
          ..i8(m.target.clamp(-1, 127));
      }
      // Scoreboard and plates, 5 a second.
      if (fullUnits) {
        out.u8(w.players.length);
        for (final p in w.players) {
          out
            ..u8(p.id)
            ..u8(p.kills.clamp(0, 255))
            ..u8(p.deaths.clamp(0, 255))
            ..u8(p.assists.clamp(0, 255))
            ..u16(p.cs.clamp(0, 65535))
            ..u8(p.level)
            ..i8(p.position)
            ..u8(p.alive ? 0 : p.respawnTimer.ceil().clamp(0, 255))
            ..u8(p.mobaDrakes);
          for (final i in p.inv) {
            out.i8(i);
          }
        }
        out.u8(w.map.towers.length);
        for (final t in w.map.towers) {
          out
            ..u8(w.platesLeft(t.id))
            ..u16(w.baseTurretRespawn(t.id).ceil().clamp(0, 65535));
        }
        out
          ..f32(w.nexusShieldLeft(0, Monsters.nexus.hp))
          ..f32(w.nexusShieldLeft(1, Monsters.nexus.hp));
      }
    }
    out.u8(w.campTimers.length);
    for (final t in w.campTimers) {
      out.u8(t <= 0 ? 0 : t.ceil().clamp(1, 255));
    }
    out.u8(w.epicTimers.length);
    for (var i = 0; i < w.epicTimers.length; i++) {
      out.f32(w.epicTimerView(i));
    }

    // walls
    final walls = [
      for (final wl in w.walls)
        if (wl.team == team ||
            Vision.segmentVisibleE(viewers, eyes, wl.x1, wl.y1, wl.x2, wl.y2, 60))
          wl
    ];
    out.u8(walls.length);
    for (final wl in walls) {
      out
        ..u32(wl.id)
        ..u8(wl.owner)
        ..u8(wl.team)
        ..f32(wl.x1)
        ..f32(wl.y1)
        ..f32(wl.x2)
        ..f32(wl.y2)
        ..f32(wl.radius)
        ..f32(wl.remaining);
    }

    // loot
    final loot = [
      for (final l in w.loot)
        if (Vision.pointVisibleE(viewers, eyes, l.x, l.y, 40)) l
    ];
    out.u16(loot.length);
    for (final l in loot) {
      out
        ..u32(l.id)
        ..u8(l.kind)
        ..u8(l.index)
        ..u8(l.hero)
        ..i8(l.owner)
        ..f32(l.x)
        ..f32(l.y);
    }

    // temporary bushes
    final bushes = [
      for (final b in w.tempBushes)
        if (Vision.pointVisibleE(viewers, eyes, b.x, b.y, b.r)) b
    ];
    out.u8(bushes.length);
    for (final b in bushes) {
      out
        ..u32(b.id)
        ..f32(b.x)
        ..f32(b.y)
        ..f32(b.r)
        ..f32(b.remaining);
    }

    // chests (bitfield) and echo stones
    final nc = w.chestOpened.length;
    out.u16(nc);
    for (var i = 0; i < nc; i += 8) {
      var b = 0;
      for (var k = 0; k < 8 && i + k < nc; k++) {
        if (w.chestOpened[i + k]) b |= 1 << k;
      }
      out.u8(b);
    }
    out.u8(w.map.runestones.length);
    for (final id in w.map.runestones) {
      out.f32(w.runestoneCooldown[id] ?? 0);
    }

    // map props
    final nProps = w.map.props.length;
    out.u16(nProps);
    for (var i = 0; i < nProps; i++) {
      final regrow = Props.regrow[w.map.props[i].type];
      final t = w.propTimers[i];
      out.u8(t <= 0 || regrow <= 0 ? 255 : (255 * (1 - t / (regrow * w.mode.pace.clamp(0.6, 1.0)))).round().clamp(0, 254));
    }
    final fuses = [for (var i = 0; i < nProps; i++) if (w.propFuse[i] > 0) i];
    out.u8(fuses.length);
    for (final i in fuses) {
      out
        ..u16(i)
        ..u8((255 * w.propFuse[i] / Props.crystalFuse).round().clamp(0, 255));
    }
    final rv = [for (final z in w.reveals) if (z.team == team) z].take(255).toList();
    out.u8(rv.length);
    for (final z in rv) {
      out
        ..f32(z.x)
        ..f32(z.y)
        ..f32(z.r)
        ..f32(z.remaining)
        ..u8(z.kind);
    }
    // echo probe waves: own team's, and enemy waves passing through our vision
    final pw = [
      for (final pr in w.probes)
        if (pr.team == team || Vision.pointVisibleE(viewers, eyes, pr.x, pr.y, 200)) pr
    ];
    out.u8(pw.length);
    for (final p in pw) {
      out
        ..f32(p.x)
        ..f32(p.y)
        ..f32(p.dirX)
        ..f32(p.dirY)
        ..boolean(p.team == team);
    }

    // events
    final evs = <GameEvent>[];
    for (final e in w.events) {
      if (_eventVisible(w, e, viewers, team, recipientId, eyes)) evs.add(e);
    }
    out.u16(evs.length);
    for (final e in evs) {
      out
        ..u8(e.type.index)
        ..i16(e.a)
        ..i16(e.b)
        ..i16(e.extra)
        ..f32(e.x)
        ..f32(e.y)
        ..f32(e.x2)
        ..f32(e.y2)
        ..f32(e.value);
    }
    return out.bytes();
  }

  static bool _eventVisible(
      World w, GameEvent e, List<Player> viewers, int team, int recipient, [List<double>? eyes]) {
    if (e.isGlobal) return true;
    if (e.type == EventType.teamPing) return e.value.round() == team;
    if (e.type == EventType.surrenderVote) return e.extra == team || e.value == 1;
    switch (e.type) {
      // a = monster id (masked), b = player
      case EventType.monsterHit:
      case EventType.monsterAttack:
      case EventType.monsterBolt:
      case EventType.monsterKilled:
        if (e.b == recipient) return true;
        return Vision.pointVisibleE(viewers, eyes, e.x, e.y, 250);
      case EventType.monsterSpecial:
        return Vision.pointVisibleE(viewers, eyes, e.x, e.y, 600);
      case EventType.augOffer:
      case EventType.augPicked:
        return e.a == recipient;
      default:
        break;
    }
    if (e.a == recipient || e.b == recipient) return true;
    if (e.type == EventType.scan) return e.extra == team;
    final actor = e.a >= 0 ? w.byId(e.a) : null;
    switch (e.type) {
      case EventType.cast:
      case EventType.blink:
      case EventType.transform:
      case EventType.runeStrike:
      case EventType.damage:
      case EventType.hit:
      case EventType.heal:
        if (actor != null && actor.team != team) {
          if (!Vision.teamSeesE(viewers, eyes, team, actor)) {
            // Damage dealt by our team is always shown.
            final src = e.b >= 0 ? w.byId(e.b) : null;
            return e.type == EventType.damage && src != null && src.team == team;
          }
        }
        return true;
      default:
        return Vision.pointVisibleE(viewers, eyes, e.x, e.y, 250);
    }
  }

  static void _writePlayerView(BinWriter o, PlayerView v) {
    o
      ..u8(v.id)
      ..f32(v.x)
      ..f32(v.y)
      ..f32(v.aim)
      ..f32(v.hp)
      ..f32(v.shield)
      ..f32(v.maxShield)
      ..f32(v.maxHp)
      ..u8((v.manaFrac * 255).round())
      ..u8(v.augCount)
      ..i8((v.moveX * 127).round())
      ..i8((v.moveY * 127).round())
      ..f32(v.castAnim.clamp(0, 99))
      ..i8(v.castSlot)
      ..u16(v.flags)
      ..u8(v.burn | (v.chill << 2) | (v.runes << 4))
      ..u8((v.charge * 255).round())
      ..f32(v.downedTimer)
      ..u8((v.reviveProgress / 3 * 255).round().clamp(0, 255))
      ..u8(v.channel)
      ..u8((v.channelProgress * 255).round())
      ..u8(v.level)
      ..u8(v.flags2);
    if (v.has(PF.shadow)) {
      o
        ..f32(v.shadowX)
        ..f32(v.shadowY);
    }
  }

  static PlayerView _readPlayerView(BinReader r) {
    final v = PlayerView()
      ..id = r.u8()
      ..x = r.f32()
      ..y = r.f32()
      ..aim = r.f32()
      ..hp = r.f32()
      ..shield = r.f32()
      ..maxShield = r.f32()
      ..maxHp = r.f32()
      ..manaFrac = r.u8() / 255
      ..augCount = r.u8()
      ..moveX = r.i8() / 127
      ..moveY = r.i8() / 127
      ..castAnim = r.f32()
      ..castSlot = r.i8()
      ..flags = r.u16();
    final st = r.u8();
    v
      ..burn = st & 3
      ..chill = (st >> 2) & 3
      ..runes = (st >> 4) & 15
      ..charge = r.u8() / 255
      ..downedTimer = r.f32()
      ..reviveProgress = r.u8() / 255 * 3
      ..channel = r.u8()
      ..channelProgress = r.u8() / 255
      ..level = r.u8()
      ..flags2 = r.u8();
    if (v.has(PF.shadow)) {
      v
        ..shadowX = r.f32()
        ..shadowY = r.f32();
    }
    return v;
  }

  /// How long an enemy team still sees [p] through a reveal.
  static double _spotted(Player p) {
    var m = 0.0;
    p.teamReveal.forEach((team, t) {
      if (team != p.team && t > m) m = t;
    });
    return m;
  }

  static void _writeSelf(BinWriter o, Player p) {
    o
      ..u8(p.id)
      ..f32(p.x)
      ..f32(p.y)
      ..f32(p.aim)
      ..f32(p.moveX)
      ..f32(p.moveY)
      ..f32(p.hp)
      ..f32(p.shield);
    for (final e in p.equip) {
      o.i8(e);
    }
    for (final c in p.consumables) {
      o.i8(c);
    }
    for (final i in const [0, 1, 2, 5]) {
      o.f32(p.cooldowns[i]);
    }
    o
      ..f32(p.mana)
      ..f32(p.combatTimer)
      ..f32(p.wardCooldown)
      ..f32(p.probeCooldown)
      ..f32(_spotted(p))
      ..f32(p.underdogTimer)
      ..f32(p.attackSlowTimer)
      ..f32(p.windupTimer)
      ..i8(p.windupSlot)
      ..f32(p.windupAimX)
      ..f32(p.windupAimY)
      ..f32(p.veilArmorTimer)
      ..f32(p.stepMarkTimer)
      ..f32(p.stepMarkX)
      ..f32(p.stepMarkY)
      ..f32(p.healPotionCooldown)
      ..f32(p.lungeCooldown)
      ..f32(p.empowerTimer)
      ..u8(p.empowerCharges)
      ..i8(p.empowerSpell);
    for (final l in p.augLevels) {
      o.u8(l);
    }
    o
      ..f32(p.ult)
      ..i8(p.echoSpell)
      ..f32(p.dashTimer)
      ..f32(p.dashDirX)
      ..f32(p.dashDirY)
      ..f32(p.dashSpeed)
      ..i8(p.dashSpell)
      ..f32(p.stealthTimer)
      ..f32(p.strikeWindow)
      ..f32(p.camo)
      ..i8(p.smokeTeam)
      ..f32(p.buffTimer)
      ..i8(p.buffSpell)
      ..f32(p.formTimer)
      ..f32(p.barrierTimer)
      ..f32(p.recastTimer)
      ..i8(p.recastSlot)
      ..f32(p.recastX)
      ..f32(p.recastY)
      ..i16(p.recastRef >= 0 ? 1 : -1)
      ..f32(p.chargeTime)
      ..boolean(p.fullCharge)
      ..f32(p.castAnim.clamp(0, 99))
      ..i8(p.castSlot)
      ..f32(p.revealTimer)
      ..f32(p.slowTimer)
      ..f32(p.slowAmount)
      ..f32(p.rootTimer)
      ..f32(p.freezeTimer)
      ..f32(p.stunTimer)
      ..f32(p.silenceTimer)
      ..u8(p.burnStacks)
      ..u8(p.chillStacks)
      ..f32(p.markTimer)
      ..u8(p.runes)
      ..u8(p.channel)
      ..f32(p.channelTime)
      ..f32(p.channelTotal)
      ..i16(p.channelRef)
      ..boolean(p.alive)
      ..boolean(p.downed)
      ..f32(p.downedTimer)
      ..f32(p.reviveProgress)
      ..u16(p.kills)
      ..u8(p.placement)
      ..i32Like(p.bushPatch)
      ..f32(p.damageDealt)
      ..f32(p.xp)
      ..u8(p.level)
      ..u8(p.ranks[0])
      ..u8(p.ranks[1])
      ..u8(p.ranks[2])
      ..u8(p.ranks[3])
      ..i8(p.lastRankSlot)
      ..u8(p.rankStreak)
      ..u8(p.spareLives)
      ..f32(p.respawnTimer)
      ..boolean(p.lastStand)
      ..u8(p.orbs.clamp(0, 255))
      ..u8(p.augPicks)
      ..f32(p.epicBuff[0])
      ..f32(p.epicBuff[1])
      ..f32(p.knockTimer)
      ..f32(p.knockDirX)
      ..f32(p.knockDirY)
      ..f32(p.knockSpeed)
      ..boolean(p.knockAir)
      ..u8(p.augChoices.length);
    for (final c in p.augChoices) {
      o.u8(c);
    }
    o
      ..f32(p.gold)
      ..f32(p.blinkCooldown)
      ..f32(p.itemShieldCooldown);
    for (final i in p.inv) {
      o.i8(i);
    }
    o
      ..u8(p.drakeTier)
      ..u16(p.cs.clamp(0, 65535))
      ..i8(p.position)
      ..u8(p.mobaDrakes)
      ..u8(p.rules == Levels.moba ? 1 : 0)
      ..u16(p.deaths.clamp(0, 65535))
      ..u16(p.assists.clamp(0, 65535))
      ..u8(p.smiteCharges.clamp(0, 255))
      ..f32(p.smiteRecharge)
      ..f32(p.smiteCd)
      ..u8(p.smiteStacks.clamp(0, 255))
      ..f32(p.flashCd)
      ..f32(p.sumCd)
      ..f32(p.ghostTimer)
      ..f32(p.sumHasteTimer)
      ..f32(p.exhaustTimer)
      ..f32(p.igniteTimer)
      ..u8(p.voteTimer.ceil().clamp(0, 255))
      ..u8(p.voteYes)
      ..u8(p.voteNo)
      ..i8(p.myVote)
      ..u8(p.voteCd.ceil().clamp(0, 255));
  }

  static void _readSelf(BinReader r, Player p) {
    r.u8();
    p
      ..x = r.f32()
      ..y = r.f32()
      ..aim = r.f32()
      ..moveX = r.f32()
      ..moveY = r.f32()
      ..hp = r.f32()
      ..shield = r.f32();
    for (var i = 0; i < p.equip.length; i++) {
      p.equip[i] = r.i8();
    }
    for (var i = 0; i < p.consumables.length; i++) {
      p.consumables[i] = r.i8();
    }
    for (final i in const [0, 1, 2, 5]) {
      p.cooldowns[i] = r.f32();
    }
    p
      ..mana = r.f32()
      ..combatTimer = r.f32()
      ..wardCooldown = r.f32()
      ..probeCooldown = r.f32()
      ..spotted = r.f32()
      ..underdogTimer = r.f32()
      ..attackSlowTimer = r.f32()
      ..windupTimer = r.f32()
      ..windupSlot = r.i8()
      ..windupAimX = r.f32()
      ..windupAimY = r.f32()
      ..veilArmorTimer = r.f32()
      ..stepMarkTimer = r.f32()
      ..stepMarkX = r.f32()
      ..stepMarkY = r.f32()
      ..healPotionCooldown = r.f32()
      ..lungeCooldown = r.f32()
      ..empowerTimer = r.f32()
      ..empowerCharges = r.u8()
      ..empowerSpell = r.i8();
    for (var i = 0; i < p.augLevels.length; i++) {
      p.augLevels[i] = r.u8();
    }
    p
      ..ult = r.f32()
      ..echoSpell = r.i8()
      ..dashTimer = r.f32()
      ..dashDirX = r.f32()
      ..dashDirY = r.f32()
      ..dashSpeed = r.f32()
      ..dashSpell = r.i8()
      ..stealthTimer = r.f32()
      ..strikeWindow = r.f32()
      ..camo = r.f32()
      ..smokeTeam = r.i8()
      ..buffTimer = r.f32()
      ..buffSpell = r.i8()
      ..formTimer = r.f32()
      ..barrierTimer = r.f32()
      ..recastTimer = r.f32()
      ..recastSlot = r.i8()
      ..recastX = r.f32()
      ..recastY = r.f32()
      ..recastRef = r.i16()
      ..chargeTime = r.f32()
      ..fullCharge = r.boolean()
      ..castAnim = r.f32()
      ..castSlot = r.i8()
      ..revealTimer = r.f32()
      ..slowTimer = r.f32()
      ..slowAmount = r.f32()
      ..rootTimer = r.f32()
      ..freezeTimer = r.f32()
      ..stunTimer = r.f32()
      ..silenceTimer = r.f32()
      ..burnStacks = r.u8()
      ..chillStacks = r.u8()
      ..markTimer = r.f32()
      ..runes = r.u8()
      ..channel = r.u8()
      ..channelTime = r.f32()
      ..channelTotal = r.f32()
      ..channelRef = r.i16()
      ..alive = r.boolean()
      ..downed = r.boolean()
      ..downedTimer = r.f32()
      ..reviveProgress = r.f32()
      ..kills = r.u16()
      ..placement = r.u8()
      ..bushPatch = r.readI32Like()
      ..damageDealt = r.f32()
      ..xp = r.f32()
      ..level = r.u8();
    p.ranks[0] = r.u8();
    p.ranks[1] = r.u8();
    p.ranks[2] = r.u8();
    p.ranks[3] = r.u8();
    p
      ..lastRankSlot = r.i8()
      ..rankStreak = r.u8()
      ..spareLives = r.u8()
      ..respawnTimer = r.f32()
      ..lastStand = r.boolean();
    p
      ..orbs = r.u8()
      ..augPicks = r.u8();
    p.epicBuff[0] = r.f32();
    p.epicBuff[1] = r.f32();
    p
      ..knockTimer = r.f32()
      ..knockDirX = r.f32()
      ..knockDirY = r.f32()
      ..knockSpeed = r.f32()
      ..knockAir = r.boolean();
    final nch = r.u8();
    p.augChoices
      ..clear()
      ..addAll([for (var i = 0; i < nch; i++) r.u8()]);
    p
      ..gold = r.f32()
      ..blinkCooldown = r.f32()
      ..itemShieldCooldown = r.f32();
    for (var i = 0; i < p.inv.length; i++) {
      p.inv[i] = r.i8();
    }
    p.refreshItems();
    p.drakeTier = r.u8();
    p
      ..cs = r.u16()
      ..position = r.i8()
      ..mobaDrakes = r.u8();
    final rules = r.u8() == 1 ? Levels.moba : Levels.br;
    if (p.rules != rules) p.rules = rules;
    p
      ..deaths = r.u16()
      ..assists = r.u16()
      ..smiteCharges = r.u8()
      ..smiteRecharge = r.f32()
      ..smiteCd = r.f32()
      ..smiteStacks = r.u8()
      ..flashCd = r.f32()
      ..sumCd = r.f32()
      ..ghostTimer = r.f32()
      ..sumHasteTimer = r.f32()
      ..exhaustTimer = r.f32()
      ..igniteTimer = r.f32()
      ..voteTimer = r.u8().toDouble()
      ..voteYes = r.u8()
      ..voteNo = r.u8()
      ..myVote = r.i8()
      ..voteCd = r.u8().toDouble();
  }

  /// Decodes a snapshot. [selfFor] builds the Player object for the
  /// perspective id (hero/team/name come from the roster).
  static Snapshot decode(Uint8List data, Player Function(int id) selfFor) {
    final r = BinReader(data)..u8();
    final s = Snapshot()
      ..tick = r.u32()
      ..ackSeq = r.u32()
      ..perspective = r.u8()
      ..time = r.f32()
      ..alive = r.u8()
      ..teamsAlive = r.u8()
      ..ended = r.boolean()
      ..winnerTeam = r.i8();
    s.zone
      ..x = r.f32()
      ..y = r.f32()
      ..r = r.f32()
      ..toX = r.f32()
      ..toY = r.f32()
      ..toR = r.f32()
      ..phase = r.u8()
      ..shrinking = r.boolean()
      ..timer = r.f32()
      ..dps = r.f32();
    final self = selfFor(s.perspective);
    _readSelf(r, self);
    s.self = self;

    final np = r.u8();
    for (var i = 0; i < np; i++) {
      s.players.add(_readPlayerView(r));
    }
    final npr = r.u16();
    for (var i = 0; i < npr; i++) {
      s.projectiles.add(ProjectileView()
        ..id = r.u32()
        ..spell = r.u8()
        ..owner = r.u8()
        ..team = r.u8()
        ..x = r.f32()
        ..y = r.f32()
        ..dirX = r.f32()
        ..dirY = r.f32()
        ..speed = r.f32()
        ..radius = r.f32()
        ..castSeq = r.u32());
    }
    final na = r.u16();
    for (var i = 0; i < na; i++) {
      s.areas.add(AreaView()
        ..id = r.u32()
        ..spell = r.u8()
        ..owner = r.u8()
        ..team = r.u8()
        ..kind = r.u8()
        ..x = r.f32()
        ..y = r.f32()
        ..radius = r.f32()
        ..delay = r.f32()
        ..remaining = r.f32()
        ..duration = r.f32());
    }
    final nd = r.u8();
    for (var i = 0; i < nd; i++) {
      s.decoys.add(DecoyView()
        ..id = r.u32()
        ..owner = r.u8()
        ..x = r.f32()
        ..y = r.f32()
        ..dirX = r.f32()
        ..dirY = r.f32()
        ..speed = r.f32()
        ..hp = r.f32()
        ..maxHp = r.f32()
        ..aug = r.u8()
        ..remaining = r.f32());
    }
    final nm = r.u16();
    for (var i = 0; i < nm; i++) {
      final m = MonsterView()
        ..id = r.u32()
        ..type = r.u8()
        ..x = r.f32()
        ..y = r.f32()
        ..aim = r.f32()
        ..hp = r.f32()
        ..maxHp = r.f32()
        ..target = r.i16()
        ..flags = r.u8()
        ..team = r.u8() - 1
        ..windup = r.f32()
        ..hitFlash = r.u8() / 255;
      if (m.charging) {
        m
          ..specialWindup = r.f32()
          ..specialX = r.f32()
          ..specialY = r.f32();
      }
      s.monsters.add(m);
    }
    if (r.boolean()) {
      s
        ..moba = true
        ..unitsFull = r.boolean();
      final nu = r.u16();
      for (var i = 0; i < nu; i++) {
        final u = MonsterView()
          ..id = r.u32()
          ..type = r.u8()
          ..x = r.u16() / 4
          ..y = r.u16() / 4
          ..aim = r.u8() / 256 * tau
          ..hp = r.u16().toDouble()
          ..maxHp = r.u16().toDouble();
        final f = r.u8();
        u
          ..team = f & 1
          ..flags = f & 2
          ..hitFlash = f & 4 != 0 ? 1 : 0
          ..disarmed = f & 8 != 0
          ..target = r.i8();
        s.units.add(u);
      }
      if (s.unitsFull) {
        final n = r.u8();
        s.scores = [
          for (var i = 0; i < n; i++)
            MobaScore(
              id: r.u8(),
              kills: r.u8(),
              deaths: r.u8(),
              assists: r.u8(),
              cs: r.u16(),
              level: r.u8(),
              position: r.i8(),
              respawn: r.u8(),
              drakes: r.u8(),
              inv: [for (var k = 0; k < ShopItems.slots; k++) r.i8()],
            )
        ];
        final nt = r.u8();
        s.plates = [];
        s.baseRespawn = [];
        for (var i = 0; i < nt; i++) {
          s.plates.add(r.u8());
          s.baseRespawn.add(r.u16());
        }
        s.nexusShield = [r.f32(), r.f32()];
      }
    }
    final ncamp = r.u8();
    s.campTimers = [for (var i = 0; i < ncamp; i++) r.u8()];
    final nep = r.u8();
    s.epicTimers = [for (var i = 0; i < nep; i++) r.f32()];
    final nw = r.u8();
    for (var i = 0; i < nw; i++) {
      s.walls.add(WallView()
        ..id = r.u32()
        ..owner = r.u8()
        ..team = r.u8()
        ..x1 = r.f32()
        ..y1 = r.f32()
        ..x2 = r.f32()
        ..y2 = r.f32()
        ..radius = r.f32()
        ..remaining = r.f32());
    }
    final nl = r.u16();
    for (var i = 0; i < nl; i++) {
      s.loot.add(LootView()
        ..id = r.u32()
        ..kind = r.u8()
        ..index = r.u8()
        ..hero = r.u8()
        ..owner = r.i8()
        ..x = r.f32()
        ..y = r.f32());
    }
    final nbu = r.u8();
    for (var i = 0; i < nbu; i++) {
      s.bushes.add(BushView()
        ..id = r.u32()
        ..x = r.f32()
        ..y = r.f32()
        ..r = r.f32()
        ..remaining = r.f32());
    }
    final nc = r.u16();
    final chests = List<bool>.filled(nc, false);
    for (var i = 0; i < nc; i += 8) {
      final b = r.u8();
      for (var k = 0; k < 8 && i + k < nc; k++) {
        chests[i + k] = b & (1 << k) != 0;
      }
    }
    s.chestOpened = chests;
    final nr = r.u8();
    s.runestones = [for (var i = 0; i < nr; i++) r.f32()];
    final nProps = r.u16();
    s.propGrow = [for (var i = 0; i < nProps; i++) r.u8() / 255];
    final nf = r.u8();
    s.propFuse = {for (var i = 0; i < nf; i++) r.u16(): r.u8() / 255};
    final nrv = r.u8();
    for (var i = 0; i < nrv; i++) {
      s.reveals.add(RevealView()
        ..x = r.f32()
        ..y = r.f32()
        ..r = r.f32()
        ..remaining = r.f32()
        ..kind = r.u8());
    }
    final npw = r.u8();
    for (var i = 0; i < npw; i++) {
      s.probes.add(ProbeView()
        ..x = r.f32()
        ..y = r.f32()
        ..dirX = r.f32()
        ..dirY = r.f32()
        ..mine = r.boolean());
    }
    final ne = r.u16();
    for (var i = 0; i < ne; i++) {
      s.events.add(GameEvent(
        EventType.values[r.u8()],
        a: r.i16(),
        b: r.i16(),
        extra: r.i16(),
        x: r.f32(),
        y: r.f32(),
        x2: r.f32(),
        y2: r.f32(),
        value: r.f32(),
      ));
    }
    return s;
  }

  /// Helper to build a [Player] for a roster entry.
  static Player playerFor(RosterEntry e) => Player(
        id: e.id,
        name: e.name,
        team: e.team,
        hero: Heroes.byIndex(e.hero),
        x: 0,
        y: 0,
        isBot: e.bot,
      );

  static double distance(PlayerView a, PlayerView b) => dist(a.x, a.y, b.x, b.y);
}

extension on BinWriter {
  void i32Like(int v) => u32(v < 0 ? 0xFFFFFFFF : v);
}

extension on BinReader {
  int readI32Like() {
    final v = u32();
    return v == 0xFFFFFFFF ? -1 : v;
  }
}
