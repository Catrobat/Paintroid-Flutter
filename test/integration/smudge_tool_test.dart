import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/smudge_command.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/core/utils/color_utils.dart';
import 'package:paintroid/ui/pages/workspace_page/components/drawing_surface/canvas_painter.dart';

import '../utils/test_utils.dart';

class _FailingGraphicCommand extends GraphicCommand {
  _FailingGraphicCommand(this.failures) : super(Paint());

  final int failures;
  var callCount = 0;

  @override
  void call(ui.Canvas canvas) {
    if (callCount++ < failures) {
      throw StateError('Expected render failure.');
    }
  }

  @override
  List<Object?> get props => [callCount];

  @override
  Map<String, dynamic> toJson() => {'type': 'test-fail-once'};
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Smudge preserves translucent pixels outside its stroke', (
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
    UIInteraction.setStrokeWidth(32);
    UIInteraction.setColor(const Color(0x806080a0));
    await UIInteraction.dragFromTo(
      CanvasPosition.center - const Offset(50, 0),
      CanvasPosition.center + const Offset(50, 0),
    );

    final canvasBox =
        tester.renderObject(find.byType(CanvasPainter)) as RenderBox;
    final outsidePoint = canvasBox.globalToLocal(
      CanvasPosition.center + const Offset(40, 0),
    );
    final cachedBefore = container.read(canvasStateProvider).cachedImage!;
    final beforeData = await cachedBefore.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (beforeData == null) throw StateError('Unable to read canvas pixels.');
    final pixelIndex =
        beforeData.offsetInBytes +
        (outsidePoint.dy.round() * cachedBefore.width +
                outsidePoint.dx.round()) *
            4;
    final beforePixel = beforeData.buffer.asUint8List(pixelIndex, 4);

    await UIInteraction.selectTool(ToolData.SMUDGE.name);
    await UIInteraction.dragFromTo(
      CanvasPosition.center - const Offset(10, 0),
      CanvasPosition.center + const Offset(10, 0),
      steps: 4,
    );

    final cachedAfter = container.read(canvasStateProvider).cachedImage!;
    final afterData = await cachedAfter.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (afterData == null) throw StateError('Unable to read canvas pixels.');
    final afterPixelIndex =
        afterData.offsetInBytes +
        (outsidePoint.dy.round() * cachedAfter.width +
                outsidePoint.dx.round()) *
            4;

