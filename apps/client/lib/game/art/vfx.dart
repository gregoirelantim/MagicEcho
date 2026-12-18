// Spell visuals, dark-fantasy grade: projectiles, ground areas, ice walls and
// a pooled particle / effect system (drawRawAtlas, no per-frame allocations in
// update). Look: hot white cores, thin streak sparks, embers, dark smoke
// wisps, shock rings with a faint wake; colour comes from the magic light.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:game_core/data.dart';

import 'vfx_heroes.dart';
import 'art_kit.dart';
import 'cel_kit.dart';
import 'looks/look_kit.dart';
import '../palette.dart';

String _sid(int i) => (i >= 0 && i < Spells.all.length) ? Spells.all[i].id : '';

SpellDef? _sdef(int i) => (i >= 0 && i < Spells.all.length) ? Spells.all[i] : null;

/// Magic-light colour (rgb) per hero index: the only saturated colours.
const List<int> _heroGlow = [
  0xFF6A1A, // Pyra ember
  0x8FDFFF, // Glacius frost
  0xD8B05A, // Sylve amber sap
  0xA868F0, // Umbra violet
  0x3FE0E8, // Brann teal runes
  0xCFE6FF, // Kael starlight
  0xE05A9A, // Vesper rose illusion
];

List<int>? _glowTable;
List<int>? _elemTable;

List<bool>? _ultTable;

/// True for a hero's ultimate (bigger impacts).
bool _isUlt(int i) {
  final t = _ultTable ??= [for (final s in Spells.all) Heroes.all.any((h) => h.ultimate.id == s.id)];
  return i >= 0 && i < t.length && t[i];
}

/// Element (= owning hero index 0..6) of a spell, -1 if none.
int _spellElem(int i) {
  final t = _elemTable ??= () {
    final out = List<int>.filled(Spells.all.length, -1);
    for (var s = 0; s < Spells.all.length; s++) {
      final id = Spells.all[s].id;
      if (id == 'claw') {
        out[s] = 2;
        continue;
      }
      for (var h = 0; h < Heroes.all.length; h++) {
        final hd = Heroes.all[h];
        if (hd.basic.id == id || hd.spell1.id == id || hd.spell2.id == id || hd.spell3.id == id || hd.ultimate.id == id) {
          // heroes 7+ borrow the closest element look (Hakon gold, Morga /
          // Vhar fire, Rikko rune-cyan, Nyx shadow)
          // Dombart gold, Zekka / Lioba leaf-green, Sumi shadow
          out[s] = h < 7 ? h : (h < 12 ? const [5, 0, 4, 0, 3][h - 7] : const [5, 2, 2, 3][(h - 12) % 4]);
          break;
        }
      }
    }
    return out;
  }();
  return (i >= 0 && i < t.length) ? t[i] : -1;
}

/// Magic colour (rgb) of the hero owning a spell, or arcane cyan.
int _spellGlow(int i) {
  final t = _glowTable ??= _buildGlowTable();
  return (i >= 0 && i < t.length) ? t[i] : 0x5CF2E6;
}

List<int> _buildGlowTable() {
  final t = List<int>.filled(Spells.all.length, 0x5CF2E6);
  for (var s = 0; s < Spells.all.length; s++) {
    final id = Spells.all[s].id;
    if (id == 'claw') {
      t[s] = 0xE8C878;
      continue;
    }
    for (var h = 0; h < Heroes.all.length; h++) {
      final hd = Heroes.all[h];
      if (hd.basic.id == id ||
          hd.spell1.id == id ||
          hd.spell2.id == id ||
          hd.spell3.id == id ||
          hd.ultimate.id == id) {
        t[s] = h < _heroGlow.length ? _heroGlow[h] : hd.glowColor & 0xFFFFFF;
        break;
      }
    }
  }
  return t;
}

const double _pi = math.pi;

// palette (rgb)
const int _fireHot = 0xFFE6A8, _fireMid = 0xFF8A2A, _fireDeep = 0xB0300C;
const int _iceHot = 0xF2FCFF, _iceMid = 0x8FDFFF, _iceDeep = 0x3A86C8;
const int _sap = 0xE0B060, _moss = 0x7C9A52;
const int _violet = 0xA868F0, _magenta = 0xD04C9A;
const int _teal = 0x3FE0E8, _tealPale = 0xCFFFFA;
const int _star = 0xEAF2FF, _starTeal = 0x4FD8D0;
const int _rose = 0xE05A9A, _roseLight = 0xF08CC0, _silver = 0xE2DEEA;
const int _smokeDark = 0x15110F, _ashGrey = 0x3A3540, _voidViolet = 0x1C1426;

