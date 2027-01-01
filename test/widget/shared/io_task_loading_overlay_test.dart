import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/ui/shared/loading_overlay.dart';
import 'package:paintroid/ui/theme/theme.dart';

void main() {
  final overlayBarrier = find.descendant(
    of: find.byType(LoadingOverlay),
    matching: find.byType(ModalBarrier),
  );

  testWidgets('Should show the overlay while an IO task runs', (tester) async {
    final lightTheme = LightPaintroidThemeData();
    await tester.pumpWidget(
      ProviderScope(
        child: PaintroidTheme(
          lightTheme: lightTheme,
          darkTheme: DarkPaintroidThemeData(),
          child: MaterialApp(
            theme: lightTheme.materialThemeData,
            home: const IOTaskLoadingOverlay(child: Text('page')),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.text('page')),
    );
    expect(overlayBarrier, findsNothing);

    final task = Completer<void>();
    final running = container
        .read(workspaceStateProvider.notifier)
        .performIOTask(() => task.future);
    // The spinner animates forever, so pump a fixed time instead of settling.
    await tester.pump(const Duration(milliseconds: 300));
    expect(overlayBarrier, findsOneWidget);

    task.complete();
    await running;
    await tester.pumpAndSettle();
    expect(overlayBarrier, findsNothing);
  });

  test('Should stop loading when an IO task throws', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(workspaceStateProvider.notifier);

    await expectLater(
      notifier.performIOTask<void>(() async => throw Exception('failed')),
      throwsException,
    );

    expect(container.read(workspaceStateProvider).isPerformingIOTask, isFalse);
  });
}
