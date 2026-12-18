import 'package:game_core/game_core.dart';

/// Dev: runs the 5v5 arena with no heroes (or N idle heroes) and prints the
/// minion counts and fallen structures over time.
void main(List<String> args) {
  final map = MobaMapGenerator.generate(3);
  final w = World(map: map, mode: GameMode.moba, seed: 3);
  final minutes = args.isEmpty ? 6.0 : double.parse(args[0]);
  var nextPrint = 0.0;
  while (w.time < minutes * 60 && !w.ended) {
    w.beginTick();
    w.update();
    if (w.time >= nextPrint) {
      nextPrint += 30;
      final m0 = w.monsters.where((m) => m.def.isMinion && m.team == 0).length;
      final m1 = w.monsters.where((m) => m.def.isMinion && m.team == 1).length;
      final down = [for (final t in map.towers) if (w.towerDown(t.id)) '${t.team}:${t.kind.name}${t.lane}'];
      // Furthest minion progress per lane for team 0 (waypoint).
      final camps = w.monsters.where((m) => m.team < 0).length;
      print('t=${w.time.toStringAsFixed(0)} minions $m0/$m1 jungle $camps down $down');
    }
  }
  print('ended ${w.ended} winner ${w.winnerTeam}');
}
