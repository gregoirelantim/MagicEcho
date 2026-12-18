import '../app/settings.dart';
import '../audio/sound.dart';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:game_core/game_core.dart';

import '../net/connection.dart';
import 'input_state.dart';
import 'palette.dart';
import 'pings.dart';
import 'tutorial.dart';

/// Kill feed / notification line.
class FeedItem {
  final String text;
  final int color;
  final double time;

  /// Portraits shown around the text (kills: killer and victim), -1 none.
  final int heroA, heroB;

  /// Ring colours (ARGB) of the portraits.
  final int ringA, ringB;
  const FeedItem(this.text, this.color, this.time,
      {this.heroA = -1, this.heroB = -1, this.ringA = 0xFFFFFFFF, this.ringB = 0xFFFFFFFF});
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

  /// 5v5 basic attack target filter (Wild Rift buttons): 0 all (heroes
  /// first), 1 minions and monsters (lowest health first), 2 structures.
  int attackFilter = 0;

  /// 5v5: the scoreboard is open.
  final ValueNotifier<bool> scoreboard = ValueNotifier(false);

  double time = 0;

  /// When the current unspent skill point appeared (-1: none).
  double _pointSince = -1;
  int _drakeSeen = 0;

  /// Camera centre and half extents in world units (written by the renderer,
  /// read by the minimap frame).
  double camX = 0, camY = 0, camHalfW = 0, camHalfH = 0;

  /// Screen pixels per world unit (written by the renderer).
  double viewZoom = 1;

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
      // ?nearenemies=N: N enemy heroes around the player (picker captures).
      final ne = int.tryParse(Uri.base.queryParameters['nearenemies'] ?? '');
      if (p != null && ne != null) {
        var k = 0;
        for (final o in w.players) {
          if (o.team == p.team || k >= ne) continue;
          final a = -0.9 + k * 0.55;
          final (x, y) = w.map.pushOut(p.x + math.cos(a) * (300 + k * 60), p.y + math.sin(a) * (300 + k * 60), o.radius);
          o
            ..x = x
            ..y = y;
          k++;
        }
      }
      // ?nearwall=1: in front of a long wall (sight shadow captures).
      if (p != null && Uri.base.queryParameters.containsKey('nearwall')) {
        final walls = w.map.obstacles.where((o) => o.style == ObstacleStyle.wall).toList()
          ..sort((a, b) => math.max(b.hw, b.hh).compareTo(math.max(a.hw, a.hh)));
        if (walls.isNotEmpty) {
          final o = walls.first;
          final (x, y) = o.hw >= o.hh
              ? w.map.pushOut(o.x - o.hw * 0.4, o.y + o.hh + 170, p.radius)
              : w.map.pushOut(o.x + o.hw + 170, o.y - o.hh * 0.4, p.radius);
          p
            ..x = x
            ..y = y;
        }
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
    // Captures: ?hold=SLOT holds a button (attack: picker open on the 2nd
    // portrait), ?holdlock=1 locks the nearest enemy, ?drag=DX,DY drags it.
    if (kIsWeb) {
      final q = Uri.base.queryParameters;
      final hold = int.tryParse(q['hold'] ?? '');
      if (hold != null) {
        final h = HeldButton(-99, hold, -10);
        final drag = q['drag']?.split(',');
        if (drag != null && drag.length == 2) {
          h
            ..dragX = double.tryParse(drag[0]) ?? 0
            ..dragY = double.tryParse(drag[1]) ?? 0
            ..dragging = true;
        }
        c.input.held.add(h);
        c._captureHold = h;
      }
      // ?pingdemo=1: ping wheel open and a few pings on the map (captures).
      if (q.containsKey('pingdemo')) {
        final me = c.session.predicted;
        c.input
          ..pingHeld = true
          ..pingHover = 2;
        for (var k = 1; k <= 4; k++) {
          c.pings.add(TeamPing(k, me.x + math.cos(k * 1.4) * (260 + k * 40), me.y + math.sin(k * 1.4) * (200 + k * 30),
              c.myId, 1e9));
        }
        c._pingDemo = true;
      }
      // ?enddemo=1: the elimination screen with a recap (captures).
      if (q.containsKey('enddemo')) {
        final foes = [for (final e in start.roster) if (e.team != c.myTeam) e];
        if (foes.length >= 2) {
          final h0 = Heroes.byIndex(foes[0].hero), h1 = Heroes.byIndex(foes[1].hero);
          c._taken
            ..add(_Taken(0, foes[0].id, h0.spell1.index, 210))
            ..add(_Taken(0, foes[0].id, h0.basic.index, 340))
            ..add(_Taken(0, foes[0].id, h0.ultimate.index, 420))
            ..add(_Taken(0, foes[1].id, h1.basic.index, 160))
            ..add(_Taken(0, -1, -1, 45));
          c.recap = c._buildRecap(foes[0].id);
        }
        final me = Heroes.byIndex(start.roster.firstWhere((e) => e.id == c.myId).hero);
        c.dealtBySpell
          ..[me.basic.index] = 820
          ..[me.spell1.index] = 540
          ..[me.spell2.index] = 310
          ..[me.ultimate.index] = 460
          ..[-2] = 120;
        // same kill count as the HUD counter underneath
        c.end.value = MatchEndMsg(
            placement: 4, kills: c.me.kills, damage: 2250, winnerTeam: -1, teams: 8, won: false);
      }
    }
    return c;
  }

  /// Capture helper: held button whose picker hover follows the portraits.
  HeldButton? _captureHold;

  /// Offline tutorial match: the player and two training dummies.
  factory MatchController.tutorialMatch({required String name, required int hero, int chapter = 1}) {
    final host = LocalHost(
        seed: 4242, mode: GameMode.solo, name: name, hero: hero, botHeroes: const [1, 3]);
    final start = MatchStartMsg.decode(host.matchStart);
    final c = MatchController(LocalConnection(host), start);
    c.tutorial = TutorialDirector(c, chapter: chapter);
    c.connection.hostTick();
    c._drain();
    return c;
  }

  /// Free training ground: idle, unkillable dummies of the chosen heroes in
  /// front of the player, no zone; cooldowns can be turned off.
  factory MatchController.training({required String name, required int hero, required List<int> dummies}) {
    final host = LocalHost(
        seed: 777 + hero, mode: GameMode.solo, name: name, hero: hero, botHeroes: dummies, training: true);
    final start = MatchStartMsg.decode(host.matchStart);
    final c = MatchController(LocalConnection(host), start)..training = true;
    c.session.basesEnabled = false;
    c.placeDummies();
    c.connection.hostTick();
    c._drain();
    return c;
  }

  /// Free training ground (see [MatchController.training]).
  bool training = false;

  /// The end-of-match / elimination screen is on top (the HUD hides the
  /// banners and panels that would show through it).
  bool endOverlay = false;
  bool _noCooldowns = false;

  bool get noCooldowns => _noCooldowns;
  set noCooldowns(bool v) {
    _noCooldowns = v;
    final conn = connection;
    if (conn is LocalConnection) conn.host.noCooldowns = v;
  }

