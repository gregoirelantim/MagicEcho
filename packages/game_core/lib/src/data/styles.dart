/// Visual / collision style of a static map obstacle.
/// Network order: append only.
enum ObstacleStyle {
  /// Circle collider = trunk. Canopy is purely visual.
  tree,

  /// Circle collider.
  rock,

  /// Stone column, circle collider.
  pillar,

  /// Ruin wall segment, rect collider.
  wall,

  /// Wooden crate, rect collider.
  crate,

  /// Glowing echo monolith, circle collider.
  runestone,
}
