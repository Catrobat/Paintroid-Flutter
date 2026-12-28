import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' as widgets;
import 'package:paintroid/core/commands/command_executor.dart';
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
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
  Future<void> _pendingCanvasTask = Future<void>.value();
  final Set<Command> _rejectedCommands = Set<Command>.identity();
  final Map<TransformCommand, Set<Command>> _pendingRedoClears =
      Map<TransformCommand, Set<Command>>.identity();
  int _historyGeneration = 0;

  int get historyGeneration => _historyGeneration;

  void _prunePendingRedoClears() {
    if (_pendingRedoClears.isEmpty) return;
    final undo = state.commandManager.undoStack;
    final redo = state.commandManager.redoStack;
    _pendingRedoClears.removeWhere(
      (cmd, _) =>
          !undo.any((c) => identical(c, cmd)) &&
          !redo.any((c) => identical(c, cmd)),
    );
  }

  Future<void> _enqueueCanvasTask(Future<void> Function() task) {
    final next = _pendingCanvasTask.catchError((_) {}).then((_) => task());
    _pendingCanvasTask = next.catchError((_) {});
    return next;
  }

  void requestResetView() =>
      state = state.copyWith(resetViewSignal: state.resetViewSignal + 1);

  @override
  CanvasStateData build() {
    initialCanvasSize = ref.watch(IDeviceService.sizeProvider).when(
          data: (size) => size,
          error: (_, __) => widgets.WidgetsBinding.instance.platformDispatcher
              .views.first.physicalSize,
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

  void setBackgroundImage(Image image) {
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    state = state.copyWith(
      backgroundImage: image,
      baseBackgroundImage: image,
      size: imageSize,
      baseSize: imageSize,
    );
  }

  void clearBackgroundImageAndResetDimensions() => state = state.copyWith(
        backgroundImage: null,
        baseBackgroundImage: null,
        size: initialCanvasSize,
        baseSize: initialCanvasSize,
      );

  Future<void> applyTransformCommand(
    TransformCommand command, {
    bool clearRedoOnSuccess = false,
  }) {
    final startHistoryGeneration = _historyGeneration;
    final redoSnapshot = clearRedoOnSuccess
        ? List<Command>.of(state.commandManager.redoStack, growable: false)
        : null;
    final isInUndoStack =
        state.commandManager.undoStack.any((c) => identical(c, command));
    if (isInUndoStack) {
      if (redoSnapshot != null && redoSnapshot.isNotEmpty) {
        _pendingRedoClears
            .putIfAbsent(command, () => Set<Command>.identity())
            .addAll(redoSnapshot);
      }
      state = state.copyWith(isCachingCommand: true);
    }
    return _enqueueCanvasTask(() async {
      final stack = state.commandManager.undoStack;
      if (_historyGeneration != startHistoryGeneration ||
          !stack.any((c) => identical(c, command))) {
        _prunePendingRedoClears();
        if (_historyGeneration == startHistoryGeneration) {
          state = state.copyWith(isCachingCommand: false);
        }
        return;
      }
      final previousSize = state.size;
      final previousCachedImage = state.cachedImage;
      final previousBackgroundImage = state.backgroundImage;
      final baseSize = state.effectiveBaseSize;
      final baseBackground = state.effectiveBaseBackgroundImage;

      state = state.copyWith(isCachingCommand: true);
      Image? nextForeground;
      Image? nextBackground;
      try {
        final nextSize = command.transformSize(previousSize);
        nextForeground = await command.apply(previousCachedImage, previousSize);
        nextBackground =
            await command.apply(previousBackgroundImage, previousSize);
        if (_historyGeneration != startHistoryGeneration) {
          if (nextForeground != null &&
              !identical(nextForeground, previousCachedImage) &&
              !identical(nextForeground, state.cachedImage)) {
            nextForeground.dispose();
          }
          if (nextBackground != null &&
              !identical(nextBackground, previousBackgroundImage) &&
              !identical(nextBackground, baseBackground) &&
              !identical(nextBackground, state.backgroundImage) &&
              !identical(nextBackground, state.effectiveBaseBackgroundImage)) {
            nextBackground.dispose();
          }
          return;
        }
        final shouldResetView = nextSize != previousSize;

        if (clearRedoOnSuccess && stack.any((c) => identical(c, command))) {
          final redoToRemove = _pendingRedoClears.remove(command);
          if (redoToRemove != null && redoToRemove.isNotEmpty) {
            state.commandManager.redoStack.removeWhere(redoToRemove.contains);
          }
        }
        _prunePendingRedoClears();
        state = state.copyWith(
          cachedImage: nextForeground,
          backgroundImage: nextBackground,
          size: nextSize,
          baseSize: baseSize,
          baseBackgroundImage: baseBackground,
          isCachingCommand: false,
          resetViewSignal: shouldResetView
              ? state.resetViewSignal + 1
              : state.resetViewSignal,
        );
      } catch (_) {
        final fresh = nextForeground;
        if (fresh != null &&
            !identical(fresh, previousCachedImage) &&
            !identical(fresh, state.cachedImage)) {
          fresh.dispose();
        }
        final freshBackground = nextBackground;
        if (freshBackground != null &&
            !identical(freshBackground, previousBackgroundImage) &&
            !identical(freshBackground, baseBackground) &&
            !identical(freshBackground, state.backgroundImage) &&
            !identical(freshBackground, state.effectiveBaseBackgroundImage)) {
          freshBackground.dispose();
        }
        if (_historyGeneration == startHistoryGeneration) {
          stack.removeWhere((c) => identical(c, command));
          state.commandManager.redoStack
              .removeWhere((c) => identical(c, command));
          _pendingRedoClears.remove(command);
          _rejectedCommands.add(command);
          _prunePendingRedoClears();
          state = state.copyWith(isCachingCommand: false);
          ref.read(appBarProvider.notifier).update();
        }
        rethrow;
      }
    });
  }

  Future<void> applyLastTransformCommand() async {
    final stack = state.commandManager.undoStack;
    if (stack.isEmpty || stack.last is! TransformCommand) {
      return;
    }
    await applyTransformCommand(stack.last as TransformCommand);
  }

  Future<void> updateCachedImage() {
    final target = state.commandManager.undoStack.isEmpty
        ? null
        : state.commandManager.undoStack.last;
    return _enqueueCanvasTask(() async {
      state = state.copyWith(isCachingCommand: true);
      Picture? picture;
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
        if (target is GraphicCommand &&
            state.commandManager.undoStack.any((c) => identical(c, target))) {
          target.call(canvas);
        }
        picture = recorder.endRecording();
        final img =
            await picture.toImage(size.width.toInt(), size.height.toInt());
        _prunePendingRedoClears();
        state = state.copyWith(cachedImage: img, isCachingCommand: false);
      } catch (_) {
        state = state.copyWith(isCachingCommand: false);
        rethrow;
      } finally {
        picture?.dispose();
      }
    });
  }

  Future<void> resetCanvasWithNewCommands(
    Iterable<Command> commands, {
    Size? baseSize,
  }) async {
    final effectiveBaseSize = baseSize ?? state.effectiveBaseSize;
    final effectiveBaseBackground = state.effectiveBaseBackgroundImage;

    final List<Command> preparedCommands = [];
    for (final command in commands) {
      try {
        await command.prepareForRuntime();
        preparedCommands.add(command);
      } catch (e) {
        Toast.show(
          'Error preparing command ${command.runtimeType} during resetCanvasWithNewCommands: $e',
          duration: Toast.lengthShort,
          gravity: Toast.bottom,
        );
      }
    }

    _historyGeneration++;
    _rejectedCommands.clear();
    _pendingRedoClears.clear();
    state.commandManager.clearRedoStack();

    state.commandManager.clearUndoStack(newCommands: preparedCommands);
    ref.read(workspaceStateProvider.notifier).updateLastSavedCommandCount();
    ref.read(appBarProvider.notifier).update();

    if (commands.isEmpty) {
      await _enqueueCanvasTask(() async {
        state = state.copyWith(
          cachedImage: null,
          size: effectiveBaseSize,
          baseSize: effectiveBaseSize,
          backgroundImage: effectiveBaseBackground,
          baseBackgroundImage: effectiveBaseBackground,
          isCachingCommand: false,
        );
      });
    } else {
      final commandsSnapshot =
          List<Command>.of(preparedCommands, growable: false);
      await _enqueueCanvasTask(() async {
        if (preparedCommands.isEmpty) {
          state = state.copyWith(
            cachedImage: null,
            size: effectiveBaseSize,
            baseSize: effectiveBaseSize,
            backgroundImage: effectiveBaseBackground,
            baseBackgroundImage: effectiveBaseBackground,
          );
        } else {
          state = state.copyWith(
            baseSize: effectiveBaseSize,
            backgroundImage: effectiveBaseBackground,
            baseBackgroundImage: effectiveBaseBackground,
          );
        }
        await _executeAllCommandsOnCanvas(commandsSnapshot);
      });
    }
  }

  Future<void> resetCanvasWithExistingCommands() {
    final commandsSnapshot =
        List<Command>.of(state.commandManager.undoStack, growable: false);
    return _enqueueCanvasTask(
      () => _executeAllCommandsOnCanvas(commandsSnapshot),
    );
  }

  Future<void> _executeAllCommandsOnCanvas(
    List<Command> commandsSnapshot,
  ) async {
    final effectiveCommands = _rejectedCommands.isEmpty
        ? commandsSnapshot
        : commandsSnapshot
            .where((c) => !_rejectedCommands.contains(c))
            .toList(growable: false);
    final previousSize = state.size;
    final hasTransforms = effectiveCommands.any((c) => c is TransformCommand);
    state = state.copyWith(isCachingCommand: true);

    try {
      if (!hasTransforms) {
        final baseSize = state.effectiveBaseSize;
        final baseBackground = state.effectiveBaseBackgroundImage;
        final recorder = state.graphicFactory.createPictureRecorder();
        final canvas = state.graphicFactory.createCanvasWithRecorder(recorder);
        canvas.clipRect(Rect.fromLTWH(0, 0, baseSize.width, baseSize.height));
        for (final command in effectiveCommands) {
          if (command is GraphicCommand) {
            command.call(canvas);
          }
        }
        final picture = recorder.endRecording();
        Image img;
        try {
          img = await picture.toImage(
            baseSize.width.toInt(),
            baseSize.height.toInt(),
          );
        } finally {
          picture.dispose();
        }
        _prunePendingRedoClears();
        state = state.copyWith(
          cachedImage: img,
          backgroundImage: baseBackground,
          size: baseSize,
          baseSize: baseSize,
          baseBackgroundImage: baseBackground,
          isCachingCommand: false,
          resetViewSignal: baseSize != previousSize
              ? state.resetViewSignal + 1
              : state.resetViewSignal,
        );
        return;
      }

      final baseSize = state.effectiveBaseSize;
      final baseBackground = state.effectiveBaseBackgroundImage;
      final result = await CommandExecutor.replay(
        commands: effectiveCommands,
        initialSize: baseSize,
        initialBackground: baseBackground,
        graphicFactory: state.graphicFactory,
      );
      var removedRedo = false;
      if (_pendingRedoClears.isNotEmpty) {
        final redoBefore = state.commandManager.redoStack.length;
        for (final command in effectiveCommands) {
          if (command is TransformCommand) {
            final redoToRemove = _pendingRedoClears.remove(command);
            if (redoToRemove != null && redoToRemove.isNotEmpty) {
              state.commandManager.redoStack.removeWhere(redoToRemove.contains);
            }
          }
        }
        removedRedo = state.commandManager.redoStack.length != redoBefore;
        _prunePendingRedoClears();
      }
      state = state.copyWith(
        cachedImage: result.foregroundImage,
        backgroundImage: result.backgroundImage,
        size: result.size,
        baseSize: baseSize,
        baseBackgroundImage: baseBackground,
        isCachingCommand: false,
        resetViewSignal: result.size != previousSize
            ? state.resetViewSignal + 1
            : state.resetViewSignal,
      );
      if (removedRedo) {
        ref.read(appBarProvider.notifier).update();
      }
    } catch (_) {
      state = state.copyWith(isCachingCommand: false);
      rethrow;
    }
  }
}
