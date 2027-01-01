import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/object/tools/transform_tool_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/core/utils/widget_identifier.dart';

import '../utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> launchAndSelectTransform(
    WidgetTester tester,
  ) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(
      ProviderScope(child: App(showOnboardingPage: false)),
    );
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(ToolData.TRANSFORM.name);
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(App)));
  }

  testWidgets(
    '[TRANSFORM_TOOL]: rotate, flip, resize, undo, redo, and export',
    (WidgetTester tester) async {
      final container = await launchAndSelectTransform(tester);
      final initial = container.read(canvasStateProvider).size;

      await tester.tap(find.byKey(const Key('transform_rotate_right_btn')));
      await tester.pumpAndSettle();
      expect(
        container.read(canvasStateProvider).size,
        Size(initial.height, initial.width),
      );

      await UIInteraction.clickUndo();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, initial);

      container
          .read(toolBoxStateProvider.notifier)
          .didTapDown(const Offset(10, 10));
      container
          .read(toolBoxStateProvider.notifier)
          .didTapUp(const Offset(10, 10));
      expect(container.read(commandManagerProvider).redoStack, isNotEmpty);

      await UIInteraction.clickRedo();
      await tester.pumpAndSettle();
      expect(
        container.read(canvasStateProvider).size,
        Size(initial.height, initial.width),
      );

      await tester.tap(find.byKey(const Key('transform_flip_horizontal_btn')));
      await tester.tap(find.byKey(const Key('transform_flip_vertical_btn')));
      await tester.pumpAndSettle();

      final exported = await container
          .read(RenderImageForExport.provider)
          .call();
      addTearDown(exported.dispose);
      expect(exported.width, initial.height.toInt());
      expect(exported.height, initial.width.toInt());

      await UIInteraction.clickUndo();
      await UIInteraction.clickUndo();
      await UIInteraction.clickUndo();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, initial);

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.pumpAndSettle();
      expect(
        container.read(canvasStateProvider).size,
        Size(
          (initial.width * 50 / 100).toInt().toDouble(),
          (initial.height * 50 / 100).toInt().toDouble(),
        ),
      );

      await UIInteraction.clickUndo();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, initial);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL]: numeric width and height crop and enlarge via checkmark',
    (WidgetTester tester) async {
      final container = await launchAndSelectTransform(tester);
      final initial = container.read(canvasStateProvider).size;
      final cropW = (initial.width - 20).toInt();
      final cropH = (initial.height - 10).toInt();

      await tester.enterText(
        find.byKey(const Key('transform_width_input')),
        '$cropW',
      );
      await tester.enterText(
        find.byKey(const Key('transform_height_input')),
        '$cropH',
      );
      await tester.pumpAndSettle();
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();

      expect(
        container.read(canvasStateProvider).size,
        Size(cropW.toDouble(), cropH.toDouble()),
      );

      final enlargeW = cropW + 40;
      final enlargeH = cropH + 30;
      await tester.enterText(
        find.byKey(const Key('transform_width_input')),
        '$enlargeW',
      );
      await tester.enterText(
        find.byKey(const Key('transform_height_input')),
        '$enlargeH',
      );
      await tester.pumpAndSettle();
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();

      expect(
        container.read(canvasStateProvider).size,
        Size(enlargeW.toDouble(), enlargeH.toDouble()),
      );

      await UIInteraction.clickUndo();
      await UIInteraction.clickUndo();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, initial);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL]: rapid double rotate right executes both commands',
    (WidgetTester tester) async {
      final container = await launchAndSelectTransform(tester);
      final initial = container.read(canvasStateProvider).size;

      await tester.tap(find.byKey(const Key('transform_rotate_right_btn')));
      await tester.tap(find.byKey(const Key('transform_rotate_right_btn')));
      await tester.pumpAndSettle();

      expect(container.read(commandManagerProvider).undoStack.length, 2);
      expect(container.read(canvasStateProvider).size, initial);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL]: set center tap moves crosshair and rapid double apply resizes once',
    (WidgetTester tester) async {
      final container = await launchAndSelectTransform(tester);
      final initial = container.read(canvasStateProvider).size;
      final tool = container.read(transformToolProvider);
      final initialCenter = tool.setCenterPoint;

      await tester.tap(find.byKey(const Key('transform_set_center_btn')));
      await tester.pumpAndSettle();
      expect(tool.isSetCenter, isTrue);

      final canvasFinder = find.byKey(
        const ValueKey(WidgetIdentifier.canvasPainter),
      );
      final topLeft = tester.getTopLeft(canvasFinder);
      final canvasRect = tester.getRect(canvasFinder);
      await tester.tapAt(
        Offset(
          topLeft.dx + canvasRect.width * 0.2,
          topLeft.dy + canvasRect.height * 0.2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tool.setCenterPoint, isNot(equals(initialCenter)));

      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.pumpAndSettle();

      expect(container.read(commandManagerProvider).undoStack.length, 1);
      expect(
        container.read(canvasStateProvider).size,
        Size(
          (initial.width * 50 / 100).toInt().toDouble(),
          (initial.height * 50 / 100).toInt().toDouble(),
        ),
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL]: draw shape then auto crop shrinks canvas around content',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(child: App(showOnboardingPage: false)),
      );
      await UIInteraction.createNewImage();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final initial = container.read(canvasStateProvider).size;

      await UIInteraction.selectTool(ToolData.SHAPES.name);
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();

      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_auto_crop_btn')));
      await tester.pumpAndSettle();
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();

      final after = container.read(canvasStateProvider).size;
      expect(after.width, lessThan(initial.width));
      expect(after.height, lessThan(initial.height));
      expect(after.width, greaterThan(0));
      expect(after.height, greaterThan(0));
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL]: rapid double checkmark crop pushes single command',
    (WidgetTester tester) async {
      final container = await launchAndSelectTransform(tester);
      final initial = container.read(canvasStateProvider).size;
      final cropW = (initial.width - 20).toInt();

      await tester.enterText(
        find.byKey(const Key('transform_width_input')),
        '$cropW',
      );
      await tester.pumpAndSettle();
      await tester.tap(WidgetFinder.checkMark);
      await tester.tap(WidgetFinder.checkMark);
      await tester.pumpAndSettle();

      expect(container.read(commandManagerProvider).undoStack.length, 1);
      expect(
        container.read(canvasStateProvider).size,
        Size(cropW.toDouble(), initial.height),
      );
    },
  );
}
