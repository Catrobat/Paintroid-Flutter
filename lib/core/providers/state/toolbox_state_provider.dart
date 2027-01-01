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

class _StrokeSession {
  Tool? tool;
  Object? failure;
  StackTrace? failureStack;
  bool active = false;
  bool cancelled = false;
}

@riverpod
class ToolBoxStateProvider extends _$ToolBoxStateProvider {
  Future<void>? _pendingToolEvents;
  _StrokeSession? _admittedStroke;
  _StrokeSession? _activeStroke;

  @override
  ToolBoxStateData build() {
    return ToolBoxStateData(
      currentTool: ref.read(brushToolProvider),
      isDown: false,
    );
  }

  Future<void> didTapDown(Offset position) {
    final session = _StrokeSession();
    _admittedStroke = session;
    return _enqueueToolEvent(() async {
      final tool = state.currentTool;
      session.tool = tool;
      try {
        await ref.read(canvasStateProvider.notifier).waitForCachedImageUpdate();
        if (tool is! SmudgeTool && tool.type != ToolType.SHAPES) {
          ref.read(commandManagerProvider).clearRedoStack();
        }
        session.active = true;
        _activeStroke = session;
        await tool.onDown(position, ref.read(paintProvider));
        if (identical(_activeStroke, session)) {
          state = state.copyWith(isDown: true);
        }
      } catch (error, stackTrace) {
        _recordStrokeFailure(session, error, stackTrace);
        _cancelAfterFailure(session, error, stackTrace);
        Error.throwWithStackTrace(error, stackTrace);
      }
    }, session: session);
  }

  Future<void> didDrag(Offset position) {
    final session = _admittedStroke;
    if (session == null) return Future<void>.value();
    return _enqueueToolEvent(
      () async {
        final tool = session.tool;
        if (session.cancelled || tool == null) return;
        await tool.onDrag(position, ref.read(paintProvider));
      },
      session: session,
      skipFailedStroke: true,
    );
  }

  Future<void> didTapUp(
    Offset position, {
    Future<void> Function(Tool tool)? afterUp,
  }) {
    final session = _admittedStroke;
    if (session == null) return Future<void>.value();
    final upEvent = _enqueueToolEvent(() async {
      final failure = session.failure;
      if (failure != null) {
        _cancelAfterFailure(
          session,
          failure,
          session.failureStack ?? StackTrace.current,
        );
        Error.throwWithStackTrace(
          failure,
          session.failureStack ?? StackTrace.current,
        );
      }

      final tool = session.tool;
      if (session.cancelled || tool == null) return;
      try {
        await tool.onUp(position, ref.read(paintProvider));
        session.active = false;
        if (identical(_activeStroke, session)) {
          _activeStroke = null;
          state = state.copyWith(isDown: false);
        }
        await afterUp?.call(tool);
      } catch (error, stackTrace) {
        _recordStrokeFailure(session, error, stackTrace);
        _cancelAfterFailure(session, error, stackTrace);
        Error.throwWithStackTrace(error, stackTrace);
      }
    }, session: session);
    late final Future<void> up;
    up = upEvent.whenComplete(() => _finishStrokeSession(session));
    _pendingToolEvents = up;
    return up;
  }

  Future<void> didSwitchToZooming() {
    final session = _activeStroke ?? _admittedStroke;
    final cancelEvent = _enqueueToolEvent(() async {
      if (session != null) _cancelStroke(session);
    });
    return cancelEvent.whenComplete(() {
      if (session != null) _finishStrokeSession(session);
    });
  }

  Future<void> _enqueueToolEvent(
    Future<void> Function() event, {
    _StrokeSession? session,
    bool skipFailedStroke = false,
  }) {
    final pending = _pendingToolEvents;
    Future<void> runEvent() async {
      if (skipFailedStroke && session?.failure != null) return;
      try {
        await event();
      } catch (error, stackTrace) {
        if (session != null) {
          _recordStrokeFailure(session, error, stackTrace);
        }
        rethrow;
      }
    }

    final next = (pending ?? Future<void>.value()).then<void>(
      (_) => runEvent(),
      onError: (Object _, StackTrace __) => runEvent(),
    );
    _pendingToolEvents = next;
    return next;
  }

  Future<void> runAfterPendingToolEvents(Future<void> Function() action) {
    final session = _activeStroke ?? _admittedStroke;
    return _enqueueToolEvent(() async {
      if (session != null) _cancelStroke(session);
      await action();
    });
  }

<<<<<<< Updated upstream
  void _recordStrokeFailure(
    _StrokeSession session,
    Object error,
    StackTrace stackTrace,
  ) {
    if (session.failure != null) return;
    session
      ..failure = error
      ..failureStack = stackTrace;
  }

  void _cancelStroke(_StrokeSession session) {
    session.cancelled = true;
    if (!session.active) return;
    try {
      session.tool?.onCancel();
    } finally {
      session.active = false;
      if (identical(_activeStroke, session)) _activeStroke = null;
      state = state.copyWith(isDown: false);
    }
  }

  void _cancelAfterFailure(
    _StrokeSession session,
    Object error,
    StackTrace stackTrace,
  ) {
    try {
      _cancelStroke(session);
    } catch (cleanupError, cleanupStackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: cleanupError,
          stack: cleanupStackTrace,
          library: 'paintroid',
          context: ErrorDescription('while cancelling a failed tool stroke'),
          informationCollector: () => [
            ErrorDescription('Original error: $error\n$stackTrace'),
          ],
        ),
      );
    }
  }

  void _finishStrokeSession(_StrokeSession session) {
    final wasActive = identical(_activeStroke, session);
    if (wasActive) _activeStroke = null;
    if (identical(_admittedStroke, session)) _admittedStroke = null;
    if (wasActive || session.cancelled) {
      state = state.copyWith(isDown: false);
    }
=======
  Future<void> runAfterPendingToolEvents(Future<void> Function() action) async {
    await _pendingToolEvents;
    await action();
  }

  Future<void> didSwitchToZooming() async {
    await _pendingToolEvents;
    state.currentTool.onCancel();
    state = state.copyWith(isDown: false);
    _pendingToolEvents = null;
>>>>>>> Stashed changes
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
