import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:oxidized/oxidized.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/providers/object/permission_service.dart';
import 'package:paintroid/core/providers/object/photo_library_service.dart';
import 'package:paintroid/core/tools/implementation/import_tool.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';

import '../utils/test_utils.dart';

class _FakePermissionService implements IPermissionService {
  @override
  Future<bool> requestAccessToPickPhotos() async => true;

  @override
  Future<bool> requestAccessForSavingToPhotos() async => true;

  @override
  Future<bool> requestAccessToSharedFileStorage() async => true;
}

class _FakePhotoLibraryService implements IPhotoLibraryService {
  _FakePhotoLibraryService(this.pickResult);

  final Result<Uint8List, Failure> pickResult;

  @override
  Future<Result<Uint8List, Failure>> pick() async => pickResult;

  @override
  Future<Result<Unit, Failure>> save(String filename, Uint8List data) async =>
      const Result.ok(unit);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const String testIDStr = String.fromEnvironment('id', defaultValue: '-1');
  final testID = int.tryParse(testIDStr) ?? testIDStr;

  const importedColor = Color(0xFFFF0000);

  Uint8List createRedPng() {
    final image = img.Image(100, 100)..fill(img.getColor(255, 0, 0));
    return Uint8List.fromList(img.encodePng(image));
  }

  Widget createSut(Result<Uint8List, Failure> pickResult) => ProviderScope(
    overrides: [
      IPermissionService.provider.overrideWithValue(_FakePermissionService()),
      IPhotoLibraryService.provider.overrideWithValue(
        _FakePhotoLibraryService(pickResult),
      ),
    ],
    child: App(showOnboardingPage: false),
  );

  // Decoding and encoding images is not finished when pumpAndSettle returns.
  Future<void> pumpUntil(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 50 && !condition(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(condition(), isTrue);
    await tester.pumpAndSettle();
  }

  ImportTool getImportTool() => UIInteraction.getCurrentTool() as ImportTool;

  Future<Color> getCenterColor() => UIInteraction.getDrawnPixelColor(
    CanvasPosition.centerX,
    CanvasPosition.centerY,
  );

  Future<void> openGallery(
    WidgetTester tester,
    Result<Uint8List, Failure> pickResult,
  ) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(createSut(pickResult));
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(ToolData.IMPORT.name);
    await tester.tap(find.byIcon(Icons.image));
    await tester.pumpAndSettle();
  }

  Future<void> importImage(WidgetTester tester) async {
    await openGallery(tester, Result.ok(createRedPng()));
    await pumpUntil(tester, () => getImportTool().importedImage != null);
  }

  Future<void> confirmImport(WidgetTester tester) async {
    await UIInteraction.clickCheckmark();
    await pumpUntil(tester, () => UIInteraction.getUndoStackLength() == 1);
  }

  if (testID == -1 || testID == 0) {
    testWidgets('[IMPORT_TOOL]: image is drawn only after the checkmark', (
      WidgetTester tester,
    ) async {
      await importImage(tester);

      expect(await getCenterColor(), Colors.transparent);
      expect(UIInteraction.getUndoStackLength(), 0);

      await confirmImport(tester);

      expect(await getCenterColor(), importedColor);
    });
  }

  if (testID == -1 || testID == 1) {
    testWidgets('[IMPORT_TOOL]: dragged image is drawn at the new position', (
      WidgetTester tester,
    ) async {
      await importImage(tester);

      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.halfTopLeft,
        steps: 5,
      );
      await confirmImport(tester);

      expect(
        await UIInteraction.getDrawnPixelColor(
          CanvasPosition.halfwayLeft,
          CanvasPosition.halfwayTop,
        ),
        importedColor,
      );
      expect(await getCenterColor(), Colors.transparent);
    });
  }

  if (testID == -1 || testID == 2) {
    testWidgets('[IMPORT_TOOL]: undo and redo', (WidgetTester tester) async {
      await importImage(tester);
      await confirmImport(tester);

      await UIInteraction.clickUndo();
      expect(await getCenterColor(), Colors.transparent);

      await UIInteraction.clickRedo();
      expect(await getCenterColor(), importedColor);
    });
  }

  if (testID == -1 || testID == 3) {
    testWidgets(
      '[IMPORT_TOOL]: checkmark stays disabled if no image is picked',
      (WidgetTester tester) async {
        await openGallery(
          tester,
          const Result.err(LoadImageFailure.userCancelled),
        );

        expect(getImportTool().importedImage, isNull);
        final checkmark = tester.widget<IconButton>(WidgetFinder.checkMark);
        expect(checkmark.onPressed, isNull);
      },
    );
  }
}
