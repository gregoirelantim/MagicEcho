import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  test('offline host + client session play a full match through the codec', () {
    final host = LocalHost(seed: 3, mode: GameMode.solo, name: 'Moi', hero: 0);
    final start = MatchStartMsg.decode(host.matchStart);
    expect(start.map.obstacles.length, host.room.map.obstacles.length);
    final session = ClientSession(start, interpDelay: 1);
    var bytes = 0, n = 0, maxBytes = 0;
    MatchEndMsg? end;
    for (var t = 0; t < 30 * 60 * 14 && end == null; t++) {
      final inp = session.makeInput(PlayerInput(moveX: t % 200 < 100 ? 1 : -1, moveY: 0.3,
          cast: t % 20 == 0 ? 0 : -1, aimX: 100, aimY: 0));
      host.sendInput(InputCodec.encode(inp));
      for (final m in host.step()) {
        if (Msg.typeOf(m) == Msg.snapshot) {
          bytes += m.length;
          n++;
          if (m.length > maxBytes) maxBytes = m.length;
          session.onSnapshotBytes(m);
        } else if (Msg.typeOf(m) == Msg.matchEnd) {
          end = MatchEndMsg.decode(m);
        }
      }
      session.advance(1 / 30);
      session.sample();
      // prediction must match the server exactly when there is no latency
      final me = host.room.world.byId(host.humanId)!;
      if (me.alive && session.alive) {
        expect((session.predicted.x - me.x).abs() < 0.05, isTrue,
            reason: 'tick $t pred ${session.predicted.x} server ${me.x}');
      }
    }
    print('snapshots: avg ${bytes ~/ n} B, max $maxBytes B, end: placement=${end?.placement} kills=${end?.kills}');
    expect(end, isNotNull);
  });
}
