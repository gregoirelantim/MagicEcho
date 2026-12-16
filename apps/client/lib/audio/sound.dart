import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:game_core/data.dart';

import '../app/settings.dart';

/// Every sound effect shipped in assets/sfx (see tools/gen_sounds.py).
abstract final class Sfx {
  static const uiClick = 'ui_click';
  static const uiSelect = 'ui_select';
  static const uiConfirm = 'ui_confirm';
  static const uiError = 'ui_error';
  static const uiMatchFound = 'ui_match_found';
  static const uiLock = 'ui_lock';
  static const uiBuy = 'ui_buy';
  static const uiInvite = 'ui_invite';
  static const uiRankUp = 'ui_rankup';
  static const countdown = 'countdown';
  static const fightStart = 'fight_start';
  static const zoneWarning = 'zone_warning';
  static const zoneShrink = 'zone_shrink';
  static const levelUp = 'level_up';
  static const augOffer = 'aug_offer';
  static const augPick = 'aug_pick';
  static const pickupItem = 'pickup_item';
  static const pickupOrb = 'pickup_orb';
  static const pickupEcho = 'pickup_echo';
  static const chestOpen = 'chest_open';
  static const potion = 'potion';
  static const heal = 'heal';
  static const shield = 'shield';
  static const kill = 'kill';
  static const death = 'death';
  static const respawn = 'respawn';
  static const victory = 'victory';
  static const defeat = 'defeat';
  static const stun = 'stun';
  static const blink = 'blink';
  static const dash = 'dash';
  static const explosion = 'explosion';
  static const meteor = 'meteor';
  static const revive = 'revive';
  static const monHit = 'mon_hit';
  static const monAttack = 'mon_attack';
  static const monRoar = 'mon_roar';
  static const monDie = 'mon_die';
  static const epicDie = 'epic_die';
  static const bulbBurst = 'bulb_burst';
  static const fruitPop = 'fruit_pop';
  static const bloomReveal = 'bloom_reveal';
  static const crystalFuse = 'crystal_fuse';
  static const crystalBoom = 'crystal_boom';
  static const windLaunch = 'wind_launch';
  static const land = 'land';
  static const ultEnemy = 'ult_enemy';
  static const ultAlly = 'ult_ally';

  /// Team pings by kind (1 danger, 2 attack, 3 on my way, 4 enemy spotted).
  static const pings = ['ping_danger', 'ping_attack', 'ping_go', 'ping_spot'];

  /// Hero elements, by hero index (fallback sounds for the first 7 heroes).
  static const elements = ['fire', 'ice', 'nature', 'shadow', 'earth', 'astral', 'glass'];

  /// Per-ability hero sounds (tools/gen_sounds2.py): `h<hero>_<slot>` for
  /// each slot below, plus impacts `h<hero>_hit` (basic attack) and
  /// `h<hero>_hit2` (spells and ultimate). Heroes past [heroCount] fall back
  /// to the element sounds.
  static const heroCount = 12;
  static const slots = ['basic', 's1', 's2', 's3', 'ult', 'form'];

  static SpellDef? spellOfSlot(HeroDef hero, int slot) => switch (slot) {
        0 => hero.basic,
        1 => hero.spell1,
        2 => hero.spell2,
        3 => hero.spell3,
        4 => hero.ultimate,
        _ => hero.formBasic,
      };

  static List<String> get heroFiles => [
        for (var h = 0; h < Heroes.all.length && h < heroCount; h++) ...[
          for (var k = 0; k < slots.length; k++)
            if (spellOfSlot(Heroes.all[h], k) != null) 'h${h}_${slots[k]}',
          'h${h}_hit',
          'h${h}_hit2',
        ],
      ];

