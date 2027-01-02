import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FileService sut;
  const path = 'test/assets/images/test.png';
  final testPngFile = await rootBundle.load(path);
  const testDirectory = './test/assets/images';
  const channel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );
  final defaultBinaryMessenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  defaultBinaryMessenger.setMockMethodCallHandler(
      channel, (MethodCall methodCall) async => testDirectory);

  setUp(() async {
    sut = FileService();
  });

  test('Should provide valid FileService', () async {
    final container = ProviderContainer();
    final imageService = container.read(IFileService.provider);
    expect(imageService, isA<FileService>());
  });

  test('Should return file', () {
    final result = sut.getFile(path);
    final file = result.unwrapOrElse((failure) => fail(failure.message));
    expect(file, isA<File>());
  });

  test('Should save file to Application directory', () async {
    final result = await sut.saveToApplicationDirectory(
      'test1.png',
      testPngFile.buffer.asUint8List(),
    );
    final file = result.unwrapOrElse((failure) => fail(failure.message));
    expect(file, isA<File>());
  });

  test('Should save file to Application directory and delete it', () async {
    final result = await sut.saveToApplicationDirectory(
      'test1.png',
      testPngFile.buffer.asUint8List(),
    );
    final file = result.unwrapOrElse((failure) => fail(failure.message));
    expect(file, isA<File>());

    final resultDeleted =
        await sut.deleteFileInApplicationDirectory('test1.png');
    final deleted =
        resultDeleted.unwrapOrElse((failure) => fail(failure.message));
    expect(deleted, isA<FileSystemEntity>());
  });

  test('Should save file to Application directory and check should return true',
      () async {
    final fileDoesNotExist =
        await sut.checkIfFileExistsInApplicationDirectory('test1.png');

    expect(fileDoesNotExist, false);

    final result = await sut.saveToApplicationDirectory(
      'test1.png',
      testPngFile.buffer.asUint8List(),
    );
    final file = result.unwrapOrElse((failure) => fail(failure.message));
    expect(file, isA<File>());

    final fileExists =
        await sut.checkIfFileExistsInApplicationDirectory('test1.png');

    expect(fileExists, true);
  });

  group('Copy and delete files in Application directory', () {
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('file_service_test');
      defaultBinaryMessenger.setMockMethodCallHandler(
          channel, (MethodCall methodCall) async => directory.path);
    });

    tearDown(() {
      directory.deleteSync(recursive: true);
      defaultBinaryMessenger.setMockMethodCallHandler(
          channel, (MethodCall methodCall) async => testDirectory);
    });

    test('Should move the content to the new name', () async {
      final cat = File('${directory.path}/cat')..writeAsStringSync('cat');

      final result = await sut.copyInApplicationDirectory(cat.path, 'dog');

      final dog = result.unwrapOrElse((failure) => fail(failure.message));
      expect(dog.path, '${directory.path}/dog');
      expect(dog.readAsStringSync(), 'cat');
      expect(cat.readAsStringSync(), 'cat');
    });

    test('Should not replace another file', () async {
      final cat = File('${directory.path}/cat')..writeAsStringSync('cat');
      final dog = File('${directory.path}/dog')..writeAsStringSync('dog');

      final result = await sut.copyInApplicationDirectory(cat.path, 'dog');

      expect(result.unwrapErr(), SaveImageFailure.fileAlreadyExists);
      expect(cat.readAsStringSync(), 'cat');
      expect(dog.readAsStringSync(), 'dog');
    });

    test('Should allow changing only upper and lower case', () async {
      final cat = File('${directory.path}/cat')..writeAsStringSync('cat');

      final result = await sut.copyInApplicationDirectory(cat.path, 'Cat');

      expect(result.isOk(), true);
      // On a case-sensitive file system, "cat" is still there as well.
      final names = directory.listSync().map((e) => e.uri.pathSegments.last);
      expect(names, contains('Cat'));
    });

    test('Should return a failure when the file is missing', () async {
      final result = await sut.copyInApplicationDirectory(
          '${directory.path}/cat', 'dog');

      expect(result.unwrapErr(), SaveImageFailure.renamingFailed);
    });

    test('Should delete a file that is not used', () async {
      final cat = File('${directory.path}/cat')..writeAsStringSync('cat');
      final dog = File('${directory.path}/dog')..writeAsStringSync('dog');

      await sut.deleteFileIfUnused(cat.path, [dog.path]);

      expect(cat.existsSync(), false);
      expect(dog.existsSync(), true);
    });

    test('Should keep a file that is used', () async {
      final cat = File('${directory.path}/cat')..writeAsStringSync('cat');

      await sut.deleteFileIfUnused(cat.path, ['${directory.path}/x', cat.path]);

      expect(cat.existsSync(), true);
    });

    test('Should keep a file that is used under another path', () async {
      final cat = File('${directory.path}/cat')..writeAsStringSync('cat');
      final link = Link('${directory.path}/link')..createSync(directory.path);

      await sut.deleteFileIfUnused(cat.path, ['${link.path}/cat']);

      expect(cat.existsSync(), true);
    });
  });
}
