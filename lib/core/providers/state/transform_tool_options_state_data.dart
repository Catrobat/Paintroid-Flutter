import 'package:freezed_annotation/freezed_annotation.dart';

part 'transform_tool_options_state_data.freezed.dart';

@immutable
@freezed
class TransformToolOptionsStateData with _$TransformToolOptionsStateData {
  const factory TransformToolOptionsStateData({
    @Default(1) int width,
    @Default(1) int height,
    @Default(100) int resizePercentage,
    @Default(false) bool isSetCenter,
    @Default(true) bool isWidthValid,
    @Default(true) bool isHeightValid,
    @Default(0) int boxSyncSignal,
    @Default(0) int maxResolutionWarningSignal,
  }) = _TransformToolOptionsStateData;
}
