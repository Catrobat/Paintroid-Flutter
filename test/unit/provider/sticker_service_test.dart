import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:oxidized/oxidized.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/sticker_service.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';

class _FakeImageService extends Fake implements IImageService {
  Uint8List? receivedBytes;
  Result<ui.Image, Failure> result;

  _FakeImageService(this.result);

  @override
  Future<Result<ui.Image, Failure>> import(Uint8List fileData) async {
    receivedBytes = fileData;
    return result;
  }
}

class _FakeHttpHeaders extends Fake implements HttpHeaders {
  final Map<String, String> _values;

  _FakeHttpHeaders([this._values = const {}]);

  @override
  String? value(String name) => _values[name.toLowerCase()];
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  final int statusCode;
  @override
  final HttpHeaders headers;
  final List<int> _body;
  final Object? _streamError;

  _FakeHttpClientResponse(
    this.statusCode,
    this._body, {
    Map<String, String> headers = const {},
    Object? streamError,
  }) : headers = _FakeHttpHeaders({
         for (final e in headers.entries) e.key.toLowerCase(): e.value,
       }),
       _streamError = streamError;

  @override
  int get contentLength => _body.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final Stream<List<int>> stream;
    if (_streamError != null) {
      stream = Stream<List<int>>.error(_streamError);
    } else if (_body.isEmpty) {
      stream = const Stream<List<int>>.empty();
    } else {
      stream = Stream<List<int>>.value(_body);
    }
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest extends Fake implements HttpClientRequest {
  final Future<HttpClientResponse> Function() _onClose;

  @override
  bool followRedirects = true;

  _FakeHttpClientRequest(this._onClose);

  @override
  Future<HttpClientResponse> close() => _onClose();
}

class _RecordingHttpClient extends Fake implements HttpClient {
  final Future<HttpClientRequest> Function(Uri url) _onGetUrl;
  bool badCertificateCallbackWasSet = false;
  bool closed = false;
  bool? closedForce;
  final List<Uri> requestedUris = [];
  final List<_FakeHttpClientRequest> requests = [];

  _RecordingHttpClient(this._onGetUrl);

  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) {
    if (callback != null) {
      badCertificateCallbackWasSet = true;
    }
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requestedUris.add(url);
    final req = await _onGetUrl(url);
    if (req is _FakeHttpClientRequest) {
      requests.add(req);
    }
    return req;
  }

  @override
  void close({bool force = false}) {
    closed = true;
    closedForce = force;
  }
}

Future<ui.Image> _createDummyImage() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(const ui.Rect.fromLTWH(0, 0, 1, 1), ui.Paint());
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(1, 1);
  } finally {
    picture.dispose();
  }
}

