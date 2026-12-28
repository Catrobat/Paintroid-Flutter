import 'dart:ui' as ui;

import 'package:json_annotation/json_annotation.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';

part 'flip_command.g.dart';

@JsonSerializable()
class FlipCommand extends TransformCommand {
  final FlipDirection flipDirection;
  final int version;
  final String type;

  FlipCommand(
    this.flipDirection, {
    int? version,
    this.type = SerializerType.FLIP_COMMAND,
  }) : version =
           version ?? VersionStrategyManager.strategy.getFlipCommandVersion();

  @override
  ui.Size transformSize(ui.Size currentSize) => currentSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (source == null || source.width <= 0 || source.height <= 0) {
      return source;
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    if (flipDirection == FlipDirection.flipHorizontal) {
      canvas.translate(0, source.height.toDouble());
      canvas.scale(1, -1);
    } else {
      canvas.translate(source.width.toDouble(), 0);
      canvas.scale(-1, 1);
    }
    canvas.drawImage(source, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(source.width, source.height);
    } finally {
      picture.dispose();
    }
  }

  @override
  List<Object?> get props => [flipDirection, version, type];

  @override
  Map<String, dynamic> toJson() => _$FlipCommandToJson(this);

  factory FlipCommand.fromJson(Map<String, dynamic> json) =>
      _$FlipCommandFromJson(json);
}
