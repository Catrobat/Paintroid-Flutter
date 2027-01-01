import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/path_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/path_with_action_history.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ui.Image> createSolidImage(int w, int h, Color color) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = color,
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(w, h);
    } finally {
      picture.dispose();
    }
  }

  group('CanvasStateProvider Snapshot & Serialization Tests', () {
    test('stale async snapshot refresh after clear does not overwrite null snapshot',
        () async {
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider
              .overrideWith((ref) => Future.value(const Size(40, 40))),
        ],
      );
      addTearDown(container.dispose);

      // Initialize provider with resolved device size
      await container.read(IDeviceService.sizeProvider.future);
      final notifier = container.read(canvasStateProvider.notifier);
      final bgImage = await createSolidImage(40, 40, const Color(0x80FF0000));

      notifier.setBackgroundImage(bgImage);
      notifier.clearBackgroundImageAndResetDimensions();

      await Future<void>.delayed(const Duration(milliseconds: 100));

      final state = container.read(canvasStateProvider);
      expect(state.backgroundImage, isNull);
      expect(state.snapshotRgbaBytes, isNull);
    });

    test('concurrent updateCachedImage calls serialize and preserve all strokes',
        () async {
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider
              .overrideWith((ref) => Future.value(const Size(40, 40))),
        ],
      );
      addTearDown(container.dispose);

      await container.read(IDeviceService.sizeProvider.future);
      final notifier = container.read(canvasStateProvider.notifier);
      final commandManager = container.read(commandManagerProvider);

      final path1 = PathWithActionHistory()
        ..moveTo(5, 5)
        ..lineTo(15, 5);
      final paint1 = Paint()
        ..color = const Color(0xFFFF0000)
        ..strokeWidth = 6
        ..style = PaintingStyle.stroke;
      commandManager.addGraphicCommand(PathCommand(path1, paint1));
      final future1 = notifier.updateCachedImage();

      final path2 = PathWithActionHistory()
        ..moveTo(25, 25)
        ..lineTo(35, 25);
      final paint2 = Paint()
        ..color = const Color(0x8000FF00)
        ..strokeWidth = 6
        ..style = PaintingStyle.stroke;
      commandManager.addGraphicCommand(PathCommand(path2, paint2));
      final future2 = notifier.updateCachedImage();

      await Future.wait([future1, future2]);

      final state = container.read(canvasStateProvider);
      expect(state.isCachingCommand, isFalse);
      expect(state.snapshotRgbaBytes, isNotNull);

      final bytes = state.snapshotRgbaBytes!;
      // First stroke at (10, 5) must still be present in straight RGBA snapshot
      final idx1 = (5 * 40 + 10) * 4;
      expect(bytes[idx1], 255);
      expect(bytes[idx1 + 3], 255);

      // Second semi-transparent stroke at (30, 25) must keep straight green channel
      final idx2 = (25 * 40 + 30) * 4;
      expect(bytes[idx2 + 1], 255);
      expect(bytes[idx2 + 3], inInclusiveRange(120, 136));
    });
  });
}
