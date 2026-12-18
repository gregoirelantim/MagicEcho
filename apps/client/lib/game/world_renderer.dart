import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import 'art/rift_art.dart';
import 'art/art_kit.dart' show Fx, FxBatch, Sprite;
import 'art/base_art.dart';
import 'art/env_art.dart';
import 'art/hero_art.dart';
import 'art/hero_looks.dart';
import 'art/moba_art.dart';
import 'art/monster_art.dart';
import 'art/prop_art.dart';
import 'art/vfx.dart';
import 'art/vfx_heroes.dart';
import 'adaptive_quality.dart';
import 'match_controller.dart';
import 'palette.dart';
import 'pings.dart';
import 'portrait_cache.dart';
import '../ui/controls.dart' show ControlsLayout;
import '../ui/text_cache.dart';

/// Visible world height in world units (same on every device: fairness).
/// World units of view height (Wild Rift-like size: heroes read big).
const double kViewHeight = 720;

/// Heroes and monsters are drawn bigger than their colliders (like MOBA
/// models standing up over their hitbox): readable at a glance on a phone.
const double kHeroArtScale = 1.7;
const double kMonsterArtScale = 1.45;

/// Extra height of the overhead bars / floating texts for the bigger art.
const double kHeadLift = (kHeroArtScale - 1) * 46;

/// Floating combat text: rasterised once with its blurred shadow (see
/// [BakedText]), then one image per frame, faded with the paint alpha in a
/// few steps.
class _FloatText {
  final String text;
  final Color color;
  final double size;
  BakedText? _baked;
  double x;
  double y;
  double life;
  final double maxLife;

  /// Critical strike: italic, outlined, pops in.
  final bool crit;
  _FloatText(this.text, this.color, this.size, this.x, this.y, this.life, {this.crit = false}) : maxLife = life;

  /// Pop-in scale (crits burst then settle).
  double get scale {
    if (!crit) return 1;
    final age = maxLife - life;
    return age >= 0.16 ? 1 : 1.8 - 0.8 * (age / 0.16);
  }

  static const List<double> _alphaSteps = [1, 0.8, 0.62, 0.46, 0.32, 0.18];

  /// The alpha step used for [alpha].
  static double step(double alpha) {
    var k = 0;
    while (k < _alphaSteps.length - 1 && alpha < (_alphaSteps[k] + _alphaSteps[k + 1]) / 2) {
      k++;
    }
    return _alphaSteps[k];
  }

  /// The text image at [res] pixels per world unit.
  BakedText baked(double res) {
    final b = _baked;
    if (b != null && b.res == res) return b;
    if (!crit && BakedText.volatile(text)) {
      return _baked = BakedText.run(
          text,
          'float|$size|${color.value}',
          TextStyle(fontSize: size, fontWeight: FontWeight.w900, letterSpacing: 0, color: color),
          const [Shadow(color: Color(0xE6000000), blurRadius: 4, offset: Offset(0, 1.5))],
          pad: 11,
          res: res);
    }
    // Words and crits repeat (a few sizes): shared images.
    final key = '$text|$size|${color.value}|$crit|$res';
    final hit = _shared[key];
    if (hit != null) return _baked = hit;
    if (_shared.length > 120) {
      for (final s in _shared.values) {
        s.dispose();
      }
      _shared.clear();
    }
    return _baked = _shared[key] = BakedText(_layout(1), pad: crit ? 22 : 11, res: res);
  }

  static final Map<String, BakedText> _shared = {};

  /// Images are shared between texts: nothing to free per text.
  void dispose() => _baked = null;

  TextPainter _layout(double a) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            fontStyle: crit ? FontStyle.italic : FontStyle.normal,
            letterSpacing: crit ? -0.5 : 0,
            color: color.withOpacity(color.opacity * a),
            shadows: crit
                ? [
                    for (final o in const [Offset(1.6, 0), Offset(-1.6, 0), Offset(0, 1.6), Offset(0, -1.6)])
                      Shadow(color: Color.fromRGBO(70, 8, 0, a), offset: o),
                    Shadow(color: Color.fromRGBO(255, 210, 60, 0.75 * a), blurRadius: 10),
                  ]
                : [Shadow(color: Color.fromRGBO(0, 0, 0, 0.9 * a), blurRadius: 4, offset: const Offset(0, 1.5))],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
}

class _DmgDir {
  final double angle;
  double life = 1;
  _DmgDir(this.angle);
}

class _Track {
  double x = 0;
  double y = 0;
  double walk = 0;
  double move = 0;
  double flash = 0;

  /// Displayed facing: turns toward the sim aim instead of snapping.
  double aim = 0;

  /// Idle variation: next start time, current start (-1 none) and kind.
  double idleAt = -1;
  double idleStart = -1;
  int idleKind = 0;
  bool init = false;
}

/// Draws the whole match from the client session. Pure immediate-mode
/// drawing: the Flame game only calls [render] and [update].
class WorldRenderer implements EventListener, CastSink {
  final MatchController c;
  final EnvArt env;
  final VfxSystem vfx = VfxSystem();
  final HeroVisual _hv = HeroVisual();

  /// Eliminated heroes dissolving into their element (~0.9 s).
  final HeroVisual _corpseHv = HeroVisual();
  final List<_Corpse> _corpses = [];

  /// Respawn materialise start time, by player id.
  final Map<int, double> _spawnAt = {};
  final Map<int, double> _aims = {};
  final Map<int, _Track> _tracks = {};
  final Map<int, _Track> _monTracks = {};
  final List<_FloatText> _texts = [];
  static final bool _rangeRing = Settings.captures && Uri.base.queryParameters.containsKey('rangering');
  late final List<List<Offset>> _paths;

  /// 5v5 terrain (lanes, river, trails, wall masses); null on other maps.
  late final RiftArt? _rift;
  double time = 0;
  double _fogR = 0;
  double _hurt = 0;

  /// Hit-stop: the renderer's clock almost freezes for a few ms on big hits.
  double _hitStop = 0;
  final List<_DmgDir> _dmgDirs = [];
  final Map<int, double> _myHitAt = {};
  double _hapticAt = -1;
  static final math.Random _rng = math.Random();

  /// Camera lead toward the aim / move direction (world units).
  double _leadX = 0, _leadY = 0;

  // camera
  double camX = 0;
  double camY = 0;
  double zoom = 1;
  double _camReturn = 0;

  final Paint _paint = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;

  WorldRenderer(this.c) : env = EnvArt(seed: c.session.map.seed) {
    AdaptiveQuality.reset();
    c.listener = this;
    c.session.localSink = this;
    _paths = [
      for (final p in c.session.map.paths)
        [for (var i = 0; i + 1 < p.length; i += 2) Offset(p[i], p[i + 1])]
    ];
    _rift = c.session.map.lanes.isNotEmpty ? RiftArt(c.session.map) : null;
    camX = c.session.predicted.x;
    camY = c.session.predicted.y;
    PropArt.warmUp();
    HeroArt.warmUp();
    VfxArt.warmUp();
    _warmMap();
  }

  /// Sprites the map can show (foliage, obstacles, chests, loot, monsters,
  /// bases), baked a few at a time from the start, nearest first: baked
  /// lazily they cost a visible hitch the first time each one scrolls into
  /// view.
  final List<(double, void Function(Canvas))> _warmQ = [];
  ui.PictureRecorder? _warmRec;
  Canvas? _warmCanvas;
  final Stopwatch _warmClock = Stopwatch();

  void _warmMap() {
    final map = s.map;
    final q = _warmQ;
    final px = s.predicted.x, py = s.predicted.y;
    // near the spawn first; global sprite sets right after
    void at(double x, double y, void Function(Canvas) f) => q.add((dist2(x, y, px, py), f));
    for (var v = 0; v < 7; v++) {
      at(px, py, (cv) => env.drawCanopy(cv, 0, 0, 40, v, 0));
    }
    for (var v = 0; v < 4; v++) {
      at(px, py, (cv) => env.drawBush(cv, 0, 0, 60, v, 0));
    }
    at(px, py, (_) => MonsterArt.warmUp());
    at(px + 1, py, (cv) {
      env.drawChest(cv, 0, 0, opened: false, time: 0);
      env.drawChest(cv, 0, 0, opened: true, openProgress: 1, time: 0);
    });
    for (var i = 0; i < Items.all.length; i++) {
      at(px + 2, py, (cv) => env.drawLoot(cv, 0, 0, i, 0));
    }
    for (var h = 0; h < Heroes.all.length; h++) {
      at(px + 2, py, (cv) => env.drawEchoOrb(cv, 0, 0, h, 0));
    }
    map.forEachNear(-1e6, -1e6, 1e6, 1e6, (o) {
      if (o.style == ObstacleStyle.runestone) {
        at(o.x, o.y, (cv) {
          env.drawRunestone(cv, o.x, o.y, o.r, o.variant, 0, charge: 1);
          env.drawRunestone(cv, o.x, o.y, o.r, o.variant, 0, charge: 0);
        });
      } else {
        at(o.x, o.y, (cv) {
          env.drawObstacle(cv, o.style.index, o.x, o.y, r: o.r, hw: o.hw, hh: o.hh, variant: o.variant, time: 0);
          if (o.style == ObstacleStyle.tree) env.drawCanopy(cv, o.x, o.y, o.r, o.variant, 0);
        });
      }
    });
    for (final b in map.bases) {
      at(b.x, b.y, (cv) {
        for (final on in const [true, false]) {
          BaseArt.platform(cv, b.x, b.y, _baseRgb(b.id), 0, active: on);
          BaseArt.fountain(cv, b.x, b.y, _baseRgb(b.id), 0, active: on);
        }
      });
    }
    for (final lr in map.lairs) {
      if (lr.type == 1) at(lr.x, lr.y, (cv) => BaseArt.drakePit(cv, lr.x, lr.y, 0, up: true));
    }
    q.sort((a, b) => b.$1.compareTo(a.$1)); // nearest last: popped first
  }

  /// Runs queued bakes for at most [budgetMs] this frame.
  void _warmStep(double budgetMs) {
    if (_warmQ.isEmpty) return;
    final cv = _warmCanvas ??= Canvas(_warmRec = ui.PictureRecorder());
    _warmClock
      ..reset()
      ..start();
    while (_warmQ.isNotEmpty && _warmClock.elapsedMicroseconds < budgetMs * 1000) {
      _warmQ.removeLast().$2(cv);
    }
    if (_warmQ.isEmpty) {
      _warmRec?.endRecording().dispose();
      _warmRec = null;
      _warmCanvas = null;
    }
  }

  ClientSession get s => c.session;

  final List<_PropFx> _propFx = [];

  /// Base effects: fountain bolts, barrier ripples, recall flashes.
  final List<_BaseFx> _baseFx = [];
  final List<_UnitShot> _unitShots = [];

  /// Tests: fountain bolts on screen.
  int get debugBaseFx => _baseFx.where((f) => f.kind == 0).length;

  /// Rune colour of base [team] (mine: ally blue).
  int _baseRgb(int team) => team == c.myTeam ? BaseArt.ownRgb : BaseArt.teamRgb[team % BaseArt.teamRgb.length];
  int get _enemyRgb => TeamColors.enemy.value & 0xFFFFFF;

  // ================================================================ update

  /// Heroes whose portraits (overhead bars, minimap, HUD) still need their
  /// first raster: one per frame from the start (each is a heavy painting,
  /// a visible hitch if it happens the first time an enemy shows up).
  final List<int> _portraitWarm = [];
  bool _portraitWarmSet = false;

  void _warmPortraits() {
    if (!_portraitWarmSet && s.roster.isNotEmpty) {
      _portraitWarmSet = true;
      final mine = s.entry(c.myId)?.hero;
      final heroes = <int>{if (mine != null) mine, for (final e in s.roster.values) e.hero};
      _portraitWarm.addAll(heroes);
    }
    if (_portraitWarm.isNotEmpty) PortraitCache.round(_portraitWarm.removeAt(0));
  }

  void update(double dt) {
    _warmPortraits();
    _warmStep(4);
    // The player's setting, else the frame-rate safety net.
    final lowFx = Settings.graphics == 0;
    EnvArt.lowQuality = lowFx || AdaptiveQuality.level >= 2;
    VfxSystem.lowQuality = lowFx || AdaptiveQuality.level >= 1;
    // Hit-stop: effects and animations nearly freeze for a few ms.
    final rdt = _hitStop > 0 ? dt * 0.08 : dt;
    if (_hitStop > 0) _hitStop -= dt;
    time += rdt;
    vfx.update(rdt);
    for (var i = _dmgDirs.length - 1; i >= 0; i--) {
      _dmgDirs[i].life -= dt * 1.4;
      if (_dmgDirs[i].life <= 0) _dmgDirs.removeAt(i);
    }
    for (var i = _propFx.length - 1; i >= 0; i--) {
      final f = _propFx[i];
      f.age += rdt;
      if (f.age >= f.dur) _propFx.removeAt(i);
    }
    for (var i = _baseFx.length - 1; i >= 0; i--) {
      final f = _baseFx[i];
      f.age += rdt;
      if (f.age >= f.dur) _baseFx.removeAt(i);
    }
    for (var i = _unitShots.length - 1; i >= 0; i--) {
      final f = _unitShots[i];
      f.age += rdt;
      if (f.age >= f.dur) _unitShots.removeAt(i);
    }
    if (_hurt > 0) _hurt = math.max(0, _hurt - dt * 1.8);
    for (var i = _texts.length - 1; i >= 0; i--) {
      final t = _texts[i];
      t.life -= dt;
      t.y -= dt * 40;
      if (t.life <= 0) _texts.removeAt(i).dispose();
    }
    // monster gait
    for (final m in s.monsters) {
      final tr = _monTracks.putIfAbsent(m.id, () => _Track());
      if (!tr.init) {
        tr
          ..x = m.x
          ..y = m.y
          ..init = true;
      }
      final d = dist(tr.x, tr.y, m.x, m.y);
      final target = d > 200 || dt <= 0 ? 0.0 : clampD(d / dt / m.def.speed, 0, 1);
      tr.move += (target - tr.move) * math.min(1, dt * 10);
      // heavy stone bodies (golem, colossus) stride slower
      if (d < 200) tr.walk += d * (m.type == 2 || m.type == 4 ? 0.035 : 0.05);
      tr
        ..x = m.x
        ..y = m.y;
      if (tr.flash > 0) tr.flash = math.max(0, tr.flash - dt * 5);
    }
    if (_monTracks.length > 220) {
      final live = {for (final m in s.monsters) m.id};
      _monTracks.removeWhere((k, _) => !live.contains(k));
    }
    // movement tracking for walk animations
    final views = _allViews();
    for (final v in views) {
      final tr = _tracks.putIfAbsent(v.id, () => _Track());
      if (!tr.init) {
        tr
          ..x = v.x
          ..y = v.y
          ..aim = v.aim
          ..idleAt = time + 2 + _rng.nextDouble() * 5
          ..init = true;
      }
      final d = dist(tr.x, tr.y, v.x, v.y);
      final speed = dt > 0 ? d / dt : 0;
      final hi = s.entry(v.id)?.hero ?? 0;
      final hero = Heroes.byIndex(hi);
      final target = d > 200 ? 0.0 : clampD(speed / hero.speed, 0, 1);
      tr.move += (target - tr.move) * math.min(1, dt * 12);
      if (d < 200) tr.walk += d * _stride(hi);
      tr
        ..x = v.x
        ..y = v.y;
      if (tr.flash > 0) tr.flash = math.max(0, tr.flash - dt * 5);
      // Facing turns toward the sim aim (16 rad/s), fast on a fresh cast.
      final casting = v.castAnim >= 0 && v.castAnim < 0.1;
      final da = _angleDelta(tr.aim, v.aim);
      final step = (casting ? 40.0 : 16.0) * dt;
      tr.aim = da.abs() <= step ? v.aim : tr.aim + (da > 0 ? step : -step);
      // Idle variation every 4-7 s (twirl / look-around), only at rest.
      final idle = tr.move < 0.05 && (v.castAnim < 0 || v.castAnim > 0.9) && v.channel == 0 &&
          !v.has(PF.downed) && !v.has(PF.dashing);
      if (!idle) {
        tr.idleStart = -1;
        tr.idleAt = time + 4 + _rng.nextDouble() * 3;
      } else if (tr.idleStart >= 0 && time - tr.idleStart > 0.8) {
        tr.idleStart = -1;
      } else if (tr.idleStart < 0 && time >= tr.idleAt) {
        tr
          ..idleStart = time
          ..idleKind = _rng.nextInt(2)
          ..idleAt = time + 0.8 + 4 + _rng.nextDouble() * 3;
      }
      if (v.has(PF.dashing)) {
        final e = s.entry(v.id);
        final sp = v.id == c.myId ? s.predicted.dashSpell : -1;
        vfx.onDashStep(sp >= 0 ? sp : (e != null ? Heroes.byIndex(e.hero).spell1.index : 0),
            v.x, v.y, v.aim);
      }
    }
    for (final cp in _corpses) {
      cp.t += dt;
    }
    _corpses.removeWhere((cp) => cp.t >= _Corpse.duration);
    // fog radius eases in and out (smoke clouds blind)
    final fogTarget = s.alive
        ? s.predicted.visionRadius
        : Heroes.byIndex(s.entry(s.latest?.perspective ?? c.myId)?.hero ?? 0).vision;
    _fogR = _fogR <= 0 ? fogTarget : _fogR + (fogTarget - _fogR) * math.min(1, dt * 5);

    // camera follows the perspective player, or the free camera (screen /
    // minimap drag), easing back to the hero when released.
    final focus = _focus();
    if (focus != null) {
      final inp = c.input;
      // Look ahead (~8 % of the view) toward the movement, or toward a
      // dragged aim (auto-aim and basics do not swing the camera).
      var lx = 0.0, ly = 0.0;
      if (s.alive) {
        final top = inp.top;
        final aim = top != null && top.dragging && !top.cancelHover ? c.indicatorAim : null;
        final ml = math.sqrt(inp.moveX * inp.moveX + inp.moveY * inp.moveY);
        if (aim != null && (aim.$1 != 0 || aim.$2 != 0)) {
          final l = math.sqrt(aim.$1 * aim.$1 + aim.$2 * aim.$2);
          lx = aim.$1 / l;
          ly = aim.$2 / l;
        } else if (ml > 0.25) {
          lx = inp.moveX / ml * math.min(1, ml);
          ly = inp.moveY / ml * math.min(1, ml);
        }
      }
      final lead = kViewHeight * Settings.zoomFactor * 0.08;
      final lk = 1 - math.exp(-dt * 1.5);
      _leadX += (lx * lead - _leadX) * lk;
      _leadY += (ly * lead - _leadY) * lk;
      var tx = focus.$1 + _leadX, ty = focus.$2 + _leadY;
      final look = inp.look;
      if (look != null) {
        tx = look.$1;
        ty = look.$2;
      } else if (inp.panX != 0 || inp.panY != 0) {
        tx -= inp.panX * 1.5 / zoom;
        ty -= inp.panY * 1.5 / zoom;
      }
      final map = s.map;
      tx = clampD(tx, 0, map.width);
      ty = clampD(ty, 0, map.height);
      if (inp.freeCam) _camReturn = 0.8;
      if (_camReturn > 0) _camReturn -= dt;
      final k = 1 - math.exp(-dt * (inp.freeCam ? 18 : (_camReturn > 0 ? 7 : 10)));
      camX += (tx - camX) * k;
      camY += (ty - camY) * k;
      if (_camReturn <= 0 && dist(camX, camY, tx, ty) > 600) {
        camX = tx;
        camY = ty;
      }
    }
  }

