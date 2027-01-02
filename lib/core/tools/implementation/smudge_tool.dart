import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/tools/tool.dart';

class SmudgeTool extends Tool {
  static const double minPressure = 0.85;
  static const double maxPressure = 1.0;
  static const double distanceSmoothing = 3.0;

  final GraphicFactory graphicFactory;
  final CanvasStateProvider canvasStateProvider;
  final SmudgeToolOptionsStateProvider optionsStateProvider;

  bool isDrawing = false;
  bool hasActiveStroke = false;
  SmudgeCommand? _currentCommand;
  ui.Offset? _lastPoint;

  SmudgeTool({
    required super.commandFactory,
    required super.commandManager,
    required this.graphicFactory,
    required this.canvasStateProvider,
    required this.optionsStateProvider,
    required super.type,
    super.hasAddFunctionality = false,
    super.hasFinalizeFunctionality = false,
  });

  bool consumeHasActiveStroke() {
    final active = hasActiveStroke;
    hasActiveStroke = false;
    return active;
  }

  @override
  void onDown(ui.Offset point, ui.Paint paint) {
    final canvasState = canvasStateProvider.currentState;
    final int canvasWidth = canvasState.size.width.toInt();
    final int canvasHeight = canvasState.size.height.toInt();
    final Uint8List? snapshotBytes = canvasState.snapshotRgbaBytes;

    if (canvasWidth <= 0 ||
        canvasHeight <= 0 ||
        snapshotBytes == null ||
        point.dx < 0 ||
        point.dy < 0 ||
        point.dx >= canvasWidth ||
        point.dy >= canvasHeight) {
      return;
    }

    final int patchSize = paint.strokeWidth.round().clamp(1, 100);
    final Uint8List? patchBytes = _extractMaskedPatch(
      snapshotBytes: snapshotBytes,
      canvasWidth: canvasWidth,
      canvasHeight: canvasHeight,
      center: point,
      patchSize: patchSize,
      strokeCap: paint.strokeCap,
    );

    if (patchBytes == null) {
      return;
    }

    final pngBytes = _encodePatchToPng(patchBytes, patchSize);
    final picture = _recordPatchPicture(
      canvasState: canvasState,
      patchBytes: patchBytes,
      center: point,
      patchSize: patchSize,
      strokeCap: paint.strokeCap,
    );
    final ui.Image runtimeImage;
    try {
      runtimeImage = picture.toImageSync(patchSize, patchSize);
    } finally {
      picture.dispose();
    }

    final options = optionsStateProvider.currentState;
    final double computedMaxPressure =
        minPressure + ((maxPressure - minPressure) / 100.0) * options.pressure;
    final double maxSize = paint.strokeWidth.clamp(1.0, 100.0);
    final double minSize = (maxSize / 100.0) * options.drag;

    final command = commandFactory.createSmudgeCommand(
      graphicFactory.copyPaint(paint),
      pngBytes,
      [point],
      computedMaxPressure,
      maxSize,
      minSize,
      canvasState.size.width,
      canvasState.size.height,
      runtimeImage: runtimeImage,
    );

    _currentCommand = command;
    _lastPoint = point;
    isDrawing = true;
    hasActiveStroke = true;
    commandManager.addGraphicCommand(command);
  }

  @override
  void onDrag(ui.Offset point, ui.Paint paint) {
    if (!isDrawing || _currentCommand == null || _lastPoint == null) return;
    _appendInterpolatedPoints(point);
  }

  @override
  void onUp(ui.Offset point, ui.Paint paint) {
    if (!isDrawing) return;
    if (_currentCommand != null && _lastPoint != null && point != _lastPoint) {
      _appendInterpolatedPoints(point, forceEndpoint: true);
    }
    isDrawing = false;
    _currentCommand = null;
    _lastPoint = null;
  }

  @override
  void onCancel() {
    if (isDrawing) {
      commandManager.discardLastCommand();
    }
    isDrawing = false;
    hasActiveStroke = false;
    _currentCommand = null;
    _lastPoint = null;
  }

  @override
  void onCheckmark(ui.Paint paint) {}

  @override
  void onPlus() {}

  @override
  void onUndo() {
    commandManager.undo();
  }

  @override
  void onRedo() {
    commandManager.redo();
  }

  void _appendInterpolatedPoints(
    ui.Offset target, {
    bool forceEndpoint = false,
  }) {
    final start = _lastPoint!;
    final double dx = target.dx - start.dx;
    final double dy = target.dy - start.dy;
    final double dist = math.sqrt(dx * dx + dy * dy);
    final int steps = (dist / distanceSmoothing).floor();

    if (steps > 0) {
      final double stepX = dx / steps;
      final double stepY = dy / steps;
      for (int i = 1; i <= steps; i++) {
        final next = ui.Offset(start.dx + stepX * i, start.dy + stepY * i);
        _currentCommand!.points.add(next);
        _lastPoint = next;
      }
    } else if (forceEndpoint && dist > 0) {
      _currentCommand!.points.add(target);
      _lastPoint = target;
    }
  }

  ({int startX, int startY}) _patchOrigin(ui.Offset center, int patchSize) {
    final double halfSize = patchSize / 2.0;
    final int startX = patchSize.isOdd
        ? center.dx.floor() - (patchSize ~/ 2)
        : (center.dx - halfSize).round();
    final int startY = patchSize.isOdd
        ? center.dy.floor() - (patchSize ~/ 2)
        : (center.dy - halfSize).round();
    return (startX: startX, startY: startY);
  }