class VfxArt {
  static final Paint _p = Paint()..filterQuality = FilterQuality.low;
  static final Paint _f = Paint();
  static final Paint _s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Paint _a = Paint()
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Map<String, Sprite> _spr = {};
  static final Paint _pa = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  static final Paint _refrC = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0x6670D8FF), BlendMode.srcIn);
  static final Paint _refrP = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0x77FF5AA0), BlendMode.srcIn);
  static final Paint _inkS = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Path _tp = Path();

  static Sprite _sprite(String k, Sprite Function() make) => _spr[k] ??= make();

  static double _hash(double v) {
    final s = math.sin(v * 12.9898) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// Short additive line in colour [rgb] with alpha [a] (0..1).
  static void _line(Canvas c, double x1, double y1, double x2, double y2, int rgb, double a, double w) {
    if (a <= 0.004) return;
    _a
      ..strokeWidth = w
      ..color = Color((((a.clamp(0.0, 1.0)) * 255).round() << 24) | (rgb & 0xFFFFFF));
    c.drawLine(Offset(x1, y1), Offset(x2, y2), _a);
  }

  /// Stateless sparks trailing behind a moving projectile.
  static void _trailSparks(Canvas c, double x, double y, double ca, double sa, double time, int n, double len,
      double spread, int rgb, double seed) {
    for (var k = 0; k < n; k++) {
      final ph0 = time * 5 + k / n + seed;
      final ph = ph0 - ph0.floorToDouble();
      final cyc = ph0.floorToDouble();
      final lat = (_hash(cyc * 7.1 + k * 3.3) * 2 - 1) * spread * (0.4 + ph);
      final d = 8 + ph * len;
      final px = x - ca * d - sa * lat, py = y - sa * d + ca * lat;
      final l = 1.5 + 3 * (1 - ph);
      _line(c, px, py, px - ca * l, py - sa * l, rgb, (1 - ph) * (0.5 + 0.5 * _hash(cyc + k * 1.7)), 1.0);
    }
  }

  // ---------------------------------------------------------------- projectiles
  static void drawProjectile(Canvas c, int spellIndex, double x, double y, double angle, double time) {
    final id = _sid(spellIndex);
    if (HeroVfx.projectile(c, id, x, y, angle, time)) return;
    final ca = math.cos(angle), sa = math.sin(angle);
    final fl = math.sin(time * 31 + x * 0.1) * 0.07 + math.sin(time * 17.3) * 0.05;
    switch (id) {
      case 'fireball':
        // dark smoke wisps left behind
        for (var i = 1; i <= 3; i++) {
          final d = 20.0 + i * 13;
          final w = math.sin(time * 9 + i * 1.7) * 3;
          Fx.soft(c, x - ca * d - sa * w, y - sa * d + ca * w, 7.0 + i * 3, _smokeDark, 0.30 - i * 0.07);
        }
        Fx.glow(c, x, y, 34 * (1 + fl), 0xE0501A, 0.55);
        // flickering flame tongues licking backwards
        final fs = _sprite('flame', _bakeFlame);
        for (var i = 0; i < 3; i++) {
          final ph = time * 13 + i * 2.1 + x * 0.05;
          final d = 18.0 + i * 9 + math.sin(ph) * 2;
          final lat = (i - 1) * 5.0 + math.sin(ph * 0.7) * 2;
          final k = (0.32 - i * 0.06) * (0.85 + 0.15 * math.sin(ph * 1.7));
          c.save();
          c.translate(x - ca * d - sa * lat, y - sa * d + ca * lat);
          c.rotate(angle - _pi / 2 + math.sin(ph) * 0.2);
          c.scale(k, k * 1.25);
          fs.draw(c, _pa);
          c.restore();
        }
        _rot(c, x, y, angle, _sprite('fire', _bakeFire));
        _trailSparks(c, x, y, ca, sa, time, 5, 46, 9, 0xFFB050, x * 0.013);
        Fx.glow(c, x + ca * 4, y + sa * 4, 9, _fireHot, 0.95);
        Fx.glow(c, x + ca * 4, y + sa * 4, 4, 0xFFFFFF, 0.9);
      case 'ice_shard':
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        Fx.glowOval(c, -22, 0, 30, 6, _iceMid, 0.35);
        c.restore();
        for (var i = 1; i <= 3; i++) {
          final d = 16.0 + i * 12;
          Fx.soft(c, x - ca * d, y - sa * d, 5.0 + i * 3, 0xBFE8FF, 0.22 - i * 0.05);
        }
        _trailSparks(c, x, y, ca, sa, time, 3, 30, 5, _iceHot, y * 0.017);
        _rot(c, x, y, angle, _sprite('shard', _bakeShard));
        Fx.flare(c, x + ca * 12, y + sa * 12, 9, _iceHot, 0.7, time * 3);
      case 'frost_tomb':
        Fx.glow(c, x, y, 40 * (1 + fl), _iceDeep, 0.45);
        Fx.glow(c, x, y, 22, _iceMid, 0.5);
        _a
          ..strokeWidth = 1.2
          ..color = const Color(0x99E6FBFF);
        for (var k = 0; k < 3; k++) {
          final a0 = time * 7 + k * 2.09;
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: 27), a0, 0.9, false, _a);
        }
        _rot(c, x, y, angle + time * 2.2, _sprite('tomb', _bakeTomb));
        _trailSparks(c, x, y, ca, sa, time, 4, 40, 14, _iceHot, 0.3);
        Fx.flare(c, x, y, 14, 0xFFFFFF, 0.8, time * 1.5);
      case 'thorn':
        _line(c, x - ca * 44, y - sa * 44, x - ca * 8, y - sa * 8, _sap, 0.22, 4);
        _line(c, x - ca * 34, y - sa * 34, x - ca * 8, y - sa * 8, 0xFFE6B0, 0.45, 1.0);
        _trailSparks(c, x, y, ca, sa, time, 3, 26, 5, _sap, x * 0.02);
        // drifting spores
        for (var k = 0; k < 4; k++) {
          final ph0 = time * 2.2 + k * 0.25 + x * 0.004;
          final ph = ph0 - ph0.floorToDouble();
          final d = 14 + ph * 38;
          final lat = math.sin(ph0 * 5 + k) * (3 + ph * 6);
          Fx.glow(c, x - ca * d - sa * lat, y - sa * d + ca * lat, 2.6 * (1 - ph) + 1, k.isEven ? 0xC8E870 : _sap, (1 - ph) * 0.8);
        }
        Fx.glow(c, x, y, 18, _sap, 0.4);
        _rot(c, x, y, angle, _sprite('thorn', _bakeThorn));
      case 'roots':
        Fx.shadow(c, x - ca * 20, y - sa * 20 + 4, 44, 18, 0.5);
        _rot(c, x, y, angle, _sprite('roots', _bakeRoots));
        Fx.glow(c, x + ca * 18, y + sa * 18, 18, _sap, 0.35);
        _trailSparks(c, x, y, ca, sa, time, 4, 50, 16, _sap, 1.7);
      case 'mark':
        Fx.glow(c, x, y, 30 * (1 + fl), _violet, 0.45);
        _a.strokeWidth = 1.4;
        for (var k = 0; k < 4; k++) {
          final a0 = time * 5 + k * math.pi / 2;
          _a.color = Color(withA(0xFF000000 | (k.isEven ? _magenta : _violet), 0.6));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: 13 + (k % 2) * 4), a0, 1.1, false, _a);
        }
        for (var i = 1; i <= 3; i++) {
          final d = i * 11.0;
          Fx.soft(c, x - ca * d, y - sa * d, 8.0 - i, _voidViolet, 0.5 - i * 0.12);
        }
        c.save();
        c.translate(x, y);
        c.rotate(time * 4);
        _sprite('mark', _bakeMarkOrb).draw(c, _p);
        c.restore();
        Fx.glow(c, x, y, 6, 0xFFD0EA, 0.7);
      case 'astral_arrow':
      case 'volley':
        final s = id == 'volley' ? 0.85 : 1.0;
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        c.scale(0.75 * s, s);
        _sprite('comet', _bakeComet).draw(c, _pa);
        c.restore();
        _trailSparks(c, x, y, ca, sa, time, 3, 40 * s, 4, _starTeal, y * 0.01);
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        c.scale(s);
        _sprite('arrow', _bakeArrow).draw(c, _p);
        c.restore();
        Fx.flare(c, x + ca * 10 * s, y + sa * 10 * s, 11 * s, _star, 0.85, angle);
      case 'zenith_arrow':
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        c.scale(2.2, 2.6);
        _sprite('comet', _bakeComet).draw(c, _pa);
        c.restore();
        _trailSparks(c, x, y, ca, sa, time, 6, 110, 22, _star, 0.7);
        Fx.glow(c, x, y, 54 * (1 + fl), _starTeal, 0.45);
        _rot(c, x, y, angle, _sprite('zenith', _bakeZenith));
        Fx.flare(c, x + ca * 24, y + sa * 24, 34, 0xFFFFFF, 0.9, angle);
      case 'glass_dagger':
        // long thin glint trail (fast projectile)
        _line(c, x - ca * 96, y - sa * 96, x - ca * 6, y - sa * 6, _rose, 0.22, 4);
        _line(c, x - ca * 70, y - sa * 70, x - ca * 6, y - sa * 6, 0xFFE8F2, 0.6, 1.0);
        for (var k = 0; k < 2; k++) {
          final ph0 = time * 7 + k * 0.5;
          final ph = ph0 - ph0.floorToDouble();
          final d = 12 + ph * 70;
          Fx.flare(c, x - ca * d, y - sa * d, 5 * (1 - ph) + 1, _roseLight, (1 - ph) * 0.7, angle + 0.6);
        }
        final gd = _sprite('gdagger', _bakeGlassDagger);
        for (var k = 0; k < 2; k++) {
          final o = (k == 0 ? 1.0 : -1.0) * (1.6 + math.sin(time * 9) * 0.5);
          c.save();
          c.translate(x - sa * o - ca * 3, y + ca * o - sa * 3);
          c.rotate(angle);
          gd.draw(c, k == 0 ? _refrC : _refrP);
          c.restore();
        }
        _rot(c, x, y, angle, gd);
        Fx.flare(c, x + ca * 14, y + sa * 14, 8, 0xFFFFFF, 0.75, angle + time * 4);
      case 'ember_orb':
        // smouldering cinder orb: smoke + cinders behind, hot cracks, ember sparks
        for (var i = 1; i <= 4; i++) {
          final d = 22.0 + i * 16;
          final w = math.sin(time * 7 + i * 1.9 + x * 0.02) * 5;
          Fx.soft(c, x - ca * d - sa * w, y - sa * d + ca * w, 12.0 + i * 4, _smokeDark, 0.42 - i * 0.08);
        }
        for (var i = 1; i <= 3; i++) {
          Fx.glow(c, x - ca * i * 14, y - sa * i * 14, 22.0 - i * 4, 0xC0300C, 0.35 - i * 0.08);
        }
        Fx.glow(c, x, y, 58 * (1 + fl), 0xC03A10, 0.5);
        Fx.glow(c, x, y, 34, _fireMid, 0.45);
        _rot(c, x, y, time * 1.7, _sprite('emberorb', _bakeEmberOrb));
        Fx.glow(c, x, y, 14 * (1 + fl * 2), _fireHot, 0.55);
        _trailSparks(c, x, y, ca, sa, time, 8, 70, 22, 0xFFB050, x * 0.011);
        _trailSparks(c, x, y, ca, sa, time * 0.7, 4, 50, 30, 0xFF6A1A, 2.3);
      case 'frost_lance':
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        Fx.glowOval(c, -46, 0, 56, 8, _iceMid, 0.32);
        Fx.glowOval(c, -20, 0, 34, 4, _iceHot, 0.25);
        c.restore();
        for (var i = 1; i <= 3; i++) {
          final d = 54.0 + i * 16;
          Fx.soft(c, x - ca * d, y - sa * d, 7.0 + i * 3, 0x9FD0EA, 0.14 - i * 0.03);
        }
        _trailSparks(c, x, y, ca, sa, time, 5, 80, 8, _iceHot, y * 0.013);
        _rot(c, x, y, angle, _sprite('flance', _bakeFrostLance));
        Fx.flare(c, x + ca * 30, y + sa * 30, 14, 0xFFFFFF, 0.85, angle + time * 2);
      case 'void_kunai':
        // two ink tendrils writhing behind, violet rim
        for (var k = 0; k < 2; k++) {
          final sg = k == 0 ? 1.0 : -1.0;
          _tp
            ..reset()
            ..moveTo(x - ca * 8, y - sa * 8);
          for (var j = 1; j <= 6; j++) {
            final d = 8.0 + j * 15;
            final lat = sg * math.sin(time * 14 + j * 0.9 + k) * (1.5 + j * 1.3);
            _tp.lineTo(x - ca * d - sa * lat, y - sa * d + ca * lat);
          }
          _inkS
            ..strokeWidth = 3.2 - k * 0.8
            ..color = const Color(0xC0080510);
          c.drawPath(_tp, _inkS);
          _a
            ..strokeWidth = 0.9
            ..color = const Color(0x99A868F0);
          c.drawPath(_tp, _a);
        }
        _trailSparks(c, x, y, ca, sa, time, 3, 60, 4, _magenta, x * 0.017);
        Fx.glow(c, x, y, 16, _violet, 0.5);
        _rot(c, x, y, angle, _sprite('kunai', _bakeKunai));
        Fx.flare(c, x + ca * 12, y + sa * 12, 7, 0xF0D8FF, 0.7, angle + 0.8);
      case 'binding_arrow':
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        c.scale(0.9, 1.1);
        _sprite('comet', _bakeComet).draw(c, _pa);
        c.restore();
        // trailing chain glints
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        for (var k = 0; k < 5; k++) {
          final lx = -26.0 - k * 9;
          final al = (0.7 - k * 0.13) * (0.75 + 0.25 * math.sin(time * 20 + k));
          _a
            ..strokeWidth = 1.1
            ..color = Color(withA(0xFFCFF4F0, al));
          c.drawOval(Rect.fromCenter(center: Offset(lx, 0), width: 9, height: k.isEven ? 5 : 1.8), _a);
        }
        c.restore();
        _trailSparks(c, x, y, ca, sa, time, 3, 46, 5, _starTeal, y * 0.01);
        c.save();
        c.translate(x, y);
        c.rotate(angle);
        c.scale(1.15);
        _sprite('arrow', _bakeArrow).draw(c, _p);
        c.restore();
        Fx.flare(c, x + ca * 12, y + sa * 12, 12, _star, 0.85, angle);
      default:
        final g = _spellGlow(spellIndex);
        Fx.glow(c, x, y, 22, g, 0.6);
        Fx.glow(c, x, y, 7, 0xFFFFFF, 0.85);
        _trailSparks(c, x, y, ca, sa, time, 3, 26, 5, g, 0);
    }
  }

  static void _rot(Canvas c, double x, double y, double a, Sprite s) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    s.draw(c, _p);
    c.restore();
  }

  // ------------------------------------------------- projectile sprites (baked)
  static void _projLight() {
    Cel.lx = 0.3;
    Cel.ly = -0.95;
  }

  static Sprite _bakeFire() => Sprite.bake(const Rect.fromLTRB(-60, -18, 20, 18), (c) {
        _projLight();
        // layered fireball: inked outer flame with three tongues, orange and
        // yellow layers, white-hot molten core
        final outer = Path()
          ..moveTo(15, 0)
          ..cubicTo(15, 10, 5, 13, -5, 10.5)
          ..cubicTo(-16, 9, -24, 12, -40, 8)
          ..cubicTo(-30, 5, -36, 3, -55, 0)
          ..cubicTo(-38, -2, -32, -5, -44, -9)
          ..cubicTo(-28, -11, -16, -9, -5, -10.5)
          ..cubicTo(5, -13, 15, -10, 15, 0)
          ..close();
        Cel.ink(c, outer, 1.4);
        Cel.fill(c, outer, 0xFFB0300C);
        final mid = Path()
          ..moveTo(13, 0)
          ..cubicTo(13, 7.5, 4, 9.5, -4, 7)
          ..cubicTo(-13, 5, -20, 6, -32, 2.5)
          ..cubicTo(-22, 0, -26, -2, -36, -4.5)
          ..cubicTo(-20, -6, -12, -5, -4, -7)
          ..cubicTo(4, -9.5, 13, -7.5, 13, 0)
          ..close();
        Cel.fill(c, mid, 0xFFFF7A1A);
        final inner = Path()
          ..moveTo(11.5, 0)
          ..cubicTo(11.5, 5, 4, 6.5, -2, 4.5)
          ..cubicTo(-10, 2.5, -16, 2, -22, 0)
          ..cubicTo(-16, -2, -10, -2.5, -2, -4.5)
          ..cubicTo(4, -6.5, 11.5, -5, 11.5, 0)
          ..close();
        Cel.fill(c, inner, 0xFFFFC040);
        Cel.fill(c, Bk.oval(5.5, 0, 6, 4.2), 0xFFFFF0C0);
        Cel.fill(c, Bk.oval(6.5, -0.6, 3.2, 2.2), 0xFFFFFFFF);
        // dark heat licks inside the outer layer
        Cel.stroke(c, Bk.curve([-8, 8, -20, 9.5, -34, 6.5]), 0xFF7A1A08, 1.0);
        Cel.stroke(c, Bk.curve([-8, -8, -22, -9, -38, -7]), 0xFF7A1A08, 1.0);
      });

  static Sprite _bakeShard() => Sprite.bake(const Rect.fromLTRB(-32, -11, 30, 11), (c) {
        _projLight();
        LK.crystal(c, -16, -2.5, _pi + 0.35, 12, 4.6, ow: 1.0);
        LK.crystal(c, -16, 2.5, _pi - 0.35, 12, 4.6, ow: 1.0);
        LK.crystal(c, -27, 0, 0, 54, 12, ow: 1.4);
        Cel.spec(c, 12, -2.2, 4, 0.8, 0, 0xEEFFFFFF);
      });

  static Sprite _bakeTomb() => Sprite.bake(const Rect.fromLTRB(-28, -28, 28, 28), (c) {
        _projLight();
        for (var k = 0; k < 7; k++) {
          final a = k / 7 * math.pi * 2 + (k.isEven ? 0 : 0.2);
          LK.crystal(c, math.cos(a) * 4, math.sin(a) * 4, a, k.isEven ? 22 : 16, k.isEven ? 8 : 6, ow: 1.1);
        }
        final core = Bk.circle(0, 0, 7.5);
        Cel.ink(c, core, 1.2);
        Bk.lin(c, core, const Offset(4, -5), const Offset(-4, 5), const [0xFFFFFFFF, 0xFF9FE6FF, 0xFF2A78B8]);
        Cel.spec(c, 2, -2.6, 2.2, 1.2, -0.5);
      });

  static Sprite _bakeThorn() => Sprite.bake(const Rect.fromLTRB(-32, -11, 24, 11), (c) {
        _projLight();
        // barbed bramble spike with a leaf and amber sap
        final barbs = <Path>[];
        for (final b in const [
          [-4.0, -1.0],
          [-12.0, 1.0],
          [3.0, 1.0],
          [-19.0, -1.0]
        ]) {
          barbs.add(Bk.poly([b[0] + 2.4, b[1] * 2.2, b[0] - 5, b[1] * 8.5, b[0] - 1.6, b[1] * 2]));
        }
        for (final b in barbs) {
          Cel.ink(c, b, 0.9);
        }
        final p = Path()
          ..moveTo(21, 0)
          ..quadraticBezierTo(4, -4.6, -27, -3.4)
          ..lineTo(-23, 0)
          ..lineTo(-27, 3.4)
          ..quadraticBezierTo(4, 4.6, 21, 0)
          ..close();
        Cel.part(c, p, 0xFF7A5A3A, ow: 1.2, d: 1.6, h: 1.0, hiC: 0xFFD8B080);
        for (final b in barbs) {
          Cel.fill(c, b, 0xFF5A4028);
        }
        Cel.part(c, Bk.leaf(-20, -1, _pi + 0.5, 10, 5), 0xFF6E9E44, ow: 0.9, d: 1, h: 0.6);
        Cel.emit(c, Bk.oval(-8, 0.5, 1.8, 1.4), 0xFFC060, 1.4);
        Cel.emit(c, Bk.circle(9, -0.4, 1.1), 0xFFC060, 1.0);
      });

  static Sprite _bakeRoots() => Sprite.bake(const Rect.fromLTRB(-80, -28, 30, 28), (c) {
        final rng = ArtRng(9);
        for (var k = 0; k < 5; k++) {
          final y0 = (k - 2) * 7.0;
          final open = Path()
            ..moveTo(-76, y0 * 1.6)
            ..cubicTo(-46, y0 + rng.signed() * 12, -18, y0 * 0.6 + rng.signed() * 10, 22, y0 * 0.22);
          Bk.line(c, open, 0xCC0C0806, 6.5);
          Bk.line(c, open, k.isEven ? 0xFF4A3A2A : 0xFF3A3424, 4.2);
          Bk.line(c, open, 0x66A08A68, 1.1);
          // thorns
          for (var t = 0; t < 3; t++) {
            final tx = -54 + t * 22.0 + k * 3, ty = y0 * (0.9 - t * 0.2);
            final s = (k + t).isEven ? -1.0 : 1.0;
            Bk.solid(c, Bk.poly([tx, ty, tx - 3, ty + s * 6, tx + 2.5, ty + s * 1.2]), 0xFF2A2018);
          }
        }
        // tips
        for (final s in [-1.0, 1.0]) {
          final sp = Bk.poly([18, s * 2, 28, s * 8, 14, s * 7]);
          Bk.solid(c, sp, 0xFF5A4634);
        }
        // sap glints
        for (var g = 0; g < 4; g++) {
          final gx = -50 + g * 18.0, gy = rng.signed() * 9;
          Bk.bakeGlow(c, gx, gy, 6, _sap, 0.55);
          Bk.solid(c, Bk.circle(gx, gy, 1.1), 0xFFFFE0A0);
        }
      });

  static Sprite _bakeMarkOrb() => Sprite.bake(const Rect.fromLTRB(-18, -18, 18, 18), (c) {
        _projLight();
        // void eye: ink-black orb, violet rim, magenta slit, sigil triangle
        final o = Bk.circle(0, 0, 9);
        Cel.ink(c, o, 1.4);
        Cel.fill(c, o, 0xFF0C0812);
        Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 7.6), -2.4, 2.2), 0xFFA868F0, 1.6);
        final eye = Path()
          ..moveTo(-6, 0)
          ..quadraticBezierTo(0, -4.4, 6, 0)
          ..quadraticBezierTo(0, 4.4, -6, 0)
          ..close();
        Cel.emit(c, eye, 0xD04C9A, 1.6);
        Cel.fill(c, Bk.oval(0, 0, 1.2, 3.2), 0xFF0C0812);
        final tri = Bk.poly([0, -14, 12.1, 7, -12.1, 7]);
        Cel.ink(c, tri, 0.9);
        Cel.stroke(c, tri, 0xFFFF9AD0, 1.0);
      });

  static Sprite _bakeArrow() => Sprite.bake(const Rect.fromLTRB(-36, -8, 20, 8), (c) {
        _projLight();
        // starlight arrow: pale shaft, teal fletching, four-point star head
        Cel.stroke(c, Bk.poly([-31, 0, 6, 0], close: false), kInk, 3.6);
        Cel.stroke(c, Bk.poly([-31, 0, 6, 0], close: false), 0xFFD8C8A0, 1.6);
        for (final s in [-1.0, 1.0]) {
          final f = Bk.poly([-31, 0, -22, s * 0.6, -18, s * 5.2, -28, s * 5.0]);
          Cel.part(c, f, 0xFF4FD8D0, ow: 0.8, d: 0.8, h: 0.5, hiC: 0xFFD8FFFA);
        }
        Bk.bakeGlow(c, 10, 0, 10, _starTeal, 0.5);
        final head = Bk.star(10, 0, 7.5, 2.4, 0, 4);
        Cel.ink(c, head, 1.0);
        Cel.fill(c, head, 0xFFFFF4D8);
        Cel.fill(c, Bk.circle(10, 0, 1.6), 0xFFFFFFFF);
      });

  static Sprite _bakeZenith() => Sprite.bake(const Rect.fromLTRB(-92, -26, 52, 26), (c) {
        _projLight();
        Bk.bakeGlow(c, 18, 0, 36, _starTeal, 0.35);
        Cel.stroke(c, Bk.poly([-86, 0, 12, 0], close: false), kInk, 6.5);
        Cel.stroke(c, Bk.poly([-86, 0, 12, 0], close: false), 0xFFE8DCC0, 3.4);
        Cel.stroke(c, Bk.poly([-86, -1, 12, -1], close: false), 0xFFFFFFFF, 1.0);
        for (final s in [-1.0, 1.0]) {
          final f = Bk.poly([-88, 0, -72, s * 1.4, -60, s * 14, -82, s * 13]);
          Cel.part(c, f, 0xFF4FD8D0, ow: 1.2, d: 1.6, h: 1.0, hiC: 0xFFE6FFFA);
        }
        final head = Bk.star(22, 0, 26, 7, 0, 4);
        Cel.ink(c, head, 1.6);
        Cel.fill(c, head, 0xFFFFF0C8);
        Cel.fill(c, Bk.star(22, 0, 17, 4, 0, 4), 0xFFFFFFFF);
        Cel.fill(c, Bk.circle(22, 0, 4), 0xFFFFFFFF);
      });

  static Sprite _bakeEmberOrb() => Sprite.bake(const Rect.fromLTRB(-28, -28, 28, 28), (c) {
        _projLight();
        final orb = Bk.circle(0, 0, 20);
        Cel.ink(c, orb, 1.6);
        // molten interior
        Bk.f
          ..color = const Color(0xFFFFFFFF)
          ..shader = rg(const Offset(-3, -3), 22, const [Color(0xFFFFE0A0), Color(0xFFFF8A2A), Color(0xFFB0300C), Color(0xFF4A1206)],
              const [0, 0.3, 0.7, 1]);
        c.drawPath(orb, Bk.f);
        Bk.f.shader = null;
        // cinder crust plates (inked), glowing cracks between them
        final rng = ArtRng(13);
        c.save();
        c.clipPath(orb);
        for (var k = 0; k < 9; k++) {
          final a = k / 9 * math.pi * 2 + rng.signed() * 0.2;
          final d = k < 3 ? rng.range(2, 8) : rng.range(11, 17);
          final cx = math.cos(a) * d, cy = math.sin(a) * d;
          final plate = Bk.blob(cx, cy, rng.range(6.5, 9), rng, n: 7, wobble: 0.25);
          Cel.stroke(c, plate, 0xFF1A0804, 1.6);
          Cel.part(c, plate, 0xFF3A2418, ow: 0, d: 1.6, h: 1.0, shC: 0xFF180C08, hiC: 0xFF6A4A34);
        }
        c.restore();
        Cel.stroke(c, Path()..addArc(Rect.fromCircle(center: Offset.zero, radius: 18.6), -2.4, 1.6), 0xAAFFC080, 1.4);
      });

  static Sprite _bakeFrostLance() => Sprite.bake(const Rect.fromLTRB(-72, -11, 40, 11), (c) {
        _projLight();
        // crystalline spear: a long spine of shards, hoarfrost barbs
        for (final b in const [
          [-46.0, -1.0, 9.0],
          [-30.0, 1.0, 10.0],
          [-14.0, -1.0, 9.0],
          [-2.0, 1.0, 7.0]
        ]) {
          LK.crystal(c, b[0], b[1] * 1.5, _pi + b[1] * 0.55, b[2], 3.6, ow: 0.8, glow: false);
        }
        LK.crystal(c, -68, 0, 0, 104, 8.4, ow: 1.3);
        LK.crystal(c, 14, 0, 0, 24, 9.5, ow: 1.2);
        Cel.spec(c, 24, -2, 5, 0.9, 0, 0xEEFFFFFF);
      });

  static Sprite _bakeKunai() => Sprite.bake(const Rect.fromLTRB(-20, -7, 18, 7), (c) {
        _projLight();
        // ring pommel, wrapped grip, ink-black blade with a violet edge
        final ring = Bk.circle(-15, 0, 2.6);
        Cel.stroke(c, ring, kInk, 2.6);
        Cel.stroke(c, ring, 0xFF6A5A80, 1.1);
        Cel.stroke(c, Bk.poly([-12, 0, -3, 0], close: false), kInk, 4);
        Cel.stroke(c, Bk.poly([-12, 0, -3, 0], close: false), 0xFF2A2036, 2.4);
        for (var k = 0; k < 3; k++) {
          Cel.seg(c, -11 + k * 2.8, -1.2, -10 + k * 2.8, 1.2, 0xFF7A52B8, 0.6);
        }
        final blade = Bk.poly([16, 0, 3, -4.4, -3, 0, 3, 4.4]);
        Cel.ink(c, blade, 1.1);
        Cel.fill(c, blade, 0xFF16121E);
        Cel.fill(c, Bk.poly([16, 0, 3, -4.4, -3, 0]), 0xFF2E2640);
        Cel.emitLine(c, Bk.poly([-1, -1.2, 3, -3.8, 15, 0], close: false), 0xC77DFF, 0.7);
        Cel.seg(c, -2, 0, 14, 0, 0xFF6A5A80, 0.5);
      });

  static Sprite _bakeGlassDagger() => Sprite.bake(const Rect.fromLTRB(-25, -7, 24, 7), (c) {
        _projLight();
        // ash grip, rose pommel gem, faceted glass blade
        Cel.stroke(c, Bk.poly([-20, 0, -11, 0], close: false), kInk, 4.2);
        Cel.stroke(c, Bk.poly([-20, 0, -11, 0], close: false), 0xFF2A2630, 2.6);
        for (var k = 0; k < 3; k++) {
          Cel.seg(c, -19 + k * 2.6, -1.2, -18 + k * 2.6, 1.2, 0xFFE05A9A, 0.5);
        }
        Cel.part(c, Path()..addRRect(RRect.fromLTRBR(-11.5, -4, -9.5, 4, const Radius.circular(0.8))), 0xFFD8D4E0,
            ow: 0.7, d: 0.6, h: 0.3);
        Cel.part(c, Bk.circle(-21.5, 0, 1.8), 0xFFF08CC0, ow: 0.6, d: 0.6, h: 0.4, hiC: 0xFFFFE0F0);
        LK.crystal(c, -9.5, 0, 0, 31, 6.2, lit: 0xFFFFEAF4, dark: 0xFFD0609A, core: 0xFF8CC0, ow: 1.1);
      });

  /// Bakes the v3 projectile / splash / lingering sprites up front
  /// (optional; otherwise baked on first use).
  static void warmUp() {
    _sprite('fire', _bakeFire);
    _sprite('flame', _bakeFlame);
    _sprite('shard', _bakeShard);
    _sprite('tomb', _bakeTomb);
    _sprite('thorn', _bakeThorn);
    _sprite('roots', _bakeRoots);
    _sprite('mark', _bakeMarkOrb);
    _sprite('arrow', _bakeArrow);
    _sprite('zenith', _bakeZenith);
    _sprite('emberorb', _bakeEmberOrb);
    _sprite('flance', _bakeFrostLance);
    _sprite('kunai', _bakeKunai);
    _sprite('gdagger', _bakeGlassDagger);
    _sprite('comet', _bakeComet);
    for (var e = 0; e < 7; e++) {
      splashSprite(e);
      lingerSprite(e);
    }
  }

  // ------------------------------------------------- impact splash sprites
  static Sprite splashSprite(int elem) => _sprite('splash$elem', () => Sprite.bake(const Rect.fromLTRB(-46, -46, 46, 46), (c) {
        _projLight();
        switch (elem) {
          case 0: // fire: ring of flame tongues around a white-hot core
            for (var layer = 0; layer < 3; layer++) {
              final col = const [0xFFB0300C, 0xFFFF7A1A, 0xFFFFC040][layer];
              final rr = const [40.0, 31.0, 22.0][layer];
              final pth = Path();
              const n = 9;
              for (var j = 0; j < n; j++) {
                final a0 = j / n * math.pi * 2 + layer * 0.25;
                final a1 = a0 + math.pi / n;
                final tipR = rr * (0.85 + 0.15 * ((j * 7) % 3) / 2);
                final p0 = Offset(math.cos(a0) * rr * 0.45, math.sin(a0) * rr * 0.45);
                final tip = Offset(math.cos(a0 + 0.2) * tipR, math.sin(a0 + 0.2) * tipR);
                final p1 = Offset(math.cos(a1) * rr * 0.45, math.sin(a1) * rr * 0.45);
                if (j == 0) pth.moveTo(p0.dx, p0.dy);
                pth.quadraticBezierTo(math.cos(a0 - 0.1) * rr * 0.8, math.sin(a0 - 0.1) * rr * 0.8, tip.dx, tip.dy);
                pth.quadraticBezierTo(math.cos(a1 - 0.3) * rr * 0.7, math.sin(a1 - 0.3) * rr * 0.7, p1.dx, p1.dy);
              }
              pth.close();
              if (layer == 0) Cel.ink(c, pth, 1.6);
              Cel.fill(c, pth, col);
            }
            Cel.fill(c, Bk.circle(0, 0, 9), 0xFFFFF0C0);
            Cel.fill(c, Bk.circle(0, 0, 5), 0xFFFFFFFF);
          case 1: // frost: radial ice shatter
            for (var j = 0; j < 8; j++) {
              final a = j / 8 * math.pi * 2;
              LK.crystal(c, math.cos(a) * 6, math.sin(a) * 6, a, j.isEven ? 36 : 24, j.isEven ? 10 : 7, ow: 1.2);
            }
            Cel.part(c, Bk.circle(0, 0, 8), 0xFFE6F8FF, ow: 1.2, d: 1.6, h: 0.8);
          case 2: // nature: thorn burst with leaves
            for (var j = 0; j < 7; j++) {
              final a = j / 7 * math.pi * 2;
              final th = LK.rpoly(0, 0, a, [6, -3.2, 40, 0, 6, 3.2]);
              Cel.part(c, th, 0xFF7A5A3A, ow: 1.2, d: 1.2, h: 0.8, hiC: 0xFFD8B080);
              Cel.part(c, Bk.leaf(math.cos(a + 0.45) * 14, math.sin(a + 0.45) * 14, a + 0.45, 14, 6), j.isEven ? 0xFF8CBF4A : 0xFF5E8A3A,
                  ow: 1.0, d: 1.0, h: 0.6);
            }
            Cel.part(c, Bk.circle(0, 0, 7), 0xFFE0A040, ow: 1.0, d: 1, h: 0.6, hiC: 0xFFFFE6A0);
          case 3: // void: ink splat, violet rim, drips
            final rng = ArtRng(17);
            final blob = Bk.blob(0, 0, 30, rng, n: 12, wobble: 0.38);
            Cel.fill(c, blob.shift(const Offset(-2, -2)), 0xFFA868F0);
            Cel.fill(c, blob, 0xFF07040C);
            for (var j = 0; j < 7; j++) {
              final a = rng.next() * math.pi * 2, d = rng.range(32, 42);
              final dr = Bk.circle(math.cos(a) * d, math.sin(a) * d, rng.range(2.5, 5));
              Cel.fill(c, dr.shift(const Offset(-1, -1)), 0xFFA868F0);
              Cel.fill(c, dr, 0xFF07040C);
            }
            Cel.emit(c, Bk.oval(0, 0, 6, 2.2), 0xD04C9A, 2);
          case 4: // runes: stone shards + teal rune lines
            final rng = ArtRng(19);
            for (var j = 0; j < 7; j++) {
              final a = j / 7 * math.pi * 2 + rng.signed() * 0.2;
              final d = rng.range(18, 30);
              final st = LK.rpoly(math.cos(a) * d, math.sin(a) * d, a, [-6, -5, 6, -6, 8, 4, -5, 6]);
              Cel.part(c, st, 0xFF7A7468, ow: 1.2, d: 1.6, h: 1.0, hiC: 0xFFC8C0B0);
            }
            for (var j = 0; j < 6; j++) {
              final a = j / 6 * math.pi * 2 + 0.26;
              Cel.emitLine(c, Bk.poly([math.cos(a) * 6, math.sin(a) * 6, math.cos(a) * 40, math.sin(a) * 40], close: false), 0x3FE0E8, 1.4);
            }
            Cel.emit(c, Bk.circle(0, 0, 6), 0xCFFFFA, 2);
          case 5: // stars: eight-point starburst
            final big = Bk.star(0, 0, 42, 9, 0, 4);
            Cel.ink(c, big, 1.4);
            Cel.fill(c, big, 0xFF4FD8D0);
            Cel.fill(c, Bk.star(0, 0, 34, 6, 0, 4), 0xFFEAF6FF);
            final small = Bk.star(0, 0, 26, 6, math.pi / 4, 4);
            Cel.ink(c, small, 1.0);
            Cel.fill(c, small, 0xFFFFE08A);
            Cel.fill(c, Bk.circle(0, 0, 6), 0xFFFFFFFF);
          default: // glass: pink shards radiating
            for (var j = 0; j < 9; j++) {
              final a = j / 9 * math.pi * 2;
              LK.crystal(c, math.cos(a) * 7, math.sin(a) * 7, a, j.isEven ? 34 : 22, j.isEven ? 8 : 6,
                  lit: 0xFFFFEAF4, dark: 0xFFD0609A, core: 0xFF8CC0, ow: 1.1);
            }
            Cel.fill(c, Bk.circle(0, 0, 6), 0xFFFFE6F2);
        }
      }));

  // ------------------------------------------------- lingering ground sprites
  static Sprite lingerSprite(int elem) {
    switch (elem) {
      case 1:
        return _sprite('lin1', () => Sprite.bake(const Rect.fromLTRB(-16, -16, 16, 16), (c) {
              _projLight();
              LK.crystal(c, -2, 2, -2.3, 14, 6, ow: 1.0);
              LK.crystal(c, 1, 1, -1.2, 11, 5, ow: 1.0);
              LK.crystal(c, 0, 3, -0.4, 9, 4.4, ow: 0.9);
              Cel.part(c, Bk.oval(0, 3, 5, 2.4), 0xFFE6F8FF, ow: 0.8, d: 0.8, h: 0.4);
            }));
      case 2:
        return _sprite('lin2', () => Sprite.bake(const Rect.fromLTRB(-16, -16, 16, 16), (c) {
              _projLight();
              final v = LK.taper([0, 8, -3, 2, 1, -4, 6, -7, 9, -4], 3.2, 1.2);
              Cel.part(c, v, 0xFF5A7A34, ow: 1.0, d: 1.0, h: 0.6, hiC: 0xFFA8D070);
              for (final b in const [
                [-2.5, 3.5, 2.6],
                [2.0, -4.6, -0.9],
                [7.0, -6.2, 0.6]
              ]) {
                Cel.part(c, LK.rpoly(b[0], b[1], b[2], [0, -1, 4, 0, 0, 1]), 0xFF3E2A1A, ow: 0.6, d: 0.4, h: 0.2);
              }
              Cel.part(c, Bk.leaf(-2, 1, 2.6, 7, 3.4), 0xFF8CBF4A, ow: 0.8, d: 0.8, h: 0.5);
              for (var k = 0; k < 5; k++) {
                final a = k / 5 * math.pi * 2;
                Cel.fill(c, Bk.circle(-6 + math.cos(a) * 1.6, 6 + math.sin(a) * 1.6, 1.3), 0xFFF4B8D0);
              }
              Cel.fill(c, Bk.circle(-6, 6, 0.9), 0xFFFFE080);
            }));
      case 3:
        return _sprite('lin3', () => Sprite.bake(const Rect.fromLTRB(-30, -30, 30, 30), (c) {
              final rng = ArtRng(31);
              for (var k = 0; k < 6; k++) {
                final a = k / 6 * math.pi * 2 + rng.signed() * 0.3;
                final pth = Path()..moveTo(math.cos(a) * 4, math.sin(a) * 4);
                var px = math.cos(a) * 4, py = math.sin(a) * 4;
                for (var q = 0; q < 3; q++) {
                  final aa = a + rng.signed() * 0.4;
                  px += math.cos(aa) * rng.range(6, 9);
                  py += math.sin(aa) * rng.range(6, 9);
                  pth.lineTo(px, py);
                }
                Cel.stroke(c, pth, 0xFF07040C, 3.2);
                Cel.emitLine(c, pth, 0xA868F0, 0.8);
              }
            }));
      case 4:
        return _sprite('lin4', () => Sprite.bake(const Rect.fromLTRB(-20, -20, 20, 20), (c) {
              final ring = Bk.circle(0, 0, 15);
              Cel.stroke(c, ring, 0xFF1A1612, 3.4);
              Cel.emitLine(c, ring, 0x3FE0E8, 1.0);
              final rune = Path()
                ..moveTo(0, -9)
                ..lineTo(0, 9)
                ..moveTo(0, -4)
                ..lineTo(6, -9)
                ..moveTo(0, -4)
                ..lineTo(-6, -9)
                ..moveTo(0, 3)
                ..lineTo(5, 7);
              Cel.stroke(c, rune, 0xFF1A1612, 3.4);
              Cel.emitLine(c, rune, 0x3FE0E8, 1.2);
              for (var k = 0; k < 8; k++) {
                final a = k / 8 * math.pi * 2;
                Cel.seg(c, math.cos(a) * 16.5, math.sin(a) * 16.5, math.cos(a) * 19, math.sin(a) * 19, 0xFF1A1612, 1.4);
              }
            }));
      case 6:
        return _sprite('lin6', () => Sprite.bake(const Rect.fromLTRB(-18, -18, 18, 18), (c) {
              _projLight();
              final rng = ArtRng(37);
              for (var k = 0; k < 6; k++) {
                final a = rng.next() * math.pi * 2, d = rng.range(2, 12);
                LK.crystal(c, math.cos(a) * d, math.sin(a) * d, rng.next() * 6.28, rng.range(4, 8), rng.range(2, 3.4),
                    lit: 0xFFFFEAF4, dark: 0xFFD0609A, core: 0xFF8CC0, ow: 0.7, glow: false);
              }
            }));
      default:
        return _sprite('flame', _bakeFlame);
    }
  }

  /// Additive comet tail behind a star arrow (points to -x, head at 0).
  static Sprite _bakeComet() => Sprite.bake(const Rect.fromLTRB(-112, -10, 4, 10), (c) {
        final outer = Bk.poly([0, -5.5, -110, 0, 0, 5.5]);
        Bk.lin(c, outer, Offset.zero, const Offset(-110, 0), const [0xAA4FD8D0, 0x554FD8D0, 0x004FD8D0], const [0, 0.4, 1]);
        final mid = Bk.poly([0, -2.6, -80, 0, 0, 2.6]);
        Bk.lin(c, mid, Offset.zero, const Offset(-80, 0), const [0xFFEAF6FF, 0x88CFE6FF, 0x00CFE6FF], const [0, 0.4, 1]);
        final core = Bk.poly([2, -1, -46, 0, 2, 1]);
        Bk.lin(c, core, Offset.zero, const Offset(-46, 0), const [0xFFFFFFFF, 0x00FFFFFF]);
        // star dust specks along the tail
        final rng = ArtRng(41);
        for (var k = 0; k < 9; k++) {
          final px = -10 - rng.next() * 90, py = rng.signed() * (2 + -px * 0.03);
          Bk.solid(c, Bk.circle(px, py, 0.8 + rng.next() * 0.7), withA(0xFFFFF4D8, 0.9 - (-px / 110) * 0.6));
        }
      });

  // ---------------------------------------------------------------- areas
  static void drawArea(Canvas c, int spellIndex, double x, double y, double radius,
      {required double delayLeft, required double remaining, required double time, required bool friendly}) {
    final id = _sid(spellIndex);
    final def = _sdef(spellIndex);
    if (HeroVfx.area(c, id, def, x, y, radius,
        delayLeft: delayLeft, remaining: remaining, time: time, friendly: friendly)) {
      return;
    }
    final ctr = Offset(x, y);
    final team = friendly ? 0x5AA8FF : (TeamColors.enemy.value & 0xFFFFFF);
    switch (id) {
      case 'nova':
      case 'earthquake':
        if (delayLeft <= 0) return;
        final total = (def?.delay ?? 0.6) <= 0 ? 0.6 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        final quake = id == 'earthquake';
        final magic = quake ? _teal : _fireMid;
        _f.color = const Color(0x3804070A);
        c.drawCircle(ctr, radius, _f);
        Fx.glow(c, x, y, radius * (0.35 + 0.65 * prog), magic, 0.12 + prog * 0.3);
        // filling progress ring (magic) + rim (team colour, thin)
        _a
          ..strokeWidth = 1.4
          ..color = Color(withA(0xFF000000 | magic, 0.3 + prog * 0.55));
        c.drawCircle(ctr, radius * prog, _a);
        _a
          ..strokeWidth = 7
          ..color = Color(withA(0xFF000000 | team, 0.10 + prog * 0.08));
        c.drawCircle(ctr, radius - 4, _a);
        _a
          ..strokeWidth = 1.6
          ..color = Color(withA(0xFF000000 | team, 0.85));
        c.drawCircle(ctr, radius, _a);
        // thin rune ticks
        _a
          ..strokeWidth = 1.1
          ..color = Color(withA(0xFF000000 | team, 0.55));
        for (var i = 0; i < 24; i++) {
          final a = i / 24 * math.pi * 2 + time * (quake ? -0.5 : 0.7);
          final l = i.isEven ? 9.0 : 4.0;
          c.drawLine(Offset(x + math.cos(a) * (radius - 4 - l), y + math.sin(a) * (radius - 4 - l)),
              Offset(x + math.cos(a) * (radius - 4), y + math.sin(a) * (radius - 4)), _a);
        }
        if (quake) {
          final s = _sprite('cracks', _bakeCracks);
          _p.color = Color.fromRGBO(255, 255, 255, 0.3 + prog * 0.7);
          c.save();
          c.translate(x, y);
          c.scale(radius / 100 * (0.45 + prog * 0.55));
          s.draw(c, _p);
          c.restore();
          _p.color = const Color(0xFFFFFFFF);
        }
      case 'meteor_rain':
        final fade = (remaining / 0.5).clamp(0.0, 1.0);
        _f.color = Color.fromRGBO(12, 6, 4, 0.34 * fade);
        c.drawCircle(ctr, radius, _f);
        Fx.glow(c, x, y, radius * 1.05, 0xA02A0A, 0.2 * fade);
        _a
          ..strokeWidth = 2
          ..color = Color.fromRGBO(255, 130, 50, 0.7 * fade);
        c.drawCircle(ctr, radius, _a);
        _a
          ..strokeWidth = 1.2
          ..color = Color(withA(0xFF000000 | team, 0.6 * fade));
        c.drawCircle(ctr, radius + 6, _a);
        // flame tongues on the rim
        final n = (radius / 18).round();
        final fs = _sprite('flame', _bakeFlame);
        _p.color = Color.fromRGBO(255, 255, 255, fade);
        for (var i = 0; i < n; i++) {
          final a = i / n * math.pi * 2 + time * 0.12;
          final f1 = 0.55 + 0.45 * math.sin(time * 11 + i * 2.7);
          final fx = x + math.cos(a) * radius, fy = y + math.sin(a) * radius;
          Fx.glow(c, fx, fy - 4, 14 * f1, 0xE0501A, 0.4 * fade);
          c.save();
          c.translate(fx, fy);
          c.scale(0.38 * f1, 0.45 * f1);
          fs.draw(c, _p);
          c.restore();
        }
        _p.color = const Color(0xFFFFFFFF);
        // embers rising inside
        for (var i = 0; i < 12; i++) {
          final k0 = time * 0.8 + i * 0.137;
          final k = k0 - k0.floorToDouble();
          final a = i * 2.39 + k0.floorToDouble() * 1.3;
          final d = radius * (0.12 + (i * 0.29) % 0.8);
          final px = x + math.cos(a) * d + math.sin(time * 3 + i) * 3, py = y + math.sin(a) * d - k * 30;
          _line(c, px, py, px + 0.8, py - 4.5, 0xFFB050, (1 - k) * 0.9 * fade, 1.4);
        }
      case 'flame_dash':
        final fade = (remaining / 0.7).clamp(0.0, 1.0);
        if (fade <= 0) return;
        final r = radius <= 0 ? 36.0 : radius;
        final ph = x * 0.07 + y * 0.05;
        Fx.soft(c, x, y, r * 0.95, 0x0A0604, 0.45 * fade);
        Fx.glow(c, x, y, r * 1.2, friendly ? 0xE07A20 : 0xE0401A, 0.36 * fade);
        final fs = _sprite('flame', _bakeFlame);
        for (var i = 0; i < 3; i++) {
          final a = ph + i * 2.1;
          final f1 = 0.75 + 0.25 * math.sin(time * 14 + i * 1.9 + ph);
          final fx = x + math.cos(a) * r * 0.36, fy = y + math.sin(a) * r * 0.36;
          final sc = (0.5 + 0.22 * ((i + ph.floor()) % 3) / 2) * f1 * (0.5 + 0.5 * fade) * r / 36;
          _p.color = Color.fromRGBO(255, 255, 255, fade);
          c.save();
          c.translate(fx, fy);
          c.rotate(math.sin(time * 3 + i + ph) * 0.15);
          c.scale(sc, sc * (0.9 + 0.2 * math.sin(time * 19 + i * 2.3)));
          fs.draw(c, _p);
          c.restore();
        }
        _p.color = const Color(0xFFFFFFFF);
        for (var i = 0; i < 3; i++) {
          final k0 = time * 1.3 + i * 0.33 + ph;
          final k = k0 - k0.floorToDouble();
          final px = x + math.sin(i * 2.1 + ph) * r * 0.4, py = y - k * 26;
          _line(c, px, py, px + 0.6, py - 4, 0xFFC060, (1 - k) * fade, 1.3);
        }
      case 'bloom':
        final fade = (remaining / 0.5).clamp(0.0, 1.0);
        _f.color = Color.fromRGBO(10, 16, 8, 0.25 * fade);
        c.drawCircle(ctr, radius, _f);
        Fx.glow(c, x, y, radius * 1.05, _moss, 0.16 * fade);
        Fx.glow(c, x, y, radius * 0.5, _sap, 0.12 * fade);
        _a
          ..strokeWidth = 1.5
          ..color = Color.fromRGBO(224, 190, 110, 0.7 * fade);
        c.drawCircle(ctr, radius, _a);
        c.save();
        c.translate(x, y);
        c.rotate(time * 0.15);
        c.scale(radius / 100);
        _p.color = Color.fromRGBO(255, 255, 255, fade);
        _sprite('bloom', _bakeBloom).draw(c, _p);
        _p.color = const Color(0xFFFFFFFF);
        c.restore();
        for (var i = 0; i < 9; i++) {
          final k0 = time * 0.45 + i / 9;
          final k = k0 - k0.floorToDouble();
          final a = i * 2.2 + k0.floorToDouble();
          final d = radius * (0.15 + (i % 4) * 0.2);
          final px = x + math.cos(a) * d, py = y + math.sin(a) * d - k * 36;
          Fx.glow(c, px, py, 5 * (1 - k) + 2, i.isEven ? _sap : 0xA8D070, (1 - k) * 0.8 * fade);
        }
      case 'brambles':
        if (delayLeft <= 0) return;
        final total = (def?.delay ?? 0.5) <= 0 ? 0.5 : def!.delay;
        final prog = (1 - delayLeft / total).clamp(0.0, 1.0);
        _f.color = const Color(0x3004070A);
        c.drawCircle(ctr, radius, _f);
        Fx.glow(c, x, y, radius * (0.3 + 0.7 * prog), _sap, 0.08 + prog * 0.2);
        c.save();
        c.translate(x, y);
        c.rotate(-time * 0.1);
        c.scale(radius / 100 * (0.7 + 0.3 * prog));
        _p.color = Color.fromRGBO(255, 255, 255, 0.25 + 0.6 * prog);
        _sprite('brambleRing', _bakeBrambleRing).draw(c, _p);
        c.restore();
        _p.color = const Color(0xFFFFFFFF);
        _a
          ..strokeWidth = 1.4
          ..color = Color(withA(0xFF000000 | _sap, 0.3 + prog * 0.55));
        c.drawCircle(ctr, radius * prog, _a);
        _a
          ..strokeWidth = 7
          ..color = Color(withA(0xFF000000 | team, 0.10 + prog * 0.08));
        c.drawCircle(ctr, radius - 4, _a);
        _a
          ..strokeWidth = 1.6
          ..color = Color(withA(0xFF000000 | team, 0.85));
        c.drawCircle(ctr, radius, _a);
      case 'shadow_trap':
        // subtle armed sigil (only allies receive it)
        final total = (def?.delay ?? 0.8) <= 0 ? 0.8 : def!.delay;
        final arm = delayLeft > 0 ? (1 - delayLeft / total).clamp(0.0, 1.0) : 1.0;
        final fade = (remaining / 0.4).clamp(0.0, 1.0) * arm;
        if (fade <= 0) return;
        final r = radius <= 0 ? 52.0 : radius;
        final pulse = 0.5 + 0.5 * math.sin(time * 1.8);
        _f.color = Color.fromRGBO(12, 6, 12, 0.22 * fade);
        c.drawCircle(ctr, r * 0.9, _f);
        Fx.glow(c, x, y, r * 0.8, _rose, (0.06 + pulse * 0.05) * fade);
        c.save();
        c.translate(x, y);
        c.rotate(time * 0.2);
        c.scale(r / 52 * (1 + (1 - arm) * 0.25));
        _p.color = Color.fromRGBO(255, 255, 255, (0.42 + pulse * 0.16) * fade);
        _sprite('trap', _bakeTrapSigil).draw(c, _p);
        c.restore();
        _p.color = const Color(0xFFFFFFFF);
        if (delayLeft > 0) {
          _a
            ..strokeWidth = 1.2
            ..color = Color(withA(0xFF000000 | _roseLight, 0.5 * arm));
          c.drawArc(Rect.fromCircle(center: ctr, radius: r), -math.pi / 2, math.pi * 2 * arm, false, _a);
        }
      case 'smoke_veil':
        // ground decal only (the puffs are drawn on top by the world renderer)
        final r = radius <= 0 ? 270.0 : radius;
        final dur = (def?.duration ?? 7) <= 0 ? 7.0 : def!.duration;
        if (delayLeft > 0) {
          final total = (def?.delay ?? 0.3) <= 0 ? 0.3 : def!.delay;
          final k = (1 - delayLeft / total).clamp(0.0, 1.0);
          _a
            ..strokeWidth = 1.4
            ..color = Color(withA(0xFF000000 | _violet, 0.5 * (1 - k * 0.5)));
          c.drawCircle(ctr, r * (0.2 + 0.8 * k), _a);
          return;
        }
        final life = dur - remaining;
        final fade = (life / 0.6).clamp(0.0, 1.0) * (remaining / 0.8).clamp(0.0, 1.0);
        if (fade <= 0) return;
        c.save();
        c.translate(x, y);
        c.scale(r / 100);
        _p.color = Color.fromRGBO(255, 255, 255, 0.85 * fade);
        _sprite('ash', _bakeAshStain).draw(c, _p);
        c.rotate(time * 0.09);
        _p.color = Color.fromRGBO(255, 255, 255, 0.55 * fade);
        _sprite('swirl', _bakeSwirl).draw(c, _p);
        c.rotate(-time * 0.2 + 1.3);
        c.scale(0.62);
        _p.color = Color.fromRGBO(255, 255, 255, 0.4 * fade);
        _sprite('swirl', _bakeSwirl).draw(c, _p);
        c.restore();
        _p.color = const Color(0xFFFFFFFF);
        _s
          ..strokeWidth = 10
          ..color = Color.fromRGBO(16, 10, 20, 0.22 * fade);
        c.drawCircle(ctr, r - 4, _s);
        _a
          ..strokeWidth = 1.2
          ..color = Color(withA(0xFF000000 | _violet, 0.3 * fade));
        c.drawCircle(ctr, r, _a);
        // a few faint rose embers drifting in the swirl
        for (var i = 0; i < 6; i++) {
          final a = time * 0.25 * (i.isEven ? 1 : -1) + i * 1.05;
          final d = r * (0.3 + (i % 3) * 0.22);
          Fx.glow(c, x + math.cos(a) * d, y + math.sin(a) * d, 6, _rose, (0.2 + 0.15 * math.sin(time * 3 + i)) * fade);
        }
      default:
        final g = _spellGlow(spellIndex);
        final fade = delayLeft > 0 ? 0.6 : (remaining / 0.4).clamp(0.0, 1.0);
        _f.color = Color(withA(0xFF000000 | g, 0.08 * fade));
        c.drawCircle(ctr, radius, _f);
        _a
          ..strokeWidth = 1.5
          ..color = Color(withA(0xFF000000 | g, 0.75 * fade));
        c.drawCircle(ctr, radius, _a);
    }
  }

  static Sprite _bakeFlame() => Sprite.bake(const Rect.fromLTRB(-22, -50, 22, 14), (c) {
        // three sharp tongues, dark red base -> hot core
        final outer = Path()
          ..moveTo(0, -48)
          ..cubicTo(3, -34, 14, -26, 16, -12)
          ..cubicTo(17, -2, 12, 8, 0, 9)
          ..cubicTo(-12, 8, -17, -2, -16, -10)
          ..cubicTo(-15, -20, -9, -24, -11, -36)
          ..cubicTo(-4, -28, -3, -38, 0, -48)
          ..close();
        Bk.f
          ..color = const Color(0xFFFFFFFF)
          ..shader = lg(const Offset(0, 10), const Offset(0, -48), const [Color(0xF0A02808), Color(0xE0E0501A), Color(0x00FF8A2A)],
              const [0, 0.45, 1]);
        c.drawPath(outer, Bk.f);
        final inner = Path()
          ..moveTo(1, -28)
          ..cubicTo(4, -18, 10, -12, 9, -2)
          ..cubicTo(8, 5, -8, 5, -9, -2)
          ..cubicTo(-9, -10, -3, -14, 1, -28)
          ..close();
        Bk.f.shader = lg(const Offset(0, 6), const Offset(0, -28), const [Color(0xFFFFF6D8), Color(0xFFFFB04A), Color(0x00FF8A2A)],
            const [0, 0.45, 1]);
        c.drawPath(inner, Bk.f);
        Bk.f.shader = null;
      });

  static Sprite _bakeCracks() => Sprite.bake(const Rect.fromLTRB(-100, -100, 100, 100), (c) {
        final rng = ArtRng(4);
        for (var i = 0; i < 9; i++) {
          final a = i / 9 * math.pi * 2 + rng.signed() * 0.2;
          final p = Path()..moveTo(0, 0);
          for (var k = 1; k <= 4; k++) {
            final d = k * 24.0;
            p.lineTo(math.cos(a + rng.signed() * 0.25) * d, math.sin(a + rng.signed() * 0.25) * d);
          }
          Bk.line(c, p, 0xCC050404, 4);
          Bk.line(c, p, 0xFF3FE0E8, 1.1);
        }
        Bk.line(c, Bk.circle(0, 0, 18), 0xCC050404, 4);
        Bk.line(c, Bk.circle(0, 0, 18), 0xFF3FE0E8, 1.1);
      });

  static Sprite _bakeBloom() => Sprite.bake(const Rect.fromLTRB(-100, -100, 100, 100), (c) {
        // ring of dark thorny vines with sap buds
        final rng = ArtRng(21);
        for (var k = 0; k < 6; k++) {
          final a0 = k / 6 * math.pi * 2;
          final p = Path()
            ..moveTo(math.cos(a0) * 78, math.sin(a0) * 78)
            ..quadraticBezierTo(math.cos(a0 + 0.5) * 98, math.sin(a0 + 0.5) * 98, math.cos(a0 + 1.05) * 80,
                math.sin(a0 + 1.05) * 80);
          Bk.line(c, p, 0xCC0C0806, 4.5);
          Bk.line(c, p, 0xFF3E3424, 2.6);
          for (var t = 0; t < 3; t++) {
            final ta = a0 + 0.2 + t * 0.3;
            final tx = math.cos(ta) * 88, ty = math.sin(ta) * 88;
            final lf = Bk.leaf(tx, ty, ta + 1.4 + rng.signed() * 0.5, 9, 3.2);
            Bk.solid(c, lf, 0xFF3A4E26);
          }
          final bx = math.cos(a0 + 0.52) * 90, by = math.sin(a0 + 0.52) * 90;
          Bk.bakeGlow(c, bx, by, 9, _sap, 0.7);
          Bk.solid(c, Bk.circle(bx, by, 2), 0xFFFFE2A0);
        }
        Bk.line(c, Bk.circle(0, 0, 54), 0x55E0B060, 1.0);
        for (var k = 0; k < 12; k++) {
          final a = k / 12 * math.pi * 2;
          Bk.seg(c, math.cos(a) * 50, math.sin(a) * 50, math.cos(a) * 58, math.sin(a) * 58, 0x66E0B060, 1.0);
        }
      });

  static Sprite _bakeBrambleRing() => Sprite.bake(const Rect.fromLTRB(-104, -104, 104, 104), (c) {
        // tangled thorny vines creeping over the area, sap buds
        final rng = ArtRng(31);
        for (var k = 0; k < 9; k++) {
          final a0 = k / 9 * math.pi * 2 + rng.signed() * 0.2;
          final r0 = rng.range(60, 92);
          final p = Path()
            ..moveTo(math.cos(a0) * r0, math.sin(a0) * r0)
            ..quadraticBezierTo(math.cos(a0 + 0.35) * (r0 - 26), math.sin(a0 + 0.35) * (r0 - 26), math.cos(a0 + 0.8) * (r0 - 8),
                math.sin(a0 + 0.8) * (r0 - 8));
          Bk.line(c, p, 0xCC0A0705, 4.2);
          Bk.line(c, p, 0xFF3A2C1E, 2.4);
          Bk.line(c, p, 0x44C8A878, 0.6);
          for (var t = 0; t < 4; t++) {
            final ta = a0 + 0.12 + t * 0.18;
            final tr = r0 - 10 - t * 3.0;
            final tx = math.cos(ta) * tr, ty = math.sin(ta) * tr;
            final na = ta + (t.isEven ? 1.2 : -1.2);
            Bk.solid(c, Bk.poly([tx - 1.2, ty, tx + math.cos(na) * 6, ty + math.sin(na) * 6, tx + 1.2, ty + 0.6]), 0xFF2A2018);
          }
          if (k.isEven) {
            final bx = math.cos(a0 + 0.5) * (r0 - 14), by = math.sin(a0 + 0.5) * (r0 - 14);
            Bk.bakeGlow(c, bx, by, 7, _sap, 0.6);
            Bk.solid(c, Bk.circle(bx, by, 1.4), 0xFFFFE0A0);
          }
        }
      });

  static Sprite _bakeTrapSigil() => Sprite.bake(const Rect.fromLTRB(-56, -56, 56, 56), (c) {
        const rose = 0xFFE05A9A, pale = 0xFFF08CC0;
        Bk.line(c, Bk.circle(0, 0, 50), withA(rose, 0.7), 1.0);
        Bk.line(c, Bk.circle(0, 0, 44), withA(rose, 0.45), 0.8);
        // thorn-like hooks pointing inward (the jaws)
        for (var i = 0; i < 6; i++) {
          final a = i / 6 * math.pi * 2;
          final p = Path()
            ..moveTo(math.cos(a) * 44, math.sin(a) * 44)
            ..quadraticBezierTo(math.cos(a + 0.3) * 34, math.sin(a + 0.3) * 34, math.cos(a + 0.12) * 24,
                math.sin(a + 0.12) * 24);
          Bk.line(c, p, withA(pale, 0.75), 1.1);
          // glyph tick between hooks
          final g = a + math.pi / 6;
          Bk.seg(c, math.cos(g) * 46, math.sin(g) * 46, math.cos(g) * 50, math.sin(g) * 50, withA(pale, 0.6), 1.0);
          Bk.seg(c, math.cos(g - 0.06) * 47, math.sin(g - 0.06) * 47, math.cos(g + 0.06) * 49, math.sin(g + 0.06) * 49,
              withA(pale, 0.5), 0.8);
        }
        // central eye-rune
        final eye = Path()
          ..moveTo(-12, 0)
          ..quadraticBezierTo(0, -8, 12, 0)
          ..quadraticBezierTo(0, 8, -12, 0)
          ..close();
        Bk.line(c, eye, withA(pale, 0.7), 1.0);
        Bk.solid(c, Bk.circle(0, 0, 2.2), withA(pale, 0.8));
      });

  static Sprite _bakeAshStain() => Sprite.bake(const Rect.fromLTRB(-110, -110, 110, 110), (c) {
        Bk.f
          ..color = const Color(0xFFFFFFFF)
          ..shader = rg(Offset.zero, 106, const [
            Color(0x7A0A080C),
            Color(0x660C0A10),
            Color(0x3A0E0B12),
            Color(0x000E0B12),
          ], const [
            0,
            0.55,
            0.85,
            1
          ]);
        c.drawCircle(Offset.zero, 106, Bk.f);
        Bk.f.shader = null;
        final rng = ArtRng(77);
        // soot flecks and blotches
        for (var i = 0; i < 60; i++) {
          final a = rng.next() * math.pi * 2, d = math.sqrt(rng.next()) * 92;
          Bk.solid(c, Bk.circle(math.cos(a) * d, math.sin(a) * d, rng.range(0.6, 2.4)), withA(0xFF050406, rng.range(0.2, 0.5)));
        }
        for (var i = 0; i < 9; i++) {
          final a = rng.next() * math.pi * 2, d = rng.range(20, 80);
          Bk.blurFill(c, Bk.oval(math.cos(a) * d, math.sin(a) * d, rng.range(10, 22), rng.range(7, 14)), 0x30060408, 6);
        }
      });

  static Sprite _bakeSwirl() => Sprite.bake(const Rect.fromLTRB(-104, -104, 104, 104), (c) {
        // spiral arms of faint violet-grey smoke trails
        for (var arm = 0; arm < 4; arm++) {
          final p = Path();
          final a0 = arm * math.pi / 2;
          for (var k = 0; k <= 24; k++) {
            final u = k / 24;
            final a = a0 + u * 2.6;
            final r = 18 + u * 80;
            final px = math.cos(a) * r, py = math.sin(a) * r;
            if (k == 0) {
              p.moveTo(px, py);
            } else {
              p.lineTo(px, py);
            }
          }
          Bk.s.maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
          Bk.line(c, p, 0x401E1628, 14);
          Bk.s.maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
          Bk.line(c, p, 0x337A6A90, 2.2);
          Bk.s.maskFilter = null;
        }
      });

  // ---------------------------------------------------------------- ice wall
  static void drawIceWall(Canvas c, double x1, double y1, double x2, double y2, double remaining, double time) {
    final dx = x2 - x1, dy = y2 - y1;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    final ux = dx / len, uy = dy / len;
    final fade = (remaining / 0.4).clamp(0.0, 1.0);
    final shake = remaining < 0.6 ? math.sin(time * 60) * (0.6 - remaining) * 3 : 0.0;
    // contact shadow + cold mist on the ground
    _s
      ..strokeWidth = 42
      ..color = Color.fromRGBO(2, 6, 14, 0.32 * fade);
    c.drawLine(Offset(x1 + 6, y1 + 9), Offset(x2 + 6, y2 + 9), _s);
    _a
      ..strokeWidth = 60
      ..color = Color.fromRGBO(70, 150, 210, 0.06 * fade);
    c.drawLine(Offset(x1, y1), Offset(x2, y2), _a);
    final n = math.max(2, (len / 22).round());
    _p.color = Color.fromRGBO(255, 255, 255, fade);
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final px = x1 + dx * u + uy * ((i * 37 % 7) - 3) + shake;
      final py = y1 + dy * u - ux * ((i * 37 % 7) - 3);
      final v = (i * 7 + 3) % 3;
      final s = _sprite('ice$v', () => _bakeIceCluster(v));
      c.save();
      c.translate(px, py);
      c.rotate((i * 1.7) % 6.28);
      final sc = 0.85 + ((i * 13) % 5) * 0.06;
      c.scale(sc);
      s.draw(c, _p);
      c.restore();
    }
    _p.color = const Color(0xFFFFFFFF);
    final pulse = 0.5 + 0.5 * math.sin(time * 3);
    for (var i = 0; i < 3; i++) {
      final u = (i + 0.5) / 3;
      Fx.glow(c, x1 + dx * u, y1 + dy * u, 26, _iceMid, (0.14 + pulse * 0.08) * fade);
    }
    // travelling glints along the crystals
    for (var i = 0; i < 2; i++) {
      final k0 = time * 0.35 + i * 0.5;
      final k = k0 - k0.floorToDouble();
      Fx.flare(c, x1 + dx * k + uy * 4, y1 + dy * k - ux * 4, 9, 0xFFFFFF, math.sin(k * math.pi) * 0.7 * fade, 0.5);
    }
  }

  static Sprite _bakeIceCluster(int v) => Sprite.bake(const Rect.fromLTRB(-30, -30, 30, 30), (c) {
        final rng = ArtRng(v * 31 + 7);
        final n = 4 + v;
        for (var k = 0; k < n; k++) {
          final a = k / n * math.pi * 2 + rng.signed() * 0.3;
          final l = rng.range(15, 25);
          final w = rng.range(4, 6.5);
          final ca = math.cos(a), sa = math.sin(a);
          Offset t(double u, double vv) => Offset(ca * u - sa * vv, sa * u + ca * vv);
          final all = Path()..addPolygon([t(-2, 0), t(l * 0.45, -w), t(l, 0), t(l * 0.45, w)], true);
          Bk.ao(c, all, blur: 2.5, a: 0.4, dx: 1.5, dy: 2);
          final lit = -(ca * kLightX + sa * kLightY); // < 0 faces the light
          final a1 = Path()..addPolygon([t(-2, 0), t(l * 0.45, -w), t(l, 0)], true);
          final a2 = Path()..addPolygon([t(-2, 0), t(l * 0.45, w), t(l, 0)], true);
          Bk.solid(c, a1, lit < 0 ? 0xFFEAF9FF : 0xFFB4E2FA);
          Bk.solid(c, a2, lit < 0 ? 0xFF7CBCE6 : 0xFF3A78B8);
          Bk.seg(c, t(0, 0).dx, t(0, 0).dy, t(l * 0.95, 0).dx, t(l * 0.95, 0).dy, 0xCCFFFFFF, 0.7);
          Bk.edge(c, all, 0x5594D8FF, 0.6);
        }
        // faceted core (no round ball)
        final pts = <double>[];
        for (var k = 0; k < 6; k++) {
          final a = k / 6 * math.pi * 2 + v * 0.4;
          pts..add(math.cos(a) * 6)..add(math.sin(a) * 6);
        }
        for (var k = 0; k < 6; k++) {
          final f = Bk.poly([0, 0, pts[k * 2], pts[k * 2 + 1], pts[((k + 1) % 6) * 2], pts[((k + 1) % 6) * 2 + 1]]);
          final mx = (pts[k * 2] + pts[((k + 1) % 6) * 2]) / 2, my = (pts[k * 2 + 1] + pts[((k + 1) % 6) * 2 + 1]) / 2;
          final lit = (mx * kLightX + my * kLightY) / 6;
          Bk.solid(c, f, mixC(0xFF3A78B8, 0xFFEAF9FF, (0.5 + lit * 0.5).clamp(0.0, 1.0)));
        }
        Bk.edge(c, Bk.poly(pts), 0x88E8FBFF, 0.6);
        Bk.spec(c, -2, -2, 2.2, 1.6, 0.9);
      });

  // ---------------------------------------------------------------- shadow mark
  static void drawShadowMark(Canvas c, double x, double y, double time, double remaining) {
    final fade = (remaining / 0.5).clamp(0.0, 1.0);
    if (fade <= 0) return;
    final pulse = 0.5 + 0.5 * math.sin(time * 4);
    _f.color = Color.fromRGBO(8, 4, 14, 0.55 * fade);
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 64, height: 50), _f);
    Fx.glow(c, x, y, 38, _violet, (0.16 + pulse * 0.1) * fade);
    c.save();
    c.translate(x, y);
    c.rotate(-time * 1.1);
    _p.color = Color.fromRGBO(255, 255, 255, fade);
    _sprite('smark', _bakeShadowSigil).draw(c, _p);
    _p.color = const Color(0xFFFFFFFF);
    c.restore();
    // violet-black tendrils curling up
    _a.strokeWidth = 1.3;
    for (var i = 0; i < 5; i++) {
      final k0 = time * 0.7 + i / 5;
      final k = k0 - k0.floorToDouble();
      final a = i * 1.26 + k0.floorToDouble() * 0.9;
      final bx = x + math.cos(a) * 16, by = y + math.sin(a) * 12;
      final h = 10 + k * 26;
      final sw = math.sin(time * 4 + i) * 5;
      _a.color = Color(withA(0xFF000000 | (i.isEven ? _violet : _magenta), (1 - k) * 0.55 * fade));
      c.drawLine(Offset(bx, by - k * 10), Offset(bx + sw, by - h), _a);
    }
    _p.color = Color.fromRGBO(255, 255, 255, 0.7 * fade);
    _sprite('sghost', _bakeShadowGhost).drawAt(c, x, y - 4 + math.sin(time * 2) * 1.5, _p);
    _p.color = const Color(0xFFFFFFFF);
  }

  static Sprite _bakeShadowSigil() => Sprite.bake(const Rect.fromLTRB(-34, -34, 34, 34), (c) {
        Bk.line(c, Bk.circle(0, 0, 28), 0x99A868F0, 1.0);
        Bk.line(c, Bk.circle(0, 0, 22), 0x66D04C9A, 0.8);
        for (var i = 0; i < 6; i++) {
          final a = i / 6 * math.pi * 2;
          final p = Path()
            ..moveTo(math.cos(a) * 22, math.sin(a) * 22)
            ..lineTo(math.cos(a + 0.25) * 30, math.sin(a + 0.25) * 30)
            ..lineTo(math.cos(a + 0.5) * 22, math.sin(a + 0.5) * 22);
          Bk.line(c, p, 0xBBA868F0, 0.9);
        }
      });

  static Sprite _bakeShadowGhost() => Sprite.bake(const Rect.fromLTRB(-20, -20, 20, 20), (c) {
        final hood = Path()
          ..moveTo(0, -12)
          ..cubicTo(8, -12, 11, -6, 11, 0)
          ..cubicTo(11, 6, 8, 12, 0, 12)
          ..cubicTo(-8, 12, -13, 6, -17, 0)
          ..cubicTo(-13, -6, -8, -12, 0, -12)
          ..close();
        Bk.blurFill(c, Bk.oval(-2, 0, 11, 17), 0x88140C20, 3);
        Bk.solid(c, hood, 0xAA22162E);
        Bk.rim(c, hood, 1, 1, 0x88A868F0, 1.0, 0.6);
        Bk.solid(c, Bk.oval(8.5, -3, 1.1, 0.7), 0xFFFF7AC0);
        Bk.solid(c, Bk.oval(8.5, 3, 1.1, 0.7), 0xFFFF7AC0);
      });
}

