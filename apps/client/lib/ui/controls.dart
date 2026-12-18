import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../game/art/summoner_art.dart';
import '../game/art/art_kit.dart' show Fx;
import '../game/art/icons.dart';
import '../game/input_state.dart';
import '../game/match_controller.dart';
import '../game/palette.dart';
import '../game/pings.dart';
import '../game/portrait_cache.dart';
import 'shop.dart';
import 'text_cache.dart';

/// Positions of the on-screen controls for a given screen size (button
/// size and left-handed mirror from the settings).
class ControlsLayout {
  final Size size;

  /// Left-handed: joystick on the right, buttons on the left.
  final bool mirror;

  /// Screen unit, and button unit (screen unit x button scale).
  late final double unit;
  late final double bu;
  late final Offset joyHome;
  late final double joyRadius;
  late final Offset attack;
  late final double attackR;
  late final List<Offset> spells; // by slot - 1: 1, 2, 3 (ult), 4 (echo), 5 (spell 3), 6 (Flash)
  late final double spellR;
  late final List<Offset> potions;
  late final double potionR;

  /// Item active (Éclat de translocation), right of the potions.
  late final Offset itemActive;
  late final Offset interact;
  late final Offset probe;
  late final double probeR;

  /// Recall ("retour à la base"), left of the echo slot.
  late final Offset recall;
  late final Offset cancel;
  late final Rect minimap;

  /// Target picker: portrait slots in an arc around the attack button.
  late final List<Offset> pickSlots;
  late final double pickR;
  late final double pickRing;

  /// Locked enemy chip (tap to unlock).
  late final Offset lockChip;
  late final double lockChipR;

  /// 5v5 (Wild Rift): minion (last hit) and turret attack buttons.
  late final Offset minionBtn;
  late final Offset turretBtn;
  late final double unitBtnR;

  /// Team ping button (left of the minimap) and its wheel of 4 options.
  late final Offset pingBtn;
  late final double pingR;
  late final List<Offset> pingWheel;

  ControlsLayout(this.size) : mirror = Settings.leftHanded {
    unit = (size.height / 400).clamp(0.75, 1.5);
    final u = unit;
    final b = bu = u * Settings.buttonScale;
    Offset m(Offset p) => mirror ? Offset(size.width - p.dx, p.dy) : p;
    Offset polar(Offset c, double deg, double r) =>
        c + Offset(math.cos(deg * math.pi / 180), math.sin(deg * math.pi / 180)) * r;
    joyRadius = 62 * u;
    joyHome = joyHomeFor(size, mirror);
    attackR = 46 * b;
    final atk = Offset(size.width - 34 * b - attackR, size.height - 34 * b - attackR);
    attack = m(atk);
    spellR = 29 * b;
    // Wild Rift-like arc around the attack button: spells 1, 2, 3 from the
    // left to the top, the ultimate right above the attack button.
    spells = [
      m(atk + Offset(-122 * b, 6 * b)), // spell 1
      m(atk + Offset(-101 * b, -68 * b)), // spell 2
      m(atk + Offset(25 * b, -119 * b)), // ultimate
      m(atk + Offset(-205 * b, 30 * b)), // echo
      m(atk + Offset(-46 * b, -113 * b)), // spell 3
      m(atk + Offset(-262 * b, -22 * b)), // 5v5 Flash
    ];
    potionR = 22 * u;
    potions = [
      for (var i = 0; i < 3; i++) m(Offset(284 * u + i * 50 * u, size.height - 32 * u))
    ];
    itemActive = m(Offset(284 * u + 3 * 50 * u + 8 * u, size.height - 32 * u));
    interact = m(atk + Offset(-170 * b, -150 * b));
    // Echo probe: the Wild Rift ward slot, left of the ability arc.
    probe = m(atk + Offset(-196 * b, -64 * b));
    probeR = 21 * b;
    recall = m(atk + Offset(-268 * b, 36 * b));
    cancel = m(Offset(size.width - 250 * u, 70 * u));
    final side = 128 * u; // same rect as the HUD minimap
    minimap = Rect.fromLTWH(size.width - side - 12 * u, 10 * u, side, side);
    pickR = 13 * b;
    pickRing = attackR + 29 * b;
    pickSlots = [for (final a in const [190.0, 211.0, 232.0, 253.0, 274.0]) m(polar(atk, a, pickRing))];
    unitBtnR = 17 * b;
    minionBtn = m(atk + Offset(-64 * b, 42 * b));
    turretBtn = m(atk + Offset(-60 * b, -50 * b));
    lockChipR = 15 * b;
    lockChip = m(polar(atk, -52, attackR + 31 * b));
    pingR = 15 * u;
    pingBtn = Offset(minimap.left - 24 * u, minimap.top + 20 * u);
    pingWheel = [for (final a in const [178.0, 138.0, 98.0, 58.0]) polar(pingBtn, a, 66 * u)];
  }

  /// Resting joystick centre for a screen [size] (same as [joyHome]).
  static Offset joyHomeFor(Size size, bool mirror) {
    final u = (size.height / 400).clamp(0.75, 1.5);
    final r = 62 * u;
    final p = Offset(40 * u + r + 40 * u, size.height - 118 * u - r);
    return mirror ? Offset(size.width - p.dx, p.dy) : p;
  }

  /// Screen area kept clear of world labels: the resting joystick with its
  /// knob and a thumb margin, down to the bottom edge.
  static Rect joystickZone(Size size, bool mirror) {
    final u = (size.height / 400).clamp(0.75, 1.5);
    final c = joyHomeFor(size, mirror);
    final r = 62 * u + 22 * u;
    return Rect.fromLTRB(c.dx - r, c.dy - r, c.dx + r, size.height);
  }

  /// Drag length for full manual range (aim sensitivity).
  double get maxDrag => 100 * unit / Settings.aimSensitivity;

  double radiusOf(int slot) => slot == 3 ? spellR * 1.15 : (slot == 6 ? spellR * 0.85 : spellR);

  /// Is [p] on the joystick half of the screen?
  bool onJoySide(Offset p) => mirror ? p.dx >= size.width * 0.5 : p.dx < size.width * 0.5;

  /// Skill-up "+" button of [slot] (on the side toward the screen centre).
  Offset upgradeOf(int slot) {
    final p = spells[slot - 1];
    final r = radiusOf(slot);
    return p + Offset(mirror ? r * 0.78 : -r * 0.78, -r * 0.78);
  }
}

/// Multi-touch controls: joystick on one side, ability buttons on the other
/// (tap = auto-aim, drag = manual aim with indicator, drag to the cross =
/// cancel). Holding the attack button opens the enemy target picker.
class ControlsOverlay extends StatefulWidget {
  final MatchController controller;
  const ControlsOverlay({super.key, required this.controller});

  @override
  State<ControlsOverlay> createState() => _ControlsOverlayState();
}

class _Touch {
  // -1 joystick, -2 camera drag, -3 minimap look, slot otherwise,
  // 100+i potion, 200 interact, 300+slot skill-up, 500 probe, 600 lock chip
  final int role;
  final Offset origin;
  Offset pos;
  final double t0;

