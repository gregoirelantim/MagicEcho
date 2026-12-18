import 'dart:math' as math;

import '../data/config.dart';
import '../data/heroes.dart';
import '../data/items.dart';
import '../data/monsters.dart';
import '../data/shop.dart';
import '../data/spells.dart';
import 'hero_mech.dart';

/// Channel kinds (an action that takes time and can be interrupted).
class Channel {
  static const int none = 0;
  static const int potion = 1;
  static const int chest = 2;
  static const int runestone = 3;

  /// Back to the team base (moving, casting or taking damage cancels it).
  static const int recall = 4;
}

class Player {
  final int id;
  final String name;
  final int team;
  final HeroDef hero;
  final bool isBot;

  double x;
  double y;

  /// Facing / aim angle.
  double aim = 0;

  /// Last movement input (animations).
  double moveX = 0;
  double moveY = 0;

  double hp;
  double shield = 0;

  /// Item index per equipment category (-1 = empty).
  final List<int> equip = List.filled(Items.equipSlots, -1);

  /// Item index per consumable slot (-1 = empty).
  final List<int> consumables = List.filled(GameConfig.consumableSlots, -1);

  /// Shop: gold and inventory (ShopItems index per slot, -1 = empty).
  double gold = 0;
  final List<int> inv = List.filled(ShopItems.slots, -1);

  /// Summed inventory stats (call [refreshItems] after changing [inv]).
  final ItemStats items = ItemStats();
  double blinkCooldown = 0;
  double itemShieldCooldown = 0;

  /// Item passives (server side): Croc de minuit, Lame runique, Bâton du
  /// tourment timers.
  double openerCd = 0;
  double spellbladeTimer = 0;
  double tormentCd = 0;

  void refreshItems() {
    items.clear();
    for (final i in inv) {
      if (i >= 0) items.add(ShopItems.byIndex(i));
    }
  }

  int get itemCount => inv.where((i) => i >= 0).length;

  /// Potions carried (consumable slots in use).
  int get potionCount => consumables.where((c) => c >= 0).length;

  /// Cooldowns of basic, spell1, spell2 (index 3 unused: ultimate uses [ult]).
  final List<double> cooldowns = [0, 0, 0, 0, 0, 0];

  /// Ultimate charge 0..100.
  double ult = 0;

  /// Tick of the last hero hit that charged the ultimate (server only): an
  /// area spell hitting several heroes at once charges half on the others.
  int ultChargeTick = -1;

  /// Spell granted by an echo orb (one use), -1 = none.
  int echoSpell = -1;

  // ------------------------------------------------ own timers (predicted)
  double dashTimer = 0;
  double dashDirX = 0;
  double dashDirY = 0;
  double dashSpeed = 0;
  int dashSpell = -1;

  /// Forced displacement (blast bulb, crystal, wind rune). [knockAir]:
  /// airborne, passes over obstacles.
  double knockTimer = 0;
  double knockDirX = 0;
  double knockDirY = 0;
  double knockSpeed = 0;
  bool knockAir = false;
  double trailAcc = 0;

  double stealthTimer = 0;

  /// After breaking stealth, the next damage dealt is empowered.
  double strikeWindow = 0;

  /// Camouflage passive: seconds since the last cast / damage taken.
  double camo = 0;

  /// Team of the smoke cloud the player stands in (-1 = none).
  int smokeTeam = -1;

  double buffTimer = 0;
  int buffSpell = -1;
  double formTimer = 0;
  double barrierTimer = 0;

  double recastTimer = 0;
  int recastSlot = -1;
  double recastX = 0;
  double recastY = 0;
  int recastRef = -1;

  double chargeTime = 0;
  bool fullCharge = false;

  double castAnim = 99;
  int castSlot = -1;
  double revealTimer = 0;
  bool aiming = false;

  // ------------------------------------------------ statuses (authoritative)
  double slowTimer = 0;
  double slowAmount = 0;
  double rootTimer = 0;
  double freezeTimer = 0;
  double stunTimer = 0;
  double silenceTimer = 0;

  int burnStacks = 0;
  double burnTimer = 0;
  int burnOwner = -1;
  double burnTick = 0;
  double burnGate = 0;

  int chillStacks = 0;
  double chillTimer = 0;
  double chillImmune = 0;
  double chillGate = 0;

  double markTimer = 0;
  int markOwner = -1;
  double markStored = 0;

  int runes = 0;
  double runeGate = 0;

  /// Revealed to a team (team -> remaining seconds).
  final Map<int, double> teamReveal = {};

  // ------------------------------------------------ channel
  int channel = Channel.none;
  double channelTime = 0;
  double channelTotal = 0;
  int channelRef = -1;

  // ------------------------------------------------ life
  bool alive = true;
  bool downed = false;
  double downedTimer = 0;
  double reviveProgress = 0;
  int kills = 0;

  /// 5v5: minions last-hit (creep score), deaths and assists.
  int cs = 0;
  int deaths = 0;
  int assists = 0;

