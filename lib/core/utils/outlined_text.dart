import 'package:flutter/painting.dart';

/// Paints [text] centered on the origin of [canvas].
///
/// If [outlineWidth] is set, the text is filled with white and gets an outline
/// of that width in the color of [style]. The outline is drawn inside the
/// letters, so the text keeps its size.
void paintCenteredText(
  Canvas canvas,
  String text,
  TextStyle style, {
  double? outlineWidth,
}) {
  void paintText(TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    painter.dispose();
  }

  if (outlineWidth == null) {
    paintText(style);
    return;
  }

  final color = style.color ?? const Color(0xFF000000);
  canvas.saveLayer(null, Paint());
  paintText(style.copyWith(color: const Color(0xFFFFFFFF)));
  // srcATop keeps only the part of the stroke that lies on the letters.
  // That is its inner half, so the stroke is twice as wide as the outline.
  canvas.saveLayer(null, Paint()..blendMode = BlendMode.srcATop);
  paintText(style.copyWith(
    foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = outlineWidth * 2
      ..color = color,
    decorationColor: color,
  ));
  canvas.restore();
  canvas.restore();
}