  /// Camera drag: past the hold / distance threshold.
  bool panning = false;
  _Touch(this.role, this.origin, this.pos, this.t0);
}

class _ControlsOverlayState extends State<ControlsOverlay> {
  final Map<int, _Touch> _touches = {};

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Keyboard (web / desktop): B = recall.
  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.keyB && _recallShown) {
      input.recall = true;
      return true;
    }
    return false;
  }

  bool get _recallShown => recallShown(c);
  Offset? _joyCenter;
  Offset? _joyKnob;

  MatchController get c => widget.controller;
  InputState get input => c.input;

  double get _now => c.time;

  void _haptic([bool strong = false]) {
    if (!Settings.haptics) return;
    if (strong) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  bool get _teamPings => c.mode.teamSize > 1 && c.tutorial == null;

  void _down(PointerDownEvent e, ControlsLayout l) {
    final p = e.localPosition;
    final me = c.me;
    // Ping button held + minimap tap: ping that spot.
    if (input.pingHeld && l.minimap.contains(p)) {
      final m = l.minimap;
      final map = c.session.map;
      input
        ..ping = input.pingHover > 0 ? input.pingHover : 3
        ..pingX = (p.dx - m.left) / m.width * map.width
        ..pingY = (p.dy - m.top) / m.height * map.height;
      _haptic();
      return;
    }
    if (_teamPings && c.session.alive && (p - l.pingBtn).distance <= l.pingR + 8 * l.unit) {
      _touches[e.pointer] = _Touch(700, p, p, _now);
      input
        ..pingHeld = true
        ..pingHover = 0;
      return;
    }
    // Minimap: hold and drag to look anywhere (Wild Rift).
    if (l.minimap.contains(p) && !_touches.values.any((t) => t.role == -3)) {
      _touches[e.pointer] = _Touch(-3, p, p, _now);
      _lookAt(p, l);
      return;
    }
    if (!c.session.alive) {
      _startPan(e.pointer, p);
      return;
    }
    // Skill-up buttons.
    for (final slot in const [1, 2, 5, 3]) {
      if (me.canRankUp(slot) && (p - l.upgradeOf(slot)).distance <= 16 * l.bu) {
        _touches[e.pointer] = _Touch(300 + slot, p, p, _now);
        return;
      }
    }
    // Lock chip.
    if (c.lockedId >= 0 && (p - l.lockChip).distance <= l.lockChipR + 7 * l.bu) {
      _touches[e.pointer] = _Touch(600, p, p, _now);
      return;
    }
    // Buttons first.
    if (c.mode == GameMode.moba) {
      for (final (btn, filter) in [(l.minionBtn, 1), (l.turretBtn, 2)]) {
        if ((p - btn).distance <= l.unitBtnR + 6 * l.bu) {
          c.attackFilter = filter;
          _start(e.pointer, 0, p);
          return;
        }
      }
    }
    if ((p - l.attack).distance <= l.attackR + 14 * l.bu) {
      c.attackFilter = 0;
      _start(e.pointer, 0, p);
      return;
    }
    for (var i = 0; i < l.spells.length; i++) {
      final slot = i + 1;
      if (slot == 4 && me.echoSpell < 0) continue;
      if (slot == 6 && !me.hasFlash) continue;
      if ((p - l.spells[i]).distance <= l.radiusOf(slot) + 9 * l.bu) {
        _start(e.pointer, slot, p);
        return;
      }
    }
    for (var i = 0; i < l.potions.length; i++) {
      if ((p - l.potions[i]).distance <= l.potionR + 8 * l.unit) {
        _touches[e.pointer] = _Touch(100 + i, p, p, _now);
        return;
      }
    }
    if (me.items.blink && (p - l.itemActive).distance <= l.potionR + 8 * l.unit) {
      _touches[e.pointer] = _Touch(800, p, p, _now);
      return;
    }
    if (_recallShown && (p - l.recall).distance <= l.probeR + 8 * l.bu) {
      _touches[e.pointer] = _Touch(900, p, p, _now);
      return;
    }
    if ((p - l.probe).distance <= l.probeR + 8 * l.bu) {
      _touches[e.pointer] = _Touch(500, p, p, _now);
      input
        ..probeHeld = true
        ..probeDragging = false
        ..probeDX = 0
        ..probeDY = 0;
      return;
    }
    if (c.interaction != 0 && (p - l.interact).distance <= 36 * l.bu) {
      _touches[e.pointer] = _Touch(200, p, p, _now);
      return;
    }
    // Joystick: anywhere on its half of the screen.
    if (l.onJoySide(p) && !_touches.values.any((t) => t.role == -1)) {
      _touches[e.pointer] = _Touch(-1, p, p, _now);
      _joyCenter = Settings.fixedJoystick ? l.joyHome : p;
      _joyKnob = _joyCenter;
      _updateJoy(p, l);
      return;
    }
    // Anywhere else: drag the screen to look further.
    _startPan(e.pointer, p);
  }

  void _startPan(int pointer, Offset p) {
    if (_touches.values.any((t) => t.role == -2)) return;
    _touches[pointer] = _Touch(-2, p, p, _now);
  }

  void _lookAt(Offset p, ControlsLayout l) {
    final m = l.minimap;
    final map = c.session.map;
    final fx = ((p.dx - m.left) / m.width).clamp(0.0, 1.0);
    final fy = ((p.dy - m.top) / m.height).clamp(0.0, 1.0);
    input.look = (fx * map.width, fy * map.height);
  }

  /// One held slot per finger (a spell can be pressed while attacking).
  void _start(int pointer, int slot, Offset p) {
    if (input.held.any((h) => h.slot == slot)) return;
    _touches[pointer] = _Touch(slot, p, p, _now);
    input.held.add(HeldButton(pointer, slot, _now));
  }

  HeldButton? _held(int pointer) {
    for (final h in input.held) {
      if (h.pointer == pointer) return h;
    }
    return null;
  }

  void _move(PointerMoveEvent e, ControlsLayout l) {
    final t = _touches[e.pointer];
    if (t == null) return;
    t.pos = e.localPosition;
    if (t.role == -1) {
      _updateJoy(t.pos, l);
    } else if (t.role == -2) {
      // A missed tap must not jolt the camera: pan after a short hold or a
      // clear drag only.
      final d = t.pos - t.origin;
      if (!t.panning) {
        t.panning = d.distance > 24 || (_now - t.t0 >= 0.15 && d.distance > 6);
      }
      final dz = 10 * l.unit;
      if (t.panning && d.distance > dz) {
        final k = (d.distance - dz) / d.distance;
        input
          ..panX = d.dx * k
          ..panY = d.dy * k;
      }
    } else if (t.role == -3) {
      _lookAt(t.pos, l);
    } else if (t.role == 700) {
      var hover = 0;
      var best = 24 * l.unit;
      for (var k = 0; k < l.pingWheel.length; k++) {
        final d = (t.pos - l.pingWheel[k]).distance;
        if (d < best) {
          best = d;
          hover = k + 1;
        }
      }
      if (hover != input.pingHover && hover > 0) _haptic();
      input.pingHover = hover;
    } else if (t.role == 500) {
      final d = t.pos - t.origin;
      input
        ..probeDragging = input.probeDragging || d.distance > 16 * l.unit
        ..probeDX = d.dx
        ..probeDY = d.dy
        ..probeCancel = (t.pos - l.cancel).distance < 46 * l.unit;
    } else if (t.role >= 0 && t.role < 10) {
      final h = _held(e.pointer);
      if (h == null) return;
      final d = t.pos - t.origin;
      // A thumb tap slides a little: only a real drag aims manually
      // (otherwise the tap auto-targets, Wild Rift style).
      final dragged = d.distance > 30 * l.unit;
      var dx = d.dx / l.maxDrag, dy = d.dy / l.maxDrag;
      final m = math.sqrt(dx * dx + dy * dy);
      if (m > 1) {
        dx /= m;
        dy /= m;
      }
      h
        ..dragX = dx
        ..dragY = dy;
      if (h.slot == 0) {
        // Wild Rift lock-on: slide the attack button toward an enemy hero;
        // the one in that direction lights up, releasing locks it.
        if (dragged) h.pickOpen = true;
        final hover = dragged ? c.lockCandidateToward(d.dx, d.dy) : -1;
        if (hover != h.pickHover && hover != -1) _haptic();
        h.pickHover = hover;
        // A basic attack is never aimed (no skill-shot arrow).
        h.dragging = false;
      } else {
        h
          ..dragging = h.dragging || dragged
          ..cancelHover = (t.pos - l.cancel).distance < 46 * l.unit;
      }
    }
  }

  void _up(int pointer, ControlsLayout l, {bool cancelled = false}) {
    final t = _touches.remove(pointer);
    if (t == null) return;
    if (t.role == -1) {
      input
        ..moveX = 0
        ..moveY = 0;
      _joyCenter = null;
      _joyKnob = null;
      return;
    }
    if (t.role == -2) {
      input
        ..panX = 0
        ..panY = 0;
      return;
    }
    if (t.role == -3) {
      input.look = null;
      return;
    }
    if (t.role >= 100 && t.role < 200) {
      final slot = t.role - 100;
      if ((t.pos - l.potions[slot]).distance < l.potionR + 20 * l.unit) input.use = slot;
      return;
    }
    if (t.role == 200) {
      input.interact = true;
      return;
    }
    if (t.role == 500) {
      if (!cancelled && !input.probeCancel && c.me.probeCooldown <= 0) {
        input
          ..probeFire = true
          ..probeManual = input.probeDragging;
      }
      input
        ..probeHeld = false
        ..probeCancel = false;
      return;
    }
    if (t.role == 700) {
      final k = input.pingHover;
      if (!cancelled && k > 0) {
        final (x, y) = c.pingSpot(k);
        input
          ..ping = k
          ..pingX = x
          ..pingY = y;
      }
      input
        ..pingHeld = false
        ..pingHover = 0;
      return;
    }
    if (t.role == 600) {
      if (!cancelled && (t.pos - l.lockChip).distance < l.lockChipR + 16 * l.bu) {
        input.unlock = true;
        _haptic();
      }
      return;
    }
    if (t.role == 900) {
      if (!cancelled && (t.pos - l.recall).distance < l.probeR + 20 * l.bu) {
        input.recall = true;
        _haptic();
      }
      return;
    }
    if (t.role == 800) {
      if (!cancelled && c.me.blinkCooldown <= 0) {
        input.itemActive = true;
        _haptic(true);
      }
      return;
    }
    if (t.role >= 300) {
      input.upgrade = t.role - 300;
      return;
    }
    final h = _held(pointer);
    if (h == null) return;
    input.held.remove(h);
    final slot = t.role;
    final picked = slot == 0 && h.pickOpen && h.pickHover != -1;
    // Attack released on a portrait: lock that enemy (the cross unlocks).
    if (picked && !cancelled) {
      input
        ..lockRelease = true
        ..lockCandidate = h.pickHover;
      _haptic(true);
    }
    // Long press without aiming: the ability card was shown, no cast.
    final info = slot != 0 && !h.dragging && _now - t.t0 >= InputState.infoHold;
    if (!cancelled && !h.cancelHover && !info) {
      final basic = c.me.spellFor(0);
      final quickTap = _now - t.t0 < 0.12;
      if (slot != 0 || basic.chargeable || quickTap) {
        input.casts.add(QueuedCast(slot, h.dragging && !picked, h.dragX, h.dragY));
      }
    }
  }

  void _updateJoy(Offset p, ControlsLayout l) {
    final c0 = _joyCenter!;
    var d = p - c0;
    if (d.distance > l.joyRadius) d = d / d.distance * l.joyRadius;
    _joyKnob = c0 + d;
    final v = d / l.joyRadius;
    input
      ..moveX = v.dx
      ..moveY = v.dy;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final l = ControlsLayout(Size(cons.maxWidth, cons.maxHeight));
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _down(e, l),
        onPointerMove: (e) => _move(e, l),
        onPointerUp: (e) => _up(e.pointer, l),
        onPointerCancel: (e) => _up(e.pointer, l, cancelled: true),
        child: CustomPaint(
          size: Size.infinite,
          painter: _ControlsPainter(c, l, () => (_joyCenter, _joyKnob)),
        ),
      );
    });
  }
}