  /// 5v5 team drakes: 2 bits per element (ember, stone, abyss) and the
  /// soul (bits 6-7: 0 none, 1 + element). Shared by the whole team.
  int mobaDrakes = 0;
  int drakeStacks(int element) => (mobaDrakes >> (element * 2)) & 3;
  int get drakeSoul => (mobaDrakes >> 6) & 3;

  /// 5v5 jungler: Smite charges, recharge and cooldown left, large monsters
  /// slain (Smite grows at 8 and 20).
  int smiteCharges = 0;
  double smiteRecharge = 0;
  double smiteCd = 0;
  int smiteStacks = 0;
  bool get hasSmite => echoSpell == Spells.smite.index;

  /// 5v5 summoner spells: Flash in slot 6, the second one in the echo slot
  /// ([summoner], a spell index chosen in the champion select; Smite for
  /// the jungler). Cooldowns left, and their effects.
  int summoner = -1;
  double flashCd = 0;
  double sumCd = 0;
  double igniteTimer = 0;
  int igniteSrc = -1;
  double igniteDps = 0;
  double woundTimer = 0;
  double exhaustTimer = 0;
  double ghostTimer = 0;
  double sumHasteTimer = 0;
  double sumShield = 0;
  double sumShieldTimer = 0;
  bool get hasFlash => identical(rules, Levels.moba);

  /// 5v5 surrender vote of my team: time left (0: none), ballots, mine
  /// (-1 none, 0 no, 1 yes), cooldown before the next one.
  double voteTimer = 0;
  int voteYes = 0;
  int voteNo = 0;
  int myVote = -1;
  double voteCd = 0;

  /// 5v5: elder burn on this hero (time left, source), drake soul cooldown,
  /// abyss soul heal left.
  double elderBurn = 0;
  int elderBurnSrc = -1;
  double soulCd = 0;
  double soulHeal = 0;

  /// 5v5 position (see [MobaPosition]): 0 solo (colossus lane), 1 jungle,
  /// 2 mid, 3 duo (drake lane), 4 support; -1 none.
  int position = -1;
  double damageDealt = 0;
  int placement = 0;
  int lastHitBy = -1;
  double lastHitByTime = -99;
  double lastDamageTime = -99;
  int bushPatch = -1;

  /// Mana (spells 1 and 2 cost mana).
  double mana;

  /// Seconds left before mana/HP regeneration counts as "out of combat".
  double combatTimer = 0;

  /// Augment levels (index = [ItemDef.aug]), 0..[Items.maxAugLevel].
  final List<int> augLevels = List.filled(Items.augments.length, 0);

  /// Égide réactive internal cooldown.
  double wardCooldown = 0;

  /// Echo probe cooldown, and (client view) how long enemies still see us.
  double probeCooldown = GameConfig.probeStartCooldown;
  double spotted = 0;

  // ------------------------------------------------ progression
  double xp = 0;
  int level = 1;

  /// Ranks of spell 1, spell 2 and the ultimate (index 0..2).
  final List<int> ranks = [1, 1, 0, 1];

  /// Level rules of the mode (battle royale or 5v5).
  LevelRules rules = Levels.br;

  /// Switches to [r]'s rules and starting ranks.
  void useRules(LevelRules r) {
    rules = r;
    ranks.setAll(0, r.initialRanks);
  }

  /// Spare lives (one respawn), seconds before coming back (0 = none),
  /// and the bonus given when the spare life could not be used.
  int spareLives = 1;
  double respawnTimer = 0;

  /// After a respawn: +15% move speed for a while (comeback).
  double underdogTimer = 0;

  /// Ranged basic attacks slow the attacker briefly (no free kiting).
  double attackSlowTimer = 0;

  /// Melee basics hop to the target only once per engagement.
  double lungeCooldown = 0;

  /// Empowered basic attacks granted by an ability (see SpellDef.empowerBasic).
  double empowerTimer = 0;
  int empowerCharges = 0;
  int empowerSpell = -1;

  /// Telegraphed spell being prepared (see SpellDef.windup).
  double windupTimer = 0;
  int windupSlot = -1;
  double windupAimX = 0, windupAimY = 0;

  /// Hard CC applied while this runs lasts half as long (no stun-locks).
  double ccResistTimer = 0;

  /// Umbra: damage reduction after leaving stealth; Void Kunai hit lets the
  /// next Shadow Step land behind that target (position kept by the world).
  double veilArmorTimer = 0;
  double stepMarkTimer = 0;
  double stepMarkX = 0, stepMarkY = 0;
  int stepMarkTarget = -1;

  /// One Burn stack per Meteor Rain per target.
  double meteorBurnGate = 0;

  /// Shared healing-potion cooldown.
  double healPotionCooldown = 0;

  /// Anti-spam for team pings.
  double pingCooldown = 0;

  /// Relic choice already offered; Second souffle already spent.
  bool relicOffered = false;
  bool secondWindUsed = false;

