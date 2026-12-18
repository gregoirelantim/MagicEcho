import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import '../game/art/icons.dart';
import '../game/art/shop_item_art.dart';
import '../game/match_controller.dart';
import 'theme.dart';

/// Shop item icons, drawn with the existing item art.
class ShopIcons {
  static const Map<String, String> _art = {
    'tome': 'grimoire_1',
    'crystal': 'aug_vitality',
    'boots': 'wind_boots',
    'glass': 'hourglass',
    'plate': 'runic_mail',
    'fang': 'aug_vamp',
    'grimoire': 'grimoire_3',
    'leech_blade': 'aug_power',
    'lynx_lens': 'astral_lens',
    'golem_heart': 'aug_regen',
    'runic_cuirass': 'aegis',
    'watcher_cloak': 'robe',
    'storm_boots': 'storm_boots',
    'golden_glass': 'golden_hourglass',
    'spring_staff': 'aug_mana',
    'hunter_trophy': 'relic_hunter',
    'second_wind': 'relic_second_wind',
    'blink_shard': 'precision_crystal',
  };
  static final Map<int, int> _cache = {};

  static int _itemFor(int shop) => _cache.putIfAbsent(shop, () {
        final id = _art[ShopItems.byIndex(shop).id];
        final i = Items.all.indexWhere((d) => d.id == id);
        return i < 0 ? 0 : i;
      });

  /// Shop item [shop] (ShopItems index); potions: [ShopItems.buyHeal] /
  /// [ShopItems.buyShield].
  static void paint(Canvas c, Rect r, int shop) {
    if (shop == ShopItems.buyHeal) return ItemIcons.paint(c, r, Items.indexOf(Items.healPotion));
    if (shop == ShopItems.buyShield) return ItemIcons.paint(c, r, Items.indexOf(Items.shieldPotion));
    if (!ShopItems.valid(shop)) return;
    final id = ShopItems.byIndex(shop).id;
    if (ShopItemArt.has(id)) return ShopItemArt.paint(c, r, id);
    ItemIcons.paint(c, r, _itemFor(shop));
  }
}

/// Long-press info card for a shop item: stats, unique effect, recipe.
void showItemInfo(BuildContext context, int item) {
  if (!ShopItems.valid(item)) return;
  final d = ShopItems.byIndex(item);
  HapticFeedback.selectionClick();
  final w = MediaQuery.of(context).size;
  final u = (math.min(w.width, w.height) / 390).clamp(0.8, 1.6);
  showDialog<void>(
    context: context,
    barrierColor: const Color(0x99000000),
    builder: (ctx) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(ctx).pop(),
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 300 * u,
            padding: EdgeInsets.all(14 * u),
            decoration: BoxDecoration(
              color: const Color(0xF0101622),
              borderRadius: BorderRadius.circular(14 * u),
              border: Border.all(color: Color(d.color).withOpacity(0.8), width: 1.5),
              boxShadow: [BoxShadow(color: Color(d.color).withOpacity(0.35), blurRadius: 18)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ShopTile(item, size: 48 * u),
                SizedBox(width: 10 * u),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: titleStyle(14 * u, color: Colors.white, spacing: 0.5)),
                    SizedBox(height: 2 * u),
                    Row(children: [
                      GoldCoin(11 * u),
                      SizedBox(width: 4 * u),
                      Text('${d.total}', style: uiStyle(11 * u, color: MagicColors.goldLight, weight: FontWeight.w700)),
                      Text(d.component ? '  ·  composant' : '  ·  objet complet',
                          style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w600)),
                    ]),
                  ]),
                ),
              ]),
              SizedBox(height: 8 * u),
              for (final l in d.statLines)
                Text(l, style: uiStyle(11.5 * u, color: MagicColors.goldLight, weight: FontWeight.w600)),
              if (d.unique.isNotEmpty) ...[
                SizedBox(height: 5 * u),
                Text(d.unique, style: uiStyle(11 * u, color: MagicColors.text, weight: FontWeight.w500, height: 1.25)),
              ],
              if (d.components.isNotEmpty) ...[
                SizedBox(height: 8 * u),
                Text('Recette : ${[for (final cp in d.components) cp.name].join(' + ')} + ${d.cost}',
                    style: uiStyle(10 * u, color: MagicColors.textDim, weight: FontWeight.w600)),
              ],
              SizedBox(height: 8 * u),
              Text('Touche pour fermer', style: capsStyle(7.5 * u, spacing: 1)),
            ]),
          ),
        ),
      ),
    ),
  );
}

