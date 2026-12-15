import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:game_core/game_core.dart';

import '../net/connection.dart';
import 'match_controller.dart';

/// Control to highlight on screen for a tutorial step.
enum TutHighlight { none, joystick, attack, spell1, spell2, echo, potions, interact, upgrade, probe, shop }

class TutStep {
  final String title;
  final String text;
  final TutHighlight highlight;

  /// Info step: the player taps "Continuer".
  final bool manual;
  const TutStep(this.title, this.text, {this.highlight = TutHighlight.none, this.manual = false});
}

/// Drives the interactive tutorial on the in-process offline world: places
/// training dummies, spawns loot, points at targets and checks each step.
class TutorialDirector {
  final MatchController c;
  late final GameRoom room;
  late final World w;
  late final Player me;
  late final Player dummyA; // first target
  late final Player dummyB; // final fight

  /// The shop HUD shows from the shop step on.
  bool shopUnlocked = false;

  /// Current step index (steps.length = finished).
  final ValueNotifier<int> step = ValueNotifier(-1);
  double? targetX, targetY;
  double _stepTime = 0;
  bool _armed = false;
  int _chest = -1;
  int _stone = -1;
  int _goldLoot = -1;
  double _hpStart = 0;
  bool _hadEcho = false;
  double _bushTime = 0;

  /// Chapter 1 (basics) or 2 (advanced).
  final int chapter;

  /// Steps of this chapter.
  List<TutStep> get list => chapter == 2 ? advancedSteps : steps;

  static final steps = [
    TutStep('Bienvenue dans Magic Echo',
        'Ce tutoriel t\'apprend les bases en quelques minutes : se déplacer, combattre, farmer la jungle, '
        'acheter tes objets et survivre.',
        manual: true),
    TutStep('Se déplacer',
        'Pose le pouce sur la moitié gauche de l\'écran et glisse pour te déplacer. Rejoins le cercle lumineux.',
        highlight: TutHighlight.joystick),
    TutStep('Attaquer',
        'Un mannequin ennemi ! Touche le bouton d\'attaque : tes tirs visent tout seuls l\'ennemi le plus proche '
        '(réglable). Fais-le glisser pour viser toi-même.',
        highlight: TutHighlight.attack),
    TutStep('Lancer un sort',
        'Fais glisser le bouton du sort pour viser, relâche pour lancer. Tes trois sorts coûtent du mana (barre bleue) et ont un délai en secondes. '
        'Maintiens un sort sans bouger pour lire sa description.',
        highlight: TutHighlight.spell1),
    TutStep('Achever',
        'Élimine le mannequin. Éliminer un héros rapporte de l\'or et de l\'XP, et beaucoup plus dès '
        '${GameConfig.clock(GameConfig.midGameStart)}, au milieu de la partie.',
        highlight: TutHighlight.attack),
    TutStep('L\'Écho',
        'Cette flamme spectrale est l\'Écho du vaincu. Ramasse-la pour lui voler son ultime.'),
    TutStep('Lancer l\'Écho',
        'Tu as volé son ultime ! Lance-le avec le bouton violet. Il ne sert qu\'une fois.',
        highlight: TutHighlight.echo),
    TutStep('La jungle : la base du jeu',
        'Les camps de créatures rapportent beaucoup d\'or et d\'XP. En début de partie, farmer rapporte plus '
        'que se battre : un héros en retard de deux niveaux perd presque toujours. Vide le camp signalé.',
        highlight: TutHighlight.attack),
    TutStep('L\'or et la boutique',
        'Ton or s\'affiche sous l\'objet proposé, à gauche. Ton build recommandé te propose le prochain objet : '
        'touche-le pour l\'acheter (hors combat uniquement). Le sac ouvre la boutique complète, et tu peux '
        'modifier ton build dans le menu BUILD avant la partie.',
        highlight: TutHighlight.shop),
    TutStep('Potions',
        'Tu es blessé. Ramasse la potion rouge puis touche-la en bas de l\'écran pour la boire. La bleue rend du mana.',
        highlight: TutHighlight.potions),
    TutStep('Les coffres',
        'Approche-toi du coffre et touche OUVRIR. Un coffre contient de l\'or et une potion.',
        highlight: TutHighlight.interact),
    TutStep('L\'or au sol',
        'Ramasse l\'or tombé du coffre. Des petits tas d\'or traînent aussi sur la carte : ils aident, '
        'mais la jungle rapporte bien plus.'),
    TutStep('Les buissons',
        'Cache-toi dans ce buisson : les ennemis ne te voient plus, sauf de très près.'),
    TutStep('Pierre d\'écho',
        'Approche-toi de la pierre d\'écho et active-la (bouton ÉCHO, 1,5 s). Elle révèle les ennemis proches à ton équipe.',
        highlight: TutHighlight.interact),
    TutStep('Combat',
        'Un ennemi est révélé ! La pastille près de sa barre de vie montre son niveau : rouge s\'il est plus fort '
        'que toi, verte s\'il est plus faible. Élimine-le. Après une élimination, tu es visible par tous pendant '
        '${_secs(GameConfig.killRevealTime)}.',
        highlight: TutHighlight.attack),
    TutStep('Prêt pour l\'arène',
        'En vraie partie : farme d\'abord la jungle pour l\'or et les niveaux, achète ton build, puis choisis tes '
        'combats. Reste dans le cercle, la zone se referme. Le chapitre 2 (Tutoriel avancé, dans le Grimoire) '
        't\'attend. Bonne chance !',
        manual: true),
  ];

