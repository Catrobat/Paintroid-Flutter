import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxidized/oxidized.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/enums/image_format.dart';
import 'package:paintroid/core/enums/image_location.dart';
import 'package:paintroid/core/models/catrobat_image.dart';
import 'package:paintroid/core/models/image_meta_data.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/load_image_from_file_manager.dart';
import 'package:paintroid/core/providers/object/load_image_from_photo_library.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/object/save_as_catrobat_image.dart';
import 'package:paintroid/core/providers/object/save_as_raster_image.dart';
import 'package:paintroid/core/providers/object/share_image.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:paintroid/core/utils/failure.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';
import 'package:paintroid/core/utils/share_image_failure.dart';
import 'package:paintroid/ui/shared/dialogs/discard_changes_dialog.dart';
import 'package:paintroid/ui/shared/dialogs/load_image_dialog.dart';
import 'package:paintroid/ui/shared/dialogs/save_image_dialog.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';

import 'package:toast/toast.dart';
import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/ui/shared/dialogs/overwrite_dialog.dart';
import 'package:paintroid/core/models/database/project.dart';

class IOHandler {
  final Ref ref;

  const IOHandler(this.ref);

  static final provider = Provider((ref) => IOHandler(ref));

  /// Returns [true] if the image was saved successfully
  Future<bool> saveImage(BuildContext context) async {
    final workspaceStateNotifier = ref.read(workspaceStateProvider.notifier);
    final imageMetaData = await showSaveImageDialog(context, false);
    if (imageMetaData == null) {
      return false;
    }
    final isFileSaved = await workspaceStateNotifier
        .performIOTask(() => _saveImageWith(imageMetaData));

    return isFileSaved;
  }

  Future<bool> saveProject(BuildContext context) async {
    ImageMetaData? imageData;

    final project = ref.read(
      workspaceStateProvider.select((state) => state.loadedProject),
    );


    if (project == null || project.name == '') {
      imageData = await showSaveImageDialog(context, true);
    } else {
      imageData = CatrobatImageMetaData(project.name);
    }

    if (imageData == null) {
      return false;
    }

    final catrobatImageData = imageData as CatrobatImageMetaData;

    final db = await ref.read(ProjectDatabase.provider.future);
    if (!context.mounted) return false;
    
    if ((project == null || project.name == '') && !await _checkIfFileExistsAndConfirmOverwrite(context, catrobatImageData, db)) {
      return false;
    }

    final workspaceStateNotifier = ref.read(workspaceStateProvider.notifier);
    final savedProject = await workspaceStateNotifier
      .performIOTask(() => _saveAsCatrobatImage(catrobatImageData, true));
    if (savedProject != null) {
      String? imagePreview =
          await getPreviewPath(catrobatImageData);
      if (project == null || project.name == '') {
        Project projectNew = Project(
          name: catrobatImageData.name,
          path: savedProject.path,
          lastModified: DateTime.now(),
          creationDate: DateTime.now(),
          resolution: '',
          format: catrobatImageData.format.name,
          size: await savedProject.length(),
          imagePreviewPath: imagePreview,
        );

        await db.projectDAO.insertProject(projectNew);
      } else {
        project.lastModified = DateTime.now();
        await db.projectDAO.insertProject(project);
      }

      workspaceStateNotifier.updateLastSavedCommandCount();
      return true;
    }
    return false;
  }

  /// Returns [true] if the share sheet was opened with the current image
  Future<bool> shareImage(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final sharePositionOrigin =
        box != null ? box.localToGlobal(Offset.zero) & box.size : null;
    final projectName = ref.read(
      workspaceStateProvider.select((state) => state.loadedProject?.name),
    );

    // Show loading only while the png is made: on iOS the share call
    // itself waits until the share sheet is closed.
    final png = await ref.read(workspaceStateProvider.notifier).performIOTask(
      () async {
        try {
          final image = await ref.read(RenderImageForExport.provider).call();
          final png = await ref.read(IImageService.provider).exportAsPng(image);
          return png.mapErr<Failure>((_) => ShareImageFailure.unidentified);
        } catch (_) {
          return const Result<Uint8List, Failure>.err(
            ShareImageFailure.unidentified,
          );
        }
      },
    );
    final result = await png.andThenAsync(
      (bytes) => ref
          .read(ShareImage.provider)
          .call(projectName, bytes, sharePositionOrigin: sharePositionOrigin),
    );
    return result.when(
      ok: (_) => true,
      err: (failure) {
        ToastUtils.showShortToast(message: failure.message);
        return false;
      },
    );
  }

  /// Returns [true] if -
  /// - There was no unsaved work, or
  /// - The unsaved work was saved successfully
  Future<bool> handleUnsavedChanges(BuildContext context, State state) async {
    final workspaceStateNotifier = ref.read(workspaceStateProvider.notifier);
    if (!workspaceStateNotifier.hasSavedLastWork || workspaceStateNotifier.hasUnsavedChanges) {
      final shouldDiscard = await showDiscardChangesDialog(context);
      if (shouldDiscard == null || !state.mounted) return false;
      if (!shouldDiscard) {
        if (!context.mounted) return false;

        final didSave = await saveProject(context);
        if (!didSave) return false;
      }
    }
    return true;
  }

