import 'dart:math' as math;

const double tau = math.pi * 2;

double sqr(double v) => v * v;

double dist2(double ax, double ay, double bx, double by) =>
    sqr(ax - bx) + sqr(ay - by);

double dist(double ax, double ay, double bx, double by) =>
    math.sqrt(dist2(ax, ay, bx, by));

double clampD(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

double lerpD(double a, double b, double t) => a + (b - a) * t;

/// Normalises an angle to [-pi, pi].
double wrapAngle(double a) {
  while (a > math.pi) {
    a -= tau;
  }
  while (a < -math.pi) {
    a += tau;
  }
  return a;
}

/// Interpolates angles along the shortest path.
double lerpAngle(double a, double b, double t) => a + wrapAngle(b - a) * t;

/// Squared distance from point (px,py) to segment (ax,ay)-(bx,by).
double segPointDist2(
    double ax, double ay, double bx, double by, double px, double py) {
  final dx = bx - ax;
  final dy = by - ay;
  final len2 = dx * dx + dy * dy;
  var t = len2 <= 1e-9 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / len2;
  t = clampD(t, 0, 1);
  return dist2(ax + dx * t, ay + dy * t, px, py);
}

/// Returns true when point (px,py) lies inside the cone starting at (ox,oy),
/// pointing at angle [dir], with full aperture [aperture] and length [range].
bool inCone(double ox, double oy, double dir, double aperture, double range,
    double px, double py, double targetRadius) {
  final dx = px - ox;
  final dy = py - oy;
  final d = math.sqrt(dx * dx + dy * dy);
  if (d > range + targetRadius) return false;
  if (d < targetRadius) return true;
  final a = math.atan2(dy, dx);
  final diff = wrapAngle(a - dir).abs();
  // allow the target's radius to widen the cone a bit
  final extra = math.atan2(targetRadius, d);
  return diff <= aperture / 2 + extra;
}

double sqrtD(double v) => math.sqrt(v);
