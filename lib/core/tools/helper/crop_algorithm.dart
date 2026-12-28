import 'dart:typed_data';
import 'dart:ui' as ui;

class PixelBounds {
  final int left;
  final int top;
  final int right;
  final int bottom;

  const PixelBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  int get width => right - left + 1;
  int get height => bottom - top + 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PixelBounds &&
          left == other.left &&
          top == other.top &&
          right == other.right &&
          bottom == other.bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'PixelBounds($left, $top, $right, $bottom)';
}

class CropAlgorithm {
  const CropAlgorithm();

  Future<PixelBounds?> crop(ui.Image? image) async {
    if (image == null || image.width <= 0 || image.height <= 0) {
      return null;
    }
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      return null;
    }
    return cropFromRgba(
      byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      ),
      image.width,
      image.height,
    );
  }

  PixelBounds? cropFromRgba(Uint8List rgba, int width, int height) {
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return null;
    }
    int? top;
    int? bottom;
    int? left;
    int? right;

    for (var y = 0; y < height; y++) {
      final rowOffset = y * width * 4;
      for (var x = 0; x < width; x++) {
        final alpha = rgba[rowOffset + x * 4 + 3];
        if (alpha != 0) {
          top ??= y;
          bottom = y;
          if (left == null || x < left) {
            left = x;
          }
          if (right == null || x > right) {
            right = x;
          }
        }
      }
    }

    if (top == null || bottom == null || left == null || right == null) {
      return null;
    }
    return PixelBounds(left: left, top: top, right: right, bottom: bottom);
  }
}