  /// "2,5 s", "10 s".
  static String _secs(double s) => '${s == s.roundToDouble() ? s.round() : s.toString().replaceAll('.', ',')} s';

  /// Chapter 2: levels, jungle, map props, probe, target lock, lives.
  static final advancedSteps = [
    TutStep('Chapitre 2 : avancé',
        'Niveaux et améliorations, camps et épiques, objets de la carte, sonde d\'écho, verrouillage de cible, esquive, '
        'ralliement et vies. Environ trois minutes.',
        manual: true),
    TutStep('Niveaux et points',
        'Tu gagnes de l\'XP en combattant, en chassant et avec le temps. Chaque niveau donne un point : touche le + doré '
        'd\'un sort pour le monter (rangs 2 et 3). L\'ultime se débloque au niveau ${Levels.ultRankLevel(1)}. '
        'Dépense un point. En partie, « Améliorer automatiquement » peut s\'en charger.',
        highlight: TutHighlight.upgrade),
    TutStep('Les camps',
        'Plus un camp est proche du centre, plus ses créatures sont coriaces et plus il rapporte d\'or et d\'XP. '
        'Un camp vidé revient après une minute environ. Rejoins le camp signalé et élimine une créature.',
        highlight: TutHighlight.attack),
    TutStep('Les épiques',
        'Le Colosse apparaît à ${GameConfig.clock(GameConfig.epicFirstSpawn[0])} et le Wyrm à '
        '${GameConfig.clock(GameConfig.epicFirstSpawn[1])} (annoncés à l\'écran et sur la mini-carte). '
        'Les vaincre donne beaucoup d\'or et un bonus puissant à toute ton équipe : tout le monde les convoite.',
        manual: true),
    TutStep('Objets de la carte',
        'Frappe ce bulbe explosif (attaque ou sort) : il projette tout ce qui l\'entoure, même par-dessus les murs. '
        'Les runes du vent, au sol, te propulsent quand tu marches dessus.'),
    TutStep('La sonde d\'écho',
        'Le bouton radar lance une onde qui parcourt 2200 unités et révèle les ennemis sur son passage. '
        'Touche-le, ou fais-le glisser pour viser.',
        highlight: TutHighlight.probe),
    TutStep('Verrouiller une cible',
        'Maintiens le bouton d\'attaque sans bouger : les portraits des ennemis proches apparaissent autour. '
        'Glisse sur l\'un d\'eux et relâche pour le verrouiller (anneau rouge). Touche sa pastille pour le libérer.',
        highlight: TutHighlight.attack),
    TutStep('Esquiver un sort annoncé',
        'Quand un ennemi clignote, une ligne rouge au sol montre où part son sort. Sors de la ligne avant le tir. '
        'Esquive deux fois.',
        highlight: TutHighlight.joystick),
    TutStep('Rallier un allié',
        'En Duos et en Escouades, un allié éliminé laisse un écho bleu marqué RALLIER. Reste '
        '${_secs(GameConfig.rallyTime)} sur l\'écho pour le ramener (une fois par partie) : un coup reçu remet '
        'le compteur à zéro. Un ennemi qui porte déjà un écho le détruit en ${_secs(GameConfig.rallyDenyTime)}.',
        manual: true),
    TutStep('Deux vies',
        'Pendant la première phase de zone, tomber n\'est pas la fin : tu réapparais après '
        '${_secs(GameConfig.respawnDelay)} avec ${(GameConfig.respawnHp * 100).round()} % de PV (niveau, objets et or '
        'conservés). Ensuite, ta vie restante devient Dernier souffle, un petit bonus permanent.',
        manual: true),
    TutStep('Attaques chargées',
        'Certaines attaques de base se chargent : Kael maintient le bouton d\'attaque pour un tir plus long et plus '
        'puissant, puis relâche pour tirer. Tu connais maintenant tous les secrets de l\'arène !',
        manual: true),
  ];

