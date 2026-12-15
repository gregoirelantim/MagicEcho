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

class InputState {
  /// Joystick, magnitude <= 1.
  double moveX = 0;
  double moveY = 0;

  /// Button currently held (-1 none).
  int heldSlot = -1;

  /// Drag vector of the held button, magnitude 0..1.
  double dragX = 0;
  double dragY = 0;

  /// Dragged beyond the dead zone: manual aim.
  bool dragging = false;

  /// Finger over the cancel zone.
  bool cancelHover = false;

  final List<QueuedCast> casts = [];
  int use = -1;
  bool interact = false;

  /// Skill-up request (slot 1, 2, 5 or 3 = ultimate), -1 none.
  int upgrade = -1;

  /// Augment card picked (0..2), -1 none.
  int pick = -1;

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

  /// Attack button released after a drag: lock [lockCandidate] (-1 clears).
  bool lockRelease = false;
  int lockCandidate = -1;

  void reset() {
    moveX = moveY = 0;
    heldSlot = -1;
    dragX = dragY = 0;
    dragging = false;
    cancelHover = false;
    casts.clear();
    use = -1;
    interact = false;
    upgrade = -1;
    pick = -1;
    panX = panY = 0;
    look = null;
  }
}
