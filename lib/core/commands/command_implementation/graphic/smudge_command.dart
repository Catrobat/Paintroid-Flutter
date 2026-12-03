// ignore_for_file: must_be_immutable

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/json_serialization/converter/offset_converter.dart';
import 'package:paintroid/core/json_serialization/converter/paint_converter.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';

class SmudgeCommand extends GraphicCommand {
  final Uint8List sourceImageData;
  final List<ui.Offset> points;
  final double pressure;
  final double drag;
  final String type;
  final int version;

  ui.Image? _previewImage;
  Uint8List? _sourcePixels;
  Uint8List? _workingPixels;
  int _imageWidth = 0;
  int _imageHeight = 0;
  double _distanceAlongStroke = 0;
  ui.Offset? _lastAppliedPoint;

  SmudgeCommand(
    this.sourceImageData,
    this.points,
    super.paint, {
    required this.pressure,
    required this.drag,
    this.type = SerializerType.SMUDGE_COMMAND,
    int? version,
  }) : version =
           version ?? VersionStrategyManager.strategy.getSmudgeCommandVersion();

  @override
  Future<void> prepareForRuntime() async {
    if (_previewImage != null && _workingPixels == null) return;
    await _decodeSourceImage();
    _resetWorkingPixels();
    if (points.isNotEmpty) {
      _lastAppliedPoint = points.first;
      for (var index = 1; index < points.length; index++) {
        _applySegment(points[index - 1], points[index]);
      }
    }
    await _refreshPreviewImage();
    _releaseWorkingPixels();
    _sourcePixels = null;
  }

  Future<void> prepareForStroke() async {
    await _decodeSourceImage();
    _resetWorkingPixels();
    _lastAppliedPoint = points.isEmpty ? null : points.last;
  }

  Future<void> addPoint(ui.Offset point) async {
    final previous = _lastAppliedPoint;
    if (_workingPixels == null || previous == null) {
      throw StateError('SmudgeCommand must be prepared before adding points.');
    }
    if (previous == point) return;

    points.add(point);
    _applySegment(previous, point);
    _lastAppliedPoint = point;
    await _refreshPreviewImage();
  }

  Future<void> finishStroke() async {
    _releaseWorkingPixels();
    _sourcePixels = null;
  }

  void dispose() {
    _previewImage?.dispose();
    _previewImage = null;
    _releaseWorkingPixels();
    _sourcePixels = null;
  }

  Future<void> _decodeSourceImage() async {
    if (_sourcePixels != null) return;
    final codec = await ui.instantiateImageCodec(sourceImageData);
    ui.Image decodedImage;
    try {
      decodedImage = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }

    try {
      final pixelData = await decodedImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (pixelData == null) {
        throw StateError('Unable to decode pixels for the smudge command.');
      }
      _imageWidth = decodedImage.width;
      _imageHeight = decodedImage.height;
      _sourcePixels = Uint8List.fromList(
        pixelData.buffer.asUint8List(
          pixelData.offsetInBytes,
          pixelData.lengthInBytes,
        ),
      );
      _previewImage?.dispose();
      _previewImage = decodedImage;
    } catch (_) {
      decodedImage.dispose();
      rethrow;
    }
  }

  void _resetWorkingPixels() {
    final source = _sourcePixels;
    if (source == null) {
      throw StateError('Smudge source pixels have not been decoded.');
    }
    _workingPixels = Uint8List.fromList(source);
    _distanceAlongStroke = 0;
  }

  void _releaseWorkingPixels() {
    _workingPixels = null;
    _lastAppliedPoint = null;
    _distanceAlongStroke = 0;
  }

  void _applySegment(ui.Offset start, ui.Offset end) {
    final delta = end - start;
    final segmentDistance = delta.distance;
    if (segmentDistance == 0) return;

    final baseWidth = paint.strokeWidth.clamp(1.0, 100.0).toDouble();
    final fadeDistance = baseWidth * (1 + pressure / 10);
    var segmentProgress = 0.0;

    while (segmentProgress < segmentDistance) {
      final progress = (_distanceAlongStroke / fadeDistance)
          .clamp(0.0, 1.0)
          .toDouble();
      final fade = 1 - progress;
      if (fade <= 0) {
        _distanceAlongStroke = fadeDistance;
        break;
      }

      final stampWidth = (baseWidth * (1 - drag / 100 * progress)).clamp(
        1.0,
        baseWidth,
      );
      final stepSize = math.max(0.5, stampWidth * 0.12);
      final step = math.min(stepSize, segmentDistance - segmentProgress);
      final sourceCenter = start + delta * (segmentProgress / segmentDistance);
      final nextProgress = segmentProgress + step;
      final targetCenter = start + delta * (nextProgress / segmentDistance);
      final stampFade = (1 - (_distanceAlongStroke + step / 2) / fadeDistance)
          .clamp(0.0, 1.0)
          .toDouble();

      _smudgeDab(sourceCenter, targetCenter, stampWidth, stampFade);
      segmentProgress = nextProgress;
      _distanceAlongStroke += step;
    }
  }

