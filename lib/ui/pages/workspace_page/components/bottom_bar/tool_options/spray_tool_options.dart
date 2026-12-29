import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/tools/implementation/spray_tool.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/radius_slider.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/spray_size_preview.dart';

class SprayToolOptions extends ConsumerStatefulWidget {
  const SprayToolOptions({super.key});

  @override
  ConsumerState<SprayToolOptions> createState() => _SprayToolOptionsState();
}

class _SprayToolOptionsState extends ConsumerState<SprayToolOptions> {
  double _radius = 20;

  @override
  void initState() {
    super.initState();
    final currentTool = ref.read(toolBoxStateProvider).currentTool;
    if (currentTool is SprayTool) {
      _radius = currentTool.sprayRadius;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      RadiusSlider(onChanged: (radius) => setState(() => _radius = radius)),
      const Spacer(),
      Align(
        alignment: Alignment.centerRight,
        child: SpraySizePreview(radius: _radius),
      ),
    ]);
  }
}
