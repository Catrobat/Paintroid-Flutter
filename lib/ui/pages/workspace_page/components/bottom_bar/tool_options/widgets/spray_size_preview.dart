import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';

/// Shows the size of the spray can as a bar filled with sprayed dots.
class SpraySizePreview extends ConsumerWidget {
  final double radius;

  const SpraySizePreview({super.key, required this.radius});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = ref.watch(paintProvider.select((paint) => paint.color));

    return Container(
      height: 16,
      width: 30 + radius * 1.5,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
      foregroundDecoration: BoxDecoration(
        border: Border.all(),
        borderRadius: BorderRadius.circular(8),
      ),
      child: CustomPaint(painter: SprayDotsPainter(color)),
    );
  }
}

class SprayDotsPainter extends CustomPainter {
  static const double _areaPerDot = 10;

  final Color color;

  const SprayDotsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // The fixed seed keeps the dots in place when the preview is redrawn.
    final random = Random(0);
    final dots = List.generate(
      size.width * size.height ~/ _areaPerDot,
      (_) => Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      ),
    );
    canvas.drawPoints(
      PointMode.points,
      dots,
      Paint()
        ..color = color
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(SprayDotsPainter oldDelegate) =>
      oldDelegate.color != color;
}