  /// Already brought back once by an Écho de ralliement this match.
  bool rallyUsed = false;

  /// Player kills since the last death (bounty when >= 2).
  int streak = 0;

  bool has(ItemDef aug) => augLevels[aug.aug] > 0;

  /// Volley: arrows of one cast that already hit this player (max 3).
  int volleySeq = -1;
  int volleyOwner = -1;
  int volleyHits = 0;
  bool lastStand = false;

  /// Basic attack target locked at the start of the wind-up (server only):
  /// a player id, or a monster id when [basicTargetMonster]; -1 = none.
  int basicTarget = -1;
  bool basicTargetMonster = false;

  /// Spawn protection after a respawn (no damage taken; ends early on the
  /// first damage dealt).
  double spawnShieldTimer = 0;

  /// Deaths in a row without a kill or assist (devalues the kill bounty).
  int deathStreak = 0;
  /// Hunter trophy stacks (power, capped by items.trophyStacks).
  double trophyPower = 0;
  /// Torment staff burn on this player: time left, tick timer, source.
  double spellBurnTimer = 0, spellBurnTick = 0;
  int spellBurnSrc = -1;

  /// Last enemy that killed this player and when (repeat-kill farming).
  int lastKillerId = -1;
  double lastKilledAt = -1000;

  /// Dead but coming back.
  bool get respawning => !alive && respawnTimer > 0;

  /// Last ranked slot and how many times in a row (max [Levels.maxStreak]).
  int lastRankSlot = -1;
  int rankStreak = 0;

  /// Orbs collected toward the next augment choice.
  int orbs = 0;

  /// Augment choices made so far (the gauge grows with each).
  int augPicks = 0;

  /// Pending augment offer (aug indexes), empty when none.
  final List<int> augChoices = [];

  /// Epic monster team buffs (index = Monsters.epics), seconds left.
  final List<double> epicBuff = [0, 0];

  /// Drake bonuses held for the rest of the match (bit k = tier k + 1).
  int drakeTier = 0;

  bool get hasDrake => drakeTier != 0;
  bool hasDrakeTier(int tier) => drakeTier & (1 << (tier - 1)) != 0;
  double _drakeSum(List<double> v) {
    var s = 0.0;
    for (var k = 0; k < 3; k++) {
      if (drakeTier & (1 << k) != 0) s += v[k];
    }
    return s;
  }

  // ---- new heroes (sim/world_heroes.dart)
  /// Vhar's Refus de mourir: cannot drop below 1 HP while > 0.
  double undyingTimer = 0;

  /// Dombart: time left on his Résonance stacks (kept in [runes]).
  double stackTimer = 0;

  /// Timed spell shield (Dombart, Lioba): the part of [shield] that goes
  /// when [wardTimer] runs out.
  double wardShield = 0;
  double wardTimer = 0;

  /// Sumi's ink stain on this player: time left and who made it.
  double inkTimer = 0;
  int inkOwner = -1;

  Player({
    required this.id,
    required this.name,
    required this.team,
    required this.hero,
    required this.x,
    required this.y,
    this.isBot = false,
  })  : hp = hero.maxHp,
        mana = hero.maxMana;

  double get radius => hero.radius;

  int aug(ItemDef a) => augLevels[a.aug];
  double augValue(ItemDef a) => augLevels[a.aug] * a.value;
  int get augmentCount => augLevels.fold(0, (s, v) => s + v);

  double get maxHp =>
      hero.maxHp * (1 + rules.hpPerLevel * (level - 1)) * (lastStand ? 1 + GameConfig.spareLifeHp : 1) +
      augValue(Items.augVitality) +
      items.hp +
      HeroMech.bonusHp(this);

  /// Unspent skill points.
  int get skillPoints => level - 1 + rules.startRanks - (ranks[0] + ranks[1] + ranks[2] + ranks[3]);

  /// Index in [ranks] of a cast slot (1, 2, 5 spells; 3 ultimate), or -1.
  static int rankIndex(int slot) => switch (slot) { 1 => 0, 2 => 1, 3 => 2, 5 => 3, _ => -1 };

  /// Is [slot] one of the three regular spells?
  static bool isSpell(int slot) => slot == 1 || slot == 2 || slot == 5;

  /// Has the ability of [slot] been learned (basic attack and echo: always)?
  bool learned(int slot) {
    final i = rankIndex(slot);
    return i < 0 || ranks[i] > 0;
  }

  /// Rank of the ability cast from [slot] (1 if none).
  int rankOf(int slot) {
    final i = rankIndex(slot);
    return i < 0 ? 1 : ranks[i];
  }

  /// Can [slot] (1, 2, 5 or 3 = ultimate) be ranked up now?
  bool canRankUp(int slot) {
    if (skillPoints <= 0 || !_rankOpen(slot)) return false;
    if (slot == lastRankSlot && rankStreak >= rules.maxStreak) {
      // Not three times in a row, unless nothing else can be taken.
      for (final o in const [1, 2, 5, 3]) {
        if (o != slot && _rankOpen(o)) return false;
      }
    }
    return true;
  }

