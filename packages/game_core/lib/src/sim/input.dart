import 'dart:math' as math;

/// Input of one player for one simulation tick.
class PlayerInput {
  int seq;

  /// Movement, magnitude <= 1 (quantised to 1/127).
  double moveX;
  double moveY;

  /// Slot to cast: -1 none, 0 basic, 1, 2, 3 ultimate, 4 echo.
  int cast;

  /// Aim vector relative to the player (world units, rounded).
  double aimX;
  double aimY;

  /// Consumable slot to use, -1 none; [itemActive] = item active (blink).
  int use;
  static const int itemActive = 9;

  /// Shop: 0 none, item index + 1 buys, ShopItems.buyHeal/buyShield buy a
  /// potion, -(slot + 1) sells.
  int buy;

  /// Interact (open chest / activate echo stone).
  bool interact;

  /// Basic attack button held (charging).
  bool charging;

  /// A spell button is held: the hero faces the aim.
  bool aiming;

  /// Spend a skill point on slot 1, 2 or 3 (ultimate). -1 = none.
  int upgrade;

  /// Choose augment offer 0..2. -1 = none.
  int pick;

  /// Fire the echo probe along the aim (when no spell is cast this tick).
  bool probe;

  /// Recall: start the 3 s channel back to the team base.
  bool recall;

  /// Team ping: 0 none, 1 danger / retreat, 2 attack here, 3 on my way,
  /// 4 enemy spotted; at world position (pingX, pingY).
  int ping;
  double pingX;
  double pingY;

  PlayerInput({
    this.seq = 0,
    this.moveX = 0,
    this.moveY = 0,
    this.cast = -1,
    this.aimX = 0,
    this.aimY = 0,
    this.use = -1,
    this.interact = false,
    this.charging = false,
    this.aiming = false,
    this.upgrade = -1,
    this.pick = -1,
    this.probe = false,
    this.recall = false,
    this.ping = 0,
    this.pingX = 0,
    this.pingY = 0,
    this.buy = 0,
  });

  /// Rounds values exactly as they are transmitted, so that client
  /// prediction and server simulation see the same numbers.
  void quantize() {
    var mx = moveX, my = moveY;
    final l2 = mx * mx + my * my;
    if (l2 > 1) {
      final l = math.sqrt(l2);
      mx /= l;
      my /= l;
    }
    moveX = (mx * 127).round() / 127;
    moveY = (my * 127).round() / 127;
    aimX = aimX.roundToDouble().clamp(-32000, 32000);
    aimY = aimY.roundToDouble().clamp(-32000, 32000);
  }


  PlayerInput copy() => PlayerInput(
        seq: seq,
        moveX: moveX,
        moveY: moveY,
        cast: cast,
        aimX: aimX,
        aimY: aimY,
        use: use,
        interact: interact,
        charging: charging,
        aiming: aiming,
        upgrade: upgrade,
        pick: pick,
      );
}
