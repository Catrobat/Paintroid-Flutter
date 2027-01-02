import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/enums/image_format.dart';
import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/ui/shared/dialogs/delete_project_dialog.dart';
import 'package:paintroid/ui/shared/dialogs/project_details_dialog.dart';
import 'package:paintroid/ui/shared/dialogs/rename_project_dialog.dart';
import 'package:paintroid/ui/theme/theme.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:paintroid/core/localization/app_localizations.dart';

enum ProjectOverflowMenuOption {
  deleteProject,
  getDetails,
  renameProject;

  String localizedLabel(AppLocalizations localizations) {
    switch (this) {
      case ProjectOverflowMenuOption.deleteProject:
        return localizations.projectDelete;
      case ProjectOverflowMenuOption.getDetails:
        return localizations.projectDetails;
      case ProjectOverflowMenuOption.renameProject:
        return localizations.projectRename;
    }
  }
}

class ProjectOverflowMenu extends ConsumerStatefulWidget {
  final Project project;

  const ProjectOverflowMenu({super.key, required this.project});

  @override
  ConsumerState<ProjectOverflowMenu> createState() =>
      _ProjectOverFlowMenuState();
}

class _ProjectOverFlowMenuState extends ConsumerState<ProjectOverflowMenu> {
  late ProjectDatabase database;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final db = ref.watch(ProjectDatabase.provider);
    db.when(
      data: (value) => database = value,
      error: (err, stacktrace) =>
          ToastUtils.showShortToast(message: 'Error: $err'),
      loading: () {},
    );

    return PopupMenuButton(
      color: PaintroidTheme.of(context).backgroundColor,
      icon: Icon(
        Icons.more_vert,
        color: PaintroidTheme.of(context).onBackgroundColor,
      ),
      // Keeps the icon visible on top of any project preview.
      style: IconButton.styleFrom(
        backgroundColor: PaintroidTheme.of(
          context,
        ).backgroundColor.withValues(alpha: 0.7),
      ),
      shape: RoundedRectangleBorder(
        side: const BorderSide(),
        borderRadius: BorderRadius.circular(20),
      ),
      onSelected: _handleSelectedOption,
      itemBuilder: (BuildContext context) => ProjectOverflowMenuOption.values
          .map((option) => PopupMenuItem(
                value: option,
                child: Text(
                  option.localizedLabel(localizations),
                  style: TextStyle(
                    color: PaintroidTheme.of(context).onBackgroundColor,
                  ),
                ),
              ))
          .toList(),
    );
  }

  void _handleSelectedOption(ProjectOverflowMenuOption option) {
    switch (option) {
      case ProjectOverflowMenuOption.deleteProject:
        _deleteProject();
        break;
      case ProjectOverflowMenuOption.getDetails:
        _showProjectDetails();
        break;
      case ProjectOverflowMenuOption.renameProject:
        _renameProject();
        break;
    }
  }

  Future<void> _deleteProject() async {
    bool? shouldDelete = await showDeleteDialog(context, widget.project.name);
    if (shouldDelete != null && shouldDelete) {
      try {
        final projectFile = File(widget.project.path);
        await projectFile.delete();
        if (widget.project.imagePreviewPath != null) {
          final previewFile = File(widget.project.imagePreviewPath!);
          await previewFile.delete();
        }
      } catch (err) {
        ToastUtils.showShortToast(message: err.toString());
      }
      if (widget.project.id != null) {
        await database.projectDAO.deleteProject(widget.project.id!);
        ref.invalidate(ProjectDatabase.provider);
      }
    }
  }

  Future<void> _showProjectDetails() async {
    await showDetailsDialog(context, widget.project);
  }

  Future<void> _renameProject() async {
    try {
      while (true) {
        if (!mounted) return;
        String? name = await showRenameDialog(context, widget.project.name);
        if (name == null) return;

        Project? project =
            await database.projectDAO.getProjectByName(widget.project.name);
        if (project == null || project.name == name) return;

        Project? existingProject =
            await database.projectDAO.getProjectByName(name);

        if (existingProject == null) {
          if (!await _renameProjectAndFiles(project, name)) continue;
          ref.invalidate(ProjectDatabase.provider);
          break;
        }
        ToastUtils.showShortToast(
            message: 'A project with the name "$name" already exists.');
      }
    } catch (err) {
      ToastUtils.showShortToast(message: err.toString());
    }
  }

  /// Copies the files of [project] to the new [name], saves the project and
  /// then deletes the old files. The old files stay if anything fails or if
  /// another project uses them.
  /// Returns [false] if the project file could not be copied.
  Future<bool> _renameProjectAndFiles(Project project, String name) async {
    final fileService = ref.read(IFileService.provider);
    final oldPaths = _pathsOf(project);
    final otherPaths = (await database.projectDAO.getProjects())
        .where((other) => other.id != project.id)
        .expand(_pathsOf)
        .toList();

    final projectFile = await fileService.copyInApplicationDirectory(
        project.path, '$name.${ImageFormat.catrobatImage.extension}');
    if (projectFile.isErr()) {
      ToastUtils.showShortToast(message: projectFile.unwrapErr().message);
      return false;
    }
    project.name = name;
    project.path = projectFile.unwrap().path;

    final oldPreviewPath = project.imagePreviewPath;
    if (oldPreviewPath != null) {
      // Without a preview the project still works, and saving creates a new one.
      project.imagePreviewPath =
          (await fileService.copyInApplicationDirectory(oldPreviewPath, name))
              .when(ok: (file) => file.path, err: (_) => null);
    }

    final newPaths = _pathsOf(project);
    try {
      await database.projectDAO.insertProject(project);
    } catch (_) {
      await _deleteUnused(
          fileService, newPaths, [...otherPaths, ...oldPaths]);
      rethrow;
    }
    await _deleteUnused(
        fileService, oldPaths, [...otherPaths, ...newPaths]);
    return true;
  }

  List<String> _pathsOf(Project project) =>
      [project.path, project.imagePreviewPath].nonNulls.toList();

  Future<void> _deleteUnused(IFileService fileService, List<String> paths,
      List<String> usedPaths) async {
    for (final path in paths) {
      await fileService.deleteFileIfUnused(path, usedPaths);
    }
  }
}
