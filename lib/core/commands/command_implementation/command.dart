import 'package:equatable/equatable.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/clipboard_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/import_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/delete_region_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/line_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/path_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/ellipse_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/square_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/text_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/heart_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/star_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/color_changed_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/crop_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';

abstract class Command with EquatableMixin {
  const Command();

  Map<String, dynamic> toJson();

  Future<void> prepareForRuntime() async {}

  factory Command.fromJson(Map<String, dynamic> json) {
    String type = json['type'] as String;
    switch (type) {
      case SerializerType.PATH_COMMAND:
        return PathCommand.fromJson(json);
      case SerializerType.LINE_COMMAND:
        return LineCommand.fromJson(json);
      case SerializerType.SQUARE_SHAPE_COMMAND:
        return SquareShapeCommand.fromJson(json);
      case SerializerType.ELLIPSE_SHAPE_COMMAND:
        return EllipseShapeCommand.fromJson(json);
      case SerializerType.CLIPBOARD_COMMAND:
        return ClipboardCommand.fromJson(json);
      case SerializerType.IMPORT_COMMAND:
        return ImportCommand.fromJson(json);
      case SerializerType.DELETE_REGION_COMMAND:
        return DeleteRegionCommand.fromJson(json);
      case SerializerType.TEXT_COMMAND:
        return TextCommand.fromJson(json);
      case SerializerType.HEART_SHAPE_COMMAND:
        return HeartShapeCommand.fromJson(json);
      case SerializerType.STAR_SHAPE_COMMAND:
        return StarShapeCommand.fromJson(json);
      case SerializerType.COLOR_CHANGED_COMMAND:
        return ColorChangedCommand.fromJson(json);
      case SerializerType.CROP_COMMAND:
        return CropCommand.fromJson(json);
      case SerializerType.RESIZE_COMMAND:
        return ResizeCommand.fromJson(json);
      case SerializerType.ROTATE_COMMAND:
        return RotateCommand.fromJson(json);
      case SerializerType.FLIP_COMMAND:
        return FlipCommand.fromJson(json);
      default:
        return PathCommand.fromJson(json);
    }
  }
}
