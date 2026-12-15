import '../app/settings.dart';
import '../audio/sound.dart';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:game_core/game_core.dart';

import '../net/connection.dart';
import 'input_state.dart';
import 'tutorial.dart';

/// Kill feed / notification line.
class FeedItem {
  final String text;
  final int color;
  final double time;
  const FeedItem(this.text, this.color, this.time);
}

/// Receives game events at render time (implemented by the renderer).
abstract class EventListener {
  void onGameEvent(GameEvent e, MatchController c);
}

/// Drives a match on the client: network I/O, fixed-rate input, prediction,
/// interpolation and HUD state.
class MatchController extends ChangeNotifier {
  final Connection connection;
  final ClientSession session;
  final InputState input = InputState();

  /// Offline demo: a bot plays the local hero (used for showcase captures).
  BotBrain? autopilot;

  /// Interactive tutorial (offline only).
  TutorialDirector? tutorial;

  EventListener? listener;

  /// Notified every frame (HUD painters repaint on it).
  final ChangeNotifier frame = _Pulse();

  final ValueNotifier<List<FeedItem>> feed = ValueNotifier(const []);
  final ValueNotifier<String?> banner = ValueNotifier(null);
  final ValueNotifier<MatchEndMsg?> end = ValueNotifier(null);
  final ValueNotifier<bool> disconnected = ValueNotifier(false);

  double time = 0;

  /// Camera centre and half extents in world units (written by the renderer,
  /// read by the minimap frame).
  double camX = 0, camY = 0, camHalfW = 0, camHalfH = 0;

  /// Frames actually drawn per second (measured by the game view).
  int measuredFps = 0;

  /// Wild Rift-style targeting. Ids: hero id, or monster id + [monsterTag].
  /// [lockedId]: enemy locked by dragging the attack button onto it.
  /// [selectingId]: candidate under the drag. [autoTargetId]: who an
  /// auto-aimed attack would hit now (for the ground marker). -1 = none.
  static const int monsterTag = 1 << 20;
  int lockedId = -1;
  int selectingId = -1;
  int autoTargetId = -1;
  double _lockLost = 0;
  bool _wasSpotted = false;
  double _acc = 0;
  double _pingTimer = 0;
  int pingMs = 0;
  double _bannerTimer = 0;
  int _lastCountdown = -1;
  final Stopwatch _clock = Stopwatch()..start();

  MatchController(this.connection, MatchStartMsg start)
      : session = ClientSession(start, interpDelay: connection.isLocal ? 1.2 : 3.2) {
    Sound.I.playMusic('match');
  }

  factory MatchController.offline({
    required int seed,
    required GameMode mode,
    required String name,
    required int hero,
  }) {
    final host = LocalHost(seed: seed, mode: mode, name: name, hero: hero);
    // Captures: ?nearprop=TYPE starts next to a map prop of that type.
    if (kIsWeb) {
      final np = int.tryParse(Uri.base.queryParameters['nearprop'] ?? '');
      final w = host.room.world;
      final p = w.byId(host.humanId);
      final pr = np == null ? null : w.map.props.where((x) => x.type == np).firstOrNull;
      if (p != null && pr != null) {
        final (x, y) = w.map.pushOut(pr.x + 90, pr.y + 50, p.radius);
        p
          ..x = x
          ..y = y;
      }
      // ?nearcamp=1: next to the first jungle camp.
      if (p != null && Uri.base.queryParameters.containsKey('nearcamp') && w.map.camps.isNotEmpty) {
        final cp = w.map.camps.first;
        final (x, y) = w.map.pushOut(cp.x + 230, cp.y + 60, p.radius);
        p
          ..x = x
          ..y = y;
      }
    }
    final start = MatchStartMsg.decode(host.matchStart);
    final c = MatchController(LocalConnection(host), start);
    // Captures: ?pan=DX,DY holds a screen drag of the free camera.
    if (kIsWeb) {
      final pan = Uri.base.queryParameters['pan']?.split(',');
      if (pan != null && pan.length == 2) {
        c.input
          ..panX = double.tryParse(pan[0]) ?? 0
          ..panY = double.tryParse(pan[1]) ?? 0;
      }
    }
    // first snapshot so that everything is ready on the first frame
    c.connection.hostTick();
    c._drain();
    return c;
  }

