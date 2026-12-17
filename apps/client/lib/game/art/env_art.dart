// Environment art: ground, paths, decor, obstacles, foliage, chests, loot.
//
// Dark-fantasy grade: desaturated moss / wet stone / dark earth, cold
// blue-teal shadows, colour accents only from magic light (runes, loot,
// echoes). Everything static is baked once into ui.Image sprites (2x world
// scale) and drawn with drawImageRect / drawRawAtlas; only glows, light
// shafts and sways are live.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:game_core/data.dart';

import 'art_kit.dart';

// palette
// props sit at 20-50 % value: warm key light, cool navy shadows
const int _stone = 0xFF62645C;
const int _stoneLight = 0xFFB8B09A;
const int _stoneDark = 0xFF3A4468;
const int _moss = 0xFF46683A;
const int _rune = 0xFF5CE6DC;
const int _runeGlow = 0x3FD8EE;
const int _iron = 0xFF525A62;
const int _mortar = 0xFF2A2E40;

class _Decor {
  final double x, y, scale, rot;
  final int sprite;
  final int layer; // 0 ground patches, 1 small props
  final int glow; // 0 none, 1 mushroom, 2 rune
  final double phase;
  final int atlas; // 0 small (80-unit cells), 1 big (160-unit cells)
  final double rad; // cull / overlap radius at scale 1
  bool hide = false; // under a pond / big prop
  bool onPath = false; // big or v3 decor sitting on a path
  _Decor(this.x, this.y, this.scale, this.rot, this.sprite, this.layer, this.glow, this.phase,
      {this.atlas = 0, this.rad = 40});
}

class EnvArt {
  final int seed;

  /// Synchronous: pre-renders caches here (toImageSync).
  EnvArt({this.seed = 1}) {
    _buildGround();
    _buildDecor();
  }

  static const double _tileSize = 512;
  static const double _macroLo = -400, _macroHi = GameConfig.mapSize + 400;
  static const double _cell = 256;
  static const double _atlasCell = 80;
  static const double _bigCell = 160;

  late final ui.Image _tile;
  late final ui.Image _macro;
  late final ui.Image _dirtTile;
  late final ui.Image _atlas;
  late final ui.Image _atlasBig;
  final List<Rect> _bigRects = [];
  final List<_Decor> _tints = [];
  final List<int> _bigIdx = [];
  int _firstNew = 0;
  int _flameIndex = 0;
  // biome zones (jittered Voronoi): 0 forest, 1 ruins, 2 marsh, 3 barrens
  final List<double> _zx = [], _zy = [];
  final List<int> _zt = [];
  // forest moss, ochre ruins, teal marsh, violet crystal barrens (hue shifts, not darkening)
  static const List<int> _tintCols = [0x2C3E6A30, 0x386A5A34, 0x401E5A5A, 0x324A3A7A];
  final Paint _groundPaint = Paint();
  final Paint _dirtPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _p = Paint()..filterQuality = FilterQuality.low;
  final Paint _f = Paint();
  final Paint _s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _addSprite = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.low;
  final Paint _atlasGlow = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;

  final List<_Decor> _decor = [];
  late final int _gridN;
  late final List<List<int>> _grid;
  // atlas buffers
  static const int _maxAtlas = 3000;
  final Float32List _xf = Float32List(_maxAtlas * 4);
  final Float32List _rc = Float32List(_maxAtlas * 4);
  final Int32List _cols = Int32List(_maxAtlas);
  final List<Rect> _spriteRects = [];
  int _glowSpriteIndex = 0;

  final Map<int, Sprite> _sprites = {};

  /// Benches only: sizes of the sprite caches.
  Map<String, int> debugSizes() => {
        'env.sprites': _sprites.length,
        'env.canopies': _canopies.length,
        'env.bushes': _bushes.length,
        'env.loot': _lootSprites.length + _augSprites.length,
        'env.souls': _souls.length,
        'env.runestones': _runestones.length + _runestoneGlow.length,
        'env.monos': _monos.length,
      };

  // ---------------------------------------------------------------- ground
  void _buildGround() {
    final rng = ArtRng(seed * 31 + 5);
    const t = _tileSize;
    _tile = _bakeImage(t, t, 2, (c) {
      c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = const Color(0xFF2F4A38));
      void wrap(double x, double y, double r, void Function(double, double) fn) {
        for (final dx in [-t, 0.0, t]) {
          for (final dy in [-t, 0.0, t]) {
            final px = x + dx, py = y + dy;
            if (px + r < 0 || px - r > t || py + r < 0 || py - r > t) continue;
            fn(px, py);
          }
        }
      }

      final p = Paint();
      // big soft blotches: moss, cool shade, dry earth, deep moss, wet stone
      const blotch = [0xFF3E5E36, 0xFF24423F, 0xFF4C4832, 0xFF36543C, 0xFF2A3F45, 0xFF3E5E36];
      for (var i = 0; i < 52; i++) {
        final x = rng.next() * t, y = rng.next() * t, r = rng.range(30, 120);
        final col = Color(blotch[rng.nextInt(blotch.length)]);
        final a = rng.range(0.3, 0.6);
        wrap(x, y, r, (px, py) {
          p.shader = rg(Offset(px, py), r, [col.withOpacity(a), col.withOpacity(0)]);
          c.drawCircle(Offset(px, py), r, p);
        });
      }
      // small earth / mud / moss patches
      for (var i = 0; i < 150; i++) {
        final x = rng.next() * t, y = rng.next() * t, r = rng.range(4, 16);
        final k = rng.next();
        final col = Color(k < 0.3
            ? 0xFF4C4832
            : (k < 0.45 ? 0xFF22383C : (k < 0.75 ? 0xFF45663A : 0xFF2A3F45)));
        final a = rng.range(0.25, 0.55);
        wrap(x, y, r, (px, py) {
          p.shader = rg(Offset(px, py), r, [col.withOpacity(a), col.withOpacity(0)]);
          c.drawCircle(Offset(px, py), r, p);
        });
      }
      p.shader = null;
      // grit / speckles
      p
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      const speck = [0x553E5A3A, 0x44223238, 0x33648050, 0x22B8B09A, 0x44284034, 0x33605A3C];
      for (final sc in speck) {
        final pts = <Offset>[];
        for (var i = 0; i < 900; i++) {
          pts.add(Offset(rng.next() * t, rng.next() * t));
        }
        p
          ..color = Color(sc)
          ..strokeWidth = rng.range(0.8, 2.0);
        c.drawPoints(ui.PointMode.points, pts, p);
      }
      // muted grass blades in clumps (a few dry ones)
      const blades = [0xFF4E7A3E, 0xFF5E8A44, 0xFF3A6238, 0xFF4E7A3E, 0xFF3A6238, 0xFF5E8A44, 0xFF4E7A3E, 0xFF3A6238, 0xFF5E8A44, 0xFF8A8448];
      for (var k = 0; k < 210; k++) {
        final cx = rng.next() * t, cy = rng.next() * t;
        final n = 4 + rng.nextInt(9);
        for (var i = 0; i < n; i++) {
          final bx = cx + rng.signed() * 6, by = cy + rng.signed() * 6;
          final a = -math.pi / 2 + rng.signed() * 0.9;
          final l = rng.range(3, 8);
          final col = Color(blades[rng.nextInt(blades.length)]).withOpacity(rng.range(0.45, 0.85));
          wrap(bx, by, 10, (px, py) {
            p
              ..color = col
              ..strokeWidth = rng.range(0.7, 1.4);
            final path = Path()
              ..moveTo(px, py)
              ..quadraticBezierTo(px + math.cos(a) * l * 0.5 + 1, py + math.sin(a) * l * 0.5,
                  px + math.cos(a) * l, py + math.sin(a) * l);
            c.drawPath(path, p);
          });
        }
      }
      // twigs and tiny dead leaves
      for (var i = 0; i < 80; i++) {
        final x = rng.next() * t, y = rng.next() * t, a = rng.next() * math.pi;
        final l = rng.range(4, 10);
        wrap(x, y, 12, (px, py) {
          p
            ..color = const Color(0x664A3C28)
            ..strokeWidth = 1.0;
          c.drawLine(Offset(px, py), Offset(px + math.cos(a) * l, py + math.sin(a) * l), p);
        });
      }
      p.style = PaintingStyle.fill;
      for (var i = 0; i < 50; i++) {
        final x = rng.next() * t, y = rng.next() * t;
        final col = Color(rng.next() < 0.5 ? 0x666E4E2C : 0x55586A34);
        wrap(x, y, 6, (px, py) {
          p.color = col;
          c.drawOval(Rect.fromCenter(center: Offset(px, py), width: 3.4, height: 1.8), p);
        });
      }
    });
    final m = Matrix4Lite.scale(1 / 2);
    _groundPaint.shader = ImageShader(_tile, TileMode.repeated, TileMode.repeated, m,
        filterQuality: FilterQuality.low);

    // macro variation (breaks tiling; darker hollows, mossy and earthy zones)
    const ms = 256.0;
    const span = _macroHi - _macroLo;
    _macro = _bakeImage(ms, ms, 1, (c) {
      final p = Paint();
      // moss, cool hollow, dry earth, teal shade, navy hollow, sunlit grass
      const cols = [0xFF44663A, 0xFF1C3036, 0xFF54503A, 0xFF22403F, 0xFF1A2442, 0xFF5A7A44];
      const alphas = [0.3, 0.24, 0.32, 0.26, 0.14, 0.22];
      for (var i = 0; i < 150; i++) {
        final k = rng.nextInt(cols.length);
        final x = rng.next() * ms, y = rng.next() * ms;
        final r = rng.range(150, 520) / span * ms;
        final col = Color(cols[k]);
        p.shader = rg(Offset(x, y), r, [col.withOpacity(alphas[k]), col.withOpacity(0)]);
        c.drawCircle(Offset(x, y), r, p);
      }
      // large soft patches on a jittered checkerboard (radius 200-400):
      // lighter warm green / cooler dark, so open ground is never one
      // uniform texture between landmarks
      const cell = 560.0;
      final cn = (span / cell).ceil();
      for (var gy = 0; gy < cn; gy++) {
        for (var gx = 0; gx < cn; gx++) {
          final warm = (gx + gy).isEven;
          final x = ((gx + 0.5) * cell + rng.signed() * cell * 0.3) / span * ms;
          final y = ((gy + 0.5) * cell + rng.signed() * cell * 0.3) / span * ms;
          final r = rng.range(200, 400) / span * ms;
          final col = Color(warm ? 0xFF4E7A3A : 0xFF24483A);
          final a = warm ? 0.18 : 0.2;
          p.shader = rg(Offset(x, y), r, [col.withOpacity(a), col.withOpacity(a * 0.8), col.withOpacity(0)], const [0, 0.5, 1]);
          c.drawCircle(Offset(x, y), r, p);
        }
      }
    });

