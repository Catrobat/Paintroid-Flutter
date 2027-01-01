import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/models/image_meta_data.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/ora_service.dart';
import 'package:paintroid/core/providers/object/permission_service.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';

class SaveAsOraImage {
  final IImageService imageService;
  final IOraService oraService;
  final IFileService fileService;
  final IPermissionService permissionService;

  const SaveAsOraImage(
    this.imageService,
    this.oraService,
    this.fileService,
    this.permissionService,
  );

  static final provider = Provider((ref) {
    final imageService = ref.watch(IImageService.provider);
    final oraService = ref.watch(IOraService.provider);
    final fileService = ref.watch(IFileService.provider);
    final permissionService = ref.watch(IPermissionService.provider);
    return SaveAsOraImage(
      imageService,
      oraService,
      fileService,
      permissionService,
    );
  });

  Future<Result<File, Failure>> call(OraMetaData data, Image image) async {
    if (!(await permissionService.requestAccessToSharedFileStorage())) {
      return const Result.err(SaveImageFailure.permissionDenied);
    }
    final nameWithExt = '${data.name}.${data.format.extension}';
    return await imageService
        .exportAsPng(image)
        .andThen((pngBytes) => oraService.encodeOra(
              pngBytes,
              image.width,
              image.height,
            ))
        .andThenAsync((oraBytes) => fileService.save(nameWithExt, oraBytes));
  }
}
