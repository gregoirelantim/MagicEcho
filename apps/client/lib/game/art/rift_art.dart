// 5v5 terrain (Wild Rift readability): wide paved lanes with curbs, a water
// river with banks, packed-earth jungle trails and clearings, paved base
// plazas, and the walls as raised rock-and-forest masses (union of the
// obstacles) whose trees never spill over the walkable ground.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:game_core/game_core.dart';

import 'art_kit.dart';
import 'env_art.dart';

class RiftArt {
  final GameMap map;
  late final double laneW, riverW, trailW, clearR, plazaR;
  late final List<Path> _lanes;
  late final Path? _river;
  late final Path _trails;
  late final List<Offset> _riverEnds;

  /// Base plaza centres.
  late final List<Offset> _plazas;

  /// Grass tufts along the lane curbs: (position, variant).
  final List<(Offset, int)> _tufts = [];

  /// Wall masses per cell (obstacles touching the cell, inflated).
  static const double _cell = 1024;
  final Map<int, Path> _wallCells = {};
  final Map<int, List<Obstacle>> _cellObs = {};

  RiftArt(this.map) {
    final size = map.width;
    laneW = MobaConfig.laneHalfWidth * 2 * size * 0.9;
    riverW = MobaConfig.riverHalfWidth * 2 * size * 0.92;
    trailW = MobaConfig.pathHalfWidth * 2 * size * 0.78;
    clearR = MobaConfig.campClearing * size * 0.92;
    plazaR = 0.115 * size * 0.92;
    _lanes = [
      for (final l in map.lanes)
        () {
          final p = Path()..moveTo(l[0], l[1]);
          for (var i = 2; i + 1 < l.length; i += 2) {
            p.lineTo(l[i], l[i + 1]);
          }
          return p;
        }()
    ];
    _plazas = [
      for (final b in map.bases)
        Offset(b.x + (b.x < size / 2 ? 1 : -1) * size * 0.035, b.y + (b.y < map.height / 2 ? 1 : -1) * map.height * 0.035)
    ];
    // grass tufts spilling over both curbs (not inside the base plazas)
    final rng = math.Random(11);
    for (final l in map.lanes) {
      for (var i = 0; i + 3 < l.length; i += 2) {
        final ax = l[i], ay = l[i + 1], bx = l[i + 2], by = l[i + 3];
        final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
        if (len < 1) continue;
        final dx = (bx - ax) / len, dy = (by - ay) / len;
        for (var d = 20.0; d < len; d += 34 + rng.nextDouble() * 40) {
          final side = rng.nextBool() ? 1.0 : -1.0;
          final off = laneW / 2 + (rng.nextDouble() * 22 - 8);
          final cx = ax + dx * d - dy * off * side, cy = ay + dy * d + dx * off * side;
          final o = Offset(cx, cy);
          if (_plazas.any((pz) => (pz - o).distance < plazaR + 20)) continue;
          _tufts.add((o, rng.nextInt(_tuftVariants)));
        }
      }
    }
    final paths = map.paths;
    if (paths.isNotEmpty && paths[0].length >= 4) {
      final r = paths[0];
      _riverEnds = [Offset(r[0], r[1]), Offset(r[r.length - 2], r[r.length - 1])];
      _river = Path()
        ..moveTo(r[0], r[1])
        ..lineTo(r[r.length - 2], r[r.length - 1]);
    } else {
      _riverEnds = const [];
      _river = null;
    }
    _trails = Path();
    for (var i = 1; i < paths.length; i++) {
      final p = paths[i];
      _trails.moveTo(p[0], p[1]);
      for (var k = 2; k + 1 < p.length; k += 2) {
        _trails.lineTo(p[k], p[k + 1]);
      }
    }
    // obstacles per wall cell
    final cols = (size / _cell).ceil();
    for (final o in map.obstacles) {
      if (o.style != ObstacleStyle.tree && o.style != ObstacleStyle.rock) continue;
      final rr = o.r * 1.12 + 40;
      final c0 = ((o.x - rr) / _cell).floor(), c1 = ((o.x + rr) / _cell).floor();
      final r0 = ((o.y - rr) / _cell).floor(), r1 = ((o.y + rr) / _cell).floor();
      for (var cy = r0; cy <= r1; cy++) {
        for (var cx = c0; cx <= c1; cx++) {
          if (cx < 0 || cy < 0 || cx >= cols || cy >= cols) continue;
          (_cellObs[cy * cols + cx] ??= []).add(o);
        }
      }
    }
    for (final e in _cellObs.entries) {
      final p = Path();
      for (final o in e.value) {
        p.addOval(Rect.fromCircle(center: Offset(o.x, o.y), radius: o.r * 1.12));
      }
      _wallCells[e.key] = p;
    }
  }

