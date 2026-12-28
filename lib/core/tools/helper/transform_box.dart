import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:paintroid/core/enums/bounding_box_resize_action.dart';

class TransformBox {
  ui.Rect rect;
  BoundingBoxResizeAction activeHandle = BoundingBoxResizeAction.none;
  ui.Offset? _lastDragPoint;
  double maxResolution;
  bool hitMaxResolution = false;

  static const double minSize = 1.0;
  static const double cornerHitRadius = 32.0;
  static const double edgeHitMargin = 28.0;

  TransformBox({required this.rect, required this.maxResolution});

  double get width => rect.width;
  double get height => rect.height;
  ui.Offset get center => rect.center;

  void resetToSize(ui.Size size) {
    rect = ui.Rect.fromLTWH(0, 0, size.width, size.height);
    activeHandle = BoundingBoxResizeAction.none;
    _lastDragPoint = null;
    hitMaxResolution = false;
  }

  bool setDimensions(double newWidth, double newHeight) {
    if (!newWidth.isFinite ||
        !newHeight.isFinite ||
        !maxResolution.isFinite ||
        newWidth < minSize ||
        newHeight < minSize) {
      hitMaxResolution = false;
      return false;
    }
    if (newWidth > maxResolution ||
        newHeight > maxResolution ||
        newWidth > maxResolution / newHeight) {
      hitMaxResolution = true;
      return false;
    }
    final c = rect.center;
    final candidate = ui.Rect.fromCenter(
      center: c,
      width: newWidth,
      height: newHeight,
    );
    if (!candidate.isFinite) {
      hitMaxResolution = false;
      return false;
    }
    hitMaxResolution = false;
    rect = candidate;
    return true;
  }

  void swapWidthAndHeight() {
    rect = ui.Rect.fromLTWH(0, 0, rect.height, rect.width);
  }

  void determineAction(ui.Offset point) {
    _lastDragPoint = point;
    hitMaxResolution = false;
    activeHandle = BoundingBoxResizeAction.none;

    final cornerCandidates = <(BoundingBoxResizeAction, double)>[
      (BoundingBoxResizeAction.topLeft, (point - rect.topLeft).distance),
      (BoundingBoxResizeAction.topRight, (point - rect.topRight).distance),
      (BoundingBoxResizeAction.bottomLeft, (point - rect.bottomLeft).distance),
      (
        BoundingBoxResizeAction.bottomRight,
        (point - rect.bottomRight).distance,
      ),
    ];
    BoundingBoxResizeAction? nearestCorner;
    var nearestDistance = cornerHitRadius;
    for (final (handle, distance) in cornerCandidates) {
      if (distance <= nearestDistance) {
        nearestDistance = distance;
        nearestCorner = handle;
      }
    }
    if (nearestCorner != null) {
      activeHandle = nearestCorner;
      return;
    }

    final withinX =
        point.dx >= rect.left - edgeHitMargin &&
        point.dx <= rect.right + edgeHitMargin;
    final withinY =
        point.dy >= rect.top - edgeHitMargin &&
        point.dy <= rect.bottom + edgeHitMargin;

    if (withinX && (point.dy - rect.top).abs() <= edgeHitMargin) {
      activeHandle = BoundingBoxResizeAction.top;
    } else if (withinX && (point.dy - rect.bottom).abs() <= edgeHitMargin) {
      activeHandle = BoundingBoxResizeAction.bottom;
    } else if (withinY && (point.dx - rect.left).abs() <= edgeHitMargin) {
      activeHandle = BoundingBoxResizeAction.left;
    } else if (withinY && (point.dx - rect.right).abs() <= edgeHitMargin) {
      activeHandle = BoundingBoxResizeAction.right;
    }
  }