/// One item tile (icon in a frame), optional price under it.
class ShopTile extends StatelessWidget {
  final int item;
  final double size;
  final bool dim;
  final bool selected;
  final bool owned;
  final String? label;
  final Color? labelColor;
  final VoidCallback? onTap;

  const ShopTile(this.item,
      {super.key,
      required this.size,
      this.dim = false,
      this.selected = false,
      this.owned = false,
      this.label,
      this.labelColor,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final completed = ShopItems.valid(item) && !ShopItems.byIndex(item).component;
    final frame = selected
        ? MagicColors.goldLight
        : owned
            ? MagicColors.success
            : (completed ? MagicColors.gold.withOpacity(0.7) : const Color(0x557F93AA));
    final tile = Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xCC0B1118),
          borderRadius: BorderRadius.circular(size * 0.16),
          border: Border.all(color: frame, width: selected ? 2.2 : 1.3),
          boxShadow: selected ? [BoxShadow(color: MagicColors.gold.withOpacity(0.45), blurRadius: 10)] : null,
        ),
        padding: EdgeInsets.all(size * 0.08),
        child: Opacity(
          opacity: dim ? 0.45 : 1,
          child: CustomPaint(painter: _IconPainter(item)),
        ),
      ),
      if (label != null)
        Padding(
          padding: EdgeInsets.only(top: size * 0.05),
          child: Text(label!,
              style: uiStyle(size * 0.25, weight: FontWeight.w700, color: labelColor ?? MagicColors.goldLight)),
        ),
    ]);
    return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: ShopItems.valid(item) ? () => showItemInfo(context, item) : null,
        child: tile);
  }
}

class _IconPainter extends CustomPainter {
  final int item;
  _IconPainter(this.item);

  @override
  void paint(Canvas canvas, Size size) => ShopIcons.paint(canvas, Offset.zero & size, item);

  @override
  bool shouldRepaint(covariant _IconPainter old) => old.item != item;
}

/// Gold coin glyph.
class GoldCoin extends StatelessWidget {
  final double size;
  const GoldCoin(this.size, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
              center: Alignment(-0.3, -0.35), colors: [Color(0xFFFFF0B0), Color(0xFFE2A93A), Color(0xFF8A5A14)]),
          border: Border.all(color: const Color(0xFF5A3A0A), width: size * 0.08),
        ),
      );
}

String goldText(double g) {
  final v = g.floor();
  return v >= 1000 ? '${v ~/ 1000} ${(v % 1000).toString().padLeft(3, '0')}' : '$v';
}

/// In-match shop HUD (left side): gold, quick buy of the next build item,
/// and the button that opens the full shop.
/// Waiting to respawn: the shop stays open (like Wild Rift at the fountain).
bool _respawning(MatchController c) => (c.session.latest?.self?.respawnTimer ?? 0) > 0;

class ShopHud extends StatefulWidget {
  /// Centre and radius of the quick-buy tile (tutorial highlight).
  static (Offset, double) quickBuy(Size size) {
    final u = (size.height / 400).clamp(0.75, 1.5);
    final x = Settings.leftHanded ? size.width - 33 * u - inset : 33 * u + inset;
    return (Offset(x, 121 * u), 28 * u);
  }

  /// Horizontal safe-area inset on the shop side (iPhone camera cutout in
  /// landscape), refreshed by the widget.
  static double inset = 0;

  final MatchController controller;
  const ShopHud({super.key, required this.controller});

  @override
  State<ShopHud> createState() => _ShopHudState();
}

