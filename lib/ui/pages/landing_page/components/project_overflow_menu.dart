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
          final oldName = project.name;
          if (!await _renameFiles(project, name)) continue;

          project.name = name;
          try {
            await database.projectDAO.insertProject(project);
          } catch (_) {
            await _renameFiles(project, oldName);
            rethrow;
          }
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

  /// Renames the files of [project] and updates its paths.
  /// Returns [false] if the project file could not be renamed.
  Future<bool> _renameFiles(Project project, String name) async {
    final fileService = ref.read(IFileService.provider);
    final projectFile = await fileService.renameFileInApplicationDirectory(
        project.path, '$name.${ImageFormat.catrobatImage.extension}');
    return projectFile.when(
      ok: (file) async {
        project.path = file.path;
        final previewPath = project.imagePreviewPath;
        if (previewPath != null) {
          // If this fails, the project keeps its old preview file.
          final previewFile = await fileService
              .renameFileInApplicationDirectory(previewPath, name);
          project.imagePreviewPath =
              previewFile.when(ok: (file) => file.path, err: (_) => previewPath);
        }
        return true;
      },
      err: (failure) async {
        ToastUtils.showShortToast(message: failure.message);
        return false;
      },
    );
  }
}
