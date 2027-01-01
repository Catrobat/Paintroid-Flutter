import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/providers/object/share_service.dart';
import 'package:paintroid/core/utils/failure.dart';

class ShareImage {
  final IShareService shareService;
  final DateTime Function() _clock;

  ShareImage(this.shareService, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final provider = Provider((ref) {
    final shareService = ref.watch(IShareService.provider);
    return ShareImage(shareService);
  });

  /// Opens the share sheet with [pngBytes].
  ///
  /// The file is named after [projectName] (with characters that are not
  /// allowed in file names replaced by `_`), or gets a timestamped name
  /// like `image_20260307_090504.png` when there is no project name.
  Future<Result<Unit, Failure>> call(
    String? projectName,
    Uint8List pngBytes, {
    Rect? sharePositionOrigin,
  }) {
    return shareService.shareFile(
      '${_fileNameFor(projectName)}.png',
      pngBytes,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  String _fileNameFor(String? projectName) {
    final safeName = (projectName ?? '')
        .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1F\x7F]'), '_')
        .replaceFirst(RegExp(r'^[.\s]+'), '')
        .trim();
    if (safeName.isNotEmpty) return safeName;
    final now = _clock();
    String two(int value) => value.toString().padLeft(2, '0');
    final date = '${now.year}${two(now.month)}${two(now.day)}';
    final time = '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    return 'image_${date}_$time';
  }
}