  bool _rankOpen(int slot) {
    final i = rankIndex(slot);
    if (i < 0) return false;
    final r = ranks[i];
    if (slot == 3) return r < rules.maxUltRank && level >= rules.ultRankLevel(r + 1);
    return r < rules.maxSpellRank && level >= rules.spellRankLevel(r + 1);
  }

  /// Spends a skill point on [slot] (call after [canRankUp]).
  void rankUp(int slot) {
    ranks[rankIndex(slot)]++;
    if (slot == lastRankSlot) {
      rankStreak++;
    } else {
      lastRankSlot = slot;
      rankStreak = 1;
    }
  }

  int get orbsNeeded => GameConfig.orbsFirstChoice + augPicks * GameConfig.orbsPerChoiceStep;

  /// Damage multiplier of the spell cast from [slot] (ranks).
  double rankMul(int slot) {
    if (isSpell(slot)) return 1 + rules.spellDamagePerRank * math.max(0, rankOf(slot) - 1);
    if (slot == 3) return 1 + rules.ultDamagePerRank * math.max(0, ranks[2] - 1);
    return 1;
  }

  /// Wild Rift: crit comes from items (and augments), up to 100 %.
  double get critChance => math.min(1.0, hero.critChance + augValue(Items.augCrit) + items.crit);
  double get maxMana => hero.maxMana + augValue(Items.augMana) + items.mana;
  double get manaRegen =>
      hero.manaRegen * (1 + aug(Items.augMana) * 0.3 + items.manaRegen) * (combatTimer > 0 ? 1 : 2);

  /// Damage taken reduction: hero + items, capped.
  double get damageReduction =>
      math.min(GameConfig.maxDamageReduction,
          hero.damageReduction + rules.resistPerLevel * (level - 1) + 0.03 * drakeStacks(1));

  /// Lifesteal from augments and items.
  /// Life steal heals from basic attacks; omnivamp from all damage.
  double get lifesteal => items.lifesteal;
  double get omnivamp => augValue(Items.augVamp) + items.omnivamp;

  double equipValue(ItemCategory c) {
    final i = equip[c.index];
    return i >= 0 ? Items.byIndex(i).value : 0;
  }

  int equipTier(ItemCategory c) {
    final i = equip[c.index];
    return i >= 0 ? Items.byIndex(i).tier : 0;
  }

  double get maxShield => equipValue(ItemCategory.armor);
  double get visionRadius {
    final v = hero.vision *
        (1 + equipValue(ItemCategory.vision) + augValue(Items.augVision));
    return blinded ? math.min(v, GameConfig.smokeVision) : v;
  }
  double get rangeMul =>
      1 + equipValue(ItemCategory.aim) + items.range + (frenzyActive ? Spells.byIndex(empowerSpell).frenzyRange : 0);

  /// ADC steroid running (Kael's Frénésie).
  bool get frenzyActive => empowerTimer > 0 && empowerSpell >= 0 && Spells.byIndex(empowerSpell).frenzyTime > 0;

  /// Bonus attack speed, Wild Rift style: level growth (hero) + items +
  /// frenzy. The basic's cooldown is the hero's base attack interval.
  double get attackSpeed =>
      hero.attackSpeedPerLevel * (level - 1) +
      items.attackSpeed +
      (frenzyActive ? Spells.byIndex(empowerSpell).frenzySpeed : 0);

  /// Attacks per second (capped at [GameConfig.maxAttackSpeed]).
  double attacksPerSecond(SpellDef basic) =>
      math.min(GameConfig.maxAttackSpeed, (1 / basic.cooldown) * (1 + attackSpeed));

  /// Basic attacks landed (Arc-tempête: every third one is empowered).
  int basicCount = 0;

  /// Guided basic hits landed (Rikko's ricochet, Kael's signature).
  int basicStreak = 0;
  /// Percentage bonuses on all damage (levels, buffs, drakes, last stand,
  /// hero mechanics, hunter trophies). Additive: no runaway snowball.
  double get _genericMul =>
      1 +
      rules.damagePerLevel * (level - 1) +
      (epicBuff[0] > 0 ? 0.12 : 0) +
      _drakeSum(GameConfig.drakeDamageBonus) +
      0.04 * drakeStacks(0) +
      (lastStand ? GameConfig.spareLifeDamage : 0) +
      HeroMech.bonusDamage(this) +
      trophyPower;

  /// Adaptive force share from chest loot and augments (grimoires, power
  /// augment): AD for a physical hero, AP for a magic one.
  double get _adaptive => equipValue(ItemCategory.power) + augValue(Items.augPower);

  /// Bonus attack damage (Wild Rift AD).
  double get bonusAd => items.ad + (hero.damageType == DamageType.physical ? _adaptive * GameConfig.adaptiveAd : 0);

