import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app/settings.dart';
import 'adaptive_quality.dart';
import 'match_controller.dart';
import 'world_renderer.dart';

/// Match view with its own frame loop, capped at [Settings.fps] (30, 60 or
/// 120). The loop counts vsyncs: it measures the display refresh interval
/// and renders every Nth vsync (N = refresh / cap). The vsync before a game
/// frame is always listened to (a frame callback that repaints nothing costs
/// next to nothing: the engine presents without drawing), so a late timer
/// can never push a game frame to the following vsync; a timer only sleeps
/// through the vsyncs before that one (N >= 3).
class GameView extends StatefulWidget {
  final MatchController controller;
  const GameView({super.key, required this.controller});

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  late final WorldRenderer _renderer = WorldRenderer(widget.controller);
  final _Repaint _repaint = _Repaint();
  Timer? _wait;
  bool _alive = true;
  int _frames = 0;
  final Stopwatch _fpsWindow = Stopwatch()..start();

  /// Measured vsync interval (s) and how many samples fed it.
  double _vsync = 1 / 60;
  int _samples = 0;

  /// The latest gaps between consecutive vsync callbacks (s).
  final List<double> _gaps = List.filled(32, 0);

  /// Last vsync callback, and whether it directly followed the previous
  /// vsync (only then does the gap measure the refresh interval).
  Duration? _lastVsync;
  bool _consecutive = false;
  Duration? _lastRender;

  @override
  void initState() {
    super.initState();
    try {
      final hz = ui.PlatformDispatcher.instance.implicitView?.display.refreshRate ?? 0;
      if (hz >= 25 && hz <= 250) _vsync = 1 / hz;
    } catch (_) {
      // no display information: measured below
    }
    _next();
  }

  void _next() {
    _consecutive = true;
    SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
  }

  /// Vsyncs per game frame for the current cap.
  int get _divider {
    final fps = Settings.fps;
    if (fps >= 120 || _samples < 8) return 1;
    return math.max(1, (1 / fps / _vsync).round());
  }

  /// Feeds a gap between two consecutive callbacks to the refresh estimate.
  /// A dropped frame gives a gap of 2 or 3 intervals: the estimate is the
  /// mean of the gaps close to the shortest recent one, so slow frames
  /// never stretch it (a stretched interval would skip frames).
  void _sample(double gap) {
    if (gap < 0.0045 || gap > 0.06) return;
    _gaps[_samples % _gaps.length] = gap;
    _samples++;
    final n = math.min(_samples, _gaps.length);
    var lo = double.infinity;
    for (var i = 0; i < n; i++) {
      if (_gaps[i] < lo) lo = _gaps[i];
    }
    var sum = 0.0, k = 0;
    for (var i = 0; i < n; i++) {
      if (_gaps[i] < lo * 1.3) {
        sum += _gaps[i];
        k++;
      }
    }
    _vsync = sum / k;
  }

  final Stopwatch _sinceVsync = Stopwatch()..start();

  void _onFrame(Duration now) {
    if (!_alive) return;
    _sinceVsync
      ..reset()
      ..start();
    final prev = _lastVsync;
    _lastVsync = now;
    if (prev != null && _consecutive) _sample((now - prev).inMicroseconds / 1e6);
    final n = _divider;
    final lr = _lastRender;
    final since = lr == null ? 0.0 : (now - lr).inMicroseconds / 1e6;
    if (lr != null && since < (n - 0.5) * _vsync) {
      // not due yet: the next vsync
      _next();
      return;
    }
    _lastRender = now;
    // Real time since the last game frame (frame timestamps are vsync
    // times: even steps, and a dropped frame is caught up exactly).
    var dt = lr == null ? _vsync : since;
    if (dt > 0.1) dt = 0.1;
    _frames++;
    final w = _fpsWindow.elapsedMicroseconds;
    if (w >= 500000) {
      widget.controller.measuredFps = (_frames * 1e6 / w).round();
      // the cap really reachable on this display
      AdaptiveQuality.sample(widget.controller.measuredFps, math.min(Settings.fps, (1 / _vsync).round()));
      _frames = 0;
      _fpsWindow
        ..reset()
        ..start();
    }
    widget.controller.update(dt);
    _renderer.update(dt);
    _repaint.pulse();
    _scheduleNext(n);
  }

  void _scheduleNext(int n) {
    if (n <= 2) {
      _next();
      return;
    }
    // Sleep through the first skipped vsyncs, wake up before vsync N-1 and
    // listen to every vsync from there (a timer late by up to a whole
    // interval still leaves vsync N on time).
    _consecutive = false;
    final wait = Duration(
        microseconds: math.max(0, ((n - 1.5) * _vsync * 1e6 - 1000 - _sinceVsync.elapsedMicroseconds).round()));
    _wait = Timer(wait, () {
      if (!_alive) return;
      _consecutive = false;
      SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
    });
  }

  @override
  void dispose() {
    _alive = false;
    _wait?.cancel();
    _renderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _GamePainter(_renderer, _repaint)),
    );
  }
}

class _Repaint extends ChangeNotifier {
  void pulse() => notifyListeners();
}

class _GamePainter extends CustomPainter {
  final WorldRenderer renderer;
  _GamePainter(this.renderer, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0E1A17));
    renderer.render(canvas, size);
  }

  @override
  bool shouldRepaint(covariant _GamePainter oldDelegate) => oldDelegate.renderer != renderer;
}
