import 'dart:typed_data';

import '../data/config.dart';
import '../data/styles.dart';
import '../map/game_map.dart';
import '../sim/input.dart';
import 'binary.dart';

const int protocolVersion = 17;

/// Message type ids (first byte of every message).
class Msg {
  // client -> server
  static const int hello = 1;
  static const int input = 2;
  static const int startNow = 3;
  static const int leave = 4;
  static const int ping = 5;

  // server -> client
  static const int welcome = 20;
  static const int queue = 21;
  static const int matchStart = 22;
  static const int snapshot = 23;
  static const int matchEnd = 24;
  static const int pong = 25;
  static const int error = 26;

  static int typeOf(Uint8List data) => data.isEmpty ? 0 : data[0];
}

class HelloMsg {
  final String name;
  final int hero;
  final GameMode mode;
  final int version;

  /// Group code: players with the same code queue together, in a private
  /// lobby, and are placed in the same team. Empty = public matchmaking.
  final String party;

  const HelloMsg(this.name, this.hero, this.mode,
      {this.version = protocolVersion, this.party = ''});

  Uint8List encode() {
    final w = BinWriter(64)
      ..u8(Msg.hello)
      ..u16(version)
      ..str(name)
      ..u8(hero)
      ..u8(mode.index)
      ..str(party);
    return w.bytes();
  }

  static HelloMsg decode(Uint8List data) {
    final r = BinReader(data)..u8();
    final v = r.u16();
    final name = r.str();
    final hero = r.u8();
    final mode = GameMode.values[r.u8().clamp(0, GameMode.values.length - 1)];
    final party = r.hasMore ? r.str() : '';
    return HelloMsg(name, hero, mode, version: v, party: party);
  }
}

class InputCodec {
  static Uint8List encode(PlayerInput i) {
    final w = BinWriter(26)
      ..u8(Msg.input)
      ..u32(i.seq)
      ..i8((i.moveX * 127).round())
      ..i8((i.moveY * 127).round())
      ..i8(i.cast)
      ..i16(i.aimX.round())
      ..i16(i.aimY.round())
      ..i8(i.use)
      ..u8((i.interact ? 1 : 0) | (i.charging ? 2 : 0) | (i.aiming ? 4 : 0) | (i.probe ? 8 : 0) | (i.recall ? 16 : 0))
      ..i8(i.upgrade)
      ..i8(i.pick)
      ..u8(i.ping)
      ..i16(i.pingX.round())
      ..i16(i.pingY.round())
      ..i8(i.buy);
    return w.bytes();
  }

  static PlayerInput decode(Uint8List data) {
    final r = BinReader(data)..u8();
    final seq = r.u32();
    final mx = r.i8() / 127;
    final my = r.i8() / 127;
    final cast = r.i8();
    final ax = r.i16().toDouble();
    final ay = r.i16().toDouble();
    final use = r.i8();
    final flags = r.u8();
    final upgrade = r.hasMore ? r.i8() : -1;
    final pick = r.hasMore ? r.i8() : -1;
    final ping = r.hasMore ? r.u8() : 0;
    final pingX = r.hasMore ? r.i16().toDouble() : 0.0;
    final pingY = r.hasMore ? r.i16().toDouble() : 0.0;
    final buy = r.hasMore ? r.i8() : 0;
    return PlayerInput(
      buy: buy,
      upgrade: upgrade,
      pick: pick,
      seq: seq,
      moveX: mx,
      moveY: my,
      cast: cast,
      aimX: ax,
      aimY: ay,
      use: use,
      interact: flags & 1 != 0,
      charging: flags & 2 != 0,
      aiming: flags & 4 != 0,
      probe: flags & 8 != 0,
      recall: flags & 16 != 0,
      ping: ping,
      pingX: pingX,
      pingY: pingY,
    );
  }
}

class SimpleMsg {
  static Uint8List encode(int type) => Uint8List.fromList([type]);
}

class PingMsg {
  static Uint8List encode(int type, double t) {
    final w = BinWriter(12)
      ..u8(type)
      ..f64(t);
    return w.bytes();
  }

  static double decode(Uint8List data) => (BinReader(data)..u8()).f64();
}

class WelcomeMsg {
  final int clientId;
  final String serverName;
  const WelcomeMsg(this.clientId, this.serverName);

