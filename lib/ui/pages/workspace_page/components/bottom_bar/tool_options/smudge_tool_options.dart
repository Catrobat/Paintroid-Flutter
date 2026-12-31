import 'package:flutter/material.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/smudge_sliders.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/stroke_cap_chips.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/stroke_width_slider.dart';

class SmudgeToolOptions extends StatelessWidget {
  const SmudgeToolOptions({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        StrokeWidthSlider(),
        Spacer(),
        SmudgeSliders(),
        SizedBox(height: 4),
        StrokeCapChips(),
      ],
    );
  }
}
