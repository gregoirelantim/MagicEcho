import 'dart:math' as math;
import 'dart:typed_data';

import '../map/game_map.dart';

/// Coarse walkability grid with A* path finding, used by bots.
class NavGrid {
  static const double cell = 50;
  static final Expando<NavGrid> _cache = Expando();

  final GameMap map;
  final int cols;
  final int rows;
  final Uint8List blocked;

  // A* buffers (reused).
  late final Float64List _g = Float64List(cols * rows);
  late final Int32List _came = Int32List(cols * rows);
  late final Int32List _seen = Int32List(cols * rows);
  late final Uint8List _closed = Uint8List(cols * rows);
  int _run = 0;

  NavGrid._(this.map)
      : cols = (map.width / cell).ceil(),
        rows = (map.height / cell).ceil(),
        blocked = Uint8List((map.width / cell).ceil() * (map.height / cell).ceil()) {
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = (c + 0.5) * cell, y = (r + 0.5) * cell;
        blocked[r * cols + c] = map.circleBlocked(x, y, 24) ? 1 : 0;
      }
    }
  }

  static NavGrid of(GameMap map) => _cache[map] ??= NavGrid._(map);

  int _idx(double x, double y) {
    final c = (x / cell).floor().clamp(0, cols - 1);
    final r = (y / cell).floor().clamp(0, rows - 1);
    return r * cols + c;
  }

  int _nearestFree(int idx) {
    if (blocked[idx] == 0) return idx;
    final c0 = idx % cols, r0 = idx ~/ cols;
    for (var rad = 1; rad < 8; rad++) {
      for (var dr = -rad; dr <= rad; dr++) {
        for (var dc = -rad; dc <= rad; dc++) {
          final r = r0 + dr, c = c0 + dc;
          if (r < 0 || c < 0 || r >= rows || c >= cols) continue;
          if (blocked[r * cols + c] == 0) return r * cols + c;
        }
      }
    }
    return idx;
  }

  /// True if a circle of radius [r] can travel in a straight line.
  bool lineClear(double x1, double y1, double x2, double y2, double r) {
    final dx = x2 - x1, dy = y2 - y1;
    final len = math.sqrt(dx * dx + dy * dy);
    final n = (len / 18).ceil();
    for (var i = 1; i <= n; i++) {
      final t = i / n;
      if (map.circleBlocked(x1 + dx * t, y1 + dy * t, r)) return false;
    }
    return true;
  }

  /// Path as flattened x,y waypoints (excluding the start), or null.
  List<double>? findPath(double sx, double sy, double gx, double gy,
      {int maxIter = 4000}) {
    final start = _nearestFree(_idx(sx, sy));
    final goal = _nearestFree(_idx(gx, gy));
    if (start == goal) return [gx, gy];
    _run++;
    final heap = _Heap();
    _g[start] = 0;
    _seen[start] = _run;
    _came[start] = -1;
    _closed.fillRange(0, _closed.length, 0);
    final gc = goal % cols, gr = goal ~/ cols;
    double h(int i) {
      final dc = (i % cols - gc).abs(), dr = (i ~/ cols - gr).abs();
      return (dc + dr + (math.sqrt2 - 2) * math.min(dc, dr)).toDouble();
    }

    heap.push(start, h(start));
    var iter = 0;
    var found = false;
    while (heap.isNotEmpty && iter++ < maxIter) {
      final cur = heap.pop();
      if (cur == goal) {
        found = true;
        break;
      }
      if (_closed[cur] == 1) continue;
      _closed[cur] = 1;
      final cc = cur % cols, cr = cur ~/ cols;
      for (var dr = -1; dr <= 1; dr++) {
        for (var dc = -1; dc <= 1; dc++) {
          if (dr == 0 && dc == 0) continue;
          final nr = cr + dr, nc = cc + dc;
          if (nr < 0 || nc < 0 || nr >= rows || nc >= cols) continue;
          final ni = nr * cols + nc;
          if (blocked[ni] == 1 || _closed[ni] == 1) continue;
          if (dr != 0 && dc != 0) {
            // no corner cutting
            if (blocked[cr * cols + nc] == 1 || blocked[nr * cols + cc] == 1) {
              continue;
            }
          }
          final cost = _g[cur] + ((dr != 0 && dc != 0) ? math.sqrt2 : 1.0);
          if (_seen[ni] != _run || cost < _g[ni]) {
            _seen[ni] = _run;
            _g[ni] = cost;
            _came[ni] = cur;
            heap.push(ni, cost + h(ni));
          }
        }
      }
    }
    if (!found) return null;
    final cells = <int>[];
    for (var i = goal; i != -1 && i != start; i = _came[i]) {
      cells.add(i);
    }
    final out = <double>[];
    for (var k = cells.length - 1; k >= 0; k--) {
      final i = cells[k];
      out
        ..add((i % cols + 0.5) * cell)
        ..add((i ~/ cols + 0.5) * cell);
    }
    if (out.length >= 2) {
      out[out.length - 2] = gx;
      out[out.length - 1] = gy;
    }
    return out;
  }
}

class _Heap {
  final List<int> _items = [];
  final List<double> _prio = [];

  bool get isNotEmpty => _items.isNotEmpty;

  void push(int item, double p) {
    _items.add(item);
    _prio.add(p);
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_prio[parent] <= _prio[i]) break;
      _swap(i, parent);
      i = parent;
    }
  }

  int pop() {
    final top = _items[0];
    final last = _items.length - 1;
    _swap(0, last);
    _items.removeLast();
    _prio.removeLast();
    var i = 0;
    while (true) {
      final l = i * 2 + 1, r = l + 1;
      var m = i;
      if (l < _items.length && _prio[l] < _prio[m]) m = l;
      if (r < _items.length && _prio[r] < _prio[m]) m = r;
      if (m == i) break;
      _swap(i, m);
      i = m;
    }
    return top;
  }

  void _swap(int a, int b) {
    final t = _items[a];
    _items[a] = _items[b];
    _items[b] = t;
    final p = _prio[a];
    _prio[a] = _prio[b];
    _prio[b] = p;
  }
}