  Uint8List encode() => (BinWriter(32)
        ..u8(Msg.welcome)
        ..u32(clientId)
        ..str(serverName))
      .bytes();

  static WelcomeMsg decode(Uint8List data) {
    final r = BinReader(data)..u8();
    return WelcomeMsg(r.u32(), r.str());
  }
}

class ErrorMsg {
  final String message;
  const ErrorMsg(this.message);
  Uint8List encode() => (BinWriter(64)
        ..u8(Msg.error)
        ..str(message))
      .bytes();
  static ErrorMsg decode(Uint8List data) =>
      ErrorMsg((BinReader(data)..u8()).str());
}

class QueueMsg {
  final GameMode mode;
  final int humans;
  final int needed;
  /// Seconds before bots fill the match (negative: private group, waits
  /// for a member to launch).
  final double secondsLeft;
  final List<String> names;
  final List<int> heroes;
  final String party;

  const QueueMsg(this.mode, this.humans, this.needed, this.secondsLeft,
      this.names, {this.heroes = const [], this.party = ''});

  Uint8List encode() {
    final w = BinWriter(128)
      ..u8(Msg.queue)
      ..u8(mode.index)
      ..u8(humans)
      ..u8(needed)
      ..f32(secondsLeft)
      ..str(party)
      ..u8(names.length);
    for (var i = 0; i < names.length; i++) {
      w
        ..str(names[i])
        ..u8(i < heroes.length ? heroes[i] : 0);
    }
    return w.bytes();
  }

  static QueueMsg decode(Uint8List data) {
    final r = BinReader(data)..u8();
    final mode = GameMode.values[r.u8()];
    final humans = r.u8();
    final needed = r.u8();
    final secs = r.f32();
    final party = r.str();
    final n = r.u8();
    final names = <String>[], heroes = <int>[];
    for (var i = 0; i < n; i++) {
      names.add(r.str());
      heroes.add(r.u8());
    }
    return QueueMsg(mode, humans, needed, secs, names, heroes: heroes, party: party);
  }
}

class RosterEntry {
  final int id;
  final String name;
  final int hero;
  final int team;
  final bool bot;
  const RosterEntry(this.id, this.name, this.hero, this.team, this.bot);
}

class MatchStartMsg {
  final int yourId;
  final GameMode mode;
  final int seed;
  final GameMap map;
  final List<RosterEntry> roster;

  const MatchStartMsg(this.yourId, this.mode, this.seed, this.map, this.roster);

  Uint8List encode() {
    final w = BinWriter(16 * 1024)
      ..u8(Msg.matchStart)
      ..u8(yourId)
      ..u8(mode.index)
      ..u32(seed);
    MapCodec.write(w, map);
    w.u8(roster.length);
    for (final e in roster) {
      w
        ..u8(e.id)
        ..str(e.name)
        ..u8(e.hero)
        ..u8(e.team)
        ..boolean(e.bot);
    }
    return w.bytes();
  }

  static MatchStartMsg decode(Uint8List data) {
    final r = BinReader(data)..u8();
    final you = r.u8();
    final mode = GameMode.values[r.u8()];
    final seed = r.u32();
    final map = MapCodec.read(r);
    final n = r.u8();
    final roster = [
      for (var i = 0; i < n; i++)
        RosterEntry(r.u8(), r.str(), r.u8(), r.u8(), r.boolean())
    ];
    return MatchStartMsg(you, mode, seed, map, roster);
  }
}

class MatchEndMsg {
  final int placement;
  final int kills;
  final double damage;
  final int winnerTeam;
  final int teams;
  final bool won;

  const MatchEndMsg({
    required this.placement,
    required this.kills,
    required this.damage,
    required this.winnerTeam,
    required this.teams,
    required this.won,
  });

  Uint8List encode() => (BinWriter(32)
        ..u8(Msg.matchEnd)
        ..u8(placement)
        ..u16(kills)
        ..f32(damage)
        ..i8(winnerTeam)
        ..u8(teams)
        ..boolean(won))
      .bytes();

  static MatchEndMsg decode(Uint8List data) {
    final r = BinReader(data)..u8();
    return MatchEndMsg(
      placement: r.u8(),
      kills: r.u16(),
      damage: r.f32(),
      winnerTeam: r.i8(),
      teams: r.u8(),
      won: r.boolean(),
    );
  }
}

