import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:paintroid/core/database/project_dao.dart';
import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/default_save_name_service.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'default_save_name_service_test.mocks.dart';

class _FakeFileService extends Fake implements IFileService {
  final List<String> checkedFiles = <String>[];

  @override
  Future<bool> checkIfFileExistsInApplicationDirectory(String fileName) async {
    checkedFiles.add(fileName);
    return false;
  }
}

class _ThrowingSetStringListPrefs extends Fake implements SharedPreferences {
  @override
  List<String>? getStringList(String key) => const <String>[];

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    throw Exception('disk write failed');
  }
}

class _CacheUpdatingFailingPrefs extends Fake implements SharedPreferences {
  List<String>? _cache;
  List<String>? persisted;
  int writeCount = 0;
  bool returnFalse = false;
  bool throwOnWrite = false;

  @override
  List<String>? getStringList(String key) => _cache?.toList();

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    writeCount++;
    _cache = value.toList();
    if (throwOnWrite) {
      throw Exception('disk write failed');
    }
    if (returnFalse) {
      return false;
    }
    persisted = value.toList();
    return true;
  }
}

@GenerateMocks([ProjectDatabase, ProjectDAO])
void main() {
  late MockProjectDatabase mockDatabase;
  late MockProjectDAO mockDao;
  late DefaultSaveNameService sut;

  Project createProject(String name) {
    final now = DateTime(2026, 1, 1);
    return Project(
      name: name,
      path: '/tmp/$name.catrobat-image',
      lastModified: now,
      creationDate: now,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockDatabase = MockProjectDatabase();
    mockDao = MockProjectDAO();
    when(mockDatabase.projectDAO).thenReturn(mockDao);
    sut = DefaultSaveNameService(
      loadDatabase: () async => mockDatabase,
      loadPreferences: SharedPreferences.getInstance,
      checkProjectFileExists: (_) async => false,
    );
  });

  group('DefaultSaveNameService.provider', () {
    test(
      'reads ProjectDatabase.provider and IFileService.provider lazily on nextProjectName',
      () async {
        var databaseReadCount = 0;
        var fileServiceReadCount = 0;
        final fakeFileService = _FakeFileService();
        when(mockDao.getProjects()).thenAnswer((_) async => []);
        final container = ProviderContainer(
          overrides: [
            ProjectDatabase.provider.overrideWith((ref) async {
              databaseReadCount++;
              return mockDatabase;
            }),
            IFileService.provider.overrideWith((ref) {
              fileServiceReadCount++;
              return fakeFileService;
            }),
          ],
        );
        addTearDown(container.dispose);

        final service = container.read(DefaultSaveNameService.provider);

        expect(service, isA<DefaultSaveNameService>());
        expect(databaseReadCount, 0);
        expect(fileServiceReadCount, 0);

        expect(await service.nextProjectName(), 'project1');
        expect(databaseReadCount, 1);
        expect(fileServiceReadCount, 1);
        expect(fakeFileService.checkedFiles, ['project1.catrobat-image']);
      },
    );
  });

  group('nextProjectName', () {
    test('returns project1 when database has no projects', () async {
      when(mockDao.getProjects()).thenAnswer((_) async => []);

      expect(await sut.nextProjectName(), 'project1');
    });

    test('returns project2 when project1 exists', () async {
      when(
        mockDao.getProjects(),
      ).thenAnswer((_) async => [createProject('project1')]);

      expect(await sut.nextProjectName(), 'project2');
    });

    test('fills gap when project1 and project3 exist', () async {
      when(mockDao.getProjects()).thenAnswer(
        (_) async => [createProject('project1'), createProject('project3')],
      );

      expect(await sut.nextProjectName(), 'project2');
    });

    test('ignores invalid project names', () async {
      when(mockDao.getProjects()).thenAnswer(
        (_) async => [
          createProject('project0'),
          createProject('project01'),
          createProject('my_project'),
        ],
      );

      expect(await sut.nextProjectName(), 'project1');
    });

    test('matches project names case-insensitively', () async {
      when(mockDao.getProjects()).thenAnswer(
        (_) async => [createProject('PROJECT1'), createProject('project2')],
      );

      expect(await sut.nextProjectName(), 'project3');
    });

    test(
      'returns project2 when a renamed project still uses project1.catrobat-image',
      () async {
        final now = DateTime(2026, 1, 1);
        final renamedProject = Project(
          name: 'My cat',
          path: '/tmp/project1.catrobat-image',
          lastModified: now,
          creationDate: now,
        );
        when(mockDao.getProjects()).thenAnswer((_) async => [renamedProject]);
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async =>
              fileName == 'project1.catrobat-image',
        );

        expect(await service.nextProjectName(), 'project2');
      },
    );

    test(
      'reserves number from uppercase project.path stem and skips disk check on case-sensitive filesystems',
      () async {
        final now = DateTime(2026, 1, 1);
        final checkedFiles = <String>[];
        final renamedProject = Project(
          name: 'My cat',
          path: '/tmp/PROJECT1.catrobat-image',
          lastModified: now,
          creationDate: now,
        );
        final windowsRenamedProject = Project(
          name: 'My dog',
          path: r'C:\tmp\Project2.catrobat-image',
          lastModified: now,
          creationDate: now,
        );
        when(
          mockDao.getProjects(),
        ).thenAnswer((_) async => [renamedProject, windowsRenamedProject]);
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async {
            checkedFiles.add(fileName);
            return false;
          },
        );

        expect(await service.nextProjectName(), 'project3');
        expect(checkedFiles, ['project3.catrobat-image']);
      },
    );

    test(
      'ignores project.path without .catrobat-image suffix',
      () async {
        final now = DateTime(2026, 1, 1);
        final checkedFiles = <String>[];
        final project = Project(
          name: 'My cat',
          path: '/tmp/project1.png',
          lastModified: now,
          creationDate: now,
        );
        when(mockDao.getProjects()).thenAnswer((_) async => [project]);
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async {
            checkedFiles.add(fileName);
            return false;
          },
        );

        expect(await service.nextProjectName(), 'project1');
        expect(checkedFiles, ['project1.catrobat-image']);
      },
    );

    test(
      'returns project2 when an orphaned project1.catrobat-image exists without a database row',
      () async {
        when(mockDao.getProjects()).thenAnswer((_) async => []);
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async =>
              fileName == 'project1.catrobat-image',
        );

        expect(await service.nextProjectName(), 'project2');
      },
    );

    test(
      'fills gap when project1.catrobat-image exists on disk and project3 is in database',
      () async {
        final now = DateTime(2026, 1, 1);
        final renamedProject = Project(
          name: 'My cat',
          path: '/tmp/project1.catrobat-image',
          lastModified: now,
          creationDate: now,
        );
        when(mockDao.getProjects()).thenAnswer(
          (_) async => [renamedProject, createProject('project3')],
        );
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async =>
              fileName == 'project1.catrobat-image' ||
              fileName == 'project3.catrobat-image',
        );

        expect(await service.nextProjectName(), 'project2');
      },
    );

    test(
      'skips disk check for project names already reserved in database',
      () async {
        final checkedFiles = <String>[];
        when(mockDao.getProjects()).thenAnswer(
          (_) async => [createProject('project1')],
        );
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async {
            checkedFiles.add(fileName);
            return false;
          },
        );

        expect(await service.nextProjectName(), 'project2');
        expect(checkedFiles, ['project2.catrobat-image']);
      },
    );

    test(
      'advances past consecutive mixed DB and disk collisions',
      () async {
        final checkedFiles = <String>[];
        when(mockDao.getProjects()).thenAnswer(
          (_) async => [createProject('project1')],
        );
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) async {
            checkedFiles.add(fileName);
            return fileName == 'project2.catrobat-image' ||
                fileName == 'project3.catrobat-image';
          },
        );

        expect(await service.nextProjectName(), 'project4');
        expect(checkedFiles, [
          'project2.catrobat-image',
          'project3.catrobat-image',
          'project4.catrobat-image',
        ]);
      },
    );

    test('returns empty string when loadDatabase throws', () async {
      final failingSut = DefaultSaveNameService(
        loadDatabase: () async => throw Exception('db init failed'),
        loadPreferences: SharedPreferences.getInstance,
        checkProjectFileExists: (_) async => false,
      );

      expect(await failingSut.nextProjectName(), '');
    });

    test('returns empty string when getProjects throws', () async {
      when(mockDao.getProjects()).thenThrow(Exception('query failed'));

      expect(await sut.nextProjectName(), '');
    });

    test(
      'logs warning and returns empty string when checkProjectFileExists throws',
      () async {
        final records = <LogRecord>[];
        final subscription = Logger.root.onRecord.listen(records.add);
        addTearDown(subscription.cancel);
        when(mockDao.getProjects()).thenAnswer((_) async => []);
        final failingSut = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (_) async =>
              throw Exception('filesystem error'),
        );

        expect(await failingSut.nextProjectName(), '');
        expect(records.any((record) => record.level == Level.WARNING), isTrue);
      },
    );
  });

  group('nextImageName', () {
    test('returns image1 when SharedPreferences is empty', () async {
      expect(await sut.nextImageName(), 'image1');
    });

    test('returns image2 when image1 is saved', () async {
      SharedPreferences.setMockInitialValues({
        DefaultSaveNameService.savedImageNamesKey: ['image1'],
      });

      expect(await sut.nextImageName(), 'image2');
    });

    test('fills gap when image1 and image3 are saved', () async {
      SharedPreferences.setMockInitialValues({
        DefaultSaveNameService.savedImageNamesKey: ['image1', 'image3'],
      });

      expect(await sut.nextImageName(), 'image2');
    });

    test('matches image names case-insensitively', () async {
      SharedPreferences.setMockInitialValues({
        DefaultSaveNameService.savedImageNamesKey: ['IMAGE1', 'image2'],
      });

      expect(await sut.nextImageName(), 'image3');
    });

    test('ignores custom and invalid names in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        DefaultSaveNameService.savedImageNamesKey: [
          'my_cat',
          'image0',
          'image01',
        ],
      });

      expect(await sut.nextImageName(), 'image1');
    });

    test('returns empty string when loadPreferences throws', () async {
      final failingSut = DefaultSaveNameService(
        loadDatabase: () async => mockDatabase,
        loadPreferences: () async => throw Exception('prefs unavailable'),
        checkProjectFileExists: (_) async => false,
      );

      expect(await failingSut.nextImageName(), '');
    });
  });

  group('recordSavedImageName', () {
    test('stores normalized lowercase image name', () async {
      await sut.recordSavedImageName('  IMAGE2  ');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(DefaultSaveNameService.savedImageNamesKey), [
        'image2',
      ]);
    });

    test('deduplicates repeated names without duplicating entries', () async {
      await sut.recordSavedImageName('image1');
      await sut.recordSavedImageName('IMAGE1');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(DefaultSaveNameService.savedImageNamesKey), [
        'image1',
      ]);
    });

    test('does not write non-matching names to SharedPreferences', () async {
      final nonMatching = ['cat', 'sketch', 'image0', 'image01', '', '   '];
      for (final name in nonMatching) {
        await sut.recordSavedImageName(name);
      }

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList(DefaultSaveNameService.savedImageNamesKey),
        isNull,
      );
    });

    test('does not throw when setStringList throws', () async {
      final failingSut = DefaultSaveNameService(
        loadDatabase: () async => mockDatabase,
        loadPreferences: () async => _ThrowingSetStringListPrefs(),
        checkProjectFileExists: (_) async => false,
      );

      await expectLater(failingSut.recordSavedImageName('image1'), completes);
    });

    test(
      'logs warning and retries after setStringList returns false even when cache was updated',
      () async {
        final prefs = _CacheUpdatingFailingPrefs()..returnFalse = true;
        final records = <LogRecord>[];
        final subscription = Logger.root.onRecord.listen(records.add);
        addTearDown(subscription.cancel);
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: () async => prefs,
          checkProjectFileExists: (_) async => false,
        );

        await service.recordSavedImageName('image1');

        expect(prefs.writeCount, 1);
        expect(prefs.persisted, isNull);
        expect(records.any((record) => record.level == Level.WARNING), isTrue);

        prefs.returnFalse = false;
        await service.recordSavedImageName('image1');

        expect(prefs.writeCount, 2);
        expect(prefs.persisted, ['image1']);
      },
    );

    test(
      'logs warning and retries after setStringList throws even when cache was updated',
      () async {
        final prefs = _CacheUpdatingFailingPrefs()..throwOnWrite = true;
        final records = <LogRecord>[];
        final subscription = Logger.root.onRecord.listen(records.add);
        addTearDown(subscription.cancel);
        final service = DefaultSaveNameService(
          loadDatabase: () async => mockDatabase,
          loadPreferences: () async => prefs,
          checkProjectFileExists: (_) async => false,
        );

        await service.recordSavedImageName('image1');

        expect(prefs.writeCount, 1);
        expect(prefs.persisted, isNull);
        expect(records.any((record) => record.level == Level.WARNING), isTrue);

        prefs.throwOnWrite = false;
        await service.recordSavedImageName('image1');

        expect(prefs.writeCount, 2);
        expect(prefs.persisted, ['image1']);
      },
    );
  });
}