  /// Walk-cycle advance per world unit for hero [hi]: bigger rigs take
  /// longer strides, clamped to 3.3-3.9 steps/s at the hero's run speed.
  static final List<double> _strides = [
    for (var i = 0; i < Heroes.all.length; i++)
      () {
        final sp = Heroes.byIndex(i).speed;
        final sc = HeroLooks.of(i % HeroLooks.byIndex.length)?.scale ?? 1.0;
        return clampD(0.045 / sc, 3.3 * math.pi / sp, 3.9 * math.pi / sp);
      }()
  ];

  static double _stride(int hi) => _strides[hi.clamp(0, _strides.length - 1)];

  /// Shortest signed angle from [a] to [b].
  static double _angleDelta(double a, double b) {
    var d = (b - a) % (2 * math.pi);
    if (d > math.pi) d -= 2 * math.pi;
    return d;
  }

  // Screen size and the joystick area (world labels stay out of it).
  Size _screen = Size.zero;
  bool _joyMirror = false;
  Rect _joyZone = Rect.zero;

  /// World-space vertical shift that moves a label box ([left], [top],
  /// [right], [bottom] in world units) above the joystick area, 0 if clear.
  double _clearOfJoystick(double left, double top, double right, double bottom) {
    final hw = _screen.width / 2, hh = _screen.height / 2;
    final l = hw + (left - camX) * zoom, r = hw + (right - camX) * zoom;
    final t = hh + (top - camY) * zoom, b = hh + (bottom - camY) * zoom;
    final z = _joyZone;
    if (r < z.left || l > z.right || b < z.top || t > z.bottom) return 0;
    return (z.top - 4 - b) / zoom;
  }

  (double, double)? _focus() {
    if (s.alive) return (s.selfX, s.selfY);
    final p = s.latest?.perspective;
    if (p == null) return null;
    for (final v in s.views) {
      if (v.id == p) return (v.x, v.y);
    }
    return null;
  }

  PlayerView? _selfView;

  /// Hero indices played by my team (mirror enemies get a strong tint).
  late final Set<int> _myTeamHeroes = {
    for (final e in s.start.roster)
      if (e.team == c.myTeam) e.hero
  };

  /// Remote views + the predicted local player.
  PlayerView? _viewOf(int id) {
    if (id == c.myId && s.alive) {
      return PlayerView()
        ..x = s.selfX
        ..y = s.selfY;
    }
    for (final v in s.views) {
      if (v.id == id) return v;
    }
    return null;
  }

  List<PlayerView> _allViews() {
    final out = <PlayerView>[];
    for (final v in s.views) {
      if (v.id == c.myId && s.alive) continue;
      out.add(v);
    }
    if (s.alive) {
      final sv = PlayerView.fromPlayer(s.predicted, false)
        ..x = s.selfX
        ..y = s.selfY
        ..aim = s.selfAim;
      // statuses come from the server view
      for (final v in s.views) {
        if (v.id == c.myId) {
          sv.flags |= v.flags & (PF.revealed | PF.marked);
        }
      }
      _selfView = sv;
      out.add(sv);
    } else {
      _selfView = null;
    }
    return out;
  }

  /// Frees the cached terrain images.
  void dispose() => _rift?.dispose();

  // ================================================================ render

  /// Benches only: time per section of [render] (microseconds, summed).
  static bool debugProfile = false;
  static const List<String> debugSections = [
    'setup', 'ground', 'paths', 'decor', 'bases+areas', 'obstacles', 'props+loot', 'monsters+under',
    'heroes', 'projectiles', 'canopies+bushes', 'vfxTop', 'markers+aim', 'bars+texts', 'zone+fog', 'overlay'
  ];
  static final List<int> debugSectionUs = List.filled(16, 0);
  static final Stopwatch _mkClock = Stopwatch();
  static void _mk(int i) {
    if (!debugProfile) return;
    debugSectionUs[i] += _mkClock.elapsedMicroseconds;
    _mkClock
      ..reset()
      ..start();
  }

  /// Heroes drawn by the last [render].
  int debugHeroesDrawn = 0;

  /// Benches only: sizes of the lists and caches that could grow in a match.
  Map<String, int> debugSizes() => {
        'tracks': _tracks.length,
        'monTracks': _monTracks.length,
        'spawnAt': _spawnAt.length,
        'aims': _aims.length,
        'texts': _texts.length,
        'corpses': _corpses.length,
        'propFx': _propFx.length,
        'baseFx': _baseFx.length,
        'dmgDirs': _dmgDirs.length,
        'myHitAt': _myHitAt.length,
        'echoSeen': _echoSeen.length,
        'ccTotal': _ccTotal.length,
        'nameCache': _nameCache.length,
        'beamPaints': _beamPaints.length,
        'warmQ': _warmQ.length,
        ...vfx.debugSizes(),
        ...Fx.debugSizes(),
        ...env.debugSizes(),
        ...BakedText.debugSizes(),
      };

