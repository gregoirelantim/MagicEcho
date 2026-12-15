import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app/settings.dart';
import 'match_controller.dart';
import 'world_renderer.dart';

/// Match view with its own frame loop, capped at [Settings.fps] (30, 60 or
/// 120). The loop counts vsyncs: it measures the display refresh interval
/// and renders every Nth vsync (N = refresh / cap), with a time step that
/// is a whole number of vsyncs (even pacing). Between two game frames
/// nothing is scheduled (a timer wakes up just before the Nth vsync), so the
/// phone really draws less.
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

  /// Last vsync callback, and whether it directly followed the previous
  /// vsync (only then does the gap measure the refresh interval).
  Duration? _lastVsync;
  bool _consecutive = false;
  Duration? _lastRender;

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    _consecutive = true;
    SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
  }

  /// Vsyncs per game frame for the current cap.
  int get _divider {
    final fps = Settings.fps;
    if (fps >= 120 || _samples < 20) return 1;
    return math.max(1, (1 / fps / _vsync).round());
  }

  final Stopwatch _sinceVsync = Stopwatch()..start();

  void _onFrame(Duration now) {
    if (!_alive) return;
    _sinceVsync
      ..reset()
      ..start();
    final prev = _lastVsync;
    _lastVsync = now;
    if (prev != null && _consecutive) {
      final gap = (now - prev).inMicroseconds / 1e6;
      if (gap > 0.0045 && gap < 0.04) {
        // fast at first, then a slow average (follows refresh changes)
        final k = _samples < 20 ? 1 / (_samples + 1) : 0.04;
        _vsync += (gap - _vsync) * k;
        _samples++;
      }
    }
    final n = _divider;
    final lr = _lastRender;
    final elapsed = lr == null ? n : ((now - lr).inMicroseconds / 1e6 / _vsync).round();
    if (elapsed < n) {
      // woke up a vsync early: wait for the next one
      _next();
      return;
    }
    _lastRender = now;
    var dt = lr == null ? _vsync : elapsed * _vsync;
    if (dt > 0.1) dt = 0.1;
    _frames++;
    final w = _fpsWindow.elapsedMicroseconds;
    if (w >= 500000) {
      widget.controller.measuredFps = (_frames * 1e6 / w).round();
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
    if (n <= 1) {
      _next();
      return;
    }
    // Sleep through the skipped vsyncs and ask for a frame half-way between
    // vsync N-1 and vsync N (most slack against timer jitter both ways).
    _consecutive = false;
    final wait = Duration(
        microseconds: math.max(0, ((n - 0.5) * _vsync * 1e6 - 1000 - _sinceVsync.elapsedMicroseconds).round()));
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