class _ShopHudState extends State<ShopHud> with SingleTickerProviderStateMixin {
  MatchController get c => widget.controller;
  String _sig = '';
  bool _open = false;
  // Runs only while the quick-buy glow shows (a running controller asks
  // for a frame at every vsync, whatever the game's frame cap).
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    c.frame.addListener(_tick);
    // Captures: ?shop=1 opens the full shop.
    if (kIsWeb && Uri.base.queryParameters.containsKey('shop')) _open = true;
  }

  @override
  void dispose() {
    c.frame.removeListener(_tick);
    _pulse.dispose();
    super.dispose();
  }

  double _autoAt = -10;

  void _tick() {
    final me = c.me;
    final next = _next();
    // Achat auto: the next build step as soon as it is affordable (and the
    // shop is usable: out of combat or while waiting to respawn).
    if (Settings.autoBuy && next != null && c.tutorial == null && c.time - _autoAt > 1.2) {
      final alive = c.session.alive || _respawning(c);
      if (alive && _canShop && me.gold >= ShopItems.costFor(next, me.inv) && ShopItems.canHold(next, me.inv)) {
        _autoAt = c.time;
        _buy(next.index + 1);
      }
    }
    final sig = '${me.gold ~/ 10}|${me.inv.join(',')}|${me.combatTimer > 0 && !c.session.inOwnBase}|${c.session.alive}|${next?.index}|'
        '${me.downed}|${me.potionCount}';
    if (sig != _sig) {
      _sig = sig;
      setState(() {});
    }
  }

  ShopItemDef? _next() {
    final me = c.me;
    return ShopItems.nextFor(Settings.buildFor(me.hero.index), me.inv, me.gold);
  }

  bool get _canShop {
    final me = c.me;
    // 5v5 (Wild Rift): only in the fountain, or while dead.
    if (c.mode == GameMode.moba) return _respawning(c) || (c.session.alive && c.session.inOwnBase);
    return _respawning(c) || (c.session.alive && !me.downed && (me.combatTimer <= 0 || c.session.inOwnBase));
  }

  void _buy(int code) {
    c.input.buy = code;
    Sound.I.play(Sfx.uiBuy);
    if (Settings.haptics) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    if (c.tutorial != null && !c.tutorial!.shopUnlocked) return const SizedBox.shrink();
    final size = MediaQuery.of(context).size;
    final u = (size.height / 400).clamp(0.75, 1.5);
    final me = c.me;
    final alive = c.session.alive || _respawning(c);
    final next = _next();
    final cost = next == null ? 0 : ShopItems.costFor(next, me.inv);
    final ready = next != null && alive && _canShop && me.gold >= cost && ShopItems.canHold(next, me.inv);
    if (ready && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!ready && _pulse.isAnimating) {
      _pulse.stop();
    }
    // keep clear of the camera cutout: safe-area inset on the shop side
    final vp = MediaQuery.of(context).viewPadding;
    ShopHud.inset = math.min(Settings.leftHanded ? vp.right : vp.left, 64.0);
    final left = Settings.leftHanded ? null : 8 * u + ShopHud.inset;
    final right = Settings.leftHanded ? 8 * u + ShopHud.inset : null;
    return Stack(children: [
      if (alive)
        Positioned(
          left: left,
          right: right,
          top: 96 * u,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Quick buy: the next item of the build.
            if (next != null)
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, child) => Container(
                  decoration: ready
                      ? BoxDecoration(borderRadius: BorderRadius.circular(10 * u), boxShadow: [
                          BoxShadow(
                              color: MagicColors.gold.withOpacity(0.25 + 0.35 * _pulse.value),
                              blurRadius: 10 + 8 * _pulse.value)
                        ])
                      : null,
                  child: child,
                ),
                child: ShopTile(next.index,
                    size: 50 * u,
                    dim: !ready,
                    label: '$cost',
                    labelColor: ready ? MagicColors.goldLight : MagicColors.textDim,
                    onTap: ready ? () => _buy(next.index + 1) : () => setState(() => _open = true)),
              ),
            SizedBox(height: 6 * u),
            // Bag: the full shop, and the gold.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Sound.I.play(Sfx.uiClick);
                setState(() => _open = true);
              },
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 7 * u, vertical: 5 * u),
                decoration: BoxDecoration(
                  color: const Color(0xCC0B1118),
                  borderRadius: BorderRadius.circular(8 * u),
                  border: Border.all(color: MagicColors.gold.withOpacity(0.6)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.shopping_bag_rounded, size: 15 * u, color: MagicColors.goldLight),
                  SizedBox(width: 4 * u),
                  GoldCoin(10 * u),
                  SizedBox(width: 3 * u),
                  Text(goldText(me.gold), style: uiStyle(12 * u, weight: FontWeight.w700, color: MagicColors.goldLight)),
                ]),
              ),
            ),
            if (!_canShop && alive)
              Padding(
                padding: EdgeInsets.only(top: 3 * u),
                child: Text(c.mode == GameMode.moba ? 'À LA BASE' : 'EN COMBAT',
                    style: capsStyle(7 * u, color: MagicColors.danger, spacing: 1)),
              ),
          ]),
        ),
      if (_open)
        Positioned.fill(
          child: ShopPanel(controller: c, onClose: () => setState(() => _open = false), onBuy: _buy),
        ),
    ]);
  }
}

