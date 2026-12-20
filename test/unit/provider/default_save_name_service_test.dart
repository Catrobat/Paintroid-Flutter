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
import 'default_save_name_service_test.mocks.dart';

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
    );
  });

  group('DefaultSaveNameService.provider', () {
    test('reads ProjectDatabase.provider lazily on nextProjectName', () async {
      var databaseReadCount = 0;
      when(mockDao.getProjects()).thenAnswer((_) async => []);
      final container = ProviderContainer(
        overrides: [
          ProjectDatabase.provider.overrideWith((ref) async {
            databaseReadCount++;
            return mockDatabase;
          }),
        ],
      );
      addTearDown(container.dispose);

      final service = container.read(DefaultSaveNameService.provider);

      expect(service, isA<DefaultSaveNameService>());
      expect(databaseReadCount, 0);

      expect(await service.nextProjectName(), 'project1');
      expect(databaseReadCount, 1);
    });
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

    test('returns empty string when loadDatabase throws', () async {
      final failingSut = DefaultSaveNameService(
        loadDatabase: () async => throw Exception('db init failed'),
        loadPreferences: SharedPreferences.getInstance,
      );

      expect(await failingSut.nextProjectName(), '');
    });

    test('returns empty string when getProjects throws', () async {
      when(mockDao.getProjects()).thenThrow(Exception('query failed'));

      expect(await sut.nextProjectName(), '');
    });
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