  /// Offline tutorial match: the player and two training dummies.
  factory MatchController.tutorialMatch({required String name, required int hero}) {
    final host = LocalHost(
        seed: 4242, mode: GameMode.solo, name: name, hero: hero, botHeroes: const [1, 3]);
    final start = MatchStartMsg.decode(host.matchStart);
    final c = MatchController(LocalConnection(host), start);
    c.tutorial = TutorialDirector(c);
    c.connection.hostTick();
    c._drain();
    return c;
  }

  /// Runs [seconds] of match time at once (demo captures). Call before a
  /// renderer is attached so that only the end state is shown.
  void fastForward(double seconds) {
    final n = (seconds / GameConfig.dt).round();
    for (var i = 0; i < n && end.value == null; i++) {
      update(GameConfig.dt);
    }
  }

  int get myId => session.myId;
  int get myTeam => session.myTeam;
  Player get me => session.predicted;
  GameMode get mode => session.start.mode;

  // ------------------------------------------------------------- frame

  void update(double dt) {
    time += dt;
    _drain();
    _acc += dt;
    var steps = 0;
    while (_acc >= GameConfig.dt && steps < 4) {
      _acc -= GameConfig.dt;
      steps++;
      _tick();
    }
    if (_acc > GameConfig.dt * 4) _acc = 0;
    tutorial?.update(dt);
    session.advance(dt);
    session.sample();
    Sound.I
      ..listenerX = session.selfX
      ..listenerY = session.selfY
      ..hasListener = listener != null;
    final spotted = session.alive && session.predicted.spotted > 0;
    if (spotted && !_wasSpotted && listener != null) {
      Sound.I.play(Sfx.zoneWarning, volume: 0.45);
      _showBanner('Repéré par l\'ennemi !', 1.6);
    }
    _wasSpotted = spotted;
    for (final e in session.events) {
      _onEvent(e);
      listener?.onGameEvent(e, this);
    }
    if (!connection.isLocal) {
      _pingTimer -= dt;
      if (_pingTimer <= 0) {
        _pingTimer = 2;
        connection.send(PingMsg.encode(Msg.ping, _clock.elapsedMicroseconds / 1000));
      }
      if (connection.closed && !disconnected.value && end.value == null) {
        disconnected.value = true;
      }
    }
    _updateBanner(dt);
    _trimFeed();
    (frame as _Pulse).pulse();
  }

  void _drain() {
    for (final m in connection.poll()) {
      _handle(m);
    }
  }

  void _handle(Uint8List m) {
    switch (Msg.typeOf(m)) {
      case Msg.snapshot:
        session.onSnapshotBytes(m);
      case Msg.matchEnd:
        final e = MatchEndMsg.decode(m);
        session.end = e;
        if (end.value == null && listener != null) {
          Sound.I.play(e.won || e.placement <= 1 ? Sfx.victory : Sfx.defeat);
          Sound.I.duck(true);
        }
        end.value = e;
      case Msg.pong:
        final t = PingMsg.decode(m);
        pingMs = (_clock.elapsedMicroseconds / 1000 - t).round();
      default:
        break;
    }
  }

  void _tick() {
    if (session.latest == null) return;
    final raw = _buildInput();
    final inp = session.makeInput(raw);
    connection.send(InputCodec.encode(inp));
    if (connection.isLocal) {
      connection.hostTick();
      _drain();
    }
  }

  // ------------------------------------------------------------- input

