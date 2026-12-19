import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/share_image.dart';
import 'package:paintroid/core/providers/object/share_service.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'share_image_test.mocks.dart';

class FakeImage extends Fake implements Image {}

class FakeFailure extends Fake implements Failure {}

@GenerateMocks([IImageService, IShareService])
void main() {
  late FakeImage fakeImage;
  late Uint8List fakeBytes;
  late MockIImageService mockImageService;
  late MockIShareService mockShareService;
  late ShareImage sut;

  setUp(() {
    fakeImage = FakeImage();
    fakeBytes = Uint8List(12);
    mockImageService = MockIImageService();
    mockShareService = MockIShareService();
    sut = ShareImage(mockImageService, mockShareService);
  });

  test('Should provide ShareImage with correct dependencies', () {
    final container = ProviderContainer(
      overrides: [
        IImageService.provider.overrideWithValue(mockImageService),
        IShareService.provider.overrideWithValue(mockShareService),
      ],
    );
    final shareImage = container.read(ShareImage.provider);
    expect(shareImage.imageService, mockImageService);
    expect(shareImage.shareService, mockShareService);
    verifyZeroInteractions(mockImageService);
    verifyZeroInteractions(mockShareService);
  });

  test('Should share the image as png with the given name', () async {
    const origin = Rect.fromLTWH(1, 2, 3, 4);
    when(
      mockImageService.exportAsPng(fakeImage),
    ).thenAnswer((_) async => Result.ok(fakeBytes));
    when(
      mockShareService.shareFile(
        'myDrawing.png',
        fakeBytes,
        sharePositionOrigin: origin,
      ),
    ).thenAnswer((_) async => const Result.ok(unit));

    final result = await sut.call(
      'myDrawing',
      fakeImage,
      sharePositionOrigin: origin,
    );

    expect(result.unwrap(), unit);
    verify(mockImageService.exportAsPng(fakeImage));
    verify(
      mockShareService.shareFile(
        'myDrawing.png',
        fakeBytes,
        sharePositionOrigin: origin,
      ),
    );
    verifyNoMoreInteractions(mockImageService);
    verifyNoMoreInteractions(mockShareService);
  });

  test('Should not open the share sheet when png export fails', () async {
    final failure = FakeFailure();
    when(
      mockImageService.exportAsPng(fakeImage),
    ).thenAnswer((_) async => Result.err(failure));

    final result = await sut.call('myDrawing', fakeImage);

    expect(result.unwrapErr(), failure);
    verifyZeroInteractions(mockShareService);
  });

  test('Should return the failure when sharing fails', () async {
    final failure = FakeFailure();
    when(
      mockImageService.exportAsPng(fakeImage),
    ).thenAnswer((_) async => Result.ok(fakeBytes));
    when(
      mockShareService.shareFile('myDrawing.png', fakeBytes),
    ).thenAnswer((_) async => Result.err(failure));

    final result = await sut.call('myDrawing', fakeImage);

    expect(result.unwrapErr(), failure);
  });
}
