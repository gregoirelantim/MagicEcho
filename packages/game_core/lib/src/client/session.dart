import 'dart:math' as math;
import 'dart:typed_data';

import '../data/config.dart';
import '../map/game_map.dart';
import '../net/protocol.dart';
import '../net/snapshot.dart';
import '../sim/collider.dart';
import '../sim/entities.dart';
import '../sim/events.dart';
import '../sim/input.dart';
import '../sim/player_sim.dart';
import '../util/geom.dart';

/// Client side of a match: keeps the snapshot buffer, predicts the local
/// player (with reconciliation) and interpolates everything else.
class ClientSession {
  final MatchStartMsg start;
  final GameMap map;
  final int myId;
  final Map<int, RosterEntry> roster;

  /// Interpolation delay in ticks (remote entities are shown in the past).
  double interpDelay;

  /// Optional sink for immediate local feedback of own casts (visual only).
  CastSink? localSink;

  final List<Snapshot> _buffer = [];
  Snapshot? latest;

  /// Predicted local player.
  late final Player predicted;
  bool hasPredicted = false;
  final List<PlayerInput> _pending = [];
  int _seq = 0;
  late final SimCollider collider;

  double clock = 0;
  bool _clockInit = false;
  double _alpha = 1;
  double _prevX = 0, _prevY = 0, _prevAim = 0;
  double errX = 0, errY = 0;

  /// Interpolated state for rendering (rebuilt by [sample]).
  final List<PlayerView> views = [];
  final List<ProjectileView> projectiles = [];
  final List<DecoyView> decoys = [];
  final List<MonsterView> monsters = [];
  final ZoneView zone = ZoneView();
  final List<GameEvent> events = [];
  int _deliveredTick = -1;
  double renderTick = 0;

  /// Last match end message, if any.
  MatchEndMsg? end;

  ClientSession(this.start, {this.interpDelay = 3})
      : map = start.map,
        myId = start.yourId,
        roster = {for (final e in start.roster) e.id: e} {
    predicted = SnapshotCodec.playerFor(roster[myId]!);
    collider = SimCollider(map, [])
      ..team = roster[myId]!.team
      ..activeBases = [for (var i = 0; i < map.bases.length; i++) start.roster.any((e) => e.team == i)];
  }

  /// Off in the tutorial and on the training ground.
  bool basesEnabled = true;

  /// MOBA phase: bases (barrier, fountain, recall) work until the cutoff.
  bool get basesOn =>
      basesEnabled &&
      map.bases.isNotEmpty &&
      (start.mode == GameMode.moba || (latest?.time ?? 0) < GameConfig.respawnCutoff * start.mode.pace) &&
      !ended;

  /// Base of team [team] if it is in play, else null.
  BaseSpot? baseOf(int team) =>
      team >= 0 && team < map.bases.length && collider.activeBases[team] ? map.bases[team] : null;

  /// The local player stands in its own base (shop in combat, regen).
  bool get inOwnBase {
    final b = baseOf(myTeam);
    return basesOn && b != null && dist2(predicted.x, predicted.y, b.x, b.y) < sqr(GameConfig.baseRadius);
  }

  RosterEntry? entry(int id) => roster[id];
  int get myTeam => roster[myId]!.team;

  bool get alive => latest?.self != null && latest!.perspective == myId && predicted.alive;
  bool get spectating => latest != null && latest!.perspective != myId;
  bool get started => latest != null && latest!.time >= 0;
  bool get ended => latest?.ended ?? false;

  // ------------------------------------------------------------- receive

  void onSnapshotBytes(Uint8List bytes) {
    final s = SnapshotCodec.decode(bytes, (id) {
      final e = roster[id] ?? roster[myId]!;
      return SnapshotCodec.playerFor(e);
    });
    onSnapshot(s);
  }

  void onSnapshot(Snapshot s) {
    final prev = latest;
    if (prev != null && s.tick <= prev.tick) return;
    if (s.moba) _mergeUnits(s, prev);
    _buffer.add(s);
    while (_buffer.length > 90) {
      _buffer.removeAt(0);
    }
    latest = s;

    if (!_clockInit) {
      clock = s.tick.toDouble();
      _clockInit = true;
      _deliveredTick = s.tick - 1;
    } else {
      final drift = s.tick - clock;
      if (drift.abs() > 15) {
        clock = s.tick.toDouble();
      } else {
        clock += drift * 0.08;
      }
    }

    collider.walls = [
      for (final w in s.walls)
        IceWall(
          id: w.id,
          owner: w.owner,
          team: w.team,
          x1: w.x1,
          y1: w.y1,
          x2: w.x2,
          y2: w.y2,
          radius: w.radius,
          remaining: w.remaining,
        )
    ];

    collider.basesOn = basesOn;
    final self = s.self;
    if (s.perspective == myId && self != null) {
      final bx = predicted.x, by = predicted.y;
      predicted.copyFrom(self);
      _pending.removeWhere((i) => i.seq <= s.ackSeq);
      final run = s.time >= 0 && !s.ended;
      for (final inp in _pending) {
        PlayerSim.step(predicted, inp, collider, null, started: run);
      }
      if (hasPredicted) {
        final ex = bx - predicted.x, ey = by - predicted.y;
        if (ex * ex + ey * ey < 120 * 120) {
          errX += ex;
          errY += ey;
        } else {
          errX = 0;
          errY = 0;
          _prevX = predicted.x;
          _prevY = predicted.y;
        }
      } else {
        _prevX = predicted.x;
        _prevY = predicted.y;
        _prevAim = predicted.aim;
        hasPredicted = true;
      }
    }
  }

