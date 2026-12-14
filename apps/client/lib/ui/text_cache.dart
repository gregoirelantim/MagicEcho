import 'package:flutter/painting.dart';

/// Small cache of laid-out TextPainters for per-frame painters.
class TextCache {
  final Map<String, TextPainter> _m = {};

  TextPainter get(String text, double size, Color color,
      {FontWeight weight = FontWeight.w800, bool shadow = true}) {
    final key = '$text|$size|${color.value}|${weight.index}|$shadow';
    final hit = _m[key];
    if (hit != null) return hit;
    if (_m.length > 300) _m.clear();
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Barlow',
          fontSize: size * 1.12,
          color: color,
          fontWeight: weight,
          letterSpacing: 0.3,
          shadows: shadow
              ? const [Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1))]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _m[key] = tp;
    return tp;
  }

  void paintCentered(Canvas c, String text, Offset at, double size, Color color,
      {FontWeight weight = FontWeight.w800}) {
    final tp = get(text, size, color, weight: weight);
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }
}