    // mud texture for paths
    const dt = 128.0;
    _dirtTile = _bakeImage(dt, dt, 2, (c) {
      c.drawRect(const Rect.fromLTWH(0, 0, dt, dt), Paint()..color = const Color(0xFF7A6242));
      final p = Paint();
      // packed light dirt: sun-dried, darker damp, mossy and sandy patches
      const cols = [0xFF8C7450, 0xFF62503A, 0xFF6E6C46, 0xFF94805C];
      const alphas = [0.5, 0.45, 0.25, 0.4];
      for (var i = 0; i < 52; i++) {
        final k = rng.nextInt(cols.length);
        final x = rng.next() * dt, y = rng.next() * dt, r = rng.range(5, 22);
        final col = Color(cols[k]);
        for (final dx in [-dt, 0.0, dt]) {
          for (final dy in [-dt, 0.0, dt]) {
            p.shader = rg(Offset(x + dx, y + dy), r, [col.withOpacity(alphas[k]), col.withOpacity(0)]);
            c.drawCircle(Offset(x + dx, y + dy), r, p);
          }
        }
      }
      p
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      // wet streaks
      for (var i = 0; i < 10; i++) {
        final x = rng.next() * dt, y = rng.next() * dt, a = rng.next() * math.pi;
        p
          ..color = const Color(0x2A3A2C1C)
          ..strokeWidth = rng.range(1.5, 3.5);
        for (final dx in [-dt, 0.0, dt]) {
          for (final dy in [-dt, 0.0, dt]) {
            c.drawLine(Offset(x + dx, y + dy), Offset(x + dx + math.cos(a) * 18, y + dy + math.sin(a) * 18), p);
          }
        }
      }
      for (final sc in [0x44403424, 0x669A8C6C, 0x55B0A280, 0x339A8C6C]) {
        final pts = <Offset>[for (var i = 0; i < 240; i++) Offset(rng.next() * dt, rng.next() * dt)];
        p
          ..color = Color(sc)
          ..strokeWidth = rng.range(0.9, 2.2);
        c.drawPoints(ui.PointMode.points, pts, p);
      }
    });
    _dirtPaint.shader = ImageShader(_dirtTile, TileMode.repeated, TileMode.repeated, m,
        filterQuality: FilterQuality.low);
  }

  static ui.Image _bakeImage(double w, double h, double res, void Function(Canvas) fn) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(res);
    fn(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync((w * res).round(), (h * res).round());
    pic.dispose();
    return img;
  }

  /// Optional: bakes foliage / chest / loot sprites now (obstacle sprites are
  /// baked lazily on their first drawObstacle; to prewarm them, draw each
  /// obstacle once into a throwaway PictureRecorder canvas at load time).
  void warmUp() {
    for (var v = 0; v < _canopyVariants; v++) {
      _canopySprite(v);
    }
    for (var v = 0; v < 4; v++) {
      _bushSprite(v);
    }
    if (_chestBase == null) _bakeChest();
    for (var a = 0; a < _augIds.length; a++) {
      _augSprite(a, 0);
      _augSprite(a, 1);
    }
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    for (var i = 0; i < Items.all.length; i++) {
      drawLoot(c, 0, 0, i, 0);
    }
    for (var i = 0; i < Heroes.all.length; i++) {
      drawEchoOrb(c, 0, 0, i, 0);
    }
    rec.endRecording().dispose();
  }

  /// Fill the visible world rect with tileable ground texture.
  void drawGround(Canvas c, Rect view, double time) {
    c.drawRect(view, _groundPaint);
    // macro variation (only the visible part)
    const span = _macroHi - _macroLo;
    final l = math.max(view.left, _macroLo), t = math.max(view.top, _macroLo);
    final r = math.min(view.right, _macroHi), b = math.min(view.bottom, _macroHi);
    if (r > l && b > t) {
      final k = _macro.width / span;
      final src = Rect.fromLTRB((l - _macroLo) * k, (t - _macroLo) * k, (r - _macroLo) * k, (b - _macroLo) * k);
      c.drawImageRect(_macro, src, Rect.fromLTRB(l, t, r, b), _p);
    }
  }

  // ---------------------------------------------------------------- paths
  Object? _pathsKey;
  int _pathsHash = 0;
  double _pathsWidth = 0;
  final List<Path> _pathLines = [];
  final List<_PathChunk> _pathChunks = [];

  /// The stroked path network cut into square cells: each cell holds every
  /// curve piece whose stroke can reach it, and is drawn clipped to its
  /// square, so the result is pixel-identical to stroking the whole network
  /// while only the visible cells are tessellated each frame.
  static const double _pathCell = 640;
  final List<(Rect, Path)> _pathCells = [];

  int _hashPaths(List<List<Offset>> paths) {
    var h = paths.length;
    for (final p in paths) {
      h = (h * 31 + p.length) % 1000000007;
      if (p.isNotEmpty) {
        h = (h * 31 + p.first.dx.round()) % 1000000007;
        h = (h * 31 + p.last.dy.round()) % 1000000007;
      }
    }
    return h;
  }

  void _buildPaths(List<List<Offset>> paths, double width) {
    _pathLines.clear();
    _pathChunks.clear();
    final rng = ArtRng(seed * 7 + 3);
    // One chunk per puddle / flagstone: each is baked into the detail atlas.
    final items = <_PathChunk>[];
    _PathChunk chunkAt(double px, double py) {
      final ch = _PathChunk();
      items.add(ch);
      return ch;
    }
    for (final pts in paths) {
      if (pts.length < 2) continue;
      final path = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (var i = 1; i < pts.length; i++) {
        if (i < pts.length - 1) {
          final mx = (pts[i].dx + pts[i + 1].dx) / 2, my = (pts[i].dy + pts[i + 1].dy) / 2;
          path.quadraticBezierTo(pts[i].dx, pts[i].dy, mx, my);
        } else {
          path.lineTo(pts[i].dx, pts[i].dy);
        }
      }
      _pathLines.add(path);
      for (final m in path.computeMetrics()) {
        // puddles in the ruts
        var d = rng.range(0, width);
        while (d < m.length) {
          final tan = m.getTangentForOffset(d);
          if (tan == null) break;
          if (rng.next() < 0.45) {
            final nx = -tan.vector.dy, ny = tan.vector.dx;
            final off = rng.signed() * width * 0.22;
            final px = tan.position.dx + nx * off, py = tan.position.dy + ny * off;
            final rx = rng.range(width * 0.16, width * 0.32);
            chunkAt(px, py).puddle(px, py, rx, rx * rng.range(0.4, 0.6), tan.angle, rng);
          }
          d += rng.range(width * 0.9, width * 1.8);
        }
        // a few sunk flagstones
        d = rng.range(0, 20);
        while (d < m.length) {
          final tan = m.getTangentForOffset(d);
          if (tan == null) break;
          if (rng.next() < 0.3) {
            final nx = -tan.vector.dy, ny = tan.vector.dx;
            final off = rng.signed() * width * 0.36;
            final px = tan.position.dx + nx * off, py = tan.position.dy + ny * off;
            chunkAt(px, py).stone(px, py, rng.range(width * 0.09, width * 0.16), rng);
          }
          d += rng.range(width * 0.3, width * 0.6);
        }
      }
    }
    _bakePathDetails(items);
    _buildPathCells(paths, width);
    _pathsWidth = width;
    _hideOnPaths(_pathLines, width);
  }

  void _buildPathCells(List<List<Offset>> paths, double width) {
    _pathCells.clear();
    final reach = width + 16; // a full stroke width of margin (smooth joins)
    final cells = <int, (Rect, Path)>{};
    // Pieces of one polyline, in order: the same quadratic pieces as the
    // whole path (start, control, end). Consecutive pieces in a cell stay
    // one connected subpath so joins render exactly as in the full stroke.
    final last = <int, Offset>{};
    for (final pts in paths) {
      if (pts.length < 2) continue;
      last.clear();
      var from = pts[0];
      for (var i = 1; i < pts.length; i++) {
        final ctrl = pts[i];
        final to = i < pts.length - 1 ? Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2) : pts[i];
        final straight = i == pts.length - 1;
        final l = math.min(from.dx, math.min(ctrl.dx, to.dx)) - reach;
        final t = math.min(from.dy, math.min(ctrl.dy, to.dy)) - reach;
        final r = math.max(from.dx, math.max(ctrl.dx, to.dx)) + reach;
        final b = math.max(from.dy, math.max(ctrl.dy, to.dy)) + reach;
        for (var cx = (l / _pathCell).floor(); cx <= (r / _pathCell).floor(); cx++) {
          for (var cy = (t / _pathCell).floor(); cy <= (b / _pathCell).floor(); cy++) {
            final key = (cx + 512) * 4096 + (cy + 512);
            final cell = cells.putIfAbsent(
                key, () => (Rect.fromLTWH(cx * _pathCell, cy * _pathCell, _pathCell, _pathCell), Path()));
            final p = cell.$2;
            if (last[key] != from) p.moveTo(from.dx, from.dy);
            if (straight) {
              p.lineTo(to.dx, to.dy);
            } else {
              p.quadraticBezierTo(ctrl.dx, ctrl.dy, to.dx, to.dy);
            }
            last[key] = to;
          }
        }
        from = to;
      }
    }
    _pathCells.addAll(cells.values);
  }

  /// Muddy paths with puddles and sunk flagstones, under everything.
  void drawPaths(Canvas c, List<List<Offset>> paths, double width, [Rect? view]) {
    final h = _hashPaths(paths);
    if (!identical(paths, _pathsKey) || h != _pathsHash || width != _pathsWidth) {
      _pathsKey = paths;
      _pathsHash = h;
      _buildPaths(paths, width);
    }
    final clip = view ?? c.getLocalClipBounds();
    _s.shader = null;
    // Paths are the lightest large ground shape: a soft trodden margin, a
    // darker dirt edge band, then the light packed-dirt core. All lines are
    // one path per layer (per visible cell, clipped to it) so crossings and
    // merges never double-blend.
    for (final (cell, p) in _pathCells) {
      if (!cell.overlaps(clip)) continue;
      c.save();
      c.clipRect(cell, doAntiAlias: false);
      _s
        ..strokeWidth = width + 16
        ..color = const Color(0x333A2E22);
      c.drawPath(p, _s);
      _s
        ..strokeWidth = width
        ..color = const Color(0xD83A2E22);
      c.drawPath(p, _s);
      _dirtPaint
        ..strokeWidth = width * 0.72
        ..color = const Color(0xFFFFFFFF);
      c.drawPath(p, _dirtPaint);
      _s
        ..strokeWidth = width * 0.3
        ..color = const Color(0x1CFFF2D0);
      c.drawPath(p, _s);
      c.restore();
    }
    // Puddles and flagstones: one atlas call (puddles first, then stones).
    final atlas = _detailAtlas;
    if (atlas != null) {
      var n = 0;
      final cx0 = (clip.left / _detailCell).floor() - 1, cx1 = (clip.right / _detailCell).floor() + 1;
      final cy0 = (clip.top / _detailCell).floor() - 1, cy1 = (clip.bottom / _detailCell).floor() + 1;
      final xf = _detailXf, rc = _detailRc, oxf = _detailOutXf, orc = _detailOutRc;
      for (var kind = 0; kind < 2; kind++) {
        for (var gy = cy0; gy <= cy1; gy++) {
          for (var gx = cx0; gx <= cx1; gx++) {
            final list = _detailGrid[(gx + 512) * 4096 + (gy + 512)];
            if (list == null) continue;
            for (final i in list) {
              if (_detailKind[i] != kind) continue;
              final o = i * 4;
              final l = xf[o + 2], t = xf[o + 3];
              final w = (rc[o + 2] - rc[o]) * xf[o], h = (rc[o + 3] - rc[o + 1]) * xf[o];
              if (l > clip.right || t > clip.bottom || l + w < clip.left || t + h < clip.top) continue;
              final q = n * 4;
              oxf[q] = xf[o];
              oxf[q + 1] = 0;
              oxf[q + 2] = l;
              oxf[q + 3] = t;
              orc[q] = rc[o];
              orc[q + 1] = rc[o + 1];
              orc[q + 2] = rc[o + 2];
              orc[q + 3] = rc[o + 3];
              n++;
            }
          }
        }
      }
      if (n > 0) {
        c.drawRawAtlas(atlas, Float32List.sublistView(oxf, 0, n * 4), Float32List.sublistView(orc, 0, n * 4), null,
            null, null, _p);
      }
    }
    // (the few that did not fit in the atlas)
    for (final ch in _pathChunks) {
      if (!ch.bounds.overlaps(clip)) continue;
      _drawPathDetail(c, ch);
    }
  }

  void _drawPathDetail(Canvas c, _PathChunk ch) {
    _f.color = const Color(0x664A3C28);
    c.drawPath(ch.mudRim, _f);
    _f.color = const Color(0xC02A4656);
    c.drawPath(ch.water, _f);
    _f.color = const Color(0x5070A0B4);
    c.drawPath(ch.refl, _f);
    _s
      ..shader = null
      ..strokeWidth = 0.9
      ..color = const Color(0x88D8ECF0);
    c.drawPath(ch.glint, _s);
    _f.color = const Color(0x660A1030);
    c.drawPath(ch.stoneShadow, _f);
    _f.color = const Color(0xFF4A4C50);
    c.drawPath(ch.stoneEdge, _f);
    _f.color = const Color(0xFF8E8A78);
    c.drawPath(ch.stoneFill, _f);
    _f.color = const Color(0x40FFF2D0);
    c.drawPath(ch.stoneHi, _f);
    _f.color = const Color(0x884E7A3E);
    c.drawPath(ch.moss, _f);
  }

  // Puddles and flagstones of the paths, each rasterised once into one
  // atlas image (sprite resolution) and drawn with a single atlas call: as
  // vector shapes they were ~9 path fills per 400-unit chunk every frame.
  static const double _detailCell = 400;
  static const int _detailAtlasW = 2048, _detailAtlasMaxH = 4096;
  ui.Image? _detailAtlas;

  /// What the last bake produced (benchmarks).
  String detailAtlasInfo = '';
  Float32List _detailXf = Float32List(0), _detailRc = Float32List(0);
  Float32List _detailOutXf = Float32List(0), _detailOutRc = Float32List(0);
  Uint8List _detailKind = Uint8List(0);
  final Map<int, List<int>> _detailGrid = {};

  void _bakePathDetails(List<_PathChunk> items) {
    _detailAtlas?.dispose();
    _detailAtlas = null;
    _detailGrid.clear();
    if (items.isEmpty) return;
    const res = kSpriteRes;
    // shelf packing, tallest first
    final boxes = [for (final ch in items) ch.exact.inflate(1.5)];
    final order = [for (var i = 0; i < items.length; i++) i]
      ..sort((a, b) => boxes[b].height.compareTo(boxes[a].height));
    final n = items.length;
    final xf = Float32List(n * 4), rc = Float32List(n * 4), kind = Uint8List(n);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    var x = 1, y = 1, shelf = 0, placed = 0;
    final slots = <int>[];
    for (final i in order) {
      final ch = items[i];
      // whole pixels around the shape, one clear pixel between sprites
      final b = boxes[i];
      final w = (b.width * res).ceil(), h = (b.height * res).ceil();
      if (x + w + 1 > _detailAtlasW) {
        x = 1;
        y += shelf + 1;
        shelf = 0;
      }
      if (y + h + 1 > _detailAtlasMaxH || w + 2 > _detailAtlasW) {
        _pathChunks.add(ch);
        continue;
      }
      c.save();
      c.clipRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()), doAntiAlias: false);
      c.translate(x.toDouble(), y.toDouble());
      c.scale(res);
      c.translate(-b.left, -b.top);
      _drawPathDetail(c, ch);
      c.restore();
      final o = placed * 4;
      xf[o] = 1 / res;
      xf[o + 2] = b.left;
      xf[o + 3] = b.top;
      rc[o] = x.toDouble();
      rc[o + 1] = y.toDouble();
      rc[o + 2] = (x + w).toDouble();
      rc[o + 3] = (y + h).toDouble();
      kind[placed] = ch.isStone ? 1 : 0;
      slots.add(i);
      final key = ((b.center.dx / _detailCell).floor() + 512) * 4096 + ((b.center.dy / _detailCell).floor() + 512);
      (_detailGrid[key] ??= []).add(placed);
      placed++;
      x += w + 1;
      if (h > shelf) shelf = h;
    }
    final pic = rec.endRecording();
    if (placed > 0) _detailAtlas = pic.toImageSync(_detailAtlasW, y + shelf + 1);
    detailAtlasInfo = '$placed sprites, ${_detailAtlasW}x${y + shelf + 1} px, ${_pathChunks.length} left as paths';
    pic.dispose();
    // keep the build order inside a cell (later shapes over earlier ones)
    for (final l in _detailGrid.values) {
      l.sort((a, b) => slots[a].compareTo(slots[b]));
    }
    _detailXf = xf;
    _detailRc = rc;
    _detailKind = kind;
    _detailOutXf = Float32List(placed * 4);
    _detailOutRc = Float32List(placed * 4);
  }

  // ---------------------------------------------------------------- decor
  void _buildDecor() {
    final rng = ArtRng(seed * 13 + 11);
    // atlas sprite list (each in an 80x80 world cell)
    final painters = <void Function(Canvas c, ArtRng r)>[
      (c, r) => _dPatch(c, r, 0), // 0 wet mud
      (c, r) => _dPatch(c, r, 1), // 1 dry dark earth
      (c, r) => _dPatch(c, r, 2), // 2 moss carpet
      (c, r) => _dRune(c, r, 0), // 3 worn rune glyph
      (c, r) => _dRune(c, r, 1), // 4
      (c, r) => _dTuft(c, r, 0), // 5 grass tuft
      (c, r) => _dTuft(c, r, 1), // 6
      (c, r) => _dTuft(c, r, 2), // 7
      (c, r) => _dFlowers(c, r, 0xFF8E8A80, 0xFF3A2E24), // 8 pale bone flowers
      (c, r) => _dFlowers(c, r, 0xFF4A3358, 0xFF9A8448), // 9 nightshade
      (c, r) => _dBones(c, r), // 10 old bones
      (c, r) => _dPebbles(c, r), // 11 wet pebbles
      (c, r) => _dPebbles(c, r), // 12
      (c, r) => _dMushrooms(c, r, 0xFF2E3838, 0xFF5CD8CC), // 13 cold glowing caps
      (c, r) => _dMushrooms(c, r, 0xFF362E40, 0xFF9C78E8), // 14 violet glowing caps
      (c, r) => _dFern(c, r), // 15 fern
      (c, r) => _dLeaves(c, r), // 16 dead leaves
      (c, r) => _dRubble(c, r), // 17 rubble
      (c, r) => _dGlowDot(c), // 18 glow sprite (white soft dot)
      (c, r) => _dRune(c, r, 2), // 19 rune glyph 3
      (c, r) => _dBramble(c, r), // 20 bramble
      (c, r) => _dTwigs(c, r), // 21 twigs / roots
      (c, r) => _dPuddle(c, r), // 22 puddle
      (c, r) => _dTuft(c, r, 3), // 23 dry tuft
      (c, r) => _dBloom(c, r, 0xFFB8203A, 0xFFE8B040), // 24 bloodroot
      (c, r) => _dBloom(c, r, 0xFF4A78D8, 0xFFB8F4FF, bell: true), // 25 moonbells
      (c, r) => _dBloom(c, r, 0xFF7A3AB0, 0xFFF0C840, leaf: 0xFF2A3E2A), // 26 nightshade
      (c, r) => _dShroomRing(c, r, 0xFF2C4A50, 0xFF8FF4E8, true), // 27 glowing ring
      (c, r) => _dShroomRing(c, r, 0xFF9A2626, 0xFFF0E8DC, false), // 28 toadstool ring
      (c, r) => _dSkull(c, r), // 29 horned skull
      (c, r) => _dCrystals(c, r, 0xFF7C4CC0), // 30 violet crystals (muted: never read as loot)
      (c, r) => _dCrystals(c, r, 0xFF2E9A94), // 31 teal crystals
      (c, r) => _dTallGrass(c, r), // 32 tall grass
      (c, r) => _dReeds(c, r), // 33 reeds
      (c, r) => _dRuneBold(c, r), // 34 rune circle
      (c, r) => _dBrazier(c, r), // 35 brazier (upright)
      (c, r) => _dBanner(c, r, 0xFF7A1E26, 0xFFD8A84A), // 36 crimson banner (upright)
      (c, r) => _dBanner(c, r, 0xFF1E3A4E, 0xFFC8D0D8), // 37 ash-blue banner (upright)
      (c, r) => _dFlame(c), // 38 flame (live, additive)
      (c, r) => _dCandles(c, r), // 39 candles (upright)
      (c, r) => _dShieldSword(c, r), // 40 lost shield + sword
      (c, r) => _dStoneTiles(c, r), // 41 broken tiles
      (c, r) => _dBloom(c, r, 0xFFE8A82A, 0xFF6A3A18), // 42 marigolds
    ];
    _flameIndex = 38;
    _glowSpriteIndex = 18;
    const cols = 5;
    final rows = (painters.length / cols).ceil();
    const res = 2.0;
    _atlas = _bakeImage(cols * _atlasCell, rows * _atlasCell, res, (c) {
      for (var i = 0; i < painters.length; i++) {
        c.save();
        c.translate((i % cols) * _atlasCell + _atlasCell / 2, (i ~/ cols) * _atlasCell + _atlasCell / 2);
        c.clipRect(const Rect.fromLTRB(-_atlasCell / 2, -_atlasCell / 2, _atlasCell / 2, _atlasCell / 2));
        painters[i](c, ArtRng(seed * 101 + i * 17));
        c.restore();
      }
    });
    for (var i = 0; i < painters.length; i++) {
      _spriteRects.add(Rect.fromLTWH((i % cols) * _atlasCell * res, (i ~/ cols) * _atlasCell * res,
          _atlasCell * res, _atlasCell * res));
    }
    // scatter over the map
    const size = GameConfig.mapSize;
    void add(int n, List<int> sprites, double sMin, double sMax, int layer, int glow, {bool rot = true}) {
      for (var i = 0; i < n; i++) {
        _decor.add(_Decor(rng.next() * size, rng.next() * size, rng.range(sMin, sMax),
            rot ? rng.next() * math.pi * 2 : rng.signed() * 0.3, sprites[rng.nextInt(sprites.length)], layer, glow,
            rng.next() * 6.28));
      }
    }

    add(130, [0, 1, 2], 1.0, 2.4, 0, 0);
    add(36, [22], 0.8, 1.4, 0, 0);
    add(30, [3, 4, 19], 0.6, 0.9, 0, 2);
    add(1300, [5, 6, 7, 23], 0.6, 1.1, 1, 0, rot: false);
    add(45, [8, 9], 0.6, 0.9, 1, 0);
    add(22, [10], 0.7, 1.0, 1, 0);
    add(240, [11, 12], 0.6, 1.1, 1, 0);
    add(200, [16], 0.6, 1.1, 1, 0);
    add(150, [15], 0.7, 1.2, 1, 0);
    add(70, [17], 0.6, 1.0, 1, 0);
    add(28, [13, 14], 0.6, 0.9, 1, 1, rot: false);
    add(90, [20], 0.7, 1.1, 1, 0);
    add(120, [21], 0.7, 1.2, 1, 0);
    _firstNew = _decor.length;
    _buildRichDecor(size);
    _gridN = (size / _cell).ceil();
    _grid = List.generate(_gridN * _gridN, (_) => <int>[]);
    // ground layer first, then small props
    final order = List<int>.generate(_decor.length, (i) => i)
      ..sort((a, b) => _decor[a].layer.compareTo(_decor[b].layer));
    for (final i in order) {
      final d = _decor[i];
      final gx = (d.x / _cell).floor().clamp(0, _gridN - 1);
      final gy = (d.y / _cell).floor().clamp(0, _gridN - 1);
      _grid[gy * _gridN + gx].add(i);
    }
  }

  // ---------------------------------------------------------------- biomes + rich decor
  int _zoneAt(double x, double y) {
    var best = 0;
    var bd = double.infinity;
    for (var i = 0; i < _zx.length; i++) {
      final dx = x - _zx[i], dy = y - _zy[i];
      final d = dx * dx + dy * dy;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    return _zt.isEmpty ? 0 : _zt[best];
  }

  // big sprites: 0-1 ponds, 2-3 logs, 4 pillar base, 5 statue head, 6 flagstones,
  // 7 ritual circle, 8 ribcage, 9 crystal field, 10 meadow, 11 fairy ring
  static const List<int> _bigLayer = [2, 2, 3, 3, 3, 3, 2, 2, 3, 3, 2, 2];
  static const List<int> _bigGlow = [7, 7, 0, 0, 0, 0, 0, 9, 0, 11, 7, 8];
  static const List<double> _bigRad = [70, 78, 60, 50, 52, 40, 62, 68, 76, 64, 60, 64];

  void _buildRichDecor(double size) {
    // big atlas
    final big = <void Function(Canvas c, ArtRng r)>[
      (c, r) => _bPond(c, r, 0),
      (c, r) => _bPond(c, r, 1),
      (c, r) => _bLog(c, r, 0),
      (c, r) => _bLog(c, r, 1),
      (c, r) => _bPillarBase(c, r),
      (c, r) => _bStatueHead(c, r),
      (c, r) => _bFlagstones(c, r),
      (c, r) => _bRitual(c, r),
      (c, r) => _bRibcage(c, r),
      (c, r) => _bCrystalField(c, r),
      (c, r) => _bMeadow(c, r),
      (c, r) => _bFairyRing(c, r),
    ];
    const cols = 4;
    final rows = (big.length / cols).ceil();
    const res = 2.0;
    _atlasBig = _bakeImage(cols * _bigCell, rows * _bigCell, res, (c) {
      for (var i = 0; i < big.length; i++) {
        c.save();
        c.translate((i % cols) * _bigCell + _bigCell / 2, (i ~/ cols) * _bigCell + _bigCell / 2);
        c.clipRect(const Rect.fromLTRB(-_bigCell / 2, -_bigCell / 2, _bigCell / 2, _bigCell / 2));
        big[i](c, ArtRng(seed * 211 + i * 37));
        c.restore();
      }
    });
    for (var i = 0; i < big.length; i++) {
      _bigRects.add(Rect.fromLTWH(
          (i % cols) * _bigCell * res, (i ~/ cols) * _bigCell * res, _bigCell * res, _bigCell * res));
    }

    // biome sites
    final zr = ArtRng(seed * 29 + 7);
    final nz = (size * size / (1000 * 1000) * 1.15).round().clamp(4, 90);
    for (var i = 0; i < nz; i++) {
      _zx.add(zr.next() * size);
      _zy.add(zr.next() * size);
      final k = zr.next();
      _zt.add(k < 0.36 ? 0 : (k < 0.57 ? 1 : (k < 0.79 ? 2 : 3)));
    }
    for (var i = 0; i < nz; i++) {
      for (var k = 0; k < 6; k++) {
        final a = zr.next() * 6.28, d = zr.next() * 360;
        _tints.add(_Decor(_zx[i] + math.cos(a) * d, _zy[i] + math.sin(a) * d, zr.range(6, 9.5), 0,
            _glowSpriteIndex, -1, _zt[i], 0));
      }
    }

    // big decor per biome, spaced out
    const bigZ = [
      [2, 3, 11, 10, 10, 2, 0],
      [4, 5, 6, 6, 7, 4, 5],
      [0, 1, 0, 1, 3, 10],
      [8, 9, 9, 6, 9, 6],
    ];
    final br = ArtRng(seed * 53 + 19);
    for (var i = 0; i < 700; i++) {
      final x = 60 + br.next() * (size - 120), y = 60 + br.next() * (size - 120);
      final z = _zoneAt(x + br.signed() * 160, y + br.signed() * 160);
      final list = bigZ[z];
      final s = list[br.nextInt(list.length)];
      final sc = br.range(0.85, 1.15);
      var ok = true;
      for (final j in _bigIdx) {
        final o = _decor[j];
        final dx = o.x - x, dy = o.y - y;
        final md = (o.rad * o.scale + _bigRad[s] * sc) * 1.25 + 90;
        if (dx * dx + dy * dy < md * md) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      _bigIdx.add(_decor.length);
      _decor.add(_Decor(x, y, sc, br.signed() * 0.35, s, _bigLayer[s], _bigGlow[s], br.next() * 6.28,
          atlas: 1, rad: _bigRad[s]));
    }

    // small v3 decor per biome
    const smallZ = [
      [24, 25, 27, 28, 32, 32, 42, 26, 32],
      [34, 35, 36, 37, 39, 41, 40, 32, 24, 32, 26],
      [33, 33, 25, 27, 32, 42, 33],
      [29, 31, 30, 26, 10, 23, 23, 10, 26, 32, 33],
    ];
    for (var i = 0; i < 2100; i++) {
      final x = br.next() * size, y = br.next() * size;
      final z = _zoneAt(x + br.signed() * 120, y + br.signed() * 120);
      final list = smallZ[z];
      final s = list[br.nextInt(list.length)];
      final upright = s == 35 || s == 36 || s == 37 || s == 39;
      final layer = upright ? 4 : (s == 34 || s == 41 ? 0 : 1);
      final glow = switch (s) {
        27 => 10,
        25 => 3,
        30 || 31 => 4,
        34 => 2,
        35 => 5,
        39 => 6,
        _ => 0,
      };
      final sc = switch (s) {
        35 => br.range(1.15, 1.3),
        36 || 37 => br.range(1.25, 1.4),
        39 => br.range(0.9, 1.0),
        _ => br.range(0.75, 1.1),
      };
      _decor.add(_Decor(x, y, sc, upright ? 0 : br.signed() * 0.5,
          s, layer, glow, br.next() * 6.28,
          rad: 34));
    }

    // nothing small inside ponds or under big props
    for (var i = 0; i < _decor.length; i++) {
      final d = _decor[i];
      if (d.atlas == 1) continue;
      for (final j in _bigIdx) {
        final o = _decor[j];
        final water = o.sprite <= 1 || o.sprite == 7;
        if (!water && o.layer != 3) continue;
        final dx = o.x - d.x, dy = o.y - d.y;
        final rr = o.rad * o.scale * (water ? 0.95 : 0.7) + (i >= _firstNew ? 14 : 0);
        if (dx * dx + dy * dy * (water ? 1.6 : 1) < rr * rr) {
          d.hide = true;
          break;
        }
      }
    }
  }

  /// Hides big / v3 decor lying on the muddy paths (recomputed with the paths).
  void _hideOnPaths(List<Path> lines, double width) {
    final cells = <int, List<double>>{};
    const cs = 128.0;
    for (final p in lines) {
      for (final m in p.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 22) {
          final tan = m.getTangentForOffset(d);
          if (tan == null) break;
          final px = tan.position.dx, py = tan.position.dy;
          (cells[(px / cs).floor() * 4096 + (py / cs).floor()] ??= []).addAll([px, py]);
        }
      }
    }
    for (var i = _firstNew; i < _decor.length; i++) {
      final d = _decor[i];
      final rr = width / 2 + (d.atlas == 1 ? d.rad * d.scale * 0.75 : 12);
      final cx = (d.x / cs).floor(), cy = (d.y / cs).floor();
      final span = (rr / cs).ceil();
      var hit = false;
      for (var gy = cy - span; gy <= cy + span && !hit; gy++) {
        for (var gx = cx - span; gx <= cx + span && !hit; gx++) {
          final pts = cells[gx * 4096 + gy];
          if (pts == null) continue;
          for (var k = 0; k < pts.length; k += 2) {
            final dx = pts[k] - d.x, dy = pts[k + 1] - d.y;
            if (dx * dx + dy * dy < rr * rr) {
              hit = true;
              break;
            }
          }
        }
      }
      d.onPath = hit;
    }
  }

  void _put(int n, double x, double y, double scale, double rot, Rect src, double halfPx) {
    final s = scale / 2;
    final sc = math.cos(rot) * s, ss = math.sin(rot) * s;
    _xf[n * 4] = sc;
    _xf[n * 4 + 1] = ss;
    _xf[n * 4 + 2] = x - sc * halfPx + ss * halfPx;
    _xf[n * 4 + 3] = y - ss * halfPx - sc * halfPx;
    _rc[n * 4] = src.left;
    _rc[n * 4 + 1] = src.top;
    _rc[n * 4 + 2] = src.right;
    _rc[n * 4 + 3] = src.bottom;
  }

  /// Additive glow-dot of world radius [r].
  int _glowAt(int n, double x, double y, double r, int rgb, double a) {
    if (n >= _maxAtlas || a <= 0.004) return n;
    _put(n, x, y, r / 38, 0, _spriteRects[_glowSpriteIndex], _atlasCell);
    _cols[n] = (((a > 1 ? 1 : a) * 255).round() << 24) | (rgb & 0xFFFFFF);
    return n + 1;
  }

  int _flameAt(int n, double x, double y, double s, double rot, double a) {
    if (n >= _maxAtlas) return n;
    // flame base sits 12 units below the sprite centre
    _put(n, x + math.sin(rot) * 12 * s, y - math.cos(rot) * 12 * s, s, rot, _spriteRects[_flameIndex], _atlasCell);
    _cols[n] = (((a > 1 ? 1 : a) * 255).round() << 24) | 0xFFFFFF;
    return n + 1;
  }

  int _fireflies(int n, double x, double y, double r, int count, double ph, double time) {
    for (var k = 0; k < count; k++) {
      final t = time * (0.35 + k * 0.045) + ph + k * 1.7;
      final fx = x + math.cos(t) * r * (0.55 + 0.4 * math.sin(time * 0.3 + k * 2.3));
      final fy = y + math.sin(t * 1.3 + k) * r * 0.6 - 4;
      final b = math.sin(time * 2.1 + k * 2.4 + ph);
      if (b <= 0) continue;
      n = _glowAt(n, fx, fy, 5.5, 0xC8F070, b * b * 0.95);
      n = _glowAt(n, fx, fy, 1.6, 0xFFFFE0, b * 0.9);
    }
    return n;
  }

  static void _radialFill(Canvas c, Path p, double r, int col, [double cx = 0, double cy = 0]) {
    Bk.f
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset(cx, cy), r, [
        Color(col),
        Color(withA(col, ((col >> 24) & 0xff) / 255 * 0.75)),
        Color(withA(col, 0)),
      ], const [
        0,
        0.6,
        1
      ]);
    c.drawPath(p, Bk.f);
    Bk.f
      ..shader = null
      ..maskFilter = null;
  }

  // decor painters (local cell coords centred on 0, extent +-40)
  void _dPatch(Canvas c, ArtRng r, int kind) {
    if (kind == 0) {
      // wet mud with a darker soaked centre and a faint sheen
      final blob = Bk.blob(0, 0, 25, r, n: 12, wobble: 0.32, sy: 0.75);
      _radialFill(c, blob, 26, 0xB02E3C34);
      final wet = Bk.blob(r.signed() * 4, r.signed() * 3, 12, r, n: 9, wobble: 0.35, sy: 0.7);
      Bk.blurFill(c, wet, 0x550A1030, 3);
      Bk.rim(c, wet, 1.2, 1.2, 0x1EA8B8C4, 1.0, 0.8);
      for (var i = 0; i < 16; i++) {
        Bk.solid(c, Bk.circle(r.signed() * 20, r.signed() * 13, r.range(0.5, 1.4)),
            r.next() < 0.5 ? 0x66403428 : 0x550A1030);
      }
    } else if (kind == 1) {
      final blob = Bk.blob(0, 0, 26, r, n: 12, wobble: 0.3, sy: 0.75);
      _radialFill(c, blob, 27, 0xC0584E34);
      for (var i = 0; i < 3; i++) {
        final x0 = r.signed() * 12, y0 = r.signed() * 8;
        Bk.line(c, Bk.curve([x0, y0, x0 + r.signed() * 6, y0 + r.signed() * 4, x0 + r.signed() * 10, y0 + r.signed() * 6]),
            0x550A1030, 0.8);
      }
      for (var i = 0; i < 14; i++) {
        Bk.solid(c, Bk.circle(r.signed() * 20, r.signed() * 13, r.range(0.5, 1.5)),
            r.next() < 0.5 ? 0x55605040 : 0x660A1030);
      }
      for (var i = 0; i < 4; i++) {
        final x = r.signed() * 16, y = r.signed() * 10;
        final st = Bk.blob(x, y, r.range(1.6, 3.2), r, n: 6, wobble: 0.25);
        Bk.solid(c, st.shift(const Offset(0.7, 0.9)), 0x660A1030);
        Bk.dome(c, st, x - 0.8, y - 0.8, 3.5, 0xFF7A766A, hi: 0.2, lo: 0.45);
      }
    } else {
      final blob = Bk.blob(0, 0, 26, r, n: 12, wobble: 0.3, sy: 0.75);
      _radialFill(c, blob, 27, 0xB0456A3A);
      for (var i = 0; i < 40; i++) {
        Bk.solid(c, Bk.circle(r.signed() * 18, r.signed() * 12, r.range(0.3, 0.9)),
            r.next() < 0.5 ? 0x44648A44 : 0x44243A2A);
      }
    }
  }

  void _dRune(Canvas c, ArtRng r, int kind) {
    // faint, worn engraved glyph circle (the glow is added live)
    final ring = Bk.circle(0, 0, 18);
    Bk.line(c, ring, 0x440A1030, 3);
    Bk.line(c, ring, withA(_rune, 0.3), 0.9);
    final p = Path();
    if (kind == 0) {
      p
        ..moveTo(0, -12)
        ..lineTo(0, 12)
        ..moveTo(-7, -6)
        ..lineTo(7, 2)
        ..moveTo(-7, 3)
        ..lineTo(5, 10);
    } else if (kind == 1) {
      p
        ..moveTo(-9, 8)
        ..lineTo(0, -11)
        ..lineTo(9, 8)
        ..moveTo(-5, 1)
        ..lineTo(5, 1);
    } else {
      p
        ..moveTo(-8, -8)
        ..lineTo(8, 8)
        ..moveTo(8, -8)
        ..lineTo(-8, 8)
        ..moveTo(0, -12)
        ..lineTo(0, -4);
    }
    Bk.line(c, p, 0x660A1030, 3);
    Bk.line(c, p, withA(_rune, 0.5), 1.1);
    for (var i = 0; i < 6; i++) {
      final a = i / 6 * math.pi * 2;
      Bk.solid(c, Bk.circle(math.cos(a) * 22, math.sin(a) * 22, 0.8), withA(_rune, 0.3));
    }
    // moss / dirt eating the carving
    for (var i = 0; i < 3; i++) {
      Bk.blurFill(c, Bk.blob(r.signed() * 14, r.signed() * 14, r.range(3, 6), r, n: 6), 0x991E2618, 1.5);
    }
  }

  void _dTuft(Canvas c, ArtRng r, int kind) {
    const cols = [0xFF2E3D29, 0xFF263322, 0xFF384430, 0xFF1F2A1E, 0xFF34402A];
    const dry = [0xFF4E4A34, 0xFF59523A, 0xFF3E3C2A, 0xFF4A4630];
    final isDry = kind == 3;
    final n = isDry ? 13 : 9 + kind * 3;
    Bk.blurFill(c, Bk.oval(1, 2, 6, 2.6), 0x550A1030, 1.6);
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + r.signed() * (isDry ? 1.4 : 1.2);
      final l = r.range(6, isDry ? 15 : 13);
      final bx = r.signed() * 4, by = r.signed() * 2;
      final tip = Offset(bx + math.cos(a) * l, by + math.sin(a) * l);
      final w = r.range(0.9, 1.9);
      final p = Path()
        ..moveTo(bx - w, by)
        ..quadraticBezierTo(bx + math.cos(a) * l * 0.5 - w * 0.3, by + math.sin(a) * l * 0.5, tip.dx, tip.dy)
        ..quadraticBezierTo(bx + math.cos(a) * l * 0.5 + w * 0.3, by + math.sin(a) * l * 0.5, bx + w, by)
        ..close();
      final col = isDry ? dry[r.nextInt(dry.length)] : cols[r.nextInt(cols.length)];
      Bk.lin(c, p, Offset(bx, by), tip, [darkC(col, 0.5), col, lightC(col, 0.1)]);
    }
  }

  void _dFlowers(Canvas c, ArtRng r, int petal, int core) {
    _dTuftSmall(c, r);
    final n = 2 + r.nextInt(2);
    for (var i = 0; i < n; i++) {
      final x = r.signed() * 8, y = r.signed() * 6;
      final s = r.range(1.6, 2.4);
      for (var k = 0; k < 5; k++) {
        final a = k / 5 * math.pi * 2 + r.next();
        final pe = Bk.leaf(x, y, a, s * 1.6, s * 0.55);
        Bk.solid(c, pe.shift(const Offset(0.5, 0.6)), 0x660A1030);
        Bk.lin(c, pe, Offset(x, y), Offset(x + math.cos(a) * s * 1.6, y + math.sin(a) * s * 1.6),
            [darkC(petal, 0.4), petal]);
      }
      Bk.solid(c, Bk.circle(x, y, s * 0.4), core);
    }
  }

  void _dTuftSmall(Canvas c, ArtRng r) {
    for (var i = 0; i < 6; i++) {
      final a = -math.pi / 2 + r.signed() * 1.3;
      final l = r.range(5, 9);
      final bx = r.signed() * 6, by = r.signed() * 4;
      Bk.seg(c, bx, by, bx + math.cos(a) * l, by + math.sin(a) * l, 0xFF2A3824, 1.2);
    }
  }

  void _dBones(Canvas c, ArtRng r) {
    const bone = 0xFF6E6A5E;
    for (var i = 0; i < 2; i++) {
      final a = r.next() * math.pi;
      final x = r.signed() * 8, y = r.signed() * 6, l = r.range(5, 7.5);
      final x1 = x - math.cos(a) * l, y1 = y - math.sin(a) * l;
      final x2 = x + math.cos(a) * l, y2 = y + math.sin(a) * l;
      Bk.seg(c, x1 + 0.8, y1 + 1, x2 + 0.8, y2 + 1, 0x660A1030, 3);
      Bk.seg(c, x1, y1, x2, y2, darkC(bone, 0.35), 2.4);
      Bk.seg(c, x1, y1 - 0.3, x2, y2 - 0.3, bone, 1.4);
      for (final e in [
        [x1, y1],
        [x2, y2]
      ]) {
        for (final sd in [-1.0, 1.0]) {
          final ex = e[0] - math.sin(a) * sd * 1.1, ey = e[1] + math.cos(a) * sd * 1.1;
          Bk.dome(c, Bk.circle(ex, ey, 1.4), ex - 0.4, ey - 0.4, 2, bone, hi: 0.2, lo: 0.5);
        }
      }
    }
    // small skull (top-down)
    final sx = r.signed() * 6 + 6, sy = r.signed() * 4 - 4;
    final skull = Bk.oval(sx, sy, 4.4, 5.2);
    Bk.solid(c, skull.shift(const Offset(1, 1.2)), 0x770A1030);
    Bk.dome(c, skull, sx - 1.2, sy - 1.6, 6.5, bone, hi: 0.25, lo: 0.55);
    Bk.solid(c, Bk.oval(sx - 1.7, sy + 2.2, 1.2, 1.0), 0xFF15110E);
    Bk.solid(c, Bk.oval(sx + 1.7, sy + 2.2, 1.2, 1.0), 0xFF15110E);
    Bk.line(c, Bk.curve([sx, sy - 4.6, sx + 0.5, sy - 2, sx - 0.3, sy]), 0x55241E18, 0.5);
    Bk.blurFill(c, Bk.blob(sx - 2, sy - 3, 2.5, r, n: 6), 0x8833422B, 1);
  }

  void _dPebbles(Canvas c, ArtRng r) {
    final n = 2 + r.nextInt(4);
    const cols = [0xFF3E403C, 0xFF333532, 0xFF45443F];
    for (var i = 0; i < n; i++) {
      final x = r.signed() * 12, y = r.signed() * 9;
      final rr = r.range(1.8, 4.6);
      final p = Bk.blob(x, y, rr, r, n: 7, wobble: 0.2, sy: 0.8);
      Bk.solid(c, p.shift(Offset(rr * 0.3, rr * 0.4)), 0x770A1030);
      Bk.ol(c, p, 1.4, 0xFF141614);
      Bk.dome(c, p, x - rr * 0.35, y - rr * 0.4, rr * 1.5, cols[r.nextInt(cols.length)], hi: 0.28, lo: 0.55);
      Bk.spec(c, x - rr * 0.35, y - rr * 0.4, rr * 0.35, rr * 0.2, 0.3);
    }
  }

  void _dMushrooms(Canvas c, ArtRng r, int cap, int glow) {
    Bk.bakeGlow(c, 0, 0, 22, glow & 0xFFFFFF, 0.1);
    final n = 2 + r.nextInt(3);
    for (var i = 0; i < n; i++) {
      final x = r.signed() * 9, y = r.signed() * 7;
      final s = r.range(2.2, 4.2);
      final capP = Bk.circle(x, y, s);
      Bk.solid(c, capP.shift(Offset(s * 0.35, s * 0.45)), 0x770A1030);
      Bk.ol(c, capP, 1.4, 0xFF0A1030);
      Bk.dome(c, capP, x - s * 0.3, y - s * 0.3, s * 1.4, cap, hi: 0.22, lo: 0.55);
      for (var k = 0; k < 3; k++) {
        Bk.solid(c, Bk.circle(x + r.signed() * s * 0.5, y + r.signed() * s * 0.5, s * 0.14),
            withA(lightC(glow, 0.3), 0.85));
      }
      Bk.line(c, Bk.circle(x, y, s * 0.82), withA(glow, 0.35), 0.5);
    }
  }

  void _dFern(Canvas c, ArtRng r) {
    final n = 4 + r.nextInt(3);
    const cols = [0xFF24361F, 0xFF2C4026, 0xFF1E2C1B];
    Bk.blurFill(c, Bk.circle(1, 2, 10), 0x660A1030, 3);
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + r.next() * 0.5;
      final l = r.range(14, 22);
      final ex = math.cos(a) * l, ey = math.sin(a) * l;
      Bk.seg(c, 0, 0, ex, ey, 0xFF1A2616, 1.2);
      for (var k = 1; k < 8; k++) {
        final u = k / 8;
        final px = ex * u, py = ey * u;
        final ll = (1 - u) * 6 + 1.4;
        for (final sd in [-1.0, 1.0]) {
          final lf = Bk.leaf(px, py, a + sd * 1.05, ll, ll * 0.28);
          Bk.solid(c, lf, cols[(k + i) % 3]);
        }
      }
    }
  }

  void _dLeaves(Canvas c, ArtRng r) {
    const cols = [0xFF4A3424, 0xFF3A2A1E, 0xFF55402A, 0xFF33301E];
    for (var i = 0; i < 6; i++) {
      final x = r.signed() * 14, y = r.signed() * 12, a = r.next() * 6.28;
      final lf = Bk.leaf(x, y, a, r.range(4.5, 7.5), 2.0);
      Bk.solid(c, lf.shift(const Offset(0.7, 0.9)), 0x550A1030);
      final col = cols[r.nextInt(cols.length)];
      Bk.lin(c, lf, Offset(x, y), Offset(x + math.cos(a) * 6, y + math.sin(a) * 6), [darkC(col, 0.3), col]);
    }
  }

  void _dRubble(Canvas c, ArtRng r) {
    final n = 3 + r.nextInt(3);
    for (var i = 0; i < n; i++) {
      final x = r.signed() * 14, y = r.signed() * 10;
      final rr = r.range(2.6, 6.5);
      final pts = <double>[];
      const k = 5;
      for (var j = 0; j < k; j++) {
        final a = j / k * math.pi * 2 + r.signed() * 0.4;
        final d = rr * r.range(0.75, 1.1);
        pts..add(x + math.cos(a) * d)..add(y + math.sin(a) * d * 0.85);
      }
      final p = _chamfer(pts, 0.2);
      Bk.solid(c, p.shift(Offset(rr * 0.35, rr * 0.45)), 0x770A1030);
      Bk.ol(c, p, 1.4, 0xFF0A1030);
      Bk.dome(c, p, x - rr * 0.4, y - rr * 0.4, rr * 1.6, _stone, hi: 0.3, lo: 0.6);
      if (r.next() < 0.4) Bk.solid(c, Bk.circle(x - rr * 0.2, y - rr * 0.3, rr * 0.4), withA(_moss, 0.75));
    }
  }

  void _dBramble(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.blob(1, 2, 12, r, n: 8), 0x660A1030, 3);
    for (var i = 0; i < 6; i++) {
      final a = r.next() * math.pi * 2;
      final l = r.range(10, 20);
      final x0 = r.signed() * 4, y0 = r.signed() * 4;
      final mx = x0 + math.cos(a + 0.5) * l * 0.5, my = y0 + math.sin(a + 0.5) * l * 0.5;
      final ex = x0 + math.cos(a) * l, ey = y0 + math.sin(a) * l;
      final p = Path()
        ..moveTo(x0, y0)
        ..quadraticBezierTo(mx, my, ex, ey);
      Bk.line(c, p, 0xFF15100C, 2.0);
      Bk.line(c, p, 0xFF3A2C22, 1.0);
      for (var k = 1; k < 5; k++) {
        final u = k / 5;
        final tx = x0 + (ex - x0) * u + (mx - (x0 + ex) / 2) * 2 * u * (1 - u);
        final ty = y0 + (ey - y0) * u + (my - (y0 + ey) / 2) * 2 * u * (1 - u);
        final ta = a + (k.isEven ? 1.3 : -1.3);
        Bk.seg(c, tx, ty, tx + math.cos(ta) * 2.4, ty + math.sin(ta) * 2.4, 0xFF5A4A3A, 0.6);
        if (k == 2 || k == 4) {
          final lf = Bk.leaf(tx, ty, a - (k.isEven ? 0.9 : -0.9), 4.5, 1.6);
          Bk.solid(c, lf, k == 2 ? 0xFF25301E : 0xFF1E2819);
        }
      }
    }
    for (var i = 0; i < 3; i++) {
      final bx = r.signed() * 9, by = r.signed() * 9;
      Bk.solid(c, Bk.circle(bx + 0.4, by + 0.5, 1.4), 0x880A1030);
      Bk.solid(c, Bk.circle(bx, by, 1.2), 0xFF4A1218);
      Bk.solid(c, Bk.circle(bx - 0.4, by - 0.4, 0.4), 0x88D0A0A0);
    }
  }

  void _dTwigs(Canvas c, ArtRng r) {
    final n = 2 + r.nextInt(3);
    for (var i = 0; i < n; i++) {
      final a = r.next() * math.pi * 2;
      final l = r.range(10, 22);
      final x0 = r.signed() * 8, y0 = r.signed() * 8;
      final ex = x0 + math.cos(a) * l, ey = y0 + math.sin(a) * l;
      final mx = (x0 + ex) / 2 + r.signed() * 3, my = (y0 + ey) / 2 + r.signed() * 3;
      final p = Bk.curve([x0, y0, mx, my, ex, ey]);
      Bk.line(c, p.shift(const Offset(0.8, 1)), 0x550A1030, 1.8);
      Bk.line(c, p, 0xFF2E241B, 1.4);
      Bk.line(c, p.shift(const Offset(-0.3, -0.3)), 0x33A09078, 0.5);
      final ba = a + r.signed() * 0.9;
      Bk.seg(c, mx, my, mx + math.cos(ba) * l * 0.35, my + math.sin(ba) * l * 0.35, 0xFF2E241B, 0.9);
    }
  }

  void _dPuddle(Canvas c, ArtRng r) {
    final rim = Bk.blob(0, 0, 19, r, n: 14, wobble: 0.12, sy: 0.72);
    Bk.blurFill(c, rim, 0x88241C15, 3);
    final w = Bk.blob(0, 0, 14, r, n: 14, wobble: 0.12, sy: 0.68);
    Bk.lin(c, w, const Offset(-12, -8), const Offset(8, 8), const [0xD8324250, 0xD01A242C, 0xD0111820]);
    Bk.inner(c, w, 2.5, 0xFF0A1030, 0.45);
    Bk.rim(c, w, 1.5, 1.5, 0x3A8AA0AC, 1.0, 0.4);
    c.save();
    c.clipPath(w);
    Bk.blurFill(c, Bk.poly([-16, -2, -4, -10, 0, -8, -12, 2]), 0x2AA0B4C0, 1.5);
    c.restore();
    Bk.seg(c, -9, -3, -3, -4.2, 0x44B0C4D0, 0.8);
    Bk.seg(c, 2, 2.5, 6, 2, 0x22B0C4D0, 0.6);
    final lf = Bk.leaf(4, -2, 0.6, 4.5, 1.6);
    Bk.solid(c, lf, 0xCC3A2A1C);
  }

  void _dGlowDot(Canvas c) {
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset.zero, 38, const [
        Color(0xFFFFFFFF),
        Color(0x66FFFFFF),
        Color(0x14FFFFFF),
        Color(0x00FFFFFF),
      ], const [
        0,
        0.2,
        0.55,
        1
      ]);
    c.drawCircle(Offset.zero, 38, Bk.f);
    Bk.f.shader = null;
  }

  /// Small non-colliding decorations scattered over the map, culled to [view].
  /// Order: biome tints, ground patches, big ground decor (ponds, floors,
  /// circles), small props, big props (logs, ruins, bones), upright props,
  /// then one additive pass for every live glow / flame / firefly.
  /// Low graphics quality: no ambient light (glows, fireflies, flames).
  static bool lowQuality = false;

  /// Lit ground brightness (1 = as painted).
  double _groundGain = 1;
  set groundGain(double g) {
    if (g == _groundGain) return;
    _groundGain = g;
    _groundPaint.colorFilter = g == 1
        ? null
        : ColorFilter.matrix(<double>[g, 0, 0, 0, 0, 0, g, 0, 0, 0, 0, 0, g, 0, 0, 0, 0, 0, 1, 0]);
  }

  void drawDecor(Canvas c, Rect view, double time) {
    // biome ground tints (few huge soft blobs, one atlas call)
    var n = 0;
    final gr = _spriteRects[_glowSpriteIndex];
    for (final d in _tints) {
      final rr = d.scale * 38;
      if (d.x + rr < view.left || d.x - rr > view.right || d.y + rr < view.top || d.y - rr > view.bottom) continue;
      if (n >= _maxAtlas) break;
      _put(n, d.x, d.y, d.scale, 0, gr, _atlasCell);
      _cols[n] = _tintCols[d.glow];
      n++;
    }
    if (n > 0) {
      c.drawRawAtlas(_atlas, Float32List.sublistView(_xf, 0, n * 4), Float32List.sublistView(_rc, 0, n * 4),
          Int32List.sublistView(_cols, 0, n), BlendMode.modulate, null, _atlasPaint);
    }
    const m = 110.0;
    final gx0 = ((view.left - m) / _cell).floor().clamp(0, _gridN - 1);
    final gx1 = ((view.right + m) / _cell).floor().clamp(0, _gridN - 1);
    final gy0 = ((view.top - m) / _cell).floor().clamp(0, _gridN - 1);
    final gy1 = ((view.bottom + m) / _cell).floor().clamp(0, _gridN - 1);
    for (final layer in const [0, 2, 1, 3, 4]) {
      final bigL = layer == 2 || layer == 3;
      final half = bigL ? _bigCell : _atlasCell; // atlas px half size at res 2
      n = 0;
      for (var gy = gy0; gy <= gy1; gy++) {
        for (var gx = gx0; gx <= gx1; gx++) {
          for (final i in _grid[gy * _gridN + gx]) {
            final d = _decor[i];
            if (d.layer != layer || d.hide || d.onPath) continue;
            final r = d.rad * d.scale + 10;
            if (d.x < view.left - r || d.x > view.right + r || d.y < view.top - r || d.y > view.bottom + r) continue;
            if (n >= _maxAtlas) break;
            _put(n, d.x, d.y, d.scale, d.rot, bigL ? _bigRects[d.sprite] : _spriteRects[d.sprite], half);
            n++;
          }
        }
      }
      if (n > 0) {
        c.drawRawAtlas(bigL ? _atlasBig : _atlas, Float32List.sublistView(_xf, 0, n * 4),
            Float32List.sublistView(_rc, 0, n * 4), null, null, null, _atlasPaint);
      }
    }
    // live light: glows, flames, fireflies (additive, one call)
    if (lowQuality) return;
    n = 0;
    for (var gy = gy0; gy <= gy1; gy++) {
      for (var gx = gx0; gx <= gx1; gx++) {
        for (final i in _grid[gy * _gridN + gx]) {
          final d = _decor[i];
          if (d.glow == 0 || d.hide || d.onPath) continue;
          final r = d.rad * d.scale + 30;
          if (d.x < view.left - r || d.x > view.right + r || d.y < view.top - r || d.y > view.bottom + r) continue;
          if (n >= _maxAtlas - 16) break;
          final ph = d.phase;
          final s = d.scale;
          switch (d.glow) {
            case 1: // mushrooms
              final p = 0.5 + 0.5 * math.sin(time * 1.9 + ph);
              n = _glowAt(n, d.x, d.y, 16 * s * (0.9 + p * 0.2), d.sprite == 14 ? 0x9A6AE0 : 0x4FD0C4,
                  0.2 + p * 0.22);
            case 2: // runes
              final p = 0.5 + 0.5 * math.sin(time * 1.1 + ph);
              n = _glowAt(n, d.x, d.y, (d.sprite == 34 ? 36 : 26) * s * (0.9 + p * 0.2), _runeGlow,
                  0.12 + p * 0.16);
            case 3: // moonbells
              final p = 0.5 + 0.5 * math.sin(time * 1.6 + ph);
              n = _glowAt(n, d.x, d.y, 22 * s, 0x6FD8F0, 0.12 + p * 0.14);
            case 4: // crystals
              final p = 0.5 + 0.5 * math.sin(time * 2.3 + ph);
              n = _glowAt(n, d.x, d.y, 22 * s * (0.9 + p * 0.15), d.sprite == 31 ? 0x30B0A8 : 0x8050D0,
                  0.07 + p * 0.09);
              final tw = math.sin(time * 3.1 + ph * 3);
              if (tw > 0.85) {
                n = _glowAt(n, d.x - 4 * s, d.y - 6 * s, 3, 0xFFFFFF, (tw - 0.85) * 5);
              }
            case 5: // brazier fire
              final f1 = math.sin(time * 13 + ph), f2 = math.sin(time * 7.3 + ph * 2);
              n = _glowAt(n, d.x, d.y, 44 * s * (0.95 + f1 * 0.04), 0xFF7A30, 0.2 + f2 * 0.04);
              n = _flameAt(n, d.x + 3 * s, d.y + 1, s * (0.5 + f2 * 0.05), math.sin(time * 4.4 + ph) * 0.14, 0.8);
              n = _flameAt(n, d.x - 2.5 * s, d.y + 1.5, s * (0.45 + f1 * 0.05), math.sin(time * 3.7 + ph) * 0.14, 0.8);
              n = _flameAt(n, d.x, d.y + 2, s * (0.78 + f1 * 0.07 + f2 * 0.04), math.sin(time * 5 + ph) * 0.1, 1);
              final e = (time * 0.9 + ph) % 1.0;
              n = _glowAt(n, d.x + math.sin(time * 3 + ph) * 4 * s, d.y - 8 * s - e * 34 * s, 2.2, 0xFFB050,
                  (1 - e) * 0.9);
            case 6: // candles
              n = _glowAt(n, d.x, d.y - 6 * s, 26 * s, 0xFFB060, 0.18 + 0.03 * math.sin(time * 9 + ph));
              for (var k = 0; k < 4; k++) {
                final fx = d.x + _candleXY[k * 2] * s, fy = d.y + (_candleXY[k * 2 + 1] - _candleH[k] - 1.2) * s;
                final f = math.sin(time * (11 + k) + ph + k);
                n = _flameAt(n, fx, fy, s * (0.15 + f * 0.015), f * 0.08, 0.95);
              }
            case 7: // fireflies (ponds, meadows)
              n = _fireflies(n, d.x, d.y, d.rad * s, 4, ph, time);
            case 8: // fairy ring
              final p = 0.5 + 0.5 * math.sin(time * 1.3 + ph);
              n = _glowAt(n, d.x, d.y, 86 * s, 0x4FD8D0, 0.1 + p * 0.08);
              n = _fireflies(n, d.x, d.y, 40 * s, 5, ph, time);
            case 9: // ritual circle
              final p = 0.5 + 0.5 * math.sin(time * 0.9 + ph);
              n = _glowAt(n, d.x, d.y, 92 * s, _runeGlow, 0.1 + p * 0.12);
              n = _glowAt(n, d.x, d.y, 26 * s, 0x9AF4F0, 0.12 + p * 0.18);
            case 10: // glowing mushroom ring
              final p = 0.5 + 0.5 * math.sin(time * 1.7 + ph);
              n = _glowAt(n, d.x, d.y, 40 * s, 0x4FD0C4, 0.1 + p * 0.12);
            case 11: // crystal field
              final p = 0.5 + 0.5 * math.sin(time * 1.5 + ph);
              n = _glowAt(n, d.x, d.y, 80 * s, 0x9050F0, 0.12 + p * 0.12);
              final tw = math.sin(time * 2.7 + ph * 3);
              if (tw > 0.7) n = _glowAt(n, d.x + 20 * s, d.y + 10 * s, 4, 0xFFFFFF, (tw - 0.7) * 3);
          }
        }
      }
    }
    if (n > 0) {
      c.drawRawAtlas(_atlas, Float32List.sublistView(_xf, 0, n * 4), Float32List.sublistView(_rc, 0, n * 4),
          Int32List.sublistView(_cols, 0, n), BlendMode.modulate, null, _atlasGlow);
    }
  }

  // ---------------------------------------------------------------- rich decor (v3)
  // Punchy style: bold dark ink edge, 3-tone cel shading (hard crescents from
  // Path.combine), saturated accents on a dark-fantasy base. All baked.
  static const int _ink = 0xFF0A1030;

  static void _inkP(Canvas c, Path p, double w) {
    Bk.s
      ..shader = null
      ..maskFilter = null
      ..color = const Color(_ink)
      ..strokeWidth = w * 2;
    c.drawPath(p, Bk.s);
  }

  /// Ink edge + base + hard shadow crescent (away from light) + hard light crescent.
  static void _cel(Canvas c, Path p, int base,
      {double ow = 1.2, double d = 2.2, double h = 1.0, double shK = 0.45, double hiK = 0.28}) {
    if (ow > 0) _inkP(c, p, ow);
    Bk.solid(c, p, base);
    if (d > 0) {
      Bk.solid(c, Path.combine(PathOperation.difference, p, p.shift(Offset(kLightX * d, kLightY * d))),
          darkC(base, shK));
    }
    if (h > 0) {
      Bk.solid(c, Path.combine(PathOperation.difference, p, p.shift(Offset(-kLightX * h, -kLightY * h))),
          lightC(base, hiK));
    }
  }

  static Path _petals(double x, double y, double s, int n, double rot, [double len = 1.5, double wid = 0.75]) {
    final p = Path();
    for (var k = 0; k < n; k++) {
      p.addPath(Bk.leaf(x, y, rot + k / n * math.pi * 2, s * len, s * wid), Offset.zero);
    }
    return p;
  }

  static void _leafBed(Canvas c, ArtRng r, int leaf, int n, double rx, double ry) {
    Bk.blurFill(c, Bk.oval(1.5, 2.5, rx + 4, ry + 3), 0x660A1030, 3);
    for (var i = 0; i < n; i++) {
      final a = r.next() * 6.28;
      final x0 = r.signed() * rx * 0.5, y0 = r.signed() * ry * 0.5;
      final l = r.range(8, 13);
      final lf = Bk.leaf(x0, y0, a, l, r.range(2.4, 3.4));
      _cel(c, lf, i.isEven ? leaf : darkC(leaf, 0.18), ow: 0.6, d: 1.0, h: 0.6);
      Bk.seg(c, x0, y0, x0 + math.cos(a) * l * 0.7, y0 + math.sin(a) * l * 0.7, darkC(leaf, 0.45), 0.4);
    }
  }

  /// Flower patch: leaf rosette + [n] five-petal blooms.
  void _dBloom(Canvas c, ArtRng r, int petal, int core, {int leaf = 0xFF2F4A27, int n = 5, bool bell = false}) {
    _leafBed(c, r, leaf, 10, 22, 16);
    for (var i = 0; i < n; i++) {
      final x = r.signed() * 13, y = r.signed() * 10;
      final s = r.range(2.6, 3.8);
      final rot = r.next() * 6.28;
      final fl = bell
          ? Bk.smooth([
              for (var k = 0; k < 10; k++) ...[
                x + math.cos(rot + k / 10 * 6.283) * s * (k.isEven ? 1.45 : 1.05),
                y + math.sin(rot + k / 10 * 6.283) * s * (k.isEven ? 1.45 : 1.05),
              ]
            ])
          : _petals(x, y, s, 5, rot);
      Bk.solid(c, fl.shift(const Offset(0.9, 1.1)), 0x880A1030);
      _cel(c, fl, petal, ow: 0.65, d: 1.1, h: 0.7, hiK: 0.38);
      if (bell) {
        Bk.solid(c, Bk.circle(x, y, s * 0.62), darkC(petal, 0.55));
        Bk.solid(c, Bk.circle(x, y, s * 0.36), core);
        Bk.solid(c, Bk.circle(x - s * 0.1, y - s * 0.12, s * 0.16), 0xFFFFFFFF);
      } else {
        Bk.solid(c, Bk.circle(x, y, s * 0.45), darkC(core, 0.3));
        Bk.solid(c, Bk.circle(x - s * 0.08, y - s * 0.1, s * 0.32), core);
        Bk.solid(c, Bk.circle(x - s * 0.16, y - s * 0.2, s * 0.12), lightC(core, 0.7));
      }
    }
  }

  void _dShroomRing(Canvas c, ArtRng r, int cap, int spot, bool glow) {
    // lusher, darker grass ring (fairy ring)
    final ring = Bk.circle(0, 0, 26);
    Bk.s
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
      ..color = const Color(0x88182A14)
      ..strokeWidth = 9;
    c.drawPath(ring, Bk.s);
    Bk.s.maskFilter = null;
    if (glow) Bk.bakeGlow(c, 0, 0, 36, spot & 0xFFFFFF, 0.1);
    final n = 10 + r.nextInt(4);
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + r.signed() * 0.2;
      final d = 25 + r.signed() * 3.5;
      final x = math.cos(a) * d, y = math.sin(a) * d;
      final s = r.range(2.2, 4.4);
      final p = Bk.oval(x, y, s, s * 0.92);
      Bk.solid(c, p.shift(Offset(s * 0.45, s * 0.6)), 0x990A1030);
      if (glow) Bk.bakeGlow(c, x, y, s * 3, spot & 0xFFFFFF, 0.22);
      _cel(c, p, cap, ow: 0.75, d: s * 0.5, h: s * 0.28, hiK: 0.32);
      for (var k = 0; k < 3; k++) {
        final sx = x + r.signed() * s * 0.5, sy = y + r.signed() * s * 0.5;
        Bk.solid(c, Bk.circle(sx, sy, s * r.range(0.12, 0.2)), spot);
      }
    }
  }

  static void _skull(Canvas c, ArtRng r, double sx, double sy, double s) {
    const bone = 0xFFCDBF9C;
    const horn = 0xFF4E4236;
    c.save();
    c.translate(sx, sy);
    c.scale(s);
    // horns (behind)
    for (final sd in [-1.0, 1.0]) {
      final hp = Path()
        ..moveTo(-5, sd * 4.5)
        ..quadraticBezierTo(-14, sd * 9, -18, sd * 17)
        ..quadraticBezierTo(-17, sd * 21, -12, sd * 23)
        ..quadraticBezierTo(-15, sd * 18, -12, sd * 12)
        ..quadraticBezierTo(-8, sd * 8, -2, sd * 6.5)
        ..close();
      Bk.solid(c, hp.shift(const Offset(1.4, 1.8)), 0x880A1030);
      _cel(c, hp, horn, ow: 0.8, d: 1.6, h: 0.8, hiK: 0.3);
      for (var k = 1; k < 4; k++) {
        final u = k / 4.0;
        Bk.seg(c, -5 - 10 * u, sd * (5 + 9 * u), -7 - 10 * u, sd * (7 + 10 * u), darkC(horn, 0.5), 0.5);
      }
    }
    // cranium + muzzle
    final head = Path()
      ..addOval(Rect.fromCenter(center: const Offset(-3, 0), width: 15, height: 16))
      ..addRRect(RRect.fromLTRBR(-1, -4.6, 11, 4.6, const Radius.circular(4)));
    final skull = Path.combine(PathOperation.union, head, Bk.circle(-3, 0, 0.1));
    Bk.solid(c, skull.shift(const Offset(1.6, 2)), 0x990A1030);
    _cel(c, skull, bone, ow: 0.85, d: 2.0, h: 1.0, hiK: 0.3);
    for (final sd in [-1.0, 1.0]) {
      final eye = Bk.oval(1.5, sd * 3.6, 2.4, 1.8);
      Bk.solid(c, eye, 0xFF0A1030);
      Bk.solid(c, Bk.circle(9.5, sd * 1.4, 0.8), 0xFF1A1410);
    }
    Bk.line(c, Bk.curve([-9, -1, -6, 0.5, -4, -0.6, -1, 1]), darkC(bone, 0.55), 0.5);
    Bk.blurFill(c, Bk.blob(-6, -3, 2.4, r, n: 6), 0xAA3A5A26, 0.8);
    c.restore();
  }

  void _dSkull(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(2, 2, 22, 16), 0x550A1030, 4);
    // scattered small bones
    for (var i = 0; i < 3; i++) {
      final a = r.next() * math.pi;
      final x = r.signed() * 16, y = 8 + r.signed() * 8, l = r.range(4, 6.5);
      final p = Bk.poly([
        x - math.cos(a) * l - math.sin(a) * 1.1, y - math.sin(a) * l + math.cos(a) * 1.1,
        x + math.cos(a) * l - math.sin(a) * 1.1, y + math.sin(a) * l + math.cos(a) * 1.1,
        x + math.cos(a) * l + math.sin(a) * 1.1, y + math.sin(a) * l - math.cos(a) * 1.1,
        x - math.cos(a) * l + math.sin(a) * 1.1, y - math.sin(a) * l - math.cos(a) * 1.1,
      ]);
      _cel(c, p, 0xFFBFB190, ow: 0.6, d: 0.8, h: 0.5);
    }
    _skull(c, r, 4, -3, 1.1);
  }

  static void _shard(Canvas c, double x, double y, double a, double len, double w, int col, [double ow = 0.8]) {
    final ca = math.cos(a), sa = math.sin(a);
    Offset t(double u, double v) => Offset(x + ca * u - sa * v, y + sa * u + ca * v);
    final b0 = t(0, -w * 0.5), m0 = t(len * 0.62, -w * 0.62), tip = t(len, 0), m1 = t(len * 0.62, w * 0.62),
        b1 = t(0, w * 0.5), mid = t(len * 0.62, 0), base = t(0, 0);
    final all = Path()
      ..moveTo(b0.dx, b0.dy)
      ..lineTo(m0.dx, m0.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(m1.dx, m1.dy)
      ..lineTo(b1.dx, b1.dy)
      ..close();
    Bk.solid(c, all.shift(const Offset(1.8, 2.4)), 0x770A1030);
    _inkP(c, all, ow);
    // lit face is the one toward the light
    final litLeft = (-sa * kLightX + ca * kLightY) < 0;
    final left = Path()
      ..moveTo(b0.dx, b0.dy)
      ..lineTo(m0.dx, m0.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(mid.dx, mid.dy)
      ..lineTo(base.dx, base.dy)
      ..close();
    final right = Path()
      ..moveTo(b1.dx, b1.dy)
      ..lineTo(m1.dx, m1.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(mid.dx, mid.dy)
      ..lineTo(base.dx, base.dy)
      ..close();
    Bk.solid(c, left, litLeft ? lightC(col, 0.32) : darkC(col, 0.38));
    Bk.solid(c, right, litLeft ? darkC(col, 0.38) : lightC(col, 0.32));
    Bk.seg(c, base.dx, base.dy, tip.dx, tip.dy, withA(lightC(col, 0.75), 0.85), 0.5);
    final g = t(len * 0.78, (litLeft ? -1 : 1) * w * 0.18);
    Bk.solid(c, Bk.circle(g.dx, g.dy, w * 0.12), 0xEEFFFFFF);
  }

  static void _crystalCluster(Canvas c, ArtRng r, double x, double y, double s, int col) {
    Bk.bakeGlow(c, x, y, 22 * s, col & 0xFFFFFF, 0.16);
    final rub = Bk.blob(x, y, 6 * s, r, n: 7, wobble: 0.3);
    _cel(c, rub, 0xFF2A2630, ow: 0.8, d: 1.4, h: 0.6);
    final n = 4 + r.nextInt(3);
    final base = r.next() * 6.28;
    final list = <List<double>>[];
    for (var i = 0; i < n; i++) {
      list.add([base + i / n * 6.28 + r.signed() * 0.4, r.range(9, 20) * s, r.range(3.4, 5.8) * s]);
    }
    list.sort((a, b) => b[1].compareTo(a[1]));
    for (final sh in list) {
      _shard(c, x + math.cos(sh[0]) * 1.5 * s, y + math.sin(sh[0]) * 1.5 * s, sh[0], sh[1], sh[2], col);
    }
    _shard(c, x, y, base + 0.4, 8 * s, 4.6 * s, lightC(col, 0.1));
  }

  void _dCrystals(Canvas c, ArtRng r, int col) {
    // embedded in a rocky outcrop so it reads as terrain, not as a pickup
    Bk.blurFill(c, Bk.oval(1, 2, 20, 16), 0x880A1030, 3);
    for (var i = 0; i < 4; i++) {
      final a = i / 4 * 6.28 + r.next();
      final p = Bk.blob(math.cos(a) * 9, math.sin(a) * 7, r.range(4.5, 7), r, n: 7, wobble: 0.25);
      Bk.solid(c, p.shift(const Offset(1.4, 1.8)), 0x990A1030);
      _cel(c, p, 0xFF3A3A40, ow: 0.9, d: 1.6, h: 0.8, hiK: 0.2);
    }
    _crystalCluster(c, r, 0, 0, 0.9, col);
    for (var i = 0; i < 2; i++) {
      final a = r.next() * 6.28;
      _shard(c, math.cos(a) * 20, math.sin(a) * 15, r.next() * 6.28, r.range(5, 8), r.range(2.4, 3.2), col, 0.6);
    }
  }

  static void _blades(Canvas c, ArtRng r, double cx, double cy, int n, double l0, double l1, List<int> cols,
      {double spread = 1.25, double w0 = 1.3, double w1 = 2.3, double ow = 0.55}) {
    final ps = <Path>[];
    final cs = <int>[];
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + r.signed() * spread;
      final l = r.range(l0, l1);
      final bx = cx + r.signed() * 4, by = cy + r.signed() * 2.5;
      final bend = r.signed() * 0.35;
      final tip = Offset(bx + math.cos(a + bend) * l, by + math.sin(a + bend) * l);
      final w = r.range(w0, w1);
      final mx = bx + math.cos(a) * l * 0.5, my = by + math.sin(a) * l * 0.5;
      ps.add(Path()
        ..moveTo(bx - w, by)
        ..quadraticBezierTo(mx - w * 0.4, my, tip.dx, tip.dy)
        ..quadraticBezierTo(mx + w * 0.4, my, bx + w, by)
        ..close());
      cs.add(cols[r.nextInt(cols.length)]);
    }
    for (final p in ps) {
      _inkP(c, p, ow);
    }
    for (var i = 0; i < ps.length; i++) {
      final b = ps[i].getBounds();
      Bk.lin(c, ps[i], Offset(b.center.dx, b.bottom), Offset(b.center.dx, b.top),
          [darkC(cs[i], 0.55), cs[i], lightC(cs[i], 0.22)], const [0, 0.55, 1]);
    }
  }

  void _dTallGrass(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(2, 3, 12, 5), 0x770A1030, 2.5);
    _blades(c, r, 0, 6, 17, 12, 24, const [0xFF3F5E2C, 0xFF4E6E30, 0xFF35532A, 0xFF5A7A34]);
  }

  static void _reedClump(Canvas c, ArtRng r, double x, double y, double s) {
    c.save();
    c.translate(x, y);
    c.scale(s);
    Bk.blurFill(c, Bk.oval(2, 3, 10, 4), 0x770A1030, 2.5);
    _blades(c, r, 0, 6, 11, 16, 28, const [0xFF4A5E30, 0xFF5E6E36, 0xFF3A4E2A],
        spread: 0.7, w0: 0.9, w1: 1.5);
    for (var i = 0; i < 3; i++) {
      final x0 = r.signed() * 6, y0 = -r.range(14, 24);
      Bk.seg(c, x0 * 0.3, 4, x0, y0 + 3, 0xFF2E3A20, 0.7);
      final cat = RRect.fromLTRBR(x0 - 1.4, y0 - 4, x0 + 1.4, y0 + 3.5, const Radius.circular(1.4));
      final p = Path()..addRRect(cat);
      _cel(c, p, 0xFF6A4226, ow: 0.5, d: 0.8, h: 0.5, hiK: 0.3);
    }
    c.restore();
  }

  void _dReeds(Canvas c, ArtRng r) => _reedClump(c, r, 0, 8, 1.0);

  static Path _glyph(ArtRng r, double x, double y, double s) {
    final p = Path();
    final k = r.nextInt(4);
    if (k == 0) {
      p
        ..moveTo(x, y - s)
        ..lineTo(x, y + s)
        ..moveTo(x - s * 0.6, y - s * 0.4)
        ..lineTo(x + s * 0.6, y + s * 0.2);
    } else if (k == 1) {
      p
        ..moveTo(x - s * 0.7, y + s)
        ..lineTo(x, y - s)
        ..lineTo(x + s * 0.7, y + s);
    } else if (k == 2) {
      p
        ..moveTo(x - s * 0.6, y - s)
        ..lineTo(x + s * 0.6, y)
        ..lineTo(x - s * 0.6, y + s);
    } else {
      p
        ..addOval(Rect.fromCircle(center: Offset(x, y), radius: s * 0.55))
        ..moveTo(x, y - s)
        ..lineTo(x, y + s);
    }
    return p;
  }

  void _dRuneBold(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.circle(0, 0, 30), 0x660A1030, 4);
    void groove(Path p, double w) {
      Bk.line(c, p, 0xAA0A1030, w + 1.8);
      Bk.line(c, p.shift(const Offset(0.5, 0.6)), withA(lightC(_stone, 0.2), 0.35), 0.6);
      Bk.line(c, p, withA(_rune, 0.85), w);
    }

    groove(Bk.circle(0, 0, 26), 1.1);
    groove(Bk.circle(0, 0, 19), 0.8);
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * math.pi * 2 + math.pi / 8;
      groove(_glyph(r, math.cos(a) * 22.5, math.sin(a) * 22.5, 2.2), 0.6);
    }
    final core = Path()
      ..moveTo(0, -12)
      ..lineTo(10.4, 6)
      ..lineTo(-10.4, 6)
      ..close()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 4));
    groove(core, 1.0);
    for (var i = 0; i < 3; i++) {
      Bk.blurFill(c, Bk.blob(r.signed() * 20, r.signed() * 20, r.range(3, 6), r, n: 6), 0x991E2618, 1.5);
    }
  }

  // upright props (never rotated; drawn after other decor)
  void _dBrazier(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(4, 5, 14, 11), 0x990A1030, 3);
    Bk.bakeGlow(c, 0, 0, 34, 0xFF7A30, 0.16);
    // three clawed legs
    for (var i = 0; i < 3; i++) {
      final a = i / 3 * math.pi * 2 + math.pi / 6;
      final leg = Bk.curve([
        math.cos(a) * 6, math.sin(a) * 6,
        math.cos(a + 0.25) * 11, math.sin(a + 0.25) * 11,
        math.cos(a) * 14, math.sin(a) * 14
      ]);
      Bk.line(c, leg, _ink, 3.4);
      Bk.line(c, leg, 0xFF3A3634, 1.8);
      Bk.solid(c, Bk.circle(math.cos(a) * 14, math.sin(a) * 14, 1.6), 0xFF2A2624);
    }
    final rim = Bk.circle(0, 0, 10);
    _cel(c, rim, 0xFF4A4440, ow: 1.2, d: 2.0, h: 1.0, hiK: 0.35);
    final bowl = Bk.circle(0.4, 0.5, 7.6);
    Bk.solid(c, bowl, 0xFF0A1030);
    // coals
    for (var i = 0; i < 9; i++) {
      final x = r.signed() * 4.6, y = r.signed() * 4.6;
      final p = Bk.blob(x, y, r.range(1.3, 2.4), r, n: 6, wobble: 0.25);
      final hot = r.next();
      Bk.solid(c, p, hot < 0.4 ? 0xFFF08A2A : (hot < 0.75 ? 0xFFB0381A : 0xFF3A1A12));
    }
    Bk.bakeGlow(c, 0, 0, 8, 0xFFB040, 0.7);
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * math.pi * 2;
      Bk.rivet(c, math.cos(a) * 9, math.sin(a) * 9, 0.7, 0xFF6A625A);
    }
  }

  void _dBanner(Canvas c, ArtRng r, int cloth, int trim) {
    // ground shadow (pole + cloth, cast to the bottom-right)
    final sh = Path()
      ..moveTo(0, 16)
      ..lineTo(24, 30)
      ..lineTo(30, 30)
      ..lineTo(36, 26)
      ..lineTo(26, 18)
      ..close();
    Bk.blurFill(c, sh, 0x770A1030, 2.5);
    Bk.blurFill(c, Bk.oval(1, 17, 6, 2.5), 0x990A1030, 1.5);
    // stone foot
    final foot = _chamfer([-5, 13, 5, 13, 6, 19, -6, 19], 0.25);
    _cel(c, foot, 0xFF4A4C48, ow: 0.9, d: 1.4, h: 0.7);
    // pole
    Bk.seg(c, 0, 16, 0, -27, _ink, 3.4);
    Bk.seg(c, 0, 16, 0, -27, 0xFF4A3424, 1.8);
    Bk.seg(c, -0.4, 14, -0.4, -26, 0xFF7A5A3A, 0.5);
    // cloth
    final cl = Path()..moveTo(-8.5, -24);
    cl.lineTo(8.5, -24);
    cl.quadraticBezierTo(10, -10, 8.8, 3);
    final teeth = [8.8, 3.0, 6.0, 7.5, 3.2, 2.6, 0.4, 8.6, -2.6, 3.4, -5.0, 7.0, -8.0, 2.0];
    for (var i = 2; i < teeth.length; i += 2) {
      cl.lineTo(teeth[i], teeth[i + 1]);
    }
    cl.quadraticBezierTo(-9.4, -10, -8.5, -24);
    cl.close();
    _cel(c, cl, cloth, ow: 1.0, d: 2.4, h: 0.9, hiK: 0.3);
    c.save();
    c.clipPath(cl);
    for (final fx in [-3.5, 3.0]) {
      Bk.blurFill(c, Bk.oval(fx, -6, 1.4, 16), withA(darkC(cloth, 0.6), 0.6), 1.2);
    }
    Bk.seg(c, -9, -21.5, 9, -21.5, trim, 1.2);
    // sigil: echo eye
    Bk.line(c, Bk.circle(0, -10, 4.4), trim, 0.9);
    Bk.solid(c, Bk.circle(0, -10, 1.6), trim);
    Bk.line(c, Bk.curve([-6.5, -10, 0, -15.5, 6.5, -10]), trim, 0.6);
    Bk.line(c, Bk.curve([-6.5, -10, 0, -4.5, 6.5, -10]), trim, 0.6);
    c.restore();
    // crossbar + finials
    Bk.seg(c, -10.5, -24.5, 10.5, -24.5, _ink, 3.0);
    Bk.seg(c, -10.5, -24.5, 10.5, -24.5, 0xFF5A4030, 1.5);
    for (final x in [-11.0, 11.0]) {
      Bk.gem(c, x, -24.5, 1.2, trim, setting: 0xFF3A3028);
    }
    Bk.rivet(c, 0, -28, 1.6, trim);
  }

  void _dFlame(Canvas c) {
    final outer = Path()
      ..moveTo(0, 12)
      ..cubicTo(9, 10, 8, -2, 3, -10)
      ..quadraticBezierTo(1, -16, 0, -26)
      ..quadraticBezierTo(-2, -15, -4, -9)
      ..cubicTo(-9, -1, -9, 10, 0, 12)
      ..close();
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6)
      ..shader = lg(const Offset(0, 12), const Offset(0, -26), const [
        Color(0xFFFFB040),
        Color(0xFFF06A1A),
        Color(0xAAB02A10),
        Color(0x00701000),
      ], const [
        0,
        0.35,
        0.7,
        1
      ]);
    c.drawPath(outer, Bk.f);
    final inner = Path()
      ..moveTo(0, 10)
      ..cubicTo(5, 8, 4, 0, 1.5, -5)
      ..quadraticBezierTo(0.5, -9, 0, -14)
      ..quadraticBezierTo(-1, -8, -2.5, -4)
      ..cubicTo(-5, 1, -5, 8, 0, 10)
      ..close();
    Bk.f.shader = lg(const Offset(0, 10), const Offset(0, -14), const [
      Color(0xFFFFFCE8),
      Color(0xFFFFE08A),
      Color(0x00FFB040),
    ]);
    c.drawPath(inner, Bk.f);
    Bk.f
      ..shader = null
      ..maskFilter = null;
  }

  // candle positions (fixed, so the live flames line up)
  static const List<double> _candleXY = [-6, -2, 3, -6, 7, 3, -1, 6];
  static const List<double> _candleH = [7, 10, 5, 6];

  void _dCandles(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(1, 2, 16, 12), 0x660A1030, 3);
    final pool = Bk.blob(0.5, 1, 12, r, n: 10, wobble: 0.22, sy: 0.8);
    _cel(c, pool, 0xFFB8AC90, ow: 0.7, d: 1.0, h: 0.5, shK: 0.3);
    for (var i = 0; i < 4; i++) {
      final x = _candleXY[i * 2], y = _candleXY[i * 2 + 1];
      final h = _candleH[i];
      final body = Path()..addRRect(RRect.fromLTRBR(x - 2.2, y - h, x + 2.2, y + 1.2, const Radius.circular(1.6)));
      Bk.solid(c, body.shift(const Offset(1.4, 1.2)), 0x770A1030);
      _cel(c, body, 0xFFE2D6B8, ow: 0.6, d: 1.0, h: 0.5, shK: 0.35);
      Bk.solid(c, Bk.oval(x, y - h, 2.2, 1.1), 0xFFF2EAD4);
      Bk.seg(c, x + 1.2, y - h + 0.5, x + 1.6, y - h + 3.5, 0xFFF4ECD8, 0.8);
      Bk.seg(c, x, y - h, x, y - h - 1.4, 0xFF1A1410, 0.6);
    }
  }

  void _dShieldSword(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(4, 4, 24, 16), 0x550A1030, 3);
    // broken sword under the shield
    final blade = Bk.poly([-2, 9.5, 22, 10.2, 25, 12, 23, 13.6, -2, 14.5]);
    Bk.solid(c, blade.shift(const Offset(1.2, 1.6)), 0x880A1030);
    _cel(c, blade, 0xFF8A9098, ow: 0.8, d: 1.2, h: 0.7, hiK: 0.4);
    Bk.seg(c, 0, 12, 21, 12, 0x99D8E0E8, 0.4);
    Bk.blurFill(c, Bk.circle(10, 12.5, 2), 0x887A3A18, 1);
    final guard = Path()..addRRect(RRect.fromLTRBR(-4.5, 6, -2, 18, const Radius.circular(1)));
    _cel(c, guard, 0xFF6A5A3A, ow: 0.7, d: 0.8, h: 0.4);
    final grip = Path()..addRRect(RRect.fromLTRBR(-11, 10.4, -4.5, 13.6, const Radius.circular(1)));
    _cel(c, grip, 0xFF3A2418, ow: 0.6, d: 0.6, h: 0.3);
    Bk.rivet(c, -12.5, 12, 1.8, 0xFF7A6A44);
    // round shield
    final sh = Bk.circle(-4, -4, 13);
    Bk.solid(c, sh.shift(const Offset(2, 2.6)), 0x990A1030);
    _cel(c, sh, 0xFF6E4428, ow: 1.0, d: 2.2, h: 1.0, hiK: 0.2);
    c.save();
    c.clipPath(sh);
    for (var i = -2; i <= 2; i++) {
      Bk.seg(c, -4 + i * 5.2, -18, -4 + i * 5.2, 10, 0x660A1030, 0.8);
    }
    c.restore();
    Bk.line(c, Bk.circle(-4, -4, 11.9), 0xFF3E4246, 2.3);
    Bk.s.strokeWidth = 0.8;
    Bk.s.color = const Color(0xCC9AA0A6);
    c.drawArc(Rect.fromCircle(center: const Offset(-4, -4), radius: 12.2), math.pi * 1.0, math.pi * 0.55, false, Bk.s);
    _cel(c, Bk.circle(-4, -4, 3.6), 0xFF6A6E72, ow: 0.7, d: 1.0, h: 0.6, hiK: 0.5);
    for (var i = 0; i < 4; i++) {
      Bk.blurFill(c, Bk.circle(-4 + r.signed() * 9, -4 + r.signed() * 9, r.range(1, 2.4)), 0x887A3A18, 0.8);
    }
  }

  void _dStoneTiles(Canvas c, ArtRng r) {
    // sunk, broken flagstones (flush with the ground: dark gaps, no drop shadow)
    Bk.blurFill(c, Bk.oval(0, 1, 24, 19), 0x770A1030, 4);
    final n = 3 + r.nextInt(3);
    for (var i = 0; i < n; i++) {
      final cx = r.signed() * 13, cy = r.signed() * 10, a = r.signed() * 0.35;
      final w = r.range(6, 10), h = r.range(5, 9);
      final ca = math.cos(a), sa = math.sin(a);
      final pts = <double>[];
      for (final q in const [
        [-1.0, -1.0],
        [1.0, -1.0],
        [1.0, 1.0],
        [-1.0, 1.0]
      ]) {
        final u = q[0] * w + r.signed() * 1.2, v = q[1] * h + r.signed() * 1.2;
        pts..add(cx + ca * u - sa * v)..add(cy + sa * u + ca * v);
      }
      final p = _chamfer(pts, 0.1);
      Bk.line(c, p, 0xCC0A1030, 1.8);
      _cel(c, p, i.isEven ? 0xFF51544E : 0xFF484B45, ow: 0, d: 0.9, h: 0.6, hiK: 0.16, shK: 0.35);
      if (r.next() < 0.5) _cracks(c, r, 1, w * 0.8, cx, cy);
    }
    for (var i = 0; i < 5; i++) {
      Bk.solid(c, Bk.blob(r.signed() * 16, r.signed() * 13, r.range(1.4, 2.8), r, n: 6), 0xCC3A5A28);
    }
  }

  // ---------------------------------------------------------------- big decor (160-unit cells)
  void _bPond(Canvas c, ArtRng r, int v) {
    final rr = v == 0 ? 50.0 : 58.0;
    final water = Bk.blob(0, 0, rr, r, n: 16, wobble: v == 0 ? 0.12 : 0.2, sy: 0.72);
    // wet muddy bank
    c.save();
    c.scale(1.2, 1.24);
    Bk.blurFill(c, water, 0xCC1A1510, 5);
    c.restore();
    c.save();
    c.scale(1.08, 1.1);
    Bk.blurFill(c, water, 0xDD221C15, 2);
    c.restore();
    _inkP(c, water, 1.4);
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(const Offset(-6, -4), rr * 1.05, const [
        Color(0xFF07141A),
        Color(0xFF0D2630),
        Color(0xFF1C4848),
      ], const [
        0,
        0.6,
        1
      ]);
    c.drawPath(water, Bk.f);
    Bk.f.shader = null;
    // bank shadow on the water (light side) + lit shallow edge
    Bk.solid(c, Path.combine(PathOperation.difference, water, water.shift(const Offset(3.5, 4.5))), 0x990A1030);
    Bk.solid(c, Path.combine(PathOperation.difference, water, water.shift(const Offset(-1.6, -2))), 0x5577B0B0);
    c.save();
    c.clipPath(water);
    for (var i = 0; i < 5; i++) {
      final y = r.signed() * rr * 0.5, x = r.signed() * rr * 0.4, l = r.range(10, 24);
      Bk.seg(c, x - l, y, x + l, y, 0x2A9AC8D0, r.range(0.8, 1.6));
    }
    Bk.blurFill(c, Bk.oval(-rr * 0.3, -rr * 0.25, 9, 3), 0x44C8E0E8, 2);
    c.restore();
    // lily pads
    final pads = 5 + r.nextInt(3);
    for (var i = 0; i < pads; i++) {
      final a = r.next() * 6.28;
      final d = r.range(0.2, 0.75) * rr;
      final x = math.cos(a) * d, y = math.sin(a) * d * 0.68;
      final s = r.range(4.5, 8.5);
      final na = r.next() * 6.28;
      final notch = Bk.poly([x, y, x + math.cos(na - 0.28) * s * 1.4, y + math.sin(na - 0.28) * s * 1.4,
        x + math.cos(na + 0.28) * s * 1.4, y + math.sin(na + 0.28) * s * 1.4]);
      final pad = Path.combine(PathOperation.difference, Bk.circle(x, y, s), notch);
      Bk.solid(c, pad.shift(const Offset(1.2, 1.5)), 0x880A1030);
      _cel(c, pad, i.isEven ? 0xFF3E6A2E : 0xFF4A7A34, ow: 0.7, d: 1.2, h: 0.6, hiK: 0.3);
      for (var k = 0; k < 5; k++) {
        final va = na + 0.6 + k * 1.05;
        Bk.seg(c, x, y, x + math.cos(va) * s * 0.8, y + math.sin(va) * s * 0.8, 0x66203A18, 0.4);
      }
      if (i < 2) {
        // lotus
        final lx = x + r.signed() * 2, ly = y + r.signed() * 2;
        final pet = _petals(lx, ly, 2.6, 7, r.next(), 1.6, 0.7);
        _cel(c, pet, i == 0 ? 0xFFE88AAA : 0xFFF0E6EA, ow: 0.6, d: 0.8, h: 0.5, hiK: 0.4);
        Bk.solid(c, Bk.circle(lx, ly, 1.3), 0xFFF2C040);
      }
    }
    // reeds + stones on the bank
    for (var i = 0; i < 3; i++) {
      final a = -2.4 + i * 1.5 + r.signed() * 0.4;
      _reedClump(c, r, math.cos(a) * rr * 1.02, math.sin(a) * rr * 0.74, r.range(0.7, 0.95));
    }
    for (var i = 0; i < 4; i++) {
      final a = r.next() * 6.28;
      final x = math.cos(a) * rr * 1.05, y = math.sin(a) * rr * 0.76;
      final st = Bk.blob(x, y, r.range(2.4, 4.6), r, n: 7, wobble: 0.2, sy: 0.8);
      Bk.solid(c, st.shift(const Offset(1.2, 1.5)), 0x990A1030);
      _cel(c, st, 0xFF50534E, ow: 0.8, d: 1.4, h: 0.7);
    }
  }

  void _bLog(Canvas c, ArtRng r, int v) {
    final half = v == 0 ? 54.0 : 40.0;
    const hw = 11.0;
    final top = <double>[], bot = <double>[];
    for (var i = 0; i <= 10; i++) {
      final x = -half + i / 10 * half * 2;
      top..add(x)..add(-hw + r.signed() * 0.8);
      bot..add(x)..add(hw + r.signed() * 0.8);
    }
    final body = Path()..moveTo(top[0], top[1]);
    for (var i = 2; i < top.length; i += 2) {
      body.lineTo(top[i], top[i + 1]);
    }
    body.quadraticBezierTo(half + 4, 0, bot[bot.length - 2], bot[bot.length - 1]);
    for (var i = bot.length - 4; i >= 0; i -= 2) {
      body.lineTo(bot[i], bot[i + 1]);
    }
    // broken, splintered far end
    body
      ..lineTo(-half - 3, 7)
      ..lineTo(-half + 1, 3)
      ..lineTo(-half - 5, -1)
      ..lineTo(-half + 2, -5)
      ..lineTo(-half - 2, -9)
      ..close();
    Bk.blurFill(c, body.shift(const Offset(4, 6)), 0xAA0A1030, 4);
    _cel(c, body, 0xFF4E3828, ow: 1.3, d: 5.0, h: 2.2, shK: 0.5, hiK: 0.22);
    c.save();
    c.clipPath(body);
    for (var i = 0; i < 9; i++) {
      final y = -hw + 2 + i * 2.4 + r.signed() * 0.6;
      final x0 = -half + r.range(0, 20), x1 = half - r.range(0, 16);
      Bk.line(c, Bk.curve([x0, y, (x0 + x1) / 2, y + r.signed() * 1.6, x1, y + r.signed()]), 0x99241810, 0.7);
    }
    for (var i = 0; i < 5; i++) {
      final x = r.signed() * half * 0.8;
      Bk.solid(c, Bk.oval(x, r.signed() * 5, 2.4, 1.2), 0xAA1A120C);
    }
    c.restore();
    // cut end with growth rings (or a dark hollow)
    final end = Bk.oval(half, 0, 5.2, hw - 0.5);
    _cel(c, end, v == 0 ? 0xFFA07E54 : 0xFF6A5038, ow: 0.9, d: 1.4, h: 0.6, hiK: 0.25);
    if (v == 0) {
      for (var k = 1; k < 4; k++) {
        Bk.line(c, Bk.oval(half, 0, 5.2 * k / 4, (hw - 0.5) * k / 4), 0x887A5A38, 0.5);
      }
      Bk.seg(c, half, 0, half + 3, -6, 0xAA3A2818, 0.6);
    } else {
      Bk.solid(c, Bk.oval(half + 0.4, 0.4, 3.4, 7.6), 0xFF0A1030);
    }
    // moss + bracket fungi + a branch stub
    for (var i = 0; i < 3; i++) {
      final x = r.signed() * half * 0.6, y = -hw * 0.45 + r.signed() * 2;
      final m = Bk.blob(x, y, r.range(4, 7), r, n: 8, wobble: 0.3, sy: 0.6);
      _cel(c, m, 0xFF4A6A2A, ow: 0.5, d: 1.0, h: 0.7, hiK: 0.25);
      for (var k = 0; k < 4; k++) {
        Bk.solid(c, Bk.circle(x + r.signed() * 4, y + r.signed() * 2, 0.6), 0xFF7A9A44);
      }
    }
    for (var i = 0; i < 3; i++) {
      final x = r.signed() * half * 0.5 + 6;
      final f = Path()..addArc(Rect.fromCircle(center: Offset(x, hw - 0.5), radius: r.range(2.6, 3.8)), 0, math.pi);
      f.close();
      _cel(c, f, 0xFFC0702A, ow: 0.6, d: 0.8, h: 0.5, hiK: 0.35);
    }
    final stub = Path()
      ..moveTo(-12, -8)
      ..lineTo(-6, -20)
      ..lineTo(-2.5, -18.5)
      ..lineTo(-5, -8)
      ..close();
    Bk.blurFill(c, stub.shift(const Offset(2.5, 3)), 0x880A1030, 1.5);
    _cel(c, stub, 0xFF4A3424, ow: 0.8, d: 1.2, h: 0.6);
    if (v == 1) {
      c.save();
      c.translate(half + 14, 8);
      c.scale(0.8);
      _dFern(c, r);
      c.restore();
    }
  }

  void _bPillarBase(Canvas c, ArtRng r) {
    final plinth = _chamfer([-26, -24, 25, -26, 27, 24, -24, 26], 0.06);
    Bk.blurFill(c, plinth.shift(const Offset(1, 1.4)), 0x770A1030, 2);
    _cel(c, plinth, 0xFF4E504C, ow: 1.1, d: 2.0, h: 1.0, hiK: 0.2);
    Bk.line(c, _chamfer([-21, -19, 20, -21, 22, 19, -19, 21], 0.06), 0x77202220, 0.8);
    // column stump: fluted ring + broken top
    final col = Bk.circle(0, 0, 15.5);
    Bk.blurFill(c, col.shift(const Offset(3, 4)), 0xAA0A1030, 2.5);
    _cel(c, col, 0xFF6A6C66, ow: 1.2, d: 3.0, h: 1.2, hiK: 0.25);
    for (var i = 0; i < 16; i++) {
      final a = i / 16 * math.pi * 2;
      Bk.solid(c, Bk.circle(math.cos(a) * 14.2, math.sin(a) * 14.2, 1.3), 0x88262826);
    }
    final pts = <double>[];
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * math.pi * 2;
      final d = r.range(8, 12.5);
      pts..add(math.cos(a) * d - 1)..add(math.sin(a) * d - 1);
    }
    final broken = Bk.poly(pts);
    _cel(c, broken, 0xFF7E807A, ow: 0.6, d: 1.6, h: 0.8, hiK: 0.25);
    _cracks(c, r, 3, 10);
    // ivy over the stone
    for (var i = 0; i < 2; i++) {
      final a = r.next() * 6.28;
      var x = math.cos(a) * 24, y = math.sin(a) * 24;
      for (var k = 0; k < 6; k++) {
        final lf = Bk.leaf(x, y, r.next() * 6.28, 4.5, 2.2);
        _cel(c, lf, 0xFF3E5E28, ow: 0.5, d: 0.8, h: 0.4);
        x += -math.cos(a) * 3.5 + r.signed() * 2;
        y += -math.sin(a) * 3.5 + r.signed() * 2;
      }
    }
    // fallen drum + rubble nearby
    final drum = Path()..addRRect(RRect.fromLTRBR(26, 14, 48, 34, const Radius.circular(3)));
    Bk.blurFill(c, drum.shift(const Offset(2.5, 3.5)), 0xAA0A1030, 2.5);
    _cel(c, drum, 0xFF62645E, ow: 1.0, d: 2.4, h: 1.0, hiK: 0.22);
    for (var i = 0; i < 4; i++) {
      Bk.seg(c, 28, 17 + i * 4.6, 46, 17 + i * 4.6, 0x66262826, 0.8);
    }
    _cel(c, Bk.oval(48, 24, 3.4, 10), 0xFF74766E, ow: 0.8, d: 0.8, h: 0.5);
    for (var i = 0; i < 5; i++) {
      final a = r.next() * 6.28;
      final x = math.cos(a) * r.range(30, 44), y = math.sin(a) * r.range(26, 36);
      final p = Bk.blob(x, y, r.range(2.4, 4.4), r, n: 6, wobble: 0.3);
      Bk.solid(c, p.shift(const Offset(1, 1.4)), 0x990A1030);
      _cel(c, p, 0xFF5A5C56, ow: 0.7, d: 1.2, h: 0.6);
    }
  }

  void _bStatueHead(Canvas c, ArtRng r) {
    // a toppled idol's face lying in the turf, forehead up
    Bk.blurFill(c, Bk.oval(3, 5, 30, 36), 0x880A1030, 5);
    final face = Bk.oval(0, 2, 24, 30);
    _cel(c, face, 0xFF6E7068, ow: 1.3, d: 3.0, h: 1.4, hiK: 0.22);
    final brow = Path()
      ..moveTo(-17, -6)
      ..quadraticBezierTo(-9, -12, -1.5, -6)
      ..quadraticBezierTo(0, -4.5, 1.5, -6)
      ..quadraticBezierTo(9, -12, 17, -6)
      ..lineTo(17, -3.5)
      ..quadraticBezierTo(9, -8.5, 1.5, -3.5)
      ..lineTo(-1.5, -3.5)
      ..quadraticBezierTo(-9, -8.5, -17, -3.5)
      ..close();
    Bk.solid(c, brow, 0xFF8C8E86);
    for (final sd in [-1.0, 1.0]) {
      final ex = sd * 8.5;
      Bk.solid(c, Bk.oval(ex, -1.2, 6.4, 3.8), 0xFF262824);
      final lid = Path()
        ..moveTo(ex - 5.6, -1.6)
        ..quadraticBezierTo(ex, 2.2, ex + 5.6, -1.6)
        ..quadraticBezierTo(ex, -0.2, ex - 5.6, -1.6)
        ..close();
      Bk.solid(c, lid, 0xFF7C7E76);
      Bk.line(c, Bk.curve([ex - 5.2, -1.2, ex, 1.9, ex + 5.2, -1.2]), 0xFF161814, 1.0);
    }
    final noseL = Bk.poly([0, -4, -1.4, 8.5, -4.8, 11.5, 0, 12.6]);
    final noseR = Bk.poly([0, -4, 1.4, 8.5, 4.8, 11.5, 0, 12.6]);
    Bk.solid(c, noseL, 0xFF92948C);
    Bk.solid(c, noseR, 0xFF3C3E38);
    Bk.line(c, Bk.poly([-4.8, 11.5, 0, 12.6, 4.8, 11.5], close: false), 0xFF161814, 0.8);
    final lips = Path()
      ..moveTo(-7.5, 18)
      ..quadraticBezierTo(0, 15.6, 7.5, 18)
      ..quadraticBezierTo(0, 23.5, -7.5, 18)
      ..close();
    Bk.solid(c, lips, 0xFF54564E);
    Bk.line(c, Bk.curve([-7.5, 18, 0, 19.2, 7.5, 18]), 0xFF0A1030, 1.0);
    Bk.solid(c, Path.combine(PathOperation.difference, face, face.shift(const Offset(-1.6, -2))), 0x550A1030);
    // bronze circlet with tines (green patina)
    final band = Path()
      ..addArc(Rect.fromCenter(center: const Offset(0, 2), width: 50, height: 62), math.pi * 1.18, math.pi * 0.64);
    for (var i = 0; i < 5; i++) {
      final a = math.pi * 1.27 + i * math.pi * 0.115;
      final x = math.cos(a) * 25, y = 2 + math.sin(a) * 31;
      final t = Bk.poly([x - math.sin(a) * 2.6, y + math.cos(a) * 2.6, x + math.cos(a) * (i == 2 ? 10 : 7),
        y + math.sin(a) * (i == 2 ? 10 : 7), x + math.sin(a) * 2.6, y - math.cos(a) * 2.6]);
      _cel(c, t, 0xFF4E7A66, ow: 0.8, d: 1.0, h: 0.5, hiK: 0.3);
    }
    Bk.line(c, band, _ink, 5.6);
    Bk.line(c, band, 0xFF4E7A66, 3.6);
    Bk.line(c, band.shift(const Offset(-0.4, -0.6)), 0xAAA8C890, 0.9);
    Bk.gem(c, 0, -29, 2.2, 0xFF3ACCC0, setting: 0xFF4E7A66);
    // crack, moss, turf swallowing the chin
    Bk.line(c, Bk.curve([14, -22, 8, -10, 11, 2, 5, 14, 9, 28]), 0xDD141614, 1.3);
    for (var i = 0; i < 3; i++) {
      Bk.solid(c, Bk.blob(r.range(-18, -8), r.range(-4, 20), r.range(3, 5.5), r, n: 7), 0xDD3A5A26);
    }
    for (var i = 0; i < 5; i++) {
      final a = math.pi * 0.15 + i / 4 * math.pi * 0.7;
      _blades(c, r, math.cos(a) * 24, 4 + math.sin(a) * 30, 6, 6, 11, const [0xFF3F5E2C, 0xFF4E6E30],
          w0: 0.8, w1: 1.4, ow: 0.4);
    }
  }

  void _bFlagstones(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(0, 0, 66, 54), 0x770A1030, 8);
    const s = 17.0;
    for (var gy = -3; gy <= 2; gy++) {
      for (var gx = -3; gx <= 2; gx++) {
        final cx = (gx + 0.5) * s + (gy.isEven ? 4 : -4), cy = (gy + 0.5) * s;
        final d = math.sqrt(cx * cx + cy * cy * 1.3);
        if (d > 58 || r.next() < (d > 40 ? 0.55 : 0.12)) continue;
        final sz = d > 40 ? r.range(0.55, 0.8) : 1.0;
        final hw2 = s * 0.46 * sz;
        final pts = [
          cx - hw2 + r.signed(), cy - hw2 + r.signed(),
          cx + hw2 + r.signed(), cy - hw2 + r.signed(),
          cx + hw2 + r.signed(), cy + hw2 + r.signed(),
          cx - hw2 + r.signed(), cy + hw2 + r.signed(),
        ];
        final p = _chamfer(pts, 0.12);
        Bk.solid(c, p.shift(const Offset(0.8, 1.1)), 0xAA0A1030);
        final base = r.next() < 0.5 ? 0xFF54574F : 0xFF4A4D47;
        _cel(c, p, base, ow: 0.8, d: 1.3, h: 0.7, hiK: 0.2);
        if (r.next() < 0.35) _cracks(c, r, 1, hw2, cx, cy);
        if (r.next() < 0.08) {
          final g = _glyph(r, cx, cy, hw2 * 0.6);
          Bk.line(c, g, 0xAA0A1030, 1.8);
          Bk.line(c, g, withA(_rune, 0.6), 0.7);
        }
      }
    }
    for (var i = 0; i < 14; i++) {
      final x = r.signed() * 46, y = r.signed() * 40;
      Bk.solid(c, Bk.blob(x, y, r.range(1.4, 3), r, n: 6), 0xDD3A5A26);
    }
  }

  void _bRitual(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.circle(0, 0, 70), 0x5A1E3A44, 10);
    Bk.bakeGlow(c, 0, 0, 74, _runeGlow, 0.08);
    void groove(Path p, double w, [double a = 0.9]) {
      Bk.line(c, p, 0xBB0A1030, w + 2.2);
      Bk.line(c, p.shift(const Offset(0.6, 0.7)), 0x33B0B8B0, 0.6);
      Bk.line(c, p, withA(_rune, a), w);
    }

    groove(Bk.circle(0, 0, 62), 1.4);
    groove(Bk.circle(0, 0, 53), 1.0);
    for (var i = 0; i < 14; i++) {
      final a = i / 14 * math.pi * 2;
      groove(_glyph(r, math.cos(a) * 57.5, math.sin(a) * 57.5, 2.6), 0.7, 0.8);
    }
    // 7-point star {7/3}
    final star = Path();
    for (var i = 0; i <= 7; i++) {
      final a = -math.pi / 2 + (i * 3 % 7) / 7 * math.pi * 2;
      final x = math.cos(a) * 50, y = math.sin(a) * 50;
      if (i == 0) {
        star.moveTo(x, y);
      } else {
        star.lineTo(x, y);
      }
    }
    groove(star, 0.9, 0.7);
    groove(Bk.circle(0, 0, 18), 1.1);
    // echo eye in the centre
    groove(Bk.curve([-13, 0, 0, -9, 13, 0]), 1.0);
    groove(Bk.curve([-13, 0, 0, 9, 13, 0]), 1.0);
    groove(Bk.circle(0, 0, 3.4), 1.2);
    // weathering
    for (var i = 0; i < 8; i++) {
      Bk.blurFill(c, Bk.blob(r.signed() * 55, r.signed() * 55, r.range(4, 9), r, n: 7), 0xAA1C2418, 2);
    }
  }

  void _bRibcage(Canvas c, ArtRng r) {
    const bone = 0xFFCDBF9C;
    Bk.blurFill(c, Bk.oval(0, 2, 72, 44), 0x660A1030, 8);
    // ribs (pairs), behind the spine
    for (var i = 0; i < 7; i++) {
      final x0 = -34.0 + i * 10;
      final len = 1.0 - (i - 3).abs() * 0.1;
      for (final sd in [-1.0, 1.0]) {
        if (r.next() < 0.12) continue;
        final broken = r.next() < 0.2 ? 0.6 : 1.0;
        final pts = [
          x0, sd * 3,
          x0 + 6, sd * 18 * len,
          x0 + 12 * broken, sd * 34 * len * broken,
          x0 + 18 * broken, sd * 40 * len * broken,
        ];
        final p = Bk.curve(pts);
        Bk.line(c, p.shift(const Offset(2.5, 3.5)), 0x770A1030, 3.6);
        Bk.line(c, p, _ink, 4.4);
        Bk.line(c, p, darkC(bone, 0.25), 2.8);
        Bk.line(c, p.shift(const Offset(-0.5, -0.6)), lightC(bone, 0.25), 1.0);
      }
    }
    // spine
    for (var i = 0; i < 16; i++) {
      final x = -64.0 + i * 7.4;
      final s = i < 5 ? 0.55 + i * 0.09 : 1.0;
      final v = Path()..addRRect(RRect.fromLTRBR(x - 3.2 * s, -4.4 * s, x + 3.2 * s, 4.4 * s, Radius.circular(2 * s)));
      Bk.solid(c, v.shift(const Offset(1.6, 2.2)), 0x880A1030);
      _cel(c, v, bone, ow: 0.7, d: 1.2 * s, h: 0.6, hiK: 0.3);
      if (i >= 5) {
        Bk.seg(c, x, -4.4, x + 1.5, -8, darkC(bone, 0.2), 1.6);
        Bk.seg(c, x, 4.4, x + 1.5, 8, darkC(bone, 0.2), 1.6);
      }
    }
    _skull(c, r, 60, 0, 1.6);
    // grass reclaiming it
    for (var i = 0; i < 5; i++) {
      _blades(c, r, r.signed() * 40, r.signed() * 26, 5, 6, 12, const [0xFF3F5E2C, 0xFF5A6A30, 0xFF4E4A2E],
          w0: 0.8, w1: 1.4, ow: 0.4);
    }
  }

  void _bCrystalField(Canvas c, ArtRng r) {
    const col = 0xFF9A5AF0;
    Bk.blurFill(c, Bk.oval(0, 0, 64, 50), 0x6A3A2E6A, 12);
    Bk.bakeGlow(c, 0, 0, 70, 0x8A4AE0, 0.1);
    // glowing fissures
    for (var i = 0; i < 5; i++) {
      final a = r.next() * 6.28;
      final pts = <double>[0, 0];
      var x = 0.0, y = 0.0;
      for (var k = 0; k < 4; k++) {
        x += math.cos(a + r.signed() * 0.6) * 12;
        y += math.sin(a + r.signed() * 0.6) * 10;
        pts..add(x)..add(y);
      }
      final p = Bk.poly(pts, close: false);
      Bk.line(c, p, 0xCC0A1030, 3);
      Bk.line(c, p, 0xCCB070FF, 1.0);
      Bk.line(c, p, 0xEEE8D0FF, 0.35);
    }
    final spots = [
      [-26.0, -12.0, 1.0],
      [24.0, 14.0, 1.25],
      [-6.0, 26.0, 0.75],
      [30.0, -24.0, 0.7],
    ];
    for (final s in spots) {
      _crystalCluster(c, r, s[0], s[1], s[2], col);
    }
    for (var i = 0; i < 6; i++) {
      _shard(c, r.signed() * 50, r.signed() * 36, r.next() * 6.28, r.range(4, 7), 2.4, col, 0.6);
    }
  }

  void _bMeadow(Canvas c, ArtRng r) {
    Bk.blurFill(c, Bk.oval(0, 0, 64, 50), 0x99263C1E, 12);
    Bk.blurFill(c, Bk.oval(0, 0, 46, 34), 0x6634502A, 10);
    for (var i = 0; i < 6; i++) {
      _blades(c, r, r.signed() * 46, r.signed() * 34, 7, 8, 15, const [0xFF3F5E2C, 0xFF4E6E30, 0xFF5A7A34],
          ow: 0.45);
    }
    const petals = [0xFFC0283A, 0xFFE8B030, 0xFF6A9AE8, 0xFFEDE6DA, 0xFF9A50C8];
    for (var i = 0; i < 34; i++) {
      final a = r.next() * 6.28, d = math.sqrt(r.next()) * 50;
      final x = math.cos(a) * d, y = math.sin(a) * d * 0.76;
      final s = r.range(1.8, 2.8);
      final col = petals[r.nextInt(petals.length)];
      final fl = _petals(x, y, s, 5, r.next() * 6.28);
      Bk.solid(c, fl.shift(const Offset(0.7, 0.9)), 0x880A1030);
      _cel(c, fl, col, ow: 0.5, d: 0.8, h: 0.5, hiK: 0.35);
      Bk.solid(c, Bk.circle(x, y, s * 0.4), col == 0xFFE8B030 ? 0xFF6A3A18 : 0xFFF0C040);
    }
  }

  void _bFairyRing(Canvas c, ArtRng r) {
    final ring = Bk.circle(0, 0, 54);
    Bk.s
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
      ..color = const Color(0x99162814)
      ..strokeWidth = 18;
    c.drawPath(ring, Bk.s);
    Bk.s.maskFilter = null;
    Bk.bakeGlow(c, 0, 0, 72, 0x5AE0D8, 0.07);
    const n = 22;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + r.signed() * 0.12;
      final d = 54 + r.signed() * 5;
      final x = math.cos(a) * d, y = math.sin(a) * d;
      final s = r.range(2.6, 5.4);
      final cap = i % 3 == 0 ? 0xFF4A2E5A : 0xFF2C4A50;
      final spot = i % 3 == 0 ? 0xFFD8A8FF : 0xFF8FF4E8;
      Bk.bakeGlow(c, x, y, s * 3.2, spot & 0xFFFFFF, 0.25);
      final p = Bk.oval(x, y, s, s * 0.92);
      Bk.solid(c, p.shift(Offset(s * 0.45, s * 0.6)), 0x990A1030);
      _cel(c, p, cap, ow: 0.8, d: s * 0.5, h: s * 0.28, hiK: 0.3);
      for (var k = 0; k < 3; k++) {
        Bk.solid(c, Bk.circle(x + r.signed() * s * 0.5, y + r.signed() * s * 0.5, s * r.range(0.12, 0.2)), spot);
      }
    }
    for (var i = 0; i < 10; i++) {
      final a = r.next() * 6.28, d = r.next() * 36;
      Bk.solid(c, Bk.circle(math.cos(a) * d, math.sin(a) * d, r.range(0.5, 1.0)), 0x998FF4E8);
    }
  }

  // ---------------------------------------------------------------- obstacles
  /// Draws the cast shadow + the body of a static obstacle.
  void drawObstacle(Canvas c, int style, double x, double y,
      {double r = 0, double hw = 0, double hh = 0, int variant = 0, double time = 0}) {
    final st = style.clamp(0, ObstacleStyle.values.length - 1);
    final s = ObstacleStyle.values[st];
    _p.color = const Color(0xFFFFFFFF);
    switch (s) {
      case ObstacleStyle.tree:
        final rr = r <= 0 ? 26.0 : r;
        // deep canopy shade on the ground
        Fx.shadow(c, x + rr * 0.9, y + rr * 1.1, rr * 2.9, rr * 2.6, 1);
        Fx.shadow(c, x + rr * 0.5, y + rr * 0.6, rr * 1.9, rr * 1.7, 0.7);
        _sprite(0, variant % 4, (rr / 2).round(), () => _bakeTrunk(rr, variant % 4)).drawAt(c, x, y, _p);
      case ObstacleStyle.rock:
        final rr = r <= 0 ? 36.0 : r;
        _sprite(1, variant % 4, (rr / 3).round(), () => _bakeRock(rr, variant % 4)).drawAt(c, x, y, _p);
      case ObstacleStyle.pillar:
        final rr = r <= 0 ? 26.0 : r;
        _sprite(2, variant % 3, (rr / 2).round(), () => _bakePillar(rr, variant % 3)).drawAt(c, x, y, _p);
      case ObstacleStyle.wall:
        final horiz = hw >= hh;
        final len = (horiz ? hw : hh) * 2;
        final th = (horiz ? hh : hw) * 2;
        final lb = (len / 10).round().clamp(1, 200);
        final key = lb * 4 + (horiz ? 0 : 1) + (th > 40 ? 2 : 0);
        _sprite(3, variant % 3, key, () => _bakeWall(lb * 10.0, th <= 0 ? 30 : th, horiz, variant % 3))
            .drawAt(c, x, y, _p);
      case ObstacleStyle.crate:
        final size = math.max(hw, hh) * 2;
        final sz = size <= 0 ? 48.0 : size;
        _sprite(4, variant % 4, (sz / 4).round(), () => _bakeCrate(sz, variant % 4)).drawAt(c, x, y, _p);
        if (variant % 4 == 2) {
          Fx.glow(c, x, y, sz * 0.45, _runeGlow, 0.08 + 0.05 * math.sin(time * 2 + x));
        }
      case ObstacleStyle.runestone:
        drawRunestone(c, x, y, r <= 0 ? 30 : r, variant, time);
    }
  }

  Sprite _sprite(int style, int variant, int size, Sprite Function() make) {
    final key = (style * 1000 + size) * 16 + variant;
    return _sprites[key] ??= make();
  }

  /// Draws an offset blurred silhouette (cast shadow) while baking.
  static void _bakeShadow(Canvas c, Path p, double dx, double dy, double blur, [double a = 0.45]) {
    final sp = Paint()
      ..color = Color.fromRGBO(10, 16, 48, a)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    c.drawPath(p.shift(Offset(dx, dy)), sp);
  }

  /// Closed polygon with rounded (chamfered) corners; k in 0..0.5.
  static Path _chamfer(List<double> xy, [double k = 0.3]) {
    final n = xy.length ~/ 2;
    final p = Path();
    for (var i = 0; i < n; i++) {
      final i0 = (i - 1 + n) % n, i2 = (i + 1) % n;
      final x0 = xy[i0 * 2], y0 = xy[i0 * 2 + 1];
      final x1 = xy[i * 2], y1 = xy[i * 2 + 1];
      final x2 = xy[i2 * 2], y2 = xy[i2 * 2 + 1];
      final ax = x1 + (x0 - x1) * k, ay = y1 + (y0 - y1) * k;
      final bx = x1 + (x2 - x1) * k, by = y1 + (y2 - y1) * k;
      if (i == 0) {
        p.moveTo(ax, ay);
      } else {
        p.lineTo(ax, ay);
      }
      p.quadraticBezierTo(x1, y1, bx, by);
    }
    p.close();
    return p;
  }

  /// Faceted stone shading inside [body]: triangles from an apex, each shaded
  /// by its slope toward the light, softened by an overall dome.
  static void _facets(Canvas c, Path body, List<double> pts, double ax, double ay, double r, int base,
      ArtRng rng, [double k = 0.62]) {
    final n = pts.length ~/ 2;
    c.save();
    c.clipPath(body);
    Bk.solid(c, body, base);
    for (var i = 0; i < n; i++) {
      final x1 = pts[i * 2], y1 = pts[i * 2 + 1];
      final x2 = pts[((i + 1) % n) * 2], y2 = pts[((i + 1) % n) * 2 + 1];
      final mx = (x1 + x2) / 2 - ax, my = (y1 + y2) / 2 - ay;
      final ml = math.sqrt(mx * mx + my * my) + 0.001;
      final lit = (mx * kLightX + my * kLightY) / ml + rng.signed() * 0.15;
      final col = lit > 0
          ? mixC(base, _stoneLight, (lit * k).clamp(0.0, 1.0))
          : mixC(base, _stoneDark, (-lit * k * 1.2).clamp(0.0, 1.0));
      final f = Bk.poly([ax, ay, ax + (x1 - ax) * 1.3, ay + (y1 - ay) * 1.3, ax + (x2 - ax) * 1.3, ay + (y2 - ay) * 1.3]);
      Bk.blurFill(c, f, col, r * 0.05 + 0.4);
    }
    // weathering mottle
    for (var i = 0; i < 8; i++) {
      final a = rng.next() * 6.28, d = rng.next() * r * 0.8;
      Bk.blurFill(c, Bk.blob(ax + math.cos(a) * d, ay + math.sin(a) * d, r * rng.range(0.12, 0.3), rng, n: 7, wobble: 0.35),
          i.isEven ? 0x2A0A1030 : 0x12E0E4DC, r * 0.08 + 0.5);
    }
    // soften: dome light from the top-left, darker rim
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset(ax + r * kLightX * 0.4, ay + r * kLightY * 0.4), r * 1.7, const [
        Color(0x22FFF2D0),
        Color(0x00000000),
        Color(0x600A1030),
      ], const [
        0,
        0.5,
        1
      ]);
    c.drawPath(body, Bk.f);
    Bk.f.shader = null;
    c.restore();
  }

  /// Hairline cracks with a lit lower lip.
  static void _cracks(Canvas c, ArtRng rng, int n, double r, [double cx = 0, double cy = 0]) {
    for (var i = 0; i < n; i++) {
      final a = rng.next() * 6.28;
      final x0 = cx + math.cos(a) * r * rng.range(0.85, 1.05), y0 = cy + math.sin(a) * r * rng.range(0.85, 1.05);
      final pts = <double>[x0, y0];
      var x = x0, y = y0;
      final steps = 3 + rng.nextInt(2);
      for (var k = 0; k < steps; k++) {
        x += (cx - x) * rng.range(0.2, 0.35) + rng.signed() * r * 0.12;
        y += (cy - y) * rng.range(0.2, 0.35) + rng.signed() * r * 0.12;
        pts..add(x)..add(y);
      }
      final p = Bk.poly(pts, close: false);
      Bk.line(c, p, 0xAA0A1030, 1.1);
      Bk.line(c, p.shift(const Offset(0.6, 0.7)), 0x1EE0E4DC, 0.6);
    }
  }

  static void _lichen(Canvas c, ArtRng rng, int n, double r, [double cx = 0, double cy = 0]) {
    for (var i = 0; i < n; i++) {
      final a = rng.next() * 6.28, d = rng.next() * r;
      final x = cx + math.cos(a) * d, y = cy + math.sin(a) * d;
      final col = rng.next() < 0.5 ? 0xFF6E7660 : 0xFF8A8A74;
      Bk.solid(c, Bk.blob(x, y, rng.range(0.8, 2.4), rng, n: 6, wobble: 0.4), withA(col, rng.range(0.25, 0.5)));
    }
  }

  static void _mossCap(Canvas c, Path clip, double x, double y, double r, ArtRng rng) {
    c.save();
    c.clipPath(clip);
    final moss = Bk.blob(x, y, r, rng, n: 15, wobble: 0.42);
    Bk.ao(c, moss, blur: 1.5, a: 0.45, dx: 0.8, dy: 1);
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(Offset(x - r * 0.3, y - r * 0.35), r * 1.2, const [
        Color(0xFF6E8E4A),
        Color(_moss),
        Color(0xEE243E3A),
      ]);
    c.drawPath(moss, Bk.f);
    Bk.f.shader = null;
    Bk.grain(c, moss, rng, (r * 7).round(), 0.2, 0.55, 0xFF6A7A44, 0.35);
    Bk.grain(c, moss, rng, (r * 5).round(), 0.2, 0.5, 0xFF0A1030, 0.45);
    Bk.inner(c, moss, 1.6, 0xFF0A1030, 0.5);
    c.restore();
  }

  Sprite _bakeRock(double r, int v) {
    final m = r + 26;
    return Sprite.bake(Rect.fromLTRB(-m, -m, m + 8, m + 10), (c) {
      final rng = ArtRng(v * 97 + r.round() * 13 + seed);
      List<double> rockPts(double cx, double cy, double rr, int n) {
        final pts = <double>[];
        for (var i = 0; i < n; i++) {
          final a = i / n * math.pi * 2 + rng.signed() * 0.18;
          final d = rr * (0.82 + rng.next() * 0.24);
          pts..add(cx + math.cos(a) * d)..add(cy + math.sin(a) * d * 0.9);
        }
        return pts;
      }

      final bodyPts = rockPts(0, 0, r, 11 + rng.nextInt(3));
      final body = _chamfer(bodyPts, 0.28);
      final extras = <List<double>>[];
      final nExtra = v == 3 ? 0 : 1 + rng.nextInt(2);
      for (var i = 0; i < nExtra; i++) {
        final a = rng.next() * 6.28;
        final rr = r * rng.range(0.22, 0.36);
        extras.add([math.cos(a) * (r + rr * 0.55), math.sin(a) * (r + rr * 0.55), rr]);
      }
      // shadows + contact AO
      for (final e in extras) {
        _bakeShadow(c, Bk.circle(e[0], e[1], e[2]), 3, 4, 3, 0.55);
      }
      _bakeShadow(c, body, r * 0.22 + 4, r * 0.3 + 5, 7, 0.6);
      Bk.ao(c, body, blur: 3, a: 0.7);
      for (final e in extras) {
        final ep = rockPts(e[0], e[1], e[2], 7);
        final ebody = _chamfer(ep, 0.25);
        Bk.ao(c, ebody, blur: 1.5, a: 0.6);
        _facets(c, ebody, ep, e[0] - e[2] * 0.15, e[1] - e[2] * 0.2, e[2], v == 2 ? 0xFF56574F : _stone, rng);
        Bk.inner(c, ebody, 2, 0xFF0A1030, 0.5);
        Bk.edge(c, ebody, 0x8C0A1030, 0.8);
      }
      final ax = -r * 0.14 + rng.signed() * r * 0.08, ay = -r * 0.18 + rng.signed() * r * 0.08;
      _facets(c, body, bodyPts, ax, ay, r, v == 2 ? 0xFF56574F : _stone, rng);
      c.save();
      c.clipPath(body);
      Bk.grain(c, body, rng, (r * 5).round(), 0.3, 1.0, 0xFF0A1030, 0.35);
      Bk.grain(c, body, rng, (r * 3).round(), 0.3, 0.9, 0xFFD8DCD0, 0.07);
      // chipped edges: small lighter fresh-stone flakes near the outline
      for (var i = 0; i < 4; i++) {
        final k = rng.nextInt(bodyPts.length ~/ 2);
        final px = bodyPts[k * 2] * 0.94, py = bodyPts[k * 2 + 1] * 0.94;
        final cs = r * rng.range(0.07, 0.12);
        final chip = Bk.poly([px, py, px - cs * 1.2, py + cs * 0.4, px - cs * 0.3, py - cs]);
        Bk.solid(c, chip, 0x33D8D8CC);
        Bk.line(c, Bk.poly([px - cs * 1.2, py + cs * 0.4, px, py], close: false), 0x660A1030, 0.6);
      }
      _cracks(c, rng, 3, r);
      _lichen(c, rng, 8, r * 0.8);
      if (v == 1) {
        // engraved echo rune, worn
        final rp = Path()
          ..moveTo(r * 0.15, r * 0.05)
          ..lineTo(r * 0.3, r * 0.4)
          ..lineTo(r * 0.45, r * 0.05)
          ..moveTo(r * 0.22, r * 0.22)
          ..lineTo(r * 0.38, r * 0.22);
        Bk.line(c, rp, 0x990A1030, 2.4);
        Bk.line(c, rp, withA(_rune, 0.45), 0.9);
        Bk.bakeGlow(c, r * 0.3, r * 0.22, r * 0.35, _runeGlow, 0.12);
      }
      c.restore();
      // moss on the lit top
      _mossCap(c, body, -r * 0.25, -r * 0.3, r * (0.38 + v * 0.06), rng);
      Bk.inner(c, body, 3.5, 0xFF0A1030, 0.55);
      Bk.rim(c, body, 1.6, 2.0, 0x26DCE2DA, 1.2, 0.8);
      Bk.edge(c, body, 0x8C0A1030, 0.9);
    });
  }

  Sprite _bakePillar(double r, int v) {
    final m = r + 30;
    return Sprite.bake(Rect.fromLTRB(-m, -m, m + 30, m + 36), (c) {
      final rng = ArtRng(v * 53 + r.round());
      // plinth (octagon, weathered)
      final pts = <double>[];
      for (var i = 0; i < 8; i++) {
        final a = i / 8 * math.pi * 2 + math.pi / 8;
        final d = (r + 6.5) * (1 - rng.next() * 0.05);
        pts..add(math.cos(a) * d)..add(math.sin(a) * d);
      }
      final plinth = _chamfer(pts, 0.12);
      // long shadow (tall column)
      final sh = Path()
        ..addOval(Rect.fromCircle(center: const Offset(16, 20), radius: r))
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: r));
      final shc = Path()
        ..moveTo(-r * 0.7, r * 0.7)
        ..lineTo(16 - r * 0.7, 20 + r * 0.7)
        ..lineTo(16 + r * 0.7, 20 - r * 0.7)
        ..lineTo(r * 0.7, -r * 0.7)
        ..close();
      _bakeShadow(c, plinth, 4, 5, 3, 0.5);
      _bakeShadow(c, Path.combine(PathOperation.union, sh, shc), 6, 8, 7, 0.55);
      Bk.ao(c, plinth, blur: 2.5, a: 0.6);
      Bk.lin(c, plinth, Offset(-r, -r), Offset(r, r), const [0xFF4C4F4A, 0xFF363935, 0xFF1F211F]);
      Bk.grain(c, plinth, rng, 60, 0.3, 1.0, 0xFF0A1030, 0.35);
      Bk.inner(c, plinth, 2, 0xFF0A1030, 0.5);
      Bk.edge(c, plinth, 0x8C0A1030, 0.8);
      // fluted drum
      final flutes = <double>[];
      const nf = 16;
      for (var i = 0; i < nf * 2; i++) {
        final a = i / (nf * 2) * math.pi * 2;
        final rr = (i.isEven ? r : r * 0.94) * (1 - rng.next() * 0.025);
        flutes..add(math.cos(a) * rr)..add(math.sin(a) * rr);
      }
      final drum = Bk.smooth(flutes);
      Bk.ao(c, drum, blur: 3, a: 0.65, dx: 1, dy: 1.5);
      Bk.dome(c, drum, -r * 0.25, -r * 0.3, r * 1.35, 0xFF4F524C, hi: 0.14, lo: 0.7);
      c.save();
      c.clipPath(drum);
      for (var i = 0; i < nf; i++) {
        final a = (i + 0.5) / nf * math.pi * 2;
        Bk.seg(c, math.cos(a) * r * 0.82, math.sin(a) * r * 0.82, math.cos(a) * r, math.sin(a) * r, 0x550A1030, 1.1);
      }
      Bk.line(c, Bk.circle(0, 0, r * 0.8), 0x770A1030, 1.2);
      Bk.line(c, Bk.circle(-0.5, -0.5, r * 0.8), 0x22E8ECE4, 0.7);
      Bk.grain(c, drum, rng, (r * 5).round(), 0.3, 1.0, 0xFF0A1030, 0.35);
      Bk.grain(c, drum, rng, (r * 2).round(), 0.3, 0.9, 0xFFD8DCD0, 0.1);
      if (v == 1) {
        // broken top: jagged rough break, deeper and darker
        final br = Bk.blob(r * 0.15, r * 0.1, r * 0.58, rng, n: 11, wobble: 0.38);
        Bk.solid(c, br, 0xFF464841);
        Bk.grain(c, br, rng, 70, 0.4, 1.3, 0xFF0A1030, 0.5);
        Bk.inner(c, br, 2.5, 0xFF0A1030, 0.7);
        Bk.rim(c, br, -1, -1.2, 0x30E0E4DC, 1.0, 0.5);
      } else if (v == 2) {
        // faint rune band
        for (var i = 0; i < 8; i++) {
          final a = i / 8 * math.pi * 2;
          final gx = math.cos(a) * r * 0.62, gy = math.sin(a) * r * 0.62;
          Bk.seg(c, gx - 1.5, gy - 2, gx + 1.5, gy + 2, 0x990A1030, 2);
          Bk.seg(c, gx - 1.5, gy - 2, gx + 1.5, gy + 2, withA(_rune, 0.6), 0.9);
          Bk.seg(c, gx + 1.5, gy - 2, gx - 0.5, gy, withA(_rune, 0.6), 0.8);
        }
        Bk.line(c, Bk.circle(0, 0, r * 0.45), withA(_rune, 0.3), 0.8);
        Bk.bakeGlow(c, 0, 0, r * 0.9, _runeGlow, 0.1);
      }
      // chips on the rim
      for (var i = 0; i < 3; i++) {
        final a = rng.next() * 6.28;
        final cx = math.cos(a) * r, cy = math.sin(a) * r;
        final chip = Bk.blob(cx, cy, r * rng.range(0.1, 0.16), rng, n: 6, wobble: 0.3);
        Bk.solid(c, chip, 0xFF34362F);
        Bk.inner(c, chip, 1, 0xFF0A1030, 0.6);
      }
      _cracks(c, rng, 2, r);
      _lichen(c, rng, 6, r * 0.8);
      c.restore();
      _mossCap(c, drum, -r * 0.45, -r * 0.2, r * 0.36, rng);
      Bk.inner(c, drum, 3, 0xFF0A1030, 0.5);
      Bk.rim(c, drum, 1.5, 1.8, 0x24E0E4DC, 1.1, 0.8);
      Bk.edge(c, drum, 0x8C0A1030, 0.8);
    });
  }

  Sprite _bakeWall(double len, double th, bool horiz, int v) {
    final hl = len / 2, ht = th / 2;
    final w = horiz ? hl : ht, h = horiz ? ht : hl;
    return Sprite.bake(Rect.fromLTRB(-w - 22, -h - 22, w + 36, h + 40), (c) {
      final rng = ArtRng(v * 71 + len.round() + (horiz ? 0 : 5000));
      Rect wr(double a0, double a1, double b0, double b1) =>
          horiz ? Rect.fromLTRB(a0, b0, a1, b1) : Rect.fromLTRB(b0, a0, b1, a1);
      // silhouette with broken ends
      final sil = Path();
      final blocks = <Rect>[];
      const rows = 3;
      final rh = th / rows;
      for (var row = 0; row < rows; row++) {
        var a = -hl + (row.isOdd ? -rng.range(4, 10) : 0);
        final endJag0 = rng.range(0, 14), endJag1 = rng.range(0, 14);
        final start = -hl + (v == 0 ? 0 : endJag0);
        final end = hl - (v == 0 ? 0 : endJag1);
        a = math.max(a, start);
        while (a < end - 4) {
          final bl = math.min(rng.range(16, 30), end - a);
          blocks.add(wr(a, a + bl, -ht + row * rh, -ht + (row + 1) * rh));
          a += bl;
        }
      }
      for (final b in blocks) {
        sil.addRRect(RRect.fromRectAndRadius(b, const Radius.circular(2)));
      }
      final silU = Path.combine(PathOperation.union, sil, Path());
      // rubble at the ends
      final rubble = <List<double>>[];
      for (final e in [-1.0, 1.0]) {
        for (var i = 0; i < 3; i++) {
          final along = e * (hl + rng.range(4, 16));
          final across = rng.signed() * ht;
          rubble.add([horiz ? along : across, horiz ? across : along, rng.range(3, 6.5)]);
        }
      }
      for (final r in rubble) {
        _bakeShadow(c, Bk.circle(r[0], r[1], r[2]), 2.5, 3, 2, 0.55);
      }
      _bakeShadow(c, silU, 11, 14, 8, 0.6);
      Bk.ao(c, silU, blur: 3, a: 0.7);
      for (final r in rubble) {
        final pts = <double>[];
        for (var j = 0; j < 6; j++) {
          final a = j / 6 * math.pi * 2 + rng.signed() * 0.3;
          final d = r[2] * rng.range(0.75, 1.1);
          pts..add(r[0] + math.cos(a) * d)..add(r[1] + math.sin(a) * d);
        }
        final rp = _chamfer(pts, 0.22);
        _facets(c, rp, pts, r[0] - r[2] * 0.2, r[1] - r[2] * 0.2, r[2], _stone, rng);
        Bk.edge(c, rp, 0x8C0A1030, 0.7);
      }
      Bk.solid(c, silU, _mortar);
      for (final b in blocks) {
        var bb = b.deflate(1.0);
        final col = desatC(mixC(_stone, rng.next() < 0.5 ? _stoneLight : _stoneDark, rng.range(0, 0.35)), 0.3);
        final chipped = rng.next() < 0.3;
        final rr = RRect.fromRectAndCorners(bb,
            topLeft: Radius.circular(chipped ? 4.5 : 1.8),
            topRight: const Radius.circular(1.8),
            bottomLeft: const Radius.circular(1.8),
            bottomRight: Radius.circular(rng.next() < 0.3 ? 4 : 1.8));
        final bp = Path()..addRRect(rr);
        Bk.f
          ..color = const Color(0xFFFFFFFF)
          ..shader = lg(bb.topLeft, bb.bottomRight, [Color(lightC(col, 0.08)), Color(col), Color(darkC(col, 0.35))]);
        c.drawRRect(rr, Bk.f);
        Bk.f.shader = null;
        Bk.grain(c, bp, rng, (bb.width * bb.height / 14).round(), 0.3, 0.9, 0xFF0A1030, 0.35);
        Bk.inner(c, bp, 1.8, 0xFF0A1030, 0.5);
        Bk.rim(c, bp, 1.0, 1.1, 0x1AE0E4DC, 0.9, 0.5);
        bb = bb.deflate(0.5);
        if (rng.next() < 0.35) {
          final cx = bb.left + bb.width * rng.range(0.2, 0.8), cy = bb.top + bb.height * rng.range(0.2, 0.8);
          final cp = Path()
            ..moveTo(cx, cy)
            ..lineTo(cx + rng.signed() * 5, cy + rng.signed() * 4)
            ..lineTo(cx + rng.signed() * 7, cy + rng.signed() * 5);
          Bk.line(c, cp, 0xAA0A1030, 0.9);
        }
      }
      // moss spilling over, lichen
      c.save();
      c.clipPath(silU);
      final nm = (len / 50).ceil() + 1;
      for (var i = 0; i < nm; i++) {
        final a = rng.range(-hl, hl);
        final mx = horiz ? a : rng.signed() * ht, my = horiz ? rng.signed() * ht : a;
        _mossCap(c, silU, mx, my, rng.range(5, 11), rng);
      }
      _lichen(c, rng, (len / 12).round(), 1);
      for (var i = 0; i < (len / 14).round(); i++) {
        final a = rng.range(-hl, hl);
        final lx = horiz ? a : rng.signed() * ht, ly = horiz ? rng.signed() * ht : a;
        Bk.solid(c, Bk.blob(lx, ly, rng.range(0.8, 2.2), rng, n: 6, wobble: 0.4),
            withA(rng.next() < 0.5 ? 0xFF6E7660 : 0xFF8A8A74, rng.range(0.2, 0.45)));
      }
      if (v == 1 && blocks.length > 3) {
        final b = blocks[blocks.length ~/ 2].deflate(3);
        final rp = Path()
          ..moveTo(b.left + b.width * 0.2, b.top + b.height * 0.2)
          ..lineTo(b.center.dx, b.bottom - b.height * 0.2)
          ..lineTo(b.right - b.width * 0.2, b.top + b.height * 0.2)
          ..moveTo(b.center.dx, b.top + 1)
          ..lineTo(b.center.dx, b.center.dy);
        Bk.line(c, rp, 0x990A1030, 2.2);
        Bk.line(c, rp, withA(_rune, 0.55), 0.9);
        Bk.bakeGlow(c, b.center.dx, b.center.dy, 12, _runeGlow, 0.12);
      }
      c.restore();
      Bk.edge(c, silU, 0x8C0A1030, 0.9);
    });
  }

  Sprite _bakeCrate(double size, int v) {
    final h = size / 2;
    return Sprite.bake(Rect.fromLTRB(-h - 8, -h - 8, h + 20, h + 22), (c) {
      final rng = ArtRng(v * 31 + size.round());
      final box = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(-h, -h, h, h), const Radius.circular(2.5)));
      _bakeShadow(c, box, 8, 10, 5, 0.6);
      Bk.ao(c, box, blur: 2, a: 0.7);
      Bk.solid(c, box, 0xFF0A1030);
      // planks
      const np = 4;
      final pw = size / np;
      for (var i = 0; i < np; i++) {
        final r = Rect.fromLTRB(-h + i * pw + 0.6, -h + 0.6, -h + (i + 1) * pw - 0.6, h - 0.6);
        final col = desatC(mixC(0xFF4A3A2C, i.isEven ? 0xFF3A2C22 : 0xFF54432F, rng.range(0.2, 0.7)), 0.25);
        final pp = Path()..addRect(r);
        Bk.lin(c, pp, r.topLeft, r.bottomRight, [lightC(col, 0.06), col, darkC(col, 0.4)]);
        for (var k = 0; k < 4; k++) {
          final gx = r.left + r.width * rng.range(0.15, 0.85);
          final gp = Path()
            ..moveTo(gx, r.top + 1)
            ..quadraticBezierTo(gx + rng.signed() * 2, 0, gx + rng.signed() * 1.2, r.bottom - 1);
          Bk.line(c, gp, withA(darkC(col, 0.55), 0.6), 0.6);
        }
        Bk.grain(c, pp, rng, 20, 0.4, 1.6, 0xFF0A1030, 0.3);
        Bk.seg(c, r.left + 0.5, r.top + 1, r.left + 0.5, r.bottom - 1, 0x22E0D0B8, 0.6);
        if (rng.next() < 0.5) Bk.solid(c, Bk.oval(r.center.dx, r.top + r.height * rng.range(0.2, 0.8), 1.3, 0.9), 0xCC1A120C);
      }
      if (v == 1) {
        // X brace
        for (final sd in [-1.0, 1.0]) {
          Bk.seg(c, -h + 4, -sd * (h - 4) + 1, h - 4, sd * (h - 4) + 1, 0x880A1030, 5);
          Bk.seg(c, -h + 4, -sd * (h - 4), h - 4, sd * (h - 4), 0xFF4A3A2A, 4);
          Bk.seg(c, -h + 4, -sd * (h - 4) - 1.2, h - 4, sd * (h - 4) - 1.2, 0x22E0D0B8, 0.7);
        }
      }
      // iron bands and corner brackets
      for (final sd in [-1.0, 1.0]) {
        final band = Rect.fromLTRB(-h, sd * (h - 6) - 2.4, h, sd * (h - 6) + 2.4);
        final bp = Path()..addRect(band);
        Bk.ao(c, bp, blur: 1.2, a: 0.6, dy: 0.8);
        Bk.lin(c, bp, band.topCenter, band.bottomCenter, const [0xFF5E646A, 0xFF3C4146, 0xFF202326]);
        Bk.grain(c, bp, rng, 14, 0.4, 1.2, 0xFF5A3420, 0.4);
        for (var k = 0; k < 4; k++) {
          Bk.rivet(c, -h + 4 + k * (size - 8) / 3, sd * (h - 6), 0.9, 0xFF7A8088);
        }
      }
      for (final cx in [-1.0, 1.0]) {
        for (final cy in [-1.0, 1.0]) {
          final br = Bk.poly([cx * h, cy * h, cx * (h - 8), cy * h, cx * h, cy * (h - 8)]);
          Bk.solid(c, br, _iron);
          Bk.edge(c, br, 0x660A1030, 0.6);
        }
      }
      if (v == 2) {
        // arcane sigil burned in, faint
        final ring = Bk.circle(0, 0, h * 0.42);
        Bk.line(c, ring, 0xBB0A1030, 2.6);
        Bk.line(c, ring, withA(_rune, 0.55), 0.9);
        final tri = Bk.poly([0, -h * 0.32, h * 0.28, h * 0.18, -h * 0.28, h * 0.18]);
        Bk.line(c, tri, 0xBB0A1030, 2.2);
        Bk.line(c, tri, withA(_rune, 0.55), 0.8);
        Bk.bakeGlow(c, 0, 0, h * 0.55, _runeGlow, 0.14);
      } else if (v == 3) {
        // small crate stacked on top
        final s2 = h * 0.55;
        final r2 = Rect.fromLTRB(-s2 - 3, -s2 - 4, s2 - 3, s2 - 4);
        final b2 = Path()..addRRect(RRect.fromRectAndRadius(r2, const Radius.circular(2)));
        _bakeShadow(c, b2, 5, 6, 3, 0.6);
        Bk.lin(c, b2, r2.topLeft, r2.bottomRight, const [0xFF55442F, 0xFF41332A, 0xFF2A2018]);
        Bk.grain(c, b2, rng, 30, 0.4, 1.4, 0xFF0A1030, 0.3);
        Bk.line(c, b2, _iron, 2.2);
        Bk.seg(c, r2.left, r2.center.dy, r2.right, r2.center.dy, 0x660A1030, 1);
        Bk.inner(c, b2, 1.6, 0xFF0A1030, 0.5);
      }
      Bk.inner(c, box, 2.5, 0xFF0A1030, 0.5);
      Bk.edge(c, box, 0x8C0A1030, 0.8);
    });
  }

  Sprite _bakeTrunk(double r, int v) {
    final m = r * 2.2 + 10;
    return Sprite.bake(Rect.fromLTRB(-m, -m, m + 10, m + 12), (c) {
      final rng = ArtRng(v * 17 + r.round());
      // roots
      final nr = 5 + rng.nextInt(3);
      for (var i = 0; i < nr; i++) {
        final a = i / nr * math.pi * 2 + rng.signed() * 0.3;
        final l = r * rng.range(1.5, 2.1);
        final mid = l * 0.55;
        final p = Path()
          ..moveTo(math.cos(a - 0.25) * r * 0.8, math.sin(a - 0.25) * r * 0.8)
          ..quadraticBezierTo(math.cos(a + 0.12) * mid, math.sin(a + 0.12) * mid, math.cos(a + 0.05) * l, math.sin(a + 0.05) * l)
          ..quadraticBezierTo(math.cos(a + 0.2) * mid, math.sin(a + 0.2) * mid, math.cos(a + 0.3) * r * 0.8,
              math.sin(a + 0.3) * r * 0.8)
          ..close();
        _bakeShadow(c, p, 2.5, 3, 2, 0.55);
        Bk.lin(c, p, Offset.zero, Offset(math.cos(a) * l, math.sin(a) * l), const [0xFF3C342B, 0xFF2C2620, 0xFF1A1714]);
        Bk.inner(c, p, 1.4, 0xFF0A1030, 0.5);
        Bk.seg(c, math.cos(a) * r, math.sin(a) * r, math.cos(a + 0.08) * l * 0.85, math.sin(a + 0.08) * l * 0.85,
            0x22D0C4B0, 0.8);
        if (rng.next() < 0.6) {
          final mx = math.cos(a + 0.1) * l * 0.6, my = math.sin(a + 0.1) * l * 0.6;
          Bk.solid(c, Bk.blob(mx, my, r * 0.16, rng, n: 6, wobble: 0.3), withA(_moss, 0.85));
        }
        Bk.edge(c, p, 0x770A1030, 0.7);
      }
      final trunk = Bk.blob(0, 0, r, rng, n: 11, wobble: 0.07);
      _bakeShadow(c, trunk, 4, 5, 4, 0.6);
      Bk.ao(c, trunk, blur: 2.5, a: 0.6);
      Bk.dome(c, trunk, -r * 0.3, -r * 0.35, r * 1.4, 0xFF3E352C, hi: 0.18, lo: 0.65);
      c.save();
      c.clipPath(trunk);
      // cut / broken top rings and rough bark
      for (var k = 1; k <= 3; k++) {
        Bk.line(c, Bk.blob(0, 0, r * (1 - k * 0.22), rng, n: 9, wobble: 0.08), 0x660A1030, 1.1);
      }
      for (var i = 0; i < 14; i++) {
        final a = rng.next() * 6.28;
        Bk.seg(c, math.cos(a) * r * 0.72, math.sin(a) * r * 0.72, math.cos(a) * r, math.sin(a) * r, 0x880A1030, 1.1);
      }
      Bk.grain(c, trunk, rng, (r * 4).round(), 0.4, 1.2, 0xFF0A1030, 0.4);
      c.restore();
      _mossCap(c, trunk, -r * 0.25, -r * 0.5, r * 0.38, rng);
      Bk.inner(c, trunk, 3, 0xFF0A1030, 0.55);
      Bk.rim(c, trunk, 1.4, 1.8, 0x26D8D0C0, 1.0, 0.6);
      Bk.edge(c, trunk, 0x8C0A1030, 0.8);
    });
  }

  // ---------------------------------------------------------------- foliage
  final Map<int, Sprite> _canopies = {};
  final Map<int, Sprite> _bushes = {};
  static const double _canopyRef = 72;
  static const double _bushRef = 62;
  // forest green, teal, olive (x2 each) and a rare autumn crown
  static const List<int> _canopyCols = [
    0xFF2F6B3E, 0xFF1F5A56, 0xFF5A7A2E, 0xFF2F6B3E, 0xFF1F5A56, 0xFF5A7A2E, 0xFF8A4A2A //
  ];
  static const int _canopyVariants = 7;
  static const int _navy = 0xFF141B4A;
  static const int _leafLit = 0xFFD8F08A;

  /// Cel-style 3-tone fill of [p]: lit crescent toward the key light (top
  /// left), base, shadow crescent away from it. [h] / [d] crescent widths.
  static void _tone3(Canvas c, Path p, int base, int shC, int liC, double d, double h) {
    final pa = p.shift(const Offset(-kLightX, -kLightY) * h);
    final pt = p.shift(const Offset(kLightX, kLightY) * d);
    c.save();
    c.clipPath(p);
    Bk.solid(c, p, liC);
    Bk.solid(c, pa, shC);
    c.clipPath(pa);
    Bk.solid(c, pt, base);
    c.restore();
  }

  Sprite _canopySprite(int v) => _canopies[v] ??= _bakeCanopy(v);

  /// Irregular leafy cluster silhouette: inner blob + pointed leaves on the rim.
  static Path _leafyCluster(double cx, double cy, double r, ArtRng rng) {
    final p = Path();
    p.addPath(Bk.blob(cx, cy, r * 0.8, rng, n: 9, wobble: 0.22), Offset.zero);
    final n = (r * 1.1).round().clamp(14, 48);
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + rng.signed() * 0.15;
      final rr = r * rng.range(0.58, 0.78);
      final len = r * rng.range(0.24, 0.44);
      p.addPath(
          Bk.leaf(cx + math.cos(a) * rr, cy + math.sin(a) * rr, a + rng.signed() * 0.5, len, len * rng.range(0.26, 0.38)),
          Offset.zero);
    }
    return p;
  }

  Sprite _bakeCanopy(int v) {
    const R = _canopyRef;
    return Sprite.bake(const Rect.fromLTRB(-R - 18, -R - 18, R + 42, R + 46), (c) {
      final rng = ArtRng(v * 131 + seed);
      final base = _canopyCols[v % _canopyCols.length];
      final shC = mixC(base, _navy, 0.45);
      final cl = <List<double>>[]; // x, y, r, height
      final n = 6 + rng.nextInt(2);
      for (var i = 0; i < n; i++) {
        final a = i / n * math.pi * 2 + rng.signed() * 0.35;
        final d = R * rng.range(0.36, 0.56);
        cl.add([math.cos(a) * d, math.sin(a) * d * 0.95, R * rng.range(0.3, 0.42), rng.next() * 0.45]);
      }
      for (var i = 0; i < 3; i++) {
        final a = rng.next() * 6.28, d = R * rng.range(0.05, 0.26);
        cl.add([math.cos(a) * d, math.sin(a) * d, R * rng.range(0.28, 0.36), 0.55 + rng.next() * 0.45]);
      }
      cl.sort((a, b) => a[3].compareTo(b[3]));
      final paths = [for (final k in cl) _leafyCluster(k[0], k[1], k[2], rng)];
      final sil = Path();
      for (final p in paths) {
        sil.addPath(p, Offset.zero);
      }
      _bakeShadow(c, sil, 14, 18, 8, 0.44);
      Bk.solid(c, sil, mixC(shC, _navy, 0.3));
      for (var i = 0; i < cl.length; i++) {
        final k = cl[i];
        final p = paths[i];
        final hgt = k[3];
        if (i > 0) {
          c.save();
          c.clipPath(sil);
          Bk.ao(c, p, blur: 5, a: 0.5, dx: 3, dy: 5, color: _navy);
          c.restore();
        }
        // lower clusters sit a little in the shade of the upper ones
        final cb = mixC(mixC(base, shC, 0.35), base, hgt.clamp(0.0, 1.0));
        final cs = mixC(cb, _navy, 0.45), ch = mixC(cb, _leafLit, 0.35);
        _tone3(c, p, cb, cs, ch, k[2] * 0.3, k[2] * 0.2);
        // leaf texture in the same three tones
        c.save();
        c.clipPath(p);
        final nl = (k[2] * k[2] / 10).round();
        for (var j = 0; j < nl; j++) {
          final a = rng.next() * 6.28;
          final d = math.sqrt(rng.next()) * k[2] * 1.05;
          final dx = math.cos(a) * d, dy = math.sin(a) * d;
          final lit = (dx * kLightX + dy * kLightY) / k[2];
          final col = lit > 0.25
              ? mixC(cb, ch, 0.5 + rng.next() * 0.5)
              : (lit < -0.2 ? mixC(cb, cs, 0.4 + rng.next() * 0.6) : mixC(cb, rng.next() < 0.5 ? cs : ch, rng.next() * 0.5));
          final lf = Bk.leaf(k[0] + dx, k[1] + dy, rng.next() * 6.28, rng.range(4, 7), rng.range(1.5, 2.6));
          Bk.solid(c, lf, withA(col, 0.85));
        }
        // top clusters catch an extra highlight
        if (hgt > 0.55) {
          final hx = k[0] + kLightX * k[2] * 0.32, hy = k[1] + kLightY * k[2] * 0.32;
          Bk.blurFill(c, Bk.blob(hx, hy, k[2] * 0.3, rng, n: 7, wobble: 0.3), withA(mixC(ch, 0xFFFFF2D0, 0.35), 0.6), 2.5);
        }
        c.restore();
        Bk.inner(c, p, 4, _navy, 0.35);
        Bk.rim(c, p, 2.2, 2.6, withA(0xFFFFF2D0, 0.14 + hgt * 0.2), 1.5, 1.0);
      }
      // a few dark gaps where the sky can't reach
      c.save();
      c.clipPath(sil);
      for (var i = 0; i < 5; i++) {
        final a = rng.next() * 6.28, d = rng.range(0.3, 0.8) * R;
        Bk.blurFill(c, Bk.blob(math.cos(a) * d, math.sin(a) * d, rng.range(3, 5.5), rng, n: 6), withA(mixC(shC, _navy, 0.5), 0.8), 2);
      }
      c.restore();
      Bk.edge(c, sil, 0x770A1030, 0.9);
    });
  }

  /// Tree foliage drawn OVER characters; canopy radius ~ r*2.6, sways with time.
  void drawCanopy(Canvas c, double x, double y, double r, int variant, double time, {double opacity = 1}) {
    if (opacity <= 0.01) return;
    final s = _canopySprite(variant % _canopyVariants);
    final cr = r * 2.6;
    final k = cr / _canopyRef;
    final ph = x * 0.013 + y * 0.007;
    // small per-tree turn only: the baked key light stays top-left
    final sway = math.sin(time * 0.9 + ph) * 0.02 + math.sin(ph * 7.3) * 0.22;
    _p.color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    c.save();
    c.translate(x + math.sin(time * 0.7 + ph) * 1.2, y + math.cos(time * 0.6 + ph) * 0.8);
    c.rotate(sway);
    c.scale(k);
    s.draw(c, _p);
    c.restore();
    _p.color = const Color(0xFFFFFFFF);
  }

  Sprite _bushSprite(int v) => _bushes[v] ??= _bakeBush(v);

  /// Serrated / thorny leaf (same winding as Bk.leaf).
  static Path _spikyLeaf(double x, double y, double a, double len, double wid, int teeth) {
    final ca = math.cos(a), sa = math.sin(a);
    final p = Path()..moveTo(x, y);
    void to(double u, double v) => p.lineTo(x + ca * u - sa * v, y + sa * u + ca * v);
    for (var i = 1; i <= teeth; i++) {
      final u = i / (teeth + 1) * len;
      final w = wid * math.sin(math.pi * u / len);
      to(u - len * 0.05, -w * 0.7);
      to(u + len * 0.06, -w * 1.2);
    }
    to(len, 0);
    for (var i = teeth; i >= 1; i--) {
      final u = i / (teeth + 1) * len;
      final w = wid * math.sin(math.pi * u / len);
      to(u + len * 0.06, w * 1.2);
      to(u - len * 0.05, w * 0.7);
    }
    p.close();
    return p;
  }

  // one step darker than the canopies
  static const List<int> _bushCols = [0xFF2A5B40, 0xFF1B4D54, 0xFF4C6734, 0xFF325437];

  Sprite _bakeBush(int v) {
    const R = _bushRef;
    return Sprite.bake(const Rect.fromLTRB(-R - 14, -R - 14, R + 28, R + 32), (c) {
      final rng = ArtRng(v * 211 + seed + 3);
      final base = _bushCols[v % _bushCols.length];
      final mass = Bk.blob(0, 0, R * 0.7, rng, n: 12, wobble: 0.16);
      // fronds per layer: angle, root dist, length, width
      final fronds = <List<double>>[];
      const counts = [20, 16, 11];
      const lens = [
        [0.82, 1.02],
        [0.6, 0.84],
        [0.34, 0.6]
      ];
      for (var layer = 0; layer < 3; layer++) {
        for (var i = 0; i < counts[layer]; i++) {
          final a = i / counts[layer] * math.pi * 2 + rng.signed() * 0.25 + layer * 0.4;
          final len = R * rng.range(lens[layer][0], lens[layer][1]);
          fronds.add([a, R * rng.range(0, 0.16) * (layer == 2 ? 0.4 : 1), len, layer.toDouble()]);
        }
      }
      Path frondPath(List<double> f) {
        final a = f[0], len = f[2];
        final rx = math.cos(a) * f[1], ry = math.sin(a) * f[1];
        switch (v) {
          case 0: // fern: pinnate frond
            final p = Path();
            for (var k = 1; k < 10; k++) {
              final u = k / 10;
              final px = rx + math.cos(a) * len * u, py = ry + math.sin(a) * len * u;
              final ll = (1 - u) * len * 0.26 + 2;
              p.addPath(Bk.leaf(px, py, a - 1.0, ll, ll * 0.3), Offset.zero);
              p.addPath(Bk.leaf(px, py, a + 1.0, ll, ll * 0.3), Offset.zero);
            }
            p.addPath(Bk.leaf(rx, ry, a, len, len * 0.06), Offset.zero);
            return p;
          case 1: // thorny holly-like shrub
            return _spikyLeaf(rx, ry, a + rng.signed() * 0.15, len, len * 0.17, 4);
          case 2: // spear leaves
            return Bk.leaf(rx, ry, a + rng.signed() * 0.12, len, len * 0.1);
          default: // bramble: serrated narrow leaves
            return _spikyLeaf(rx, ry, a + rng.signed() * 0.2, len, len * 0.12, 5);
        }
      }

      final fp = [for (final f in fronds) frondPath(f)];
      final sil = Path()..addPath(mass, Offset.zero);
      for (final p in fp) {
        sil.addPath(p, Offset.zero);
      }
      final shC = mixC(base, _navy, 0.45);
      final liC = mixC(base, _leafLit, 0.35);
      _bakeShadow(c, sil, 9, 12, 6, 0.44);
      Bk.solid(c, mass, mixC(shC, _navy, 0.3));
      Bk.inner(c, mass, 6, _navy, 0.5);
      for (var i = 0; i < fronds.length; i++) {
        final f = fronds[i];
        final layer = f[3].toInt();
        final p = fp[i];
        if (layer > 0) {
          c.save();
          c.clipPath(sil);
          Bk.ao(c, p, blur: 2.5, a: 0.5, dx: 1.8, dy: 2.6);
          c.restore();
        }
        final col = mixC(mixC(mixC(base, shC, 0.6), base, layer / 2), shC, rng.next() * 0.3);
        final a = f[0];
        final rx = math.cos(a) * f[1], ry = math.sin(a) * f[1];
        final tx = rx + math.cos(a) * f[2], ty = ry + math.sin(a) * f[2];
        // lit side of the bush (toward the light) reads brighter, the far side navy
        final lit = math.cos(a) * kLightX + math.sin(a) * kLightY;
        final tipCol = lit > 0 ? mixC(col, liC, lit * 0.9) : mixC(col, shC, -lit * 0.8);
        Bk.lin(c, p, Offset(rx, ry), Offset(tx, ty), [mixC(col, _navy, 0.45), col, tipCol]);
        Bk.seg(c, rx, ry, rx + (tx - rx) * 0.88, ry + (ty - ry) * 0.88, withA(mixC(col, _navy, 0.5), 0.6), 0.8);
        if (layer == 2) Bk.rim(c, p, 0.8, 1.0, withA(0xFFFFF2D0, 0.16), 0.8, 0.4);
      }
      if (v == 1 || v == 3) {
        // thorns and a few dark berries
        for (var i = 0; i < 14; i++) {
          final a = rng.next() * 6.28, d = rng.range(0.3, 0.95) * R;
          final x = math.cos(a) * d, y = math.sin(a) * d;
          Bk.seg(c, x, y, x + math.cos(a + 0.4) * 3, y + math.sin(a + 0.4) * 3, 0xFF5E5040, 0.7);
        }
        for (var i = 0; i < (v == 1 ? 7 : 4); i++) {
          final a = rng.next() * 6.28, d = rng.range(0.15, 0.7) * R;
          final bx = math.cos(a) * d, by = math.sin(a) * d;
          Bk.solid(c, Bk.circle(bx + 0.5, by + 0.7, 1.9), 0x880A1030);
          Bk.solid(c, Bk.circle(bx, by, 1.6), v == 1 ? 0xFF5A141C : 0xFF2E1A38);
          Bk.solid(c, Bk.circle(bx - 0.5, by - 0.5, 0.5), 0x88E0C0C0);
        }
      }
      Bk.rim(c, sil, 2.0, 2.4, 0x30FFF2D0, 1.3, 0.8);
      Bk.edge(c, sil, 0x770A1030, 0.8);
    });
  }

  /// Bush drawn over characters (r 45-75); overlapping bushes form patches.
  void drawBush(Canvas c, double x, double y, double r, int variant, double time, {double opacity = 1}) {
    if (opacity <= 0.01) return;
    final s = _bushSprite(variant % 4);
    final k = r / _bushRef;
    final ph = x * 0.021 + y * 0.013;
    _p.color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    c.save();
    c.translate(x, y);
    c.rotate(math.sin(ph * 5.1) * 0.3 + math.sin(time * 1.3 + ph) * 0.015);
    c.scale(k * (1 + math.sin(time * 1.7 + ph) * 0.008));
    s.draw(c, _p);
    c.restore();
    _p.color = const Color(0xFFFFFFFF);
  }

  // ---------------------------------------------------------------- chest
  Sprite? _chestBase, _chestLid, _chestGlow, _chestInside;

  static void _planks(Canvas c, Rect r, int n, bool vertical, ArtRng rng, int base) {
    for (var i = 0; i < n; i++) {
      final pr = vertical
          ? Rect.fromLTRB(r.left + r.width * i / n + 0.4, r.top, r.left + r.width * (i + 1) / n - 0.4, r.bottom)
          : Rect.fromLTRB(r.left, r.top + r.height * i / n + 0.4, r.right, r.top + r.height * (i + 1) / n - 0.4);
      final col = mixC(base, rng.next() < 0.5 ? lightC(base, 0.07) : darkC(base, 0.25), rng.next());
      final pp = Path()..addRect(pr);
      Bk.lin(c, pp, pr.topLeft, pr.bottomRight, [lightC(col, 0.06), col, darkC(col, 0.4)]);
      for (var k = 0; k < 3; k++) {
        final g = rng.range(0.15, 0.85);
        if (vertical) {
          final gx = pr.left + pr.width * g;
          Bk.line(c, Bk.curve([gx, pr.top + 1, gx + rng.signed() * 1.2, pr.center.dy, gx + rng.signed(), pr.bottom - 1]),
              withA(darkC(col, 0.6), 0.55), 0.5);
        } else {
          final gy = pr.top + pr.height * g;
          Bk.line(c, Bk.curve([pr.left + 1, gy, pr.center.dx, gy + rng.signed() * 1.2, pr.right - 1, gy + rng.signed()]),
              withA(darkC(col, 0.6), 0.55), 0.5);
        }
      }
      Bk.grain(c, pp, rng, 12, 0.3, 1.2, 0xFF0A1030, 0.3);
    }
  }

  void _bakeChest() {
    const w = 28.0, h = 20.0;
    const wood = 0xFF33291F;
    _chestBase = Sprite.bake(const Rect.fromLTRB(-w - 8, -h - 8, w + 18, h + 20), (c) {
      final rng = ArtRng(401);
      final box = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-w, -h, w, h), const Radius.circular(3)));
      _bakeShadow(c, box, 7, 9, 5, 0.6);
      Bk.ao(c, box, blur: 2.5, a: 0.75);
      Bk.solid(c, box, 0xFF0A1030);
      c.save();
      c.clipPath(box);
      _planks(c, const Rect.fromLTRB(-w, -h, w, h), 4, false, rng, wood);
      c.restore();
      for (final cx in [-1.0, 1.0]) {
        for (final cy in [-1.0, 1.0]) {
          final cap = Bk.poly([cx * w, cy * h, cx * (w - 10), cy * h, cx * (w - 10), cy * (h - 2.6), cx * (w - 2.6),
            cy * (h - 2.6), cx * (w - 2.6), cy * (h - 10), cx * w, cy * (h - 10)]);
          Bk.lin(c, cap, Offset(cx * w, cy * h), Offset(cx * (w - 10), cy * (h - 10)), const [0xFF555B61, 0xFF33373B]);
          Bk.rivet(c, cx * (w - 1.6), cy * (h - 1.6), 0.8, 0xFF7A8088);
        }
      }
      Bk.inner(c, box, 2.5, 0xFF0A1030, 0.55);
      Bk.edge(c, box, 0x8C0A1030, 0.8);
    });
    _chestInside = Sprite.bake(const Rect.fromLTRB(-w, -h, w, h), (c) {
      final inner = Path()
        ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-w + 4, -h + 4, w - 4, h - 4), const Radius.circular(2)));
      Bk.lin(c, inner, const Offset(0, -h), const Offset(0, h), const [0xFF0A1030, 0xFF0A1030, 0xFF1A1E28]);
      Bk.bakeGlow(c, 0, 4, 18, _runeGlow, 0.18);
      Bk.inner(c, inner, 3, 0xFF0A1030, 0.7);
    });
    _chestLid = Sprite.bake(const Rect.fromLTRB(-w - 3, -h - 3, w + 3, h + 3), (c) {
      final rng = ArtRng(409);
      final lidR = RRect.fromRectAndRadius(const Rect.fromLTRB(-w + 1.5, -h + 1.5, w - 1.5, h - 1.5), const Radius.circular(3));
      final lid = Path()..addRRect(lidR);
      Bk.solid(c, lid, 0xFF0A1030);
      c.save();
      c.clipPath(lid);
      _planks(c, lidR.outerRect, 5, true, rng, wood);
      c.restore();
      // iron rim
      Bk.line(c, Path()..addRRect(lidR.deflate(1.3)), 0xFF2A2E32, 2.6);
      Bk.line(c, (Path()..addRRect(lidR.deflate(1.3))).shift(const Offset(-0.4, -0.5)), 0x3AC8D0D8, 0.5);
      // iron straps with rivets
      for (final bx in [-w + 11, w - 11]) {
        final band = Path()..addRect(Rect.fromLTRB(bx - 2.6, -h + 1.5, bx + 2.6, h - 1.5));
        Bk.ao(c, band, blur: 1.2, a: 0.6, dx: 0.6, dy: 0.6);
        Bk.lin(c, band, Offset(bx - 2.6, 0), Offset(bx + 2.6, 0), const [0xFF62686E, 0xFF3C4146, 0xFF202326]);
        Bk.grain(c, band, rng, 10, 0.4, 1.1, 0xFF5A3420, 0.4);
        for (var k = 0; k < 4; k++) {
          Bk.rivet(c, bx, -h + 5 + k * (2 * h - 10) / 3, 0.8, 0xFF7A8088);
        }
      }
      // carved arcane sigil groove (glow added separately)
      final rp = _chestRunePath();
      Bk.line(c, rp, 0xCC0A1030, 2.4);
      Bk.line(c, rp.shift(const Offset(0.5, 0.6)), 0x22E0D0B8, 0.5);
      // lock plate
      final plate = Bk.poly([-5, h - 9, 5, h - 9, 5.5, h - 3.5, 0, h + 0.5, -5.5, h - 3.5]);
      Bk.ao(c, plate, blur: 1.2, a: 0.6, dx: 0.6, dy: 0.8);
      Bk.lin(c, plate, const Offset(-5, h - 9), const Offset(5, h), const [0xFF6A7076, 0xFF3E4348, 0xFF22262A]);
      Bk.edge(c, plate, 0x880A1030, 0.6);
      Bk.solid(c, Bk.circle(0, h - 5.8, 1.3), 0xFF0A1030);
      Bk.solid(c, Bk.poly([-0.7, h - 5.5, 0.7, h - 5.5, 0.4, h - 2.8, -0.4, h - 2.8]), 0xFF0A1030);
      Bk.spec(c, -3, h - 7.5, 1.6, 0.8, 0.35);
      Bk.inner(c, lid, 2.5, 0xFF0A1030, 0.5);
      Bk.rim(c, lid, 1.0, 1.2, 0x22E0D0B8, 0.9, 0.5);
      Bk.edge(c, lid, 0x8C0A1030, 0.8);
    });
    _chestGlow = Sprite.bake(const Rect.fromLTRB(-w - 6, -h - 6, w + 6, h + 6), (c) {
      final rp = _chestRunePath();
      final gp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x883FD8EE)
        ..strokeWidth = 3.4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
      c.drawPath(rp, gp);
      Bk.line(c, rp, 0xCC7AE8F0, 0.9);
      // keyhole light
      Bk.bakeGlow(c, 0, h - 5, 7, _runeGlow, 0.7);
      Bk.solid(c, Bk.circle(0, h - 5.8, 1.0), 0xFFB8F8FF);
      Bk.solid(c, Bk.poly([-0.5, h - 5.5, 0.5, h - 5.5, 0.3, h - 3, -0.3, h - 3]), 0xFFB8F8FF);
    });
  }

  static Path _chestRunePath() {
    return Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, -2), radius: 6.5))
      ..moveTo(0, -7)
      ..lineTo(0, 3)
      ..moveTo(-3.5, -4)
      ..lineTo(3.5, 0)
      ..moveTo(-3.5, 0)
      ..lineTo(0, -2.5);
  }

  /// ~56x40 iron-bound reliquary chest; faint arcane glow at the lock when closed.
  void drawChest(Canvas c, double x, double y, {required bool opened, double openProgress = 0, double time = 0}) {
    if (_chestBase == null) _bakeChest();
    _p.color = const Color(0xFFFFFFFF);
    _chestBase!.drawAt(c, x, y, _p);
    final p = opened ? 1.0 : openProgress.clamp(0.0, 1.0);
    if (p > 0) {
      _chestInside!.drawAt(c, x, y, _p);
      final a = opened ? 0.1 : 0.3 + p * 0.5;
      Fx.glowOval(c, x, y, 24, 16, _runeGlow, a);
      if (!opened) Fx.shaft(c, x, y + 4, 26, 40 + p * 50, _runeGlow, p * 0.6);
    }
    // lid hinged at the back (top edge)
    const h = 20.0;
    final ls = 1 - p * 1.25; // projected height, negative = flipped over
    c.save();
    c.translate(x, y - h);
    if (ls.abs() < 0.04) {
      c.scale(1, 0.04);
    } else {
      c.scale(1, ls);
    }
    c.translate(0, h);
    _chestLid!.draw(c, _p);
    if (!opened && p < 0.6) {
      final pulse = 0.55 + 0.45 * math.sin(time * 2.4);
      _addSprite.color = Color.fromRGBO(255, 255, 255, (1 - p / 0.6) * (0.35 + pulse * 0.4));
      _chestGlow!.draw(c, _addSprite);
    }
    c.restore();
    if (!opened && p == 0) {
      final pulse = 0.5 + 0.5 * math.sin(time * 2.4);
      Fx.glow(c, x, y + h - 5, 14, _runeGlow, 0.1 + pulse * 0.1);
    }
  }

  // ---------------------------------------------------------------- loot
  final Map<int, Sprite> _lootSprites = {};
  final Map<int, Sprite> _augSprites = {};
  static const List<int> _rarityCol = [0xFFC8CCC0, 0xFF4A8CFF, 0xFFA866FF];
  static const List<String> _augIds = [
    'aug_vamp',
    'aug_power',
    'aug_haste',
    'aug_vitality',
    'aug_swift',
    'aug_ult',
    'aug_regen',
    'aug_ward',
    'aug_mana',
  ];
  static const List<int> _augCols = [
    0xFFD02A3A, // vamp: blood red
    0xFFA048FF, // power: violet
    0xFF3CD8FF, // haste: cyan
    0xFFB8CC48, // vitality: green-gold
    0xFF9C94BE, // swift: smoky violet-grey
    0xFFFFBE3C, // ult: gold
    0xFF5CDC6A, // regen: sap green
    0xFF96C8FF, // ward: pale rune blue
    0xFF6A6CFF, // mana: blue-violet
  ];

  /// Small object lying on the ground with a soft rarity light (ground glow +
  /// thin light shaft). Augments float as carved crystal shards with a
  /// stronger shaft. Unknown indexes draw a generic pouch.
  void drawLoot(Canvas c, double x, double y, int itemIndex, double time) {
    final valid = itemIndex >= 0 && itemIndex < Items.all.length;
    final def = valid ? Items.all[itemIndex] : null;
    final ph = x * 0.05 + y * 0.03;
    final pulse = 0.5 + 0.5 * math.sin(time * 2.4 + ph);
    final aug = def == null ? -1 : _augIds.indexOf(def.id);
    if (aug >= 0) {
      _drawAugment(c, x, y, aug, time, ph, pulse);
      return;
    }
    final rar = (def?.rarity.index ?? 0).clamp(0, 2);
    final col = _rarityCol[rar];
    final bob = math.sin(time * 2.2 + ph) * 1.1;
    Fx.glowOval(c, x, y + 4, 19 + rar * 3, 8.5 + rar, col, 0.2 + rar * 0.07 + pulse * 0.07);
    Fx.shadow(c, x + 1.5, y + 5, 11, 4.5, 0.9);
    Fx.shaft(c, x, y + 5, 9 + rar * 2.0, 30 + rar * 10 + pulse * 4, col, 0.28 + rar * 0.1 + pulse * 0.08);
    _p.color = const Color(0xFFFFFFFF);
    _lootSprite(valid ? itemIndex : -1).drawAt(c, x, y - 3 + bob, _p);
    final lg = _lootGlow(def?.id ?? '');
    if (lg != 0) Fx.glow(c, x, y - 2 + bob, 9 + pulse * 2, lg, 0.25 + pulse * 0.15);
    final k = (time * 0.31 + ph * 0.1) % 1.0;
    if (k < 0.14) {
      Fx.flare(c, x - 4, y - 9 + bob, 6.5, 0xFFFFFF, math.sin(math.pi * k / 0.14) * 0.7, 0.3);
    }
  }

  static int _lootGlow(String id) {
    switch (id) {
      case 'heal_potion':
        return 0xFF2A3A;
      case 'shield_potion':
        return 0xFFF0D0;
      case 'mana_potion':
        return 0x3D7BFF;
      case 'owl_eye':
        return 0xE09A20;
      case 'grimoire_3':
        return 0xA060FF;
      case 'precision_crystal':
        return 0x50C8E8;
      case 'focus':
        return 0x9A60E0;
      case 'storm_boots':
        return 0x5AA8FF;
      default:
        return 0;
    }
  }

  void _drawAugment(Canvas c, double x, double y, int a, double time, double ph, double pulse) {
    final colr = _augCols[a];
    final bob = math.sin(time * 1.8 + ph) * 2.4;
    final hy = y - 15 + bob;
    Fx.glowOval(c, x, y + 4, 26, 11, colr, 0.32 + pulse * 0.12);
    _s
      ..strokeWidth = 0.9
      ..color = Color(withA(colr, 0.22 + pulse * 0.12));
    c.drawOval(Rect.fromCenter(center: Offset(x, y + 4), width: 34 + pulse * 2, height: 13 + pulse), _s);
    Fx.shadow(c, x + 2, y + 5, 8 - bob * 0.3, 3.4, 0.65);
    Fx.shaft(c, x, y + 4, 15, 66 + pulse * 10, colr, 0.55 + pulse * 0.2);
    Fx.glow(c, x, hy, 22 + pulse * 4, colr, 0.4);
    final sp = math.cos(time * 1.3 + ph);
    final s = _augSprite(a, sp >= 0 ? 0 : 1);
    _p.color = const Color(0xFFFFFFFF);
    c.save();
    c.translate(x, hy);
    c.scale(0.55 + 0.45 * sp.abs(), 1);
    s.draw(c, _p);
    c.restore();
    Fx.glow(c, x, hy + 1, 6 + pulse * 2, lightC(colr, 0.35), 0.55 + pulse * 0.3);
    for (var i = 0; i < 2; i++) {
      final ang = time * 1.6 + i * math.pi + ph;
      final front = math.sin(ang) > 0;
      Fx.glow(c, x + math.cos(ang) * 13, hy + 3 + math.sin(ang) * 4, 3.2, colr, front ? 0.8 : 0.35);
    }
    final k = (time * 0.27 + ph * 0.1) % 1.0;
    if (k < 0.12) {
      Fx.flare(c, x - 2, hy - 9, 8, lightC(colr, 0.6), math.sin(math.pi * k / 0.12) * 0.8, 0.25);
    }
  }

  Sprite _lootSprite(int idx) {
    return _lootSprites[idx] ??= Sprite.bake(const Rect.fromLTRB(-16, -18, 16, 16), (c) {
      final id = (idx >= 0 && idx < Items.all.length) ? Items.all[idx].id : '';
      switch (id) {
        case 'robe':
          _lRobe(c);
        case 'runic_mail':
          _lMail(c);
        case 'aegis':
          _lAegis(c);
        case 'owl_eye':
          _lOwlEye(c);
        case 'astral_lens':
          _lLens(c);
        case 'focus':
          _lFocus(c, false);
        case 'precision_crystal':
          _lFocus(c, true);
        case 'grimoire_1':
          _lBook(c, 0xFF2E4430, 1);
        case 'grimoire_2':
          _lBook(c, 0xFF263450, 2);
        case 'grimoire_3':
          _lBook(c, 0xFF4A2030, 3);
        case 'wind_boots':
          _lBoots(c, false);
        case 'storm_boots':
          _lBoots(c, true);
        case 'hourglass':
          _lHourglass(c, false);
        case 'golden_hourglass':
          _lHourglass(c, true);
        case 'heal_potion':
          _lPotion(c, 0);
        case 'shield_potion':
          _lPotion(c, 1);
        case 'mana_potion':
          _lPotion(c, 2);
        default:
          _lPouch(c);
      }
    }, res: 3);
  }

  static void _lRobe(Canvas c) {
    c.save();
    c.rotate(-0.12);
    final b = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-11, -7.5, 11, 7.5), const Radius.circular(3)));
    Bk.ao(c, b, blur: 1.5, a: 0.6, dx: 0.6, dy: 1);
    Bk.lin(c, b, const Offset(-11, -8), const Offset(11, 8), const [0xFF4A4060, 0xFF2E283E, 0xFF1A1626]);
    // folds
    for (final y in [-3.0, 2.2]) {
      final f = Bk.curve([-11, y, -5, y - 1.2, 1, y + 0.8, 7, y - 0.6]);
      Bk.line(c, f, 0x77100C18, 1.5);
      Bk.line(c, f.shift(const Offset(0, -0.8)), 0x33A098C0, 0.6);
    }
    // collar fold
    final col = Bk.poly([-11, -7.5, -4, -7.5, -11, -1]);
    Bk.solid(c, col, 0x22C0B8E0);
    // dull gold trim band
    final trim = Path()..addRect(const Rect.fromLTRB(6.6, -7.5, 9.2, 7.5));
    Bk.lin(c, trim, const Offset(6.6, 0), const Offset(9.2, 0), const [0xFFA88C4C, 0xFF7A6430, 0xFF4A3A1C]);
    for (var i = 0; i < 4; i++) {
      Bk.solid(c, Bk.circle(7.9, -5.5 + i * 3.6, 0.45), 0xAAE0C88A);
    }
    Bk.inner(c, b, 2.4, 0xFF0A1030, 0.55);
    Bk.edge(c, b, 0x990A1030, 0.6);
    c.restore();
  }

  static void _lMail(Canvas c) {
    final shirt = _chamfer([-6, -10, 6, -10, 12, -6, 10, -1, 7, -3, 7, 11, -7, 11, -7, -3, -10, -1, -12, -6], 0.2);
    Bk.ao(c, shirt, blur: 1.5, a: 0.6, dx: 0.6, dy: 1);
    Bk.lin(c, shirt, const Offset(-8, -10), const Offset(8, 11), const [0xFF7E848A, 0xFF52585E, 0xFF2C3034]);
    c.save();
    c.clipPath(shirt);
    final s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.45
      ..color = const Color(0x66181C20);
    var row = 0;
    for (var y = -10.5; y < 11.5; y += 1.5) {
      for (var x = -12.5 + (row.isOdd ? 0.75 : 0); x < 12.5; x += 1.5) {
        c.drawCircle(Offset(x, y), 0.75, s);
      }
      row++;
    }
    c.restore();
    Bk.grain(c, shirt, ArtRng(3), 40, 0.2, 0.6, 0xFFE0E8F0, 0.25);
    Bk.solid(c, Bk.oval(0, -9.6, 3.4, 1.7), 0xFF111316);
    Bk.solid(c, Path()..addRect(const Rect.fromLTRB(-7, 5, 7, 6.8)), 0xFF2E241C);
    Bk.solid(c, Path()..addRect(const Rect.fromLTRB(-1.2, 4.8, 1.2, 7)), 0xFF8A7A50);
    final rn = Path()
      ..moveTo(0, -5)
      ..lineTo(0, 2)
      ..moveTo(0, -3)
      ..lineTo(2.2, -4.6)
      ..moveTo(0, -1)
      ..lineTo(-2.2, -2.6);
    Bk.bakeGlow(c, 0, -1.5, 6, _runeGlow, 0.25);
    Bk.line(c, rn, withA(_rune, 0.85), 0.8);
    Bk.inner(c, shirt, 2.2, 0xFF0A1030, 0.55);
    Bk.edge(c, shirt, 0x990A1030, 0.6);
  }

  static void _lAegis(Canvas c) {
    final s = Bk.circle(0, 0, 11.5);
    Bk.ao(c, s, blur: 1.5, a: 0.6, dx: 0.6, dy: 1);
    Bk.dome(c, s, -3, -4, 15, 0xFF4E565E, hi: 0.3, lo: 0.65);
    final face = Bk.circle(0, 0, 9);
    Bk.lin(c, face, const Offset(-8, -8), const Offset(8, 8), const [0xFF3E3650, 0xFF262230, 0xFF14121A]);
    final em = Path()
      ..moveTo(0, -7.5)
      ..lineTo(0, 7.5)
      ..moveTo(-7.5, 0)
      ..lineTo(7.5, 0)
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 5.5));
    Bk.bakeGlow(c, 0, 0, 9, 0xA866FF, 0.2);
    Bk.line(c, em, 0xCC0A1030, 1.6);
    Bk.line(c, em, 0xFFA08048, 0.7);
    final boss = Bk.circle(0, 0, 3.2);
    Bk.ao(c, boss, blur: 1, a: 0.6, dx: 0.4, dy: 0.6);
    Bk.dome(c, boss, -1, -1.2, 4.2, 0xFF9A7A40, hi: 0.45, lo: 0.55);
    Bk.spec(c, -1, -1.2, 1, 0.7, 0.6);
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * math.pi * 2;
      Bk.rivet(c, math.cos(a) * 10.3, math.sin(a) * 10.3, 0.6, 0xFF9AA0A8);
    }
    for (var i = 0; i < 3; i++) {
      Bk.seg(c, -6.0 + i * 4, 2.0 + i, -3.0 + i * 4, 4.0 - i, 0x30E0E4E8, 0.4);
    }
    Bk.inner(c, face, 2, 0xFF0A1030, 0.5);
    Bk.rim(c, s, 1, 1.2, 0x44E0E4E8, 0.8, 0.4);
    Bk.edge(c, s, 0x990A1030, 0.6);
  }

  static void _lOwlEye(Canvas c) {
    for (var i = 0; i <= 14; i++) {
      final a = math.pi + i / 14 * math.pi;
      final lx = math.cos(a) * 8.5, ly = -4 + math.sin(a) * 8.5;
      final link = Bk.oval(lx, ly, 0.9, 0.6);
      Bk.edge(c, link, 0xFF6A5430, 0.6);
    }
    final disc = Bk.circle(0, 3, 6.5);
    Bk.ao(c, disc, blur: 1.2, a: 0.6, dx: 0.5, dy: 0.8);
    // ear tufts
    for (final sd in [-1.0, 1.0]) {
      final ear = Bk.poly([sd * 3.5, -2.2, sd * 6.5, -4.2, sd * 5.8, 0.2]);
      Bk.lin(c, ear, Offset(sd * 3.5, -2), Offset(sd * 6.5, -4), const [0xFF6A5028, 0xFF3A2A14]);
    }
    Bk.dome(c, disc, -1.5, 1.5, 8, 0xFF6E5430, hi: 0.4, lo: 0.6);
    Bk.line(c, Bk.circle(0, 3, 5.2), 0x880A1030, 0.8);
    final eye = Bk.circle(0, 3, 3.6);
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(const Offset(-0.8, 2.2), 4.4, const [Color(0xFFFFE08A), Color(0xFFE09A20), Color(0xFF5A2A06)]);
    c.drawPath(eye, Bk.f);
    Bk.f.shader = null;
    Bk.solid(c, Bk.oval(0, 3, 0.8, 2.8), 0xFF0A1030);
    Bk.spec(c, -1.2, 1.8, 1.0, 0.7, 0.8);
    Bk.edge(c, disc, 0x990A1030, 0.6);
  }

  static void _lLens(Canvas c) {
    Bk.seg(c, 4, 4, 11.5, 11.5, 0xAA0A1030, 3.4);
    Bk.seg(c, 4, 4, 11, 11, 0xFF2A2420, 2.6);
    Bk.seg(c, 4, 4, 11, 11, 0x55C8C0B0, 0.6);
    final ring = Bk.circle(-2, -2, 8.5);
    Bk.ao(c, ring, blur: 1.4, a: 0.6, dx: 0.6, dy: 0.9);
    Bk.dome(c, ring, -4, -4.5, 11, 0xFF9CA0A8, hi: 0.35, lo: 0.65);
    final glass = Bk.circle(-2, -2, 6.8);
    Bk.f
      ..color = const Color(0xFFFFFFFF)
      ..shader = rg(const Offset(-3.5, -3.5), 8.5, const [Color(0xFF4A6AB0), Color(0xFF1A2A5A), Color(0xFF080E24)]);
    c.drawPath(glass, Bk.f);
    Bk.f.shader = null;
    final rng = ArtRng(77);
    for (var i = 0; i < 9; i++) {
      final a = rng.next() * 6.28, d = rng.next() * 5.5;
      Bk.solid(c, Bk.circle(-2 + math.cos(a) * d, -2 + math.sin(a) * d, rng.range(0.25, 0.55)), 0xDDE8F0FF);
    }
    Bk.line(c, Bk.poly([-5, -3, -2.5, -0.5, 0.5, -4, 2.5, -1], close: false), 0x5590B0FF, 0.4);
    Bk.spec(c, -5, -5, 2.2, 1.2, 0.6);
    Bk.edge(c, ring, 0x990A1030, 0.6);
  }

  static void _crystal(Canvas c, double x, double y, double a, double len, double w, List<int> cols) {
    final ca = math.cos(a), sa = math.sin(a);
    Offset t(double u, double v) => Offset(x + ca * u - sa * v, y + sa * u + ca * v);
    final b0 = t(0, -w * 0.6), s0 = t(len * 0.72, -w), tip = t(len, 0), s1 = t(len * 0.72, w), b1 = t(0, w * 0.6);
    final mid = t(len * 0.05, 0);
    final whole = Path()..addPolygon([b0, s0, tip, s1, b1], true);
    Bk.ao(c, whole, blur: 1, a: 0.5, dx: 0.5, dy: 0.7);
    final left = Path()..addPolygon([b0, s0, tip, mid], true);
    final right = Path()..addPolygon([mid, tip, s1, b1], true);
    Bk.lin(c, left, b0, tip, [cols[2], cols[1]]);
    Bk.lin(c, right, b1, tip, [cols[1], cols[0]]);
    Bk.line(c, Path()..addPolygon([mid, tip], false), withA(lightC(cols[0], 0.5), 0.6), 0.45);
    Bk.edge(c, whole, withA(darkC(cols[2], 0.6), 0.8), 0.5);
  }

  static void _lFocus(Canvas c, bool precision) {
    if (!precision) {
      final base = Bk.oval(0, 8.5, 8, 3.2);
      Bk.ao(c, base, blur: 1.2, a: 0.6, dy: 0.8);
      Bk.dome(c, base, -2, 7.5, 9, 0xFF3A3C40, hi: 0.25, lo: 0.6);
      Bk.bakeGlow(c, 0, 0, 12, 0x9A60E0, 0.25);
      const cols = [0xFFC8A8F0, 0xFF7A48C0, 0xFF2E1658];
      _crystal(c, -3.5, 8, -math.pi / 2 - 0.45, 11, 2.6, cols);
      _crystal(c, 3.8, 8.5, -math.pi / 2 + 0.5, 10, 2.4, cols);
      _crystal(c, 0, 8.5, -math.pi / 2, 19, 3.6, cols);
    } else {
      Bk.bakeGlow(c, 0, -2, 12, 0x50C8E8, 0.25);
      const cols = [0xFFD8FAFF, 0xFF50C0E0, 0xFF0A3A50];
      _crystal(c, 0, 9, -math.pi / 2, 22, 4.2, cols);
      // silver claw setting
      for (final sd in [-1.0, 0.0, 1.0]) {
        final p = Bk.curve([sd * 2.5, 11.5, sd * 5, 8, sd * 4.2, 4.5]);
        Bk.line(c, p, 0xAA0A1030, 1.8);
        Bk.line(c, p, 0xFF9CA2AA, 1.1);
      }
      final base = Bk.oval(0, 11.5, 4.5, 1.8);
      Bk.dome(c, base, -1, 11, 5, 0xFF8A9098, hi: 0.4, lo: 0.6);
    }
  }

  static void _lBook(Canvas c, int col, int n) {
    c.save();
    c.rotate(-0.1);
    final pages = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-8, -10, 10, 12), const Radius.circular(1.5)));
    Bk.ao(c, pages, blur: 1.5, a: 0.6, dx: 0.6, dy: 1);
    Bk.solid(c, pages, 0xFF9C9078);
    for (var i = 0; i < 6; i++) {
      Bk.seg(c, -7, 10.6 - i * 0.35, 9.6, 10.6 - i * 0.35, 0x553A3020, 0.25);
      Bk.seg(c, 9.6 - i * 0.35, -9, 9.6 - i * 0.35, 11, 0x553A3020, 0.25);
    }
    final cover = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-9, -11, 9, 11), const Radius.circular(1.5)));
    Bk.lin(c, cover, const Offset(-9, -11), const Offset(9, 11), [lightC(col, 0.1), col, darkC(col, 0.55)]);
    Bk.grain(c, cover, ArtRng(n * 7), 30, 0.3, 0.9, 0xFF0A1030, 0.35);
    final spine = Path()..addRect(const Rect.fromLTRB(-9, -11, -6, 11));
    Bk.solid(c, spine, withA(darkC(col, 0.5), 0.9));
    for (final y in [-7.0, 0.0, 7.0]) {
      Bk.seg(c, -9, y, -6, y, 0xAA8A7444, 0.6);
    }
    for (final cx in [-1.0, 1.0]) {
      for (final cy in [-1.0, 1.0]) {
        final x0 = cx > 0 ? 9.0 : -6.0, y0 = cy * 11;
        final corner = Bk.poly([x0, y0, x0 - cx.sign * 3.2 * (cx > 0 ? 1 : -1), y0, x0, y0 - cy * 3.2]);
        Bk.solid(c, corner, 0xFF7E8288);
      }
    }
    // emblem
    final em = Path();
    if (n == 1) {
      em.addOval(Rect.fromCircle(center: const Offset(1.5, 0), radius: 3.6));
      em
        ..moveTo(1.5, -3.6)
        ..lineTo(1.5, 3.6);
    } else if (n == 2) {
      em
        ..moveTo(-2.5, 0)
        ..quadraticBezierTo(1.5, -4, 5.5, 0)
        ..quadraticBezierTo(1.5, 4, -2.5, 0)
        ..addOval(Rect.fromCircle(center: const Offset(1.5, 0), radius: 1.2));
    } else {
      em.addPath(Bk.star(1.5, 0, 4.6, 1.9, -math.pi / 2, 4), Offset.zero);
      em.addOval(Rect.fromCircle(center: const Offset(1.5, 0), radius: 5.4));
    }
    if (n == 3) Bk.bakeGlow(c, 1.5, 0, 8, 0xA060FF, 0.35);
    Bk.line(c, em, 0xCC0A1030, 1.6);
    Bk.line(c, em, n == 3 ? 0xFFC8A0FF : 0xFF9A8450, 0.6);
    final clasp = Path()..addRect(const Rect.fromLTRB(8, -1.6, 10.8, 1.6));
    Bk.solid(c, clasp, 0xFF8A8E92);
    Bk.inner(c, cover, 2, 0xFF0A1030, 0.5);
    Bk.edge(c, cover, 0x990A1030, 0.6);
    c.restore();
  }

  static void _lBoots(Canvas c, bool storm) {
    final leather = storm ? 0xFF2E3644 : 0xFF3E2E22;
    for (var i = 0; i < 2; i++) {
      c.save();
      c.translate(i == 0 ? -3.5 : 2.5, i == 0 ? -1.5 : 1.5);
      final col = i == 0 ? darkC(leather, 0.3) : leather;
      final boot = Path()
        ..moveTo(-4.5, -11)
        ..lineTo(2, -11)
        ..lineTo(2, 2)
        ..quadraticBezierTo(8.5, 2.5, 9.5, 5.5)
        ..quadraticBezierTo(9.5, 8, 7, 8)
        ..lineTo(-4.5, 8)
        ..close();
      Bk.ao(c, boot, blur: 1.2, a: 0.6, dx: 0.6, dy: 0.9);
      Bk.lin(c, boot, const Offset(-4.5, -11), const Offset(8, 8), [lightC(col, 0.1), col, darkC(col, 0.5)]);
      Bk.grain(c, boot, ArtRng(11 + i), 18, 0.3, 0.8, 0xFF0A1030, 0.3);
      // sole
      Bk.solid(c, Path()..addRect(const Rect.fromLTRB(-4.5, 6.6, 8, 8)), 0xFF15100C);
      // cuff fold
      final cuff = Path()..addRect(const Rect.fromLTRB(-5, -11.5, 2.5, -8.5));
      Bk.lin(c, cuff, const Offset(0, -11.5), const Offset(0, -8.5), [lightC(col, 0.2), darkC(col, 0.2)]);
      // laces
      for (var k = 0; k < 3; k++) {
        final y = -6.5 + k * 2.6;
        Bk.seg(c, -1.5, y, 1.5, y + 1.6, 0x88B0A080, 0.4);
        Bk.seg(c, 1.5, y, -1.5, y + 1.6, 0x88B0A080, 0.4);
      }
      if (storm) {
        final toe = Path()
          ..moveTo(4, 2.4)
          ..quadraticBezierTo(8.5, 2.7, 9.4, 5.5)
          ..quadraticBezierTo(9.4, 7.5, 7, 7.5)
          ..lineTo(4, 7.5)
          ..close();
        Bk.lin(c, toe, const Offset(4, 2.5), const Offset(9, 7.5), const [0xFF9AA2AA, 0xFF4A5058]);
        final bolt = Bk.poly([-3.5, -7, -1, -3, -2.5, -3, 0, 2], close: false);
        Bk.bakeGlow(c, -1.5, -2.5, 5, 0x5AA8FF, 0.3);
        Bk.line(c, bolt, 0xFF8AC8FF, 0.7);
      } else {
        // small grey feather at the heel
        final fe = Bk.leaf(-4.5, -4, math.pi + 0.5, 6, 1.6);
        Bk.lin(c, fe, const Offset(-4.5, -4), const Offset(-9, -7), const [0xFF6E6A60, 0xFFA8A496]);
        Bk.seg(c, -4.5, -4, -9.2, -6.8, 0x88302A24, 0.3);
      }
      Bk.inner(c, boot, 1.6, 0xFF0A1030, 0.5);
      Bk.edge(c, boot, 0x990A1030, 0.5);
      c.restore();
    }
  }

  static void _lHourglass(Canvas c, bool gold) {
    final frame = gold ? 0xFFB08A3A : 0xFF4A3424;
    final glass = Path()
      ..moveTo(-5.5, -9.5)
      ..cubicTo(-5.5, -3, -1, -1.5, -0.8, 0)
      ..cubicTo(-1, 1.5, -5.5, 3, -5.5, 9.5)
      ..lineTo(5.5, 9.5)
      ..cubicTo(5.5, 3, 1, 1.5, 0.8, 0)
      ..cubicTo(1, -1.5, 5.5, -3, 5.5, -9.5)
      ..close();
    Bk.ao(c, Bk.oval(0, 0, 8, 12), blur: 1.5, a: 0.5, dx: 0.6, dy: 1);
    Bk.solid(c, glass, 0x3A24343C);
    c.save();
    c.clipPath(glass);
    final sand = gold ? 0xFFE8C870 : 0xFFB89A68;
    Bk.lin(c, Bk.oval(0, 9.5, 6, 4.5), const Offset(0, 5), const Offset(0, 10), [lightC(sand, 0.2), darkC(sand, 0.3)]);
    Bk.solid(c, Path()..addRect(const Rect.fromLTRB(-6, -9.5, 6, -6.5)), darkC(sand, 0.15));
    Bk.seg(c, 0, -1, 0, 6, withA(sand, 0.9), 0.5);
    c.restore();
    Bk.edge(c, glass, 0x77C8D8E0, 0.5);
    Bk.spec(c, -3.5, -5.5, 0.9, 2.6, 0.55);
    Bk.spec(c, -3.5, 5.5, 0.9, 2.2, 0.35);
    for (final y in [-11.0, 11.0]) {
      final cap = Path()
        ..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, y), width: 16, height: 3), const Radius.circular(1)));
      Bk.ao(c, cap, blur: 0.8, a: 0.5, dy: 0.5);
      Bk.lin(c, cap, Offset(-8, y - 1.5), Offset(8, y + 1.5), [lightC(frame, 0.25), frame, darkC(frame, 0.5)]);
      Bk.edge(c, cap, 0x990A1030, 0.5);
    }
    for (final x in [-7.0, 7.0]) {
      final post = Path()..addRect(Rect.fromLTRB(x - 0.8, -9.5, x + 0.8, 9.5));
      Bk.lin(c, post, Offset(x - 0.8, 0), Offset(x + 0.8, 0), [lightC(frame, 0.2), darkC(frame, 0.4)]);
    }
    if (gold) Bk.bakeGlow(c, 0, 0, 10, 0xFFC060, 0.12);
  }

  static void _lPotion(Canvas c, int kind) {
    final Path body;
    final Rect neck;
    final double level;
    final List<int> liq;
    if (kind == 0) {
      body = Bk.circle(0, 3, 8.5);
      neck = const Rect.fromLTRB(-2.6, -9, 2.6, -4);
      level = -1;
      liq = const [0xFFE04048, 0xFF9A1424, 0xFF4A0810];
    } else if (kind == 1) {
      body = _chamfer(const [-4.6, -5, 4.6, -5, 5.6, 9, 0, 12.5, -5.6, 9], 0.15);
      neck = const Rect.fromLTRB(-2, -10, 2, -4.5);
      level = -2.5;
      liq = const [0xFFFFF6E0, 0xFFE0D4A8, 0xFF8A7A50];
    } else {
      body = Path()
        ..moveTo(-3, -5)
        ..lineTo(3, -5)
        ..lineTo(9, 8.5)
        ..quadraticBezierTo(9.5, 12, 6, 12)
        ..lineTo(-6, 12)
        ..quadraticBezierTo(-9.5, 12, -9, 8.5)
        ..close();
      neck = const Rect.fromLTRB(-2.4, -10, 2.4, -4);
      level = 0;
      liq = const [0xFF7AB8FF, 0xFF3D7BFF, 0xFF0E1A60];
    }
    final glass = Path.combine(PathOperation.union, body, Path()..addRect(neck));
    Bk.ao(c, glass, blur: 1.4, a: 0.55, dx: 0.6, dy: 1);
    Bk.solid(c, glass, 0x66101418);
    c.save();
    c.clipPath(body);
    Bk.lin(c, Path()..addRect(Rect.fromLTRB(-12, level, 12, 14)), Offset(0, level), const Offset(0, 13), liq);
    Bk.bakeGlow(c, 0, (level + 12) / 2, 8, liq[1] & 0xFFFFFF, 0.45);
    Bk.seg(c, -9, level, 9, level, withA(lightC(liq[0], 0.4), 0.85), 0.8);
    if (kind == 0) {
      for (var i = 0; i < 4; i++) {
        Bk.line(c, Bk.circle(-3 + i * 2.2, 6 - (i % 2) * 3, 0.6 + (i % 2) * 0.3), 0x88FFB0B0, 0.35);
      }
    } else if (kind == 1) {
      for (var i = 0; i < 6; i++) {
        Bk.solid(c, Bk.circle(-3 + (i * 37 % 7), 1 + (i * 23 % 9), 0.35), 0xEEFFFFFF);
      }
    } else {
      final sw = Path();
      for (var i = 0; i <= 26; i++) {
        final t = i / 26;
        final a = t * math.pi * 3.2;
        final r = 1 + t * 5;
        final px = math.cos(a) * r, py = 6 + math.sin(a) * r * 0.55;
        if (i == 0) {
          sw.moveTo(px, py);
        } else {
          sw.lineTo(px, py);
        }
      }
      Bk.line(c, sw, 0x669AE8FF, 1.4);
      Bk.line(c, sw, 0xDDB8F4FF, 0.5);
    }
    c.restore();
    Bk.edge(c, body, 0x88C8D4DC, 0.55);
    Bk.edge(c, Path()..addRect(neck), 0x66C8D4DC, 0.5);
    Bk.spec(c, kind == 2 ? -4.5 : -4, kind == 1 ? 1 : 2, 1.2, 3.2, 0.6);
    // stopper / cap
    if (kind == 0) {
      final cork = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-2.9, -12, 2.9, -8.5), const Radius.circular(1)));
      Bk.dome(c, cork, -0.8, -11, 4, 0xFF6A4A30, hi: 0.25, lo: 0.55);
    } else if (kind == 1) {
      final cap = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-2.7, -12.8, 2.7, -9.3), const Radius.circular(1)));
      Bk.dome(c, cap, -0.8, -12, 4, 0xFFC8CCD0, hi: 0.4, lo: 0.55);
      Bk.seg(c, -2.7, -9.6, 2.7, -9.6, 0xFFC8A860, 0.7);
    } else {
      final cap = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-3, -12.5, 3, -9), const Radius.circular(1.4)));
      Bk.dome(c, cap, -0.8, -11.5, 4, 0xFF2A2440, hi: 0.3, lo: 0.55);
      Bk.solid(c, Bk.circle(0, -10.8, 0.9), 0xFF9AE8FF);
    }
  }

  static void _lPouch(Canvas c) {
    final sack = Bk.smooth(const [-2, -5, 2, -5, 8, 0, 8, 7, 3, 10, -3, 10, -8, 7, -8, 0]);
    Bk.ao(c, sack, blur: 1.4, a: 0.6, dx: 0.6, dy: 1);
    Bk.dome(c, sack, -2, 1, 11, 0xFF4A3A2A, hi: 0.22, lo: 0.6);
    Bk.grain(c, sack, ArtRng(5), 26, 0.3, 0.8, 0xFF0A1030, 0.3);
    final top = Bk.poly([-3, -5, 3, -5, 4.5, -9, 0, -7.5, -4.5, -9]);
    Bk.dome(c, top, -1, -7, 5, 0xFF56442F, hi: 0.2, lo: 0.5);
    Bk.seg(c, -3.5, -5, 3.5, -5, 0xFF8A7A5A, 0.9);
    Bk.inner(c, sack, 2, 0xFF0A1030, 0.5);
    Bk.edge(c, sack, 0x990A1030, 0.5);
    final coin = Bk.circle(5.5, 9.5, 2);
    Bk.dome(c, coin, 5, 9, 2.5, 0xFFA8883C, hi: 0.4, lo: 0.5);
  }

  Sprite _augSprite(int a, int frame) =>
      _augSprites[a * 2 + frame] ??= Sprite.bake(const Rect.fromLTRB(-11, -18, 11, 18), (c) => _paintAugShard(c, a, frame), res: 3);

  static void _paintAugShard(Canvas c, int a, int frame) {
    final col = _augCols[a % _augCols.length];
    final rx = frame == 0 ? -1.6 : 1.6;
    const top = -15.5, bot = 15.5;
    final body = Bk.poly([0, top, 7, -7, 6, 8, 0, bot, -6, 8, -7, -7]);
    final left = Bk.poly([0, top, rx, -6, rx, 7, 0, bot, -6, 8, -7, -7]);
    final right = Bk.poly([0, top, 7, -7, 6, 8, 0, bot, rx, 7, rx, -6]);
    final smoke = mixC(col, 0xFF0A1030, 0.78);
    final lc = frame == 0 ? darkC(smoke, 0.35) : lightC(smoke, 0.1);
    final rc = frame == 0 ? lightC(smoke, 0.1) : darkC(smoke, 0.35);
    Bk.lin(c, left, const Offset(-7, top), const Offset(0, bot), [lightC(lc, 0.15), lc, darkC(lc, 0.4)]);
    Bk.lin(c, right, const Offset(7, top), const Offset(0, bot), [lightC(rc, 0.15), rc, darkC(rc, 0.4)]);
    // carved bands
    for (final y in [-9.0, 10.0]) {
      final band = Bk.curve([-6.6, y, rx, y + 0.8, 6.6, y]);
      Bk.line(c, band, 0xAA0A1030, 1.1);
      Bk.line(c, band.shift(const Offset(0, 0.6)), withA(lightC(col, 0.2), 0.35), 0.4);
      for (var k = -1; k <= 1; k++) {
        Bk.solid(c, Bk.circle(rx + k * 3.0, y + (y < 0 ? -2 : 2), 0.45), withA(lightC(col, 0.4), 0.6));
      }
    }
    // glowing core
    Bk.blurFill(c, Bk.oval(rx * 0.3, 0.5, 3.8, 6.5), withA(col, 0.85), 2.2);
    Bk.blurFill(c, Bk.oval(rx * 0.3, 0.5, 1.9, 3.8), withA(lightC(col, 0.6), 0.9), 1.0);
    c.save();
    c.translate(rx * 0.3, 0.5);
    final g = _augGlyph(a);
    Bk.line(c, g, withA(darkC(col, 0.7), 0.6), 1.7);
    Bk.line(c, g, lightC(col, 0.78), 0.7);
    c.restore();
    // facet edges
    Bk.line(c, Bk.poly([0, top, rx, -6, rx, 7, 0, bot], close: false), withA(lightC(col, 0.55), 0.5), 0.45);
    Bk.edge(c, body, withA(lightC(col, 0.3), 0.4), 0.5);
    Bk.spec(c, frame == 0 ? 3.5 : -3.5, -8, 1.1, 3, 0.45);
  }

  static Path _augGlyph(int a) {
    final p = Path();
    switch (a) {
      case 0: // fangs
        p
          ..moveTo(-4, -3.6)
          ..quadraticBezierTo(0, -1.6, 4, -3.6)
          ..moveTo(-3.2, -2.9)
          ..quadraticBezierTo(-2.6, 1.5, -1.5, 4)
          ..quadraticBezierTo(-1.0, 1.0, -0.6, -2.2)
          ..moveTo(3.2, -2.9)
          ..quadraticBezierTo(2.6, 1.5, 1.5, 4)
          ..quadraticBezierTo(1.0, 1.0, 0.6, -2.2);
      case 1: // burning sigil
        p
          ..addPolygon(const [Offset(0, -4.6), Offset(4, 3), Offset(-4, 3)], true)
          ..moveTo(0, 2)
          ..quadraticBezierTo(-1.7, 0, 0, -2.2)
          ..quadraticBezierTo(1.7, 0, 0, 2);
      case 2: // spiral
        for (var i = 0; i <= 24; i++) {
          final t = i / 24;
          final an = t * math.pi * 3.6;
          final r = 0.4 + t * 4.2;
          if (i == 0) {
            p.moveTo(math.cos(an) * r, math.sin(an) * r);
          } else {
            p.lineTo(math.cos(an) * r, math.sin(an) * r);
          }
        }
      case 3: // heart
        p
          ..moveTo(0, 4)
          ..cubicTo(-5, 0, -3.6, -4.6, 0, -2)
          ..cubicTo(3.6, -4.6, 5, 0, 0, 4)
          ..close();
      case 4: // wing / feather
        p
          ..moveTo(-4, 4)
          ..quadraticBezierTo(-2, -3, 4, -4.5)
          ..quadraticBezierTo(2, 0.5, -4, 4)
          ..moveTo(-2, 1.6)
          ..lineTo(1, -1.4)
          ..moveTo(-0.6, 2.4)
          ..lineTo(2.2, -0.4);
      case 5: // echo rings
        p
          ..addOval(Rect.fromCircle(center: Offset.zero, radius: 1.3))
          ..addArc(Rect.fromCircle(center: Offset.zero, radius: 3), -0.8, 1.6)
          ..addArc(Rect.fromCircle(center: Offset.zero, radius: 3), math.pi - 0.8, 1.6)
          ..addArc(Rect.fromCircle(center: Offset.zero, radius: 4.6), -0.7, 1.4)
          ..addArc(Rect.fromCircle(center: Offset.zero, radius: 4.6), math.pi - 0.7, 1.4);
      case 6: // sap droplet / leaf
        p
          ..moveTo(0, -4.6)
          ..cubicTo(3.6, -0.5, 3.6, 4, 0, 4)
          ..cubicTo(-3.6, 4, -3.6, -0.5, 0, -4.6)
          ..moveTo(0, -1.8)
          ..lineTo(0, 3);
      case 7: // cracked rune shield
        p
          ..moveTo(0, -4.6)
          ..lineTo(3.8, -3)
          ..lineTo(3.2, 1.5)
          ..quadraticBezierTo(1.8, 3.8, 0, 4.6)
          ..quadraticBezierTo(-1.8, 3.8, -3.2, 1.5)
          ..lineTo(-3.8, -3)
          ..close()
          ..moveTo(0.5, -4.4)
          ..lineTo(-0.6, -1)
          ..lineTo(0.8, 0.6)
          ..lineTo(-0.3, 3.6);
      default: // arcane fount
        p
          ..moveTo(-3.6, 4)
          ..lineTo(3.6, 4)
          ..moveTo(0, 4)
          ..lineTo(0, -1.6)
          ..moveTo(0, -1.6)
          ..quadraticBezierTo(-2.6, -4.6, -3.8, 0.2)
          ..moveTo(0, -1.6)
          ..quadraticBezierTo(2.6, -4.6, 3.8, 0.2)
          ..addOval(Rect.fromCircle(center: const Offset(0, -3.6), radius: 0.8));
    }
    return p;
  }

  // ---------------------------------------------------------------- echo orb
  final Map<int, Sprite> _souls = {};

  /// Wispy spectral soul-flame in the fallen hero's tint (grants one ultimate).
  void drawEchoOrb(Canvas c, double x, double y, int heroIndex, double time) {
    final hi = heroIndex.clamp(0, Heroes.all.length - 1);
    final h = Heroes.all[hi];
    final ph = x * 0.03 + y * 0.02;
    final bob = math.sin(time * 1.7 + ph) * 2.5;
    final pulse = 0.5 + 0.5 * math.sin(time * 3.1 + ph);
    final tint = mixC(h.glowColor, 0xFFAEEBFF, 0.45) & 0xFFFFFF;
    // ground: cold mist + faint rune circle
    Fx.glowOval(c, x, y + 8, 34, 15, tint, 0.26 + pulse * 0.1);
    c.save();
    c.translate(x, y + 8);
    c.scale(1, 0.5);
    c.rotate(time * 0.4);
    _s
      ..strokeWidth = 1.1
      ..color = Color(withA(tint, 0.2 + pulse * 0.12));
    c.drawCircle(Offset.zero, 26, _s);
    final r21 = Rect.fromCircle(center: Offset.zero, radius: 21);
    for (var i = 0; i < 6; i++) {
      c.drawArc(r21, i * math.pi / 3, 0.6, false, _s);
    }
    c.restore();
    Fx.shadow(c, x + 2, y + 9, 9, 4, 0.5);
    final oy = y - 2 + bob;
    // dark halo so the spectral light reads on any ground
    Fx.soft(c, x, oy - 12, 24, 0x04070A, 0.35);
    Fx.glow(c, x, oy - 10, 30 + pulse * 6, tint, 0.28);
    final soul = _souls[hi] ??= _bakeSoul(h, hi);
    _addSprite.color = const Color(0xD9FFFFFF);
    c.save();
    c.translate(x, oy);
    c.skew(math.sin(time * 2.3 + ph) * 0.12, 0);
    c.scale(1 + math.sin(time * 6.1 + ph) * 0.05, 1 + math.sin(time * 4.3 + ph) * 0.08);
    soul.draw(c, _addSprite);
    c.restore();
    _addSprite.color = const Color(0x80FFFFFF);
    c.save();
    c.translate(x + math.sin(time * 3.7 + ph) * 1.5, oy - 5);
    c.skew(-math.sin(time * 2.9 + ph) * 0.18, 0);
    c.scale(0.68, 0.72 + math.sin(time * 7.3 + ph) * 0.08);
    soul.draw(c, _addSprite);
    c.restore();
    // rising wisps
    for (var i = 0; i < 5; i++) {
      final k = (time * 0.7 + i / 5 + ph) % 1.0;
      final sx = x + math.sin(k * 6 + i * 1.7 + time * 2) * (3 + k * 8);
      final sy = oy - 14 - k * 36;
      Fx.glow(c, sx, sy, 4.5 * (1 - k) + 1.2, tint, (1 - k) * 0.55);
    }
    Fx.glow(c, x, oy - 4, 6 + pulse * 2, 0xFFFFFF, 0.35 + pulse * 0.2);
  }

  Sprite _bakeSoul(HeroDef h, int hi) {
    final tint = mixC(h.glowColor, 0xFFAEEBFF, 0.45);
    return Sprite.bake(const Rect.fromLTRB(-24, -50, 24, 18), (c) {
      Path flame(double w, double hgt, double by) => Path()
        ..moveTo(0, by - hgt)
        ..cubicTo(w * 0.3, by - hgt * 0.62, w * 1.05, by - hgt * 0.34, w * 0.9, by - hgt * 0.08)
        ..cubicTo(w * 0.8, by + w * 0.55, -w * 0.8, by + w * 0.55, -w * 0.9, by - hgt * 0.08)
        ..cubicTo(-w * 1.05, by - hgt * 0.34, -w * 0.3, by - hgt * 0.62, 0, by - hgt)
        ..close();
      Bk.blurFill(c, flame(13, 50, 6), withA(darkC(tint, 0.25), 0.4), 6);
      Bk.blurFill(c, flame(9.5, 40, 5), withA(tint, 0.55), 3);
      // side tongues
      c.save();
      c.translate(-5, -2);
      c.rotate(-0.35);
      Bk.blurFill(c, flame(3.5, 22, 0), withA(tint, 0.45), 1.8);
      c.restore();
      c.save();
      c.translate(5, -4);
      c.rotate(0.4);
      Bk.blurFill(c, flame(3, 18, 0), withA(tint, 0.4), 1.8);
      c.restore();
      Bk.blurFill(c, flame(6, 27, 4), withA(lightC(tint, 0.6), 0.85), 1.6);
      Bk.blurFill(c, Bk.oval(0, 0, 4.4, 5.6), 0xEEFFFFFF, 1.6);
      // faint hero emblem inside the core
      c.save();
      c.translate(0, -9);
      c.scale(0.55);
      Bk.line(c, _emblem(hi), withA(darkC(tint, 0.6), 0.55), 2.6);
      c.restore();
    });
  }

  static Path _emblem(int hi) {
    switch (hi) {
      case 0: // flame
        return Path()
          ..moveTo(0, 7)
          ..cubicTo(-6, 6, -6, -1, -1, -7)
          ..cubicTo(0, -3, 3, -3, 2, 0)
          ..cubicTo(5, 1, 5, 6, 0, 7);
      case 1: // snowflake
        final p = Path();
        for (var i = 0; i < 3; i++) {
          final a = i * math.pi / 3;
          p
            ..moveTo(math.cos(a) * 7, math.sin(a) * 7)
            ..lineTo(-math.cos(a) * 7, -math.sin(a) * 7);
        }
        return p;
      case 2: // leaf
        return Path()
          ..moveTo(-6, 6)
          ..quadraticBezierTo(-6, -6, 6, -6)
          ..quadraticBezierTo(6, 6, -6, 6)
          ..moveTo(-6, 6)
          ..lineTo(3, -3);
      case 3: // dagger
        return Path()
          ..moveTo(-6, 6)
          ..lineTo(6, -6)
          ..moveTo(-6, 1)
          ..lineTo(-1, 6);
      case 4: // hammer
        return Path()
          ..moveTo(0, 7)
          ..lineTo(0, -3)
          ..moveTo(-6, -3)
          ..lineTo(6, -3)
          ..lineTo(6, -7)
          ..lineTo(-6, -7)
          ..close();
      default: // star
        return Bk.star(0, 0, 7.5, 3);
    }
  }

  // ---------------------------------------------------------------- runestone
  final Map<int, Sprite> _runestones = {};
  final Map<int, Sprite> _runestoneGlow = {};

  /// Runestone obstacle with charge state: 1 = ready, 0 = depleted.
  void drawRunestone(Canvas c, double x, double y, double r, int variant, double time, {double charge = 1}) {
    final v = variant % 2;
    final rb = (r / 2).round();
    final key = rb * 4 + v;
    final rr = rb * 2.0;
    final body = _runestones[key] ??= _bakeRunestone(rr, v);
    final glow = _runestoneGlow[key] ??= _bakeRunestoneGlow(rr, v);
    final ch = charge.clamp(0.0, 1.0);
    _p.color = const Color(0xFFFFFFFF);
    body.drawAt(c, x, y, _p);
    final pulse = 0.5 + 0.5 * math.sin(time * 2.2 + x * 0.01);
    final ready = ch >= 0.999;
    final a = ready ? 0.6 + pulse * 0.4 : ch * 0.35;
    if (a > 0.01) {
      _addSprite.color = Color.fromRGBO(255, 255, 255, a);
      glow.drawAt(c, x, y, _addSprite);
    }
    final m = _mono(rr, v);
    final gx = x + m.glyphX, gy = y + m.glyphY;
    if (ready) {
      Fx.glow(c, gx, gy, rr * 1.6 + pulse * 6, _runeGlow, 0.2 + pulse * 0.12);
      Fx.glowOval(c, x, y + rr * 0.3, rr * 1.5, rr * 0.7, _runeGlow, 0.12 + pulse * 0.08);
      for (var i = 0; i < 3; i++) {
        final k = (time * 0.45 + i / 3) % 1.0;
        final ang = i * 2.1 + time * 0.8;
        Fx.glow(c, gx + math.cos(ang) * rr * 0.5, gy - k * 34 + math.sin(ang) * 3, 3.5 * (1 - k) + 1, _runeGlow,
            (1 - k) * 0.85);
      }
    } else if (ch > 0) {
      // refilling arc on the ground
      final rect = Rect.fromCenter(center: Offset(x, y + rr * 0.15), width: (rr + 10) * 2, height: (rr + 10) * 1.3);
      _s
        ..strokeWidth = 3
        ..color = const Color(0x770A1030);
      c.drawOval(rect, _s);
      _s
        ..strokeWidth = 1.6
        ..color = const Color(0xCC5CE6DC);
      c.drawArc(rect, -math.pi / 2, math.pi * 2 * ch, false, _s);
    }
  }

  final Map<int, _Mono> _monos = {};

  _Mono _mono(double r, int v) => _monos[(r * 10).round() * 4 + v] ??= _Mono(r, v);

  Path _runestoneRunes(_Mono m) {
    final p = Path();
    void seg(double u0, double w0, double u1, double w1) {
      final a = m.face(u0, w0), b = m.face(u1, w1);
      p
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
    }

    if (m.v == 0) {
      seg(0.5, 0.12, 0.5, 0.88);
      seg(0.5, 0.3, 0.7, 0.18);
      seg(0.5, 0.52, 0.3, 0.4);
      seg(0.5, 0.7, 0.72, 0.6);
      seg(0.3, 0.8, 0.5, 0.88);
    } else {
      seg(0.5, 0.14, 0.7, 0.4);
      seg(0.7, 0.4, 0.5, 0.64);
      seg(0.5, 0.64, 0.3, 0.4);
      seg(0.3, 0.4, 0.5, 0.14);
      seg(0.5, 0.64, 0.5, 0.88);
      seg(0.34, 0.8, 0.66, 0.8);
    }
    // glyph ring on the top face
    p.addOval(Rect.fromCenter(center: Offset(m.topCx, m.topCy), width: m.r * 0.6, height: m.r * 0.36));
    p
      ..moveTo(m.topCx, m.topCy - m.r * 0.12)
      ..lineTo(m.topCx, m.topCy + m.r * 0.12);
    return p;
  }

  Sprite _bakeRunestone(double r, int v) {
    final m = _mono(r, v);
    final mm = r + 22;
    return Sprite.bake(Rect.fromLTRB(-mm, -mm - m.h, mm + 34, mm + 40), (c) {
      final rng = ArtRng(v * 13 + r.round());
      final base = m.basePath();
      final top = m.topPath();
      final sil = m.silhouette();
      // long shadow of a tall stone + rubble ring
      for (var k = 0; k <= 6; k++) {
        _bakeShadow(c, base, m.h * 0.75 * k / 6 + 2, m.h * 0.95 * k / 6 + 3, 4, 0.14);
      }
      for (var i = 0; i < 6; i++) {
        final a = rng.next() * 6.28;
        final sx = math.cos(a) * (r + 4), sy = math.sin(a) * (r + 2) * 0.75;
        final pts = <double>[];
        final sr = rng.range(2.5, 5);
        for (var j = 0; j < 5; j++) {
          final aa = j / 5 * math.pi * 2 + rng.signed() * 0.4;
          pts..add(sx + math.cos(aa) * sr * rng.range(0.75, 1.1))..add(sy + math.sin(aa) * sr * rng.range(0.75, 1.1));
        }
        final st = _chamfer(pts, 0.2);
        _bakeShadow(c, st, 2, 3, 2, 0.5);
        _facets(c, st, pts, sx - sr * 0.2, sy - sr * 0.2, sr, 0xFF3E423F, rng);
      }
      Bk.ao(c, base, blur: 3, a: 0.75);
      // back faces / body mass
      Bk.solid(c, sil, 0xFF1C1F21);
      // visible (south-facing) side faces
      for (final f in m.sides) {
        final quad = Bk.poly(f.pts);
        final lit = f.nx * kLightX + f.ny * kLightY;
        final col = lit > 0
            ? mixC(0xFF3A3E41, 0xFF62676A, (lit * 0.8).clamp(0.0, 1.0))
            : mixC(0xFF3A3E41, 0xFF16191C, (-lit * 0.75).clamp(0.0, 1.0));
        Bk.lin(c, quad, Offset(f.pts[0], f.pts[1]), Offset(f.pts[6], f.pts[7]), [darkC(col, 0.35), col, lightC(col, 0.05)]);
        Bk.grain(c, quad, rng, 50, 0.3, 1.0, 0xFF0A1030, 0.35);
        Bk.grain(c, quad, rng, 16, 0.3, 0.8, 0xFFD8DCD0, 0.1);
        Bk.edge(c, Bk.poly([f.pts[2], f.pts[3], f.pts[4], f.pts[5]], close: false), 0x33E0E4DC, 0.6);
      }
      // moss creeping up from the base
      c.save();
      c.clipPath(sil);
      for (var i = 0; i < 4; i++) {
        final u = rng.next();
        final bp = m.face(u, 0.05);
        _mossCap(c, sil, bp.dx, bp.dy, rng.range(3, 6), rng);
      }
      c.restore();
      // top face
      _facets(c, top, m.top, m.topCx - r * 0.1, m.topCy - r * 0.08, r * 0.8, 0xFF4A4E4E, rng, 0.45);
      Bk.grain(c, top, rng, 40, 0.3, 1.0, 0xFF0A1030, 0.35);
      _lichen(c, rng, 5, r * 0.45, m.topCx, m.topCy);
      Bk.inner(c, top, 2, 0xFF0A1030, 0.5);
      Bk.rim(c, top, 1.2, 1.5, 0x30E0E4DC, 1.0, 0.6);
      // carved grooves
      final runes = _runestoneRunes(m);
      Bk.line(c, runes, 0xEE0A1030, 2.4);
      Bk.line(c, runes.shift(const Offset(0.5, 0.6)), 0x22E0E4DC, 0.5);
      // chips and cracks on the faces
      c.save();
      c.clipPath(sil);
      _cracks(c, rng, 2, r * 0.7, 0, -m.h * 0.4);
      c.restore();
      Bk.edge(c, sil, 0x990A1030, 0.9);
    });
  }

  Sprite _bakeRunestoneGlow(double r, int v) {
    final m = _mono(r, v);
    final mm = r + 12;
    return Sprite.bake(Rect.fromLTRB(-mm, -mm - m.h, mm, mm), (c) {
      final rp = _runestoneRunes(m);
      final gp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xAA3FD8EE)
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6);
      c.drawPath(rp, gp);
      Bk.line(c, rp, 0xFF8AF0F0, 1.1);
      Bk.line(c, rp, 0xCCFFFFFF, 0.45);
    });
  }
}

