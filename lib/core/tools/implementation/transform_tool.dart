import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/tools/helper/crop_algorithm.dart';
import 'package:paintroid/core/tools/helper/set_center_algorithm.dart';
import 'package:paintroid/core/tools/helper/transform_box.dart';
import 'package:paintroid/core/tools/tool.dart';

enum TransformActionStatus {
  applied,
  nothingToResize,
  invalidResizeSize,
  maxResolutionReached,
  noOpaquePixels,
  superseded,
}

class TransformSelectionSnapshot {
  final ui.Rect rect;
  final bool isSetCenter;
  final ui.Offset setCenterPoint;
  final double maxResolution;

  const TransformSelectionSnapshot({
    required this.rect,
    required this.isSetCenter,
    required this.setCenterPoint,
    required this.maxResolution,
  });
}

class TransformTool extends Tool {
  static const double maxBitmapSizeFactor = 4.0;

  final TransformBox transformBox;
  final CropAlgorithm cropAlgorithm;
  final SetCenterAlgorithm setCenterAlgorithm;
  final void Function(int width, int height)? onBoxChanged;
  final void Function()? onExternalBoxChanged;
  final void Function()? onMaxResolutionReached;

  bool isSetCenter = false;
  ui.Offset setCenterPoint = ui.Offset.zero;
  bool _maxResolutionInfoShown = false;
  int _operationToken = 0;
  int _selectionVersion = 0;
  int _boxMutationVersion = 0;

  int get operationToken => _operationToken;

  int get selectionVersion => _selectionVersion;

  int get boxMutationVersion => _boxMutationVersion;

  void invalidatePendingOperations() {
    _operationToken++;
    _selectionVersion++;
    _boxMutationVersion++;
  }

  int beginAsyncOperation() {
    _selectionVersion++;
    return ++_operationToken;
  }

  bool isOperationCurrent(int token) => token == _operationToken;

  bool isSelectionCurrent(int version) => version == _selectionVersion;

  bool isBoxMutationCurrent(int version) => version == _boxMutationVersion;

  TransformSelectionSnapshot captureSelection() {
    return TransformSelectionSnapshot(
      rect: transformBox.rect,
      isSetCenter: isSetCenter,
      setCenterPoint: setCenterPoint,
      maxResolution: transformBox.maxResolution,
    );
  }

  void restoreSelection(TransformSelectionSnapshot snapshot) {
    _operationToken++;
    _selectionVersion++;
    _boxMutationVersion++;
    transformBox.maxResolution = snapshot.maxResolution;
    transformBox.rect = snapshot.rect;
    transformBox.endDrag();
    transformBox.hitMaxResolution = false;
    isSetCenter = snapshot.isSetCenter;
    setCenterPoint = snapshot.setCenterPoint;
    _maxResolutionInfoShown = false;
    _notifyBoxChanged();
  }

  TransformTool({
    required super.commandManager,
    required super.commandFactory,
    required super.type,
    required this.transformBox,
    this.cropAlgorithm = const CropAlgorithm(),
    SetCenterAlgorithm? setCenterAlgorithm,
    this.onBoxChanged,
    this.onExternalBoxChanged,
    this.onMaxResolutionReached,
    super.hasAddFunctionality = false,
    super.hasFinalizeFunctionality = true,
  }) : setCenterAlgorithm =
           setCenterAlgorithm ?? SetCenterAlgorithm(cropAlgorithm);

  static double computeMaxResolution(
    ui.Size canvasSize, [
    ui.Size? screenSize,
  ]) {
    final baseWidth = screenSize != null
        ? math.max(screenSize.width, canvasSize.width)
        : math.max(canvasSize.width, 1.0);
    final baseHeight = screenSize != null
        ? math.max(screenSize.height, canvasSize.height)
        : math.max(canvasSize.height, 1.0);
    return baseWidth * baseHeight * maxBitmapSizeFactor;
  }

  void resetToCanvas(
    ui.Size canvasSize, {
    ui.Size? baseSize,
    ui.Size? screenSize,
  }) {
    _operationToken++;
    _selectionVersion++;
    _boxMutationVersion++;
    final capBasis = baseSize ?? canvasSize;
    transformBox.maxResolution = computeMaxResolution(capBasis, screenSize);
    transformBox.resetToSize(canvasSize);
    isSetCenter = false;
    setCenterPoint = canvasSize.center(ui.Offset.zero);
    _maxResolutionInfoShown = false;
    _notifyBoxChanged();
  }

  bool setBoxWidth(double width) {
    final previous = transformBox.rect;
    final accepted = transformBox.setDimensions(width, transformBox.height);
    if (!accepted) {
      if (transformBox.hitMaxResolution && !_maxResolutionInfoShown) {
        _maxResolutionInfoShown = true;
        onMaxResolutionReached?.call();
      }
      return false;
    }
    _maxResolutionInfoShown = false;
    if (transformBox.rect != previous) {
      _operationToken++;
      _selectionVersion++;
      _boxMutationVersion++;
      _notifyBoxChanged(fromTextInput: true);
    }
    return true;
  }