  /// Returns [true] if the image was loaded successfully
  Future<bool> loadImage(
      BuildContext context, State state, { bool unsavedChanges = true }) async {
    if (unsavedChanges) {
      final shouldContinue = await handleUnsavedChanges(context, state);
      if (!shouldContinue) return false;
    }
    if (Platform.isIOS) {
      if (!state.mounted) return false;
      if (!context.mounted) return false;
      final location = await showLoadImageDialog(context);
      if (location == null) return false;
      return ref
          .read(workspaceStateProvider.notifier)
          .performIOTask(() => _loadImageFrom(location));
    } else {
      return ref
          .read(workspaceStateProvider.notifier)
          .performIOTask(() => _loadImageFrom(ImageLocation.files));
    }
  }

  void syncActiveTransformTool() {
    final currentTool = ref.read(toolBoxStateProvider).currentTool;
    if (currentTool is TransformTool) {
      final canvasState = ref.read(canvasStateProvider);
      if (canvasState.size.width > 0 && canvasState.size.height > 0) {
        currentTool.resetToCanvas(
          canvasState.size,
          baseSize: canvasState.effectiveBaseSize,
        );
      }
      ref
          .read(transformToolOptionsStateProvider.notifier)
          .setCenterMode(false);
    }
  }

  /// Returns [true] if a new image canvas was created successfully
  Future<bool> newImage(BuildContext context, State state) async {
    final shouldContinue = await handleUnsavedChanges(context, state);
    if (!shouldContinue) return false;
    ref.read(workspaceStateProvider.notifier).updateProject();
    final canvasStateNotifier = ref.read(canvasStateProvider.notifier);
    canvasStateNotifier.clearBackgroundImageAndResetDimensions();
    await canvasStateNotifier.resetCanvasWithNewCommands([]);
    canvasStateNotifier.requestResetView();
    syncActiveTransformTool();
    ref.read(appBarProvider).update();
    return true;
  }

  Future<bool> _loadImageFrom(ImageLocation location) async {
    switch (location) {
      case ImageLocation.photos:
        return _loadFromPhotos();
      case ImageLocation.files:
        return loadFromFiles(null);
    }
  }

  Future<bool> _loadFromPhotos() async {
    final loadImage = ref.read(LoadImageFromPhotoLibrary.provider);
    final result = await loadImage();
    return result.when(
      ok: (img) async {
        final canvasStateNotifier = ref.read(canvasStateProvider.notifier);
        canvasStateNotifier.setBackgroundImage(img);
        await canvasStateNotifier.resetCanvasWithNewCommands([]);
        syncActiveTransformTool();
        ref.read(workspaceStateProvider.notifier).updateProject();
        ref.read(workspaceStateProvider.notifier).markUnsavedChanges();
        return true;
      },
      err: (failure) async {
        if (failure != LoadImageFailure.userCancelled) {
          ToastUtils.showShortToast(message: failure.message);
        }
        return false;
      },
    );
  }

  Future<bool> loadFromFiles(Result<File, Failure>? file) async {
    final loadImage = ref.read(LoadImageFromFileManager.provider);

    final result = await loadImage(file);
    return result.when(
      ok: (imageFromFile) async {
        final canvasStateNotifier = ref.read(canvasStateProvider.notifier);
        imageFromFile.rasterImage == null
            ? canvasStateNotifier.clearBackgroundImageAndResetDimensions()
            : canvasStateNotifier
                .setBackgroundImage(imageFromFile.rasterImage!);
        if (imageFromFile.catrobatImage != null) {
          final loadedImage = imageFromFile.catrobatImage!;
          final baseSize = loadedImage.baseWidth != null &&
                  loadedImage.baseHeight != null
              ? Size(
                  loadedImage.baseWidth!.toDouble(),
                  loadedImage.baseHeight!.toDouble(),
                )
              : Size(
                  loadedImage.width.toDouble(),
                  loadedImage.height.toDouble(),
                );
          await canvasStateNotifier.resetCanvasWithNewCommands(
            loadedImage.commands,
            baseSize: baseSize,
          );
        } else {
          await canvasStateNotifier.resetCanvasWithNewCommands([]);
          ref.read(workspaceStateProvider.notifier).updateProject();
          ref.read(workspaceStateProvider.notifier).markUnsavedChanges();
        }
        syncActiveTransformTool();

        return true;
      },
      err: (failure) {
        if (failure != LoadImageFailure.userCancelled) {
          ToastUtils.showShortToast(message: failure.message);
        }
        return false;
      },
    );
  }

