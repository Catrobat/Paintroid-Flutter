import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:paintroid/core/enums/image_format.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/models/image_meta_data.dart';
import 'package:paintroid/ui/shared/dialogs/save_image_dialog.dart';
import 'package:paintroid/ui/theme/theme.dart';

void main() {
  late AppLocalizations localizations;
  ImageMetaData? dialogResult;

  Widget buildHost({required bool savingProject, String initialName = ''}) {
    return PaintroidTheme(
      lightTheme: LightPaintroidThemeData(),
      darkTheme: DarkPaintroidThemeData(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              localizations = AppLocalizations.of(context);
              return ElevatedButton(
                onPressed: () async {
                  dialogResult = await showSaveImageDialog(
                    context,
                    savingProject,
                    initialName: initialName,
                  );
                },
                child: const Text('Open'),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> openDialog(
    WidgetTester tester, {
    required bool savingProject,
    String initialName = '',
  }) async {
    dialogResult = null;
    await tester.pumpWidget(
      buildHost(savingProject: savingProject, initialName: initialName),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  TextFormField findNameField(WidgetTester tester) {
    return tester.widget<TextFormField>(
      find.descendant(
        of: find.byType(SaveImageDialog),
        matching: find.byType(TextFormField),
      ),
    );
  }

  testWidgets('pre-fills project1 when savingProject is true', (tester) async {
    await openDialog(tester, savingProject: true, initialName: 'project1');

    expect(findNameField(tester).controller?.text, 'project1');
  });

  testWidgets('pre-fills image1 when savingProject is false', (tester) async {
    await openDialog(tester, savingProject: false, initialName: 'image1');

    expect(findNameField(tester).controller?.text, 'image1');
  });

  testWidgets('tapping SAVE immediately returns CatrobatImageMetaData', (
    tester,
  ) async {
    await openDialog(tester, savingProject: true, initialName: 'project1');

    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.saveButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(dialogResult, isA<CatrobatImageMetaData>());
    expect(dialogResult?.name, 'project1');
  });

  testWidgets('tapping SAVE immediately returns JpgMetaData with quality 100', (
    tester,
  ) async {
    await openDialog(tester, savingProject: false, initialName: 'image1');

    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.saveButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(dialogResult, isA<JpgMetaData>());
    expect(dialogResult?.name, 'image1');
    expect((dialogResult as JpgMetaData).quality, 100);
  });

  testWidgets('switching format to png preserves pre-filled name', (
    tester,
  ) async {
    await openDialog(tester, savingProject: false, initialName: 'image1');

    await tester.tap(find.byType(DropdownButton<ImageFormat>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ImageFormat.png.extension).last);
    await tester.pumpAndSettle();

    expect(findNameField(tester).controller?.text, 'image1');

    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.saveButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(dialogResult, isA<PngMetaData>());
    expect(dialogResult?.name, 'image1');
  });

  testWidgets('editing pre-filled text returns custom name', (tester) async {
    await openDialog(tester, savingProject: false, initialName: 'image1');

    await tester.enterText(find.byType(TextFormField), 'custom_drawing');
    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.saveButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(dialogResult?.name, 'custom_drawing');
  });

  testWidgets('clearing project name keeps validation error active', (
    tester,
  ) async {
    await openDialog(tester, savingProject: true, initialName: 'project1');

    await tester.enterText(find.byType(TextFormField), '');
    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.saveButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SaveImageDialog), findsOneWidget);
    expect(find.text(localizations.dialogErrorProjectName), findsOneWidget);
    expect(dialogResult, isNull);
  });

  testWidgets('clearing image name keeps validation error active', (
    tester,
  ) async {
    await openDialog(tester, savingProject: false, initialName: 'image1');

    await tester.enterText(find.byType(TextFormField), '');
    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.saveButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SaveImageDialog), findsOneWidget);
    expect(find.text(localizations.dialogErrorImageName), findsOneWidget);
    expect(dialogResult, isNull);
  });

  testWidgets('tapping CANCEL returns null', (tester) async {
    await openDialog(tester, savingProject: false, initialName: 'image1');

    await tester.tap(
      find.widgetWithText(
        TextButton,
        localizations.cancelButtonText.toUpperCase(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SaveImageDialog), findsNothing);
    expect(dialogResult, isNull);
  });

  testWidgets('empty initialName leaves project field empty with static hint', (
    tester,
  ) async {
    await openDialog(tester, savingProject: true, initialName: '');

    expect(findNameField(tester).controller?.text, isEmpty);
    expect(find.text(localizations.dialogSaveProjectName), findsOneWidget);
  });

  testWidgets('empty initialName leaves image field empty with static hint', (
    tester,
  ) async {
    await openDialog(tester, savingProject: false, initialName: '');

    expect(findNameField(tester).controller?.text, isEmpty);
    expect(find.text(localizations.dialogSaveImageName), findsOneWidget);
  });
}
