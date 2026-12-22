import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:oxidized/oxidized.dart';
import 'package:xml/xml.dart';

import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';

abstract class IOraService {
  Result<Uint8List, Failure> encodeOra(
    Uint8List pngBytes,
    int width,
    int height,
  );

  Result<Uint8List, Failure> decodeOra(Uint8List oraBytes);

  static final provider = Provider<IOraService>((ref) => OraService());
}

class OraService with LoggableMixin implements IOraService {
  static const _mimeType = 'image/openraster';
  static const _mimeTypeFileName = 'mimetype';
  static const _stackFileName = 'stack.xml';
  static const _layerFileName = 'data/layer0.png';
  static const _mergedImageFileName = 'mergedimage.png';
  static const _thumbnailFileName = 'Thumbnails/thumbnail.png';
  static const _maxThumbnailDimension = 256;

  @override
  Result<Uint8List, Failure> encodeOra(
    Uint8List pngBytes,
    int width,
    int height,
  ) {
    try {
      final archive = Archive();

      final mimeBytes = utf8.encode(_mimeType);
      archive.addFile(
        ArchiveFile.noCompress(_mimeTypeFileName, mimeBytes.length, mimeBytes),
      );

      final stackXml = _buildStackXml(width, height);
      final stackBytes = utf8.encode(stackXml);
      archive.addFile(
        ArchiveFile(_stackFileName, stackBytes.length, stackBytes),
      );

      archive.addFile(
        ArchiveFile(_layerFileName, pngBytes.length, pngBytes),
      );
      archive.addFile(
        ArchiveFile(_mergedImageFileName, pngBytes.length, pngBytes),
      );

      final thumbnailBytes = _createThumbnail(pngBytes, width, height);
      if (thumbnailBytes != null) {
        archive.addFile(
          ArchiveFile(
            _thumbnailFileName,
            thumbnailBytes.length,
            thumbnailBytes,
          ),
        );
      }

      final encoded = ZipEncoder().encode(archive);
      if (encoded == null) {
        return const Result.err(SaveImageFailure.unidentified);
      }
      return Result.ok(Uint8List.fromList(encoded));
    } catch (err, stacktrace) {
      logger.severe('Could not encode to .ora', err, stacktrace);
      return const Result.err(SaveImageFailure.unidentified);
    }
  }

  @override
  Result<Uint8List, Failure> decodeOra(Uint8List oraBytes) {
    try {
      final archive = ZipDecoder().decodeBytes(oraBytes);

      final mergedFile = archive.findFile(_mergedImageFileName);
      if (mergedFile != null) {
        return Result.ok(Uint8List.fromList(mergedFile.content as List<int>));
      }

      final stackFile = archive.findFile(_stackFileName);
      if (stackFile == null) {
        return const Result.err(LoadImageFailure.invalidImage);
      }

      final stackXml = utf8.decode(stackFile.content as List<int>);
      final document = XmlDocument.parse(stackXml);
      final imageElement = document.findAllElements('image').firstOrNull;
      final width = int.tryParse(imageElement?.getAttribute('w') ?? '') ?? 0;
      final height = int.tryParse(imageElement?.getAttribute('h') ?? '') ?? 0;

      final layers = document.findAllElements('layer').toList().reversed;
      img.Image? composite;

      for (final layer in layers) {
        final visibility = layer.getAttribute('visibility');
        if (visibility == 'hidden') continue;

        final src = layer.getAttribute('src');
        if (src == null) continue;

        final layerFile = archive.findFile(src);
        if (layerFile == null) continue;

        final decodedLayer = img.decodePng(layerFile.content as List<int>);
        if (decodedLayer == null) continue;

        composite ??= img.Image(
          width > 0 ? width : decodedLayer.width,
          height > 0 ? height : decodedLayer.height,
        );

        final x = int.tryParse(layer.getAttribute('x') ?? '') ?? 0;
        final y = int.tryParse(layer.getAttribute('y') ?? '') ?? 0;
        img.copyInto(composite, decodedLayer, dstX: x, dstY: y);
      }

      if (composite == null) {
        return const Result.err(LoadImageFailure.invalidImage);
      }

      return Result.ok(Uint8List.fromList(img.encodePng(composite)));
    } catch (err, stacktrace) {
      logger.severe('Could not decode .ora file', err, stacktrace);
      return const Result.err(LoadImageFailure.invalidImage);
    }
  }

  String _buildStackXml(int width, int height) {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');
    builder.element(
      'image',
      attributes: {
        'version': '0.0.3',
        'w': width.toString(),
        'h': height.toString(),
      },
      nest: () {
        builder.element(
          'stack',
          nest: () {
            builder.element(
              'layer',
              attributes: {
                'name': 'Layer 0',
                'src': _layerFileName,
                'x': '0',
                'y': '0',
                'opacity': '1.0',
                'visibility': 'visible',
              },
            );
          },
        );
      },
    );
    return builder.buildDocument().toXmlString(pretty: true);
  }

  Uint8List? _createThumbnail(Uint8List pngBytes, int width, int height) {
    if (width <= 0 || height <= 0) return null;
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) return null;

    final maxDim = math.max(width, height);
    if (maxDim <= _maxThumbnailDimension) {
      return pngBytes;
    }

    final scale = _maxThumbnailDimension / maxDim;
    final thumbWidth = math.max(1, (width * scale).round());
    final thumbHeight = math.max(1, (height * scale).round());
    final resized = img.copyResize(
      decoded,
      width: thumbWidth,
      height: thumbHeight,
    );
    return Uint8List.fromList(img.encodePng(resized));
  }
}
