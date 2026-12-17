import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/state/smudge_tool_options_state_provider.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/stroke_cap_chips.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/stroke_width_slider.dart';

class SmudgeToolOptions extends ConsumerWidget {
  const SmudgeToolOptions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(smudgeToolOptionsStateProvider);
    final optionsNotifier = ref.read(smudgeToolOptionsStateProvider.notifier);
    final localizations = AppLocalizations.of(context);

    return Column(
      children: [
        const StrokeWidthSlider(),
        _percentageSlider(
          title: localizations.smudgeToolDialogPressureTitle,
          value: options.pressure,
          onChanged: optionsNotifier.updatePressure,
        ),
        _percentageSlider(
          title: localizations.smudgeToolDialogDragTitle,
          value: options.drag,
          onChanged: optionsNotifier.updateDrag,
        ),
        const Spacer(),
        const StrokeCapChips(),
      ],
    );
  }

  Widget _percentageSlider({
    required String title,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(width: 88, child: Text('$title: ${value.toInt()}%')),
        Expanded(
          child: Slider(
            key: ValueKey('smudge-${title.toLowerCase()}-slider'),
            value: value,
            min: 0,
            max: 100,
            divisions: 100,
            label: '${value.toInt()}%',
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