  static List<String> get all => [
        uiClick, uiSelect, uiConfirm, uiError, uiMatchFound, uiLock, uiBuy, uiInvite, uiRankUp, //
        countdown, fightStart, zoneWarning, zoneShrink, levelUp, augOffer, augPick, pickupItem,
        pickupOrb, pickupEcho, chestOpen, potion, heal, shield, kill, death, respawn, victory, defeat,
        stun, blink, dash, explosion, meteor, revive, monHit, monAttack, monRoar, monDie, epicDie,
        bulbBurst, fruitPop, bloomReveal, crystalFuse, crystalBoom, windLaunch, land, ultEnemy, ultAlly,
        ...pings,
        for (final e in elements) ...['${e}_cast', '${e}_hit', 'ult_$e'],
        ...heroFiles,
      ];
}

/// Game audio: pooled sound effects with distance falloff, looping music
/// with cross-fades, and persisted volumes (master / music / effects).
class Sound {
  Sound._();
  static final Sound I = Sound._();

  static const _channels = 14;
  final List<AudioPlayer> _pool = [];
  final List<int> _startedAt = [];
  final Map<String, int> _lastPlayed = {};
  final Stopwatch _clock = Stopwatch()..start();
  int _frameMs = 0;
  int _frameCount = 0;
  bool _ready = false;
  bool _unlocked = !kIsWeb;

  AudioPlayer? _music;
  String? _musicName;
  String? _wantedMusic;
  double _musicGain = 0;
  Timer? _fade;

  /// Listener position (the local hero), for distance attenuation.
  double listenerX = 0, listenerY = 0;
  bool hasListener = false;

  /// Spell index -> (hero, ultimate?).
  late final List<(int, bool)> _spellElement = _buildSpellMap();

  /// Spell index -> (hero, slot index in [Sfx.slots]), or (-1, -1).
  late final List<(int, int)> _spellSlot = _buildSlotMap();

  /// sfx names present in the asset bundle (null until the manifest is read:
  /// then every known name is assumed present).
  Set<String>? _bundled;

