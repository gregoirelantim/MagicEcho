part of 'world.dart';

/// Interactive map objects: blast bulbs, sap fruits, seer blooms, unstable
/// crystals and wind runes.
extension WorldProps on World {
  /// Strikes every ripe prop overlapping a circle (blasts, rains...).
  void _propsCircle(Player src, double x, double y, double r) {
    this._breakTraps(src, x, y, r);
    final props = map.props;
    for (var i = 0; i < props.length; i++) {
      final pr = props[i];
      if (pr.type == PropType.windRune.index || propTimers[i] > 0) continue;
      if (dist2(x, y, pr.x, pr.y) > sqr(r + Props.radius[pr.type])) continue;
      this._strikeProp(i, src, math.atan2(pr.y - src.y, pr.x - src.x));
    }
  }

  /// Strikes every ripe prop in a cone (melee, cones).
  void _propsCone(Player src, double angle, double arc, double range) {
    this._breakTrapsCone(src, angle, arc, range);
    final props = map.props;
    for (var i = 0; i < props.length; i++) {
      final pr = props[i];
      if (pr.type == PropType.windRune.index || propTimers[i] > 0) continue;
      if (!inCone(src.x, src.y, angle, arc, range, pr.x, pr.y, Props.radius[pr.type])) continue;
      this._strikeProp(i, src, angle);
    }
  }

  /// A projectile at (x, y): returns true if it struck a prop (and stops).
  bool _propsProjectile(Player src, double x, double y, double r, double dirX, double dirY) {
    final props = map.props;
    for (var i = 0; i < props.length; i++) {
      final pr = props[i];
      if (pr.type == PropType.windRune.index || propTimers[i] > 0) continue;
      if (dist2(x, y, pr.x, pr.y) > sqr(r + Props.radius[pr.type])) continue;
      this._strikeProp(i, src, math.atan2(dirY, dirX));
      return true;
    }
    return false;
  }

  void _strikeProp(int i, Player src, double angle) {
    final pr = map.props[i];
    final type = PropType.values[pr.type];
    propTimers[i] = Props.regrow[pr.type] * mode.pace.clamp(0.6, 1.0);
    switch (type) {
      case PropType.blastBulb:
        events.add(GameEvent(EventType.propBurst, a: src.id, x: pr.x, y: pr.y, extra: pr.type, value: angle));
        for (final t in players) {
          if (!t.active) continue;
          final d = dist(t.x, t.y, pr.x, pr.y);
          if (d > Props.bulbRadius + t.radius) continue;
          // Away from the bulb (the striker standing on it goes along the strike).
          final a = d < 8 ? angle : math.atan2(t.y - pr.y, t.x - pr.x);
          this._knock(t, math.cos(a), math.sin(a), Props.bulbKnock, Props.bulbKnockTime, air: true);
        }
      case PropType.sapFruit:
        events.add(GameEvent(EventType.propBurst, a: src.id, x: pr.x, y: pr.y, extra: pr.type, value: angle));
        for (var k = 0; k < Props.fruitCount; k++) {
          final a = angle + (k - 1) * 0.9;
          final (fx, fy) = map.pushOut(
              pr.x + math.cos(a) * Props.fruitScatter, pr.y + math.sin(a) * Props.fruitScatter, 12);
          loot.add(LootDrop(nextId(), LootDrop.fruit, 0, fx, fy));
        }
      case PropType.seerBloom:
        final cx = pr.x + math.cos(angle) * Props.bloomDistance;
        final cy = pr.y + math.sin(angle) * Props.bloomDistance;
        reveals.add(RevealZone(src.team, cx, cy, Props.bloomRadius, Props.bloomDuration));
        events.add(GameEvent(EventType.propBurst,
            a: src.id, x: pr.x, y: pr.y, x2: cx, y2: cy, extra: pr.type, value: angle));
      case PropType.unstableCrystal:
        propFuse[i] = Props.crystalFuse;
        propFuseOwner[i] = src.id;
        events.add(GameEvent(EventType.propFuse, a: src.id, x: pr.x, y: pr.y, extra: pr.type));
      case PropType.windRune:
        break;
    }
  }

  void _knock(Player t, double dx, double dy, double distance, double time, {bool air = false}) {
    if (!t.active || HeroMech.unstoppable(t)) return;
    t
      ..knockTimer = time
      ..knockDirX = dx
      ..knockDirY = dy
      ..knockSpeed = distance / time
      ..knockAir = air
      ..dashTimer = 0
      ..channel = Channel.none
      ..chargeTime = 0;
    events.add(GameEvent(EventType.knocked,
        a: t.id, x: t.x, y: t.y, x2: t.x + dx * distance, y2: t.y + dy * distance, value: time));
  }

  void _updateProps() {
    final props = map.props;
    for (var i = 0; i < props.length; i++) {
      if (propTimers[i] > 0) propTimers[i] = math.max(0, propTimers[i] - World.dt);
      if (propFuse[i] > 0) {
        propFuse[i] -= World.dt;
        if (propFuse[i] <= 0) {
          propFuse[i] = 0;
          this._explodeCrystal(i);
        }
      }
    }
    // Wind runes: stepping on one launches the player.
    for (var i = 0; i < props.length; i++) {
      final pr = props[i];
      if (pr.type != PropType.windRune.index) continue;
      for (final p in players) {
        if (!p.active || p.knockTimer > 0) continue;
        if (dist2(p.x, p.y, pr.x, pr.y) > sqr(Props.runeTrigger + p.radius)) continue;
        if ((runeCooldown[p.id] ?? 0) > time) continue;
        runeCooldown[p.id] = time + Props.runeCooldown;
        p.x = pr.x;
        p.y = pr.y;
        events.add(GameEvent(EventType.propBurst, a: p.id, x: pr.x, y: pr.y, extra: pr.type, value: pr.angle));
        this._knock(p, math.cos(pr.angle), math.sin(pr.angle), Props.runeLaunch, Props.runeTime, air: true);
      }
    }
  }

  /// Seer bloom and echo probe reveals (every map, props or not).
  void _updateReveals() {
    for (var i = reveals.length - 1; i >= 0; i--) {
      final z = reveals[i];
      z.remaining -= World.dt;
      if (z.remaining <= 0) {
        reveals.removeAt(i);
        continue;
      }
      for (final t in players) {
        if (!t.alive || t.team == z.team) continue;
        if (dist2(t.x, t.y, z.x, z.y) > sqr(z.r)) continue;
        t.teamReveal[z.team] = math.max(t.teamReveal[z.team] ?? 0, 0.25);
      }
    }
  }

  void _explodeCrystal(int i) {
    final pr = map.props[i];
    final src = byId(propFuseOwner[i]);
    events.add(GameEvent(EventType.propBurst, a: src?.id ?? -1, x: pr.x, y: pr.y, extra: pr.type));
    for (final t in players) {
      if (!t.active) continue;
      final d = dist(t.x, t.y, pr.x, pr.y);
      if (d > Props.crystalRadius + t.radius) continue;
      if (src == null || t.team != src.team) {
        _damage(src, t, Props.crystalDamage, -3);
      }
      final a = d < 4 ? 0.0 : math.atan2(t.y - pr.y, t.x - pr.x);
      this._knock(t, math.cos(a), math.sin(a), Props.crystalKnock, Props.crystalKnockTime);
    }
  }
}
