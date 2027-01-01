import 'dart:ui' as ui;

import 'package:json_annotation/json_annotation.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';

part 'crop_command.g.dart';

@JsonSerializable()
class CropCommand extends TransformCommand {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final int maxResolution;
  final int version;
  final String type;

  CropCommand(
    this.left,
    this.top,
    this.right,
    this.bottom,
    this.maxResolution, {
    int? version,
    this.type = SerializerType.CROP_COMMAND,
  }) : version =
           version ?? VersionStrategyManager.strategy.getCropCommandVersion();

  bool isValidFor(ui.Size currentSize) {
    final currentWidth = currentSize.width.toInt();
    final currentHeight = currentSize.height.toInt();
    if (right < left || bottom < top) {
      return false;
    }
    if (left >= currentWidth ||
        right < 0 ||
        top >= currentHeight ||
        bottom < 0) {
      return false;
    }
    if (left == 0 &&
        top == 0 &&
        right == currentWidth - 1 &&
        bottom == currentHeight - 1) {
      return false;
    }
    final width = right - left + 1;
    final height = bottom - top + 1;
    if (width <= 0 || height <= 0 || maxResolution <= 0) {
      return false;
    }
    return width <= maxResolution ~/ height;
  }

  @override
  ui.Size transformSize(ui.Size currentSize) {
    if (!isValidFor(currentSize)) {
      return currentSize;
    }
    return ui.Size(
      (right - left + 1).toDouble(),
      (bottom - top + 1).toDouble(),
    );
  }

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!isValidFor(currentSize) || source == null) {
      return source;
    }
    final newWidth = right - left + 1;
    final newHeight = bottom - top + 1;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImage(
      source,
      ui.Offset(-left.toDouble(), -top.toDouble()),
      ui.Paint(),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(newWidth, newHeight);
    } finally {
      picture.dispose();
    }
  }

  @override
  List<Object?> get props => [
    left,
    top,
    right,
    bottom,
    maxResolution,
    version,
    type,
  ];

  @override
  Map<String, dynamic> toJson() => _$CropCommandToJson(this);

  factory CropCommand.fromJson(Map<String, dynamic> json) =>
      _$CropCommandFromJson(json);
}
