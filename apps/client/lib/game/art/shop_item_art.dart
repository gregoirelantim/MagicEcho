import 'dart:ui';

/// Bespoke icons for shop items that have no matching item art (drawn in a
/// 100x100 box, scaled to [r]). Keyed by ShopItemDef.id.
class ShopItemArt {
  static final Map<String, void Function(Canvas c)> _painters = {};

  static bool has(String id) => _painters.containsKey(id);

  static void paint(Canvas c, Rect r, String id) {
    final f = _painters[id];
    if (f == null) return;
    c.save();
    c.translate(r.left, r.top);
    c.scale(r.width / 100, r.height / 100);
    f(c);
    c.restore();
  }
}
