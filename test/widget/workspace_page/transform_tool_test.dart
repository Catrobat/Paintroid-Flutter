import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/app.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_factory/command_factory_provider.dart';
import 'package:paintroid/core/commands/command_implementation/transform/crop_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory_provider.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/object/io_handler.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/object/tools/transform_tool_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/helper/crop_algorithm.dart';
import 'package:paintroid/core/tools/helper/transform_box.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/transform_tool_options.dart';
import 'package:paintroid/ui/theme/theme.dart';

import '../../utils/test_utils.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openTransformTool(WidgetTester tester) async {
    UIInteraction.initialize(tester);
    await tester.pumpWidget(
      ProviderScope(child: App(showOnboardingPage: false)),
    );
    await UIInteraction.createNewImage();
    await UIInteraction.selectTool(ToolData.TRANSFORM.name);
    await tester.pumpAndSettle();
  }

  testWidgets('[TRANSFORM_TOOL_OPTIONS]: displays all sections and actions', (
    WidgetTester tester,
  ) async {
    await openTransformTool(tester);

    expect(find.byType(TransformToolOptions), findsOneWidget);
    expect(find.byKey(const Key('transform_width_input')), findsOneWidget);
    expect(find.byKey(const Key('transform_height_input')), findsOneWidget);
    expect(find.byKey(const Key('transform_auto_crop_btn')), findsOneWidget);
    expect(find.byKey(const Key('transform_set_center_btn')), findsOneWidget);
    expect(find.byKey(const Key('transform_resize_slider')), findsOneWidget);
    expect(
      find.byKey(const Key('transform_resize_percentage_input')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('transform_apply_resize_btn')), findsOneWidget);
    expect(find.byKey(const Key('transform_rotate_left_btn')), findsOneWidget);
    expect(find.byKey(const Key('transform_rotate_right_btn')), findsOneWidget);
    expect(
      find.byKey(const Key('transform_flip_vertical_btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('transform_flip_horizontal_btn')),
      findsOneWidget,
    );
    expect(WidgetFinder.checkMark, findsOneWidget);
    expect(WidgetFinder.plusButton, findsNothing);
  });

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: rotate right swaps canvas dimensions',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final before = container.read(canvasStateProvider).size;

      await tester.tap(find.byKey(const Key('transform_rotate_right_btn')));
      await tester.pumpAndSettle();

      final after = container.read(canvasStateProvider).size;
      expect(after.width, before.height);
      expect(after.height, before.width);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: German locale on narrow screen with keyboard does not overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final lightTheme = LightPaintroidThemeData();
      final darkTheme = DarkPaintroidThemeData();
      await tester.pumpWidget(
        ProviderScope(
          child: PaintroidTheme(
            lightTheme: lightTheme,
            darkTheme: darkTheme,
            child: MaterialApp(
              locale: const Locale('de'),
              theme: lightTheme.materialThemeData,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 640),
                  viewInsets: EdgeInsets.only(bottom: 260),
                ),
                child: Scaffold(
                  resizeToAvoidBottomInset: true,
                  body: TransformToolOptions(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(TransformToolOptions), findsOneWidget);
      expect(find.text('Zuschneiden/Vergrößern'), findsOneWidget);
      expect(find.text('automatisch'), findsOneWidget);
      expect(find.text('Mitte setzen'), findsOneWidget);
      expect(find.text('Größe anpassen'), findsOneWidget);
      expect(find.text('Anwenden'), findsOneWidget);
      expect(find.text('Transformieren'), findsOneWidget);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: clearing or setting percentage to 0 blocks apply',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final before = container.read(canvasStateProvider).size;

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '0',
      );
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, before);

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '',
      );
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, before);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: syncActiveTransformTool updates retained box',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      tool.transformBox.rect = const Rect.fromLTWH(0, 0, 100, 80);

      container.read(IOHandler.provider).syncActiveTransformTool();
      final canvasSize = container.read(canvasStateProvider).size;
      expect(
        tool.transformBox.rect,
        Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height),
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: dragging slider unfocuses percentage input and syncs text',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final inputFinder = find.byKey(
        const Key('transform_resize_percentage_input'),
      );
      await tester.tap(inputFinder);
      await tester.pumpAndSettle();

      final sliderFinder = find.byKey(const Key('transform_resize_slider'));
      final sliderCenter = tester.getCenter(sliderFinder);
      await tester.tapAt(sliderCenter);
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(inputFinder);
      expect(field.focusNode?.hasFocus, isFalse);
      expect(field.controller?.text, isNot('100'));
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: clearing or zeroing width blocks checkmark crop',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final before = container.read(canvasStateProvider).size;

      await tester.enterText(
        find.byKey(const Key('transform_width_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('transform_width_input')),
        '',
      );
      await tester.pumpAndSettle();
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, before);

      await tester.enterText(
        find.byKey(const Key('transform_width_input')),
        '0',
      );
      await tester.pumpAndSettle();
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, before);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: width above maxResolution blocks crop and normalizes on blur',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final before = container.read(canvasStateProvider).size;
      final widthFinder = find.byKey(const Key('transform_width_input'));

      await tester.enterText(widthFinder, '99999999');
      await tester.pumpAndSettle();
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size, before);

      tester.widget<TextField>(widthFinder).focusNode?.unfocus();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(widthFinder).controller?.text,
        before.width.round().toString(),
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: box drag after clearing width normalizes field and allows crop',
    (WidgetTester tester) async {
      await openTransformTool(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final widthFinder = find.byKey(const Key('transform_width_input'));

      await tester.enterText(widthFinder, '');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(widthFinder).controller?.text, '');

      final tool = container.read(transformToolProvider);
      final initialWidth = tool.transformBox.width;
      final rightEdge = tool.transformBox.rect.centerRight;
      tool.onDown(rightEdge, Paint());
      tool.onDrag(rightEdge - const Offset(30, 0), Paint());
      tool.onUp(rightEdge - const Offset(30, 0), Paint());
      await tester.pumpAndSettle();

      final draggedWidth = tool.transformBox.width.round().toDouble();
      expect(draggedWidth, lessThan(initialWidth));
      expect(
        tester.widget<TextField>(widthFinder).controller?.text,
        draggedWidth.round().toString(),
      );
      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();
      expect(container.read(canvasStateProvider).size.width, draggedWidth);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed flip restores tool and options isSetCenter',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _ThrowingTransformCommandFactoryNotifier(),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      await tester.tap(find.byKey(const Key('transform_flip_horizontal_btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(container.read(commandManagerProvider).undoStack, isEmpty);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed resize restores tool and options isSetCenter',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _ThrowingTransformCommandFactoryNotifier(),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(container.read(commandManagerProvider).undoStack, isEmpty);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
      expect(
        container.read(transformToolOptionsStateProvider).resizePercentage,
        50,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('transform_resize_percentage_input')),
            )
            .controller
            ?.text,
        '50',
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed rotate logs error and restores tool and options isSetCenter',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _ThrowingTransformCommandFactoryNotifier(),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      await tester.tap(find.byKey(const Key('transform_rotate_right_btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(container.read(commandManagerProvider).undoStack, isEmpty);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed checkmark crop logs error and restores selection',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _ThrowingTransformCommandFactoryNotifier(),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final before = container.read(canvasStateProvider).size;
      tool.setBoxWidth(50);
      tool.setBoxHeight(40);
      final expectedRect = tool.transformBox.rect;

      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(container.read(commandManagerProvider).undoStack, isEmpty);
      expect(container.read(canvasStateProvider).size, before);
      expect(tool.transformBox.rect, expectedRect);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed resize with queued flip restores box without re-enabling setCenter',
    (WidgetTester tester) async {
      final failingResize = _DelayedFailingResizeCommand();
      final succeedingFlip = _DelayedSucceedingFlipCommand();
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _DelayedTransformCommandFactoryNotifier(
                resizeCommand: failingResize,
                flipCommand: succeedingFlip,
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final beforeSize = container.read(canvasStateProvider).size;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.runAsync(() => failingResize.started.future);

      await tester.tap(find.byKey(const Key('transform_flip_horizontal_btn')));
      await tester.pump();

      failingResize.release.complete();
      await tester.runAsync(() => succeedingFlip.started.future);
      succeedingFlip.release.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(canvasStateProvider).size, beforeSize);
      expect(container.read(commandManagerProvider).undoStack, [
        succeedingFlip,
      ]);
      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isFalse);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isFalse,
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed checkmark crop with queued flip restores original crop rect',
    (WidgetTester tester) async {
      final failingCrop = _DelayedFailingCropCommand();
      final succeedingFlip = _DelayedSucceedingFlipCommand();
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _DelayedTransformCommandFactoryNotifier(
                cropCommand: failingCrop,
                flipCommand: succeedingFlip,
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final before = container.read(canvasStateProvider).size;
      const originalRect = ui.Rect.fromLTWH(10, 15, 80, 20);
      tool.transformBox.rect = originalRect;

      await UIInteraction.clickCheckmark();
      await tester.runAsync(() => failingCrop.started.future);

      await tester.tap(find.byKey(const Key('transform_flip_horizontal_btn')));
      await tester.pump();

      failingCrop.release.complete();
      await tester.runAsync(() => succeedingFlip.started.future);
      succeedingFlip.release.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(canvasStateProvider).size, before);
      expect(tool.transformBox.rect, originalRect);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed autoCrop handles error without unhandled exception',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            RenderImageForExport.provider.overrideWith(
              (ref) => _ThrowingRenderImageForExport(
                ref,
                ref.watch(graphicFactoryProvider),
                ref.watch(commandManagerProvider),
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;

      await tester.tap(find.byKey(const Key('transform_auto_crop_btn')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tool.transformBox.rect, originalRect);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed set center export handles error and keeps setCenter active for retry',
    (WidgetTester tester) async {
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            RenderImageForExport.provider.overrideWith(
              (ref) => _ThrowingRenderImageForExport(
                ref,
                ref.watch(graphicFactoryProvider),
                ref.watch(commandManagerProvider),
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      await UIInteraction.clickCheckmark();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed resize after no-op autoCrop restores original selection',
    (WidgetTester tester) async {
      final failingResize = _DelayedFailingResizeCommand();
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _DelayedTransformCommandFactoryNotifier(
                resizeCommand: failingResize,
                flipCommand: _DelayedSucceedingFlipCommand(),
              ),
            ),
            transformToolProvider.overrideWith(
              () => _CustomWidgetTransformToolNotifier(cropAlgorithm),
            ),
            RenderImageForExport.provider.overrideWith(
              (ref) => _StubWidgetRenderImageForExport(
                ref,
                ref.watch(graphicFactoryProvider),
                ref.watch(commandManagerProvider),
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final beforeSize = container.read(canvasStateProvider).size;
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.runAsync(() => failingResize.started.future);

      await tester.tap(find.byKey(const Key('transform_auto_crop_btn')));
      await tester.runAsync(() => cropAlgorithm.started.future);
      cropAlgorithm.release.complete();
      await tester.pumpAndSettle();

      failingResize.release.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(canvasStateProvider).size, beforeSize);
      expect(tool.transformBox.rect, originalRect);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed checkmark crop after no-op autoCrop restores original selection',
    (WidgetTester tester) async {
      final failingCrop = _DelayedFailingCropCommand();
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _DelayedTransformCommandFactoryNotifier(
                cropCommand: failingCrop,
                flipCommand: _DelayedSucceedingFlipCommand(),
              ),
            ),
            transformToolProvider.overrideWith(
              () => _CustomWidgetTransformToolNotifier(cropAlgorithm),
            ),
            RenderImageForExport.provider.overrideWith(
              (ref) => _StubWidgetRenderImageForExport(
                ref,
                ref.watch(graphicFactoryProvider),
                ref.watch(commandManagerProvider),
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final beforeSize = container.read(canvasStateProvider).size;
      const originalRect = ui.Rect.fromLTWH(10, 15, 80, 20);
      tool.transformBox.rect = originalRect;

      await UIInteraction.clickCheckmark();
      await tester.runAsync(() => failingCrop.started.future);

      await tester.tap(find.byKey(const Key('transform_auto_crop_btn')));
      await tester.runAsync(() => cropAlgorithm.started.future);
      cropAlgorithm.release.complete();
      await tester.pumpAndSettle();

      failingCrop.release.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(canvasStateProvider).size, beforeSize);
      expect(tool.transformBox.rect, originalRect);
    },
  );

  testWidgets(
    '[TRANSFORM_TOOL_OPTIONS]: failed resize then failed queued flip restores original setCenter',
    (WidgetTester tester) async {
      final failingResize = _DelayedFailingResizeCommand();
      final failingFlip = _DelayedFailingFlipCommand();
      UIInteraction.initialize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commandFactoryProvider.overrideWith(
              () => _DelayedTransformCommandFactoryNotifier(
                resizeCommand: failingResize,
                flipCommand: failingFlip,
              ),
            ),
          ],
          child: App(showOnboardingPage: false),
        ),
      );
      await UIInteraction.createNewImage();
      await UIInteraction.selectTool(ToolData.TRANSFORM.name);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final tool = container.read(transformToolProvider);
      final beforeSize = container.read(canvasStateProvider).size;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      await tester.enterText(
        find.byKey(const Key('transform_resize_percentage_input')),
        '50',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transform_apply_resize_btn')));
      await tester.runAsync(() => failingResize.started.future);

      await tester.tap(find.byKey(const Key('transform_flip_horizontal_btn')));
      await tester.pump();

      failingResize.release.complete();
      await tester.pump();
      await tester.runAsync(() => failingFlip.started.future);
      failingFlip.release.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(canvasStateProvider).size, beforeSize);
      expect(container.read(commandManagerProvider).undoStack, isEmpty);
      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );
}

class _ThrowingRenderImageForExport extends RenderImageForExport {
  const _ThrowingRenderImageForExport(
    super.ref,
    super.graphicFactory,
    super.commandManager,
  );

  @override
  Future<ui.Image> call({bool keepTransparency = true}) async {
    throw StateError('export failed');
  }
}

class _StubWidgetRenderImageForExport extends RenderImageForExport {
  const _StubWidgetRenderImageForExport(
    super.ref,
    super.graphicFactory,
    super.commandManager,
  );

  @override
  Future<ui.Image> call({bool keepTransparency = true}) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(1, 1);
    } finally {
      picture.dispose();
    }
  }
}

class _DelayedNullCropAlgorithm extends CropAlgorithm {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _DelayedNullCropAlgorithm();

  @override
  Future<PixelBounds?> crop(ui.Image? image) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    return null;
  }
}

