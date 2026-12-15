import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app/settings.dart';
import 'match_controller.dart';
import 'world_renderer.dart';

/// Match view with its own frame loop, capped at [Settings.fps] (30, 60 or
/// 120). Between two game frames nothing is scheduled, so the phone really
/// draws less (unlike skipping work inside a per-vsync loop).
class GameView extends StatefulWidget {
  final MatchController controller;
  const GameView({super.key, required this.controller});

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  late final WorldRenderer _renderer = WorldRenderer(widget.controller);
  final _Repaint _repaint = _Repaint();
  Duration? _last;
  Timer? _wait;
  final Stopwatch _sinceFrame = Stopwatch()..start();
  bool _alive = true;
  int _frames = 0;
  final Stopwatch _fpsWindow = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
  }

  void _onFrame(Duration now) {
    if (!_alive) return;
    final last = _last;
    _last = now;
    _sinceFrame
      ..reset()
      ..start();
    var dt = last == null ? 1 / 60 : (now - last).inMicroseconds / 1e6;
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
    if (dt > 0) {
      widget.controller.update(dt);
      _renderer.update(dt);
      _repaint.pulse();
    }
    _scheduleNext();
  }

  void _scheduleNext() {
    final fps = Settings.fps;
    if (fps >= 120) {
      // Every vsync (120 Hz screens, 60 elsewhere).
      SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
      return;
    }
    // Wake up a little before the target so the next vsync is caught.
    final target = Duration(microseconds: (1e6 / fps).round() - 3500);
    final wait = target - _sinceFrame.elapsed;
    if (wait <= Duration.zero) {
      SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
    } else {
      _wait = Timer(wait, () {
        if (_alive) SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
      });
    }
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
