/// Interactive map objects ("living map"): struck by any attack or spell,
/// they trigger an effect, then regrow.
enum PropType {
  /// Pressurised seed pod: throws everyone nearby away from it, over walls.
  blastBulb,

  /// Shrub with glowing fruits: drops healing fruits on the ground.
  sapFruit,

  /// Eye-flower: reveals enemies in a wide area in the strike direction.
  seerBloom,

  /// Unstable crystal: explodes after a short fuse (damage + knockback).
  unstableCrystal,

  /// Wind rune carved in the ground: stepping on it launches you forward.
  windRune,
}

class Props {
  // Hit radius of each prop (struck when an attack overlaps it).
  static const List<double> radius = [26, 24, 22, 24, 40];

  /// Regrowth time (seconds, scaled by the mode pace).
  static const List<double> regrow = [45, 75, 60, 55, 0];

  // Blast bulb.
  static const double bulbRadius = 200;
  static const double bulbKnock = 430;
  static const double bulbKnockTime = 0.5;

  // Sap fruit.
  static const int fruitCount = 3;
  static const double fruitHeal = 0.12; // of max HP
  static const double fruitMana = 0.15; // of max mana
  static const double fruitScatter = 70;

  // Seer bloom.
  static const double bloomDistance = 520;
  static const double bloomRadius = 480;
  static const double bloomDuration = 7;

  // Unstable crystal.
  static const double crystalFuse = 0.7;
  static const double crystalRadius = 180;
  static const double crystalDamage = 140;
  static const double crystalKnock = 230;
  static const double crystalKnockTime = 0.3;

  // Wind rune.
  static const double runeTrigger = 34;
  static const double runeLaunch = 540;
  static const double runeTime = 0.55;
  static const double runeCooldown = 2.5;
}
