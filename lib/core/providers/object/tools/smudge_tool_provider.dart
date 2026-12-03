import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:paintroid/core/commands/command_factory/command_factory_provider.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'smudge_tool_provider.g.dart';

@Riverpod(keepAlive: true)
class SmudgeToolProvider extends _$SmudgeToolProvider {
  @override
  SmudgeTool build() {
    return SmudgeTool(
      type: ToolType.SMUDGE,
      commandManager: ref.watch(commandManagerProvider),
      commandFactory: ref.watch(commandFactoryProvider),
      captureImage: _captureCanvasImage,
      getOptions: () => ref.read(smudgeToolOptionsStateProvider),
    );
  }

  Future<ui.Image?> _captureCanvasImage() async {
    final canvasState = ref.read(canvasStateProvider);
    final width = canvasState.size.width.toInt();
    final height = canvasState.size.height.toInt();
    if (width <= 0 || height <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.clipRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    final backgroundImage = canvasState.backgroundImage;
    if (backgroundImage != null) {
      canvas.drawImage(backgroundImage, ui.Offset.zero, Paint());
    }
    final cachedImage = canvasState.cachedImage;
    if (cachedImage != null) {
      canvas.drawImage(cachedImage, ui.Offset.zero, Paint());
    }
    return recorder.endRecording().toImage(width, height);
  }
}
