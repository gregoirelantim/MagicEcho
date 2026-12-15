import 'dart:math' as math;

import '../data/config.dart';
import '../data/props.dart';
import '../data/styles.dart';
import '../util/geom.dart';
import '../util/rng.dart';
import 'game_map.dart';

/// Builds the "Ruines de l'Écho" map from a seed: a central plaza with an echo
/// stone, four ruined houses, wall fragments, forests, rocks and bushes.
class MapGenerator {
  final Rng rng;
  final double size;
  final List<Obstacle> _obs = [];
  final List<Bush> _bushes = [];
  final List<ChestSpot> _chests = [];
  final List<List<double>> _paths = [];
  final List<double> _spawns = [];
  int spawnCount = 10;
  final List<double> _loot = [];
  final List<double> _clear = []; // x, y, r: zones kept free of clutter
  final List<CampSpot> _camps = [];
  final List<CampSpot> _lairs = [];
  final List<PropSpot> _props = [];
  int _patch = 0;

  MapGenerator._(int seed, this.size) : rng = Rng(seed);

  static GameMap generate(int seed, {double size = GameConfig.mapSize, int spawns = 10}) {
    final g = MapGenerator._(seed, size)..spawnCount = math.max(2, spawns);
    g._build();
    return GameMap(
      width: size,
      height: size,
      seed: seed,
      obstacles: g._obs,
      bushes: g._bushes,
      chests: g._chests,
      paths: g._paths,
      camps: g._camps,
      lairs: g._lairs,
      props: g._props,
      spawns: g._spawns,
      lootSpots: g._loot,
    );
  }

  double get c => size / 2;

