import 'package:freezed_annotation/freezed_annotation.dart';

part 'smudge_tool_options_state_data.freezed.dart';

@immutable
@freezed
class SmudgeToolOptionsStateData with _$SmudgeToolOptionsStateData {
  const factory SmudgeToolOptionsStateData({
    @Default(50.0) double pressure,
    @Default(50.0) double drag,
  }) = _SmudgeToolOptionsStateData;
}
