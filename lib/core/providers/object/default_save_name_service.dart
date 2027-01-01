import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/enums/image_format.dart';
import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/utils/default_name_generator.dart';

class DefaultSaveNameService with LoggableMixin {
  static const String projectPrefix = 'project';
  static const String imagePrefix = 'image';
  static const String savedImageNamesKey = 'saved_image_names';

  static final Provider<DefaultSaveNameService> provider =
      Provider<DefaultSaveNameService>((ref) {
        return DefaultSaveNameService(
          loadDatabase: () => ref.read(ProjectDatabase.provider.future),
          loadPreferences: SharedPreferences.getInstance,
          checkProjectFileExists: (fileName) => ref
              .read(IFileService.provider)
              .checkIfFileExistsInApplicationDirectory(fileName),
        );
      });

  static final RegExp _pathSeparatorPattern = RegExp(r'[/\\]');

  final Future<ProjectDatabase> Function() _loadDatabase;
  final Future<SharedPreferences> Function() _loadPreferences;
  final Future<bool> Function(String fileName) _checkProjectFileExists;

  DefaultSaveNameService({
    required Future<ProjectDatabase> Function() loadDatabase,
    required Future<SharedPreferences> Function() loadPreferences,
    required Future<bool> Function(String fileName) checkProjectFileExists,
  }) : _loadDatabase = loadDatabase,
       _loadPreferences = loadPreferences,
       _checkProjectFileExists = checkProjectFileExists;

  Future<String> nextProjectName() async {
    try {
      final db = await _loadDatabase();
      final projects = await db.projectDAO.getProjects();
      final existingNames = <String>[];
      for (final project in projects) {
        existingNames.add(project.name);
        final fileStem = _extractProjectFileStem(project.path);
        if (fileStem != null) {
          existingNames.add(fileStem);
        }
      }
      final usedNumbers = collectUsedNumbers(
        prefix: projectPrefix,
        existingNames: existingNames,
      );

      var next = 1;
      while (true) {
        if (!usedNumbers.contains(next)) {
          final candidate = '$projectPrefix$next';
          final exists = await _checkProjectFileExists(
            '$candidate.${ImageFormat.catrobatImage.extension}',
          );
          if (!exists) {
            return candidate;
          }
        }
        next++;
      }
    } catch (err, stacktrace) {
      logger.warning('Could not determine next project name', err, stacktrace);
      return '';
    }
  }

  Future<String> nextImageName() async {
    final savedNames = await _readSavedImageNames();
    if (savedNames == null) {
      return '';
    }
    return generateNextAvailableName(
      prefix: imagePrefix,
      existingNames: savedNames,
    );
  }

  Future<void> recordSavedImageName(String name) async {
    final normalized = normalizeNumberedName(
      prefix: imagePrefix,
      rawName: name,
    );
    if (normalized == null) return;

    try {
      final prefs = await _loadPreferences();
      final current =
          prefs.getStringList(savedImageNamesKey) ?? const <String>[];
      final updated = <String>{...current, normalized}.toList();
      final didSave = await prefs.setStringList(savedImageNamesKey, updated);
      if (!didSave) {
        logger.warning(
          'Could not persist saved image name: setStringList returned false',
        );
      }
    } catch (err, stacktrace) {
      logger.warning('Could not persist saved image name', err, stacktrace);
    }
  }

  Future<List<String>?> _readSavedImageNames() async {
    try {
      final prefs = await _loadPreferences();
      return prefs.getStringList(savedImageNamesKey) ?? const <String>[];
    } catch (err, stacktrace) {
      logger.warning('Could not read saved image names', err, stacktrace);
      return null;
    }
  }

  String? _extractProjectFileStem(String path) {
    final fileName = path.split(_pathSeparatorPattern).last.trim();
    final suffix = '.${ImageFormat.catrobatImage.extension}';
    if (!fileName.toLowerCase().endsWith(suffix)) {
      return null;
    }
    return fileName.substring(0, fileName.length - suffix.length);
  }
}
