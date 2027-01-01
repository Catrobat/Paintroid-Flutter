import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/ui/shared/custom_action_chip.dart';
import 'package:paintroid/ui/theme/theme.dart';
import 'package:paintroid/core/localization/app_localizations.dart';

class StrokeCapChips extends ConsumerStatefulWidget {
  const StrokeCapChips({super.key});

  @override
  ConsumerState<StrokeCapChips> createState() => _StrokeCapToolOptionState();
}

class _StrokeCapToolOptionState extends ConsumerState<StrokeCapChips> {
  Color _roundChipBackgroundColor = Colors.blue;
  Color _squareChipBackgroundColor = Colors.white;

  void _changeActionChipBackgroundColor(StrokeCap strokeCap) {
    _roundChipBackgroundColor =
        strokeCap == StrokeCap.round ? Colors.blue : Colors.white;
    _squareChipBackgroundColor =
        strokeCap == StrokeCap.square ? Colors.blue : Colors.white;
    ref.read(paintProvider.notifier).updateStrokeCap(strokeCap);
  }

  BorderRadius _getToolPreviewBorderRadius(
      StrokeCap strokeCap, double toolStrokeWidth) {
    if (strokeCap == StrokeCap.round) {
      return BorderRadius.horizontal(
        left: Radius.circular(toolStrokeWidth),
        right: Radius.circular(toolStrokeWidth),
      );
    } else {
      return const BorderRadius.horizontal();
    }
  }

  @override
  void initState() {
    super.initState();
    StrokeCap toolStrokeCapOnInit = ref.read(paintProvider).strokeCap;
    _roundChipBackgroundColor =
        toolStrokeCapOnInit == StrokeCap.round ? Colors.blue : Colors.white;
    _squareChipBackgroundColor =
        toolStrokeCapOnInit == StrokeCap.square ? Colors.blue : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final currentPaint = ref.watch(paintProvider);
    final isEraser = ref.watch(
      toolBoxStateProvider
          .select((state) => state.currentTool.type == ToolType.ERASER),
    );
    final previewHeight = currentPaint.strokeWidth * 0.4;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Wrap(
          spacing: 8,
          children: [
            CustomActionChip(
              hint: localizations.strokeTypeRound,
              chipIcon: Icon(
                Icons.circle,
                color: PaintroidTheme.of(context).shadowColor,
              ),
              onPressed: () =>
                  _changeActionChipBackgroundColor(StrokeCap.round),
              chipBackgroundColor: _roundChipBackgroundColor,
            ),
            CustomActionChip(
              hint: localizations.strokeTypeSquare,
              chipIcon: Icon(
                Icons.square,
                color: PaintroidTheme.of(context).shadowColor,
              ),
              onPressed: () =>
                  _changeActionChipBackgroundColor(StrokeCap.square),
              chipBackgroundColor: _squareChipBackgroundColor,
            ),
          ],
        ),
        const Spacer(),
        Container(
          key: const Key('stroke_size_preview'),
          // The frame of the eraser needs at least 2 pixels.
          height: isEraser ? max(2, previewHeight) : previewHeight,
          width: 130,
          decoration: BoxDecoration(
            color: isEraser ? null : currentPaint.color,
            border: isEraser ? Border.all() : null,
            borderRadius: _getToolPreviewBorderRadius(
              currentPaint.strokeCap,
              currentPaint.strokeWidth,
            ),
          ),
        ),
      ],
    );
  }
}