  /// Puts the training dummies in a fan in front of the player.
  void placeDummies() {
    final conn = connection;
    if (conn is! LocalConnection) return;
    final w = conn.host.room.world;
    final me = w.byId(myId);
    if (me == null) return;
    var k = 0;
    for (final o in w.players) {
      if (o.id == myId) continue;
      final a = me.aim + (k - 1.5) * 0.45;
      final d = 300.0 + (k % 2) * 110;
      final (x, y) = w.map.pushOut(me.x + math.cos(a) * d, me.y + math.sin(a) * d, o.radius);
      o
        ..x = x
        ..y = y
        ..hp = o.maxHp;
      k++;
    }
  }

  /// My damage of the last 5 s (training DPS meter).
  final List<(double, double)> _dealtLog = [];
  double get dps {
    var sum = 0.0;
    for (final (t, v) in _dealtLog) {
      if (time - t <= 5) sum += v;
    }
    return sum / 5;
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
    _enemyCache = null;
    _heroCache = null;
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
    _updateRally(dt);
    _updatePhaseNews();
    _updateBanner(dt);
    _updateAnnounce(dt);
    _trimFeed();
    if (_pingDemo) {
      for (var k = 0; k < pings.length; k++) {
        final p = pings[k];
        pings[k] = TeamPing(p.kind, p.x, p.y, p.from, time - 0.6 - k * 0.3);
      }
    }
    pings.removeWhere((p) => time - p.t > Pings.life);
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
      pickerIds.clear();
      return raw;
    }
    final basic = me.spellFor(0);
    final top = i.top;
    final att = i.attack;

    _updateLock();
    if (i.unlock) {
      i.unlock = false;
      lockedId = -1;
    }
    _refreshPicker(att);
    final ch = _captureHold;
    if (ch != null && ch.slot == 0 && ch.pickOpen && pickerIds.length > 1) {
      ch.pickHover = pickerIds[1];
      if (kIsWeb && Uri.base.queryParameters.containsKey('holdlock') && lockedId < 0) lockedId = pickerIds[0];
    }
    // Target picker (Wild Rift): the finger on an enemy portrait aims at
    // that enemy; releasing there locks it, releasing on the cross unlocks.
    final hover = att != null && att.pickOpen ? att.pickHover : -1;
    final sel = hover >= 0 ? _byId(hover) : null;
    selectingId = sel?.id ?? -1;
    if (i.lockRelease) {
      i.lockRelease = false;
      lockedId = i.lockCandidate;
      _lockLost = 0;
    }
    final attackOnTop = att != null && identical(top, att);
    autoTargetId = attackOnTop && !att.dragging && sel == null ? (_target(_reachFor(0) + 30, filter: attackFilter)?.id ?? -1) : -1;

    // The newest held button owns the aim (manual when dragged).
    if (top != null && top.dragging && !top.cancelHover && !(attackOnTop && sel != null)) {
      final (ax, ay) = _manualAim(top.slot, top.dragX, top.dragY);
      raw.aiming = true;
      raw.aimX = ax;
      raw.aimY = ay;
    }

    if (att != null && basic.chargeable) {
      raw.charging = true;
      if (!raw.aiming) {
        final (ax, ay) = sel != null ? _aimAt(0, sel) : _autoAim(0);
        raw.aimX = ax;
        raw.aimY = ay;
        raw.aiming = true;
      }
    }

    // Continuous basic attack while the attack button is the newest held
    // (a spell pressed with a second finger pauses it until released).
    // A melee basic on auto-aim only swings when the target is in reach
    // (no whiffs planting the hero); with nothing around it still swings
    // (props), and a manual drag always swings.
    // Wild Rift: holding attack with the stick at rest walks to the target
    // (acquired a bit beyond reach) and attacks once in range.
    final stickIdle = i.moveX * i.moveX + i.moveY * i.moveY < 0.04;
    // Sliding the button to pick a lock target only picks: no attack, no
    // walk to the target (the stick keeps moving the hero).
    final picking = att != null && att.pickOpen;
    var walking = false;
    if (attackOnTop && !picking && !att.dragging && !basic.chargeable && stickIdle && me.windupSlot != 0) {
      final acq = spellRange(basic) + (basic.kind == SpellKind.melee ? 180 : 100);
      final t = sel ?? _target(acq, filter: attackFilter);
      if (t != null) {
        final dx = t.x - session.selfX, dy = t.y - session.selfY;
        final d = math.sqrt(dx * dx + dy * dy);
        final reach = spellRange(basic) + t.radius + (basic.kind == SpellKind.melee ? 10 : 0);
        if (d > reach && d > 1) {
          raw
            ..moveX = dx / d
            ..moveY = dy / d;
          walking = true;
        }
      }
    }
    // Wild Rift: a basic attack needs something to hit within reach (an
    // enemy, a monster or a map prop): never into the void, so holding the
    // button (e.g. while sliding to lock someone far away) never plants
    // the hero in a wind-up.
    final hit = basic.chargeable ? null : _basicAim(basic, sel);
    if (attackOnTop && !picking && !walking && !basic.chargeable && me.cooldowns[0] <= 0 && hit != null) {
      raw.cast = 0;
      raw.aimX = hit.$1;
      raw.aimY = hit.$2;
    }

