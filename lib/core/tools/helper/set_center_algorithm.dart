import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:paintroid/core/tools/helper/crop_algorithm.dart';

class SetCenterAlgorithm {
  final CropAlgorithm _cropAlgorithm;

  const SetCenterAlgorithm([this._cropAlgorithm = const CropAlgorithm()]);

  Future<PixelBounds?> crop(ui.Image? image, ui.Offset center) async {
    final bounds = await _cropAlgorithm.crop(image);
    if (bounds == null) {
      return null;
    }
    return computeSymmetricBounds(bounds, center);
  }

  PixelBounds computeSymmetricBounds(
    PixelBounds opaqueBounds,
    ui.Offset center,
  ) {
    final cx = center.dx.toInt();
    final cy = center.dy.toInt();
    final distanceLeft = cx - opaqueBounds.left;
    final distanceRight = opaqueBounds.right - cx;
    final distanceTop = cy - opaqueBounds.top;
    final distanceBottom = opaqueBounds.bottom - cy;

    final horizontalRadius = math.max(distanceLeft, distanceRight);
    final verticalRadius = math.max(distanceTop, distanceBottom);

    return PixelBounds(
      left: cx - horizontalRadius,
      top: cy - verticalRadius,
      right: cx + horizontalRadius,
      bottom: cy + verticalRadius,
    );
  }
}
