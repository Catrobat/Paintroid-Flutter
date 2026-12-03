import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/core/utils/color_utils.dart';

import '../utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Smudge drags color and supports one-step undo and redo', (
    WidgetTester tester,
  ) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(
      ProviderScope(child: App(showOnboardingPage: false)),
    );
    await UIInteraction.createNewImage();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(App)),
    );
    UIInteraction.setStrokeWidth(24);
    UIInteraction.setColor(Colors.red);
    await UIInteraction.tapAt(CanvasPosition.center);
    UIInteraction.setColor(Colors.blue);
    await UIInteraction.tapAt(
      Offset(CanvasPosition.center.dx + 40, CanvasPosition.center.dy),
    );
    final targetX = CanvasPosition.centerX + 80;
    final targetY = CanvasPosition.centerY;
    expect(
      (await UIInteraction.getPixelColor(targetX, targetY)).toValue(),
      Colors.transparent.toValue(),
    );

    await UIInteraction.selectTool(ToolData.SMUDGE.name);
    await UIInteraction.dragFromTo(
      CanvasPosition.center,
      Offset(CanvasPosition.center.dx + 80, CanvasPosition.center.dy),
      steps: 8,
    );

    expect(
      container.read(commandManagerProvider).undoStack.last,
      isA<SmudgeCommand>(),
    );
    final smudgedColor = await UIInteraction.getPixelColor(targetX, targetY);
    expect(smudgedColor.a, greaterThan(0));

    await UIInteraction.clickUndo();
    expect(
      (await UIInteraction.getPixelColor(targetX, targetY)).toValue(),
      Colors.transparent.toValue(),
    );

    await UIInteraction.clickRedo();
    expect(
      (await UIInteraction.getPixelColor(targetX, targetY)).toValue(),
      smudgedColor.toValue(),
    );
    expect(container.read(paintProvider).strokeWidth, 24);

    await UIInteraction.selectTool(ToolData.BRUSH.name);
    UIInteraction.setColor(const Color(0x80ff0000));
    await UIInteraction.tapAt(CanvasPosition.center);
    final imageBeforeNoOp = container.read(canvasStateProvider).cachedImage;
    final commandCountBeforeNoOp = container
        .read(commandManagerProvider)
        .undoStack
        .length;

    await UIInteraction.selectTool(ToolData.SMUDGE.name);
    await UIInteraction.dragFromTo(
      CanvasPosition.topLeft,
      CanvasPosition.topLeft + const Offset(40, 0),
      steps: 4,
    );

    expect(
      identical(
        container.read(canvasStateProvider).cachedImage,
        imageBeforeNoOp,
      ),
      isTrue,
    );
    expect(
      container.read(commandManagerProvider).undoStack,
      hasLength(commandCountBeforeNoOp),
    );
  });
}