  void _build() {
    // Counts scale with the area (tuned for a 3200 map originally).
    final k = (size / 3200) * (size / 3200);
    int n(int base) => (base * k).round();

    // ---- spawns: ring around the centre (one per team, at least 10)
    final spawnOffset = rng.angle();
    for (var i = 0; i < spawnCount; i++) {
      final a = spawnOffset + i * tau / spawnCount;
      final r = size * 0.40;
      final x = c + math.cos(a) * r, y = c + math.sin(a) * r;
      _spawns..add(x)..add(y);
      _clear..add(x)..add(y)..add(150);
    }

    // ---- central plaza with the great echo stone
    _addCircle(ObstacleStyle.runestone, c, c, 34, force: true);
    const plazaR = 250.0;
    for (var i = 0; i < 8; i++) {
      if (i == 1 || i == 5) continue; // openings
      final a = i * tau / 8 + tau / 16;
      _addCircle(ObstacleStyle.pillar, c + math.cos(a) * plazaR,
          c + math.sin(a) * plazaR, 26,
          force: true);
    }
    _chest(c + 110, c + 20);
    _chest(c - 110, c - 20);
    for (var i = 0; i < 4; i++) {
      final a = i * tau / 4 + tau / 8;
      _loot..add(c + math.cos(a) * 160)..add(c + math.sin(a) * 160);
    }
    _clear..add(c)..add(c)..add(plazaR + 40);

    // ---- epic lairs: two ruined arenas on opposite sides of the centre
    final lairAngle = rng.angle();
    for (var i = 0; i < 2; i++) {
      final a = lairAngle + i * math.pi;
      final d = size * 0.19;
      final lx = c + math.cos(a) * d, ly = c + math.sin(a) * d;
      _lairs.add(CampSpot(i, i, lx, ly));
      const lr = 330.0;
      for (var p = 0; p < 10; p++) {
        if (p == 0 || p == 5) continue; // two entrances
        final pa = a + p * tau / 10;
        _addCircle(ObstacleStyle.pillar, lx + math.cos(pa) * lr, ly + math.sin(pa) * lr, 24, force: true);
      }
      _clear..add(lx)..add(ly)..add(lr + 30);
      _path(c, c, lx, ly);
    }

    // ---- ruined houses: an inner ring on the axes, an outer ring between
    final houseAngle = rng.angle();
    final houses = <List<double>>[];
    for (var i = 0; i < 4; i++) {
      final a = houseAngle + i * tau / 4;
      final d = size * 0.27 + rng.range(-40, 40);
      final hx = c + math.cos(a) * d, hy = c + math.sin(a) * d;
      if (_nearLair(hx, hy, 520)) continue;
      houses.add([hx, hy]);
      _house(hx, hy);
    }
    for (var i = 0; i < 4; i++) {
      final a = houseAngle + tau / 8 + i * tau / 4;
      final d = size * 0.44 + rng.range(-40, 40);
      final hx = c + math.cos(a) * d, hy = c + math.sin(a) * d;
      if (_nearLair(hx, hy, 520) || _nearSpawn(hx, hy, 420)) continue;
      _house(hx, hy);
    }

    // ---- secondary echo stones
    for (var i = 0; i < 6; i++) {
      final a = houseAngle + tau / 12 + i * tau / 6;
      final d = size * 0.33;
      _tryCircle(ObstacleStyle.runestone, c + math.cos(a) * d,
          c + math.sin(a) * d, 30, 90, attempts: 12, jitter: 140);
    }

    // ---- paths: plaza → houses, and a loop between houses
    for (final h in houses) {
      _path(c, c, h[0], h[1]);
    }
    for (var i = 0; i < houses.length; i++) {
      final a = houses[i], b = houses[(i + 1) % houses.length];
      _path(a[0], a[1], b[0], b[1]);
    }

    // ---- jungle camps: clearings spread on three rings
    var campId = 0;
    // Home camp behind every spawn (two wolves) and a border camp between two
    // neighbouring spawns: the early game is farming your own territory.
    final sc = _spawns.length ~/ 2;
    for (var i = 0; i < sc; i++) {
      final sx = _spawns[i * 2], sy = _spawns[i * 2 + 1];
      final a = math.atan2(sy - c, sx - c);
      for (var t = 0; t < 14; t++) {
        final d = size * 0.47 + rng.range(-40, 40);
        final aa = a + rng.range(-0.05, 0.05) * t;
        final x = c + math.cos(aa) * d, y = c + math.sin(aa) * d;
        if (_blocked(x, y, 120, 20) || x < 140 || y < 140 || x > size - 140 || y > size - 140) continue;
        _camps.add(CampSpot(campId++, 0, x, y, home: true));
        _clear..add(x)..add(y)..add(140);
        break;
      }
      final nx = _spawns[((i + 1) % sc) * 2], ny = _spawns[((i + 1) % sc) * 2 + 1];
      final ma = math.atan2((sy + ny) / 2 - c, (sx + nx) / 2 - c);
      for (var t = 0; t < 14; t++) {
        final d = size * 0.385 + rng.range(-60, 60);
        final aa = ma + rng.range(-0.04, 0.04) * t;
        final x = c + math.cos(aa) * d, y = c + math.sin(aa) * d;
        if (_blocked(x, y, 130, 20) || _inClear(x, y, 130)) continue;
        _camps.add(CampSpot(campId++, rng.nextInt(3), x, y));
        _clear..add(x)..add(y)..add(150);
        break;
      }
    }
    for (final ring in const [(0.20, 6), (0.30, 10)]) {
      final off = rng.angle();
      for (var i = 0; i < ring.$2; i++) {
        final a = off + i * tau / ring.$2;
        for (var t = 0; t < 14; t++) {
          final d = size * ring.$1 + rng.range(-120, 120);
          final aa = a + rng.range(-0.18, 0.18);
          final x = c + math.cos(aa) * d, y = c + math.sin(aa) * d;
          if (_blocked(x, y, 130, 20) || _inClear(x, y, 130)) continue;
          if (_nearLair(x, y, 560) || _nearSpawn(x, y, 380) || _nearCamp(x, y, 460)) continue;
          _camps.add(CampSpot(campId++, rng.nextInt(3), x, y));
          _clear..add(x)..add(y)..add(150);
          break;
        }
      }
    }

    // ---- wall fragments
    for (var i = 0; i < n(10); i++) {
      final a = rng.angle();
      final d = rng.range(size * 0.14, size * 0.47);
      final fx = c + math.cos(a) * d, fy = c + math.sin(a) * d;
      if (_inClear(fx, fy, 160)) continue;
      _fragment(fx, fy);
    }

    // ---- forests (the "jungle")
    for (var i = 0; i < n(11); i++) {
      final fx = rng.range(250, size - 250), fy = rng.range(250, size - 250);
      if (dist(fx, fy, c, c) < 450) continue;
      final cnt = 6 + rng.nextInt(7);
      for (var q = 0; q < cnt; q++) {
        final a = rng.angle();
        final d = rng.range(0, 300);
        _tryCircle(ObstacleStyle.tree, fx + math.cos(a) * d,
            fy + math.sin(a) * d, rng.range(22, 30), 95);
      }
      // forest chest + bush
      if (rng.chance(0.55)) _tryChest(fx, fy, 200);
      _bushPatch(fx + rng.range(-150, 150), fy + rng.range(-150, 150));
    }

    // ---- scattered single trees
    for (var i = 0; i < n(40); i++) {
      _tryCircle(ObstacleStyle.tree, rng.range(80, size - 80),
          rng.range(80, size - 80), rng.range(22, 28), 110);
    }

    // ---- rocks
    for (var i = 0; i < n(50); i++) {
      _tryCircle(ObstacleStyle.rock, rng.range(80, size - 80),
          rng.range(80, size - 80), rng.range(26, 50), 85);
    }

    // ---- bush patches (some around the camps: ambushes)
    for (var i = 0; i < n(16); i++) {
      _bushPatch(rng.range(150, size - 150), rng.range(150, size - 150));
    }
    for (final cp in _camps) {
      if (rng.chance(0.5)) {
        final a = rng.angle();
        _bushPatch(cp.x + math.cos(a) * 230, cp.y + math.sin(a) * 230);
      }
    }

    // ---- loot spots in the open
    var placed = 0;
    final target = n(70);
    for (var i = 0; i < target * 6 && placed < target; i++) {
      final x = rng.range(100, size - 100), y = rng.range(100, size - 100);
      if (_blocked(x, y, 40, 10)) continue;
      if (_nearLoot(x, y, 170)) continue;
      if (_nearCamp(x, y, 160)) continue;
      _loot..add(x)..add(y);
      placed++;
    }
    // a few extra wild chests
    for (var i = 0; i < n(5); i++) {
      _tryChest(rng.range(200, size - 200), rng.range(200, size - 200), 300);
    }

    _placeProps(n);
  }