/// The recall button is offered in the MOBA phase while alive.
bool recallShown(MatchController c) => c.tutorial == null && c.session.alive && c.session.basesOn && !c.me.downed;

/// The controls painter, for render tests.
@visibleForTesting
CustomPainter debugControlsPainter(MatchController c, Size size) =>
    _ControlsPainter(c, ControlsLayout(size), () => (null, null));

class _ControlsPainter extends CustomPainter {
  final MatchController c;
  final ControlsLayout l;
  final (Offset?, Offset?) Function() joy;
  static final TextCache _text = TextCache();

  // Reused every frame (no per-frame allocations).
  static final Paint _fill = Paint();
  static final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  static final Paint _fade = Paint()..color = const Color(0x66000000);
  static final List<Offset> _enemyPts = [];

  _ControlsPainter(this.c, this.l, this.joy) : super(repaint: c.frame);

  /// An enemy hero is drawn under the button at [p]: fade it.
  bool _covers(Offset p, double r) {
    final rr = r + 22 * l.unit;
    for (final q in _enemyPts) {
      if ((q - p).distanceSquared < rr * rr) return true;
    }
    return false;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!c.session.alive) return;
    final me = c.me;
    final u = l.unit;
    final bu = l.bu;
    final fill = _fill
      ..shader = null
      ..color = const Color(0xFFFFFFFF);
    final stroke = _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeWidth = 1;

    // Enemy heroes on screen (bodies), to fade the buttons above them.
    _enemyPts.clear();
    final z = c.viewZoom;
    for (final v in c.session.views) {
      if (!v.has(PF.alive)) continue;
      final e = c.session.entry(v.id);
      if (e == null || e.team == c.myTeam) continue;
      _enemyPts.add(Offset(size.width / 2 + (v.x - c.camX) * z, size.height / 2 + (v.y - 24 - c.camY) * z));
    }

