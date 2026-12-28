import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_implementation/transform/crop_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/tools/helper/crop_algorithm.dart';
import 'package:paintroid/core/tools/helper/transform_box.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';

class _DelayedCropAlgorithm extends CropAlgorithm {
  final Completer<PixelBounds?> completer = Completer<PixelBounds?>();

  _DelayedCropAlgorithm();

  @override
  Future<PixelBounds?> crop(ui.Image? image) => completer.future;
}

Future<ui.Image> _imageWithRect(int w, int h, ui.Rect rect) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    rect,
    ui.Paint()
      ..color = const ui.Color(0xFF00AAFF)
      ..isAntiAlias = false,
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w, h);
  } finally {
    picture.dispose();
  }
}

void main() {
  group('TransformTool', () {
    late CommandManager commandManager;
    late List<(int, int)> notifications;
    late int maxResCalls;
    late TransformTool tool;

    setUp(() {
      commandManager = CommandManager();
      notifications = [];
      maxResCalls = 0;
      tool = TransformTool(
        commandManager: commandManager,
        commandFactory: const CommandFactory(),
        type: ToolType.TRANSFORM,
        transformBox: TransformBox(
          rect: const ui.Rect.fromLTWH(0, 0, 100, 80),
          maxResolution: 40000,
        ),
        onBoxChanged: (w, h) => notifications.add((w, h)),
        onMaxResolutionReached: () => maxResCalls++,
      );
      tool.resetToCanvas(const ui.Size(100, 80));
      notifications.clear();
    });

    test('drags edge to crop and commits CropCommand on applyCrop', () {
      tool.onDown(const ui.Offset(100, 40), Paint());
      tool.onDrag(const ui.Offset(80, 40), Paint());
      tool.onUp(const ui.Offset(80, 40), Paint());

      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 80, 80));
      expect(notifications.last, (80, 80));

      final status = tool.applyCrop(const ui.Size(100, 80));
      expect(status, TransformActionStatus.applied);
      final cmd = commandManager.undoStack.single as CropCommand;
      expect(cmd.left, 0);
      expect(cmd.top, 0);
      expect(cmd.right, 79);
      expect(cmd.bottom, 79);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 80, 80));
    });

    test('drags corner outside canvas to enlarge', () {
      tool.onDown(const ui.Offset(0, 0), Paint());
      tool.onDrag(const ui.Offset(-20, -10), Paint());
      tool.onUp(const ui.Offset(-20, -10), Paint());

      final status = tool.applyCrop(const ui.Size(100, 80));
      expect(status, TransformActionStatus.applied);
      final cmd = commandManager.undoStack.single as CropCommand;
      expect(cmd.left, -20);
      expect(cmd.top, -10);
      expect(cmd.right, 99);
      expect(cmd.bottom, 79);
    });

    test('enforces max resolution and notifies once', () {
      tool.setBoxWidth(500);
      tool.setBoxWidth(600);
      expect(maxResCalls, 1);
      expect(tool.transformBox.width, 100);
    });

    test('returns nothingToResize when crop box matches canvas', () {
      expect(
        tool.applyCrop(const ui.Size(100, 80)),
        TransformActionStatus.nothingToResize,
      );
      expect(commandManager.undoStack, isEmpty);
    });

    test('autoCrop shrinks box to opaque content', () async {
      final img = await _imageWithRect(
        20,
        20,
        const ui.Rect.fromLTWH(4, 5, 6, 7),
      );
      addTearDown(img.dispose);

      final status = await tool.autoCrop(img);
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(4, 5, 6, 7));
    });

    test('setCenter mode moves point and computes symmetric bounds', () async {
      final img = await _imageWithRect(
        20,
        20,
        const ui.Rect.fromLTWH(4, 4, 8, 4),
      );
      addTearDown(img.dispose);

      tool.enterSetCenterMode();
      expect(tool.isSetCenter, isTrue);
      tool.onDown(const ui.Offset(6, 5), Paint());
      expect(tool.setCenterPoint, const ui.Offset(6, 5));

      final status = await tool.applySetCenter(img);
      expect(status, TransformActionStatus.applied);
      expect(tool.isSetCenter, isFalse);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(1, 3, 11, 5));
    });

    test(
      'applySetCenter returns maxResolutionReached without mutating box',
      () async {
        final img = await _imageWithRect(
          100,
          80,
          const ui.Rect.fromLTWH(0, 0, 100, 80),
        );
        addTearDown(img.dispose);

        final previousRect = tool.transformBox.rect;
        tool.enterSetCenterMode();
        tool.onDown(const ui.Offset(120, 100), Paint());

        final status = await tool.applySetCenter(img);
        expect(status, TransformActionStatus.maxResolutionReached);
        expect(tool.isSetCenter, isFalse);
        expect(tool.transformBox.rect, previousRect);
      },
    );

    test('applyResize validates bounds and creates ResizeCommand', () {
      expect(
        tool.applyResize(const ui.Size(100, 80), 0),
        TransformActionStatus.invalidResizeSize,
      );
      expect(
        tool.applyResize(const ui.Size(100, 80), 100),
        TransformActionStatus.nothingToResize,
      );
      expect(
        tool.applyResize(const ui.Size(100, 80), 50),
        TransformActionStatus.applied,
      );
      final cmd = commandManager.undoStack.single as ResizeCommand;
      expect(cmd.newWidth, 50);
      expect(cmd.newHeight, 40);
    });

    test('rotate and flip add matching commands', () {
      tool.rotateRight();
      expect(tool.transformBox.width, 80);
      expect(tool.transformBox.height, 100);
      tool.rotateLeft();
      tool.flipHorizontal();
      tool.flipVertical();

      expect(commandManager.undoStack[0], isA<RotateCommand>());
      expect(
        (commandManager.undoStack[0] as RotateCommand).rotateDirection,
        RotateDirection.rotateRight,
      );
      expect(
        (commandManager.undoStack[1] as RotateCommand).rotateDirection,
        RotateDirection.rotateLeft,
      );
      expect(
        (commandManager.undoStack[2] as FlipCommand).flipDirection,
        FlipDirection.flipHorizontal,
      );
      expect(
        (commandManager.undoStack[3] as FlipCommand).flipDirection,
        FlipDirection.flipVertical,
      );
    });

    test(
      'applyResize at 100 percent returns nothingToResize for 29px edge',
      () {
        expect(
          tool.applyResize(const ui.Size(29, 29), 100),
          TransformActionStatus.nothingToResize,
        );
        expect(commandManager.undoStack, isEmpty);
      },
    );

    test('maxResolution stays anchored to baseSize across enlargements', () {
      const base = ui.Size(100, 80);
      final initialCap = tool.transformBox.maxResolution;
      tool.setBoxWidth(150);
      final status = tool.applyCrop(base, baseSize: base);
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.maxResolution, initialCap);
    });

    test('nearest corner is picked on small canvas', () {
      tool.resetToCanvas(const ui.Size(30, 30));
      tool.onDown(const ui.Offset(29, 29), Paint());
      tool.onDrag(const ui.Offset(40, 40), Paint());
      tool.onUp(const ui.Offset(40, 40), Paint());
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 41, 41));
    });

    test(
      'autoCrop superseded by enterSetCenterMode preserves mode and box',
      () async {
        final delayedAlgo = _DelayedCropAlgorithm();
        final asyncTool = TransformTool(
          commandManager: commandManager,
          commandFactory: const CommandFactory(),
          type: ToolType.TRANSFORM,
          cropAlgorithm: delayedAlgo,
          transformBox: TransformBox(
            rect: const ui.Rect.fromLTWH(0, 0, 100, 80),
            maxResolution: 40000,
          ),
        );

        final cropFuture = asyncTool.autoCrop(null);
        asyncTool.enterSetCenterMode();
        delayedAlgo.completer.complete(
          const PixelBounds(left: 10, top: 10, right: 20, bottom: 20),
        );

        expect(await cropFuture, TransformActionStatus.superseded);
        expect(asyncTool.isSetCenter, isTrue);
        expect(
          asyncTool.transformBox.rect,
          const ui.Rect.fromLTWH(0, 0, 100, 80),
        );
      },
    );

    test('captureSelection and restoreSelection recover exact state', () {
      tool.transformBox.rect = const ui.Rect.fromLTWH(20, 10, 60, 50);
      tool.enterSetCenterMode();
      tool.setCenterPoint = const ui.Offset(42, 33);
      final snapshot = tool.captureSelection();

      tool.resetToCanvas(const ui.Size(20, 20));
      tool.restoreSelection(snapshot);

      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(20, 10, 60, 50));
      expect(tool.isSetCenter, isTrue);
      expect(tool.setCenterPoint, const ui.Offset(42, 33));
      expect(tool.transformBox.maxResolution, snapshot.maxResolution);
    });

    test(
      'autoCrop superseded by setBoxWidth preserves manual box edit',
      () async {
        final delayedAlgo = _DelayedCropAlgorithm();
        final asyncTool = TransformTool(
          commandManager: commandManager,
          commandFactory: const CommandFactory(),
          type: ToolType.TRANSFORM,
          cropAlgorithm: delayedAlgo,
          transformBox: TransformBox(
            rect: const ui.Rect.fromLTWH(0, 0, 100, 80),
            maxResolution: 40000,
          ),
        );

        final cropFuture = asyncTool.autoCrop(null);
        asyncTool.setBoxWidth(60);
        final editedRect = asyncTool.transformBox.rect;
        delayedAlgo.completer.complete(
          const PixelBounds(left: 10, top: 10, right: 20, bottom: 20),
        );

        expect(await cropFuture, TransformActionStatus.superseded);
        expect(asyncTool.transformBox.rect, editedRect);
      },
    );

    test(
      'setBoxWidth rejects values above maxResolution and flip keeps selectionVersion',
      () {
        expect(tool.setBoxWidth(50), isTrue);
        final versionBeforeFlip = tool.selectionVersion;
        tool.flipHorizontal();
        expect(tool.selectionVersion, versionBeforeFlip);

        expect(tool.setBoxWidth(100000), isFalse);
        expect(tool.transformBox.width, 50);
      },
    );

    test(
      'beginAsyncOperation bumps selectionVersion and setDimensions rejects non-finite values',
      () {
        final beforeVersion = tool.selectionVersion;
        tool.beginAsyncOperation();
        expect(tool.selectionVersion, greaterThan(beforeVersion));

        final box = tool.transformBox;
        final rectBefore = box.rect;
        expect(box.setDimensions(double.nan, 10), isFalse);
        expect(box.setDimensions(double.infinity, 10), isFalse);
        expect(box.setDimensions(double.negativeInfinity, 10), isFalse);
        expect(box.setDimensions(0, 10), isFalse);
        expect(box.setDimensions(box.maxResolution / 5, 6), isFalse);
        expect(box.hitMaxResolution, isTrue);
        expect(box.setDimensions(0, 10), isFalse);
        expect(box.hitMaxResolution, isFalse);
        expect(box.rect, rectBefore);

        box.rect = const ui.Rect.fromLTWH(0.25, 0, 40.1, 30.1);
        expect(tool.setBoxWidth(40), isTrue);
        expect(tool.transformBox.width, closeTo(40, 1e-6));
        expect(tool.setBoxHeight(30), isTrue);
        expect(tool.transformBox.height, closeTo(30, 1e-6));
      },
    );
  });
}
