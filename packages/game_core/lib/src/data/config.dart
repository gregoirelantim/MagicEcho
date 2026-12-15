/// Game modes.
enum GameMode {
  solo(teamSize: 1, maxPlayers: 16, label: 'Solo', mapSize: GameConfig.bigMapSize),
  duos(teamSize: 2, maxPlayers: 16, label: 'Duos', mapSize: GameConfig.bigMapSize),
  squads(teamSize: 4, maxPlayers: 16, label: 'Escouades', mapSize: GameConfig.bigMapSize),

  /// Short game: 6 players, smaller map, faster zone and epics.
  quick(teamSize: 1, maxPlayers: 6, label: 'Rapide', mapSize: 3700, pace: 0.5);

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
  static const double reviveTime = 3;
  static const double reviveRange = 95;
  static const double reviveHpFraction = 0.3;
  static const double downedSpeedFactor = 0.35;

  // Ultimate charge
  /// No damage dealt/taken for this long = out of combat (regeneration).
  static const double outOfCombatDelay = 4;

  /// Global multiplier on player damage (longer fights, gear matters more).
  static const double damageScale = 0.8;

  /// Killers are revealed to every other team for this long.
  static const double killRevealTime = 4;

  /// Égide réactive internal cooldown.
  static const double wardCooldown = 40;

  /// Base ultimate cooldown (s); dealing/taking damage shortens it.
  static const double ultCooldown = 100;
  static const double ultPerDamageDealt = 0.05;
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
    // ~15 min in total (average match ~13-15 min).
    ZonePhase(180, 70, 0.70, 8),
    ZonePhase(140, 60, 0.48, 15),
    ZonePhase(110, 50, 0.30, 25),
    ZonePhase(90, 40, 0.17, 40),
    ZonePhase(60, 35, 0.07, 60),
    ZonePhase(40, 30, 0.0, 90),
  ];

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

  // Passive stacks
  static const double stackGate = 0.35; // min delay between two stacks
  static const double chillImmunity = 2.5;
  static const double runeGainGate = 0.4;
  static const double igniteRadius = 95;

  /// Seconds a queue waits for humans before filling with bots.
  static const double queueWait = 20;

  // Jungle
  static const double campRespawn = 90;
  static const double monsterLeash = 560;
  static const double monsterScalePerMinute = 0.08;

  /// First spawn time of each epic lair (colossus, wyrm) and respawn delay.
  static const List<double> epicFirstSpawn = [180, 300];
  static const double epicRespawn = 180;
  static const double epicBuffDuration = 120;

  // Levels
  static const double passiveXpPerSecond = 0.7;

  // ---- lives: one respawn per player while the zone is still large.
  static const double respawnDelay = 6;

  /// Respawns are allowed during the first zone phases only; after that
  /// the spare life becomes a small permanent bonus.
  static const int respawnPhases = 2;
  static const double spareLifeHp = 0.08;
  static const double spareLifeDamage = 0.06;
  static const double killXpBase = 120;
  static const double killXpPerLevel = 30;
  static const double xpShareRange = 900;

  // Orbs → augment choices
  static const int orbsFirstChoice = 3;
  static const int orbsPerChoiceStep = 2;
  static const int orbsOnLevelUp = 1;
  static const int chestOrbs = 2;

  // Critical strikes (basic attacks)
  static const double critBonus = 0.6;
}