  void _smudgeDab(
    ui.Offset sourceCenter,
    ui.Offset targetCenter,
    double stampWidth,
    double fade,
  ) {
    final pixels = _workingPixels!;
    final radius = stampWidth / 2;
    final left = math.max(0, (targetCenter.dx - radius - 1).floor());
    final top = math.max(0, (targetCenter.dy - radius - 1).floor());
    final right = math.min(
      _imageWidth - 1,
      (targetCenter.dx + radius + 1).ceil(),
    );
    final bottom = math.min(
      _imageHeight - 1,
      (targetCenter.dy + radius + 1).ceil(),
    );
    if (left > right || top > bottom) return;

    final regionWidth = right - left + 1;
    final samplePixels = Uint8List(regionWidth * (bottom - top + 1) * 4);
    var sampleIndex = 0;

    for (var y = top; y <= bottom; y++) {
      final offsetY = y + 0.5 - targetCenter.dy;
      for (var x = left; x <= right; x++) {
        final offsetX = x + 0.5 - targetCenter.dx;
        final sourceX = (sourceCenter.dx + offsetX).floor().clamp(
          0,
          _imageWidth - 1,
        );
        final sourceY = (sourceCenter.dy + offsetY).floor().clamp(
          0,
          _imageHeight - 1,
        );
        final sourceIndex = (sourceY * _imageWidth + sourceX) * 4;
        samplePixels[sampleIndex++] = pixels[sourceIndex];
        samplePixels[sampleIndex++] = pixels[sourceIndex + 1];
        samplePixels[sampleIndex++] = pixels[sourceIndex + 2];
        samplePixels[sampleIndex++] = pixels[sourceIndex + 3];
      }
    }

    sampleIndex = 0;
    for (var y = top; y <= bottom; y++) {
      final offsetY = y + 0.5 - targetCenter.dy;
      for (var x = left; x <= right; x++) {
        final offsetX = x + 0.5 - targetCenter.dx;
        final coverage = _brushCoverage(offsetX, offsetY, radius);
        final mix = 0.78 * fade * coverage;
        final targetIndex = (y * _imageWidth + x) * 4;
        for (var channel = 0; channel < 4; channel++) {
          final target = pixels[targetIndex + channel];
          final source = samplePixels[sampleIndex + channel];
          pixels[targetIndex + channel] = (target + (source - target) * mix)
              .round();
        }
        sampleIndex += 4;
      }
    }
  }

  double _brushCoverage(double x, double y, double radius) {
    if (paint.strokeCap == ui.StrokeCap.square) {
      final horizontal = (radius + 0.5 - x.abs()).clamp(0.0, 1.0);
      final vertical = (radius + 0.5 - y.abs()).clamp(0.0, 1.0);
      return math.min(horizontal, vertical).toDouble();
    }

    return (radius + 0.5 - math.sqrt(x * x + y * y)).clamp(0.0, 1.0).toDouble();
  }

  Future<void> _refreshPreviewImage() async {
    final pixels = _workingPixels;
    if (pixels == null) return;
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.fromList(pixels),
      _imageWidth,
      _imageHeight,
      ui.PixelFormat.rgba8888,
      completer.complete,
      rowBytes: _imageWidth * 4,
    );
    final updatedImage = await completer.future;
    _previewImage?.dispose();
    _previewImage = updatedImage;
  }

  @override
  void call(ui.Canvas canvas) {
    final image = _previewImage;
    if (image == null) {
      throw StateError('SmudgeCommand must be prepared before it is drawn.');
    }
    final bounds = ui.Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawImage(
      image,
      ui.Offset.zero,
      ui.Paint()..blendMode = ui.BlendMode.src,
    );
    canvas.restore();
  }

  @override
  List<Object?> get props => [
    sourceImageData,
    points,
    paint,
    pressure,
    drag,
    type,
    version,
  ];

  @override
  Map<String, dynamic> toJson() => {
    'sourceImageData': base64Encode(sourceImageData),
    'points': points.map(const OffsetConverter().toJson).toList(),
    'paint': const PaintConverter().toJson(paint),
    'pressure': pressure,
    'drag': drag,
    'type': type,
    'version': version,
  };

  factory SmudgeCommand.fromJson(Map<String, dynamic> json) => SmudgeCommand(
    base64Decode(json['sourceImageData'] as String),
    (json['points'] as List<dynamic>)
        .map(
          (point) =>
              const OffsetConverter().fromJson(point as Map<String, dynamic>),
        )
        .toList(),
    const PaintConverter().fromJson(json['paint'] as Map<String, dynamic>),
    pressure: (json['pressure'] as num).toDouble(),
    drag: (json['drag'] as num).toDouble(),
    type: json['type'] as String? ?? SerializerType.SMUDGE_COMMAND,
    version: (json['version'] as num?)?.toInt() ?? Version.v1,
  );
}
