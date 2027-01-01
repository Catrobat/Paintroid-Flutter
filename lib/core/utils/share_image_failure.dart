import 'package:paintroid/core/utils/failure.dart';

class ShareImageFailure extends Failure {
  const ShareImageFailure._(super.message);

  static const unidentified = ShareImageFailure._('Could not share image');
}
