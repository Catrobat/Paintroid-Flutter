import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:json_annotation/json_annotation.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';

part 'rotate_command.g.dart';

@JsonSerializable()
class RotateCommand extends TransformCommand {
  final RotateDirection rotateDirection;
  final int version;
  final String type;

  RotateCommand(
    this.rotateDirection, {
    int? version,
    this.type = SerializerType.ROTATE_COMMAND,
  }) : version =
           version ?? VersionStrategyManager.strategy.getRotateCommandVersion();

  @override
  ui.Size transformSize(ui.Size currentSize) {
    return ui.Size(currentSize.height, currentSize.width);
  }

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (source == null) {
      return null;
    }
    final targetWidth = source.height;
    final targetHeight = source.width;
    if (targetWidth <= 0 || targetHeight <= 0) {
      return source;
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    if (rotateDirection == RotateDirection.rotateRight) {
      canvas.translate(targetWidth.toDouble(), 0);
      canvas.rotate(math.pi / 2);
    } else {
      canvas.translate(0, targetHeight.toDouble());
      canvas.rotate(-math.pi / 2);
    }
    canvas.drawImage(source, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(targetWidth, targetHeight);
    } finally {
      picture.dispose();
    }
  }

  @override
  List<Object?> get props => [rotateDirection, version, type];

  @override
  Map<String, dynamic> toJson() => _$RotateCommandToJson(this);

  factory RotateCommand.fromJson(Map<String, dynamic> json) =>
      _$RotateCommandFromJson(json);
}