  TutorialDirector(this.c, {this.chapter = 1}) {
    final conn = c.connection as LocalConnection;
    room = conn.host.room;
    w = room.world;
    me = w.byId(c.myId)!;
    dummyA = w.players[1];
    dummyB = w.players[2];
    w
      ..zoneEnabled = false
      ..jungleEnabled = false
      ..endless = true
      ..protectedId = me.id;
    // Basics: every ability is already learned (chapter 2 teaches ranks).
    if (chapter == 1) me.ranks.fillRange(0, 4, 1);
    shopUnlocked = chapter == 2;
    for (final m in room.members) {
      if (m.isBot) m.idle = true;
    }
    _park(dummyA, 0.12);
    _park(dummyB, 0.88);
  }

  bool get finished => step.value >= list.length;
  TutStep? get current => step.value >= 0 && step.value < list.length ? list[step.value] : null;

  void _park(Player p, double f) {
    final (x, y) = w.map.pushOut(w.map.width * f, w.map.height * (1 - f), p.radius);
    p
      ..x = x
      ..y = y;
  }

  /// Puts [p] about [dist] in front of the player, turning until there is a
  /// clear line of fire (so ranged heroes can hit it).
  void _placeNear(Player p, double dist, {double angleOffset = 0}) {
    double? bx, by;
    for (var k = 0; k < 16; k++) {
      final turn = (k.isEven ? 1 : -1) * ((k + 1) ~/ 2) * 0.4;
      final a = me.aim + angleOffset + turn;
      final (x, y) = w.map.pushOut(me.x + math.cos(a) * dist, me.y + math.sin(a) * dist, p.radius);
      bx ??= x;
      by ??= y;
      if (_clearLine(me.x, me.y, x, y)) {
        bx = x;
        by = y;
        break;
      }
    }
    p
      ..x = bx!
      ..y = by!;
  }

  bool _clearLine(double x1, double y1, double x2, double y2) {
    final d = dist(x1, y1, x2, y2);
    final n = math.max(1, (d / 20).ceil());
    for (var i = 1; i < n; i++) {
      final t = i / n;
      if (w.collider.blocked(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t, 8)) return false;
    }
    return true;
  }

  void _drop(ItemDef item, double dx, double dy) {
    final (x, y) = w.map.pushOut(me.x + dx, me.y + dy, 14);
    w.loot.add(LootDrop(w.nextId(), LootDrop.item, Items.indexOf(item), x, y));
  }

  /// The player taps "Continuer" on info steps.
  void next() {
    if (current?.manual ?? false) _go(step.value + 1);
  }

  void skip() => _go(list.length);

  /// Jumps to step [i] (screenshots / debugging).
  void jumpTo(int i) => _go(i.clamp(0, list.length));

  void _go(int i) {
    step.value = i;
    _stepTime = 0;
    _armed = false;
    targetX = targetY = null;
  }

