import 'dart:math' as math;

import '../data/heroes.dart';
import '../data/items.dart';
import '../data/spells.dart';
import 'entities.dart';

/// Small stateless rules of the new heroes (Hakon, Morga, Rikko, Vhar, Nyx)
/// shared by the entities, the snapshot codec and the client. The world-side
/// mechanics live in world_heroes.dart.
class HeroMech {
  /// Hakon's traps: seen within [trapSight] and broken by enemy areas / swings
  /// (Vesper's trap keeps its own rules).
  static bool counterableTrap(int spell) =>
      spell == Spells.jawTrap.index || spell == Spells.spikeMine.index || spell == Spells.greatHunt.index;

  /// Enemy traps are visible within this distance of a viewer (plus the trap
  /// radius), and inside the viewer team's reveal zones.
  static const double trapSight = 120;

  /// Radius of Morga's chain-arena wall segments (tells them apart from ice
  /// walls on the client).
  static const double chainWallRadius = 16;
  static const int chainWallSegments = 12;

  /// Hakon: trophies are kept in [Player.runes] (Brann's resource, unused by
  /// other heroes).
  static bool hasTrophies(Player p) => p.hero.passive.kind == PassiveKind.trophies;
  static int trophies(Player p) => hasTrophies(p) ? p.runes : 0;

  /// Flat max HP bonus (Hakon's trophies).
  static double bonusHp(Player p) => hasTrophies(p) ? p.runes * p.hero.passive.b : 0;

  /// Additive damage bonus: Hakon's trophies, Vhar's missing HP.
  static double bonusDamage(Player p) {
    final ps = p.hero.passive;
    switch (ps.kind) {
      case PassiveKind.trophies:
        return p.runes * ps.a;
      case PassiveKind.bloodrage:
        return math.min(0.36, ps.a * missingHp(p));
      case PassiveKind.resonance:
        return p.runes * ps.a;
      default:
        return 0;
    }
  }

  /// Missing HP fraction 0..1.
  static double missingHp(Player p) {
    final m = p.maxHp;
    return m <= 0 ? 0 : (1 - p.hp / m).clamp(0.0, 1.0);
  }

  /// Vhar's life steal: 10 % at full HP up to 25 % at 40 % HP and below.
  static double bloodSteal(Player p) {
    final ps = p.hero.passive;
    if (ps.kind != PassiveKind.bloodrage) return 0;
    return ps.b + (ps.c - ps.b) * math.min(1.0, missingHp(p) / 0.6);
  }

  /// Morga's Garde enchaînée: immune to forced displacement.
  static bool unstoppable(Player p) =>
      p.buffTimer > 0 && p.buffSpell >= 0 && Spells.byIndex(p.buffSpell).mech == SpellMech.unstoppable;

  /// Dombart's Résonance: at most this many stacks (in [Player.runes]).
  static int resonanceMax(Player p) => p.has(Items.sigDombart) ? 5 : 4;

  /// Buff-kind spells that do not take the caster's buff slot.
  static bool noBuffSlot(SpellDef s) => s.mech == SpellMech.shield;

  /// Projectiles simulated by the new-hero path (bounces, hook, swap...).
  static bool special(SpellDef s) => s.bounces > 0 || s.mech != SpellMech.none || s.falloff > 0;

  // ------------------------------------------------------------ wire
  /// PlayerView.runes (4 bits) for a hero: Brann's runes, or Hakon's trophy
  /// count packed so the necklace tiers (5, 15, 30) stay exact.
  static int wireRunes(Player p) => hasTrophies(p) ? trophiesToWire(p.runes) : p.runes.clamp(0, 15);

  static int trophiesToWire(int t) {
    if (t <= 0) return 0;
    if (t < 5) return t;
    if (t < 15) return 5 + (t - 5) ~/ 2;
    if (t < 30) return 10 + (t - 15) ~/ 3;
    return 15;
  }

  static int trophiesFromWire(int c) {
    if (c < 5) return c;
    if (c < 10) return 5 + (c - 5) * 2;
    if (c < 15) return 15 + (c - 10) * 3;
    return 30;
  }

  /// PlayerView.flags2 bit: Vhar's Refus de mourir is running.
  static const int undyingBit = 16;
}