class _CustomWidgetTransformToolNotifier extends TransformToolProvider {
  final CropAlgorithm cropAlgorithm;

  _CustomWidgetTransformToolNotifier(this.cropAlgorithm);

  @override
  TransformTool build() {
    final size = ref.read(canvasStateProvider).size;
    final safeSize = size.width > 0 && size.height > 0
        ? size
        : const ui.Size(100, 50);
    return TransformTool(
      commandManager: ref.watch(commandManagerProvider),
      commandFactory: ref.watch(commandFactoryProvider),
      type: ToolType.TRANSFORM,
      cropAlgorithm: cropAlgorithm,
      transformBox: TransformBox(
        rect: ui.Rect.fromLTWH(0, 0, safeSize.width, safeSize.height),
        maxResolution: TransformTool.computeMaxResolution(safeSize),
      ),
    );
  }
}

class _DelayedFailingFlipCommand extends FlipCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _DelayedFailingFlipCommand() : super(FlipDirection.flipHorizontal);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    throw StateError('flip failed');
  }
}

class _DelayedFailingResizeCommand extends ResizeCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _DelayedFailingResizeCommand() : super(1, 1);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    throw StateError('resize failed');
  }
}

class _DelayedFailingCropCommand extends CropCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _DelayedFailingCropCommand() : super(0, 0, 1, 1, 10000);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    throw StateError('crop failed');
  }
}

