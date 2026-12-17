import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/models/catrobat_image.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';

void main() {
  const imageWidth = 40;
  const imageHeight = 40;

  Future<ui.Image> createSourceImage() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(8, 8, 8, 8),
      Paint()..color = Colors.red,
    );
    return recorder.endRecording().toImage(imageWidth, imageHeight);
  }

  Future<ui.Image> createSplitColorImage() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(5, 10, 10, 20),
      Paint()..color = Colors.red,
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(15, 10, 10, 20),
      Paint()..color = Colors.blue,
    );
    return recorder.endRecording().toImage(imageWidth, imageHeight);
  }

  Future<ui.Image> createSemiTransparentImage() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, imageWidth.toDouble(), imageHeight.toDouble()),
      Paint()..color = const Color(0x806080a0),
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(8, 8, 16, 8),
      Paint()..color = Colors.red,
    );
    return recorder.endRecording().toImage(imageWidth, imageHeight);
  }

  Future<Uint8List> encodeImage(ui.Image image) async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw StateError('Unable to encode test image.');
    return byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
  }

  Future<Uint8List> render(
    SmudgeCommand command, {
    ui.Image? background,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    if (background != null) {
      canvas.drawImage(background, Offset.zero, Paint());
    }
    command.call(canvas);
    final image = await recorder.endRecording().toImage(
      imageWidth,
      imageHeight,
    );
    try {
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) throw StateError('Unable to read rendered image.');
      return byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
    } finally {
      image.dispose();
    }
  }

  group('SmudgeTool', () {
    late CommandManager commandManager;
    late SmudgeTool tool;

    setUp(() {
      commandManager = CommandManager();
      tool = SmudgeTool(
        commandFactory: const CommandFactory(),
        commandManager: commandManager,
        type: ToolType.SMUDGE,
        captureImage: createSourceImage,
        getOptions: () => (pressure: 50, drag: 50),
      );
    });

    test(
      'does not create history when the starting pixel is transparent',
      () async {
        await tool.onDown(const Offset(2, 2), Paint());
        await tool.onDrag(const Offset(30, 2), Paint());
        await tool.onUp(const Offset(30, 2), Paint());

        expect(commandManager.undoStack, isEmpty);
      },
    );

    test(
      'preserves redo history when a provisional stroke is canceled',
      () async {
        final redoCommand = SmudgeCommand(
          Uint8List(0),
          const [],
          Paint(),
          pressure: 50,
          drag: 50,
        );
        commandManager.addGraphicCommand(redoCommand);
        commandManager.undo();

        await tool.onDown(const Offset(12, 12), Paint()..strokeWidth = 16);
        await tool.onDrag(const Offset(30, 12), Paint()..strokeWidth = 16);
        expect(commandManager.redoStack, [redoCommand]);

        tool.onCancel();

        expect(commandManager.undoStack, isEmpty);
        expect(commandManager.redoStack, [redoCommand]);
      },
    );

    test('clears redo history when a smudge stroke is committed', () async {
      commandManager.addGraphicCommand(
        SmudgeCommand(Uint8List(0), const [], Paint(), pressure: 50, drag: 50),
      );
      commandManager.undo();

      await tool.onDown(const Offset(12, 12), Paint()..strokeWidth = 16);
      await tool.onDrag(const Offset(30, 12), Paint()..strokeWidth = 16);
      expect(commandManager.redoStack, hasLength(1));

      await tool.onUp(const Offset(30, 12), Paint()..strokeWidth = 16);

      expect(commandManager.redoStack, isEmpty);
      expect(commandManager.undoStack, hasLength(1));
    });

    test('records one smear command for a drag', () async {
      await tool.onDown(const Offset(12, 12), Paint()..strokeWidth = 16);
      expect(tool.hasActiveCommand, isTrue);
      expect(tool.didAddCommandInLastStroke, isFalse);

      await tool.onDrag(const Offset(30, 12), Paint()..strokeWidth = 16);
      expect(tool.hasActiveCommand, isTrue);
      expect(tool.didAddCommandInLastStroke, isTrue);

      await tool.onUp(const Offset(30, 12), Paint()..strokeWidth = 16);

      expect(tool.hasActiveCommand, isFalse);
      expect(tool.didAddCommandInLastStroke, isTrue);
      expect(commandManager.undoStack, hasLength(1));
      expect(commandManager.undoStack.single, isA<SmudgeCommand>());
      final command = commandManager.undoStack.single as SmudgeCommand;
      expect(command.points, hasLength(2));
      expect(command.pressure, 50);
      expect(command.drag, 50);
    });

    test('preserves semi-transparent pixels outside the stroke', () async {
      final source = await createSemiTransparentImage();
      final originalData = await source.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (originalData == null) {
        throw StateError('Unable to read original pixels.');
      }
      final originalPixels = originalData.buffer.asUint8List(
        originalData.offsetInBytes,
        originalData.lengthInBytes,
      );
      final captureRecorder = ui.PictureRecorder();
      final captureCanvas = ui.Canvas(captureRecorder);
      captureCanvas.drawImage(source, Offset.zero, Paint());
      final capturedImage = await captureRecorder.endRecording().toImage(
        imageWidth,
        imageHeight,
      );
      source.dispose();

      final sourceData = await capturedImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (sourceData == null) throw StateError('Unable to read source pixels.');
      final sourcePixels = sourceData.buffer.asUint8List(
        sourceData.offsetInBytes,
        sourceData.lengthInBytes,
      );
      final command = SmudgeCommand(
        await encodeImage(capturedImage),
        const [Offset(12, 12), Offset(28, 12)],
        Paint()..strokeWidth = 8,
        pressure: 50,
        drag: 50,
      );
      await command.prepareForRuntime();

      final renderedPixels = await render(command, background: capturedImage);
      capturedImage.dispose();
      final outsideStrokeIndex = (2 * imageWidth + 2) * 4;

      expect(
        sourcePixels.sublist(outsideStrokeIndex, outsideStrokeIndex + 4),
        originalPixels.sublist(outsideStrokeIndex, outsideStrokeIndex + 4),
      );
      expect(
        renderedPixels.sublist(outsideStrokeIndex, outsideStrokeIndex + 4),
        originalPixels.sublist(outsideStrokeIndex, outsideStrokeIndex + 4),
      );
    });

    test(
      'does not replace a semi-transparent backdrop outside the stroke',
      () async {
        final source = await createSourceImage();
        final background = await createSemiTransparentImage();
        final backgroundData = await background.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (backgroundData == null) {
          throw StateError('Unable to read background pixels.');
        }
        final backgroundPixels = backgroundData.buffer.asUint8List(
          backgroundData.offsetInBytes,
          backgroundData.lengthInBytes,
        );
        final command = SmudgeCommand(
          await encodeImage(source),
          const [Offset(12, 12), Offset(20, 12)],
          Paint()..strokeWidth = 8,
          pressure: 50,
          drag: 50,
        );
        source.dispose();
        await command.prepareForRuntime();

        final renderedPixels = await render(command, background: background);
        background.dispose();
        final outsideStrokeIndex = (2 * imageWidth + 2) * 4;

        expect(
          renderedPixels.sublist(outsideStrokeIndex, outsideStrokeIndex + 4),
          backgroundPixels.sublist(outsideStrokeIndex, outsideStrokeIndex + 4),
        );
      },
    );

    test(
      'smudge project serialization reopens to the same rendered pixels',
      () async {
        tool = SmudgeTool(
          commandFactory: const CommandFactory(),
          commandManager: commandManager,
          type: ToolType.SMUDGE,
          captureImage: createSemiTransparentImage,
          getOptions: () => (pressure: 50, drag: 50),
        );
        await tool.onDown(const Offset(12, 12), Paint()..strokeWidth = 16);
        await tool.onDrag(const Offset(30, 12), Paint()..strokeWidth = 16);
        await tool.onUp(const Offset(30, 12), Paint()..strokeWidth = 16);
        final command = commandManager.undoStack.single as SmudgeCommand;
        final originalPixels = await render(command);
        final sourceCodec = await ui.instantiateImageCodec(
          command.sourceImageData,
        );
        final sourceFrame = await sourceCodec.getNextFrame();
        final sourcePixelData = await sourceFrame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (sourcePixelData == null) {
          throw StateError('Unable to inspect the serialized source image.');
        }
        final firstSourcePixel = sourcePixelData.offsetInBytes;
        expect(sourcePixelData.getUint8(firstSourcePixel + 3), 0);
        expect(sourceFrame.image.width, lessThan(imageWidth));
        expect(sourceFrame.image.height, lessThan(imageHeight));
        expect(command.imageOrigin, isNot(ui.Offset.zero));
        expect(command.initialSmudgeBuffer, hasLength(16 * 16 * 4));
        sourceFrame.image.dispose();
        sourceCodec.dispose();

        final project = CatrobatImage([command], imageWidth, imageHeight, '');
        final reopenedProject = CatrobatImage.fromBytes(project.toBytes());
        final reopenedCommand =
            reopenedProject.commands.single as SmudgeCommand;
        await reopenedCommand.prepareForRuntime();

        expect(await render(reopenedCommand), originalPixels);
      },
    );

    test('rejects smudge input outside the replay limits', () async {
      final excessivePressure = SmudgeCommand(
        Uint8List(0),
        const [],
        Paint()..strokeWidth = 8,
        pressure: 1000000000,
        drag: 50,
      );
      final excessivePoints = SmudgeCommand(
        Uint8List(0),
        List.filled(100001, Offset.zero),
        Paint(),
        pressure: 50,
        drag: 50,
      );

      await expectLater(
        excessivePressure.prepareForRuntime(),
        throwsFormatException,
      );
      await expectLater(
        excessivePoints.prepareForRuntime(),
        throwsFormatException,
      );
    });

    test('blends adjacent colors instead of drawing a tinted stroke', () async {
      tool = SmudgeTool(
        commandFactory: const CommandFactory(),
        commandManager: commandManager,
        type: ToolType.SMUDGE,
        captureImage: createSplitColorImage,
        getOptions: () => (pressure: 50, drag: 0),
      );

      await tool.onDown(const Offset(12, 20), Paint()..strokeWidth = 8);
      await tool.onDrag(const Offset(23, 20), Paint()..strokeWidth = 8);
      await tool.onUp(const Offset(23, 20), Paint()..strokeWidth = 8);
      final command = commandManager.undoStack.single as SmudgeCommand;

      final pixels = await render(command);
      final blendedPixel = (20 * imageWidth + 18) * 4;
      expect(pixels[blendedPixel], greaterThan(0));
      expect(pixels[blendedPixel + 2], greaterThan(0));
      expect(pixels[blendedPixel + 3], 255);
    });

    test(
      'places dabs consistently across pointer segment boundaries',
      () async {
        final source = await createSplitColorImage();
        final sourceData = await encodeImage(source);
        source.dispose();
        final paint = Paint()..strokeWidth = 8;
        final singleSegment = SmudgeCommand(
          sourceData,
          const [Offset(8, 20), Offset(32, 20)],
          paint,
          pressure: 50,
          drag: 50,
        );
        final multipleSegments = SmudgeCommand(
          sourceData,
          const [
            Offset(8, 20),
            Offset(12, 20),
            Offset(16, 20),
            Offset(20, 20),
            Offset(24, 20),
            Offset(28, 20),
            Offset(32, 20),
          ],
          paint,
          pressure: 50,
          drag: 50,
        );
        await singleSegment.prepareForRuntime();
        await multipleSegments.prepareForRuntime();

        final singleSegmentPixels = await render(singleSegment);
        final multipleSegmentPixels = await render(multipleSegments);
        for (var index = 0; index < singleSegmentPixels.length; index++) {
          expect(
            (multipleSegmentPixels[index] - singleSegmentPixels[index]).abs(),
            lessThanOrEqualTo(1),
          );
        }
      },
    );

    test('smear is clipped to the source image bounds', () async {
      final source = await createSourceImage();
      final command = SmudgeCommand(
        await encodeImage(source),
        const [Offset(12, 12), Offset(45, 12)],
        Paint()
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.square,
        pressure: 100,
        drag: 100,
      );
      source.dispose();
      await command.prepareForRuntime();

      final pixels = await render(command);

      expect(pixels, hasLength(imageWidth * imageHeight * 4));
      expect(pixels[(12 * imageWidth + 39) * 4 + 3], greaterThan(0));
    });
  });
}
