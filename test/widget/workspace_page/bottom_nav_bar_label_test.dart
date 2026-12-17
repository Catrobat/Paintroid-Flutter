import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/state/toolbox_state_data.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/tools/bounding_box.dart';
import 'package:paintroid/core/tools/implementation/import_tool.dart';
import 'package:paintroid/ui/pages/workspace_page/components/bottom_bar/bottom_nav_bar.dart';
import 'package:paintroid/ui/theme/theme.dart';

import '../../utils/fake_toolbox_state_provider.dart';

void main() {
  const smallPhoneSize = Size(360, 640);

  ImportTool createImportTool() {
    return ImportTool(
      commandManager: CommandManager(),
      commandFactory: const CommandFactory(),
      boundingBox: BoundingBox.fromCenter(
        center: const Offset(100, 100),
        width: 100,
        height: 100,
      ),
      type: ToolType.IMPORT,
    );
  }

  Widget createSut(Locale locale) {
    final lightTheme = LightPaintroidThemeData();
    final darkTheme = DarkPaintroidThemeData();
    return ProviderScope(
      overrides: [
        toolBoxStateProvider.overrideWith(
          () => FakeToolBoxStateProvider(
            ToolBoxStateData(currentTool: createImportTool(), isDown: false),
          ),
        ),
      ],
      child: PaintroidTheme(
        lightTheme: lightTheme,
        darkTheme: darkTheme,
        child: MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: lightTheme.materialThemeData,
          darkTheme: darkTheme.materialThemeData,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(bottomNavigationBar: BottomNavBar()),
        ),
      ),
    );
  }

  Finder findBottomBarLabel(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets(
      'shows the import tool label on a single line for locale "$locale"',
      (tester) async {
        tester.view.physicalSize = smallPhoneSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final localizations = lookupAppLocalizations(locale);

        await tester.pumpWidget(createSut(locale));
        await tester.pumpAndSettle();

        final importToolLabel = findBottomBarLabel(
          localizations.buttonImportImage,
        );
        final singleLineLabel = findBottomBarLabel(
          localizations.bottomNavigationColor,
        );
        expect(importToolLabel, findsOneWidget);
        expect(singleLineLabel, findsOneWidget);
        expect(
          tester.getSize(importToolLabel).height,
          tester.getSize(singleLineLabel).height,
        );
      },
    );
  }

  testWidgets('keeps every bottom bar label inside the bar', (tester) async {
    tester.view.physicalSize = smallPhoneSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(createSut(const Locale('de')));
    await tester.pumpAndSettle();

    final barRect = tester.getRect(find.byType(NavigationBar));
    final labels = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byType(Text),
    );
    expect(labels, findsWidgets);
    for (final label in labels.evaluate()) {
      final labelRect = tester.getRect(find.byWidget(label.widget));
      expect(labelRect.bottom, lessThanOrEqualTo(barRect.bottom));
    }
  });
}