  /// 5v5: partial ticks carry only the lane units near the recipient; the
  /// far ones (and the scoreboard) are kept from the previous snapshot. The
  /// units then join [Snapshot.monsters] for drawing and targeting.
  void _mergeUnits(Snapshot s, Snapshot? prev) {
    if (!s.unitsFull && prev != null && prev.moba) {
      final me = s.player(s.perspective);
      final px = me?.x ?? predicted.x, py = me?.y ?? predicted.y;
      final have = {for (final u in s.units) u.id};
      const near = (SnapshotCodec.unitNear - 60) * (SnapshotCodec.unitNear - 60);
      for (final u in prev.units) {
        // A near unit missing from this tick is gone (dead or out of sight).
        if (have.contains(u.id) || dist2(u.x, u.y, px, py) < near) continue;
        s.units.add(u);
      }
      s
        ..scores ??= prev.scores
        ..plates = prev.plates
        ..baseRespawn = prev.baseRespawn
        ..nexusShield = prev.nexusShield;
    }
    s.monsters.addAll(s.units);
  }

  // ---------------------------------------------------------------- send

  /// Stamps, quantises and predicts a new input. Returns it (to be sent).
  PlayerInput makeInput(PlayerInput raw) {
    raw.seq = ++_seq;
    raw.quantize();
    final s = latest;
    if (s != null && s.perspective == myId && predicted.alive && hasPredicted) {
      _prevX = predicted.x;
      _prevY = predicted.y;
      _prevAim = predicted.aim;
      final run = s.time + _pending.length * GameConfig.dt >= 0 && !s.ended;
      PlayerSim.step(predicted, raw, collider, localSink, started: run);
      _pending.add(raw.copy());
      while (_pending.length > 120) {
        _pending.removeAt(0);
      }
      _alpha = 0;
    }
    return raw;
  }

  // -------------------------------------------------------------- render

  /// Advances the clocks; call every frame.
  void advance(double dt) {
    clock += dt * GameConfig.tickRate;
    _alpha = math.min(1, _alpha + dt * GameConfig.tickRate);
    final k = math.exp(-12 * dt);
    errX *= k;
    errY *= k;
  }

  double get selfX => lerpD(_prevX, predicted.x, _alpha) + errX;
  double get selfY => lerpD(_prevY, predicted.y, _alpha) + errY;
  double get selfAim => lerpAngle(_prevAim, predicted.aim, _alpha);

  /// Moves remote players, monsters and projectiles [over] ticks past the
  /// last snapshot along their last known velocity (dashes/teleports skipped).
  void _extrapolate(Snapshot prev, Snapshot last, double over) {
    final span = last.tick - prev.tick;
    if (span <= 0) return;
    const maxStep = 40.0; // per tick; faster = dash / blink, not extrapolated
    for (final v in views) {
      if (v.id == myId) continue;
      final p0 = prev.player(v.id), p1 = last.player(v.id);
      if (p0 == null || p1 == null) continue;
      final sx = (p1.x - p0.x) / span, sy = (p1.y - p0.y) / span;
      if (sx * sx + sy * sy > maxStep * maxStep) continue;
      v
        ..x += sx * over
        ..y += sy * over;
    }
    final byId0 = {for (final m in prev.monsters) m.id: m};
    final byId1 = {for (final m in last.monsters) m.id: m};
    for (final v in monsters) {
      final m0 = byId0[v.id], m1 = byId1[v.id];
      if (m0 == null || m1 == null) continue;
      final sx = (m1.x - m0.x) / span, sy = (m1.y - m0.y) / span;
      if (sx * sx + sy * sy > maxStep * maxStep) continue;
      v
        ..x += sx * over
        ..y += sy * over;
    }
    for (final v in projectiles) {
      v
        ..x += v.dirX * v.speed * over * GameConfig.dt
        ..y += v.dirY * v.speed * over * GameConfig.dt;
    }
  }

