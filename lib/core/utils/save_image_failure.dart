import 'package:paintroid/core/utils/failure.dart';

class SaveImageFailure extends Failure {
  const SaveImageFailure._(super.message);

  static const permissionDenied =
      SaveImageFailure._('Permission to save photos is denied in settings');
  static const userCancelled =
      SaveImageFailure._('User did not choose a save location');
  static const unidentified = SaveImageFailure._('Could not save image');
  static const deletionFailed = SaveImageFailure._('Could not delete image');
  static const renamingFailed = SaveImageFailure._('Could not rename project');
  static const fileAlreadyExists =
      SaveImageFailure._('A file with this name already exists');
}