/// Oblique monolith geometry (footprint + raised, tapered top face).
class _MonoFace {
  final List<double> pts; // b0, b1, t1, t0
  final double nx, ny;
  _MonoFace(this.pts, this.nx, this.ny);
}

class _Mono {
  final double r;
  final int v;
  late final double h;
  final List<double> base = [];
  final List<double> top = [];
  final List<_MonoFace> sides = [];
  late final double topCx, topCy;
  late final _MonoFace front;
  double glyphX = 0, glyphY = 0;

  _Mono(this.r, this.v) {
    final rng = ArtRng(v * 7 + 1);
    const n = 6;
    h = r * (v == 1 ? 0.95 : 0.8);
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 - math.pi / 2 + rng.signed() * 0.18;
      final rr = r * (0.9 + rng.next() * 0.14);
      base
        ..add(math.cos(a) * rr * 0.95)
        ..add(math.sin(a) * rr * 0.62);
    }
    var sx = 0.0, sy = 0.0;
    for (var i = 0; i < n; i++) {
      final tx = base[i * 2] * (v == 1 ? 0.7 : 0.78) + rng.signed() * 1.2;
      final ty = base[i * 2 + 1] * (v == 1 ? 0.7 : 0.78) - h;
      top
        ..add(tx)
        ..add(ty);
      sx += tx;
      sy += ty;
    }
    topCx = sx / n;
    topCy = sy / n;
    _MonoFace? best;
    var bestW = -1.0;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final dx = base[j * 2] - base[i * 2], dy = base[j * 2 + 1] - base[i * 2 + 1];
      final l = math.sqrt(dx * dx + dy * dy) + 0.001;
      final nx = dy / l, ny = -dx / l;
      if (ny <= 0.05) continue;
      final f = _MonoFace([
        base[i * 2], base[i * 2 + 1], base[j * 2], base[j * 2 + 1], //
        top[j * 2], top[j * 2 + 1], top[i * 2], top[i * 2 + 1],
      ], nx, ny);
      sides.add(f);
      if (-dx > bestW) {
        bestW = -dx;
        best = f;
      }
    }
    front = best ?? sides.first;
    final g = face(0.5, 0.5);
    glyphX = g.dx;
    glyphY = g.dy;
  }

  /// Point on the front face: u along the base edge, w from base (0) to top (1).
  Offset face(double u, double w) {
    final p = front.pts;
    final bx = p[0] + (p[2] - p[0]) * u, by = p[1] + (p[3] - p[1]) * u;
    final tx = p[6] + (p[4] - p[6]) * u, ty = p[7] + (p[5] - p[7]) * u;
    return Offset(bx + (tx - bx) * w, by + (ty - by) * w);
  }

  Path basePath() => Bk.poly(base);
  Path topPath() => Bk.poly(top);

  Path silhouette() {
    var p = Path.combine(PathOperation.union, basePath(), topPath());
    final n = base.length ~/ 2;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final q = Bk.poly([base[i * 2], base[i * 2 + 1], base[j * 2], base[j * 2 + 1], top[j * 2], top[j * 2 + 1], top[i * 2], top[i * 2 + 1]]);
      p = Path.combine(PathOperation.union, p, q);
    }
    return p;
  }
}

