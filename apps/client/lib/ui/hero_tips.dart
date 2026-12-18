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
      'Tes flèches frappent 30 % plus fort au-delà de 250 unités : attaque à portée maximale.',
      'Reste à distance maximale : ta Flèche d\'entrave immobilise ceux qui s\'approchent.',
      'Garde la Roulade pour esquiver un plongeon, puis recule en tirant.',
    ], [4, 1], [3, 2], 'Il garde Brann et Glacius hors de portée et les use à distance.',
        'Umbra le rattrape dans l\'ombre ; Sylve soigne plus vite qu\'il ne harcèle.'),
    // Vesper: traps and ambush
    HeroTips([
      'Pose tes Pièges d\'ombre dans les buissons et les passages étroits avant le combat.',
      'Mirage envoie un double qui court : les ennemis le prennent pour toi pendant que tu te faufiles.',
      'La Nuée d\'ombre aveugle les ennemis dedans : frappe, puis disparais avant leur riposte.',
    ], [5, 0], [4, 1], 'Les tireurs et les mages fragiles tombent dans ses embuscades.',
        'Brann résiste à son burst ; les contrôles de Glacius la découvrent et l\'arrêtent.'),
    // Hakon: trapper, farmer, late scaler
    HeroTips([
      'Pose tes Pièges à mâchoires près des camps : les monstres les déclenchent et subissent le double.',
      'Chaque monstre et chaque élimination donne des Trophées : ton collier grandit à 5, 15 et 30.',
      'Garde la Dérobade pour fuir : elle laisse un piège derrière toi.',
    ], [4, 8], [3, 6], 'Les combattants lents comme Brann et Morga marchent droit dans ses pièges.',
        'Umbra et Vesper le surprennent avant qu\'il ait posé ses pièges.'),
    // Morga: hook brawler
    HeroTips([
      'Le Grappin attire la première cible devant toi : enchaîne aussitôt avec le Fléau.',
      'Sur un mur, le Grappin te hisse et ne coûte que la moitié de son délai : sers-t\'en pour engager.',
      'Lance l\'Arène de chaînes au contact : ta proie ne peut plus fuir pendant 4 s.',
    ], [5, 9], [1, 7], 'Les tireurs fragiles comme Kael et Rikko ne s\'échappent plus une fois harponnés.',
        'Glacius la ralentit avant le contact ; les pièges de Hakon la clouent sur place.'),
    // Rikko: ricochet shooter
    HeroTips([
      'Une attaque sur trois ricoche sur l\'ennemi le plus proche : attaque les groupes.',
      'La Grenade rebondissante s\'arrête sur un ennemi ou à la distance visée : bloque une sortie.',
      'Garde le Propulseur pour fuir : il saute par-dessus les murs et repousse les ennemis au départ.',
    ], [4, 10], [8, 3], 'Brann et Vhar foncent dans les couloirs où ses rebonds font mal.',
        'Morga le harponne hors de son abri ; Umbra le surprend au contact.'),
    // Vhar: blood berserker
    HeroTips([
      'Tes sorts coûtent des PV, pas de mana : plus tu es blessé, plus tu frappes fort et te soignes.',
      'Le Pacte accélère et renforce trois attaques : lance-le juste avant le contact.',
      'Garde le Refus de mourir pour le moment où tu tombes bas : 4 s sans pouvoir mourir.',
    ], [3, 11], [1, 5], 'Il encaisse le burst d\'Umbra et rattrape Nyx, trop fragile.',
        'Glacius et Kael le ralentissent et le tiennent à distance.'),
    // Nyx: swap and gravity
    HeroTips([
      'La Transposition échange ta place avec la cible : tire-la dans ton Puits de gravité.',
      'Le Puits de gravité attire et ralentit : enchaîne avec la Singularité pour tout aspirer.',
      'Tes attaques de base réduisent le délai du Puits et du Pli : harcèle entre deux sorts.',
    ], [4, 8], [3, 10], 'Elle tire Brann et Morga hors de leurs alliés et les colle dans sa Singularité.',
        'Umbra et Vhar plongent sur elle ; elle est fragile au contact.'),
    // Dombart: bell juggernaut
    HeroTips([
      'Chaque coup ou sort qui touche ajoute une Résonance : à 4 charges tu frappes plus fort et tes coups te soignent.',
      'Pas de bronze pour coller ta cible, puis Glas pour la ralentir : tu n\'as pas de saut, garde ta vitesse.',
      'Tocsin attire tout le monde vers toi puis étourdit : sonne-le au milieu de l\'équipe ennemie.',
    ], [3, 13], [5, 1], 'Les plongeurs comme Umbra et Zekka s\'usent sur sa Chape et ses soins.',
        'Kael le harcèle de loin et Glacius le ralentit avant qu\'il n\'arrive au contact.'),
    // Zekka: jungle skirmisher
    HeroTips([
      'Chaque monstre tué te soigne : enchaîne les camps, puis tombe sur un couloir avec le Bond de mante.',
      'Pas chassé accélère tes attaques ; un héros abattu recharge ton Bond et ton Pas chassé.',
      'La Curée frappe plus fort sous 40 % de PV : garde-la pour achever, pas pour ouvrir.',
    ], [5, 15], [12, 8], 'Elle saute sur Kael et Sumi, trop fragiles pour tenir un duel.',
        'Dombart encaisse tout son burst ; Morga l\'enferme dès qu\'elle plonge.'),
    // Lioba: enchanter
    HeroTips([
      'Tes attaques de base sur un héros soignent l\'allié le plus blessé près de toi : harcèle sans arrêt.',
      'Vise un allié avec le Cocon de lumière juste avant le coup qui fait mal, pas après.',
      'Le Souffle de lumière repousse : garde-le pour le plongeur qui saute sur ton équipe.',
    ], [0, 15], [3, 8], 'Ses boucliers effacent le burst de Pyra et de Sumi.',
        'Umbra l\'atteint derrière son équipe ; Morga la harponne hors de portée de ses alliés.'),
    // Sumi: burst mage-assassin
    HeroTips([
      'Tes sorts posent une Tache d\'encre, ton attaque de base la fait éclater : glisse une attaque après chaque sort.',
      'Pas d\'encre laisse une marque : relance-le dans les 3,5 s pour revenir d\'où tu viens.',
      'Pose le Sceau d\'abord : une cible immobilisée prend toutes les vagues de la Déferlante.',
    ], [5, 11], [13, 3], 'Elle efface Kael et Nyx avant qu\'ils ne répondent.',
        'Zekka et Umbra lui tombent dessus dès que Pas d\'encre est utilisé.'),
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