// ====================================================================== system
class VfxSystem {
  /// Suggested camera shake magnitude (world units), decayed in [update].
  double shake = 0;

  static const int _cap = 600;
  static const int _effCap = 96;
  static const int _decalCap = 64;

  // particle SoA
  final Float32List _px = Float32List(_cap), _py = Float32List(_cap);
  final Float32List _vx = Float32List(_cap), _vy = Float32List(_cap);
  final Float32List _life = Float32List(_cap), _max = Float32List(_cap);
  final Float32List _s0 = Float32List(_cap), _s1 = Float32List(_cap);
  final Float32List _rot = Float32List(_cap), _spin = Float32List(_cap);
  final Float32List _drag = Float32List(_cap), _grav = Float32List(_cap);
  final Int32List _c0 = Int32List(_cap), _c1 = Int32List(_cap);
  final Int8List _spr = Int8List(_cap), _add = Int8List(_cap), _align = Int8List(_cap);
  int _next = 0;

  // effects
  final Int8List _et = Int8List(_effCap); // 0 = free
  final Float32List _ex = Float32List(_effCap), _ey = Float32List(_effCap);
  final Float32List _ex2 = Float32List(_effCap), _ey2 = Float32List(_effCap);
  final Float32List _ea = Float32List(_effCap), _er = Float32List(_effCap), _ew = Float32List(_effCap);
  final Float32List _etime = Float32List(_effCap), _edur = Float32List(_effCap);
  final Int32List _ecol = Int32List(_effCap);
  int _enext = 0;

