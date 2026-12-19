import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/share_service.dart';
import 'package:paintroid/core/utils/failure.dart';

class ShareImage {
  final IImageService imageService;
  final IShareService shareService;

  const ShareImage(this.imageService, this.shareService);

  static final provider = Provider((ref) {
    final imageService = ref.watch(IImageService.provider);
    final shareService = ref.watch(IShareService.provider);
    return ShareImage(imageService, shareService);
  });

  /// Exports [image] as a png called [name].png and opens the share sheet.
  Future<Result<Unit, Failure>> call(
    String name,
    Image image, {
    Rect? sharePositionOrigin,
  }) async {
    return await imageService
        .exportAsPng(image)
        .andThenAsync(
          (imageBytes) => shareService.shareFile(
            '$name.png',
            imageBytes,
            sharePositionOrigin: sharePositionOrigin,
          ),
        );
  }
}