/// Full shop (Wild Rift style): build, completed items, components,
/// potions; details and recipe of the selected item; selling.
class ShopPanel extends StatefulWidget {
  final MatchController controller;
  final VoidCallback onClose;
  final void Function(int code) onBuy;
  const ShopPanel({super.key, required this.controller, required this.onClose, required this.onBuy});

  @override
  State<ShopPanel> createState() => _ShopPanelState();
}

class _ShopPanelState extends State<ShopPanel> {
  MatchController get c => widget.controller;

  /// Selected: shop item index, potion code, or -(slot + 1) for an owned
  /// inventory slot.
  int _sel = 0;
  bool _inv = false;

  @override
  void initState() {
    super.initState();
    final next = ShopItems.nextFor(Settings.buildFor(c.me.hero.index), c.me.inv, c.me.gold);
    _sel = next?.index ?? ShopItems.grimoire.index;
    c.frame.addListener(_tick);
  }

  String _sig = '';

  void _tick() {
    final me = c.me;
    final sig = '${me.gold.floor()}|${me.inv.join(',')}|${me.combatTimer > 0 && !c.session.inOwnBase}|${me.potionCount}|${c.session.alive}';
    if (sig != _sig) {
      _sig = sig;
      setState(() {});
    }
    if (!c.session.alive && !_respawning(c)) widget.onClose();
  }

