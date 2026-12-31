// ignore_for_file: must_be_immutable

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/json_serialization/converter/offset_converter.dart';
import 'package:paintroid/core/json_serialization/converter/paint_converter.dart';
import 'package:paintroid/core/json_serialization/converter/uint8list_base64_converter.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';
import 'package:paintroid/core/models/loggable_mixin.dart';

part 'smudge_command.g.dart';

const double smudgePressureUpdateStep = 0.004;

@JsonSerializable()
class SmudgeCommand extends GraphicCommand with LoggableMixin {
  @Uint8ListBase64Converter()
  final Uint8List imageData;

  @OffsetConverter()
  final List<ui.Offset> points;

  final double maxPressure;
  final double maxSize;
  final double minSize;
  final double canvasWidth;
  final double canvasHeight;

  final int version;
  final String type;

  @JsonKey(includeFromJson: false, includeToJson: false)
  ui.Image? _runtimeImage;

  @JsonKey(includeFromJson: false, includeToJson: false)
  ui.Picture? _runtimePicture;

  SmudgeCommand(
    super.paint,
    this.imageData,
    this.points,
    this.maxPressure,
    this.maxSize,
    this.minSize,
    this.canvasWidth,
    this.canvasHeight, {
    int? version,
    this.type = SerializerType.SMUDGE_COMMAND,
    ui.Picture? runtimePicture,
  })  : _runtimePicture = runtimePicture,
        version = version ??
            VersionStrategyManager.strategy.getSmudgeCommandVersion();

  @override
  Future<void> prepareForRuntime() async {
    if (_runtimeImage == null && imageData.isNotEmpty) {
      try {
        final buffer = await ui.ImmutableBuffer.fromUint8List(imageData);
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        final codec = await descriptor.instantiateCodec();
        final frameInfo = await codec.getNextFrame();
        _runtimeImage = frameInfo.image;
      } catch (e, stacktrace) {
        logger.severe('Failed to decode SmudgeCommand imageData', e, stacktrace);
        _runtimeImage = null;
      }
    }
  }

  @override
  void call(ui.Canvas canvas) {
    if (points.isEmpty || (_runtimeImage == null && _runtimePicture == null)) {
      return;
    }
    if (canvasWidth <= 0 || canvasHeight <= 0 || maxSize <= 0) {
      return;
    }

    canvas.save();
    canvas.clipRect(ui.Rect.fromLTWH(0, 0, canvasWidth, canvasHeight));

    final int count = points.length;
    final double sizeStep =
        count > 1 ? (maxSize - minSize) / (count - 1) : 0.0;
    double cumulativeAlpha = 1.0;

    for (int i = 0; i < count; i++) {
      final double stepPressure = maxPressure - i * smudgePressureUpdateStep;
      if (stepPressure <= 0) break;

      cumulativeAlpha *= stepPressure.clamp(0.0, 1.0);
      if (cumulativeAlpha < 0.005) break;

      final double currentSize = (maxSize - sizeStep * i).clamp(0.0, maxSize);
      if (currentSize <= 0) break;

      final ui.Rect dst = ui.Rect.fromCenter(
        center: points[i],
        width: currentSize,
        height: currentSize,
      );

      if (_runtimeImage != null) {
        final src = ui.Rect.fromLTWH(
          0,
          0,
          _runtimeImage!.width.toDouble(),
          _runtimeImage!.height.toDouble(),
        );
        final stampPaint = ui.Paint()
          ..color = ui.Color.fromRGBO(255, 255, 255, cumulativeAlpha)
          ..filterQuality = ui.FilterQuality.low;
        canvas.drawImageRect(_runtimeImage!, src, dst, stampPaint);
      } else if (_runtimePicture != null) {
        final double scale = currentSize / maxSize.round().clamp(1, 100);
        canvas.saveLayer(
          dst,
          ui.Paint()
            ..color = ui.Color.fromRGBO(255, 255, 255, cumulativeAlpha),
        );
        canvas.translate(dst.left, dst.top);
        canvas.scale(scale, scale);
        canvas.drawPicture(_runtimePicture!);
        canvas.restore();
      }
    }

    canvas.restore();
  }

  @override
  List<Object?> get props => [
        paint,
        imageData,
        points,
        maxPressure,
        maxSize,
        minSize,
        canvasWidth,
        canvasHeight,
        version,
        type,
      ];

  @override
  Map<String, dynamic> toJson() => _$SmudgeCommandToJson(this);

  factory SmudgeCommand.fromJson(Map<String, dynamic> json) {
    final int version = json['version'] as int? ?? Version.v1;
    switch (version) {
      case Version.v1:
      default:
        return _$SmudgeCommandFromJson(json);
    }
  }
}