  Future<bool> _saveImageWith(ImageMetaData imageData) async {
    bool isImageSaved = false;
    if (imageData is JpgMetaData || imageData is PngMetaData) {
      isImageSaved = await _saveAsRasterImage(imageData);
    } else if (imageData is CatrobatImageMetaData) {
      final savedFile = await _saveAsCatrobatImage(imageData, false);
      isImageSaved = (savedFile != null);
    }
    return isImageSaved;
  }

  Future<bool> _saveAsRasterImage(ImageMetaData imageData) async {
    final image = await ref
        .read(RenderImageForExport.provider)
        .call(keepTransparency: imageData.format != ImageFormat.jpg);
    return ref.read(SaveAsRasterImage.provider).call(imageData, image).when(
      ok: (_) {
        ToastUtils.showShortToast(message: 'Saved to Photos');
        return true;
      },
      err: (failure) {
        ToastUtils.showShortToast(message: failure.message);
        return false;
      },
    );
  }

  Future<String?> getPreviewPath(ImageMetaData imageData) async {
    final image = await ref
        .read(RenderImageForExport.provider)
        .call(keepTransparency: imageData.format != ImageFormat.jpg);
    final fileService = ref.watch(IFileService.provider);
    final pngImage = await ref.read(IImageService.provider).exportAsPng(image);
    return pngImage.when(
      ok: (img) async {
        final previewFile =
            await fileService.saveToApplicationDirectory(imageData.name, img);
        return previewFile.when(
          ok: (file) => file.path,
          err: (failure) {
            ToastUtils.showShortToast(message: failure.message);
            return null;
          },
        );
      },
      err: (failure) {
        ToastUtils.showShortToast(message: failure.message);
        return null;
      },
    );
  }

  Future<File?> _saveAsCatrobatImage(
      CatrobatImageMetaData imageData, bool isAProject) async {
    final commands = ref.read(commandManagerProvider).undoStack;
    final canvasState = ref.read(canvasStateProvider);
    final imgWidth = canvasState.size.width.toInt();
    final imgHeight = canvasState.size.height.toInt();
    final baseSize = canvasState.effectiveBaseSize;
    final hasCustomBaseSize = baseSize != canvasState.size;
    Uint8List? backgroundImageData;
    final backgroundImage = canvasState.effectiveBaseBackgroundImage;
    if (backgroundImage != null) {
      final result =
          await ref.read(IImageService.provider).exportAsPng(backgroundImage);
      backgroundImageData =
          result.unwrapOrElse((failure) => throw failure.message);
    }

    final String backgroundImageAsString =
        backgroundImageData != null ? base64Encode(backgroundImageData) : '';
    final catrobatImage = CatrobatImage(
      commands,
      imgWidth,
      imgHeight,
      backgroundImageAsString,
      baseWidth: hasCustomBaseSize ? baseSize.width.toInt() : null,
      baseHeight: hasCustomBaseSize ? baseSize.height.toInt() : null,
    );
    final saveAsCatrobatImage = ref.read(SaveAsCatrobatImage.provider);
    final result =
        await saveAsCatrobatImage(imageData, catrobatImage, isAProject);
    return result.when(
      ok: (file) {
        ToastUtils.showShortToast(message: 'Saved successfully');
        return file;
      },
      err: (failure) {
        ToastUtils.showShortToast(message: failure.message);
        return null;
      },
    );
  }

  Future<bool> _showOverwriteDialog(BuildContext context) async {
    return await showOverwriteDialog(context) ?? false;
  }

  Future<bool> _deleteFileAndAssociatedProject(CatrobatImageMetaData imageData,
      ProjectDatabase db, IFileService fileService) async {
    final fileName = '${imageData.name}.${imageData.format.extension}';

    final result = await fileService.deleteFileInApplicationDirectory(fileName);
    if (result is Err) {
      Toast.show(
        'Could not delete the file while overwriting!',
        duration: Toast.lengthShort,
        gravity: Toast.bottom,
      );
      return false;
    }

    final oldProject = await db.projectDAO.getProjectByName(imageData.name);
    final oldProjectId = oldProject?.id;
    if (oldProject != null && oldProjectId != null) {
      await db.projectDAO.deleteProject(oldProjectId);
      ref.invalidate(ProjectDatabase.provider);
    }

    return true;
  }

  Future<bool> _checkIfFileExistsAndConfirmOverwrite(
      BuildContext context, CatrobatImageMetaData imageData, ProjectDatabase db) async {
    final fileService = ref.watch(IFileService.provider);
    final fileName = '${imageData.name}.${imageData.format.extension}';
    final fileExists =
        await fileService.checkIfFileExistsInApplicationDirectory(fileName);

    if (context.mounted && fileExists) {
      final overWriteCanceled = await _showOverwriteDialog(context);
      if (overWriteCanceled) {
        Toast.show(
          'Project not saved!',
          duration: Toast.lengthShort,
          gravity: Toast.bottom,
        );
        return false;
      }
      return await _deleteFileAndAssociatedProject(imageData, db, fileService);
    }

    return true;
  }
}
