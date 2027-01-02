import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';

part 'canvas_state_data.freezed.dart';

@immutable
@freezed
class CanvasStateData with _$CanvasStateData {
  const factory CanvasStateData({
    ui.Image? backgroundImage,
    ui.Image? cachedImage,
    Uint8List? snapshotRgbaBytes,
    required Size size,
    required CommandManager commandManager,
    required GraphicFactory graphicFactory,
    @Default(false) bool isCachingCommand,
    @Default(0) int resetViewSignal,
  }) = _CanvasStateData;
}