  // ---------------------------------------------------------------- props

  bool _propFree(double x, double y, double r, {bool ignoreLairs = false}) {
    if (_blocked(x, y, r, 18)) return false;
    if (_nearSpawn(x, y, 300) || (!ignoreLairs && _nearLair(x, y, 420)) || _nearCamp(x, y, 150)) return false;
    if (ignoreLairs && _nearLair(x, y, 250)) return false;
    if (_nearLoot(x, y, 70)) return false;
    for (final p in _props) {
      if (dist(x, y, p.x, p.y) < 240) return false;
    }
    return true;
  }

  void _addProp(PropType t, double x, double y, [double angle = 0]) =>
      _props.add(PropSpot(_props.length, t.index, x, y, angle));

  void _placeProps(int Function(int) n) {
    final rocks = [
      for (final o in _obs)
        if (o.style != ObstacleStyle.runestone) o
    ];
    // Blast bulbs hug walls, rocks and trees: escape routes over them.
    var placed = 0;
    for (var i = 0; i < n(12) * 12 && placed < n(12) && rocks.isNotEmpty; i++) {
      final o = rocks[rng.nextInt(rocks.length)];
      final a = rng.angle();
      final d = (o.isRect ? math.max(o.hw, o.hh) : o.r) + rng.range(55, 85);
      final x = o.x + math.cos(a) * d, y = o.y + math.sin(a) * d;
      if (!_propFree(x, y, Props.radius[0])) continue;
      _addProp(PropType.blastBulb, x, y);
      placed++;
    }
    // Sap fruit shrubs next to jungle camps (sustain while farming).
    placed = 0;
    for (final cp in _camps) {
      if (placed >= n(7) || !rng.chance(0.6)) continue;
      for (var t = 0; t < 8; t++) {
        final a = rng.angle();
        final x = cp.x + math.cos(a) * rng.range(210, 280), y = cp.y + math.sin(a) * rng.range(210, 280);
        if (!_propFree(x, y, Props.radius[1])) continue;
        _addProp(PropType.sapFruit, x, y);
        placed++;
        break;
      }
    }
    // Seer blooms at the edge of bush patches.
    placed = 0;
    for (var i = 0; i < n(7) * 10 && placed < n(7) && _bushes.isNotEmpty; i++) {
      final b = _bushes[rng.nextInt(_bushes.length)];
      final a = rng.angle();
      final x = b.x + math.cos(a) * (b.r + 45), y = b.y + math.sin(a) * (b.r + 45);
      if (!_propFree(x, y, Props.radius[2])) continue;
      _addProp(PropType.seerBloom, x, y);
      placed++;
    }
    // Objectives: two crystals and a blast bulb around each epic lair, so
    // boss fights have tools to steal, zone or escape.
    for (final l in _lairs) {
      var k = 0;
      for (var t = 0; t < 40 && k < 3; t++) {
        final a = rng.angle();
        final d = rng.range(280, 380);
        final x = l.x + math.cos(a) * d, y = l.y + math.sin(a) * d;
        final type = k < 2 ? PropType.unstableCrystal : PropType.blastBulb;
        if (!_propFree(x, y, Props.radius[type.index], ignoreLairs: true)) continue;
        _addProp(type, x, y);
        k++;
      }
    }
    // Unstable crystals in the open, along the paths between areas.
    placed = 0;
    for (var i = 0; i < n(8) * 12 && placed < n(8); i++) {
      final a = rng.angle();
      final d = rng.range(size * 0.12, size * 0.46);
      final x = c + math.cos(a) * d, y = c + math.sin(a) * d;
      if (!_propFree(x, y, Props.radius[3])) continue;
      _addProp(PropType.unstableCrystal, x, y);
      placed++;
    }
    // Wind runes: prefer directions that cross an obstacle (shortcuts).
    placed = 0;
    for (var i = 0; i < n(7) * 12 && placed < n(7); i++) {
      final a = rng.angle();
      final d = rng.range(size * 0.15, size * 0.44);
      final x = c + math.cos(a) * d, y = c + math.sin(a) * d;
      if (!_propFree(x, y, Props.radius[4])) continue;
      var best = double.nan;
      var bestScore = -1;
      for (var k = 0; k < 8; k++) {
        final da = k * tau / 8 + rng.range(-0.2, 0.2);
        final lx = x + math.cos(da) * Props.runeLaunch, ly = y + math.sin(da) * Props.runeLaunch;
        if (_blocked(lx, ly, 30, 10)) continue;
        var crosses = 0;
        for (var t = 1; t < 8; t++) {
          final px = x + math.cos(da) * Props.runeLaunch * t / 8, py = y + math.sin(da) * Props.runeLaunch * t / 8;
          if (_blocked(px, py, 10, 0)) crosses++;
        }
        // Toward the centre is a mild bonus (late game).
        final inward = dist(lx, ly, c, c) < dist(x, y, c, c) ? 1 : 0;
        final score = crosses * 2 + inward;
        if (score > bestScore) {
          bestScore = score;
          best = da;
        }
      }
      if (best.isNaN) continue;
      _addProp(PropType.windRune, x, y, best);
      placed++;
    }
  }