  final Paint _f = Paint()..isAntiAlias = true;
  final Paint _sp = Paint()..filterQuality = FilterQuality.low;
  late final Paint _paveStroke = _texPaint(_paveImg ??= _bake(_paving, 3));
  late final Paint _paveFill = _texPaint(_paveImg ??= _bake(_paving, 3), stroke: false);
  late final Paint _dirtStroke = _texPaint(_dirtImg ??= _bake(_dirt, 5));
  late final Paint _dirtFill = _texPaint(_dirtImg ??= _bake(_dirt, 5), stroke: false);

  // ------------------------------------------------------------ textures
  // Seamless world-aligned tiles, baked once and used as image shaders.

  static const double _tu = 256; // tile size, world units
  static const double _tr = 2; // texture pixels per world unit
  static Image? _paveImg, _dirtImg;

  static Image _bake(void Function(Canvas c, math.Random r) f, int seed) {
    final rec = PictureRecorder();
    final c = Canvas(rec)..scale(_tr);
    f(c, math.Random(seed));
    final pic = rec.endRecording();
    final img = pic.toImageSync((_tu * _tr).round(), (_tu * _tr).round());
    pic.dispose();
    return img;
  }

  static Paint _texPaint(Image img, {bool stroke = true}) => Paint()
    ..isAntiAlias = true
    ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..filterQuality = FilterQuality.low
    ..shader = ImageShader(img, TileMode.repeated, TileMode.repeated,
        Float64List.fromList([1 / _tr, 0, 0, 0, 0, 1 / _tr, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));

  /// Calls [f] at (x, y) and at its wrapped copies when it touches an edge.
  static void _wrap(double x, double y, double r, void Function(double x, double y) f) {
    for (final ox in [0.0, if (x - r < 0) _tu, if (x + r > _tu) -_tu]) {
      for (final oy in [0.0, if (y - r < 0) _tu, if (y + r > _tu) -_tu]) {
        f(x + ox, y + oy);
      }
    }
  }

  /// Sandstone flagstones: staggered rows, bevelled slabs, cracks, moss.
  static void _paving(Canvas c, math.Random r) {
    const u = _tu, rows = 4, rh = u / rows;
    final p = Paint()..isAntiAlias = true;
    final st = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    p.color = const Color(0xFF8F8166);
    c.drawRect(const Rect.fromLTWH(0, 0, u, u), p);
    for (var row = 0; row < rows; row++) {
      final n = 4 + r.nextInt(2);
      final ws = [for (var i = 0; i < n; i++) 0.7 + r.nextDouble() * 0.6];
      final sum = ws.fold<double>(0, (a, b) => a + b);
      var x = r.nextDouble() * u;
      final y = row * rh;
      for (final w0 in ws) {
        final w = w0 / sum * u;
        var col = Color.lerp(const Color(0xFFB4A584), const Color(0xFFC2B391), r.nextDouble())!;
        if (r.nextDouble() < 0.15) col = Color.lerp(col, const Color(0xFFA49576), 0.5)!;
        final j = [for (var i = 0; i < 8; i++) r.nextDouble() * 3 - 1.5];
        for (final ox in const [0.0, -u, u]) {
          final x0 = x + ox;
          if (x0 > u || x0 + w < 0) continue;
          final tl = Offset(x0 + 1.3 + j[0] * 0.6, y + 1.3 + j[1] * 0.6), tr = Offset(x0 + w - 1.3 + j[2] * 0.6, y + 1.3 + j[3] * 0.6);
          final br = Offset(x0 + w - 1.3 + j[4] * 0.6, y + rh - 1.3 + j[5] * 0.6), bl = Offset(x0 + 1.3 + j[6] * 0.6, y + rh - 1.3 + j[7] * 0.6);
          final slab = Path()
            ..moveTo(tl.dx, tl.dy)
            ..lineTo(tr.dx, tr.dy)
            ..lineTo(br.dx, br.dy)
            ..lineTo(bl.dx, bl.dy)
            ..close();
          p.color = col;
          c.drawPath(slab, p);
          // soft centre light, bevel edges
          p.color = const Color(0x0EFFFFFF);
          c.drawOval(Rect.fromLTRB(tl.dx + w * 0.15, tl.dy + rh * 0.12, br.dx - w * 0.2, br.dy - rh * 0.25), p);
          st
            ..strokeWidth = 1.2
            ..color = const Color(0x28FFF6E2);
          c.drawLine(bl, tl, st);
          c.drawLine(tl, tr, st);
          st.color = const Color(0x221A1208);
          c.drawLine(tr, br, st);
          c.drawLine(br, bl, st);
        }
        x += w;
      }
    }
    // cracks
    st
      ..strokeWidth = 0.9
      ..color = const Color(0x44201810);
    for (var i = 0; i < 9; i++) {
      var x = r.nextDouble() * u, y = r.nextDouble() * u;
      var a = r.nextDouble() * math.pi * 2;
      final path = Path()..moveTo(x, y);
      for (var k = 0; k < 3; k++) {
        a += r.nextDouble() * 1.2 - 0.6;
        final l = 4 + r.nextDouble() * 8;
        x += math.cos(a) * l;
        y += math.sin(a) * l;
        path.lineTo(x, y);
      }
      c.drawPath(path, st);
    }
    // speckles and moss in the joints
    for (var i = 0; i < 420; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 0.4 + r.nextDouble() * 1.1;
      p.color = r.nextBool() ? const Color(0x18000000) : const Color(0x16FFFFFF);
      _wrap(x, y, rad, (x, y) => c.drawCircle(Offset(x, y), rad, p));
    }
    for (var i = 0; i < 26; i++) {
      final x = r.nextDouble() * u, y = (r.nextInt(rows) * rh) + r.nextDouble() * 2 - 1, rad = 1 + r.nextDouble() * 1.8;
      p.color = const Color(0x505C7A38);
      _wrap(x, y, rad, (x, y) => c.drawCircle(Offset(x, y), rad, p));
    }
  }

  /// Packed earth: mottled, with pebbles lit from the top-left.
  static void _dirt(Canvas c, math.Random r) {
    const u = _tu;
    final p = Paint()..isAntiAlias = true;
    p.color = const Color(0xFF6C5A40);
    c.drawRect(const Rect.fromLTWH(0, 0, u, u), p);
    for (var i = 0; i < 70; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 8 + r.nextDouble() * 20;
      p.color = r.nextBool() ? const Color(0x12000000) : const Color(0x10FFE6BE);
      _wrap(x, y, rad, (x, y) => c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rad * 2, height: rad * 1.4), p));
    }
    for (var i = 0; i < 500; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 0.4 + r.nextDouble() * 0.9;
      p.color = r.nextBool() ? const Color(0x22000000) : const Color(0x14FFF0D8);
      _wrap(x, y, rad, (x, y) => c.drawCircle(Offset(x, y), rad, p));
    }
    for (var i = 0; i < 60; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 1.4 + r.nextDouble() * 3;
      final col = Color.lerp(const Color(0xFF8C7C62), const Color(0xFF6A5E4E), r.nextDouble())!;
      _wrap(x, y, rad + 2, (x, y) {
        p.color = const Color(0x55000000);
        c.drawOval(Rect.fromCenter(center: Offset(x + 0.8, y + 1), width: rad * 2.2, height: rad * 1.6), p);
        p.color = col;
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rad * 2.2, height: rad * 1.6), p);
        p.color = const Color(0x50FFFFFF);
        c.drawOval(Rect.fromCenter(center: Offset(x - rad * 0.35, y - rad * 0.3), width: rad * 0.9, height: rad * 0.5), p);
      });
    }
  }

  // ------------------------------------------------------------ grass tufts

  static const int _tuftVariants = 5;
  static final Map<int, Sprite> _tuftSprites = {};

  static Sprite _tuft(int v) => _tuftSprites[v] ??= Sprite.bake(const Rect.fromLTRB(-20, -26, 20, 8), (c) {
        final r = math.Random(40 + v);
        const cols = [0xFF4C7536, 0xFF5B8640, 0xFF41683A, 0xFF6A9446, 0xFF3A5E30];
        final p = Paint()..isAntiAlias = true;
        p.color = const Color(0x40000000);
        c.drawOval(Rect.fromCenter(center: const Offset(1, 2), width: 22, height: 7), p);
        final n = 7 + r.nextInt(5);
        for (var i = 0; i < n; i++) {
          final a = -math.pi / 2 + (r.nextDouble() * 2 - 1) * 1.1;
          final l = 9 + r.nextDouble() * 12;
          final bx = (r.nextDouble() * 2 - 1) * 8, by = (r.nextDouble() * 2 - 1) * 2;
          final w = 1.2 + r.nextDouble() * 1.3;
          final tip = Offset(bx + math.cos(a) * l, by + math.sin(a) * l);
          final blade = Path()
            ..moveTo(bx - w, by)
            ..quadraticBezierTo(bx + math.cos(a) * l * 0.5 - w * 0.4, by + math.sin(a) * l * 0.5, tip.dx, tip.dy)
            ..quadraticBezierTo(bx + math.cos(a) * l * 0.5 + w * 0.4, by + math.sin(a) * l * 0.5, bx + w, by)
            ..close();
          final col = Color(cols[r.nextInt(cols.length)]);
          p.shader = Gradient.linear(Offset(bx, by), tip, [Color.lerp(col, const Color(0xFF14200E), 0.45)!, col, Color.lerp(col, const Color(0xFFE6F2A0), 0.25)!], const [0, 0.55, 1]);
          c.drawPath(blade, p);
          p.shader = null;
        }
      }, res: 3);
  final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _stroke(Canvas c, Path p, double w, int col) {
    _s
      ..strokeWidth = w
      ..color = Color(col);
    c.drawPath(p, _s);
  }

  /// Ground layer: plazas, trails and clearings, lanes, the river.
  void drawGround(Canvas c, Rect view, double time) {
    // jungle trails and clearings: packed earth with pebbles
    _stroke(c, _trails, trailW + 34, 0x30140E08);
    _stroke(c, _trails, trailW + 6, 0xFF4E3F2C);
    _dirtStroke.strokeWidth = trailW;
    c.drawPath(_trails, _dirtStroke);
    _stroke(c, _trails, trailW * 0.45, 0x10FFF0D0);
    for (final cp in map.camps) {
      if (!view.inflate(clearR + 40).contains(Offset(cp.x, cp.y))) continue;
      _f.color = const Color(0x30140E08);
      c.drawCircle(Offset(cp.x, cp.y), clearR + 22, _f);
      _f.color = const Color(0xFF4E3F2C);
      c.drawCircle(Offset(cp.x, cp.y), clearR + 3, _f);
      c.drawCircle(Offset(cp.x, cp.y), clearR, _dirtFill);
      _f.color = const Color(0x10FFF0D0);
      c.drawCircle(Offset(cp.x, cp.y), clearR * 0.6, _f);
    }
    // lanes: soft margin, stone curb, flagstone paving, worn centre
    for (final l in _lanes) {
      _stroke(c, l, laneW + 46, 0x38140E08);
      _stroke(c, l, laneW, 0xFF4A443B);
      _stroke(c, l, laneW - 6, 0xFF8E8472);
      _stroke(c, l, laneW - 18, 0xFF5E564A);
      _paveStroke.strokeWidth = laneW - 22;
      c.drawPath(l, _paveStroke);
      _stroke(c, l, laneW * 0.5, 0x10FFF4DC);
    }
    // base plazas, over the lane ends (the lanes enter through the curb)
    for (final ctr in _plazas) {
      if (!view.inflate(plazaR).contains(ctr)) continue;
      _f.color = const Color(0x40100C08);
      c.drawCircle(ctr, plazaR + 30, _f);
      _f.color = const Color(0xFF4A443B);
      c.drawCircle(ctr, plazaR, _f);
      _f.color = const Color(0xFF8E8472);
      c.drawCircle(ctr, plazaR - 6, _f);
      c.drawCircle(ctr, plazaR - 18, _paveFill);
      // golden rune inlays
      _s
        ..strokeWidth = 10
        ..color = const Color(0x40000000);
      c.drawCircle(ctr, plazaR * 0.62 + 3, _s);
      _s
        ..strokeWidth = 7
        ..color = const Color(0x90D8B46A);
      c.drawCircle(ctr, plazaR * 0.62, _s);
      _s
        ..strokeWidth = 3
        ..color = const Color(0x60D8B46A);
      c.drawCircle(ctr, plazaR * 0.62 + 26, _s);
      c.drawCircle(ctr, plazaR * 0.36, _s);
      for (var k = 0; k < 16; k++) {
        final a = k / 16 * math.pi * 2;
        final d = Offset(math.cos(a), math.sin(a));
        c.drawLine(ctr + d * (plazaR * 0.36), ctr + d * (plazaR * 0.62 - 6), _s);
      }
    }
    // grass spilling over the curbs
    final vt = view.inflate(30);
    for (final (o, v) in _tufts) {
      if (!vt.contains(o)) continue;
      _tuft(v).drawAt(c, o.dx, o.dy, _sp);
    }
    // the river: banks, foam line, shallow, deep, moving glints
    final river = _river;
    if (river != null) {
      _stroke(c, river, riverW + 70, 0x40100C08);
      _stroke(c, river, riverW + 36, 0xFF8C7A56);
      _stroke(c, river, riverW + 14, 0xFF6E6046);
      _stroke(c, river, riverW + 6, 0x70DDF2F4);
      _stroke(c, river, riverW, 0xFF2E7486);
      _stroke(c, river, riverW * 0.62, 0xFF235E78);
      _stroke(c, river, riverW * 0.28, 0xFF1D5470);
      final a = _riverEnds[0], b = _riverEnds[1];
      final len = (b - a).distance;
      final d = (b - a) / len, n = Offset(-d.dy, d.dx);
      _s.strokeWidth = 4;
      for (var k = 0; k < len / 120; k++) {
        final t = ((k * 120 + time * 38) % len);
        final side = ((k * 37) % 11 - 5) / 5 * riverW * 0.38;
        final p = a + d * t + n * side;
        if (!view.contains(p)) continue;
        _s.color = const Color(0x55BFEFFF);
        c.drawLine(p, p + d * 34, _s);
      }
    }
  }

  /// Wall masses (raised forest and rock), their trees and rocks clipped to
  /// them: nothing spills over the walkable ground.
  void drawWalls(Canvas c, Rect view, EnvArt env, double time) {
    final cols = (map.width / _cell).ceil();
    final c0 = (view.left / _cell).floor(), c1 = (view.right / _cell).floor();
    final r0 = (view.top / _cell).floor(), r1 = (view.bottom / _cell).floor();
    final all = Path();
    final obs = <Obstacle>{};
    for (var cy = r0; cy <= r1; cy++) {
      for (var cx = c0; cx <= c1; cx++) {
        if (cx < 0 || cy < 0 || cx >= cols || cy >= cols) continue;
        final k = cy * cols + cx;
        final p = _wallCells[k];
        if (p == null) continue;
        final rect = Rect.fromLTWH(cx * _cell, cy * _cell, _cell, _cell);
        c.save();
        c.clipRect(rect, doAntiAlias: false);
        // cast shadow on the ground, cliff face, lit lip, top
        _f.color = const Color(0x50000000);
        c.drawPath(p.shift(const Offset(20, 34)), _f);
        _f.color = const Color(0xFF2E2A22);
        c.drawPath(p.shift(const Offset(0, 28)), _f);
        _f.color = const Color(0xFF4A4436);
        c.drawPath(p.shift(const Offset(0, 18)), _f);
        _f.color = const Color(0xFF5E5844);
        c.drawPath(p.shift(const Offset(0, 8)), _f);
        _f.color = const Color(0xFF86945E);
        c.drawPath(p.shift(const Offset(0, -5)), _f);
        _f.color = const Color(0xFF2F4A2C);
        c.drawPath(p, _f);
        c.restore();
        all.addPath(p, Offset.zero);
        obs.addAll(_cellObs[k]!);
      }
    }
    if (obs.isEmpty) return;
    c.save();
    c.clipPath(all);
    final list = obs.toList()..sort((a, b) => a.y.compareTo(b.y));
    for (final o in list) {
      if (!view.inflate(o.r * 2.6).contains(Offset(o.x, o.y))) continue;
      if (o.style == ObstacleStyle.rock) {
        env.drawObstacle(c, o.style.index, o.x, o.y, r: o.r, variant: o.variant, time: time);
      }
    }
    for (final o in list) {
      if (o.style != ObstacleStyle.tree || !view.inflate(o.r * 2.6).contains(Offset(o.x, o.y))) continue;
      // greens only (no autumn or teal crowns): the walls read as one mass
      env.drawCanopy(c, o.x, o.y, o.r * 0.72, const [0, 2, 3, 5][o.variant % 4], time);
    }
    c.restore();
  }
}