  /// Ability power (Wild Rift AP), with mana-to-AP and the crown's boost.
  double get ap =>
      (items.ap + (hero.damageType == DamageType.magic ? _adaptive * GameConfig.adaptiveAp : 0) + maxMana * items.manaPower) *
      (1 + items.amplify);

  /// Damage multiplier of [s]: the generic bonuses plus its scaling, as
  /// damage + ratio x bonus AD / AP (Wild Rift), expressed on its base
  /// ([base]: the damage field it multiplies). The ratio is for the whole
  /// spell: spread over a rain's ticks, a volley's arrows, or [hits].
  double damageMulFor(SpellDef s, {bool basic = false, double? base, double hits = 1}) {
    final type = basic ? DamageType.physical : Heroes.typeOf(s);
    final b = base ?? (s.damage > 0 ? s.damage : 80.0);
    var n = hits;
    if (s.kind == SpellKind.rain && s.tick > 0) n = math.max(1.0, s.duration / s.tick);
    if (s.kind == SpellKind.volley) n = 2;
    final flat = switch (type) {
      DamageType.physical => (basic ? 1.0 : Heroes.ratioOf(s)) * bonusAd,
      DamageType.magic => Heroes.ratioOf(s) * ap,
      DamageType.pure => 0.0,
    };
    return _genericMul + flat / (b * n);
  }

  /// Damage multiplier when no spell is known (passives, items): the hero's
  /// main scaling on a typical 100-damage hit.
  double get damageMul =>
      _genericMul + (hero.damageType == DamageType.physical ? 0.8 * bonusAd : 0.6 * ap) / 100;

  /// Armor and magic resist (base + levels + items).
  double get armor => hero.armor + hero.armorPerLevel * (level - 1) + items.armor;
  double get mr => hero.mr + hero.mrPerLevel * (level - 1) + items.mr;

  /// Ability haste (Wild Rift): items, chest hourglasses and augments.
  double get abilityHaste =>
      (equipValue(ItemCategory.cooldown) + augValue(Items.augHaste)) * GameConfig.hastePerSecond + items.abilityHaste;

  /// Cooldown applied after casting [spell] from [slot].
  double cooldownFor(int slot, SpellDef spell) {
    if (slot == 0) return 1 / attacksPerSecond(spell);
    if (!isSpell(slot)) return spell.cooldown;
    var base = spell.cooldown * (1 - rules.spellCooldownPerRank * math.max(0, rankOf(slot) - 1));
    if (spell == Spells.transposition && has(Items.sigNyx)) base = math.max(1, base - 4);
    return base * 100 / (100 + abilityHaste);
  }

  /// Ultimate charge per second (100 = ready).
  double get ultRate =>
      100 /
      math.max(30,
          GameConfig.ultCooldown - augValue(Items.augUlt) - items.ultCooldown -
              rules.ultCooldownPerRank * math.max(0, ranks[2] - 1));

  /// Estimated seconds before the ultimate is ready (without dealing damage).
  double get ultSecondsLeft => ult >= 100 ? 0 : (100 - ult) / ultRate;

  /// Mana cost of [slot] (basic attacks, ultimates and echoes are free).
  double manaCost(int slot) => isSpell(slot) ? spellFor(slot).mana : 0;

  bool get transformed => formTimer > 0;
  bool get camouflaged =>
      hero.passive.kind == PassiveKind.camouflage &&
      active &&
      combatTimer <= 0 &&
      camo >= hero.passive.a;
  bool get stealthed => stealthTimer > 0 || camouflaged;

  /// Inside an enemy smoke cloud.
  bool get blinded => smokeTeam >= 0 && smokeTeam != team;
  bool get disabled => freezeTimer > 0 || stunTimer > 0 || knockTimer > 0;
  bool get canAct => alive && !downed && !disabled;
  bool get canMove => alive && !disabled && rootTimer <= 0;
  bool get active => alive && !downed;

  SpellDef spellFor(int slot) {
    if (slot == 4) return Spells.byIndex(echoSpell < 0 ? 0 : echoSpell);
    if (slot == 6) return Spells.flash;
    if (slot == 0 && transformed && hero.formBasic != null) {
      return hero.formBasic!;
    }
    return hero.spells[slot];
  }

  /// Seconds before [slot] can be used again (0 = ready).
  double cooldownLeft(int slot) {
    if (!learned(slot)) return 1;
    if (slot == 3) return ult >= 100 ? 0 : 1;
    if (slot == 4) return echoSpell < 0 ? 1 : (hasSmite ? smiteCd : sumCd);
    if (slot == 6) return hasFlash ? flashCd : 1;
    return cooldowns[slot];
  }

