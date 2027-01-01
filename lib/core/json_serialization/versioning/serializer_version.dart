class SerializerVersion {
  static const int PAINT_VERSION = Version.v1;
  static const int CATROBAT_IMAGE_VERSION = Version.v1;
  static const int PATH_COMMAND_VERSION = Version.v1;
  static const int LINE_COMMAND_VERSION = Version.v1;
  static const int SQUARE_SHAPE_COMMAND_VERSION = Version.v1;
  static const int ELLIPSE_SHAPE_COMMAND_VERSION = Version.v1;
  static const int TEXT_COMMAND_VERSION = Version.v1;
  static const int STAR_SHAPE_COMMAND_VERSION = Version.v1;
  static const int HEART_SHAPE_COMMAND_VERSION = Version.v1;
  static const int SPRAY_COMMAND_VERSION = Version.v1;
  static const int CLIPBOARD_COMMAND_VERSION = Version.v1;
  static const int IMPORT_COMMAND_VERSION = Version.v1;
  static const int DELETE_REGION_COMMAND_VERSION = Version.v1;
  static const int COLOR_CHANGED_COMMAND_VERSION = Version.v1;
  static const int CROP_COMMAND_VERSION = Version.v1;
  static const int RESIZE_COMMAND_VERSION = Version.v1;
  static const int ROTATE_COMMAND_VERSION = Version.v1;
  static const int FLIP_COMMAND_VERSION = Version.v1;
}

class Version {
  static const int v1 = 1;
  static const int v2 = 2;
  static const int v3 = 3;
}

class SerializerType {
  static const String PATH_COMMAND = 'PathCommand';
  static const String LINE_COMMAND = 'LineCommand';
  static const String MOVE_TO_ACTION = 'MoveToAction';
  static const String LINE_TO_ACTION = 'LineToAction';
  static const String CLOSE_ACTION = 'CloseAction';
  static const String QUAD_TO_ACTION = 'QuadToAction';
  static const String CUBIC_TO_ACTION = 'CubicToAction';
  static const String SQUARE_SHAPE_COMMAND = 'SquareShapeCommand';
  static const String ELLIPSE_SHAPE_COMMAND = 'EllipseShapeCommand';
  static const String TEXT_COMMAND = 'TextCommand';
  static const String STAR_SHAPE_COMMAND = 'StarShapeCommand';
  static const String HEART_SHAPE_COMMAND = 'HeartShapeCommand';
  static const String SPRAY_COMMAND = 'SprayCommand';
  static const String CLIPBOARD_COMMAND = 'ClipboardCommand';
  static const String IMPORT_COMMAND = 'ImportCommand';
  static const String DELETE_REGION_COMMAND = 'DeleteRegionCommand';
  static const String COLOR_CHANGED_COMMAND = 'ColorChangedCommand';
  static const String CROP_COMMAND = 'CropCommand';
  static const String RESIZE_COMMAND = 'ResizeCommand';
  static const String ROTATE_COMMAND = 'RotateCommand';
  static const String FLIP_COMMAND = 'FlipCommand';
}