  bool updateDrag(ui.Offset point) {
    if (_lastDragPoint == null ||
        activeHandle == BoundingBoxResizeAction.none) {
      return false;
    }
    final delta = point - _lastDragPoint!;
    _lastDragPoint = point;

    var left = rect.left;
    var top = rect.top;
    var right = rect.right;
    var bottom = rect.bottom;

    switch (activeHandle) {
      case BoundingBoxResizeAction.left:
        left += delta.dx;
        break;
      case BoundingBoxResizeAction.right:
        right += delta.dx;
        break;
      case BoundingBoxResizeAction.top:
        top += delta.dy;
        break;
      case BoundingBoxResizeAction.bottom:
        bottom += delta.dy;
        break;
      case BoundingBoxResizeAction.topLeft:
        left += delta.dx;
        top += delta.dy;
        break;
      case BoundingBoxResizeAction.topRight:
        right += delta.dx;
        top += delta.dy;
        break;
      case BoundingBoxResizeAction.bottomLeft:
        left += delta.dx;
        bottom += delta.dy;
        break;
      case BoundingBoxResizeAction.bottomRight:
        right += delta.dx;
        bottom += delta.dy;
        break;
      case BoundingBoxResizeAction.none:
        return false;
    }

    if (right - left < minSize) {
      if (activeHandle == BoundingBoxResizeAction.left ||
          activeHandle == BoundingBoxResizeAction.topLeft ||
          activeHandle == BoundingBoxResizeAction.bottomLeft) {
        left = right - minSize;
      } else {
        right = left + minSize;
      }
    }
    if (bottom - top < minSize) {
      if (activeHandle == BoundingBoxResizeAction.top ||
          activeHandle == BoundingBoxResizeAction.topLeft ||
          activeHandle == BoundingBoxResizeAction.topRight) {
        top = bottom - minSize;
      } else {
        bottom = top + minSize;
      }
    }

    final candidate = ui.Rect.fromLTRB(left, top, right, bottom);
    if (candidate.width * candidate.height > maxResolution) {
      hitMaxResolution = true;
      return false;
    }

    hitMaxResolution = false;
    rect = candidate;
    return true;
  }

  void endDrag() {
    _lastDragPoint = null;
    activeHandle = BoundingBoxResizeAction.none;
  }

  void drawGuides(
    ui.Canvas canvas,
    ui.Color color, {
    double strokeWidth = 6.0,
  }) {
    final borderPaint = ui.Paint()
      ..color = color
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawRect(rect, borderPaint);

    final handlePaint = ui.Paint()
      ..color = color
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 2.0
      ..strokeCap = ui.StrokeCap.square;

    final cornerLengthX = math.max(rect.width * 0.1, 16.0);
    final cornerLengthY = math.max(rect.height * 0.1, 16.0);
    final edgeLengthX = math.min(cornerLengthX * 2, rect.width * 0.4);
    final edgeLengthY = math.min(cornerLengthY * 2, rect.height * 0.4);

    canvas.drawLine(
      rect.topLeft,
      rect.topLeft + ui.Offset(cornerLengthX, 0),
      handlePaint,
    );
    canvas.drawLine(
      rect.topLeft,
      rect.topLeft + ui.Offset(0, cornerLengthY),
      handlePaint,
    );

    canvas.drawLine(
      rect.topRight,
      rect.topRight + ui.Offset(-cornerLengthX, 0),
      handlePaint,
    );
    canvas.drawLine(
      rect.topRight,
      rect.topRight + ui.Offset(0, cornerLengthY),
      handlePaint,
    );

    canvas.drawLine(
      rect.bottomLeft,
      rect.bottomLeft + ui.Offset(cornerLengthX, 0),
      handlePaint,
    );
    canvas.drawLine(
      rect.bottomLeft,
      rect.bottomLeft + ui.Offset(0, -cornerLengthY),
      handlePaint,
    );

    canvas.drawLine(
      rect.bottomRight,
      rect.bottomRight + ui.Offset(-cornerLengthX, 0),
      handlePaint,
    );
    canvas.drawLine(
      rect.bottomRight,
      rect.bottomRight + ui.Offset(0, -cornerLengthY),
      handlePaint,
    );

    final topCenter = rect.topCenter;
    canvas.drawLine(
      topCenter + ui.Offset(-edgeLengthX / 2, 0),
      topCenter + ui.Offset(edgeLengthX / 2, 0),
      handlePaint,
    );
    final bottomCenter = rect.bottomCenter;
    canvas.drawLine(
      bottomCenter + ui.Offset(-edgeLengthX / 2, 0),
      bottomCenter + ui.Offset(edgeLengthX / 2, 0),
      handlePaint,
    );
    final leftCenter = rect.centerLeft;
    canvas.drawLine(
      leftCenter + ui.Offset(0, -edgeLengthY / 2),
      leftCenter + ui.Offset(0, edgeLengthY / 2),
      handlePaint,
    );
    final rightCenter = rect.centerRight;
    canvas.drawLine(
      rightCenter + ui.Offset(0, -edgeLengthY / 2),
      rightCenter + ui.Offset(0, edgeLengthY / 2),
      handlePaint,
    );
  }
}