  double moveSpeed() {
    var s = hero.speed *
        (1 +
            equipValue(ItemCategory.speed) +
            augValue(Items.augSwift) +
            items.speed +
            (combatTimer <= 0 ? items.speedOutOfCombat : 0));
    if (hasDrake) s *= 1 + _drakeSum(GameConfig.drakeSpeedBonus);
    if (underdogTimer > 0) s *= 1 + GameConfig.underdogSpeed;
    if (attackSlowTimer > 0) s *= GameConfig.attackMoveSlow;
    // Planted during a basic attack's wind-up.
    if (windupTimer > 0 && windupSlot == 0) return 0;
    if (slowTimer > 0) s *= 1 - slowAmount;
    if (chillStacks > 0) {
      s *= 1 - chillStacks * Heroes.glacius.passive.a;
    }
    if (transformed) s *= 1 + Spells.wildForm.amount;
    if (ghostTimer > 0) s *= 1.2 + 0.3 * math.min(1.0, ghostTimer / 6);
    if (sumHasteTimer > 0) s *= 1.3;
    if (buffTimer > 0 && buffSpell >= 0) s *= 1 + Spells.byIndex(buffSpell).amount;
    if (stealthTimer > 0 && hero.passive.kind == PassiveKind.execute) s *= 1 + Spells.veil.amount;
    if (bushPatch >= 0 && hero.passive.kind == PassiveKind.sap) {
      s *= 1 + hero.passive.b;
    }
    if (downed) s *= GameConfig.downedSpeedFactor;
    if (channel == Channel.potion) s *= 0.5;
    if (barrierTimer > 0 && identical(hero, Heroes.brann)) s *= 1 - GameConfig.bulwarkSlow;
    if (chargeTime > 0) s *= 0.85;
    return s;
  }

  /// Copies every field from [o] (used by client prediction).
  void copyFrom(Player o) {
    underdogTimer = o.underdogTimer;
    attackSlowTimer = o.attackSlowTimer;
    lungeCooldown = o.lungeCooldown;
    empowerTimer = o.empowerTimer;
    empowerCharges = o.empowerCharges;
    empowerSpell = o.empowerSpell;
    windupTimer = o.windupTimer;
    windupSlot = o.windupSlot;
    windupAimX = o.windupAimX;
    windupAimY = o.windupAimY;
    ccResistTimer = o.ccResistTimer;
    veilArmorTimer = o.veilArmorTimer;
    healPotionCooldown = o.healPotionCooldown;
    stepMarkTimer = o.stepMarkTimer;
    stepMarkX = o.stepMarkX;
    stepMarkY = o.stepMarkY;
    undyingTimer = o.undyingTimer;
    stackTimer = o.stackTimer;
    wardShield = o.wardShield;
    wardTimer = o.wardTimer;
    inkTimer = o.inkTimer;
    inkOwner = o.inkOwner;
    x = o.x;
    y = o.y;
    aim = o.aim;
    moveX = o.moveX;
    moveY = o.moveY;
    hp = o.hp;
    shield = o.shield;
    equip.setAll(0, o.equip);
    consumables.setAll(0, o.consumables);
    gold = o.gold;
    inv.setAll(0, o.inv);
    refreshItems();
    blinkCooldown = o.blinkCooldown;
    itemShieldCooldown = o.itemShieldCooldown;
    cooldowns.setAll(0, o.cooldowns);
    ult = o.ult;
    mana = o.mana;
    combatTimer = o.combatTimer;
    augLevels.setAll(0, o.augLevels);
    wardCooldown = o.wardCooldown;
    probeCooldown = o.probeCooldown;
    spotted = o.spotted;
    xp = o.xp;
    level = o.level;
    rules = o.rules;
    cs = o.cs;
    deaths = o.deaths;
    assists = o.assists;
    mobaDrakes = o.mobaDrakes;
    elderBurn = o.elderBurn;
    elderBurnSrc = o.elderBurnSrc;
    soulCd = o.soulCd;
    smiteCharges = o.smiteCharges;
    smiteRecharge = o.smiteRecharge;
    smiteCd = o.smiteCd;
    smiteStacks = o.smiteStacks;
    summoner = o.summoner;
    flashCd = o.flashCd;
    sumCd = o.sumCd;
    ghostTimer = o.ghostTimer;
    sumHasteTimer = o.sumHasteTimer;
    exhaustTimer = o.exhaustTimer;
    voteTimer = o.voteTimer;
    voteYes = o.voteYes;
    voteNo = o.voteNo;
    myVote = o.myVote;
    voteCd = o.voteCd;
    igniteTimer = o.igniteTimer;
    soulHeal = o.soulHeal;
    position = o.position;
    ranks.setAll(0, o.ranks);
    lastRankSlot = o.lastRankSlot;
    spareLives = o.spareLives;
    trophyPower = o.trophyPower;
    spellBurnTimer = o.spellBurnTimer;
    spellBurnTick = o.spellBurnTick;
    spellBurnSrc = o.spellBurnSrc;
    respawnTimer = o.respawnTimer;
    lastStand = o.lastStand;
    spawnShieldTimer = o.spawnShieldTimer;
    basicTarget = o.basicTarget;
    basicTargetMonster = o.basicTargetMonster;
    deathStreak = o.deathStreak;
    lastKillerId = o.lastKillerId;
    lastKilledAt = o.lastKilledAt;
    rankStreak = o.rankStreak;
    orbs = o.orbs;
    augPicks = o.augPicks;
    augChoices
      ..clear()
      ..addAll(o.augChoices);
    epicBuff.setAll(0, o.epicBuff);
    drakeTier = o.drakeTier;
    echoSpell = o.echoSpell;
    dashTimer = o.dashTimer;
    dashDirX = o.dashDirX;
    dashDirY = o.dashDirY;
    dashSpeed = o.dashSpeed;
    dashSpell = o.dashSpell;
    knockTimer = o.knockTimer;
    knockDirX = o.knockDirX;
    knockDirY = o.knockDirY;
    knockSpeed = o.knockSpeed;
    knockAir = o.knockAir;
    stealthTimer = o.stealthTimer;
    strikeWindow = o.strikeWindow;
    camo = o.camo;
    smokeTeam = o.smokeTeam;
    buffTimer = o.buffTimer;
    buffSpell = o.buffSpell;
    formTimer = o.formTimer;
    barrierTimer = o.barrierTimer;
    recastTimer = o.recastTimer;
    recastSlot = o.recastSlot;
    recastX = o.recastX;
    recastY = o.recastY;
    recastRef = o.recastRef;
    chargeTime = o.chargeTime;
    fullCharge = o.fullCharge;
    castAnim = o.castAnim;
    castSlot = o.castSlot;
    revealTimer = o.revealTimer;
    slowTimer = o.slowTimer;
    slowAmount = o.slowAmount;
    rootTimer = o.rootTimer;
    freezeTimer = o.freezeTimer;
    stunTimer = o.stunTimer;
    silenceTimer = o.silenceTimer;
    burnStacks = o.burnStacks;
    chillStacks = o.chillStacks;
    markTimer = o.markTimer;
    markOwner = o.markOwner;
    runes = o.runes;
    channel = o.channel;
    channelTime = o.channelTime;
    channelTotal = o.channelTotal;
    channelRef = o.channelRef;
    alive = o.alive;
    downed = o.downed;
    downedTimer = o.downedTimer;
    reviveProgress = o.reviveProgress;
    kills = o.kills;
    placement = o.placement;
    bushPatch = o.bushPatch;
  }
}

