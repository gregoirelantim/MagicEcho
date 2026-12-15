// Visual gallery of all procedural art. Pages selectable with ?page=...
// (heroes, closeup, env, loot, icons, vfx, scene) or with the tabs at the top.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:game_core/data.dart';

import '../game/art/env_art.dart';
import '../game/art/hero_art.dart';
import '../game/art/hero_looks.dart';
import '../game/art/hero_rig.dart';
import '../game/art/hero_style_lab.dart';
import '../game/art/portrait_art.dart';
import '../game/art/icons.dart';
import '../game/art/monster_art.dart';
import '../game/art/prop_art.dart';
import '../game/art/vfx.dart';
import '../game/art/vfx_heroes.dart';

const _pages = ['scene', 'spells', 'roster', 'zoom3', 'anim0', 'proof', 'proofport', 'portraits3', 'style', 'sheet', 'portraits', 'heroes', 'closeup', 'env', 'decor', 'decormap', 'loot', 'icons', 'vfx', 'props', 'monsters', 'newheroes', 'newvfx'];

class ArtGalleryApp extends StatelessWidget {
  const ArtGalleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    final q = Uri.base.queryParameters['page'] ?? 'scene';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Magic Echo – art gallery',
      theme: ThemeData.dark(),
      home: ArtGalleryPage(initialPage: _pages.contains(q) || q.startsWith('anim') || q.startsWith('fx') ? q : 'scene'),
    );
  }
}

class ArtGalleryPage extends StatefulWidget {
  final String initialPage;
  const ArtGalleryPage({super.key, required this.initialPage});

  @override
  State<ArtGalleryPage> createState() => _ArtGalleryPageState();
}

