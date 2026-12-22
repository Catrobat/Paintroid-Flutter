import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/models/image_meta_data.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/ora_service.dart';
import 'package:paintroid/core/providers/object/permission_service.dart';
import 'package:paintroid/core/providers/object/save_as_ora_image.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';

class _FakeImage extends Fake implements ui.Image {
  @override
  int get width => 10;

  @override
  int get height => 20;
}

class _FakeImageService extends Fake implements IImageService {
  Result<Uint8List, Failure> exportResult = Result.ok(Uint8List.fromList([1]));

  @override
  Future<Result<Uint8List, Failure>> exportAsPng(ui.Image image) async =>
      exportResult;
}

class _FakeOraService extends Fake implements IOraService {
  Result<Uint8List, Failure> encodeResult = Result.ok(Uint8List.fromList([2]));

  @override
  Result<Uint8List, Failure> encodeOra(
    Uint8List pngBytes,
    int width,
    int height,
  ) =>
      encodeResult;
}

class _FakeFileService extends Fake implements IFileService {
  String? savedFileName;
  Uint8List? savedBytes;
  Result<File, Failure> saveResult = Result.ok(File('test.ora'));

  @override
  Future<Result<File, Failure>> save(String filename, Uint8List data) async {
    savedFileName = filename;
    savedBytes = data;
    return saveResult;
  }
}

class _FakePermissionService extends Fake implements IPermissionService {
  bool granted = true;

  @override
  Future<bool> requestAccessToSharedFileStorage() async => granted;
}

void main() {
  late _FakeImageService imageService;
  late _FakeOraService oraService;
  late _FakeFileService fileService;
  late _FakePermissionService permissionService;
  late SaveAsOraImage sut;

  setUp(() {
    imageService = _FakeImageService();
    oraService = _FakeOraService();
    fileService = _FakeFileService();
    permissionService = _FakePermissionService();
    sut = SaveAsOraImage(
      imageService,
      oraService,
      fileService,
      permissionService,
    );
  });

  test('returns permissionDenied when storage permission is denied', () async {
    permissionService.granted = false;

    final result = await sut(const OraMetaData('artwork'), _FakeImage());

    expect(result.isErr(), isTrue);
    expect(result.unwrapErr(), SaveImageFailure.permissionDenied);
    expect(fileService.savedFileName, isNull);
  });

  test('exports PNG, encodes ORA, and saves with .ora extension', () async {
    final expectedBytes = Uint8List.fromList([10, 20, 30]);
    oraService.encodeResult = Result.ok(expectedBytes);

    final result = await sut(const OraMetaData('artwork'), _FakeImage());

    expect(result.isOk(), isTrue);
    expect(fileService.savedFileName, 'artwork.ora');
    expect(fileService.savedBytes, expectedBytes);
  });

  test('propagates error when exportAsPng fails', () async {
    imageService.exportResult = const Result.err(SaveImageFailure.unidentified);

    final result = await sut(const OraMetaData('artwork'), _FakeImage());

    expect(result.isErr(), isTrue);
    expect(result.unwrapErr(), SaveImageFailure.unidentified);
    expect(fileService.savedFileName, isNull);
  });
}
