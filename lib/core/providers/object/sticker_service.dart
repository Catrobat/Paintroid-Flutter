import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';

abstract class IStickerService {
  Future<Result<ui.Image, Failure>> downloadSticker(String url);

  static final provider = Provider<IStickerService>((ref) {
    final imageService = ref.watch(IImageService.provider);
    return StickerService(imageService);
  });
}

class StickerService with LoggableMixin implements IStickerService {
  static const int _maxRedirects = 5;

  final IImageService _imageService;
  final HttpClient Function() _httpClientFactory;

  StickerService(
    this._imageService, {
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  @override
  Future<Result<ui.Image, Failure>> downloadSticker(String url) async {
    final initialUri = _parseSafeHttpsUri(url);
    if (initialUri == null) {
      logger.warning('Refusing to download sticker from invalid URL');
      return const Result.err(LoadImageFailure.unidentified);
    }

    HttpClient? client;
    try {
      client = _httpClientFactory();
      var currentUri = initialUri;
      late HttpClientResponse response;

      for (var redirects = 0; ; redirects++) {
        logger.info('Downloading sticker from host: ${currentUri.host}');
        final request = await client.getUrl(currentUri);
        request.followRedirects = false;
        response = await request.close();

        if (!_isRedirect(response.statusCode)) {
          break;
        }
        if (redirects >= _maxRedirects) {
          logger.severe('Sticker download exceeded maximum redirects');
          return const Result.err(LoadImageFailure.unidentified);
        }
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null || location.isEmpty) {
          logger.severe('Sticker redirect missing Location header');
          return const Result.err(LoadImageFailure.unidentified);
        }
        final nextUri = _resolveSafeHttpsRedirect(currentUri, location);
        if (nextUri == null) {
          logger.warning('Refusing insecure or invalid sticker redirect');
          return const Result.err(LoadImageFailure.unidentified);
        }
        currentUri = nextUri;
      }

      if (response.statusCode != HttpStatus.ok) {
        logger.severe(
          'Sticker download failed with status ${response.statusCode}',
        );
        return const Result.err(LoadImageFailure.unidentified);
      }

      final bytes = await consolidateHttpClientResponseBytes(response);

      if (bytes.isEmpty) {
        logger.severe('Downloaded sticker bytes are empty');
        return const Result.err(LoadImageFailure.invalidImage);
      }

      return await _imageService.import(bytes);
    } catch (e, stacktrace) {
      logger.severe('Error downloading sticker', e.runtimeType, stacktrace);
      return const Result.err(LoadImageFailure.unidentified);
    } finally {
      client?.close(force: true);
    }
  }

  Uri? _parseSafeHttpsUri(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  Uri? _resolveSafeHttpsRedirect(Uri baseUri, String location) {
    final parsed = Uri.tryParse(location);
    if (parsed == null) {
      return null;
    }
    return _parseSafeHttpsUri(baseUri.resolveUri(parsed).toString());
  }

  bool _isRedirect(int statusCode) =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;
}
