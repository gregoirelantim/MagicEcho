/// Raw state of the on-screen controls, written by the controls widget and
/// read by the match controller at each simulation tick.
class QueuedCast {
  final int slot;
  final bool manual;
  final double dx;
  final double dy;
  int ttl = 8;
  QueuedCast(this.slot, this.manual, this.dx, this.dy);
}

/// One ability button held by one finger.
class HeldButton {
  final int pointer;
  final int slot;

  /// Match time of the press.
  final double t0;

  /// Drag vector, magnitude 0..1.
  double dragX = 0;
  double dragY = 0;

  /// Dragged beyond the dead zone: manual aim.
  bool dragging = false;

  /// Finger over the cancel zone.
  bool cancelHover = false;

  /// Attack button only: the target picker (enemy portraits) is open, and
  /// what the finger is on: an enemy id, [pickUnlock] (the cross) or -1.
  bool pickOpen = false;
  int pickHover = -1;

  HeldButton(this.pointer, this.slot, this.t0);
}

class InputState {
  /// Cross of the target picker (clears the lock).
  static const int pickUnlock = -2;

  /// An ability held this long without aiming shows its card (Wild Rift);
  /// releasing then does not cast.
  static const double infoHold = 0.7;

  /// Joystick, magnitude <= 1.
  double moveX = 0;
  double moveY = 0;

  /// Ability buttons held, oldest first. The newest one owns the aim
  /// indicator; the basic attack fires while it is the newest.
  final List<HeldButton> held = [];

  HeldButton? get top => held.isEmpty ? null : held.last;

  /// The held attack button, if any.
  HeldButton? get attack {
    for (final h in held) {
      if (h.slot == 0) return h;
    }
    return null;
  }

  /// Slot of the newest held button (-1 none).
  int get heldSlot => top?.slot ?? -1;
  double get dragX => top?.dragX ?? 0;
  double get dragY => top?.dragY ?? 0;
  bool get dragging => top?.dragging ?? false;
  bool get cancelHover => (top?.cancelHover ?? false) || probeCancel;

  /// Echo probe dragged over the cancel zone.
  bool probeCancel = false;

  final List<QueuedCast> casts = [];
  int use = -1;
  bool interact = false;

  /// Skill-up request (slot 1, 2, 5 or 3 = ultimate), -1 none.
  int upgrade = -1;

  /// Augment card picked (0..2), -1 none.
  int pick = -1;

  /// Shop request (see PlayerInput.buy), 0 none.
  int buy = 0;

  /// Item active (Éclat de translocation) pressed.
  bool itemActive = false;

  /// Recall (back to the base) pressed.
  bool recall = false;

  /// Free camera (Wild Rift-like): screen drag offset in logical pixels,
  /// or a world point looked at through the minimap. Both reset on release.
  double panX = 0;
  double panY = 0;
  (double, double)? look;
  bool get freeCam => look != null || panX != 0 || panY != 0;

  /// Echo probe button: held / dragged (manual aim), and a fire request.
  bool probeHeld = false;
  bool probeDragging = false;
  double probeDX = 0, probeDY = 0;
  bool probeFire = false;
  bool probeManual = false;

  /// Attack button released on a portrait of the picker: lock
  /// [lockCandidate] (-1 clears).
  bool lockRelease = false;
  int lockCandidate = -1;

  /// Lock chip tapped: clear the lock.
  bool unlock = false;

  /// Team ping to send (kind 1..4, 0 none) at a world point; the ping
  /// button held (wheel open) and the option under the finger.
  int ping = 0;
  double pingX = 0, pingY = 0;
  bool pingHeld = false;
  int pingHover = 0;

  void reset() {
    moveX = moveY = 0;
    held.clear();
    probeCancel = false;
    casts.clear();
    use = -1;
    interact = false;
    upgrade = -1;
    pick = -1;
    panX = panY = 0;
    look = null;
  }
}
