import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import '../../utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Widget sut;

  setUp(() async => sut = ProviderScope(child: App(showOnboardingPage: false)));

  testWidgets('[TEXT_TOOL]: selecting text tool shows checkmark',
      (WidgetTester tester) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(sut);
    await UIInteraction.createNewImage();

    expect(WidgetFinder.checkMark, findsNothing);

    await UIInteraction.selectTool(ToolData.TEXT.name);

    expect(WidgetFinder.checkMark, findsOneWidget);
  });

    testWidgets('[TEXT_TOOL]: selecting other tools hide the checkmark',
      (WidgetTester tester) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(sut);
    await UIInteraction.createNewImage();

    expect(WidgetFinder.checkMark, findsNothing);

    await UIInteraction.selectTool(ToolData.TEXT.name);

    expect(WidgetFinder.checkMark, findsOneWidget);

    await UIInteraction.selectTool(ToolData.BRUSH.name);

    expect(WidgetFinder.checkMark, findsNothing);
  });

  testWidgets('[TEXT_TOOL]: thickness slider is only shown while outline is on',
      (WidgetTester tester) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(sut);
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(ToolData.TEXT.name);

    final button = find.byKey(const Key('text_tool_outline'));
    final slider = find.byKey(const Key('text_tool_outline_thickness'));
    expect(slider, findsNothing);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(slider, findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    await tester.tap(slider);
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(slider, findsNothing);
  });

  testWidgets('[TEXT_TOOL]: outline button tells screen readers if it is on',
      (WidgetTester tester) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(sut);
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(ToolData.TEXT.name);

    final button = find.bySemanticsLabel('Outline');
    expect(tester.getSemantics(button),
        isSemantics(isButton: true, hasToggledState: true, isToggled: false));

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(button),
        isSemantics(isButton: true, hasToggledState: true, isToggled: true));
  });
}
