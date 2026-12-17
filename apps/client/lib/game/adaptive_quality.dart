/// Safety net for the frame rate: when the measured rate stays well below
/// the cap for a few seconds, effects are switched off step by step (the
/// existing low-quality modes); they come back once the rate has held at
/// the cap for a while. Display only: the simulation is never touched.
///
/// Level 0: everything. Level 1: no lingering ground effects nor decals
/// (VfxSystem.lowQuality). Level 2: also no ambient lights (EnvArt.lowQuality).
class AdaptiveQuality {
  static const int maxLevel = 2;

  /// Current reduction (0 = none).
  static int level = 0;

  /// A window is slow under this share of the cap, fine over [_fineShare].
  static const double _slowShare = 0.85, _fineShare = 0.95;

  /// Slow windows in a row before a step down (windows are 0.5 s).
  static const int _slowWindows = 6;

  /// Fine windows in a row before a step back up: 20 s at first, doubled
  /// (up to 2 min) each time the rate drops again soon after a recovery.
  static const int _fineWindowsMin = 40, _fineWindowsMax = 240;
  static int _fineNeeded = _fineWindowsMin;

  static int _slow = 0, _fine = 0, _warm = 0, _sinceRecover = 1 << 30;

  /// A new match: full quality again.
  static void reset() {
    level = 0;
    _slow = 0;
    _fine = 0;
    _warm = 0;
    _sinceRecover = 1 << 30;
    _fineNeeded = _fineWindowsMin;
  }

  /// Feeds one measurement window: [fps] measured against the [cap].
  static void sample(int fps, int cap) {
    if (cap <= 0) return;
    // the first seconds of a match bake sprites: not a measure
    if (_warm < 10) {
      _warm++;
      return;
    }
    if (_sinceRecover < 1 << 30) _sinceRecover++;
    if (fps < cap * _slowShare) {
      _fine = 0;
      if (++_slow >= _slowWindows && level < maxLevel) {
        level++;
        _slow = 0;
        // dropped again within a minute of a recovery: wait longer next time
        if (_sinceRecover < 120) {
          _fineNeeded = _fineNeeded * 2 > _fineWindowsMax ? _fineWindowsMax : _fineNeeded * 2;
        }
      }
    } else if (fps >= cap * _fineShare) {
      _slow = 0;
      if (level > 0 && ++_fine >= _fineNeeded) {
        level--;
        _fine = 0;
        _sinceRecover = 0;
      }
    } else {
      // in between: neither slow enough to cut nor steady enough to restore
      _slow = 0;
      _fine = 0;
    }
  }
}