  // decals
  final Float32List _dx = Float32List(_decalCap), _dy = Float32List(_decalCap);
  final Float32List _ds = Float32List(_decalCap), _dr = Float32List(_decalCap);
  final Float32List _dlife = Float32List(_decalCap), _dmax = Float32List(_decalCap);
  final Int8List _dspr = Int8List(_decalCap);
  final Int32List _dcol = Int32List(_decalCap);
  int _dnext = 0;

  // lingering ground patches (element by owning hero), drawn under heroes
  static const int _linCap = 40;
  final Int8List _lk = Int8List(_linCap); // element + 1, 0 = free
  final Float32List _lx = Float32List(_linCap), _ly = Float32List(_linCap), _lr = Float32List(_linCap);
  final Float32List _lt = Float32List(_linCap), _ld = Float32List(_linCap), _ls = Float32List(_linCap);
  int _lnext = 0;

  // render buffers
  final Float32List _xf = Float32List(_cap * 4);
  final Float32List _rc = Float32List(_cap * 4);
  final Int32List _cols = Int32List(_cap);

  final Paint _normal = Paint()..filterQuality = FilterQuality.low;
  final Paint _plus = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  final Paint _as = Paint()
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _ns = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _af = Paint()..blendMode = BlendMode.plus;
  final Paint _nf = Paint();
  final Path _tmp = Path();
  final math.Random _rng = math.Random(7);

  // atlas (one row of cells, sprite radius = _half px at scale 1)
  static ui.Image? _atlas;
  static const double _cell = 96;
  static const double _half = 48;
  static const int _sDot = 0, _sCore = 1, _sStreak = 2, _sSmoke = 3, _sGlint = 4, _sLeaf = 5, _sShard = 6;
  static const int _sRing = 7, _sRune = 8, _sScorch = 9, _sCrack = 10, _sFrost = 11, _sGlass = 12, _sDebris = 13;
  static const int _sEmber = 14, _sWisp = 15, _sChain = 16, _sClaw = 17;
  static const int _sBramble = 18;
  static const int _sFlame = 19, _sPetal = 20, _sThorn = 21, _sInk = 22, _sMolten = 23;
  static const int _nSprites = 24;

  VfxSystem() {
    _atlas ??= _bakeAtlas();
  }

  static ui.Image _bakeAtlas() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    for (var i = 0; i < _nSprites; i++) {
      c.save();
      c.translate(i * _cell + _half, _half);
      c.clipRect(const Rect.fromLTRB(-_half, -_half, _half, _half));
      _paintSprite(c, i);
      c.restore();
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync((_nSprites * _cell).round(), _cell.round());
    pic.dispose();
    return img;
  }

  static void _paintSprite(Canvas c, int i) {
    final p = Paint()..isAntiAlias = true;
    final st = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (i) {
      case _sDot:
        p.shader = rg(Offset.zero, 46, const [Color(0xFFFFFFFF), Color(0x77FFFFFF), Color(0x1AFFFFFF), Color(0x00FFFFFF)],
            const [0, 0.22, 0.55, 1]);
        c.drawCircle(Offset.zero, 46, p);
      case _sCore:
        p.shader = rg(Offset.zero, 44, const [
          Color(0xFFFFFFFF),
          Color(0xFFFFFFFF),
          Color(0x66FFFFFF),
          Color(0x10FFFFFF),
          Color(0x00FFFFFF)
        ], const [
          0,
          0.12,
          0.3,
          0.6,
          1
        ]);
        c.drawCircle(Offset.zero, 44, p);
      case _sStreak:
        c.save();
        c.scale(1, 0.1);
        p.shader = rg(const Offset(14, 0), 46, const [Color(0xFFFFFFFF), Color(0x99FFFFFF), Color(0x22FFFFFF), Color(0x00FFFFFF)],
            const [0, 0.25, 0.6, 1]);
        c.drawCircle(Offset.zero, 47, p);
        c.restore();
        p.shader = null;
        p.color = const Color(0xFFFFFFFF);
        c.drawPath(Bk.poly([46, 0, 8, -1.6, -34, 0, 8, 1.6]), p);
      case _sSmoke:
        final r = ArtRng(3);
        p.maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
        for (var k = 0; k < 10; k++) {
          final x = r.signed() * 16, y = r.signed() * 14, rr = r.range(10, 20);
          p.color = Color.fromRGBO(255, 255, 255, r.range(0.22, 0.42));
          c.drawCircle(Offset(x, y), rr, p);
        }
        // carve irregular holes so it reads as wisps, not a bubble
        p
          ..blendMode = BlendMode.dstOut
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
        for (var k = 0; k < 4; k++) {
          p.color = Color.fromRGBO(0, 0, 0, r.range(0.3, 0.6));
          c.drawCircle(Offset(r.signed() * 18, r.signed() * 18), r.range(5, 10), p);
        }
      case _sGlint:
        p.color = const Color(0xFFFFFFFF);
        c.drawPath(Bk.poly([46, 0, 0, -1.8, -46, 0, 0, 1.8]), p);
        c.drawPath(Bk.poly([0, -30, 1.4, 0, 0, 30, -1.4, 0]), p);
        p.shader = rg(Offset.zero, 16, const [Color(0xFFFFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)]);
        c.drawCircle(Offset.zero, 16, p);
      case _sLeaf:
        final lf = Bk.leaf(-38, 0, 0, 76, 26);
        st
          ..strokeWidth = 7
          ..color = const Color(0xFF140C18);
        c.drawPath(lf, st);
        p.color = const Color(0xFF6E8E44);
        c.drawPath(lf, p);
        c.save();
        c.clipPath(lf);
        p.color = const Color(0xFF94B860);
        c.drawRect(const Rect.fromLTRB(-40, -16, 40, 0), p);
        p.color = const Color(0xFF3E5A2A);
        c.drawPath(Bk.leaf(-30, 6, 0, 62, 10), p);
        c.restore();
        st
          ..strokeWidth = 2.4
          ..color = const Color(0xFF2E4222);
        c.drawLine(const Offset(-36, 0), const Offset(34, 0), st);
        for (final x in const [-18.0, 0.0, 16.0]) {
          c.drawLine(Offset(x, 0), Offset(x + 9, -8), st);
          c.drawLine(Offset(x, 0), Offset(x + 9, 8), st);
        }
      case _sShard:
        final all = Bk.poly([44, 0, 6, -13, -38, -3, -38, 3, 6, 13]);
        st
          ..strokeWidth = 7
          ..color = const Color(0xFF140C18);
        c.drawPath(all, st);
        p.color = const Color(0xFFFFFFFF);
        c.drawPath(Bk.poly([44, 0, 6, -13, -38, -3, -38, 0]), p);
        p.color = const Color(0xFF9AB4C8);
        c.drawPath(Bk.poly([44, 0, -38, 0, -38, 3, 6, 13]), p);
        p.color = const Color(0xFF5A7088);
        c.drawPath(Bk.poly([44, 0, 6, 13, 14, 4]), p);
        st
          ..strokeWidth = 2.2
          ..color = const Color(0xFFFFFFFF);
        c.drawLine(const Offset(-34, -0.5), const Offset(40, 0), st);
      case _sRing:
        st
          ..strokeWidth = 10
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..color = const Color(0x44FFFFFF);
        c.drawCircle(Offset.zero, 38, st);
        st
          ..strokeWidth = 3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1)
          ..color = const Color(0xFFFFFFFF);
        c.drawCircle(Offset.zero, 40, st);
      case _sRune:
        p.shader = rg(Offset.zero, 40, const [Color(0x40FFFFFF), Color(0x00FFFFFF)]);
        c.drawCircle(Offset.zero, 40, p);
        final rp = Path()
          ..moveTo(0, -30)
          ..lineTo(0, 30)
          ..moveTo(0, -12)
          ..lineTo(15, -27)
          ..moveTo(0, -12)
          ..lineTo(-15, -27)
          ..moveTo(0, 8)
          ..lineTo(13, 21);
        st
          ..strokeWidth = 7
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
          ..color = const Color(0x88FFFFFF);
        c.drawPath(rp, st);
        st
          ..strokeWidth = 3.2
          ..maskFilter = null
          ..color = const Color(0xFFFFFFFF);
        c.drawPath(rp, st);
      case _sScorch:
        p.shader = rg(Offset.zero, 46, const [Color(0xD0050607), Color(0xA00B0A09), Color(0x400D0B0A), Color(0x000D0B0A)],
            const [0, 0.4, 0.75, 1]);
        c.drawCircle(Offset.zero, 46, p);
        final r = ArtRng(8);
        st
          ..strokeWidth = 2
          ..color = const Color(0x99050505);
        for (var k = 0; k < 10; k++) {
          final a = r.next() * 6.28;
          final path = Path()..moveTo(math.cos(a) * 10, math.sin(a) * 10);
          for (var s = 1; s <= 3; s++) {
            final d = 10 + s * 10.0;
            path.lineTo(math.cos(a + r.signed() * 0.2) * d, math.sin(a + r.signed() * 0.2) * d);
          }
          c.drawPath(path, st);
        }
      case _sCrack:
        p.shader = rg(Offset.zero, 18, const [Color(0x77000000), Color(0x00000000)]);
        c.drawCircle(Offset.zero, 18, p);
        final r = ArtRng(12);
        for (var k = 0; k < 7; k++) {
          final a = k / 7 * 6.28 + r.signed() * 0.3;
          final path = Path()..moveTo(0, 0);
          for (var s = 1; s <= 3; s++) {
            path.lineTo(math.cos(a + r.signed() * 0.3) * s * 14, math.sin(a + r.signed() * 0.3) * s * 14);
          }
          st
            ..strokeWidth = 3.4
            ..color = const Color(0xE0060505);
          c.drawPath(path, st);
          c.save();
          c.translate(-0.8, -1.2);
          st
            ..strokeWidth = 0.9
            ..color = const Color(0x40FFFFFF);
          c.drawPath(path, st);
          c.restore();
        }
      case _sFrost:
        p.shader = rg(Offset.zero, 46, const [Color(0x66E6FBFF), Color(0x33AEE8FF), Color(0x00AEE8FF)], const [0, 0.6, 1]);
        c.drawCircle(Offset.zero, 46, p);
        st.color = const Color(0xB0FFFFFF);
        for (var k = 0; k < 8; k++) {
          final a = k / 8 * 6.28 + (k.isEven ? 0 : 0.2);
          final l = k.isEven ? 40.0 : 28.0;
          final ca = math.cos(a), sa = math.sin(a);
          st.strokeWidth = 1.2;
          c.drawLine(Offset.zero, Offset(ca * l, sa * l), st);
          st.strokeWidth = 0.8;
          for (final u in [0.4, 0.7]) {
            final bx = ca * l * u, by = sa * l * u;
            final bl = l * (1 - u) * 0.6;
            c.drawLine(Offset(bx, by), Offset(bx + math.cos(a + 0.6) * bl, by + math.sin(a + 0.6) * bl), st);
            c.drawLine(Offset(bx, by), Offset(bx + math.cos(a - 0.6) * bl, by + math.sin(a - 0.6) * bl), st);
          }
        }
      case _sGlass:
        final gl = Bk.poly([42, 0, 6, -11, -36, -3, -32, 5, 8, 9]);
        st
          ..strokeWidth = 5
          ..color = const Color(0xFF2A1A2A);
        c.drawPath(gl, st);
        p.color = const Color(0xFFFFFFFF);
        c.drawPath(Bk.poly([42, 0, 6, -11, -36, -3]), p);
        p.color = const Color(0xFFC8C0D0);
        c.drawPath(Bk.poly([42, 0, -36, -3, -32, 5, 8, 9]), p);
        p.color = const Color(0xFF8A8096);
        c.drawPath(Bk.poly([42, 0, 8, 9, 14, 2]), p);
        st
          ..strokeWidth = 2
          ..color = const Color(0xFFFFFFFF);
        c.drawLine(const Offset(-32, -2), const Offset(38, 0), st);
      case _sDebris:
        final stn = Bk.poly([-22, -14, 8, -24, 28, -4, 16, 22, -18, 18, -30, 0]);
        st
          ..strokeWidth = 7
          ..color = const Color(0xFF140C18);
        c.drawPath(stn, st);
        p.color = const Color(0xFF6A645A);
        c.drawPath(stn, p);
        p.color = const Color(0xFF9A9284);
        c.drawPath(Bk.poly([-22, -14, 8, -24, 28, -4, 4, -2]), p);
        p.color = const Color(0xFF3E3A34);
        c.drawPath(Bk.poly([28, -4, 16, 22, -18, 18, 4, 4]), p);
        st
          ..strokeWidth = 2
          ..color = const Color(0xFF2A2622);
        c.drawLine(const Offset(-8, -6), const Offset(10, 8), st);
      case _sEmber:
        c.save();
        c.scale(1, 0.55);
        p.shader = rg(Offset.zero, 34, const [Color(0xFFFFFFFF), Color(0xCCFFFFFF), Color(0x22FFFFFF), Color(0x00FFFFFF)],
            const [0, 0.25, 0.6, 1]);
        c.drawCircle(Offset.zero, 34, p);
        c.restore();
      case _sWisp:
        final wp = Path()
          ..moveTo(-44, 10)
          ..cubicTo(-20, -12, 10, 16, 44, -4);
        st
          ..strokeWidth = 16
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
          ..color = const Color(0x88FFFFFF);
        c.drawPath(wp, st);
        st
          ..strokeWidth = 4
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
          ..color = const Color(0xCCFFFFFF);
        c.drawPath(wp, st);
      case _sChain:
        st
          ..strokeWidth = 5
          ..shader = lg(const Offset(0, -12), const Offset(0, 12), const [Color(0xFFF2EEF6), Color(0xFF9A96A4), Color(0xFF55505E)]);
        c.drawOval(const Rect.fromLTRB(-34, -11, 0, 11), st);
        st.strokeWidth = 4;
        c.drawOval(const Rect.fromLTRB(-6, -5, 30, 5), st);
      case _sClaw:
        final cp = Path()
          ..moveTo(-40, 9)
          ..quadraticBezierTo(4, 10, 44, -12)
          ..quadraticBezierTo(6, -1, -40, -7)
          ..close();
        p.shader = lg(const Offset(0, -10), const Offset(0, 10), const [Color(0xFFFFFFFF), Color(0xFFB0A8B8), Color(0xFF5A5262)]);
        c.drawPath(cp, p);
        st
          ..strokeWidth = 1.2
          ..color = const Color(0x99FFFFFF);
        c.drawLine(const Offset(-36, -6), const Offset(40, -11), st);
      case _sBramble:
        // decal: churned dark earth + snapped thorny wood
        p.shader = rg(Offset.zero, 46, const [Color(0xB0140E09), Color(0x80181009), Color(0x00181009)], const [0, 0.6, 1]);
        c.drawCircle(Offset.zero, 46, p);
        p.shader = null;
        final r = ArtRng(19);
        // broken ground: short jagged cracks + clods
        st
          ..strokeWidth = 1.4
          ..color = const Color(0xC0100A06);
        for (var k = 0; k < 10; k++) {
          final a = k / 10 * 6.28 + r.signed() * 0.3;
          final d0 = r.range(8, 20);
          final wp = Path()..moveTo(math.cos(a) * d0, math.sin(a) * d0);
          for (var q = 1; q <= 3; q++) {
            final d = d0 + q * r.range(5, 8);
            wp.lineTo(math.cos(a + r.signed() * 0.25) * d, math.sin(a + r.signed() * 0.25) * d);
          }
          c.drawPath(wp, st);
        }
        for (var k = 0; k < 7; k++) {
          final a = r.next() * 6.28, d = r.range(10, 38);
          final cx = math.cos(a) * d, cy = math.sin(a) * d;
          p.color = const Color(0xD0241A12);
          c.drawPath(Bk.poly([cx - 3, cy - 2, cx + 1, cy - 3.5, cx + 3.5, cy, cx + 1, cy + 3, cx - 3, cy + 1.5]), p);
          p.color = const Color(0x40C8A880);
          c.drawPath(Bk.poly([cx - 3, cy - 2, cx + 1, cy - 3.5, cx + 0.5, cy - 0.5, cx - 2, cy]), p);
        }
        for (var k = 0; k < 14; k++) {
          final a = r.next() * 6.28, d = r.range(8, 40);
          p.color = Color.fromRGBO(20, 14, 10, r.range(0.4, 0.8));
          c.drawCircle(Offset(math.cos(a) * d, math.sin(a) * d), r.range(1.2, 3), p);
        }
      case _sFlame:
        // flame tongue pointing +x (aligned with velocity), white core for tinting
        final fo = Path()
          ..moveTo(46, 0)
          ..cubicTo(30, -4, 22, -16, 4, -18)
          ..cubicTo(-14, -20, -30, -12, -34, 0)
          ..cubicTo(-30, 12, -14, 20, 4, 18)
          ..cubicTo(22, 16, 30, 4, 46, 0)
          ..close();
        p
          ..color = const Color(0xFFFFFFFF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
        p.shader = rg(const Offset(-14, 0), 44, const [Color(0xFFFFFFFF), Color(0xC0FFFFFF), Color(0x40FFFFFF)],
            const [0, 0.5, 1]);
        c.drawPath(fo, p);
        p
          ..maskFilter = null
          ..shader = null
          ..color = const Color(0xFFFFFFFF);
        c.drawPath(Bk.oval(-12, 0, 16, 9), p);
      case _sPetal:
        final pe = Path()
          ..moveTo(36, 0)
          ..quadraticBezierTo(14, -20, -26, -10)
          ..quadraticBezierTo(-36, 0, -26, 10)
          ..quadraticBezierTo(14, 20, 36, 0)
          ..close();
        st
          ..strokeWidth = 6
          ..color = const Color(0xFF2A1420);
        c.drawPath(pe, st);
        p.color = const Color(0xFFFFFFFF);
        c.drawPath(pe, p);
        c.save();
        c.clipPath(pe);
        p.color = const Color(0xFFC8B8C0);
        c.drawRect(const Rect.fromLTRB(-40, 2, 40, 24), p);
        c.restore();
        st
          ..strokeWidth = 2
          ..color = const Color(0xFFB09AA6);
        c.drawLine(const Offset(-24, 0), const Offset(24, 0), st);
      case _sThorn:
        final th = Path()
          ..moveTo(44, 0)
          ..quadraticBezierTo(0, -9, -38, -6)
          ..lineTo(-38, 6)
          ..quadraticBezierTo(0, 9, 44, 0)
          ..close();
        final barbs = Path();
        for (final b in const [
          [-14.0, -1.0],
          [0.0, 1.0],
          [14.0, -1.0],
          [-26.0, 1.0]
        ]) {
          barbs.addPath(Bk.poly([b[0] + 6, b[1] * 5, b[0] - 8, b[1] * 18, b[0] - 2, b[1] * 4]), Offset.zero);
        }
        st
          ..strokeWidth = 6
          ..color = const Color(0xFF140C18);
        c.drawPath(th, st);
        c.drawPath(barbs, st);
        p.color = const Color(0xFF8A6A48);
        c.drawPath(th, p);
        c.drawPath(barbs, p);
        p.color = const Color(0xFFC8A070);
        c.drawPath(Bk.poly([44, 0, 0, -8, -38, -6, -38, -1]), p);
      case _sInk:
        // ink splat: black body, pale rim that takes the particle tint
        final r = ArtRng(23);
        final blob = Bk.blob(0, 0, 30, r, n: 11, wobble: 0.35);
        p.color = const Color(0xFFFFFFFF);
        c.drawPath(blob.shift(const Offset(-2, -2)), p);
        p.color = const Color(0xFF07050A);
        c.drawPath(blob, p);
        for (var k = 0; k < 5; k++) {
          final a = r.next() * 6.28, d = r.range(34, 42);
          p.color = const Color(0xFF07050A);
          c.drawCircle(Offset(math.cos(a) * d, math.sin(a) * d), r.range(3, 6), p);
        }
      case _sMolten:
        final r = ArtRng(29);
        final rock = Bk.blob(0, 0, 30, r, n: 8, wobble: 0.28);
        st
          ..strokeWidth = 7
          ..color = const Color(0xFF140C18);
        c.drawPath(rock, st);
        p.color = const Color(0xFF3A2620);
        c.drawPath(rock, p);
        p.color = const Color(0xFF5E4236);
        c.drawPath(Bk.blob(-6, -8, 16, r, n: 7, wobble: 0.3), p);
        st
          ..strokeWidth = 3.4
          ..color = const Color(0xFFFF8A2A);
        final cr = Path()
          ..moveTo(-18, 6)
          ..lineTo(-4, 0)
          ..lineTo(6, 10)
          ..moveTo(-4, 0)
          ..lineTo(8, -12)
          ..lineTo(20, -4);
        c.drawPath(cr, st);
        st
          ..strokeWidth = 1.4
          ..color = const Color(0xFFFFE0A0);
        c.drawPath(cr, st);
    }
  }

