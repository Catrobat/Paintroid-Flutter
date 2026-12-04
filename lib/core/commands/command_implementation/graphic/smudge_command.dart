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
  static const int _maxImagePixels = 16777216;
  static const int _maxPoints = 100000;
  static const int _maxDabs = 100000;
  static const int _maxPixelOperations = 5000000;

  final Uint8List sourceImageData;
  final List<ui.Offset> points;
  final double pressure;
  final double drag;
  final String type;
  final int version;

  ui.Image? _previewImage;
  Uint8List? _sourcePixels;
  Uint8List? _workingPixels;
  Uint8List? _smudgeBuffer;
  int _smudgeBufferSize = 0;
  int _imageWidth = 0;
  int _imageHeight = 0;
  int _dabCount = 0;
  int _pixelOperationCount = 0;
  ui.Path _dirtyPath = ui.Path();
  double _distanceAlongStroke = 0;
  double _distanceSinceLastDab = 0;
  double? _activeDabSpacing;
  ui.Offset? _lastAppliedPoint;
  bool _workLimitReached = false;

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
    _validateInput();
    if (_previewImage != null && _workingPixels == null) return;
    await _decodeSourceImage();
    try {
      _resetWorkingPixels();
      if (points.isNotEmpty) {
        _lastAppliedPoint = points.first;
        _initializeSmudgeBuffer(points.first);
        for (var index = 1; index < points.length; index++) {
          _applySegment(points[index - 1], points[index]);
        }
      }
      await _refreshPreviewImage();
    } catch (_) {
      _previewImage?.dispose();
      _previewImage = null;
      rethrow;
    } finally {
      _releaseWorkingPixels();
      _sourcePixels = null;
    }
  }

  Future<void> prepareForStroke() async {
    _validateInput();
    await _decodeSourceImage();
    _resetWorkingPixels();
    _lastAppliedPoint = points.isEmpty ? null : points.last;
    if (_lastAppliedPoint case final point?) {
      _initializeSmudgeBuffer(point);
    }
  }

  Future<void> addPoint(ui.Offset point) async {
    final previous = _lastAppliedPoint;
    if (_workingPixels == null || previous == null) {
      throw StateError('SmudgeCommand must be prepared before adding points.');
    }
    if (!point.dx.isFinite ||
        !point.dy.isFinite ||
        points.length >= _maxPoints) {
      throw StateError('Smudge stroke exceeds supported input limits.');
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
    _dirtyPath = ui.Path();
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
      if (decodedImage.width * decodedImage.height > _maxImagePixels) {
        throw FormatException(
          'Smudge source image exceeds the supported pixel limit.',
        );
      }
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
    _dabCount = 0;
    _pixelOperationCount = 0;
    _dirtyPath = ui.Path();
    _distanceSinceLastDab = 0;
    _activeDabSpacing = null;
    _workLimitReached = false;
  }

  void _initializeSmudgeBuffer(ui.Offset center) {
    final pixels = _workingPixels!;
    _smudgeBufferSize = paint.strokeWidth.clamp(1.0, 100.0).ceil();
    final buffer = Uint8List(_smudgeBufferSize * _smudgeBufferSize * 4);
    final halfSize = _smudgeBufferSize / 2;
    var bufferIndex = 0;

    for (var y = 0; y < _smudgeBufferSize; y++) {
      final sourceY = (center.dy + y + 0.5 - halfSize).floor().clamp(
        0,
        _imageHeight - 1,
      );
      for (var x = 0; x < _smudgeBufferSize; x++) {
        final sourceX = (center.dx + x + 0.5 - halfSize).floor().clamp(
          0,
          _imageWidth - 1,
        );
        final sourceIndex = (sourceY * _imageWidth + sourceX) * 4;
        buffer[bufferIndex++] = pixels[sourceIndex];
        buffer[bufferIndex++] = pixels[sourceIndex + 1];
        buffer[bufferIndex++] = pixels[sourceIndex + 2];
        buffer[bufferIndex++] = pixels[sourceIndex + 3];
      }
    }
    _smudgeBuffer = buffer;
  }

  void _releaseWorkingPixels() {
    _workingPixels = null;
    _smudgeBuffer = null;
    _smudgeBufferSize = 0;
    _lastAppliedPoint = null;
    _distanceAlongStroke = 0;
    _distanceSinceLastDab = 0;
    _activeDabSpacing = null;
    _workLimitReached = false;
  }

  void _validateInput() {
    if (points.length > _maxPoints ||
        !pressure.isFinite ||
        pressure < 0 ||
        pressure > 100 ||
        !drag.isFinite ||
        drag < 0 ||
        drag > 100 ||
        !paint.strokeWidth.isFinite) {
      throw FormatException('Smudge command exceeds supported input limits.');
    }
    for (final point in points) {
      if (!point.dx.isFinite || !point.dy.isFinite) {
        throw FormatException('Smudge command contains an invalid point.');
      }
    }
  }

  void _applySegment(ui.Offset start, ui.Offset end) {
    if (_workLimitReached) return;
    final delta = end - start;
    final segmentDistance = delta.distance;
    if (segmentDistance == 0) return;
    if (!segmentDistance.isFinite) {
      throw FormatException('Smudge command contains an invalid segment.');
    }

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

      final stampWidthAtCurrentDistance =
          (baseWidth * (1 - drag / 100 * progress)).clamp(1.0, baseWidth);
      final stepSize =
          _activeDabSpacing ??
          math.max(0.5, stampWidthAtCurrentDistance * 0.12);
      _activeDabSpacing = stepSize;
      final distanceToDab = stepSize - _distanceSinceLastDab;
      if (distanceToDab <= 1e-9) {
        final targetCenter =
            start + delta * (segmentProgress / segmentDistance);
        final dabProgress = (_distanceAlongStroke / fadeDistance)
            .clamp(0.0, 1.0)
            .toDouble();
        final dabWidth = (baseWidth * (1 - drag / 100 * dabProgress)).clamp(
          1.0,
          baseWidth,
        );
        if (!_applyDab(targetCenter, dabWidth, 1 - dabProgress)) return;
        _distanceSinceLastDab = 0;
        _activeDabSpacing = null;
        continue;
      }

      final distanceToFadeEnd = fadeDistance - _distanceAlongStroke;
      if (distanceToFadeEnd <= 0) break;
      final step = math.min(
        math.min(distanceToDab, segmentDistance - segmentProgress),
        distanceToFadeEnd,
      );
      final nextProgress = segmentProgress + step;
      if (nextProgress <= segmentProgress) {
        throw FormatException('Smudge command segment exceeds the work limit.');
      }
      segmentProgress = nextProgress;
      _distanceAlongStroke += step;
      _distanceSinceLastDab += step;
      if (_distanceSinceLastDab + 1e-9 >= stepSize) {
        final targetCenter = start + delta * (nextProgress / segmentDistance);
        final dabProgress = (_distanceAlongStroke / fadeDistance)
            .clamp(0.0, 1.0)
            .toDouble();
        final dabWidth = (baseWidth * (1 - drag / 100 * dabProgress)).clamp(
          1.0,
          baseWidth,
        );
        if (!_applyDab(targetCenter, dabWidth, 1 - dabProgress)) return;
        _distanceSinceLastDab = 0;
        _activeDabSpacing = null;
      }
    }
  }

  bool _applyDab(ui.Offset targetCenter, double stampWidth, double fade) {
    if (_dabCount >= _maxDabs) {
      _workLimitReached = true;
      return false;
    }
    if (!_smudgeDab(targetCenter, stampWidth, fade)) {
      _workLimitReached = true;
      return false;
    }
    _dabCount++;
    if (_dabCount >= _maxDabs) _workLimitReached = true;
    return true;
  }

  bool _smudgeDab(ui.Offset targetCenter, double stampWidth, double fade) {
    final pixels = _workingPixels!;
    final smudgeBuffer = _smudgeBuffer!;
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
    if (left > right || top > bottom) return true;
    final pixelOperations = (right - left + 1) * (bottom - top + 1);
    if (_pixelOperationCount + pixelOperations > _maxPixelOperations) {
      return false;
    }
    _pixelOperationCount += pixelOperations;
    if (fade > 0) {
      final extent = radius + 0.5;
      if (paint.strokeCap == ui.StrokeCap.square) {
        _dirtyPath.addRect(
          ui.Rect.fromCenter(
            center: targetCenter,
            width: extent * 2,
            height: extent * 2,
          ),
        );
      } else {
        _dirtyPath.addOval(
          ui.Rect.fromCircle(center: targetCenter, radius: extent),
        );
      }
    }

    for (var y = top; y <= bottom; y++) {
      final offsetY = y + 0.5 - targetCenter.dy;
      for (var x = left; x <= right; x++) {
        final offsetX = x + 0.5 - targetCenter.dx;
        final coverage = _brushCoverage(offsetX, offsetY, radius);
        final mix = 0.78 * fade * coverage;
        final targetIndex = (y * _imageWidth + x) * 4;
        final bufferX = (offsetX + _smudgeBufferSize / 2).floor().clamp(
          0,
          _smudgeBufferSize - 1,
        );
        final bufferY = (offsetY + _smudgeBufferSize / 2).floor().clamp(
          0,
          _smudgeBufferSize - 1,
        );
        final bufferIndex = (bufferY * _smudgeBufferSize + bufferX) * 4;
        final pickup = 0.04 * fade * coverage;
        for (var channel = 0; channel < 4; channel++) {
          final target = pixels[targetIndex + channel];
          final source = smudgeBuffer[bufferIndex + channel];
          pixels[targetIndex + channel] = (target + (source - target) * mix)
              .round();
          smudgeBuffer[bufferIndex + channel] =
              (source + (target - source) * pickup).round();
        }
      }
    }
    return true;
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
    canvas.clipPath(_dirtyPath, doAntiAlias: false);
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