  void render(Canvas canvas, Size size) {
    if (debugProfile) {
      _mkClock
        ..reset()
        ..start();
    }
    final snap = s.display;
    if (snap == null) {
      canvas.drawRect(Offset.zero & size, _paint..color = const Color(0xFF0E1A17));
      return;
    }
    zoom = size.height / (kViewHeight * Settings.zoomFactor);
    if (size != _screen || Settings.leftHanded != _joyMirror) {
      _screen = size;
      _joyMirror = Settings.leftHanded;
      _joyZone = ControlsLayout.joystickZone(size, _joyMirror);
    }
    env.groundGain = 1.0;
    final sx = (_rng.nextDouble() - 0.5) * vfx.shake;
    final sy = (_rng.nextDouble() - 0.5) * vfx.shake;
    final cx = camX + sx, cy = camY + sy;
    final halfW = size.width / 2 / zoom, halfH = size.height / 2 / zoom;
    final view = Rect.fromLTRB(cx - halfW, cy - halfH, cx + halfW, cy + halfH);
    c
      ..camX = camX
      ..camY = camY
      ..camHalfW = halfW
      ..camHalfH = halfH
      ..viewZoom = zoom;
    final cull = view.inflate(160);
    // Text images: at the device resolution, snapped to device pixels.
    final tr = zoom * BakedText.dpr;
    _textRes = (tr * 64).roundToDouble() / 64;
    _textOx = view.left;
    _textOy = view.top;

    // 5v5 (Wild Rift): the world turns grey while I wait to respawn.
    final grey = (s.latest?.moba ?? false) && !s.alive && (s.latest?.self?.respawnTimer ?? 0) > 0;
    if (grey) canvas.saveLayer(Offset.zero & size, _greyPaint);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(zoom);
    canvas.translate(-cx, -cy);

    _mk(0);
    final rift = _rift;
    if (rift != null) {
      // 5v5: the whole static terrain (walls included) from cached chunks
      rift.drawTerrain(canvas, view.inflate(8), env, zoom * BakedText.dpr, time);
    } else {
      env.drawGround(canvas, view, time);
    }
    _mk(1);
    if (rift == null) env.drawPaths(canvas, _paths, 78, cull);
    _mk(2);
    if (rift == null) env.drawDecor(canvas, view, time);
    _mk(3);

    // Team bases (platform, runes) and the drake pit: ground layer.
    final basesOn = s.basesOn;
    for (final b in s.map.bases) {
      if (!cull.inflate(300).contains(Offset(b.x, b.y))) continue;
      final used = s.baseOf(b.id) != null;
      BaseArt.platform(canvas, b.x, b.y, _baseRgb(b.id), time, active: basesOn && used);
    }
    for (var i = 0; i < s.map.lairs.length; i++) {
      final lr = s.map.lairs[i];
      if (lr.type != 1 || !cull.inflate(340).contains(Offset(lr.x, lr.y))) continue;
      final dk = s.monsters.where((m) => m.type == Monsters.wyrm.index).firstOrNull;
      BaseArt.drakePit(canvas, lr.x, lr.y, time, up: dk != null, tier: dk?.tier ?? 1);
    }
    vfx.renderGround(canvas);
    if (s.latest?.moba ?? false) _drawTurretRanges(canvas);

    // Ground areas (telegraphs, trails, heals).
    for (final a in snap.areas) {
      if (!cull.contains(Offset(a.x, a.y))) continue;
      final friendly = a.team == c.myTeam;
      VfxArt.drawArea(canvas, a.spell, a.x, a.y, a.radius,
          delayLeft: a.delay,
          remaining: a.remaining,
          time: time,
          friendly: friendly);
      // Enemy areas always get a red (orange) rim, whatever the hero colour.
      if (!friendly && a.kind != AreaKind.smoke.index && a.radius > 0) {
        final fade = clampD(a.remaining / 0.3, 0, 1);
        _stroke
          ..strokeWidth = 2.2
          ..color = TeamColors.enemy.withOpacity(0.75 * fade);
        canvas.drawCircle(Offset(a.x, a.y), a.radius + 2, _stroke);
      }
    }

    // Areas revealed by a seer bloom.
    for (final z in snap.reveals) {
      if (!cull.inflate(z.r).contains(Offset(z.x, z.y))) continue;
      _drawReveal(canvas, z);
    }

    _mk(4);
    // Obstacle bases.
    final map = s.map;
    final stones = map.runestones;
    if (rift == null) map.forEachNear(cull.left, cull.top, cull.right, cull.bottom, (o) {
      if (o.style == ObstacleStyle.runestone) {
        final k = stones.indexOf(o.id);
        final cd = k >= 0 && k < snap.runestones.length ? snap.runestones[k] : 0.0;
        env.drawRunestone(canvas, o.x, o.y, o.r, o.variant, time,
            charge: 1 - clampD(cd / GameConfig.runestoneCooldown, 0, 1));
      } else {
        env.drawObstacle(canvas, o.style.index, o.x, o.y,
            r: o.r, hw: o.hw, hh: o.hh, variant: o.variant, time: time);
      }
    });

    _mk(5);
    // Chests.
    for (final ch in map.chests) {
      if (!cull.contains(Offset(ch.x, ch.y))) continue;
      final opened = ch.id < snap.chestOpened.length && snap.chestOpened[ch.id];
      env.drawChest(canvas, ch.x, ch.y, opened: opened, openProgress: opened ? 1 : 0, time: time);
    }

    // Jungle camp dens.
    for (var i = 0; i < map.camps.length; i++) {
      final cp = map.camps[i];
      if (!cull.inflate(120).contains(Offset(cp.x, cp.y))) continue;
      _drawCampDen(canvas, cp, i < snap.campTimers.length ? snap.campTimers[i] : 0);
    }
    // Epic lairs: a big ring, solid while the boss is up.
    for (final lr in map.lairs) {
      if (lr.type == 1 || !cull.inflate(300).contains(Offset(lr.x, lr.y))) continue;
      var up = false;
      for (final m in snap.monsters) {
        if (m.type >= 4 && dist2(m.x, m.y, lr.x, lr.y) < 700 * 700) {
          up = true;
          break;
        }
      }
      _campRing(canvas, lr.x, lr.y, 250, _lairCols[lr.type % _lairCols.length], !up);
    }

    // Interactive props.
    for (final pr in map.props) {
      if (!cull.contains(Offset(pr.x, pr.y))) continue;
      final grow = pr.id < snap.propGrow.length ? snap.propGrow[pr.id] : 1.0;
      PropArt.paint(canvas, pr.type, pr.x, pr.y, time,
          grow: grow, fuse: snap.propFuse[pr.id] ?? 0, angle: pr.angle, seed: pr.id);
    }

    // Warm key-light pool around the local player (additive).
    if (s.alive && !EnvArt.lowQuality) {
      Fx.glow(canvas, s.selfX, s.selfY, 300, 0xFFE6B8, 0.10);
      Fx.glow(canvas, s.selfX, s.selfY, 140, 0xFFE6B8, 0.08);
    }

    // Loot: rarity beam + pulsing ground glow, then the item.
    for (final l in snap.loot) {
      if (!cull.contains(Offset(l.x, l.y))) continue;
      _lootBeam(canvas, l);
      if (l.kind == LootDrop.fruit) {
        PropArt.paintFruit(canvas, l.x, l.y, time, seed: l.id);
      } else if (l.kind == LootDrop.echo) {
        env.drawEchoOrb(canvas, l.x, l.y, l.hero, time);
        _echoMarker(canvas, l);
      } else if (l.kind == LootDrop.orb) {
        _drawAugOrb(canvas, l.x, l.y, l.index, l.id);
      } else if (l.kind == LootDrop.gold) {
        _drawGoldPile(canvas, l.x, l.y, l.index, l.id);
      } else {
        env.drawLoot(canvas, l.x, l.y, l.index, time);
      }
    }

    // Ice walls.
    for (final w in snap.walls) {
      if ((w.radius - HeroMech.chainWallRadius).abs() < 0.5) {
        HeroVfx.chainWall(canvas, w.x1, w.y1, w.x2, w.y2, w.remaining, time);
      } else {
        VfxArt.drawIceWall(canvas, w.x1, w.y1, w.x2, w.y2, w.remaining, time);
      }
    }
    FxBatch.flush(canvas);

    _mk(6);
    final views = _allViews()..sort((a, b) => a.y.compareTo(b.y));

    // Umbra shadows.
    for (final v in views) {
      if (v.has(PF.shadow)) {
        VfxArt.drawShadowMark(canvas, v.shadowX, v.shadowY, time, 1);
      }
    }

    // Channel rings under players.
    for (final v in views) {
      if (v.channel != 0 && v.has(PF.alive)) _channelRing(canvas, v);
    }

    // Epic specials: telegraphs on the ground.
    for (final m in s.monsters) {
      if (m.charging) _drawMonsterTelegraph(canvas, m);
    }
    // 5v5: fallen turrets.
    final snapNow = s.latest;
    if (snapNow != null && snapNow.moba) _drawRubble(canvas, cull);
    // Structures first (tall: they must not cover the minions around them),
    // then jungle monsters and lane units.
    for (final m in s.monsters) {
      if (!m.def.isStructure || !cull.inflate(420).contains(Offset(m.x, m.y))) continue;
      _drawUnit(canvas, m, _monTracks[m.id], 0);
    }
    for (final m in s.monsters) {
      if (m.def.isStructure || !cull.inflate(m.def.radius * 2).contains(Offset(m.x, m.y))) continue;
      final tr = _monTracks[m.id];
      final atk = m.attacking ? clampD(1 - m.windup / 0.5, 0, 1) : (m.charging ? 0.8 : 0.0);
      if (m.team >= 0 || m.def.isStructure || m.def.isMinion || m.def == Monsters.ruinRam) {
        _drawUnit(canvas, m, tr, atk);
        continue;
      }
      final (artType, artK) = _monsterArt(m.def);
      canvas.save();
      canvas.translate(m.x, m.y);
      canvas.scale(kMonsterArtScale * artK);
      MonsterArt.paint(canvas, artType, 0, 0, m.aim, time,
          walk: tr?.walk ?? 0,
          move: tr?.move ?? 0,
          attack: atk,
          hit: math.max(m.hitFlash, tr?.flash ?? 0),
          seed: m.id);
      canvas.restore();
    }

    // Fountain crystals.
    for (final b in s.map.bases) {
      if (!cull.inflate(200).contains(Offset(b.x, b.y))) continue;
      BaseArt.fountain(canvas, b.x, b.y, _baseRgb(b.id), time, active: basesOn && s.baseOf(b.id) != null);
    }

    _mk(7);
    debugHeroesDrawn = 0;
    // Heroes (and Vesper's doubles), then the ones dissolving.
    for (final v in views) {
      if (!cull.contains(Offset(v.x, v.y))) continue;
      debugHeroesDrawn++;
      _drawHero(canvas, v);
    }
    // Recall: light column while channelling.
    for (final v in views) {
      if (v.channel != Channel.recall || !v.has(PF.alive) || !cull.contains(Offset(v.x, v.y))) continue;
      final ally = v.id == c.myId || s.entry(v.id)?.team == c.myTeam;
      BaseArt.recallColumn(canvas, v.x, v.y, v.channelProgress, time, ally ? BaseArt.ownRgb : _enemyRgb);
    }
    // Enemy base barriers (and the fountain's reach when I am close).
    if (basesOn) {
      for (final b in s.map.bases) {
        if (b.id == c.myTeam || s.baseOf(b.id) == null) continue;
        if (!cull.inflate(GameConfig.fountainRange).contains(Offset(b.x, b.y))) continue;
        BaseArt.barrier(canvas, b.x, b.y, _enemyRgb, time);
        if (s.alive) {
          final d = dist(s.selfX, s.selfY, b.x, b.y);
          final a = clampD((GameConfig.fountainRange + 380 - d) / 300, 0, 1);
          BaseArt.fountainReach(canvas, b.x, b.y, GameConfig.fountainRange, _enemyRgb, a, time);
        }
      }
    }
    for (final cp in _corpses) {
      if (!cull.contains(Offset(cp.x, cp.y))) continue;
      _heroArt(
          canvas,
          cp.x,
          cp.y,
          _corpseHv
            ..heroIndex = cp.hero
            ..aim = cp.aim
            ..ring = cp.ring
            ..time = time
            ..dying = clampD(cp.t / _Corpse.duration, 0, 1));
    }
    for (final d in s.decoys) {
      if (!cull.contains(Offset(d.x, d.y))) continue;
      _drawDecoy(canvas, d);
    }

    _mk(8);
    // Projectiles.
    for (final p in s.projectiles) {
      if (!cull.contains(Offset(p.x, p.y))) continue;
      if (p.team != c.myTeam) {
        // enemy shots: red rim under the missile, whatever its colour
        _stroke
          ..strokeWidth = 2.4
          ..color = TeamColors.enemy.withOpacity(0.85);
        canvas.drawCircle(Offset(p.x, p.y), math.max(p.radius, 8) + 5, _stroke);
      }
      if (p.spell == Spells.grapple.index) {
        final o = _viewOf(p.owner);
        if (o != null) HeroVfx.hookChain(canvas, o.x, o.y, p.x, p.y, time);
      }
      VfxArt.drawProjectile(canvas, p.spell, p.x, p.y, math.atan2(p.dirY, p.dirX), time);
    }
    for (final f in _unitShots) {
      final t = clampD(f.age / f.dur, 0, 1);
      if (f.turret) {
        MobaArt.turretShot(canvas, f.x1, f.y1, f.x2, f.y2, f.rgb, t);
      } else {
        MobaArt.minionShot(canvas, f.x1, f.y1, f.x2, f.y2, f.rgb, t);
      }
    }
    _lastShots
      ..clear()
      ..addAll(s.projectiles.where((p) => p.team != c.myTeam));

    _mk(9);
    // Canopies and bushes over heroes.
    final self = _selfView;
    final fx = self?.x ?? camX, fy = self?.y ?? camY;
    if (rift == null) map.forEachNear(cull.left, cull.top, cull.right, cull.bottom, (o) {
      if (o.style != ObstacleStyle.tree) return;
      final near = dist(fx, fy, o.x, o.y) < o.r * 2.6 + 10;
      env.drawCanopy(canvas, o.x, o.y, o.r, o.variant, time, opacity: near ? 0.42 : 1);
    });
    final myPatch = s.alive ? s.predicted.bushPatch : -1;
    for (final b in map.bushes) {
      if (!cull.contains(Offset(b.x, b.y))) continue;
      var op = b.patch == myPatch ? 0.5 : 1.0;
      if (op == 1.0) {
        for (final v in views) {
          if (dist2(v.x, v.y, b.x, b.y) < b.r * b.r) {
            op = 0.6;
            break;
          }
        }
      }
      env.drawBush(canvas, b.x, b.y, b.r, b.variant, time, opacity: op);
    }
    for (final b in snap.bushes) {
      final inside = s.alive && dist2(fx, fy, b.x, b.y) < b.r * b.r;
      env.drawBush(canvas, b.x, b.y, b.r, b.id & 255, time,
          opacity: (inside ? 0.5 : 1.0) * clampD(b.remaining * 2, 0, 1));
    }

    // Smoke clouds cover what is inside.
    for (final a in snap.areas) {
      if (a.kind != AreaKind.smoke.index) continue;
      if (!cull.inflate(a.radius).contains(Offset(a.x, a.y))) continue;
      _drawSmoke(canvas, a, s.alive && dist2(fx, fy, a.x, a.y) < a.radius * a.radius);
    }

    for (final f in _propFx) {
      PropArt.paintBurst(canvas, f.type, f.x, f.y, f.age / f.dur, angle: f.angle);
    }

    _mk(10);
    vfx.renderTop(canvas);
    _mk(11);
    for (final f in _baseFx) {
      final t = f.age / f.dur;
      switch (f.kind) {
        case 0:
          BaseArt.bolt(canvas, f.x1, f.y1, f.x2, f.y2, f.rgb, t, f.seed);
        case 1:
          BaseArt.ripple(canvas, f.x1, f.y1, f.rgb, t);
        default:
          BaseArt.recallFlash(canvas, f.x1, f.y1, f.rgb, t);
      }
    }

    // Echo probe waves and the probe aim line.
    for (final w in snap.probes) {
      _drawProbe(canvas, w);
    }
    if (s.alive && c.input.probeHeld && c.input.probeDragging) _drawProbeAim(canvas);
    // Team pings.
    for (final pg in c.pings) {
      if (!cull.inflate(200).contains(Offset(pg.x, pg.y))) continue;
      final age = c.time - pg.t;
      Pings.ring(canvas, Offset(pg.x, pg.y), 70, pg.kind, age);
      final fade = clampD((Pings.life - age) / 0.5, 0, 1);
      Pings.badge(canvas, Offset(pg.x, pg.y - 70 - math.sin(age * 6) * 4), 18, pg.kind, alpha: fade);
    }
    // Target markers (lock / selection under the drag / auto target).
    if (s.alive) _drawTargets(canvas);
    // Aim indicator.
    if (s.alive) _drawAim(canvas);
    _drawTutorialTarget(canvas);

    _mk(12);
    // Bars and names.
    for (final v in views) {
      if (!cull.contains(Offset(v.x, v.y))) continue;
      _drawBars(canvas, v);
    }
    for (final m in s.monsters) {
      if (!cull.inflate(m.def.isStructure ? 420 : 0).contains(Offset(m.x, m.y))) continue;
      _drawMonsterBar(canvas, m);
    }
    for (final d in s.decoys) {
      if (!cull.contains(Offset(d.x, d.y))) continue;
      final e = s.entry(d.owner);
      if (e == null) continue;
      if (e.team == c.myTeam) {
        final tp = _label('MIRAGE', 11, const Color(0xFFF08CC0));
        tp.paint(canvas, Offset(d.x - tp.width / 2, d.y - 58 - kHeadLift - tp.height));
      } else {
        _drawBars(canvas, _decoyView(d));
      }
    }

    // Floating texts (one cached image each, faded with the paint alpha).
    for (final t in _texts) {
      final tp = t.baked(_textRes)
        ..originX = _textOx
        ..originY = _textOy;
      final a = _FloatText.step(clampD(t.life / t.maxLife * 1.6, 0, 1));
      final k = t.scale;
      if (k == 1) {
        tp.paint(canvas, Offset(t.x - tp.width / 2, t.y - tp.height / 2), alpha: a);
      } else {
        canvas.save();
        canvas.translate(t.x, t.y);
        canvas.scale(k);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2), alpha: a, snap: false);
        canvas.restore();
      }
    }

    _mk(13);
    if (!(s.latest?.moba ?? false)) _drawZone(canvas, view);
    _drawFog(canvas, view);
    _mk(14);
    if (Settings.captures && _rangeRing) {
      // ?rangering=1 (captures): basic attack range around me.
      final me = s.predicted;
      _paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFFFF3B3B);
      canvas.drawCircle(Offset(me.x, me.y), me.hero.basic.range * me.rangeMul, _paint);
      _paint.style = PaintingStyle.fill;
    }
    canvas.restore();
    if (grey) canvas.restore();

    _drawVignette(canvas, size);
    if (_hurt > 0) _drawHurt(canvas, size);
    if (_dmgDirs.isNotEmpty) _drawDmgDirs(canvas, size);
    _mk(15);
  }

  // ---------------------------------------------------------------- heroes

  void _drawHero(Canvas canvas, PlayerView v) {
    final e = s.entry(v.id);
    if (e == null) return;
    final tr = _tracks[v.id];
    final h = Heroes.byIndex(e.hero);
    final enemy = e.team != c.myTeam;
    final mine = v.id == c.myId;
    final me = s.predicted;
    final hv = _hv
      ..heroIndex = e.hero
      ..aim = tr?.aim ?? v.aim
      ..idleT = tr != null && tr.idleStart >= 0 ? time - tr.idleStart : -1
      ..idleKind = tr?.idleKind ?? 0
      ..basicCd = h.basic.cooldown
      ..meleeBasic = h.basic.kind == SpellKind.melee
      ..empowered = mine && s.alive && me.empowerCharges > 0 && me.empowerTimer > 0
      ..mirror = enemy && _myTeamHeroes.contains(e.hero)
      ..walkPhase = tr?.walk ?? 0
      ..moveAmount = tr?.move ?? 0
      ..castTime = v.castAnim
      ..castSlot = v.castSlot
      ..hitFlash = tr?.flash ?? 0
      ..opacity = 1
      ..frozen = v.has(PF.frozen)
      ..stunned = v.has(PF.stunned)
      ..rooted = v.has(PF.rooted)
      ..slowed = v.has(PF.slowed)
      ..buffed = v.has(PF.buffed)
      ..marked = v.has(PF.marked)
      ..downed = v.has(PF.downed)
      ..dashing = v.has(PF.dashing)
      ..channeling = v.channel != 0
      ..reviveProgress = clampD(v.reviveProgress / GameConfig.reviveTime, 0, 1)
      ..ring = v.id == c.myId ? 1 : (e.team == c.myTeam ? 2 : 3)
      ..time = time
      ..form = v.has(PF.transformed) && e.hero == Heroes.sylve.index ? 1 : 0
      ..barrier = v.has(PF.barrier)
      ..burnStacks = v.burn
      ..chillStacks = v.chill
      ..silenced = v.has(PF.silenced)
      ..runes = e.hero == Heroes.brann.index || e.hero == Heroes.dombart.index ? v.runes : 0
      ..trophies = e.hero == Heroes.hakon.index ? v.trophies : 0
      ..hpFrac = v.maxHp > 0 ? clampD(v.hp / v.maxHp, 0, 1) : 1
      ..undying = v.undying
      ..charge = v.charge
      ..revealed = v.has(PF.revealed)
      ..dying = 0
      ..spawn = 1;
    _aims[v.id] = v.aim;
    final sp = _spawnAt[v.id];
    if (sp != null) {
      final k = (time - sp) / 0.6;
      if (k >= 1) {
        _spawnAt.remove(v.id);
      } else {
        hv.spawn = clampD(k, 0, 1);
      }
    }
    if (v.has(PF.stealth)) hv.opacity = 0.42;
    if (v.has(PF.inBush) && !enemy) hv.opacity = math.min(hv.opacity, 0.75);
    // Wind-up of a telegraphed spell: the caster flashes (and enemies show
    // where it will go).
    // (A basic attack's short wind-up is just the swing: no flash.)
    if (v.windingUp && v.castSlot != 0) {
      hv.hitFlash = math.max(hv.hitFlash, 0.55 + 0.45 * math.sin(time * 38).abs());
      if (enemy) _windupLine(canvas, v, e.hero);
    }
    if (enemy && v.has(PF.stealth)) _stealthShimmer(canvas, v);
    if (v.airborne) {
      // Thrown: ground shadow, hero lifted and slightly bigger.
      _paint
        ..color = const Color(0x55000000)
        ..shader = null;
      canvas.drawOval(Rect.fromCenter(center: Offset(v.x, v.y + 6), width: 44, height: 20), _paint);
      canvas.save();
      canvas.translate(v.x, v.y - 26);
      canvas.scale(1.18 * kHeroArtScale);
      HeroArt.paint(canvas, 0, 0, hv);
      canvas.restore();
      return;
    }
    _heroArt(canvas, v.x, v.y, hv);
  }

  static void _heroArt(Canvas canvas, double x, double y, HeroVisual hv) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(kHeroArtScale);
    HeroArt.paint(canvas, 0, 0, hv);
    canvas.restore();
  }

  /// Enemy preparing a telegraphed spell: its line on the ground.
  void _windupLine(Canvas canvas, PlayerView v, int hero) {
    final h = Heroes.byIndex(hero);
    final spell = switch (v.castSlot) {
      1 => h.spell1,
      2 => h.spell2,
      3 => h.ultimate,
      5 => h.spell3,
      _ => null,
    };
    if (spell == null || spell.range <= 0) return;
    final dx = math.cos(v.aim), dy = math.sin(v.aim);
    final len = spell.aim == AimShape.line ? spell.range : math.min(spell.range, 420.0);
    final hw = math.max(spell.radius, 14.0);
    canvas.save();
    canvas.translate(v.x, v.y);
    canvas.rotate(math.atan2(dy, dx));
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(0, -hw, len, hw * 2), Radius.circular(hw));
    _paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = TeamColors.enemy.withOpacity(0.16);
    canvas.drawRRect(r, _paint);
    _stroke
      ..strokeWidth = 2
      ..color = TeamColors.enemy.withOpacity(0.7);
    canvas.drawRRect(r, _stroke);
    canvas.restore();
  }

  /// A stealthed enemy close enough to be seen: heat-haze shimmer.
  void _stealthShimmer(Canvas canvas, PlayerView v) {
    final c0 = Offset(v.x, v.y - 22);
    for (var k = 0; k < 3; k++) {
      final a = time * (2.2 + k * 0.7) + k * 2.1;
      _stroke
        ..strokeWidth = 2.2 - k * 0.5
        ..strokeCap = StrokeCap.round
        ..color = Color.fromRGBO(200, 235, 255, 0.55 - k * 0.12);
      canvas.drawArc(Rect.fromCenter(center: c0, width: 64 - k * 10, height: 84 - k * 12), a, 1.1, false, _stroke);
    }
    _stroke.strokeCap = StrokeCap.butt;
    final t = (time * 1.6) % 1.0;
    _stroke
      ..strokeWidth = 1.5
      ..color = Color.fromRGBO(220, 245, 255, 0.5 * (1 - t));
    canvas.drawOval(Rect.fromCenter(center: Offset(v.x, v.y), width: 50 + t * 30, height: 22 + t * 12), _stroke);
  }

  void _drawReveal(Canvas canvas, RevealView z) {
    final a = clampD(z.remaining, 0, 1);
    if (z.kind == 1) {
      // echo probe trail: faint glow only (the fog lifts around it)
      _paint
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.radial(Offset(z.x, z.y), z.r,
            [Color.fromRGBO(101, 246, 255, 0.07 * a), const Color(0x0065F6FF)]);
      canvas.drawCircle(Offset(z.x, z.y), z.r, _paint);
      _paint.shader = null;
      return;
    }
    final pulse = 0.5 + 0.5 * math.sin(time * 3);
    _paint
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.radial(Offset(z.x, z.y), z.r, [
        const Color(0x0065F6FF),
        Color.fromRGBO(101, 246, 255, 0.10 * a),
        Color.fromRGBO(101, 246, 255, (0.22 + 0.1 * pulse) * a),
      ], [0, 0.82, 1]);
    canvas.drawCircle(Offset(z.x, z.y), z.r, _paint);
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Color.fromRGBO(140, 250, 255, 0.55 * a);
    canvas.drawCircle(Offset(z.x, z.y), z.r, _paint);
    _paint.style = PaintingStyle.fill;
  }

  PlayerView _decoyView(DecoyView d) => PlayerView()
    ..id = d.owner
    ..x = d.x
    ..y = d.y
    ..aim = math.atan2(d.dirY, d.dirX)
    ..hp = d.hp
    ..maxHp = d.maxHp
    ..augCount = d.aug
    ..flags = PF.alive;

  /// Mirage: to enemies a double is indistinguishable from Vesper.
  void _drawDecoy(Canvas canvas, DecoyView d) {
    final e = s.entry(d.owner);
    if (e == null) return;
    final mine = e.team == c.myTeam;
    final moving = d.speed > 0;
    final hv = _hv
      ..heroIndex = e.hero
      ..aim = math.atan2(d.dirY, d.dirX)
      ..idleT = -1
      ..empowered = false
      ..mirror = !mine && _myTeamHeroes.contains(e.hero)
      ..walkPhase = moving ? time * 10 + d.id : 0
      ..moveAmount = moving ? 1 : 0
      ..castTime = 99
      ..castSlot = -1
      ..hitFlash = 0
      ..opacity = mine ? 0.5 : 1
      ..frozen = false
      ..stunned = false
      ..rooted = false
      ..slowed = false
      ..buffed = false
      ..marked = false
      ..downed = false
      ..dashing = false
      ..channeling = false
      ..reviveProgress = 0
      ..ring = mine ? 2 : 3
      ..time = time
      ..form = 0
      ..barrier = false
      ..burnStacks = 0
      ..chillStacks = 0
      ..silenced = false
      ..runes = 0
      ..trophies = 0
      ..hpFrac = 1
      ..undying = false
      ..charge = 0
      ..revealed = false;
    _heroArt(canvas, d.x, d.y, hv);
  }

  static final _smokePaint = Paint();

  /// Nuée d'ombre: drifting puffs over everything inside.
  void _drawSmoke(Canvas canvas, AreaView a, bool inside) {
    final life = a.duration - a.remaining;
    final fadeIn = clampD(life / 0.5, 0, 1);
    final fadeOut = clampD(a.remaining / 0.8, 0, 1);
    final k = fadeIn * fadeOut * (inside ? 0.55 : 1.0);
    if (k <= 0) return;
    final r = a.radius;
    // base veil
    _smokePaint.shader = ui.Gradient.radial(Offset(a.x, a.y), r * 1.05, [
      Color.fromRGBO(26, 20, 30, 0.80 * k),
      Color.fromRGBO(30, 22, 34, 0.72 * k),
      Color.fromRGBO(30, 22, 34, 0.0),
    ], const [0, 0.78, 1]);
    canvas.drawCircle(Offset(a.x, a.y), r * 1.05, _smokePaint);
    // drifting puffs
    for (var i = 0; i < 14; i++) {
      final seed = a.id * 31 + i * 17;
      final ang = (seed % 628) / 100 + time * (0.05 + (i % 3) * 0.03) * (i.isEven ? 1 : -1);
      final dd = r * (0.15 + ((seed * 7) % 70) / 100);
      final px = a.x + math.cos(ang) * dd, py = a.y + math.sin(ang) * dd;
      final pr = r * (0.28 + ((seed * 13) % 20) / 100);
      final tint = i % 4 == 0 ? const Color(0xFF5A2A48) : const Color(0xFF2E2634);
      _smokePaint.shader = ui.Gradient.radial(Offset(px, py), pr, [
        tint.withOpacity(0.45 * k),
        tint.withOpacity(0.0),
      ]);
      canvas.drawCircle(Offset(px, py), pr, _smokePaint);
    }
    _smokePaint.shader = null;
  }

  void _channelRing(Canvas canvas, PlayerView v) {
    const r = 40.0;
    _stroke
      ..strokeWidth = 5
      ..color = const Color(0x55000000);
    canvas.drawCircle(Offset(v.x, v.y), r, _stroke);
    _stroke.color = v.channel == Channel.potion
        ? const Color(0xFFFF6B8A)
        : (v.channel == Channel.runestone
            ? const Color(0xFF5CF2E6)
            : (v.channel == Channel.recall ? const Color(0xFF8FD8FF) : const Color(0xFFFFD45C)));
    canvas.drawArc(Rect.fromCircle(center: Offset(v.x, v.y), radius: r), -math.pi / 2,
        math.pi * 2 * v.channelProgress, false, _stroke);
  }

  /// When each echo was first seen (its owner's portrait shows for 20 s).
  final Map<int, double> _echoSeen = {};

  /// Echo of a fallen hero: their portrait above it for a while, and a blue
  /// "RALLIER" marker when it is a teammate's (stand 2 s on it to bring them
  /// back, once per match). While I stand on it: a filling ring and
  /// "RALLIEMENT…" (or "DESTRUCTION…" when I break a foe's echo).
  void _echoMarker(Canvas canvas, LootView l) {
    final seen = _echoSeen.putIfAbsent(l.id, () => c.time);
    if (_echoSeen.length > 64) _echoSeen.remove(_echoSeen.keys.first);
    final owner = l.owner >= 0 ? s.entry(l.owner) : null;
    final ally = owner != null && owner.team == c.myTeam && l.owner != c.myId && !c.ralliedIds.contains(l.owner);
    final bob = math.sin(time * 2.4 + l.id) * 3;
    if (l.id == c.rallyEcho) {
      final col = c.rallyDeny ? TeamColors.enemy : TeamColors.ally;
      final o = Offset(l.x, l.y + 4);
      _stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.butt
        ..color = const Color(0x66000000);
      canvas.drawCircle(o, 40, _stroke);
      _stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = col;
      canvas.drawArc(Rect.fromCircle(center: o, radius: 40), -math.pi / 2, math.pi * 2 * c.rallyProgress, false, _stroke);
      _stroke.strokeCap = StrokeCap.butt;
      final tp = _label(c.rallyDeny ? 'DESTRUCTION…' : 'RALLIEMENT…', 13, c.rallyDeny ? TeamColors.enemyLight : TeamColors.ally);
      tp.paint(canvas, Offset(l.x - tp.width / 2, l.y - 84 + bob));
    } else if (ally) {
      final pulse = 0.5 + 0.5 * math.sin(time * 4);
      _stroke
        ..strokeWidth = 3
        ..color = TeamColors.ally.withOpacity(0.55 + 0.35 * pulse);
      canvas.drawCircle(Offset(l.x, l.y + 4), 34 + 4 * pulse, _stroke);
      final tp = _label('RALLIER', 12, TeamColors.ally);
      tp.paint(canvas, Offset(l.x - tp.width / 2, l.y - 82 + bob));
    }
    if (owner != null && (ally || c.time - seen < 20)) {
      PortraitCache.medallion(canvas, Offset(l.x, l.y - 52 + bob), 12, owner.hero,
          ally ? TeamColors.ally : (owner.team == c.myTeam ? TeamColors.self : TeamColors.enemy),
          ringWidth: 2);
    }
  }

  static final Map<int, Paint> _beamPaints = {};
  static final Paint _beamGlow = Paint();

  /// Light beam over a drop, coloured by rarity (orbs violet, echoes cyan).
  void _lootBeam(Canvas canvas, LootView l) {
    int col;
    var tall = 1.0;
    switch (l.kind) {
      case LootDrop.item:
        final it = l.index >= 0 && l.index < Items.all.length ? Items.byIndex(l.index) : null;
        if (it == null) return;
        if (it.isAugment) {
          col = 0xFFFFC94D;
          tall = 1.25;
        } else {
          col = switch (it.rarity) {
            Rarity.common => 0xFFE8E8E8,
            Rarity.rare => 0xFF5AB4FF,
            Rarity.epic => 0xFFC77DFF,
          };
          tall = switch (it.rarity) { Rarity.common => 0.7, Rarity.rare => 1.0, Rarity.epic => 1.3 };
        }
      case LootDrop.orb:
        col = 0xFFB46CFF;
        tall = 0.9;
      case LootDrop.gold:
        col = 0xFFFFC94D;
        tall = 0.6;
      case LootDrop.echo:
        col = 0xFF7FE3FF;
        tall = 1.3;
      default:
        return;
    }
    final seed = l.id * 0.37;
    final k = 0.5 + 0.5 * math.sin(time * 3 + seed);
    final pulse = 1 + 0.3 * k; // gentle 1.3x pulse
    // beam (cached unit gradient, scaled)
    final beam = _beamPaints.putIfAbsent(
        col,
        () => Paint()
          ..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, -1),
              [Color(col).withOpacity(0.42), Color(col).withOpacity(0.0)]));
    final hgt = 120.0 * tall;
    canvas.save();
    canvas.translate(l.x, l.y + 4);
    canvas.scale(1, hgt);
    canvas.drawRect(Rect.fromLTWH(-7 * pulse, -1, 14 * pulse, 1), beam);
    canvas.restore();
    // ground glow
    _beamGlow.color = Color(col).withOpacity(0.16 + 0.14 * k);
    canvas.drawOval(Rect.fromCenter(center: Offset(l.x, l.y + 4), width: 34 * pulse, height: 14 * pulse), _beamGlow);
  }

  /// Augment orb pile on the ground (violet, floating).
  /// Gold pile: a few stacked coins with a glint.
  void _drawGoldPile(Canvas canvas, double x, double y, int amount, int seed) {
    final n = (amount / 12).clamp(2, 6).round();
    Fx.blurOval(canvas, Rect.fromCenter(center: Offset(x, y + 6), width: 30, height: 10), 3, 0x000000, 0x55 / 255);
    for (var k = 0; k < n; k++) {
      final a = seed * 2.3 + k * 2.1;
      final ox = math.cos(a) * (k == 0 ? 0 : 7 + (k % 2) * 3);
      final oy = math.sin(a) * (k == 0 ? 0 : 4) - k * 1.6;
      final c0 = Offset(x + ox, y + oy);
      final r = Rect.fromCenter(center: c0, width: 15, height: 9);
      _paint.color = const Color(0xFF7A4E0E);
      canvas.drawOval(r.shift(const Offset(0, 2)), _paint);
      _paint.shader = ui.Gradient.linear(r.topLeft, r.bottomRight,
          const [Color(0xFFFFF1B8), Color(0xFFF2B53A), Color(0xFFB07818)], [0, 0.5, 1]);
      canvas.drawOval(r, _paint);
      _paint.shader = null;
    }
    final glint = 0.5 + 0.5 * math.sin(time * 4 + seed);
    _paint
      ..color = Color.fromRGBO(255, 250, 220, 0.5 + 0.5 * glint)
      ..blendMode = BlendMode.plus;
    canvas.drawCircle(Offset(x + 3, y - n * 1.6 - 2), 1.6 + glint * 1.4, _paint);
    _paint.blendMode = BlendMode.srcOver;
  }

  void _drawAugOrb(Canvas canvas, double x, double y, int amount, int seed) {
    final n = amount.clamp(1, 3);
    for (var k = 0; k < n; k++) {
      final a = seed * 1.7 + k * math.pi * 2 / n + time * 0.8;
      final ox = n == 1 ? 0.0 : math.cos(a) * 9;
      final oy = (n == 1 ? 0.0 : math.sin(a) * 6) + math.sin(time * 3 + k + seed) * 3 - 6;
      final c0 = Offset(x + ox, y + oy);
      Fx.blurOval(canvas, Rect.fromCenter(center: Offset(x + ox, y + 8), width: 14, height: 6), 3, 0x000000, 0x55 / 255);
      _paint
        ..shader = ui.Gradient.radial(c0, 22, [const Color(0x88B46CFF), const Color(0x00B46CFF)])
        ..blendMode = BlendMode.plus;
      canvas.drawCircle(c0, 22, _paint);
      _paint
        ..blendMode = BlendMode.srcOver
        ..shader = ui.Gradient.radial(c0 + const Offset(-2, -2), 8,
            [const Color(0xFFFFFFFF), const Color(0xFFC88CFF), const Color(0xFF4A1E80)], [0, 0.45, 1]);
      canvas.drawCircle(c0, 7, _paint);
      _paint.shader = null;
    }
  }

  static final Paint _telFill = Paint();
  static final Paint _telEdge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  static final Paint _telInner = Paint()..color = const Color.fromRGBO(255, 80, 40, 0.28);

  void _drawMonsterTelegraph(Canvas canvas, MonsterView m) {
    final def = m.def;
    final total = def.specialWindup <= 0 ? 1.0 : def.specialWindup;
    final prog = clampD(1 - m.specialWindup / total, 0, 1);
    final fill = _telFill..color = Color.fromRGBO(255, 60, 40, 0.10 + 0.12 * prog);
    final edge = _telEdge..color = Color.fromRGBO(255, 90, 60, 0.55 + 0.4 * prog);
    final inner = _telInner;
    if (def.attack == MonsterAttack.ranged) {
      // Wyrm breath: cone toward the target point.
      final a = math.atan2(m.specialY - m.y, m.specialX - m.x);
      const half = 75 * math.pi / 180 / 2;
      final r = def.specialRadius;
      final rect = Rect.fromCircle(center: Offset(m.x, m.y), radius: r);
      final path = Path()
        ..moveTo(m.x, m.y)
        ..arcTo(rect, a - half, half * 2, false)
        ..close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
      final ri = Rect.fromCircle(center: Offset(m.x, m.y), radius: r * prog);
      canvas.drawPath(
          Path()
            ..moveTo(m.x, m.y)
            ..arcTo(ri, a - half, half * 2, false)
            ..close(),
          inner);
    } else {
      final c0 = Offset(m.specialX, m.specialY);
      canvas.drawCircle(c0, def.specialRadius, fill);
      canvas.drawCircle(c0, def.specialRadius, edge);
      canvas.drawCircle(c0, def.specialRadius * prog, inner);
    }
  }

  /// Monster bar: epics above with their name; small creatures get a slim
  /// bar under their feet (never over the heroes' bars) and their name only
  /// when targeted or fighting me.
  void _drawMonsterBar(Canvas canvas, MonsterView m) {
    final def = m.def;
    if (m.team >= 0 || def.isStructure || def.isMinion) {
      _drawUnitBar(canvas, m);
      return;
    }
    final epic = def.epic;
    final tagged = m.id + MatchController.monsterTag;
    final focus = m.target == c.myId || c.lockedId == tagged || c.autoTargetId == tagged;
    final w = epic ? 130.0 : (def.radius > 30 ? 60.0 : 46.0);
    final h = epic ? 9.0 : 5.5;
    final x = m.x - w / 2;
    final y = epic ? m.y - def.radius * kMonsterArtScale - 40 : m.y + def.radius * 0.6 * kMonsterArtScale + 10;
    _paint.color = const Color(0xCC0B0F14);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, y - 2, w + 4, h + 4), const Radius.circular(4)), _paint);
    _paint.color = epic ? const Color(0xFFE0603A) : const Color(0xFFE8A93A);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w * clampD(m.hp / m.maxHp, 0, 1), h), const Radius.circular(3)),
        _paint);
    if (epic) {
      final tp = _label(def.name.toUpperCase(), 13, const Color(0xFFFFC58A));
      tp.paint(canvas, Offset(m.x - tp.width / 2, y - tp.height - 2));
    } else if (focus) {
      final tp = _label(def.name, 10, const Color(0xFFF0D7A8), bold: false);
      tp.paint(canvas, Offset(m.x - tp.width / 2, y + h + 2));
    }
  }

  /// Jungle camp ground: trampled den with claw marks, and the respawn timer
  /// when the camp is empty.
  // camp types: 0 wolves (icy blue), 1 golem (green), 2 wisps (cyan)
  static const List<Color> _ringCols = [Color(0xFF8FF0A8), Color(0xFFA9CCFF), Color(0xFFFFB86B)];
  // epic lairs: 0 colossus (amber), 1 wyrm (violet)
  static const List<Color> _lairCols = [Color(0xFFFFB24A), Color(0xFFC07CFF)];

  /// Ground ring around a camp / lair: soft glow + solid line (alive), or
  /// dim dashes (empty / waiting).
  void _campRing(Canvas canvas, double x, double y, double r, Color col, bool empty) {
    final o = Offset(x, y);
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (empty) {
      _paint
        ..strokeWidth = 2.5
        ..color = const Color(0x55FFFFFF);
      // the 16 dashes: one cached path per radius
      final dashes = _ringDashes[r] ??= () {
        final p = Path();
        final rect = Rect.fromCircle(center: Offset.zero, radius: r);
        for (var k = 0; k < 32; k += 2) {
          p.addArc(rect, k * math.pi / 16, math.pi / 16);
        }
        return p;
      }();
      canvas.save();
      canvas.translate(x, y);
      canvas.drawPath(dashes, _paint);
      canvas.restore();
    } else {
      final pulse = 0.5 + 0.5 * math.sin(time * 2.2 + x * 0.01);
      _paint
        ..strokeWidth = 12
        ..color = col.withOpacity(0.10 + 0.06 * pulse);
      canvas.drawCircle(o, r, _paint);
      _paint
        ..strokeWidth = 3.5
        ..color = col.withOpacity(0.75);
      canvas.drawCircle(o, r, _paint);
    }
    _paint
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.butt;
  }

  static final Map<double, Path> _ringDashes = {};
  static Sprite? _denSprite;
  static final Paint _denPaint = Paint()..filterQuality = FilterQuality.low;

  void _drawCampDen(Canvas canvas, CampSpot cp, int timer) {
    const r = 120.0;
    final empty = timer > 0;
    // Den ground (dark patch + claw marks): one sprite, turned per camp.
    final den = _denSprite ??= Sprite.bake(const Rect.fromLTRB(-r, -r, r, r), (cv) {
      final p = Paint()
        ..shader = ui.Gradient.radial(Offset.zero, r, [
          const Color(0x40281A0E),
          const Color(0x30281A0E),
          const Color(0x00281A0E),
        ], [0, 0.7, 1]);
      cv.drawCircle(Offset.zero, r, p);
      p
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3
        ..color = const Color(0x55120B06);
      for (var k = 0; k < 4; k++) {
        final a = k * math.pi / 2;
        final cx = math.cos(a) * r * 0.78, cy = math.sin(a) * r * 0.78;
        for (var j = -1; j <= 1; j++) {
          final ox = -math.sin(a) * j * 6, oy = math.cos(a) * j * 6;
          cv.drawLine(Offset(cx + ox - math.cos(a) * 10, cy + oy - math.sin(a) * 10),
              Offset(cx + ox + math.cos(a) * 10, cy + oy + math.sin(a) * 10), p);
        }
      }
    });
    canvas.save();
    canvas.translate(cp.x, cp.y);
    canvas.rotate(cp.id * 0.7);
    den.draw(canvas, _denPaint);
    canvas.restore();
    // Camp boundary: a clear ring in the camp's colour (dim dashes when empty)
    // so a camp is never missed.
    // Colour by jungle ring: green (weak, near the bases), blue, amber
    // (strong, near the drake).
    final map = s.map;
    final ringR = map.bases.isEmpty
        ? map.width / 2 - GameConfig.baseEdgeMargin
        : dist(map.bases[0].x, map.bases[0].y, map.centerX, map.centerY);
    final ring = Monsters.ringOf(dist(cp.x, cp.y, map.centerX, map.centerY), ringR);
    _campRing(canvas, cp.x, cp.y, r * 1.1, _ringCols[ring], empty);
    _paint
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.butt;
    if (empty) {
      final name = cp.type < Monsters.campNames.length ? Monsters.campNames[cp.type] : '';
      final t1 = _label('${timer}s', 18, const Color(0xCCF0D7A8));
      final t2 = _label(name, 10, const Color(0x99F0D7A8), bold: false);
      final hw = math.max(t1.width, t2.width) / 2;
      final ly = cp.y +
          _clearOfJoystick(cp.x - hw, cp.y - t1.height / 2, cp.x + hw, cp.y + t1.height / 2 + t2.height);
      t1.paint(canvas, Offset(cp.x - t1.width / 2, ly - t1.height / 2));
      t2.paint(canvas, Offset(cp.x - t2.width / 2, ly + t1.height / 2));
    }
  }

  static final Map<String, BakedText> _nameCache = {};

  /// Text images: pixels per world unit, and the world position of a whole
  /// device pixel (set by [render]).
  double _textRes = 1, _textOx = 0, _textOy = 0;

  BakedText _label(String text, double size, Color color, {bool bold = true}) {
    final key = '$text|$size|${color.value}|$bold|$_textRes';
    final hit = _nameCache[key];
    if (hit != null) {
      return hit
        ..originX = _textOx
        ..originY = _textOy;
    }
    if (_nameCache.length > 400) {
      for (final b in _nameCache.values) {
        b.dispose();
      }
      _nameCache.clear();
    }
    const shadows = [Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1))];
    final style = TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.w800 : FontWeight.w600);
    final BakedText bt;
    if (BakedText.volatile(text)) {
      bt = BakedText.run(text, 'world|$size|${color.value}|$bold', style, shadows, pad: 9, res: _textRes);
    } else {
      final tp = TextPainter(
        text: TextSpan(text: text, style: style.copyWith(shadows: shadows)),
        textDirection: TextDirection.ltr,
      )..layout();
      bt = BakedText(tp, pad: 9, res: _textRes);
    }
    return _nameCache[key] = bt
      ..originX = _textOx
      ..originY = _textOy;
  }

  static final Path _augGem = Path()
    ..moveTo(4, -5)
    ..lineTo(8, 0)
    ..lineTo(4, 5)
    ..lineTo(0, 0)
    ..close();

  static final Float32List _tickPts = Float32List(160);
  static final Paint _tickPaint = Paint()
    ..color = const Color(0x66000000)
    ..strokeWidth = 1
    ..strokeCap = StrokeCap.butt;

  void _drawBars(Canvas canvas, PlayerView v) {
    if (!v.has(PF.alive)) return;
    final e = s.entry(v.id);
    if (e == null) return;
    final isMe = v.id == c.myId;
    final ally = e.team == c.myTeam;
    const w = 76.0, h = 9.0;
    final x = v.x - w / 2, y = v.y - 58 - kHeadLift;
    final maxHp = v.has(PF.downed) ? GameConfig.downedHp : v.maxHp;
    final total = maxHp + math.max(v.maxShield, v.shield);
    final team = isMe ? TeamColors.self : (ally ? TeamColors.ally : TeamColors.enemy);
    _paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = const Color(0xCC0B0F14);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, y - 2, w + 4, h + 4), const Radius.circular(4)), _paint);
    final hpW = w * clampD(v.hp, 0, maxHp) / total;
    _paint.color = v.has(PF.downed) ? TeamColors.downed : team;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, hpW, h), const Radius.circular(3)), _paint);
    if (v.shield > 0) {
      final shW = w * clampD(v.shield, 0, total - maxHp) / total;
      _paint.color = const Color(0xFFE8F1FF);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + hpW, y, shW, h), const Radius.circular(3)), _paint);
    }
    // Hero medallion (left of the bar): who is this, at a glance.
    const pr = 13.0;
    final lc = Offset(x - pr - 5, y + h / 2 + 1);
    _paint.color = const Color(0xF01A1226);
    canvas.drawCircle(lc, pr + 1.5, _paint);
    PortraitCache.drawRound(canvas, lc, pr, e.hero);
    _stroke
      ..strokeWidth = 2
      ..color = v.flags2 & 3 != 0 ? const Color(0xFFFF9F43) : team;
    canvas.drawCircle(lc, pr + 0.5, _stroke);
    // level chip: big and colour-coded against my level (enemies).
    final myLv = s.predicted.level;
    final diff = v.level - myLv;
    final ring = isMe || ally
        ? const Color(0xFFFFD45C)
        : diff >= 2
            ? const Color(0xFFFF4D4D)
            : diff == 1
                ? const Color(0xFFFF9F43)
                : diff <= -2
                    ? const Color(0xFF7CE08A)
                    : const Color(0xFFFFD45C);
    final lv = lc + const Offset(-pr * 0.85, pr * 0.6);
    _paint.color = const Color(0xF5120C1A);
    canvas.drawCircle(lv, 10.5, _paint);
    _stroke
      ..strokeWidth = 2
      ..color = ring;
    canvas.drawCircle(lv, 10.5, _stroke);
    final lt = _label('${v.level}', 13, diff >= 2 && !ally && !isMe ? const Color(0xFFFFB3B3) : const Color(0xFFFFF2C8));
    lt.paint(canvas, lv - Offset(lt.width / 2, lt.height / 2));
    // ticks every 250 hp
    // (1 unit wide lines, all in one draw)
    var nt = 0;
    for (var k = 250.0; k < maxHp && nt < 40; k += 250) {
      final tx = x + w * k / total + 0.5;
      _tickPts[nt * 4] = tx;
      _tickPts[nt * 4 + 1] = y;
      _tickPts[nt * 4 + 2] = tx;
      _tickPts[nt * 4 + 3] = y + h;
      nt++;
    }
    if (nt > 0) canvas.drawRawPoints(ui.PointMode.lines, Float32List.sublistView(_tickPts, 0, nt * 4), _tickPaint);
    var below = y + h + 2;
    // mana (self and allies)
    if ((isMe || ally) && !v.has(PF.downed)) {
      _paint.color = const Color(0xCC0B0F14);
      canvas.drawRect(Rect.fromLTWH(x - 1, y + h + 1, w + 2, 5), _paint);
      _paint.color = const Color(0xFF3D7BFF);
      canvas.drawRect(Rect.fromLTWH(x, y + h + 2, w * clampD(v.manaFrac, 0, 1), 3), _paint);
      below += 5;
    }
    // Burn / Chill stacks on enemies: three pips each under the bar.
    if (!ally && (v.burn > 0 || v.chill > 0)) {
      var px = x + 4.0;
      for (final (n, col) in [(v.burn, const Color(0xFFFF8A3D)), (v.chill, const Color(0xFF8FE3FF))]) {
        if (n <= 0) continue;
        for (var k = 0; k < 3; k++) {
          _paint.color = const Color(0xCC0B0F14);
          canvas.drawCircle(Offset(px, below + 4), 3.6, _paint);
          _paint.color = k < n ? col : const Color(0x33FFFFFF);
          canvas.drawCircle(Offset(px, below + 4), 2.6, _paint);
          px += 8;
        }
        px += 6;
      }
    }
    var top = y - 2;
    if (!isMe) {
      final tp = _label(e.name, 12, ally ? TeamColors.allyLight : TeamColors.enemyLight);
      tp.paint(canvas, Offset(v.x - tp.width / 2, y - tp.height - 2));
      top = y - tp.height - 2;
      // augments carried: a juicy (and dangerous) target
      if (!ally && v.augCount > 0) {
        final at = _label('${v.augCount}', 11, const Color(0xFFFFC94D));
        final ax = v.x + tp.width / 2 + 6, ay = y - at.height / 2 - 2;
        _paint.color = const Color(0xFFFFC94D);
        canvas.save();
        canvas.translate(ax, ay);
        canvas.drawPath(_augGem, _paint);
        canvas.restore();
        at.paint(canvas, Offset(ax + 10, y - at.height - 2));
      }
    }
    // Bounty: an enemy on a kill streak (2+) is worth more.
    final streak = c.streaks[v.id] ?? 0;
    if (!ally && !isMe && streak >= 2) {
      final bt = _label('PRIME ×$streak', 10, const Color(0xFF2A1A00));
      final bw = bt.width + 12, bh = bt.height + 3;
      final br = Rect.fromCenter(center: Offset(v.x, top - bh / 2 - 3), width: bw, height: bh);
      _paint
        ..shader = null
        ..color = const Color(0xFFFFC94D);
      canvas.drawRRect(RRect.fromRectAndRadius(br, Radius.circular(bh / 2)), _paint);
      bt.paint(canvas, Offset(br.left + 6, br.top + 1.5));
      top = br.top - 2;
    }
    _statusBadge(canvas, v, isMe, Offset(v.x, top - 16));
    if (v.has(PF.downed)) {
      final tp = _label('À TERRE ${v.downedTimer.ceil()}s', 11, const Color(0xFFFFB27A));
      tp.paint(canvas, Offset(v.x - tp.width / 2, v.y + 34 + kHeadLift * 0.6));
    }
  }

  /// Big hard-CC icon above the head (stun, freeze, root, silence), with
  /// the time left as a ring when known (own hero).
  void _statusBadge(Canvas canvas, PlayerView v, bool isMe, Offset at) {
    int kind;
    if (v.has(PF.stunned)) {
      kind = 0;
    } else if (v.has(PF.frozen)) {
      kind = 1;
    } else if (v.has(PF.rooted)) {
      kind = 2;
    } else if (v.has(PF.silenced)) {
      kind = 3;
    } else {
      return;
    }
    const r = 12.0;
    const cols = [Color(0xFFFFD45C), Color(0xFF8FE3FF), Color(0xFF7CE08A), Color(0xFFC79BFF)];
    final col = cols[kind];
    _paint
      ..shader = null
      ..color = const Color(0xE60B0F14);
    canvas.drawCircle(at, r + 2, _paint);
    double? frac;
    if (isMe) {
      final me = s.predicted;
      final left = switch (kind) {
        0 => me.stunTimer,
        1 => me.freezeTimer,
        2 => me.rootTimer,
        _ => me.silenceTimer,
      };
      final tot = _ccTotal[kind] = math.max(_ccTotal[kind] ?? 0, left);
      frac = tot > 0 ? clampD(left / tot, 0, 1) : 0;
      if (left <= 0) _ccTotal.remove(kind);
    }
    _stroke
      ..strokeWidth = 2.4
      ..color = col.withOpacity(frac == null ? 0.55 + 0.35 * math.sin(time * 8).abs() : 0.3);
    canvas.drawCircle(at, r + 1, _stroke);
    if (frac != null) {
      _stroke.color = col;
      canvas.drawArc(Rect.fromCircle(center: at, radius: r + 1), -math.pi / 2, math.pi * 2 * frac, false, _stroke);
    }
    _stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = col;
    _paint.color = col;
    switch (kind) {
      case 0: // stun: three orbiting stars
        for (var k = 0; k < 3; k++) {
          final a = time * 5 + k * math.pi * 2 / 3;
          final p = at + Offset(math.cos(a) * 6, math.sin(a) * 3.5);
          canvas.drawCircle(p, 2.4, _paint);
        }
        canvas.drawCircle(at, 1.6, _paint);
      case 1: // freeze: snowflake
        for (var k = 0; k < 3; k++) {
          final a = k * math.pi / 3;
          final d = Offset(math.cos(a), math.sin(a)) * 7.5;
          canvas.drawLine(at - d, at + d, _stroke);
        }
      case 2: // root: chain links
        canvas.drawOval(Rect.fromCenter(center: at + const Offset(-3.5, 0), width: 9, height: 6), _stroke);
        canvas.drawOval(Rect.fromCenter(center: at + const Offset(3.5, 0), width: 9, height: 6), _stroke);
      default: // silence: crossed-out mouth
        canvas.drawLine(at + const Offset(-6, 0), at + const Offset(6, 0), _stroke);
        canvas.drawLine(at + const Offset(-5, -5), at + const Offset(5, 5), _stroke);
    }
    _stroke.strokeCap = StrokeCap.butt;
  }

  /// Longest remaining time seen per own CC kind (ring scale).
  final Map<int, double> _ccTotal = {};

  // ---------------------------------------------------------------- tutorial

  void _drawTutorialTarget(Canvas canvas) {
    final t = c.tutorial;
    final tx = t?.targetX, ty = t?.targetY;
    if (t == null || tx == null || ty == null) return;
    final time = c.time;
    final pulse = 0.5 + 0.5 * math.sin(time * 4);
    final gold = const Color(0xFFFFD27A);
    // ground ring + light shaft at the target
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = gold.withOpacity(0.5 + 0.4 * pulse);
    canvas.drawCircle(Offset(tx, ty), 46 + 8 * pulse, _paint);
    _paint
      ..strokeWidth = 1.5
      ..color = gold.withOpacity(0.35);
    canvas.drawCircle(Offset(tx, ty), 64 + 10 * (1 - pulse), _paint);
    _paint.style = PaintingStyle.fill;
    final shaft = Rect.fromLTWH(tx - 10, ty - 140, 20, 140);
    _paint.shader = ui.Gradient.linear(shaft.bottomCenter, shaft.topCenter, [gold.withOpacity(0.45), gold.withOpacity(0)]);
    canvas.drawRect(shaft, _paint);
    _paint.shader = null;
    // arrow around the player when the target is far
    final sx = s.selfX, sy = s.selfY;
    final d = dist(sx, sy, tx, ty);
    if (d > 180) {
      final a = math.atan2(ty - sy, tx - sx);
      final r = 78.0 + 6 * pulse;
      final cx = sx + math.cos(a) * r, cy = sy + math.sin(a) * r;
      final path = Path()
        ..moveTo(cx + math.cos(a) * 16, cy + math.sin(a) * 16)
        ..lineTo(cx + math.cos(a + 2.4) * 13, cy + math.sin(a + 2.4) * 13)
        ..lineTo(cx + math.cos(a + math.pi) * 4, cy + math.sin(a + math.pi) * 4)
        ..lineTo(cx + math.cos(a - 2.4) * 13, cy + math.sin(a - 2.4) * 13)
        ..close();
      _paint.color = gold.withOpacity(0.9);
      canvas.drawPath(path, _paint);
    }
  }

  // ---------------------------------------------------------------- aim

  /// Wave front: a soft crescent across the direction plus a faint trail.
  void _drawProbe(Canvas canvas, ProbeView w) {
    final col = w.mine ? const Color(0xFF8CF6FF) : TeamColors.enemyLight;
    final h = Offset(w.x, w.y);
    final dir = Offset(w.dirX, w.dirY);
    final n = Offset(-w.dirY, w.dirX);
    _paint
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(h, h - dir * 380, [col.withOpacity(0.28), col.withOpacity(0)]);
    canvas.drawPath(
        Path()
          ..moveTo(h.dx + n.dx * 30, h.dy + n.dy * 30)
          ..lineTo(h.dx - n.dx * 30, h.dy - n.dy * 30)
          ..lineTo(h.dx - dir.dx * 380, h.dy - dir.dy * 380)
          ..close(),
        _paint);
    _paint.shader = null;
    final a = math.atan2(w.dirY, w.dirX);
    _stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = col.withOpacity(0.18);
    canvas.drawArc(Rect.fromCircle(center: h - dir * 60, radius: 150), a - 0.55, 1.1, false, _stroke);
    _stroke
      ..strokeWidth = 2.2
      ..color = col.withOpacity(0.7);
    canvas.drawArc(Rect.fromCircle(center: h - dir * 60, radius: 150), a - 0.42, 0.84, false, _stroke);
    _stroke.strokeCap = StrokeCap.butt;
  }

  /// Probe travel distance (the wave stops after this).
  static const double _probeRange = 2200;

  void _drawProbeAim(Canvas canvas) {
    final i = c.input;
    final l = math.sqrt(i.probeDX * i.probeDX + i.probeDY * i.probeDY);
    if (l < 1) return;
    final dx = i.probeDX / l, dy = i.probeDY / l;
    final o = Offset(s.selfX, s.selfY);
    _stroke
      ..strokeWidth = 4
      ..color = i.probeCancel ? const Color(0x99FF4D5E) : const Color(0x997FE6FF);
    for (var k = 60.0; k < _probeRange; k += 90) {
      final a = o + Offset(dx, dy) * k;
      canvas.drawLine(a, a + Offset(dx, dy) * 50, _stroke);
    }
    final end = o + Offset(dx, dy) * _probeRange;
    canvas.drawLine(end - Offset(-dy, dx) * 26, end + Offset(-dy, dx) * 26, _stroke);
  }

  void _drawTargets(Canvas canvas) {
    // Lock-on (attack button held): every enemy hero that can be locked
    // lights up; the one the button is slid toward gets the gold ring.
    final att = c.input.attack;
    if (att != null && att.pickOpen) {
      _stroke
        ..strokeWidth = 2
        ..color = const Color(0x80FFD45C);
      for (final id in c.pickerIds) {
        if (id == c.selectingId || id == c.lockedId) continue;
        final p = c.targetPos(id);
        if (p != null) canvas.drawCircle(Offset(p.$1, p.$2), p.$3 + 10, _stroke);
      }
    }
    final lock = c.targetPos(c.lockedId);
    if (lock != null) _targetRing(canvas, lock, TeamColors.enemy, locked: true);
    final sel = c.selectingId >= 0 && c.selectingId != c.lockedId ? c.targetPos(c.selectingId) : null;
    if (sel != null) {
      _targetRing(canvas, sel, const Color(0xFFFFD45C), locked: false);
      // tether from the hero to the candidate
      _stroke
        ..strokeWidth = 2
        ..color = const Color(0x99FFD45C);
      canvas.drawLine(Offset(s.selfX, s.selfY), Offset(sel.$1, sel.$2), _stroke);
    }
    final auto = c.autoTargetId >= 0 && c.autoTargetId != c.lockedId ? c.targetPos(c.autoTargetId) : null;
    if (auto != null && sel == null) {
      _stroke
        ..strokeWidth = 2
        ..color = TeamColors.enemy.withOpacity(0.6);
      final r = auto.$3 + 14;
      for (var k = 0; k < 4; k++) {
        final a = time * 1.5 + k * math.pi / 2;
        canvas.drawArc(Rect.fromCircle(center: Offset(auto.$1, auto.$2), radius: r), a, 0.7, false, _stroke);
      }
    }
  }

  /// Lock ring: solid ring, four inward chevrons, gentle pulse.
  void _targetRing(Canvas canvas, (double, double, double) t, Color color, {required bool locked}) {
    final (x, y, rad) = t;
    final pulse = 0.5 + 0.5 * math.sin(time * 6);
    final r = rad + 12 + pulse * 3;
    final ctr = Offset(x, y);
    _stroke
      ..strokeWidth = locked ? 3 : 2.4
      ..color = color.withOpacity(0.9);
    canvas.drawCircle(ctr, r, _stroke);
    _paint
      ..style = PaintingStyle.fill
      ..shader = null
      ..color = color;
    for (var k = 0; k < 4; k++) {
      final a = k * math.pi / 2 + (locked ? time * 0.8 : 0);
      final o = ctr + Offset(math.cos(a), math.sin(a)) * (r + 9);
      final i = ctr + Offset(math.cos(a), math.sin(a)) * (r + 1);
      final side = Offset(-math.sin(a), math.cos(a)) * 6;
      canvas.drawPath(
          Path()
            ..moveTo(i.dx, i.dy)
            ..lineTo(o.dx + side.dx, o.dy + side.dy)
            ..lineTo(o.dx - side.dx, o.dy - side.dy)
            ..close(),
          _paint);
    }
  }

  static final Paint _aimFill = Paint();
  static final Paint _aimEdge = Paint()..style = PaintingStyle.stroke;
  static final Paint _aimLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  void _drawAim(Canvas canvas) {
    final slot = c.input.heldSlot;
    final me = s.predicted;
    final x = s.selfX, y = s.selfY;
    if (slot == 0 && c.input.top?.slot == 0) {
      // Wild Rift: holding attack shows only the attack range (the target
      // gets its marker), never a skill-shot arrow.
      final basic = me.spellFor(0);
      final r = basic.range * me.rangeMul + (basic.kind == SpellKind.melee ? 20 : 0);
      canvas.drawCircle(
          Offset(x, y),
          r,
          _aimLine
            ..color = const Color(0x598FE3FF)
            ..strokeWidth = 1.6);
      return;
    }
    final aim = c.indicatorAim;
    if (aim == null) return;
    final spell = me.spellFor(slot);
    final cancel = c.input.cancelHover;
    final range = spell.range * me.rangeMul;
    final (ax, ay) = aim;
    final ang = math.atan2(ay, ax);
    final aimLen = math.sqrt(ax * ax + ay * ay);
    // Out of range (auto-aim on a far target): the spell will fall short.
    final reach = spell.kind == SpellKind.melee ? spell.range + 60 : range + spell.radius * 0.5;
    final lead = c.indicatorLead;
    final beyond = spell.needsAim &&
        spell.kind != SpellKind.dash &&
        (spell.targetsPoint
            ? aimLen > range + 2
            : lead != null && dist(x, y, lead.$1, lead.$2) > reach + 30);
    // Wild Rift style: cool blue indicators, red when out of range or about
    // to cancel.
    final base = cancel || beyond ? const Color(0xFFFF4D5E) : const Color(0xFF8FE3FF);
    final pulse = 0.5 + 0.5 * math.sin(time * 6);
    final edge = _aimEdge
      ..color = base.withOpacity(0.9)
      ..strokeWidth = 2.5;
    final fill = _aimFill..shader = null;

    void rangeRing(double r) {
      canvas.drawCircle(Offset(x, y), r, fill..color = base.withOpacity(0.05));
      canvas.drawCircle(
          Offset(x, y),
          r,
          _aimLine
            ..color = base.withOpacity(0.35)
            ..strokeWidth = 1.6);
    }

    void impact(double tx, double ty, double r) {
      fill.shader = ui.Gradient.radial(
          Offset(tx, ty), r, [base.withOpacity(0.10), base.withOpacity(0.30 + 0.1 * pulse)], const [0.0, 1.0]);
      canvas.drawCircle(Offset(tx, ty), r, fill);
      fill.shader = null;
      canvas.drawCircle(Offset(tx, ty), r, edge..strokeWidth = 3);
      canvas.drawCircle(
          Offset(tx, ty),
          r * (0.35 + 0.65 * pulse),
          _aimLine
            ..color = base.withOpacity(0.25 * (1 - pulse))
            ..strokeWidth = 2);
    }

    switch (spell.aim) {
      case AimShape.line:
        final charge = spell.chargeable ? clampD(me.chargeTime / spell.chargeTime, 0, 1) : 0.0;
        final dash = spell.kind == SpellKind.dash;
        final len = dash ? spell.range : range * (1 + charge * spell.chargeRange);
        final hw = dash ? 18.0 : math.max(spell.radius, 12.0) + 3;
        rangeRing(len);
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(ang);
        final rect = Rect.fromLTWH(0, -hw, len, hw * 2);
        final r = RRect.fromRectAndRadius(rect, Radius.circular(hw));
        fill.shader = ui.Gradient.linear(Offset.zero, Offset(len, 0), [base.withOpacity(0.05), base.withOpacity(0.32)]);
        canvas.drawRRect(r, fill);
        fill.shader = null;
        canvas.drawRRect(r, edge..strokeWidth = 2.5);
        // travelling chevrons show the direction
        final chev = _aimLine
          ..color = base.withOpacity(0.55)
          ..strokeWidth = 2.5;
        for (var k = 0; k < 3; k++) {
          final cx = ((time * 260 + k * len / 3) % len);
          final w = math.min(hw * 0.7, 12.0);
          canvas.drawLine(Offset(cx - w, -w), Offset(cx, 0), chev);
          canvas.drawLine(Offset(cx - w, w), Offset(cx, 0), chev);
        }
        if (charge > 0) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, -hw, len * charge, hw * 2), Radius.circular(hw)),
              fill..color = const Color(0x59FFD45C));
        }
        canvas.restore();
        final ex = x + math.cos(ang) * len, ey = y + math.sin(ang) * len;
        if (dash) {
          // landing spot
          impact(ex, ey, 26);
        } else {
          final arrow = Path()
            ..moveTo(ex + math.cos(ang) * 20, ey + math.sin(ang) * 20)
            ..lineTo(ex + math.cos(ang + 2.4) * (hw + 8), ey + math.sin(ang + 2.4) * (hw + 8))
            ..lineTo(ex + math.cos(ang - 2.4) * (hw + 8), ey + math.sin(ang - 2.4) * (hw + 8))
            ..close();
          canvas.drawPath(arrow, fill..color = base.withOpacity(0.85));
        }
      case AimShape.circle:
        rangeRing(range);
        // the impact is where the spell lands (clamped to the range)
        final k = aimLen > range && aimLen > 0 ? range / aimLen : 1.0;
        final tx = x + ax * k, ty = y + ay * k;
        canvas.drawLine(
            Offset(x, y),
            Offset(tx, ty),
            _aimLine
              ..color = base.withOpacity(0.35)
              ..strokeWidth = 2);
        final rr = spell.kind == SpellKind.blink ? 30.0 : math.max(spell.radius, 30.0);
        impact(tx, ty, rr);
        if (beyond) {
          // where it was meant to go
          _drawDashedCircle(canvas, x + ax, y + ay, rr, base.withOpacity(0.5));
        }
      case AimShape.cone:
        final r = spell.kind == SpellKind.melee ? spell.range + 20 : range;
        rangeRing(r);
        final rect = Rect.fromCircle(center: Offset(x, y), radius: r);
        final p = Path()
          ..moveTo(x, y)
          ..arcTo(rect, ang - spell.angle / 2, spell.angle, false)
          ..close();
        fill.shader =
            ui.Gradient.radial(Offset(x, y), r, [base.withOpacity(0.06), base.withOpacity(0.30 + 0.08 * pulse)]);
        canvas.drawPath(p, fill);
        fill.shader = null;
        canvas.drawPath(p, edge..strokeWidth = 2.5);
      case AimShape.wall:
        rangeRing(range);
        final k = aimLen > range && aimLen > 0 ? range / aimLen : 1.0;
        final tx = x + ax * k, ty = y + ay * k;
        final px = -math.sin(ang), py = math.cos(ang);
        final half = spell.length / 2;
        canvas.drawLine(
            Offset(tx - px * half, ty - py * half),
            Offset(tx + px * half, ty + py * half),
            _aimLine
              ..color = base.withOpacity(0.45)
              ..strokeWidth = spell.radius * 2);
        canvas.drawLine(Offset(tx - px * half, ty - py * half), Offset(tx + px * half, ty + py * half),
            edge..strokeWidth = 2);
      case AimShape.self:
        impact(x, y, math.max(spell.radius, 60.0));
    }

    // Auto-aim lead: where the shot is aimed ahead of a moving target.
    if (lead != null && spell.speed > 0 && !cancel) {
      final (tx, ty, px, py) = lead;
      if (dist2(tx, ty, px, py) > 14 * 14) {
        _aimLine
          ..color = const Color(0xB3FFE08A)
          ..strokeWidth = 2;
        final d = dist(tx, ty, px, py);
        final ux = (px - tx) / d, uy = (py - ty) / d;
        for (var k = 0.0; k < d - 6; k += 14) {
          final e = math.min(d - 6, k + 7);
          canvas.drawLine(Offset(tx + ux * k, ty + uy * k), Offset(tx + ux * e, ty + uy * e), _aimLine);
        }
        canvas.drawCircle(Offset(px, py), 7, _aimLine);
        canvas.drawCircle(Offset(px, py), 2.5, fill..color = const Color(0xFFFFE08A));
      }
    }
  }

  void _drawDashedCircle(Canvas canvas, double x, double y, double r, Color color) {
    _aimLine
      ..color = color
      ..strokeWidth = 2;
    const seg = 16;
    final rect = Rect.fromCircle(center: Offset(x, y), radius: r);
    for (var i = 0; i < seg; i++) {
      canvas.drawArc(rect, i * math.pi * 2 / seg, math.pi / seg, false, _aimLine);
    }
  }


  // ---------------------------------------------------------------- 5v5

  /// Jungle art per monster kind: (MonsterArt type, scale).
  static final Map<int, (int, double)> _artOf = {};
  static (int, double) _monsterArt(MonsterDef d) {
    final i = Monsters.all.indexOf(d);
    if (i >= 0 && i <= 5) return (i, 1);
    return _artOf[i] ??= () {
      final t = d == Monsters.tideSpirit || d == Monsters.shardling
          ? 3
          : d == Monsters.stilt || d == Monsters.duskWolf
              ? 0
              : d == Monsters.stiltMother || d == Monsters.duskAlpha
                  ? 1
                  : d == Monsters.riftColossus
                      ? 4
                      : d.epic
                          ? 5
                          : 2;
      return (t, d.radius / MonsterArt.radius[t]);
    }();
  }

  int _teamRgb(int team) => team < 0 ? 0xB08CFF : (team == c.myTeam ? BaseArt.ownRgb : _enemyRgb);

  /// A lane minion, a structure or a ram.
  void _drawUnit(Canvas canvas, MonsterView m, _Track? tr, double atk) {
    final def = m.def;
    final rgb = _teamRgb(m.team);
    final hit = math.max(m.hitFlash, tr?.flash ?? 0);
    final frac = clampD(m.hp / m.maxHp, 0, 1);
    if (def == Monsters.nexus) {
      final snap = s.latest;
      final sh = snap == null || m.team < 0 || m.team >= snap.nexusShield.length ? 0.0 : snap.nexusShield[m.team];
      MobaArt.nexus(canvas, m.x, m.y, rgb, time, hp: frac, shield: clampD(sh / (def.hp * 0.5), 0, 1), hit: hit);
      return;
    }
    if (def.isStructure) {
      MobaArt.turret(canvas, m.x, m.y, rgb, time, hp: frac, disarmed: m.disarmed, hit: hit, shooting: m.target >= 0);
      return;
    }
    final kind = def == Monsters.minionCaster
        ? 1
        : def == Monsters.minionSiege
            ? 2
            : def == Monsters.minionSuper
                ? 3
                : def == Monsters.allyRam || def == Monsters.ruinRam
                    ? 4
                    : 0;
    MobaArt.minion(canvas, kind, m.x, m.y, m.aim, time, rgb,
        walk: tr?.walk ?? 0, move: tr?.move ?? 0, attack: atk, hit: hit);
  }

  /// Rubble where a turret stood (no structure on its spot any more).
  void _drawRubble(Canvas canvas, Rect cull) {
    for (final t in s.map.towers) {
      if (!cull.inflate(120).contains(Offset(t.x, t.y))) continue;
      var standing = false;
      for (final m in s.monsters) {
        if (m.def.isStructure && (m.x - t.x).abs() < 8 && (m.y - t.y).abs() < 8) {
          standing = true;
          break;
        }
      }
      if (!standing && t.kind != TowerKind.nexus) MobaArt.rubble(canvas, t.x, t.y, _teamRgb(t.team));
    }
  }

  /// Enemy turret reach when I come close (red when it aims at me).
  void _drawTurretRanges(Canvas canvas) {
    if (!s.alive) return;
    for (final m in s.monsters) {
      if (!m.def.isStructure || m.team < 0 || m.team == c.myTeam || !m.def.attacks || m.disarmed) continue;
      final r = m.def.range;
      final d = dist(s.selfX, s.selfY, m.x, m.y);
      final a = clampD((r + 320 - d) / 240, 0, 1);
      MobaArt.range(canvas, m.x, m.y, r, _enemyRgb, a, time, onMe: m.target == c.myId);
    }
  }

  /// Unit bars: slim team-coloured bars over minions; turrets get a wide one
  /// split by the plates left, the nexus its shield.
  void _drawUnitBar(Canvas canvas, MonsterView m) {
    final def = m.def;
    final ally = m.team == c.myTeam;
    final col = m.team < 0 ? const Color(0xFFE0603A) : (ally ? const Color(0xFF5FB8FF) : const Color(0xFFFF5A4E));
    final frac = clampD(m.hp / m.maxHp, 0, 1);
    final structure = def.isStructure;
    final nexus = def == Monsters.nexus;
    final big = structure || def == Monsters.allyRam || def == Monsters.ruinRam;
    final w = nexus ? 200.0 : (structure ? 160.0 : (big ? 90.0 : (def == Monsters.minionSuper || def == Monsters.minionSiege ? 56.0 : 46.0)));
    final h = structure ? 13.0 : 5.0;
    final x = m.x - w / 2;
    final y = nexus
        ? m.y - MobaArt.nexusHeight - 30
        : structure
            ? m.y - MobaArt.turretHeight - 28
            : m.y - def.radius * (def.isMinion && !big ? 1.2 * MobaArt.minionScale : 1.2) - 16;
    _paint.color = const Color(0xCC0B0F14);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, y - 2, w + 4, h + 4), const Radius.circular(3)), _paint);
    _paint.color = col;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w * frac, h), const Radius.circular(2)), _paint);
    final snap = s.latest;
    if (snap == null || !structure) return;
    if (nexus) {
      final sh = m.team >= 0 && m.team < snap.nexusShield.length ? snap.nexusShield[m.team] : 0.0;
      if (sh > 0) {
        _paint.color = const Color(0xDDE8F4FF);
        canvas.drawRect(Rect.fromLTWH(x, y - 4, w * clampD(sh / m.maxHp, 0, 1), 3), _paint);
      }
      return;
    }
    // plates: 4 segments while they last (outer turrets, first minutes)
    var spot = -1;
    for (final t in s.map.towers) {
      if ((t.x - m.x).abs() < 8 && (t.y - m.y).abs() < 8) spot = t.id;
    }
    final plates = spot >= 0 && spot < snap.plates.length ? snap.plates[spot] : 0;
    if (plates > 0) {
      _paint.color = const Color(0xCC0B0F14);
      for (final k in MobaConfig.plateAt) {
        canvas.drawRect(Rect.fromLTWH(x + w * k - 1, y, 2, h), _paint);
      }
      final tp = _label('$plates', 11, const Color(0xFFFFD45C));
      tp.paint(canvas, Offset(x - tp.width - 4, y + h / 2 - tp.height / 2));
    }
    if (m.disarmed) {
      final left = spot >= 0 && spot < snap.baseRespawn.length ? snap.baseRespawn[spot] : 0;
      final tp = _label('${left}s', 12, const Color(0xCCF0D7A8));
      tp.paint(canvas, Offset(m.x - tp.width / 2, y - tp.height - 2));
    }
  }

  void _onStructureDown(GameEvent e, MatchController c) {
    if (e.value <= -2) {
      // a plate fell
      vfx.onDeath(e.x, e.y - 40, 0);
      return;
    }
    if (e.value < 0) {
      vfx.onRevive(e.x, e.y);
      return;
    }
    vfx.onDeath(e.x, e.y - 60, 0);
    vfx.onScan(e.x, e.y, 260);
    final near = c.session.alive && dist(c.session.selfX, c.session.selfY, e.x, e.y) < 1400;
    if (near) vfx.shake = math.max(vfx.shake, 9);
    final ours = e.extra == c.myTeam;
    // turrets: the centre announcement says it
    if (e.value.round() != TowerKind.nexus.index) return;
    _float('NEXUS DÉTRUIT', e.x, e.y - 150,
        ours ? const Color(0xFFFF7A6A) : const Color(0xFF8FD8FF),
        size: 20, life: 2.2);
  }

  // ---------------------------------------------------------------- zone/fog

  /// Nearest and farthest distances from (cx, cy) to [r].
  static (double, double) _rectReach(Rect r, double cx, double cy) {
    final nx = clampD(cx, r.left, r.right), ny = clampD(cy, r.top, r.bottom);
    final fx = math.max((cx - r.left).abs(), (cx - r.right).abs());
    final fy = math.max((cy - r.top).abs(), (cy - r.bottom).abs());
    return (dist(cx, cy, nx, ny), math.sqrt(fx * fx + fy * fy));
  }

  void _drawZone(Canvas canvas, Rect view) {
    final z = s.zone;
    final outer = view.inflate(400);
    // Huge circles are tessellated every frame: only draw what can show
    // (the whole map is inside the zone for most of the MOBA phase).
    final zr = math.max(z.r, 1.0);
    final (near, far) = _rectReach(outer, z.x, z.y);
    _paint.color = const Color(0x6A5B1E8C);
    if (near >= zr) {
      canvas.drawRect(outer, _paint); // the view is all outside the zone
    } else if (far > zr) {
      final path = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(outer)
        ..addOval(Rect.fromCircle(center: Offset(z.x, z.y), radius: zr));
      canvas.drawPath(path, _paint);
    }
    final (vn, vf) = _rectReach(view, z.x, z.y);
    if (vn <= z.r + 20 && vf >= z.r - 20) {
      final pulse = 0.6 + 0.4 * math.sin(time * 3);
      _stroke
        ..strokeWidth = 22
        ..color = Color.fromRGBO(170, 80, 255, 0.18 * pulse);
      canvas.drawCircle(Offset(z.x, z.y), z.r, _stroke);
      _stroke
        ..strokeWidth = 5
        ..color = const Color(0xFFD08CFF);
      canvas.drawCircle(Offset(z.x, z.y), z.r, _stroke);
    }
    // next zone (dashed): only the dashes near the view
    if (z.toR > 1 && (z.toR - z.r).abs() > 2) {
      final (dn, df) = _rectReach(view, z.toX, z.toY);
      if (dn > z.toR + 10 || df < z.toR - 10) return;
      _stroke
        ..strokeWidth = 3
        ..color = const Color(0xCCFFFFFF);
      const seg = 40;
      final rect = Rect.fromCircle(center: Offset(z.toX, z.toY), radius: z.toR);
      final reach = view.inflate(z.toR * math.pi / seg + 10);
      for (var i = 0; i < seg; i++) {
        final a = i * math.pi * 2 / seg + time * 0.05;
        final mid = a + math.pi / seg / 2;
        if (!reach.contains(Offset(z.toX + math.cos(mid) * z.toR, z.toY + math.sin(mid) * z.toR))) continue;
        canvas.drawArc(rect, a, math.pi / seg, false, _stroke);
      }
    }
  }

  /// Fog of war: dark everywhere except the vision of the team (own hero,
  /// allies, own reveal zones). Panning the camera shows the dark map.
  /// Drawn in world space: one radial gradient for a single source, else a
  /// small image of the union of the holes refreshed at ~18 Hz.
  void _drawFog(Canvas canvas, Rect view) {
    // (x, y, radius, line of sight): heroes' vision is cut by walls, rocks
    // and pillars (server Vision), reveal zones are not.
    final srcs = _fogSrcs..clear();
    if (s.alive) {
      srcs.add((s.selfX, s.selfY, _fogR, true));
    } else {
      final f = _focus();
      if (f != null) srcs.add((f.$1, f.$2, _fogR, true));
    }
    final perspective = s.alive ? c.myId : s.latest?.perspective;
    for (final v in s.views) {
      if (v.id == c.myId || v.id == perspective || !v.has(PF.alive)) continue;
      final e = s.entry(v.id);
      if (e == null || e.team != c.myTeam) continue;
      srcs.add((v.x, v.y, Heroes.byIndex(e.hero).vision, true));
    }
    final snap = s.latest;
    if (snap != null) {
      for (final r in snap.reveals) {
        srcs.add((r.x, r.y, r.r, false));
      }
      if (snap.moba) {
        for (final m in s.monsters) {
          if (m.team != c.myTeam) continue;
          srcs.add((m.x, m.y, m.def.isStructure ? MobaConfig.structureVision : MobaConfig.minionVision, false));
        }
      }
    }
    final area = view.inflate(60);
    srcs.removeWhere((f) =>
        !Rect.fromCircle(center: Offset(f.$1, f.$2), radius: f.$3 * _fogRim * _spriteExt).overlaps(area));
    // 5v5: a lighter veil (the terrain stays readable, as on Wild Rift).
    _fogPaint.color = Color.fromRGBO(0, 0, 0, _rift != null ? 0.5 : 1);
    if (srcs.isEmpty) {
      canvas.drawRect(area, _paint..color = _rift != null ? _fogDark.withOpacity(0.45) : _fogDark);
      return;
    }
    if (_fogSprite == null) _makeFogSprites();
    if (srcs.length == 1) {
      // Fast path: one draw of the cached noisy-rim sprite (clamped image
      // shader: its edge pixels are full fog), no offscreen work, then the
      // sight shadows behind obstacles drawn as vector wedges.
      final f = srcs.first;
      final rim = f.$3 * _fogRim;
      final sp = _fogSprite;
      _fogPaint.shader = sp != null
          ? ImageShader(sp, TileMode.clamp, TileMode.clamp, _spriteMatrix(f.$1, f.$2, rim, _rimSpin(0)),
              filterQuality: FilterQuality.low)
          : ui.Gradient.radial(Offset(f.$1, f.$2), rim, _fogStops, _fogPos);
      // The sprite is fully clear inside ~0.6 rim (ramp start minus the rim
      // wobble and a bilinear texel): fill only around that clear core.
      final clearR = rim * (_rampIn * (1 - _rimNoise) - 0.02);
      final ring = _fogRing
        ..reset()
        ..fillType = PathFillType.evenOdd
        ..addRect(area)
        ..addOval(Rect.fromCircle(center: Offset(f.$1, f.$2), radius: clearR));
      canvas.drawPath(sp != null ? ring : (Path()..addRect(area)), _fogPaint);
      _fogPaint.shader = null;
      if (f.$4) _drawSightShadows(canvas, f.$1, f.$2, rim);
      return;
    }
    final img = _fogImg;
    if (img == null ||
        c.time - _fogAt > 1 / 18 ||
        _fogAt > c.time ||
        dist2(srcs.first.$1, srcs.first.$2, _fogBakeX, _fogBakeY) > 10 * 10 ||
        !_fogRect.contains(area.topLeft) ||
        !_fogRect.contains(area.bottomRight)) {
      _bakeFog(view.inflate(view.height * 0.18), srcs);
    }
    final fi = _fogImg!;
    canvas.drawImageRect(fi, Rect.fromLTWH(0, 0, fi.width.toDouble(), fi.height.toDouble()), _fogRect, _fogPaint);
  }

  final List<(double, double, double, bool)> _fogSrcs = [];
  final Path _fogRing = Path();
  final Paint _fogPaint = Paint()..filterQuality = FilterQuality.low;

  /// Death view: 85 % desaturated, slightly darker.
  static final Paint _greyPaint = Paint()
    ..colorFilter = const ColorFilter.matrix([
      0.33, 0.55, 0.07, 0, 0, //
      0.25, 0.63, 0.07, 0, 0, //
      0.25, 0.55, 0.15, 0, 0, //
      0, 0, 0, 1, 0,
    ]);
  ui.Image? _fogImg;
  Rect _fogRect = Rect.zero;
  double _fogAt = -1;
  double _fogBakeX = 0, _fogBakeY = 0;

  /// Fog image resolution (pixels per world unit): the edges are soft
  /// anyway, bilinear scaling hides it.
  static const double _fogRes = 0.2;

  // Vision edge: saturated navy fog (never black), clear core, then a wide
  // smoothstep ramp (no Mach band at its ends) from [_rampIn] of the rim to
  // the rim ([_fogRim] vision radii), the rim radius wobbling by ±[_rimNoise]
  // (low-frequency angular noise, slowly turning) so it never reads as a
  // crisp disc. Baked once into two small sprites (fog colour / hole mask).
  static const double _fogRim = 1.10;
  static const double _rampIn = 0.62;
  static const double _rimNoise = 0.03;
  static const double _spriteExt = 1.045; // sprite half-size in rims
  static const int _spriteN = 256;

  /// Fog fraction (0 clear .. 1 full fog) at [p] = distance / rim.
  static double _rampF(double p) {
    final t = clampD((p - _rampIn) / (1 - _rampIn), 0, 1);
    return t * t * (3 - 2 * t);
  }

  /// Rim wobble in [-1, 1] at angle [a]: three low harmonics.
  static double _rimWobble(double a) =>
      0.5 * math.sin(3 * a + 1.3) + 0.32 * math.sin(5 * a + 4.1) + 0.18 * math.sin(7 * a + 2.2);

  static final List<double> _fogPos = [0, for (var k = 0; k <= 8; k++) _rampIn + (1 - _rampIn) * k / 8];
  // gradient fallback until the sprites are decoded
  static final List<Color> _fogStops = [
    for (final p in _fogPos) Color.fromARGB((_rampF(p) * 0xB8).round(), 0x0B, 0x12, 0x36)
  ];

  static ui.Image? _fogSprite, _holeSprite;
  static bool _spriteBusy = false;

  static void _makeFogSprites() {
    if (_spriteBusy) return;
    _spriteBusy = true;
    const n = _spriteN;
    final fog = Uint8List(n * n * 4), hole = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      final v = ((y + 0.5) / n * 2 - 1) * _spriteExt;
      for (var x = 0; x < n; x++) {
        final u = ((x + 0.5) / n * 2 - 1) * _spriteExt;
        final d = math.sqrt(u * u + v * v);
        final f = _rampF(d / (1 + _rimNoise * _rimWobble(math.atan2(v, u))));
        final a = (f * 0xB8).round(), i = (y * n + x) * 4;
        // premultiplied navy
        fog[i] = (0x0B * a / 255).round();
        fog[i + 1] = (0x12 * a / 255).round();
        fog[i + 2] = (0x36 * a / 255).round();
        fog[i + 3] = a;
        hole[i + 3] = ((1 - f) * 255).round();
      }
    }
    ui.decodeImageFromPixels(fog, n, n, ui.PixelFormat.rgba8888, (img) => _fogSprite = img);
    ui.decodeImageFromPixels(hole, n, n, ui.PixelFormat.rgba8888, (img) => _holeSprite = img);
  }

  /// Slow drift of each vision rim (radians), [i] = source index.
  double _rimSpin(int i) => c.time * 0.045 + i * 2.3;

  /// Sprite pixels -> world: centred on ([cx], [cy]), the rim at [rim],
  /// turned by [ang].
  static Float64List _spriteMatrix(double cx, double cy, double rim, double ang) {
    final k = 2 * _spriteExt * rim / _spriteN, h = _spriteN / 2;
    final a = k * math.cos(ang), b = k * math.sin(ang);
    return Float64List.fromList([a, b, 0, 0, -b, a, 0, 0, 0, 0, 1, 0, cx - (a - b) * h, cy - (b + a) * h, 0, 1]);
  }

  static final List<Color> _holeStops = [for (final p in _fogPos) Color.fromARGB(((1 - _rampF(p)) * 255).round(), 0, 0, 0)];
  static final Paint _bakeDark = Paint()..color = _fogDark;
  static final Paint _bakeHole = Paint()..blendMode = BlendMode.dstOut;
  static final Paint _bakeMask = Paint();
  static final Paint _bakeLayer = Paint()..blendMode = BlendMode.dstOut;
  static final Paint _bakeErase = Paint()
    ..blendMode = BlendMode.dstOut
    ..color = const Color(0xFF000000);

  void _bakeFog(Rect rect, List<(double, double, double, bool)> srcs) {
    final w = math.max(8, (rect.width * _fogRes).ceil()), h = math.max(8, (rect.height * _fogRes).ceil());
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.scale(_fogRes);
    cv.translate(-rect.left, -rect.top);
    cv.drawRect(rect, _bakeDark);
    final hs = _holeSprite;
    for (var i = 0; i < srcs.length; i++) {
      final f = srcs[i];
      final r = f.$3 * _fogRim, rs = r * _spriteExt;
      final shader = hs != null
          ? ImageShader(hs, TileMode.clamp, TileMode.clamp, _spriteMatrix(f.$1, f.$2, r, _rimSpin(i)),
              filterQuality: FilterQuality.low)
          : ui.Gradient.radial(Offset(f.$1, f.$2), r, _holeStops, _fogPos);
      if (!f.$4 || !_buildSightShadows(f.$1, f.$2, r, bake: true)) {
        _bakeHole.shader = shader;
        cv.drawCircle(Offset(f.$1, f.$2), rs, _bakeHole);
        continue;
      }
      // This viewer's visibility = its circle minus the shadows behind the
      // obstacles (always seen up close), punched out of the fog.
      cv.saveLayer(Rect.fromCircle(center: Offset(f.$1, f.$2), radius: rs), _bakeLayer);
      _bakeMask
        ..blendMode = BlendMode.srcOver
        ..shader = shader;
      cv.drawCircle(Offset(f.$1, f.$2), rs, _bakeMask);
      cv.drawPath(_shadowA, _bakeErase);
      _bakeMask.shader = ui.Gradient.radial(Offset(f.$1, f.$2), _sightNear + 40, _nearStops, _nearPos);
      cv.drawCircle(Offset(f.$1, f.$2), _sightNear + 40, _bakeMask);
      cv.restore();
    }
    _bakeHole.shader = null;
    _bakeMask.shader = null;
    _fogImg?.dispose();
    final fogPic = rec.endRecording();
    _fogImg = fogPic.toImageSync(w, h);
    fogPic.dispose();
    _fogRect = Rect.fromLTWH(rect.left, rect.top, w / _fogRes, h / _fogRes);
    _fogAt = c.time;
    _fogBakeX = srcs.first.$1;
    _fogBakeY = srcs.first.$2;
    _shadowX = double.nan; // the wedge paths now hold baked geometry
  }

  static const _fogDark = Color(0xB80B1236);

  // ------------------------------------------------------- sight shadows
  // Walls, rocks and pillars cut the sight line (GameMap.sightBlocked): the
  // region behind each one, as seen from the viewer, is as dark as the fog.
  // Wedges are extruded from the obstacle's far outline to the vision edge.
  // Fast path: two passes of slightly wider / narrower wedges (soft
  // penumbra) with a radial shader that stays clear up close (always seen
  // within 110 units) and fades out where the fog ramp takes over, so the
  // darkness never stacks above the fog's.

  static const double _sightNear = Vision.sightNear;
  static const double _penumbra = 0.035; // rad
  static const List<Color> _nearStops = [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)];
  static const List<double> _nearPos = [0, 0.73, 1.0];

  final Path _shadowA = Path(), _shadowB = Path();
  final Paint _shadowPaint = Paint()..isAntiAlias = true;
  Shader? _shadowShader;
  double _shadowShaderR = -1;
  double _shadowX = double.nan, _shadowY = double.nan, _shadowR = -1;
  bool _shadowAny = false;

  // visitor state (no closure allocated per frame)
  double _svx = 0, _svy = 0, _sk = 1, _sR = 0;
  bool _sBake = false;
  late final void Function(Obstacle) _shadowVisit = _visitShadow;

  void _drawSightShadows(Canvas canvas, double vx, double vy, double rOut) {
    if (vx != _shadowX || vy != _shadowY || rOut != _shadowR) {
      _shadowAny = _buildSightShadows(vx, vy, rOut, bake: false);
      _shadowX = vx;
      _shadowY = vy;
      _shadowR = rOut;
    }
    if (!_shadowAny) return;
    if (_shadowShader == null || (_shadowShaderR - rOut).abs() > 2) {
      // per-pass alpha p of two stacked passes: 1 - (1 - p)^2 = target,
      // target = what brings the fog ramp up to the fog darkness.
      // Over the fog ramp f(p): p = 1 - sqrt(0.2784 / (1 - 0.7216 f)).
      final n0 = math.min(_rampIn - 0.08, _sightNear / rOut), n1 = math.min(_rampIn, (_sightNear + 40) / rOut);
      _shadowShader = ui.Gradient.radial(Offset.zero, 1, [
        const Color(0x000B1236),
        const Color(0x000B1236),
        for (final p in _fogPos.skip(1))
          Color.fromARGB((255 * (1 - math.sqrt(0.2784 / (1 - 0.7216 * _rampF(p))))).round(), 0x0B, 0x12, 0x36),
      ], [
        0,
        n0,
        n1,
        ..._fogPos.skip(2),
      ]);
      _shadowShaderR = rOut;
    }
    _shadowPaint.shader = _shadowShader;
    canvas.save();
    canvas.translate(vx, vy);
    canvas.scale(rOut);
    canvas.drawPath(_shadowA, _shadowPaint);
    canvas.drawPath(_shadowB, _shadowPaint);
    canvas.restore();
  }

  /// Rebuilds the shadow wedges of a viewer at ([vx], [vy]) with vision
  /// edge [rOut]: normalised viewer-local coordinates in [_shadowA] (wide)
  /// and [_shadowB] (narrow), or world coordinates in [_shadowA] alone when
  /// [bake]. False when no obstacle casts a shadow.
  bool _buildSightShadows(double vx, double vy, double rOut, {required bool bake}) {
    _shadowA.reset();
    _shadowB.reset();
    _svx = vx;
    _svy = vy;
    _sR = rOut;
    _sBake = bake;
    _sk = bake ? 1 : 1 / rOut;
    _shadowCount = 0;
    s.map.forEachNear(vx - rOut, vy - rOut, vx + rOut, vy + rOut, _shadowVisit);
    return _shadowCount > 0;
  }

  int _shadowCount = 0;

  void _visitShadow(Obstacle o) {
    switch (o.style) {
      case ObstacleStyle.wall:
      case ObstacleStyle.rock:
      case ObstacleStyle.pillar:
        break;
      default:
        return;
    }
    final cx = o.x - _svx, cy = o.y - _svy;
    if (_sBake) {
      if (_wedge(_shadowA, o, cx, cy, 0)) _shadowCount++;
    } else {
      if (_wedge(_shadowA, o, cx, cy, _penumbra)) _shadowCount++;
      _wedge(_shadowB, o, cx, cy, -_penumbra);
    }
  }

  /// One shadow wedge behind [o] (centre ([cx], [cy]) relative to the
  /// viewer), its side rays widened by [spread] radians. All wedges wind
  /// the same way, so overlaps stay a plain union.
  bool _wedge(Path p, Obstacle o, double cx, double cy, double spread) {
    final k = _sk, ox = _sBake ? _svx : 0.0, oy = _sBake ? _svy : 0.0;
    final th = math.atan2(cy, cx);
    double aMax, aMin, reach;
    if (o.isRect) {
      if (cx.abs() < o.hw && cy.abs() < o.hh) return false;
      final nx = clampD(0, cx - o.hw, cx + o.hw), ny = clampD(0, cy - o.hh, cy + o.hh);
      if (nx * nx + ny * ny > _sR * _sR) return false;
      // corners in winding order
      final xs = _cornX, ys = _cornY;
      xs[0] = cx - o.hw;
      ys[0] = cy - o.hh;
      xs[1] = cx + o.hw;
      ys[1] = cy - o.hh;
      xs[2] = cx + o.hw;
      ys[2] = cy + o.hh;
      xs[3] = cx - o.hw;
      ys[3] = cy + o.hh;
      var iMax = 0, iMin = 0;
      var relMax = -9.0, relMin = 9.0, far = 0.0;
      for (var i = 0; i < 4; i++) {
        final rel = _angleDelta(th, math.atan2(ys[i], xs[i]));
        if (rel > relMax) {
          relMax = rel;
          iMax = i;
        }
        if (rel < relMin) {
          relMin = rel;
          iMin = i;
        }
        far = math.max(far, xs[i] * xs[i] + ys[i] * ys[i]);
      }
      // far chain from the max-angle corner to the min-angle one
      final fwd = (iMin - iMax) % 4, bwd = (iMax - iMin) % 4;
      double score(int step, int n) {
        if (n <= 1) return -1;
        var sum = 0.0;
        for (var j = 1; j < n; j++) {
          final i = (iMax + step * j) % 4;
          sum += xs[i] * xs[i] + ys[i] * ys[i];
        }
        return sum / (n - 1);
      }

      final step = score(1, fwd) >= score(-1, bwd) ? 1 : -1;
      final n = step == 1 ? fwd : bwd;
      aMax = th + relMax + spread;
      aMin = th + relMin - spread;
      if (aMax - aMin < 0.004) return false;
      reach = math.max(_sR, math.sqrt(far) + 30);
      p.moveTo((xs[iMax] + ox) * k, (ys[iMax] + oy) * k);
      for (var j = 1; j <= n; j++) {
        final i = (iMax + step * j) % 4;
        p.lineTo((xs[i] + ox) * k, (ys[i] + oy) * k);
      }
    } else {
      final r = o.r, d2 = cx * cx + cy * cy;
      if (d2 <= (r + 2) * (r + 2)) return false;
      final d = math.sqrt(d2);
      if (d - r > _sR) return false;
      final al = math.asin(r / d), be = math.acos(r / d);
      aMax = th + al + spread;
      aMin = th - al - spread;
      if (aMax - aMin < 0.004) return false;
      reach = math.max(_sR, math.sqrt(d2 - r * r) + 30);
      // near tangent point (max-angle side), then the far side of the
      // circle round to the other tangent point
      final a1 = th + math.pi - be;
      p.moveTo((cx + ox + r * math.cos(a1)) * k, (cy + oy + r * math.sin(a1)) * k);
      p.arcTo(Rect.fromCircle(center: Offset((cx + ox) * k, (cy + oy) * k), radius: r * k), a1,
          -2 * (math.pi - be), false);
    }
    p.lineTo((ox + math.cos(aMin) * reach) * k, (oy + math.sin(aMin) * reach) * k);
    p.arcTo(Rect.fromCircle(center: Offset(ox * k, oy * k), radius: reach * k), aMin, aMax - aMin, false);
    p.close();
    return true;
  }

  static final Float64List _cornX = Float64List(4), _cornY = Float64List(4);

  /// Red marks at the screen edge toward hits from off-screen.
  void _drawDmgDirs(Canvas canvas, Size size) {
    final hx = size.width / 2 + (s.selfX - camX) * zoom, hy = size.height / 2 + (s.selfY - camY) * zoom;
    final inset = Rect.fromLTRB(34, 34, size.width - 34, size.height - 34);
    for (final d in _dmgDirs) {
      final dx = math.cos(d.angle), dy = math.sin(d.angle);
      // ray from the hero to the inset screen edge
      var t = double.infinity;
      if (dx > 1e-4) t = math.min(t, (inset.right - hx) / dx);
      if (dx < -1e-4) t = math.min(t, (inset.left - hx) / dx);
      if (dy > 1e-4) t = math.min(t, (inset.bottom - hy) / dy);
      if (dy < -1e-4) t = math.min(t, (inset.top - hy) / dy);
      if (!t.isFinite || t <= 0) continue;
      final p = Offset(hx + dx * t, hy + dy * t);
      final a = clampD(d.life, 0, 1);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(d.angle);
      Fx.blurOval(canvas, const Rect.fromLTWH(-14, -46, 28, 92), 10, 0xFF2832, 0.35 * a);
      _paint
        ..shader = null
        ..style = PaintingStyle.fill
        ..color = Color.fromRGBO(255, 70, 80, 0.9 * a);
      canvas.drawPath(_dmgChevron, _paint);
      canvas.restore();
    }
  }

  static final Path _dmgChevron = Path()
    ..moveTo(14, 0)
    ..quadraticBezierTo(2, -26, -8, -38)
    ..lineTo(-2, -38)
    ..quadraticBezierTo(8, -24, 20, 0)
    ..quadraticBezierTo(8, 24, -2, 38)
    ..lineTo(-8, 38)
    ..quadraticBezierTo(2, 26, 14, 0)
    ..close();

  /// Soft navy screen vignette (cached per screen size).
  final Paint _vigPaint = Paint();
  Size _vigSize = Size.zero;

  /// Screen minus the vignette's clear centre (no fill where it is clear).
  Path _vigRing = Path(), _hurtRing = Path();

  static Path _ring(Size size, double clearR) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addOval(Rect.fromCircle(center: size.center(Offset.zero), radius: clearR));

  void _drawVignette(Canvas canvas, Size size) {
    if (size != _vigSize) {
      _vigSize = size;
      _vigPaint.shader = ui.Gradient.radial(size.center(Offset.zero), size.longestSide * 0.62,
          const [Color(0x00060818), Color(0x00060818), Color(0x66060818)], const [0, 0.6, 1]);
      _vigRing = _ring(size, size.longestSide * 0.62 * 0.6 - 1);
    }
    canvas.drawPath(_vigRing, _vigPaint);
  }

  /// Damage vignette: one cached gradient per screen size, faded with the
  /// paint alpha.
  final Paint _hurtPaint = Paint();
  Size _hurtSize = Size.zero;

  void _drawHurt(Canvas canvas, Size size) {
    if (size != _hurtSize) {
      _hurtSize = size;
      _hurtPaint.shader = ui.Gradient.radial(size.center(Offset.zero), size.longestSide * 0.6,
          const [Color(0x00FF0000), Color.fromRGBO(200, 0, 20, 0.45)], const [0.55, 1]);
      _hurtRing = _ring(size, size.longestSide * 0.6 * 0.55 - 1);
    }
    _hurtPaint.color = Color.fromRGBO(255, 255, 255, clampD(_hurt, 0, 1));
    canvas.drawPath(_hurtRing, _hurtPaint);
  }

  // ================================================================ events

  void _float(String text, double x, double y, Color color, {double size = 18, double life = 0.9, bool crit = false}) {
    _texts.add(_FloatText(text, color, size, x + (_rng.nextDouble() - 0.5) * 24, y - 40 - kHeadLift, life, crit: crit));
    if (_texts.length > 40) _texts.removeAt(0).dispose();
  }

  // Crit event announced just before its damage event (same tick).
  int _critA = -1, _critB = -1;
  bool _critMon = false;

  bool _takeCrit(int a, int b, bool mon) {
    final hit = _critA == a && _critB == b && _critMon == mon;
    _critA = -1;
    return hit;
  }

  /// Damage number: white (or gold when big), crits big orange italic.
  void _dmgNumber(double v, double x, double y, Color col, double size, bool crit, {double life = 0.9}) {
    if (crit) {
      _float('${v.round()}', x, y, const Color(0xFFFF7A1A), size: size * 1.5 + 2, life: life + 0.25, crit: true);
    } else {
      _float('${v.round()}', x, y, col, size: size, life: life);
    }
  }

  @override
  void onGameEvent(GameEvent e, MatchController c) {
    final my = c.myId;
    _sfx(e, c);
    switch (e.type) {
      case EventType.damage:
        final tr = _tracks[e.a];
        if (tr != null) tr.flash = 1;
        if (e.a == my) {
          _hurt = math.min(1, _hurt + e.value / 250);
          vfx.shake = math.max(vfx.shake, 3);
          final crit = _takeCrit(e.a, e.b, false);
          _float('-${e.value.round()}', e.x, e.y, crit ? const Color(0xFFFF4A2A) : const Color(0xFFFF6B6B),
              size: crit ? 24 : 16, life: crit ? 1.1 : 0.9, crit: crit);
          if (e.value >= 8) {
            _haptic(false);
            _hitFrom(e);
          }
        } else if (e.b == my || s.entry(e.b)?.team == c.myTeam) {
          if (e.b == my) {
            _myHitAt[e.a] = time;
            // Stun applied by me: a short hit-stop.
            if (e.extra >= 0 && e.extra < Spells.all.length && Spells.byIndex(e.extra).effect == StatusEffect.stun) {
              _stop(0.05);
            }
          }
          final big = e.value >= 150;
          _dmgNumber(e.value, e.x, e.y,
              e.extra == -2 ? const Color(0xFFFF9F43) : (big ? const Color(0xFFFFD45C) : const Color(0xFFFFFFFF)),
              big ? 22 : 17, _takeCrit(e.a, e.b, false));
        }
      case EventType.heal:
        if (e.value < 1 && (e.a == my || s.entry(e.a)?.team == c.myTeam)) {
          _float('ÉGIDE', e.x, e.y - 20, const Color(0xFFD9E2EC), size: 15);
        } else if (e.value >= 8 && (e.a == my || s.entry(e.a)?.team == c.myTeam)) {
          _float('+${e.value.round()}', e.x, e.y, const Color(0xFF7CFF9B), size: 15);
        }
        vfx.onHeal(e.x, e.y);
      case EventType.cast:
        if (e.a != my) vfx.onCast(e.extra, e.x, e.y, e.value, e.x2, e.y2);
        if (e.a == my && e.extra >= 0 && e.extra < Spells.all.length && Spells.byIndex(e.extra).frenzyTime > 0) {
          _float('FRÉNÉSIE', e.x, e.y - 20, const Color(0xFFFFC94A), size: 16, life: 1.1);
        }
      case EventType.hit:
        vfx.onHit(e.extra, e.x, e.y);
      case EventType.projectileEnd:
        vfx.onProjectileEnd(e.extra, e.x, e.y);
      case EventType.explosion:
        vfx.onExplosion(e.extra, e.x, e.y, e.value);
      case EventType.meteor:
        vfx.onMeteor(e.x, e.y);
      case EventType.ignite:
        if (_mine(e.a)) _stop(0.045);
        vfx.onIgnite(e.x, e.y);
        _float('EMBRASEMENT', e.x, e.y - 10, const Color(0xFFFF8A3D), size: 14, life: 1.1);
      case EventType.freeze:
        if (_mine(e.a)) _stop(0.05);
        vfx.onFreeze(e.x, e.y);
        _float('GELÉ', e.x, e.y - 10, const Color(0xFF9BE8FF), size: 14, life: 1.1);
      case EventType.markDetonate:
        vfx.onMarkDetonate(e.x, e.y);
      case EventType.runeStrike:
        vfx.onRuneStrike(e.x, e.y, e.value);
      case EventType.wallShatter:
        vfx.onWallShatter(e.x, e.y, e.x2, e.y2);
      case EventType.scan:
        vfx.onScan(e.x, e.y, e.value);
      case EventType.blockProjectile:
        vfx.onBlockProjectile(e.x, e.y);
      case EventType.transform:
        vfx.onTransform(e.x, e.y);
      case EventType.blink:
        if (e.a != my) _blink(e.x, e.y, e.x2, e.y2);
      case EventType.downed:
        vfx.shake = math.max(vfx.shake, 4);
        if (e.b == my && e.a != my) {
          _stop(0.05);
          _haptic(true);
        }
      case EventType.revived:
        vfx.onRevive(e.x, e.y);
      case EventType.eliminated:
        vfx.onDeath(e.x, e.y, e.extra);
        final victim = s.entry(e.a);
        if (victim != null) {
          _corpses.add(_Corpse(victim.hero, e.x, e.y, _aims[e.a] ?? 0,
              e.a == my ? 1 : (victim.team == c.myTeam ? 2 : 3)));
        }
        if (e.b == my && e.a != my) {
          _float('ÉLIMINATION', e.x, e.y - 20, const Color(0xFFFFD45C), size: 20, life: 1.4);
          _stop(0.06);
          _haptic(true);
        }
      case EventType.pickup:
        final rarity = e.extra >= 0 && e.extra < Items.all.length ? Items.byIndex(e.extra).rarity.index : 0;
        vfx.onPickup(e.x, e.y, rarity);
      case EventType.echoPickup:
        vfx.onEchoPickup(e.x, e.y, e.extra);
      case EventType.chestOpen:
        vfx.onChestOpen(e.x, e.y);
      case EventType.consume:
        vfx.onHeal(e.x, e.y);
      case EventType.zoneShrink:
        break;
      case EventType.decoyShatter:
        vfx.onExplosion(Spells.mirage.index, e.x, e.y, e.value * 0.8);
        if (s.entry(e.a)?.team != c.myTeam) {
          _float('MIRAGE !', e.x, e.y - 30, const Color(0xFFF08CC0), size: 16, life: 1.1);
        }
      case EventType.trapTrigger:
        vfx.onExplosion(Spells.shadowTrap.index, e.x, e.y, e.value * 1.4);
        _float('PIÉGÉ', e.x, e.y - 30, const Color(0xFFF08CC0), size: 16, life: 1.2);
      case EventType.crit:
        if (e.extra == 0 || e.extra == 4) {
          // Shown on the damage number itself.
          _critA = e.a;
          _critB = e.b;
          _critMon = e.extra == 4;
        } else if (e.b == my || e.a == my) {
          final (label, col) = switch (e.extra) {
            1 => ('BRUT !', const Color(0xFFFFFFFF)),
            2 => ('DANS LE DOS !', const Color(0xFFE08CFF)),
            3 => ('RENFORCÉ !', const Color(0xFF8CF6FF)),
            _ => ('CRITIQUE !', const Color(0xFFFFB020)),
          };
          _float(label, e.x, e.y - 34, col, size: e.extra == 2 ? 16 : 15, life: 1.0);
        }
      case EventType.monsterHit:
        for (final m in s.monsters) {
          if ((m.id & 0x7FFF) == e.a) _monTracks[m.id]?.flash = 1;
        }
        vfx.onHit(e.extra, e.x, e.y);
        final crit = _takeCrit(e.a, e.b, true);
        if (e.b == my || s.entry(e.b)?.team == c.myTeam) {
          _dmgNumber(e.value, e.x, e.y, const Color(0xFFFFE6B0), 15, crit, life: 0.7);
        }
      case EventType.monsterAttack:
        vfx.onHit(Spells.shadowBlade.index, e.x, e.y);
      case EventType.monsterBolt:
        vfx.onCast(Spells.thorn.index, e.x, e.y, math.atan2(e.y2 - e.y, e.x2 - e.x), e.x2, e.y2);
      case EventType.monsterSpecial:
        break;
      case EventType.mobaShot:
        var rgb = 0xFFFFFF;
        for (final m in c.session.monsters) {
          if ((m.id & 0x7FFF) == e.a) {
            rgb = m.team == c.myTeam ? BaseArt.ownRgb : _enemyRgb;
            break;
          }
        }
        _unitShots.add(_UnitShot(e.x, e.y, e.x2, e.y2, math.max(0.05, e.value), rgb, e.extra == 1));
      case EventType.structureDown:
        _onStructureDown(e, c);
      case EventType.surrenderVote:
        break;
      case EventType.summonerHit:
        switch (Spells.byIndex(e.extra).id) {
          case 'ignite':
            vfx.onIgnite(e.x, e.y);
            _float('EMBRASÉ', e.x, e.y - 70, const Color(0xFFFF8A3A), size: 14, life: 1.0);
          case 'exhaust':
            vfx.onMarkDetonate(e.x, e.y);
            _float('FATIGUÉ', e.x, e.y - 70, const Color(0xFFC8A8FF), size: 14, life: 1.0);
          case 'barrier':
            vfx.onRevive(e.x, e.y);
          case 'ghost':
            vfx.onTransform(e.x, e.y);
        }
      case EventType.monsterKilled:
        vfx.onDeath(e.x, e.y, 0);
        if (e.b == my) _float('+XP', e.x, e.y - 24, const Color(0xFFB98CFF), size: 15, life: 1.0);
      case EventType.epicSpawn:
        vfx.onScan(e.x, e.y, 300);
      case EventType.epicKilled:
        vfx.onDeath(e.x, e.y, 0);
        vfx.shake = math.max(vfx.shake, 6);
        _float((e.extra % 2 == 1 ? Monsters.drakeBuff(e.x2.round()) : Monsters.epicBuffNames[e.extra % 2]).toUpperCase(),
            e.x, e.y - 40, const Color(0xFFFFD45C),
            size: 22, life: 2.0);
      case EventType.levelUp:
        vfx.onRevive(e.x, e.y);
        if (e.a == my) {
          _float('NIVEAU ${e.value.round()}', e.x, e.y - 50, const Color(0xFFB98CFF), size: 20, life: 1.5);
        }
      case EventType.orbPickup:
        vfx.onPickup(e.x, e.y, e.extra == 1 ? 1 : 2);
        if (e.a == my) {
          e.extra == 1
              ? _float('+${e.value.round()} or', e.x, e.y - 30, const Color(0xFFFFD45C), size: 14)
              : _float('+${e.value.round()} ORBE${e.value >= 2 ? 'S' : ''}', e.x, e.y - 30, const Color(0xFFD9A8FF), size: 14);
        }
      case EventType.goldGain:
        if (e.a == my && e.value >= 1) {
          _float('+${e.value.round()} or', e.x, e.y - 52, const Color(0xFFFFD45C), size: e.extra == 0 ? 14 : 18, life: 1.3);
        }
      case EventType.itemBought:
        if (e.a == my) {
          vfx.onPickup(e.x, e.y, 2);
          final name = e.extra == ShopItems.buyHeal
              ? Items.healPotion.name
              : e.extra == ShopItems.buyShield
                  ? Items.shieldPotion.name
                  : ShopItems.byIndex(e.extra - 1).name;
          _float(name, e.x, e.y - 60, const Color(0xFFF3DFA6), size: 14, life: 1.4);
        }
      case EventType.augOffer:
        break;
      case EventType.augPicked:
        vfx.onPickup(e.x, e.y, 2);
        if (e.a == my && e.extra >= 0 && e.extra < Items.augments.length && Items.augments[e.extra].hero >= 0) {
          _float('SIGNATURE : ${Items.augments[e.extra].name}', e.x, e.y - 70, const Color(0xFFFFD45C), size: 15, life: 2.2);
        }
      case EventType.respawned:
        _spawnAt[e.a] = time;
        vfx.onRevive(e.x, e.y);
        vfx.onScan(e.x, e.y, 120);
      case EventType.lastStand:
        vfx.onPickup(e.x, e.y, 2);
        if (e.a == my) {
          final sw = e.value >= 1 || MatchController.secondWind(s.predicted);
          _float(sw ? 'SECOND SOUFFLE' : 'DERNIÈRE VIE', e.x, e.y - 50,
              sw ? const Color(0xFF7FE3FF) : const Color(0xFFFF6A7A),
              size: 18, life: 2);
          if (sw) _stop(0.06);
        }
      case EventType.propBurst:
        final type = e.extra;
        _propFx.add(_PropFx(type, e.x, e.y, e.value, type == 2 ? 0.9 : (type == 3 ? 0.6 : 0.55)));
        if (type == 3 || type == 0) {
          final d = dist(e.x, e.y, s.selfX, s.selfY);
          if (d < 500) vfx.shake = math.max(vfx.shake, type == 3 ? 9 : 5);
        }
        if (type == 2 && (e.a == my || s.entry(e.a)?.team == c.myTeam)) {
          _float('VISION', e.x2, e.y2, const Color(0xFF8CF6FF), size: 16, life: 1.4);
        }
      case EventType.propFuse:
        _float('!', e.x, e.y - 30, const Color(0xFFE7B6FF), size: 26, life: 0.7);
      case EventType.knocked:
        if (e.a == my) vfx.shake = math.max(vfx.shake, 4);
      case EventType.fruitPickup:
        vfx.onHeal(e.x, e.y);
        if (e.a == my) _float('FRUIT DE SÈVE', e.x, e.y - 40, const Color(0xFFFFC46B), size: 14, life: 1.2);
      case EventType.probeCast:
        if (e.a == my) _float('SONDE', e.x, e.y - 46, const Color(0xFF8CF6FF), size: 14, life: 1.0);
      case EventType.ccResisted:
        _float('RÉSISTE', e.x, e.y - 44, const Color(0xFFE8F1FF), size: 14, life: 1.0);
      case EventType.teamPing:
        break; // pings are kept by the controller (world + minimap markers)
      case EventType.fountainShot:
        _baseFx.add(_BaseFx(0, e.x, e.y, e.x2, e.y2, _baseRgb(e.extra), 0.32, e.a * 31 + (time * 10).floor()));
        if (e.a == my) {
          vfx.shake = math.max(vfx.shake, 8);
          _float('FONTAINE !', e.x2, e.y2 - 60, const Color(0xFFFF6B6B), size: 18, life: 0.8);
        }
      case EventType.barrierHit:
        _baseFx.add(_BaseFx(1, e.x, e.y, 0, 0, _enemyRgb, 0.35, 0));
      case EventType.recall:
        final ally = e.a == my || s.entry(e.a)?.team == c.myTeam;
        final rgb = ally ? BaseArt.ownRgb : _enemyRgb;
        _baseFx
          ..add(_BaseFx(2, e.x, e.y, 0, 0, rgb, 0.6, 0))
          ..add(_BaseFx(2, e.x2, e.y2, 0, 0, rgb, 0.8, 0));
        if (e.a == my) _float('RETOUR À LA BASE', e.x2, e.y2 - 60, const Color(0xFF8FD8FF), size: 16, life: 1.2);
      case EventType.drakeSoon:
      case EventType.basesDown:
        break; // announced by the controller (banner + feed)
    }
  }

  /// Did I hit [target] in the last half second (passive procs are mine)?
  bool _mine(int target) {
    final t = _myHitAt[target];
    return t != null && time - t < 0.5;
  }

  void _stop(double seconds) => _hitStop = math.max(_hitStop, seconds);

  void _haptic(bool strong) {
    if (!Settings.haptics) return;
    if (!strong && c.time - _hapticAt < 0.25) return;
    _hapticAt = c.time;
    if (strong) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  /// Hit by someone off-screen: mark the screen edge toward them (their
  /// position when seen, else the direction of the missile that hit).
  void _hitFrom(GameEvent e) {
    double? sx, sy;
    for (final v in s.views) {
      if (v.id == e.b && e.b != c.myId) {
        sx = v.x;
        sy = v.y;
        break;
      }
    }
    final mx = s.selfX, my = s.selfY;
    double? angle;
    if (sx != null && sy != null) {
      final halfW = c.camHalfW, halfH = c.camHalfH;
      final onScreen = (sx - camX).abs() < halfW * 0.92 && (sy - camY).abs() < halfH * 0.92;
      if (onScreen) return;
      angle = math.atan2(sy - my, sx - mx);
    } else {
      for (final p in _lastShots) {
        if (p.team == c.myTeam || p.spell != e.extra) continue;
        if (dist2(p.x, p.y, mx, my) > 160 * 160) continue;
        angle = math.atan2(-p.dirY, -p.dirX);
        break;
      }
    }
    if (angle == null) return;
    for (final d in _dmgDirs) {
      if ((d.angle - angle).abs() < 0.3) {
        d.life = 1;
        return;
      }
    }
    _dmgDirs.add(_DmgDir(angle));
    if (_dmgDirs.length > 4) _dmgDirs.removeAt(0);
  }

  /// Enemy projectiles of the previous frame (direction of off-screen hits).
  final List<ProjectileView> _lastShots = [];

  /// Sound for a game event (positional unless it concerns the local player).
  void _sfx(GameEvent e, MatchController c) {
    final snd = Sound.I;
    final my = c.myId;
    final mine = e.a == my;
    final ally = mine || s.entry(e.a)?.team == c.myTeam;
    double? x = mine ? null : e.x, y = mine ? null : e.y;
    switch (e.type) {
      case EventType.heal:
        if (e.value < 1) {
          snd.play(Sfx.shield, volume: 0.7, x: x, y: y);
        } else if (e.value >= 30 && ally) {
          snd.play(Sfx.heal, volume: 0.5, x: x, y: y, minGapMs: 500);
        }
      case EventType.cast:
        if (!mine) {
          snd.cast(e.extra, x: e.x, y: e.y);
          // Ultimates nearby: a distinct warning for enemies, a chime for allies.
          if (snd.elementOf(e.extra).$2) {
            if (ally) {
              snd.play(Sfx.ultAlly, volume: 0.55, x: e.x, y: e.y, minGapMs: 400);
            } else {
              snd.play(Sfx.ultEnemy, volume: 1, x: e.x, y: e.y, minGapMs: 300);
              if (dist2(e.x, e.y, s.selfX, s.selfY) < 900 * 900) _haptic(false);
            }
          }
        }
      case EventType.hit:
        snd.hit(e.extra, x: x, y: y, volume: mine ? 0.95 : 0.7);
      case EventType.explosion:
        snd.hit(e.extra, x: e.x, y: e.y, volume: 0.9);
        if (e.value > 150) snd.play(Sfx.explosion, volume: 0.55, x: e.x, y: e.y, minGapMs: 150);
      case EventType.meteor:
        snd.play(Sfx.meteor, x: e.x, y: e.y, minGapMs: 70);
      case EventType.ignite:
        snd.play('fire_hit', volume: 0.6, x: e.x, y: e.y);
      case EventType.freeze:
        snd.play('ice_hit', x: e.x, y: e.y);
        snd.play(Sfx.stun, volume: 0.5, x: e.x, y: e.y);
      case EventType.markDetonate:
        snd.play('shadow_hit', x: e.x, y: e.y, minGapMs: 20);
        snd.play(Sfx.explosion, volume: 0.4, x: e.x, y: e.y);
      case EventType.runeStrike:
        snd.play('earth_hit', x: e.x, y: e.y);
      case EventType.wallShatter:
        snd.play('ice_hit', volume: 0.9, x: e.x, y: e.y);
      case EventType.scan:
        snd.play(Sfx.bloomReveal, volume: 0.6, x: e.x, y: e.y);
      case EventType.blockProjectile:
        snd.play(Sfx.shield, volume: 0.6, x: e.x, y: e.y);
      case EventType.blink:
        if (!mine) snd.play(Sfx.blink, volume: 0.7, x: e.x, y: e.y);
      case EventType.downed:
        snd.play(Sfx.death, volume: mine ? 0.9 : 0.5, x: x, y: y);
      case EventType.revived:
        snd.play(Sfx.revive, x: x, y: y);
      case EventType.eliminated:
        if (e.b == my && !mine) {
          snd.play(Sfx.kill);
        } else {
          snd.play(Sfx.death, volume: mine ? 1 : 0.6, x: x, y: y);
        }
      case EventType.pickup:
        if (mine) snd.play(Sfx.pickupItem);
      case EventType.echoPickup:
        if (mine) snd.play(Sfx.pickupEcho);
      case EventType.chestOpen:
        snd.play(Sfx.chestOpen, x: x, y: y);
      case EventType.consume:
        if (mine) snd.play(Sfx.potion);
      case EventType.decoyShatter:
        snd.play('glass_hit', x: e.x, y: e.y);
      case EventType.trapTrigger:
        final owner = s.entry(e.b)?.hero ?? -1;
        if (!snd.heroImpact(owner, x: e.x, y: e.y)) snd.play('shadow_hit', x: e.x, y: e.y);
        snd.play(Sfx.stun, volume: 0.6, x: e.x, y: e.y);
      case EventType.monsterHit:
        snd.play(Sfx.monHit, volume: e.b == my ? 0.7 : 0.45, x: e.x, y: e.y, minGapMs: 70);
      case EventType.monsterAttack:
        snd.play(Sfx.monAttack, volume: e.b == my ? 0.8 : 0.5, x: e.x, y: e.y, minGapMs: 150);
      case EventType.monsterBolt:
        snd.play('nature_cast', volume: 0.5, x: e.x, y: e.y);
      case EventType.monsterSpecial:
        snd.play(Sfx.monRoar, volume: 0.8, x: e.x, y: e.y, minGapMs: 400);
      case EventType.monsterKilled:
        snd.play(Sfx.monDie, volume: 0.8, x: e.x, y: e.y);
      case EventType.epicSpawn:
        snd.play(Sfx.monRoar, volume: 0.8);
      case EventType.epicKilled:
        snd.play(Sfx.epicDie);
      case EventType.levelUp:
        if (mine) snd.play(Sfx.levelUp);
      case EventType.orbPickup:
        if (mine) snd.play(Sfx.pickupOrb);
      case EventType.augOffer:
        if (mine) snd.play(Sfx.augOffer);
      case EventType.augPicked:
        if (mine) snd.play(Sfx.augPick);
      case EventType.respawned:
        snd.play(Sfx.respawn, volume: mine ? 1 : 0.6, x: x, y: y);
      case EventType.lastStand:
        if (mine) snd.play(Sfx.shield);
      case EventType.propBurst:
        const names = [Sfx.bulbBurst, Sfx.fruitPop, Sfx.bloomReveal, Sfx.crystalBoom, Sfx.windLaunch];
        if (e.extra >= 0 && e.extra < names.length) {
          snd.play(names[e.extra], x: e.x, y: e.y, minGapMs: 30);
        }
      case EventType.propFuse:
        snd.play(Sfx.crystalFuse, x: e.x, y: e.y);
      case EventType.knocked:
        if (mine) snd.play(Sfx.dash, volume: 0.5);
      case EventType.fruitPickup:
        if (mine) snd.play(Sfx.heal, volume: 0.8);
      case EventType.probeCast:
        snd.play(Sfx.bloomReveal, volume: ally ? 0.7 : 0.5, x: x, y: y);
      case EventType.fountainShot:
        snd.play(Sfx.explosion, volume: mine ? 0.9 : 0.5, x: x, y: y, minGapMs: 120);
      case EventType.barrierHit:
        snd.play(Sfx.shield, volume: 0.35, x: e.x, y: e.y, minGapMs: 200);
      case EventType.recall:
        snd.play(Sfx.blink, volume: mine ? 0.9 : 0.5, x: mine ? null : e.x2, y: mine ? null : e.y2);
      case EventType.drakeSoon:
        snd.play(Sfx.zoneWarning, volume: 0.6);
      case EventType.basesDown:
        snd.play(Sfx.zoneShrink, volume: 0.8);
      default:
        break;
    }
  }

  // Own casts: immediate feedback (prediction).
  @override
  void onCast(Player p, CastInfo cast) {
    Sound.I.cast(cast.spell.index, mine: true);
    vfx.onCast(cast.spell.index, cast.originX, cast.originY, cast.angle, cast.targetX, cast.targetY);
  }

  void _blink(double x1, double y1, double x2, double y2) {
    vfx.onCast(Spells.shadowStep.index, x1, y1, math.atan2(y2 - y1, x2 - x1), x2, y2);
  }

  @override
  void onRecast(Player p, int slot, SpellDef spell, double fromX, double fromY) {
    if (spell.kind == SpellKind.blink) _blink(fromX, fromY, p.x, p.y);
  }

  @override
  void onDashStep(Player p, double fromX, double fromY) {}

  // Prediction only: the server decides whether the attack starts and lands.
  @override
  bool onBasicWindup(Player p, double aimX, double aimY) => true;

  @override
  bool onBasicRelease(Player p) => true;

  @override
  void onInteract(Player p) {}
}


class _UnitShot {
  final double x1, y1, x2, y2, dur;
  final int rgb;
  final bool turret;
  double age = 0;
  _UnitShot(this.x1, this.y1, this.x2, this.y2, this.dur, this.rgb, this.turret);
}

class _BaseFx {
  /// 0 fountain bolt, 1 barrier ripple, 2 recall flash.
  final int kind;
  final double x1, y1, x2, y2;
  final int rgb;
  final double dur;
  final int seed;
  double age = 0;
  _BaseFx(this.kind, this.x1, this.y1, this.x2, this.y2, this.rgb, this.dur, this.seed);
}

class _PropFx {
  final int type;
  final double x, y, angle, dur;
  double age = 0;
  _PropFx(this.type, this.x, this.y, this.angle, this.dur);
}

/// An eliminated hero, drawn while it dissolves.
class _Corpse {
  static const duration = 0.9;
  final int hero;
  final double x, y, aim;
  final int ring;
  double t = 0;
  _Corpse(this.hero, this.x, this.y, this.aim, this.ring);
}
