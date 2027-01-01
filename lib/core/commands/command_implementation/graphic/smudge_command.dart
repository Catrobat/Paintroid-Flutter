// ignore_for_file: must_be_immutable

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/json_serialization/converter/offset_converter.dart';
import 'package:paintroid/core/json_serialization/converter/paint_converter.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import 'package:paintroid/core/json_serialization/versioning/version_strategy.dart';

class _SmudgeReplayProcessor {
  final Uint8List pixels;
  final int imageWidth;
  final int imageHeight;
  final double baseWidth;
  final double pressure;
  final double drag;
  final bool squareCap;
  final int smudgeBufferSize;
  final Uint8List smudgeBuffer;
  final List<List<double>> dabRectangles = [];

  double _distanceAlongStroke = 0;
  double _distanceSinceLastDab = 0;
  double? _activeDabSpacing;
  int _dabCount = 0;
  int _pixelOperationCount = 0;
  bool _workLimitReached = false;

  _SmudgeReplayProcessor(
    Uint8List sourcePixels,
    this.imageWidth,
    this.imageHeight,
    double strokeWidth,
    this.pressure,
    this.drag,
    this.squareCap,
  ) : pixels = Uint8List.fromList(sourcePixels),
      baseWidth = strokeWidth.clamp(1.0, 100.0).toDouble(),
      smudgeBufferSize = strokeWidth.clamp(1.0, 100.0).ceil(),
      smudgeBuffer = Uint8List(
        strokeWidth.clamp(1.0, 100.0).ceil() *
            strokeWidth.clamp(1.0, 100.0).ceil() *
            4,
      );

  void applyPoints(List<List<double>> points, Uint8List? initialBuffer) {
    if (points.isEmpty) return;
    if (initialBuffer == null) {
      _initializeSmudgeBuffer(points.first[0], points.first[1]);
    } else {
      smudgeBuffer.setRange(0, smudgeBuffer.length, initialBuffer);
    }
    for (var index = 1; index < points.length; index++) {
      final start = points[index - 1];
      final end = points[index];
      _applySegment(start[0], start[1], end[0], end[1]);
    }
  }

  void _initializeSmudgeBuffer(double centerX, double centerY) {
    final halfSize = smudgeBufferSize / 2;
    var bufferIndex = 0;
    for (var y = 0; y < smudgeBufferSize; y++) {
      final sourceY = (centerY + y + 0.5 - halfSize).floor().clamp(
        0,
        imageHeight - 1,
      );
      for (var x = 0; x < smudgeBufferSize; x++) {
        final sourceX = (centerX + x + 0.5 - halfSize).floor().clamp(
          0,
          imageWidth - 1,
        );
        final sourceIndex = (sourceY * imageWidth + sourceX) * 4;
        smudgeBuffer[bufferIndex++] = pixels[sourceIndex];
        smudgeBuffer[bufferIndex++] = pixels[sourceIndex + 1];
        smudgeBuffer[bufferIndex++] = pixels[sourceIndex + 2];
        smudgeBuffer[bufferIndex++] = pixels[sourceIndex + 3];
      }
    }
  }

  void _applySegment(double startX, double startY, double endX, double endY) {
    if (_workLimitReached) return;
    final deltaX = endX - startX;
    final deltaY = endY - startY;
    final segmentDistance = math.sqrt(deltaX * deltaX + deltaY * deltaY);
    if (segmentDistance == 0) return;
    if (!segmentDistance.isFinite) {
      throw FormatException('Smudge command contains an invalid segment.');
    }

    final fadeDistance = baseWidth * (1 + pressure / 10);
    var segmentProgress = 0.0;
    while (segmentProgress < segmentDistance) {
      final progress = (_distanceAlongStroke / fadeDistance)
          .clamp(0.0, 1.0)
          .toDouble();
      if (progress >= 1) {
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
        final progressAtDab = (_distanceAlongStroke / fadeDistance)
            .clamp(0.0, 1.0)
            .toDouble();
        final dabWidth = (baseWidth * (1 - drag / 100 * progressAtDab)).clamp(
          1.0,
          baseWidth,
        );
        _applyDab(
          startX + deltaX * (segmentProgress / segmentDistance),
          startY + deltaY * (segmentProgress / segmentDistance),
          dabWidth,
          1 - progressAtDab,
        );
        if (_workLimitReached) return;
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
        final progressAtDab = (_distanceAlongStroke / fadeDistance)
            .clamp(0.0, 1.0)
            .toDouble();
        final dabWidth = (baseWidth * (1 - drag / 100 * progressAtDab)).clamp(
          1.0,
          baseWidth,
        );
        _applyDab(
          startX + deltaX * (nextProgress / segmentDistance),
          startY + deltaY * (nextProgress / segmentDistance),
          dabWidth,
          1 - progressAtDab,
        );
        if (_workLimitReached) return;
        _distanceSinceLastDab = 0;
        _activeDabSpacing = null;
      }
    }
  }

