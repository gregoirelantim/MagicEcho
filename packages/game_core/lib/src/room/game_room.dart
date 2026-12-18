import 'dart:collection';
import 'dart:typed_data';

import '../ai/bot_brain.dart';
import '../data/config.dart';
import '../data/heroes.dart';
import '../map/game_map.dart';
import '../map/map_generator.dart';
import '../data/moba.dart';
import '../map/moba_map.dart';
import '../net/protocol.dart';
import '../net/snapshot.dart';
import '../sim/entities.dart';
import '../sim/input.dart';
import '../data/monsters.dart';
import '../sim/world.dart';
import '../util/rng.dart';

class RoomMember {
  final int playerId;
  final int clientId;
  BotBrain? brain;
  final ListQueue<PlayerInput> inputs = ListQueue();
  int lastSeq = 0;
  bool connected = true;
  int spectate = -1;
  bool endSent = false;

  /// Bot that stays still (tutorial dummies).
  bool idle = false;

  RoomMember(this.playerId, this.clientId, {this.brain});

  bool get isBot => clientId < 0;
}

/// One match: a [World], its members (humans and bots), input queues and
/// per-player snapshots. Used by the dedicated server and the offline mode.
class GameRoom {
  static const botNames = [
    'Morgane', 'Ignis', 'Faelan', 'Nyx', 'Torvald', 'Lysandre', 'Orin',
    'Selene', 'Kaëlis', 'Bram', 'Ysolde', 'Varek', 'Mira', 'Thorne',
    'Elowen', 'Draven', 'Isolde', 'Corvin', 'Astrid', 'Zephyr',
  ];

  final int seed;
  final GameMode mode;
  final GameMap map;
  late final World world;
  final List<RoomMember> members = [];
  final Rng _rng;

  /// Fixed skill for every bot (newcomer matches use easy bots).
  double? botSkill;
  double _endTimer = 0;

  /// Max inputs applied per player and per tick (catch-up after lag).
  static const int maxInputsPerTick = 3;

  GameRoom({required this.seed, required this.mode, GameMap? map})
      : map = map ??
            (mode.isMoba
                ? MobaMapGenerator.generate(seed)
                : MapGenerator.generate(seed, size: mode.mapSize, spawns: mode.teamCount)),
        _rng = Rng(seed * 7 + 3) {
    world = World(map: this.map, mode: mode, seed: seed);
  }

  bool get full => world.players.length >= mode.maxPlayers;

  /// First team with a free slot.
  int _openTeam() {
    for (var t = 0; t < mode.teamCount; t++) {
      if (world.players.where((p) => p.team == t).length < mode.teamSize) return t;
    }
    return world.players.length ~/ mode.teamSize;
  }

  int addHuman(String name, int heroIndex, {int clientId = 0, int? team}) {
    team ??= _openTeam();
    final p = world.addPlayer(name, team, Heroes.byIndex(heroIndex));
    members.add(RoomMember(p.id, clientId));
    return p.id;
  }

  /// [team] and [name] are set by a champion select that already seated
  /// its bots (5v5).
  int addBot({int? heroIndex, int? team, String? name}) {
    team ??= _openTeam();
    if (heroIndex == null) {
      // Avoid a hero already in this team.
      final taken = {for (final p in world.players) if (p.team == team) p.hero.index};
      final free = [for (var i = 0; i < Heroes.all.length; i++) if (!taken.contains(i)) i];
      if (free.isNotEmpty) heroIndex = free[_rng.nextInt(free.length)];
    }
    final used = world.players.map((p) => p.name).toSet();
    var botName = name ?? botNames[_rng.nextInt(botNames.length)];
    for (var i = 0; i < 10 && used.contains(botName); i++) {
      botName = botNames[_rng.nextInt(botNames.length)];
    }
    final hero = Heroes.byIndex(heroIndex ?? _rng.nextInt(Heroes.all.length));
    final p = world.addPlayer(botName, team, hero, isBot: true);
    members.add(RoomMember(p.id, -1,
        brain: BotBrain(p.id, seed * 131 + p.id, skill: botSkill ?? _rng.range(0.35, 0.8))));
    return p.id;
  }

  void fillWithBots() {
    while (!full) {
      addBot();
    }
    if (mode == GameMode.moba) assignMobaPositions();
  }

  /// 5v5 without a champion select (offline): each player without a
  /// position takes a free one, humans first, the hero's best fit first.
  void assignMobaPositions() {
    for (var team = 0; team < mode.teamCount; team++) {
      final squad = world.players.where((p) => p.team == team).toList()
        ..sort((a, b) => (a.isBot ? 1 : 0).compareTo(b.isBot ? 1 : 0));
      final free = {for (final p in MobaPosition.values) p.index}..removeAll(squad.map((p) => p.position));
      for (final p in squad) {
        if (p.position >= 0 || free.isEmpty) continue;
        final fit = p.hero.positions.map((x) => x.index).where(free.contains).firstOrNull;
        p.position = fit ?? free.first;
        free.remove(p.position);
      }
    }
  }

  RoomMember? member(int playerId) {
    for (final m in members) {
      if (m.playerId == playerId) return m;
    }
    return null;
  }

  List<RosterEntry> get roster => [
        for (final p in world.players)
          RosterEntry(p.id, p.name, p.hero.index, p.team, p.isBot)
      ];

  Uint8List matchStartFor(int playerId) =>
      MatchStartMsg(playerId, mode, seed, map, roster).encode();