  @override
  void dispose() {
    c.frame.removeListener(_tick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final u = (size.height / 400).clamp(0.75, 1.5);
    final me = c.me;
    final build = Settings.buildFor(me.hero.index);
    final moba = c.mode == GameMode.moba;
    final canShop = _respawning(c) ||
        (moba ? c.session.inOwnBase : (!me.downed && (me.combatTimer <= 0 || c.session.inOwnBase)));
    final t = 34 * u;

    Widget section(String title, List<Widget> tiles) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: capsStyle(8.5 * u, spacing: 1.5)),
          SizedBox(height: 4 * u),
          Wrap(spacing: 6 * u, runSpacing: 6 * u, children: tiles),
          SizedBox(height: 8 * u),
        ]);

    Widget tile(int i) {
      final d = ShopItems.byIndex(i);
      final owned = me.inv.contains(i);
      final cost = ShopItems.costFor(d, me.inv);
      return ShopTile(i,
          size: t,
          selected: !_inv && _sel == i,
          owned: owned,
          dim: !owned && cost > me.gold,
          label: owned ? 'OK' : '$cost',
          labelColor: owned ? MagicColors.success : (cost <= me.gold ? MagicColors.goldLight : MagicColors.textDim),
          onTap: () => setState(() {
                _sel = i;
                _inv = false;
              }));
    }


    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Container(
        color: const Color(0xB0000000),
        padding: EdgeInsets.fromLTRB(16 * u, 10 * u, 16 * u, 10 * u),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [MagicColors.panelTop, MagicColors.panelBottom]),
            borderRadius: BorderRadius.circular(12 * u),
            border: Border.all(color: MagicColors.line),
          ),
          padding: EdgeInsets.all(12 * u),
          child: Column(children: [
            Row(children: [
              Text('BOUTIQUE', style: titleStyle(16 * u, color: MagicColors.goldLight)),
              SizedBox(width: 14 * u),
              GoldCoin(13 * u),
              SizedBox(width: 4 * u),
              Text(goldText(me.gold), style: uiStyle(15 * u, weight: FontWeight.w700, color: MagicColors.goldLight)),
              SizedBox(width: 12 * u),
              if (!canShop)
                Text(moba ? 'Achat possible à la base ou en attendant la réapparition' : 'En combat : achat impossible (4 s sans dégâts)',
                    style: uiStyle(10.5 * u, color: MagicColors.danger, weight: FontWeight.w600)),
              const Spacer(),
              GestureDetector(
                onTap: widget.onClose,
                child: Container(
                  padding: EdgeInsets.all(6 * u),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: MagicColors.line)),
                  child: Icon(Icons.close_rounded, size: 18 * u, color: MagicColors.text),
                ),
              ),
            ]),
            SizedBox(height: 8 * u),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      section('BUILD CONSEILLÉ (modifiable avant la partie, onglet BUILD)', [for (final i in build) tile(i)]),
                      for (final (role, title) in ItemRole.sections)
                        section(title, [
                          for (final d in ShopItems.completed)
                            if (d.roles & role != 0) tile(d.index),
                        ]),
                      section('COMPOSANTS', [
                        for (final d in ShopItems.all)
                          if (d.component) tile(d.index),
                      ]),
                    ]),
                  ),
                ),
                SizedBox(width: 12 * u),
                Expanded(flex: 2, child: _details(me, u, canShop)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// Wild Rift style stat sheet of the local hero.
  Widget _stats(Player me, double u) {
    final basic = me.hero.basic;
    final stats = <(String, String)>[
      ('Dégâts d\'attaque', '${(basic.damage + me.bonusAd).round()}'),
      ('Puissance', '${me.ap.round()}'),
      ('Armure', '${me.armor.round()}'),
      ('Résist. magique', '${me.mr.round()}'),
      ('Vit. d\'attaque', me.attacksPerSecond(basic).toStringAsFixed(2)),
      ('Accélération', '${me.abilityHaste.round()}'),
      ('Critique', '${(me.critChance * 100).round()} %'),
      ('Vol de vie', '${((me.lifesteal + me.omnivamp) * 100).round()} %'),
    ];
    final style = uiStyle(9.5 * u, color: MagicColors.textDim, weight: FontWeight.w500);
    final value = uiStyle(9.5 * u, color: Colors.white, weight: FontWeight.w700);
    Widget cell((String, String) s) => SizedBox(
          width: 110 * u,
          child: Row(children: [
            Expanded(child: Text(s.$1, style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
            Text(s.$2, style: value),
            SizedBox(width: 8 * u),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('STATS', style: capsStyle(8 * u, spacing: 1.5)),
      SizedBox(height: 3 * u),
      Wrap(runSpacing: 1 * u, children: [for (final s in stats) cell(s)]),
    ]);
  }

  Widget _details(Player me, double u, bool canShop) {
    final inv = Row(children: [
      for (var s = 0; s < ShopItems.slots; s++)
        Padding(
          padding: EdgeInsets.only(right: 5 * u),
          child: me.inv[s] >= 0
              ? ShopTile(me.inv[s],
                  size: 30 * u,
                  selected: _inv && _sel == s,
                  onTap: () => setState(() {
                        _sel = s;
                        _inv = true;
                      }))
              : Container(
                  width: 30 * u,
                  height: 30 * u,
                  decoration: BoxDecoration(
                    color: const Color(0x660B1118),
                    borderRadius: BorderRadius.circular(5 * u),
                    border: Border.all(color: const Color(0x337F93AA)),
                  ),
                ),
        ),
    ]);

    String name;
    List<String> lines;
    String unique = '';
    List<int> recipe = const [];
    int price;
    bool can;
    String action;
    int code;
    if (_inv) {
      final d = ShopItems.byIndex(me.inv[_sel.clamp(0, ShopItems.slots - 1)]);
      name = d.name;
      lines = d.statLines;
      unique = d.unique;
      price = (d.total * ShopItems.sellRefund).round();
      can = me.inv[_sel] >= 0;
      action = 'VENDRE  +$price';
      code = -(_sel + 1);
    } else if (_sel == ShopItems.buyHeal || _sel == ShopItems.buyShield) {
      final heal = _sel == ShopItems.buyHeal;
      final def = heal ? Items.healPotion : Items.shieldPotion;
      name = def.name;
      lines = [def.description, 'Au plus ${ShopItems.maxPotions} potions sur toi.'];
      price = heal ? ShopItems.healPotionCost : ShopItems.shieldPotionCost;
      can = canShop && me.gold >= price && me.potionCount < ShopItems.maxPotions && me.consumables.contains(-1);
      action = 'ACHETER  $price';
      code = _sel;
    } else {
      final d = ShopItems.byIndex(_sel);
      name = d.name;
      lines = d.statLines;
      unique = d.unique;
      recipe = [for (final cp in d.components) cp.index];
      price = ShopItems.costFor(d, me.inv);
      final owned = me.inv.contains(d.index) && !d.component;
      can = canShop && !owned && me.gold >= price && ShopItems.canHold(d, me.inv);
      action = owned
          ? 'DÉJÀ ACHETÉ'
          : !ShopItems.canHold(d, me.inv)
              ? 'INVENTAIRE PLEIN'
              : 'ACHETER  $price';
      code = d.index + 1;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        ShopTile(_inv ? me.inv[_sel] : _sel, size: 42 * u),
        SizedBox(width: 10 * u),
        Expanded(
          child: Text(name, style: titleStyle(13 * u, color: Colors.white, spacing: 0.5)),
        ),
      ]),
      SizedBox(height: 6 * u),
      for (final l in lines)
        Text(l, style: uiStyle(11 * u, color: MagicColors.goldLight, weight: FontWeight.w600)),
      if (unique.isNotEmpty) ...[
        SizedBox(height: 3 * u),
        Text(unique, style: uiStyle(10.5 * u, color: MagicColors.text, weight: FontWeight.w500, height: 1.2)),
      ],
      if (recipe.isNotEmpty) ...[
        SizedBox(height: 6 * u),
        Row(children: [
          Text('RECETTE ', style: capsStyle(8 * u, spacing: 1)),
          for (final r in recipe)
            Padding(
              padding: EdgeInsets.only(right: 4 * u),
              child: ShopTile(r, size: 22 * u, owned: me.inv.contains(r)),
            ),
          Text('+ ${ShopItems.byIndex(_sel).cost}', style: uiStyle(10 * u, color: MagicColors.textDim)),
        ]),
      ],
      ]))),
      SizedBox(height: 6 * u),
      _stats(me, u),
      SizedBox(height: 6 * u),
      Text('INVENTAIRE', style: capsStyle(8 * u, spacing: 1.5)),
      SizedBox(height: 4 * u),
      inv,
      SizedBox(height: 8 * u),
      GestureDetector(
        onTap: can
            ? () {
                widget.onBuy(code);
                if (_inv) setState(() => _inv = false);
              }
            : () => Sound.I.play(Sfx.uiError),
        child: Container(
          height: 34 * u,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8 * u),
            gradient: can
                ? const LinearGradient(colors: [Color(0xFFE9C46A), Color(0xFFB8862E)])
                : const LinearGradient(colors: [Color(0xFF2A2F3A), Color(0xFF1C2028)]),
            border: Border.all(color: can ? MagicColors.goldLight : MagicColors.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (action.startsWith('ACHETER')) ...[GoldCoin(12 * u), SizedBox(width: 6 * u)],
            Text(action,
                style: uiStyle(13 * u,
                    weight: FontWeight.w700, color: can ? const Color(0xFF2A1A05) : MagicColors.textDim, spacing: 1)),
          ]),
        ),
      ),
    ]);
  }
}

