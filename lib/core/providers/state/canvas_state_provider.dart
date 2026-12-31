import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' as widgets;
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory_provider.dart';
import 'package:paintroid/core/models/loggable_mixin.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:toast/toast.dart';

part 'canvas_state_provider.g.dart';

@Riverpod(keepAlive: true)
class CanvasStateProvider extends _$CanvasStateProvider with LoggableMixin {
  Size initialCanvasSize = Size.zero;

  void requestResetView() =>
      state = state.copyWith(resetViewSignal: state.resetViewSignal + 1);

  @override
  CanvasStateData build() {
    initialCanvasSize = ref.watch(IDeviceService.sizeProvider).when(
          data: (size) => size,
          error: (_, __) => widgets.WidgetsBinding.instance.platformDispatcher
              .views.first.physicalSize,
          loading: () => Size.zero,
        );
    return CanvasStateData(
      size: initialCanvasSize,
      commandManager: ref.watch(commandManagerProvider),
      graphicFactory: ref.watch(graphicFactoryProvider),
      isCachingCommand: false,
    );
  }

  CanvasStateData get currentState => state;

  void setBackgroundImage(Image image) {
    state = state.copyWith(
      backgroundImage: image,
      size: Size(image.width.toDouble(), image.height.toDouble()),
    );
    unawaited(_refreshSnapshotBytes());
  }

  void clearBackgroundImageAndResetDimensions() => state = state.copyWith(
        backgroundImage: null,
        snapshotRgbaBytes: null,
        size: initialCanvasSize,
      );

  Future<Uint8List?> _captureSnapshotRgbaBytes({
    required Image? cachedImage,
    required Image? backgroundImage,
    required Size size,
  }) async {
    final int width = size.width.toInt();
    final int height = size.height.toInt();
    if (width <= 0 || height <= 0) return null;
    if (backgroundImage == null && cachedImage == null) return null;

    if (backgroundImage == null && cachedImage != null) {
      final byteData =
          await cachedImage.toByteData(format: ImageByteFormat.rawRgba);
      return byteData?.buffer.asUint8List();
    }
    if (backgroundImage != null && cachedImage == null) {
      final byteData =
          await backgroundImage.toByteData(format: ImageByteFormat.rawRgba);
      return byteData?.buffer.asUint8List();
    }

    final recorder = state.graphicFactory.createPictureRecorder();
    final canvas = state.graphicFactory.createCanvasWithRecorder(recorder);
    final bounds = Rect.fromLTWH(0, 0, size.width, size.height);
    if (backgroundImage != null) {
      paintImage(
        canvas: canvas,
        rect: bounds,
        image: backgroundImage,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      );
    }
    if (cachedImage != null) {
      canvas.drawImage(cachedImage, Offset.zero, Paint());
    }
    final picture = recorder.endRecording();
    final combined = await picture.toImage(width, height);
    final byteData =
        await combined.toByteData(format: ImageByteFormat.rawRgba);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _refreshSnapshotBytes() async {
    final snapshotBytes = await _captureSnapshotRgbaBytes(
      cachedImage: state.cachedImage,
      backgroundImage: state.backgroundImage,
      size: state.size,
    );
    state = state.copyWith(snapshotRgbaBytes: snapshotBytes);
  }

  Future<void> updateCachedImage() async {
    state = state.copyWith(isCachingCommand: true);
    final recorder = state.graphicFactory.createPictureRecorder();
    final canvas = state.graphicFactory.createCanvasWithRecorder(recorder);
    final size = state.size;
    final bounds = Rect.fromLTWH(0, 0, size.width, size.height);
    if (state.cachedImage != null) {
      paintImage(
        canvas: canvas,
        rect: bounds,
        image: state.cachedImage!,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      );
    }
    canvas.clipRect(bounds);
    state.commandManager.executeLastCommand(canvas);
    final picture = recorder.endRecording();
    final img = await picture.toImage(size.width.toInt(), size.height.toInt());
    final snapshotBytes = await _captureSnapshotRgbaBytes(
      cachedImage: img,
      backgroundImage: state.backgroundImage,
      size: size,
    );
    state = state.copyWith(
      cachedImage: img,
      snapshotRgbaBytes: snapshotBytes,
      isCachingCommand: false,
    );
  }

  Future<void> resetCanvasWithNewCommands(Iterable<Command> commands) async {
    final List<Command> preparedCommands = [];
    for (final command in commands) {
      try {
        await command.prepareForRuntime();
        preparedCommands.add(command);
      } catch (e) {
        Toast.show(
          'Error preparing command ${command.runtimeType} during resetCanvasWithNewCommands: $e',
          duration: Toast.lengthShort,
          gravity: Toast.bottom,
        );
      }
    }

    state.commandManager.clearRedoStack();

    state.commandManager.clearUndoStack(newCommands: preparedCommands);
    ref.read(workspaceStateProvider.notifier).updateLastSavedCommandCount();
    ref.read(appBarProvider.notifier).update();

    if (preparedCommands.isEmpty) {
      state = state.copyWith(cachedImage: null, snapshotRgbaBytes: null);
    }
    if (commands.isEmpty) {
      state = state.copyWith(
        cachedImage: null,
        snapshotRgbaBytes: null,
        isCachingCommand: false,
      );
      if (state.backgroundImage != null) {
        await _refreshSnapshotBytes();
      }
    } else {
      await _executeAllCommandsOnCanvas();
    }
  }

  Future<void> resetCanvasWithExistingCommands() async {
    await _executeAllCommandsOnCanvas();
  }

  Future<void> _executeAllCommandsOnCanvas() async {
    state = state.copyWith(isCachingCommand: true);
    final recorder = state.graphicFactory.createPictureRecorder();
    final canvas = state.graphicFactory.createCanvasWithRecorder(recorder);
    final size = state.size;
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    state.commandManager.executeAllCommands(canvas);
    final picture = recorder.endRecording();
    final img = await picture.toImage(size.width.toInt(), size.height.toInt());
    final snapshotBytes = await _captureSnapshotRgbaBytes(
      cachedImage: img,
      backgroundImage: state.backgroundImage,
      size: size,
    );
    state = state.copyWith(
      cachedImage: img,
      snapshotRgbaBytes: snapshotBytes,
      isCachingCommand: false,
    );
  }
}