  bool _isInsideRoundCap(int px, int py, int patchSize) {
    final double halfSize = patchSize / 2.0;
    final double dx = (px + 0.5) - halfSize;
    final double dy = (py + 0.5) - halfSize;
    return dx * dx + dy * dy <= halfSize * halfSize;
  }

  Uint8List? _extractMaskedPatch({
    required Uint8List snapshotBytes,
    required int canvasWidth,
    required int canvasHeight,
    required ui.Offset center,
    required int patchSize,
    required ui.StrokeCap strokeCap,
  }) {
    final Uint8List patch = Uint8List(patchSize * patchSize * 4);
    final origin = _patchOrigin(center, patchSize);
    final int startX = origin.startX;
    final int startY = origin.startY;
    final bool isRound = strokeCap == ui.StrokeCap.round;

    bool hasOpaquePixel = false;

    for (int py = 0; py < patchSize; py++) {
      final int cy = startY + py;
      for (int px = 0; px < patchSize; px++) {
        if (isRound && !_isInsideRoundCap(px, py, patchSize)) continue;
        final int cx = startX + px;
        if (cx < 0 || cx >= canvasWidth || cy < 0 || cy >= canvasHeight) {
          continue;
        }
        final int srcIdx = (cy * canvasWidth + cx) * 4;
        if (srcIdx + 3 >= snapshotBytes.length) continue;

        final int alpha = snapshotBytes[srcIdx + 3];
        if (alpha == 0) continue;

        hasOpaquePixel = true;
        final int dstIdx = (py * patchSize + px) * 4;
        patch[dstIdx] = snapshotBytes[srcIdx];
        patch[dstIdx + 1] = snapshotBytes[srcIdx + 1];
        patch[dstIdx + 2] = snapshotBytes[srcIdx + 2];
        patch[dstIdx + 3] = alpha;
      }
    }

    return hasOpaquePixel ? patch : null;
  }

  Uint8List _encodePatchToPng(Uint8List patchBytes, int patchSize) {
    final image = img.Image.fromBytes(patchSize, patchSize, patchBytes);
    return Uint8List.fromList(img.encodePng(image));
  }

  ui.Picture _recordPatchPicture({
    required CanvasStateData canvasState,
    required Uint8List patchBytes,
    required ui.Offset center,
    required int patchSize,
    required ui.StrokeCap strokeCap,
  }) {
    final recorder = graphicFactory.createPictureRecorder();
    final canvas = graphicFactory.createCanvasWithRecorder(recorder);
    final origin = _patchOrigin(center, patchSize);

    canvas.clipRect(
      ui.Rect.fromLTWH(0, 0, patchSize.toDouble(), patchSize.toDouble()),
    );

    final bool hasImages =
        canvasState.backgroundImage != null || canvasState.cachedImage != null;

    if (hasImages) {
      canvas.save();
      canvas.translate(
        -origin.startX.toDouble(),
        -origin.startY.toDouble(),
      );
      final bounds = ui.Rect.fromLTWH(
        0,
        0,
        canvasState.size.width,
        canvasState.size.height,
      );
      if (canvasState.backgroundImage != null) {
        paintImage(
          canvas: canvas,
          rect: bounds,
          image: canvasState.backgroundImage!,
          fit: BoxFit.fill,
          filterQuality: ui.FilterQuality.none,
        );
      }
      if (canvasState.cachedImage != null) {
        canvas.drawImage(
          canvasState.cachedImage!,
          ui.Offset.zero,
          ui.Paint()..filterQuality = ui.FilterQuality.none,
        );
      }
      canvas.restore();
      if (strokeCap == ui.StrokeCap.round) {
        _clearOutsideRoundCap(canvas, patchSize);
      }
    } else {
      for (int py = 0; py < patchSize; py++) {
        for (int px = 0; px < patchSize; px++) {
          final int idx = (py * patchSize + px) * 4;
          final int a = patchBytes[idx + 3];
          if (a == 0) continue;
          final pixelPaint = ui.Paint()
            ..color = ui.Color.fromARGB(
              a,
              patchBytes[idx],
              patchBytes[idx + 1],
              patchBytes[idx + 2],
            );
          canvas.drawRect(
            ui.Rect.fromLTWH(px.toDouble(), py.toDouble(), 1, 1),
            pixelPaint,
          );
        }
      }
    }

    return recorder.endRecording();
  }

  void _clearOutsideRoundCap(ui.Canvas canvas, int patchSize) {
    final clearPaint = ui.Paint()..blendMode = ui.BlendMode.clear;
    for (int py = 0; py < patchSize; py++) {
      int firstInside = patchSize;
      int lastInside = -1;
      for (int px = 0; px < patchSize; px++) {
        if (_isInsideRoundCap(px, py, patchSize)) {
          if (firstInside == patchSize) firstInside = px;
          lastInside = px;
        }
      }
      if (lastInside < firstInside) {
        canvas.drawRect(
          ui.Rect.fromLTWH(0, py.toDouble(), patchSize.toDouble(), 1),
          clearPaint,
        );
      } else {
        if (firstInside > 0) {
          canvas.drawRect(
            ui.Rect.fromLTWH(0, py.toDouble(), firstInside.toDouble(), 1),
            clearPaint,
          );
        }
        if (lastInside + 1 < patchSize) {
          canvas.drawRect(
            ui.Rect.fromLTWH(
              (lastInside + 1).toDouble(),
              py.toDouble(),
              (patchSize - (lastInside + 1)).toDouble(),
              1,
            ),
            clearPaint,
          );
        }
      }
    }
  }
}
