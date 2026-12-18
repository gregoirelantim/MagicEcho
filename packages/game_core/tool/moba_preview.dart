import 'dart:io';

import 'package:game_core/game_core.dart';

/// Dev: dumps the MOBA map as a JSON-ish text for a preview image.
/// Usage: dart run tool/moba_preview.dart <out.txt>
void main(List<String> args) {
  final m = MobaMapGenerator.generate(1);
  final b = StringBuffer()..writeln('S ${m.width}');
  for (final o in m.obstacles) {
    b.writeln('O ${o.style.index} ${o.x} ${o.y} ${o.r}');
  }
  for (final o in m.bushes) {
    b.writeln('B ${o.x} ${o.y} ${o.r}');
  }
  for (final l in m.lanes) {
    b.writeln('L ${l.join(' ')}');
  }
  for (final t in m.towers) {
    b.writeln('T ${t.team} ${t.kind.index} ${t.x} ${t.y}');
  }
  for (final c in m.camps) {
    b.writeln('C ${c.type} ${c.x} ${c.y}');
  }
  for (final c in m.lairs) {
    b.writeln('P ${c.type} ${c.x} ${c.y}');
  }
  for (final c in m.bases) {
    b.writeln('F ${c.id} ${c.x} ${c.y}');
  }
  File(args.isEmpty ? 'moba_map.txt' : args[0]).writeAsStringSync(b.toString());
  stdout.writeln('obstacles ${m.obstacles.length} bushes ${m.bushes.length} towers ${m.towers.length} camps ${m.camps.length}');
}
