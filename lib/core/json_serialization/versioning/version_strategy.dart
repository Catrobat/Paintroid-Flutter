import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';

abstract class IVersionStrategy {
  int getCatrobatImageVersion();

  int getPathCommandVersion();

  int getLineCommandVersion();

  int getSquareShapeCommandVersion();

  int getEllipseShapeCommandVersion();

  int getTextCommandVersion();

  int getStarShapeCommandVersion();

  int getHeartShapeCommandVersion();

  int getSprayCommandVersion();

  int getClipboardCommandVersion();

  int getImportCommandVersion();

  int getDeleteRegionCommandVersion();

  int getColorChangedCommandVersion();

  int getCropCommandVersion();

  int getResizeCommandVersion();

  int getRotateCommandVersion();

  int getFlipCommandVersion();
}

class ProductionVersionStrategy implements IVersionStrategy {
  @override
  int getCatrobatImageVersion() => SerializerVersion.CATROBAT_IMAGE_VERSION;

  @override
  int getPathCommandVersion() => SerializerVersion.PATH_COMMAND_VERSION;

  @override
  int getLineCommandVersion() => SerializerVersion.LINE_COMMAND_VERSION;

  @override
  int getSquareShapeCommandVersion() =>
      SerializerVersion.SQUARE_SHAPE_COMMAND_VERSION;

  @override
  int getEllipseShapeCommandVersion() =>
      SerializerVersion.ELLIPSE_SHAPE_COMMAND_VERSION;

  @override
  int getTextCommandVersion() => SerializerVersion.TEXT_COMMAND_VERSION;

  @override
  int getStarShapeCommandVersion() =>
      SerializerVersion.STAR_SHAPE_COMMAND_VERSION;

  @override
  int getHeartShapeCommandVersion() =>
      SerializerVersion.HEART_SHAPE_COMMAND_VERSION;

  @override
  int getSprayCommandVersion() => SerializerVersion.SPRAY_COMMAND_VERSION;

  @override
  int getClipboardCommandVersion() =>
      SerializerVersion.CLIPBOARD_COMMAND_VERSION;

  @override
  int getImportCommandVersion() => SerializerVersion.IMPORT_COMMAND_VERSION;

  @override
  int getDeleteRegionCommandVersion() =>
      SerializerVersion.DELETE_REGION_COMMAND_VERSION;

  @override
  int getColorChangedCommandVersion() =>
      SerializerVersion.COLOR_CHANGED_COMMAND_VERSION;

  @override
  int getCropCommandVersion() => SerializerVersion.CROP_COMMAND_VERSION;

  @override
  int getResizeCommandVersion() => SerializerVersion.RESIZE_COMMAND_VERSION;

  @override
  int getRotateCommandVersion() => SerializerVersion.ROTATE_COMMAND_VERSION;

  @override
  int getFlipCommandVersion() => SerializerVersion.FLIP_COMMAND_VERSION;
}

class VersionStrategyManager {
  static IVersionStrategy _strategy = ProductionVersionStrategy();

  static void setStrategy(IVersionStrategy strategy) {
    _strategy = strategy;
  }

  static IVersionStrategy get strategy => _strategy;
}