  PlayerInput _buildInput() {
    final ap = autopilot;
    final conn = connection;
    if (ap != null && conn is LocalConnection) {
      final w = conn.host.room.world;
      return ap.think(w, w.players[myId]);
    }
    final i = input;
    final raw = PlayerInput(moveX: i.moveX, moveY: i.moveY);
    final me = session.predicted;
    if (!session.alive) {
      i.casts.clear();
      return raw;
    }
    final basic = me.spellFor(0);

    _updateLock();
    // Dragging the (non-charged) attack button selects a target along the
    // drag; releasing locks it (Wild Rift). Elsewhere a drag aims manually.
    final selecting = i.heldSlot == 0 && i.dragging && !basic.chargeable && !i.cancelHover;
    final sel = selecting ? _selectAlong(i.dragX, i.dragY) : null;
    selectingId = sel?.id ?? -1;
    if (i.lockRelease) {
      i.lockRelease = false;
      lockedId = i.lockCandidate;
      _lockLost = 0;
    }
    i.lockCandidate = selectingId;
    autoTargetId = i.heldSlot == 0 && !selecting ? (_target(_reachFor(0) + 30)?.id ?? -1) : -1;

    if (i.heldSlot >= 0 && i.dragging && !i.cancelHover && !(selecting && sel != null)) {
      final (ax, ay) = _manualAim(i.heldSlot, i.dragX, i.dragY);
      raw.aiming = true;
      raw.aimX = ax;
      raw.aimY = ay;
    }

    if (i.heldSlot == 0 && basic.chargeable && !i.cancelHover) {
      raw.charging = true;
      if (!raw.aiming) {
        final (ax, ay) = _autoAim(0);
        raw.aimX = ax;
        raw.aimY = ay;
        raw.aiming = true;
      }
    }

    // Continuous basic attack while held.
    if (i.heldSlot == 0 &&
        !basic.chargeable &&
        !i.cancelHover &&
        me.cooldowns[0] <= 0) {
      final (ax, ay) = sel != null
          ? _aimAt(0, sel)
          : i.dragging
              ? _manualAim(0, i.dragX, i.dragY)
              : _autoAim(0);
      raw.cast = 0;
      raw.aimX = ax;
      raw.aimY = ay;
    }

    // Released buttons.
    for (var k = 0; k < i.casts.length && raw.cast < 0; k++) {
      final c = i.casts[k];
      final recast = me.recastSlot == c.slot && me.recastTimer > 0;
      if (!recast && me.cooldownLeft(c.slot) > 0 && c.slot != 0) {
        c.ttl--;
        continue;
      }
      if (c.slot == 0 && !basic.chargeable && me.cooldowns[0] > 0) {
        c.ttl--;
        continue;
      }
      final (ax, ay) = c.manual ? _manualAim(c.slot, c.dx, c.dy) : _autoAim(c.slot);
      raw.cast = c.slot;
      raw.aimX = ax;
      raw.aimY = ay;
      c.ttl = 0;
    }
    i.casts.removeWhere((c) => c.ttl <= 0);

    // Echo probe (only on a tick without a spell: they share the aim).
    if (i.probeFire && raw.cast < 0) {
      i.probeFire = false;
      double dx, dy;
      if (i.probeManual && (i.probeDX != 0 || i.probeDY != 0)) {
        dx = i.probeDX;
        dy = i.probeDY;
      } else {
        final ml = math.sqrt(i.moveX * i.moveX + i.moveY * i.moveY);
        dx = ml > 0.2 ? i.moveX : math.cos(me.aim);
        dy = ml > 0.2 ? i.moveY : math.sin(me.aim);
      }
      final l = math.sqrt(dx * dx + dy * dy);
      raw
        ..probe = true
        ..aimX = (dx / l * 1000).roundToDouble()
        ..aimY = (dy / l * 1000).roundToDouble();
    }

    if (i.use >= 0) {
      raw.use = i.use;
      i.use = -1;
    }
    if (i.interact) {
      raw.interact = true;
      i.interact = false;
    }
    if (i.upgrade >= 0) {
      raw.upgrade = i.upgrade;
      i.upgrade = -1;
    }
    if (i.pick >= 0) {
      raw.pick = i.pick;
      i.pick = -1;
    }
    return raw;
  }

  SpellDef spellFor(int slot) => session.predicted.spellFor(slot);

  double spellRange(SpellDef s) => s.range * session.predicted.rangeMul;

  (double, double) _manualAim(int slot, double dx, double dy) {
    final s = spellFor(slot);
    final l = math.sqrt(dx * dx + dy * dy);
    if (l < 1e-4) return _autoAim(slot);
    final nx = dx / l, ny = dy / l;
    if (s.targetsPoint) {
      final d = math.max(40.0, math.min(1.0, l) * spellRange(s));
      return (nx * d, ny * d);
    }
    return (nx * 200, ny * 200);
  }