  // -------------------------------------------------------------- emitters
  void _emit(double x, double y, double vx, double vy, double life, double s0, double s1, int c0, int c1, int spr,
      {bool add = true, double drag = 2, double grav = 0, double rot = 0, double spin = 0, bool align = false}) {
    final i = _next;
    _next = (_next + 1) % _cap;
    _px[i] = x;
    _py[i] = y;
    _vx[i] = vx;
    _vy[i] = vy;
    _life[i] = life;
    _max[i] = life;
    _s0[i] = s0;
    _s1[i] = s1;
    _c0[i] = c0;
    _c1[i] = c1;
    _spr[i] = spr;
    _add[i] = add ? 1 : 0;
    _drag[i] = drag;
    _grav[i] = grav;
    _rot[i] = rot;
    _spin[i] = spin;
    _align[i] = align ? 1 : 0;
  }

  double _r() => _rng.nextDouble();
  double _rs() => _rng.nextDouble() * 2 - 1;

  void _burst(double x, double y, int n, double speed, int rgb,
      {int spr = _sDot,
      double life = 0.5,
      double size = 10,
      double size1 = 0,
      bool add = true,
      double grav = 0,
      double drag = 3,
      bool align = false,
      double spread = math.pi * 2,
      double dir = 0,
      int? rgb1,
      double alpha = 1,
      double jitter = 0}) {
    final c0 = (((alpha * 255).round().clamp(0, 255)) << 24) | (rgb & 0xFFFFFF);
    final c1 = (rgb1 ?? rgb) & 0xFFFFFF;
    for (var k = 0; k < n; k++) {
      final a = dir + (spread >= 6.28 ? _r() * 6.28 : _rs() * spread / 2);
      final sp = speed * (0.35 + _r() * 0.65);
      _emit(x + _rs() * jitter, y + _rs() * jitter, math.cos(a) * sp, math.sin(a) * sp, life * (0.6 + _r() * 0.6),
          size * (0.6 + _r() * 0.6), size1, c0, c1, spr,
          add: add, drag: drag, grav: grav, rot: _r() * 6.28, spin: _rs() * 6, align: align);
    }
  }

  /// Thin hot streak sparks (aligned with velocity).
  void _sparks(double x, double y, int n, double speed, int rgb,
      {int? rgb1, double dir = 0, double spread = math.pi * 2, double life = 0.32, double size = 9, double grav = 0}) {
    _burst(x, y, n, speed, rgb,
        rgb1: rgb1, spr: _sStreak, align: true, life: life, size: size, size1: size * 0.3, dir: dir, spread: spread, drag: 4.5,
        grav: grav);
  }

  /// Small embers drifting up (world -y), flickering out.
  void _embers(double x, double y, int n, int rgb, {int rgb1 = _fireDeep, double speed = 90, double life = 0.9, double jitter = 8}) {
    final c0 = 0xFF000000 | (rgb & 0xFFFFFF);
    for (var k = 0; k < n; k++) {
      final a = _r() * 6.28;
      final sp = speed * (0.3 + _r() * 0.7);
      _emit(x + _rs() * jitter, y + _rs() * jitter, math.cos(a) * sp, math.sin(a) * sp - 30, life * (0.6 + _r() * 0.6),
          3 + _r() * 2.5, 0.6, c0, rgb1, _sEmber,
          drag: 2.2, grav: -70, rot: a, align: true);
    }
  }

  /// Dark smoke puffs (normal blend), expanding.
  void _smoke(double x, double y, int n, int rgb,
      {double size = 18, double speed = 40, double life = 0.9, double alpha = 0.55, double grow = 2.0, double jitter = 6}) {
    final c0 = (((alpha * 255).round()) << 24) | (rgb & 0xFFFFFF);
    for (var k = 0; k < n; k++) {
      final a = _r() * 6.28;
      final sp = speed * (0.3 + _r() * 0.7);
      _emit(x + _rs() * jitter, y + _rs() * jitter, math.cos(a) * sp, math.sin(a) * sp - 12, life * (0.7 + _r() * 0.5),
          size * (0.6 + _r() * 0.4), size * grow, c0, rgb & 0xFFFFFF, _sSmoke,
          add: false, drag: 2.5, rot: _r() * 6.28, spin: _rs() * 1.2);
    }
  }

  /// Curling wisps (aligned, slow) — shadow tendrils, mist, souls.
  void _wisps(double x, double y, int n, int rgb,
      {double speed = 60, double life = 0.8, double size = 14, bool add = true, double up = 40, double alpha = 0.8, double jitter = 10}) {
    final c0 = (((alpha * 255).round()) << 24) | (rgb & 0xFFFFFF);
    for (var k = 0; k < n; k++) {
      final a = _r() * 6.28;
      final sp = speed * (0.4 + _r() * 0.6);
      _emit(x + _rs() * jitter, y + _rs() * jitter, math.cos(a) * sp, math.sin(a) * sp - up, life * (0.7 + _r() * 0.5),
          size * (0.7 + _r() * 0.5), size * 1.6, c0, rgb & 0xFFFFFF, _sWisp,
          add: add, drag: 1.8, grav: -up * 0.5, align: true);
    }
  }

  /// Faceted shards (normal blend, spinning).
  void _shards(double x, double y, int n, double speed, int rgb,
      {int spr = _sShard, int? rgb1, double life = 0.5, double size = 8, double dir = 0, double spread = math.pi * 2, double grav = 0}) {
    _burst(x, y, n, speed, rgb,
        rgb1: rgb1, spr: spr, add: false, life: life, size: size, size1: size * 0.5, dir: dir, spread: spread, drag: 3.2, grav: grav);
  }

  /// Flame tongues licking outward / upward (additive, aligned).
  void _flames(double x, double y, int n, double speed,
      {double size = 12, double life = 0.45, double dir = -math.pi / 2, double spread = math.pi * 2}) {
    _burst(x, y, n, speed, _fireHot,
        rgb1: _fireDeep, spr: _sFlame, align: true, life: life, size: size, size1: size * 0.35, dir: dir, spread: spread,
        drag: 3.5, grav: -90);
  }

  /// Molten rock chunks (normal blend, falling).
  void _molten(double x, double y, int n, double speed, {double size = 5}) {
    _burst(x, y, n, speed, 0xFFFFFF, spr: _sMolten, add: false, life: 0.6, size: size, size1: size * 0.6, grav: 260, drag: 2.5);
  }

  /// Ink splats with a violet rim (normal blend), spreading.
  void _ink(double x, double y, int n, double speed, {double size = 8}) {
    _burst(x, y, n, speed, 0xC77DFF, spr: _sInk, add: false, life: 0.55, size: size, size1: size * 1.4, drag: 5);
  }

  /// Petals (pink and white) fluttering out.
  void _petals(double x, double y, int n, double speed, {double size = 5}) {
    _burst(x, y, (n + 1) ~/ 2, speed, 0xF4B8D0, spr: _sPetal, add: false, life: 0.9, size: size, size1: size * 0.7, drag: 3, grav: 30);
    _burst(x, y, n ~/ 2, speed, 0xFFF4F8, spr: _sPetal, add: false, life: 0.9, size: size, size1: size * 0.7, drag: 3, grav: 30);
  }

  int _eff(int type, double x, double y, double dur, int rgb, {double a = 0, double r = 0, double w = 0, double x2 = 0, double y2 = 0}) {
    final i = _enext;
    _enext = (_enext + 1) % _effCap;
    _et[i] = type;
    _ex[i] = x;
    _ey[i] = y;
    _ex2[i] = x2;
    _ey2[i] = y2;
    _ea[i] = a;
    _er[i] = r;
    _ew[i] = w;
    _etime[i] = 0;
    _edur[i] = dur;
    _ecol[i] = rgb & 0xFFFFFF;
    return i;
  }

  // effect types
  static const int _eRing = 1, _eFlash = 2, _eArc = 3, _eCone = 4, _eBeam = 5, _eMeteor = 6, _eScan = 7, _eLine = 8;
  static const int _eSnap = 9, _eGlint = 10, _eDarkRing = 11;
  static const int _eSpikes = 12, _eWave = 13, _eBind = 14, _eSlash = 15, _eSplash = 16;

  void _decal(double x, double y, double size, int spr, double life, {int rgb = 0xFFFFFF, double alpha = 1}) {
    final i = _dnext;
    _dnext = (_dnext + 1) % _decalCap;
    _dx[i] = x;
    _dy[i] = y;
    _ds[i] = size;
    _dr[i] = _r() * 6.28;
    _dlife[i] = life;
    _dmax[i] = life;
    _dspr[i] = spr;
    _dcol[i] = (((alpha * 255).round()) << 24) | (rgb & 0xFFFFFF);
  }

  // -------------------------------------------------------------- update / render
  void update(double dt) {
    shake = shake > 0.05 ? shake * math.exp(-dt * 7) : 0;
    if (shake > 26) shake = 26;
    for (var i = 0; i < _cap; i++) {
      if (_life[i] <= 0) continue;
      _life[i] -= dt;
      final d = math.exp(-_drag[i] * dt);
      _vx[i] *= d;
      _vy[i] = _vy[i] * d + _grav[i] * dt;
      _px[i] += _vx[i] * dt;
      _py[i] += _vy[i] * dt;
      _rot[i] += _spin[i] * dt;
    }
    for (var i = 0; i < _effCap; i++) {
      if (_et[i] == 0) continue;
      _etime[i] += dt;
      if (_etime[i] >= _edur[i]) {
        if (_et[i] == _eMeteor) _meteorImpact(_ex2[i], _ey2[i]);
        _et[i] = 0;
      }
    }
    for (var i = 0; i < _decalCap; i++) {
      if (_dlife[i] > 0) _dlife[i] -= dt;
    }
    for (var i = 0; i < _linCap; i++) {
      if (_lk[i] == 0) continue;
      _lt[i] += dt;
      if (_lt[i] >= _ld[i]) _lk[i] = 0;
    }
  }

  /// Lingering element patch at an impact / footprint.
  void _linger(int spellIndex, double x, double y, double r, double dur) {
    final e = _spellElem(spellIndex);
    if (e < 0) return;
    final i = _lnext;
    _lnext = (_lnext + 1) % _linCap;
    _lk[i] = e + 1;
    _lx[i] = x;
    _ly[i] = y;
    _lr[i] = r;
    _lt[i] = 0;
    _ld[i] = dur;
    _ls[i] = _r() * 100;
  }

  void _renderLinger(Canvas c) {
    for (var i = 0; i < _linCap; i++) {
      final e = _lk[i] - 1;
      if (e < 0) continue;
      final t = _lt[i], dur = _ld[i];
      final k = t / dur;
      final fin = (t / 0.15).clamp(0.0, 1.0);
      final fade = ((1 - k) / 0.35).clamp(0.0, 1.0) * fin;
      final x = _lx[i], y = _ly[i], r = _lr[i], sd = _ls[i];
      final n = (2 + r / 14).clamp(2, 7).toInt();
      switch (e) {
        case 0: // fire: flickering tongues on a glowing scorch
          FxBatch.glow(c, x, y, r * 1.2, 0xC0300C, 0.32 * fade);
          final fs = VfxArt.lingerSprite(0);
          for (var j = 0; j < n; j++) {
            final a = j * 2.39996 + sd;
            final d = j == 0 ? 0.0 : r * (0.3 + 0.45 * ((j * 0.618 + sd) % 1.0));
            final fl = 0.75 + 0.25 * math.sin(t * 14 + j * 2.1 + sd);
            final sc = (0.28 + 0.1 * ((j + 1) % 3)) * (r / 34).clamp(0.6, 1.6) * fade * fl;
            if (sc < 0.02) continue;
            c.save();
            c.translate(x + math.cos(a) * d, y + math.sin(a) * d * 0.8);
            c.scale(sc, sc * (0.9 + 0.2 * math.sin(t * 19 + j)));
            fs.draw(c, _plus);
            c.restore();
          }
          for (var j = 0; j < 3; j++) {
            final ph0 = t * 1.4 + j * 0.33 + sd;
            final ph = ph0 - ph0.floorToDouble();
            FxBatch.glow(c, x + math.sin(j * 2.1 + sd) * r * 0.5, y - ph * 30, 2.4, 0xFFB050, (1 - ph) * fade);
          }
        case 1: // frost: crystals sprouting, mist, glints (melt at the end)
          Fx.soft(c, x, y, r * 1.25, 0xBFE8FF, 0.2 * fade);
          final cs = VfxArt.lingerSprite(1);
          for (var j = 0; j < n; j++) {
            final a = j * 2.39996 + sd;
            final d = j == 0 ? 0.0 : r * (0.35 + 0.4 * ((j * 0.618 + sd) % 1.0));
            final sc = (0.9 + 0.4 * ((j * 0.37 + sd) % 1.0)) * (r / 34).clamp(0.6, 1.5) * fade * math.min(1.0, t / 0.2);
            if (sc < 0.02) continue;
            c.save();
            c.translate(x + math.cos(a) * d, y + math.sin(a) * d * 0.8);
            c.rotate(a * 0.3);
            c.scale(sc);
            cs.draw(c, _normal);
            c.restore();
          }
          final tw = 0.5 + 0.5 * math.sin(t * 6 + sd);
          FxBatch.flare(c, x + r * 0.3, y - r * 0.2, 4 + 3 * tw, 0xF2FCFF, 0.7 * fade * tw, sd);
        case 2: // nature: thorny sprouts, blossoms, rising spores
          Fx.glow(c, x, y, r * 1.1, 0x7C9A52, 0.2 * fade);
          final vs = VfxArt.lingerSprite(2);
          for (var j = 0; j < n; j++) {
            final a = j * 2.39996 + sd;
            final d = r * (0.25 + 0.5 * ((j * 0.618 + sd) % 1.0));
            final sc = (0.85 + 0.3 * ((j * 0.41 + sd) % 1.0)) * (r / 34).clamp(0.6, 1.5) * fade * math.min(1.0, t / 0.25);
            if (sc < 0.02) continue;
            c.save();
            c.translate(x + math.cos(a) * d, y + math.sin(a) * d * 0.8);
            c.rotate(a);
            c.scale(sc);
            vs.draw(c, _normal);
            c.restore();
          }
          for (var j = 0; j < 4; j++) {
            final ph0 = t * 0.7 + j * 0.25 + sd;
            final ph = ph0 - ph0.floorToDouble();
            FxBatch.glow(c, x + math.sin(j * 1.9 + sd + ph * 2) * r * 0.6, y - ph * 26, 2.2, j.isEven ? 0xC8E870 : 0xE0B060,
                (1 - ph) * 0.8 * fade);
          }
        case 3: // void: ink pool, violet cracks, tendrils
          Fx.soft(c, x, y, r * 1.15, 0x07040C, 0.6 * fade);
          final ks = VfxArt.lingerSprite(3);
          final sc = (r / 30).clamp(0.6, 2.4) * (0.7 + 0.3 * fin);
          c.save();
          c.translate(x, y);
          c.rotate(sd);
          c.scale(sc);
          _normal.color = Color.fromRGBO(255, 255, 255, fade);
          ks.draw(c, _normal);
          _normal.color = const Color(0xFFFFFFFF);
          c.restore();
          for (var j = 0; j < 3; j++) {
            final a = j * 2.1 + sd;
            final bx = x + math.cos(a) * r * 0.4, by = y + math.sin(a) * r * 0.35;
            _tmp
              ..reset()
              ..moveTo(bx, by);
            for (var q = 1; q <= 4; q++) {
              _tmp.lineTo(bx + math.sin(t * 3 + q + j) * q * 1.6, by - q * 6 * fade);
            }
            _ns
              ..strokeWidth = 2.4
              ..color = Color(_ac(0.75 * fade, 0x0A0610));
            c.drawPath(_tmp, _ns);
            _as
              ..strokeWidth = 0.8
              ..color = Color(_ac(0.6 * fade, 0xA868F0));
            c.drawPath(_tmp, _as);
          }
        case 4: // runes: glowing rune circle, dust
          Fx.soft(c, x, y, r * 1.1, 0x4A443C, 0.25 * fade);
          final rs = VfxArt.lingerSprite(4);
          final pu = 0.7 + 0.3 * math.sin(t * 5 + sd);
          Fx.glow(c, x, y, r * 0.9, 0x3FE0E8, 0.25 * fade * pu);
          c.save();
          c.translate(x, y);
          c.rotate(sd + t * 0.3);
          c.scale((r / 26).clamp(0.6, 3.0) * (0.8 + 0.2 * fin));
          _normal.color = Color.fromRGBO(255, 255, 255, fade);
          rs.draw(c, _normal);
          _normal.color = const Color(0xFFFFFFFF);
          c.restore();
        case 5: // stars: twinkling star dust and a faint sigil ring
          _as
            ..strokeWidth = 1.2
            ..color = Color(_ac(0.45 * fade, 0x4FD8D0));
          c.drawCircle(Offset(x, y), r * (0.6 + 0.2 * fin), _as);
          for (var j = 0; j < n + 2; j++) {
            final a = j * 2.39996 + sd;
            final d = r * (0.2 + 0.6 * ((j * 0.618 + sd) % 1.0));
            final tw = 0.5 + 0.5 * math.sin(t * 7 + j * 1.7 + sd);
            FxBatch.flare(c, x + math.cos(a) * d, y + math.sin(a) * d * 0.8, 3 + 3 * tw, j.isEven ? 0xEAF2FF : 0xFFE08A,
                fade * (0.3 + 0.7 * tw), a);
          }
        case 6: // glass: shards strewn on the ground, rose glints
          final gs = VfxArt.lingerSprite(6);
          c.save();
          c.translate(x, y);
          c.rotate(sd);
          c.scale((r / 24).clamp(0.6, 2.6));
          _normal.color = Color.fromRGBO(255, 255, 255, fade);
          gs.draw(c, _normal);
          _normal.color = const Color(0xFFFFFFFF);
          c.restore();
          for (var j = 0; j < 3; j++) {
            final a = j * 2.39996 + sd;
            final tw = 0.5 + 0.5 * math.sin(t * 8 + j * 2.3 + sd);
            FxBatch.flare(c, x + math.cos(a) * r * 0.5, y + math.sin(a) * r * 0.4, 3 + 3 * tw, j == 0 ? 0xFFFFFF : 0xF08CC0,
                fade * tw * 0.8, a);
          }
      }
    }
    // the small glows and glints of every patch: one additive draw
    FxBatch.flush(c);
  }

