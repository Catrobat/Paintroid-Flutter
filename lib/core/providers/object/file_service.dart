import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxidized/oxidized.dart';
import 'package:path_provider/path_provider.dart';

import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';

abstract class IFileService {
  Future<Result<File, Failure>> save(String filename, Uint8List data);

  Future<Result<File, Failure>> saveToApplicationDirectory(
      String filename, Uint8List data);

  Future<Result<File, Failure>> pick();

  Result<File, Failure> getFile(String path);

  static final provider = Provider<IFileService>((ref) => FileService());

  Future<bool> checkIfFileExistsInApplicationDirectory(String fileName);

  Future<Result<FileSystemEntity, Failure>> deleteFileInApplicationDirectory(
      String fileName);

  /// Moves the file at [path] to [newFileName] in the application directory.
  /// Fails if another file already has that name.
  Future<Result<File, Failure>> renameFileInApplicationDirectory(
      String path, String newFileName);
}

class FileService with LoggableMixin implements IFileService {
  @override
  Future<Result<File, Failure>> pick() async {
    try {
      final result =
          await FilePicker.platform.pickFiles(allowCompression: false);
      if (result == null) {
        return const Result.err(LoadImageFailure.userCancelled);
      }
      if (result.files.single.path == null) {
        throw 'file path is null';
      } else {
        return Result.ok(File(result.files.single.path!));
      }
    } catch (err, stacktrace) {
      logger.severe('Could not load file', err, stacktrace);
      return const Result.err(LoadImageFailure.unidentified);
    }
  }

  @override
  Future<Result<File, Failure>> save(String filename, Uint8List data) async {
    try {
      final saveDirectory = await FilePicker.platform.getDirectoryPath();
      if (saveDirectory == null) {
        return const Result.err(SaveImageFailure.userCancelled);
      }
      final file =
          await File('$saveDirectory/$filename').create(recursive: true);
      return Result.ok(await file.writeAsBytes(data));
    } catch (err, stacktrace) {
      logger.severe('Could not save file', err, stacktrace);
      return const Result.err(SaveImageFailure.unidentified);
    }
  }

  Future<String> get _localPath async {
    final directory = await getApplicationDocumentsDirectory();
    return directory.path;
  }

  @override
  Future<bool> checkIfFileExistsInApplicationDirectory(String fileName) async {
    String saveDirectory = '${await _localPath}/$fileName';
    return File(saveDirectory).exists();
  }

  @override
  Future<Result<FileSystemEntity, Failure>> deleteFileInApplicationDirectory(
      String fileName) async {
    try {
      String saveDirectory = '${await _localPath}/$fileName';
      return Result.ok(await File(saveDirectory).delete());
    } catch (err, stacktrace) {
      logger.severe('Could not delete file', err, stacktrace);
      return const Result.err(SaveImageFailure.deletionFailed);
    }
  }

  @override
  Future<Result<File, Failure>> renameFileInApplicationDirectory(
      String path, String newFileName) async {
    try {
      final newFile = File('${await _localPath}/$newFileName');
      // On iOS, "Cat" and "cat" can be the same file.
      if (await newFile.exists() &&
          !await FileSystemEntity.identical(path, newFile.path)) {
        return const Result.err(SaveImageFailure.fileAlreadyExists);
      }
      await newFile.parent.create(recursive: true);
      return Result.ok(await File(path).rename(newFile.path));
    } catch (err, stacktrace) {
      logger.severe('Could not rename file', err, stacktrace);
      return const Result.err(SaveImageFailure.renamingFailed);
    }
  }

  @override
  Future<Result<File, Failure>> saveToApplicationDirectory(
      String filename, Uint8List data) async {
    try {
      String saveDirectory = '${await _localPath}/$filename';
      final file = await File(saveDirectory).create(recursive: true);
      return Result.ok(await file.writeAsBytes(data));
    } catch (err, stacktrace) {
      logger.severe('Could not save file', err, stacktrace);
      return const Result.err(SaveImageFailure.unidentified);
    }
  }

  @override
  Result<File, Failure> getFile(String path) {
    try {
      return Result.ok(File(path));
    } catch (err, stacktrace) {
      logger.severe('Could not load file', err, stacktrace);
      return const Result.err(LoadImageFailure.unidentified);
    }
  }
}
