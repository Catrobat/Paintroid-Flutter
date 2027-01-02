import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/models/catrobat_image.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/tools/tool_data.dart';

import '../utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Widget sut;
  const Color redColor = Color(0xFFFF0000);

  setUp(() async {
    sut = ProviderScope(
      overrides: [
        IDeviceService.sizeProvider
            .overrideWith((ref) => Future.value(const Size(600, 600))),
      ],
      child: App(showOnboardingPage: false),
    );
  });

  group('[SMUDGE_TOOL] Integration Tests', () {
    testWidgets('starting on a transparent area does nothing',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.halfCenterRight,
        steps: 10,
      );

      expect(UIInteraction.getUndoStackLength(), 0);
      final pixel = await UIInteraction.getPixelColor(
        CanvasPosition.centerX,
        CanvasPosition.centerY,
      );
      expect(pixel.toARGB32(), Colors.transparent.toARGB32());
    });

    testWidgets('smears drawn pixels along path and supports 1-step undo/redo',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      UIInteraction.setColor(redColor);
      UIInteraction.setStrokeWidth(40);
      await UIInteraction.selectTool(ToolData.BRUSH.name);
      await UIInteraction.tapAt(CanvasPosition.center);
      expect(UIInteraction.getUndoStackLength(), 1);

      final beforeSmudge = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(beforeSmudge.toARGB32(), Colors.transparent.toARGB32());

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(App)));
      container.read(smudgeToolOptionsStateProvider.notifier).setPressure(95);

      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.halfCenterRight,
        steps: 15,
      );

      expect(UIInteraction.getUndoStackLength(), 2);

      final afterSmudge = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(afterSmudge.a, greaterThan(0));

      await UIInteraction.clickUndo();
      expect(UIInteraction.getUndoStackLength(), 1);
      final afterUndo = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(afterUndo.toARGB32(), Colors.transparent.toARGB32());

      await UIInteraction.clickRedo();
      expect(UIInteraction.getUndoStackLength(), 2);
      final afterRedo = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(afterRedo.a, greaterThan(0));
    });

    testWidgets('supports round and square stroke cap options',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(App)));

      expect(container.read(paintProvider).strokeCap, StrokeCap.round);

      await tester.tap(find.byTooltip('Square stroke'));
      await tester.pumpAndSettle();
      expect(container.read(paintProvider).strokeCap, StrokeCap.square);

      await tester.tap(find.byTooltip('Round stroke'));
      await tester.pumpAndSettle();
      expect(container.read(paintProvider).strokeCap, StrokeCap.round);
    });

    testWidgets('smudge fades along stroke and never draws outside bounds',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      UIInteraction.setColor(redColor);
      UIInteraction.setStrokeWidth(40);
      await UIInteraction.selectTool(ToolData.BRUSH.name);
      await UIInteraction.tapAt(CanvasPosition.center);

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(App)));
      container.read(smudgeToolOptionsStateProvider.notifier).setPressure(50);

      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.centerRight,
        steps: 30,
      );

      final nearStart = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 15,
        CanvasPosition.centerY,
      );
      final farEnd = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.right - 5,
        CanvasPosition.centerY,
      );

      expect(nearStart.a, greaterThan(farEnd.a));

      final cachedImage = container.read(canvasStateProvider).cachedImage!;
      expect(cachedImage.width, 600);
      expect(cachedImage.height, 600);
    });

    testWidgets(
        'project with smudge strokes can be saved and reopened with same result',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      UIInteraction.setColor(redColor);
      UIInteraction.setStrokeWidth(40);
      await UIInteraction.selectTool(ToolData.BRUSH.name);
      await UIInteraction.tapAt(CanvasPosition.center);

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(App)));
      container.read(smudgeToolOptionsStateProvider.notifier).setPressure(95);

      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.halfCenterRight,
        steps: 15,
      );

      final smearedBeforeSave = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(smearedBeforeSave.a, greaterThan(0));

      final commands = container.read(commandManagerProvider).undoStack;
      final savedImage = CatrobatImage(commands, 600, 600, '');
      final bytes = savedImage.toBytes();

      final reopened = CatrobatImage.fromBytes(bytes);
      await container
          .read(canvasStateProvider.notifier)
          .resetCanvasWithNewCommands(reopened.commands);
      await tester.pumpAndSettle();

      final smearedAfterReopen = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(smearedAfterReopen.toARGB32(),
          equals(smearedBeforeSave.toARGB32()));
    });

    testWidgets(
        'partially transparent smudge strokes save and reopen with matching pixels',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      UIInteraction.setColor(const Color(0x80FF0000));
      UIInteraction.setStrokeWidth(40);
      await UIInteraction.selectTool(ToolData.BRUSH.name);
      await UIInteraction.tapAt(CanvasPosition.center);

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(App)));
      container.read(smudgeToolOptionsStateProvider.notifier).setPressure(95);

      await UIInteraction.dragFromTo(
        CanvasPosition.center,
        CanvasPosition.halfCenterRight,
        steps: 15,
      );

      final smearedBeforeSave = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(smearedBeforeSave.a, greaterThan(0));
      expect(smearedBeforeSave.a, lessThan(1.0));

      final commands = container.read(commandManagerProvider).undoStack;
      final savedImage = CatrobatImage(commands, 600, 600, '');
      final reopened = CatrobatImage.fromBytes(savedImage.toBytes());

      await container
          .read(canvasStateProvider.notifier)
          .resetCanvasWithNewCommands(reopened.commands);
      await tester.pumpAndSettle();

      final smearedAfterReopen = await UIInteraction.getDrawnPixelColor(
        CanvasPosition.centerX + 35,
        CanvasPosition.centerY,
      );
      expect(smearedAfterReopen.toARGB32(),
          equals(smearedBeforeSave.toARGB32()));
    });

    testWidgets(
        'consecutive stroke starting immediately while caching buffers and samples prior stroke',
        (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(sut);
      await UIInteraction.createNewImage();

      UIInteraction.setColor(redColor);
      UIInteraction.setStrokeWidth(40);
      await UIInteraction.selectTool(ToolData.BRUSH.name);
      await UIInteraction.tapAt(CanvasPosition.center);

      await UIInteraction.selectTool(ToolData.SMUDGE.name);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(App)));
      container.read(smudgeToolOptionsStateProvider.notifier).setPressure(95);

      // Start first smudge stroke without waiting for pumpAndSettle after up
      final g1 = await tester.startGesture(CanvasPosition.center);
      await tester.pump(const Duration(milliseconds: 16));
      await g1.moveTo(CanvasPosition.halfCenterRight);
      await tester.pump(const Duration(milliseconds: 16));
      await g1.up();
      await tester.pump();

      // Immediately start second smudge stroke from where the first smeared,
      // dragging upward into an area the first stroke did not paint.
      final midRight = Offset.lerp(
        CanvasPosition.center,
        CanvasPosition.halfCenterRight,
        0.25,
      )!;
      final unpaintedTarget = Offset(midRight.dx, CanvasPosition.halfTopCenter.dy);
      final g2 = await tester.startGesture(midRight);
      await tester.pump(const Duration(milliseconds: 16));
      await g2.moveTo(unpaintedTarget);
      await tester.pump(const Duration(milliseconds: 16));
      await g2.up();
      await tester.pumpAndSettle();

      expect(UIInteraction.getUndoStackLength(), 3);
      final commands = container.read(commandManagerProvider).undoStack;
      expect(commands.last, isA<SmudgeCommand>());
      final secondSmudge = commands.last as SmudgeCommand;
      expect(secondSmudge.points.length, greaterThan(1));
      expect(secondSmudge.points.last.dy, lessThan(secondSmudge.points.first.dy - 30));

      final paintedBySecondStroke = await UIInteraction.getDrawnPixelColor(
        secondSmudge.points.first.dx.round(),
        CanvasPosition.centerY - 40,
      );
      expect(paintedBySecondStroke.a, greaterThan(0));
    });
  });
}
