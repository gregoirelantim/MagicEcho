import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../game/art/icons.dart';
import '../game/input_state.dart';
import '../game/match_controller.dart';
import 'text_cache.dart';

/// Positions of the on-screen controls for a given screen size.
class ControlsLayout {
  final Size size;
  late final double unit;
  late final Offset joyHome;
  late final double joyRadius;
  late final Offset attack;
  late final double attackR;
  late final List<Offset> spells; // by slot - 1: 1, 2, 3 (ult), 4 (echo), 5 (spell 3)
  late final double spellR;
  late final List<Offset> potions;
  late final double potionR;
  late final Offset interact;
  late final Offset probe;
  late final double probeR;
  late final Offset cancel;
  late final Rect minimap;

  ControlsLayout(this.size) {
    unit = (size.height / 400).clamp(0.75, 1.5);
    final u = unit;
    joyRadius = 62 * u;
    joyHome = Offset(40 * u + joyRadius + 40 * u, size.height - 118 * u - joyRadius);
    attackR = 46 * u;
    attack = Offset(size.width - 34 * u - attackR, size.height - 34 * u - attackR);
    spellR = 29 * u;
    // Wild Rift-like arc around the attack button: spells 1, 2, 3 from the
    // left to the top, the ultimate right above the attack button.
    spells = [
      attack + Offset(-122 * u, 6 * u), // spell 1
      attack + Offset(-101 * u, -68 * u), // spell 2
      attack + Offset(25 * u, -119 * u), // ultimate
      attack + Offset(-205 * u, 30 * u), // echo
      attack + Offset(-46 * u, -113 * u), // spell 3
    ];
    potionR = 22 * u;
    potions = [
      for (var i = 0; i < 3; i++)
        Offset(284 * u + i * 50 * u, size.height - 32 * u)
    ];
    interact = attack + Offset(-170 * u, -150 * u);
    // Echo probe: the Wild Rift ward slot, left of the ability arc.
    probe = attack + Offset(-196 * u, -64 * u);
    probeR = 21 * u;
    cancel = Offset(size.width - 250 * u, 70 * u);
    final side = 128 * u; // same rect as the HUD minimap
    minimap = Rect.fromLTWH(size.width - side - 12 * u, 10 * u, side, side);
  }

  double get maxDrag => 100 * unit;

  double radiusOf(int slot) => slot == 3 ? spellR * 1.15 : spellR;

  /// Skill-up "+" button of [slot].
  Offset upgradeOf(int slot) {
    final p = spells[slot - 1];
    final r = radiusOf(slot);
    return p + Offset(-r * 0.78, -r * 0.78);
  }
}

/// Multi-touch controls: floating joystick on the left, ability buttons on
/// the right (tap = auto-aim, drag = manual aim with indicator, drag to the
/// cross = cancel).
class ControlsOverlay extends StatefulWidget {
  final MatchController controller;
  const ControlsOverlay({super.key, required this.controller});

  @override
  State<ControlsOverlay> createState() => _ControlsOverlayState();
}

class _Touch {
  // -1 joystick, -2 camera drag, -3 minimap look, slot otherwise,
  // 100+i potion, 200 interact, 300+slot skill-up
  final int role;
  final Offset origin;
  Offset pos;
  final double t0;
  _Touch(this.role, this.origin, this.pos, this.t0);
}

class _ControlsOverlayState extends State<ControlsOverlay> {
  final Map<int, _Touch> _touches = {};
  Offset? _joyCenter;
  Offset? _joyKnob;

  MatchController get c => widget.controller;
  InputState get input => c.input;

  double get _now => c.time;

