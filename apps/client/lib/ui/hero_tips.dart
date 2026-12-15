import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/data.dart';

import '../game/art/hero_art.dart';

/// How to play each hero and its matchups (by hero index).
class HeroTips {
  final List<String> howTo;
  final List<int> strong, weak;
  final String strongWhy, weakWhy;
  const HeroTips(this.howTo, this.strong, this.weak, this.strongWhy, this.weakWhy);

  static const List<HeroTips> all = [
    // Pyra: fire burst mage
    HeroTips([
      'Empile la Brûlure : à la troisième charge, l\'Embrasement explose. Touche souvent la même cible.',
      'Garde la Traînée ardente pour fuir ou achever, pas pour engager : tu es fragile.',
      'Lance Nova sur un ennemi ralenti, coincé contre un mur ou occupé à canaliser.',
    ], [2, 4], [3, 5], 'Son burst passe avant les soins de Sylve et punit Brann, lent et massif.',
        'Umbra plonge sur elle sans prévenir ; Kael la harcèle hors de sa portée.'),
    // Glacius: ice control
    HeroTips([
      'Le Gel ralentit, la Lance de givre étourdit : enchaîne-les pour ne jamais lâcher ta cible.',
      'Le Mur de glace coupe une fuite ou bloque un passage : place-le derrière l\'ennemi.',
      'Joue en retrait de ton équipe : ton rôle est d\'immobiliser, pas d\'encaisser.',
    ], [3, 6], [5, 0], 'Le gel coupe net les plongeons d\'Umbra et les embuscades de Vesper.',
        'Kael le touche de très loin ; Pyra gagne les échanges de dégâts bruts.'),
    // Sylve: nature sustain and jungle
    HeroTips([
      'Les Racines immobilisent toute une ligne : vise les ennemis alignés dans un couloir.',
      'La Floraison soigne et fait pousser un buisson : soigne-toi puis disparais dedans.',
      'Chasse la jungle entre deux combats : ta Sève te garde en vie et l\'XP te fait monter vite.',
    ], [5, 6], [0, 1], 'Ses soins effacent le harcèlement de Kael ; ses racines attrapent Vesper.',
        'Le burst de Pyra passe avant ses soins ; le gel de Glacius la cloue sur place.'),
    // Umbra: shadow assassin
    HeroTips([
      'Attends qu\'un mage ait lancé ses sorts, puis plonge avec le Pas de l\'ombre.',
      'Le Voile te rend invisible : approche-toi pour frapper dans le dos.',
      'Chaque élimination réinitialise Pas de l\'ombre : enchaîne les cibles affaiblies, puis repars par l\'ombre.',
    ], [0, 5], [4, 1], 'Pyra et Kael sont fragiles et lents à réagir au corps à corps.',
        'Brann encaisse son burst sans broncher ; le gel de Glacius coupe son combo.'),
    // Brann: rune hammer frontline
    HeroTips([
      'Ouvre le combat avec la Charge runique : l\'étourdissement offre une ouverture à ton équipe.',
      'Charge tes runes en frappant : à trois, le coup de marteau suivant est surpuissant.',
      'Le Rempart détruit les projectiles : place-toi devant tes alliés quand le tireur adverse arme.',
    ], [3, 6], [5, 1], 'Il encaisse les embuscades d\'Umbra et de Vesper et les rattrape.',
        'Kael le harcèle sans jamais se laisser toucher ; Glacius le ralentit avant le contact.'),
    // Kael: long-range archer poke
    HeroTips([
      'Maintiens l\'attaque pour charger : un tir plein va plus loin et frappe bien plus fort.',
      'Reste à distance maximale : ta Flèche d\'entrave immobilise ceux qui s\'approchent.',
      'Garde la Roulade pour esquiver un plongeon ; la flèche suivante sera chargée à fond.',
    ], [4, 1], [3, 2], 'Il garde Brann et Glacius hors de portée et les use à distance.',
        'Umbra le rattrape dans l\'ombre ; Sylve soigne plus vite qu\'il ne harcèle.'),
    // Vesper: traps and ambush
    HeroTips([
      'Pose tes Pièges d\'ombre dans les buissons et les passages étroits avant le combat.',
      'Mirage envoie un double qui court : les ennemis le prennent pour toi pendant que tu te faufiles.',
      'La Nuée d\'ombre aveugle les ennemis dedans : frappe, puis disparais avant leur riposte.',
    ], [5, 0], [4, 1], 'Les tireurs et les mages fragiles tombent dans ses embuscades.',
        'Brann résiste à son burst ; les contrôles de Glacius la découvrent et l\'arrêtent.'),
  ];
}

/// Looping preview of a hero sprite: walks, then attacks and casts.
class HeroPreview extends StatelessWidget {
  final int hero;
  final ValueNotifier<double> time;
  final double size;
  const HeroPreview({super.key, required this.hero, required this.time, this.size = 120});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _PreviewPainter(hero, time)),
      );
}

class _PreviewPainter extends CustomPainter {
  final int hero;
  final ValueNotifier<double> time;
  final HeroVisual _v = HeroVisual();
  _PreviewPainter(this.hero, this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    // 6 s loop: walk 2.4 s, basic attack, spell 1, spell 2, ultimate.
    final k = t % 6.0;
    final walking = k < 2.4;
    final slot = k < 2.4 ? -1 : (k < 3.2 ? 0 : (k < 4.1 ? 1 : (k < 5.0 ? 2 : 3)));
    final since = slot < 0 ? 99.0 : k - const [2.4, 3.2, 4.1, 5.0][slot];
    _v
      ..heroIndex = hero.clamp(0, Heroes.all.length - 1)
      ..aim = walking ? math.sin(t * 0.8) * 0.6 : 0.25
      ..walkPhase = t * 9
      ..moveAmount = walking ? 1 : 0
      ..castTime = since
      ..castSlot = slot
      ..time = t
      ..ring = 1;
    final s = size.shortestSide / 78;
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.62);
    canvas.scale(s);
    HeroArt.paint(canvas, 0, 0, _v);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PreviewPainter old) => old.hero != hero;
}
