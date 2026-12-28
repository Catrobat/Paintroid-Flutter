import 'dart:ui' as ui;

import 'package:json_annotation/json_annotation.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';

part 'resize_command.g.dart';

@JsonSerializable()
class ResizeCommand extends TransformCommand {
  final int newWidth;
  final int newHeight;
  final int version;
  final String type;

  ResizeCommand(
    this.newWidth,
    this.newHeight, {
    int? version,
    this.type = SerializerType.RESIZE_COMMAND,
  }) : version =
           version ?? VersionStrategyManager.strategy.getResizeCommandVersion();

  bool get _isValid => newWidth > 0 && newHeight > 0;

  @override
  ui.Size transformSize(ui.Size currentSize) {
    if (!_isValid) {
      return currentSize;
    }
    return ui.Size(newWidth.toDouble(), newHeight.toDouble());
  }

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!_isValid || source == null) {
      return source;
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final src = ui.Rect.fromLTWH(
      0,
      0,
      source.width.toDouble(),
      source.height.toDouble(),
    );
    final dst = ui.Rect.fromLTWH(
      0,
      0,
      newWidth.toDouble(),
      newHeight.toDouble(),
    );
    canvas.drawImageRect(
      source,
      src,
      dst,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(newWidth, newHeight);
    } finally {
      picture.dispose();
    }
  }

  @override
  List<Object?> get props => [newWidth, newHeight, version, type];

  @override
  Map<String, dynamic> toJson() => _$ResizeCommandToJson(this);

  factory ResizeCommand.fromJson(Map<String, dynamic> json) =>
      _$ResizeCommandFromJson(json);
}