  /// Low graphics quality: no lingering ground effects.
  static bool lowQuality = false;

  /// Benches only: live counts of the pools.
  Map<String, int> debugSizes() {
    var p = 0, e = 0, d = 0, l = 0;
    for (var i = 0; i < _cap; i++) {
      if (_life[i] > 0) p++;
    }
    for (var i = 0; i < _effCap; i++) {
      if (_et[i] != 0) e++;
    }
    for (var i = 0; i < _decalCap; i++) {
      if (_dlife[i] > 0) d++;
    }
    for (var i = 0; i < _linCap; i++) {
      if (_lk[i] != 0) l++;
    }
    return {'vfx.particles': p, 'vfx.effects': e, 'vfx.decals': d, 'vfx.linger': l};
  }

  /// Decals under characters (scorch marks, cracks, frost).
  void renderGround(Canvas c) {
    if (lowQuality) return;
    final atlas = _atlas!;
    var n = 0;
    for (var i = 0; i < _decalCap; i++) {
      if (_dlife[i] <= 0) continue;
      final k = _dlife[i] / _dmax[i];
      final a = (k < 0.3 ? k / 0.3 : 1.0) * ((_dcol[i] >> 24) & 0xff) / 255;
      final s = _ds[i] / _half;
      final sc = math.cos(_dr[i]) * s, ss = math.sin(_dr[i]) * s;
      _xf[n * 4] = sc;
      _xf[n * 4 + 1] = ss;
      _xf[n * 4 + 2] = _dx[i] - sc * _half + ss * _half;
      _xf[n * 4 + 3] = _dy[i] - ss * _half - sc * _half;
      final sp = _dspr[i];
      _rc[n * 4] = sp * _cell;
      _rc[n * 4 + 1] = 0;
      _rc[n * 4 + 2] = sp * _cell + _cell;
      _rc[n * 4 + 3] = _cell;
      _cols[n] = (((a * 255).round().clamp(0, 255)) << 24) | (_dcol[i] & 0xFFFFFF);
      n++;
    }
    if (n > 0) {
      c.drawRawAtlas(atlas, Float32List.sublistView(_xf, 0, n * 4), Float32List.sublistView(_rc, 0, n * 4),
          Int32List.sublistView(_cols, 0, n), BlendMode.modulate, null, _normal);
    }
    _renderLinger(c);
  }

  /// Particles / flashes over everything.
  void renderTop(Canvas c) {
    _renderParticles(c, false);
    _renderEffects(c);
    _renderParticles(c, true);
  }

  void _renderParticles(Canvas c, bool additive) {
    final atlas = _atlas!;
    var n = 0;
    for (var i = 0; i < _cap; i++) {
      if (_life[i] <= 0 || (_add[i] == 1) != additive) continue;
      final k = 1 - _life[i] / _max[i]; // 0..1
      final size = _s0[i] + (_s1[i] - _s0[i]) * k;
      if (size <= 0.1) continue;
      final s = size / _half;
      final rot = _align[i] == 1 ? math.atan2(_vy[i], _vx[i]) : _rot[i];
      final sc = math.cos(rot) * s, ss = math.sin(rot) * s;
      _xf[n * 4] = sc;
      _xf[n * 4 + 1] = ss;
      _xf[n * 4 + 2] = _px[i] - sc * _half + ss * _half;
      _xf[n * 4 + 3] = _py[i] - ss * _half - sc * _half;
      final sp = _spr[i];
      _rc[n * 4] = sp * _cell;
      _rc[n * 4 + 1] = 0;
      _rc[n * 4 + 2] = sp * _cell + _cell;
      _rc[n * 4 + 3] = _cell;
      // colour lerp + fade in/out
      final c0 = _c0[i], c1 = _c1[i];
      final a0 = (c0 >> 24) & 0xff;
      final fade = k < 0.1 ? k / 0.1 : (k > 0.55 ? (1 - k) / 0.45 : 1.0);
      final a = (a0 * fade).round();
      final r = (((c0 >> 16) & 0xff) + ((((c1 >> 16) & 0xff) - ((c0 >> 16) & 0xff)) * k)).round();
      final g = (((c0 >> 8) & 0xff) + ((((c1 >> 8) & 0xff) - ((c0 >> 8) & 0xff)) * k)).round();
      final b = ((c0 & 0xff) + (((c1 & 0xff) - (c0 & 0xff)) * k)).round();
      _cols[n] = (a.clamp(0, 255) << 24) | (r << 16) | (g << 8) | b;
      n++;
    }
    if (n > 0) {
      c.drawRawAtlas(atlas, Float32List.sublistView(_xf, 0, n * 4), Float32List.sublistView(_rc, 0, n * 4),
          Int32List.sublistView(_cols, 0, n), BlendMode.modulate, null, additive ? _plus : _normal);
    }
  }

  static int _ac(double a, int rgb) => ((((a.clamp(0.0, 1.0)) * 255).round()) << 24) | (rgb & 0xFFFFFF);

