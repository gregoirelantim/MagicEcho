// 5v5 terrain (Wild Rift readability): wide cobbled lanes with natural,
// grass-bitten edges, a water river with banks, packed-earth jungle trails
// and clearings, paved base plazas, and the walls as raised rock-and-forest
// masses (organic union of the obstacles) with soft ambient occlusion on the
// ground; their trees never spill over the walkable ground.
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

  /// Base plaza centres (the map corners: quarter discs) and each base's
  /// nexus (the plaza is lit and ringed around it).
  late final List<Offset> _plazas;
  late final List<Offset> _nexus;

  /// Grass tufts along the lane edges: (position, variant).
  final List<(Offset, int)> _tufts = [];

  /// Loose stones in the grass along the lane edges: (position, variant).
  final List<(Offset, int)> _pebbles = [];

  /// Organic lane outline (all lanes, one union) cut per cell (with a margin;
  /// drawn clipped to the cell so the cuts never show).
  final Map<int, Path> _laneCells = {};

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
    plazaR = MobaConfig.baseU * size * 0.985;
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
      for (final b in map.bases) Offset(b.x < size / 2 ? 0 : size, b.y < map.height / 2 ? 0 : map.height)
    ];
    _nexus = [
      for (final b in map.bases)
        () {
          for (final t in map.towers) {
            if (t.kind == TowerKind.nexus && t.team == b.id) return Offset(t.x, t.y);
          }
          return Offset(b.x, b.y);
        }()
    ];
    _buildLanes(size);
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
    final blobs = <Obstacle, Path>{};
    for (final e in _cellObs.entries) {
      final p = Path();
      final list = e.value;
      for (final o in list) {
        p.addPath(blobs[o] ??= _wallBlob(o), Offset.zero);
      }
      // bridges between close neighbours: a wall line reads as one mass
      // instead of a row of discs (only gaps nobody can walk through)
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          final a = list[i], b = list[j];
          final d = math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
          if (d < 1 || d > a.r + b.r + 30) continue;
          final nx = -(b.y - a.y) / d, ny = (b.x - a.x) / d;
          final wa = a.r * 0.92, wb = b.r * 0.92;
          final q = [
            Offset(a.x + nx * wa, a.y + ny * wa),
            Offset(b.x + nx * wb, b.y + ny * wb),
            Offset(b.x - nx * wb, b.y - ny * wb),
            Offset(a.x - nx * wa, a.y - ny * wa),
          ];
          var area = 0.0;
          for (var k = 0; k < 4; k++) {
            final u = q[k], v = q[(k + 1) % 4];
            area += u.dx * v.dy - v.dx * u.dy;
          }
          final pts = area > 0 ? q : q.reversed.toList();
          p.addPolygon(pts, true);
        }
      }
      _wallCells[e.key] = p;
    }
  }

  /// One obstacle's wall mass: a wobbly blob with a couple of outcrops, so
  /// a line of equal obstacles never reads as regular scallops.
  static Path _wallBlob(Obstacle o) {
    final r = math.Random(o.x.round() * 7919 + o.y.round());
    final p = Path();
    void blob(double cx, double cy, double rad, int n) {
      final a1 = r.nextDouble() * 6.283, a2 = r.nextDouble() * 6.283, a3 = r.nextDouble() * 6.283;
      for (var i = 0; i < n; i++) {
        final t = i / n * math.pi * 2;
        final k = 1 + 0.08 * math.sin(2 * t + a1) + 0.06 * math.sin(3 * t + a2) + 0.035 * math.sin(7 * t + a3);
        final x = cx + math.cos(t) * rad * k, y = cy + math.sin(t) * rad * k;
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      p.close();
    }

    blob(o.x, o.y, o.r * 1.08, 28);
    final n = 1 + r.nextInt(3);
    for (var i = 0; i < n; i++) {
      final a = r.nextDouble() * math.pi * 2, d = o.r * (0.55 + r.nextDouble() * 0.25);
      blob(o.x + math.cos(a) * d, o.y + math.sin(a) * d, o.r * (0.38 + r.nextDouble() * 0.2), 16);
    }
    return p;
  }

  /// Lanes: an organic outline around each centreline (noisy edges, rounded
  /// corners), all unioned, cut per cell; tufts and loose stones on the edges.
  void _buildLanes(double size) {
    final rng = math.Random(11);
    var outline = Path();
    final hw = laneW / 2;
    for (final l in map.lanes) {
      // resample the centreline every 14 units
      final pts = <Offset>[];
      final dist = <double>[];
      var acc = 0.0;
      for (var i = 0; i + 3 < l.length; i += 2) {
        final a = Offset(l[i], l[i + 1]), b = Offset(l[i + 2], l[i + 3]);
        final len = (b - a).distance;
        final n = math.max(1, (len / 14).ceil());
        for (var k = (i == 0 ? 0 : 1); k <= n; k++) {
          pts.add(Offset.lerp(a, b, k / n)!);
          dist.add(acc + len * k / n);
        }
        acc += len;
      }
      if (pts.length < 3) continue;
      final ph = [for (var i = 0; i < 6; i++) rng.nextDouble() * 6.283];
      double noise(double s, int side) =>
          10 * math.sin(s / 47 + ph[side * 3]) + 6 * math.sin(s / 21 + ph[side * 3 + 1]) + 3.5 * math.sin(s / 8.7 + ph[side * 3 + 2]);
      final left = <Offset>[], right = <Offset>[];
      for (var i = 0; i < pts.length; i++) {
        final a = pts[math.max(0, i - 4)], b = pts[math.min(pts.length - 1, i + 4)];
        final t = b - a;
        final tl = t.distance;
        if (tl < 1e-6) continue;
        final nrm = Offset(-t.dy / tl, t.dx / tl);
        left.add(pts[i] + nrm * (hw + noise(dist[i], 0)));
        right.add(pts[i] - nrm * (hw + noise(dist[i], 1)));
      }
      final strip = Path()..moveTo(left.first.dx, left.first.dy);
      for (final q in left.skip(1)) {
        strip.lineTo(q.dx, q.dy);
      }
      for (final q in right.reversed) {
        strip.lineTo(q.dx, q.dy);
      }
      strip.close();
      outline = Path.combine(PathOperation.union, outline, strip);
      // rounded corners: a wobbly disc on every inner vertex
      for (var i = 2; i + 3 < l.length; i += 2) {
        final disc = Path();
        const n = 36;
        final a1 = rng.nextDouble() * 6.283;
        for (var k = 0; k < n; k++) {
          final t = k / n * math.pi * 2;
          final rr = hw + 8 * math.sin(3 * t + a1) + 4 * math.sin(7 * t);
          final x = l[i] + math.cos(t) * rr, y = l[i + 1] + math.sin(t) * rr;
          if (k == 0) {
            disc.moveTo(x, y);
          } else {
            disc.lineTo(x, y);
          }
        }
        disc.close();
        outline = Path.combine(PathOperation.union, outline, disc);
      }
      // edge dressing: grass tufts on the edge, loose stones just outside
      for (final side in [left, right]) {
        for (var i = 0; i < side.length; i++) {
          final q = side[i];
          if (_plazas.any((pz) => (pz - q).distance < plazaR + 30)) continue;
          if (rng.nextDouble() < 0.42) _tufts.add((q + Offset(rng.nextDouble() * 10 - 5, rng.nextDouble() * 10 - 5), rng.nextInt(_tuftVariants)));
          if (rng.nextDouble() < 0.08) {
            final c = pts[(i * pts.length / side.length).floor().clamp(0, pts.length - 1)];
            final out = (q - c) / (q - c).distance;
            _pebbles.add((q + out * (8 + rng.nextDouble() * 34), rng.nextInt(_pebbleVariants)));
          }
        }
      }
    }
    final cols = (size / _cell).ceil();
    for (var cy = 0; cy < cols; cy++) {
      for (var cx = 0; cx < cols; cx++) {
        final rect = Rect.fromLTWH(cx * _cell, cy * _cell, _cell, _cell).inflate(120);
        if (!outline.getBounds().overlaps(rect)) continue;
        final cut = Path.combine(PathOperation.intersect, outline, Path()..addRect(rect));
        if (cut.getBounds().isEmpty) continue;
        _laneCells[cy * cols + cx] = cut;
      }
    }
  }

  final Paint _f = Paint()..isAntiAlias = true;
  final Paint _floor = Paint()..color = const Color(0xFFFFFFFF);
  final Paint _sp = Paint()..filterQuality = FilterQuality.low;
  late final Paint _cobbleFill = _texPaint(_cobbleImg ??= _bake(_cobbles, 3), stroke: false);
  /// Soft light/dark clouds (no lines) for the smooth base floor; the tile
  /// is stretched x4 (1024 units) so the variation is large and calm.
  late final Paint _mottleFill = Paint()
    ..isAntiAlias = true
    ..filterQuality = FilterQuality.low
    ..shader = ImageShader(_mottleImg ??= _bake(_mottle, 13), TileMode.repeated, TileMode.repeated,
        Float64List.fromList([4 / _tr, 0, 0, 0, 0, 4 / _tr, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
  late final Paint _grainFill = _texPaint(_dirtImg ??= _bake(_dirt, 5), stroke: false)..color = const Color(0x22000000);
  late final Paint _foliageFill = _texPaint(_foliageImg ??= _bake(_foliage, 9), stroke: false);
  late final Paint _dirtStroke = _texPaint(_dirtImg ??= _bake(_dirt, 5));
  late final Paint _dirtFill = _texPaint(_dirtImg ??= _bake(_dirt, 5), stroke: false);

  // ------------------------------------------------------------ textures
  // Seamless world-aligned tiles, baked once and used as image shaders.

  static const double _tu = 256; // tile size, world units
  static const double _tr = 2; // texture pixels per world unit
  static Image? _cobbleImg, _dirtImg, _foliageImg, _causticImg;
  static Image? _mottleImg;
  final Paint _causticPaint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;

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

  /// Clips the convex polygon [poly] to the half-plane (x - m) . d <= 0.
  static List<Offset> _clipHalf(List<Offset> poly, Offset m, Offset d) {
    final out = <Offset>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final da = (a - m).dx * d.dx + (a - m).dy * d.dy, db = (b - m).dx * d.dx + (b - m).dy * d.dy;
      if (da <= 0) out.add(a);
      if ((da <= 0) != (db <= 0)) {
        final t = da / (da - db);
        out.add(Offset.lerp(a, b, t)!);
      }
    }
    return out;
  }

  /// Cobblestones: a seamless Voronoi of rounded, cel-lit stones in warm
  /// greys and tans over dark joints, with moss, cracks and wear.
  static void _cobbles(Canvas c, math.Random r) {
    const u = _tu, g = 5, cell = u / g;
    final p = Paint()..isAntiAlias = true;
    p.color = const Color(0xFF938771);
    c.drawRect(const Rect.fromLTWH(0, 0, u, u), p);
    // jittered seeds, periodic
    final seeds = <Offset>[
      for (var j = 0; j < g; j++)
        for (var i = 0; i < g; i++) Offset((i + 0.15 + r.nextDouble() * 0.7) * cell, (j + 0.15 + r.nextDouble() * 0.7) * cell)
    ];
    final all = <Offset>[
      for (final s in seeds)
        for (var oy = -1; oy <= 1; oy++)
          for (var ox = -1; ox <= 1; ox++) s + Offset(ox * u, oy * u)
    ];
    for (final s in seeds) {
      var poly = <Offset>[s + const Offset(-2 * cell, -2 * cell), s + const Offset(2 * cell, -2 * cell), s + const Offset(2 * cell, 2 * cell), s + const Offset(-2 * cell, 2 * cell)];
      for (final q in all) {
        if (q == s || (q - s).distance > cell * 2.6) continue;
        poly = _clipHalf(poly, (s + q) / 2, q - s);
      }
      if (poly.length < 3) continue;
      // inset toward the centroid (joints), then round the corners
      var cx = 0.0, cy = 0.0;
      for (final v in poly) {
        cx += v.dx;
        cy += v.dy;
      }
      final ctr = Offset(cx / poly.length, cy / poly.length);
      final ins = [
        for (final v in poly)
          () {
            final d = v - ctr;
            final l = d.distance;
            return l < 3 ? v : ctr + d * ((l - 1.8) / l);
          }()
      ];
      Path stone(Offset o) {
        final path = Path();
        for (var i = 0; i < ins.length; i++) {
          final a = ins[i] + o, b = ins[(i + 1) % ins.length] + o;
          final m = (a + b) / 2;
          if (i == 0) {
            final prev = ins[ins.length - 1] + o;
            final m0 = (prev + a) / 2;
            path.moveTo(m0.dx, m0.dy);
          }
          path.quadraticBezierTo(a.dx, a.dy, m.dx, m.dy);
        }
        path.close();
        return path;
      }

      final roll = r.nextDouble();
      var base = Color.lerp(const Color(0xFFB2A68A), const Color(0xFFC8BC9C), r.nextDouble())!;
      if (roll < 0.12) base = Color.lerp(base, const Color(0xFF948C78), 0.5)!;
      if (roll > 0.9) base = Color.lerp(base, const Color(0xFFC4A586), 0.35)!;
      final bb = Rect.fromPoints(ins.reduce((a, b) => Offset(math.min(a.dx, b.dx), math.min(a.dy, b.dy))),
          ins.reduce((a, b) => Offset(math.max(a.dx, b.dx), math.max(a.dy, b.dy))));
      final hasCrack = r.nextDouble() < 0.18;
      final crackA = r.nextDouble() * math.pi;
      final mossy = r.nextDouble() < 0.22;
      final mossA = r.nextDouble() * math.pi * 2;
      for (final ox in const [0.0, -u, u]) {
        for (final oy in const [0.0, -u, u]) {
          final o = Offset(ox, oy);
          if (!bb.shift(o).overlaps(const Rect.fromLTWH(-2, -2, u + 4, u + 4))) continue;
          final st = stone(o);
          // contact shadow, stone body lit from the top-left, rim
          p.shader = null;
          p.color = const Color(0x40000000);
          c.drawPath(st.shift(const Offset(0.8, 1.3)), p);
          final b2 = bb.shift(o);
          p.color = const Color(0xFFFFFFFF);
          p.shader = Gradient.linear(b2.topLeft, b2.bottomRight, [
            Color.lerp(base, const Color(0xFFFFF6E0), 0.18)!,
            base,
            Color.lerp(base, const Color(0xFF2A2218), 0.18)!,
          ], const [0, 0.5, 1]);
          c.drawPath(st, p);
          p.shader = null;
          if (mossy) {
            final mc = ctr + o + Offset(math.cos(mossA), math.sin(mossA)) * (b2.shortestSide * 0.32);
            p.color = const Color(0x405E7A34);
            c.drawCircle(mc, b2.shortestSide * 0.22, p);
          }
          if (hasCrack) {
            final cc = ctr + o;
            final d = Offset(math.cos(crackA), math.sin(crackA)) * (b2.shortestSide * 0.3);
            final cp = Paint()
              ..isAntiAlias = true
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8
              ..color = const Color(0x50201810);
            c.drawPath(Path()
              ..moveTo(cc.dx - d.dx, cc.dy - d.dy)
              ..lineTo(cc.dx + d.dy * 0.2, cc.dy - d.dx * 0.2)
              ..lineTo(cc.dx + d.dx, cc.dy + d.dy), cp);
          }
        }
      }
    }
    // grit and soft wear
    for (var i = 0; i < 26; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 10 + r.nextDouble() * 26;
      p.color = r.nextBool() ? const Color(0x0CFFF4DC) : const Color(0x0C000000);
      _wrap(x, y, rad, (x, y) => c.drawCircle(Offset(x, y), rad, p));
    }
    for (var i = 0; i < 380; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 0.4 + r.nextDouble() * 0.9;
      p.color = r.nextBool() ? const Color(0x1C000000) : const Color(0x14FFFFFF);
      _wrap(x, y, rad, (x, y) => c.drawCircle(Offset(x, y), rad, p));
    }
  }

  /// Water caustics: the bright rounded edges of a seamless Voronoi.
  static void _caustics(Canvas c, math.Random r) {
    const u = _tu, g = 6, cell = u / g;
    final seeds = <Offset>[
      for (var j = 0; j < g; j++)
        for (var i = 0; i < g; i++) Offset((i + 0.1 + r.nextDouble() * 0.8) * cell, (j + 0.1 + r.nextDouble() * 0.8) * cell)
    ];
    final all = <Offset>[
      for (final s in seeds)
        for (var oy = -1; oy <= 1; oy++)
          for (var ox = -1; ox <= 1; ox++) s + Offset(ox * u, oy * u)
    ];
    final st = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    for (final s in seeds) {
      var poly = <Offset>[s + const Offset(-2 * cell, -2 * cell), s + const Offset(2 * cell, -2 * cell), s + const Offset(2 * cell, 2 * cell), s + const Offset(-2 * cell, 2 * cell)];
      for (final q in all) {
        if (q == s || (q - s).distance > cell * 2.6) continue;
        poly = _clipHalf(poly, (s + q) / 2, q - s);
      }
      if (poly.length < 3) continue;
      for (final ox in const [0.0, -u, u]) {
        for (final oy in const [0.0, -u, u]) {
          final o = Offset(ox, oy);
          final path = Path();
          for (var i = 0; i < poly.length; i++) {
            final a = poly[i] + o, b = poly[(i + 1) % poly.length] + o;
            final m = (a + b) / 2;
            if (i == 0) {
              final m0 = (poly[poly.length - 1] + o + a) / 2;
              path.moveTo(m0.dx, m0.dy);
            }
            path.quadraticBezierTo(a.dx, a.dy, m.dx, m.dy);
          }
          path.close();
          if (!path.getBounds().overlaps(const Rect.fromLTWH(-4, -4, u + 8, u + 8))) continue;
          st
            ..strokeWidth = 3.2
            ..color = const Color(0x3074D8F0);
          c.drawPath(path, st);
          st
            ..strokeWidth = 1.2
            ..color = const Color(0xA0D8F8FF);
          c.drawPath(path, st);
        }
      }
    }
  }

  /// Forest canopy seen from above: layered leaf clusters, shadowed below
  /// and lit from the top-left.
  static void _foliage(Canvas c, math.Random r) {
    const u = _tu;
    final p = Paint()..isAntiAlias = true;
    p.color = const Color(0xFF1E3419);
    c.drawRect(const Rect.fromLTWH(0, 0, u, u), p);
    for (var i = 0; i < 230; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 9 + r.nextDouble() * 13;
      final body = Color.lerp(const Color(0xFF335C26), const Color(0xFF4A7A30), r.nextDouble())!;
      final lit = Color.lerp(body, const Color(0xFFB6D670), 0.35)!;
      final rot = r.nextDouble() * math.pi;
      _wrap(x, y, rad * 1.6, (x, y) {
        c.save();
        c.translate(x, y);
        c.rotate(rot);
        p.color = const Color(0x66101C0C);
        c.drawOval(Rect.fromCenter(center: Offset(rad * 0.25, rad * 0.4), width: rad * 2.3, height: rad * 1.9), p);
        p.color = body;
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: rad * 2.1, height: rad * 1.7), p);
        c.restore();
        p.color = lit.withOpacity(0.75);
        c.drawOval(Rect.fromCenter(center: Offset(x - rad * 0.28, y - rad * 0.3), width: rad * 1.1, height: rad * 0.8), p);
        p.color = const Color(0x30F4FFD0);
        c.drawCircle(Offset(x - rad * 0.4, y - rad * 0.42), rad * 0.22, p);
      });
    }
  }

  /// Packed earth: mottled, with pebbles lit from the top-left.
  static void _mottle(Canvas c, math.Random r) {
    const u = _tu;
    final p = Paint()
      ..isAntiAlias = true
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    for (var i = 0; i < 34; i++) {
      final x = r.nextDouble() * u, y = r.nextDouble() * u, rad = 18 + r.nextDouble() * 34;
      p.color = r.nextDouble() < 0.55 ? const Color(0x205A4A30) : const Color(0x28FFF6E0);
      _wrap(x, y, rad + 30, (x, y) => c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rad * 2.2, height: rad * 1.6), p));
    }
  }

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
          p.color = const Color(0xFFFFFFFF);
          p.shader = Gradient.linear(Offset(bx, by), tip, [Color.lerp(col, const Color(0xFF14200E), 0.45)!, col, Color.lerp(col, const Color(0xFFE6F2A0), 0.25)!], const [0, 0.55, 1]);
          c.drawPath(blade, p);
          p.shader = null;
        }
      }, res: 3);

  static const int _crownVariants = 4;
  static final Map<int, Sprite> _crownSprites = {};

  /// A tree crown from above (radius 50): leaf clusters lit from the
  /// top-left over a dark silhouette.
  static Sprite _crown(int v) => _crownSprites[v] ??= Sprite.bake(const Rect.fromLTRB(-62, -62, 62, 62), (c) {
        final r = math.Random(90 + v);
        final p = Paint()..isAntiAlias = true;
        final sil = Path();
        for (var i = 0; i < 9; i++) {
          final a = i / 9 * math.pi * 2 + r.nextDouble() * 0.3;
          final d = 30 + r.nextDouble() * 6;
          sil.addOval(Rect.fromCircle(center: Offset(math.cos(a) * d, math.sin(a) * d), radius: 20 + r.nextDouble() * 5));
        }
        sil.addOval(Rect.fromCircle(center: Offset.zero, radius: 38));
        p.color = const Color(0xFF16290F);
        c.drawPath(sil, p);
        final cl = <(Offset, double)>[];
        for (var i = 0; i < 34; i++) {
          final a = r.nextDouble() * math.pi * 2, d = math.sqrt(r.nextDouble()) * 42;
          cl.add((Offset(math.cos(a) * d, math.sin(a) * d), 9 + r.nextDouble() * 8));
        }
        cl.sort((a, b) => (b.$1.dx + b.$1.dy).compareTo(a.$1.dx + a.$1.dy));
        for (final (o, rad) in cl) {
          // light from the top-left and from the dome's height
          final h = 1 - o.distance / 48;
          final f = (0.45 + 0.35 * h - (o.dx + o.dy) / 140).clamp(0.0, 1.0);
          final body = Color.lerp(const Color(0xFF2A4E1F), const Color(0xFF5E9238), f)!;
          p.color = const Color(0x70101C0A);
          c.drawOval(Rect.fromCenter(center: o + Offset(rad * 0.22, rad * 0.32), width: rad * 2.2, height: rad * 1.9), p);
          p.color = body;
          c.drawOval(Rect.fromCenter(center: o, width: rad * 2.1, height: rad * 1.8), p);
          p.color = Color.lerp(body, const Color(0xFFD2E88A), 0.35)!.withOpacity(0.8);
          c.drawOval(Rect.fromCenter(center: o + Offset(-rad * 0.3, -rad * 0.32), width: rad * 1.0, height: rad * 0.7), p);
        }
      }, res: 3);

  static const int _pebbleVariants = 4;
  static final Map<int, Sprite> _pebbleSprites = {};

  static Sprite _pebble(int v) => _pebbleSprites[v] ??= Sprite.bake(const Rect.fromLTRB(-16, -14, 18, 14), (c) {
        final r = math.Random(70 + v);
        final p = Paint()..isAntiAlias = true;
        final n = 1 + r.nextInt(3);
        for (var i = 0; i < n; i++) {
          final cx = (r.nextDouble() * 2 - 1) * 7, cy = (r.nextDouble() * 2 - 1) * 4, rad = 3.5 + r.nextDouble() * 5;
          final rect = Rect.fromCenter(center: Offset(cx, cy), width: rad * 2.2, height: rad * 1.6);
          p.color = const Color(0x50000000);
          c.drawOval(rect.shift(const Offset(1.2, 1.8)), p);
          final base = Color.lerp(const Color(0xFF8E8676), const Color(0xFFADA38C), r.nextDouble())!;
          p.color = const Color(0xFFFFFFFF);
          p.shader = Gradient.linear(rect.topLeft, rect.bottomRight, [Color.lerp(base, const Color(0xFFFFF8E8), 0.3)!, base, Color.lerp(base, const Color(0xFF2A2420), 0.35)!], const [0, 0.5, 1]);
          c.drawOval(rect, p);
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

  // ------------------------------------------------------------ chunk cache
  // The terrain never changes (only the water moves): it is drawn once per
  // 512-unit chunk into an image and the frames just blit the chunks, then
  // draw the moving water over them.

  static const double _chunk = 512;
  static const int _maxChunks = 24;
  final Map<int, (Image, int)> _chunks = {};
  double _chunkRes = 0;
  int _frame = 0;
  final Paint _blit = Paint()
    ..filterQuality = FilterQuality.low
    ..isAntiAlias = false;

  /// Static terrain: ground, decor, trails, lanes, plazas, river bed, walls.
  void _drawStatic(Canvas c, Rect area, EnvArt env) {
    env.drawGround(c, area, 0);
    env.drawDecor(c, area, 0);
    drawGround(c, area, 0, animated: false);
    drawWalls(c, area, env, 0);
  }

  /// The whole static terrain for [view], from cached chunks ([pxPerUnit]
  /// screen pixels per world unit); at most two missing chunks are baked
  /// per frame, the others are drawn live meanwhile. Then the moving water.
  void drawTerrain(Canvas c, Rect view, EnvArt env, double pxPerUnit, double time) {
    _frame++;
    final res = (pxPerUnit.clamp(1.0, 1.5) * 4).round() / 4;
    if (res != _chunkRes) {
      dispose();
      _chunkRes = res;
    }
    final mapRect = Rect.fromLTWH(0, 0, map.width, map.height);
    // outside the map: plain ground
    for (final strip in [
      Rect.fromLTRB(view.left, view.top, view.right, math.min(view.bottom, 0)),
      Rect.fromLTRB(view.left, math.max(view.top, map.height), view.right, view.bottom),
      Rect.fromLTRB(view.left, math.max(view.top, 0), math.min(view.right, 0), math.min(view.bottom, map.height)),
      Rect.fromLTRB(math.max(view.left, map.width), math.max(view.top, 0), view.right, math.min(view.bottom, map.height)),
    ]) {
      if (strip.width > 0 && strip.height > 0) env.drawGround(c, strip, 0);
    }
    final cols = (map.width / _chunk).ceil(), rows = (map.height / _chunk).ceil();
    var budget = 2;
    void visit(Rect area, bool draw) {
      if (!draw) budget = math.min(budget, 1);
      final c0 = math.max(0, (area.left / _chunk).floor()), c1 = math.min(cols - 1, (area.right / _chunk).floor());
      final r0 = math.max(0, (area.top / _chunk).floor()), r1 = math.min(rows - 1, (area.bottom / _chunk).floor());
      for (var cy = r0; cy <= r1; cy++) {
        for (var cx = c0; cx <= c1; cx++) {
          final key = cy * 1024 + cx;
          final rect = Rect.fromLTWH(cx * _chunk, cy * _chunk, _chunk, _chunk).intersect(mapRect);
          var ch = _chunks[key];
          if (ch == null && budget > 0) {
            budget--;
            ch = (_bakeChunk(rect, env), _frame);
          }
          if (ch != null) _chunks[key] = (ch.$1, _frame);
          if (!draw) continue;
          if (ch != null) {
            // 1 unit of overlap with the neighbours (baked with a margin):
            // no seams between chunks
            final dst = rect.inflate(1);
            const pad = 4.0;
            final src = Rect.fromLTWH((pad - 1) * res, (pad - 1) * res, dst.width * res, dst.height * res);
            c.drawImageRect(ch.$1, src, dst, _blit);
          } else {
            // drawn live (not baked yet): a hard clip, so neighbours meet
            // exactly (an overlap would darken the translucent layers twice,
            // an anti-aliased edge would let the background through)
            c.save();
            c.clipRect(rect, doAntiAlias: false);
            _drawStatic(c, rect, env);
            c.restore();
          }
        }
      }
    }

    visit(view, true);
    // prefetch around the view with the budget left
    if (budget > 0) visit(view.inflate(_chunk * 0.3), false);
    // evict the least recently used
    if (_chunks.length > _maxChunks) {
      final keys = _chunks.keys.toList()..sort((a, b) => _chunks[a]!.$2.compareTo(_chunks[b]!.$2));
      for (final k in keys.take(_chunks.length - _maxChunks)) {
        if (_chunks[k]!.$2 == _frame) break;
        _chunks.remove(k)!.$1.dispose();
      }
    }
    drawRiverFx(c, view, time);
  }

  Image _bakeChunk(Rect rect, EnvArt env) {
    const pad = 4.0;
    final area = rect.inflate(pad);
    final res = _chunkRes;
    final rec = PictureRecorder();
    final c = Canvas(rec)
      ..scale(res)
      ..translate(-area.left, -area.top)
      ..clipRect(area);
    _drawStatic(c, area, env);
    final pic = rec.endRecording();
    final img = pic.toImageSync((area.width * res).ceil(), (area.height * res).ceil());
    pic.dispose();
    return img;
  }

  /// Frees the chunk images.
  void dispose() {
    for (final ch in _chunks.values) {
      ch.$1.dispose();
    }
    _chunks.clear();
  }

  /// The moving water over the river bed: drifting caustics and glints.
  void drawRiverFx(Canvas c, Rect view, double time) {
    final river = _river;
    if (river == null) return;
    final a = _riverEnds[0], b = _riverEnds[1];
    final len = (b - a).distance;
    final d = (b - a) / len, n = Offset(-d.dy, d.dx);
    // skip when the river is off screen (distance from the view centre to
    // the river line, against the half diagonal)
    final ctr = view.center;
    final off = ((ctr - a).dx * n.dx + (ctr - a).dy * n.dy).abs();
    if (off > riverW / 2 + view.longestSide * 0.75) return;
    final ci = _causticImg ??= _bake(_caustics, 13);
    for (final (sx, sy, k, al) in const [(23.0, 31.0, 1.0, 0x48), (-17.0, 26.0, 1.37, 0x30)]) {
      final m = Float64List.fromList([
        k / _tr, 0, 0, 0, //
        0, k / _tr, 0, 0, //
        0, 0, 1, 0, //
        (time * sx) % (_tu * k), (time * sy) % (_tu * k), 0, 1,
      ]);
      _causticPaint
        ..shader = ImageShader(ci, TileMode.repeated, TileMode.repeated, m)
        ..strokeWidth = riverW - 12
        ..color = Color(al << 24);
      c.drawPath(river, _causticPaint);
    }
    _causticPaint.shader = null;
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

  /// Ground layer: plazas, trails and clearings, lanes, the river ([animated]:
  /// with its moving water, else the bed and still water only).
  void drawGround(Canvas c, Rect view, double time, {bool animated = true}) {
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
    // lanes: soft shade around, cobbles, sunken edge, worn centre
    final cols = (map.width / _cell).ceil();
    final c0 = (view.left / _cell).floor(), c1 = (view.right / _cell).floor();
    final r0 = (view.top / _cell).floor(), r1 = (view.bottom / _cell).floor();
    for (var cy = r0; cy <= r1; cy++) {
      for (var cx = c0; cx <= c1; cx++) {
        if (cx < 0 || cy < 0 || cx >= cols || cy >= cols) continue;
        final lp = _laneCells[cy * cols + cx];
        if (lp == null) continue;
        c.save();
        c.clipRect(Rect.fromLTWH(cx * _cell, cy * _cell, _cell, _cell), doAntiAlias: false);
        _stroke(c, lp, 64, 0x16140E08);
        _stroke(c, lp, 30, 0x22140E08);
        c.drawPath(lp, _cobbleFill);
        _stroke(c, lp, 18, 0x2A1A120A);
        _stroke(c, lp, 6, 0x381A120A);
        c.restore();
      }
    }
    for (final l in _lanes) {
      _stroke(c, l, laneW * 0.46, 0x0EFFF2D8);
      _stroke(c, l, laneW * 0.22, 0x0AFFF2D8);
    }
    // loose stones in the grass along the edges
    final vp = view.inflate(30);
    for (final (o, v) in _pebbles) {
      if (!vp.contains(o)) continue;
      _pebble(v).drawAt(c, o.dx, o.dy, _sp);
    }
    // base plazas, over the lane ends (the lanes enter through the curb):
    // a quarter disc in the corner, calm smooth stone lit around the nexus
    for (var i = 0; i < _plazas.length; i++) {
      final ctr = _plazas[i];
      if (!view.overlaps(Rect.fromCircle(center: ctr, radius: plazaR + 40))) continue;
      // each layer is the quarter disc inset by d (also from the map edges,
      // so the curb runs along the border too)
      final mapRect = Rect.fromLTWH(0, 0, map.width, map.height);
      void layer(double d, Paint p) {
        c.save();
        c.clipRect(mapRect.deflate(math.max(0, d)));
        c.drawCircle(ctr, plazaR - d, p);
        c.restore();
      }

      _f.color = const Color(0x40100C08);
      layer(-30, _f);
      _f.color = const Color(0xFF4A443B);
      layer(0, _f);
      _f.color = const Color(0xFF8E8472);
      layer(6, _f);
      layer(18, _cobbleFill);
      _f.color = const Color(0xFF7E735F);
      layer(86, _f);
      c.save();
      c.clipRect(mapRect.deflate(94));
      final nx = _nexus[i];
      _floor.shader = Gradient.radial(nx, plazaR * 0.95, const [
        Color(0xFFDDD3B8),
        Color(0xFFCBC0A3),
        Color(0xFFB9AD90),
      ], const [0, 0.5, 1]);
      c.drawCircle(ctr, plazaR - 94, _floor);
      c.drawCircle(ctr, plazaR - 94, _mottleFill);
      c.drawCircle(ctr, plazaR - 94, _grainFill);
      // the nexus dais: a slightly raised disc with a thin gold inlay
      _f.color = const Color(0x24000000);
      c.drawCircle(nx + const Offset(0, 10), 480, _f);
      _f.color = const Color(0xFFD9CFB4);
      c.drawCircle(nx, 476, _f);
      c.drawCircle(nx, 476, _grainFill);
      _s
        ..strokeWidth = 10
        ..color = const Color(0x30000000);
      c.drawCircle(nx, 474, _s);
      _s
        ..strokeWidth = 5
        ..color = const Color(0xB0C9A45A);
      c.drawCircle(nx, 470, _s);
      _s
        ..strokeWidth = 2.5
        ..color = const Color(0x70C9A45A);
      c.drawCircle(nx, 440, _s);
      c.restore();
    }
    // grass spilling over the edges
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
      // clear shallow water over a pebbled bed, deeper toward the middle
      _dirtStroke.strokeWidth = riverW;
      c.drawPath(river, _dirtStroke);
      _stroke(c, river, riverW, 0xA8307C92);
      _stroke(c, river, riverW * 0.78, 0x70226A82);
      _stroke(c, river, riverW * 0.5, 0x7019587A);
      _stroke(c, river, riverW * 0.22, 0x40154C6C);
    }
    if (animated) drawRiverFx(c, view, time);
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
        // ambient occlusion and cast shadow on the ground, cliff face in
        // strata, lit grassy lip, canopy top
        _stroke(c, p, 110, 0x10000000);
        _stroke(c, p, 64, 0x16000000);
        _stroke(c, p, 30, 0x1C000000);
        _f.color = const Color(0x2C000000);
        c.drawPath(p.shift(const Offset(16, 30)), _f);
        _f.color = const Color(0x24000000);
        c.drawPath(p.shift(const Offset(28, 46)), _f);
        _f.color = const Color(0xFF2B2620);
        c.drawPath(p.shift(const Offset(0, 30)), _f);
        _f.color = const Color(0xFF453E33);
        c.drawPath(p.shift(const Offset(0, 22)), _f);
        _f.color = const Color(0xFF5A5243);
        c.drawPath(p.shift(const Offset(0, 14)), _f);
        _f.color = const Color(0xFF6B6250);
        c.drawPath(p.shift(const Offset(0, 7)), _f);
        _f.color = const Color(0xFF8A9A58);
        c.drawPath(p.shift(const Offset(-2, -4)), _f);
        c.drawPath(p, _foliageFill);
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
    // round leafy crowns in the canopy's own style: one merged shadow,
    // then the crowns back to front
    double crownK(Obstacle o) => o.r * (0.78 + ((o.x.round() * 13 + o.y.round()) % 7) * 0.03) / 50;
    final trees = [
      for (final o in list)
        if (o.style == ObstacleStyle.tree && view.inflate(o.r * 2).contains(Offset(o.x, o.y))) o
    ];
    final shade = Path();
    for (final o in trees) {
      final k = crownK(o);
      shade.addOval(Rect.fromCircle(center: Offset(o.x + 16 * k, o.y + 26 * k), radius: 46 * k));
    }
    _f.color = const Color(0x3C000000);
    c.drawPath(shade, _f);
    for (final o in trees) {
      final k = crownK(o);
      final sway = math.sin(time * 0.8 + o.x * 0.01 + o.y * 0.013) * 1.5;
      _crown(o.variant % _crownVariants).drawScaled(c, o.x + sway, o.y, k, _sp);
    }
    c.restore();
  }
}