void main() {
  group('StickerService', () {
    const validUrl =
        'https://catrobat.org/wp-content/uploads/2025/01/Apple1.png';

    test('provider supplies StickerService', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(IStickerService.provider), isA<StickerService>());
    });

    test(
      'downloads valid HTTPS image without overriding certificate checks or auto-redirecting',
      () async {
        final dummyImage = await _createDummyImage();
        addTearDown(dummyImage.dispose);
        final imageBytes = Uint8List.fromList([137, 80, 78, 71]);
        final imageService = _FakeImageService(Result.ok(dummyImage));
        final client = _RecordingHttpClient(
          (_) async => _FakeHttpClientRequest(
            () async => _FakeHttpClientResponse(HttpStatus.ok, imageBytes),
          ),
        );
        final service = StickerService(
          imageService,
          httpClientFactory: () => client,
        );

        final result = await service.downloadSticker(validUrl);

        expect(result.isOk(), isTrue);
        expect(result.unwrap(), same(dummyImage));
        expect(imageService.receivedBytes, equals(imageBytes));
        expect(client.requestedUris, equals([Uri.parse(validUrl)]));
        expect(client.requests.single.followRedirects, isFalse);
        expect(client.badCertificateCallbackWasSet, isFalse);
        expect(client.closed, isTrue);
        expect(client.closedForce, isTrue);
      },
    );

    for (final invalidUrl in [
      'http://catrobat.org/wp-content/uploads/2025/01/Apple1.png',
      'file:///etc/passwd',
      'https:///no-host.png',
      'https://user:pass@catrobat.org/wp-content/uploads/2025/01/Apple1.png',
      '//catrobat.org/wp-content/uploads/2025/01/Apple1.png',
      '',
      '://malformed',
    ]) {
      test(
        'rejects non-HTTPS or invalid URL without connecting: $invalidUrl',
        () async {
          var factoryCalled = false;
          final imageService = _FakeImageService(
            const Result.err(LoadImageFailure.unidentified),
          );
          final service = StickerService(
            imageService,
            httpClientFactory: () {
              factoryCalled = true;
              return _RecordingHttpClient(
                (_) => throw StateError('should not connect'),
              );
            },
          );

          final result = await service.downloadSticker(invalidUrl);

          expect(result.isErr(), isTrue);
          expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
          expect(factoryCalled, isFalse);
        },
      );
    }

    test('rejects HTTPS to HTTP downgrade redirect', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) async => _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(
            HttpStatus.found,
            [],
            headers: {
              'location':
                  'http://catrobat.org/wp-content/uploads/2025/01/Apple1.png',
            },
          ),
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
      expect(client.requestedUris, equals([Uri.parse(validUrl)]));
      expect(client.requests.single.followRedirects, isFalse);
      expect(imageService.receivedBytes, isNull);
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('follows relative HTTPS redirect and downloads sticker', () async {
      final dummyImage = await _createDummyImage();
      addTearDown(dummyImage.dispose);
      final imageBytes = Uint8List.fromList([137, 80, 78, 71]);
      final imageService = _FakeImageService(Result.ok(dummyImage));
      var calls = 0;
      final client = _RecordingHttpClient((_) async {
        calls++;
        if (calls == 1) {
          return _FakeHttpClientRequest(
            () async => _FakeHttpClientResponse(
              HttpStatus.movedPermanently,
              [],
              headers: {'location': '/wp-content/uploads/2025/01/Banana.png'},
            ),
          );
        }
        return _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(HttpStatus.ok, imageBytes),
        );
      });
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isOk(), isTrue);
      expect(
        client.requestedUris,
        equals([
          Uri.parse(validUrl),
          Uri.parse(
            'https://catrobat.org/wp-content/uploads/2025/01/Banana.png',
          ),
        ]),
      );
      expect(client.requests.every((r) => !r.followRedirects), isTrue);
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('rejects excessive redirects', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) async => _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(
            HttpStatus.found,
            [],
            headers: {'location': '/loop.png'},
          ),
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
      expect(client.requestedUris.length, equals(6));
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('returns unidentified failure on TLS HandshakeException', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) => throw const HandshakeException('certificate verify failed'),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
      expect(client.badCertificateCallbackWasSet, isFalse);
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('returns unidentified failure when client factory throws', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => throw const SocketException('no socket'),
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
    });

    test('logs exception type without exposing raw URI or query', () async {
      final records = <LogRecord>[];
      final sub = Logger.root.onRecord.listen(records.add);
      addTearDown(sub.cancel);

      final sensitiveUri = Uri.parse(
        'https://catrobat.org/sticker.png?token=secret',
      );
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) => throw HttpException(
          'Connection closed before full header was received',
          uri: sensitiveUri,
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
      final severe = records.singleWhere(
        (r) => r.loggerName == 'StickerService' && r.level == Level.SEVERE,
      );
      expect(severe.error, equals(HttpException));
      expect(severe.error.toString(), isNot(contains('token=secret')));
      expect(severe.message, isNot(contains('token=secret')));
      expect(severe.stackTrace, isNotNull);
    });

    test('returns unidentified failure on response stream error', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) async => _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(
            HttpStatus.ok,
            [],
            streamError: const SocketException('connection reset'),
          ),
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
      expect(imageService.receivedBytes, isNull);
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('returns unidentified failure on non-200 HTTP status', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) async => _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(HttpStatus.notFound, []),
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.unidentified));
      expect(imageService.receivedBytes, isNull);
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('returns invalidImage failure when response body is empty', () async {
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.unidentified),
      );
      final client = _RecordingHttpClient(
        (_) async => _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(HttpStatus.ok, []),
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.invalidImage));
      expect(imageService.receivedBytes, isNull);
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });

    test('propagates imageService import failure unchanged', () async {
      final imageBytes = Uint8List.fromList([1, 2, 3]);
      final imageService = _FakeImageService(
        const Result.err(LoadImageFailure.invalidImage),
      );
      final client = _RecordingHttpClient(
        (_) async => _FakeHttpClientRequest(
          () async => _FakeHttpClientResponse(HttpStatus.ok, imageBytes),
        ),
      );
      final service = StickerService(
        imageService,
        httpClientFactory: () => client,
      );

      final result = await service.downloadSticker(validUrl);

      expect(result.isErr(), isTrue);
      expect(result.unwrapErr(), equals(LoadImageFailure.invalidImage));
      expect(imageService.receivedBytes, equals(imageBytes));
      expect(client.closed, isTrue);
      expect(client.closedForce, isTrue);
    });
  });
}
