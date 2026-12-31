import 'package:paintroid/core/providers/state/smudge_tool_options_state_data.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'smudge_tool_options_state_provider.g.dart';

@Riverpod(keepAlive: true)
class SmudgeToolOptionsStateProvider extends _$SmudgeToolOptionsStateProvider {
  @override
  SmudgeToolOptionsStateData build() {
    return const SmudgeToolOptionsStateData();
  }

  SmudgeToolOptionsStateData get currentState => state;

  void setPressure(double value) {
    state = state.copyWith(pressure: value.clamp(0.0, 100.0));
  }

  void setDrag(double value) {
    state = state.copyWith(drag: value.clamp(0.0, 100.0));
  }
}
