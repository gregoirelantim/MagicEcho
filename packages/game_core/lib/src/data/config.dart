import 'moba.dart';

/// Game modes.
enum GameMode {
  solo(teamSize: 1, maxPlayers: 16, label: 'Solo', mapSize: GameConfig.bigMapSize),
  duos(teamSize: 2, maxPlayers: 16, label: 'Duos', mapSize: GameConfig.bigMapSize),
  squads(teamSize: 4, maxPlayers: 16, label: 'Escouades', mapSize: GameConfig.bigMapSize),

  /// Short game: 6 players, smaller map, faster zone and epics.
  quick(teamSize: 1, maxPlayers: 6, label: 'Rapide', mapSize: 3700, pace: 0.5),

  /// 5v5 arena (lanes, turrets, nexus), Wild Rift rules.
  moba(teamSize: 5, maxPlayers: 10, label: '5c5', mapSize: MobaConfig.mapSize);

  final int teamSize;
  final int maxPlayers;
  final String label;

  /// Map side length.
  final double mapSize;

  /// Multiplier on zone phase durations and the first epic spawns.
  final double pace;
  const GameMode(
      {required this.teamSize,
      required this.maxPlayers,
      required this.label,
      this.mapSize = GameConfig.mapSize,
      this.pace = 1});

  int get teamCount => maxPlayers ~/ teamSize;
  bool get short => pace < 1;

  /// The 5v5 arena (no zone, structures and lanes) instead of a battle royale.
  bool get isMoba => this == GameMode.moba;

  static final List<ZonePhase> _quickPhases = [
    for (final p in GameConfig.zonePhases)
      ZonePhase(p.wait * 0.5, p.shrink * 0.5, p.radiusFraction, p.dps)
  ];

  List<ZonePhase> get zonePhases => pace < 1 ? _quickPhases : GameConfig.zonePhases;
}

/// One phase of the shrinking zone.
class ZonePhase {
  /// Waiting time before the shrink starts.
  final double wait;

  /// Duration of the shrink.
  final double shrink;

  /// Radius at the end of the phase, as a fraction of the initial radius.
  final double radiusFraction;

  /// Damage per second outside of the zone during this phase.
  final double dps;

  const ZonePhase(this.wait, this.shrink, this.radiusFraction, this.dps);
}

/// Global tuning values.
class GameConfig {
  static const int tickRate = 30;
  static const double dt = 1 / tickRate;

  static const double mapSize = 5200;

  /// Map side for 16-player matches (area x1.6).
  static const double bigMapSize = 6600;

  /// Countdown before players can move.
  static const double startCountdown = 3;

  static const double pickupRadius = 48;
  static const double chestRange = 85;
  static const double chestOpenTime = 1.0;
  static const double potionTime = 1.0;
  static const int consumableSlots = 3;

  // Team play
  static const double downedDuration = 15;
  static const double downedHp = 300;
  static const double reviveTime = 4;

  /// Écho de ralliement: a teammate stands on the fallen ally's echo this
  /// long (damage resets it) to bring them back, once per player per match.
  static const double rallyTime = 2;

  /// An enemy who already holds an echo destroys an ally echo by standing
  /// on it this long.
  static const double rallyDenyTime = 1;
  static const double reviveRange = 95;
  static const double reviveHpFraction = 0.3;
  static const double downedSpeedFactor = 0.35;

  // Ultimate charge
  /// No damage dealt/taken for this long = out of combat (regeneration).
  static const double outOfCombatDelay = 5;

  /// Base health regeneration (every hero): starts after this many seconds
  /// without taking damage, heals this fraction of max HP per second.
  static const double hpRegenDelay = 6;
  static const double hpRegenRate = 0.008;

  /// Global multiplier on player damage to monsters.
  static const double damageScale = 0.7;

  /// Hero-vs-hero damage multiplier: low at level 1 (long, tactical early
  /// fights); [Levels.damagePerLevel] brings it back up by level 11.
  static const double heroDamageScale = 0.92;

