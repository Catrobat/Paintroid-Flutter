import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/providers/state/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/tool.dart';

class SmudgeTool extends Tool {
  final Future<ui.Image?> Function() captureImage;
  final SmudgeToolOptionsData Function() getOptions;

  SmudgeCommand? _command;

  bool _didAddCommandInLastStroke = false;
  bool _commandAdded = false;

  bool get hasActiveCommand => _command != null;
  bool get didAddCommandInLastStroke => _didAddCommandInLastStroke;

  SmudgeTool({
    required super.commandFactory,
    required super.commandManager,
    required super.type,
    required this.captureImage,
    required this.getOptions,
    super.hasAddFunctionality = false,
    super.hasFinalizeFunctionality = false,
  });

  @override
  Future<void> onDown(ui.Offset point, Paint paint) async {
    _command = null;
    _didAddCommandInLastStroke = false;
    _commandAdded = false;
    final image = await captureImage();
    if (image == null) return;

    try {
      if (point.dx < 0 ||
          point.dy < 0 ||
          point.dx >= image.width ||
          point.dy >= image.height) {
        return;
      }

      final pixelData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final imageData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (pixelData == null || imageData == null) {
        throw StateError('Unable to read the canvas image for smudging.');
      }

      final alphaOffset =
          (point.dy.floor() * image.width + point.dx.floor()) * 4 + 3;
      if (pixelData.getUint8(alphaOffset) == 0) return;

      final options = getOptions();
      final smudgeCommand = commandFactory.createSmudgeCommand(
        Uint8List.fromList(
          imageData.buffer.asUint8List(
            imageData.offsetInBytes,
            imageData.lengthInBytes,
          ),
        ),
        [point],
        GraphicFactory.copyPaintWith(
          original: paint,
          blendMode: ui.BlendMode.srcOver,
        ),
        pressure: options.pressure,
        drag: options.drag,
      );
      await smudgeCommand.prepareForStroke();
      _command = smudgeCommand;
    } finally {
      image.dispose();
    }
  }

  @override
  Future<void> onDrag(ui.Offset point, Paint paint) async {
    final activeCommand = _command;
    if (activeCommand == null || activeCommand.points.last == point) return;
    _addCommandIfNeeded(activeCommand);
    await activeCommand.addPoint(point);
  }

  @override
  Future<void> onUp(ui.Offset point, Paint paint) async {
    final activeCommand = _command;
    if (activeCommand == null) return;

    if (activeCommand.points.last != point) {
      _addCommandIfNeeded(activeCommand);
      await activeCommand.addPoint(point);
    }
    if (_commandAdded) {
      await activeCommand.finishStroke();
      commandManager.commitGraphicCommand(activeCommand);
    } else {
      activeCommand.dispose();
    }
    _command = null;
    _commandAdded = false;
  }

  @override
  void onCancel() {
    final command = _command;
    try {
      if (_commandAdded &&
          command != null &&
          !commandManager.removeGraphicCommand(command)) {
        throw StateError('The provisional smudge command is no longer in history.');
      }
    } finally {
      command?.dispose();
      _command = null;
      _didAddCommandInLastStroke = false;
      _commandAdded = false;
    }
  }

  @override
  void onCheckmark(Paint paint) {}

  @override
  void onPlus() {}

  @override
  void onUndo() => commandManager.undo();

  @override
  void onRedo() => commandManager.redo();

  void _addCommandIfNeeded(SmudgeCommand activeCommand) {
    if (_commandAdded) return;
    commandManager.addGraphicCommand(activeCommand, clearRedo: false);
    _commandAdded = true;
    _didAddCommandInLastStroke = true;
  }
}
