import 'dart:ui';

import 'package:flame/extensions.dart';
import 'package:flame/game.dart';

import 'match_controller.dart';
import 'world_renderer.dart';

/// Flame game: fixed loop + immediate-mode rendering of the match.
/// All the game logic lives in game_core (through [MatchController]).
class MagicGame extends FlameGame {
  final MatchController controller;
  late final WorldRenderer renderer;

  MagicGame(this.controller);

  @override
  Color backgroundColor() => const Color(0xFF0E1A17);

  @override
  Future<void> onLoad() async {
    renderer = WorldRenderer(controller);
  }

  @override
  void update(double dt) {
    super.update(dt);
    final d = dt > 0.1 ? 0.1 : dt;
    controller.update(d);
    renderer.update(d);
  }

  @override
  void render(Canvas canvas) {
    renderer.render(canvas, size.toSize());
    super.render(canvas);
  }
}
