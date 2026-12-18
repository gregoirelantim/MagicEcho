import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/settings.dart';
import '../audio/sound.dart';
import 'glyphs.dart';

/// Dark-fantasy palette: deep navy and black, aged gold, violet and teal
/// arcane accents.
class MagicColors {
  static const bgDeep = Color(0xFF05070C);
  static const bgNavy = Color(0xFF0A1020);
  static const bgPanel = Color(0xE60C1220);
  static const panelTop = Color(0xF0141C2E);
  static const panelBottom = Color(0xF2090D17);
  static const violet = Color(0xFF8E6BD8);
  static const violetDeep = Color(0xFF2B1F4E);
  static const cyan = Color(0xFF58B9B0);
  static const teal = cyan;
  static const tealDeep = Color(0xFF0E3434);
  static const gold = Color(0xFFD7B26A);
  static const goldLight = Color(0xFFF3DFA6);
  static const goldDark = Color(0xFF8A6A32);
  static const goldDeep = Color(0xFF3E2E12);
  static const line = Color(0x40D2B06C);
  static const lineSoft = Color(0x22D2B06C);
  static const text = Color(0xFFECE6D6);
  static const textDim = Color(0xFF9C9686);
  static const textFaint = Color(0xFF68645A);
  static const danger = Color(0xFFE0705E);
  static const success = Color(0xFF7ED3A2);
}

/// Title font (engraved serif) and UI font (condensed sans).
const kTitleFont = 'Cinzel';
const kUiFont = 'Barlow';

TextStyle titleStyle(double size, {Color color = MagicColors.text, double spacing = 2, bool bold = true}) => TextStyle(
      fontFamily: kTitleFont,
      fontSize: size,
      color: color,
      letterSpacing: spacing,
      height: 1.05,
      fontVariations: [FontVariation('wght', bold ? 700 : 500)],
    );

/// UI text (Barlow Condensed: real weights 500, 600 and 700 only).
TextStyle uiStyle(
  double size, {
  FontWeight weight = FontWeight.w600,
  Color color = MagicColors.text,
  double spacing = 0.3,
  double? height,
  List<Shadow>? shadows,
}) =>
    TextStyle(
      fontFamily: kUiFont,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: height,
      shadows: shadows,
    );

/// Small spaced capitals (labels, kickers).
TextStyle capsStyle(double size,
        {Color color = MagicColors.textDim, double spacing = 2, FontWeight weight = FontWeight.w700}) =>
    uiStyle(size, weight: weight, color: color, spacing: spacing, height: 1.1);

ThemeData magicTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: kUiFont,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(3),
        borderSide: BorderSide(color: c, width: w),
      );
  return base.copyWith(
    scaffoldBackgroundColor: MagicColors.bgDeep,
    colorScheme: const ColorScheme.dark(
      primary: MagicColors.gold,
      secondary: MagicColors.cyan,
      surface: Color(0xFF0E1422),
      error: MagicColors.danger,
    ),
    textTheme: base.textTheme.apply(
      fontFamily: kUiFont,
      bodyColor: MagicColors.text,
      displayColor: MagicColors.text,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dialogTheme: const DialogTheme(
      backgroundColor: Color(0xFF0E1422),
      shape: BeveledRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        side: BorderSide(color: MagicColors.line),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: const Color(0xF20A0F1A),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: MagicColors.line),
      ),
      textStyle: uiStyle(12, color: MagicColors.text),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: MagicColors.gold,
      selectionColor: Color(0x55D7B26A),
      selectionHandleColor: MagicColors.gold,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: MagicColors.gold),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: MagicColors.gold,
        textStyle: capsStyle(12, color: MagicColors.gold, spacing: 1.6),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xCC070A12),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      labelStyle: uiStyle(13, color: MagicColors.textDim, weight: FontWeight.w500),
      floatingLabelStyle: uiStyle(13, color: MagicColors.gold, weight: FontWeight.w600),
      hintStyle: uiStyle(13, color: MagicColors.textFaint, weight: FontWeight.w500),
      prefixIconColor: MagicColors.goldDark,
      suffixIconColor: MagicColors.textDim,
      border: border(const Color(0x33D2B06C)),
      enabledBorder: border(const Color(0x33D2B06C)),
      focusedBorder: border(MagicColors.gold, 1.2),
      errorBorder: border(MagicColors.danger),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Fade + slight zoom page transition.
Route<T> magicRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 1.035, end: 1.0).animate(c), child: child),
        );
      },
    );

// =============================================================================
// Tap feedback

