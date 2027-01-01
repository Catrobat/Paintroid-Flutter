import 'dart:ui' as ui;

import 'package:paintroid/core/commands/command_implementation/command.dart';

abstract class TransformCommand extends Command {
  const TransformCommand();

  ui.Size transformSize(ui.Size currentSize);

  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize);
}
