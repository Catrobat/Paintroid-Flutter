import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/smudge_tool_options_state_data.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';

import '../serialization/utils/dummy_paint_factory.dart';

class _FakeCanvasStateProvider extends CanvasStateProvider {
  _FakeCanvasStateProvider(this._data);
  final CanvasStateData _data;

  @override
  CanvasStateData build() => _data;

  @override
  CanvasStateData get currentState => _data;
}

class _FakeSmudgeOptionsProvider extends SmudgeToolOptionsStateProvider {
  _FakeSmudgeOptionsProvider(this._options);
  final SmudgeToolOptionsStateData _options;

  @override
  SmudgeToolOptionsStateData build() => _options;

  @override
  SmudgeToolOptionsStateData get currentState => _options;
}

void main() {
  Uint8List createRedPatchPng(int size) {
    final patch = img.Image(size, size);
    img.fill(patch, img.getColor(255, 0, 0, 255));
    return Uint8List.fromList(img.encodePng(patch));
  }

  Future<ui.Image> createNonuniformImage(int width, int height) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
      ui.Paint()..color = const Color(0xFFFF0000),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
      ui.Paint()..color = const Color(0x800000FF),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  }

  Future<ui.Image> renderCommandToImage(
    SmudgeCommand command, {
    bool prepare = true,
    int width = 100,
    int height = 100,
  }) async {
    if (prepare) {
      await command.prepareForRuntime();
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    command(canvas);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  }

  Future<Color> getPixel(ui.Image image, int x, int y) async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final bytes = byteData!.buffer.asUint8List();
    final idx = (y * image.width + x) * 4;
    return Color.fromARGB(
      bytes[idx + 3],
      bytes[idx],
      bytes[idx + 1],
      bytes[idx + 2],
    );
  }

  group('SmudgeCommand Unit Tests', () {
    test('JSON roundtrip preserves properties and matches live vs reopened scaled pixels',
        () async {
      final sourceImage = await createNonuniformImage(40, 40);
      final byteData =
          await sourceImage.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      final snapshotBytes = byteData!.buffer.asUint8List();

      final commandManager = CommandManager();
      final canvasData = CanvasStateData(
        size: const Size(40, 40),
        cachedImage: sourceImage,
        snapshotRgbaBytes: snapshotBytes,
        commandManager: commandManager,
        graphicFactory: const GraphicFactory(),
      );

      final tool = SmudgeTool(
        commandFactory: const CommandFactory(),
        commandManager: commandManager,
        graphicFactory: const GraphicFactory(),
        canvasStateProvider: _FakeCanvasStateProvider(canvasData),
        optionsStateProvider: _FakeSmudgeOptionsProvider(
          const SmudgeToolOptionsStateData(pressure: 80, drag: 50),
        ),
        type: ToolType.SMUDGE,
      );

      final paint = Paint()
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.square;

      // Fractional capture position across nonuniform red/semi-transparent-blue seam.
      tool.onDown(const Offset(20.3, 20.7), paint);
      tool.onDrag(const Offset(35.3, 20.7), paint);
      tool.onUp(const Offset(35.3, 20.7), paint);

      final original = commandManager.undoStack.single as SmudgeCommand;

      final jsonMap = original.toJson();
      expect(jsonMap['type'], SerializerType.SMUDGE_COMMAND);

      final restored = Command.fromJson(jsonMap);
      expect(restored, isA<SmudgeCommand>());

      final restoredSmudge = restored as SmudgeCommand;
      expect(DummyPaintFactory.comparePaint(restoredSmudge.paint, original.paint), isTrue);
      expect(restoredSmudge.imageData, equals(original.imageData));
      expect(restoredSmudge.points, equals(original.points));
      expect(restoredSmudge.maxPressure, equals(original.maxPressure));
      expect(restoredSmudge.maxSize, equals(original.maxSize));
      expect(restoredSmudge.minSize, equals(original.minSize));
      expect(restoredSmudge.canvasWidth, equals(original.canvasWidth));
      expect(restoredSmudge.canvasHeight, equals(original.canvasHeight));
      expect(restoredSmudge.version, equals(original.version));
      expect(restoredSmudge.type, equals(original.type));

      // Render original via live _runtimePicture (prepare: false) and restored via _runtimeImage (prepare: true).
      final imgLive = await renderCommandToImage(
        original,
        prepare: false,
        width: 40,
        height: 40,
      );
      final imgReopened = await renderCommandToImage(
        restoredSmudge,
        prepare: true,
        width: 40,
        height: 40,
      );

      final liveBytes =
          (await imgLive.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();
      final reopenedBytes =
          (await imgReopened.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();

      expect(reopenedBytes, equals(liveBytes));
    });

    test('round-cap live vs reopened scaled pixels match across partial-alpha boundary',
        () async {
      final sourceImage = await createNonuniformImage(40, 40);
      final byteData =
          await sourceImage.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      final snapshotBytes = byteData!.buffer.asUint8List();

      final commandManager = CommandManager();
      final canvasData = CanvasStateData(
        size: const Size(40, 40),
        cachedImage: sourceImage,
        snapshotRgbaBytes: snapshotBytes,
        commandManager: commandManager,
        graphicFactory: const GraphicFactory(),
      );

      final tool = SmudgeTool(
        commandFactory: const CommandFactory(),
        commandManager: commandManager,
        graphicFactory: const GraphicFactory(),
        canvasStateProvider: _FakeCanvasStateProvider(canvasData),
        optionsStateProvider: _FakeSmudgeOptionsProvider(
          const SmudgeToolOptionsStateData(pressure: 85, drag: 40),
        ),
        type: ToolType.SMUDGE,
      );

      final paint = Paint()
        ..strokeWidth = 17
        ..strokeCap = StrokeCap.round;

      tool.onDown(const Offset(20.4, 20.6), paint);
      tool.onDrag(const Offset(34.4, 20.6), paint);
      tool.onUp(const Offset(34.4, 20.6), paint);

      final original = commandManager.undoStack.single as SmudgeCommand;
      final restored = Command.fromJson(original.toJson()) as SmudgeCommand;

      final imgLive = await renderCommandToImage(
        original,
        prepare: false,
        width: 40,
        height: 40,
      );
      final imgReopened = await renderCommandToImage(
        restored,
        prepare: true,
        width: 40,
        height: 40,
      );

      final liveBytes =
          (await imgLive.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();
      final reopenedBytes =
          (await imgReopened.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();

      expect(reopenedBytes, equals(liveBytes));
    });

    test('runtimePicture fallback renders identically to prepareForRuntime image',
        () async {
      final sourceImage = await createNonuniformImage(40, 40);
      final byteData = await sourceImage.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba);
      final bytes = byteData!.buffer.asUint8List();

      // Extract 16x16 straight-RGBA patch starting at (12, 12) across red/blue seam.
      const int patchSize = 16;
      const int startX = 12;
      const int startY = 12;
      final patch = img.Image(patchSize, patchSize);
      for (int py = 0; py < patchSize; py++) {
        for (int px = 0; px < patchSize; px++) {
          final idx = ((startY + py) * 40 + (startX + px)) * 4;
          patch.setPixelRgba(
            px,
            py,
            bytes[idx],
            bytes[idx + 1],
            bytes[idx + 2],
            bytes[idx + 3],
          );
        }
      }
      final pngBytes = Uint8List.fromList(img.encodePng(patch));

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        sourceImage,
        ui.Rect.fromLTWH(
          startX.toDouble(),
          startY.toDouble(),
          patchSize.toDouble(),
          patchSize.toDouble(),
        ),
        ui.Rect.fromLTWH(0, 0, patchSize.toDouble(), patchSize.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.none,
      );
      final picture = recorder.endRecording();

      final paint = Paint()
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.square;

      final liveWithPicture = SmudgeCommand(
        paint,
        pngBytes,
        [const Offset(20.3, 20.7), const Offset(28.3, 20.7), const Offset(35.3, 20.7)],
        0.97,
        16.0,
        8.0,
        40.0,
        40.0,
        runtimePicture: picture,
      );
      final restored = Command.fromJson(liveWithPicture.toJson()) as SmudgeCommand;

      final imgLive = await renderCommandToImage(
        liveWithPicture,
        prepare: false,
        width: 40,
        height: 40,
      );
      final imgRestored = await renderCommandToImage(
        restored,
        prepare: true,
        width: 40,
        height: 40,
      );

      final liveBytes =
          (await imgLive.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();
      final restoredBytes =
          (await imgRestored.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();
      expect(restoredBytes, equals(liveBytes));
    });

    test('Smear fades along the stroke', () async {
      final pngBytes = createRedPatchPng(20);
      final paint = Paint()
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.square;

      final points = List.generate(
        25,
        (i) => Offset(20.0 + i * 3.0, 50.0),
      );

      final command = SmudgeCommand(
        paint,
        pngBytes,
        points,
        0.9,
        20.0,
        10.0,
        200.0,
        100.0,
      );

      final rendered = await renderCommandToImage(command, width: 200, height: 100);
      final startColor = await getPixel(rendered, 20, 50);
      final endColor = await getPixel(rendered, 92, 50);

      expect(startColor.a, greaterThan(endColor.a));
    });

    test('Smear narrows from maxSize toward minSize along the stroke', () async {
      final pngBytes = createRedPatchPng(40);
      final paint = Paint()
        ..strokeWidth = 40
        ..strokeCap = StrokeCap.square;

      final points = List.generate(
        20,
        (i) => Offset(30.0 + i * 4.0, 50.0),
      );

      final command = SmudgeCommand(
        paint,
        pngBytes,
        points,
        1.0,
        40.0,
        8.0,
        200.0,
        100.0,
      );

      final rendered = await renderCommandToImage(command, width: 200, height: 100);

      // 15px off-center at start (halfWidth=20): should be colored
      final startEdge = await getPixel(rendered, 30, 35);
      // 15px off-center at end (halfWidth=4): should be transparent
      final endEdge = await getPixel(rendered, 106, 35);

      expect(startEdge.a, greaterThan(0));
      expect(endEdge.a, equals(0));
    });

    test('Never draws outside canvas bounds', () async {
      final pngBytes = createRedPatchPng(40);
      final paint = Paint()
        ..strokeWidth = 40
        ..strokeCap = StrokeCap.square;

      final command = SmudgeCommand(
        paint,
        pngBytes,
        [const Offset(95, 50), const Offset(115, 50)],
        0.95,
        40.0,
        20.0,
        100.0,
        100.0,
      );

      final rendered = await renderCommandToImage(command, width: 150, height: 100);
      final insidePixel = await getPixel(rendered, 98, 50);
      final outsidePixel = await getPixel(rendered, 105, 50);

      expect(insidePixel.a, greaterThan(0));
      expect(outsidePixel.a, equals(0));
    });
  });
}