/// Scales down slightly and brightens while pressed.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final HitTestBehavior behavior;

  /// Sound played on tap (null = silent).
  final String? sound;
  const Pressable(
      {super.key,
      required this.child,
      this.onTap,
      this.scale = 0.965,
      this.behavior = HitTestBehavior.opaque,
      this.sound = Sfx.uiClick});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTapUp: enabled
          ? (_) {
              _set(false);
              if (widget.sound != null) Sound.I.play(widget.sound!);
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 70 : 160),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? 0.85 : 1,
          duration: const Duration(milliseconds: 90),
          child: widget.child,
        ),
      ),
    );
  }
}

// =============================================================================
// Buttons

/// Chamfered metal button: aged gold (primary) or dark steel (secondary).
class MagicButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool secondary;
  final IconData? icon;
  final Glyph? glyph;
  final double height;
  final bool enabled;
  final Widget? trailing;
  final String? sound;

  const MagicButton({
    super.key,
    required this.label,
    required this.onTap,
    this.secondary = false,
    this.icon,
    this.glyph,
    this.height = 46,
    this.enabled = true,
    this.trailing,
    this.sound = Sfx.uiClick,
  });

  @override
  Widget build(BuildContext context) {
    final fg = !enabled
        ? MagicColors.textFaint
        : secondary
            ? MagicColors.goldLight
            : const Color(0xFF1C1408);
    final fs = (height * 0.36).clamp(11.0, 20.0);
    return Pressable(
      onTap: enabled ? onTap : null,
      sound: sound,
      child: CustomPaint(
        painter: _ButtonPainter(secondary: secondary || !enabled, enabled: enabled),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 0.5),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (glyph != null) ...[
                GlyphIcon(glyph!, size: height * 0.42, color: fg),
                SizedBox(width: height * 0.16),
              ] else if (icon != null) ...[
                Icon(icon, color: fg, size: height * 0.42),
                SizedBox(width: height * 0.16),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uiStyle(fs, weight: FontWeight.w700, color: fg, spacing: fs * 0.14),
                ),
              ),
              if (trailing != null) ...[SizedBox(width: height * 0.16), trailing!],
            ]),
          ),
        ),
      ),
    );
  }
}

Path chamferPath(Rect r, double cut) => Path()
  ..moveTo(r.left + cut, r.top)
  ..lineTo(r.right - cut, r.top)
  ..lineTo(r.right, r.top + cut)
  ..lineTo(r.right, r.bottom - cut)
  ..lineTo(r.right - cut, r.bottom)
  ..lineTo(r.left + cut, r.bottom)
  ..lineTo(r.left, r.bottom - cut)
  ..lineTo(r.left, r.top + cut)
  ..close();

class _ButtonPainter extends CustomPainter {
  final bool secondary, enabled;
  _ButtonPainter({required this.secondary, required this.enabled});

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final cut = math.min(size.height * 0.24, 11.0);
    final outer = chamferPath(r, cut);
    if (!secondary) {
      canvas.drawPath(
          outer.shift(const Offset(0, 3)),
          Paint()
            ..color = const Color(0x66000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    canvas.drawPath(
        outer,
        Paint()
          ..shader = ui.Gradient.linear(
            r.topCenter,
            r.bottomCenter,
            secondary
                ? (enabled
                    ? const [Color(0xFF1C2538), Color(0xFF111827), Color(0xFF0A0F1A)]
                    : const [Color(0xFF151A24), Color(0xFF10141C), Color(0xFF0B0E14)])
                : const [Color(0xFFF6E2A6), Color(0xFFD4AE62), Color(0xFFA27A38), Color(0xFF7C5A26)],
            secondary ? const [0, 0.5, 1] : const [0, 0.35, 0.75, 1],
          ));
    // top sheen
    canvas.save();
    canvas.clipPath(outer);
    canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height * 0.48),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height * 0.48),
              [Color(secondary ? 0x14FFFFFF : 0x40FFFFFF), const Color(0x00FFFFFF)]));
    canvas.restore();
    // inner highlight + outer rim
    final inner = chamferPath(r.deflate(2.2), math.max(1, cut - 1.2));
    canvas.drawPath(
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = secondary ? const Color(0x1FD7B26A) : const Color(0x66FFF4D0));
    canvas.drawPath(
        chamferPath(r.deflate(0.5), cut),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color =
              secondary ? (enabled ? const Color(0x8CC9A45C) : const Color(0x33C9A45C)) : const Color(0xFFFBEBBE));
  }

  @override
  bool shouldRepaint(covariant _ButtonPainter old) => old.secondary != secondary || old.enabled != enabled;
}