    expect(afterData.buffer.asUint8List(afterPixelIndex, 4), beforePixel);
  });

  testWidgets('back-to-back strokes and failed stroke endings recover', (
    WidgetTester tester,
  ) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(
      ProviderScope(child: App(showOnboardingPage: false)),
    );
    await UIInteraction.createNewImage();
    UIInteraction.setStrokeWidth(32);
    UIInteraction.setColor(const Color(0x806080a0));
    await UIInteraction.dragFromTo(
      CanvasPosition.center - const Offset(50, 0),
      CanvasPosition.center + const Offset(50, 0),
    );
    await UIInteraction.selectTool(ToolData.SMUDGE.name);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(App)),
    );
    final toolBox = container.read(toolBoxStateProvider.notifier);
    final canvasBox =
        tester.renderObject(find.byType(CanvasPainter)) as RenderBox;
    Offset toCanvas(Offset offset) =>
        canvasBox.globalToLocal(CanvasPosition.center + offset);
    Future<void> cacheAfterStroke() =>
        container.read(canvasStateProvider.notifier).updateCachedImage();

    await toolBox.didTapDown(toCanvas(const Offset(-10, 0)));
    await toolBox.didDrag(toCanvas(const Offset(10, 0)));
    final firstUp = toolBox.didTapUp(
      toCanvas(const Offset(10, 0)),
      afterUp: (_) => cacheAfterStroke(),
    );
    final secondDown = toolBox.didTapDown(toCanvas(const Offset(15, 0)));
    final secondDrag = toolBox.didDrag(toCanvas(const Offset(30, 0)));
    final secondUp = toolBox.didTapUp(
      toCanvas(const Offset(30, 0)),
      afterUp: (_) => cacheAfterStroke(),
    );
    await Future.wait([firstUp, secondDown, secondDrag, secondUp]);

    final commandManager = container.read(commandManagerProvider);
    expect(commandManager.undoStack.whereType<SmudgeCommand>(), hasLength(2));

    await toolBox.didTapDown(toCanvas(const Offset(10, 0)));
    await toolBox.didDrag(toCanvas(const Offset(15, 0)));
    final commandCountBeforeFailedEnd = commandManager.undoStack.length;
    var wasDownWhenQueuedActionRan = true;
    final failedUp = toolBox.didTapUp(const Offset(double.infinity, 0));
    final queuedAction = toolBox.runAfterPendingToolEvents(() async {
      wasDownWhenQueuedActionRan = container.read(toolBoxStateProvider).isDown;
    });
    await expectLater(failedUp, throwsStateError);
    await queuedAction;
    expect(
      commandManager.undoStack,
      hasLength(commandCountBeforeFailedEnd - 1),
    );
    expect(wasDownWhenQueuedActionRan, isFalse);
    expect(container.read(toolBoxStateProvider).isDown, isFalse);

    await toolBox.didTapDown(toCanvas(const Offset(10, 0)));
    await toolBox.didTapUp(toCanvas(const Offset(10, 0)));
    expect(container.read(toolBoxStateProvider).isDown, isFalse);

    await toolBox.didTapDown(toCanvas(const Offset(10, 0)));
    var wasDownAfterFailedDrag = true;
    final failedDrag = toolBox.didDrag(const Offset(double.infinity, 0));
    final actionAfterFailedDrag = toolBox.runAfterPendingToolEvents(() async {
      wasDownAfterFailedDrag = container.read(toolBoxStateProvider).isDown;
    });
    await expectLater(failedDrag, throwsStateError);
    await actionAfterFailedDrag;
    expect(wasDownAfterFailedDrag, isFalse);

    await toolBox.didTapDown(toCanvas(const Offset(10, 0)));
    final commandCountBeforeOwnerTest = commandManager.undoStack.length;
    toolBox.switchTool(ToolData.BRUSH);
    final ownerDrag = toolBox.didDrag(toCanvas(const Offset(30, 0)));
    final ownerUp = toolBox.didTapUp(
      toCanvas(const Offset(30, 0)),
      afterUp: (_) => cacheAfterStroke(),
    );
    await Future.wait([ownerDrag, ownerUp]);
    expect(
      commandManager.undoStack,
      hasLength(commandCountBeforeOwnerTest + 1),
    );
    expect(commandManager.undoStack.last, isA<SmudgeCommand>());

    toolBox.switchTool(ToolData.SMUDGE);
    final earlierAction = toolBox.runAfterPendingToolEvents(() async {});
    final queuedDown = toolBox.didTapDown(toCanvas(const Offset(10, 0)));
    final queuedDrag = toolBox.didDrag(toCanvas(const Offset(30, 0)));
    final queuedUp = toolBox.didTapUp(
      toCanvas(const Offset(30, 0)),
      afterUp: (_) => cacheAfterStroke(),
    );
    await Future.wait([earlierAction, queuedDown, queuedDrag, queuedUp]);
    expect(commandManager.undoStack.last, isA<SmudgeCommand>());

    final canvasStateNotifier = container.read(canvasStateProvider.notifier);
    final commandsBeforeInvalidLoad = List.of(commandManager.undoStack);
    final backgroundBeforeInvalidLoad = container
        .read(canvasStateProvider)
        .backgroundImage;
    final invalidSmudge = SmudgeCommand(
      Uint8List(0),
      const [],
      Paint()..strokeWidth = 8,
      pressure: 101,
      drag: 50,
    );
    await expectLater(
      canvasStateNotifier.resetCanvasWithNewCommands([
        invalidSmudge,
      ], replaceBackgroundImage: true),
      throwsFormatException,
    );
    expect(commandManager.undoStack, commandsBeforeInvalidLoad);
    expect(
      identical(
        container.read(canvasStateProvider).backgroundImage,
        backgroundBeforeInvalidLoad,
      ),
      isTrue,
    );

    final failOnceCommand = _FailingGraphicCommand(1);
    commandManager.addGraphicCommand(failOnceCommand);
    await canvasStateNotifier.updateCachedImage();
    expect(failOnceCommand.callCount, 2);

    commandManager.removeGraphicCommand(failOnceCommand);
    final failTwiceCommand = _FailingGraphicCommand(2);
    commandManager.addGraphicCommand(failTwiceCommand);
    await expectLater(
      canvasStateNotifier.updateCachedImage(),
      throwsStateError,
    );
    await canvasStateNotifier.waitForCachedImageUpdate();
    expect(failTwiceCommand.callCount, 3);
    expect(container.read(canvasStateProvider).isCachingCommand, isFalse);
    commandManager.removeGraphicCommand(failTwiceCommand);
    await canvasStateNotifier.resetCanvasWithExistingCommands();

    final failUntilDiscarded = _FailingGraphicCommand(100);
    commandManager.addGraphicCommand(failUntilDiscarded);
    await expectLater(
      canvasStateNotifier.updateCachedImage(),
      throwsStateError,
    );
    expect(failUntilDiscarded.callCount, 2);
    await canvasStateNotifier.resetCanvasWithNewCommands([]);
    expect(failUntilDiscarded.callCount, 2);
    expect(commandManager.undoStack, isEmpty);
  });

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
      Offset(CanvasPosition.center.dx + 8, CanvasPosition.center.dy),
    );
    final canvasBox =
        tester.renderObject(find.byType(CanvasPainter)) as RenderBox;
    final blueCanvasPosition = canvasBox.globalToLocal(
      CanvasPosition.center + const Offset(8, 0),
    );
    final targetPosition = canvasBox.globalToLocal(
      CanvasPosition.center + const Offset(18, 0),
    );
    final targetX = targetPosition.dx.round();
    final targetY = targetPosition.dy.round();
    final bluePixel = await UIInteraction.getPixelColor(
      blueCanvasPosition.dx.round(),
      blueCanvasPosition.dy.round(),
    );
    expect(bluePixel.b, greaterThan(bluePixel.r));
    expect(
      (await UIInteraction.getPixelColor(targetX, targetY)).toValue(),
      Colors.transparent.toValue(),
    );

    await UIInteraction.selectTool(ToolData.SMUDGE.name);
    await UIInteraction.dragFromTo(
      CanvasPosition.center,
      Offset(CanvasPosition.center.dx + 18, CanvasPosition.center.dy),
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