  /// Aim vector towards the best target for [slot]: the locked enemy, else
  /// the enemy hero in reach picked by the player's priority (lowest HP by
  /// default), else a jungle monster, else straight ahead.
  (double, double) _autoAim(int slot) {
    final me = session.predicted;
    final s = spellFor(slot);
    if (s.kind == SpellKind.heal) return (math.cos(me.aim), math.sin(me.aim));
    if (s.kind == SpellKind.dash || (s.kind == SpellKind.blink && _target(spellRange(s) + 40, heroesOnly: true) == null)) {
      final ml = math.sqrt(input.moveX * input.moveX + input.moveY * input.moveY);
      final dx = ml > 0.2 ? input.moveX / ml : math.cos(me.aim);
      final dy = ml > 0.2 ? input.moveY / ml : math.sin(me.aim);
      final d = spellRange(s);
      return (dx * d, dy * d);
    }
    final t = _target(_reachFor(slot) + 30);
    if (t != null) return _aimAt(slot, t);
    final d = s.targetsPoint ? spellRange(s) : 200.0;
    return (math.cos(me.aim) * d, math.sin(me.aim) * d);
  }

  /// How far auto-aim looks for [slot].
  double _reachFor(int slot) {
    final s = spellFor(slot);
    var reach = spellRange(s);
    if (s.kind == SpellKind.melee) reach = math.max(reach + 120, 220);
    if (s.targetsPoint) reach += s.radius * 0.5;
    if (s.aim == AimShape.self) reach = 600;
    return reach;
  }

  /// Aim vector at [t], leading moving heroes for projectiles.
  (double, double) _aimAt(int slot, _Target t) {
    final s = spellFor(slot);
    var dx = t.x - session.selfX, dy = t.y - session.selfY;
    if (s.speed > 0 && t.speed > 0) {
      final d = math.sqrt(dx * dx + dy * dy);
      final lead = d / s.speed * 0.5;
      dx += t.moveX * t.speed * lead;
      dy += t.moveY * t.speed * lead;
    }
    return (dx, dy);
  }

  /// Best target within [reach] (see [_autoAim]).
  _Target? _target(double reach, {bool heroesOnly = false}) {
    final mx = session.selfX, my = session.selfY;
    final locked = _byId(lockedId);
    if (locked != null && dist(mx, my, locked.x, locked.y) <= reach * 1.25) return locked;
    _Target? best;
    var bestScore = double.infinity;
    for (final t in _enemies(heroesOnly: heroesOnly)) {
      final d = dist(mx, my, t.x, t.y);
      if (d > reach) continue;
      // Heroes first, then downed heroes, then monsters.
      final tier = t.monster ? 2e6 : (t.downed ? 1e6 : 0.0);
      final score = tier +
          switch (Settings.targetPriority) {
            1 => t.hp / math.max(1, t.maxHp) * 1000,
            2 => d,
            _ => t.hp,
          };
      if (score < bestScore) {
        bestScore = score;
        best = t;
      }
    }
    return best;
  }

  /// Enemy closest to the drag direction (within ~35 degrees), for the lock.
  _Target? _selectAlong(double dx, double dy) {
    final l = math.sqrt(dx * dx + dy * dy);
    if (l < 1e-3) return null;
    final ux = dx / l, uy = dy / l;
    final mx = session.selfX, my = session.selfY;
    final range = math.max(700.0, _reachFor(0) * 1.6);
    _Target? best;
    var bestCos = math.cos(35 * math.pi / 180);
    for (final t in _enemies()) {
      final ex = t.x - mx, ey = t.y - my;
      final d = math.sqrt(ex * ex + ey * ey);
      if (d > range || d < 1) continue;
      // monsters only win when no hero is in the cone
      final c = (ex * ux + ey * uy) / d - (t.monster ? 0.2 : 0);
      if (c > bestCos) {
        bestCos = c;
        best = t;
      }
    }
    return best;
  }