enum AreaKind { blast, rain, trail, heal, trap, smoke }

/// Jungle creature.
class Monster {
  final int id;
  final MonsterDef def;

  /// Camp id (or lair id for epics).
  final int camp;
  final double homeX;
  final double homeY;
  double x;
  double y;
  double aim = 0;
  double hp;
  double maxHp;
  double damage;

  /// Player id being fought (-1 = idle).
  int target = -1;
  bool returning = false;
  double attackTimer = 0;

  /// Attack wind-up left (0 = not attacking).
  double windup = 0;

  /// Planted after a strike (no move, no turn): the window to walk around
  /// it, as on Wild Rift.
  double recover = 0;

  /// Epic special: cooldown, wind-up left, target point / angle.
  double specialTimer = 0;
  double specialWindup = 0;
  double specialX = 0;
  double specialY = 0;
  int lastHitBy = -1;
  double lastHitTime = -99;
  double hitFlash = 0;

  /// Drake tier (1..3), 0 for other monsters.
  int tier = 0;

  /// 5v5 arena: owning team of a minion or structure (-1 neutral monster),
  /// its lane (0 top, 1 mid, 2 bottom, -1 none), next lane waypoint, the
  /// structure spot (-1 for others) and the monster it fights (-1 none; a
  /// player is in [target]).
  int team = -1;
  int lane = -1;
  int waypoint = 0;
  int tower = -1;
  int targetMon = -1;

  /// Turret: consecutive hits on the same hero (damage ramp).
  int streak = 0;

  Monster({
    required this.id,
    required this.def,
    required this.camp,
    required this.homeX,
    required this.homeY,
    required double scale,
  })  : x = homeX,
        y = homeY,
        hp = def.hp * scale,
        maxHp = def.hp * scale,
        damage = def.damage * scale {
    specialTimer = def.specialCooldown * 0.6;
  }

  double get radius => def.radius;
}

/// Vesper's running double (Mirage).
class Decoy {
  final int id;
  final int owner;
  final int team;
  double x;
  double y;
  final double dirX;
  final double dirY;
  double speed;
  double remaining;
  final double hp;
  final double maxHp;

  Decoy({
    required this.id,
    required this.owner,
    required this.team,
    required this.x,
    required this.y,
    required this.dirX,
    required this.dirY,
    required this.speed,
    required this.remaining,
    required this.hp,
    required this.maxHp,
  });
}

class Projectile {
  final int id;
  final int owner;
  final int team;
  final int spell;
  double x;
  double y;
  double dirX;
  double dirY;
  double speed;
  final double radius;
  double remaining;

  /// A basic attack locked on its target: flies over walls and through
  /// other enemies, and cannot miss (server only).
  bool guided = false;