class MapCodec {
  static void write(BinWriter w, GameMap m) {
    w
      ..f32(m.width)
      ..f32(m.height)
      ..u32(m.seed)
      ..u16(m.obstacles.length);
    for (final o in m.obstacles) {
      w
        ..u8(o.style.index)
        ..u8(o.variant)
        ..f32(o.x)
        ..f32(o.y)
        ..f32(o.r)
        ..f32(o.hw)
        ..f32(o.hh);
    }
    w.u16(m.bushes.length);
    for (final b in m.bushes) {
      w
        ..f32(b.x)
        ..f32(b.y)
        ..f32(b.r)
        ..u16(b.patch)
        ..u8(b.variant);
    }
    w.u16(m.chests.length);
    for (final c in m.chests) {
      w
        ..f32(c.x)
        ..f32(c.y);
    }
    w.u16(m.paths.length);
    for (final p in m.paths) {
      w.u16(p.length);
      for (final v in p) {
        w.f32(v);
      }
    }
    for (final list in [m.camps, m.lairs]) {
      w.u8(list.length);
      for (final c in list) {
        w
          ..u8(c.type)
          ..f32(c.x)
          ..f32(c.y);
      }
    }
    w.u16(m.props.length);
    for (final p in m.props) {
      w
        ..u8(p.type)
        ..f32(p.x)
        ..f32(p.y)
        ..f32(p.angle);
    }
    w.u8(m.bases.length);
    for (final b in m.bases) {
      w
        ..f32(b.x)
        ..f32(b.y);
    }
    w.u8(m.lanes.length);
    for (final l in m.lanes) {
      w.u16(l.length);
      for (final v in l) {
        w.f32(v);
      }
    }
    w.u8(m.towers.length);
    for (final t in m.towers) {
      w
        ..u8(t.team)
        ..u8(t.lane + 1)
        ..u8(t.kind.index)
        ..f32(t.x)
        ..f32(t.y);
    }
  }

  static GameMap read(BinReader r) {
    final width = r.f32(), height = r.f32();
    final seed = r.u32();
    final no = r.u16();
    final obstacles = <Obstacle>[];
    for (var i = 0; i < no; i++) {
      final style = ObstacleStyle.values[r.u8()];
      final variant = r.u8();
      obstacles.add(Obstacle(
          id: i,
          style: style,
          variant: variant,
          x: r.f32(),
          y: r.f32(),
          r: r.f32(),
          hw: r.f32(),
          hh: r.f32()));
    }
    final nb = r.u16();
    final bushes = [
      for (var i = 0; i < nb; i++)
        Bush(i, r.f32(), r.f32(), r.f32(), r.u16(), r.u8())
    ];
    final nc = r.u16();
    final chests = [for (var i = 0; i < nc; i++) ChestSpot(i, r.f32(), r.f32())];
    final np = r.u16();
    final paths = <List<double>>[];
    for (var i = 0; i < np; i++) {
      final n = r.u16();
      paths.add([for (var k = 0; k < n; k++) r.f32()]);
    }
    final camps = [for (var i = 0, n = r.u8(); i < n; i++) CampSpot(i, r.u8(), r.f32(), r.f32())];
    final lairs = [for (var i = 0, n = r.u8(); i < n; i++) CampSpot(i, r.u8(), r.f32(), r.f32())];
    final props = [for (var i = 0, n = r.u16(); i < n; i++) PropSpot(i, r.u8(), r.f32(), r.f32(), r.f32())];
    final bases = [for (var i = 0, n = r.u8(); i < n; i++) BaseSpot(i, r.f32(), r.f32())];
    final lanes = <List<double>>[];
    for (var i = 0, n = r.u8(); i < n; i++) {
      final k = r.u16();
      lanes.add([for (var j = 0; j < k; j++) r.f32()]);
    }
    final towers = [
      for (var i = 0, n = r.u8(); i < n; i++)
        TowerSpot(i, r.u8(), r.u8() - 1, TowerKind.values[r.u8()], r.f32(), r.f32())
    ];
    return GameMap(
      width: width,
      height: height,
      seed: seed,
      obstacles: obstacles,
      bushes: bushes,
      chests: chests,
      paths: paths,
      camps: camps,
      lairs: lairs,
      props: props,
      bases: bases,
      lanes: lanes,
      towers: towers,
    );
  }
}