    // Joystick (faint at rest).
    final (jc, jk) = joy();
    final idle = jc == null;
    final center = jc ?? l.joyHome;
    final knob = jk ?? l.joyHome;
    fill.color = Color.fromRGBO(10, 16, 24, idle ? 0.10 : 0.4);
    canvas.drawCircle(center, l.joyRadius, fill);
    stroke
      ..strokeWidth = 2.5 * u
      ..color = idle ? const Color(0x40C9E7FF) : const Color(0x55C9E7FF);
    canvas.drawCircle(center, l.joyRadius, stroke);
    fill.shader = RadialGradient(
            colors: idle ? const [Color(0x40EAF4FF), Color(0x409DB4CC)] : const [Color(0xFFEAF4FF), Color(0xFF9DB4CC)])
        .createShader(Rect.fromCircle(center: knob, radius: 26 * u));
    canvas.drawCircle(knob, 26 * u, fill);
    fill.shader = null;

    // Ability buttons (faded when an enemy stands under them).
    void button(Offset p, double r, int slot) {
      final faded = _covers(p, r);
      if (faded) canvas.saveLayer(Rect.fromCircle(center: p, radius: r + 22 * bu), _fade);
      _button(canvas, p, r, slot, me);
      if (faded) canvas.restore();
    }

    // Empowered basic ready (ability buff): pulsing aura on the attack button.
    if (me.empowerCharges > 0 && me.empowerTimer > 0) {
      final pulse = 0.5 + 0.5 * math.sin(c.time * 10);
      final aura = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (4 + 3 * pulse) * u
        ..color = Color.fromRGBO(140, 246, 255, 0.55 + 0.35 * pulse);
      canvas.drawCircle(l.attack, l.attackR + 6 * u, aura);
      if (me.empowerCharges > 1) {
        final tp = _text.get('×${me.empowerCharges}', 11 * u, const Color(0xFFBDF8FF), weight: FontWeight.w800);
        tp.paint(canvas, l.attack + Offset(l.attackR * 0.55, -l.attackR - 4 * u));
      }
    }
    button(l.attack, l.attackR, 0);
    if (c.mode == GameMode.moba) _unitButtons(canvas);
    for (var i = 0; i < l.spells.length; i++) {
      final slot = i + 1;
      if (slot == 4 && me.echoSpell < 0) continue;
      if (slot == 6 && !me.hasFlash) continue;
      button(l.spells[i], l.radiusOf(slot), slot);
    }
    // Skill-up buttons (Wild Rift style "+"), pulsing with a halo.
    for (final slot in const [1, 2, 5, 3]) {
      if (!me.canRankUp(slot)) continue;
      final q = l.upgradeOf(slot);
      final pulse = 1 + 0.14 * math.sin(c.time * 6 + slot);
      final ph = (c.time * 1.4 + slot * 0.3) % 1.0;
      stroke
        ..strokeWidth = 2 * bu
        ..color = Color.fromRGBO(255, 222, 130, 0.7 * (1 - ph));
      canvas.drawCircle(q, 11 * bu * (1 + ph * 0.8), stroke);
      fill.shader = const RadialGradient(colors: [Color(0xFFFFE9A8), Color(0xFFC8902E)])
          .createShader(Rect.fromCircle(center: q, radius: 11 * bu));
      canvas.drawCircle(q, 11 * bu * pulse, fill);
      fill.shader = null;
      stroke
        ..strokeWidth = 1.5 * bu
        ..color = const Color(0xFF3A2508);
      canvas.drawCircle(q, 11 * bu * pulse, stroke);
      stroke.strokeWidth = 2.6 * bu;
      canvas.drawLine(q + Offset(-5 * bu, 0), q + Offset(5 * bu, 0), stroke);
      canvas.drawLine(q + Offset(0, -5 * bu), q + Offset(0, 5 * bu), stroke);
    }

    // Potions.
    // No consumables in the game any more: slots only show if one exists.
    for (var i = 0; i < 3 && me.potionCount > 0; i++) {
      final item = me.consumables[i];
      final p = l.potions[i];
      fill.color = const Color(0x99101820);
      canvas.drawCircle(p, l.potionR, fill);
      stroke
        ..strokeWidth = 2 * u
        ..color = item >= 0 ? const Color(0xAAFFFFFF) : const Color(0x33FFFFFF);
      canvas.drawCircle(p, l.potionR, stroke);
      if (item >= 0) {
        ItemIcons.paint(canvas, Rect.fromCircle(center: p, radius: l.potionR * 0.8), item);
        // Healing potions share a cooldown.
        final cd = me.healPotionCooldown;
        if (cd > 0 && item < Items.all.length && Items.byIndex(item).effect == ConsumableEffect.heal) {
          fill.color = const Color(0xA0000000);
          canvas.drawCircle(p, l.potionR, fill);
          fill.color = const Color(0x66000000);
          canvas.drawArc(Rect.fromCircle(center: p, radius: l.potionR), -math.pi / 2,
              math.pi * 2 * (cd / GameConfig.healPotionCooldown).clamp(0.0, 1.0), true, fill);
          _text.paintCentered(canvas, '${cd.ceil()}', p, 12 * u, const Color(0xFFFFFFFF));
        }
      }
    }
    // Item active (blink shard).
    if (me.items.blink) {
      final p = l.itemActive;
      final r = l.potionR;
      fill.color = const Color(0x99101820);
      canvas.drawCircle(p, r, fill);
      stroke
        ..strokeWidth = 2 * u
        ..color = const Color(0xCCB8F1FF);
      canvas.drawCircle(p, r, stroke);
      ShopIcons.paint(canvas, Rect.fromCircle(center: p, radius: r * 0.8), ShopItems.blinkShard.index);
      final cd = me.blinkCooldown;
      if (cd > 0) {
        fill.color = const Color(0xA0000000);
        canvas.drawCircle(p, r, fill);
        _text.paintCentered(canvas, '${cd.ceil()}', p, 12 * u, const Color(0xFFFFFFFF));
      }
    }
    if (me.channel == Channel.potion) {
      final p = l.potions[me.channelRef.clamp(0, 2)];
      stroke
        ..strokeWidth = 4 * u
        ..color = const Color(0xFF7CFF9B);
      canvas.drawArc(Rect.fromCircle(center: p, radius: l.potionR + 4 * u), -math.pi / 2,
          math.pi * 2 * (me.channelTime / me.channelTotal).clamp(0, 1), false, stroke);
    }