/// Lobby: edit a hero's build ([ShopItems.slots] completed items, in order).
class BuildEditor extends StatefulWidget {
  final int hero;
  final double u;
  const BuildEditor({super.key, required this.hero, required this.u});

  @override
  State<BuildEditor> createState() => _BuildEditorState();
}

class _BuildEditorState extends State<BuildEditor> {
  int _slot = -1;

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Build style chip (Explosif, Contrôle...): fills the build.
  Widget _presetChip(int k, String name, List<int> build, double u) {
    final pb = ShopItems.presetBuild(widget.hero, k);
    final on = _same(pb, build);
    return GestureDetector(
      onTap: () {
        Sound.I.play(Sfx.uiConfirm);
        setState(() {
          Settings.setBuild(widget.hero, k == 0 ? null : pb);
          _slot = -1;
        });
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 9 * u, vertical: 4 * u),
        decoration: BoxDecoration(
          color: on ? MagicColors.gold.withOpacity(0.18) : const Color(0x22000000),
          borderRadius: BorderRadius.circular(20 * u),
          border: Border.all(color: on ? MagicColors.gold : MagicColors.line),
        ),
        child: Text(name.toUpperCase(),
            style: capsStyle(8.5 * u, color: on ? MagicColors.goldLight : MagicColors.textDim, spacing: 1)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final build = List.of(Settings.buildFor(widget.hero));
    final custom = Settings.builds.containsKey(Heroes.byIndex(widget.hero).id);
    final presets = ShopItems.presetsFor(widget.hero);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6 * u, runSpacing: 4 * u, children: [
        for (var k = 0; k < presets.length; k++) _presetChip(k, presets[k].$1, build, u),
      ]),
      SizedBox(height: 6 * u),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Sound.I.play(Sfx.uiSelect);
          setState(() => Settings.autoBuy = !Settings.autoBuy);
          Settings.save();
        },
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 16 * u,
            height: 16 * u,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Settings.autoBuy ? MagicColors.gold : const Color(0x22000000),
              borderRadius: BorderRadius.circular(4 * u),
              border: Border.all(color: Settings.autoBuy ? MagicColors.goldLight : MagicColors.line, width: 1.3),
            ),
            child: Settings.autoBuy ? Icon(Icons.check, size: 12 * u, color: const Color(0xFF1A1206)) : null,
          ),
          SizedBox(width: 7 * u),
          Text('ACHAT AUTO', style: capsStyle(8.5 * u, color: Settings.autoBuy ? MagicColors.goldLight : MagicColors.textDim, spacing: 1)),
          SizedBox(width: 6 * u),
          Text('achète le prochain objet dès que tu as l\'or',
              style: uiStyle(9.5 * u, color: MagicColors.textDim, weight: FontWeight.w500)),
        ]),
      ),
      SizedBox(height: 6 * u),
      Row(children: [
        Expanded(
          child: Text(
              _slot < 0
                  ? 'En partie, le bouton d\'achat rapide (à gauche) propose ces objets dans l\'ordre. Touche un objet pour le changer.'
                  : 'Choisis l\'objet n°${_slot + 1} :',
              style: uiStyle(10.5 * u, color: MagicColors.textDim, weight: FontWeight.w500, height: 1.25)),
        ),
        if (custom)
          GestureDetector(
            onTap: () => setState(() {
              Settings.setBuild(widget.hero, null);
              _slot = -1;
            }),
            child: Padding(
              padding: EdgeInsets.only(left: 8 * u),
              child: Text('PAR DÉFAUT', style: capsStyle(8.5 * u, color: MagicColors.gold, spacing: 1)),
            ),
          ),
      ]),
      SizedBox(height: 6 * u),
      Row(children: [
        for (var s = 0; s < build.length; s++)
          Padding(
            padding: EdgeInsets.only(right: 6 * u),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ShopTile(build[s],
                  size: 36 * u,
                  selected: _slot == s,
                  onTap: () {
                    Sound.I.play(Sfx.uiSelect);
                    setState(() => _slot = _slot == s ? -1 : s);
                  }),
              SizedBox(height: 2 * u),
              Text('${s + 1}', style: capsStyle(8 * u, spacing: 0)),
            ]),
          ),
      ]),
      if (_slot >= 0) ...[
        SizedBox(height: 6 * u),
        for (final (role, title) in ItemRole.sections) ...[
          Text(title, style: capsStyle(7.5 * u, spacing: 1.2)),
          SizedBox(height: 3 * u),
          Wrap(spacing: 5 * u, runSpacing: 5 * u, children: [
            for (final d in ShopItems.completed)
              if (d.roles & role != 0)
                ShopTile(d.index,
                size: 30 * u,
                dim: build.contains(d.index) && build[_slot] != d.index,
                selected: build[_slot] == d.index,
                onTap: () {
                  final b = List.of(build);
                  final k = b.indexOf(d.index);
                  if (k >= 0) b[k] = b[_slot]; // swap when already in the build
                  b[_slot] = d.index;
                  Settings.setBuild(widget.hero, b);
                  Sound.I.play(Sfx.uiConfirm);
                  setState(() => _slot = -1);
                }),
          ]),
          SizedBox(height: 5 * u),
        ],
      ] else ...[
        SizedBox(height: 6 * u),
        Text(
            [
              for (final i in build) ShopItems.byIndex(i).name,
            ].join('  ›  '),
            style: uiStyle(10 * u, color: MagicColors.goldLight, weight: FontWeight.w600)),
      ],
      SizedBox(height: math.max(0, 2 * u)),
    ]);
  }
}
