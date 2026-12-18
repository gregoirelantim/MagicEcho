import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

/// 5v5 surrender vote: closed before 12:00, needs 4 of 5, fails on "no".
void main() {
  World world() {
    final w = World(map: MobaMapGenerator.generate(3), mode: GameMode.moba, seed: 3);
    for (var team = 0; team < 2; team++) {
      for (var pos = 0; pos < 5; pos++) {
        w.addPlayer('P${team}_$pos', team, Heroes.all[pos], isBot: false).position = pos;
      }
    }
    return w;
  }

  void step(World w, [Map<int, int> votes = const {}]) {
    w.beginTick();
    for (final p in w.players) {
      w.applyInput(p, PlayerInput(ping: votes[p.id] ?? 0));
    }
    w.update();
  }

  test('surrender vote', () {
    final w = world();
    step(w);
    step(w, {0: 5});
    expect(w.players[0].voteTimer, 0, reason: 'no vote before 12:00');
    while (w.time < MobaConfig.surrenderFrom) {
      step(w);
    }
    step(w, {0: 5});
    expect(w.players[1].voteTimer, greaterThan(29));
    expect(w.players[1].voteYes, 1);
    step(w, {1: 5, 2: 6, 3: 6});
    expect(w.ended, isFalse);
    expect(w.players[0].voteTimer, 0, reason: 'two "no" out of five: rejected');
    expect(w.players[0].voteCd, greaterThan(170));
    for (var i = 0; i < 30 * 181; i++) {
      step(w);
    }
    step(w, {5: 5});
    step(w, {6: 5, 7: 5, 8: 5});
    expect(w.ended, isTrue);
    expect(w.winnerTeam, 0);
  });
}
