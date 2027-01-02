import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:oxidized/oxidized.dart';
import 'package:toast/toast.dart';

import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/io_handler.dart';
import 'package:paintroid/core/providers/object/permission_service.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';
import 'package:paintroid/core/utils/save_image_failure.dart';
import 'package:paintroid/ui/pages/landing_page/components/image_preview.dart';
import 'package:paintroid/ui/pages/landing_page/components/project_overflow_menu.dart';
import 'package:paintroid/ui/shared/dialogs/generic_dialog.dart';
import 'package:paintroid/ui/theme/theme.dart';

import 'landing_page_test.mocks.dart';

class _FakePermissionService extends Fake implements IPermissionService {
  @override
  Future<bool> requestAccessToSharedFileStorage() async => true;
}

class _FakeRenderImageForExport extends Fake implements RenderImageForExport {
  final ui.Image image;

  _FakeRenderImageForExport(this.image);

  @override
  Future<ui.Image> call({bool keepTransparency = true}) async => image;
}

void main() {
  const oldPath = '/app/cat.catrobat-image';
  const oldPreviewPath = '/app/cat';
  const newPath = '/app/dog.catrobat-image';
  const newPreviewPath = '/app/dog';

  late MockProjectDatabase database;
  late MockProjectDAO dao;
  late MockIFileService fileService;
  late MockIImageService imageService;
  late Project project;
  late List<Override> overrides;

  setUp(() async {
    database = MockProjectDatabase();
    dao = MockProjectDAO();
    fileService = MockIFileService();
    imageService = MockIImageService();
    project = Project(
      id: 1,
      name: 'cat',
      path: oldPath,
      imagePreviewPath: oldPreviewPath,
      lastModified: DateTime(2027),
      creationDate: DateTime(2027),
    );
    when(database.projectDAO).thenReturn(dao);
    when(dao.getProjectByName('cat')).thenAnswer((_) async => project);
    when(dao.getProjectByName('dog')).thenAnswer((_) async => null);
    when(dao.getProjects()).thenAnswer((_) async => [project]);
    when(dao.insertProject(any)).thenAnswer((_) async => 1);
    final image = await createTestImage(width: 1, height: 1);
    overrides = [
      ProjectDatabase.provider.overrideWith((ref) => Future.value(database)),
      IFileService.provider.overrideWith((ref) => fileService),
      IImageService.provider.overrideWith((ref) => imageService),
      IPermissionService.provider
          .overrideWith((ref) => _FakePermissionService()),
      RenderImageForExport.provider
          .overrideWith((ref) => _FakeRenderImageForExport(image)),
    ];
  });

  Future<void> waitUntilToastIsGone(WidgetTester tester) =>
      tester.pumpAndSettle(const Duration(seconds: 2));

  void whenFileIsCopied(String from, String newName, String to) {
    when(fileService.copyInApplicationDirectory(from, newName))
        .thenAnswer((_) async => Result.ok(File(to)));
  }

  void expectDeleted(List<String> paths, {required List<String> kept}) {
    final captured =
        verify(fileService.deleteFileIfUnused(captureAny, captureAny)).captured;
    expect([for (var i = 0; i < captured.length; i += 2) captured[i]], paths);
    for (var i = 1; i < captured.length; i += 2) {
      expect(captured[i], unorderedEquals(kept));
    }
  }

  Future<void> pumpApp(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(ProviderScope(
      overrides: overrides,
      child: PaintroidTheme(
        lightTheme: LightPaintroidThemeData(),
        darkTheme: DarkPaintroidThemeData(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(builder: (context) {
            ToastContext().init(context);
            return Scaffold(body: child);
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> renameToDog(WidgetTester tester) async {
    await pumpApp(tester, ProjectOverflowMenu(project: project));
    final localizations =
        AppLocalizations.of(tester.element(find.byType(ProjectOverflowMenu)));
    await tester.tap(find.byType(ProjectOverflowMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(localizations.projectRename));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('textInputField')), 'dog');
    await tester.tap(find.widgetWithText(GenericDialogActionButton,
        localizations.projectRename.toUpperCase()));
    await tester.pumpAndSettle();
  }

  testWidgets('Should rename the files together with the project',
      (tester) async {
    whenFileIsCopied(oldPath, 'dog.catrobat-image', newPath);
    whenFileIsCopied(oldPreviewPath, 'dog', newPreviewPath);

    await renameToDog(tester);

    final saved = verify(dao.insertProject(captureAny)).captured.single;
    expect(saved.id, 1);
    expect(saved.name, 'dog');
    expect(saved.path, newPath);
    expect(saved.imagePreviewPath, newPreviewPath);
    expect(find.byType(GenericDialog), findsNothing);
    expectDeleted([oldPath, oldPreviewPath], kept: [newPath, newPreviewPath]);
  });

  testWidgets('Should not change the project when its file cannot be renamed',
      (tester) async {
    when(fileService.copyInApplicationDirectory(any, any)).thenAnswer(
        (_) async => const Result.err(SaveImageFailure.fileAlreadyExists));

    await renameToDog(tester);

    verifyNever(dao.insertProject(any));
    verifyNever(dao.deleteProject(any));
    expect(project.name, 'cat');
    expect(project.path, oldPath);
    verifyNever(fileService.deleteFileIfUnused(any, any));
    expect(find.text(SaveImageFailure.fileAlreadyExists.message), findsOneWidget);
    expect(find.byType(GenericDialog), findsOneWidget);
    await waitUntilToastIsGone(tester);
  });

  testWidgets('Should keep the old files when the database fails',
      (tester) async {
    whenFileIsCopied(oldPath, 'dog.catrobat-image', newPath);
    whenFileIsCopied(oldPreviewPath, 'dog', newPreviewPath);
    when(dao.insertProject(any)).thenThrow(Exception('Database error'));

    await renameToDog(tester);

    expectDeleted([newPath, newPreviewPath], kept: [oldPath, oldPreviewPath]);
    await waitUntilToastIsGone(tester);
  });

  testWidgets('Should keep the files that another project uses',
      (tester) async {
    // Left by an older version: another project has the same files.
    final other = Project(
      id: 2,
      name: 'bird',
      path: oldPath,
      imagePreviewPath: oldPreviewPath,
      lastModified: DateTime(2027),
      creationDate: DateTime(2027),
    );
    when(dao.getProjects()).thenAnswer((_) async => [project, other]);
    whenFileIsCopied(oldPath, 'dog.catrobat-image', newPath);
    whenFileIsCopied(oldPreviewPath, 'dog', newPreviewPath);

    await renameToDog(tester);

    verify(dao.insertProject(any));
    expectDeleted([oldPath, oldPreviewPath],
        kept: [oldPath, oldPreviewPath, newPath, newPreviewPath]);
  });

  testWidgets('Should not keep the old preview when it cannot be copied',
      (tester) async {
    whenFileIsCopied(oldPath, 'dog.catrobat-image', newPath);
    when(fileService.copyInApplicationDirectory(oldPreviewPath, 'dog'))
        .thenAnswer(
            (_) async => const Result.err(SaveImageFailure.fileAlreadyExists));

    await renameToDog(tester);

    final saved = verify(dao.insertProject(captureAny)).captured.single;
    expect(saved.path, newPath);
    expect(saved.imagePreviewPath, null);
    expectDeleted([oldPath, oldPreviewPath], kept: [newPath]);
  });

  testWidgets('Should leave the preview empty while its file is being renamed',
      (tester) async {
    when(imageService.getProjectPreview(oldPreviewPath))
        .thenReturn(const Result.err(LoadImageFailure.invalidImage));

    await pumpApp(
      tester,
      ImagePreview(
        project: project,
        imageService: imageService,
        color: Colors.white,
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text(LoadImageFailure.invalidImage.message), findsNothing);
  });

  testWidgets('Should open the saved file of a project renamed earlier',
      (tester) async {
    // Renamed by an older version: the name is new, the paths are old.
    project.name = 'dog';
    final savedFile = File('test/assets/images/test.png');
    when(fileService.saveToApplicationDirectory('dog.catrobat-image', any))
        .thenAnswer((_) async => Result.ok(savedFile));
    when(fileService.saveToApplicationDirectory('dog', any))
        .thenAnswer((_) async => Result.ok(File(newPreviewPath)));
    when(imageService.exportAsPng(any))
        .thenAnswer((_) async => Result.ok(savedFile.readAsBytesSync()));

    bool? isSaved;
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () async {
            ref
                .read(workspaceStateProvider.notifier)
                .updateProject(loadProject: project);
            isSaved = await ref.read(IOHandler.provider).saveProject(context);
          },
          child: const Text('save'),
        ),
      ),
    );
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    expect(isSaved, true);
    final saved = verify(dao.insertProject(captureAny)).captured.single;
    expect(saved.path, savedFile.path);
    expect(saved.imagePreviewPath, newPreviewPath);
    await waitUntilToastIsGone(tester);
  });
}