class _DelayedSucceedingFlipCommand extends FlipCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _DelayedSucceedingFlipCommand() : super(FlipDirection.flipHorizontal);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    return super.apply(source, currentSize);
  }
}

class _DelayedTransformCommandFactory extends CommandFactory {
  final ResizeCommand? resizeCommand;
  final CropCommand? cropCommand;
  final FlipCommand flipCommand;

  const _DelayedTransformCommandFactory({
    this.resizeCommand,
    this.cropCommand,
    required this.flipCommand,
  });

  @override
  ResizeCommand createResizeCommand(int newWidth, int newHeight) =>
      resizeCommand ?? super.createResizeCommand(newWidth, newHeight);

  @override
  CropCommand createCropCommand(
    int left,
    int top,
    int right,
    int bottom,
    int maxResolution,
  ) =>
      cropCommand ??
      super.createCropCommand(left, top, right, bottom, maxResolution);

  @override
  FlipCommand createFlipCommand(FlipDirection flipDirection) => flipCommand;
}

class _DelayedTransformCommandFactoryNotifier extends CommandFactoryProvider {
  final ResizeCommand? resizeCommand;
  final CropCommand? cropCommand;
  final FlipCommand flipCommand;

  _DelayedTransformCommandFactoryNotifier({
    this.resizeCommand,
    this.cropCommand,
    required this.flipCommand,
  });