/// Round icon button (dark glass, gold hairline).
class RoundGlyphButton extends StatelessWidget {
  final Glyph glyph;
  final VoidCallback? onTap;
  final double size;
  final Color color;
  final String? tooltip;
  const RoundGlyphButton(this.glyph,
      {super.key, this.onTap, this.size = 34, this.color = MagicColors.text, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final b = Pressable(
      onTap: onTap,
      scale: 0.92,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(colors: [Color(0xE6161E30), Color(0xE60A0F1A)]),
          border: Border.all(color: const Color(0x59D7B26A), width: 1),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
        alignment: Alignment.center,
        child: GlyphIcon(glyph, size: size * 0.5, color: color),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

// =============================================================================
// Panels

/// Dark glass panel with a thin aged-gold edge and filigree corners.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? accent;
  final bool ornate;
  const GlassPanel(
      {super.key, required this.child, this.padding = const EdgeInsets.all(14), this.accent, this.ornate = true});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: FiligreePainter(color: accent ?? MagicColors.gold, corners: ornate),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(MagicColors.panelTop, accent ?? MagicColors.panelTop, accent == null ? 0 : 0.06)!,
              MagicColors.panelBottom,
            ],
          ),
          borderRadius: BorderRadius.circular(3),
          boxShadow: const [BoxShadow(color: Color(0x8C000000), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: child,
      ),
    );
  }
}

/// Hairline frame with small corner brackets and diamonds.
class FiligreePainter extends CustomPainter {
  final Color color;
  final bool corners;
  final double opacity;
  FiligreePainter({this.color = MagicColors.gold, this.corners = true, this.opacity = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(0.5);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withOpacity(0.22 * opacity);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), line);
    // inner top highlight
    canvas.drawLine(
        Offset(r.left + 8, r.top + 1.5),
        Offset(r.right - 8, r.top + 1.5),
        Paint()
          ..shader = ui.Gradient.linear(
              Offset(r.left, 0),
              Offset(r.right, 0),
              [const Color(0x00FFFFFF), Colors.white.withOpacity(0.07 * opacity), const Color(0x00FFFFFF)],
              const [0, 0.5, 1]));
    if (!corners) return;
    final k = math.min(12.0, math.min(size.width, size.height) * 0.18);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color.withOpacity(math.min(1.0, 0.75 * opacity));
    final d = Paint()..color = color.withOpacity(math.min(1.0, 0.9 * opacity));
    for (final (x, y, sx, sy) in [
      (r.left, r.top, 1.0, 1.0),
      (r.right, r.top, -1.0, 1.0),
      (r.left, r.bottom, 1.0, -1.0),
      (r.right, r.bottom, -1.0, -1.0),
    ]) {
      canvas.drawPath(
          Path()
            ..moveTo(x, y + k * sy)
            ..lineTo(x, y)
            ..lineTo(x + k * sx, y),
          p);
      final c = Offset(x + 3.5 * sx, y + 3.5 * sy);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - 1.8)
            ..lineTo(c.dx + 1.8, c.dy)
            ..lineTo(c.dx, c.dy + 1.8)
            ..lineTo(c.dx - 1.8, c.dy)
            ..close(),
          d);
    }
  }

  @override
  bool shouldRepaint(covariant FiligreePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.corners != corners || oldDelegate.opacity != opacity;
}

/// Gold diamond + spaced capitals + a line fading to the right.
class SectionTitle extends StatelessWidget {
  final String text;
  final double size;
  final Widget? trailing;
  final Color color;
  const SectionTitle(this.text, {super.key, this.size = 11, this.trailing, this.color = MagicColors.gold});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Transform.rotate(
        angle: math.pi / 4,
        child: Container(width: size * 0.5, height: size * 0.5, color: color),
      ),
      SizedBox(width: size * 0.7),
      Text(text, style: capsStyle(size, color: MagicColors.text, spacing: size * 0.22)),
      SizedBox(width: size * 0.8),
      Expanded(
        child: Container(
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color.withOpacity(0.45), color.withOpacity(0)]),
          ),
        ),
      ),
      if (trailing != null) ...[SizedBox(width: size * 0.6), trailing!],
    ]);
  }
}

/// Thin horizontal gold rule with a central diamond.
class GoldDivider extends StatelessWidget {
  final double width;
  final Color color;
  const GoldDivider({super.key, this.width = 160, this.color = MagicColors.gold});

  @override
  Widget build(BuildContext context) {
    Widget half(bool left) => Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: left
                      ? [color.withOpacity(0), color.withOpacity(0.6)]
                      : [color.withOpacity(0.6), color.withOpacity(0)]),
            ),
          ),
        );
    return SizedBox(
      width: width,
      child: Row(children: [
        half(true),
        const SizedBox(width: 5),
        Transform.rotate(angle: math.pi / 4, child: Container(width: 5, height: 5, color: color)),
        const SizedBox(width: 5),
        half(false),
      ]),
    );
  }
}