  void update(double dt) {
    if (!w.started) return;
    if (step.value < 0) _go(0);
    if (finished) return;
    _stepTime += dt;
    final i = step.value;
    if (!_armed) {
      _armed = true;
      _enter(i);
    }
    // Past the camp lesson, creatures leave the player alone.
    if (i > (chapter == 2 ? 2 : 7)) _calmMonsters();
    if (_check(i)) _go(i + 1);
  }

  void _calmMonsters() {
    for (final m in w.monsters) {
      if (m.target != me.id) continue;
      m
        ..target = -1
        ..windup = 0
        ..specialWindup = 0
        ..returning = true;
    }
  }

  void _enter(int i) {
    if (chapter == 2) {
      _enter2(i);
      return;
    }
    if (i >= 8) shopUnlocked = true;
    switch (i) {
      case 1:
        final a = math.atan2(w.map.centerY - me.y, w.map.centerX - me.x);
        final (x, y) = w.map.pushOut(me.x + math.cos(a) * 380, me.y + math.sin(a) * 380, 40);
        targetX = x;
        targetY = y;
      case 2:
        _placeNear(dummyA, 300);
        dummyA.hp = 600;
      case 7:
        _startJungle();
        _camp = _nearestCamp(homeOnly: true);
        _campMax = 0;
        if (_camp >= 0) {
          targetX = w.map.camps[_camp].x;
          targetY = w.map.camps[_camp].y;
        }
      case 8:
        // Enough for the first component of the build.
        me.gold = math.max(me.gold, 180);
      case 9:
        // Low enough that one potion (300 HP) visibly heals.
        me.hp = math.max(me.maxHp * 0.3, me.maxHp * 0.7 - 280);
        _hpStart = me.hp;
        _drop(Items.healPotion, math.cos(me.aim) * 90, math.sin(me.aim) * 90);
        _drop(Items.manaPotion, math.cos(me.aim + 0.6) * 110, math.sin(me.aim + 0.6) * 110);
      case 10:
        _chest = _nearestChest();
        if (_chest >= 0) {
          targetX = w.map.chests[_chest].x;
          targetY = w.map.chests[_chest].y;
        }
      case 11:
        _goldLoot = -1;
      case 12:
        Bush? best;
        var bd = double.infinity;
        for (final b in w.map.bushes) {
          final d = dist2(me.x, me.y, b.x, b.y);
          if (d < bd) {
            bd = d;
            best = b;
          }
        }
        if (best != null) {
          targetX = best.x;
          targetY = best.y;
        }
        _bushTime = 0;
      case 13:
        _stone = _nearestStone();
        if (_stone >= 0) {
          final o = w.map.obstacle(_stone);
          targetX = o.x;
          targetY = o.y;
          w.runestoneCooldown[_stone] = 0;
          // Hide the last enemy near the stone so that the scan finds it.
          final a = math.atan2(me.y - o.y, me.x - o.x) + math.pi * 0.75;
          final (x, y) = w.map.pushOut(o.x + math.cos(a) * 520, o.y + math.sin(a) * 520, dummyB.radius);
          dummyB
            ..x = x
            ..y = y
            ..hp = 650;
        }
      case 14:
        break;
    }
  }

  /// Camps (no epics) from now on.
  void _startJungle() {
    if (w.jungleEnabled) return;
    w.jungleEnabled = true;
    for (var k = 0; k < w.epicTimers.length; k++) {
      w.epicTimers[k] = 99999;
    }
  }

  /// Nearest camp, a home camp (two wolves) first when [homeOnly].
  int _nearestCamp({bool homeOnly = false}) {
    var best = -1;
    var bd = double.infinity;
    for (var pass = homeOnly ? 0 : 1; pass < 2 && best < 0; pass++) {
      for (var k = 0; k < w.map.camps.length; k++) {
        final cp = w.map.camps[k];
        if (pass == 0 && !cp.home) continue;
        final d = dist2(me.x, me.y, cp.x, cp.y);
        if (d < bd) {
          bd = d;
          best = k;
        }
      }
    }
    return best;
  }

