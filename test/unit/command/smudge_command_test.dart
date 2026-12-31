import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';

import '../serialization/utils/dummy_paint_factory.dart';

void main() {
  Uint8List createRedPatchPng(int size) {
    final patch = img.Image(size, size);
    img.fill(patch, img.getColor(255, 0, 0, 255));
    return Uint8List.fromList(img.encodePng(patch));
  }

  Future<ui.Image> renderCommandToImage(
    SmudgeCommand command, {
    int width = 100,
    int height = 100,
  }) async {
    await command.prepareForRuntime();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    command(canvas);
    final picture = recorder.endRecording();
    return picture.toImage(width, height);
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
    test('JSON roundtrip preserves smudge command properties', () async {
      final pngBytes = createRedPatchPng(20);
      final paint = Paint()
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round;

      final original = SmudgeCommand(
        paint,
        pngBytes,
        [const Offset(10, 10), const Offset(20, 10), const Offset(30, 10)],
        0.925,
        20.0,
        10.0,
        100.0,
        100.0,
      );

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

      final imgOriginal = await renderCommandToImage(original);
      final imgRestored = await renderCommandToImage(restoredSmudge);

      final pOriginal = await getPixel(imgOriginal, 20, 10);
      final pRestored = await getPixel(imgRestored, 20, 10);
      expect(pRestored.toARGB32(), equals(pOriginal.toARGB32()));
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
