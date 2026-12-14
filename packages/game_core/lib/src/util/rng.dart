import 'dart:math' as math;

/// Deterministic 32-bit PRNG (mulberry32).
///
/// Written with 16-bit split multiplications so that the sequence is
/// identical on the Dart VM (server) and when compiled to JavaScript (web).
class Rng {
  int _state;

  Rng(int seed) : _state = seed & 0xFFFFFFFF;

  int get state => _state;
  set state(int v) => _state = v & 0xFFFFFFFF;

  static int imul(int a, int b) {
    final ah = (a >>> 16) & 0xFFFF;
    final al = a & 0xFFFF;
    final bh = (b >>> 16) & 0xFFFF;
    final bl = b & 0xFFFF;
    return (al * bl + (((ah * bl + al * bh) & 0xFFFF) * 65536)) & 0xFFFFFFFF;
  }

  int nextU32() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = imul(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  /// Uniform double in [0, 1).
  double nextDouble() => nextU32() / 4294967296.0;

  double range(double min, double max) => min + (max - min) * nextDouble();

  /// Uniform int in [0, n).
  int nextInt(int n) => n <= 0 ? 0 : (nextDouble() * n).floor();

  bool chance(double p) => nextDouble() < p;

  double angle() => nextDouble() * math.pi * 2;

  T pick<T>(List<T> list) => list[nextInt(list.length)];

  /// Roughly gaussian value in [-1, 1].
  double spread() => (nextDouble() + nextDouble() + nextDouble()) / 1.5 - 1.0;

  /// Picks an index according to integer weights.
  int weighted(List<int> weights) {
    var total = 0;
    for (final w in weights) {
      total += w;
    }
    var r = nextInt(total);
    for (var i = 0; i < weights.length; i++) {
      r -= weights[i];
      if (r < 0) return i;
    }
    return weights.length - 1;
  }
}
