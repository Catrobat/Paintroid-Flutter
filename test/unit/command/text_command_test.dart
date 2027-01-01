import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/text_command.dart';

import 'text_command_test.mocks.dart';

@GenerateMocks([Canvas])
void main() {
  late MockCanvas mockCanvas;
  const Offset point = Offset(100, 100);
  const String text = 'Hello';
  const double fontSize = 20;
  const double rotationAngle = 0.0;
  final TextStyle style = const TextStyle(fontSize: fontSize, color: Colors.black);
  final Paint paint = Paint();

  setUp(() {
    mockCanvas = MockCanvas();
  });

  test('TextCommand: should call canvas methods to draw text', () {
    final command = TextCommand(
      point,
      text,
      style,
      fontSize,
      paint,
      rotationAngle: rotationAngle,
    );

    command.call(mockCanvas);

    verify(mockCanvas.save()).called(1);
    verify(mockCanvas.translate(point.dx, point.dy)).called(1);
    verify(mockCanvas.rotate(rotationAngle)).called(1);
    verify(mockCanvas.restore()).called(1);
  });

  test('keeps the lines of multiline text aligned to the left', () async {
    // The test font draws every letter as a filled square of 40 pixels.
    final command = TextCommand(
      const Offset(100, 60),
      'AAAA\nA',
      const TextStyle(color: Colors.red),
      40,
      Paint(),
      rotationAngle: 0,
    );
    final recorder = ui.PictureRecorder();
    command.call(Canvas(recorder));
    final image = await recorder.endRecording().toImage(200, 120);
    final data = (await image.toByteData())!;
    int alpha(int x, int y) => data.getUint8((y * 200 + x) * 4 + 3);
    // The second line covers x = 20 to 60. Centered it would be 80 to 120.
    expect(alpha(40, 80), 255);
    expect(alpha(100, 80), 0);
  });

  group('outline', () {
    const width = 200, height = 120;

    TextCommand createCommand({double? outlineWidth}) => TextCommand(
          const Offset(width / 2, height / 2),
          // The test font draws every letter as a filled square.
          'A',
          const TextStyle(color: Colors.red),
          80,
          Paint(),
          rotationAngle: 0,
          outlineWidth: outlineWidth,
        );

    Future<ByteData> render(TextCommand command) async {
      final recorder = ui.PictureRecorder();
      command.call(Canvas(recorder));
      final image = await recorder.endRecording().toImage(width, height);
      return (await image.toByteData())!;
    }

    Color pixel(ByteData data, int x, int y) {
      final i = (y * width + x) * 4;
      return Color.fromARGB(data.getUint8(i + 3), data.getUint8(i),
          data.getUint8(i + 1), data.getUint8(i + 2));
    }

    test('fills the text with white and draws the outline in the text color',
        () async {
      final data = await render(createCommand(outlineWidth: 10));
      // The letter covers x = 60 to 140.
      expect(pixel(data, 100, 60), const Color(0xFFFFFFFF));
      expect(pixel(data, 65, 60), Color(Colors.red.toARGB32()));
      expect(pixel(data, 135, 60), Color(Colors.red.toARGB32()));
      expect(pixel(data, 75, 60), const Color(0xFFFFFFFF));
    });

    test('does not draw outside of the text', () async {
      final plain = await render(createCommand());
      final outlined = await render(createCommand(outlineWidth: 10));
      for (var i = 3; i < plain.lengthInBytes; i += 4) {
        if (plain.getUint8(i) == 0) expect(outlined.getUint8(i), 0);
      }
    });

    test('is kept when the command is saved and loaded', () {
      final command = createCommand(outlineWidth: 2.5);
      final json = jsonDecode(jsonEncode(command)) as Map<String, dynamic>;
      expect(TextCommand.fromJson(json).outlineWidth, 2.5);
    });

    test('is off for images saved before the option existed', () {
      final json = createCommand(outlineWidth: 2.5).toJson()
        ..remove('outlineWidth');
      expect(TextCommand.fromJson(json).outlineWidth, isNull);
    });
  });
}
