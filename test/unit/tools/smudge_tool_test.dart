import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/smudge_tool_options_state_data.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';

import 'smudge_tool_test.mocks.dart';

@GenerateMocks([
  CanvasStateProvider,
  SmudgeToolOptionsStateProvider,
])
void main() {
  late SmudgeTool sut;
  late CommandManager commandManager;
  late MockCanvasStateProvider mockCanvasStateProvider;
  late MockSmudgeToolOptionsStateProvider mockOptionsProvider;

  Uint8List createSolidRgbaBytes(int width, int height, Color color) {
    final bytes = Uint8List(width * height * 4);
    final r = (color.r * 255).round();
    final g = (color.g * 255).round();
    final b = (color.b * 255).round();
    final a = (color.a * 255).round();
    for (int i = 0; i < width * height; i++) {
      final offset = i * 4;
      bytes[offset] = r;
      bytes[offset + 1] = g;
      bytes[offset + 2] = b;
      bytes[offset + 3] = a;
    }
    return bytes;
  }

  void setCanvasSnapshot(Uint8List? rgbaBytes, {Size size = const Size(100, 100)}) {
    when(mockCanvasStateProvider.currentState).thenReturn(
      CanvasStateData(
        size: size,
        commandManager: commandManager,
        graphicFactory: const GraphicFactory(),
        snapshotRgbaBytes: rgbaBytes,
      ),
    );
  }

  setUp(() {
    commandManager = CommandManager();
    mockCanvasStateProvider = MockCanvasStateProvider();
    mockOptionsProvider = MockSmudgeToolOptionsStateProvider();

    when(mockOptionsProvider.currentState).thenReturn(
      const SmudgeToolOptionsStateData(pressure: 50, drag: 50),
    );

    sut = SmudgeTool(
      commandFactory: const CommandFactory(),
      commandManager: commandManager,
      graphicFactory: const GraphicFactory(),
      canvasStateProvider: mockCanvasStateProvider,
      optionsStateProvider: mockOptionsProvider,
      type: ToolType.SMUDGE,
    );
  });

  group('SmudgeTool Unit Tests', () {
    test('Should return SMUDGE as ToolType', () {
      expect(sut.type, ToolType.SMUDGE);
    });

    test('Starting stroke on fully transparent canvas does nothing', () {
      final transparentBytes = createSolidRgbaBytes(100, 100, Colors.transparent);
      setCanvasSnapshot(transparentBytes);

      final paint = Paint()
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round;

      sut.onDown(const Offset(50, 50), paint);
      sut.onDrag(const Offset(70, 50), paint);
      sut.onUp(const Offset(70, 50), paint);

      expect(sut.isDrawing, false);
      expect(sut.hasActiveStroke, false);
      expect(commandManager.undoStack, isEmpty);
    });

    test('Starting stroke outside image bounds does nothing', () {
      final redBytes = createSolidRgbaBytes(100, 100, Colors.red);
      setCanvasSnapshot(redBytes);

      final paint = Paint()
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round;

      sut.onDown(const Offset(-10, 50), paint);
      sut.onDrag(const Offset(20, 50), paint);
      sut.onUp(const Offset(20, 50), paint);

      expect(commandManager.undoStack, isEmpty);
    });

    test('Starting stroke on opaque pixels creates one SmudgeCommand and dragging adds points', () {
      final blueBytes = createSolidRgbaBytes(100, 100, Colors.blue);
      setCanvasSnapshot(blueBytes);

      final paint = Paint()
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round;

      sut.onDown(const Offset(20, 50), paint);
      expect(sut.isDrawing, true);
      expect(sut.hasActiveStroke, true);
      expect(commandManager.undoStack.length, 1);
      expect(commandManager.undoStack.first, isA<SmudgeCommand>());

      final command = commandManager.undoStack.first as SmudgeCommand;
      final initialPoints = command.points.length;

      sut.onDrag(const Offset(50, 50), paint);
      expect(command.points.length, greaterThan(initialPoints));

      sut.onUp(const Offset(50, 50), paint);
      expect(sut.isDrawing, false);
      expect(commandManager.undoStack.length, 1);
    });

    test('Pressure and Drag options configure SmudgeCommand parameters', () {
      final greenBytes = createSolidRgbaBytes(100, 100, Colors.green);
      setCanvasSnapshot(greenBytes);

      when(mockOptionsProvider.currentState).thenReturn(
        const SmudgeToolOptionsStateData(pressure: 100, drag: 20),
      );

      final paint = Paint()
        ..strokeWidth = 50
        ..strokeCap = StrokeCap.square;

      sut.onDown(const Offset(50, 50), paint);
      final command = commandManager.undoStack.first as SmudgeCommand;

      expect(command.maxPressure, closeTo(1.0, 0.001));
      expect(command.maxSize, equals(50.0));
      expect(command.minSize, closeTo(10.0, 0.001));
    });

    test('onCancel discards active SmudgeCommand', () {
      final redBytes = createSolidRgbaBytes(100, 100, Colors.red);
      setCanvasSnapshot(redBytes);

      final paint = Paint()..strokeWidth = 20;
      sut.onDown(const Offset(50, 50), paint);
      expect(commandManager.undoStack.length, 1);

      sut.onCancel();
      expect(sut.isDrawing, false);
      expect(sut.hasActiveStroke, false);
      expect(commandManager.undoStack, isEmpty);
    });

    test('onUndo and onRedo delegate to CommandManager', () {
      final redBytes = createSolidRgbaBytes(100, 100, Colors.red);
      setCanvasSnapshot(redBytes);

      final paint = Paint()..strokeWidth = 20;
      sut.onDown(const Offset(50, 50), paint);
      sut.onUp(const Offset(50, 50), paint);
      expect(commandManager.undoStack.length, 1);

      sut.onUndo();
      expect(commandManager.undoStack, isEmpty);
      expect(commandManager.redoStack.length, 1);

      sut.onRedo();
      expect(commandManager.undoStack.length, 1);
      expect(commandManager.redoStack, isEmpty);
    });

    test('One-pixel patch picks up touched fractional pixel accurately', () {
      final bytes = Uint8List(20 * 20 * 4);
      final idx = (10 * 20 + 10) * 4;
      bytes[idx] = 255;
      bytes[idx + 1] = 40;
      bytes[idx + 2] = 20;
      bytes[idx + 3] = 255;
      setCanvasSnapshot(bytes, size: const Size(20, 20));

      final paint = Paint()
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;

      // Touch fractional point inside pixel (10, 10)
      sut.onDown(const Offset(10.2, 10.8), paint);

      expect(commandManager.undoStack.length, 1);
      final command = commandManager.undoStack.first as SmudgeCommand;
      final decoded = img.decodePng(command.imageData)!;
      expect(decoded.width, 1);
      expect(decoded.height, 1);
      final pixel = decoded.getPixel(0, 0);
      expect(img.getRed(pixel), 255);
      expect(img.getGreen(pixel), 40);
      expect(img.getBlue(pixel), 20);
      expect(img.getAlpha(pixel), 255);
    });

    test('Partially transparent pixels preserve straight RGB values in PNG', () {
      final bytes = Uint8List(20 * 20 * 4);
      for (int i = 0; i < 20 * 20; i++) {
        final offset = i * 4;
        bytes[offset] = 200;
        bytes[offset + 1] = 100;
        bytes[offset + 2] = 50;
        bytes[offset + 3] = 128;
      }
      setCanvasSnapshot(bytes, size: const Size(20, 20));

      final paint = Paint()
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.square;

      sut.onDown(const Offset(10, 10), paint);
      final command = commandManager.undoStack.single as SmudgeCommand;
      final decoded = img.decodePng(command.imageData)!;
      final pixel = decoded.getPixel(1, 1);
      expect(img.getRed(pixel), 200);
      expect(img.getGreen(pixel), 100);
      expect(img.getBlue(pixel), 50);
      expect(img.getAlpha(pixel), 128);
    });
  });
}