    // Echo probe (ward slot): radar glyph, long cooldown shown as a sweep.
    {
      final p = l.probe;
      final r = l.probeR;
      final ready = me.probeCooldown <= 0;
      final held = c.input.probeHeld;
      fill.color = ready ? const Color(0xE6123A44) : const Color(0xCC0E161E);
      canvas.drawCircle(p, r * (held ? 1.08 : 1), fill);
      stroke
        ..strokeWidth = 2 * bu
        ..color = ready ? const Color(0xFF7FE6FF) : const Color(0x557FE6FF);
      canvas.drawCircle(p, r * (held ? 1.08 : 1), stroke);
      // radar: dot + two arcs facing right
      final g = ready ? const Color(0xFFBDF8FF) : const Color(0x66BDF8FF);
      fill.color = g;
      canvas.drawCircle(p + Offset(-r * 0.32, 0), 2.6 * bu, fill);
      stroke
        ..strokeWidth = 2.2 * bu
        ..strokeCap = StrokeCap.round
        ..color = g;
      for (final k in const [0.45, 0.8]) {
        canvas.drawArc(Rect.fromCircle(center: p + Offset(-r * 0.32, 0), radius: r * k), -0.8, 1.6, false, stroke);
      }
      stroke.strokeCap = StrokeCap.butt;
      if (!ready) {
        final frac = (me.probeCooldown / GameConfig.probeCooldown).clamp(0.0, 1.0);
        fill.color = const Color(0x99000000);
        canvas.drawArc(Rect.fromCircle(center: p, radius: r), -math.pi / 2, math.pi * 2 * frac, true, fill);
        final tp = _text.get('${me.probeCooldown.ceil()}', 11 * bu, const Color(0xFFE6F7FF), weight: FontWeight.w800);
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Recall: a portal glyph; the ring fills during the 3 s channel.
    if (recallShown(c)) {
      final p = l.recall;
      final r = l.probeR;
      final home = c.session.inOwnBase;
      final ch = me.channel == Channel.recall;
      fill.color = ch ? const Color(0xE6233C6E) : const Color(0xCC101A2A);
      canvas.drawCircle(p, r, fill);
      stroke
        ..strokeWidth = 2 * bu
        ..color = home ? const Color(0x449FC8FF) : const Color(0xFF9FC8FF);
      canvas.drawCircle(p, r, stroke);
      // little house + arrow
      final g = home ? const Color(0x669FC8FF) : const Color(0xFFE4F0FF);
      final hp = Path()
        ..moveTo(p.dx - r * 0.42, p.dy + r * 0.38)
        ..lineTo(p.dx - r * 0.42, p.dy - r * 0.05)
        ..lineTo(p.dx, p.dy - r * 0.45)
        ..lineTo(p.dx + r * 0.42, p.dy - r * 0.05)
        ..lineTo(p.dx + r * 0.42, p.dy + r * 0.38)
        ..close();
      fill.color = g;
      canvas.drawPath(hp, fill);
      fill.color = ch ? const Color(0xFF233C6E) : const Color(0xFF101A2A);
      canvas.drawRect(Rect.fromLTWH(p.dx - r * 0.12, p.dy + r * 0.08, r * 0.24, r * 0.3), fill);
      if (ch) {
        stroke
          ..strokeWidth = 4 * u
          ..color = const Color(0xFF8FD8FF);
        canvas.drawArc(Rect.fromCircle(center: p, radius: r + 4 * u), -math.pi / 2,
            math.pi * 2 * (me.channelTime / math.max(0.01, me.channelTotal)).clamp(0, 1), false, stroke);
      }
    }

    // Interaction.
    final inter = c.interaction;
    if (inter != 0) {
      final p = l.interact;
      final pulse = 1 + 0.06 * math.sin(c.time * 6);
      fill.color = inter == 1 ? const Color(0xE6B8862B) : const Color(0xE61C8F96);
      canvas.drawCircle(p, 32 * bu * pulse, fill);
      stroke
        ..strokeWidth = 2.5 * bu
        ..color = const Color(0xFFFFF2C4);
      canvas.drawCircle(p, 32 * bu * pulse, stroke);
      _text.paintCentered(canvas, inter == 1 ? 'OUVRIR' : 'ÉCHO', p, 12 * bu, const Color(0xFFFFFFFF));
    }

    _lockChip(canvas);
    _picker(canvas);
    if (c.mode.teamSize > 1 && c.tutorial == null) _pingButton(canvas);

    // Cancel zone while aiming a spell or the probe.
    if (c.input.heldSlot > 0 || c.input.probeHeld) {
      final hover = c.input.cancelHover;
      fill.color = hover ? const Color(0xEEFF4D5E) : const Color(0xAA101820);
      canvas.drawCircle(l.cancel, (hover ? 40 : 34) * u, fill);
      _text.paintCentered(canvas, 'ANNULER', l.cancel + Offset(0, 50 * u), 11 * u,
          hover ? const Color(0xFFFF8A95) : const Color(0xCCFFFFFF));
      stroke
        ..strokeWidth = 3 * u
        ..color = const Color(0xFFFFFFFF);
      final d = 11 * u;
      canvas.drawLine(l.cancel + Offset(-d, -d), l.cancel + Offset(d, d), stroke);
      canvas.drawLine(l.cancel + Offset(d, -d), l.cancel + Offset(-d, d), stroke);
    }

    // Long press without aiming: the ability card (Wild Rift).
    for (final h in c.input.held) {
      if (h.slot == 0 || h.dragging || c.time - h.t0 < InputState.infoHold) continue;
      _infoCard(canvas, me, h.slot);
      break;
    }
  }

  static const _kickers = ['ATTAQUE', 'SORT 1', 'SORT 2', 'ULTIME', 'ÉCHO', 'SORT 3'];
  static final Map<String, TextPainter> _wrapCache = {};

  static String _n(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');

  void _infoCard(Canvas canvas, Player me, int slot) {
    final u = l.unit;
    final s = me.spellFor(slot);
    final w = 290 * u;
    final pad = 12 * u;
    final mul = me.rankMul(slot);
    final stats = <String>[
      if (Player.rankIndex(slot) >= 0) 'Rang ${me.rankOf(slot)}/${slot == 3 ? me.rules.maxUltRank : me.rules.maxSpellRank}',
      if (s.damage > 0) 'Dégâts ${(s.damage * mul).round()}${s.count > 1 ? ' ×${s.count}' : ''}',
      if (s.range > 0) 'Portée ${s.range.round()}',
      if (slot == 3) 'Ultime ${me.ult.clamp(0, 100).round()} %' else if (slot != 4) 'Délai ${_n(s.cooldown)} s',
      if (me.manaCost(slot) > 0) 'Mana ${s.mana.round()}',
    ].join('  ·  ');
    TextPainter wrap(String text, double size, Color color, FontWeight weight) {
      final key = '$text|$size|${color.value}|$w';
      return _wrapCache.putIfAbsent(key, () {
        if (_wrapCache.length > 60) _wrapCache.clear();
        return TextPainter(
          text: TextSpan(
              text: text,
              style: TextStyle(fontFamily: 'Barlow', fontSize: size, color: color, fontWeight: weight, height: 1.25)),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: w - pad * 2);
      });
    }

    final title = _text.get(s.name, 15 * u, const Color(0xFFFFFFFF), weight: FontWeight.w900);
    final kick = _text.get(_kickers[slot], 9 * u, slot == 3 ? const Color(0xFFFFD45C) : const Color(0xFF9FB3C8),
        weight: FontWeight.w900);
    final st = wrap(stats, 10.5 * u, const Color(0xFFFFE9A8), FontWeight.w700);
    final desc = wrap(s.description, 11.5 * u, const Color(0xFFDDE6F0), FontWeight.w500);
    final h = pad + title.height + 4 * u + st.height + 6 * u + desc.height + pad;
    // Left of the ability arc (right of it when left-handed), above the
    // buttons' baseline.
    final echo = l.spells[3];
    final bottom = l.attack.dy + l.attackR * 0.4;
    final left = l.mirror ? echo.dx + 46 * l.bu : echo.dx - 46 * l.bu - w;
    final rect = Rect.fromLTWH(left, bottom - h, w, h);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(10 * u));
    _fill
      ..shader = null
      ..color = const Color(0xF0101622);
    canvas.drawRRect(rr, _fill);
    _stroke
      ..strokeWidth = 1.5 * u
      ..color = slot == 3 ? const Color(0xCCFFD45C) : const Color(0x887FB2E5);
    canvas.drawRRect(rr, _stroke);
    var y = rect.top + pad;
    title.paint(canvas, Offset(rect.left + pad, y));
    kick.paint(canvas, Offset(rect.left + pad + title.width + 8 * u, y + title.height - kick.height - 1 * u));
    y += title.height + 4 * u;
    st.paint(canvas, Offset(rect.left + pad, y));
    y += st.height + 6 * u;
    desc.paint(canvas, Offset(rect.left + pad, y));
  }

  /// Team ping button; held, the wheel of the four pings (tap the minimap
  /// meanwhile to ping a spot).
  void _pingButton(Canvas canvas) {
    final u = l.unit;
    final held = c.input.pingHeld;
    final p = l.pingBtn;
    _fill.color = held ? const Color(0xF01A1226) : const Color(0xB30B1118);
    canvas.drawCircle(p, l.pingR, _fill);
    _stroke
      ..strokeWidth = 1.6 * u
      ..color = held ? const Color(0xFFFFD45C) : const Color(0x99C9A24A);
    canvas.drawCircle(p, l.pingR, _stroke);
    // flag glyph
    _stroke
      ..strokeWidth = 1.8 * u
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFF3DFA6);
    canvas.drawLine(p + Offset(-4 * u, 7 * u), p + Offset(-4 * u, -7 * u), _stroke);
    _stroke.strokeCap = StrokeCap.butt;
    _fill.color = const Color(0xFFF3DFA6);
    canvas.drawPath(
        Path()
          ..moveTo(p.dx - 3.2 * u, p.dy - 7 * u)
          ..lineTo(p.dx + 6 * u, p.dy - 4 * u)
          ..lineTo(p.dx - 3.2 * u, p.dy - 0.5 * u)
          ..close(),
        _fill);
    if (!held) return;
    for (var k = 0; k < l.pingWheel.length; k++) {
      final kind = k + 1;
      final q = l.pingWheel[k];
      final hov = c.input.pingHover == kind;
      Pings.badge(canvas, q, (hov ? 17 : 14) * u, kind);
      final tp = _text.get(Pings.short[kind], 8 * u, Pings.colors[kind], weight: FontWeight.w900);
      tp.paint(canvas, q + Offset(-tp.width / 2, (hov ? 19 : 16) * u));
    }
    final hint = _text.get('Touche la mini-carte pour viser un lieu', 8.5 * u, const Color(0xFFE3DCCB),
        weight: FontWeight.w700);
    hint.paint(canvas, Offset(l.minimap.center.dx - hint.width / 2, l.minimap.bottom + 44 * u));
  }