  bool _nearLair(double x, double y, double d) =>
      _lairs.any((l) => dist(x, y, l.x, l.y) < d);
  bool _nearCamp(double x, double y, double d) =>
      _camps.any((l) => dist(x, y, l.x, l.y) < d);
  bool _nearSpawn(double x, double y, double d) {
    for (var i = 0; i < _spawns.length; i += 2) {
      if (dist(x, y, _spawns[i], _spawns[i + 1]) < d) return true;
    }
    return false;
  }

  // ------------------------------------------------------------------ parts

  void _house(double hx, double hy) {
    final w = rng.range(340, 420), h = rng.range(280, 340);
    const t = 30.0;
    const door = 110.0;
    final x0 = hx - w / 2, x1 = hx + w / 2, y0 = hy - h / 2, y1 = hy + h / 2;
    // choose two door sides
    final doors = <int>{rng.nextInt(4)};
    doors.add((doors.first + 2) % 4);
    if (rng.chance(0.5)) doors.add(rng.nextInt(4));
    // top / bottom walls (horizontal)
    for (final side in [0, 2]) {
      final y = side == 0 ? y0 : y1;
      if (doors.contains(side)) {
        final seg = (w - door) / 2;
        _rect(ObstacleStyle.wall, x0 + seg / 2, y, seg / 2, t / 2);
        _rect(ObstacleStyle.wall, x1 - seg / 2, y, seg / 2, t / 2);
      } else {
        _rect(ObstacleStyle.wall, hx, y, w / 2, t / 2);
      }
    }
    // left / right walls (vertical), between the horizontal ones
    for (final side in [1, 3]) {
      final x = side == 1 ? x1 : x0;
      final inner = h - t;
      if (doors.contains(side)) {
        final seg = (inner - door) / 2;
        _rect(ObstacleStyle.wall, x, y0 + t / 2 + seg / 2, t / 2, seg / 2);
        _rect(ObstacleStyle.wall, x, y1 - t / 2 - seg / 2, t / 2, seg / 2);
      } else {
        _rect(ObstacleStyle.wall, x, hy, t / 2, inner / 2);
      }
    }
    // interior: chest, crates, loot
    _chest(hx + rng.range(-40, 40), hy + rng.range(-30, 30));
    _rect(ObstacleStyle.crate, x0 + 60, y0 + 55, 24, 24);
    if (rng.chance(0.6)) _rect(ObstacleStyle.crate, x1 - 60, y1 - 55, 22, 22);
    _loot..add(hx - w / 4)..add(hy + h / 5);
    _loot..add(hx + w / 4)..add(hy - h / 5);
    _clear..add(hx)..add(hy)..add(math.max(w, h) / 2 + 70);
  }