  void _renderEffects(Canvas c) {
    for (var i = 0; i < _effCap; i++) {
      final t = _et[i];
      if (t == 0) continue;
      final k = (_etime[i] / _edur[i]).clamp(0.0, 1.0);
      final rgb = _ecol[i];
      final x = _ex[i], y = _ey[i];
      switch (t) {
        case _eRing:
          // shock ring: dark refraction wake + faint wide band + thin hot edge
          final e = 1 - (1 - k) * (1 - k) * (1 - k);
          final r = _er[i] * (0.1 + 0.9 * e);
          final fa = (1 - k) * (1 - k);
          final w = _ew[i];
          _ns
            ..strokeWidth = w * 1.2
            ..color = Color(_ac(0.08 * fa, 0x06080C));
          c.drawCircle(Offset(x, y), math.max(1, r - w * 0.9), _ns);
          _as
            ..strokeWidth = w * (1.0 - k * 0.5)
            ..color = Color(_ac(0.13 * fa, rgb));
          c.drawCircle(Offset(x, y), math.max(1, r - w * 0.5), _as);
          _as
            ..strokeWidth = w * 0.08 + 1
            ..color = Color(_ac(0.85 * fa, rgb));
          c.drawCircle(Offset(x, y), r, _as);
          _as
            ..strokeWidth = 0.9
            ..color = Color(_ac(0.7 * fa * fa, 0xFFFFFF));
          c.drawCircle(Offset(x, y), r, _as);
        case _eDarkRing:
          // expanding band of dark smoke (normal blend) with a faint magic edge
          final e = 1 - (1 - k) * (1 - k);
          final r = _er[i] * (0.15 + 0.85 * e);
          final fa = 1 - k;
          _ns
            ..strokeWidth = _ew[i] * (1.4 - k * 0.6)
            ..color = Color(_ac(0.4 * fa, 0x0E0A12));
          c.drawCircle(Offset(x, y), r, _ns);
          _as
            ..strokeWidth = 1.2
            ..color = Color(_ac(0.35 * fa, rgb));
          c.drawCircle(Offset(x, y), r + _ew[i] * 0.5, _as);
        case _eFlash:
          Fx.glow(c, x, y, _er[i] * (0.5 + k * 0.7), rgb, (1 - k) * (1 - k));
          Fx.glow(c, x, y, _er[i] * 0.3 * (1 - k * 0.5), 0xFFFFFF, (1 - k) * (1 - k) * (1 - k));
        case _eArc:
          // sharp tapered crescent sweeping across the swing
          final half = _ew[i] / 2;
          final sweep = (k / 0.3).clamp(0.0, 1.0);
          final fade = k < 0.3 ? 1.0 : (1 - (k - 0.3) / 0.7);
          final a0 = _ea[i] - half;
          final sw = half * 2 * sweep;
          final r = _er[i];
          const nSeg = 14;
          _tmp.reset();
          for (var j = 0; j <= nSeg; j++) {
            final aj = a0 + sw * j / nSeg;
            final px = x + math.cos(aj) * r * 0.96, py = y + math.sin(aj) * r * 0.96;
            if (j == 0) {
              _tmp.moveTo(px, py);
            } else {
              _tmp.lineTo(px, py);
            }
          }
          for (var j = nSeg; j >= 0; j--) {
            final aj = a0 + sw * j / nSeg;
            final u = j / nSeg;
            final th = math.pow(math.sin(math.pi * (0.15 + 0.85 * u)), 0.8).toDouble() * r * 0.17 * (0.4 + 0.6 * u);
            final rr = r * 0.96 - th;
            _tmp.lineTo(x + math.cos(aj) * rr, y + math.sin(aj) * rr);
          }
          _tmp.close();
          _af.color = Color(_ac(0.5 * fade, rgb));
          c.drawPath(_tmp, _af);
          _as
            ..strokeWidth = 1.8
            ..color = Color(_ac(0.95 * fade, 0xFFFFFF));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r * 0.96), a0 + sw * 0.25, sw * 0.75, false, _as);
          _as
            ..strokeWidth = r * 0.12
            ..color = Color(_ac(0.14 * fade, rgb));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r * 0.8), a0, sw, false, _as);
          if (sweep < 1) {
            final ah = a0 + sw;
            Fx.glow(c, x + math.cos(ah) * r * 0.9, y + math.sin(ah) * r * 0.9, r * 0.25, rgb, 0.8);
          }
        case _eCone:
          final half = _ew[i] / 2;
          final r = _er[i] * (0.35 + 0.65 * math.min(1.0, k * 3));
          final fade = 1 - k;
          _tmp
            ..reset()
            ..moveTo(x, y)
            ..arcTo(Rect.fromCircle(center: Offset(x, y), radius: r), _ea[i] - half, half * 2, false)
            ..close();
          _af.color = Color(_ac(0.13 * fade, rgb));
          c.drawPath(_tmp, _af);
          _as
            ..strokeWidth = 1.4
            ..color = Color(_ac(0.85 * fade, 0xE6FBFF));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r), _ea[i] - half, half * 2, false, _as);
          _as
            ..strokeWidth = 1
            ..color = Color(_ac(0.35 * fade, 0xE6FBFF));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r * 0.78), _ea[i] - half * 0.9, half * 1.8, false, _as);
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r * 0.55), _ea[i] - half * 0.8, half * 1.6, false, _as);
        case _eBeam:
          final fade = 1 - k;
          _as
            ..strokeWidth = 12 * fade
            ..color = Color(_ac(0.22 * fade, rgb));
          c.drawLine(Offset(x, y), Offset(_ex2[i], _ey2[i]), _as);
          _as
            ..strokeWidth = 2 * fade + 0.6
            ..color = Color(_ac(0.85 * fade, 0xFFFFFF));
          c.drawLine(Offset(x, y), Offset(_ex2[i], _ey2[i]), _as);
        case _eMeteor:
          final e = k * k;
          final mx = x + (_ex2[i] - x) * e, my = y + (_ey2[i] - y) * e;
          final tx = x + (_ex2[i] - x) * math.max(0, e - 0.3), ty = y + (_ey2[i] - y) * math.max(0, e - 0.3);
          // smoke trail (normal) then fire streak
          _ns
            ..strokeWidth = 14
            ..color = const Color(0x33100C0A);
          c.drawLine(Offset(tx - 4, ty - 6), Offset(mx, my), _ns);
          _as
            ..strokeWidth = 12
            ..color = const Color(0x44E0501A);
          c.drawLine(Offset(tx, ty), Offset(mx, my), _as);
          _as
            ..strokeWidth = 3
            ..color = const Color(0xCCFFC070);
          c.drawLine(Offset(tx, ty), Offset(mx, my), _as);
          Fx.glow(c, mx, my, 24, 0xE0501A, 0.85);
          Fx.glow(c, mx, my, 8, 0xFFFFFF, 1);
          // target indicator (thin)
          _as
            ..strokeWidth = 1.4
            ..color = Color(_ac(k * 0.8, 0xFF5A2A));
          c.drawCircle(Offset(_ex2[i], _ey2[i]), 28 * (1 - k * 0.5), _as);
        case _eScan:
          for (var w = 0; w < 3; w++) {
            final kk = k - w * 0.12;
            if (kk <= 0 || kk >= 1) continue;
            final r = _er[i] * (1 - (1 - kk) * (1 - kk));
            final fade = 1 - kk;
            _as
              ..strokeWidth = 8 * fade + 2
              ..color = Color(_ac(0.2 * fade, rgb));
            c.drawCircle(Offset(x, y), r, _as);
            _as
              ..strokeWidth = 1.3
              ..color = Color(_ac(0.9 * fade, _tealPale));
            c.drawCircle(Offset(x, y), r, _as);
            if (w == 0) {
              for (var q = 0; q < 24; q++) {
                final a = q / 24 * math.pi * 2;
                final l = q.isEven ? 7.0 : 3.5;
                c.drawLine(Offset(x + math.cos(a) * (r - l), y + math.sin(a) * (r - l)),
                    Offset(x + math.cos(a) * (r + l), y + math.sin(a) * (r + l)), _as);
              }
            }
          }
        case _eLine:
          // runic shockwave along a direction
          final len = _er[i];
          final head = len * math.min(1.0, k * 2.2);
          final fade = 1 - k;
          final ca = math.cos(_ea[i]), sa = math.sin(_ea[i]);
          _as
            ..strokeWidth = 26 * fade
            ..color = Color(_ac(0.2 * fade, rgb));
          c.drawLine(Offset(x, y), Offset(x + ca * head, y + sa * head), _as);
          _as
            ..strokeWidth = 2.4 * fade + 0.6
            ..color = Color(_ac(0.9 * fade, _tealPale));
          c.drawLine(Offset(x, y), Offset(x + ca * head, y + sa * head), _as);
          Fx.glow(c, x + ca * head, y + sa * head, 34, rgb, fade * 0.9);
          Fx.flare(c, x + ca * head, y + sa * head, 18, 0xFFFFFF, fade * 0.8, _ea[i]);
        case _eSnap:
          // dark jaws / claws snapping shut toward the centre
          final close = math.min(1.0, k / 0.28);
          final ce = close * close;
          final fade = k < 0.5 ? 1.0 : (1 - (k - 0.5) / 0.5);
          final r = _er[i];
          for (var q = 0; q < 6; q++) {
            final a = q / 6 * math.pi * 2 + _ea[i];
            final r0 = r * (1.25 - 0.55 * ce);
            final r1 = r * (0.85 - 0.75 * ce);
            final bx = x + math.cos(a) * r0, by = y + math.sin(a) * r0;
            final tx = x + math.cos(a + 0.55) * r1, ty = y + math.sin(a + 0.55) * r1;
            final cx = x + math.cos(a + 0.42) * (r0 + r1) * 0.62, cy = y + math.sin(a + 0.42) * (r0 + r1) * 0.62;
            final wdt = r * 0.12;
            _tmp
              ..reset()
              ..moveTo(bx - math.sin(a) * wdt, by + math.cos(a) * wdt)
              ..quadraticBezierTo(cx, cy, tx, ty)
              ..quadraticBezierTo(cx - math.cos(a) * wdt, cy - math.sin(a) * wdt, bx + math.sin(a) * wdt, by - math.cos(a) * wdt)
              ..close();
            _nf.color = Color(_ac(0.85 * fade, 0x1A0E16));
            c.drawPath(_tmp, _nf);
            _as
              ..strokeWidth = 1.2
              ..color = Color(_ac(0.85 * fade, rgb));
            c.drawPath(_tmp, _as);
          }
          // chain ring
          _as
            ..strokeWidth = 1.6
            ..color = Color(_ac(0.7 * fade, _roseLight));
          c.drawCircle(Offset(x, y), r * (1.1 - 0.5 * ce), _as);
          if (close >= 1) Fx.glow(c, x, y, r * 0.7, rgb, 0.7 * fade);
        case _eGlint:
          Fx.flare(c, x, y, _er[i] * (1 - k * 0.4), rgb, (1 - k) * (k < 0.15 ? k / 0.15 : 1), _ea[i] + k * 1.2);
        case _eSpikes:
          // clumps of dark thorny wood spikes erupting from the ground, then sinking
          final grow = math.min(1.0, k / 0.1);
          final sink = k > 0.6 ? 1 - (k - 0.6) / 0.4 : 1.0;
          final sc = (1 - (1 - grow) * (1 - grow)) * sink;
          if (sc <= 0.01) break;
          final r = _er[i];
          for (var g = 0; g < 7; g++) {
            final hg = VfxArt._hash(g * 5.13 + _ea[i]);
            final ag = _ea[i] + g * 2.39996;
            final dg = g == 0 ? 0.0 : r * (0.3 + 0.55 * hg);
            final gx = x + math.cos(ag) * dg, gy = y + math.sin(ag) * dg;
            for (var q = 0; q < 4; q++) {
              final h2 = VfxArt._hash(g * 11.7 + q * 3.1 + _ea[i]);
              final da = ag + (q - 1.5) * 0.7 + (h2 - 0.5) * 0.5;
              final len = (14 + 16 * h2) * sc;
              final hw = (2.6 + 1.6 * h2) * sc;
              final ux = math.cos(da), uy = math.sin(da);
              final bx = gx + ux * 3, by = gy + uy * 3;
              for (var pass = 0; pass < 2; pass++) {
                final ox = pass == 0 ? 3.0 * sc : 0.0, oy = pass == 0 ? 4.0 * sc : 0.0;
                _tmp
                  ..reset()
                  ..moveTo(bx - uy * hw + ox, by + ux * hw + oy)
                  ..lineTo(bx + ux * len + ox, by + uy * len + oy)
                  ..lineTo(bx + uy * hw + ox, by - ux * hw + oy)
                  ..close();
                _nf.color = Color(pass == 0 ? _ac(0.4, 0x05080A) : _ac(1, q.isEven ? 0x2E2216 : 0x3C2C1C));
                c.drawPath(_tmp, _nf);
              }
              // lit edge on the light side + tiny barb
              final lit = (-uy * kLightX + ux * kLightY) > 0 ? 1.0 : -1.0;
              _ns
                ..strokeWidth = 1
                ..color = Color(_ac(0.75, 0xB89A70));
              c.drawLine(Offset(bx - uy * hw * lit, by + ux * hw * lit), Offset(bx + ux * len * 0.95, by + uy * len * 0.95), _ns);
            }
            Fx.glow(c, gx, gy, 10 * sc, _sap, 0.55 * sink);
          }
        case _eWave:
          // ground-slam rune wave travelling outward inside a cone
          final half = _ew[i] / 2;
          final e = 1 - (1 - k) * (1 - k);
          final front = _er[i] * (0.12 + 0.88 * e);
          final fade = 1 - k;
          final rect = Rect.fromCircle(center: Offset(x, y), radius: front);
          _ns
            ..strokeWidth = 26 * fade + 4
            ..color = Color(_ac(0.22 * fade, 0x1A140E));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: math.max(1, front - 12)), _ea[i] - half, half * 2, false, _ns);
          _as
            ..strokeWidth = 18 * fade + 2
            ..color = Color(_ac(0.2 * fade, rgb));
          c.drawArc(rect, _ea[i] - half, half * 2, false, _as);
          _as
            ..strokeWidth = 1.8
            ..color = Color(_ac(0.95 * fade, _tealPale));
          c.drawArc(rect, _ea[i] - half, half * 2, false, _as);
          _as
            ..strokeWidth = 1
            ..color = Color(_ac(0.45 * fade, rgb));
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: front * 0.7), _ea[i] - half * 0.9, half * 1.8, false, _as);
          c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: front * 0.45), _ea[i] - half * 0.8, half * 1.6, false, _as);
          // rune ticks on the front
          _as
            ..strokeWidth = 1.4
            ..color = Color(_ac(0.8 * fade, _tealPale));
          for (var q = -3; q <= 3; q++) {
            final a = _ea[i] + q * half / 3.5;
            final ca = math.cos(a), sa = math.sin(a);
            c.drawLine(Offset(x + ca * (front - 7), y + sa * (front - 7)), Offset(x + ca * (front + 3), y + sa * (front + 3)), _as);
          }
        case _eBind:
          // chain loops snapping tight around the target point
          final close = math.min(1.0, k / 0.22);
          final ce = 1 - (1 - close) * (1 - close);
          final fade = k < 0.55 ? 1.0 : (1 - (k - 0.55) / 0.45);
          final r = _er[i];
          for (var j = 0; j < 3; j++) {
            final rr = r * (1.7 - 1.0 * ce) + j * 4.5;
            final rot = _ea[i] + j * 0.7 + k * 2.2 * (j.isEven ? 1 : -1);
            _as
              ..strokeWidth = 2.2 - j * 0.4
              ..color = Color(_ac((0.85 - j * 0.2) * fade, j == 1 ? _starTeal : 0xDDE8F0));
            final rect = Rect.fromCircle(center: Offset(x, y), radius: rr);
            for (var q = 0; q < 10; q++) {
              c.drawArc(rect, rot + q * math.pi / 5, 0.42, false, _as);
            }
          }
          if (close >= 1) Fx.glow(c, x, y, r * 0.9, _starTeal, 0.5 * fade);
        case _eSlash:
          // quick crossing slash glint
          final e = 1 - (1 - k) * (1 - k);
          final len = _er[i] * (0.3 + 0.7 * e);
          final fade = (1 - k) * (1 - k);
          for (var q = 0; q < 2; q++) {
            final a = _ea[i] + (q == 0 ? 0.6 : -0.75);
            final ca = math.cos(a), sa = math.sin(a);
            _as
              ..strokeWidth = 5 * fade + 1
              ..color = Color(_ac(0.3 * fade, rgb));
            c.drawLine(Offset(x - ca * len, y - sa * len), Offset(x + ca * len, y + sa * len), _as);
            _as
              ..strokeWidth = 1.2
              ..color = Color(_ac(0.95 * fade, 0xF4E8FF));
            c.drawLine(Offset(x - ca * len * 0.85, y - sa * len * 0.85), Offset(x + ca * len * 0.85, y + sa * len * 0.85), _as);
          }
          Fx.glow(c, x, y, _er[i] * 0.6, rgb, 0.6 * fade);
        case _eSplash:
          // element impact silhouette: pops out, then fades
          final e = 1 - (1 - k) * (1 - k);
          final sp = VfxArt.splashSprite(_ew[i].round());
          final fade = math.pow(1 - k, 1.5).toDouble();
          c.save();
          c.translate(x, y);
          c.rotate(_ea[i] + k * 0.3);
          c.scale(_er[i] / 40 * (0.45 + 0.55 * e));
          _normal.color = Color.fromRGBO(255, 255, 255, fade);
          sp.draw(c, _normal);
          _normal.color = const Color(0xFFFFFFFF);
          c.restore();
      }
    }
  }

  /// Element impact splash (silhouette that reads at a glance).
  void _splash(int spellIndex, double x, double y, double r, [double dur = 0.38]) {
    final e = _spellElem(spellIndex);
    if (e < 0) return;
    _eff(_eSplash, x, y, dur, 0xFFFFFF, r: r, w: e.toDouble(), a: _r() * 6.28);
  }

  // -------------------------------------------------------------- events
  void onCast(int spellIndex, double x, double y, double angle, double tx, double ty) {
    final id = _sid(spellIndex);
    final def = _sdef(spellIndex);
    final g = _spellGlow(spellIndex);
    final ca = math.cos(angle), sa = math.sin(angle);
    final mx = x + ca * 46, my = y + sa * 46;
    _castLinger(spellIndex, id, def, x, y, ca, sa, tx, ty);
    switch (id) {
      case 'fireball':
        _eff(_eFlash, mx, my, 0.16, _fireMid, r: 30);
        _flames(mx, my, 3, 140, size: 9, dir: angle, spread: 1.2, life: 0.3);
        _sparks(mx, my, 6, 260, _fireHot, rgb1: _fireDeep, dir: angle, spread: 1.0);
        _embers(mx, my, 4, 0xFFB050, speed: 60, life: 0.6);
        _smoke(mx, my, 1, _smokeDark, size: 10, alpha: 0.4);
      case 'ice_shard':
        _eff(_eFlash, mx, my, 0.16, _iceMid, r: 26);
        _shards(mx, my, 4, 200, 0xFFFFFF, rgb1: _iceMid, dir: angle, spread: 1.0, size: 5, life: 0.3);
        _smoke(mx, my, 1, 0xBFE8FF, size: 12, alpha: 0.18, speed: 30);
      case 'thorn':
        _eff(_eFlash, mx, my, 0.14, _sap, r: 22);
        _sparks(mx, my, 4, 200, _sap, dir: angle, spread: 1.0, size: 7);
        _burst(mx, my, 2, 90, 0xFFFFFF, spr: _sLeaf, add: false, life: 0.5, size: 5, drag: 4);
      case 'astral_arrow':
        _eff(_eGlint, mx, my, 0.22, _star, r: 18, a: angle);
        _sparks(mx, my, 5, 260, _star, rgb1: _starTeal, dir: angle, spread: 0.8);
      case 'mark':
        _eff(_eFlash, mx, my, 0.2, _magenta, r: 34);
        _wisps(mx, my, 4, _violet, speed: 60, life: 0.5, size: 10, up: 10);
      case 'frost_tomb':
        _eff(_eFlash, mx, my, 0.22, _iceMid, r: 46);
        _eff(_eRing, mx, my, 0.3, _iceMid, r: 44, w: 6);
        _shards(mx, my, 8, 220, 0xFFFFFF, rgb1: _iceMid, dir: angle, spread: 1.6, size: 6, life: 0.35);
        _smoke(mx, my, 2, 0xBFE8FF, size: 16, alpha: 0.2, speed: 40);
      case 'roots':
        _eff(_eFlash, mx, my, 0.2, _sap, r: 30);
        _burst(mx, my, 4, 160, 0xFFFFFF, spr: _sDebris, add: false, life: 0.4, size: 4, grav: 200, dir: angle, spread: 1.2);
        _sparks(mx, my, 4, 160, _sap, dir: angle, spread: 1.4, size: 7);
      case 'zenith_arrow':
        _eff(_eFlash, mx, my, 0.3, _starTeal, r: 60);
        _eff(_eRing, mx, my, 0.4, _starTeal, r: 70, w: 10);
        _eff(_eGlint, mx, my, 0.4, 0xFFFFFF, r: 46, a: angle);
        _sparks(mx, my, 14, 360, _star, rgb1: _starTeal, dir: angle, spread: 1.2, size: 12);
        shake += 5;
      case 'glass_dagger':
        _eff(_eGlint, mx, my, 0.2, _roseLight, r: 12, a: angle + 0.4);
        _shards(mx, my, 3, 160, _silver, rgb1: _roseLight, spr: _sGlass, dir: angle, spread: 0.9, size: 3.5, life: 0.25);
        _sparks(mx, my, 3, 220, 0xFFE8F2, rgb1: _rose, dir: angle, spread: 0.6, size: 6);
      case 'mirage':
        // afterimage puff at the caster: rose smoke + glass shards
        _eff(_eFlash, x, y, 0.25, _rose, r: 56);
        _eff(_eRing, x, y, 0.4, _roseLight, r: 52, w: 7);
        _smoke(x, y, 8, 0x4A3448, size: 22, speed: 70, alpha: 0.5, life: 0.8);
        _wisps(x, y, 6, _rose, speed: 80, life: 0.6, size: 12, up: 20, alpha: 0.6);
        _shards(x, y, 10, 220, _silver, rgb1: _roseLight, spr: _sGlass, size: 5, life: 0.5);
        for (var k = 0; k < 3; k++) {
          _eff(_eGlint, x + _rs() * 22, y + _rs() * 22, 0.3 + _r() * 0.15, _roseLight, r: 10 + _r() * 6, a: _r() * 3);
        }
      case 'shadow_trap':
        // hand glint only: never reveal the trap position
        _eff(_eGlint, mx, my, 0.22, _rose, r: 10, a: angle);
        _wisps(mx, my, 2, _rose, speed: 30, life: 0.4, size: 7, up: 10, alpha: 0.5);
      case 'smoke_veil':
        final r = def?.radius ?? 270;
        _eff(_eFlash, mx, my, 0.2, _violet, r: 30);
        _eff(_eDarkRing, tx, ty, 0.7, _violet, r: r * 0.95, w: 46);
        _eff(_eFlash, tx, ty, 0.35, _voidViolet, r: r * 0.5);
        for (var k = 0; k < 22; k++) {
          final a = _r() * 6.28;
          final sp = r * (0.6 + _r() * 1.0);
          _emit(tx + _rs() * 30, ty + _rs() * 30, math.cos(a) * sp, math.sin(a) * sp, 1.3 + _r() * 0.6, 36 + _r() * 30, 90,
              0xC0141018, 0x241C2C, _sSmoke,
              add: false, drag: 2.4, rot: _r() * 6.28, spin: _rs() * 0.8);
        }
        _wisps(tx, ty, 10, _ashGrey, speed: r * 0.8, life: 1.1, size: 26, up: 0, alpha: 0.6, jitter: 30, add: false);
        _wisps(tx, ty, 6, _violet, speed: r * 0.7, life: 0.9, size: 20, up: 0, alpha: 0.25, jitter: 30);
        _wisps(tx, ty, 3, _rose, speed: r * 0.4, life: 0.8, size: 14, up: 0, alpha: 0.25, jitter: 20);
        shake += 3;
      case 'flame_dash':
        _eff(_eRing, x, y, 0.3, _fireMid, r: 46, w: 7);
        _flames(x, y, 6, 160, size: 12, dir: angle + math.pi, spread: 2.0);
        _sparks(x, y, 10, 260, _fireHot, rgb1: _fireDeep, dir: angle + math.pi, spread: 2.0);
        _embers(x, y, 6, 0xFFB050);
        _smoke(x, y, 3, _smokeDark, size: 16, alpha: 0.5);
      case 'runic_charge':
        _eff(_eRing, x, y, 0.32, _teal, r: 52, w: 8);
        _burst(x, y, 6, 180, _teal, spr: _sRune, life: 0.5, size: 8, spread: 2.4, dir: angle + math.pi);
        _smoke(x, y, 4, 0x4A443C, size: 18, alpha: 0.4);
      case 'tumble':
        _smoke(x, y, 5, 0x5A5248, size: 15, alpha: 0.4);
        _sparks(x, y, 5, 180, _star, rgb1: _starTeal, dir: angle + math.pi, spread: 2.0, size: 8);
      case 'frost_cone':
        final range = def?.range ?? 390;
        final ang = def?.angle ?? 1.2;
        _eff(_eCone, x, y, 0.45, _iceMid, a: angle, r: range, w: ang);
        for (var k = 0; k < 22; k++) {
          final a = angle + _rs() * ang / 2;
          final sp = range * (1.2 + _r() * 1.2);
          _emit(x + ca * 30, y + sa * 30, math.cos(a) * sp, math.sin(a) * sp, 0.4 + _r() * 0.2, k.isEven ? 7 + _r() * 4 : 9, 2,
              0xFFFFFFFF, _iceMid, k.isEven ? _sShard : _sStreak,
              add: k.isOdd, drag: 3, align: true);
        }
        _smoke(x + ca * 120, y + sa * 120, 6, 0xBFE8FF, size: 26, speed: 120, alpha: 0.2);
      case 'shadow_blade':
      case 'hammer_swing':
      case 'claw':
        final range = def?.range ?? 90;
        final ang = def?.angle ?? (110 * math.pi / 180);
        final col = id == 'hammer_swing' ? _teal : (id == 'claw' ? 0xE8C878 : _violet);
        _eff(_eArc, x, y, id == 'hammer_swing' ? 0.32 : 0.24, col, a: angle, r: range, w: ang);
        final hx = x + ca * range * 0.75, hy = y + sa * range * 0.75;
        if (id == 'hammer_swing') {
          _burst(hx, hy, 5, 140, col, spr: _sRune, life: 0.4, size: 7);
          _smoke(hx, hy, 3, 0x4A443C, size: 16, alpha: 0.35);
        } else if (id == 'claw') {
          _sparks(hx, hy, 6, 220, 0xFFF0C8, rgb1: 0xE8C878, dir: angle, spread: 1.6, size: 9);
        } else {
          _sparks(hx, hy, 6, 220, 0xE8C8FF, rgb1: _violet, dir: angle, spread: 1.6, size: 9);
          _wisps(hx, hy, 2, _violet, speed: 40, life: 0.4, size: 9, up: 6, alpha: 0.5);
        }
      case 'volley':
        _eff(_eGlint, mx, my, 0.22, _star, r: 22, a: angle);
        final n = def?.count ?? 5;
        final ang = def?.angle ?? 0.77;
        for (var k = 0; k < n; k++) {
          final a = angle - ang / 2 + ang * (n == 1 ? 0.5 : k / (n - 1));
          _emit(mx, my, math.cos(a) * 460, math.sin(a) * 460, 0.2, 12, 3, 0xFFEAF2FF, _starTeal, _sStreak, align: true, drag: 1);
        }
      case 'shadow_step':
        _ink(x, y, 5, 130);
        _ink(tx, ty, 4, 110);
        _smoke(x, y, 6, _voidViolet, size: 20, alpha: 0.7);
        _wisps(x, y, 5, _violet, speed: 60, life: 0.5, size: 12, up: 20);
        _eff(_eBeam, x, y, 0.28, _violet, x2: tx, y2: ty);
        _smoke(tx, ty, 5, _voidViolet, size: 18, alpha: 0.65);
        _eff(_eRing, tx, ty, 0.3, _magenta, r: 40, w: 6);
      case 'veil':
        _ink(x, y, 6, 150, size: 9);
        _smoke(x, y, 10, _voidViolet, size: 24, speed: 70, alpha: 0.7);
        _wisps(x, y, 8, _violet, speed: 70, life: 0.7, size: 14, up: 30);
        _eff(_eRing, x, y, 0.45, _violet, r: 60, w: 7);
      case 'wild_form':
        onTransform(x, y);
      case 'bulwark':
        _eff(_eRing, x, y, 0.4, _teal, r: 64, w: 10);
        _eff(_eFlash, x, y, 0.3, _teal, r: 56);
        _burst(x, y, 8, 150, _teal, spr: _sRune, life: 0.6, size: 8);
      case 'ice_wall':
        _eff(_eFlash, tx, ty, 0.3, _iceMid, r: 56);
        _shards(tx, ty, 14, 220, 0xFFFFFF, rgb1: _iceMid, size: 7, life: 0.45);
        _smoke(tx, ty, 4, 0xBFE8FF, size: 24, speed: 80, alpha: 0.2);
        _decal(tx, ty, 70, _sFrost, 3, alpha: 0.45);
      case 'nova':
      case 'meteor_rain':
      case 'earthquake':
      case 'bloom':
      case 'brambles':
        if (id == 'bloom') {
          _petals(tx, ty, 12, 170, size: 5.5);
          _burst(tx, ty, 6, 120, 0xFFFFFF, spr: _sLeaf, add: false, life: 0.8, size: 5, drag: 3);
        } else if (id == 'nova' || id == 'meteor_rain') {
          _flames(mx, my, 4, 120, size: 10, dir: angle, spread: 1.4, life: 0.3);
        }
        _eff(_eFlash, mx, my, 0.22, g, r: 32);
        _eff(_eGlint, tx, ty, 0.35, g, r: 18);
        _sparks(mx, my, 4, 160, g, dir: angle, spread: 1.2, size: 7);
      case 'ember_orb':
        _eff(_eFlash, mx, my, 0.25, 0xE0501A, r: 46);
        _flames(mx, my, 5, 160, size: 12, dir: angle, spread: 1.6);
        _eff(_eFlash, mx, my, 0.14, _fireHot, r: 20);
        _embers(mx, my, 12, 0xFFB050, speed: 120, jitter: 10);
        _sparks(mx, my, 8, 260, _fireHot, rgb1: _fireDeep, dir: angle, spread: 1.6, size: 9);
        _smoke(mx, my, 3, _smokeDark, size: 16, alpha: 0.5);
      case 'frost_lance':
        _eff(_eFlash, mx, my, 0.2, _iceMid, r: 34);
        _eff(_eGlint, mx + ca * 18, my + sa * 18, 0.28, 0xFFFFFF, r: 22, a: angle);
        _shards(mx, my, 6, 240, 0xFFFFFF, rgb1: _iceMid, dir: angle, spread: 0.9, size: 6, life: 0.35);
        _smoke(mx, my, 2, 0xBFE8FF, size: 16, alpha: 0.2, speed: 50);
      case 'void_kunai':
        _eff(_eGlint, mx, my, 0.2, _violet, r: 14, a: angle + 0.5);
        _sparks(mx, my, 4, 300, 0xE8D0FF, rgb1: _violet, dir: angle, spread: 0.6, size: 8);
        _wisps(mx, my, 2, _violet, speed: 30, life: 0.35, size: 8, up: 6, alpha: 0.5);
      case 'binding_arrow':
        _eff(_eGlint, mx, my, 0.24, _star, r: 20, a: angle);
        _sparks(mx, my, 6, 280, _star, rgb1: _starTeal, dir: angle, spread: 0.8);
        _burst(mx, my, 3, 120, 0xCFE8E8, rgb1: 0x4A6A6A, spr: _sChain, add: false, life: 0.35, size: 4, dir: angle, spread: 1.2);
      case 'shockwave':
        final range = def?.range ?? 300;
        final ang = def?.angle ?? (80 * math.pi / 180);
        _eff(_eWave, x, y, 0.5, _teal, a: angle, r: range, w: ang);
        _eff(_eRing, x + ca * 24, y + sa * 24, 0.3, _teal, r: 48, w: 10);
        _eff(_eFlash, x + ca * 30, y + sa * 30, 0.22, _teal, r: 40);
        for (var k = 0; k < 14; k++) {
          final a = angle + _rs() * ang / 2;
          final sp = range * (1.6 + _r() * 1.4);
          final ok = k.isEven;
          _emit(x + ca * 24, y + sa * 24, math.cos(a) * sp, math.sin(a) * sp, 0.45 + _r() * 0.2, ok ? 22 + _r() * 10 : 7, ok ? 44 : 2,
              ok ? 0x804A443C : 0xFF3FE0E8, ok ? 0x4A443C : 0x1A6A78, ok ? _sSmoke : _sRune,
              add: !ok, drag: 3.2, rot: _r() * 6.28, spin: _rs());
        }
        _burst(x + ca * 40, y + sa * 40, 8, range * 2.4, 0xFFFFFF, spr: _sDebris, add: false, life: 0.5, size: 5, grav: 260,
            dir: angle, spread: ang);
        for (var k = 1; k <= 3; k++) {
          final d = range * k / 3.6;
          _decal(x + ca * d, y + sa * d, 22 + k * 6.0, _sCrack, 3, alpha: 0.5);
        }
        shake += 7;
      case 'glass_step':
        // rose afterimage at the start, glass shards strewn along the path
        var ex = tx, ey = ty;
        if ((ex - x).abs() + (ey - y).abs() < 1) {
          final rg0 = def?.range ?? 280;
          ex = x + ca * rg0;
          ey = y + sa * rg0;
        }
        _eff(_eFlash, x, y, 0.22, _rose, r: 40);
        _smoke(x, y, 4, 0x4A3448, size: 18, speed: 40, alpha: 0.45);
        _wisps(x, y, 4, _rose, speed: 50, life: 0.5, size: 12, up: 10, alpha: 0.55);
        _eff(_eBeam, x, y, 0.22, _rose, x2: ex, y2: ey);
        for (var k = 0; k <= 6; k++) {
          final u = k / 6;
          final px = x + (ex - x) * u, py = y + (ey - y) * u;
          _shards(px, py, 2, 90, _silver, rgb1: _roseLight, spr: _sGlass, size: 4, life: 0.6);
          if (k.isOdd) _eff(_eGlint, px + _rs() * 8, py + _rs() * 8, 0.3 + _r() * 0.2, k == 3 ? 0xFFFFFF : _roseLight, r: 9, a: _r() * 3);
        }
      default:
        _eff(_eFlash, mx, my, 0.2, g, r: 28);
        _sparks(mx, my, 6, 180, g, dir: angle, spread: 1.4);
    }
  }

  /// Lingering ground marks left by instant / self spells at cast time.
  void _castLinger(int si, String id, SpellDef? def, double x, double y, double ca, double sa, double tx, double ty) {
    final range = def?.range ?? 100;
    switch (id) {
      case 'shadow_blade':
      case 'hammer_swing':
      case 'claw':
        _linger(si, x + ca * range * 0.7, y + sa * range * 0.7, 26, 1.4);
        _splash(si, x + ca * range * 0.75, y + sa * range * 0.75, 24, 0.3);
      case 'frost_cone':
      case 'shockwave':
        for (var k = 1; k <= 3; k++) {
          final d = range * (0.1 + k * 0.25);
          _linger(si, x + ca * d, y + sa * d, 22 + k * 10.0, 2.5);
        }
      case 'shadow_step':
        _linger(si, x, y, 30, 2);
        _linger(si, tx, ty, 26, 2);
      case 'veil':
        _linger(si, x, y, 36, 2.4);
      case 'bulwark':
        _linger(si, x, y, 40, 2.5);
      case 'ice_wall':
        _linger(si, tx, ty, 50, 3);
      case 'bloom':
        _linger(si, tx, ty, (def?.radius ?? 120) * 0.6, 2.5);
      case 'mirage':
        _linger(si, x, y, 30, 2);
      case 'wild_form':
        _linger(si, x, y, 40, 2);
      default:
    }
  }

  void onHit(int spellIndex, double x, double y) {
    final id = _sid(spellIndex);
    final g = _spellGlow(spellIndex);
    final ult = _isUlt(spellIndex);
    _linger(spellIndex, x, y, ult ? 48 : 22, ult ? 3 : 1.5);
    _splash(spellIndex, x, y, ult ? 72 : 30, ult ? 0.5 : 0.38);
    if (ult) {
      _eff(_eRing, x, y, 0.45, g, r: 90, w: 16);
      shake += 6;
    }
    switch (id) {
      case 'ember_orb':
        _eff(_eFlash, x, y, 0.24, 0xE0501A, r: 50);
        _eff(_eRing, x, y, 0.3, _fireMid, r: 46, w: 8);
        _sparks(x, y, 12, 320, _fireHot, rgb1: _fireDeep, size: 10);
        _embers(x, y, 10, 0xFFB050, speed: 110, jitter: 12);
        _flames(x, y, 8, 200, size: 14);
        _molten(x, y, 4, 180);
        _smoke(x, y, 4, _smokeDark, size: 18, alpha: 0.55);
        _decal(x, y, 34, _sScorch, 3.5, alpha: 0.65);
      case 'fireball':
      case 'flame_dash':
      case 'meteor_rain':
        _eff(_eFlash, x, y, 0.2, _fireMid, r: 34);
        _flames(x, y, 6, 160, size: 11);
        _sparks(x, y, 10, 300, _fireHot, rgb1: _fireDeep, size: 9);
        _embers(x, y, 6, 0xFFB050);
        _smoke(x, y, 3, _smokeDark, size: 14, alpha: 0.5);
        _decal(x, y, 26, _sScorch, 3, alpha: 0.6);
      case 'ice_shard':
      case 'frost_tomb':
      case 'frost_cone':
        _eff(_eFlash, x, y, 0.18, _iceMid, r: 30);
        _shards(x, y, 9, 220, 0xFFFFFF, rgb1: _iceMid, size: 6, life: 0.4);
        _eff(_eGlint, x, y, 0.25, _iceHot, r: 14, a: _r() * 3);
        _smoke(x, y, 2, 0xBFE8FF, size: 14, alpha: 0.2, speed: 40);
        _decal(x, y, 24, _sFrost, 2, alpha: 0.35);
      case 'frost_lance':
        // ice shatter + short stun flash
        _eff(_eFlash, x, y, 0.2, _iceMid, r: 40);
        _eff(_eFlash, x, y, 0.12, 0xFFFFFF, r: 26);
        _eff(_eRing, x, y, 0.28, 0xE6FBFF, r: 38, w: 6);
        _shards(x, y, 14, 260, 0xFFFFFF, rgb1: _iceMid, size: 7, life: 0.45);
        for (var k = 0; k < 3; k++) {
          _eff(_eGlint, x + _rs() * 16, y - 10 + _rs() * 10, 0.3 + _r() * 0.15, 0xFFF4C8, r: 10 + _r() * 6, a: _r() * 3);
        }
        _smoke(x, y, 3, 0xBFE8FF, size: 16, alpha: 0.22, speed: 50);
        _decal(x, y, 30, _sFrost, 2.5, alpha: 0.4);
        shake += 2;
      case 'void_kunai':
        _eff(_eSlash, x, y, 0.24, _violet, r: 36, a: _r() * 3);
        _ink(x, y, 3, 150, size: 6.5);
        _decal(x, y, 18, _sCrack, 2, rgb: 0x2A1440, alpha: 0.6);
        _sparks(x, y, 6, 260, 0xF0C8FF, rgb1: _violet, size: 8);
        _wisps(x, y, 2, _violet, speed: 40, life: 0.4, size: 9, up: 8, alpha: 0.5);
      case 'binding_arrow':
        _eff(_eBind, x, y, 0.6, _starTeal, r: 26, a: _r() * 3);
        _eff(_eGlint, x, y, 0.25, _star, r: 18, a: _r() * 3);
        _sparks(x, y, 6, 220, _star, rgb1: _starTeal, size: 8);
        _burst(x, y, 4, 140, 0xCFE8E8, rgb1: 0x4A6A6A, spr: _sChain, add: false, life: 0.4, size: 5);
      case 'brambles':
      case 'thorn':
      case 'roots':
        _eff(_eFlash, x, y, 0.16, _sap, r: 26);
        _burst(x, y, 5, 180, 0xFFFFFF, spr: _sThorn, add: false, life: 0.45, size: 5, drag: 4, grav: 120);
        _sparks(x, y, 5, 170, _sap, size: 7);
        _burst(x, y, 3, 120, 0xFFFFFF, spr: _sLeaf, add: false, life: 0.6, size: 5, drag: 4);
        _petals(x, y, 2, 100, size: 4);
      case 'hammer_swing':
      case 'earthquake':
      case 'shockwave':
        _eff(_eFlash, x, y, 0.2, _teal, r: 36);
        _burst(x, y, 7, 220, 0xFFFFFF, spr: _sDebris, add: false, life: 0.5, size: 5, grav: 260);
        _sparks(x, y, 7, 240, _tealPale, rgb1: _teal, size: 9);
        shake += 3;
      case 'shadow_blade':
      case 'mark':
        _eff(_eFlash, x, y, 0.18, _magenta, r: 30);
        _ink(x, y, 4, 170);
        _sparks(x, y, 8, 240, 0xF0C8FF, rgb1: _violet, size: 9);
        _wisps(x, y, 3, _violet, speed: 50, life: 0.45, size: 10, up: 12, alpha: 0.6);
      case 'claw':
        _eff(_eFlash, x, y, 0.18, 0xE8C878, r: 30);
        _sparks(x, y, 8, 240, 0xFFF0C8, rgb1: 0xE8C878, size: 9);
      case 'astral_arrow':
      case 'volley':
      case 'zenith_arrow':
        _eff(_eFlash, x, y, 0.18, _starTeal, r: id == 'zenith_arrow' ? 50 : 28);
        _eff(_eGlint, x, y, 0.25, _star, r: id == 'zenith_arrow' ? 30 : 16, a: _r() * 3);
        _sparks(x, y, 8, 260, _star, rgb1: _starTeal, size: 9);
      case 'glass_dagger':
        _glassShatter(x, y, 0.8);
      default:
        _eff(_eFlash, x, y, 0.18, g, r: 30);
        _sparks(x, y, 9, 240, g, size: 9);
    }
  }

  void _glassShatter(double x, double y, double s) {
    _eff(_eFlash, x, y, 0.14, _rose, r: 24 * s);
    _eff(_eGlint, x, y, 0.25, 0xFFFFFF, r: 14 * s, a: _r() * 3);
    _shards(x, y, (7 * s).round() + 2, 230, _silver, rgb1: _roseLight, spr: _sGlass, size: 4.5 * s, life: 0.4);
    _sparks(x, y, (5 * s).round() + 1, 220, 0xFFE8F2, rgb1: _rose, size: 7);
  }

  void onProjectileEnd(int spellIndex, double x, double y) {
    final id = _sid(spellIndex);
    final g = _spellGlow(spellIndex);
    _linger(spellIndex, x, y, 18, 1.2);
    _splash(spellIndex, x, y, 20, 0.3);
    switch (id) {
      case 'fireball':
        _eff(_eFlash, x, y, 0.16, _fireMid, r: 26);
        _flames(x, y, 3, 100, size: 8);
        _sparks(x, y, 6, 200, _fireHot, rgb1: _fireDeep, size: 7);
        _embers(x, y, 3, 0xFFB050, speed: 60);
        _smoke(x, y, 2, _smokeDark, size: 12, alpha: 0.45);
        _decal(x, y, 20, _sScorch, 2.5, alpha: 0.5);
      case 'ice_shard':
      case 'frost_tomb':
        _eff(_eFlash, x, y, 0.14, _iceMid, r: 22);
        _shards(x, y, 6, 160, 0xFFFFFF, rgb1: _iceMid, size: 5, life: 0.35);
      case 'thorn':
      case 'roots':
        _burst(x, y, 4, 130, 0xFFFFFF, spr: _sThorn, add: false, life: 0.4, size: 4, drag: 4, grav: 120);
        _sparks(x, y, 3, 120, _sap, size: 6);
      case 'glass_dagger':
        _glassShatter(x, y, 0.6);
      case 'ember_orb':
        _eff(_eFlash, x, y, 0.22, 0xE0501A, r: 40);
        _embers(x, y, 8, 0xFFB050, speed: 80, jitter: 12);
        _sparks(x, y, 6, 200, _fireHot, rgb1: _fireDeep, size: 8);
        _smoke(x, y, 4, _smokeDark, size: 18, alpha: 0.5);
        _decal(x, y, 30, _sScorch, 3, alpha: 0.55);
      case 'frost_lance':
        _eff(_eFlash, x, y, 0.16, _iceMid, r: 26);
        _shards(x, y, 8, 180, 0xFFFFFF, rgb1: _iceMid, size: 5, life: 0.4);
        _smoke(x, y, 2, 0xBFE8FF, size: 14, alpha: 0.18, speed: 40);
      case 'void_kunai':
        _eff(_eGlint, x, y, 0.2, _violet, r: 10, a: _r() * 3);
        _sparks(x, y, 3, 160, 0xE8D0FF, rgb1: _violet, size: 6);
      case 'binding_arrow':
      case 'astral_arrow':
      case 'volley':
      case 'zenith_arrow':
        _eff(_eGlint, x, y, 0.22, _star, r: 12, a: _r() * 3);
        _sparks(x, y, 4, 160, _star, rgb1: _starTeal, size: 7);
      default:
        _eff(_eFlash, x, y, 0.14, g, r: 22);
        _sparks(x, y, 5, 160, g, size: 7);
    }
  }

  void onExplosion(int spellIndex, double x, double y, double radius) {
    final id = _sid(spellIndex);
    _linger(spellIndex, x, y, radius * 0.55, 3.0);
    _splash(spellIndex, x, y, radius * 0.75, 0.5);
    switch (id) {
      case 'earthquake':
        _eff(_eRing, x, y, 0.55, _teal, r: radius * 1.05, w: 22);
        _eff(_eRing, x, y, 0.8, 0x6A5E50, r: radius * 1.2, w: 10);
        _eff(_eFlash, x, y, 0.35, _teal, r: radius * 0.7);
        _decal(x, y, radius * 0.8, _sCrack, 4, alpha: 0.6);
        _burst(x, y, 20, radius * 3, 0xFFFFFF, spr: _sDebris, add: false, life: 0.6, size: 7, grav: 300);
        _burst(x, y, 10, radius * 2, _teal, spr: _sRune, life: 0.6, size: 9);
        _sparks(x, y, 12, radius * 3.5, _tealPale, rgb1: _teal, size: 11);
        for (var k = 0; k < 10; k++) {
          final a = k / 10 * 6.28;
          _smoke(x + math.cos(a) * radius * 0.8, y + math.sin(a) * radius * 0.8, 1, 0x4A443C, size: 26, alpha: 0.45);
        }
        shake += 14;
      case 'brambles':
        // thorny vines and dark wood spikes erupting, sap glints, churned earth
        _eff(_eSpikes, x, y, 1.1, _sap, r: radius, a: _r() * 6.28);
        _eff(_eFlash, x, y, 0.25, _sap, r: radius * 0.7);
        _eff(_eRing, x, y, 0.4, 0x8A7048, r: radius * 1.02, w: 12);
        _decal(x, y, radius * 0.95, _sBramble, 3.5, alpha: 0.85);
        _burst(x, y, 10, radius * 2.6, 0xFFFFFF, spr: _sThorn, add: false, life: 0.5, size: 4.5, drag: 4, grav: 160);
        _petals(x, y, 8, radius * 1.8, size: 5);
        _burst(x, y, 10, radius * 2, 0xFFFFFF, spr: _sDebris, add: false, life: 0.5, size: 4.5, grav: 260, rgb1: 0x6A5A44);
        _burst(x, y, 6, radius * 1.6, 0xFFFFFF, spr: _sLeaf, add: false, life: 0.8, size: 5, drag: 3);
        _sparks(x, y, 10, radius * 2.4, 0xFFE0A0, rgb1: _sap, size: 8);
        for (var k = 0; k < 6; k++) {
          final a = k / 6 * 6.28;
          _smoke(x + math.cos(a) * radius * 0.5, y + math.sin(a) * radius * 0.5, 1, 0x3A2E22, size: 22, alpha: 0.45);
        }
        shake += 5;
      case 'mirage':
        // the double shatters: rose / silver glass + short flash + smoke
        _eff(_eFlash, x, y, 0.22, _rose, r: radius * 0.8);
        _eff(_eRing, x, y, 0.4, _roseLight, r: radius, w: 12);
        _shards(x, y, 12, radius * 3.2, _silver, rgb1: 0x8A8496, spr: _sGlass, size: 7, life: 0.6, grav: 40);
        _shards(x, y, 10, radius * 2.6, _roseLight, rgb1: _rose, spr: _sGlass, size: 6, life: 0.55, grav: 40);
        _sparks(x, y, 10, radius * 3.5, 0xFFE8F2, rgb1: _rose, size: 10);
        for (var k = 0; k < 5; k++) {
          _eff(_eGlint, x + _rs() * radius * 0.6, y + _rs() * radius * 0.6, 0.3 + _r() * 0.2, k.isEven ? 0xFFFFFF : _roseLight,
              r: 10 + _r() * 10, a: _r() * 3);
        }
        _smoke(x, y, 6, 0x4A3448, size: 24, speed: radius * 0.8, alpha: 0.45);
        _wisps(x, y, 5, _rose, speed: radius, life: 0.6, size: 14, up: 10, alpha: 0.5);
        shake += 3;
      case 'shadow_trap':
        // dark rose jaws snapping shut + flash
        _eff(_eSnap, x, y, 0.55, _rose, r: radius, a: _r() * 6.28);
        _eff(_eFlash, x, y, 0.25, _rose, r: radius * 0.9);
        _burst(x, y, 8, radius * 2.4, 0x6A5A74, rgb1: 0x2A2230, spr: _sChain, add: false, life: 0.5, size: 7, drag: 4);
        _sparks(x, y, 10, radius * 3, _roseLight, rgb1: _rose, size: 9);
        _smoke(x, y, 4, _voidViolet, size: 20, alpha: 0.55, speed: 40);
        _decal(x, y, radius * 0.7, _sCrack, 3, rgb: 0x3A1828, alpha: 0.5);
        shake += 4;
      default:
        final g = _spellGlow(spellIndex);
        final fire = id == 'nova' || id == 'meteor_rain' || id == '';
        final core = fire ? _fireMid : g;
        _eff(_eRing, x, y, 0.45, core, r: radius * 1.05, w: 22);
        _eff(_eFlash, x, y, 0.4, fire ? 0xE0501A : g, r: radius * 0.9);
        _eff(_eFlash, x, y, 0.18, fire ? _fireHot : 0xFFFFFF, r: radius * 0.45);
        _decal(x, y, radius * 0.85, _sScorch, 4.5, alpha: 0.75);
        _sparks(x, y, 20, radius * 4, fire ? _fireHot : 0xFFFFFF, rgb1: fire ? _fireDeep : g, size: 13, life: 0.4);
        if (fire) {
          _embers(x, y, 16, 0xFFB050, speed: radius * 2, jitter: radius * 0.3);
          _flames(x, y, 16, radius * 2.2, size: 18, life: 0.5);
          _molten(x, y, 6, radius * 2.4, size: 6);
        }
        _burst(x, y, 6, radius * 2.5, 0xFFFFFF, spr: _sDebris, add: false, life: 0.5, size: 5, grav: 280);
        for (var k = 0; k < 8; k++) {
          final a = k / 8 * 6.28;
          _smoke(x + math.cos(a) * radius * 0.55, y + math.sin(a) * radius * 0.55, 1, _smokeDark, size: 28, alpha: 0.55);
        }
        shake += 10;
    }
  }

  void onMeteor(double x, double y) {
    _eff(_eMeteor, x - 140, y - 300, 0.32, _fireMid, x2: x, y2: y);
  }

  void _meteorImpact(double x, double y) {
    _linger(Spells.meteorRain.index, x, y, 34, 2.5);
    _splash(Spells.meteorRain.index, x, y, 46, 0.42);
    _eff(_eRing, x, y, 0.38, _fireMid, r: 70, w: 14);
    _eff(_eFlash, x, y, 0.28, 0xE0501A, r: 66);
    _eff(_eFlash, x, y, 0.14, _fireHot, r: 30);
    _decal(x, y, 50, _sScorch, 3.5, alpha: 0.8);
    _sparks(x, y, 12, 320, _fireHot, rgb1: _fireDeep, size: 11);
    _embers(x, y, 8, 0xFFB050, speed: 120);
    _flames(x, y, 8, 220, size: 15);
    _molten(x, y, 5, 240, size: 5.5);
    _smoke(x, y, 4, _smokeDark, size: 22, alpha: 0.55);
    shake += 6;
  }

  void onDeath(double x, double y, int heroIndex) {
    final hi = heroIndex.clamp(0, Heroes.all.length - 1);
    final g = hi < _heroGlow.length ? _heroGlow[hi] : Heroes.byIndex(hi).glowColor & 0xFFFFFF;
    _eff(_eRing, x, y, 0.6, g, r: 80, w: 12);
    _eff(_eFlash, x, y, 0.45, g, r: 64);
    _sparks(x, y, 14, 260, 0xFFFFFF, rgb1: g, size: 10);
    _smoke(x, y, 8, 0x120E14, size: 24, alpha: 0.65);
    // the soul rises
    _wisps(x, y, 8, g, speed: 40, life: 1.2, size: 16, up: 70, alpha: 0.7, jitter: 14);
    _embers(x, y, 8, g, rgb1: g, speed: 50, life: 1.2, jitter: 14);
    _decal(x, y, 40, _sScorch, 4, alpha: 0.5);
    shake += 4;
  }

  static const List<int> _rarityRgb = [0xD8DCE4, 0x4A9AFF, 0xB070FF];

  void onPickup(double x, double y, int rarity) {
    final col = _rarityRgb[rarity.clamp(0, 2)];
    _eff(_eRing, x, y, 0.35, col, r: 40, w: 6);
    _eff(_eGlint, x, y - 6, 0.35, 0xFFFFFF, r: 18 + rarity * 6);
    _sparks(x, y, 6 + rarity * 3, 160, 0xFFFFFF, rgb1: col, grav: -160, size: 8);
    _embers(x, y, 4 + rarity * 2, col, rgb1: col, speed: 40, life: 0.8);
  }

  void onHeal(double x, double y) {
    _eff(_eRing, x, y, 0.5, 0x8AD070, r: 42, w: 5);
    for (var k = 0; k < 9; k++) {
      _emit(x + _rs() * 22, y + _rs() * 16, _rs() * 8, -50 - _r() * 40, 0.8 + _r() * 0.4, k.isEven ? 4 : 7, 1,
          k.isEven ? 0xFFF2E6A0 : 0xFFB8F08A, 0x4FA040, k.isEven ? _sEmber : _sGlint,
          drag: 1, align: k.isEven);
    }
  }

  void onDashStep(int spellIndex, double x, double y, double angle) {
    final id = _sid(spellIndex);
    final back = angle + math.pi;
    if (id != 'shadow_step' && _r() < 0.3) _linger(spellIndex, x, y, id == 'flame_dash' ? 22 : 16, 1.6);
    switch (id) {
      case 'flame_dash':
        _emit(x + _rs() * 10, y + _rs() * 10, math.cos(back) * 60 + _rs() * 40, math.sin(back) * 60 + _rs() * 40 - 20,
            0.4 + _r() * 0.2, 4, 0.8, 0xFFFFC060, _fireDeep, _sEmber,
            drag: 2, grav: -60, align: true);
        if (_r() < 0.5) {
          _emit(x + _rs() * 8, y + _rs() * 8, math.cos(back) * 90, math.sin(back) * 90, 0.25, 10, 3, 0xFFFFE6A8, _fireMid, _sStreak,
              drag: 3, align: true);
        }
        if (_r() < 0.3) _smoke(x, y, 1, _smokeDark, size: 12, alpha: 0.35);
      case 'runic_charge':
        _emit(x + _rs() * 14, y + _rs() * 14, math.cos(back) * 80, math.sin(back) * 80, 0.4, 8, 2, 0xFF3FE0E8, 0x1A6A78, _sRune,
            drag: 3, rot: _r() * 6.28);
        if (_r() < 0.5) _smoke(x, y, 1, 0x4A443C, size: 14, alpha: 0.35);
      case 'tumble':
        if (_r() < 0.6) _smoke(x, y, 1, 0x5A5248, size: 12, alpha: 0.35);
        _emit(x, y, math.cos(back) * 50, math.sin(back) * 50, 0.25, 14, 4, 0xAAEAF2FF, _starTeal, _sStreak, drag: 3, rot: angle);
      case 'shadow_step':
        _emit(x + _rs() * 10, y + _rs() * 10, math.cos(back) * 40, math.sin(back) * 40 - 10, 0.45, 12, 18, 0xAAA868F0, _voidViolet,
            _sWisp,
            drag: 2, align: true);
      case 'glass_step':
      case 'mirage':
        // rose afterimage wisp + glass shards left along the path
        _emit(x + _rs() * 10, y + _rs() * 10, math.cos(back) * 40, math.sin(back) * 40 - 8, 0.45, 13, 20, 0x99E05A9A, 0x4A3448, _sWisp,
            drag: 2, align: true);
        _emit(x + _rs() * 12, y + _rs() * 12, _rs() * 50, _rs() * 50, 0.55 + _r() * 0.2, 4 + _r() * 2, 2, 0xFFE2DEEA, _roseLight, _sGlass,
            add: false, drag: 3, rot: _r() * 6.28, spin: _rs() * 8);
        if (_r() < 0.25) _eff(_eGlint, x + _rs() * 10, y + _rs() * 10, 0.3, _roseLight, r: 8, a: _r() * 3);
      default:
        final g = _spellGlow(spellIndex);
        _emit(x + _rs() * 8, y + _rs() * 8, math.cos(back) * 70, math.sin(back) * 70, 0.3, 9, 2, 0xFF000000 | g, g, _sStreak,
            align: true);
    }
  }

  void onChestOpen(double x, double y) {
    _eff(_eRing, x, y, 0.5, _teal, r: 56, w: 8);
    _eff(_eFlash, x, y - 10, 0.45, 0x8AF0F0, r: 54);
    _eff(_eGlint, x, y - 14, 0.5, 0xFFF0C8, r: 26);
    _sparks(x, y, 10, 220, 0xFFE8B0, rgb1: 0xC89040, grav: -140, size: 9);
    _burst(x, y, 6, 120, _teal, spr: _sRune, life: 0.8, size: 8, grav: -80);
    _embers(x, y, 6, 0xFFD890, rgb1: 0xC89040, speed: 50);
  }

  void onRevive(double x, double y) {
    _eff(_eRing, x, y, 0.6, 0x8AE0A0, r: 60, w: 10);
    _eff(_eFlash, x, y, 0.5, 0xE6FFE8, r: 52);
    for (var k = 0; k < 12; k++) {
      final a = k / 12 * 6.28;
      _emit(x + math.cos(a) * 28, y + math.sin(a) * 28, 0, -100 - _r() * 40, 0.8, 10, 2, 0xFFFFFFFF, 0x8AE0A0, _sStreak,
          drag: 1.5, align: true);
    }
    _embers(x, y, 8, 0xE6FFE8, rgb1: 0x8AE0A0, speed: 40, life: 1.0, jitter: 20);
  }

  // ---------------------------------------------------------------- gameplay hooks
  void onIgnite(double x, double y) {
    _eff(_eRing, x, y, 0.4, _fireMid, r: 68, w: 14);
    _eff(_eFlash, x, y, 0.32, 0xE0501A, r: 60);
    _eff(_eFlash, x, y, 0.16, _fireHot, r: 28);
    _sparks(x, y, 16, 340, _fireHot, rgb1: _fireDeep, size: 11);
    _embers(x, y, 12, 0xFFB050, speed: 110);
    _smoke(x, y, 5, _smokeDark, size: 22, alpha: 0.6);
    _decal(x, y, 46, _sScorch, 3.5, alpha: 0.7);
    shake += 5;
  }

  void onFreeze(double x, double y) {
    _eff(_eRing, x, y, 0.45, _iceMid, r: 62, w: 10);
    _eff(_eFlash, x, y, 0.32, 0xE6FBFF, r: 52);
    _shards(x, y, 16, 240, 0xFFFFFF, rgb1: _iceMid, size: 8, life: 0.55);
    for (var k = 0; k < 3; k++) {
      _eff(_eGlint, x + _rs() * 20, y + _rs() * 20, 0.35 + _r() * 0.2, _iceHot, r: 12 + _r() * 8, a: _r() * 3);
    }
    _smoke(x, y, 4, 0xBFE8FF, size: 22, alpha: 0.22, speed: 60);
    _decal(x, y, 60, _sFrost, 3.5, alpha: 0.55);
  }

  void onWallShatter(double x1, double y1, double x2, double y2) {
    final dx = x2 - x1, dy = y2 - y1;
    final n = math.max(3, (math.sqrt(dx * dx + dy * dy) / 40).round());
    for (var k = 0; k <= n; k++) {
      final u = k / n;
      final x = x1 + dx * u, y = y1 + dy * u;
      _shards(x, y, 6, 260, 0xFFFFFF, rgb1: _iceMid, size: 8, life: 0.6);
      _eff(_eFlash, x, y, 0.28, _iceMid, r: 36);
      if (k.isEven) _decal(x, y, 40, _sFrost, 2.5, alpha: 0.4);
    }
    _smoke((x1 + x2) / 2, (y1 + y2) / 2, 6, 0xBFE8FF, size: 26, speed: 90, alpha: 0.22);
    shake += 6;
  }

  void onScan(double x, double y, double radius) {
    _eff(_eScan, x, y, 1.3, _teal, r: radius);
    _eff(_eFlash, x, y, 0.45, _teal, r: 70);
    _burst(x, y, 10, 120, _teal, spr: _sRune, life: 0.9, size: 8, grav: -40);
  }

  void onMarkDetonate(double x, double y) {
    _eff(_eRing, x, y, 0.4, _magenta, r: 70, w: 14);
    _eff(_eRing, x, y, 0.55, _violet, r: 46, w: 6);
    _eff(_eFlash, x, y, 0.32, 0xF08AC4, r: 60);
    _sparks(x, y, 14, 320, 0xFFD0EA, rgb1: _magenta, size: 11);
    _ink(x, y, 8, 220, size: 10);
    _decal(x, y, 46, _sCrack, 3, rgb: 0x2A1440, alpha: 0.7);
    _wisps(x, y, 6, _violet, speed: 90, life: 0.6, size: 14, up: 10);
    _smoke(x, y, 3, _voidViolet, size: 20, alpha: 0.5);
    shake += 5;
  }

  void onRuneStrike(double x, double y, double angle) {
    _eff(_eLine, x, y, 0.5, _teal, a: angle, r: 220);
    _eff(_eRing, x, y, 0.4, _teal, r: 66, w: 12);
    final ca = math.cos(angle), sa = math.sin(angle);
    for (var k = 1; k <= 5; k++) {
      final px = x + ca * k * 42, py = y + sa * k * 42;
      _decal(px, py, 30 + k * 2, _sCrack, 3, alpha: 0.5);
      _burst(px, py, 2, 120, _teal, spr: _sRune, life: 0.5, size: 7);
      _burst(px, py, 3, 160, 0xFFFFFF, spr: _sDebris, add: false, life: 0.45, size: 4.5, grav: 260);
      _sparks(px, py, 2, 200, _tealPale, rgb1: _teal, size: 8);
    }
    shake += 9;
  }

  void onTransform(double x, double y) {
    _eff(_eRing, x, y, 0.55, 0xB8C870, r: 80, w: 14);
    _eff(_eRing, x, y, 0.7, 0xE8C878, r: 54, w: 6);
    _eff(_eFlash, x, y, 0.45, 0xD8C070, r: 72);
    _burst(x, y, 12, 220, 0xFFFFFF, spr: _sLeaf, add: false, life: 0.9, size: 7, drag: 3);
    _wisps(x, y, 8, 0xE8C878, speed: 90, life: 0.8, size: 16, up: 30, alpha: 0.6);
    _sparks(x, y, 10, 260, 0xFFF0C8, rgb1: 0xE8C878, size: 10);
    shake += 3;
  }

  void onBlockProjectile(double x, double y) {
    _eff(_eFlash, x, y, 0.18, _teal, r: 32);
    _eff(_eRing, x, y, 0.25, _tealPale, r: 26, w: 5);
    _sparks(x, y, 10, 260, _tealPale, rgb1: _teal, size: 9);
  }

  void onEchoPickup(double x, double y, int heroIndex) {
    final hi = heroIndex.clamp(0, Heroes.all.length - 1);
    final g = hi < _heroGlow.length ? _heroGlow[hi] : Heroes.byIndex(hi).glowColor & 0xFFFFFF;
    _eff(_eRing, x, y, 0.6, g, r: 88, w: 12);
    _eff(_eRing, x, y, 0.8, 0x7FE8F0, r: 60, w: 5);
    _eff(_eFlash, x, y, 0.45, g, r: 72);
    _eff(_eGlint, x, y, 0.5, 0xFFFFFF, r: 30);
    for (var k = 0; k < 16; k++) {
      final a = k / 16 * 6.28;
      _emit(x + math.cos(a) * 40, y + math.sin(a) * 40, -math.sin(a) * 130 - math.cos(a) * 60, math.cos(a) * 130 - math.sin(a) * 60,
          0.7, 9, 2, 0xFFFFFFFF, g, _sStreak,
          drag: 2, align: true);
    }
    _wisps(x, y, 6, 0x7FE8F0, speed: 40, life: 0.9, size: 14, up: 50, alpha: 0.6);
    _burst(x, y, 6, 100, g, spr: _sRune, life: 0.8, size: 8, grav: -60);
    shake += 3;
  }
}