  /// Builds the interpolated views at the current render time and collects
  /// the events that became due.
  void sample() {
    views.clear();
    projectiles.clear();
    decoys.clear();
    monsters.clear();
    events.clear();
    final last = latest;
    if (last == null) return;

    var rt = clock - interpDelay;
    // Late packet: keep remote things moving for up to 2 ticks instead of
    // freezing then snapping.
    final over = clampD(rt - last.tick, 0, 2);
    if (rt > last.tick) rt = last.tick.toDouble();
    renderTick = rt;

    Snapshot s0 = _buffer.first, s1 = _buffer.first;
    for (var i = _buffer.length - 1; i >= 0; i--) {
      if (_buffer[i].tick <= rt) {
        s0 = _buffer[i];
        s1 = i + 1 < _buffer.length ? _buffer[i + 1] : s0;
        break;
      }
    }
    final span = s1.tick - s0.tick;
    final t = span <= 0 ? 0.0 : clampD((rt - s0.tick) / span, 0, 1);

    for (final p1 in s1.players) {
      final p0 = s0.player(p1.id);
      final v = PlayerView()..copyFrom(p1);
      if (p0 != null && t < 1) {
        v.x = lerpD(p0.x, p1.x, t);
        v.y = lerpD(p0.y, p1.y, t);
        v.aim = lerpAngle(p0.aim, p1.aim, t);
        v.hp = lerpD(p0.hp, p1.hp, t);
        v.shield = lerpD(p0.shield, p1.shield, t);
        v.castAnim = p1.castAnim - (1 - t) * GameConfig.dt;
      }
      views.add(v);
    }

    for (final q1 in s1.projectiles) {
      ProjectileView? q0;
      for (final q in s0.projectiles) {
        if (q.id == q1.id) {
          q0 = q;
          break;
        }
      }
      final v = ProjectileView()
        ..id = q1.id
        ..spell = q1.spell
        ..owner = q1.owner
        ..team = q1.team
        ..dirX = q1.dirX
        ..dirY = q1.dirY
        ..speed = q1.speed
        ..radius = q1.radius
        ..castSeq = q1.castSeq;
      if (q0 != null) {
        v.x = lerpD(q0.x, q1.x, t);
        v.y = lerpD(q0.y, q1.y, t);
      } else {
        // just spawned: extrapolate backwards along its direction
        final back = (1 - t) * GameConfig.dt * q1.speed;
        v.x = q1.x - q1.dirX * back;
        v.y = q1.y - q1.dirY * back;
      }
      projectiles.add(v);
    }

    for (final d1 in s1.decoys) {
      DecoyView? d0;
      for (final d in s0.decoys) {
        if (d.id == d1.id) {
          d0 = d;
          break;
        }
      }
      final v = DecoyView()
        ..id = d1.id
        ..owner = d1.owner
        ..dirX = d1.dirX
        ..dirY = d1.dirY
        ..speed = d1.speed
        ..hp = d1.hp
        ..maxHp = d1.maxHp
        ..aug = d1.aug
        ..remaining = d1.remaining
        ..x = d0 != null ? lerpD(d0.x, d1.x, t) : d1.x
        ..y = d0 != null ? lerpD(d0.y, d1.y, t) : d1.y;
      decoys.add(v);
    }

    final mon0 = s0.monsters.length > 8 ? {for (final m in s0.monsters) m.id: m} : null;
    for (final m1 in s1.monsters) {
      MonsterView? m0;
      if (mon0 != null) {
        m0 = mon0[m1.id];
      } else {
        for (final m in s0.monsters) {
          if (m.id == m1.id) {
            m0 = m;
            break;
          }
        }
      }
      final v = MonsterView()..copyFrom(m1);
      if (m0 != null && t < 1) {
        v.x = lerpD(m0.x, m1.x, t);
        v.y = lerpD(m0.y, m1.y, t);
        v.aim = lerpAngle(m0.aim, m1.aim, t);
        v.hp = lerpD(m0.hp, m1.hp, t);
      }
      monsters.add(v);
    }

    if (over > 0 && _buffer.length >= 2) _extrapolate(_buffer[_buffer.length - 2], last, over);

    final z0 = s0.zone, z1 = s1.zone;
    zone
      ..x = lerpD(z0.x, z1.x, t)
      ..y = lerpD(z0.y, z1.y, t)
      ..r = lerpD(z0.r, z1.r, t)
      ..toX = z1.toX
      ..toY = z1.toY
      ..toR = z1.toR
      ..phase = z1.phase
      ..shrinking = z1.shrinking
      ..timer = z1.timer
      ..dps = z1.dps;

    for (final s in _buffer) {
      if (s.tick > _deliveredTick && s.tick <= rt) {
        events.addAll(s.events);
        _deliveredTick = s.tick;
      }
    }
  }

  /// Snapshot used for slowly-changing things (areas, loot, walls...).
  Snapshot? get display {
    if (_buffer.isEmpty) return null;
    for (var i = _buffer.length - 1; i >= 0; i--) {
      if (_buffer[i].tick <= renderTick + 1) return _buffer[i];
    }
    return _buffer.first;
  }

  int get pendingInputs => _pending.length;
}