/// Puddles and sunk flagstones of the paths, grouped per 400-unit chunk.
class _PathChunk {
  final Path stoneEdge = Path();
  final Path stoneFill = Path();
  final Path stoneHi = Path();
  final Path stoneShadow = Path();
  final Path moss = Path();
  final Path mudRim = Path();
  final Path water = Path();
  final Path refl = Path();
  final Path glint = Path();
  Rect bounds = Rect.zero;
  bool _empty = true;
  bool isStone = false;

  /// Tight bounds of everything drawn (the atlas sprite box).
  Rect get exact {
    Rect? r;
    for (final p in [stoneEdge, stoneShadow, moss, mudRim, glint]) {
      final b = p.getBounds();
      if (b.isEmpty && b.width == 0 && b.height == 0) continue;
      r = r == null ? b : r.expandToInclude(b);
    }
    return r ?? bounds;
  }

  void _grow(Rect b) {
    bounds = _empty ? b : bounds.expandToInclude(b);
    _empty = false;
  }

  void stone(double x, double y, double r, ArtRng rng) {
    final pts = <Offset>[];
    const n = 6;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + rng.signed() * 0.25;
      final rr = r * (0.8 + rng.next() * 0.3);
      pts.add(Offset(x + math.cos(a) * rr, y + math.sin(a) * rr * 0.85));
    }
    isStone = true;
    stoneShadow.addPolygon([for (final p in pts) p.translate(1.6, 2)], true);
    stoneEdge.addPolygon([for (final p in pts) Offset(x + (p.dx - x) * 1.1, y + (p.dy - y) * 1.1)], true);
    stoneFill.addPolygon(pts, true);
    stoneHi.addPolygon([for (final p in pts) Offset(x - r * 0.12 + (p.dx - x) * 0.6, y - r * 0.15 + (p.dy - y) * 0.6)], true);
    if (rng.next() < 0.4) {
      moss.addOval(Rect.fromCircle(center: Offset(x + rng.signed() * r * 0.4, y + rng.signed() * r * 0.4), radius: r * 0.35));
    }
    _grow(Rect.fromCircle(center: Offset(x, y), radius: r * 1.4));
  }

  void puddle(double x, double y, double rx, double ry, double ang, ArtRng rng) {
    final ca = math.cos(ang), sa = math.sin(ang);
    final pts = <double>[];
    const n = 10;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final k = 1 + rng.signed() * 0.18;
      final u = math.cos(a) * rx * k, v = math.sin(a) * ry * k;
      pts
        ..add(x + ca * u - sa * v)
        ..add(y + sa * u + ca * v);
    }
    List<double> scaled(double s, double ox, double oy) =>
        [for (var i = 0; i < pts.length; i += 2) ...[x + (pts[i] - x) * s + ox, y + (pts[i + 1] - y) * s + oy]];
    mudRim.addPath(Bk.smooth(scaled(1.3, 0.5, 0.6)), Offset.zero);
    water.addPath(Bk.smooth(pts), Offset.zero);
    refl.addPath(Bk.smooth(scaled(0.62, -rx * 0.12, -ry * 0.22)), Offset.zero);
    glint
      ..moveTo(x - rx * 0.5, y - ry * 0.35)
      ..lineTo(x - rx * 0.1, y - ry * 0.48);
    _grow(Rect.fromCircle(center: Offset(x, y), radius: rx * 1.4));
  }
}

/// Minimal column-major 4x4 matrix helpers (Float64List) for shaders.
class Matrix4Lite {
  static Float64List scale(double s) {
    final m = Float64List(16);
    m[0] = s;
    m[5] = s;
    m[10] = 1;
    m[15] = 1;
    return m;
  }
}
