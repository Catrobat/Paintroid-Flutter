import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/tools/helper/crop_algorithm.dart';
import 'package:paintroid/core/tools/helper/set_center_algorithm.dart';

Uint8List _rgbaBuffer(int width, int height, List<(int, int)> opaquePixels) {
  final buffer = Uint8List(width * height * 4);
  for (final (x, y) in opaquePixels) {
    final idx = (y * width + x) * 4;
    buffer[idx] = 255;
    buffer[idx + 3] = 255;
  }
  return buffer;
}

void main() {
  group('CropAlgorithm', () {
    const algorithm = CropAlgorithm();

    test('returns null for completely transparent image', () {
      final rgba = _rgbaBuffer(5, 5, []);
      expect(algorithm.cropFromRgba(rgba, 5, 5), isNull);
    });

    test('finds tightest bounds around opaque pixels', () {
      final rgba = _rgbaBuffer(6, 5, [(1, 2), (4, 1), (3, 4)]);
      final bounds = algorithm.cropFromRgba(rgba, 6, 5);
      expect(bounds, const PixelBounds(left: 1, top: 1, right: 4, bottom: 4));
      expect(bounds!.width, 4);
      expect(bounds.height, 4);
    });

    test('works on ui.Image via rawRgba readback', () async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const ui.Rect.fromLTWH(2, 3, 2, 1),
        ui.Paint()
          ..color = const ui.Color(0xFFFF0000)
          ..isAntiAlias = false,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(6, 6);
      picture.dispose();
      addTearDown(image.dispose);

      expect(
        await algorithm.crop(image),
        const PixelBounds(left: 2, top: 3, right: 3, bottom: 3),
      );
    });
  });

  group('SetCenterAlgorithm', () {
    const algorithm = SetCenterAlgorithm();

    test('computes symmetric bounds around tapped center', () {
      const opaque = PixelBounds(left: 2, top: 4, right: 10, bottom: 8);
      final bounds = algorithm.computeSymmetricBounds(
        opaque,
        const ui.Offset(4, 5),
      );
      expect(bounds, const PixelBounds(left: -2, top: 2, right: 10, bottom: 8));
    });

    test('returns null when image has no opaque pixels', () async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder);
      final picture = recorder.endRecording();
      final image = await picture.toImage(4, 4);
      picture.dispose();
      addTearDown(image.dispose);

      expect(await algorithm.crop(image, const ui.Offset(2, 2)), isNull);
    });
  });
}
