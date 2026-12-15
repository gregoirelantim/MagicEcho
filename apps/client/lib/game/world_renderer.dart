import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:game_core/game_core.dart';

import '../audio/sound.dart';
import 'art/env_art.dart';
import 'art/hero_art.dart';
import 'art/monster_art.dart';
import 'art/prop_art.dart';
import 'art/vfx.dart';
import 'match_controller.dart';
import 'portrait_cache.dart';

/// Visible world height in world units (same on every device: fairness).
const double kViewHeight = 640;

class _FloatText {
  final TextPainter tp;
  double x;
  double y;
  double life;
  final double maxLife;
  _FloatText(this.tp, this.x, this.y, this.life) : maxLife = life;
}

class _Track {
  double x = 0;
  double y = 0;
  double walk = 0;
  double move = 0;
  double flash = 0;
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
  late final List<List<Offset>> _paths;
  double time = 0;
  double _fogR = 0;
  double _hurt = 0;

  // camera
  double camX = 0;
  double camY = 0;
  double zoom = 1;
  double _camReturn = 0;

  final Paint _paint = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;

  WorldRenderer(this.c) : env = EnvArt(seed: c.session.map.seed) {
    c.listener = this;
    c.session.localSink = this;
    _paths = [
      for (final p in c.session.map.paths)
        [for (var i = 0; i + 1 < p.length; i += 2) Offset(p[i], p[i + 1])]
    ];
    camX = c.session.predicted.x;
    camY = c.session.predicted.y;
    PropArt.warmUp();
    HeroArt.warmUp();
    VfxArt.warmUp();
  }

  ClientSession get s => c.session;

  final List<_PropFx> _propFx = [];

  // ================================================================ update

  void update(double dt) {
    time += dt;
    vfx.update(dt);
    for (var i = _propFx.length - 1; i >= 0; i--) {
      final f = _propFx[i];
      f.age += dt;
      if (f.age >= f.dur) _propFx.removeAt(i);
    }
    if (_hurt > 0) _hurt = math.max(0, _hurt - dt * 1.8);
    for (var i = _texts.length - 1; i >= 0; i--) {
      final t = _texts[i];
      t.life -= dt;
      t.y -= dt * 40;
      if (t.life <= 0) _texts.removeAt(i);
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
      if (d < 200) tr.walk += d * 0.09;
      tr
        ..x = m.x
        ..y = m.y;
      if (tr.flash > 0) tr.flash = math.max(0, tr.flash - dt * 5);
    }
    if (_monTracks.length > 80) {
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
          ..init = true;
      }
      final d = dist(tr.x, tr.y, v.x, v.y);
      final speed = dt > 0 ? d / dt : 0;
      final hero = Heroes.byIndex(s.entry(v.id)?.hero ?? 0);
      final target = d > 200 ? 0.0 : clampD(speed / hero.speed, 0, 1);
      tr.move += (target - tr.move) * math.min(1, dt * 12);
      if (d < 200) tr.walk += d * 0.085;
      tr
        ..x = v.x
        ..y = v.y;
      if (tr.flash > 0) tr.flash = math.max(0, tr.flash - dt * 5);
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
      var tx = focus.$1, ty = focus.$2;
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
      final k = 1 - math.exp(-dt * (inp.freeCam ? 18 : (_camReturn > 0 ? 7 : 14)));
      camX += (tx - camX) * k;
      camY += (ty - camY) * k;
      if (_camReturn <= 0 && dist(camX, camY, tx, ty) > 600) {
        camX = tx;
        camY = ty;
      }
    }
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

  /// Remote views + the predicted local player.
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

  // ================================================================ render

