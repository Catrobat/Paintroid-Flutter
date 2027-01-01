import 'dart:ui' as ui;

import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';

class CommandReplayResult {
  final ui.Image? foregroundImage;
  final ui.Image? backgroundImage;
  final ui.Size size;

  const CommandReplayResult({
    required this.foregroundImage,
    required this.backgroundImage,
    required this.size,
  });
}

class CommandExecutor {
  const CommandExecutor._();

  static Future<CommandReplayResult> replay({
    required Iterable<Command> commands,
    required ui.Size initialSize,
    required ui.Image? initialBackground,
    required GraphicFactory graphicFactory,
    bool renderEmptyForeground = false,
  }) async {
    var currentSize = initialSize;
    var currentBackground = initialBackground;
    var ownsBackground = false;
    ui.Image? accumulatedForeground;
    ui.PictureRecorder? recorder;
    ui.Canvas? canvas;
    var hasPendingGraphic = false;

    ui.Canvas ensureCanvas() {
      if (canvas != null) {
        return canvas!;
      }
      final nextRecorder = graphicFactory.createPictureRecorder();
      final nextCanvas = graphicFactory.createCanvasWithRecorder(nextRecorder);
      nextCanvas.clipRect(
        ui.Rect.fromLTWH(0, 0, currentSize.width, currentSize.height),
      );
      if (accumulatedForeground != null) {
        nextCanvas.drawImage(
          accumulatedForeground!,
          ui.Offset.zero,
          ui.Paint(),
        );
      }
      recorder = nextRecorder;
      canvas = nextCanvas;
      return nextCanvas;
    }

    Future<ui.Image?> flushForeground() async {
      if (recorder == null) {
        return accumulatedForeground;
      }
      final picture = recorder!.endRecording();
      final width = currentSize.width.toInt();
      final height = currentSize.height.toInt();
      ui.Image? nextForeground;
      try {
        if (width > 0 && height > 0) {
          nextForeground = await picture.toImage(width, height);
        }
      } finally {
        picture.dispose();
        recorder = null;
        canvas = null;
        hasPendingGraphic = false;
      }
      final previous = accumulatedForeground;
      accumulatedForeground = nextForeground;
      if (previous != null && !identical(previous, nextForeground)) {
        previous.dispose();
      }
      return accumulatedForeground;
    }

    try {
      final snapshot = List<Command>.of(commands, growable: false);
      for (final command in snapshot) {
        if (command is GraphicCommand) {
          command.call(ensureCanvas());
          hasPendingGraphic = true;
        } else if (command is TransformCommand) {
          if (hasPendingGraphic) {
            await flushForeground();
          }
          final nextSize = command.transformSize(currentSize);
          final prevForeground = accumulatedForeground;
          final nextForeground = await command.apply(
            prevForeground,
            currentSize,
          );
          accumulatedForeground = nextForeground;
          if (prevForeground != null &&
              !identical(prevForeground, nextForeground)) {
            prevForeground.dispose();
          }
          final prevBackground = currentBackground;
          final nextBackground = await command.apply(
            prevBackground,
            currentSize,
          );
          if (ownsBackground &&
              prevBackground != null &&
              !identical(prevBackground, nextBackground)) {
            prevBackground.dispose();
          }
          if (!identical(nextBackground, prevBackground)) {
            ownsBackground = true;
          }
          currentBackground = nextBackground;
          currentSize = nextSize;
        }
      }

      if (hasPendingGraphic ||
          (renderEmptyForeground && accumulatedForeground == null)) {
        ensureCanvas();
        await flushForeground();
      }

      return CommandReplayResult(
        foregroundImage: accumulatedForeground,
        backgroundImage: currentBackground,
        size: currentSize,
      );
    } catch (_) {
      recorder?.endRecording().dispose();
      accumulatedForeground?.dispose();
      if (ownsBackground &&
          currentBackground != null &&
          !identical(currentBackground, initialBackground)) {
        currentBackground.dispose();
      }
      rethrow;
    }
  }
}