/// Text with a vertical gold-metal gradient.
class GoldText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final List<Color> colors;
  final TextAlign? align;
  const GoldText(this.text,
      {super.key,
      required this.style,
      this.align,
      this.colors = const [Color(0xFFFBF0CC), Color(0xFFE4C27C), Color(0xFFA67C3A)]});

  @override
  Widget build(BuildContext context) {
    final shadows = style.shadows;
    final gold = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(r),
      child: Text(text, textAlign: align, style: style.copyWith(color: Colors.white, shadows: const [])),
    );
    if (shadows == null || shadows.isEmpty) return gold;
    // Glow drawn underneath: inside the mask it would be clipped to the box.
    return Stack(children: [
      Text(text, textAlign: align, style: style.copyWith(color: colors.last)),
      gold,
    ]);
  }
}

// =============================================================================
// Tabs, chips

/// Underlined tabs with a sliding gold indicator.
class MagicTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final double height;
  const MagicTabs({super.key, required this.labels, required this.index, required this.onChanged, this.height = 34});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / labels.length;
        return Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(height: 1, color: const Color(0x2ED7B26A)),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: w * index,
            width: w,
            bottom: 0,
            top: 0,
            child: IgnorePointer(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0x26D7B26A), Color(0x00D7B26A)],
                  ),
                  border: Border(bottom: BorderSide(color: MagicColors.gold, width: 2)),
                ),
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Pressable(
                  onTap: () => onChanged(i),
                  scale: 0.98,
                  sound: Sfx.uiSelect,
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 160),
                      style: capsStyle(height * 0.36,
                          color: i == index ? MagicColors.goldLight : MagicColors.textDim, spacing: 1.8),
                      // Long labels shrink instead of wrapping (narrow phones).
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text(labels[i], maxLines: 1, softWrap: false)),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Small pill: glyph + text.
class MagicChip extends StatelessWidget {
  final String text;
  final Glyph? glyph;
  final Widget? leading;
  final Color color;
  final VoidCallback? onTap;
  final double height;
  const MagicChip(this.text,
      {super.key, this.glyph, this.leading, this.color = MagicColors.gold, this.onTap, this.height = 26});

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: height * 0.42),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        gradient: LinearGradient(colors: [color.withOpacity(0.16), color.withOpacity(0.05)]),
        border: Border.all(color: color.withOpacity(0.42)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (leading != null) ...[leading!, SizedBox(width: height * 0.22)],
        if (glyph != null) ...[GlyphIcon(glyph!, size: height * 0.52, color: color), SizedBox(width: height * 0.22)],
        Text(text, style: capsStyle(height * 0.42, color: Color.lerp(color, Colors.white, 0.35)!, spacing: 1.2)),
      ]),
    );
    return onTap == null ? chip : Pressable(onTap: onTap, child: chip);
  }
}

// =============================================================================
// Dialogs

/// Ornate modal: Cinzel title, body, buttons.
Future<T?> showMagicDialog<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext ctx) body,
  List<Widget> Function(BuildContext ctx)? actions,
  double width = 420,
  bool dismissible = true,
  Color accent = MagicColors.gold,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: title,
    barrierColor: const Color(0xB3020306),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) => MagicDialog(
      title: title,
      width: width,
      accent: accent,
      actions: actions?.call(ctx) ?? const [],
      child: body(ctx),
    ),
    transitionBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(c), child: child),
      );
    },
  );
}

class MagicDialog extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final Color accent;
  const MagicDialog(
      {super.key,
      required this.title,
      required this.child,
      this.actions = const [],
      this.width = 420,
      this.accent = MagicColors.gold});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: math.min(width, size.width - 40), maxHeight: size.height - 24),
          child: GlassPanel(
            accent: accent,
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: GoldText(title, style: titleStyle(17, spacing: 3))),
                const SizedBox(height: 6),
                Center(child: GoldDivider(width: 140, color: accent)),
                const SizedBox(height: 14),
                child,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      actions[i],
                    ],
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}


/// Drives ambient menu animations at the player's frame-rate setting
/// (30 / 60 / 120 fps): fewer repaints on battery mode.
void ambientTick(ValueNotifier<double> time, Duration elapsed) {
  final t = elapsed.inMicroseconds / 1e6;
  final step = Settings.fps >= 120 ? 0.0 : 1 / Settings.fps - 0.003;
  if (t - time.value >= step || t < time.value) time.value = t;
}