  double get master => Settings.masterVolume;
  double get musicVolume => Settings.musicVolume;
  double get sfxVolume => Settings.sfxVolume;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      final ctx = AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.none,
        ),
        iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
      );
      await AudioPlayer.global.setAudioContext(ctx);
    } catch (_) {}
    final lowLatency = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    for (var i = 0; i < _channels; i++) {
      final p = AudioPlayer(playerId: 'sfx$i');
      try {
        await p.setReleaseMode(ReleaseMode.stop);
        if (lowLatency) await p.setPlayerMode(PlayerMode.lowLatency);
      } catch (_) {}
      _pool.add(p);
      _startedAt.add(-100000);
    }
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final names = {
        for (final a in manifest.listAssets())
          if (a.startsWith('assets/sfx/') && a.endsWith('.wav')) a.substring(11, a.length - 4),
      };
      if (names.isNotEmpty) _bundled = names;
    } catch (_) {}
    if (!kIsWeb) {
      // Copy the assets out of the bundle once, so the first play is instant.
      final files = [for (final s in Sfx.all) if (_has(s)) 'sfx/$s.wav'];
      unawaited(AudioCache.instance.loadAll(files).catchError((_) => <Uri>[]));
    }
  }

  bool _has(String name) => _bundled?.contains(name) ?? true;

  /// `h<hero>_<suffix>` when that hero has per-ability sounds and the file
  /// is bundled, else null (callers fall back to the element sounds).
  String? _heroSound(int hero, String suffix) {
    if (hero < 0 || hero >= Sfx.heroCount) return null;
    final name = 'h${hero}_$suffix';
    return _has(name) ? name : null;
  }

  /// A hero's own heavy impact (traps, mines); false when it has none.
  bool heroImpact(int hero, {double? x, double? y, double volume = 0.8}) {
    final own = _heroSound(hero, 'hit2') ?? _heroSound(hero, 'hit');
    if (own == null) return false;
    play(own, volume: volume, x: x, y: y, rate: _vary, minGapMs: 60);
    return true;
  }

  /// Browsers only allow audio after a user gesture.
  void unlock() {
    if (_unlocked) return;
    _unlocked = true;
    final w = _wantedMusic;
    if (w != null) {
      _musicName = null;
      playMusic(w);
    }
  }

  // ------------------------------------------------------------------ effects

  /// Plays [name] at full volume [volume] (0..1), or attenuated by the
  /// distance to the listener when [x]/[y] are given.
  void play(String name, {double volume = 1, double? x, double? y, double rate = 1, int minGapMs = 45}) {
    if (!_ready || !_unlocked || _pool.isEmpty) return;
    var v = volume * master * sfxVolume;
    if (x != null && y != null && hasListener) {
      final d = math.sqrt((x - listenerX) * (x - listenerX) + (y - listenerY) * (y - listenerY));
      if (d > 1500) return;
      v *= d < 380 ? 1.0 : 1.0 - (d - 380) / 1120;
    }
    if (v < 0.03) return;
    final now = _clock.elapsedMilliseconds;
    final last = _lastPlayed[name];
    if (last != null && now - last < minGapMs) return;
    // At most 5 new sounds per 30 ms burst: big fights stay readable.
    if (now - _frameMs > 30) {
      _frameMs = now;
      _frameCount = 0;
    }
    if (++_frameCount > 5) return;
    _lastPlayed[name] = now;

    // Pick the channel that has been playing the longest.
    var best = 0;
    for (var i = 1; i < _pool.length; i++) {
      if (_startedAt[i] < _startedAt[best]) best = i;
    }
    _startedAt[best] = now;
    final p = _pool[best];
    unawaited(_start(p, name, v.clamp(0.0, 1.0), rate));
  }

  Future<void> _start(AudioPlayer p, String name, double v, double rate) async {
    try {
      await p.stop();
      if (rate != 1 && !kIsWeb) await p.setPlaybackRate(rate);
      await p.play(AssetSource('sfx/$name.wav'), volume: v);
    } catch (_) {}
  }

  /// Small random pitch spread so repeated hits do not sound robotic.
  static final _rng = math.Random();
  double get _vary => 0.94 + _rng.nextDouble() * 0.12;

  (int, bool) elementOf(int spellIndex) =>
      spellIndex >= 0 && spellIndex < _spellElement.length ? _spellElement[spellIndex] : (-1, false);

  /// (hero, slot) owning a spell; slot indexes [Sfx.slots], -1 if none.
  (int, int) slotOf(int spellIndex) =>
      spellIndex >= 0 && spellIndex < _spellSlot.length ? _spellSlot[spellIndex] : (-1, -1);

  /// Cast sound for a spell: its own per-ability sound, else the element of
  /// the hero that owns it.
  void cast(int spellIndex, {double? x, double? y, bool mine = false}) {
    final vol = mine ? 0.85 : 0.6;
    final (hero, slot) = slotOf(spellIndex);
    final own = slot >= 0 ? _heroSound(hero, Sfx.slots[slot]) : null;
    if (own != null) {
      if (slot == 4) {
        play(own, volume: 1.0, x: x, y: y, minGapMs: 300);
      } else {
        // Basic attacks repeat constantly: a touch softer than spells.
        play(own, volume: slot == 0 || slot == 5 ? vol * 0.85 : vol, x: x, y: y, rate: _vary);
      }
      return;
    }
    final (el, ult) = elementOf(spellIndex);
    if (el < 0 || el >= Sfx.elements.length) {
      play(Sfx.dash, volume: vol * 0.6, x: x, y: y);
      return;
    }
    final e = Sfx.elements[el];
    if (ult) {
      play('ult_$e', volume: 1.0, x: x, y: y, minGapMs: 300);
    } else {
      play('${e}_cast', volume: vol, x: x, y: y, rate: _vary);
    }
  }

  /// Impact of a spell: the hero's light hit for basic attacks, the heavier
  /// one for spells and the ultimate.
  void hit(int spellIndex, {double? x, double? y, double volume = 0.7}) {
    final (hero, slot) = slotOf(spellIndex);
    if (slot >= 0) {
      final heavy = slot >= 1 && slot <= 4;
      final own = (heavy ? _heroSound(hero, 'hit2') : null) ?? _heroSound(hero, 'hit');
      if (own != null) {
        play(own, volume: volume, x: x, y: y, rate: _vary, minGapMs: 60);
        return;
      }
    }
    final (el, _) = elementOf(spellIndex);
    if (el < 0 || el >= Sfx.elements.length) {
      play(Sfx.monHit, volume: volume * 0.8, x: x, y: y, rate: _vary);
      return;
    }
    play('${Sfx.elements[el]}_hit', volume: volume, x: x, y: y, rate: _vary, minGapMs: 60);
  }

  /// Covers every hero (the ultimate flag drives the enemy-ult warning).
  static List<(int, bool)> _buildSpellMap() {
    final map = List<(int, bool)>.filled(Spells.all.length, (-1, false));
    for (var h = 0; h < Heroes.all.length; h++) {
      final hero = Heroes.all[h];
      for (final s in [hero.basic, hero.spell1, hero.spell2, hero.spell3, hero.formBasic]) {
        if (s != null && map[s.index].$1 < 0) map[s.index] = (h, false);
      }
      map[hero.ultimate.index] = (h, true);
    }
    return map;
  }

  static List<(int, int)> _buildSlotMap() {
    final map = List<(int, int)>.filled(Spells.all.length, (-1, -1));
    for (var h = 0; h < Heroes.all.length; h++) {
      final hero = Heroes.all[h];
      for (var k = 0; k < Sfx.slots.length; k++) {
        final s = Sfx.spellOfSlot(hero, k);
        if (s == null || s.index < 0 || s.index >= map.length) continue;
        if (k == 4 || map[s.index].$1 < 0) map[s.index] = (h, k);
      }
    }
    return map;
  }

  // -------------------------------------------------------------------- music

  /// Loops `assets/music/<name>.wav`, cross-fading from the current track.
  void playMusic(String? name) {
    _wantedMusic = name;
    if (!_ready || !_unlocked || name == _musicName) return;
    _musicName = name;
    _fadeTo(0, () async {
      final m = _music ??= AudioPlayer(playerId: 'music');
      try {
        await m.stop();
        if (name == null) return;
        await m.setReleaseMode(ReleaseMode.loop);
        await m.setVolume(0);
        await m.play(AssetSource('music/$name.wav'), volume: 0);
        _fadeTo(1, null);
      } catch (_) {}
    });
  }

  void _fadeTo(double target, Future<void> Function()? then) {
    _fade?.cancel();
    if (_music == null || (_musicGain - target).abs() < 0.01) {
      _musicGain = target;
      _applyMusicVolume();
      if (then != null) then();
      return;
    }
    _fade = Timer.periodic(const Duration(milliseconds: 40), (t) {
      final step = target > _musicGain ? 0.04 : -0.08;
      _musicGain = (_musicGain + step).clamp(0.0, 1.0);
      final done = (step > 0 && _musicGain >= target) || (step < 0 && _musicGain <= target);
      if (done) _musicGain = target;
      _applyMusicVolume();
      if (done) {
        t.cancel();
        if (then != null) then();
      }
    });
  }

  void _applyMusicVolume() {
    final m = _music;
    if (m == null) return;
    unawaited(m.setVolume((_musicGain * master * musicVolume * 0.55).clamp(0.0, 1.0)).catchError((_) {}));
  }

  /// Ducks the music (e.g. during the end-of-match fanfare).
  void duck(bool on) => _fadeTo(on ? 0.35 : 1, null);

  /// App went to background / came back.
  void pauseAll(bool paused) {
    final m = _music;
    if (m == null) return;
    unawaited((paused ? m.pause() : m.resume()).catchError((_) {}));
  }

  /// Called by the settings screen after a slider moved.
  void volumesChanged() {
    _applyMusicVolume();
    unawaited(Settings.save());
  }
}
