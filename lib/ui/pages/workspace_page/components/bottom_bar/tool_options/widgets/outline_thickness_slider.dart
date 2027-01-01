import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paintroid/core/providers/object/tools/text_tool_options_state_provider.dart';
import 'package:paintroid/ui/theme/theme.dart';

class OutlineThicknessSlider extends ConsumerWidget {
  const OutlineThicknessSlider({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thickness = ref.watch(
      textToolOptionsStateProvider.select((state) => state.outlineThickness),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        height: 25,
        child: Row(
          children: [
            Container(
              width: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: PaintroidTheme.of(context).onSurfaceColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${thickness.round()}%',
                softWrap: false,
                style: PaintroidTheme.of(context).textTheme.bodyMedium,
              ),
            ),
            Expanded(
              child: Slider(
                key: const Key('text_tool_outline_thickness'),
                value: thickness,
                max: 100,
                divisions: 100,
                onChanged: ref
                    .read(textToolOptionsStateProvider.notifier)
                    .setOutlineThickness,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
