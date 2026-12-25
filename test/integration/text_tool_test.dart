import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/providers/object/tools/text_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import '../../test/utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Widget sut;

  setUp(() async {
    sut = ProviderScope(child: App(showOnboardingPage: false));
  });

  group('[TEXT_TOOL] Integration Tests', () {
    const textColor = Color(0xFFFF0000);
   
  testWidgets('should add text to canvas when text is entered and confirmed',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      await UIInteraction.selectTool(ToolData.TEXT.name);

      final center = tester.getCenter(find.byType(App));
      await tester.tapAt(center);

      const testText = 'Test Text';
      await tester.enterText(find.byKey(const ValueKey('text_tool_input')), testText);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('text_tool_input')));
      await tester.pumpAndSettle();

      expect(find.text(testText), findsOneWidget);
    });

    testWidgets('should update text properties when modified',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      await UIInteraction.selectTool(ToolData.TEXT.name);

      final container = ProviderScope.containerOf(tester.element(find.byType(App)));
      final textOptionsNotifier = container.read(textToolOptionsStateProvider.notifier);
      
      textOptionsNotifier.setFontSize(40);
      await tester.pumpAndSettle();

      final textState = container.read(textToolOptionsStateProvider);
      expect(textState.fontSize, 40);
    });

     testWidgets('should toggle text styles correctly',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      await UIInteraction.selectTool(ToolData.TEXT.name);

      final container = ProviderScope.containerOf(tester.element(find.byType(App)));
      final textOptionsNotifier = container.read(textToolOptionsStateProvider.notifier);

      textOptionsNotifier.toggleUnderline();
      await tester.pumpAndSettle();
      expect(container.read(textToolOptionsStateProvider).isUnderline, true);

      textOptionsNotifier.toggleItalic();
      await tester.pumpAndSettle();
      expect(container.read(textToolOptionsStateProvider).isItalic, true);

      textOptionsNotifier.toggleBold();
      await tester.pumpAndSettle();
      expect(container.read(textToolOptionsStateProvider).isBold, true);
    });


  testWidgets('should change font family when selected',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      await UIInteraction.selectTool(ToolData.TEXT.name);

      final container = ProviderScope.containerOf(tester.element(find.byType(App)));
      final textOptionsNotifier = container.read(textToolOptionsStateProvider.notifier);

      textOptionsNotifier.setFontFamily('Monospace');
      await tester.pumpAndSettle();

      final textState = container.read(textToolOptionsStateProvider);
      expect(textState.fontFamily, 'Monospace');
    });

    Future<void> enterText(WidgetTester tester, String text) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();
      UIInteraction.setColor(textColor);
      await UIInteraction.selectTool(ToolData.TEXT.name);
      await tester.enterText(
          find.byKey(const ValueKey('text_tool_input')), text);
      await tester.pumpAndSettle();
    }

    Future<Color> getColorNear(int x, int y) =>
        UIInteraction.getDrawnPixelColor(x, y, radius: 10);

    testWidgets('should draw text on the canvas only after the checkmark',
        (WidgetTester tester) async {
      await enterText(tester, 'Test');

      expect(
        await getColorNear(CanvasPosition.centerX, CanvasPosition.centerY),
        Colors.transparent,
      );
      expect(UIInteraction.getUndoStackLength(), 0);

      await UIInteraction.clickCheckmark();

      expect(
        await getColorNear(CanvasPosition.centerX, CanvasPosition.centerY),
        textColor,
      );
      expect(UIInteraction.getUndoStackLength(), 1);
    });

    testWidgets('should draw dragged text at the new position',
        (WidgetTester tester) async {
      await enterText(tester, 'T');

      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.halfTopCenter,
        steps: 5,
      );
      await UIInteraction.clickCheckmark();

      expect(
        await getColorNear(CanvasPosition.centerX, CanvasPosition.halfwayTop),
        textColor,
      );
      expect(
        await getColorNear(CanvasPosition.centerX, CanvasPosition.centerY),
        Colors.transparent,
      );
    });

    testWidgets('should remove and restore text with undo and redo',
        (WidgetTester tester) async {
      await enterText(tester, 'Test');
      await UIInteraction.clickCheckmark();

      await UIInteraction.clickUndo();
      expect(
        await getColorNear(CanvasPosition.centerX, CanvasPosition.centerY),
        Colors.transparent,
      );

      await UIInteraction.clickRedo();
      expect(
        await getColorNear(CanvasPosition.centerX, CanvasPosition.centerY),
        textColor,
      );
    });

    testWidgets('should not draw anything when the text is empty',
        (WidgetTester tester) async {
      await enterText(tester, '');
      await UIInteraction.clickCheckmark();

      expect(UIInteraction.getUndoStackLength(), 0);
    });
  });
}