  @override
  CommandFactory build() => _DelayedTransformCommandFactory(
    resizeCommand: resizeCommand,
    cropCommand: cropCommand,
    flipCommand: flipCommand,
  );
}

class _ThrowingFlipCommand extends FlipCommand {
  _ThrowingFlipCommand(super.flipDirection);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    throw StateError('flip failed');
  }
}

class _ThrowingResizeCommand extends ResizeCommand {
  _ThrowingResizeCommand(super.newWidth, super.newHeight);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    throw StateError('resize failed');
  }
}

class _ThrowingRotateCommand extends RotateCommand {
  _ThrowingRotateCommand(super.rotateDirection);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    throw StateError('rotate failed');
  }
}

class _ThrowingCropCommand extends CropCommand {
  _ThrowingCropCommand(
    super.left,
    super.top,
    super.right,
    super.bottom,
    super.maxResolution,
  );

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    throw StateError('crop failed');
  }
}

class _ThrowingTransformCommandFactory extends CommandFactory {
  const _ThrowingTransformCommandFactory();

  @override
  FlipCommand createFlipCommand(FlipDirection flipDirection) =>
      _ThrowingFlipCommand(flipDirection);

  @override
  ResizeCommand createResizeCommand(int newWidth, int newHeight) =>
      _ThrowingResizeCommand(newWidth, newHeight);

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) =>
      _ThrowingRotateCommand(rotateDirection);

  @override
  CropCommand createCropCommand(
    int left,
    int top,
    int right,
    int bottom,
    int maxResolution,
  ) => _ThrowingCropCommand(left, top, right, bottom, maxResolution);
}

class _ThrowingTransformCommandFactoryNotifier extends CommandFactoryProvider {
  @override
  CommandFactory build() => const _ThrowingTransformCommandFactory();
}
