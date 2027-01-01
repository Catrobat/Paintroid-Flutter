import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/crop_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';

Future<ui.Image> _buildPixelImage(
  int width,
  int height,
  void Function(ui.Canvas canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  paint(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _toRgba(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

int _pixelAt(Uint8List rgba, int width, int x, int y) {
  final idx = (y * width + x) * 4;
  return (rgba[idx + 3] << 24) |
      (rgba[idx] << 16) |
      (rgba[idx + 1] << 8) |
      rgba[idx + 2];
}

void _drawPixel(ui.Canvas canvas, int x, int y, int argb) {
  canvas.drawRect(
    ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
    ui.Paint()
      ..color = ui.Color(argb)
      ..isAntiAlias = false,
  );
}

void main() {
  const red = 0xFFFF0000;
  const blue = 0xFF0000FF;
  const green = 0xFF00FF00;

  group('CropCommand', () {
    test('crops image to inclusive bounds', () async {
      final source = await _buildPixelImage(4, 4, (canvas) {
        _drawPixel(canvas, 2, 1, red);
      });
      addTearDown(source.dispose);

      final command = CropCommand(1, 1, 3, 2, 100);
      expect(command.isValidFor(const ui.Size(4, 4)), isTrue);
      expect(command.transformSize(const ui.Size(4, 4)), const ui.Size(3, 2));

      final cropped = await command.apply(source, const ui.Size(4, 4));
      addTearDown(cropped!.dispose);
      expect(cropped.width, 3);
      expect(cropped.height, 2);

      final rgba = await _toRgba(cropped);
      expect(_pixelAt(rgba, 3, 1, 0), red);
      expect(_pixelAt(rgba, 3, 0, 0), 0);
    });

    test(
      'enlarges image with transparent padding outside original bounds',
      () async {
        final source = await _buildPixelImage(2, 2, (canvas) {
          _drawPixel(canvas, 0, 0, blue);
        });
        addTearDown(source.dispose);

        final command = CropCommand(-1, -2, 2, 2, 100);
        final enlarged = await command.apply(source, const ui.Size(2, 2));
        addTearDown(enlarged!.dispose);
        expect(enlarged.width, 4);
        expect(enlarged.height, 5);

        final rgba = await _toRgba(enlarged);
        expect(_pixelAt(rgba, 4, 1, 2), blue);
        expect(_pixelAt(rgba, 4, 0, 0), 0);
      },
    );

    test('rejects invalid, off-canvas, no-op, and oversized bounds', () {
      const size = ui.Size(10, 10);
      expect(CropCommand(0, 0, 9, 9, 1000).isValidFor(size), isFalse);
      expect(CropCommand(5, 0, 4, 9, 1000).isValidFor(size), isFalse);
      expect(CropCommand(10, 0, 12, 5, 1000).isValidFor(size), isFalse);
      expect(CropCommand(-5, 0, -1, 5, 1000).isValidFor(size), isFalse);
      expect(CropCommand(0, 0, 9, 10, 100).isValidFor(size), isFalse);
      expect(
        CropCommand(0, 0, 0x7FFFFFFF, 0x7FFFFFFF, 100).isValidFor(size),
        isFalse,
      );
    });

    test('round-trips JSON through Command.fromJson', () {
      final cmd = CropCommand(-2, 3, 20, 30, 5000);
      final decoded = Command.fromJson(cmd.toJson());
      expect(decoded, equals(cmd));
    });
  });

  group('ResizeCommand', () {
    test('scales image to requested dimensions and preserves color', () async {
      final source = await _buildPixelImage(4, 4, (canvas) {
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 4, 4),
          ui.Paint()..color = const ui.Color(green),
        );
      });
      addTearDown(source.dispose);

      final command = ResizeCommand(8, 6);
      expect(command.transformSize(const ui.Size(4, 4)), const ui.Size(8, 6));

      final resized = await command.apply(source, const ui.Size(4, 4));
      addTearDown(resized!.dispose);
      expect(resized.width, 8);
      expect(resized.height, 6);
      final rgba = await _toRgba(resized);
      expect(_pixelAt(rgba, 8, 4, 3), green);
    });

    test('ignores non-positive dimensions', () async {
      final source = await _buildPixelImage(2, 2, (_) {});
      addTearDown(source.dispose);
      final cmd = ResizeCommand(0, 4);
      expect(cmd.transformSize(const ui.Size(2, 2)), const ui.Size(2, 2));
      expect(await cmd.apply(source, const ui.Size(2, 2)), same(source));
    });

    test('round-trips JSON through Command.fromJson', () {
      final cmd = ResizeCommand(120, 240);
      expect(Command.fromJson(cmd.toJson()), equals(cmd));
    });
  });

  group('RotateCommand', () {
    test('rotates right 90 degrees and swaps dimensions', () async {
      final source = await _buildPixelImage(4, 2, (canvas) {
        _drawPixel(canvas, 0, 0, red);
      });
      addTearDown(source.dispose);

      final command = RotateCommand(RotateDirection.rotateRight);
      expect(command.transformSize(const ui.Size(4, 2)), const ui.Size(2, 4));

      final rotated = await command.apply(source, const ui.Size(4, 2));
      addTearDown(rotated!.dispose);
      expect(rotated.width, 2);
      expect(rotated.height, 4);
      final rgba = await _toRgba(rotated);
      expect(_pixelAt(rgba, 2, 1, 0), red);
    });

    test('rotates left 90 degrees and swaps dimensions', () async {
      final source = await _buildPixelImage(4, 2, (canvas) {
        _drawPixel(canvas, 0, 0, blue);
      });
      addTearDown(source.dispose);

      final command = RotateCommand(RotateDirection.rotateLeft);
      final rotated = await command.apply(source, const ui.Size(4, 2));
      addTearDown(rotated!.dispose);
      expect(rotated.width, 2);
      expect(rotated.height, 4);
      final rgba = await _toRgba(rotated);
      expect(_pixelAt(rgba, 2, 0, 3), blue);
    });

    test('round-trips JSON through Command.fromJson', () {
      final cmd = RotateCommand(RotateDirection.rotateLeft);
      expect(Command.fromJson(cmd.toJson()), equals(cmd));
    });
  });

  group('FlipCommand', () {
    test(
      'flipHorizontal mirrors top to bottom matching native Pocket Paint',
      () async {
        final source = await _buildPixelImage(4, 4, (canvas) {
          _drawPixel(canvas, 2, 0, red);
        });
        addTearDown(source.dispose);

        final command = FlipCommand(FlipDirection.flipHorizontal);
        final flipped = await command.apply(source, const ui.Size(4, 4));
        addTearDown(flipped!.dispose);
        final rgba = await _toRgba(flipped);
        expect(_pixelAt(rgba, 4, 2, 3), red);
        expect(_pixelAt(rgba, 4, 2, 0), 0);
      },
    );

    test(
      'flipVertical mirrors left to right matching native Pocket Paint',
      () async {
        final source = await _buildPixelImage(4, 4, (canvas) {
          _drawPixel(canvas, 0, 2, blue);
        });
        addTearDown(source.dispose);

        final command = FlipCommand(FlipDirection.flipVertical);
        final flipped = await command.apply(source, const ui.Size(4, 4));
        addTearDown(flipped!.dispose);
        final rgba = await _toRgba(flipped);
        expect(_pixelAt(rgba, 4, 3, 2), blue);
        expect(_pixelAt(rgba, 4, 0, 2), 0);
      },
    );

    test('round-trips JSON through Command.fromJson', () {
      final cmd = FlipCommand(FlipDirection.flipVertical);
      expect(Command.fromJson(cmd.toJson()), equals(cmd));
    });
  });
}