    // Tap on attack with the target a bit out of reach: walk to it, then hit
    // (Wild Rift move-attack). Moving the stick or 2.5 s cancels it.
    if (_chaseId >= 0) {
      final t = _byId(_chaseId);
      if (t == null || time > _chaseUntil || !stickIdle || attackOnTop || basic.chargeable) {
        _chaseId = -1;
      } else {
        final a = _basicAim(basic, t);
        if (a == null) {
          final dx = t.x - session.selfX, dy = t.y - session.selfY;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d > 1) {
            raw
              ..moveX = dx / d
              ..moveY = dy / d;
          }
        } else if (me.cooldowns[0] <= 0 && raw.cast < 0) {
          raw.cast = 0;
          raw.aimX = a.$1;
          raw.aimY = a.$2;
          _chaseId = -1;
        }
      }
    }

    // Released buttons.
    for (var k = 0; k < i.casts.length && raw.cast < 0; k++) {
      final c = i.casts[k];
      final recast = me.recastSlot == c.slot && me.recastTimer > 0;
      if (!recast && me.cooldownLeft(c.slot) > 0 && c.slot != 0) {
        c.ttl--;
        continue;
      }
      if (c.slot == 0 && !basic.chargeable) {
        // Quick tap: hit what is in reach, else walk to the target.
        final a = _basicAim(basic, null);
        if (a == null) {
          final t = _target(spellRange(basic) + (basic.kind == SpellKind.melee ? 180 : 100), filter: attackFilter);
          if (t != null) {
            _chaseId = t.id;
            _chaseUntil = time + 2.5;
          }
          c.ttl = 0;
          continue;
        }
        if (me.cooldowns[0] > 0) {
          c.ttl--;
          continue;
        }
        raw.cast = 0;
        raw.aimX = a.$1;
        raw.aimY = a.$2;
        c.ttl = 0;
        continue;
      }
      final (ax, ay) = c.manual ? _manualAim(c.slot, c.dx, c.dy) : _autoAim(c.slot);
      raw.cast = c.slot;
      raw.aimX = ax;
      raw.aimY = ay;
      c.ttl = 0;
    }
    i.casts.removeWhere((c) => c.ttl <= 0);

    // Basic wind-up: keep the attack order until the hit commits (a tap is
    // enough); starting to move the stick from rest cancels it.
    if (me.windupSlot == 0 && me.windupTimer > 0) {
      final moving = i.moveX * i.moveX + i.moveY * i.moveY > 0.09;
      if (!_wuSeen) {
        _wuSeen = true;
        _wuStickAtStart = moving;
      }
      if (raw.cast < 0 && (!moving || _wuStickAtStart)) {
        raw
          ..cast = 0
          ..aimX = me.windupAimX
          ..aimY = me.windupAimY;
      }
    } else {
      _wuSeen = false;
    }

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
    // New drake bonus on me (kept until the end of the match).
    final dk = me.drakeTier;
    if (dk & ~_drakeSeen != 0) {
      for (var k = 0; k < 3; k++) {
        if (dk & ~_drakeSeen & (1 << k) == 0) continue;
        _showBanner('Bonus obtenu : ${Monsters.drakeBuffNames[k]} !', 3.5);
        _push('${Monsters.drakeBuffNames[k]} : ${Monsters.drakeBuffDescriptions[k]}', 0xFFC9A0FF);
      }
    }
    _drakeSeen = dk;
    if (me.skillPoints <= 0) {
      _pointSince = -1;
    } else if (_pointSince < 0) {
      _pointSince = time;
    }
    if (i.upgrade >= 0) {
      raw.upgrade = i.upgrade;
      i.upgrade = -1;
    } else if (Settings.autoUpgrade && tutorial == null && _pointSince >= 0 && time - _pointSince > 6) {
      // the player gets 6 s to pick the spell before the auto spend
      raw.upgrade = autoUpgradeSlot(me);
    }
    if (i.pick >= 0) {
      raw.pick = i.pick;
      i.pick = -1;
    }
    if (i.buy != 0) {
      raw.buy = i.buy;
      i.buy = 0;
    }
    if (i.recall) {
      i.recall = false;
      raw.recall = true;
    }
    if (i.itemActive) {
      // Blink toward the joystick, else where the hero faces.
      i.itemActive = false;
      final ml = math.sqrt(i.moveX * i.moveX + i.moveY * i.moveY);
      final dx = ml > 0.2 ? i.moveX / ml : math.cos(me.aim);
      final dy = ml > 0.2 ? i.moveY / ml : math.sin(me.aim);
      raw
        ..use = PlayerInput.itemActive
        ..aimX = (dx * ShopItems.blinkRange).roundToDouble()
        ..aimY = (dy * ShopItems.blinkRange).roundToDouble();
    }
    if (i.ping > 0) {
      if (time - _pingSent >= 0.8) {
        raw
          ..ping = i.ping
          ..pingX = i.pingX.roundToDouble()
          ..pingY = i.pingY.roundToDouble();
        _pingSent = time;
      }
      i.ping = 0;
    }
    if (_voteOut != 0) {
      raw.ping = _voteOut;
      _voteOut = 0;
    }
    return raw;
  }

  /// 5v5 surrender ballot to send (5 yes / start a vote, 6 no).
  int _voteOut = 0;
  void vote(bool yes) => _voteOut = yes ? 5 : 6;

  /// Can my team start a surrender vote now?
  bool get canStartVote {
    final me = session.predicted;
    return mode == GameMode.moba &&
        !training &&
        (session.latest?.time ?? 0) >= MobaConfig.surrenderFrom &&
        me.voteTimer <= 0 &&
        me.voteCd <= 0;
  }

  double _pingSent = -10;
  bool _pingDemo = false;

  /// Team pings on screen (newest last).
  final List<TeamPing> pings = [];

  /// Where a ping of [kind] from the wheel points: an enemy for "attack" /
  /// "spotted" when one is visible, else in front of me (or on me).
  (double, double) pingSpot(int kind) {
    final me = session.predicted;
    if (kind == 2 || kind == 4) {
      final t = _target(1400, heroesOnly: true);
      if (t != null) return (t.x, t.y);
      return (session.selfX + math.cos(me.aim) * 260, session.selfY + math.sin(me.aim) * 260);
    }
    return (session.selfX, session.selfY);
  }

  /// Was this lastStand event the Second souffle relic (left at 1 HP)
  /// rather than the spare life conversion?
  static bool secondWind(Player me) =>
      (me.augLevels[Items.relicSecondWind.aug] > 0 || me.items.secondWind) && me.hp < me.maxHp * 0.2;

  /// Skill point spending order of "Améliorer automatiquement": the
  /// ultimate first, then spell 1, spell 2, spell 3 (-1: nothing to buy).
  static int autoUpgradeSlot(Player me) {
    if (me.skillPoints <= 0) return -1;
    for (final s in const [3, 1, 2, 5]) {
      if (me.canRankUp(s)) return s;
    }
    return -1;
  }

  /// Enemy heroes shown on the attack button's target picker (ids, stable
  /// order while the button is held).
  final List<int> pickerIds = [];

  /// Max enemy portraits on the picker.
  static const int pickerMax = 6;

  void _refreshPicker(HeldButton? att) {
    if (att == null) {
      pickerIds.clear();
      return;
    }
    if (!att.pickOpen) {
      // Held still briefly: the picker opens (a quick drag aims instead).
      if (att.dragging || time - att.t0 < 0.18) {
        pickerIds.clear();
        return;
      }
      att.pickOpen = true;
    }
    if (pickerIds.length >= pickerMax) return;
    final mx = session.selfX, my = session.selfY;
    final range = lockRange;
    final fresh = [
      for (final t in _enemies())
        if (!pickerIds.contains(t.id) && dist(mx, my, t.x, t.y) <= (t.monster ? monsterLockRange : range)) t
    ]..sort((a, b) => dist2(mx, my, a.x, a.y).compareTo(dist2(mx, my, b.x, b.y)));
    final add = fresh.take(pickerMax - pickerIds.length).toList()
      // left to right on screen (mirrored for left-handed controls)
      ..sort((a, b) => Settings.leftHanded ? b.x.compareTo(a.x) : a.x.compareTo(b.x));
    for (final t in add) {
      pickerIds.add(t.id);
    }
  }

  /// Lock-on range of the attack-button slide (heroes; monsters closer).
  double get lockRange => math.max(900.0, _reachFor(0) * 1.6);
  static const double monsterLockRange = 650;

  /// Wild Rift lock-on: the enemy (hero or monster) in the direction the attack button
  /// is slid ([dx], [dy] screen = world axes), -1 if none within ~55°.
  int lockCandidateToward(double dx, double dy) {
    final l = math.sqrt(dx * dx + dy * dy);
    if (l < 1e-3) return -1;
    final a = math.atan2(dy, dx);
    final mx = session.selfX, my = session.selfY;
    final range = lockRange;
    var best = -1;
    var bestScore = double.infinity;
    for (final t in _enemies()) {
      final d = dist(mx, my, t.x, t.y);
      if (d > (t.monster ? monsterLockRange : range)) continue;
      final diff = d < 1 ? 0.0 : wrapAngle(math.atan2(t.y - my, t.x - mx) - a).abs();
      if (diff > 0.96) continue;
      final score = diff + d / range * 0.35;
      if (score < bestScore) {
        bestScore = score;
        best = t.id;
      }
    }
    return best;
  }

  /// Display name of a target id (hero name, or monster kind), null if gone.
  String? targetName(int id) {
    if (id < 0) return null;
    if (id >= monsterTag) {
      for (final m in session.monsters) {
        if (m.id + monsterTag == id) return Monsters.byIndex(m.type).name;
      }
      return null;
    }
    return session.entry(id)?.name;
  }

  /// Is [id] (picker entry) still a visible, living enemy?
  bool targetVisible(int id) => _byId(id) != null;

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
  /// the enemy hero in reach picked by the player's priority (nearest, sticky
  /// on the current target, by default), else a jungle monster, else ahead.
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
    final t = _target(_aimReach(slot));
    if (t != null) return _aimAt(slot, t);
    final d = s.targetsPoint ? spellRange(s) : 200.0;
    return (math.cos(me.aim) * d, math.sin(me.aim) * d);
  }

  /// Move-attack after a tap: target id and give-up time.
  int _chaseId = -1;
  double _chaseUntil = 0;

  /// Wild Rift: aim of a basic attack right now: the picked (or locked, or
  /// auto) target when within reach, else another enemy or monster within
  /// reach, else a map prop within reach; null when there is nothing to hit
  /// (no attack into the void). A picked target out of reach gives null.
  (double, double)? _basicAim(SpellDef basic, _Target? sel) {
    final mx = session.selfX, my = session.selfY;
    final range = spellRange(basic);
    // Within the server's start reach (range + target radius + 40), with a
    // margin for latency.
    final pad = basic.kind == SpellKind.melee ? 25.0 : 15.0;
    bool inReach(_Target t) => dist(mx, my, t.x, t.y) <= range + t.radius + pad;
    if (sel != null) return inReach(sel) ? _aimAt(0, sel) : null;
    _Target? foe;
    final best = _target(_reachFor(0) + 30, filter: attackFilter);
    if (best != null && inReach(best)) {
      foe = best;
    } else {
      final near = _target(range + pad + 30, filter: attackFilter);
      if (near != null && inReach(near)) foe = near;
    }
    // Heroes first; between a monster and a map prop, the closer one.
    if (foe != null && !foe.monster) return _aimAt(0, foe);
    // Map props (blast bulbs, fruits, crystals...) are struck by attacks.
    final snap = session.display;
    double? bx, by;
    var bd = foe == null ? double.infinity : dist(mx, my, foe.x, foe.y);
    for (final pr in session.map.props) {
      if (pr.type == PropType.windRune.index) continue;
      if (snap != null && pr.id < snap.propGrow.length && snap.propGrow[pr.id] < 1) continue;
      final d = dist(mx, my, pr.x, pr.y);
      if (d > range + Props.radius[pr.type] + pad || d >= bd) continue;
      bd = d;
      bx = pr.x;
      by = pr.y;
    }
    if (bx == null || by == null) return foe == null ? null : _aimAt(0, foe);
    return (bx - mx, by - my);
  }

  /// Tap-cast auto-target reach: abilities also turn toward an enemy a bit
  /// beyond their range (Wild Rift quick cast); the basic keeps its reach.
  double _aimReach(int slot) => slot == 0 ? _reachFor(0) + 30 : _reachFor(slot) * 1.2 + 60;

  /// How far auto-aim looks for [slot].
  double _reachFor(int slot) {
    final s = spellFor(slot);
    var reach = spellRange(s);
    if (s.kind == SpellKind.melee) reach = math.max(reach + 120, 220);
    if (s.targetsPoint) reach += s.radius * 0.5;
    if (s.aim == AimShape.self) reach = 600;
    return reach;
  }

  bool _wuSeen = false, _wuStickAtStart = false;

  /// Aim vector at [t], leading moving heroes for projectiles (not basics:
  /// they lock on and follow their target).
  (double, double) _aimAt(int slot, _Target t) {
    final s = spellFor(slot);
    var dx = t.x - session.selfX, dy = t.y - session.selfY;
    if (t.speed > 0 && slot != 0) {
      // Projectiles: lead by travel time; delayed ground spells: by delay.
      final d = math.sqrt(dx * dx + dy * dy);
      final lead = s.speed > 0
          ? d / s.speed * 0.75
          : (s.targetsPoint && s.delay > 0 ? s.delay * 0.6 : 0.0);
      dx += t.moveX * t.speed * lead;
      dy += t.moveY * t.speed * lead;
      if (s.targetsPoint) {
        // Keep the point inside cast range.
        final l = math.sqrt(dx * dx + dy * dy), r = spellRange(s);
        if (l > r && l > 0) {
          dx *= r / l;
          dy *= r / l;
        }
      }
    }
    return (dx, dy);
  }

  /// Best target within [reach] (see [_autoAim]).
  _Target? _target(double reach, {bool heroesOnly = false, int filter = 0}) {
    final mx = session.selfX, my = session.selfY;
    final locked = filter == 0 ? _byId(lockedId) : null;
    if (locked != null && dist(mx, my, locked.x, locked.y) <= reach * 1.25) return locked;
    _Target? best;
    var bestScore = double.infinity;
    for (final t in _enemies(heroesOnly: heroesOnly)) {
      if (filter == 1 && (!t.monster || t.structure)) continue;
      if (filter == 2 && !t.structure) continue;
      final d = dist(mx, my, t.x, t.y);
      if (d > reach + (t.structure ? t.radius : 0)) continue;
      if (filter == 1) {
        // Last hits: the weakest minion in reach.
        final score = t.hp + (_lineBlocked(mx, my, t.x, t.y, t.radius) ? 1e5 : 0);
        if (score < bestScore) {
          bestScore = score;
          best = t;
        }
        continue;
      }
      // Heroes first, then downed heroes, then monsters, then structures;
      // within a tier, one in clear line of fire before one behind a wall.
      final tier = t.structure ? 3e6 : (t.monster ? 2e6 : (t.downed ? 1e6 : 0.0));
      final score = tier +
          (_lineBlocked(mx, my, t.x, t.y, t.radius) ? 600 : 0) +
          switch (Settings.targetPriority) {
            1 => t.hp / math.max(1, t.maxHp) * 1000,
            2 => d,
            // Auto: nearest, sticking to whoever I am hitting, finishing
            // low enemies.
            _ => d * (t.id == _lastHitId && time - _lastHitAt < 3 ? 0.5 : 1) -
                (t.hp < t.maxHp * 0.25 ? 150 : 0),
          };
      if (score < bestScore) {
        bestScore = score;
        best = t;
      }
    }
    return best;
  }

  /// Obstacle between the player and a target (stops at its edge).
  bool _lineBlocked(double x1, double y1, double x2, double y2, double r) {
    final d = dist(x1, y1, x2, y2) - r - 20;
    if (d <= 0) return false;
    final n = (d / 24).ceil();
    final ux = (x2 - x1) / (d + r + 20), uy = (y2 - y1) / (d + r + 20);
    for (var i = 1; i <= n; i++) {
      final k = d * i / n;
      if (session.collider.blocked(x1 + ux * k, y1 + uy * k, 4)) return true;
    }
    return false;
  }

  // Enemy list, rebuilt once per sampled frame (views change on sample).
  List<_Target>? _enemyCache;
  List<_Target>? _heroCache;

  List<_Target> _enemies({bool heroesOnly = false}) {
    if (heroesOnly) {
      final h = _heroCache;
      if (h != null) return h;
    } else {
      final a = _enemyCache;
      if (a != null) return a;
    }
    final heroes = <_Target>[];
    for (final v in session.views) {
      if (!v.has(PF.alive)) continue;
      final e = session.entry(v.id);
      if (e == null || e.team == myTeam) continue;
      final h = Heroes.byIndex(e.hero);
      heroes.add(_Target(v.id, v.x, v.y, v.hp, v.maxHp, v.moveX, v.moveY, h.speed,
          monster: false, downed: v.has(PF.downed), radius: h.radius));
    }
    final all = [
      ...heroes,
      for (final m in session.monsters)
        if (m.team != myTeam)
          _Target(m.id + monsterTag, m.x, m.y, m.hp, m.maxHp, 0, 0, 0,
              monster: true, radius: m.def.radius, structure: m.def.isStructure),
    ];
    _heroCache = heroes;
    _enemyCache = all;
    return heroesOnly ? heroes : all;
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
    final top = input.top;
    if (top == null) return null;
    if (top.slot == 0 && selectingId >= 0) {
      final t = _byId(selectingId);
      if (t != null) return _aimAt(0, t);
    }
    return top.dragging ? _manualAim(top.slot, top.dragX, top.dragY) : _autoAim(top.slot);
  }

  /// Auto-aim of the held button: the target and where the shot is led to
  /// (x, y, leadX, leadY), null when aiming manually or at nothing.
  (double, double, double, double)? get indicatorLead {
    final top = input.top;
    if (top == null || top.dragging) return null;
    final s = spellFor(top.slot);
    if (s.kind == SpellKind.heal || s.kind == SpellKind.dash || s.aim == AimShape.self) return null;
    final t = top.slot == 0 && selectingId >= 0
        ? _byId(selectingId)
        : _target(_aimReach(top.slot), filter: top.slot == 0 ? attackFilter : 0);
    if (t == null) return null;
    final (ax, ay) = _aimAt(top.slot, t);
    return (t.x, t.y, session.selfX + ax, session.selfY + ay);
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

  // ------------------------------------------------------------- stats

  // ------------------------------------------------------- echo rally
  /// Client estimate of the echo rally (the server does not send it): the
  /// echo I stand on (-1 none), its progress 0..1, and whether it is a deny
  /// (I hold an echo and stand on a foe's: it breaks in 1 s).
  int rallyEcho = -1;
  double rallyProgress = 0;
  bool rallyDeny = false;
  double _rallyHp = -1;

  /// Players eliminated this match, and those already rallied once (their
  /// echo cannot bring them back again).
  final Set<int> _fallenIds = {};
  final Set<int> ralliedIds = {};

  /// Kill streak (player kills without dying) per player id, from the global
  /// elimination events: a streak of 2+ carries a bounty.
  final Map<int, int> streaks = {};

  /// Wild Rift style centre announcement (first blood, multi-kills, streaks).
  final ValueNotifier<KillAnnounce?> announce = ValueNotifier(null);
  double _announceTimer = 0;
  double _lastMyKill = -99;
  int _multi = 0;

  void _announce(KillAnnounce a) {
    // A bigger announcement is never replaced by a smaller one mid-display.
    final cur = announce.value;
    if (cur != null && _announceTimer > 0.6 && cur.rank > a.rank) return;
    announce.value = a;
    _announceTimer = a.rank >= 2 ? 2.6 : 2.0;
  }

  /// 5v5 "ACE": the last standing hero of a team falls (the others are
  /// waiting to respawn on the scoreboard).
  double _aceAt = -99;
  void _aceCheck(GameEvent e) {
    final team = session.entry(e.a)?.team;
    final scores = session.latest?.scores;
    if (team == null || scores == null || time - _aceAt < 10) return;
    var mates = 0;
    for (final s in scores) {
      if (s.id == e.a || session.entry(s.id)?.team != team) continue;
      mates++;
      if (s.respawn <= 0) return;
    }
    if (mates == 0) return;
    _aceAt = time;
    final ours = team != myTeam;
    _announce(KillAnnounce('ACE !', ours ? 'Toute l\'équipe ennemie est tombée' : 'Toute votre équipe est tombée',
        ours ? 0xFFFFD45C : 0xFFFF7A7A, -1, -1, rank: 8, objective: true));
  }

  void _killAnnouncements(GameEvent e) {
    final victimStreak = e.x2.round();
    final firstBlood = e.y2 >= 1000;
    final byPlayer = e.b >= 0 && e.b != e.a && session.entry(e.b)?.team != session.entry(e.a)?.team;
    streaks[e.a] = 0;
    if (!byPlayer) return;
    // Older servers send no streak: count it here.
    final ks = e.y2 > 0 ? (e.y2 % 1000).round() : (streaks[e.b] ?? 0) + 1;
    streaks[e.b] = ks;
    final killer = nameOf(e.b), victim = nameOf(e.a);
    final kh = session.entry(e.b)?.hero ?? -1, vh = session.entry(e.a)?.hero ?? e.extra;
    final bs = math.min(victimStreak, GameConfig.killFormStreak.length - 1);
    final bounty = victimStreak >= 2
        ? 'Prime : or et XP x${GameConfig.killFormStreak[bs].toStringAsFixed(1).replaceAll('.', ',')}'
        : null;
    if (e.b == myId) {
      final now = time;
      _multi = now - _lastMyKill <= 10 ? _multi + 1 : 1;
      _lastMyKill = now;
      const names = ['ÉLIMINATION !', 'DOUBLE ÉLIMINATION !', 'TRIPLE ÉLIMINATION !', 'QUADRUPLE ÉLIMINATION !', 'MASSACRE !'];
      final t = firstBlood && _multi == 1 ? 'PREMIER SANG !' : names[math.min(_multi, 5) - 1];
      final parts = <String>[
        'Tu as éliminé $victim',
        if (firstBlood) '+${GameConfig.firstBloodXp.round()} XP, +${GameConfig.firstBloodGold.round()} or',
        if (bounty != null) 'Fin de série · $bounty',
        if (ks == 3) 'Tu es en série !',
        if (ks == 5) 'Tu es INARRÊTABLE !',
        if (ks >= 7 && ks.isOdd) 'Tu es LÉGENDAIRE !',
      ];
      _announce(KillAnnounce(t, parts.join('  ·  '), 0xFFFFD45C, kh, vh, rank: 2 + math.min(_multi, 5)));
      if (firstBlood || _multi >= 2 || bounty != null) {
        if (listener != null) Sound.I.play(Sfx.ultAlly, volume: 0.9, minGapMs: 300);
      }
      return;
    }
    final ally = session.entry(e.b)?.team == myTeam;
    if (firstBlood) {
      _announce(KillAnnounce('PREMIER SANG', '$killer a éliminé $victim', ally ? 0xFF7CFF9B : 0xFFFF7A7A, kh, vh, rank: 2));
    } else if (victimStreak >= 2) {
      _announce(KillAnnounce('FIN DE SÉRIE', '$killer a stoppé la série de $victim ($victimStreak)', 0xFFFFC94D, kh, vh,
          rank: 2));
    } else if (ks == 3 || ks == 5 || (ks >= 7 && ks.isOdd)) {
      final t = ks == 3 ? 'EN SÉRIE' : (ks == 5 ? 'INARRÊTABLE' : 'LÉGENDAIRE');
      _announce(KillAnnounce(t, '$killer a $ks éliminations d\'affilée · prime sur sa tête', ally ? 0xFF7CFF9B : 0xFFFF7A7A,
          kh, vh, rank: 2));
    } else if (ally) {
      _announce(KillAnnounce('ALLIÉ', '$killer a éliminé $victim', 0xFF7CFF9B, kh, vh, rank: 0));
    }
  }

  void _updateRally(double dt) {
    final snap = session.latest;
    final me = session.predicted;
    LootView? on;
    var deny = false;
    if (snap != null && session.alive && !me.downed) {
      const r2 = GameConfig.pickupRadius * GameConfig.pickupRadius;
      final teams = session.start.mode.teamSize > 1;
      for (final l in snap.loot) {
        if (l.kind != LootDrop.echo || l.owner < 0 || l.owner == myId) continue;
        if (dist2(l.x, l.y, session.selfX, session.selfY) > r2) continue;
        final e = session.entry(l.owner);
        if (e == null) continue;
        if (e.team == myTeam) {
          if (ralliedIds.contains(l.owner)) continue;
          on = l;
          deny = false;
          break;
        }
        if (teams && me.echoSpell >= 0) {
          on = l;
          deny = true;
        }
      }
    }
    if (on == null) {
      rallyEcho = -1;
      rallyProgress = 0;
      _rallyHp = -1;
      return;
    }
    final hp = me.hp + me.shield;
    if (on.id != rallyEcho || deny != rallyDeny) {
      rallyEcho = on.id;
      rallyDeny = deny;
      rallyProgress = 0;
      _rallyHp = hp;
    }
    if (hp < _rallyHp - 0.5) rallyProgress = 0; // a hit resets it
    _rallyHp = hp;
    rallyProgress =
        math.min(1, rallyProgress + dt / (deny ? GameConfig.rallyDenyTime : GameConfig.rallyTime));
  }

  /// Damage dealt by me to enemy heroes this match, by spell index
  /// (-2 burn, -3 props), and in total.
  final Map<int, double> dealtBySpell = {};
  double dealtTotal = 0;

  /// Damage taken during the last [recapWindow] seconds (death recap).
  static const double recapWindow = 15;
  final List<_Taken> _taken = [];

  /// Who took me down and how (set when I am downed or eliminated).
  DeathRecap? recap;

  /// Last enemy I damaged (auto-target stickiness).
  int _lastHitId = -1;
  double _lastHitAt = -99;

  void _record(GameEvent e) {
    if (e.type != EventType.damage) return;
    if (e.b == myId && e.a != myId && e.value > 0) {
      _lastHitId = e.a;
      _lastHitAt = time;
      dealtBySpell[e.extra] = (dealtBySpell[e.extra] ?? 0) + e.value;
      dealtTotal += e.value;
      if (training) {
        _dealtLog.add((time, e.value));
        while (_dealtLog.isNotEmpty && time - _dealtLog.first.$1 > 5) {
          _dealtLog.removeAt(0);
        }
      }
    }
    if (e.a == myId && e.value > 0) {
      _taken.add(_Taken(time, e.b, e.extra, e.value));
      while (_taken.isNotEmpty && time - _taken.first.t > recapWindow) {
        _taken.removeAt(0);
      }
    }
  }

  DeathRecap _buildRecap(int killer) {
    final by = <String, RecapSource>{};
    var total = 0.0;
    for (final h in _taken) {
      if (time - h.t > recapWindow) continue;
      final key = h.source >= 0 ? 'p${h.source}' : 'e${h.spell}';
      final src = by.putIfAbsent(key, () {
        if (h.source >= 0) {
          final en = session.entry(h.source);
          return RecapSource(h.source, en?.name ?? '?', en?.hero ?? -1);
        }
        return RecapSource(-1, h.spell == -1 ? 'La zone' : 'Créatures et pièges', -1);
      });
      src.total += h.amount;
      src.spells[h.spell] = (src.spells[h.spell] ?? 0) + h.amount;
      total += h.amount;
    }
    final list = by.values.toList()..sort((a, b) => b.total.compareTo(a.total));
    final ke = killer >= 0 && killer != myId ? session.entry(killer) : null;
    return DeathRecap(killer: ke == null ? -1 : killer, killerName: ke?.name ?? '', killerHero: ke?.hero ?? -1,
        sources: list, total: total);
  }

  void _onEvent(GameEvent e) {
    _record(e);
    if (mode == GameMode.moba && _mobaEvent(e)) return;
    switch (e.type) {
      case EventType.damage:
        break;
      case EventType.teamPing:
        final k = e.extra.clamp(1, 4);
        pings.add(TeamPing(k, e.x, e.y, e.a, time));
        if (pings.length > 8) pings.removeAt(0);
        _push('${e.a == myId ? 'Toi' : nameOf(e.a)} : ${Pings.labels[k]}', Pings.colors[k].value,
            heroA: session.entry(e.a)?.hero ?? -1, ringA: _ringOf(e.a));
        if (listener != null) Sound.I.play(Sfx.pings[k - 1], volume: 0.8, minGapMs: 200);
      case EventType.eliminated:
        _killAnnouncements(e);
        if (mode == GameMode.moba) _aceCheck(e);
        _fallenIds.add(e.a);
        if (e.a == myId) recap = _buildRecap(e.b);
        final victim = nameOf(e.a);
        final byPlayer = e.b >= 0 && e.b != e.a;
        final text = byPlayer ? '${nameOf(e.b)}  ⚔  $victim' : '$victim a été éliminé';
        final mine = e.b == myId;
        final dead = e.a == myId;
        _push(e.value >= 1 ? '$text  (1 vie restante)' : text, dead ? 0xFFFF5A5A : (mine ? 0xFFFFD45C : 0xFFFFFFFF),
            heroA: byPlayer ? (session.entry(e.b)?.hero ?? -1) : -1,
            heroB: session.entry(e.a)?.hero ?? e.extra,
            ringA: _ringOf(e.b),
            ringB: _ringOf(e.a));
      case EventType.respawned:
        _fallenIds.remove(e.a);
        if (e.a == myId) {
          _taken.clear();
          _showBanner('De retour dans la bataille !', 2);
        } else if (session.entry(e.a)?.team == myTeam) {
          _push('${nameOf(e.a)} est de retour', 0xFF7CFF9B);
        }
      case EventType.lastStand:
        if (e.a == myId) {
          if (e.value >= 1 || secondWind(session.predicted)) {
            _showBanner('SECOND SOUFFLE !', 2.2);
            _push('Second souffle : un coup mortel évité', 0xFF7FE3FF);
          } else {
            _showBanner(session.map.bases.isNotEmpty
                ? 'Bases éteintes, plus de réapparition : chaque mort est définitive'
                : 'Plus de réapparition : chaque mort est définitive', 3.5);
            _push('Dernière vie : la survie compte maintenant', 0xFFFFC94D);
          }
        }
      case EventType.downed:
        if (e.a == myId) recap = _buildRecap(e.b);
        if (session.entry(e.a)?.team == myTeam) {
          _push('${nameOf(e.a)} est à terre !', 0xFFFF9F43);
        }
      case EventType.revived:
        // back from an echo (eliminated, not just downed): once per match
        if (_fallenIds.remove(e.a)) ralliedIds.add(e.a);
        if (session.entry(e.a)?.team == myTeam) {
          // an ally stood 2 s on the fallen teammate's echo
          final by = e.b >= 0 && e.b != e.a ? nameOf(e.b) : null;
          _push(by != null ? '$by a rallié ${nameOf(e.a)}' : '${nameOf(e.a)} est relevé', 0xFF7CFF9B);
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
        if (training) break; // training ground: no zone messages
        _showBanner('La zone se resserre !', 3);
        if (listener != null) Sound.I.play(Sfx.zoneShrink, volume: 0.9);
      case EventType.scan:
        if (e.extra == myTeam) _showBanner('Pierre d\'écho : ennemis révélés', 2.5);
      case EventType.epicSpawn:
        if (e.extra % 2 == 1) {
          final tier = e.value.round();
          final name = Monsters.drakeName(tier);
          _showBanner(e.y2 >= 1 ? 'Le drake évolue : $name !' : '$name est apparu au centre !', 3.5);
          _push('$name : ${Monsters.drakeBuff(tier)} pour ceux qui le combattent et survivent '
              '(${Monsters.drakeBuffDescriptions[(tier - 1).clamp(0, 2)]})',
              0xFFC9A0FF);
          break;
        }
        final m = Monsters.epics[e.extra % Monsters.epics.length];
        _showBanner('${m.name} est apparu !', 3.5);
        _push('${m.name} : ${Monsters.epicBuffNames[e.extra % 2]} à prendre', 0xFFFF9F43);
      case EventType.epicKilled:
        final ours = e.value.round() == myTeam;
        final drake = e.extra % 2 == 1;
        final buff = drake ? Monsters.drakeBuff(e.x2.round()) : Monsters.epicBuffNames[e.extra % 2];
        // Drake: each fighter who survived gets the bonus (banner from update()).
        if (!drake) _showBanner(ours ? 'Votre équipe obtient $buff !' : 'L\'ennemi a pris $buff', 3.5);
        final victim = drake ? Monsters.drakeName(e.x2.round()) : Monsters.epics[e.extra % 2].name;
        _push('${nameOf(e.b)} a vaincu $victim', ours ? 0xFFFFD45C : 0xFFFF5A5A);
      case EventType.drakeSoon:
        if (training || tutorial != null) break;
        final tier = e.value.round();
        final alive = session.latest?.monsters.any((m) => m.type == Monsters.wyrm.index) ?? false;
        _showBanner(alive ? 'Le drake évolue dans 30 s' : '${Monsters.drakeName(tier)} dans 30 s au centre', 3);
        _push('Drake dans 30 s : ${Monsters.drakeBuff(tier)} à prendre', 0xFFC9A0FF);
      case EventType.basesDown:
        _push('Les bases s\'éteignent : plus de fontaine ni de retour', 0xFFFFC94D);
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

  /// Team colour (ARGB) of player [id] for feed portraits.
  int _ringOf(int id) {
    if (id == myId) return TeamColors.self.value;
    final e = session.entry(id);
    if (e == null) return 0xFFFFFFFF;
    return e.team == myTeam ? TeamColors.ally.value : TeamColors.enemy.value;
  }

  void _push(String text, int color, {int heroA = -1, int heroB = -1, int ringA = 0xFFFFFFFF, int ringB = 0xFFFFFFFF}) {
    final l = List<FeedItem>.of(feed.value)
      ..add(FeedItem(text, color, time, heroA: heroA, heroB: heroB, ringA: ringA, ringB: ringB));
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

  void _updateAnnounce(double dt) {
    if (_announceTimer <= 0) return;
    _announceTimer -= dt;
    if (_announceTimer <= 0) announce.value = null;
  }

  int _seenPhase = 0;
  List<double> _epicSeen = const [];

  /// Teams that took each elemental drake (5v5 soul: the first three).
  final List<int> _drakeTeams = [];
  MonsterDef? _firstDrake;

  static String _drakeBonus(MonsterDef d) => switch (Monsters.drakeElements.indexOf(d)) {
        0 => '+4 % de dégâts',
        1 => '+3 % de réduction des dégâts',
        2 => 'régénère les PV manquants',
        _ => '',
      };

  /// 5v5 objectives: structures, drakes, ram and colossus (Wild Rift style
  /// centre announcements). True when handled.
  bool _mobaEvent(GameEvent e) {
    switch (e.type) {
      case EventType.surrenderVote:
        final ours = e.extra == myTeam;
        if (e.value == 0) {
          _showBanner('${e.a == myId ? 'Tu proposes' : '${nameOf(e.a)} propose'} d\'abandonner', 3);
          _push('Vote d\'abandon lancé par ${e.a == myId ? 'toi' : nameOf(e.a)}', 0xFFFFC94D);
        } else if (e.value < 0) {
          _push('Vote d\'abandon rejeté', 0xFFFFC94D);
        } else {
          _showBanner(ours ? 'Votre équipe abandonne' : 'L\'équipe ennemie abandonne', 3);
        }
        return true;
      case EventType.structureDown:
        if (e.value == -1) {
          if (e.extra == myTeam) _push('Une tourelle de base est reconstruite', 0xFF7CFF9B);
          return true;
        }
        if (e.value < 0) return true; // plates: floating text only
        final kind = TowerKind.values[e.value.round().clamp(0, TowerKind.values.length - 1)];
        if (kind == TowerKind.nexus) return true; // the end screen says it
        final ours = e.extra == myTeam;
        final towers = session.start.map.towers;
        final lane = e.a >= 0 && e.a < towers.length ? towers[e.a].lane : -1;
        final where = const ['en haut', 'au milieu', 'en bas'][lane.clamp(0, 2)];
        final what = kind == TowerKind.inhibitor ? 'INHIBITEUR' : 'TOURELLE';
        final title = ours ? '$what PERDU${kind == TowerKind.inhibitor ? '' : 'E'}' : '$what DÉTRUIT${kind == TowerKind.inhibitor ? '' : 'E'}';
        final by = e.b >= 0 ? nameOf(e.b) : 'Les sbires';
        final sub = lane < 0 ? '$by · base' : '$by · $where';
        _announce(KillAnnounce(title, sub, ours ? 0xFFFF7A7A : 0xFF7CFF9B, e.b >= 0 ? (session.entry(e.b)?.hero ?? -1) : -1, -1,
            rank: 1, objective: true));
        _push(ours ? '$by a détruit une de vos tourelles' : '$by a détruit une tourelle ennemie',
            ours ? 0xFFFF5A5A : 0xFF7CFF9B,
            heroA: e.b >= 0 ? (session.entry(e.b)?.hero ?? -1) : -1, ringA: _ringOf(e.b));
        return true;
      case EventType.drakeSoon:
        if (training || tutorial != null) return true;
        _showBanner('Un drake apparaît dans 30 s', 3);
        return true;
      case EventType.epicSpawn:
        final d = Monsters.byIndex(e.value.round());
        _showBanner(d == Monsters.elderDrake ? 'Le ${d.name} est apparu !' : '${d.name} est apparu !', 3.5);
        if (Monsters.drakeElements.contains(d)) _push('${d.name} : ${_drakeBonus(d)} pour l\'équipe', 0xFFC9A0FF);
        return true;
      case EventType.epicKilled:
        final d = Monsters.byIndex(e.x2.round());
        final team = e.value.round();
        final ours = team == myTeam;
        final col = ours ? 0xFF7CFF9B : 0xFFFF7A7A;
        final hero = session.entry(e.b)?.hero ?? -1;
        String title, sub;
        if (d == Monsters.riftColossus) {
          title = ours ? 'COLOSSE VAINCU' : 'L\'ENNEMI A LE COLOSSE';
          sub = 'Sbires renforcés et rappel accéléré';
        } else if (d == Monsters.ruinRam) {
          title = ours ? 'BÉLIER DES RUINES' : 'BÉLIER ENNEMI';
          sub = ours ? 'Le bélier charge les tourelles ennemies' : 'Le bélier charge vos tourelles';
        } else if (d == Monsters.elderDrake) {
          title = ours ? 'DRAKE ANCESTRAL VAINCU' : 'L\'ENNEMI A LE DRAKE ANCESTRAL';
          sub = 'Brûlure ancestrale sur chaque coup';
        } else {
          _drakeTeams.add(team);
          _firstDrake ??= d;
          final soul = _drakeTeams.length == 3 && _drakeTeams.every((t) => t == team);
          title = soul
              ? (ours ? 'ÂME DU DRAKE !' : 'L\'ENNEMI A L\'ÂME DU DRAKE')
              : (ours ? '${d.name.toUpperCase()} VAINCU' : 'L\'ENNEMI A PRIS LE DRAKE');
          sub = soul ? 'Âme ${const ['de braise', 'de roche', 'des abysses'][Monsters.drakeElements.indexOf(_firstDrake ?? d).clamp(0, 2)]}' : '${d.name} · ${_drakeBonus(d)}';
        }
        _announce(KillAnnounce(title, sub, col, hero, -1, rank: 2, objective: true));
        _push('${nameOf(e.b)} a vaincu ${d.name}', ours ? 0xFFFFD45C : 0xFFFF5A5A, heroA: hero, ringA: _ringOf(e.b));
        if (ours && listener != null) Sound.I.play(Sfx.ultAlly, volume: 0.8, minGapMs: 300);
        return true;
      default:
        return false;
    }
  }

  /// Game tempo news: kills pay more from the first drake (5:00) and the
  /// endgame (9:00, bases off); the colossi are announced 30 s ahead (the
  /// drake by the server). Feed only: the drake / last-stand banners win.
  void _updatePhaseNews() {
    if (training || tutorial != null) return;
    final t = session.latest?.time ?? 0;
    final pace = session.start.mode.pace;
    final ph = t >= GameConfig.lateGameStart * pace ? 2 : (t >= GameConfig.midGameStart * pace ? 1 : 0);
    if (ph > _seenPhase) {
      if (_seenPhase == 0 && ph >= 1) {
        _push('Milieu de partie : or et XP des éliminations augmentés', 0xFFFFD45C);
      } else if (ph == 2) {
        _push('Fin de partie : les éliminations valent bien plus d\'or', 0xFFFFD45C);
      }
      _seenPhase = ph;
    }
    final snap = session.latest;
    if (snap == null) return;
    final ts = snap.epicTimers;
    final map = session.start.map;
    for (var i = 0; i < ts.length && i < _epicSeen.length && i < map.lairs.length; i++) {
      if (map.lairs[i].type == 1) continue; // the drake is announced by the server
      if (_epicSeen[i] > 30 && ts[i] <= 30 && ts[i] > 0) {
        final m = Monsters.epics[map.lairs[i].type % Monsters.epics.length];
        _showBanner('${m.name} apparaît dans 30 s', 3);
        _push('${m.name} dans 30 s : ${Monsters.epicBuffNames[map.lairs[i].type % 2]} à prendre', 0xFFFF9F43);
      }
    }
    _epicSeen = List.of(ts);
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

/// A team ping (kind 1..4) at a world point, sent by [from] at [t].
/// Centre kill announcement. [rank] orders them (bigger is not replaced by
/// smaller): 0 ally kill, 2 global (first blood, streak), 3+ own (multi).
class KillAnnounce {
  final String title;
  final String sub;
  final int color;
  final int killerHero;
  final int victimHero;
  final int rank;

  /// Objective (structure, epic monster): the killer's portrait alone.
  final bool objective;
  KillAnnounce(this.title, this.sub, this.color, this.killerHero, this.victimHero, {this.rank = 0, this.objective = false});
}

class TeamPing {
  final int kind;
  final double x, y;
  final int from;
  final double t;
  const TeamPing(this.kind, this.x, this.y, this.from, this.t);
}

class _Taken {
  final double t;
  final int source, spell;
  final double amount;
  const _Taken(this.t, this.source, this.spell, this.amount);
}

/// Damage taken from one source before going down.
class RecapSource {
  /// Player id, -1 for the zone or the jungle.
  final int id;
  final String name;
  final int hero;
  final Map<int, double> spells = {};
  double total = 0;
  RecapSource(this.id, this.name, this.hero);
}

class DeathRecap {
  final int killer;
  final String killerName;
  final int killerHero;
  final List<RecapSource> sources;
  final double total;
  const DeathRecap(
      {required this.killer,
      required this.killerName,
      required this.killerHero,
      required this.sources,
      required this.total});
}

/// Display name of the damage source [spell] (spell index, -1 zone, -2
/// burn, -3 creatures and props).
String damageSourceName(int spell) => switch (spell) {
      -1 => 'Zone',
      -2 => 'Brûlure',
      -3 => 'Créatures / pièges',
      -4 => 'Manteau de braise',
      -5 => "Cotte d'épines",
      _ => spell >= 0 && spell < Spells.all.length ? Spells.byIndex(spell).name : '?',
    };

/// Something auto-aim can shoot at (enemy hero or jungle monster).
class _Target {
  final int id;
  final double x, y, hp, maxHp, moveX, moveY, speed, radius;
  final bool monster, downed, structure;
  _Target(this.id, this.x, this.y, this.hp, this.maxHp, this.moveX, this.moveY, this.speed,
      {required this.monster, this.downed = false, this.radius = 26, this.structure = false});
}