  /// Ranged basic attack locked on a target (Wild Rift style): hero id, or
  /// monster id when [homingMonster]; -1 = flies straight.
  int homing = -1;
  bool homingMonster = false;
  double traveled = 0;
  final double damage;
  final int castSeq;
  final bool pierce;

  /// Wall bounces left and done (new heroes, see SpellDef.bounces).
  late int bounces = def.bounces;
  int bounced = 0;

  /// Targets a piercing projectile may hit before stopping.
  final int maxHits;
  final Set<int> hits = {};

  /// Ability-empowered basic (spell index whose bonus applies), -1 none.
  int empower = -1;

  Projectile({
    required this.id,
    required this.owner,
    required this.team,
    required this.spell,
    required this.x,
    required this.y,
    required this.dirX,
    required this.dirY,
    required this.speed,
    required this.radius,
    required this.remaining,
    required this.damage,
    required this.castSeq,
    required this.pierce,
    this.maxHits = 1,
  });

  SpellDef get def => Spells.byIndex(spell);
}

class AreaEffect {
  final int id;
  final int owner;
  final int team;
  final int spell;
  final AreaKind kind;
  final double x;
  final double y;
  final double radius;
  double delay;
  double remaining;
  final double duration;
  double tickTimer;
  final double damage;
  final Set<int> hits = {};

  AreaEffect({
    required this.id,
    required this.owner,
    required this.team,
    required this.spell,
    required this.kind,
    required this.x,
    required this.y,
    required this.radius,
    required this.delay,
    required this.remaining,
    required this.duration,
    required this.damage,
    this.tickTimer = 0,
  });

  SpellDef get def => Spells.byIndex(spell);
}

class IceWall {
  final int id;
  final int owner;
  final int team;
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final double radius;
  double remaining;

  /// Circle centres approximating the wall (x,y pairs).
  final List<double> nodes;

  IceWall({
    required this.id,
    required this.owner,
    required this.team,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.radius,
    required this.remaining,
  }) : nodes = _nodes(x1, y1, x2, y2, radius);

  static List<double> _nodes(
      double x1, double y1, double x2, double y2, double r) {
    final dx = x2 - x1, dy = y2 - y1;
    final len = (dx * dx + dy * dy);
    final l = len <= 0 ? 0.0 : math.sqrt(len);
    final n = (l / (r * 1.4)).ceil() + 1;
    return [
      for (var i = 0; i < n; i++) ...[
        x1 + dx * i / (n - 1),
        y1 + dy * i / (n - 1),
      ]
    ];
  }

}

class TempBush {
  final int id;
  final int owner;
  final double x;
  final double y;
  final double r;
  double remaining;
  TempBush(this.id, this.owner, this.x, this.y, this.r, this.remaining);

  int get patch => 100000 + id;
}

class LootDrop {
  static const int item = 0;
  static const int echo = 1;

  /// Augment orbs (index = amount).
  static const int orb = 2;

  /// Healing fruit from a sap fruit shrub.
  static const int fruit = 3;

  /// Gold pile (index = amount).
  static const int gold = 4;

  final int id;
  final int kind;

  /// Item index (kind item) or spell index (kind echo).
  final int index;

  /// Hero index for echo orbs (visual).
  final int hero;

  /// Player whose echo this is (-1 for other loot): a teammate picking it up
  /// brings them back in team modes.
  final int owner;
  final double x;
  final double y;

  /// Écho de ralliement channel progress (s) and enemy deny progress (s).
  double rally = 0;
  double deny = 0;

  LootDrop(this.id, this.kind, this.index, this.x, this.y, {this.hero = 0, this.owner = -1});
}

/// Area revealed to a team by a seer bloom.
class RevealZone {
  final int team;
  final double x;
  final double y;
  final double r;
  double remaining;

  /// 0 seer bloom, 1 echo probe trail.
  final int kind;
  RevealZone(this.team, this.x, this.y, this.r, this.remaining, {this.kind = 0});
}

/// Echo probe wave travelling across the map.
class ProbeWave {
  final int id;
  final int team;
  final int owner;
  double x, y;
  final double dirX, dirY;
  double toNextZone = 0;
  double traveled = 0;
  ProbeWave(this.id, this.team, this.owner, this.x, this.y, this.dirX, this.dirY);
}

/// Shrinking zone state.
class ZoneState {
  int phase = 0;
  bool shrinking = false;
  double timer = 0;
  double x = 0;
  double y = 0;
  double r = 0;
  double fromX = 0;
  double fromY = 0;
  double fromR = 0;
  double toX = 0;
  double toY = 0;
  double toR = 0;

  /// Zone phases of this match (depends on the mode).
  List<ZonePhase> phases = GameConfig.zonePhases;

  double get dps {
    final i = phase.clamp(0, phases.length - 1);
    return phase == 0 && !shrinking ? phases[0].dps * 0.5 : phases[i].dps;
  }

  bool get finished => phase >= phases.length;
}
