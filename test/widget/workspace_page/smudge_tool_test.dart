import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/smudge_tool_options.dart';
import 'package:paintroid/ui/shared/custom_action_chip.dart';
import 'package:paintroid/ui/shared/icon_svg.dart';
import '../../utils/test_utils.dart';

void main() {
  testWidgets('Smudge selection displays its stroke and smear options', (
    WidgetTester tester,
  ) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(
      ProviderScope(child: App(showOnboardingPage: false)),
    );
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(ToolData.SMUDGE.name);
    await tester.pump(const Duration(seconds: 2));

    expect(find.text(ToolData.SMUDGE.name), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is IconSvg && widget.path == ToolData.SMUDGE.svgAssetPath,
      ),
      findsOneWidget,
    );
    expect(find.byType(SmudgeToolOptions), findsOneWidget);
    expect(find.byType(Slider), findsNWidgets(3));
    expect(find.text('Pressure: 50%'), findsOneWidget);
    expect(find.text('Drag: 50%'), findsOneWidget);
    final strokeWidthSlider = tester.widget<Slider>(find.byType(Slider).first);
    expect(strokeWidthSlider.min, 1);
    expect(strokeWidthSlider.max, 100);
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('smudge-pressure-slider')))
          .min,
      0,
    );
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('smudge-pressure-slider')))
          .max,
      100,
    );
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('smudge-drag-slider')))
          .min,
      0,
    );
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('smudge-drag-slider')))
          .max,
      100,
    );
    expect(find.widgetWithIcon(CustomActionChip, Icons.circle), findsOneWidget);
    expect(find.widgetWithIcon(CustomActionChip, Icons.square), findsOneWidget);
  });
}
