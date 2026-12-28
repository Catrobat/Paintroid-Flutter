import 'dart:ui';

import 'package:paintroid/core/commands/command_implementation/graphic/color_changed_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/tools/brush_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/clipboard_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/import_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/cursor_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/eraser_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/hand_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/line_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/pipette_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/shapes_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/text_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/transform_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/watercolor_tool_provider.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/providers/state/spray_tool_provider.dart';
import 'package:paintroid/core/providers/state/tool_options_visibility_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_data.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/implementation/spray_tool.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:paintroid/core/tools/line_tool/line_tool.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'toolbox_state_provider.g.dart';

@riverpod
class ToolBoxStateProvider extends _$ToolBoxStateProvider {
  bool _disposed = false;
  Future<void> _pendingHistoryTask = Future<void>.value();
  int _activeHistoryTasks = 0;

  bool get isHistoryTransitionInProgress => _activeHistoryTasks > 0;

  Future<void> _enqueueHistoryTask(Future<void> Function() task) {
    final next = _pendingHistoryTask.catchError((_) {}).then((_) => task());
    _pendingHistoryTask = next.catchError((_) {});
    return next;
  }

  @override
  ToolBoxStateData build() {
    _disposed = false;
    _pendingHistoryTask = Future<void>.value();
    _activeHistoryTasks = 0;
    ref.onDispose(() => _disposed = true);
    return ToolBoxStateData(
      currentTool: ref.read(brushToolProvider),
      isDown: false,
    );
  }

  void _invalidateTransformToolIfExists() {
    if (ref.exists(transformToolProvider)) {
      ref.read(transformToolProvider).invalidatePendingOperations();
    }
  }

  void _switchToolForHistory(
    CommandManager commandManager,
    ActionType actionType,
  ) {
    final nextTool = commandManager.getNextTool(actionType);
    if (state.currentTool.type == nextTool.type) return;
    if (nextTool.type == ToolType.IMPORT) return;
    switchTool(nextTool);
  }

  void _syncActiveTransformTool() {
    final activeTool = state.currentTool;
    if (activeTool is TransformTool) {
      final canvasState = ref.read(canvasStateProvider);
      if (canvasState.size.width > 0 && canvasState.size.height > 0) {
        activeTool.resetToCanvas(
          canvasState.size,
          baseSize: canvasState.effectiveBaseSize,
        );
        if (ref.exists(transformToolOptionsStateProvider)) {
          ref
              .read(transformToolOptionsStateProvider.notifier)
              .setCenterMode(false);
        }
      }
    }
  }

  Future<void> undoAndRebuild() {
    _invalidateTransformToolIfExists();
    didSwitchToZooming();
    final canvasNotifier = ref.read(canvasStateProvider.notifier);
    final requestedHistoryGen = canvasNotifier.historyGeneration;
    _activeHistoryTasks++;
    return _enqueueHistoryTask(() async {
      try {
        if (_disposed ||
            canvasNotifier.historyGeneration != requestedHistoryGen) {
          return;
        }
        final commandManager = ref.read(commandManagerProvider);
        if (commandManager.undoStack.isEmpty) return;
        final undone = commandManager.undoStack.last;
        final historyGen = requestedHistoryGen;
        final previousColor = ref.read(paintProvider).color;
        _switchToolForHistory(commandManager, ActionType.UNDO);
        final activeTool = state.currentTool;
        final lineToolBefore = activeTool is LineTool ? activeTool : null;
        final lineStateBefore = lineToolBefore?.captureState();
        state.currentTool.onUndo();
        final lineStateAfter = lineToolBefore?.captureState();
        final appliedColor = ref.read(paintProvider).color;
        try {
          await canvasNotifier.resetCanvasWithExistingCommands();
        } catch (_) {
          if (canvasNotifier.historyGeneration == historyGen) {
            if (commandManager.redoStack.isNotEmpty &&
                identical(commandManager.redoStack.last, undone)) {
              commandManager.redoStack.removeLast();
              commandManager.undoStack.add(undone);
            }
            if (!_disposed &&
                undone is ColorChangedCommand &&
                ref.read(paintProvider).color == appliedColor &&
                appliedColor != previousColor) {
              ref.read(paintProvider.notifier).updateColor(previousColor);
            }
            if (!_disposed &&
                lineToolBefore != null &&
                lineStateBefore != null &&
                lineStateAfter != null &&
                lineToolBefore.matchesState(
                  lineStateAfter,
                  ignoreAddNewPath: true,
                )) {
              lineToolBefore.restoreState(
                lineStateBefore,
                addNewPathOverride: lineToolBefore.addNewPath,
              );
            }
          }
          if (!_disposed) {
            ref.read(appBarProvider.notifier).update();
          }
          rethrow;
        }
        if (_disposed) return;
        _syncActiveTransformTool();
        ref.read(appBarProvider.notifier).update();
      } finally {
        _activeHistoryTasks--;
      }
    });
  }

