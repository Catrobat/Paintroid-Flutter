import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/spray_size_preview.dart';

import '../../utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final strokePreview = find.byKey(const Key('stroke_size_preview'));
  final sprayPreview = find.byType(SpraySizePreview);

  Future<void> openTool(WidgetTester tester, String name) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(
      ProviderScope(child: App(showOnboardingPage: false)),
    );
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(name);
  }

  Future<void> enterSize(WidgetTester tester, String size) async {
    await tester.enterText(find.byType(TextField), size);
    await tester.pumpAndSettle();
  }

  BoxDecoration strokeDecoration(WidgetTester tester) =>
      tester.widget<Container>(strokePreview).decoration! as BoxDecoration;

  testWidgets('spray can preview gets wider with the size, not higher',
      (tester) async {
    await openTool(tester, ToolData.SPRAY.name);
    final before = tester.getSize(sprayPreview);

    await enterSize(tester, '100');
    final after = tester.getSize(sprayPreview);
    expect(after.width, greaterThan(before.width));
    expect(after.height, before.height);

    // The size is kept when the tool is opened again.
    await UIInteraction.selectTool(ToolData.BRUSH.name);
    expect(sprayPreview, findsNothing);
    await UIInteraction.selectTool(ToolData.SPRAY.name);
    expect(tester.getSize(sprayPreview), after);
  });

  testWidgets('spray can preview follows the slider', (tester) async {
    await openTool(tester, ToolData.SPRAY.name);
    final before = tester.getSize(sprayPreview).width;
    await tester.tap(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(tester.getSize(sprayPreview).width, greaterThan(before));
  });

  testWidgets('spray can preview has the selected color', (tester) async {
    await openTool(tester, ToolData.SPRAY.name);
    UIInteraction.setColor(Colors.red);
    await tester.pumpAndSettle();
    final dots = tester
        .widgetList<CustomPaint>(find.descendant(
            of: sprayPreview, matching: find.byType(CustomPaint)))
        .map((widget) => widget.painter)
        .whereType<SprayDotsPainter>()
        .single;
    expect(dots.color.toARGB32(), Colors.red.toARGB32());
  });

  testWidgets('eraser preview is an empty black frame that follows the size',
      (tester) async {
    await openTool(tester, ToolData.ERASER.name);
    expect(strokeDecoration(tester).color, isNull);
    expect(strokeDecoration(tester).border, Border.all());

    await enterSize(tester, '100');
    expect(tester.getSize(strokePreview).height, 40);
    await enterSize(tester, '1');
    expect(tester.getSize(strokePreview).height, 2);
  });

  testWidgets('brush preview is filled with the color and has no frame',
      (tester) async {
    await openTool(tester, ToolData.BRUSH.name);
    expect(strokeDecoration(tester).color, UIInteraction.getCurrentColor());
    expect(strokeDecoration(tester).border, isNull);
  });
}
