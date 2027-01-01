import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

import 'package:paintroid/core/providers/object/ora_service.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';

void main() {
  late OraService sut;

  Uint8List createTestPng(int width, int height, {int color = 0xFFFF0000}) {
    final image = img.Image(width, height);
    img.fill(image, color);
    return Uint8List.fromList(img.encodePng(image));
  }

  setUp(() {
    sut = OraService();
  });

  test('encodeOra produces valid OpenRaster archive structure', () {
    final pngBytes = createTestPng(400, 300);

    final result = sut.encodeOra(pngBytes, 400, 300);

    expect(result.isOk(), isTrue);
    final oraBytes = result.unwrap();
    final archive = ZipDecoder().decodeBytes(oraBytes);

    final mimeFile = archive.findFile('mimetype');
    expect(mimeFile, isNotNull);
    expect(utf8.decode(mimeFile!.content as List<int>), 'image/openraster');

    final stackFile = archive.findFile('stack.xml');
    expect(stackFile, isNotNull);
    final doc = XmlDocument.parse(
      utf8.decode(stackFile!.content as List<int>),
    );
    final imageEl = doc.findAllElements('image').single;
    expect(imageEl.getAttribute('w'), '400');
    expect(imageEl.getAttribute('h'), '300');
    final layerEl = doc.findAllElements('layer').single;
    expect(layerEl.getAttribute('src'), 'data/layer0.png');

    final layerFile = archive.findFile('data/layer0.png');
    expect(layerFile, isNotNull);
    expect(Uint8List.fromList(layerFile!.content as List<int>), pngBytes);

    final mergedFile = archive.findFile('mergedimage.png');
    expect(mergedFile, isNotNull);
    expect(Uint8List.fromList(mergedFile!.content as List<int>), pngBytes);

    final thumbFile = archive.findFile('Thumbnails/thumbnail.png');
    expect(thumbFile, isNotNull);
    final thumbImg = img.decodePng(thumbFile!.content as List<int>);
    expect(thumbImg, isNotNull);
    expect(thumbImg!.width, 256);
    expect(thumbImg.height, 192);
  });

  test('decodeOra extracts mergedimage.png when present', () {
    final pngBytes = createTestPng(32, 32);
    final oraBytes = sut.encodeOra(pngBytes, 32, 32).unwrap();

    final decoded = sut.decodeOra(oraBytes);

    expect(decoded.isOk(), isTrue);
    expect(decoded.unwrap(), pngBytes);
  });

  test('decodeOra composites visible layers when mergedimage.png is absent',
      () {
    final visibleLayer = createTestPng(16, 16, color: 0xFF00FF00);
    final hiddenLayer = createTestPng(16, 16, color: 0xFF0000FF);

    final archive = Archive();
    const stackXml = '''
<?xml version="1.0" encoding="UTF-8"?>
<image version="0.0.3" w="16" h="16">
  <stack>
    <layer name="Hidden" src="data/hidden.png" x="0" y="0" visibility="hidden" />
    <layer name="Visible" src="data/visible.png" x="0" y="0" visibility="visible" />
  </stack>
</image>
''';
    final stackBytes = utf8.encode(stackXml);
    archive.addFile(ArchiveFile('stack.xml', stackBytes.length, stackBytes));
    archive.addFile(
      ArchiveFile('data/hidden.png', hiddenLayer.length, hiddenLayer),
    );
    archive.addFile(
      ArchiveFile('data/visible.png', visibleLayer.length, visibleLayer),
    );
    final oraBytes = Uint8List.fromList(ZipEncoder().encode(archive)!);

    final decoded = sut.decodeOra(oraBytes);

    expect(decoded.isOk(), isTrue);
    final decodedImg = img.decodePng(decoded.unwrap());
    expect(decodedImg, isNotNull);
    expect(decodedImg!.width, 16);
    expect(decodedImg.height, 16);
    expect(decodedImg.getPixel(0, 0), 0xFF00FF00);
  });

  test('decodeOra returns invalidImage failure for corrupt bytes', () {
    final result = sut.decodeOra(Uint8List.fromList([1, 2, 3, 4]));

    expect(result.isErr(), isTrue);
    expect(result.unwrapErr(), LoadImageFailure.invalidImage);
  });
}