  /// Killers are revealed to every other team for this long.
  static const double killRevealTime = 4;

  /// Share of max HP the killer gets back on a definitive elimination.
  static const double killHeal = 0.15;

  /// Égide réactive internal cooldown.
  static const double wardCooldown = 40;

  /// Base ultimate cooldown (s); dealing/taking damage shortens it.
  static const double ultCooldown = 60;
  static const double ultPerDamageDealt = 0.035;
  static const double ultPerDamageTaken = 0.025;

  // Vision
  static const double bushRevealDistance = 110;
  static const double stealthRevealDistance = 70;

  /// Vision radius inside an enemy smoke cloud.
  static const double smokeVision = 170;
  static const double castRevealTime = 1.0;
  static const double hitRevealTime = 0.6;

  /// Zone damage is applied in steps of this duration.
  static const double zoneDamageInterval = 0.5;

  /// Initial zone radius as a fraction of the map size.
  static const double zoneInitialFraction = 0.74;

  static const List<ZonePhase> zonePhases = [
    // MOBA phase first: the map stays full size until 7:00 (bases, recall,
    // respawns, drakes at 4:00 and 7:30), then the battle royale endgame
    // closes the zone fast (third drake at 10:30 near the centre).
    ZonePhase(420, 60, 0.60, 15),
    // After the respawn cutoff the zone closes fast: no dead minutes between
    // the last few survivors.
    ZonePhase(20, 45, 0.40, 30),
    ZonePhase(15, 40, 0.25, 50),
    ZonePhase(12, 35, 0.13, 80),
    ZonePhase(10, 30, 0.05, 120),
    ZonePhase(8, 25, 0.0, 200),
  ];

  /// Start of the mid game (first drake: kills pay more) and late game (bases
  /// off, final deaths), seconds (x the mode pace in game).
  static const double midGameStart = 240;
  static const double lateGameStart = respawnCutoff;

  // ---- bases (MOBA phase, until [respawnCutoff]): one per team on a ring
  // near the map edge. Enemy heroes cannot enter; the fountain shoots enemy
  // heroes in range; allies heal fast and may shop even in combat.
  static const double baseRadius = 240;

  /// Base centres sit this far from the map edge (on a ring).
  static const double baseEdgeMargin = 330;
  static const double fountainRange = 520;
  static const double fountainInterval = 0.5;

  /// Fountain shot: share of the target's max HP, true damage.
  static const double fountainDamage = 0.35;

  /// Allies inside their base: share of max HP and mana per second.
  static const double baseRegen = 0.10;

  /// Recall ("retour à la base"): channel time.
  static const double recallTime = 3;

  // ---- drake (map centre): fixed spawns, each one stronger with a bigger
  // team bonus. An uncontested drake evolves in place at the next time.
  static const List<double> drakeTimes = [240, 450, 630];
  static const List<double> drakeHpMul = [1.0, 1.45, 2.0];
  static const List<double> drakeDamageMul = [1.0, 1.2, 1.4];

  /// Drake bonus per tier, kept until the end of the match and stacking
  /// (one per drake): damage, move speed, and (soul) HP regeneration (share
  /// of max HP per second, even in combat). Granted to every hero who fought
  /// that drake (hit it or was hit by it) and did not die meanwhile.
  static const List<double> drakeDamageBonus = [0.06, 0.10, 0.15];
  static const List<double> drakeSpeedBonus = [0.0, 0.05, 0.08];
  static const double drakeSoulRegen = 0.005;

  /// "4:30".
  static String clock(double s) => '${s ~/ 60}:${(s.round() % 60).toString().padLeft(2, '0')}';

  // Echo stones (runestones): channel to reveal nearby enemies to the team.
  static const double runestoneChannel = 1.5;
  static const double runestoneCooldown = 45;
  static const double scanRadius = 1000;
  static const double scanDuration = 4;