  /// Monsters left in camp [k].
  int _campCount(int k) {
    var n = 0;
    for (final m in w.monsters) {
      if (m.camp == k) n++;
    }
    return n;
  }

  bool _check(int i) {
    if (chapter == 2) return _check2(i);
    switch (i) {
      case 0:
        return false;
      case 1:
        return dist(me.x, me.y, targetX!, targetY!) < 80;
      case 2:
        return dummyA.hp < 480 || !dummyA.alive;
      case 3:
        return (me.castSlot == 1 || me.castSlot == 2) && me.castAnim < 1;
      case 4:
        return !dummyA.alive;
      case 5:
        _targetLoot((l) => l.kind == LootDrop.echo);
        if (me.echoSpell >= 0) _hadEcho = true;
        return me.echoSpell >= 0 || (_stepTime > 2 && targetX == null);
      case 6:
        return (_hadEcho && me.echoSpell < 0) || !_hadEcho;
      case 7:
        if (_camp < 0) return true;
        final n = _campCount(_camp);
        if (n > _campMax) _campMax = n;
        return _campMax > 0 && n == 0;
      case 8:
        return me.itemCount >= 1;
      case 9:
        if (me.consumables.contains(Items.indexOf(Items.healPotion))) {
          targetX = targetY = null;
        } else {
          _targetLoot((l) => l.kind == LootDrop.item && l.index == Items.indexOf(Items.healPotion));
        }
        return me.hp > me.maxHp * 0.7 || me.hp > _hpStart + 200;
      case 10:
        return _chest < 0 || w.chestOpened[_chest];
      case 11:
        if (_goldLoot < 0) {
          _targetLoot((l) => l.kind == LootDrop.gold && dist2(l.x, l.y, me.x, me.y) < 700 * 700);
          if (targetX == null) return _stepTime > 2;
          for (final l in w.loot) {
            if (l.x == targetX && l.y == targetY) _goldLoot = l.id;
          }
        }
        LootDrop? pile;
        for (final l in w.loot) {
          if (l.id == _goldLoot) pile = l;
        }
        if (pile == null) return true;
        targetX = pile.x;
        targetY = pile.y;
        return _stepTime > 25;
      case 12:
        if (me.bushPatch >= 0) _bushTime += GameConfig.dt;
        return _bushTime > 0.8;
      case 13:
        return _stone < 0 || (w.runestoneCooldown[_stone] ?? 0) > 0;
      case 14:
        targetX = dummyB.x;
        targetY = dummyB.y;
        // The dummy wakes up once attacked.
        final m = room.member(dummyB.id);
        if (m != null && m.idle && dummyB.lastHitBy == me.id) {
          m
            ..idle = false
            ..brain = BotBrain(dummyB.id, 99, skill: 0.25);
        }
        return !dummyB.alive;
      default:
        return false;
    }
  }

  // ------------------------------------------------------------ chapter 2

  int? _points;
  int _camp = -1;
  int _campMax = 0;
  int _prop = -1;

  // wind-up dodge: casts started, dodges counted, release watch
  int _shots = 0;
  int _dodges = 0;
  double _nextShot = 0;
  double _watch = -1;
  bool _winding = false;

  /// Telegraph length in the tutorial (longer than in a match: 0.2 s).
  static const double dodgeWindup = 0.8;

  void _enter2(int i) {
    switch (i) {
      case 1:
        // Straight to the level where the ultimate opens.
        me.xp = math.max(me.xp, Levels.thresholds[Levels.ultRankLevel(1) - 1] + 1);
        _points = null;
      case 2:
        _startJungle();
        _camp = _nearestCamp();
        _campMax = 0;
        if (_camp >= 0) {
          targetX = w.map.camps[_camp].x;
          targetY = w.map.camps[_camp].y;
        }
      case 4:
        _prop = -1;
        var bd = double.infinity;
        for (var k = 0; k < w.map.props.length; k++) {
          final pr = w.map.props[k];
          if (pr.type != PropType.blastBulb.index) continue;
          final d = dist2(me.x, me.y, pr.x, pr.y);
          if (d < bd) {
            bd = d;
            _prop = k;
          }
        }
        if (_prop >= 0) {
          w.propTimers[_prop] = 0;
          targetX = w.map.props[_prop].x;
          targetY = w.map.props[_prop].y;
        }
      case 5:
        me.probeCooldown = 0;
      case 6:
        _placeNear(dummyA, 340);
        _placeNear(dummyB, 420, angleOffset: 0.9);
      case 7:
        _park(dummyB, 0.88);
        _placeNear(dummyA, 420);
        _shots = 0;
        _dodges = 0;
        _nextShot = 1.2;
        _watch = -1;
        _winding = false;
      default:
        break;
    }
  }