  bool setBoxHeight(double height) {
    final previous = transformBox.rect;
    final accepted = transformBox.setDimensions(transformBox.width, height);
    if (!accepted) {
      if (transformBox.hitMaxResolution && !_maxResolutionInfoShown) {
        _maxResolutionInfoShown = true;
        onMaxResolutionReached?.call();
      }
      return false;
    }
    _maxResolutionInfoShown = false;
    if (transformBox.rect != previous) {
      _operationToken++;
      _selectionVersion++;
      _boxMutationVersion++;
      _notifyBoxChanged(fromTextInput: true);
    }
    return true;
  }

  void enterSetCenterMode() {
    _operationToken++;
    _selectionVersion++;
    _boxMutationVersion++;
    isSetCenter = true;
  }

  Future<TransformActionStatus> autoCrop(
    ui.Image? compositeImage, {
    int? expectedToken,
  }) async {
    final token = expectedToken ?? beginAsyncOperation();
    if (!isOperationCurrent(token)) {
      return TransformActionStatus.superseded;
    }
    final bounds = await cropAlgorithm.crop(compositeImage);
    if (!isOperationCurrent(token)) {
      return TransformActionStatus.superseded;
    }
    if (bounds == null) {
      return TransformActionStatus.noOpaquePixels;
    }
    transformBox.rect = ui.Rect.fromLTWH(
      bounds.left.toDouble(),
      bounds.top.toDouble(),
      bounds.width.toDouble(),
      bounds.height.toDouble(),
    );
    isSetCenter = false;
    _selectionVersion++;
    _boxMutationVersion++;
    _notifyBoxChanged();
    return TransformActionStatus.applied;
  }

  Future<TransformActionStatus> applySetCenter(
    ui.Image? compositeImage, {
    int? expectedToken,
  }) async {
    final token = expectedToken ?? beginAsyncOperation();
    if (!isOperationCurrent(token)) {
      return TransformActionStatus.superseded;
    }
    final bounds = await setCenterAlgorithm.crop(
      compositeImage,
      setCenterPoint,
    );
    if (!isOperationCurrent(token)) {
      return TransformActionStatus.superseded;
    }
    isSetCenter = false;
    if (bounds == null) {
      return TransformActionStatus.noOpaquePixels;
    }
    final maxRes = transformBox.maxResolution.toInt();
    if (maxRes > 0 && bounds.width > maxRes ~/ bounds.height) {
      return TransformActionStatus.maxResolutionReached;
    }
    transformBox.rect = ui.Rect.fromLTWH(
      bounds.left.toDouble(),
      bounds.top.toDouble(),
      bounds.width.toDouble(),
      bounds.height.toDouble(),
    );
    _selectionVersion++;
    _boxMutationVersion++;
    _notifyBoxChanged();
    return TransformActionStatus.applied;
  }

  TransformActionStatus applyCrop(ui.Size canvasSize, {ui.Size? baseSize}) {
    final left = transformBox.rect.left.round();
    final top = transformBox.rect.top.round();
    final width = transformBox.rect.width.round();
    final height = transformBox.rect.height.round();
    final right = left + width - 1;
    final bottom = top + height - 1;

    final maxRes = transformBox.maxResolution.toInt();
    final command = commandFactory.createCropCommand(
      left,
      top,
      right,
      bottom,
      maxRes,
    );
    if (!command.isValidFor(canvasSize)) {
      if (width > 0 && height > 0 && maxRes > 0 && width > maxRes ~/ height) {
        return TransformActionStatus.maxResolutionReached;
      }
      return TransformActionStatus.nothingToResize;
    }
    commandManager.undoStack.add(command);
    final newSize = command.transformSize(canvasSize);
    resetToCanvas(newSize, baseSize: baseSize ?? canvasSize);
    return TransformActionStatus.applied;
  }

  TransformActionStatus applyResize(
    ui.Size canvasSize,
    int percentage, {
    ui.Size? baseSize,
  }) {
    if (percentage <= 0 || percentage > 100) {
      return TransformActionStatus.invalidResizeSize;
    }
    if (percentage == 100) {
      return TransformActionStatus.nothingToResize;
    }
    final newWidth = (canvasSize.width * percentage / 100.0).toInt();
    final newHeight = (canvasSize.height * percentage / 100.0).toInt();
    if (newWidth <= 0 || newHeight <= 0) {
      return TransformActionStatus.invalidResizeSize;
    }
    if (newWidth == canvasSize.width.toInt() &&
        newHeight == canvasSize.height.toInt()) {
      return TransformActionStatus.nothingToResize;
    }
    final command = commandFactory.createResizeCommand(newWidth, newHeight);
    commandManager.undoStack.add(command);
    resetToCanvas(
      ui.Size(newWidth.toDouble(), newHeight.toDouble()),
      baseSize: baseSize ?? canvasSize,
    );
    return TransformActionStatus.applied;
  }