  void _down(PointerDownEvent e, ControlsLayout l) {
    final p = e.localPosition;
    final me = c.me;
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
      if (me.canRankUp(slot) && (p - l.upgradeOf(slot)).distance <= 15 * l.unit) {
        _touches[e.pointer] = _Touch(300 + slot, p, p, _now);
        return;
      }
    }
    // Buttons first.
    if ((p - l.attack).distance <= l.attackR + 14 * l.unit) {
      _start(e.pointer, 0, p);
      return;
    }
    for (var i = 0; i < l.spells.length; i++) {
      final slot = i + 1;
      if (slot == 4 && me.echoSpell < 0) continue;
      if ((p - l.spells[i]).distance <= l.radiusOf(slot) + 8 * l.unit) {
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
    if ((p - l.probe).distance <= l.probeR + 8 * l.unit) {
      _touches[e.pointer] = _Touch(500, p, p, _now);
      input
        ..probeHeld = true
        ..probeDragging = false
        ..probeDX = 0
        ..probeDY = 0;
      return;
    }
    if (c.interaction != 0 && (p - l.interact).distance <= 36 * l.unit) {
      _touches[e.pointer] = _Touch(200, p, p, _now);
      return;
    }
    // Joystick: anywhere on the left half.
    if (p.dx < l.size.width * 0.5 && !_touches.values.any((t) => t.role == -1)) {
      _touches[e.pointer] = _Touch(-1, p, p, _now);
      _joyCenter = p;
      _joyKnob = p;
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

  void _start(int pointer, int slot, Offset p) {
    if (input.heldSlot >= 0 && input.heldSlot != slot) return;
    _touches[pointer] = _Touch(slot, p, p, _now);
    input
      ..heldSlot = slot
      ..dragX = 0
      ..dragY = 0
      ..dragging = false
      ..cancelHover = false;
  }

  void _move(PointerMoveEvent e, ControlsLayout l) {
    final t = _touches[e.pointer];
    if (t == null) return;
    t.pos = e.localPosition;
    if (t.role == -1) {
      _updateJoy(t.pos, l);
    } else if (t.role == -2) {
      // small dead zone so that a stray tap does not jolt the camera
      final d = t.pos - t.origin;
      final dz = 10 * l.unit;
      if (d.distance > dz) {
        final k = (d.distance - dz) / d.distance;
        input
          ..panX = d.dx * k
          ..panY = d.dy * k;
      }
    } else if (t.role == -3) {
      _lookAt(t.pos, l);
    } else if (t.role == 500) {
      final d = t.pos - t.origin;
      input
        ..probeDragging = input.probeDragging || d.distance > 16 * l.unit
        ..probeDX = d.dx
        ..probeDY = d.dy
        ..cancelHover = (t.pos - l.cancel).distance < 46 * l.unit;
    } else if (t.role >= 0 && t.role < 10) {
      final d = t.pos - t.origin;
      final dragged = d.distance > 16 * l.unit;
      input
        ..dragging = input.dragging || dragged
        ..dragX = (d.dx / l.maxDrag).clamp(-1.5, 1.5)
        ..dragY = (d.dy / l.maxDrag).clamp(-1.5, 1.5)
        ..cancelHover = t.role != 0 && (t.pos - l.cancel).distance < 46 * l.unit;
      final m = math.sqrt(input.dragX * input.dragX + input.dragY * input.dragY);
      if (m > 1) {
        input
          ..dragX /= m
          ..dragY /= m;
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
      if (!cancelled && !input.cancelHover && c.me.probeCooldown <= 0) {
        input
          ..probeFire = true
          ..probeManual = input.probeDragging;
      }
      input
        ..probeHeld = false
        ..cancelHover = false;
      return;
    }
    if (t.role >= 300) {
      input.upgrade = t.role - 300;
      return;
    }
    final slot = t.role;
    // Attack button dragged then released: lock the enemy under the drag
    // (or clear the lock when released over nothing).
    if (slot == 0 && !cancelled && input.dragging && !c.me.spellFor(0).chargeable) {
      input.lockRelease = true;
    }
    if (!cancelled && !input.cancelHover) {
      final basic = c.me.spellFor(0);
      final quickTap = _now - t.t0 < 0.12;
      if (slot != 0 || basic.chargeable || quickTap) {
        input.casts.add(QueuedCast(slot, input.dragging, input.dragX, input.dragY));
      }
    }
    if (input.heldSlot == slot) {
      input
        ..heldSlot = -1
        ..dragging = false
        ..cancelHover = false;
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

class _ControlsPainter extends CustomPainter {
  final MatchController c;
  final ControlsLayout l;
  final (Offset?, Offset?) Function() joy;
  static final TextCache _text = TextCache();

  _ControlsPainter(this.c, this.l, this.joy) : super(repaint: c.frame);

  @override
  void paint(Canvas canvas, Size size) {
    if (!c.session.alive) return;
    final me = c.me;
    final u = l.unit;
    final fill = Paint();
    final stroke = Paint()..style = PaintingStyle.stroke;

    // Joystick.
    final (jc, jk) = joy();
    final center = jc ?? l.joyHome;
    final knob = jk ?? l.joyHome;
    fill.color = Color.fromRGBO(10, 16, 24, jc == null ? 0.28 : 0.4);
    canvas.drawCircle(center, l.joyRadius, fill);
    stroke
      ..strokeWidth = 2.5 * u
      ..color = const Color(0x55C9E7FF);
    canvas.drawCircle(center, l.joyRadius, stroke);
    fill.shader = RadialGradient(colors: const [Color(0xFFEAF4FF), Color(0xFF9DB4CC)])
        .createShader(Rect.fromCircle(center: knob, radius: 26 * u));
    canvas.drawCircle(knob, 26 * u, fill);
    fill.shader = null;

    // Ability buttons.
    _button(canvas, l.attack, l.attackR, 0, me);
    for (var i = 0; i < l.spells.length; i++) {
      final slot = i + 1;
      if (slot == 4 && me.echoSpell < 0) continue;
      _button(canvas, l.spells[i], l.radiusOf(slot), slot, me);
    }
    // Skill-up buttons (Wild Rift style "+").
    for (final slot in const [1, 2, 5, 3]) {
      if (!me.canRankUp(slot)) continue;
      final q = l.upgradeOf(slot);
      final pulse = 1 + 0.08 * math.sin(c.time * 6 + slot);
      fill.shader = const RadialGradient(colors: [Color(0xFFFFE9A8), Color(0xFFC8902E)])
          .createShader(Rect.fromCircle(center: q, radius: 11 * u));
      canvas.drawCircle(q, 11 * u * pulse, fill);
      fill.shader = null;
      stroke
        ..strokeWidth = 1.5 * u
        ..color = const Color(0xFF3A2508);
      canvas.drawCircle(q, 11 * u * pulse, stroke);
      stroke
        ..strokeWidth = 2.6 * u
        ..color = const Color(0xFF3A2508);
      canvas.drawLine(q + Offset(-5 * u, 0), q + Offset(5 * u, 0), stroke);
      canvas.drawLine(q + Offset(0, -5 * u), q + Offset(0, 5 * u), stroke);
    }

    // Potions.
    for (var i = 0; i < 3; i++) {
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
        ..strokeWidth = 2 * u
        ..color = ready ? const Color(0xFF7FE6FF) : const Color(0x557FE6FF);
      canvas.drawCircle(p, r * (held ? 1.08 : 1), stroke);
      // radar: dot + two arcs facing right
      final g = ready ? const Color(0xFFBDF8FF) : const Color(0x66BDF8FF);
      fill.color = g;
      canvas.drawCircle(p + Offset(-r * 0.32, 0), 2.6 * u, fill);
      stroke
        ..strokeWidth = 2.2 * u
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
        final tp = _text.get('${me.probeCooldown.ceil()}', 11 * u, const Color(0xFFE6F7FF), weight: FontWeight.w800);
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Interaction.
    final inter = c.interaction;
    if (inter != 0) {
      final p = l.interact;
      final pulse = 1 + 0.06 * math.sin(c.time * 6);
      fill.color = inter == 1 ? const Color(0xE6B8862B) : const Color(0xE61C8F96);
      canvas.drawCircle(p, 32 * u * pulse, fill);
      stroke
        ..strokeWidth = 2.5 * u
        ..color = const Color(0xFFFFF2C4);
      canvas.drawCircle(p, 32 * u * pulse, stroke);
      _text.paintCentered(canvas, inter == 1 ? 'OUVRIR' : 'ÉCHO', p, 12 * u, const Color(0xFFFFFFFF));
    }

    // Cancel zone while aiming a spell.
    if (c.input.heldSlot > 0) {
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
  }

  void _button(Canvas canvas, Offset p, double r, int slot, Player me) {
    final spell = me.spellFor(slot);
    final u = l.unit;
    final held = c.input.heldSlot == slot;
    final recast = me.recastSlot == slot && me.recastTimer > 0;
    final hasCd = slot < 3 || slot == 5;
    final cd = hasCd ? me.cooldowns[slot] : 0.0;
    final total = hasCd ? me.cooldownFor(slot, spell) : 1;
    var ready = me.cooldownLeft(slot) <= 0 || recast;
    if (me.silenceTimer > 0 && slot != 0) ready = false;
    final cost = me.manaCost(slot);
    final noMana = !recast && cost > 0 && me.mana < cost;

    final shadow = Paint()..color = const Color(0x66000000);
    canvas.drawCircle(p + Offset(0, 3 * u), r + 3 * u, shadow);
    final rect = Rect.fromCircle(center: p, radius: r * (held ? 1.06 : 1));
    if (slot == 4) {
      SpellIcons.paintEcho(canvas, rect, spell.index);
    } else {
      SpellIcons.paint(canvas, rect, spell.index);
    }

    if (!me.learned(slot)) {
      // Not learned yet: dark, padlock, rank pips.
      canvas.drawCircle(p, r, Paint()..color = const Color(0xD0080A10));
      final lp = Paint()..color = const Color(0xFFB8B0A0);
      final body = Rect.fromCenter(center: p + Offset(0, 3 * u), width: 14 * u, height: 11 * u);
      canvas.drawRRect(RRect.fromRectAndRadius(body, Radius.circular(2 * u)), lp);
      canvas.drawArc(Rect.fromCenter(center: p + Offset(0, -2 * u), width: 9 * u, height: 11 * u), math.pi, math.pi,
          false, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * u
            ..color = const Color(0xFFB8B0A0));
      canvas.drawCircle(p, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * u
        ..color = const Color(0x44FFFFFF));
      if (slot == 3) {
        _text.paintCentered(canvas, 'NIV. ${Levels.ultRankLevel(1)}', p + Offset(0, r + 9 * u), 9 * u,
            const Color(0xFFB8B0A0));
      }
      _rankPips(canvas, p, r, slot, me);
      return;
    }
    if (ready && noMana) {
      canvas.drawCircle(p, r, Paint()..color = const Color(0x990A1E5C));
    }
    if (!ready && slot != 3) {
      final frac = total > 0 ? (cd / total).clamp(0.0, 1.0) : 1.0;
      final dim = Paint()..color = const Color(0xB0081018);
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * frac, true, dim);
      canvas.drawCircle(p, r, Paint()..color = const Color(0x33000000));
      if (cd > 0.05) {
        _text.paintCentered(canvas, cd >= 1 ? cd.ceil().toString() : cd.toStringAsFixed(1), p,
            (slot == 0 ? 18 : 16) * u, const Color(0xFFFFFFFF));
      }
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * u;
    if (slot == 3) {
      final charge = (me.ult / 100).clamp(0.0, 1.0);
      if (charge < 1) {
        canvas.drawCircle(p, r, Paint()..color = const Color(0x99081018));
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
        final glow = Paint()
          ..color = Color.fromRGBO(255, 212, 92, 0.25 + 0.2 * math.sin(c.time * 5))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
        canvas.drawCircle(p, r + 6 * u, glow);
      }
    } else {
      ring.color = ready ? const Color(0xCCFFFFFF) : const Color(0x55FFFFFF);
      canvas.drawCircle(p, r, ring);
    }
    if (cost > 0 && !recast) {
      // mana cost pill
      final pc = p + Offset(0, r + 1 * u);
      final pill = RRect.fromRectAndRadius(Rect.fromCenter(center: pc, width: 24 * u, height: 12 * u), Radius.circular(6 * u));
      canvas.drawRRect(pill, Paint()..color = noMana ? const Color(0xEE5C1020) : const Color(0xEE13285E));
      canvas.drawRRect(
          pill,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFF6FA0FF));
      _text.paintCentered(canvas, cost.round().toString(), pc, 8.5 * u, const Color(0xFFDDE8FF));
    }
    if (recast) {
      ring
        ..color = const Color(0xFF5CF2E6)
        ..strokeWidth = 4 * u;
      canvas.drawArc(Rect.fromCircle(center: p, radius: r + 5 * u), -math.pi / 2,
          math.pi * 2 * (me.recastTimer / spell.recast).clamp(0, 1), false, ring);
      _text.paintCentered(canvas, 'RELANCER', p + Offset(0, r + 12 * u), 10 * u, const Color(0xFF5CF2E6));
    }
    _rankPips(canvas, p, r, slot, me);
    if (slot == 0 && me.hero.passive.kind == PassiveKind.runes) {
      for (var i = 0; i < 3; i++) {
        final a = -math.pi / 2 + (i - 1) * 0.45;
        final q = p + Offset(math.cos(a), math.sin(a)) * (r + 10 * u);
        canvas.drawCircle(q, 5 * u,
            Paint()..color = i < me.runes ? const Color(0xFF5CF2E6) : const Color(0x55FFFFFF));
      }
    }
    if (slot == 0 && spell.chargeable && me.chargeTime > 0) {
      ring
        ..color = const Color(0xFFFFD45C)
        ..strokeWidth = 5 * u;
      canvas.drawArc(Rect.fromCircle(center: p, radius: r + 6 * u), -math.pi / 2,
          math.pi * 2 * (me.chargeTime / spell.chargeTime).clamp(0, 1), false, ring);
    }
  }

  void _rankPips(Canvas canvas, Offset p, double r, int slot, Player me) {
    if (Player.rankIndex(slot) < 0) return;
    final u = l.unit;
    final max = slot == 3 ? Levels.maxUltRank : Levels.maxSpellRank;
    final rank = me.rankOf(slot);
    for (var k = 0; k < max; k++) {
      final a = -math.pi / 2 + (k - (max - 1) / 2) * 0.32;
      final q = p + Offset(math.cos(a), math.sin(a)) * (r + 6 * u);
      canvas.drawCircle(q, 3 * u, Paint()..color = const Color(0xCC000000));
      canvas.drawCircle(q, 2.2 * u, Paint()..color = k < rank ? const Color(0xFFFFD45C) : const Color(0x55FFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _ControlsPainter old) => true;
}
