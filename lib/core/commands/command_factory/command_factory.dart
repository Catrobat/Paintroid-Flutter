import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/clipboard_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/import_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/delete_region_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/text_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/line_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/path_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/ellipse_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/heart_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/square_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/star_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/spray_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/color_changed_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/crop_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/commands/path_with_action_history.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/enums/shape_style.dart';

class CommandFactory {
  const CommandFactory();

  PathCommand createPathCommand(
    PathWithActionHistory path,
    Paint paint, {
    bool isCursor = false,
  }) =>
      PathCommand(path, paint, isCursorPath: isCursor);

  LineCommand createLineCommand(
    PathWithActionHistory path,
    Paint paint,
    Offset startPoint,
    Offset endPoint,
  ) =>
      LineCommand(path, paint, startPoint, endPoint);

  SquareShapeCommand createSquareShapeCommand(
    Paint paint,
    Offset topLeft,
    Offset topRight,
    Offset bottomLeft,
    Offset bottomRight,
    ShapeStyle style,
  ) =>
      SquareShapeCommand(
          paint, topLeft, topRight, bottomLeft, bottomRight, style);

  EllipseShapeCommand createEllipseShapeCommand(
    Paint paint,
    double radiusX,
    double radiusY,
    Offset center,
    ShapeStyle style,
    double angle,
  ) =>
      EllipseShapeCommand(
        paint,
        radiusX,
        radiusY,
        center,
        style,
        angle,
      );

  ClipboardCommand createClipboardCommand(
    Paint paint,
    Uint8List imageData,
    ui.Offset offset,
    double scale,
    double rotation,
  ) =>
      ClipboardCommand(
        paint,
        imageData,
        offset,
        scale,
        rotation,
      );

  ImportCommand createImportCommand(
    Paint paint,
    Uint8List imageData,
    ui.Offset offset,
    double scale,
    double rotation,
  ) =>
      ImportCommand(
        paint,
        imageData,
        offset,
        scale,
        rotation,
      );

  TextCommand createTextCommand(
    Offset point,
    String text,
    TextStyle style,
    double fontSize,
    Paint paint,
    double rotationAngle, {
    double scaleX = 1.0,
    double scaleY = 1.0,
  }) =>
      TextCommand(
        point,
        text,
        style,
        fontSize,
        paint,
        rotationAngle: rotationAngle,
        scaleX: scaleX,
        scaleY: scaleY,
      );

  StarShapeCommand createStarShapeCommand(
    Paint paint,
    int numPoints,
    double angle,
    Offset center,
    ShapeStyle style,
    double radiusX,
    double radiusY,
  ) =>
      StarShapeCommand(
        paint,
        numPoints,
        angle,
        center,
        style,
        radiusX,
        radiusY,
      );

  HeartShapeCommand createHeartShapeCommand(
    Paint paint,
    double width,
    double height,
    double angle,
    Offset center,
    ShapeStyle style,
  ) =>
      HeartShapeCommand(paint, width, height, angle, center, style);

  SprayCommand createSprayCommand(List<Offset> points, Paint paint) {
    return SprayCommand(points, paint);
  }

  DeleteRegionCommand createDeleteRegionCommand(
    ui.Rect region,
  ) =>
      DeleteRegionCommand(
        Paint(),
        region,
      );

  ColorChangedCommand createColorChangedCommand(
    Color oldColor,
    Color newColor,
    Paint paint,
  ) =>
      ColorChangedCommand(
        oldColor: oldColor,
        newColor: newColor,
        paint: paint,
      );

  CropCommand createCropCommand(
    int left,
    int top,
    int right,
    int bottom,
    int maxResolution,
  ) =>
      CropCommand(left, top, right, bottom, maxResolution);

  ResizeCommand createResizeCommand(int newWidth, int newHeight) =>
      ResizeCommand(newWidth, newHeight);

  RotateCommand createRotateCommand(RotateDirection rotateDirection) =>
      RotateCommand(rotateDirection);

  FlipCommand createFlipCommand(FlipDirection flipDirection) =>
      FlipCommand(flipDirection);
}