  /// Locked enemy: portrait chip next to the attack button (tap: unlock).
  void _lockChip(Canvas canvas) {
    final id = c.lockedId;
    if (id < 0) return;
    final monster = id >= MatchController.monsterTag;
    final e = monster ? null : c.session.entry(id);
    if (!monster && e == null) return;
    final bu = l.bu;
    final p = l.lockChip;
    final r = l.lockChipR;
    final seen = c.targetVisible(id);
    if (monster && !seen) return;
    final pulse = 0.5 + 0.5 * math.sin(c.time * 5);
    _stroke
      ..strokeWidth = 2 * bu
      ..color = TeamColors.enemy.withOpacity(0.35 + 0.35 * pulse);
    canvas.drawCircle(p, r + 4 * bu, _stroke);
    if (e != null) {
      PortraitCache.medallion(canvas, p, r, e.hero, TeamColors.enemy, ringWidth: 2.4 * bu);
    } else {
      // Locked monster: dark disc with three claw marks.
      _fill.color = const Color(0xF0181014);
      canvas.drawCircle(p, r, _fill);
      _stroke
        ..strokeWidth = 2.4 * bu
        ..color = TeamColors.enemy;
      canvas.drawCircle(p, r, _stroke);
      _stroke
        ..strokeWidth = 2.2 * bu
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFD9C2);
      for (var k = -1; k <= 1; k++) {
        final o = Offset(k * r * 0.32, 0);
        canvas.drawLine(p + o + Offset(r * 0.18, -r * 0.5), p + o + Offset(-r * 0.18, r * 0.5), _stroke);
      }
      _stroke.strokeCap = StrokeCap.butt;
    }
    if (!seen) {
      _fill.color = const Color(0x99000000);
      canvas.drawCircle(p, r, _fill);
    }
    // small cross badge
    final q = p + Offset(r * 0.72, -r * 0.72);
    _fill.color = const Color(0xF0140A10);
    canvas.drawCircle(q, 6 * bu, _fill);
    _stroke
      ..strokeWidth = 1.8 * bu
      ..color = const Color(0xFFFFFFFF);
    final d = 2.6 * bu;
    canvas.drawLine(q + Offset(-d, -d), q + Offset(d, d), _stroke);
    canvas.drawLine(q + Offset(d, -d), q + Offset(-d, d), _stroke);
  }

  /// Wild Rift lock-on: while the attack button is slid toward an enemy
  /// (highlighted in the world), its name shows over the button.
  void _picker(Canvas canvas) {
    final att = c.input.attack;
    if (att == null || !att.pickOpen || att.pickHover < 0) return;
    final name = c.targetName(att.pickHover);
    if (name == null) return;
    final bu = l.bu;
    // name on a pill over the attack button (the thumb hides the button)
    final tp = _text.get(name, 10 * bu, const Color(0xFFFFE9A8), weight: FontWeight.w900);
    final at = l.attack - Offset(0, l.attackR + 14 * bu);
    final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: at, width: tp.width + 14 * bu, height: tp.height + 6 * bu), Radius.circular(8 * bu));
    _fill.color = const Color(0xE6100A14);
    canvas.drawRRect(pill, _fill);
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  static final Paint _ring = Paint()..style = PaintingStyle.stroke;

  /// 5v5 minion and turret attack buttons (lit while in use).
  void _unitButtons(Canvas canvas) {
    final u = l.bu;
    final attacking = c.input.attack != null;
    for (var k = 1; k <= 2; k++) {
      final p = k == 1 ? l.minionBtn : l.turretBtn;
      final r = l.unitBtnR;
      final on = attacking && c.attackFilter == k;
      canvas.drawCircle(p + Offset(0, 2 * u), r + 2 * u, _solid(const Color(0x55000000)));
      canvas.drawCircle(p, r, _solid(on ? const Color(0xE63A2A10) : const Color(0xCC14181F)));
      _ring
        ..strokeWidth = 1.8 * u
        ..color = on ? const Color(0xFFFFD36A) : const Color(0x99C9A24A);
      canvas.drawCircle(p, r, _ring);
      final ink = _solid(on ? const Color(0xFFFFE9A8) : const Color(0xFFD8CCB0));
      if (k == 1) {
        // minion: helmet with a crest
        canvas.drawArc(Rect.fromCircle(center: p + Offset(0, 2 * u), radius: 7.5 * u), math.pi, math.pi, true, ink);
        canvas.drawRect(Rect.fromLTWH(p.dx - 7.5 * u, p.dy + 2 * u, 15 * u, 3 * u), ink);
        canvas.drawRect(Rect.fromLTWH(p.dx - 1.2 * u, p.dy - 9 * u, 2.4 * u, 6 * u), ink);
      } else {
        // turret: a tower with battlements
        canvas.drawRect(Rect.fromLTWH(p.dx - 5 * u, p.dy - 4 * u, 10 * u, 12 * u), ink);
        canvas.drawRect(Rect.fromLTWH(p.dx - 7.5 * u, p.dy - 8 * u, 15 * u, 4 * u), ink);
        for (final dx in const [-6.0, -1.5, 3.0]) {
          canvas.drawRect(Rect.fromLTWH(p.dx + dx * u, p.dy - 11 * u, 3 * u, 3 * u), ink);
        }
      }
    }
  }

  /// 5v5 jungler's Smite (echo slot): golden claws, charges, recharge sweep.
  void _smiteButton(Canvas canvas, Offset p, double r, Player me) {
    final u = l.bu;
    final held = c.input.held.any((h) => h.slot == 4);
    final rr = r * (held ? 1.06 : 1);
    canvas.drawCircle(p + Offset(0, 3 * u), rr + 3 * u, _solid(const Color(0x66000000)));
    _fill.shader = const RadialGradient(colors: [Color(0xFF5A3A12), Color(0xFF1A0F06)])
        .createShader(Rect.fromCircle(center: p, radius: rr));
    canvas.drawCircle(p, rr, _fill);
    _fill.shader = null;
    // three claw slashes
    final claw = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.2 * u
      ..color = const Color(0xFFFFD36A);
    for (var i = -1; i <= 1; i++) {
      final o = Offset(i * 6.5 * u, 0);
      final path = Path()
        ..moveTo(p.dx + o.dx - 6 * u, p.dy - 10 * u)
        ..quadraticBezierTo(p.dx + o.dx + 3 * u, p.dy, p.dx + o.dx + 4 * u, p.dy + 11 * u);
      canvas.drawPath(path, claw);
    }
    claw
      ..strokeWidth = 1.2 * u
      ..color = const Color(0xFFFFF4C8);
    canvas.drawCircle(p + Offset(-rr * 0.45, -rr * 0.45), 2 * u, claw..style = PaintingStyle.fill);
    final ready = me.smiteCharges > 0 && me.smiteCd <= 0;
    if (!ready) {
      canvas.drawCircle(p, rr, _solid(const Color(0xA0000000)));
      final left = me.smiteCharges > 0 ? me.smiteCd : 45 - me.smiteRecharge;
      if (me.smiteCharges == 0) {
        canvas.drawArc(Rect.fromCircle(center: p, radius: rr), -math.pi / 2,
            math.pi * 2 * (me.smiteRecharge / 45).clamp(0.0, 1.0), true, _solid(const Color(0x33FFD36A)));
      }
      _text.paintCentered(canvas, '${left.ceil()}', p, 13 * u, const Color(0xFFFFFFFF));
    }
    _ring
      ..strokeWidth = 2.2 * u
      ..color = ready ? const Color(0xFFFFD36A) : const Color(0x88C9A24A);
    canvas.drawCircle(p, rr, _ring);
    // charges badge
    final bp = p + Offset(rr * 0.72, -rr * 0.72);
    canvas.drawCircle(bp, 7.5 * u, _solid(const Color(0xFF1A0F06)));
    _ring
      ..strokeWidth = 1.4 * u
      ..color = const Color(0xFFFFD36A);
    canvas.drawCircle(bp, 7.5 * u, _ring);
    _text.paintCentered(canvas, '${me.smiteCharges}', bp, 9.5 * u, const Color(0xFFFFE9A8));
  }

  /// 5v5 summoner spells: Flash (slot 6) and the second one (echo slot).
  void _summonerButton(Canvas canvas, Offset p, double r, int slot, Player me) {
    final u = l.bu;
    final spell = me.spellFor(slot);
    final held = c.input.held.any((h) => h.slot == slot);
    final rr = r * (held ? 1.06 : 1);
    canvas.drawCircle(p + Offset(0, 3 * u), rr + 3 * u, _solid(const Color(0x66000000)));
    SummonerArt.paint(canvas, Rect.fromCircle(center: p, radius: rr), spell.index);
    final cd = slot == 6 ? me.flashCd : me.sumCd;
    if (cd > 0) {
      final rect = Rect.fromCircle(center: p, radius: rr);
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * (cd / spell.cooldown).clamp(0.0, 1.0), true,
          _solid(const Color(0xB0081018)));
      canvas.drawCircle(p, rr, _solid(const Color(0x33000000)));
      _text.paintCentered(canvas, '${cd.ceil()}', p, 13 * u, const Color(0xFFFFFFFF));
    }
    _ring
      ..strokeWidth = 2.2 * u
      ..color = cd > 0 ? const Color(0x55FFFFFF) : SummonerArt.accent(spell.index).withOpacity(0.9);
    canvas.drawCircle(p, rr, _ring);
  }

  Paint _solid(Color c) => _fill
    ..shader = null
    ..color = c;

  void _button(Canvas canvas, Offset p, double r, int slot, Player me) {
    if (slot == 4 && me.hasSmite) {
      _smiteButton(canvas, p, r, me);
      return;
    }
    if (slot == 6 || (slot == 4 && me.hasFlash)) {
      _summonerButton(canvas, p, r, slot, me);
      return;
    }
    final spell = me.spellFor(slot);
    final u = l.bu;
    final held = c.input.held.any((h) => h.slot == slot);
    final recast = me.recastSlot == slot && me.recastTimer > 0;
    final hasCd = slot < 3 || slot == 5;
    final cd = hasCd ? me.cooldowns[slot] : 0.0;
    final total = hasCd ? me.cooldownFor(slot, spell) : 1;
    var ready = me.cooldownLeft(slot) <= 0 || recast;
    if (me.silenceTimer > 0 && slot != 0) ready = false;
    final cost = me.manaCost(slot);
    final noMana = !recast && cost > 0 && me.mana < cost;

    canvas.drawCircle(p + Offset(0, 3 * u), r + 3 * u, _solid(const Color(0x66000000)));
    final rect = Rect.fromCircle(center: p, radius: r * (held ? 1.06 : 1));
    if (slot == 4) {
      SpellIcons.paintEcho(canvas, rect, spell.index);
    } else {
      SpellIcons.paint(canvas, rect, spell.index);
    }

    if (!me.learned(slot)) {
      // Not learned yet: dark, padlock, rank pips.
      canvas.drawCircle(p, r, _solid(const Color(0xD0080A10)));
      final body = Rect.fromCenter(center: p + Offset(0, 3 * u), width: 14 * u, height: 11 * u);
      canvas.drawRRect(RRect.fromRectAndRadius(body, Radius.circular(2 * u)), _solid(const Color(0xFFB8B0A0)));
      _ring
        ..strokeWidth = 2 * u
        ..color = const Color(0xFFB8B0A0);
      canvas.drawArc(Rect.fromCenter(center: p + Offset(0, -2 * u), width: 9 * u, height: 11 * u), math.pi, math.pi,
          false, _ring);
      _ring.color = const Color(0x44FFFFFF);
      canvas.drawCircle(p, r, _ring);
      if (slot == 3) {
        _text.paintCentered(canvas, 'NIV. ${me.rules.ultRankLevel(1)}', p + Offset(0, r + 9 * u), 9 * u,
            const Color(0xFFB8B0A0));
      }
      _rankPips(canvas, p, r, slot, me);
      return;
    }
    if (ready && noMana) {
      canvas.drawCircle(p, r, _solid(const Color(0x990A1E5C)));
    }
    if (!ready && slot != 3) {
      final frac = total > 0 ? (cd / total).clamp(0.0, 1.0) : 1.0;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * frac, true, _solid(const Color(0xB0081018)));
      canvas.drawCircle(p, r, _solid(const Color(0x33000000)));
      if (cd > 0.05) {
        _text.paintCentered(canvas, cd >= 1 ? cd.ceil().toString() : cd.toStringAsFixed(1), p,
            (slot == 0 ? 18 : 16) * u, const Color(0xFFFFFFFF));
      }
    }
    final ring = _ring..strokeWidth = 3 * u;
    if (slot == 3) {
      final charge = (me.ult / 100).clamp(0.0, 1.0);
      if (charge < 1) {
        canvas.drawCircle(p, r, _solid(const Color(0x99081018)));
        final secs = me.ultSecondsLeft.ceil();
        final txt = secs >= 60 ? '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}' : '$secs';
        _text.paintCentered(canvas, txt, p, 15 * u, const Color(0xFFFFFFFF));
      }
      ring.color = const Color(0x55FFFFFF);
      canvas.drawCircle(p, r + 3 * u, ring);
      ring.color = charge >= 1 ? const Color(0xFFFFD45C) : const Color(0xFFB98CFF);
      canvas.drawArc(Rect.fromCircle(center: p, radius: r + 3 * u), -math.pi / 2,
          math.pi * 2 * charge, false, ring);
      if (charge >= 1) {
        // (a cached image of the blurred disc: no blur pass every frame)
        Fx.blurOval(canvas, Rect.fromCircle(center: p, radius: r + 6 * u), 8, 0xFFD45C,
            0.25 + 0.2 * math.sin(c.time * 5));
      }
    } else {
      ring.color = ready ? const Color(0xCCFFFFFF) : const Color(0x55FFFFFF);
      canvas.drawCircle(p, r, ring);
    }
    if (cost > 0 && !recast) {
      // mana cost pill
      final pc = p + Offset(0, r + 1 * u);
      final pill = RRect.fromRectAndRadius(Rect.fromCenter(center: pc, width: 24 * u, height: 12 * u), Radius.circular(6 * u));
      canvas.drawRRect(pill, _solid(noMana ? const Color(0xEE5C1020) : const Color(0xEE13285E)));
      _ring
        ..strokeWidth = 1
        ..color = const Color(0xFF6FA0FF);
      canvas.drawRRect(pill, _ring);
      _text.paintCentered(canvas, cost.round().toString(), pc, 8.5 * u, const Color(0xFFDDE8FF));
    }
    if (recast) {
      _ring
        ..color = const Color(0xFF5CF2E6)
        ..strokeWidth = 4 * u;
      canvas.drawArc(Rect.fromCircle(center: p, radius: r + 5 * u), -math.pi / 2,
          math.pi * 2 * (me.recastTimer / spell.recast).clamp(0, 1), false, _ring);
      _text.paintCentered(canvas, 'RELANCER', p + Offset(0, r + 12 * u), 10 * u, const Color(0xFF5CF2E6));
    }
    _rankPips(canvas, p, r, slot, me);
    if (slot == 0 && me.hero.passive.kind == PassiveKind.runes) {
      for (var i = 0; i < 3; i++) {
        final a = -math.pi / 2 + (i - 1) * 0.45;
        final q = p + Offset(math.cos(a), math.sin(a)) * (r + 10 * u);
        canvas.drawCircle(q, 5 * u, _solid(i < me.runes ? const Color(0xFF5CF2E6) : const Color(0x55FFFFFF)));
      }
    }
    if (slot == 0 && me.hero.passive.kind == PassiveKind.trophies && me.runes > 0) {
      // Hakon's trophies (stored in runes): tooth counter above the button
      final q = p + Offset(0, -r - 12 * u);
      final full = me.runes >= me.hero.passive.c;
      _text.paintCentered(canvas, '🦷 ${me.runes}', q, 11 * u, full ? const Color(0xFFFFD27A) : const Color(0xFFF4ECDC));
    }
    if (slot == 0 && spell.chargeable && me.chargeTime > 0) {
      _ring
        ..color = const Color(0xFFFFD45C)
        ..strokeWidth = 5 * u;
      canvas.drawArc(Rect.fromCircle(center: p, radius: r + 6 * u), -math.pi / 2,
          math.pi * 2 * (me.chargeTime / spell.chargeTime).clamp(0, 1), false, _ring);
    }
  }

  void _rankPips(Canvas canvas, Offset p, double r, int slot, Player me) {
    if (Player.rankIndex(slot) < 0) return;
    final u = l.bu;
    final max = slot == 3 ? me.rules.maxUltRank : me.rules.maxSpellRank;
    final rank = me.rankOf(slot);
    for (var k = 0; k < max; k++) {
      final a = -math.pi / 2 + (k - (max - 1) / 2) * 0.32;
      final q = p + Offset(math.cos(a), math.sin(a)) * (r + 6 * u);
      canvas.drawCircle(q, 3 * u, _solid(const Color(0xCC000000)));
      canvas.drawCircle(q, 2.2 * u, _solid(k < rank ? const Color(0xFFFFD45C) : const Color(0x55FFFFFF)));
    }
  }

  @override
  bool shouldRepaint(covariant _ControlsPainter old) => true;
}
