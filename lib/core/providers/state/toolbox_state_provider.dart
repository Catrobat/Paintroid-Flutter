import 'dart:async';
import 'dart:ui';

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
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/providers/state/spray_tool_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_data.dart';
import 'package:paintroid/core/tools/implementation/spray_tool.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'toolbox_state_provider.g.dart';

@riverpod
class ToolBoxStateProvider extends _$ToolBoxStateProvider {
  Future<void>? _pendingToolEvents;

  @override
  ToolBoxStateData build() {
    return ToolBoxStateData(
      currentTool: ref.read(brushToolProvider),
      isDown: false,
    );
  }

  Future<void> didTapDown(Offset position) {
    final tool = state.currentTool;
    if (tool is! SmudgeTool && tool.type != ToolType.SHAPES) {
      ref.read(commandManagerProvider).clearRedoStack();
    }
    final down = Future<void>.sync(
      () async => await tool.onDown(position, ref.read(paintProvider)),
    );
    _pendingToolEvents = down.then((_) {
      state = state.copyWith(isDown: true);
    });
    return _pendingToolEvents!;
  }

  Future<void> didDrag(Offset position) {
    final tool = state.currentTool;
    final pendingEvents = _pendingToolEvents;
    if (pendingEvents == null) {
      final drag = tool.onDrag(position, ref.read(paintProvider));
      if (drag is Future<void>) {
        _pendingToolEvents = drag;
        return drag;
      }
      return Future.value();
    }

    _pendingToolEvents = pendingEvents.then(
      (_) async => await tool.onDrag(position, ref.read(paintProvider)),
    );
    return _pendingToolEvents!;
  }

  Future<void> didTapUp(Offset position) async {
    await _pendingToolEvents;
    await state.currentTool.onUp(position, ref.read(paintProvider));
    state = state.copyWith(isDown: false);
    _pendingToolEvents = null;
  }

  Future<void> didSwitchToZooming() async {
    await _pendingToolEvents;
    state.currentTool.onCancel();
    state = state.copyWith(isDown: false);
    _pendingToolEvents = null;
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
