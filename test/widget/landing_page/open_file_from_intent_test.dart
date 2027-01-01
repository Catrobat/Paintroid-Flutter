import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import 'package:paintroid/app.dart';
import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/ui/pages/workspace_page/workspace_page.dart';

import 'landing_page_test.mocks.dart';

void main() {
  const channel = MethodChannel('org.catrobat.paintroid/file_handler');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets(
    'Should stop loading once an image opened from another app is shown',
    (tester) async {
      final imageBytes = await tester.runAsync(
        () async => (await rootBundle.load('test/assets/images/test.jpg'))
            .buffer
            .asUint8List(),
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => imageBytes);

      final database = MockProjectDatabase();
      final dao = MockProjectDAO();
      when(database.projectDAO).thenReturn(dao);
      when(dao.getProjects()).thenAnswer((_) => Future.value([]));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ProjectDatabase.provider
                .overrideWith((ref) => Future.value(database)),
          ],
          child: App(
            showOnboardingPage: false,
            initialFileUri: 'content://test/image.jpg',
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(WorkspacePage), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WorkspacePage)),
      );
      expect(
        container.read(workspaceStateProvider).isPerformingIOTask,
        isFalse,
      );
    },
  );
}
