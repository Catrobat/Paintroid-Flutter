import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' as widgets;
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory_provider.dart';
import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:toast/toast.dart';

part 'canvas_state_provider.g.dart';

@Riverpod(keepAlive: true)
class CanvasStateProvider extends _$CanvasStateProvider with LoggableMixin {
  Size initialCanvasSize = Size.zero;
  Future<void> _cachedImageUpdate = Future.value();

  void requestResetView() =>
      state = state.copyWith(resetViewSignal: state.resetViewSignal + 1);

  @override
  CanvasStateData build() {
    initialCanvasSize = ref
        .watch(IDeviceService.sizeProvider)
        .when(
          data: (size) => size,
          error: (_, __) => widgets
              .WidgetsBinding
              .instance
              .platformDispatcher
              .views
              .first
              .physicalSize,
          loading: () => Size.zero,
        );
    return CanvasStateData(
      size: initialCanvasSize,
      commandManager: ref.watch(commandManagerProvider),
      graphicFactory: ref.watch(graphicFactoryProvider),
      isCachingCommand: false,
    );
  }

  CanvasStateData get currentState => state;

  void setBackgroundImage(Image image) => state = state.copyWith(
    backgroundImage: image,
    size: Size(image.width.toDouble(), image.height.toDouble()),
  );

  void clearBackgroundImageAndResetDimensions() =>
      state = state.copyWith(backgroundImage: null, size: initialCanvasSize);

  Future<void> updateCachedImage() {
    final previous = _cachedImageUpdate;
    final update = previous.then<void>(
      (_) => _updateCachedImage(),
      onError: (Object _, StackTrace __) => _executeAllCommandsOnCanvas(),
    );
    final recoveredUpdate = _recoverCachedImageUpdate(update);
    _cachedImageUpdate = recoveredUpdate;
    return recoveredUpdate;
  }

  Future<void> waitForCachedImageUpdate() async {
    try {
      await _cachedImageUpdate;
    } catch (error, stackTrace) {
      logger.warning(
        'Canvas cache is still invalid; retrying a full canvas rebuild.',
        error,
        stackTrace,
      );
      await resetCanvasWithExistingCommands();
    }
  }

  Future<void> _updateCachedImage() async {
    state = state.copyWith(isCachingCommand: true);
    try {
      final recorder = state.graphicFactory.createPictureRecorder();
      final canvas = state.graphicFactory.createCanvasWithRecorder(recorder);
      final size = state.size;
      final bounds = Rect.fromLTWH(0, 0, size.width, size.height);
      if (state.cachedImage != null) {
        paintImage(
          canvas: canvas,
          rect: bounds,
          image: state.cachedImage!,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.none,
        );
      }
      canvas.clipRect(bounds);
      state.commandManager.executeLastCommand(canvas);
      final picture = recorder.endRecording();
      final img = await picture.toImage(
        size.width.toInt(),
        size.height.toInt(),
      );
      state = state.copyWith(cachedImage: img);
    } finally {
      state = state.copyWith(isCachingCommand: false);
    }
  }

  Future<void> resetCanvasWithNewCommands(
    Iterable<Command> commands, {
    Image? backgroundImage,
    bool replaceBackgroundImage = false,
  }) async {
    final commandsToPrepare = commands.toList();
    await _waitForCachedImageUpdateToSettle();
    final List<Command> preparedCommands = [];
    for (final command in commandsToPrepare) {
      try {
        await command.prepareForRuntime();
        preparedCommands.add(command);
      } catch (error, stackTrace) {
        if (command is SmudgeCommand) {
          Toast.show(
            'Error preparing command ${command.runtimeType} during resetCanvasWithNewCommands: $error',
            duration: Toast.lengthShort,
            gravity: Toast.bottom,
          );
          Error.throwWithStackTrace(
            FormatException('Could not prepare a smudge command: $error'),
            stackTrace,
          );
        }
        Toast.show(
          'Error preparing command ${command.runtimeType} during resetCanvasWithNewCommands: $error',
          duration: Toast.lengthShort,
          gravity: Toast.bottom,
        );
      }
    }

    if (replaceBackgroundImage) {
      state = state.copyWith(
        backgroundImage: backgroundImage,
        size: backgroundImage == null
            ? initialCanvasSize
            : Size(
                backgroundImage.width.toDouble(),
                backgroundImage.height.toDouble(),
              ),
      );
    }

    state.commandManager.clearRedoStack();

    state.commandManager.clearUndoStack(newCommands: preparedCommands);
    ref.read(workspaceStateProvider.notifier).updateLastSavedCommandCount();
    ref.read(appBarProvider.notifier).update();

    if (preparedCommands.isEmpty) {
      state = state.copyWith(cachedImage: null);
    }
    if (commandsToPrepare.isEmpty) {
      state = state.copyWith(cachedImage: null, isCachingCommand: false);
      _cachedImageUpdate = Future<void>.value();
    } else {
      await resetCanvasWithExistingCommands();
    }
  }

  Future<void> resetCanvasWithExistingCommands() {
    final previous = _cachedImageUpdate;
    final rebuild = previous.then<void>(
      (_) => _executeAllCommandsOnCanvas(),
      onError: (Object _, StackTrace __) => _executeAllCommandsOnCanvas(),
    );
    final recoveredRebuild = _recoverCachedImageUpdate(rebuild);
    _cachedImageUpdate = recoveredRebuild;
    return recoveredRebuild;
  }

  Future<void> _waitForCachedImageUpdateToSettle() async {
    try {
      await _cachedImageUpdate;
    } catch (error, stackTrace) {
      logger.warning(
        'Replacing canvas after its pending render failed.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _recoverCachedImageUpdate(Future<void> update) {
    return update.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) async {
        logger.warning(
          'Canvas cache update failed; rebuilding from command history.',
          error,
          stackTrace,
        );
        try {
          await _executeAllCommandsOnCanvas();
        } catch (rebuildError, rebuildStackTrace) {
          logger.severe(
            'Canvas cache rebuild failed after a cache update error.',
            rebuildError,
            rebuildStackTrace,
          );
          Error.throwWithStackTrace(rebuildError, rebuildStackTrace);
        }
      },
    );
  }

  Future<void> _executeAllCommandsOnCanvas() async {
    state = state.copyWith(isCachingCommand: true);
    try {
      final recorder = state.graphicFactory.createPictureRecorder();
      final canvas = state.graphicFactory.createCanvasWithRecorder(recorder);
      final size = state.size;
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
      state.commandManager.executeAllCommands(canvas);
      final picture = recorder.endRecording();
      final img = await picture.toImage(
        size.width.toInt(),
        size.height.toInt(),
      );
      state = state.copyWith(cachedImage: img);
    } finally {
      state = state.copyWith(isCachingCommand: false);
    }
  }
}