  List<_Target> _enemies({bool heroesOnly = false}) {
    final out = <_Target>[];
    for (final v in session.views) {
      if (!v.has(PF.alive)) continue;
      final e = session.entry(v.id);
      if (e == null || e.team == myTeam) continue;
      out.add(_Target(v.id, v.x, v.y, v.hp, v.maxHp, v.moveX, v.moveY, Heroes.byIndex(e.hero).speed,
          monster: false, downed: v.has(PF.downed)));
    }
    if (!heroesOnly) {
      for (final m in session.monsters) {
        out.add(_Target(m.id + monsterTag, m.x, m.y, m.hp, m.maxHp, 0, 0, 0, monster: true));
      }
    }
    return out;
  }

  _Target? _byId(int id) {
    if (id < 0) return null;
    for (final t in _enemies()) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Drops the lock when the target dies, leaves vision for 1.5 s or runs far.
  void _updateLock() {
    if (lockedId < 0) return;
    final t = _byId(lockedId);
    if (t == null || dist(session.selfX, session.selfY, t.x, t.y) > 1400) {
      _lockLost += GameConfig.dt;
      if (_lockLost > 1.5 || t != null) lockedId = -1;
    } else {
      _lockLost = 0;
    }
  }

  /// World position of a target id (renderer markers), null if gone.
  (double, double, double)? targetPos(int id) {
    final t = _byId(id);
    if (t == null) return null;
    double r = 30;
    if (t.monster) {
      for (final m in session.monsters) {
        if (m.id + monsterTag == id) r = Monsters.byIndex(m.type).radius;
      }
    }
    return (t.x, t.y, r);
  }

  /// Aim vector currently shown by the indicator for the held button.
  (double, double)? get indicatorAim {
    final i = input;
    if (i.heldSlot < 0) return null;
    return i.dragging ? _manualAim(i.heldSlot, i.dragX, i.dragY) : _autoAim(i.heldSlot);
  }

  /// Interaction available nearby (0 none, 1 chest, 2 echo stone).
  int get interaction {
    final s = session.display;
    if (s == null || !session.alive) return 0;
    final x = session.selfX, y = session.selfY;
    for (final ch in session.map.chests) {
      if (ch.id < s.chestOpened.length && s.chestOpened[ch.id]) continue;
      if (dist(x, y, ch.x, ch.y) < GameConfig.chestRange) return 1;
    }
    final stones = session.map.runestones;
    for (var k = 0; k < stones.length; k++) {
      final cd = k < s.runestones.length ? s.runestones[k] : 0;
      if (cd > 0) continue;
      if (session.map.obstacle(stones[k]).distTo(x, y) <= GameConfig.chestRange - 20) {
        return 2;
      }
    }
    return 0;
  }

  // ------------------------------------------------------------- HUD state

  String nameOf(int id) => session.entry(id)?.name ?? '?';

  void _onEvent(GameEvent e) {
    switch (e.type) {
      case EventType.eliminated:
        final victim = nameOf(e.a);
        final text = e.b >= 0 && e.b != e.a
            ? '${nameOf(e.b)}  ⚔  $victim'
            : '$victim a été éliminé';
        final mine = e.b == myId;
        final dead = e.a == myId;
        _push(e.value >= 1 ? '$text  (1 vie restante)' : text, dead ? 0xFFFF5A5A : (mine ? 0xFFFFD45C : 0xFFFFFFFF));
      case EventType.respawned:
        if (e.a == myId) {
          _showBanner('De retour dans la bataille !', 2);
        } else if (session.entry(e.a)?.team == myTeam) {
          _push('${nameOf(e.a)} est de retour', 0xFF7CFF9B);
        }
      case EventType.lastStand:
        if (e.a == myId) {
          _showBanner('Plus de réapparition : vie convertie en Dernier souffle', 3.5);
          _push('Dernier souffle : +8 % PV, +6 % dégâts', 0xFFFFC94D);
        }
      case EventType.downed:
        if (session.entry(e.a)?.team == myTeam) {
          _push('${nameOf(e.a)} est à terre !', 0xFFFF9F43);
        }
      case EventType.revived:
        if (session.entry(e.a)?.team == myTeam) {
          _push('${nameOf(e.a)} est relevé', 0xFF7CFF9B);
        }
      case EventType.pickup:
        if (e.a == myId && e.extra >= 0 && e.extra < Items.all.length) {
          final it = Items.byIndex(e.extra);
          final lvl = it.isAugment ? ' ${const ['', 'I', 'II', 'III'][e.value.round().clamp(0, 3)]}' : '';
          _push('+ ${it.name}$lvl', it.isAugment ? 0xFFFFC94D : _rarityColor(it.rarity));
        }
      case EventType.echoPickup:
        if (e.a == myId) {
          _push('Écho de ${Heroes.byIndex(e.extra).name} obtenu !', 0xFF7FE3FF);
        }
      case EventType.zoneShrink:
        _showBanner('La zone se resserre !', 3);
        if (listener != null) Sound.I.play(Sfx.zoneShrink, volume: 0.9);
      case EventType.scan:
        if (e.extra == myTeam) _showBanner('Pierre d\'écho : ennemis révélés', 2.5);
      case EventType.epicSpawn:
        final m = Monsters.epics[e.extra % Monsters.epics.length];
        _showBanner('${m.name} est apparu !', 3.5);
        _push('${m.name} : ${Monsters.epicBuffNames[e.extra % 2]} à prendre', 0xFFFF9F43);
      case EventType.epicKilled:
        final ours = e.value.round() == myTeam;
        final buff = Monsters.epicBuffNames[e.extra % 2];
        _showBanner(ours ? 'Votre équipe obtient $buff !' : 'L\'ennemi a pris $buff', 3.5);
        _push('${nameOf(e.b)} a vaincu ${Monsters.epics[e.extra % 2].name}', ours ? 0xFFFFD45C : 0xFFFF5A5A);
      case EventType.levelUp:
        if (e.a == myId) _push('Niveau ${e.value.round()} !', 0xFFB98CFF);
      case EventType.augOffer:
        if (e.a == myId) _push('Augment disponible : choisis !', 0xFFFFC94D);
      case EventType.augPicked:
        if (e.a == myId && e.extra >= 0 && e.extra < Items.augments.length) {
          final lvl = const ['', 'I', 'II', 'III'][e.value.round().clamp(0, 3)];
          _push('+ ${Items.augments[e.extra].name} $lvl', 0xFFFFC94D);
        }
      default:
        break;
    }
  }

  static int _rarityColor(Rarity r) => switch (r) {
        Rarity.common => 0xFFEFEFEF,
        Rarity.rare => 0xFF5AB4FF,
        Rarity.epic => 0xFFC77DFF,
      };

  void _push(String text, int color) {
    final l = List<FeedItem>.of(feed.value)..add(FeedItem(text, color, time));
    while (l.length > 5) {
      l.removeAt(0);
    }
    feed.value = l;
  }

  void _trimFeed() {
    if (feed.value.isEmpty) return;
    if (time - feed.value.first.time > 6) {
      feed.value = feed.value.where((f) => time - f.time <= 6).toList();
    }
  }

  void _showBanner(String text, double seconds) {
    banner.value = text;
    _bannerTimer = seconds;
  }

  void _updateBanner(double dt) {
    final s = session.latest;
    if (s != null && s.time < 0) {
      final n = (-s.time).ceil();
      if (n != _lastCountdown) {
        _lastCountdown = n;
        _showBanner('$n', 1.1);
        if (n <= 5 && listener != null) Sound.I.play(Sfx.countdown, volume: 0.8);
      }
    } else if (_lastCountdown > 0) {
      _lastCountdown = 0;
      _showBanner('COMBATTEZ !', 1.2);
      if (listener != null) Sound.I.play(Sfx.fightStart);
    }
    if (_bannerTimer > 0) {
      _bannerTimer -= dt;
      if (_bannerTimer <= 0) banner.value = null;
    }
  }

  @override
  void dispose() {
    Sound.I.hasListener = false;
    Sound.I.playMusic('menu');
    connection.release();
    feed.dispose();
    banner.dispose();
    end.dispose();
    disconnected.dispose();
    frame.dispose();
    super.dispose();
  }
}

class _Pulse extends ChangeNotifier {
  void pulse() => notifyListeners();
}

/// Something auto-aim can shoot at (enemy hero or jungle monster).
class _Target {
  final int id;
  final double x, y, hp, maxHp, moveX, moveY, speed;
  final bool monster, downed;
  _Target(this.id, this.x, this.y, this.hp, this.maxHp, this.moveX, this.moveY, this.speed,
      {required this.monster, this.downed = false});
}
