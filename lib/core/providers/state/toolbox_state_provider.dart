import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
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
import 'package:paintroid/core/providers/object/tools/watercolor_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/providers/state/spray_tool_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_data.dart';
import 'package:paintroid/core/tools/implementation/spray_tool.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';
import 'package:paintroid/core/tools/tool.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'toolbox_state_provider.g.dart';

@riverpod
class ToolBoxStateProvider extends _$ToolBoxStateProvider {
  Future<void>? _pendingToolEvents;
  Tool? _activeTool;
  Tool? _strokeOwner;
  bool _strokeActive = false;
  Object? _strokeFailure;
  StackTrace? _strokeFailureStack;

  @override
  ToolBoxStateData build() {
    return ToolBoxStateData(
      currentTool: ref.read(brushToolProvider),
      isDown: false,
    );
  }

  Future<void> didTapDown(Offset position) {
    final tool = state.currentTool;
    _strokeOwner = tool;
    final beginStroke = () async {
      try {
        await ref.read(canvasStateProvider.notifier).waitForCachedImageUpdate();
      } catch (_) {
        if (identical(_strokeOwner, tool)) _strokeOwner = null;
        state = state.copyWith(isDown: false);
        rethrow;
      }
      if (tool is! SmudgeTool && tool.type != ToolType.SHAPES) {
        ref.read(commandManagerProvider).clearRedoStack();
      }
      _strokeFailure = null;
      _strokeFailureStack = null;
      _activeTool = tool;
      _strokeActive = true;
      await tool.onDown(position, ref.read(paintProvider));
      state = state.copyWith(isDown: true);
    };
    final pending = _pendingToolEvents;
    final down = (pending ?? Future<void>.value()).then<void>(
      (_) => beginStroke(),
      onError: (Object _, StackTrace __) async {
        final previousTool = _activeTool;
        if (previousTool != null) _cancelActiveStroke(previousTool);
        _activeTool = null;
        state = state.copyWith(isDown: false);
        await beginStroke();
      },
    );
    _pendingToolEvents = down;
    return down;
  }

  Future<void> didDrag(Offset position) {
    final tool = _strokeOwner ?? _activeTool;
    if (tool == null) return Future<void>.value();
    return _enqueueToolEvent(
      () async => await tool.onDrag(position, ref.read(paintProvider)),
    );
  }

  Future<void> didTapUp(
    Offset position, {
    Future<void> Function(Tool tool)? afterUp,
  }) {
    final pending = _pendingToolEvents;
    final tool = _strokeOwner ?? _activeTool ?? state.currentTool;
    var strokeFailed = false;
    late final Future<void> up;
    up = (pending ?? Future<void>.value())
        .then<void>(
          (_) async {
            final priorFailure = _strokeFailure;
            if (priorFailure != null) {
              strokeFailed = true;
              _cancelStrokeAndRethrow(
                tool,
                priorFailure,
                _strokeFailureStack ?? StackTrace.current,
              );
            }
            try {
              await tool.onUp(position, ref.read(paintProvider));
            } catch (error, stackTrace) {
              strokeFailed = true;
              _cancelStrokeAndRethrow(tool, error, stackTrace);
            }
            _strokeActive = false;
            await afterUp?.call(tool);
          },
          onError: (Object error, StackTrace stackTrace) {
            strokeFailed = true;
            _cancelStrokeAndRethrow(tool, error, stackTrace);
          },
        )
        .whenComplete(() {
          final isCurrentEvent = identical(_pendingToolEvents, up);
          if (isCurrentEvent ||
              (strokeFailed && identical(_activeTool, tool))) {
            _strokeActive = false;
            if (identical(_activeTool, tool)) _activeTool = null;
            if (isCurrentEvent) {
              if (identical(_strokeOwner, tool)) _strokeOwner = null;
              _pendingToolEvents = null;
            }
            _strokeFailure = null;
            _strokeFailureStack = null;
            state = state.copyWith(isDown: false);
          }
        });
    _pendingToolEvents = up;
    return up;
  }

  Future<void> didSwitchToZooming() {
    final pending = _pendingToolEvents;
    final tool = _strokeOwner ?? _activeTool ?? state.currentTool;
    late final Future<void> cancel;
    cancel = (pending ?? Future<void>.value())
        .then<void>(
          (_) {
            if (identical(_activeTool, tool)) _cancelActiveStroke(tool);
          },
          onError: (Object error, StackTrace stackTrace) {
            _cancelStrokeAndRethrow(tool, error, stackTrace);
          },
        )
        .whenComplete(() {
          if (identical(_pendingToolEvents, cancel)) {
            _strokeActive = false;
            _activeTool = null;
            _strokeOwner = null;
            _pendingToolEvents = null;
            _strokeFailure = null;
            _strokeFailureStack = null;
            state = state.copyWith(isDown: false);
          }
        });
    _pendingToolEvents = cancel;
    return cancel;
  }

  Future<void> _enqueueToolEvent(Future<void> Function() event) {
    final pending = _pendingToolEvents;
    final next = (pending ?? Future<void>.value()).then<void>(
      (_) => event(),
      onError: (Object error, StackTrace stackTrace) {
        if (_strokeActive && _strokeFailure == null) {
          _strokeFailure = error;
          _strokeFailureStack = stackTrace;
        }
        return event();
      },
    );
    _pendingToolEvents = next;
    return next;
  }

  Future<void> runAfterPendingToolEvents(Future<void> Function() action) {
    return _enqueueToolEvent(() async {
      final activeTool = _activeTool;
      try {
        if (activeTool != null) _cancelActiveStroke(activeTool);
      } finally {
        _activeTool = null;
        _strokeOwner = null;
        _strokeFailure = null;
        _strokeFailureStack = null;
        state = state.copyWith(isDown: false);
      }
      await action();
    });
  }

  void _cancelActiveStroke(Tool tool) {
    if (!_strokeActive || !identical(_activeTool, tool)) return;
    try {
      tool.onCancel();
    } finally {
      _strokeActive = false;
    }
  }

  Never _cancelStrokeAndRethrow(
    Tool tool,
    Object error,
    StackTrace stackTrace,
  ) {
    try {
      if (identical(_activeTool, tool)) _cancelActiveStroke(tool);
    } catch (cleanupError, cleanupStackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: cleanupError,
          stack: cleanupStackTrace,
          library: 'paintroid',
          context: ErrorDescription('while cancelling a failed tool stroke'),
        ),
      );
    }
    Error.throwWithStackTrace(error, stackTrace);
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
      case ToolType.SMUDGE:
        state = state.copyWith(currentTool: ref.read(smudgeToolProvider));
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