  // Echo probe ("sonde", the ward slot): a straight wave crossing the whole
  // map, no damage, briefly reveals the enemies it passes near.
  static const double probeCooldown = 75;
  static const double probeStartCooldown = 25;
  static const double probeSpeed = 1900;
  static const double probeZoneSpacing = 240;
  static const double probeZoneRadius = 300;
  static const double probeRevealTime = 2.5;
  static const double probeRange = 2200;

  /// Shared cooldown after drinking a healing potion (no chain-drinking).
  static const double healPotionCooldown = 20;

  // Passive stacks
  static const double stackGate = 0.35; // min delay between two stacks
  static const double chillImmunity = 2.5;
  static const double runeGainGate = 0.4;
  static const double igniteRadius = 80;

  /// Seconds a queue waits for humans before filling with bots.
  static const double queueWait = 20;

  // Jungle
  static const double campRespawn = 60;
  static const double monsterLeash = 560;

  /// Monsters turn at a capped rate, strike only when facing their target,
  /// and stay planted (facing kept) for a moment after each strike.
  static const double monsterTurnRate = 4.5; // rad/s
  static const double monsterFaceToStrike = 0.6; // rad
  static const double monsterRecoverMelee = 0.5;
  static const double monsterRecoverRanged = 0.35;

  /// A monster keeps fighting a target up to this far beyond its leash
  /// (ranged heroes can pull without resetting it).
  static const double monsterReach = 200;

  /// A death with no direct killer credits the last enemy hit this recent.
  static const double killCreditTime = 10;

  /// Damage reduction cap (hero + items).
  static const double maxDamageReduction = 0.45;

  // ---- gold (shop)
  static const double passiveGoldPerSecond = 0.8;

  /// Kill gold by game phase (0, 1 from [midGameStart], 2 from [lateGameStart]): base and per victim level, then
  /// multiplied by the victim's form ([killFormStreak] / [killFormDeaths]).
  static const List<double> killGoldBaseByPhase = [40, 70, 150];
  static const List<double> killGoldPerLevelByPhase = [0, 6, 12];

  /// Kill value multiplier by the victim's kill streak (index = streak,
  /// capped at 5): a hero on a rampage is worth up to 2.2x (shutdown).
  static const List<double> killFormStreak = [1, 1, 1.3, 1.6, 1.9, 2.2];

  /// Kill value multiplier by the victim's deaths in a row before this one
  /// (capped at 4): a player having a bad game is worth less.
  static const List<double> killFormDeaths = [1, 0.8, 0.6, 0.45, 0.3];

  /// The same killer on the same victim again within this window: x0.5.
  static const double repeatKillWindow = 30;
  static const double repeatKillFactor = 0.5;
  static const double firstBloodGold = 20;

  /// Final death: the killer takes this share of the victim's gold.
  static const double killGoldSteal = 0.25;

  /// Teammates within [assistRange] get this share of kill and epic gold.
  static const double assistGoldShare = 0.5;
  static const double assistRange = 900;
  static const double chestGold = 50;
  static const int goldPileMin = 20;
  static const int goldPileMax = 40;

  /// About this many ground loot spots are used (gold piles, potions).
  static const int groundLootSpots = 30;

  /// The hero's signature augment is granted at this level.
  static const int signatureLevel = 6;
  static const double monsterScalePerMinute = 0.08;

  /// First spawn time of each epic lair type (colossus, drake) and the
  /// colossus respawn delay (the drake follows [drakeTimes]).
  static const List<double> epicFirstSpawn = [330, 240];

  /// Brann's Rempart: share of the damage taken sent back to the attacking
  /// hero, and his slow while it is up.
  static const double bulwarkReflect = 0.5;
  static const double bulwarkSlow = 0.2;
  static const double epicRespawn = 180;
  static const double epicBuffDuration = 90;

  // Levels
  /// Early truce: damage between players is reduced for the first seconds.
  static const double pvpTruceTime = 0;
  static const double pvpTruceFactor = 0.4;
  static const double passiveXpPerSecond = 0.6;