  TransformCommand rotateLeft() {
    _operationToken++;
    _selectionVersion++;
    _boxMutationVersion++;
    final command = commandFactory.createRotateCommand(
      RotateDirection.rotateLeft,
    );
    commandManager.undoStack.add(command);
    transformBox.swapWidthAndHeight();
    isSetCenter = false;
    setCenterPoint = transformBox.center;
    _notifyBoxChanged();
    return command;
  }

  TransformCommand rotateRight() {
    _operationToken++;
    _selectionVersion++;
    _boxMutationVersion++;
    final command = commandFactory.createRotateCommand(
      RotateDirection.rotateRight,
    );
    commandManager.undoStack.add(command);
    transformBox.swapWidthAndHeight();
    isSetCenter = false;
    setCenterPoint = transformBox.center;
    _notifyBoxChanged();
    return command;
  }

  TransformCommand flipHorizontal() {
    _operationToken++;
    final command = commandFactory.createFlipCommand(
      FlipDirection.flipHorizontal,
    );
    commandManager.undoStack.add(command);
    isSetCenter = false;
    return command;
  }

  TransformCommand flipVertical() {
    _operationToken++;
    final command = commandFactory.createFlipCommand(
      FlipDirection.flipVertical,
    );
    commandManager.undoStack.add(command);
    isSetCenter = false;
    return command;
  }

  @override
  void onDown(ui.Offset point, Paint paint) {
    if (isSetCenter) {
      _operationToken++;
      _selectionVersion++;
      _boxMutationVersion++;
      setCenterPoint = point;
      return;
    }
    transformBox.determineAction(point);
  }

  @override
  void onDrag(ui.Offset point, Paint paint) {
    if (isSetCenter) {
      _operationToken++;
      _selectionVersion++;
      _boxMutationVersion++;
      setCenterPoint = point;
      return;
    }
    final changed = transformBox.updateDrag(point);
    if (transformBox.hitMaxResolution) {
      if (!_maxResolutionInfoShown) {
        _maxResolutionInfoShown = true;
        onMaxResolutionReached?.call();
      }
      return;
    }
    _maxResolutionInfoShown = false;
    if (changed) {
      _operationToken++;
      _selectionVersion++;
      _boxMutationVersion++;
      _notifyBoxChanged();
    }
  }

  @override
  void onUp(ui.Offset point, Paint paint) {
    if (!isSetCenter) {
      transformBox.endDrag();
    }
  }

  @override
  void onCancel() {
    if (!isSetCenter) {
      transformBox.endDrag();
    }
  }

  void paint(ui.Canvas canvas, ui.Size size, Color primaryColor) {
    if (isSetCenter) {
      _drawCenterCursor(canvas, primaryColor);
      return;
    }
    transformBox.drawGuides(canvas, primaryColor);
  }

  void _drawCenterCursor(ui.Canvas canvas, Color primaryColor) {
    const outerRadius = 18.0;
    const lineGap = 6.0;
    const lineLength = 24.0;
    final strokePaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;
    final innerPaint = Paint()
      ..color = const Color(0xFFCCCCCC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawCircle(setCenterPoint, outerRadius, strokePaint);
    canvas.drawCircle(setCenterPoint, outerRadius - 4.0, innerPaint);

    final cx = setCenterPoint.dx;
    final cy = setCenterPoint.dy;
    canvas.drawLine(
      ui.Offset(cx - outerRadius - lineGap, cy),
      ui.Offset(cx - outerRadius - lineGap - lineLength, cy),
      strokePaint,
    );
    canvas.drawLine(
      ui.Offset(cx + outerRadius + lineGap, cy),
      ui.Offset(cx + outerRadius + lineGap + lineLength, cy),
      strokePaint,
    );
    canvas.drawLine(
      ui.Offset(cx, cy - outerRadius - lineGap),
      ui.Offset(cx, cy - outerRadius - lineGap - lineLength),
      strokePaint,
    );
    canvas.drawLine(
      ui.Offset(cx, cy + outerRadius + lineGap),
      ui.Offset(cx, cy + outerRadius + lineGap + lineLength),
      strokePaint,
    );
  }

  void _notifyBoxChanged({bool fromTextInput = false}) {
    onBoxChanged?.call(transformBox.width.round(), transformBox.height.round());
    if (!fromTextInput) {
      onExternalBoxChanged?.call();
    }
  }

  @override
  void onCheckmark(Paint paint) {}

  @override
  void onPlus() {}

  @override
  void onUndo() => commandManager.undo();

  @override
  void onRedo() => commandManager.redo();
}