  void pushInput(int playerId, PlayerInput inp) {
    final m = member(playerId);
    if (m == null || m.brain != null) return;
    if (inp.seq <= m.lastSeq) return;
    if (m.inputs.isNotEmpty && inp.seq <= m.inputs.last.seq) return;
    m.inputs.add(inp);
    while (m.inputs.length > 30) {
      m.lastSeq = m.inputs.removeFirst().seq;
    }
  }

  /// A human left: a bot takes over the hero.
  void disconnect(int playerId) {
    final m = member(playerId);
    if (m == null) return;
    m.connected = false;
    m.brain ??= BotBrain(playerId, seed + playerId * 17, skill: 0.5);
  }

  void step() {
    world.beginTick();
    for (final m in members) {
      final p = world.byId(m.playerId)!;
      final brain = m.brain;
      if (brain != null) {
        world.applyInput(p, m.idle ? PlayerInput() : brain.think(world, p));
      } else {
        var n = 0;
        while (m.inputs.isNotEmpty && n < maxInputsPerTick) {
          final inp = m.inputs.removeFirst();
          world.applyInput(p, inp);
          m.lastSeq = inp.seq;
          n++;
        }
      }
    }
    world.update();
    if (world.ended) _endTimer += GameConfig.dt;
  }

  /// True a few seconds after the end (lets clients see the result).
  bool get finished => world.ended && _endTimer > 6;

  /// Humans still connected.
  int get connectedHumans =>
      members.where((m) => !m.isBot && m.connected).length;

  Player _perspective(RoomMember m) {
    final me = world.byId(m.playerId)!;
    if (me.alive || me.respawning) return me;
    final cur = m.spectate >= 0 ? world.byId(m.spectate) : null;
    if (cur != null && cur.alive) return cur;
    Player? pick;
    for (final p in world.players) {
      if (p.alive && p.team == me.team) pick = p;
    }
    pick ??= world.byId(me.lastHitBy);
    if (pick == null || !pick.alive) {
      for (final p in world.players) {
        if (p.alive) {
          pick = p;
          break;
        }
      }
    }
    pick ??= me;
    m.spectate = pick.id;
    return pick;
  }

  Uint8List snapshotFor(int playerId) {
    final m = member(playerId)!;
    final persp = _perspective(m);
    return SnapshotCodec.encode(world, persp, m.lastSeq, recipientId: playerId);
  }

  /// Result message once the player's team is out (or the match ended).
  Uint8List? endFor(int playerId) {
    final m = member(playerId);
    if (m == null || m.endSent) return null;
    final p = world.byId(playerId)!;
    final teamOut = p.placement > 0;
    if (!teamOut && !world.ended) return null;
    if (!world.ended && world.players.any((o) => o.team == p.team && o.alive)) {
      return null;
    }
    m.endSent = true;
    return MatchEndMsg(
      placement: p.placement == 0 ? 1 : p.placement,
      kills: p.kills,
      damage: p.damageDealt,
      winnerTeam: world.winnerTeam,
      teams: {for (final o in world.players) o.team}.length,
      won: world.ended && world.winnerTeam == p.team,
    ).encode();
  }
}

/// Offline match: the room runs inside the app, driven by the game loop.
class LocalHost {
  late final GameRoom room;
  late final int humanId;

  LocalHost({
    required int seed,
    required GameMode mode,
    required String name,
    required int hero,
    List<int>? botHeroes,
    bool training = false,
  }) {
    room = GameRoom(seed: seed, mode: mode);
    humanId = room.addHuman(name, hero);
    if (botHeroes == null) {
      room.fillWithBots();
    } else {
      for (final h in botHeroes) {
        room.addBot(heroIndex: h);
      }
    }
    if (training) {
      // Training ground: idle, unkillable dummies; no zone; jungle kept.
      final w = room.world;
      w
        ..zoneEnabled = false
        ..basesEnabled = false
        ..endless = true
        ..time = 0; // no start countdown on the training ground
      for (final m in room.members) {
        if (m.playerId == humanId) continue;
        m.idle = true;
        w.trainingDummies.add(m.playerId);
      }
      // The player starts at max level with every rank (ultimate included).
      final me = w.byId(humanId);
      if (me != null) {
        me
          ..xp = me.rules.thresholds.last
          ..level = me.rules.levelFor(me.rules.thresholds.last);
        for (var guard = 0; guard < 40; guard++) {
          var any = false;
          for (final slot in const [3, 1, 2, 5]) {
            if (me.canRankUp(slot)) {
              me.rankUp(slot);
              any = true;
            }
          }
          if (!any) break;
        }
        // Gold to try the shop.
        me.gold = 9000;
        me
          ..hp = me.maxHp
          ..mana = me.maxMana
          ..ult = 100;
      }
    }
  }

  /// Training toggle (see [World.trainingNoCooldowns]).
  set noCooldowns(bool v) => room.world.trainingNoCooldowns = v;

  Uint8List get matchStart => room.matchStartFor(humanId);

  void sendInput(Uint8List bytes) {
    if (Msg.typeOf(bytes) == Msg.input) {
      room.pushInput(humanId, InputCodec.decode(bytes));
    }
  }

  /// Steps one tick and returns the messages for the human.
  List<Uint8List> step() {
    room.step();
    final out = <Uint8List>[room.snapshotFor(humanId)];
    final end = room.endFor(humanId);
    if (end != null) out.add(end);
    return out;
  }
}