  void _fragment(double x, double y) {
    if (_blocked(x, y, 180, 20)) return;
    final horizontal = rng.chance(0.5);
    final len = rng.range(140, 260);
    const t = 30.0;
    if (horizontal) {
      _rect(ObstacleStyle.wall, x, y, len / 2, t / 2);
      if (rng.chance(0.6)) {
        final side = rng.chance(0.5) ? -1 : 1;
        final l2 = rng.range(90, 150);
        _rect(ObstacleStyle.wall, x + side * (len / 2 - t / 2),
            y + l2 / 2 + t / 2, t / 2, l2 / 2);
      }
    } else {
      _rect(ObstacleStyle.wall, x, y, t / 2, len / 2);
      if (rng.chance(0.6)) {
        final side = rng.chance(0.5) ? -1 : 1;
        final l2 = rng.range(90, 150);
        _rect(ObstacleStyle.wall, x + l2 / 2 + t / 2,
            y + side * (len / 2 - t / 2), l2 / 2, t / 2);
      }
    }
    if (rng.chance(0.5)) {
      _rect(ObstacleStyle.crate, x + rng.range(-60, 60), y + rng.range(50, 80),
          22, 22);
    }
    _loot..add(x + rng.range(-40, 40))..add(y + (horizontal ? 70 : 0));
    _clear..add(x)..add(y)..add(len / 2 + 40);
  }

  void _bushPatch(double x, double y) {
    final patch = _patch++;
    final n = 2 + rng.nextInt(3);
    var px = x, py = y;
    var added = 0;
    for (var i = 0; i < n; i++) {
      final r = rng.range(48, 72);
      if (!_blockedForBush(px, py, r)) {
        _bushes.add(Bush(_bushes.length, px, py, r, patch, rng.nextInt(256)));
        added++;
      }
      final a = rng.angle();
      px += math.cos(a) * r * 1.1;
      py += math.sin(a) * r * 1.1;
    }
    if (added == 0) _patch--;
  }