class _ArtGalleryPageState extends State<ArtGalleryPage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  late String _page = widget.initialPage;
  final _GalleryWorld _world = _GalleryWorld();
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      final dt = ((d - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
      _last = d;
      _world.update(dt);
      _time.value = d.inMicroseconds / 1e6;
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0A10),
      body: Stack(children: [
        Positioned.fill(
          child: CustomPaint(painter: _GalleryPainter(_page, _time, _world)),
        ),
        Positioned(
          top: 4,
          right: 6,
          child: Row(
            children: [
              for (final p in _pages)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: GestureDetector(
                    onTap: () => setState(() => _page = p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: p == _page ? const Color(0xCC2B6F7A) : const Color(0x88101018),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(p, style: const TextStyle(fontSize: 11, color: Colors.white)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Shared state that lives across frames (env caches, vfx system).
class _GalleryWorld {
  EnvArt? env;
  final VfxSystem vfx = VfxSystem();
  final VfxSystem sceneVfx = VfxSystem();
  final VfxSystem spellVfx = VfxSystem();
  double t = 0;

  // ---- 'spells' sheet: 7 heroes x 5 spells, looping cast -> impact, with
  // an optional freeze time (?freeze=s) for deterministic screenshots
  static const double spellCycle = 2.4, spellHit = 0.45;
  double spellT = 0;
  final double freeze = double.tryParse(Uri.base.queryParameters['freeze'] ?? '') ?? 0;

  static List<SpellDef> heroSpells(int h) {
    final d = Heroes.all[h];
    return [d.basic, d.spell1, d.spell2, d.spell3, d.ultimate];
  }

  static Offset spellCell(int r, int k) => Offset(150 + k * 770.0, 210 + r * 292.0);

  static double spellRange(SpellDef d) => math.min(d.range > 0 ? d.range : 300, 520);

  void _spellStep(double dt) {
    final u0 = spellT % spellCycle;
    spellT += dt;
    final u1 = spellT % spellCycle;
    if (u1 >= u0) {
      _spellTick(u0, u1);
    } else {
      _spellTick(u0, spellCycle);
      _spellTick(-1, u1);
    }
    spellVfx.update(dt);
  }

  /// Fires the VFX events of one looping spell demo for the phase step u0 -> u1.
  static void spellEvents(VfxSystem sys, SpellDef d, double x0, double y0, double tx, double ty, double u0, double u1) {
    bool cross(double a) => u0 < a && u1 >= a;
    final si = d.index;
    if (cross(0.0001)) sys.onCast(si, x0, y0, 0, tx, ty);
    switch (d.kind) {
      case SpellKind.projectile:
      case SpellKind.volley:
        if (cross(spellHit)) sys.onHit(si, tx, ty);
        if (d.id == 'mark' && cross(spellHit + 1.2)) sys.onMarkDetonate(tx, ty);
      case SpellKind.blast:
        if (cross(spellHit)) sys.onExplosion(si, tx, ty, d.radius);
      case SpellKind.rain:
        for (var m = 0; m < 5; m++) {
          if (cross(0.25 + m * 0.25)) sys.onMeteor(tx + ((m * 37) % 120 - 60), ty + ((m * 53) % 100 - 50));
        }
      case SpellKind.dash:
        if (u1 < 0.3) sys.onDashStep(si, x0 + (tx - x0) * u1 / 0.3, y0, 0);
      case SpellKind.decoy:
        if (cross(1.0)) sys.onExplosion(si, tx, ty, d.radius * 0.6);
      case SpellKind.trap:
        if (cross(1.2)) sys.onExplosion(si, tx, ty, d.radius);
      default:
    }
  }

  void _spellTick(double u0, double u1) {
    for (var r = 0; r < 7; r++) {
      final list = heroSpells(r);
      for (var k = 0; k < 5; k++) {
        final d = list[k];
        final p = spellCell(r, k);
        spellEvents(spellVfx, d, p.dx, p.dy, p.dx + spellRange(d), p.dy, u0, u1);
      }
    }
  }

  // ---- per-hero spell contact sheet: 5 spells x 4 frozen phases, each
  // phase with its own deterministic particle system
  static const List<double> fxPhases = [0.1, 0.3, 0.55, 1.3];
  final Map<int, List<List<VfxSystem>>> _fx = {};

  /// [phase][spell] particle systems, each simulated to its phase.
  List<List<VfxSystem>> fxSheet(int h) => _fx[h] ??= () {
        final list = heroSpells(h);
        final out = <List<VfxSystem>>[];
        for (final ph in fxPhases) {
          final row = <VfxSystem>[];
          for (var k = 0; k < 5; k++) {
            final sys = VfxSystem();
            final d = list[k];
            var u = 0.0;
            while (u < ph) {
              final u1 = math.min(ph, u + 1 / 60);
              spellEvents(sys, d, 0, 0, spellRange(d), 0, u == 0 ? -1 : u, u1);
              sys.update(u1 - u);
              u = u1;
            }
            row.add(sys);
          }
          out.add(row);
        }
        return out;
      }();
  double _nextEvent = 0;
  int _evt = 0;
  double _sceneNext = 0;
  int _sceneEvt = 0;

  void update(double dt) {
    t += dt;
    vfx.update(dt);
    sceneVfx.update(dt);
    if (freeze > 0) {
      // deterministic: simulate straight to the freeze time in fixed steps
      while (spellT < freeze) {
        _spellStep(1 / 60);
      }
    } else {
      _spellStep(dt);
    }
    // looping vfx events for the vfx page (grid of cells 200 wide)
    if (t >= _nextEvent) {
      _nextEvent = t + 1.1;
      for (var i = 0; i < 40; i++) {
        _fireEvent(_evt * 40 + i);
      }
      _evt++;
    }
    if (t >= _sceneNext) {
      _sceneNext = t + 0.9;
      _fireScene(_sceneEvt++);
    }
  }

  static Offset cell(int i) => Offset(110 + (i % 8) * 190.0, 470 + (i ~/ 8) * 92.0);

  void _fireEvent(int n) {
    final i = n % 40;
    final p = cell(i);
    final x = p.dx, y = p.dy;
    switch (i) {
      case 0:
        vfx.onCast(0, x - 40, y, 0, x + 60, y);
      case 1:
        vfx.onHit(0, x, y);
      case 2:
        vfx.onExplosion(2, x, y, 60);
      case 3:
        vfx.onMeteor(x + (n % 3 - 1) * 20, y);
      case 4:
        vfx.onCast(6, x - 50, y, 0, x + 50, y);
      case 5:
        vfx.onCast(12, x - 20, y, 0, x, y);
      case 6:
        vfx.onCast(16, x - 30, y, 0, x, y);
      case 7:
        vfx.onCast(13, x - 50, y, 0, x + 50, y);
      case 8:
        vfx.onCast(14, x, y, 0, x, y);
      case 9:
        vfx.onCast(11, x, y, 0, x, y);
      case 10:
        vfx.onExplosion(19, x, y, 60);
      case 11:
        vfx.onDeath(x, y, n % 6);
      case 12:
        vfx.onPickup(x, y, n % 3);
      case 13:
        vfx.onHeal(x, y);
      case 14:
        vfx.onChestOpen(x, y);
      case 15:
        vfx.onRevive(x, y);
      case 16:
        vfx.onIgnite(x, y);
      case 17:
        vfx.onFreeze(x, y);
      case 18:
        vfx.onWallShatter(x - 50, y - 20, x + 50, y + 20);
      case 19:
        vfx.onScan(x, y, 90);
      case 20:
        vfx.onMarkDetonate(x, y);
      case 21:
        vfx.onRuneStrike(x - 30, y, 0);
      case 22:
        vfx.onTransform(x, y);
      case 23:
        vfx.onEchoPickup(x, y, n % 6);
      case 24:
        vfx.onCast(Spells.glassDagger.index, x - 40, y, 0, x + 60, y);
      case 25:
        vfx.onHit(Spells.glassDagger.index, x, y);
      case 26:
        vfx.onCast(Spells.mirage.index, x, y, 0, x, y);
      case 27:
        vfx.onExplosion(Spells.mirage.index, x, y, 104 * 0.6);
      case 28:
        vfx.onExplosion(Spells.shadowTrap.index, x, y, 73 * 0.7);
      case 29:
        vfx.onCast(Spells.smokeVeil.index, x - 60, y, 0, x, y);
      case 30:
        vfx.onHit(Spells.shadowBlade.index, x, y);
      case 31:
        vfx.onCast(Spells.hammerSwing.index, x - 30, y, 0, x, y);
      case 32:
        vfx.onCast(Spells.emberOrb.index, x - 40, y, 0, x + 60, y);
      case 33:
        vfx.onHit(Spells.emberOrb.index, x, y);
      case 34:
        vfx.onHit(Spells.frostLance.index, x, y);
      case 35:
        vfx.onExplosion(Spells.brambles.index, x, y, 150 * 0.5);
      case 36:
        vfx.onHit(Spells.voidKunai.index, x, y);
      case 37:
        vfx.onCast(Spells.shockwave.index, x - 70, y, 0, x, y);
      case 38:
        vfx.onHit(Spells.bindingArrow.index, x, y);
      case 39:
        vfx.onCast(Spells.glassStep.index, x - 70, y, 0, x + 70, y);
    }
    // continuous dash trail demo
  }

  void _fireScene(int n) {
    switch (n % 6) {
      case 0:
        sceneVfx.onCast(0, 620, 330, -0.3, 900, 250);
      case 1:
        sceneVfx.onHit(0, 860, 262);
      case 2:
        sceneVfx.onExplosion(2, 760, 470, 125);
      case 3:
        sceneVfx.onCast(16, 330, 420, 0.4, 380, 440);
      case 4:
        sceneVfx.onMeteor(860, 440);
      case 5:
        sceneVfx.onPickup(420, 200, 2);
    }
  }
}

class _GalleryPainter extends CustomPainter {
  final String page;
  final ValueNotifier<double> time;
  final _GalleryWorld world;
  _GalleryPainter(this.page, this.time, this.world) : super(repaint: time);

  static final TextPainter _tp = TextPainter(textDirection: TextDirection.ltr);

  void label(Canvas c, String s, double x, double y, {double size = 12, Color color = const Color(0xCCFFFFFF)}) {
    _tp.text = TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w600));
    _tp.layout();
    _tp.paint(c, Offset(x - _tp.width / 2, y));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final env = world.env ??= EnvArt(seed: 7);
    // fit a 1600x900 design space
    final s = math.min(size.width / 1600, size.height / 900);
    canvas.save();
    canvas.translate((size.width - 1600 * s) / 2, (size.height - 900 * s) / 2);
    canvas.scale(s);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 1600, 900));
    if (page.startsWith('fx')) {
      _fxSheet(canvas, env, (int.tryParse(page.substring(2)) ?? 0).clamp(0, 6));
      canvas.restore();
      return;
    }
    if (page.startsWith('anim')) {
      _anim(canvas, env, t, int.tryParse(page.substring(4)) ?? 0);
      canvas.restore();
      return;
    }
    switch (page) {
      case 'spells':
        _spells(canvas, env, t);
      case 'roster':
        _roster(canvas, env, t);
      case 'zoom3':
        _zoom3(canvas, env, t);
      case 'proof':
        _proof(canvas, env, t);
      case 'proofport':
        _proofPort(canvas, t);
      case 'portraits3':
        _portraits3(canvas, t);
      case 'style':
        _style(canvas, env, t);
      case 'monsters':
        _monsters(canvas, env, t);
      case 'sheet':
        _sheet(canvas, env, t);
      case 'props':
        _props(canvas, env, t);
      case 'portraits':
        _portraits(canvas, t);
      case 'heroes':
        _heroes(canvas, env, t);
      case 'newheroes':
        _newHeroes(canvas, env, t);
      case 'newvfx':
        _newVfx(canvas, env, t);
      case 'closeup':
        _closeup(canvas, env, t);
      case 'env':
        _env(canvas, env, t);
      case 'decor':
        _decor(canvas, env, t);
      case 'decormap':
        _decorMap(canvas, env, t);
      case 'loot':
        _loot(canvas, env, t);
      case 'icons':
        _icons(canvas, env, t);
      case 'vfx':
        _vfx(canvas, env, t);
      default:
        _scene(canvas, env, t);
    }
    canvas.restore();
  }

  // ------------------------------------------------------------------ heroes
  void _heroes(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    const states = [
      'idle',
      'aim ↖',
      'walk',
      'cast',
      'spell',
      'hit',
      'frozen',
      'stun+mark',
      'rooted+slow',
      'buffed',
      'burn/chill',
      'downed',
    ];
    for (var j = 0; j < states.length; j++) {
      label(c, states[j], 150 + j * 122.0, 12);
    }
    for (var i = 0; i < Heroes.all.length; i++) {
      final y = 82 + i * 120.0;
      label(c, Heroes.all[i].name, 40, y - 8);
      for (var j = 0; j < states.length; j++) {
        final x = 150 + j * 122.0;
        final v = HeroVisual()
          ..heroIndex = i
          ..time = t + i * 0.37
          ..aim = 0.35 * math.sin(t * 0.7 + j)
          ..ring = j == 0 ? 1 : (j == 11 ? 2 : (j.isEven ? 3 : 2));
        switch (j) {
          case 1:
            v.aim = -2.4;
          case 2:
            v.moveAmount = 1;
            v.walkPhase = t * 9;
            v.aim = t * 0.8;
          case 3:
            v.castSlot = 0;
            v.castTime = (t * 1.2) % 1.0;
          case 4:
            v.castSlot = 3;
            v.castTime = (t * 0.8) % 1.2;
            v.channeling = i == 5;
            v.charge = i == 5 ? (t * 0.6) % 1.0 : 0;
            v.runes = 3;
          case 5:
            v.hitFlash = (1 - (t * 2) % 1.0);
          case 6:
            v.frozen = true;
          case 7:
            v.stunned = true;
            v.marked = true;
            v.revealed = i.isOdd;
            v.silenced = i.isEven;
          case 8:
            v.rooted = true;
            v.slowed = true;
          case 9:
            v.buffed = true;
            v.barrier = i == 4;
            v.runes = i == 4 ? 2 : 0;
            v.form = i == 2 ? 1 : 0;
          case 10:
            v.burnStacks = 1 + (i % 3);
            v.chillStacks = 3 - (i % 3);
          case 11:
            v.downed = true;
            v.reviveProgress = (t * 0.3) % 1.0;
        }
        HeroArt.paint(c, x, y, v);
      }
    }
  }

  // New heroes (7-11) next to the first seven at game zoom, close-ups with
  // their live details (trophies, war paint, undying, chain guard), portraits.
  void _newHeroes(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    for (var i = 0; i < Heroes.all.length; i++) {
      final x = 75 + i * 132.0;
      label(c, Heroes.all[i].name, x, 18, size: 13);
      for (var k = 0; k < 2; k++) {
        final v = HeroVisual()
          ..heroIndex = i
          ..time = t + i * 0.3
          ..aim = k == 0 ? 0.4 : -2.2 + 0.3 * math.sin(t)
          ..ring = k == 0 ? 1 : 3
          ..trophies = 12
          ..hpFrac = 0.6;
        if (k == 1) {
          v.castSlot = 0;
          v.castTime = (t * 1.1 + i * 0.13) % 1.0;
        }
        HeroArt.paint(c, x, 92 + k * 110.0, v);
      }
    }
    const notes = ['0 / 5 / 15 / 30 trophées', 'Garde enchaînée', 'tir', 'PV 100 % / 20 % + Refus', 'sphères'];
    for (var n = 0; n < 5; n++) {
      final i = 7 + n;
      final x = 160 + n * 320.0;
      label(c, '${Heroes.all[i].name} — ${notes[n]}', x, 300, size: 13);
      for (var k = 0; k < 2; k++) {
        c.save();
        c.translate(x - 70 + k * 140, 430);
        c.scale(2.2);
        final v = HeroVisual()
          ..heroIndex = i
          ..time = t
          ..aim = k == 0 ? 0.25 : -math.pi / 2 + 0.4
          ..ring = 1
          ..trophies = n == 0 ? const [0, 30][k] : 0
          ..hpFrac = n == 3 ? const [1.0, 0.2][k] : 1
          ..undying = n == 3 && k == 1
          ..buffed = n == 1 && k == 1;
        if (n == 2 && k == 1 || n == 4 && k == 1) {
          v.castSlot = n == 2 ? 0 : 3;
          v.castTime = (t * 0.8) % 1.2;
        }
        if (n == 0 && k == 1) {
          v.trophies = const [0, 5, 15, 30][(t * 0.5).floor() % 4];
        }
        HeroArt.paint(c, 0, 0, v);
        c.restore();
      }
      PortraitArt.paint(c, Rect.fromLTWH(x - 70, 600, 140, 140), i, time: t);
      HeroArt.paintPortrait(c, Rect.fromLTWH(x + 80, 690, 50, 50), i, time: t);
    }
    for (var i = 0; i < 7; i++) {
      HeroArt.paintPortrait(c, Rect.fromLTWH(560 + i * 62.0, 830, 50, 50), i, time: t);
    }
  }

  void _newVfx(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    const areas = ['jaw_trap', 'jaw_trap', 'spike_mine', 'great_hunt', 'chain_arena', 'bounce_grenade', 'gravity_well', 'singularity'];
    for (var k = 0; k < areas.length; k++) {
      final idx = Spells.all.indexWhere((s) => s.id == areas[k]);
      final def = Spells.all[idx];
      final x = 110 + k * 190.0;
      label(c, areas[k] + (k == 0 ? ' (arming)' : ''), x, 40);
      final r = def.radius > 0 ? math.min(def.radius, 90.0) : 80.0;
      final cyc = (t * 0.5) % 1.0;
      VfxArt.drawArea(c, idx, x, 170, r,
          delayLeft: k == 0 ? def.delay * (1 - cyc) : (k >= 4 && k < 7 ? math.max(0.01, def.delay * (1 - cyc)) : 0),
          remaining: 5, time: t, friendly: k.isEven);
    }
    const shots = ['crossbow', 'ricochet_bolt', 'grapple', 'bounce_grenade', 'saw_disc', 'echo_chamber', 'void_orb', 'transposition'];
    for (var k = 0; k < shots.length; k++) {
      final idx = Spells.all.indexWhere((s) => s.id == shots[k]);
      final x = 110 + k * 190.0, y = 380.0;
      label(c, shots[k], x, 320);
      if (shots[k] == 'grapple') HeroVfx.hookChain(c, x - 80, y + 40, x, y, t);
      VfxArt.drawProjectile(c, idx, x + math.sin(t * 2) * 20, y, 0.3, t);
    }
    // chain arena ring
    label(c, 'Arène de chaînes', 400, 480);
    for (var i = 0; i < 12; i++) {
      final a0 = i / 12 * 2 * math.pi, a1 = (i + 0.8) / 12 * 2 * math.pi;
      HeroVfx.chainWall(c, 400 + math.cos(a0) * 150, 660 + math.sin(a0) * 150, 400 + math.cos(a1) * 150,
          660 + math.sin(a1) * 150, 3, t);
    }
    HeroArt.paint(c, 400, 660, HeroVisual()..heroIndex = 8..time = t..ring = 1..aim = 0.3);
    HeroArt.paint(c, 470, 640, HeroVisual()..heroIndex = 0..time = t..ring = 3..aim = 2.8);
    // Hakon among his traps, Nyx in her singularity
    VfxArt.drawArea(c, Spells.jawTrap.index, 900, 640, 52, delayLeft: 0, remaining: 30, time: t, friendly: true);
    HeroArt.paint(c, 820, 640, HeroVisual()..heroIndex = 7..time = t..ring = 1..aim = 0..trophies = 30);
    VfxArt.drawArea(c, Spells.singularity.index, 1250, 660, 180, delayLeft: 0, remaining: 2, time: t, friendly: false);
    HeroArt.paint(c, 1250, 660, HeroVisual()..heroIndex = 4..time = t..ring = 2..slowed = true);
    HeroArt.paint(c, 1100, 560, HeroVisual()..heroIndex = 11..time = t..ring = 3..aim = 0.6..castSlot = 3..castTime = (t % 1.2));
  }

  void _closeup(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    for (var i = 0; i < Heroes.all.length; i++) {
      final x = 115 + i * 228.0;
      for (var k = 0; k < 2; k++) {
        final y = 190 + k * 300.0;
        c.save();
        c.translate(x, y);
        c.scale(2.5);
        final v = HeroVisual()
          ..heroIndex = i
          ..time = t
          ..aim = k == 0 ? 0 : -math.pi / 2 + 0.5 * math.sin(t * 0.5)
          ..ring = k == 0 ? 1 : 3
          ..moveAmount = k == 1 ? 1 : 0
          ..walkPhase = t * 8;
        if (k == 0) {
          v.castSlot = 0;
          v.castTime = (t * 0.7) % 1.4;
        }
        HeroArt.paint(c, 0, 0, v);
        c.restore();
      }
      label(c, Heroes.all[i].name, x, 15, size: 16);
    }
    // special states
    void big(double x, double y, double s, HeroVisual v) {
      c.save();
      c.translate(x, y);
      c.scale(s);
      HeroArt.paint(c, 0, 0, v..time = t);
      c.restore();
    }

    big(160, 760, 2.0, HeroVisual()
      ..heroIndex = 2
      ..form = 1
      ..aim = -math.pi / 2
      ..moveAmount = 1
      ..walkPhase = t * 9);
    label(c, 'Sylve beast', 160, 860, size: 12);
    big(420, 760, 2.0, HeroVisual()
      ..heroIndex = 6
      ..aim = -0.6
      ..opacity = 0.45 + 0.1 * math.sin(t * 2));
    label(c, 'Vesper stealth', 420, 860, size: 12);
    big(660, 760, 2.0, HeroVisual()
      ..heroIndex = 4
      ..aim = 0.3
      ..barrier = true
      ..runes = 3);
    label(c, 'Brann barrier', 660, 860, size: 12);
    big(900, 760, 2.0, HeroVisual()
      ..heroIndex = 5
      ..aim = -0.3
      ..channeling = true
      ..charge = (t * 0.5) % 1.0);
    label(c, 'Kael charge', 900, 860, size: 12);
    big(1140, 760, 2.0, HeroVisual()
      ..heroIndex = 3
      ..aim = 0.2
      ..marked = true
      ..silenced = true
      ..stunned = true);
    label(c, 'stun / mark / silence', 1140, 860, size: 12);
    big(1390, 760, 2.0, HeroVisual()
      ..heroIndex = 1
      ..aim = 0.4
      ..burnStacks = 2
      ..chillStacks = 2
      ..revealed = true);
    label(c, 'burn / chill / revealed', 1390, 860, size: 12);
  }

  // ------------------------------------------------------------------ props
  void _props(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    const names = ['blastBulb', 'sapFruit', 'seerBloom', 'unstableCrystal', 'windRune'];
    // x2 showcase
    for (var i = 0; i < 5; i++) {
      final x = 140 + i * 270.0;
      c.save();
      c.translate(x, 150);
      c.scale(2);
      PropArt.paint(c, i, 0, 0, t, angle: -0.5, seed: i);
      c.restore();
      label(c, '${names[i]} x2', x, 248);
    }
    c.save();
    c.translate(1490, 150);
    c.scale(2);
    PropArt.paintFruit(c, 0, 0, t, seed: 3);
    c.restore();
    label(c, 'fruit x2', 1490, 248);
    // x1 grow states 0 / 0.4 / 1
    for (var i = 0; i < 5; i++) {
      final x0 = 70 + i * 300.0;
      for (var k = 0; k < 3; k++) {
        final g = const [0.0, 0.4, 1.0][k];
        PropArt.paint(c, i, x0 + k * (i == 4 ? 92.0 : 80.0), 345, t, grow: g, angle: 0.3, seed: i + k);
        label(c, 'g $g', x0 + k * (i == 4 ? 92.0 : 80.0), 392, size: 10);
      }
    }
    // crystal fuse, rune angles, fruits, hero for scale
    for (var k = 0; k < 3; k++) {
      final f = const [0.0, 0.5, 0.9][k];
      PropArt.paint(c, 3, 70 + k * 80.0, 490, t, fuse: f, seed: k);
      label(c, 'fuse $f', 70 + k * 80.0, 528, size: 10);
    }
    for (var k = 0; k < 3; k++) {
      PropArt.paint(c, 4, 360 + k * 95.0, 482, t, angle: const [0.0, math.pi / 2, -2.4][k], seed: k);
    }
    for (var k = 0; k < 3; k++) {
      PropArt.paintFruit(c, 640 + k * 30.0, 486 + (k == 1 ? 14 : 0), t, seed: k);
    }
    HeroArt.paint(
        c,
        790,
        486,
        HeroVisual()
          ..heroIndex = 4
          ..time = t
          ..aim = 0.3
          ..ring = 2);
    PropArt.paint(c, 0, 860, 470, t, seed: 2);
    PropArt.paint(c, 1, 930, 490, t, seed: 1);
    PropArt.paint(c, 2, 990, 470, t, seed: 2);
    HeroArt.paint(
        c,
        1060,
        490,
        HeroVisual()
          ..heroIndex = 0
          ..time = t
          ..aim = 2.6
          ..ring = 1);
    PropArt.paint(c, 3, 1130, 480, t, seed: 1);
    PropArt.paint(c, 4, 1230, 486, t, angle: -0.8, seed: 1);
    label(c, 'x1 in context (heroes for scale)', 1010, 528, size: 10);
    // bursts (scaled down), looping
    const bn = ['knock-wave r180 (x0.5)', 'fruit pop', 'reveal cone 900 (x0.33)', 'explosion r170 (x0.5)', 'wind gust 500 (x0.5)'];
    const bx = [130.0, 330.0, 430.0, 920.0, 1110.0];
    const bs = [0.5, 1.0, 0.33, 0.5, 0.5];
    for (var i = 0; i < 5; i++) {
      final p = const [0.32, 0.28, 0.4, 0.3, 0.42][i];
      c.save();
      c.translate(bx[i], 740);
      c.scale(bs[i]);
      PropArt.paintBurst(c, i, 0, 0, p, angle: i == 2 ? -0.15 : 0.0);
      c.restore();
      label(c, '${bn[i]} p=${const [0.32, 0.28, 0.4, 0.3, 0.42][i]}', bx[i] + (i == 2 ? 140 : (i == 4 ? 120 : 0)), 850, size: 11);
    }
  }

  // ------------------------------------------------------------------ v3 proof sheets
  static const List<double> _alphaCut = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 8, -1530];

  void _proofHero(Canvas c, int i, double x, double y, HeroVisual v) {
    final l = HeroLooks.of(i);
    v.heroIndex = i;
    if (l != null) {
      HeroRig.paint(c, x, y, v, l);
    } else {
      HeroArt.paint(c, x, y, v);
    }
  }

  /// Spell sheet: every hero spell looping cast -> projectile -> impact ->
  /// lingering ground effect (world drawn at x0.4).
  void _spells(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x40000000));
    final st = world.spellT;
    final tt = world.freeze > 0 ? st : t;
    final u = st % _GalleryWorld.spellCycle;
    label(c, 'Sorts v3 (lancement · projectile · impact · effet au sol) — monde x0.4', 700, 4, size: 14);
    for (var r = 0; r < 7; r++) {
      final list = _GalleryWorld.heroSpells(r);
      final rowY = _GalleryWorld.spellCell(r, 0).dy * 0.4;
      label(c, Heroes.all[r].name, 24, rowY - 8, size: 12);
      for (var k = 0; k < 5; k++) {
        final p = _GalleryWorld.spellCell(r, k);
        label(c, list[k].name, p.dx * 0.4 + 90, p.dy * 0.4 - 52, size: 10, color: const Color(0xAAFFFFFF));
      }
    }
    c.save();
    c.scale(0.4);
    world.spellVfx.renderGround(c);
    const slots = [0, 1, 2, 5, 3];
    for (var r = 0; r < 7; r++) {
      final list = _GalleryWorld.heroSpells(r);
      for (var k = 0; k < 5; k++) {
        final p = _GalleryWorld.spellCell(r, k);
        _spellStatic(c, list[k], r, slots[k], p.dx, p.dy, u, tt);
      }
    }
    world.spellVfx.renderTop(c);
    c.restore();
  }

  /// Stateless part of a spell demo at phase [u]: projectile, ground area,
  /// wall / mark, and the casting hero.
  void _spellStatic(Canvas c, SpellDef d, int hero, int slot, double x0, double y0, double u, double tt) {
    const hit = _GalleryWorld.spellHit;
    final si = d.index;
    final tx = x0 + _GalleryWorld.spellRange(d), ty = y0;
    {
      {
        switch (d.kind) {
          case SpellKind.projectile:
            if (u < hit) VfxArt.drawProjectile(c, si, x0 + 30 + (tx - x0 - 30) * u / hit, y0, 0, tt);
            if (d.id == 'mark' && u >= hit && u < hit + 1.2) VfxArt.drawShadowMark(c, tx, ty, tt, hit + 1.2 - u);
          case SpellKind.volley:
            if (u < hit) {
              for (final a in const [-0.2, 0.0, 0.2]) {
                final dd = 30 + (tx - x0 - 30) * u / hit;
                VfxArt.drawProjectile(c, si, x0 + math.cos(a) * dd, y0 + math.sin(a) * dd, a, tt);
              }
            }
          case SpellKind.blast:
            final dl = d.delay > 0 ? d.delay : 0.6;
            if (u < hit) {
              VfxArt.drawArea(c, si, tx, ty, d.radius, delayLeft: dl * (1 - u / hit), remaining: 1, time: tt, friendly: false);
            }
          case SpellKind.rain:
            if (u > 0.1) {
              VfxArt.drawArea(c, si, tx, ty, math.min(d.radius, 220), delayLeft: 0, remaining: math.max(0.0, 2.2 - u), time: tt, friendly: false);
            }
          case SpellKind.heal:
            VfxArt.drawArea(c, si, tx, ty, d.radius, delayLeft: 0, remaining: math.max(0.0, 2.0 - u), time: tt, friendly: true);
          case SpellKind.wall:
            VfxArt.drawIceWall(c, tx, ty - 90, tx, ty + 90, math.max(0.0, 2.2 - u), tt);
          case SpellKind.trap:
            if (u < 1.2) {
              VfxArt.drawArea(c, si, tx, ty, d.radius, delayLeft: u < 0.6 ? 0.8 * (1 - u / 0.6) : 0, remaining: 40, time: tt, friendly: true);
            }
          case SpellKind.smoke:
            VfxArt.drawArea(c, si, tx, ty, math.min(d.radius, 230),
                delayLeft: u < 0.3 ? 0.3 - u : 0, remaining: math.max(0.0, (d.duration > 0 ? d.duration : 7) - u * 2.5), time: tt, friendly: true);
          default:
        }
        HeroArt.paint(c, x0, y0, HeroVisual()
          ..heroIndex = hero
          ..aim = 0
          ..time = tt
          ..ring = 1
          ..castSlot = slot
          ..castTime = u
          ..dashing = d.kind == SpellKind.dash && u < 0.3);
      }
    }
  }

  /// Per-hero spell sheet: rows = basic, spell 1-3, ultimate; columns =
  /// cast flash, in flight, impact, lingering.
  void _fxSheet(Canvas c, EnvArt env, int h) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), 3);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x48000000));
    final sys = world.fxSheet(h);
    final list = _GalleryWorld.heroSpells(h);
    label(c, '${Heroes.all[h].name} — sorts : lancement · en vol · impact · effet au sol', 640, 4, size: 15);
    const cols = ['lancement', 'en vol', 'impact', 'au sol'];
    const slots = [0, 1, 2, 5, 3];
    const k = 0.5;
    for (var r = 0; r < 5; r++) {
      label(c, list[r].name, 62, 120 + r * 168.0, size: 12);
    }
    for (var p = 0; p < 4; p++) {
      final cx = 150 + p * 362.0;
      label(c, '${cols[p]}  t=${_GalleryWorld.fxPhases[p]}s', cx + 150, 30, size: 12, color: const Color(0xFFE8C070));
      c.save();
      c.clipRect(Rect.fromLTWH(cx - 30, 44, 356, 856));
      for (var r = 0; r < 5; r++) {
        c.save();
        c.translate(cx, 130 + r * 168.0);
        c.scale(k);
        sys[p][r].renderGround(c);
        _spellStatic(c, list[r], h, slots[r], 0, 0, _GalleryWorld.fxPhases[p], 3 + _GalleryWorld.fxPhases[p]);
        sys[p][r].renderTop(c);
        c.restore();
      }
      c.restore();
    }
  }

  /// Animation contact sheet: 8 frames per action for one hero.
  void _anim(Canvas c, EnvArt env, double t, int hero) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x55000000));
    final h = Heroes.all[hero.clamp(0, 6)];
    label(c, '${h.name} — planche d\'animation (8 images par action)', 800, 2, size: 15);
    const rows = [
      'repos',
      'course',
      'attaque',
      '${'sort'} 1',
      'sort 2',
      'sort 3',
      'ultime',
      'touché',
      'ruée',
      'mort',
      'retour',
    ];
    for (var r = 0; r < rows.length; r++) {
      final y = 62 + r * 76.0;
      label(c, rows[r], 70, y - 8, size: 13);
      for (var f = 0; f < 8; f++) {
        final x = 230 + f * 175.0;
        final u = f / 7;
        final v = HeroVisual()
          ..heroIndex = hero
          ..time = 3 + f * 0.33
          ..ring = 1
          ..aim = 0;
        switch (r) {
          case 1:
            v
              ..moveAmount = 1
              ..walkPhase = f * math.pi / 4
              ..time = 3 + f * 0.05;
          case 2:
          case 3:
          case 4:
          case 5:
          case 6:
            v
              ..castSlot = const [0, 1, 2, 5, 3][r - 2]
              ..castTime = f * (r == 6 ? 0.1 : (r == 2 ? 0.055 : 0.072))
              ..time = 3 + f * 0.06
              ..charge = hero == 5 && r == 2 ? 1 - u : 0;
          case 7:
            v
              ..hitFlash = f == 0 ? 0 : 1 - (f - 1) / 6
              ..time = 3 + f * 0.05;
          case 8:
            v
              ..dashing = f > 0 && f < 7
              ..moveAmount = 1
              ..walkPhase = f * 0.9;
          case 9:
            v.dying = u * 0.98;
          case 10:
            v.spawn = u;
        }
        c.save();
        c.translate(x, y);
        c.scale(0.95);
        HeroArt.paint(c, 0, 0, v);
        c.restore();
      }
    }
  }

  void _zoom3(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    for (var i = 0; i < 7; i++) {
      final x = 200 + (i % 4) * 400.0, y = i < 4 ? 230.0 : 680.0;
      label(c, Heroes.all[i].name, x, y - 215, size: 15);
      c.save();
      c.translate(x, y);
      c.scale(4);
      _proofHero(c, i, 0, 0, HeroVisual()
        ..time = t + i * 0.37
        ..ring = 1
        ..aim = -math.pi / 2);
      c.restore();
    }
  }

  void _roster(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x30000000));
    label(c, 'v3 — les 7 héros (x2 repos · x2 attaque · x1 marche / équipes · silhouettes noires x1)', 800, 6, size: 16);
    for (var i = 0; i < 7; i++) {
      final x = 118 + i * 228.0;
      label(c, Heroes.all[i].name, x, 34, size: 15);
      c.save();
      c.translate(x, 160);
      c.scale(2);
      _proofHero(c, i, 0, 0, HeroVisual()
        ..time = t + i * 0.37
        ..ring = 1
        ..aim = -0.75);
      c.restore();
      c.save();
      c.translate(x, 400);
      c.scale(2);
      _proofHero(c, i, 0, 0, HeroVisual()
        ..time = t + i * 0.37
        ..ring = 3
        ..aim = 0.6
        ..charge = i == 5 ? (t * 0.7) % 1.0 : 0
        ..castSlot = 0
        ..castTime = (t % 1.3) * 0.7);
      c.restore();
      _proofHero(c, i, x - 45, 590, HeroVisual()
        ..time = t + i
        ..ring = 2
        ..aim = math.pi - 0.4
        ..moveAmount = 1
        ..walkPhase = t * 9 + i);
      _proofHero(c, i, x + 45, 590, HeroVisual()
        ..time = t + i * 0.5
        ..ring = 3
        ..aim = -1.2);
      c.saveLayer(Rect.fromCircle(center: Offset(x, 720), radius: 70), Paint()..colorFilter = const ColorFilter.matrix(_alphaCut));
      _proofHero(c, i, x, 720, HeroVisual()
        ..time = t
        ..aim = -0.5);
      c.restore();
      HeroArt.paintPortrait(c, Rect.fromCircle(center: Offset(x, 835), radius: 32), i, time: t);
    }
  }

  void _proof(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x40000000));
    c.drawRect(const Rect.fromLTWH(1010, 0, 590, 900), Paint()..color = const Color(0xD00A0C10));
    label(c, 'v3 A détaillé (rig modulaire)', 330, 8, size: 18);
    label(c, 'v2 actuel', 790, 8, size: 18);
    for (var row = 0; row < 2; row++) {
      final hero = row == 0 ? 0 : 4;
      final y = row == 0 ? 165.0 : 425.0;
      label(c, row == 0 ? 'Pyra' : 'Brann', 30, y - 125, size: 15);
      const names = ['x2 repos', 'x2 marche', 'x2 attaque'];
      for (var k = 0; k < 3; k++) {
        final cx = 120 + k * 170.0;
        label(c, names[k], cx, y + 100, size: 11);
        final v = HeroVisual()
          ..time = t + k * 0.7
          ..ring = k == 0 ? 1 : 3
          ..aim = k == 0 ? 0.35 : (k == 1 ? math.pi - 0.5 : -0.25)
          ..moveAmount = k == 1 ? 1 : 0
          ..walkPhase = t * 9
          ..castTime = k == 2 ? (t % 1.4) * 0.6 : 99;
        c.save();
        c.translate(cx, y);
        c.scale(2);
        _proofHero(c, hero, 0, 0, v);
        c.restore();
      }
      // x1 pair (v3)
      label(c, 'x1', 640, y + 100, size: 11);
      _proofHero(c, hero, 615, y - 20, HeroVisual()..time = t..ring = 2..aim = 0.4);
      _proofHero(c, hero, 665, y + 30, HeroVisual()..time = t + 1..ring = 3..aim = 2.4..moveAmount = 1..walkPhase = t * 9);
      // v2 reference x2 + x1
      c.save();
      c.translate(790, y);
      c.scale(2);
      HeroArt.paint(c, 0, 0, HeroVisual()..heroIndex = hero..time = t..ring = 1..aim = 0.35);
      c.restore();
      HeroArt.paint(c, 930, y + 20, HeroVisual()..heroIndex = hero..time = t..ring = 2..aim = 0.4);
      label(c, 'x2 / x1', 860, y + 100, size: 11);
    }
    // squint test: pure black silhouettes at x1
    label(c, 'test du plissement : silhouettes noires x1 (Pyra et Brann en v3, les autres encore en v2)', 500, 600, size: 13);
    for (var i = 0; i < 7; i++) {
      final x = 90 + i * 135.0, y = 700.0;
      c.saveLayer(Rect.fromCircle(center: Offset(x, y), radius: 66), Paint()..colorFilter = const ColorFilter.matrix(_alphaCut));
      _proofHero(c, i, x, y, HeroVisual()..time = t..aim = -0.5);
      c.restore();
      _proofHero(c, i, x, y + 110, HeroVisual()..time = t..aim = -0.5..ring = 2);
      label(c, Heroes.all[i].name, x, y + 150, size: 11);
    }
    // readability system table
    var ty = 14.0;
    void row(String s, {double size = 10.5, Color color = const Color(0xDDFFFFFF)}) {
      label(c, s, 1305, ty, size: size, color: color);
      ty += size + 6;
    }

    row('Système de lisibilité — 3 slots de silhouette + palette', size: 14);
    ty += 4;
    row('Héros · coiffe · arme tenue · dos/aura · taille · palette · FX', color: const Color(0xFFE8C070));
    row('Pyra · chapeau pointu · bâton+lanterne · robe à queues · M · cramoisi/or · braises');
    row('Glacius · heaume visière+crête · orbe+gantelet · pics de glace · L · cyan glace/argent · givre');
    row('Sylve · couronne de bois · bâton de sève · cape de feuilles · M · mousse/ambre · feuilles');
    row('Umbra · capuche+écharpe · dagues inversées · longues écharpes · S · violet/encre · volutes');
    row('Brann · casque à cornes · marteau 2 mains · cape fourrée · XL · cuivre/acier · runes');
    row('Kael · capuche à plumes · arc long · carquois+plumes · M · sarcelle/or · poussière d\'étoiles');
    row('Vesper · masque+queue de cheval · dagues de verre · manteau de fumée · S · rose/cendre · éclats');
    ty += 8;
    row('Règle : deux héros partagent au plus 1 slot sur 3. Équipe = anneau + liseré + barre de vie.', color: const Color(0xFF9FD8FF));
    ty += 8;
    row('Coiffes libres (16)', color: const Color(0xFFE8C070));
    row('couronne/diadème · masque crâne · heaume à plumet · lunettes+bandana · voile/turban');
    row('cheveux en pics · auréole · tricorne · haut-de-forme · kabuto · crâne de bête');
    row('capuche de renard · bonnet de bouffon · cornes-diadème · capuche de moine · casque ailé');
    row('Armes libres (16)', color: const Color(0xFFE8C070));
    row('faux · épée+bouclier · grimoire · lance/hallebarde · chakram · tromblon · éventail');
    row('fouet/chaîne · espadon · haches jumelles · griffes · luth · encensoir · sceptre');
    row('drapeau de guerre · grande clé/ancre');
    row('Dos / auras libres (15)', color: const Color(0xFFE8C070));
    row('ailes à plumes · ailes mécaniques · bannière · anneau de runes flottantes · queue de bête');
    row('sac/barils · bras mécaniques · familier en orbe · bouclier dans le dos · katana au dos');
    row('chaînes flottantes · halo · épines · manteau de plumes · voile/drapé');
    row('Palettes libres (24 paires primaire/secondaire)', color: const Color(0xFFE8C070));
    row('bleu roi/argent · indigo/or · magenta/noir · orange ambre/brun · citron vert/noir');
    row('jaune/violet · os/rouge · charbon/orange · cuir/turquoise · prune/cuivre');
    row('écarlate sombre/os · bleu nuit/cyan · vert jade/or · blanc/bleu ciel · sable/rouille');
    row('olive/bronze · lilas/argent · corail/sarcelle · acier bleu/ambre · bordeaux/vert');
    row('turquoise/blanc · ocre/noir · rose poudré/or · ardoise/citron');
    row('Tailles : S agile (0.92) · M (1.0) · L (1.04) · XL colosse (1.12+)', color: const Color(0xFF9FD8FF));
  }

  void _portraits3(Canvas c, double t) {
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0xFF0C0E12));
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF6A7078);
    label(c, 'Portraits v3 — cartes (300 px · 64 px · 26 px · puce HUD 48 px)', 800, 8, size: 16);
    for (var i = 0; i < 7; i++) {
      final r = Rect.fromLTWH(22 + i * 225.0, 44, 210, 210);
      PortraitArt.paint(c, r, i, time: t);
      c.drawOval(r.deflate(1), frame..strokeWidth = 2.5);
      label(c, Heroes.all[i].name, r.center.dx, 262, size: 16);
      final a = Rect.fromLTWH(r.left + 50, 310, 43, 43);
      PortraitArt.paint(c, a, i, time: t);
      c.drawOval(a, frame..strokeWidth = 1.2);
      final b = Rect.fromLTWH(r.left + 130, 323, 17, 17);
      PortraitArt.paint(c, b, i, time: t);
      c.drawOval(b, frame..strokeWidth = 0.8);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left + 10, 380, 190, 60), const Radius.circular(12)),
          Paint()..color = const Color(0xFF1A1E26));
      PortraitArt.paint(c, Rect.fromLTWH(r.left + 18, 386, 48, 48), i, time: t);
      label(c, Heroes.all[i].name, r.left + 135, 402, size: 13);
    }
    // a lobby-like row of the 7 at 64 px and a minimap-like row at 26 px
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(200, 480, 1200, 120), const Radius.circular(16)),
        Paint()..color = const Color(0xFF151A22));
    for (var i = 0; i < 7; i++) {
      final a = Rect.fromLTWH(250 + i * 160.0, 498, 84, 84);
      PortraitArt.paint(c, a, i, time: t);
      c.drawOval(a, frame..strokeWidth = 1.6);
    }
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(500, 640, 600, 70), const Radius.circular(12)),
        Paint()..color = const Color(0xFF22302A));
    for (var i = 0; i < 7; i++) {
      final a = Rect.fromLTWH(540 + i * 78.0, 660, 30, 30);
      PortraitArt.paint(c, a, i, time: t);
      c.drawOval(a, frame..strokeWidth = 1);
    }
  }

  void _proofPort(Canvas c, double t) {
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0xFF0C0E12));
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0xFF6A7078);
    // 600 px versions (400 design units at the 1.5x screenshot scale)
    for (var k = 0; k < 2; k++) {
      final hero = k == 0 ? 0 : 4;
      final r = Rect.fromLTWH(20 + k * 420.0, 50, 400, 400);
      PortraitArt.paint(c, r, hero, time: t);
      c.drawOval(r.deflate(1.5), frame);
      label(c, '${Heroes.all[hero].name} — nouveau (600 px)', r.center.dx, 460, size: 15);
      // current portrait for comparison
      final r2 = Rect.fromLTWH(20 + k * 420.0 + 100, 560, 200, 200);
      HeroArt.paintPortrait(c, r2, hero, time: t);
      label(c, 'actuel', r2.center.dx, 770, size: 13);
    }
    // small sizes: 64 px (43 units) and 26 px (17 units)
    label(c, 'petites tailles : 64 px et 26 px', 1200, 50, size: 15);
    for (var k = 0; k < 2; k++) {
      final hero = k == 0 ? 0 : 4;
      final y = 120.0 + k * 230;
      label(c, '${Heroes.all[hero].name} nouveau', 1050, y - 22, size: 12);
      final a = Rect.fromLTWH(1000, y, 43, 43);
      PortraitArt.paint(c, a, hero, time: t);
      c.drawOval(a, frame..strokeWidth = 1.2);
      final b = Rect.fromLTWH(1070, y + 13, 17, 17);
      PortraitArt.paint(c, b, hero, time: t);
      c.drawOval(b, frame..strokeWidth = 0.8);
      label(c, '${Heroes.all[hero].name} actuel', 1300, y - 22, size: 12);
      HeroArt.paintPortrait(c, Rect.fromLTWH(1250, y, 43, 43), hero, time: t);
      HeroArt.paintPortrait(c, Rect.fromLTWH(1320, y + 13, 17, 17), hero, time: t);
      // in context: medallion over a dark HUD chip
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(990, y + 80, 260, 64), const Radius.circular(12)),
          Paint()..color = const Color(0xFF1A1E26));
      PortraitArt.paint(c, Rect.fromLTWH(1000, y + 88, 48, 48), hero, time: t);
      label(c, 'HUD 48 px', 1150, y + 104, size: 12);
    }
  }

  // ------------------------------------------------------------------ style A/B lab
  void _style(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x40000000));
    c.drawRect(const Rect.fromLTWH(798, 0, 4, 900), Paint()..color = const Color(0x66000000));
    label(c, 'A · top-down poli (rotation libre)', 400, 14, size: 20);
    label(c, 'B · vue 3/4 inclinée (flip gauche/droite)', 1200, 14, size: 20);
    for (var opt = 0; opt < 2; opt++) {
      final ox = opt * 800.0;
      for (var row = 0; row < 2; row++) {
        final hero = row == 0 ? 0 : 4;
        final y = row == 0 ? 270.0 : 650.0;
        label(c, row == 0 ? 'Pyra' : 'Brann', ox + 40, y - 150, size: 16);
        const cells = ['x2 repos', 'x2 marche', 'x2 attaque'];
        for (var k = 0; k < 3; k++) {
          final cx = ox + 120 + k * 165.0;
          label(c, cells[k], cx, y + 120, size: 12);
          final v = HeroVisual()
            ..heroIndex = hero
            ..time = t + k * 0.7
            ..ring = k == 0 ? 1 : 3
            ..aim = k == 0 ? 0.35 : (k == 1 ? math.pi - 0.5 : -0.25)
            ..moveAmount = k == 1 ? 1 : 0
            ..walkPhase = t * 9
            ..castTime = k == 2 ? (t % 1.4) * 0.6 : 99;
          c.save();
          c.translate(cx, y + (opt == 1 ? 25 : 0));
          c.scale(2);
          if (opt == 0) {
            HeroStyleLab.paintA(c, 0, 0, v);
          } else {
            HeroStyleLab.paintB(c, 0, 0, v);
          }
          c.restore();
        }
        // x1: four directions, walking
        label(c, 'x1 · 4 directions', ox + 655, y + 120, size: 12);
        for (var d = 0; d < 4; d++) {
          final v = HeroVisual()
            ..heroIndex = hero
            ..time = t + d
            ..ring = 2
            ..aim = d * math.pi / 2
            ..moveAmount = 1
            ..walkPhase = t * 9 + d;
          final px = ox + 600 + (d % 2) * 110.0, py = y - 50 + (d ~/ 2) * 110.0;
          if (opt == 0) {
            HeroStyleLab.paintA(c, px, py, v);
          } else {
            HeroStyleLab.paintB(c, px, py, v);
          }
        }
      }
    }
    // current v2 for reference (x1)
    label(c, 'v2 actuel (x1)', 800, 862, size: 11, color: const Color(0x99FFFFFF));
    HeroArt.paint(c, 760, 830, HeroVisual()..heroIndex = 0..time = t..aim = 0.3);
    HeroArt.paint(c, 840, 830, HeroVisual()..heroIndex = 4..time = t..aim = 0.3);
  }

  // ------------------------------------------------------------------ monsters
  void _monsters(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 640), Paint()..color = const Color(0x55000000));
    const names = ['Loup des brumes', 'Alpha', 'Golem de ruines', 'Feu follet'];
    const states = ['repos', 'marche', 'attaque 0.5', 'attaque 1', 'touché', 'mort'];
    for (var k = 0; k < 6; k++) {
      label(c, states[k], 175 + k * 150.0, 8, size: 12);
    }
    for (var ty = 0; ty < 4; ty++) {
      final y = 90 + ty * 145.0;
      label(c, names[ty], 48, y - 8, size: 12);
      for (var k = 0; k < 6; k++) {
        c.save();
        c.translate(175 + k * 150.0, y);
        c.scale(ty == 1 || ty == 2 ? 1.25 : 1.6);
        MonsterArt.paint(c, ty, 0, 0, k == 1 ? 0.5 : -0.25, t + k,
            walk: t * 8, move: k == 1 ? 1 : 0, attack: k == 2 ? 0.5 : (k == 3 ? 1 : 0),
            hit: k == 4 ? 0.8 : 0, seed: ty * 7 + k, death: k == 5 ? 0.45 : 0);
        c.restore();
      }
    }
    // epics
    label(c, 'Colosse ancien (x0.75) · repos / marche / attaque', 1270, 40, size: 12);
    for (var k = 0; k < 3; k++) {
      c.save();
      c.translate(1080 + k * 190.0, 150);
      c.scale(0.75);
      MonsterArt.paint(c, 4, 0, 0, -0.3, t + k, walk: t * 5, move: k == 1 ? 1 : 0, attack: k == 2 ? 0.8 : 0, seed: k);
      c.restore();
    }
    label(c, "Wyrm d'ombre (x0.6) · repos / marche / souffle", 1270, 300, size: 12);
    for (var k = 0; k < 3; k++) {
      c.save();
      c.translate(1100 + k * 175.0, 470);
      c.scale(0.6);
      MonsterArt.paint(c, 5, 0, 0, -math.pi / 2, t + k, walk: t * 5, move: k == 1 ? 1 : 0, attack: k == 2 ? 0.9 : 0, seed: k);
      c.restore();
    }
    // x1 in context with heroes for scale
    label(c, 'x1 en contexte (héros pour l\'échelle)', 800, 648, size: 13);
    void hero(int i, double x, double y, double aim) =>
        HeroArt.paint(c, x, y, HeroVisual()..heroIndex = i..time = t..aim = aim..ring = 2);
    MonsterArt.paint(c, 1, 150, 780, 0.2, t, seed: 1);
    MonsterArt.paint(c, 0, 90, 715, 0.5, t, seed: 2);
    MonsterArt.paint(c, 0, 95, 850, -0.3, t, walk: t * 8, move: 1, seed: 3);
    MonsterArt.paint(c, 0, 225, 860, -0.8, t, attack: (t * 0.8) % 1, seed: 4);
    hero(4, 300, 760, math.pi);
    MonsterArt.paint(c, 2, 430, 790, 0.4, t, attack: (t * 0.5) % 1, seed: 5);
    hero(0, 525, 740, math.pi - 0.3);
    MonsterArt.paint(c, 3, 610, 700, 1.2, t, seed: 6);
    MonsterArt.paint(c, 3, 640, 840, 0.3, t, attack: (t * 0.7) % 1, seed: 7);
    hero(5, 710, 780, math.pi);
    MonsterArt.paint(c, 4, 900, 780, 0.1, t, walk: t * 4, move: 1, seed: 8);
    hero(1, 1040, 720, math.pi);
    hero(3, 1050, 850, math.pi + 0.4);
    MonsterArt.paint(c, 5, 1330, 770, 0.0, t, walk: t * 4, move: 1, seed: 9);
    hero(6, 1530, 700, math.pi);
  }

  // ------------------------------------------------------------------ hero sheet
  void _sheet(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0x55000000));
    for (var i = 0; i < Heroes.all.length; i++) {
      final x = 115 + i * 228.0;
      label(c, Heroes.all[i].name, x, 182, size: 16);
      HeroArt.paintPortrait(c, Rect.fromCenter(center: Offset(x, 100), width: 150, height: 150), i, time: t);
      // showcase
      c.save();
      c.translate(x, 335);
      c.scale(3.0);
      HeroArt.paint(
          c,
          0,
          0,
          HeroVisual()
            ..heroIndex = i
            ..time = t
            ..aim = -math.pi / 2 + 0.35);
      c.restore();
      // in-game size x2: idle (self ring) + walking (enemy ring)
      for (var k = 0; k < 2; k++) {
        c.save();
        c.translate(x + (k == 0 ? -52 : 52), 565);
        c.scale(2.0);
        HeroArt.paint(
            c,
            0,
            0,
            HeroVisual()
              ..heroIndex = i
              ..time = t + k
              ..aim = k == 0 ? -math.pi / 2 - 0.3 : math.pi / 2 + 0.3
              ..ring = k == 0 ? 1 : 3
              ..moveAmount = k.toDouble()
              ..walkPhase = t * 9);
        c.restore();
      }
      // in-game 1x, colour and grayscale silhouette test
      HeroArt.paint(
          c,
          x - 40,
          730,
          HeroVisual()
            ..heroIndex = i
            ..time = t
            ..aim = -0.4
            ..ring = 2);
      c.saveLayer(Rect.fromCenter(center: Offset(x + 40, 730), width: 110, height: 110),
          Paint()..colorFilter = const ColorFilter.matrix(_gray));
      HeroArt.paint(
          c,
          x + 40,
          730,
          HeroVisual()
            ..heroIndex = i
            ..time = t
            ..aim = -0.4);
      c.restore();
    }
    label(c, 'portrait  ·  showcase x3  ·  in-game x2  ·  in-game x1 (colour / grayscale)', 800, 870, size: 13);
  }

  void _portraits(Canvas c, double t) {
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0xFF101014));
    for (var i = 0; i < Heroes.all.length; i++) {
      final x = 120 + (i % 4) * 300.0 + (i >= 4 ? 150 : 0), y = 200 + (i ~/ 4) * 400.0;
      HeroArt.paintPortrait(c, Rect.fromCenter(center: Offset(x, y), width: 290, height: 290), i, time: t);
      label(c, Heroes.all[i].name, x, y + 150, size: 16);
    }
    for (var i = 0; i < Heroes.all.length; i++) {
      HeroArt.paintPortrait(c, Rect.fromCenter(center: Offset(1300 + (i % 2) * 120.0, 500 + (i ~/ 2) * 90.0), width: 72, height: 72), i, time: t);
      HeroArt.paintPortrait(c, Rect.fromCenter(center: Offset(1520, 500 + i * 50.0), width: 40, height: 40), i, time: t);
    }
  }

  static const List<double> _gray = [
    0.3, 0.59, 0.11, 0, 0, //
    0.3, 0.59, 0.11, 0, 0,
    0.3, 0.59, 0.11, 0, 0,
    0, 0, 0, 1, 0,
  ];

  // ------------------------------------------------------------------ environment
  void _env(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    env.drawPaths(c, [
      [const Offset(-20, 860), const Offset(300, 800), const Offset(620, 840), const Offset(900, 760), const Offset(1620, 820)],
    ], 70);
    env.drawDecor(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    // obstacles
    for (var v = 0; v < 4; v++) {
      env.drawObstacle(c, ObstacleStyle.rock.index, 80 + v * 110.0, 80, r: 26 + v * 8.0, variant: v, time: t);
      env.drawObstacle(c, ObstacleStyle.pillar.index, 80 + v * 110.0, 200, r: 22 + v * 2.5, variant: v, time: t);
      env.drawObstacle(c, ObstacleStyle.crate.index, 80 + v * 110.0, 310, hw: 20 + v * 2.5, hh: 20 + v * 2.5, variant: v, time: t);
      env.drawRunestone(c, 80 + v * 110.0, 420, 28, v, t, charge: v / 3);
    }
    env.drawObstacle(c, ObstacleStyle.wall.index, 700, 60, hw: 210, hh: 15, variant: 0, time: t);
    env.drawObstacle(c, ObstacleStyle.wall.index, 640, 130, hw: 90, hh: 15, variant: 1, time: t);
    env.drawObstacle(c, ObstacleStyle.wall.index, 860, 130, hw: 30, hh: 15, variant: 2, time: t);
    env.drawObstacle(c, ObstacleStyle.wall.index, 520, 330, hw: 15, hh: 150, variant: 1, time: t);
    env.drawObstacle(c, ObstacleStyle.runestone.index, 620, 260, r: 30, variant: 0, time: t);
    // trees: trunk, a hero, canopy over
    for (var v = 0; v < 4; v++) {
      final x = 700 + v * 230.0, y = 330.0;
      env.drawObstacle(c, ObstacleStyle.tree.index, x, y, r: 22 + v * 2.5, variant: v, time: t);
      if (v == 1) {
        HeroArt.paint(c, x + 40, y + 30, HeroVisual()
          ..heroIndex = 3
          ..time = t
          ..aim = 0.4);
      }
      env.drawCanopy(c, x, y, 22 + v * 2.5, v, t, opacity: v == 1 ? 0.45 : 1);
    }
    // bush patch
    final bushes = [
      [680.0, 600.0, 60.0],
      [760.0, 620.0, 55.0],
      [720.0, 670.0, 50.0],
      [1000.0, 610.0, 70.0],
      [1120.0, 600.0, 48.0],
    ];
    HeroArt.paint(c, 1060, 620, HeroVisual()
      ..heroIndex = 0
      ..time = t
      ..aim = 2.6);
    for (var i = 0; i < bushes.length; i++) {
      env.drawBush(c, bushes[i][0], bushes[i][1], bushes[i][2], i, t, opacity: i >= 3 ? 0.55 : 1);
    }
    // chests + loot + orbs
    env.drawChest(c, 1290, 560, opened: false, time: t);
    env.drawChest(c, 1400, 560, opened: false, openProgress: (t * 0.5) % 1.0, time: t);
    env.drawChest(c, 1510, 560, opened: true, time: t);
    for (var i = 0; i < Items.all.length; i++) {
      env.drawLoot(c, 40 + (i % 13) * 46.0, 500 + (i ~/ 13) * 60.0, i, t);
    }
    for (var i = 0; i < Heroes.all.length; i++) {
      env.drawEchoOrb(c, 1240 + (i % 4) * 95.0, 680 + (i ~/ 4) * 90.0, i, t);
    }
  }

  // ------------------------------------------------------------------ biome decor (in-game zoom windows)
  static const _decorSpots = [
    [3600.0, 2500.0, 'forest'],
    [200.0, 4150.0, 'ruins'],
    [1400.0, 2700.0, 'marsh'],
    [300.0, 600.0, 'barrens'],
  ];
  void _decor(Canvas c, EnvArt env, double t) {
    for (var i = 0; i < 4; i++) {
      final ox = (i % 2) * 800.0, oy = (i ~/ 2) * 450.0;
      final wx = _decorSpots[i][0] as double, wy = _decorSpots[i][1] as double;
      c.save();
      c.clipRect(Rect.fromLTWH(ox, oy, 800, 450));
      c.translate(ox, oy);
      c.scale(800 / 1100);
      c.translate(-wx, -wy);
      final view = Rect.fromLTWH(wx, wy, 1100, 620);
      env.drawGround(c, view, t);
      env.drawDecor(c, view, t);
      HeroArt.paint(c, wx + 550, wy + 330, HeroVisual()
        ..heroIndex = i
        ..ring = 1
        ..time = t
        ..aim = -0.4);
      c.restore();
      label(c, _decorSpots[i][2] as String, ox + 60, oy + 10, size: 18);
    }
    final line = Paint()..color = const Color(0xFF000000)..strokeWidth = 3;
    c.drawLine(const Offset(800, 0), const Offset(800, 900), line);
    c.drawLine(const Offset(0, 450), const Offset(1600, 450), line);
  }

  void _decorMap(Canvas c, EnvArt env, double t) {
    const k = 900 / GameConfig.mapSize;
    c.save();
    c.translate(350, 0);
    c.scale(k);
    const view = Rect.fromLTWH(0, 0, GameConfig.mapSize, GameConfig.mapSize);
    env.drawGround(c, view, t);
    env.drawDecor(c, view, t);
    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = const Color(0x55FFFFFF);
    for (var v = 0.0; v <= GameConfig.mapSize; v += 400) {
      c.drawLine(Offset(v, 0), Offset(v, GameConfig.mapSize), grid);
      c.drawLine(Offset(0, v), Offset(GameConfig.mapSize, v), grid);
    }
    c.restore();
  }

  // ------------------------------------------------------------------ loot closeup (x2.2)
  void _loot(Canvas c, EnvArt env, double t) {
    c.save();
    c.scale(2.2);
    const w = 1600 / 2.2, h = 900 / 2.2;
    env.drawGround(c, const Rect.fromLTWH(0, 0, w, h), t);
    env.drawDecor(c, const Rect.fromLTWH(0, 0, w, h), t);
    final n = Items.all.length + 1; // + one unknown index
    for (var i = 0; i < n; i++) {
      final x = 34 + (i % 14) * 50.0, y = 50 + (i ~/ 14) * 70.0;
      env.drawLoot(c, x, y, i < Items.all.length ? i : 999, t);
    }
    env.drawChest(c, 60, 250, opened: false, time: t);
    env.drawChest(c, 150, 250, opened: false, openProgress: (t * 0.5) % 1.0, time: t);
    env.drawChest(c, 240, 250, opened: true, time: t);
    env.drawRunestone(c, 340, 250, 26, 0, t, charge: 1);
    env.drawRunestone(c, 420, 250, 26, 1, t, charge: (t * 0.25) % 1.0);
    for (var i = 0; i < Heroes.all.length; i++) {
      env.drawEchoOrb(c, 50 + i * 64.0, 350, i, t);
    }
    env.drawObstacle(c, ObstacleStyle.rock.index, 530, 300, r: 30, variant: 1, time: t);
    env.drawObstacle(c, ObstacleStyle.crate.index, 620, 300, hw: 20, hh: 20, variant: 0, time: t);
    env.drawObstacle(c, ObstacleStyle.pillar.index, 680, 230, r: 22, variant: 2, time: t);
    c.restore();
  }

  // ------------------------------------------------------------------ icons
  void _icons(Canvas c, EnvArt env, double t) {
    c.drawRect(const Rect.fromLTWH(0, 0, 1600, 900), Paint()..color = const Color(0xFF15131C));
    final ni = Items.all.length + 1; // + one unknown index
    for (var i = 0; i < ni; i++) {
      final x = 50 + (i % 15) * 107.0, y = 44 + (i ~/ 15) * 100.0;
      final r = Rect.fromCenter(center: Offset(x, y), width: 66, height: 66);
      ItemIcons.paint(c, r, i < Items.all.length ? i : 999);
      if (i < Items.all.length && Items.all[i].isAugment) {
        ItemIcons.paintAugmentLevel(c, r, 1 + i % 3);
      }
      label(c, i < Items.all.length ? Items.all[i].id : 'unknown', x, y + 36, size: 8);
    }
    final ns = Spells.all.length + 1;
    final y0 = 60 + ((ni + 14) ~/ 15) * 100.0;
    for (var i = 0; i < ns; i++) {
      final x = 50 + (i % 15) * 107.0, y = y0 + (i ~/ 15) * 98.0;
      SpellIcons.paint(c, Rect.fromCenter(center: Offset(x, y), width: 68, height: 68), i < Spells.all.length ? i : 999);
      label(c, i < Spells.all.length ? Spells.all[i].id : 'unknown', x, y + 37, size: 8);
    }
    final ye = y0 + ((ns + 14) ~/ 15) * 98.0 + 6;
    for (var i = 0; i < 15; i++) {
      final idx = (i * 5 + 3) % Spells.all.length;
      SpellIcons.paintEcho(c, Rect.fromCenter(center: Offset(50 + i * 107.0, ye), width: 68, height: 68), idx);
    }
    final yb = ye + 110;
    for (var i = 0; i < 5; i++) {
      final big = [0, 17, Items.all.length - 1, 23, 16][i];
      final r = Rect.fromCenter(center: Offset(80 + i * 140.0, yb), width: 120, height: 120);
      ItemIcons.paint(c, r, big);
      if (Items.all[big].isAugment) ItemIcons.paintAugmentLevel(c, r, 3);
    }
    SpellIcons.paint(c, Rect.fromCenter(center: Offset(800, yb), width: 120, height: 120), 3);
    SpellIcons.paintEcho(c, Rect.fromCenter(center: Offset(940, yb), width: 120, height: 120), Spells.all.length - 1);
    for (var i = 0; i < Heroes.all.length; i++) {
      HeroArt.paintPortrait(c, Rect.fromCenter(center: Offset(1060 + i * 76.0, yb - 18), width: 70, height: 70), i, time: t);
      HeroArt.paintPortrait(c, Rect.fromCenter(center: Offset(1060 + i * 76.0, yb + 46), width: 34, height: 34), i, time: t);
    }
  }

  // ------------------------------------------------------------------ vfx
  void _vfx(Canvas c, EnvArt env, double t) {
    env.drawGround(c, const Rect.fromLTWH(0, 0, 1600, 900), t);
    // projectiles moving left->right
    final proj = [
      0, 4, 7, 8, 9, 15, 20, 21, 23, Spells.glassDagger.index, //
      Spells.emberOrb.index, Spells.frostLance.index, Spells.voidKunai.index, Spells.bindingArrow.index, 99
    ];
    for (var i = 0; i < proj.length; i++) {
      final y = 22 + i * 27.0;
      final x = 60 + ((t * 260 + i * 37) % 420);
      VfxArt.drawProjectile(c, proj[i], x, y, 0, t);
      label(c, proj[i] < Spells.all.length ? Spells.all[proj[i]].id : '?', 30, y - 8, size: 9);
    }
    // areas
    final cyc = (t % 3.0);
    VfxArt.drawArea(c, 2, 620, 110, 90, delayLeft: 0.6 * (1 - (t % 1.0)), remaining: 0.2, time: t, friendly: false);
    VfxArt.drawArea(c, 19, 820, 110, 90, delayLeft: 0.35 * (1 - (t % 1.0)), remaining: 0.2, time: t, friendly: true);
    VfxArt.drawArea(c, 3, 1030, 110, 100, delayLeft: 0, remaining: 3 - cyc, time: t, friendly: false);
    VfxArt.drawArea(c, 10, 1250, 110, 95, delayLeft: 0, remaining: 4 - cyc, time: t, friendly: true);
    for (var k = 0; k < 7; k++) {
      VfxArt.drawArea(c, 1, 540 + k * 40.0, 300 + math.sin(k * 1.3) * 10, 36,
          delayLeft: 0, remaining: 2.5 - k * 0.3, time: t, friendly: false);
    }
    VfxArt.drawIceWall(c, 830, 250, 1010, 330, 4 - cyc, t);
    VfxArt.drawShadowMark(c, 1070, 300, t, 3 - cyc);
    // Vesper: trap (arming loop + armed), smoke veil ground decal
    final tc = t % 4.0;
    VfxArt.drawArea(c, Spells.shadowTrap.index, 1440, 110, 52,
        delayLeft: tc < 0.8 ? 0.8 - tc : 0, remaining: 40, time: t, friendly: true);
    VfxArt.drawArea(c, Spells.smokeVeil.index, 1340, 330, 150,
        delayLeft: 0, remaining: 7 - (t % 7.0), time: t, friendly: true);
    VfxArt.drawArea(c, 1, 1560, 410, 30, delayLeft: 0, remaining: 2, time: t, friendly: true);
    final tb = t % 2.0;
    VfxArt.drawArea(c, Spells.brambles.index, 1530, 270, 70,
        delayLeft: tb < 0.5 ? 0.5 - tb : 0, remaining: 0.2, time: t, friendly: false);
    // vfx system cells
    world.vfx.renderGround(c);
    final names = [
      'cast fire', 'hit', 'nova', 'meteor', 'frost cone', 'shadow blade', 'hammer', 'blink',
      'veil', 'wild form', 'quake', 'death', 'pickup', 'heal', 'chest', 'revive',
      'ignite', 'freeze', 'wall shatter', 'scan', 'mark boom', 'rune strike', 'transform', 'echo pickup',
      'glass cast', 'glass hit', 'mirage cast', 'mirage shatter', 'trap snap', 'smoke veil', 'shadow hit', 'hammer',
      'ember orb cast', 'ember orb hit', 'frost lance hit', 'brambles', 'kunai hit', 'shockwave', 'binding hit', 'glass step'
    ];
    for (var i = 0; i < 40; i++) {
      final p = _GalleryWorld.cell(i);
      label(c, names[i], p.dx, p.dy - 40, size: 10);
    }
    // dashing hero leaving trail
    final dx = 100 + (t * 300) % 1400;
    world.vfx.onDashStep(1, dx, 886, 0);
    world.vfx.renderTop(c);
  }

  // ------------------------------------------------------------------ scene
  void _scene(Canvas c, EnvArt env, double t) {
    // phone-like camera: ~1100x560 world units shown, scaled to the 1600 width
    c.save();
    c.scale(1600 / 1100);
    const view = Rect.fromLTWH(0, 0, 1100, 620);
    env.drawGround(c, view, t);
    env.drawPaths(c, [
      [const Offset(-50, 520), const Offset(260, 470), const Offset(520, 540), const Offset(800, 500), const Offset(1150, 560)],
    ], 64);
    env.drawDecor(c, view, t);
    world.sceneVfx.renderGround(c);
    VfxArt.drawArea(c, 10, 300, 210, 120, delayLeft: 0, remaining: 3, time: t, friendly: true);
    env.drawObstacle(c, ObstacleStyle.wall.index, 520, 120, hw: 150, hh: 15, variant: 0, time: t);
    env.drawObstacle(c, ObstacleStyle.wall.index, 685, 200, hw: 15, hh: 95, variant: 2, time: t);
    env.drawObstacle(c, ObstacleStyle.rock.index, 160, 420, r: 40, variant: 1, time: t);
    env.drawObstacle(c, ObstacleStyle.pillar.index, 420, 300, r: 25, variant: 0, time: t);
    env.drawObstacle(c, ObstacleStyle.crate.index, 980, 420, hw: 24, hh: 24, variant: 1, time: t);
    env.drawRunestone(c, 560, 420, 30, 0, t, charge: 1);
    env.drawObstacle(c, ObstacleStyle.tree.index, 900, 120, r: 28, variant: 0, time: t);
    env.drawObstacle(c, ObstacleStyle.tree.index, 90, 120, r: 24, variant: 2, time: t);
    env.drawChest(c, 300, 560, opened: false, time: t);
    env.drawLoot(c, 420, 200, 9, t);
    env.drawLoot(c, 470, 230, 14, t);
    env.drawEchoOrb(c, 760, 300, 4, t);
    VfxArt.drawArea(c, 2, 760, 470, 125, delayLeft: 0.6 * (1 - (t % 1.5) / 1.5), remaining: 0.3, time: t, friendly: false);
    // heroes
    final heroes = [
      HeroVisual()
        ..heroIndex = 0
        ..ring = 1
        ..aim = -0.3
        ..castSlot = 0
        ..castTime = (t % 0.9),
      HeroVisual()
        ..heroIndex = 2
        ..ring = 2
        ..aim = 0.6
        ..moveAmount = 1
        ..walkPhase = t * 9,
      HeroVisual()
        ..heroIndex = 4
        ..ring = 2
        ..aim = 0.4
        ..castSlot = 0
        ..castTime = (t % 1.2)
        ..runes = 2,
      HeroVisual()
        ..heroIndex = 3
        ..ring = 3
        ..aim = 2.8
        ..marked = true,
      HeroVisual()
        ..heroIndex = 1
        ..ring = 3
        ..aim = 2.4
        ..slowed = true
        ..moveAmount = 1
        ..walkPhase = t * 8,
      HeroVisual()
        ..heroIndex = 5
        ..ring = 3
        ..aim = math.pi
        ..charge = (t * 0.5) % 1.0,
      HeroVisual()
        ..heroIndex = 6
        ..ring = 2
        ..aim = -0.2
        ..castSlot = 0
        ..castTime = (t % 1.1),
    ];
    final pos = [
      const Offset(620, 330),
      const Offset(250, 300),
      const Offset(330, 420),
      const Offset(880, 262),
      const Offset(980, 520),
      const Offset(1010, 300),
      const Offset(470, 520),
    ];
    for (var i = 0; i < heroes.length; i++) {
      heroes[i].time = t;
      HeroArt.paint(c, pos[i].dx, pos[i].dy, heroes[i]);
    }
    final px = 700 + ((t * 700) % 200);
    VfxArt.drawProjectile(c, 0, px, 330 - (px - 620) * 0.3, -0.3, t);
    VfxArt.drawProjectile(c, 20, 1000 - ((t * 900) % 300), 300, math.pi, t);
    env.drawCanopy(c, 900, 120, 28, 0, t);
    env.drawCanopy(c, 90, 120, 24, 2, t);
    env.drawBush(c, 820, 600, 60, 0, t);
    env.drawBush(c, 900, 610, 55, 1, t);
    env.drawBush(c, 100, 590, 60, 2, t);
    world.sceneVfx.renderTop(c);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _GalleryPainter old) => old.page != page;
}