  void _applyDab(
    double centerX,
    double centerY,
    double stampWidth,
    double fade,
  ) {
    if (_dabCount >= SmudgeCommand._maxDabs) {
      _workLimitReached = true;
      return;
    }
    final radius = stampWidth / 2;
    final left = math.max(0, (centerX - radius - 1).floor());
    final top = math.max(0, (centerY - radius - 1).floor());
    final right = math.min(imageWidth - 1, (centerX + radius + 1).ceil());
    final bottom = math.min(imageHeight - 1, (centerY + radius + 1).ceil());
    if (left > right || top > bottom) {
      _dabCount++;
      return;
    }
    final pixelOperations = (right - left + 1) * (bottom - top + 1);
    if (_pixelOperationCount + pixelOperations >
        SmudgeCommand._maxPixelOperations) {
      _workLimitReached = true;
      return;
    }
    _pixelOperationCount += pixelOperations;
    if (fade > 0) {
      dabRectangles.add([
        centerX - radius - 0.5,
        centerY - radius - 0.5,
        centerX + radius + 0.5,
        centerY + radius + 0.5,
      ]);
    }

    final halfBufferSize = smudgeBufferSize / 2;
    for (var y = top; y <= bottom; y++) {
      final offsetY = y + 0.5 - centerY;
      for (var x = left; x <= right; x++) {
        final offsetX = x + 0.5 - centerX;
        final coverage = _brushCoverage(offsetX, offsetY, radius);
        final mix = 0.78 * fade * coverage;
        final targetIndex = (y * imageWidth + x) * 4;
        final bufferX = (offsetX + halfBufferSize).floor().clamp(
          0,
          smudgeBufferSize - 1,
        );
        final bufferY = (offsetY + halfBufferSize).floor().clamp(
          0,
          smudgeBufferSize - 1,
        );
        final bufferIndex = (bufferY * smudgeBufferSize + bufferX) * 4;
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
    _dabCount++;
    if (_dabCount >= SmudgeCommand._maxDabs) _workLimitReached = true;
  }

  double _brushCoverage(double x, double y, double radius) {
    if (squareCap) {
      final horizontal = (radius + 0.5 - x.abs()).clamp(0.0, 1.0);
      final vertical = (radius + 0.5 - y.abs()).clamp(0.0, 1.0);
      return math.min(horizontal, vertical).toDouble();
    }
    return (radius + 0.5 - math.sqrt(x * x + y * y)).clamp(0.0, 1.0).toDouble();
  }
}

Map<String, Object> _replaySmudgeCommand(Map<String, Object> message) {
  final sourcePixels = (message['sourcePixels'] as TransferableTypedData)
      .materialize()
      .asUint8List();
  final processor = _SmudgeReplayProcessor(
    sourcePixels,
    message['imageWidth'] as int,
    message['imageHeight'] as int,
    message['strokeWidth'] as double,
    message['pressure'] as double,
    message['drag'] as double,
    message['squareCap'] as bool,
  );
  final initialBufferData = message['initialSmudgeBuffer'];
  final initialBuffer = initialBufferData is TransferableTypedData
      ? initialBufferData.materialize().asUint8List()
      : null;
  processor.applyPoints(
    message['points'] as List<List<double>>,
    initialBuffer,
  );
  return {
    'workingPixels': TransferableTypedData.fromList([processor.pixels]),
    'dabRectangles': processor.dabRectangles,
  };
}

class SmudgeCommand extends GraphicCommand {
  static const int _maxImagePixels = 16777216;
  static const int _maxPoints = 100000;
  static const int _maxDabs = 100000;
  static const int _maxPixelOperations = 5000000;

  Uint8List sourceImageData;
  final List<ui.Offset> points;
  final double pressure;
  final double drag;
  final String type;
  final int version;
  ui.Offset imageOrigin;
  Uint8List? initialSmudgeBuffer;

  ui.Image? _previewImage;
  Uint8List? _sourcePixels;
  Uint8List? _workingPixels;
  Uint8List? _smudgeBuffer;
  Uint8List? _initialSmudgeBuffer;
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
    this.imageOrigin = ui.Offset.zero,
    this.initialSmudgeBuffer,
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
      final replayResult =
          await compute<Map<String, Object>, Map<String, Object>>(
            _replaySmudgeCommand,
            {
              'sourcePixels': TransferableTypedData.fromList([_sourcePixels!]),
              'imageWidth': _imageWidth,
              'imageHeight': _imageHeight,
              'strokeWidth': paint.strokeWidth,
              'pressure': pressure,
              'drag': drag,
              'squareCap': paint.strokeCap == ui.StrokeCap.square,
              'points': points
                  .map(
                    (point) => [
                      point.dx - imageOrigin.dx,
                      point.dy - imageOrigin.dy,
                    ],
                  )
                  .toList(),
              if (initialSmudgeBuffer != null)
                'initialSmudgeBuffer': TransferableTypedData.fromList([
                  initialSmudgeBuffer!,
                ]),
            },
          );
      _workingPixels = (replayResult['workingPixels'] as TransferableTypedData)
          .materialize()
          .asUint8List();
      _dirtyPath = ui.Path();
      final dabRectangles = replayResult['dabRectangles'] as List<List<double>>;
      for (final rectangle in dabRectangles) {
        final dabBounds = ui.Rect.fromLTRB(
          rectangle[0],
          rectangle[1],
          rectangle[2],
          rectangle[3],
        );
        if (paint.strokeCap == ui.StrokeCap.square) {
          _dirtyPath.addRect(dabBounds);
        } else {
          _dirtyPath.addOval(dabBounds);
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
      _initialSmudgeBuffer = null;
      _initialSmudgeBuffer = null;
    }
  }

  Future<void> prepareForStroke() async {
    _validateInput();
    await _decodeSourceImage();
    _resetWorkingPixels();
    _lastAppliedPoint = points.isEmpty ? null : points.last;
    if (_lastAppliedPoint case final point?) {
      _initializeSmudgeBuffer(point - imageOrigin);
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
    _applySegment(previous - imageOrigin, point - imageOrigin);
    _lastAppliedPoint = point;
    await _refreshPreviewImage();
  }

  Future<void> finishStroke() async {
    await _compactSourceToStroke();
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
      _sourcePixels = pixelData.buffer.asUint8List(
        pixelData.offsetInBytes,
        pixelData.lengthInBytes,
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
    _initialSmudgeBuffer = Uint8List.fromList(buffer);
  }

  Future<void> _compactSourceToStroke() async {
    final sourcePixels = _sourcePixels;
    final workingPixels = _workingPixels;
    final startPoint = points.isEmpty ? null : points.first - imageOrigin;
    if (sourcePixels == null ||
        workingPixels == null ||
        startPoint == null ||
        _imageWidth <= 0 ||
        _imageHeight <= 0) {
      return;
    }

    final halfBufferSize = _smudgeBufferSize / 2;
    final bounds = _dirtyPath.getBounds().expandToInclude(
      ui.Rect.fromLTRB(
        startPoint.dx - halfBufferSize - 1,
        startPoint.dy - halfBufferSize - 1,
        startPoint.dx + halfBufferSize + 1,
        startPoint.dy + halfBufferSize + 1,
      ),
    );
    final left = bounds.left.floor().clamp(0, _imageWidth - 1);
    final top = bounds.top.floor().clamp(0, _imageHeight - 1);
    final right = bounds.right.ceil().clamp(left + 1, _imageWidth);
    final bottom = bounds.bottom.ceil().clamp(top + 1, _imageHeight);
    final cropWidth = right - left;
    final cropHeight = bottom - top;

    final croppedSource = _cropPixels(
      sourcePixels,
      _imageWidth,
      left,
      top,
      cropWidth,
      cropHeight,
    );
    final croppedWorking = _cropPixels(
      workingPixels,
      _imageWidth,
      left,
      top,
      cropWidth,
      cropHeight,
    );
    final croppedDirtyPath = _dirtyPath.shift(
      ui.Offset(-left.toDouble(), -top.toDouble()),
    );
    final croppedSourceImageData = await _encodePixelsAsPng(
      croppedSource,
      cropWidth,
      cropHeight,
      croppedDirtyPath,
    );
    final croppedPreview = await _decodePixels(
      croppedWorking,
      cropWidth,
      cropHeight,
    );

    _previewImage?.dispose();
    _previewImage = croppedPreview;
    sourceImageData = croppedSourceImageData;
    initialSmudgeBuffer = _initialSmudgeBuffer == null
        ? null
        : Uint8List.fromList(_initialSmudgeBuffer!);
    _sourcePixels = croppedSource;
    _workingPixels = croppedWorking;
    imageOrigin += ui.Offset(left.toDouble(), top.toDouble());
    _imageWidth = cropWidth;
    _imageHeight = cropHeight;
    _dirtyPath = croppedDirtyPath;
  }

  Uint8List _cropPixels(
    Uint8List pixels,
    int sourceWidth,
    int left,
    int top,
    int width,
    int height,
  ) {
    final cropped = Uint8List(width * height * 4);
    for (var row = 0; row < height; row++) {
      final sourceOffset = ((top + row) * sourceWidth + left) * 4;
      final targetOffset = row * width * 4;
      cropped.setRange(
        targetOffset,
        targetOffset + width * 4,
        pixels,
        sourceOffset,
      );
    }
    return cropped;
  }

  Future<Uint8List> _encodePixelsAsPng(
    Uint8List pixels,
    int width,
    int height,
    ui.Path clipPath,
  ) async {
    final sourceImage = await _decodePixels(pixels, width, height);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..clipPath(clipPath, doAntiAlias: false);
    canvas.drawImage(
      sourceImage,
      ui.Offset.zero,
      ui.Paint()..blendMode = ui.BlendMode.src,
    );
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Unable to encode the smudge source crop.');
      }
      return Uint8List.fromList(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
      );
      } finally {
        image.dispose();
      }
    } finally {
      sourceImage.dispose();
      picture.dispose();
    }
  }

  Future<ui.Image> _decodePixels(
    Uint8List pixels,
    int width,
    int height,
  ) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: width,
        height: height,
        pixelFormat: ui.PixelFormat.rgba8888,
        rowBytes: width * 4,
      );
      codec = await descriptor.instantiateCodec();
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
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
        !paint.strokeWidth.isFinite ||
        !imageOrigin.dx.isFinite ||
        !imageOrigin.dy.isFinite ||
        (initialSmudgeBuffer != null &&
            initialSmudgeBuffer!.length !=
                paint.strokeWidth.clamp(1.0, 100.0).ceil() *
                    paint.strokeWidth.clamp(1.0, 100.0).ceil() *
                    4)) {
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
      pixels,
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
    canvas.translate(imageOrigin.dx, imageOrigin.dy);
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
    imageOrigin,
    initialSmudgeBuffer,
  ];

  @override
  Map<String, dynamic> toJson() => {
    'sourceImageData': base64Encode(sourceImageData),
    'points': points.map(const OffsetConverter().toJson).toList(),
    'paint': const PaintConverter().toJson(paint),
    'pressure': pressure,
    'drag': drag,
    'imageOrigin': const OffsetConverter().toJson(imageOrigin),
    if (initialSmudgeBuffer != null)
      'initialSmudgeBuffer': base64Encode(initialSmudgeBuffer!),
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
    imageOrigin: json['imageOrigin'] == null
        ? ui.Offset.zero
        : const OffsetConverter().fromJson(
            json['imageOrigin'] as Map<String, dynamic>,
          ),
    initialSmudgeBuffer: json['initialSmudgeBuffer'] == null
        ? null
        : base64Decode(json['initialSmudgeBuffer'] as String),
    type: json['type'] as String? ?? SerializerType.SMUDGE_COMMAND,
    version: (json['version'] as num?)?.toInt() ?? Version.v1,
  );
}