  void _path(double ax, double ay, double bx, double by) {
    final pts = <double>[ax, ay];
    const steps = 6;
    final nx = -(by - ay), ny = bx - ax;
    final nl = math.sqrt(nx * nx + ny * ny);
    final bend = rng.range(-0.18, 0.18);
    for (var i = 1; i < steps; i++) {
      final t = i / steps;
      final s = math.sin(t * math.pi) * bend * nl;
      pts
        ..add(lerpD(ax, bx, t) + nx / nl * s + rng.range(-25, 25))
        ..add(lerpD(ay, by, t) + ny / nl * s + rng.range(-25, 25));
    }
    pts..add(bx)..add(by);
    _paths.add(pts);
  }

  // ---------------------------------------------------------------- helpers

  void _addCircle(ObstacleStyle style, double x, double y, double r,
      {bool force = false}) {
    _obs.add(Obstacle(
        id: _obs.length,
        style: style,
        x: x,
        y: y,
        r: r,
        variant: rng.nextInt(256)));
  }

  void _rect(ObstacleStyle style, double x, double y, double hw, double hh) {
    _obs.add(Obstacle(
        id: _obs.length,
        style: style,
        x: x,
        y: y,
        hw: hw,
        hh: hh,
        variant: rng.nextInt(256)));
  }

  bool _tryCircle(ObstacleStyle style, double x, double y, double r, double gap,
      {int attempts = 1, double jitter = 0}) {
    for (var i = 0; i < attempts; i++) {
      final px = x + (i == 0 ? 0 : rng.range(-jitter, jitter));
      final py = y + (i == 0 ? 0 : rng.range(-jitter, jitter));
      if (_blocked(px, py, r, gap)) continue;
      if (_inClear(px, py, r)) continue;
      _addCircle(style, px, py, r);
      return true;
    }
    return false;
  }

  void _chest(double x, double y) {
    _chests.add(ChestSpot(_chests.length, x, y));
  }

  void _tryChest(double x, double y, double jitter) {
    for (var i = 0; i < 10; i++) {
      final px = x + rng.range(-jitter, jitter);
      final py = y + rng.range(-jitter, jitter);
      if (_blocked(px, py, 40, 30)) continue;
      if (_nearChest(px, py, 400)) continue;
      _chest(px, py);
      return;
    }
  }

  bool _blocked(double x, double y, double r, double gap) {
    if (x < r + 60 || y < r + 60 || x > size - r - 60 || y > size - r - 60) {
      return true;
    }
    for (final o in _obs) {
      if (o.isRect) {
        final cx = clampD(x, o.x - o.hw, o.x + o.hw);
        final cy = clampD(y, o.y - o.hh, o.y + o.hh);
        if (dist(x, y, cx, cy) < r + gap) return true;
      } else if (dist(x, y, o.x, o.y) < r + o.r + gap) {
        return true;
      }
    }
    for (final ch in _chests) {
      if (dist(x, y, ch.x, ch.y) < r + 50) return true;
    }
    return false;
  }

  bool _blockedForBush(double x, double y, double r) {
    if (x < r || y < r || x > size - r || y > size - r) return true;
    for (final o in _obs) {
      if (o.distTo(x, y) < r * 0.4) return true;
    }
    for (var i = 0; i < _spawns.length; i += 2) {
      if (dist(x, y, _spawns[i], _spawns[i + 1]) < 120 + r) return true;
    }
    return false;
  }

  bool _inClear(double x, double y, double r) {
    for (var i = 0; i < _clear.length; i += 3) {
      if (dist(x, y, _clear[i], _clear[i + 1]) < _clear[i + 2] + r) return true;
    }
    return false;
  }

  bool _nearLoot(double x, double y, double d) {
    for (var i = 0; i < _loot.length; i += 2) {
      if (dist(x, y, _loot[i], _loot[i + 1]) < d) return true;
    }
    return false;
  }

  bool _nearChest(double x, double y, double d) {
    for (final ch in _chests) {
      if (dist(x, y, ch.x, ch.y) < d) return true;
    }
    return false;
  }
}
