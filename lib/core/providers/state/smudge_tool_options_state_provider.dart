import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'smudge_tool_options_state_provider.g.dart';

typedef SmudgeToolOptionsData = ({double pressure, double drag});

@Riverpod(keepAlive: true)
class SmudgeToolOptionsStateProvider extends _$SmudgeToolOptionsStateProvider {
  @override
  SmudgeToolOptionsData build() => (pressure: 50, drag: 50);

  void updatePressure(double pressure) {
    state = (pressure: pressure, drag: state.drag);
  }

  void updateDrag(double drag) {
    state = (pressure: state.pressure, drag: drag);
  }
}
