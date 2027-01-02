import 'package:colorpicker/src/localization/colorpicker_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/path_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/tools/tool_data.dart';
import 'package:paintroid/ui/pages/onboarding_page/screens/screen3.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/stroke_cap_chips.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/tool_options/widgets/stroke_width_slider.dart';
import 'package:paintroid/ui/pages/workspace_page/workspace_page.dart';
import 'package:paintroid/ui/theme/theme.dart';

import '../../utils/bottom_nav_bar_interactions.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final lightTheme = LightPaintroidThemeData();
  final darkTheme = DarkPaintroidThemeData();

  Widget createWorkspaceTestApp() {
    return ProviderScope(
      overrides: [
        IDeviceService.sizeProvider
            .overrideWith((ref) => Future.value(const Size(600, 600))),
      ],
      child: PaintroidTheme(
        lightTheme: lightTheme,
        darkTheme: darkTheme,
        child: MaterialApp(
          theme: lightTheme.materialThemeData,
          darkTheme: darkTheme.materialThemeData,
          home: const WorkspacePage(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ColorPickerLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
          ],
        ),
      ),
    );
  }

  group('Smudge Tool Widget Tests', () {
    testWidgets('Smudge can be selected in tools sheet and displays options',
        (WidgetTester tester) async {
      await tester.pumpWidget(createWorkspaceTestApp());
      await tester.pumpAndSettle();

      final bottomNavBarInteractions = BottomNavBarInteractions(tester);
      await bottomNavBarInteractions.selectTool(ToolData.SMUDGE);
      await bottomNavBarInteractions.checkActiveToolIconAndLabel(ToolData.SMUDGE);
      await tester.pump(const Duration(seconds: 2));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(WorkspacePage)),
      );
      expect(container.read(toolBoxStateProvider).currentTool.type, ToolType.SMUDGE);

      expect(find.byType(StrokeWidthSlider), findsOneWidget);
      expect(find.byType(StrokeCapChips), findsOneWidget);
      expect(find.byKey(const ValueKey('smudge_pressure_slider')), findsOneWidget);
      expect(find.byKey(const ValueKey('smudge_drag_slider')), findsOneWidget);

      final options = container.read(smudgeToolOptionsStateProvider);
      expect(options.pressure, 50.0);
      expect(options.drag, 50.0);
      expect(find.text('Pressure'), findsOneWidget);
      expect(find.text('Drag'), findsOneWidget);
      expect(find.text('50%'), findsNWidgets(2));
    });

    testWidgets('Pressure and Drag sliders update SmudgeToolOptionsStateProvider',
        (WidgetTester tester) async {
      await tester.pumpWidget(createWorkspaceTestApp());
      await tester.pumpAndSettle();

      final bottomNavBarInteractions = BottomNavBarInteractions(tester);
      await bottomNavBarInteractions.selectTool(ToolData.SMUDGE);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(WorkspacePage)),
      );

      final pressureSlider =
          find.byKey(const ValueKey('smudge_pressure_slider'));
      final dragSlider = find.byKey(const ValueKey('smudge_drag_slider'));

      await tester.drag(pressureSlider, const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(container.read(smudgeToolOptionsStateProvider).pressure, greaterThan(50.0));

      await tester.drag(dragSlider, const Offset(-100, 0));
      await tester.pumpAndSettle();
      expect(container.read(smudgeToolOptionsStateProvider).drag, lessThan(50.0));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Help screen shows Smudge help text',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: PaintroidTheme(
            lightTheme: lightTheme,
            darkTheme: darkTheme,
            child: MaterialApp(
              theme: lightTheme.materialThemeData,
              darkTheme: darkTheme.materialThemeData,
              home: const Screen3(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Smudge'));
      await tester.pumpAndSettle();

      expect(
        find.text(
            'Move your finger on the image on different drawings to smudge them.'),
        findsOneWidget,
      );
    });

    testWidgets(
        'pinch zoom during buffered stroke discards buffered gesture and retains prior completed brush stroke',
        (WidgetTester tester) async {
      await tester.pumpWidget(createWorkspaceTestApp());
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(WorkspacePage)),
      );
      final commandManager = container.read(commandManagerProvider);

      final canvasFinder = find.byKey(const ValueKey('CanvasPainter'));
      final canvasCenter = tester.getCenter(canvasFinder);

      // Stroke A: completed Brush stroke (triggers updateCachedImage)
      final g1 = await tester.startGesture(canvasCenter);
      await tester.pump(const Duration(milliseconds: 16));
      await g1.moveTo(canvasCenter + const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await g1.up();
      await tester.pump();

      expect(commandManager.undoStack.length, 1);
      expect(commandManager.undoStack.first, isA<PathCommand>());

      // Stroke B: starts while Stroke A is still caching, then 2nd finger triggers zoom cancel
      final g2Finger1 = await tester.startGesture(canvasCenter + const Offset(0, 40));
      await tester.pump();
      final g2Finger2 = await tester.startGesture(canvasCenter + const Offset(40, 40));
      await tester.pump();

      await g2Finger1.up();
      await g2Finger2.up();
      await tester.pumpAndSettle();

      // Completed Brush stroke A and its command history must remain intact
      expect(commandManager.undoStack.length, 1);
      expect(commandManager.undoStack.first, isA<PathCommand>());
    });
  });
}
