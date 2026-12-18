/// Things that happened during a tick. Sent to clients (filtered by vision)
/// so they can play effects, show damage numbers and the kill feed.
enum EventType {
  /// a=target, b=source, value=amount, extra=spell (-1 zone, -2 burn).
  damage,

  /// a=target, value=amount.
  heal,

  /// a=caster, (x,y)=caster, (x2,y2)=target point, value=angle,
  /// extra=spell.
  cast,

  /// a=target, (x,y)=impact, extra=spell.
  hit,

  /// Projectile stopped by a wall or expired. (x,y), extra=spell.
  projectileEnd,

  /// (x,y), value=radius, extra=spell.
  explosion,

  /// (x,y).
  meteor,

  /// a=target, (x,y).
  ignite,

  /// a=target, (x,y).
  freeze,

  /// a=target, (x,y).
  markDetonate,

  /// a=caster, (x,y), value=angle.
  runeStrike,

  /// (x,y)-(x2,y2).
  wallShatter,

  /// a=activator, (x,y), value=radius, extra=team.
  scan,

  /// a=blocker, (x,y).
  blockProjectile,

  /// a=player, (x,y).
  transform,

  /// a=player, (x,y) -> (x2,y2).
  blink,

  /// a=victim, b=attacker.
  downed,

  /// a=player.
  revived,

  /// a=victim, b=killer (-1 none), extra=victim hero.
  eliminated,

  /// a=player, (x,y), extra=item index.
  pickup,

  /// a=player, (x,y), extra=hero index.
  echoPickup,

  /// (x,y), extra=chest id.
  chestOpen,

  /// extra=phase.
  zoneShrink,

  /// a=player, extra=item index (potion used).
  consume,

  /// Mirage double shattered (a = owner, value = radius).
  decoyShatter,

  /// Shadow trap triggered (a = victim, b = owner).
  trapTrigger,

  /// Critical strike (a = victim, b = attacker, value = bonus, extra 1 = true
  /// damage, 2 = backstab, 3 = empowered basic, 4 = crit on a monster).
  crit,

  /// Jungle: damage to a monster (a = monster id, b = attacker, value = amount).
  monsterHit,

  /// Monster attack starts (a = monster id, b = target, extra = kind).
  monsterAttack,

  /// Ranged monster bolt (a = monster, b = target, x/y -> x2/y2, value = travel time).
  monsterBolt,

  /// Epic special telegraph starts (a = monster, x/y = monster, x2/y2 = target point, value = windup).
  monsterSpecial,

  /// Monster killed (a = monster id, b = killer, extra = kind).
  monsterKilled,

  /// Epic monster appeared (extra = lair type). Global.
  epicSpawn,

  /// Epic monster slain (b = killer, extra = lair type, value = team). Global.
  epicKilled,

  /// Level up (a = player, value = new level).
  levelUp,

  /// Orbs picked up (a = player, value = amount).
  orbPickup,

  /// Augment offer ready (a = player).
  augOffer,

  /// Augment chosen (a = player, extra = aug index, value = new level).
  augPicked,

  /// Player came back with their spare life (a = player).
  respawned,

  /// Respawns are over: spare life turned into a bonus (a = player).
  lastStand,

  /// Map prop triggered (a = striker, extra = PropType, value = angle;
  /// seer bloom: (x2,y2) = revealed area centre).
  propBurst,

  /// Unstable crystal starts its fuse (a = striker, extra = PropType).
  propFuse,

  /// Player thrown (a = player, (x2,y2) = landing, value = duration).
  knocked,

  /// Healing fruit eaten (a = player).
  fruitPickup,

  /// Echo probe fired (a: owner, extra: team, value: angle).
  probeCast,

  /// Hard CC reduced by diminishing returns (a: target, value: duration).
  ccResisted,

  /// Team ping (a: player, extra: kind 1..4, x/y: world position); only
  /// the pinger's team receives it.
  teamPing,

  /// Shop purchase (a: player, extra: buy code, see ShopItems).
  itemBought,

  /// Gold earned (a: player, value: amount, extra: 0 monster, 1 kill,
  /// 2 epic, 3 assist).
  goldGain,

  /// A fountain shoots an enemy hero: a = target, x/y = fountain, x2/y2 =
  /// target, extra = base (team).
  fountainShot,

  /// Recall: a = player, x/y = from, x2/y2 = arrival (base).
  recall,

  /// An enemy projectile hits a base barrier: x/y, extra = base (team).
  barrierHit,

  /// The drake comes in 30 s (or evolves): value = tier (1..3).
  drakeSoon,

  /// The bases switch off (endgame): global.
  basesDown,

  /// 5v5: a minion (extra 0) or turret (extra 1) shot: a = shooter id & 0x7FFF,
  /// x/y -> x2/y2, value = flight time.
  mobaShot,

  /// 5v5: a structure falls (a = tower spot, b = killer, extra = its team,
  /// value = TowerKind index) or an inhibitor is back (value -1). Global.
  structureDown,

  /// 5v5 summoner spell landing: a = target, b = caster, extra = spell
  /// (Ignite, Exhaust on the target; Barrier, Ghost on the caster).
  summonerHit,

  /// 5v5 surrender vote of team [extra]: started by a (value 0), passed
  /// (1, everyone sees it) or failed (-1).
  surrenderVote,
}

class GameEvent {
  final EventType type;
  final int a;
  final int b;
  final int extra;
  final double x;
  final double y;
  final double x2;
  final double y2;
  final double value;

  const GameEvent(
    this.type, {
    this.a = -1,
    this.b = -1,
    this.extra = -1,
    this.x = 0,
    this.y = 0,
    this.x2 = 0,
    this.y2 = 0,
    this.value = 0,
  });

  /// Events everybody receives whatever their vision.
  bool get isGlobal =>
      type == EventType.eliminated ||
      type == EventType.zoneShrink ||
      type == EventType.epicSpawn ||
      type == EventType.epicKilled ||
      type == EventType.drakeSoon ||
      type == EventType.basesDown ||
      type == EventType.structureDown;
}