  Future<void> redoAndRebuild() {
    _invalidateTransformToolIfExists();
    didSwitchToZooming();
    final canvasNotifier = ref.read(canvasStateProvider.notifier);
    final requestedHistoryGen = canvasNotifier.historyGeneration;
    _activeHistoryTasks++;
    return _enqueueHistoryTask(() async {
      try {
        if (_disposed ||
            canvasNotifier.historyGeneration != requestedHistoryGen) {
          return;
        }
        final commandManager = ref.read(commandManagerProvider);
        if (commandManager.redoStack.isEmpty) return;
        final redone = commandManager.redoStack.last;
        final historyGen = requestedHistoryGen;
        final undoLenBefore = commandManager.undoStack.length;
        final previousColor = ref.read(paintProvider).color;
        _switchToolForHistory(commandManager, ActionType.REDO);
        final activeTool = state.currentTool;
        final lineToolBefore = activeTool is LineTool ? activeTool : null;
        final lineStateBefore = lineToolBefore?.captureState();
        state.currentTool.onRedo();
        final lineStateAfter = lineToolBefore?.captureState();
        final appliedColor = ref.read(paintProvider).color;
        try {
          await canvasNotifier.resetCanvasWithExistingCommands();
        } catch (_) {
          if (canvasNotifier.historyGeneration == historyGen) {
            final wasTop = commandManager.undoStack.isNotEmpty &&
                identical(commandManager.undoStack.last, redone);
            commandManager.undoStack.removeWhere((c) => identical(c, redone));
            if (wasTop || commandManager.undoStack.length == undoLenBefore) {
              commandManager.redoStack.add(redone);
            }
            if (!_disposed &&
                redone is ColorChangedCommand &&
                ref.read(paintProvider).color == appliedColor &&
                appliedColor != previousColor) {
              ref.read(paintProvider.notifier).updateColor(previousColor);
            }
            if (!_disposed &&
                lineToolBefore != null &&
                lineStateBefore != null &&
                lineStateAfter != null &&
                lineToolBefore.matchesState(
                  lineStateAfter,
                  ignoreAddNewPath: true,
                )) {
              lineToolBefore.restoreState(
                lineStateBefore,
                addNewPathOverride: lineToolBefore.addNewPath,
              );
            }
          }
          if (!_disposed) {
            ref.read(appBarProvider.notifier).update();
          }
          rethrow;
        }
        if (_disposed) return;
        _syncActiveTransformTool();
        ref.read(appBarProvider.notifier).update();
      } finally {
        _activeHistoryTasks--;
      }
    });
  }

  void didTapDown(Offset position) {
    if (_activeHistoryTasks > 0) return;
    if (state.currentTool.type != ToolType.SHAPES &&
        state.currentTool.type != ToolType.TRANSFORM) {
      ref.read(commandManagerProvider).clearRedoStack();
    }
    state.currentTool.onDown(position, ref.read(paintProvider));
    state = state.copyWith(isDown: true);
  }

