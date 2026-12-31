import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/ui/theme/theme.dart';

class SmudgeSliders extends ConsumerWidget {
  const SmudgeSliders({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localizations = AppLocalizations.of(context);
    final options = ref.watch(smudgeToolOptionsStateProvider);
    final notifier = ref.read(smudgeToolOptionsStateProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PercentageSliderRow(
          sliderKey: const ValueKey('smudge_pressure_slider'),
          label: localizations.smudgeToolDialogPressureTitle,
          value: options.pressure,
          onChanged: notifier.setPressure,
        ),
        const SizedBox(height: 4),
        _PercentageSliderRow(
          sliderKey: const ValueKey('smudge_drag_slider'),
          label: localizations.smudgeToolDialogDragTitle,
          value: options.drag,
          onChanged: notifier.setDrag,
        ),
      ],
    );
  }
}

class _PercentageSliderRow extends StatelessWidget {
  final Key sliderKey;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _PercentageSliderRow({
    required this.sliderKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = PaintroidTheme.of(context);
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Container(
            width: 72,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.onSurfaceColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              style: theme.textTheme.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                showValueIndicator: ShowValueIndicator.never,
              ),
              child: Slider(
                key: sliderKey,
                value: value,
                min: 0,
                max: 100,
                divisions: 100,
                label: '${value.round()}%',
                onChanged: onChanged,
              ),
            ),
          ),
          Container(
            width: 44,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.onSurfaceColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${value.round()}%',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