  void render(Canvas canvas, Size size) {
    final snap = s.display;
    if (snap == null) {
      canvas.drawRect(Offset.zero & size, _paint..color = const Color(0xFF0E1A17));
      return;
    }
    zoom = size.height / kViewHeight;
    final sx = (math.Random().nextDouble() - 0.5) * vfx.shake;
    final sy = (math.Random().nextDouble() - 0.5) * vfx.shake;
    final cx = camX + sx, cy = camY + sy;
    final halfW = size.width / 2 / zoom, halfH = size.height / 2 / zoom;
    final view = Rect.fromLTRB(cx - halfW, cy - halfH, cx + halfW, cy + halfH);
    c
      ..camX = camX
      ..camY = camY
      ..camHalfW = halfW
      ..camHalfH = halfH;
    final cull = view.inflate(160);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(zoom);
    canvas.translate(-cx, -cy);

    env.drawGround(canvas, view, time);
    env.drawPaths(canvas, _paths, 78);
    env.drawDecor(canvas, view, time);
    vfx.renderGround(canvas);

    // Ground areas (telegraphs, trails, heals).
    for (final a in snap.areas) {
      if (!cull.contains(Offset(a.x, a.y))) continue;
      VfxArt.drawArea(canvas, a.spell, a.x, a.y, a.radius,
          delayLeft: a.delay,
          remaining: a.remaining,
          time: time,
          friendly: a.team == c.myTeam);
    }

    // Areas revealed by a seer bloom.
    for (final z in snap.reveals) {
      if (!cull.inflate(z.r).contains(Offset(z.x, z.y))) continue;
      _drawReveal(canvas, z);
    }

    // Obstacle bases.
    final map = s.map;
    final stones = map.runestones;
    map.forEachNear(cull.left, cull.top, cull.right, cull.bottom, (o) {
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

    // Interactive props.
    for (final pr in map.props) {
      if (!cull.contains(Offset(pr.x, pr.y))) continue;
      final grow = pr.id < snap.propGrow.length ? snap.propGrow[pr.id] : 1.0;
      PropArt.paint(canvas, pr.type, pr.x, pr.y, time,
          grow: grow, fuse: snap.propFuse[pr.id] ?? 0, angle: pr.angle, seed: pr.id);
    }

    // Loot.
    for (final l in snap.loot) {
      if (!cull.contains(Offset(l.x, l.y))) continue;
      if (l.kind == LootDrop.fruit) {
        PropArt.paintFruit(canvas, l.x, l.y, time, seed: l.id);
      } else if (l.kind == LootDrop.echo) {
        env.drawEchoOrb(canvas, l.x, l.y, l.hero, time);
      } else if (l.kind == LootDrop.orb) {
        _drawAugOrb(canvas, l.x, l.y, l.index, l.id);
      } else {
        env.drawLoot(canvas, l.x, l.y, l.index, time);
      }
    }

    // Ice walls.
    for (final w in snap.walls) {
      VfxArt.drawIceWall(canvas, w.x1, w.y1, w.x2, w.y2, w.remaining, time);
    }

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
    // Jungle monsters.
    for (final m in s.monsters) {
      if (!cull.inflate(m.def.radius * 2).contains(Offset(m.x, m.y))) continue;
      final tr = _monTracks[m.id];
      final atk = m.attacking ? clampD(1 - m.windup / 0.5, 0, 1) : (m.charging ? 0.8 : 0.0);
      MonsterArt.paint(canvas, m.type, m.x, m.y, m.aim, time,
          walk: tr?.walk ?? 0,
          move: tr?.move ?? 0,
          attack: atk,
          hit: math.max(m.hitFlash, tr?.flash ?? 0),
          seed: m.id);
    }

    // Heroes (and Vesper's doubles), then the ones dissolving.
    for (final v in views) {
      if (!cull.contains(Offset(v.x, v.y))) continue;
      _drawHero(canvas, v);
    }
    for (final cp in _corpses) {
      if (!cull.contains(Offset(cp.x, cp.y))) continue;
      HeroArt.paint(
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

    // Projectiles.
    for (final p in s.projectiles) {
      if (!cull.contains(Offset(p.x, p.y))) continue;
      VfxArt.drawProjectile(canvas, p.spell, p.x, p.y, math.atan2(p.dirY, p.dirX), time);
    }

    // Canopies and bushes over heroes.
    final self = _selfView;
    final fx = self?.x ?? camX, fy = self?.y ?? camY;
    map.forEachNear(cull.left, cull.top, cull.right, cull.bottom, (o) {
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

    vfx.renderTop(canvas);

    // Echo probe waves and the probe aim line.
    for (final w in snap.probes) {
      _drawProbe(canvas, w);
    }
    if (s.alive && c.input.probeHeld && c.input.probeDragging) _drawProbeAim(canvas);
    // Target markers (lock / selection under the drag / auto target).
    if (s.alive) _drawTargets(canvas);
    // Aim indicator.
    if (s.alive) _drawAim(canvas);
    _drawTutorialTarget(canvas);

    // Bars and names.
    for (final v in views) {
      if (!cull.contains(Offset(v.x, v.y))) continue;
      _drawBars(canvas, v);
    }
    for (final m in s.monsters) {
      if (!cull.contains(Offset(m.x, m.y))) continue;
      _drawMonsterBar(canvas, m);
    }
    for (final d in s.decoys) {
      if (!cull.contains(Offset(d.x, d.y))) continue;
      final e = s.entry(d.owner);
      if (e == null) continue;
      if (e.team == c.myTeam) {
        final tp = _label('MIRAGE', 11, const Color(0xFFF08CC0));
        tp.paint(canvas, Offset(d.x - tp.width / 2, d.y - 58 - tp.height));
      } else {
        _drawBars(canvas, _decoyView(d));
      }
    }

    // Floating texts.
    for (final t in _texts) {
      final a = clampD(t.life / t.maxLife * 1.6, 0, 1);
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, a));
      t.tp.paint(canvas, Offset(t.x - t.tp.width / 2, t.y - t.tp.height / 2));
      canvas.restore();
    }

    _drawZone(canvas, view);
    canvas.restore();

    _drawFog(canvas, size);
    if (_hurt > 0) _drawHurt(canvas, size);
  }

  // ---------------------------------------------------------------- heroes

  void _drawHero(Canvas canvas, PlayerView v) {
    final e = s.entry(v.id);
    if (e == null) return;
    final tr = _tracks[v.id];
    final hv = _hv
      ..heroIndex = e.hero
      ..aim = v.aim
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
      ..runes = v.runes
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
    if (v.has(PF.inBush) && e.team == c.myTeam) hv.opacity = math.min(hv.opacity, 0.75);
    if (v.airborne) {
      // Thrown: ground shadow, hero lifted and slightly bigger.
      _paint
        ..color = const Color(0x55000000)
        ..shader = null;
      canvas.drawOval(Rect.fromCenter(center: Offset(v.x, v.y + 6), width: 44, height: 20), _paint);
      canvas.save();
      canvas.translate(v.x, v.y - 26);
      canvas.scale(1.18);
      HeroArt.paint(canvas, 0, 0, hv);
      canvas.restore();
      return;
    }
    HeroArt.paint(canvas, v.x, v.y, hv);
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
      ..charge = 0
      ..revealed = false;
    HeroArt.paint(canvas, d.x, d.y, hv);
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
        : (v.channel == Channel.runestone ? const Color(0xFF5CF2E6) : const Color(0xFFFFD45C));
    canvas.drawArc(Rect.fromCircle(center: Offset(v.x, v.y), radius: r), -math.pi / 2,
        math.pi * 2 * v.channelProgress, false, _stroke);
  }

  /// Augment orb pile on the ground (violet, floating).
  void _drawAugOrb(Canvas canvas, double x, double y, int amount, int seed) {
    final n = amount.clamp(1, 3);
    for (var k = 0; k < n; k++) {
      final a = seed * 1.7 + k * math.pi * 2 / n + time * 0.8;
      final ox = n == 1 ? 0.0 : math.cos(a) * 9;
      final oy = (n == 1 ? 0.0 : math.sin(a) * 6) + math.sin(time * 3 + k + seed) * 3 - 6;
      final c0 = Offset(x + ox, y + oy);
      _paint
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawOval(Rect.fromCenter(center: Offset(x + ox, y + 8), width: 14, height: 6), _paint);
      _paint
        ..maskFilter = null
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

  void _drawMonsterTelegraph(Canvas canvas, MonsterView m) {
    final def = m.def;
    final total = def.specialWindup <= 0 ? 1.0 : def.specialWindup;
    final prog = clampD(1 - m.specialWindup / total, 0, 1);
    final fill = Paint()..color = Color.fromRGBO(255, 60, 40, 0.10 + 0.12 * prog);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Color.fromRGBO(255, 90, 60, 0.55 + 0.4 * prog);
    final inner = Paint()..color = Color.fromRGBO(255, 80, 40, 0.28);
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

  void _drawMonsterBar(Canvas canvas, MonsterView m) {
    final def = m.def;
    final epic = def.epic;
    final w = epic ? 130.0 : (def.radius > 30 ? 66.0 : 50.0);
    final h = epic ? 9.0 : 6.5;
    final x = m.x - w / 2, y = m.y - def.radius - (epic ? 40 : 24);
    _paint.color = const Color(0xCC0B0F14);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, y - 2, w + 4, h + 4), const Radius.circular(4)), _paint);
    _paint.color = epic ? const Color(0xFFE0603A) : const Color(0xFFE8A93A);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w * clampD(m.hp / m.maxHp, 0, 1), h), const Radius.circular(3)),
        _paint);
    final tp = epic
        ? _label(def.name.toUpperCase(), 13, const Color(0xFFFFC58A))
        : _label(def.name, 10.5, const Color(0xFFF0D7A8), bold: false);
    tp.paint(canvas, Offset(m.x - tp.width / 2, y - tp.height - 2));
  }

  /// Jungle camp ground: trampled den with claw marks, and the respawn timer
  /// when the camp is empty.
  void _drawCampDen(Canvas canvas, CampSpot cp, int timer) {
    const r = 120.0;
    final empty = timer > 0;
    _paint
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.radial(Offset(cp.x, cp.y), r, [
        const Color(0x40281A0E),
        const Color(0x30281A0E),
        const Color(0x00281A0E),
      ], [0, 0.7, 1]);
    canvas.drawCircle(Offset(cp.x, cp.y), r, _paint);
    _paint.shader = null;
    // claw marks around the den
    _paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = const Color(0x55120B06);
    for (var k = 0; k < 4; k++) {
      final a = k * math.pi / 2 + cp.id * 0.7;
      final cx = cp.x + math.cos(a) * r * 0.78, cy = cp.y + math.sin(a) * r * 0.78;
      for (var j = -1; j <= 1; j++) {
        final ox = -math.sin(a) * j * 6, oy = math.cos(a) * j * 6;
        canvas.drawLine(Offset(cx + ox - math.cos(a) * 10, cy + oy - math.sin(a) * 10),
            Offset(cx + ox + math.cos(a) * 10, cy + oy + math.sin(a) * 10), _paint);
      }
    }
    // dashed boundary
    _paint
      ..strokeWidth = 2
      ..color = empty ? const Color(0x33FFFFFF) : const Color(0x55E8A93A);
    for (var k = 0; k < 24; k += 2) {
      final a0 = k * math.pi / 12, a1 = (k + 1) * math.pi / 12;
      canvas.drawArc(Rect.fromCircle(center: Offset(cp.x, cp.y), radius: r * 0.92), a0, a1 - a0, false, _paint);
    }
    _paint
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.butt;
    if (empty) {
      final name = cp.type < Monsters.campNames.length ? Monsters.campNames[cp.type] : '';
      final t1 = _label('${timer}s', 18, const Color(0xCCF0D7A8));
      t1.paint(canvas, Offset(cp.x - t1.width / 2, cp.y - t1.height / 2));
      final t2 = _label(name, 10, const Color(0x99F0D7A8), bold: false);
      t2.paint(canvas, Offset(cp.x - t2.width / 2, cp.y + t1.height / 2));
    }
  }

  static final Map<String, TextPainter> _nameCache = {};

  TextPainter _label(String text, double size, Color color, {bool bold = true}) {
    final key = '$text|$size|${color.value}|$bold';
    return _nameCache.putIfAbsent(key, () {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: size,
            color: color,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1))],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (_nameCache.length > 400) _nameCache.clear();
      return tp;
    });
  }

  void _drawBars(Canvas canvas, PlayerView v) {
    if (!v.has(PF.alive)) return;
    final e = s.entry(v.id);
    if (e == null) return;
    final isMe = v.id == c.myId;
    final ally = e.team == c.myTeam;
    const w = 64.0, h = 8.0;
    final x = v.x - w / 2, y = v.y - 58;
    final maxHp = v.has(PF.downed) ? GameConfig.downedHp : v.maxHp;
    final total = maxHp + math.max(v.maxShield, v.shield);
    _paint.color = const Color(0xCC0B0F14);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, y - 2, w + 4, h + 4), const Radius.circular(4)), _paint);
    final hpW = w * clampD(v.hp, 0, maxHp) / total;
    _paint.color = v.has(PF.downed)
        ? const Color(0xFFFF7A3D)
        : isMe
            ? const Color(0xFF5BE37D)
            : ally
                ? const Color(0xFF4DB3FF)
                : const Color(0xFFFF4D5E);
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
    final img = PortraitCache.of(e.hero);
    if (img != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: lc, radius: pr)));
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCircle(center: lc, radius: pr), PortraitCache.paint);
      canvas.restore();
    }
    _stroke
      ..strokeWidth = 2
      ..color = v.flags2 & 3 != 0
          ? const Color(0xFFFF9F43)
          : isMe
              ? const Color(0xFF5BE37D)
              : ally
                  ? const Color(0xFF4DB3FF)
                  : const Color(0xFFFF4D5E);
    canvas.drawCircle(lc, pr + 0.5, _stroke);
    // level chip
    final lv = lc + const Offset(-pr * 0.72, pr * 0.72);
    _paint.color = const Color(0xF0120C1A);
    canvas.drawCircle(lv, 7, _paint);
    _stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFC9A24A);
    canvas.drawCircle(lv, 7, _stroke);
    final lt = _label('${v.level}', 9, const Color(0xFFFFE9A8));
    lt.paint(canvas, lv - Offset(lt.width / 2, lt.height / 2));
    // ticks every 250 hp
    _paint.color = const Color(0x66000000);
    for (var k = 250.0; k < maxHp; k += 250) {
      final tx = x + w * k / total;
      canvas.drawRect(Rect.fromLTWH(tx, y, 1, h), _paint);
    }
    // mana (self and allies)
    if ((isMe || ally) && !v.has(PF.downed)) {
      _paint.color = const Color(0xCC0B0F14);
      canvas.drawRect(Rect.fromLTWH(x - 1, y + h + 1, w + 2, 5), _paint);
      _paint.color = const Color(0xFF3D7BFF);
      canvas.drawRect(Rect.fromLTWH(x, y + h + 2, w * clampD(v.manaFrac, 0, 1), 3), _paint);
    }
    if (!isMe) {
      final tp = _label(e.name, 12, ally ? const Color(0xFFBFE6FF) : const Color(0xFFFFD6D6));
      tp.paint(canvas, Offset(v.x - tp.width / 2, y - tp.height - 2));
      // augments carried: a juicy (and dangerous) target
      if (!ally && v.augCount > 0) {
        final at = _label('${v.augCount}', 11, const Color(0xFFFFC94D));
        final ax = v.x + tp.width / 2 + 6, ay = y - at.height / 2 - 2;
        _paint.color = const Color(0xFFFFC94D);
        canvas.drawPath(
            Path()
              ..moveTo(ax + 4, ay - 5)
              ..lineTo(ax + 8, ay)
              ..lineTo(ax + 4, ay + 5)
              ..lineTo(ax, ay)
              ..close(),
            _paint);
        at.paint(canvas, Offset(ax + 10, y - at.height - 2));
      }
    }
    if (v.has(PF.downed)) {
      final tp = _label('À TERRE ${v.downedTimer.ceil()}s', 11, const Color(0xFFFFB27A));
      tp.paint(canvas, Offset(v.x - tp.width / 2, v.y + 34));
    }
  }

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
    canvas.drawRect(
        shaft,
        Paint()
          ..shader = ui.Gradient.linear(shaft.bottomCenter, shaft.topCenter,
              [gold.withOpacity(0.45), gold.withOpacity(0)]));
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

  /// Wave front: a bright crescent across the direction plus a fading trail.
  void _drawProbe(Canvas canvas, ProbeView w) {
    final col = w.mine ? const Color(0xFF8CF6FF) : const Color(0xFFFF7FA8);
    final h = Offset(w.x, w.y);
    final dir = Offset(w.dirX, w.dirY);
    final n = Offset(-w.dirY, w.dirX);
    _paint
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(h, h - dir * 520, [col.withOpacity(0.55), col.withOpacity(0)]);
    canvas.drawPath(
        Path()
          ..moveTo(h.dx + n.dx * 34, h.dy + n.dy * 34)
          ..lineTo(h.dx - n.dx * 34, h.dy - n.dy * 34)
          ..lineTo(h.dx - dir.dx * 520, h.dy - dir.dy * 520)
          ..close(),
        _paint);
    _paint.shader = null;
    final a = math.atan2(w.dirY, w.dirX);
    _stroke
      ..strokeWidth = 7
      ..color = col.withOpacity(0.35);
    canvas.drawArc(Rect.fromCircle(center: h - dir * 60, radius: 150), a - 0.55, 1.1, false, _stroke);
    _stroke
      ..strokeWidth = 3
      ..color = const Color(0xE6FFFFFF);
    canvas.drawArc(Rect.fromCircle(center: h - dir * 60, radius: 150), a - 0.45, 0.9, false, _stroke);
  }

  void _drawProbeAim(Canvas canvas) {
    final i = c.input;
    final l = math.sqrt(i.probeDX * i.probeDX + i.probeDY * i.probeDY);
    if (l < 1) return;
    final dx = i.probeDX / l, dy = i.probeDY / l;
    final o = Offset(s.selfX, s.selfY);
    _stroke
      ..strokeWidth = 4
      ..color = const Color(0x997FE6FF);
    for (var k = 0; k < 40; k++) {
      final a = o + Offset(dx, dy) * (60.0 + k * 90);
      canvas.drawLine(a, a + Offset(dx, dy) * 50, _stroke);
    }
  }

  void _drawTargets(Canvas canvas) {
    final lock = c.targetPos(c.lockedId);
    if (lock != null) _targetRing(canvas, lock, const Color(0xFFFF4D5E), locked: true);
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
        ..color = const Color(0x99FF6B6B);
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

  void _drawAim(Canvas canvas) {
    final aim = c.indicatorAim;
    if (aim == null) return;
    final slot = c.input.heldSlot;
    final me = s.predicted;
    final spell = me.spellFor(slot);
    final x = s.selfX, y = s.selfY;
    final cancel = c.input.cancelHover;
    // Wild Rift style: cool blue indicators, red when about to cancel.
    final base = cancel ? const Color(0xFFFF4D5E) : const Color(0xFF8FE3FF);
    final pulse = 0.5 + 0.5 * math.sin(time * 6);
    final edge = Paint()
      ..color = base.withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final range = spell.range * me.rangeMul;
    final (ax, ay) = aim;
    final ang = math.atan2(ay, ax);

    void rangeRing(double r) {
      canvas.drawCircle(Offset(x, y), r, Paint()..color = base.withOpacity(0.05));
      canvas.drawCircle(
          Offset(x, y),
          r,
          Paint()
            ..color = base.withOpacity(0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
    }

    void impact(double tx, double ty, double r) {
      canvas.drawCircle(
          Offset(tx, ty),
          r,
          Paint()
            ..shader = ui.Gradient.radial(Offset(tx, ty), r,
                [base.withOpacity(0.10), base.withOpacity(0.30 + 0.1 * pulse)], [0.0, 1.0]));
      canvas.drawCircle(Offset(tx, ty), r, edge..strokeWidth = 3);
      canvas.drawCircle(Offset(tx, ty), r * (0.35 + 0.65 * pulse), Paint()
        ..color = base.withOpacity(0.25 * (1 - pulse))
        ..style = PaintingStyle.stroke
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
        canvas.drawRRect(
            r,
            Paint()
              ..shader = ui.Gradient.linear(Offset.zero, Offset(len, 0),
                  [base.withOpacity(0.05), base.withOpacity(0.32)]));
        canvas.drawRRect(r, edge..strokeWidth = 2.5);
        // travelling chevrons show the direction
        final chev = Paint()
          ..color = base.withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        for (var k = 0; k < 3; k++) {
          final cx = ((time * 260 + k * len / 3) % len);
          final w = math.min(hw * 0.7, 12.0);
          canvas.drawLine(Offset(cx - w, -w), Offset(cx, 0), chev);
          canvas.drawLine(Offset(cx - w, w), Offset(cx, 0), chev);
        }
        if (charge > 0) {
          canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTWH(0, -hw, len * charge, hw * 2), Radius.circular(hw)),
              Paint()..color = const Color(0xFFFFD45C).withOpacity(0.35));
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
          canvas.drawPath(arrow, Paint()..color = base.withOpacity(0.85));
        }
      case AimShape.circle:
        rangeRing(range);
        final tx = x + ax, ty = y + ay;
        canvas.drawLine(Offset(x, y), Offset(tx, ty),
            Paint()
              ..color = base.withOpacity(0.35)
              ..strokeWidth = 2);
        final rr = spell.kind == SpellKind.blink ? 30.0 : math.max(spell.radius, 30.0);
        impact(tx, ty, rr);
      case AimShape.cone:
        final r = spell.kind == SpellKind.melee ? spell.range + 20 : range;
        rangeRing(r);
        final rect = Rect.fromCircle(center: Offset(x, y), radius: r);
        final p = Path()
          ..moveTo(x, y)
          ..arcTo(rect, ang - spell.angle / 2, spell.angle, false)
          ..close();
        canvas.drawPath(
            p,
            Paint()
              ..shader = ui.Gradient.radial(Offset(x, y), r,
                  [base.withOpacity(0.06), base.withOpacity(0.30 + 0.08 * pulse)]));
        canvas.drawPath(p, edge..strokeWidth = 2.5);
      case AimShape.wall:
        rangeRing(range);
        final tx = x + ax, ty = y + ay;
        final px = -math.sin(ang), py = math.cos(ang);
        final half = spell.length / 2;
        canvas.drawLine(Offset(tx - px * half, ty - py * half), Offset(tx + px * half, ty + py * half),
            Paint()
              ..color = base.withOpacity(0.45)
              ..strokeWidth = spell.radius * 2
              ..strokeCap = StrokeCap.round);
        canvas.drawLine(Offset(tx - px * half, ty - py * half), Offset(tx + px * half, ty + py * half),
            edge..strokeWidth = 2);
      case AimShape.self:
        impact(x, y, math.max(spell.radius, 60.0));
    }
  }

  // ---------------------------------------------------------------- zone/fog

  void _drawZone(Canvas canvas, Rect view) {
    final z = s.zone;
    final outer = view.inflate(400);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer)
      ..addOval(Rect.fromCircle(center: Offset(z.x, z.y), radius: math.max(z.r, 1)));
    canvas.drawPath(path, _paint..color = const Color(0x6A5B1E8C));
    final pulse = 0.6 + 0.4 * math.sin(time * 3);
    _stroke
      ..strokeWidth = 22
      ..color = Color.fromRGBO(170, 80, 255, 0.18 * pulse);
    canvas.drawCircle(Offset(z.x, z.y), z.r, _stroke);
    _stroke
      ..strokeWidth = 5
      ..color = const Color(0xFFD08CFF);
    canvas.drawCircle(Offset(z.x, z.y), z.r, _stroke);
    // next zone (dashed)
    if (z.toR > 1 && (z.toR - z.r).abs() > 2) {
      _stroke
        ..strokeWidth = 3
        ..color = const Color(0xCCFFFFFF);
      const seg = 40;
      final rect = Rect.fromCircle(center: Offset(z.toX, z.toY), radius: z.toR);
      for (var i = 0; i < seg; i++) {
        final a = i * math.pi * 2 / seg + time * 0.05;
        canvas.drawArc(rect, a, math.pi / seg, false, _stroke);
      }
    }
  }

  /// Fog of war: dark everywhere except the vision of the team (own hero,
  /// allies, own reveal zones). Panning the camera shows the dark map.
  void _drawFog(Canvas canvas, Size size) {
    final srcs = <(double, double, double)>[];
    if (s.alive) {
      srcs.add((s.selfX, s.selfY, _fogR));
    } else {
      final f = _focus();
      if (f != null) srcs.add((f.$1, f.$2, _fogR));
    }
    final perspective = s.alive ? c.myId : s.latest?.perspective;
    for (final v in s.views) {
      if (v.id == c.myId || v.id == perspective || !v.has(PF.alive)) continue;
      final e = s.entry(v.id);
      if (e == null || e.team != c.myTeam) continue;
      srcs.add((v.x, v.y, Heroes.byIndex(e.hero).vision));
    }
    final snap = s.latest;
    if (snap != null) {
      for (final r in snap.reveals) {
        srcs.add((r.x, r.y, r.r));
      }
    }
    Offset scr(double x, double y) =>
        Offset(size.width / 2 + (x - camX) * zoom, size.height / 2 + (y - camY) * zoom);
    final screen = Offset.zero & size;
    // Sources whose light reaches the screen.
    final onScreen = [
      for (final f in srcs)
        if (Rect.fromCircle(center: scr(f.$1, f.$2), radius: f.$3 * zoom * 1.08).overlaps(screen)) f
    ];
    if (onScreen.isEmpty) {
      canvas.drawRect(screen, _paint..color = _fogDark);
      return;
    }
    if (onScreen.length == 1) {
      // Fast path: one radial gradient, no offscreen layer.
      final f = onScreen.first;
      final center = scr(f.$1, f.$2);
      final shader = ui.Gradient.radial(center, f.$3 * zoom * 1.08, const [
        Color(0x00060A10),
        Color(0x00060A10),
        Color(0xB0060A10),
        _fogDark,
      ], const [
        0,
        0.80,
        0.93,
        1.0
      ]);
      canvas.drawRect(screen, Paint()..shader = shader);
      return;
    }
    canvas.saveLayer(screen, Paint());
    canvas.drawRect(screen, Paint()..color = _fogDark);
    final hole = Paint()..blendMode = BlendMode.dstOut;
    for (final f in onScreen) {
      final center = scr(f.$1, f.$2);
      final r = f.$3 * zoom * 1.08;
      hole.shader = ui.Gradient.radial(center, r, const [
        Color(0xFF000000),
        Color(0xFF000000),
        Color(0x30000000),
        Color(0x00000000),
      ], const [
        0,
        0.80,
        0.93,
        1.0
      ]);
      canvas.drawCircle(center, r, hole);
    }
    canvas.restore();
  }

  static const _fogDark = Color(0xC4060A10);

  void _drawHurt(Canvas canvas, Size size) {
    final shader = ui.Gradient.radial(size.center(Offset.zero), size.longestSide * 0.6, [
      const Color(0x00FF0000),
      Color.fromRGBO(200, 0, 20, 0.45 * _hurt),
    ], const [
      0.55,
      1
    ]);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  // ================================================================ events

  void _float(String text, double x, double y, Color color, {double size = 18, double life = 0.9}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          color: color,
          shadows: const [Shadow(color: Color(0xE6000000), blurRadius: 4, offset: Offset(0, 1.5))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _texts.add(_FloatText(tp, x + (math.Random().nextDouble() - 0.5) * 24, y - 40, life));
    if (_texts.length > 40) _texts.removeAt(0);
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
          _float('-${e.value.round()}', e.x, e.y, const Color(0xFFFF6B6B), size: 16);
        } else if (e.b == my || s.entry(e.b)?.team == c.myTeam) {
          final big = e.value >= 150;
          _float('${e.value.round()}', e.x, e.y,
              e.extra == -2 ? const Color(0xFFFF9F43) : (big ? const Color(0xFFFFD45C) : const Color(0xFFFFFFFF)),
              size: big ? 22 : 17);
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
      case EventType.hit:
        vfx.onHit(e.extra, e.x, e.y);
      case EventType.projectileEnd:
        vfx.onProjectileEnd(e.extra, e.x, e.y);
      case EventType.explosion:
        vfx.onExplosion(e.extra, e.x, e.y, e.value);
      case EventType.meteor:
        vfx.onMeteor(e.x, e.y);
      case EventType.ignite:
        vfx.onIgnite(e.x, e.y);
        _float('EMBRASEMENT', e.x, e.y - 10, const Color(0xFFFF8A3D), size: 14, life: 1.1);
      case EventType.freeze:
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
      case EventType.revived:
        vfx.onRevive(e.x, e.y);
      case EventType.eliminated:
        vfx.onDeath(e.x, e.y, e.extra);
        final victim = s.entry(e.a);
        if (victim != null) {
          _corpses.add(_Corpse(victim.hero, e.x, e.y, _aims[e.a] ?? 0,
              e.a == my ? 1 : (victim.team == c.myTeam ? 2 : 3)));
        }
        if (e.b == my) _float('ÉLIMINATION', e.x, e.y - 20, const Color(0xFFFFD45C), size: 20, life: 1.4);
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
        if (e.b == my || e.a == my) {
          _float(e.extra == 1 ? 'BRUT !' : 'CRITIQUE !', e.x, e.y - 34,
              e.extra == 1 ? const Color(0xFFFFFFFF) : const Color(0xFFFFB020),
              size: 15, life: 1.0);
        }
      case EventType.monsterHit:
        for (final m in s.monsters) {
          if ((m.id & 0x7FFF) == e.a) _monTracks[m.id]?.flash = 1;
        }
        vfx.onHit(e.extra, e.x, e.y);
        if (e.b == my || s.entry(e.b)?.team == c.myTeam) {
          _float('${e.value.round()}', e.x, e.y, const Color(0xFFFFE6B0), size: 14, life: 0.7);
        }
      case EventType.monsterAttack:
        vfx.onHit(Spells.shadowBlade.index, e.x, e.y);
      case EventType.monsterBolt:
        vfx.onCast(Spells.thorn.index, e.x, e.y, math.atan2(e.y2 - e.y, e.x2 - e.x), e.x2, e.y2);
      case EventType.monsterSpecial:
        break;
      case EventType.monsterKilled:
        vfx.onDeath(e.x, e.y, 0);
        if (e.b == my) _float('+XP', e.x, e.y - 24, const Color(0xFFB98CFF), size: 15, life: 1.0);
      case EventType.epicSpawn:
        vfx.onScan(e.x, e.y, 300);
      case EventType.epicKilled:
        vfx.onDeath(e.x, e.y, 0);
        vfx.shake = math.max(vfx.shake, 6);
        _float(Monsters.epicBuffNames[e.extra % 2].toUpperCase(), e.x, e.y - 40, const Color(0xFFFFD45C),
            size: 22, life: 2.0);
      case EventType.levelUp:
        vfx.onRevive(e.x, e.y);
        if (e.a == my) {
          _float('NIVEAU ${e.value.round()}', e.x, e.y - 50, const Color(0xFFB98CFF), size: 20, life: 1.5);
        }
      case EventType.orbPickup:
        vfx.onPickup(e.x, e.y, 2);
        if (e.a == my) _float('+${e.value.round()} ORBE${e.value >= 2 ? 'S' : ''}', e.x, e.y - 30, const Color(0xFFD9A8FF), size: 14);
      case EventType.augOffer:
        break;
      case EventType.augPicked:
        vfx.onPickup(e.x, e.y, 2);
      case EventType.respawned:
        _spawnAt[e.a] = time;
        vfx.onRevive(e.x, e.y);
        vfx.onScan(e.x, e.y, 120);
      case EventType.lastStand:
        vfx.onPickup(e.x, e.y, 2);
        if (e.a == my) _float('DERNIER SOUFFLE', e.x, e.y - 50, const Color(0xFFFFC94D), size: 18, life: 2);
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
    }
  }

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
        if (!mine) snd.cast(e.extra, x: e.x, y: e.y);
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
        snd.play('shadow_hit', x: e.x, y: e.y);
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

  @override
  void onInteract(Player p) {}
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