  void didDrag(Offset position) {
    if (!state.isDown) return;
    state.currentTool.onDrag(position, ref.read(paintProvider));
  }

  void didTapUp(Offset position) {
    if (!state.isDown) return;
    state.currentTool.onUp(position, ref.read(paintProvider));
    state = state.copyWith(isDown: false);
  }

  void didSwitchToZooming() {
    if (!state.isDown) return;
    state.currentTool.onCancel();
    state = state.copyWith(isDown: false);
  }

  void switchTool(ToolData data) {
    if (state.currentTool is SprayTool) {
      final currentRadius = (state.currentTool as SprayTool).sprayRadius;
      ref.read(paintProvider.notifier).updateStrokeWidth(currentRadius);
    }
    switch (data.type) {
      case ToolType.BRUSH:
        state = state.copyWith(currentTool: ref.read(brushToolProvider));
        break;
      case ToolType.WATERCOLOR:
        state = state.copyWith(currentTool: ref.read(watercolorToolProvider));
        break;
      case ToolType.HAND:
        state = state.copyWith(currentTool: ref.read(handToolProvider));
        break;
      case ToolType.ERASER:
        state = state.copyWith(currentTool: ref.read(eraserToolProvider));
        break;
      case ToolType.LINE:
        state = state.copyWith(currentTool: ref.read(lineToolProvider));
        break;
      case ToolType.SHAPES:
        state = state.copyWith(currentTool: ref.read(shapesToolProvider));
        ref.read(canvasPainterProvider.notifier).repaint();
        break;
      case ToolType.TEXT:
        state = state.copyWith(currentTool: ref.read(textToolProvider));
        break;
      case ToolType.SPRAY:
        state = state.copyWith(currentTool: ref.read(sprayToolProvider));
        final currentStrokeWidth = ref.read(paintProvider).strokeWidth;
        (state.currentTool as SprayTool).updateSprayRadius(currentStrokeWidth);
        ref.read(paintProvider.notifier).updateStrokeWidth(SPRAY_TOOL_RADIUS);
        break;
      case ToolType.CURSOR:
        state = state.copyWith(currentTool: ref.read(cursorToolProvider));
        break;
      case ToolType.CLIPBOARD:
        state = state.copyWith(currentTool: ref.read(clipboardToolProvider));
        ref.read(canvasPainterProvider.notifier).repaint();
        break;
      case ToolType.IMPORT:
        final importTool = ref.read(importToolProvider);
        state = state.copyWith(currentTool: importTool);
        ref.read(canvasPainterProvider.notifier).repaint();
        break;
      case ToolType.TRANSFORM:
        final transformTool = ref.read(transformToolProvider);
        final canvasState = ref.read(canvasStateProvider);
        if (canvasState.size.width > 0 && canvasState.size.height > 0) {
          transformTool.resetToCanvas(
            canvasState.size,
            baseSize: canvasState.effectiveBaseSize,
          );
          if (ref.exists(transformToolOptionsStateProvider)) {
            ref
                .read(transformToolOptionsStateProvider.notifier)
                .setCenterMode(false);
          }
        }
        if (!ref.read(toolOptionsVisibilityStateProvider)) {
          ref
              .read(toolOptionsVisibilityStateProvider.notifier)
              .toggleVisibility();
        }
        state = state.copyWith(currentTool: transformTool);
        ref.read(canvasPainterProvider.notifier).repaint();
        break;
      case ToolType.PIPETTE:
        state = state.copyWith(currentTool: ref.read(pipetteToolProvider));
        break;
      default:
        state = state.copyWith(currentTool: ref.read(brushToolProvider));
        break;
    }
    ref.read(paintProvider.notifier).updateBlendModeByToolType(data.type);
    ToastUtils.showShortToast(message: data.name);
  }
}