  /// Wind-up dodge: the dummy telegraphs its lance at the player every
  /// ~2.5 s; a cast that does not hit counts as a dodge.
  bool _dodgeStep() {
    targetX = dummyA.x;
    targetY = dummyA.y;
    final slot = dummyA.hero.spell3.windup > 0 ? 5 : 1;
    if (_watch >= 0) {
      _watch += GameConfig.dt;
      if (me.hp < me.maxHp - 1) {
        _watch = -1; // hit: try again
      } else if (_watch > 0.9) {
        _watch = -1;
        _dodges++;
      }
    }
    // released (wind-up over): watch whether it hits
    final winding = dummyA.windupTimer > 0;
    if (_winding && !winding) _watch = 0;
    _winding = winding;
    if (_watch < 0 && dummyA.windupTimer <= 0 && _stepTime >= _nextShot && dummyA.alive) {
      final ri = Player.rankIndex(slot);
      if (ri >= 0 && dummyA.ranks[ri] < 1) dummyA.ranks[ri] = 1;
      final dx = me.x - dummyA.x, dy = me.y - dummyA.y;
      me.hp = me.maxHp;
      dummyA
        ..hp = dummyA.maxHp
        ..mana = dummyA.maxMana
        ..windupTimer = dodgeWindup
        ..windupSlot = slot
        ..windupAimX = dx
        ..windupAimY = dy
        ..castAnim = 0
        ..castSlot = slot
        ..aim = math.atan2(dy, dx);
      dummyA.cooldowns[slot] = 0;
      _shots++;
      _nextShot = _stepTime + 2.6;
    }
    // never stuck: after 8 attempts the lesson moves on
    return _dodges >= 2 || (_shots >= 8 && _watch < 0 && dummyA.windupTimer <= 0);
  }

  bool _check2(int i) {
    switch (i) {
      case 1:
        if (me.level < Levels.ultRankLevel(1)) return false;
        final p = _points ??= me.skillPoints;
        return me.skillPoints < p;
      case 2:
        if (_camp < 0) return true;
        final n = _campCount(_camp);
        if (n > _campMax) _campMax = n;
        return _campMax > 0 && n < _campMax;
      case 4:
        return _prop < 0 || w.propTimers[_prop] > 0;
      case 5:
        return me.probeCooldown > 0;
      case 6:
        targetX = dummyA.x;
        targetY = dummyA.y;
        return c.lockedId == dummyA.id || c.lockedId == dummyB.id;
      case 7:
        return _dodgeStep();
      default:
        return false;
    }
  }

  void _targetLoot(bool Function(LootDrop) f) {
    LootDrop? best;
    var bd = double.infinity;
    for (final l in w.loot) {
      if (!f(l)) continue;
      final d = dist2(me.x, me.y, l.x, l.y);
      if (d < bd) {
        bd = d;
        best = l;
      }
    }
    targetX = best?.x;
    targetY = best?.y;
  }

  int _nearestChest() {
    var best = -1;
    var bd = double.infinity;
    for (final ch in w.map.chests) {
      if (w.chestOpened[ch.id]) continue;
      final d = dist2(me.x, me.y, ch.x, ch.y);
      if (d < bd) {
        bd = d;
        best = ch.id;
      }
    }
    return best;
  }

  int _nearestStone() {
    var best = -1;
    var bd = double.infinity;
    for (final id in w.map.runestones) {
      final o = w.map.obstacle(id);
      final d = dist2(me.x, me.y, o.x, o.y);
      if (d < bd) {
        bd = d;
        best = id;
      }
    }
    return best;
  }
}