  // ---- respawns: every death before [respawnCutoff] comes back after
  // [respawnDelay]; from then on deaths are final (battle royale endgame).
  static const double respawnDelay = 3;

  /// Match time (s) after which nobody respawns (x the mode pace: 3:45 in
  /// quick games).
  static const double respawnCutoff = 450;

  /// HP share on respawn (cooldowns are kept).
  static const double respawnHp = 0.75;

  /// Spawn protection after a respawn (ends on the first damage dealt).
  static const double spawnShield = 2.5;
  static const double spareLifeHp = 0.08;
  static const double spareLifeDamage = 0.06;
  static const double killXpBase = 50;
  static const double killXpPerLevel = 15;
  /// Kill value ramp by game phase (0, 1, 2): base XP and XP per victim
  /// level (then x the victim's form, like gold).
  static const List<double> killXpBaseByPhase = [30, 60, 150];
  static const List<double> killXpPerLevelByPhase = [8, 15, 35];

  /// Extra kill XP per kill the victim had (bounty).
  static const double killXpBounty = 40; // (unused: replaced by the streak bounty)

  /// First player kill of the match: bonus XP and orbs (pushes early fights).
  static const double firstBloodXp = 40;
  static const int firstBloodOrbs = 1;

  /// Bounty on a hero on a kill streak (kills without dying) of 2 or more:
  /// XP per streak kill, and 1 orb per streak kill beyond the first (max 3).
  static const double streakBountyXp = 40;
  static const int streakBountyOrbsMax = 3;

  /// Respawn comeback buff: +15% speed for this long.
  static const double underdogTime = 6;
  static const double underdogSpeed = 0.15;

  /// Basic attacks plant the attacker for a short "attack pause" (Wild Rift
  /// style): moving between shots is a skill, not a free kite.
  static const double attackSlowTime = 0.06;
  static const double meleeAttackPause = 0.06;

  /// Basic attacks (Wild Rift): one only starts with a target in reach and,
  /// once started, always hits. Wind-up = this share of the attack interval;
  /// the locked target is still hit up to [basicLeash] beyond the reach (a
  /// flash gets away); a guided basic projectile flies at least this fast and
  /// is only lost beyond [guidedLoseRange] (teleport).
  static const double basicWindupShare = 0.22;
  static const double meleeCommitLeeway = 40;
  static const double basicLeash = 220;
  static const double meleeLockAngle = 0.9;
  static const double guidedSpeed = 1100;
  static const double guidedLoseRange = 2400;
  static const double attackMoveSlow = 0.0;

  /// Hard CC diminishing returns window after a CC ends.
  static const double ccResistTime = 1.5;
  /// Team XP (duo / squad): every XP gain (monsters, kills) is shared with
  /// all teammates still in the match, wherever they are. Each member gets
  /// this fraction of the base amount (index = members still in the match),
  /// so the team earns more in total than a solo player (1.3x in duo).
  static const List<double> teamXpShare = [1, 1, 0.62, 0.46, 0.36];

  // Orbs → augment choices
  static const int orbsFirstChoice = 3;
  static const int orbsPerChoiceStep = 2;
  static const int orbsOnLevelUp = 1;
  static const int chestOrbs = 2;

  // Critical strikes (basic attacks)
  static const double critBonus = 0.75;

  /// Adaptive force (chest grimoires, power augment): AD or AP per 100 %.
  static const double adaptiveAd = 150;
  static const double adaptiveAp = 300;

  /// Old "seconds off cooldowns" (chest hourglasses, haste augment) as
  /// ability haste per second.
  static const double hastePerSecond = 14;

  /// Monsters deal physical damage (armor applies): raised to keep the
  /// jungle as hard as before resistances.
  static const double monsterDamageVsArmor = 1.3;

  /// Wild Rift attack speed cap (attacks per second).
  static const double maxAttackSpeed = 2.5;

  /// Ranged basic attacks lock on an enemy within this angle of the aim.
  static const double basicLockAngle = 0.42;
}
