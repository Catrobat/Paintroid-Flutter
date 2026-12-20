import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxidized/oxidized.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/share_image_failure.dart';

abstract class IShareService {
  /// Writes [data] to a temporary file called [fileName] and opens the
  /// platform's native share sheet for it.
  ///
  /// [sharePositionOrigin] is where the share sheet points to on iPad.
  Future<Result<Unit, Failure>> shareFile(
    String fileName,
    Uint8List data, {
    Rect? sharePositionOrigin,
  });

  static final provider = Provider<IShareService>((ref) => ShareService());
}

class ShareService with LoggableMixin implements IShareService {
  @override
  Future<Result<Unit, Failure>> shareFile(
    String fileName,
    Uint8List data, {
    Rect? sharePositionOrigin,
  }) async {
    try {
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/$fileName');
      await file.writeAsBytes(data, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
      return const Result.ok(unit);
    } catch (err, stacktrace) {
      logger.severe('Could not share file', err, stacktrace);
      return const Result.err(ShareImageFailure.unidentified);
    }
  }
}
