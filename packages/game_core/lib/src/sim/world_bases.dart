part of 'world.dart';

/// Team bases (MOBA phase, until the respawn cutoff): barrier against enemy
/// heroes, fountain, fast regeneration, recall.
extension _Bases on World {
  void _updateBases() {
    final on = basesOn;
    collider.basesOn = on;
    if (!on) {
      if (_basesWereOn) {
        // Endgame: a recall in progress fizzles.
        for (final p in players) {
          if (p.channel == Channel.recall) p.channel = Channel.none;
        }
      }
      _basesWereOn = false;
      return;
    }
    _basesWereOn = true;
    const dt = World.dt;
    const reach = GameConfig.fountainRange;
    for (final b in map.bases) {
      if (!baseActive[b.id]) continue;
      if (_fountainTimers[b.id] > 0) _fountainTimers[b.id] -= dt;
      Player? target;
      var best = reach * reach;
      for (final p in players) {
        if (!p.active) continue;
        final d2 = dist2(p.x, p.y, b.x, b.y);
        if (p.team == b.id) {
          // Allies inside: fast regeneration of HP and mana.
          if (d2 < sqr(GameConfig.baseRadius)) {
            p.hp = math.min(p.maxHp, p.hp + p.maxHp * GameConfig.baseRegen * dt);
            p.mana = math.min(p.maxMana, p.mana + p.maxMana * GameConfig.baseRegen * dt);
          }
          continue;
        }
        // The barrier: enemies are pushed out of the platform (teleports,
        // dashes and knock-backs included).
        final min = GameConfig.baseRadius + p.radius;
        if (d2 < min * min) {
          final d = math.sqrt(d2);
          final (nx, ny) = d < 1e-3
              ? map.pushOut(b.x + min, b.y, p.radius)
              : map.pushOut(b.x + (p.x - b.x) / d * min, b.y + (p.y - b.y) / d * min, p.radius);
          p
            ..x = nx
            ..y = ny
            ..dashTimer = 0;
        }
        if (d2 < best) {
          best = d2;
          target = p;
        }
      }
      if (target != null && _fountainTimers[b.id] <= 0) {
        _fountainTimers[b.id] = GameConfig.fountainInterval;
        _fountainShot(b, target);
      }
    }
  }

  /// A fountain bolt: true damage, a share of max HP (no shield, no
  /// reduction); the kill goes to the last enemy hero who hit the diver.
  void _fountainShot(BaseSpot b, Player t) {
    events.add(GameEvent(EventType.fountainShot, a: t.id, x: b.x, y: b.y, x2: t.x, y2: t.y, extra: b.id));
    final amt = t.maxHp * GameConfig.fountainDamage;
    t
      ..hp -= amt
      ..shield = 0
      ..lastDamageTime = time
      ..combatTimer = GameConfig.outOfCombatDelay
      ..revealTimer = math.max(t.revealTimer, 1.0);
    if (t.channel != Channel.none) t.channel = Channel.none;
    events.add(GameEvent(EventType.damage, a: t.id, b: -1, x: t.x, y: t.y, value: amt, extra: -6));
    if (t.id == protectedId && t.hp < 1) t.hp = 1;
    if (t.hp <= 0) _onZeroHp(t, null);
  }

  /// Does an enemy base barrier stop a projectile of [team] here?
  bool _barrierStops(double x, double y, double r, int team) {
    if (!basesOn) return false;
    for (final b in map.bases) {
      if (b.id == team || !baseActive[b.id]) continue;
      if (dist2(x, y, b.x, b.y) < sqr(GameConfig.baseRadius + r * 0.5)) {
        events.add(GameEvent(EventType.barrierHit, x: x, y: y, extra: b.id));
        return true;
      }
    }
    return false;
  }

  // ================================================================ recall

  void _startRecall(Player p) {
    if (!started || ended || !basesOn || !p.canAct || p.channel != Channel.none) return;
    if (p.team >= map.bases.length || !baseActive[p.team] || inOwnBase(p)) return;
    p
      ..channel = Channel.recall
      ..channelTime = 0
      ..channelTotal = moba
          ? MobaConfig.recallTime * (p.epicBuff[0] > 0 ? 0.5 : 1) // colossus: empowered recall
          : GameConfig.recallTime
      ..channelRef = p.team;
  }

  void _finishRecall(Player p) {
    if (!basesOn || p.team >= map.bases.length) return;
    final fx = p.x, fy = p.y;
    _placeInBase(p);
    events.add(GameEvent(EventType.recall, a: p.id, x: fx, y: fy, x2: p.x, y2: p.y, extra: p.team));
  }

  /// Puts [p] on its base platform, around the fountain.
  void _placeInBase(Player p) {
    final b = map.bases[p.team];
    final mates = players.where((o) => o.team == p.team && o != p).length;
    final a = math.atan2(map.centerY - b.y, map.centerX - b.x) + (p.id % 4 - 1.5) * 0.9 + mates * 0.05;
    final (x, y) = map.pushOut(b.x + math.cos(a) * 95, b.y + math.sin(a) * 95, p.radius);
    p
      ..x = x
      ..y = y
      ..dashTimer = 0
      ..knockTimer = 0
      ..aim = math.atan2(map.centerY - y, map.centerX - x);
  }
}
