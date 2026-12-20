import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:oxidized/oxidized.dart';

import 'package:paintroid/core/providers/object/share_image.dart';
import 'package:paintroid/core/providers/object/share_service.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'share_image_test.mocks.dart';

class FakeFailure extends Fake implements Failure {}

@GenerateMocks([IShareService])
void main() {
  late Uint8List fakeBytes;
  late MockIShareService mockShareService;
  late ShareImage sut;
  final fixedNow = DateTime(2026, 3, 7, 9, 5, 4);

  setUp(() {
    fakeBytes = Uint8List(12);
    mockShareService = MockIShareService();
    sut = ShareImage(mockShareService, clock: () => fixedNow);
    when(
      mockShareService.shareFile(
        any,
        any,
        sharePositionOrigin: anyNamed('sharePositionOrigin'),
      ),
    ).thenAnswer((_) async => const Result.ok(unit));
  });

  test('Should provide ShareImage with correct dependencies', () {
    final container = ProviderContainer(
      overrides: [IShareService.provider.overrideWithValue(mockShareService)],
    );
    final shareImage = container.read(ShareImage.provider);
    expect(shareImage.shareService, mockShareService);
    verifyZeroInteractions(mockShareService);
  });

  test('Should share png named after the project', () async {
    const origin = Rect.fromLTWH(1, 2, 3, 4);

    final result = await sut.call(
      'myDrawing',
      fakeBytes,
      sharePositionOrigin: origin,
    );

    expect(result.unwrap(), unit);
    verify(
      mockShareService.shareFile(
        'myDrawing.png',
        fakeBytes,
        sharePositionOrigin: origin,
      ),
    );
    verifyNoMoreInteractions(mockShareService);
  });

  test('Should use a timestamped name when there is no project', () async {
    await sut.call(null, fakeBytes);

    verify(mockShareService.shareFile('image_20260307_090504.png', fakeBytes));
  });

  test('Should use a timestamped name when project name is empty', () async {
    await sut.call('', fakeBytes);

    verify(mockShareService.shareFile('image_20260307_090504.png', fakeBytes));
  });

  test('Should return the failure when sharing fails', () async {
    final failure = FakeFailure();
    when(
      mockShareService.shareFile('myDrawing.png', fakeBytes),
    ).thenAnswer((_) async => Result.err(failure));

    final result = await sut.call('myDrawing', fakeBytes);

    expect(result.unwrapErr(), failure);
  });

  test('Should replace path characters in the project name', () async {
    await sut.call('my/dra:wing', fakeBytes);

    verify(mockShareService.shareFile('my_dra_wing.png', fakeBytes));
  });

  test('Should replace control characters in project name', () async {
    await sut.call('my\ndrawing\t1', fakeBytes);

    verify(mockShareService.shareFile('my_drawing_1.png', fakeBytes));
  });

  test(
    'Should use a timestamped name when project name is only dots',
    () async {
      await sut.call('..', fakeBytes);

      verify(
        mockShareService.shareFile('image_20260307_090504.png', fakeBytes),
      );
    },
  );
}
