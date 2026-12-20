import 'dart:typed_data';

import 'dart:ui' show Image;

import 'package:flutter/material.dart' hide Image;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxidized/oxidized.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/object/share_service.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';
import 'package:paintroid/core/utils/share_image_failure.dart';
import 'package:paintroid/ui/pages/workspace_page/workspace_page.dart';
import 'package:paintroid/ui/theme/theme.dart';

class ThrowingRenderImageForExport extends Fake
    implements RenderImageForExport {
  @override
  Future<Image> call({bool keepTransparency = true}) =>
      Future.error(Exception('canvas has no size yet'));
}

class FailingPngImageService extends ImageService {
  @override
  Future<Result<Uint8List, Failure>> exportAsPng(Image image) async =>
      const Result.err(SaveImageFailure.unidentified);
}

class FakeShareService implements IShareService {
  final sharedFileNames = <String>[];
  final sharedData = <Uint8List>[];
  bool Function()? isLoadingNow;
  final loadingWhenShared = <bool>[];

  @override
  Future<Result<Unit, Failure>> shareFile(
    String fileName,
    Uint8List data, {
    Rect? sharePositionOrigin,
  }) async {
    sharedFileNames.add(fileName);
    sharedData.add(data);
    final isLoading = isLoadingNow;
    if (isLoading != null) loadingWhenShared.add(isLoading());
    return const Result.ok(unit);
  }
}

void main() {
  late FakeShareService fakeShareService;
  late Widget sut;

  setUp(() {
    fakeShareService = FakeShareService();
    final lightTheme = LightPaintroidThemeData();
    final darkTheme = DarkPaintroidThemeData();

    sut = ProviderScope(
      overrides: [IShareService.provider.overrideWithValue(fakeShareService)],
      child: PaintroidTheme(
        lightTheme: lightTheme,
        darkTheme: darkTheme,
        child: MaterialApp(
          theme: lightTheme.materialThemeData,
          darkTheme: darkTheme.materialThemeData,
          home: const WorkspacePage(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
          ],
        ),
      ),
    );
  });

  testWidgets('Should show a Share option in the overflow menu', (
    tester,
  ) async {
    await tester.pumpWidget(sut);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Share'), findsOneWidget);
  });

  testWidgets('Should share the drawn image as a png when Share is tapped', (
    tester,
  ) async {
    await tester.pumpWidget(sut);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    // Rendering and png encoding need real async work to finish.
    for (var i = 0; i < 50 && fakeShareService.sharedData.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }

    expect(
      fakeShareService.sharedFileNames.single,
      matches(RegExp(r'^image_\d{8}_\d{6}\.png$')),
    );
    final pngSignature = [0x89, 0x50, 0x4E, 0x47];
    expect(fakeShareService.sharedData.single.sublist(0, 4), pngSignature);
  });

  testWidgets('Should show loading while exporting but not while sharing', (
    tester,
  ) async {
    await tester.pumpWidget(sut);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WorkspacePage)),
    );
    final loadingStates = <bool>[];
    container.listen<bool>(
      workspaceStateProvider.select((state) => state.isPerformingIOTask),
      (_, isLoading) => loadingStates.add(isLoading),
    );
    fakeShareService.isLoadingNow = () =>
        container.read(workspaceStateProvider).isPerformingIOTask;

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 50 && fakeShareService.sharedData.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }

    expect(loadingStates, [true, false]);
    expect(fakeShareService.loadingWhenShared, [false]);
  });

  testWidgets('Should stop loading and not share when rendering fails', (
    tester,
  ) async {
    final throwingSut = ProviderScope(
      overrides: [
        IShareService.provider.overrideWithValue(fakeShareService),
        RenderImageForExport.provider.overrideWithValue(
          ThrowingRenderImageForExport(),
        ),
      ],
      child: (sut as ProviderScope).child,
    );
    await tester.pumpWidget(throwingSut);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WorkspacePage)),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    // Let the error toast finish.
    await tester.pump(const Duration(seconds: 5));

    expect(tester.takeException(), isNull);
    expect(fakeShareService.sharedData, isEmpty);
    expect(container.read(workspaceStateProvider).isPerformingIOTask, isFalse);
  });

  testWidgets('Should show a share error when PNG export fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          IShareService.provider.overrideWithValue(fakeShareService),
          IImageService.provider.overrideWithValue(FailingPngImageService()),
        ],
        child: (sut as ProviderScope).child,
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();

    expect(find.text(ShareImageFailure.unidentified.message), findsOneWidget);
    expect(find.text(SaveImageFailure.unidentified.message), findsNothing);
    expect(fakeShareService.sharedData, isEmpty);
    // Let the error toast finish.
    await tester.pump(const Duration(seconds: 5));
  });
}
