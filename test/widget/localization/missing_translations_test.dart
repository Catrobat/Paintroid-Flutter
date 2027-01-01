import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/enums/image_location.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/localization/app_localizations_en.dart';
import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/ui/pages/landing_page/components/project_overflow_menu.dart';
import 'package:paintroid/ui/pages/landing_page/landing_page.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/clipboard_tool_options.dart';
import 'package:paintroid/ui/pages/workspace_page/components/top_bar/top_app_bar.dart';
import 'package:paintroid/ui/pages/workspace_page/workspace_page.dart';
import 'package:paintroid/ui/shared/custom_action_chip.dart';
import 'package:paintroid/ui/shared/dialogs/load_image_dialog.dart';
import 'package:paintroid/ui/theme/theme.dart';
import 'package:toast/toast.dart';

import '../landing_page/landing_page_test.mocks.dart';

class _SentinelAppLocalizations extends AppLocalizationsEn {
  _SentinelAppLocalizations() : super('en');

  @override
  String get pocketpaintAppName => 'Test Paint';
}

class _SentinelLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _SentinelLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(_SentinelAppLocalizations());

  @override
  bool shouldReload(_SentinelLocalizationsDelegate old) => false;
}

void main() {
  Widget createAppHarness({
    required Locale locale,
    required Widget home,
    List<Override> overrides = const [],
    bool initToast = false,
    List<LocalizationsDelegate<dynamic>>? localizationsDelegates,
  }) {
    addTearDown(() {
      ToastView.dismiss();
      ToastContext().context = null;
    });
    final lightTheme = LightPaintroidThemeData();
    final darkTheme = DarkPaintroidThemeData();
    return ProviderScope(
      overrides: overrides,
      child: PaintroidTheme(
        lightTheme: lightTheme,
        darkTheme: darkTheme,
        child: MaterialApp(
          locale: locale,
          theme: lightTheme.materialThemeData,
          darkTheme: darkTheme.materialThemeData,
          localizationsDelegates:
              localizationsDelegates ?? AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: initToast
              ? Builder(
                  builder: (context) {
                    ToastContext().init(context);
                    return home;
                  },
                )
              : home,
        ),
      ),
    );
  }

  Widget createDialogHarness(
    Locale locale, {
    ValueChanged<ImageLocation?>? onResult,
  }) {
    return createAppHarness(
      locale: locale,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              final result = await showLoadImageDialog(context);
              onResult?.call(result);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
  }

  Project createProject(String name) => Project(
    name: name,
    path: 'test/assets/images/test.jpg',
    imagePreviewPath: 'test/assets/images/test.jpg',
    lastModified: DateTime(2026),
    creationDate: DateTime(2026),
  );

  testWidgets('Load image dialog displays English localized strings', (
    tester,
  ) async {
    await tester.pumpWidget(createDialogHarness(const Locale('en')));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Load image'), findsOneWidget);
    expect(
      find.text('Where do you want to load the image from?'),
      findsOneWidget,
    );
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Dismiss load image dialog box'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Load image dialog respects subtree German locale and returns chosen location',
    (tester) async {
      ImageLocation? selected;
      final lightTheme = LightPaintroidThemeData();
      final darkTheme = DarkPaintroidThemeData();
      addTearDown(() {
        ToastView.dismiss();
        ToastContext().context = null;
      });
      await tester.pumpWidget(
        PaintroidTheme(
          lightTheme: lightTheme,
          darkTheme: darkTheme,
          child: MaterialApp(
            locale: const Locale('en'),
            theme: lightTheme.materialThemeData,
            darkTheme: darkTheme.materialThemeData,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (outerContext) => Localizations.override(
                context: outerContext,
                locale: const Locale('de'),
                child: Scaffold(
                  body: Builder(
                    builder: (context) => ElevatedButton(
                      onPressed: () async {
                        selected = await showLoadImageDialog(context);
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Bild laden'), findsOneWidget);
      expect(find.text('Woher möchtest du das Bild laden?'), findsOneWidget);
      expect(find.text('Fotos'), findsOneWidget);
      expect(find.text('Dateien'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Dialog zum Laden von Bildern schließen'),
        findsOneWidget,
      );

      await tester.tap(find.text('Fotos'));
      await tester.pumpAndSettle();
      expect(selected, ImageLocation.photos);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dateien'));
      await tester.pumpAndSettle();
      expect(selected, ImageLocation.files);
    },
  );

  testWidgets(
    'Clipboard tool shows localized German toast when clipboard is empty',
    (tester) async {
      await tester.pumpWidget(
        createAppHarness(
          locale: const Locale('de'),
          initToast: true,
          home: const Scaffold(body: ClipboardToolOptions()),
        ),
      );

      await tester.tap(find.widgetWithIcon(CustomActionChip, Icons.paste));
      await tester.pump();

      expect(find.text('Nichts zum Einfügen!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets('Workspace app bar renders title from AppLocalizations', (
    tester,
  ) async {
    await tester.pumpWidget(
      createAppHarness(
        locale: const Locale('en'),
        localizationsDelegates: const [
          _SentinelLocalizationsDelegate(),
          ...AppLocalizations.localizationsDelegates,
        ],
        home: const WorkspacePage(),
      ),
    );

    expect(find.widgetWithText(TopAppBar, 'Test Paint'), findsOneWidget);
  });

  testWidgets(
    'Project overflow menu shows German toast when renaming to existing name',
    (tester) async {
      final mockDb = MockProjectDatabase();
      final mockDao = MockProjectDAO();
      final current = createProject('alpha');
      final existing = createProject('existing');
      when(mockDb.projectDAO).thenReturn(mockDao);
      when(mockDao.getProjectByName('alpha')).thenAnswer((_) async => current);
      when(
        mockDao.getProjectByName('existing'),
      ).thenAnswer((_) async => existing);

      await tester.pumpWidget(
        createAppHarness(
          locale: const Locale('de'),
          overrides: [
            ProjectDatabase.provider.overrideWith((ref) async => mockDb),
          ],
          home: Scaffold(body: ProjectOverflowMenu(project: current)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<ProjectOverflowMenuOption>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbenennen'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('textInputField')),
        'existing',
      );
      await tester.tap(find.text('UMBENENNEN'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text('Ein Projekt mit dem Namen "existing" existiert bereits.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets(
    'Project overflow menu shows German error once on database failure',
    (tester) async {
      final tick = ValueNotifier<int>(0);
      addTearDown(tick.dispose);

      await tester.pumpWidget(
        createAppHarness(
          locale: const Locale('de'),
          overrides: [
            ProjectDatabase.provider.overrideWith(
              (ref) => Future<ProjectDatabase>.error('boom'),
            ),
          ],
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: tick,
              builder: (_, __, ___) =>
                  ProjectOverflowMenu(project: createProject('a')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Fehler: boom'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Fehler: boom'), findsNothing);

      tick.value = 1;
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Fehler: boom'), findsNothing);
    },
  );

  testWidgets(
    'Landing page shows localized German toast when opening file intent fails',
    (tester) async {
      const channel = MethodChannel('org.catrobat.paintroid/file_handler');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'IO_ERR', message: 'read failed');
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        SystemChannels.lifecycle.setMessageHandler(null);
      });

      final mockDb = MockProjectDatabase();
      final mockDao = MockProjectDAO();
      when(mockDb.projectDAO).thenReturn(mockDao);
      when(mockDao.getProjects()).thenAnswer((_) async => []);

      await tester.pumpWidget(
        createAppHarness(
          locale: const Locale('de'),
          overrides: [
            ProjectDatabase.provider.overrideWith((ref) async => mockDb),
            IImageService.provider.overrideWith((ref) => MockIImageService()),
            IFileService.provider.overrideWith((ref) => MockIFileService()),
            IDeviceService.provider.overrideWith((ref) => MockIDeviceService()),
          ],
          home: const LandingPage(
            title: 'Pocket Paint',
            initialFileUri: 'content://invalid/file',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text('Bild konnte nicht aus der Datei geöffnet werden.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets('Landing page shows German error once on database failure', (
    tester,
  ) async {
    addTearDown(() => SystemChannels.lifecycle.setMessageHandler(null));

    await tester.pumpWidget(
      createAppHarness(
        locale: const Locale('de'),
        overrides: [
          ProjectDatabase.provider.overrideWith(
            (ref) => Future<ProjectDatabase>.error('boom'),
          ),
          IImageService.provider.overrideWith((ref) => MockIImageService()),
          IFileService.provider.overrideWith((ref) => MockIFileService()),
          IDeviceService.provider.overrideWith((ref) => MockIDeviceService()),
        ],
        home: const LandingPage(title: 'Pocket Paint'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Fehler: boom'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Fehler: boom'), findsNothing);

    tester.element(find.byType(LandingPage)).markNeedsBuild();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Fehler: boom'), findsNothing);
  });

  testWidgets('German translations include all added and missing keys', (
    tester,
  ) async {
    await tester.pumpWidget(createDialogHarness(const Locale('de')));
    final l10n = AppLocalizations.of(tester.element(find.text('Open')));

    expect(
      l10n.failedToOpenImage,
      'Bild konnte nicht aus der Datei geöffnet werden.',
    );
    expect(l10n.errorMessage('boom'), 'Fehler: boom');
    expect(
      l10n.projectNameAlreadyExists('demo'),
      'Ein Projekt mit dem Namen "demo" existiert bereits.',
    );
    expect(l10n.clipboardNothingToPaste, 'Nichts zum Einfügen!');
    expect(
      l10n.failedToDownloadSticker,
      'Sticker konnte nicht heruntergeladen werden.',
    );
    expect(
      l10n.dialogDismissLoadImage,
      'Dialog zum Laden von Bildern schließen',
    );
    expect(l10n.pipette, 'PIPETTE');
    expect(l10n.saveChanges, 'Änderungen speichern?');
    expect(l10n.saveChangesContent, 'Möchtest du deine Änderungen speichern?');
    expect(l10n.yes, 'JA');
    expect(l10n.no, 'NEIN');
    expect(
      l10n.pocketpaintOraMessageDialog,
      'Dieses Format speichert <b>Ebenen</b>. <b>Es kann von Apps geöffnet werden, die das OpenRaster-Format unterstützen.</b>',
    );
  });
}
