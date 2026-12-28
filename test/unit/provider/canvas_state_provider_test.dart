import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toast/toast.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_factory/command_factory_provider.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/color_changed_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory_provider.dart';
import 'package:paintroid/core/enums/bounding_box_resize_action.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/object/tools/brush_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/line_tool_provider.dart';
import 'package:paintroid/core/providers/object/tools/transform_tool_provider.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/helper/crop_algorithm.dart';
import 'package:paintroid/core/tools/helper/transform_box.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:paintroid/core/tools/line_tool/line_tool.dart';
import 'package:paintroid/core/tools/tool_data.dart';

class _FillGraphicCommand extends GraphicCommand {
  final ui.Color color;

  _FillGraphicCommand(this.color) : super(ui.Paint());

  @override
  void call(ui.Canvas canvas) {
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 10, 10),
      ui.Paint()..color = color,
    );
  }

  @override
  List<Object?> get props => [color];

  @override
  Map<String, dynamic> toJson() => const {};
}

class _ThrowingGraphicCommand extends GraphicCommand {
  _ThrowingGraphicCommand() : super(ui.Paint());

  @override
  void call(ui.Canvas canvas) {
    throw StateError('boom');
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}

class _FailOnBackgroundTransformCommand extends TransformCommand {
  final Completer<void> foregroundDone = Completer<void>();
  final Completer<void> releaseBackground = Completer<void>();
  final List<ui.Image> createdForegrounds = [];

  @override
  ui.Size transformSize(ui.Size currentSize) => currentSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (createdForegrounds.isEmpty) {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        ui.Rect.fromLTWH(0, 0, currentSize.width, currentSize.height),
        ui.Paint()..color = const ui.Color(0xFF00FF00),
      );
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(
          currentSize.width.toInt(),
          currentSize.height.toInt(),
        );
        createdForegrounds.add(image);
        foregroundDone.complete();
        return image;
      } finally {
        picture.dispose();
      }
    }
    await releaseBackground.future;
    throw StateError('background failed');
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}

class _ThrowingReplayTransformCommand extends TransformCommand {
  @override
  ui.Size transformSize(ui.Size currentSize) => currentSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    throw StateError('replay failed');
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}

class _FailingRotateCommand extends RotateCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _FailingRotateCommand(super.rotateDirection);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    throw StateError('rotate failed');
  }
}

class _DelayedRotateCommand extends RotateCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final List<int> _calls = [];

  _DelayedRotateCommand(super.rotateDirection);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    _calls.add(1);
    if (_calls.length == 1) {
      if (!started.isCompleted) {
        started.complete();
      }
      await release.future;
    }
    return super.apply(source, currentSize);
  }
}

class _FailingRotateCommandFactory extends CommandFactory {
  final RotateCommand command;

  const _FailingRotateCommandFactory(this.command);

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) => command;
}

class _QueuedRotateCommandFactory extends CommandFactory {
  final List<RotateCommand> commands;
  int _index = 0;

  _QueuedRotateCommandFactory(this.commands);

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) =>
      commands[_index++];
}

class _FailingCommandFactoryNotifier extends CommandFactoryProvider {
  final CommandFactory factory;

  _FailingCommandFactoryNotifier(this.factory);

  @override
  CommandFactory build() => factory;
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

class _FixedCropAlgorithm extends CropAlgorithm {
  final PixelBounds bounds;

  const _FixedCropAlgorithm(this.bounds);

  @override
  Future<PixelBounds?> crop(ui.Image? image) async => bounds;
}

class _StubRenderImageForExport extends RenderImageForExport {
  const _StubRenderImageForExport(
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

class _CustomTransformToolNotifier extends TransformToolProvider {
  final CropAlgorithm cropAlgorithm;

  _CustomTransformToolNotifier(this.cropAlgorithm);

  @override
  TransformTool build() {
    final size = ref.read(canvasStateProvider).size;
    final safeSize = size.width > 0 && size.height > 0
        ? size
        : const ui.Size(10, 6);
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

class _DelayedThrowingReplayTransformCommand extends TransformCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final List<String>? events;
  final List<int> _calls = [];

  _DelayedThrowingReplayTransformCommand({this.events});

  @override
  ui.Size transformSize(ui.Size currentSize) => currentSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    _calls.add(1);
    final call = _calls.length;
    events?.add('start$call');
    if (!started.isCompleted) {
      started.complete();
    }
    if (call == 1) {
      await release.future;
    }
    throw StateError('delayed replay failed $call');
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}

class _BackgroundProducingTransformCommand extends TransformCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final List<int> calls = [];

  @override
  ui.Size transformSize(ui.Size currentSize) => currentSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    calls.add(1);
    if (calls.length == 1) {
      started.complete();
      await release.future;
      return source;
    }
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, currentSize.width, currentSize.height),
      ui.Paint()..color = const ui.Color(0xFF0000FF),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        currentSize.width.toInt(),
        currentSize.height.toInt(),
      );
    } finally {
      picture.dispose();
    }
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}

class _DelayedTransformCommand extends TransformCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final ui.Size nextSize;

  _DelayedTransformCommand(this.nextSize);

  @override
  ui.Size transformSize(ui.Size currentSize) => nextSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, nextSize.width, nextSize.height),
      ui.Paint()..color = const ui.Color(0xFFFF0000),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        nextSize.width.toInt(),
        nextSize.height.toInt(),
      );
    } finally {
      picture.dispose();
    }
  }

  @override
  List<Object?> get props => [nextSize];

  @override
  Map<String, dynamic> toJson() => const {};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> createContainer(ui.Size initialSize) async {
    final container = ProviderContainer(
      overrides: [
        IDeviceService.sizeProvider.overrideWith((_) async => initialSize),
      ],
    );
    await container.read(IDeviceService.sizeProvider.future);
    container.read(canvasStateProvider);
    return container;
  }

  test(
    'updateCachedImage resets isCachingCommand when executeLastCommand throws',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      container
          .read(commandManagerProvider)
          .addGraphicCommand(_ThrowingGraphicCommand());

      await expectLater(
        container.read(canvasStateProvider.notifier).updateCachedImage(),
        throwsStateError,
      );
      expect(container.read(canvasStateProvider).isCachingCommand, isFalse);
    },
  );

  test(
    'resetCanvasWithNewCommands([]) waits for in-flight transform and keeps reset canvas',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      final delayed = _DelayedTransformCommand(const ui.Size(20, 12));
      container.read(commandManagerProvider).addCommand(delayed);

      final notifier = container.read(canvasStateProvider.notifier);
      final transformFuture = notifier.applyTransformCommand(delayed);
      await delayed.started.future;

      notifier.clearBackgroundImageAndResetDimensions();
      final resetFuture = notifier.resetCanvasWithNewCommands([]);

      delayed.release.complete();
      await Future.wait([transformFuture, resetFuture]);

      final state = container.read(canvasStateProvider);
      expect(state.cachedImage, isNull);
      expect(state.size, const ui.Size(10, 10));
      expect(state.baseSize, const ui.Size(10, 10));
      expect(state.isCachingCommand, isFalse);
    },
  );

  test(
    'resetCanvasWithNewCommands preserves new baseSize when a transform is in flight',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      final delayed = _DelayedTransformCommand(const ui.Size(20, 12));
      final loaded = _DelayedTransformCommand(const ui.Size(16, 14))
        ..release.complete();
      container.read(commandManagerProvider).addCommand(delayed);

      final notifier = container.read(canvasStateProvider.notifier);
      final transformFuture = notifier.applyTransformCommand(delayed);
      await delayed.started.future;

      final resetFuture = notifier.resetCanvasWithNewCommands([
        loaded,
      ], baseSize: const ui.Size(8, 6));

      delayed.release.complete();
      await Future.wait([transformFuture, resetFuture]);

      final state = container.read(canvasStateProvider);
      expect(state.baseSize, const ui.Size(8, 6));
      expect(state.size, const ui.Size(16, 14));
      expect(state.isCachingCommand, isFalse);
    },
  );

  test(
    'applyTransformCommand marks isCachingCommand synchronously and clears if removed',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      final delayed = _DelayedTransformCommand(const ui.Size(12, 12));
      final manager = container.read(commandManagerProvider);
      manager.addCommand(delayed);

      final notifier = container.read(canvasStateProvider.notifier);
      final future = notifier.applyTransformCommand(delayed);
      expect(container.read(canvasStateProvider).isCachingCommand, isTrue);

      manager.discardLastCommand();
      await future;
      expect(container.read(canvasStateProvider).isCachingCommand, isFalse);
      expect(container.read(canvasStateProvider).size, const ui.Size(10, 10));
    },
  );

  test('updateCachedImage draws the command captured when queued', () async {
    final container = await createContainer(const ui.Size(10, 10));
    addTearDown(container.dispose);

    final delayed = _DelayedTransformCommand(const ui.Size(10, 10));
    final manager = container.read(commandManagerProvider);
    manager.addCommand(delayed);
    final notifier = container.read(canvasStateProvider.notifier);
    final first = notifier.applyTransformCommand(delayed);
    await delayed.started.future;

    final green = _FillGraphicCommand(const ui.Color(0xFF00FF00));
    manager.addGraphicCommand(green);
    final updateFuture = notifier.updateCachedImage();

    final blue = _FillGraphicCommand(const ui.Color(0xFF0000FF));
    manager.addGraphicCommand(blue);

    delayed.release.complete();
    await Future.wait([first, updateFuture]);

    final img = container.read(canvasStateProvider).cachedImage!;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = data!.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    expect(rgba[0], 0);
    expect(rgba[1], 255);
    expect(rgba[2], 0);
    expect(rgba[3], 255);
  });

  test(
    'resetCanvasWithExistingCommands snapshots undoStack before queued rotation',
    () async {
      final container = await createContainer(const ui.Size(10, 6));
      addTearDown(container.dispose);

      final delayed = _DelayedTransformCommand(const ui.Size(10, 6));
      final manager = container.read(commandManagerProvider);
      manager.addCommand(delayed);
      final notifier = container.read(canvasStateProvider.notifier);
      final first = notifier.applyTransformCommand(delayed);
      await delayed.started.future;

      final rebuildFuture = notifier.resetCanvasWithExistingCommands();
      final rotate = RotateCommand(RotateDirection.rotateRight);
      manager.addCommand(rotate);
      final rotateFuture = notifier.applyTransformCommand(rotate);

      delayed.release.complete();
      await Future.wait([first, rebuildFuture, rotateFuture]);

      expect(container.read(canvasStateProvider).size, const ui.Size(6, 10));
    },
  );

  test(
    'failed transform disposes fresh foreground, removes by identity, preserves redo, and skips queued rebuild',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      final manager = container.read(commandManagerProvider);
      final undone = _FillGraphicCommand(const ui.Color(0xFF111111));
      manager.redoStack.add(undone);

      final failing = _FailOnBackgroundTransformCommand();
      manager.undoStack.add(failing);
      final notifier = container.read(canvasStateProvider.notifier);
      final transformFuture = notifier.applyTransformCommand(
        failing,
        clearRedoOnSuccess: true,
      );
      await failing.foregroundDone.future;

      final trailing = _FillGraphicCommand(const ui.Color(0xFF0000FF));
      manager.undoStack.add(trailing);
      final rebuildFuture = notifier.resetCanvasWithExistingCommands();
      failing.releaseBackground.complete();

      await expectLater(transformFuture, throwsStateError);
      await rebuildFuture;

      expect(failing.createdForegrounds.single.debugDisposed, isTrue);
      expect(manager.undoStack.contains(failing), isFalse);
      expect(manager.undoStack.contains(trailing), isTrue);
      expect(manager.redoStack, [undone]);
    },
  );

  test(
    'non-empty resetCanvasWithNewCommands clears stale background from in-flight transform',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      final inFlight = _BackgroundProducingTransformCommand();
      final manager = container.read(commandManagerProvider);
      manager.addCommand(inFlight);
      final notifier = container.read(canvasStateProvider.notifier);
      final first = notifier.applyTransformCommand(inFlight);
      await inFlight.started.future;

      final loaded = _FillGraphicCommand(const ui.Color(0xFF00FF00));
      final resetFuture = notifier.resetCanvasWithNewCommands([
        loaded,
      ], baseSize: const ui.Size(8, 8));
      inFlight.release.complete();
      await Future.wait([first, resetFuture]);

      final state = container.read(canvasStateProvider);
      expect(state.backgroundImage, isNull);
      expect(state.baseBackgroundImage, isNull);
      expect(state.size, const ui.Size(8, 8));
    },
  );

  testWidgets(
    'redoAndRebuild restores redoStack on failure and invalidates TransformTool token',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);
      container.listen(toolBoxStateProvider, (_, __) {});

      final tool = container.read(transformToolProvider);
      final tokenBefore = tool.beginAsyncOperation();
      final manager = container.read(commandManagerProvider);
      final failing = _ThrowingReplayTransformCommand();
      manager.redoStack.add(failing);

      await tester.runAsync(() async {
        await expectLater(
          container.read(toolBoxStateProvider.notifier).redoAndRebuild(),
          throwsStateError,
        );
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      expect(tool.isOperationCurrent(tokenBefore), isFalse);
      expect(manager.undoStack, isEmpty);
      expect(manager.redoStack, [failing]);
    },
  );

  test(
    'queued transform skipped by identity when value-equal command remains on undoStack',
    () async {
      final container = await createContainer(const ui.Size(10, 6));
      addTearDown(container.dispose);

      final manager = container.read(commandManagerProvider);
      final notifier = container.read(canvasStateProvider.notifier);

      final blocker = _DelayedTransformCommand(const ui.Size(10, 6));
      manager.undoStack.add(blocker);
      final blockerFuture = notifier.applyTransformCommand(blocker);
      await blocker.started.future;

      final firstRotate = RotateCommand(RotateDirection.rotateLeft);
      final secondRotate = RotateCommand(RotateDirection.rotateLeft);
      manager.undoStack.addAll([firstRotate, secondRotate]);
      final secondFuture = notifier.applyTransformCommand(
        secondRotate,
        clearRedoOnSuccess: true,
      );

      manager.undoStack.removeLast();
      manager.redoStack.add(secondRotate);
      blocker.release.complete();
      await Future.wait([blockerFuture, secondFuture]);

      expect(container.read(canvasStateProvider).size, const ui.Size(10, 6));
      expect(manager.undoStack, [blocker, firstRotate]);
      expect(manager.redoStack.length, 1);
      expect(identical(manager.redoStack.single, secondRotate), isTrue);
    },
  );

  test(
    'applyTransformCommand removes only captured redo entries and preserves newer undo',
    () async {
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);

      final manager = container.read(commandManagerProvider);
      final notifier = container.read(canvasStateProvider.notifier);

      final staleRedo = _FillGraphicCommand(const ui.Color(0xFF222222));
      manager.redoStack.add(staleRedo);

      final delayed = _DelayedTransformCommand(const ui.Size(10, 10));
      manager.undoStack.add(delayed);
      final transformFuture = notifier.applyTransformCommand(
        delayed,
        clearRedoOnSuccess: true,
      );
      await delayed.started.future;

      final newerUndo = _FillGraphicCommand(const ui.Color(0xFF333333));
      manager.redoStack.add(newerUndo);
      delayed.release.complete();
      await transformFuture;

      expect(manager.redoStack.length, 1);
      expect(identical(manager.redoStack.single, newerUndo), isTrue);
    },
  );

  testWidgets(
    'overlapping redoAndRebuild calls serialize and roll back delayed failing transform',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      final events = <String>[];
      late ProviderContainer container;
      late _FillGraphicCommand secondRedo;
      late _DelayedThrowingReplayTransformCommand firstRedo;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        secondRedo = _FillGraphicCommand(const ui.Color(0xFF444444));
        firstRedo = _DelayedThrowingReplayTransformCommand(events: events);
        manager.redoStack.addAll([secondRedo, firstRedo]);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final f1 = toolbox.redoAndRebuild().catchError((Object e) {
          events.add('err1:${e.runtimeType}');
        });
        await firstRedo.started.future;
        final f2 = toolbox.redoAndRebuild().catchError((Object e) {
          events.add('err2:${e.runtimeType}');
        });
        firstRedo.release.complete();

        await Future.wait([f1, f2]);
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(events, [
        'start1',
        'err1:StateError',
        'start2',
        'err2:StateError',
      ]);
      expect(manager.undoStack, isEmpty);
      expect(manager.redoStack, [secondRedo, firstRedo]);
    },
  );

  testWidgets(
    'failed undoAndRebuild on ColorChangedCommand restores previous paint color',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final container = await createContainer(const ui.Size(10, 10));
      addTearDown(container.dispose);
      container.listen(toolBoxStateProvider, (_, __) {});

      final manager = container.read(commandManagerProvider);
      final failing = _ThrowingReplayTransformCommand();
      final colorCmd = ColorChangedCommand(
        oldColor: const ui.Color(0xFF0000FF),
        newColor: const ui.Color(0xFFFF0000),
        paint: Paint()..color = const ui.Color(0xFFFF0000),
      );
      container
          .read(paintProvider.notifier)
          .updateColor(const ui.Color(0xFFFF0000));
      manager.undoStack.addAll([failing, colorCmd]);

      await tester.runAsync(() async {
        await expectLater(
          container.read(toolBoxStateProvider.notifier).undoAndRebuild(),
          throwsStateError,
        );
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      expect(container.read(paintProvider).color, const ui.Color(0xFFFF0000));
      expect(manager.undoStack, [failing, colorCmd]);
      expect(manager.redoStack, isEmpty);
    },
  );

  test('queued flip does not suppress rotation selection reset', () async {
    final container = await createContainer(const ui.Size(10, 6));
    addTearDown(container.dispose);

    final tool = container.read(transformToolProvider);
    tool.resetToCanvas(const ui.Size(10, 6));
    tool.setBoxWidth(4);
    final optionsNotifier = container.read(
      transformToolOptionsStateProvider.notifier,
    );

    final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
    final flipCmd = tool.flipHorizontal();
    final flipFuture = container
        .read(canvasStateProvider.notifier)
        .applyTransformCommand(flipCmd, clearRedoOnSuccess: true);
    await Future.wait([rotateFuture, flipFuture]);

    expect(container.read(canvasStateProvider).size, const ui.Size(6, 10));
    expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 6, 10));
  });

  testWidgets(
    'canvas touch events without active down are ignored during and outside redoAndRebuild',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _FillGraphicCommand prior;
      late _DelayedThrowingReplayTransformCommand pending;
      late ui.Rect boxBefore;
      late ui.Offset centerBefore;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        prior = _FillGraphicCommand(const ui.Color(0xFF123456));
        manager.undoStack.add(prior);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        toolbox.didDrag(const ui.Offset(1, 1));
        toolbox.didTapUp(const ui.Offset(1, 1));
        toolbox.didSwitchToZooming();
        expect(manager.undoStack, [prior]);

        pending = _DelayedThrowingReplayTransformCommand();
        manager.redoStack.add(pending);
        final transformTool = container.read(transformToolProvider);
        transformTool.resetToCanvas(const ui.Size(10, 10));
        boxBefore = transformTool.transformBox.rect;
        centerBefore = transformTool.setCenterPoint;

        final redoFuture = toolbox.redoAndRebuild().catchError((_) {});
        await pending.started.future;

        toolbox.didTapDown(const ui.Offset(10, 5));
        toolbox.didDrag(const ui.Offset(4, 5));
        toolbox.didTapUp(const ui.Offset(4, 5));
        toolbox.didSwitchToZooming();

        pending.release.complete();
        await redoFuture;
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      final transformTool = container.read(transformToolProvider);
      expect(container.read(toolBoxStateProvider).isDown, isFalse);
      expect(transformTool.transformBox.rect, boxBefore);
      expect(transformTool.setCenterPoint, centerBefore);
      expect(manager.undoStack, [prior]);
      expect(manager.redoStack, [pending]);
    },
  );

  testWidgets('applyRotation is skipped while undoAndRebuild is in flight', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              ToastContext().init(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    late ProviderContainer container;
    late _DelayedThrowingReplayTransformCommand failing;
    late _FillGraphicCommand undone;

    await tester.runAsync(() async {
      container = await createContainer(const ui.Size(10, 6));
      addTearDown(container.dispose);
      container.listen(toolBoxStateProvider, (_, __) {});

      final manager = container.read(commandManagerProvider);
      failing = _DelayedThrowingReplayTransformCommand();
      undone = _FillGraphicCommand(const ui.Color(0xFF00FF00));
      manager.undoStack.addAll([failing, undone]);

      final toolbox = container.read(toolBoxStateProvider.notifier);
      final undoFuture = toolbox.undoAndRebuild().catchError((_) {});
      await failing.started.future;

      await container
          .read(transformToolOptionsStateProvider.notifier)
          .applyRotation(clockwise: true);

      failing.release.complete();
      await undoFuture;
    });
    await tester.pumpAndSettle(const Duration(seconds: 3));

    final manager = container.read(commandManagerProvider);
    expect(manager.undoStack, [failing, undone]);
    expect(manager.redoStack, isEmpty);
  });

  testWidgets(
    'failed redoAndRebuild after resetCanvasWithNewCommands does not restore stale command',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _DelayedThrowingReplayTransformCommand stale;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        stale = _DelayedThrowingReplayTransformCommand();
        manager.redoStack.add(stale);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final redoFuture = toolbox.redoAndRebuild().catchError((_) {});
        await stale.started.future;

        final resetFuture = container
            .read(canvasStateProvider.notifier)
            .resetCanvasWithNewCommands([]);
        stale.release.complete();
        await Future.wait([redoFuture, resetFuture]);
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(manager.undoStack, isEmpty);
      expect(manager.redoStack, isEmpty);
    },
  );

  test(
    'failed applyRotation restores selection even when flip ran during await',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(10, 6),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(10, 6));
      tool.setBoxWidth(4);
      final before = tool.transformBox.rect;

      final rotateFuture = container
          .read(transformToolOptionsStateProvider.notifier)
          .applyRotation(clockwise: true);
      await failingRotate.started.future;
      tool.flipHorizontal();
      failingRotate.release.complete();

      await expectLater(rotateFuture, throwsStateError);
      expect(tool.transformBox.rect, before);
    },
  );

  test(
    'rotation completion does not cancel newer beginAsyncOperation request',
    () async {
      final container = await createContainer(const ui.Size(10, 6));
      addTearDown(container.dispose);

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(10, 6));
      tool.setBoxWidth(4);

      final rotateFuture = container
          .read(transformToolOptionsStateProvider.notifier)
          .applyRotation(clockwise: true);
      final asyncToken = tool.beginAsyncOperation();
      await rotateFuture;

      expect(tool.isOperationCurrent(asyncToken), isTrue);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 6, 4));
    },
  );

  testWidgets(
    'failed undoAndRebuild after resetCanvasWithNewCommands skips stack and color rollback',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _DelayedThrowingReplayTransformCommand stale;
      late ColorChangedCommand colorCmd;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        stale = _DelayedThrowingReplayTransformCommand();
        colorCmd = ColorChangedCommand(
          oldColor: const ui.Color(0xFF0000FF),
          newColor: const ui.Color(0xFFFF0000),
          paint: Paint()..color = const ui.Color(0xFFFF0000),
        );
        container
            .read(paintProvider.notifier)
            .updateColor(const ui.Color(0xFFFF0000));
        manager.undoStack.addAll([stale, colorCmd]);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final undoFuture = toolbox.undoAndRebuild().catchError((_) {});
        await stale.started.future;

        final resetFuture = container
            .read(canvasStateProvider.notifier)
            .resetCanvasWithNewCommands([]);
        stale.release.complete();
        await Future.wait([undoFuture, resetFuture]);
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(container.read(paintProvider).color, const ui.Color(0xFF0000FF));
      expect(manager.undoStack, isEmpty);
      expect(manager.redoStack, isEmpty);
    },
  );

  testWidgets(
    'failed redoAndRebuild still rolls back keepAlive stacks when toolbox disposes mid-flight',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _DelayedThrowingReplayTransformCommand pending;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        final sub = container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        pending = _DelayedThrowingReplayTransformCommand();
        manager.redoStack.add(pending);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final redoFuture = toolbox.redoAndRebuild().catchError((_) {});
        await pending.started.future;

        sub.close();
        await Future<void>.delayed(Duration.zero);
        expect(container.exists(toolBoxStateProvider), isFalse);
        pending.release.complete();
        await redoFuture;
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(manager.undoStack, isEmpty);
      expect(manager.redoStack, [pending]);
    },
  );

  testWidgets(
    'queued undoAndRebuild is skipped if project changes before it runs',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _DelayedThrowingReplayTransformCommand firstUndoTarget;
      late _FillGraphicCommand loaded;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        firstUndoTarget = _DelayedThrowingReplayTransformCommand();
        final secondUndoTarget = _FillGraphicCommand(
          const ui.Color(0xFF111111),
        );
        manager.undoStack.addAll([firstUndoTarget, secondUndoTarget]);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final undoA = toolbox.undoAndRebuild().catchError((_) {});
        await firstUndoTarget.started.future;
        final undoB = toolbox.undoAndRebuild().catchError((_) {});

        loaded = _FillGraphicCommand(const ui.Color(0xFF00FF00));
        final resetFuture = container
            .read(canvasStateProvider.notifier)
            .resetCanvasWithNewCommands([loaded]);
        firstUndoTarget.release.complete();
        await Future.wait([undoA, undoB, resetFuture]);
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(manager.undoStack, [loaded]);
      expect(manager.redoStack, isEmpty);
    },
  );

  test(
    'rotation reset reconciles and repaints when overlapping autoCrop returns noOpaquePixels',
    () async {
      final delayedCrop = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(10, 6),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(delayedCrop),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      var repaints = 0;
      container.listen(canvasPainterProvider, (_, __) => repaints++);

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(10, 6));
      tool.setBoxWidth(4);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final autoCropFuture = optionsNotifier.applyAutoCrop();
      await delayedCrop.started.future;
      await rotateFuture;
      final repaintsBeforeAutoCropEnd = repaints;

      delayedCrop.release.complete();
      final status = await autoCropFuture;

      expect(status, TransformActionStatus.noOpaquePixels);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 6, 10));
      expect(repaints, greaterThan(repaintsBeforeAutoCropEnd));
    },
  );

  test(
    'ordinary autoCrop returning noOpaquePixels preserves partial selection',
    () async {
      final delayedCrop = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(10, 6),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(delayedCrop),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(10, 6));
      tool.setBoxWidth(4);
      final expectedRect = tool.transformBox.rect;

      final autoCropFuture = container
          .read(transformToolOptionsStateProvider.notifier)
          .applyAutoCrop();
      await delayedCrop.started.future;
      delayedCrop.release.complete();
      final status = await autoCropFuture;

      expect(status, TransformActionStatus.noOpaquePixels);
      expect(tool.transformBox.rect, expectedRect);
    },
  );

  test(
    'rotation resets box when overlapping autoCrop returns noOpaquePixels first',
    () async {
      final delayedRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final delayedCrop = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(10, 6),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(delayedRotate),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(delayedCrop),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(10, 6));
      tool.setBoxWidth(4);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      await delayedRotate.started.future;
      final autoCropFuture = optionsNotifier.applyAutoCrop();
      await delayedCrop.started.future;
      delayedCrop.release.complete();
      expect(await autoCropFuture, TransformActionStatus.noOpaquePixels);

      delayedRotate.release.complete();
      await rotateFuture;
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 6, 10));
    },
  );

  testWidgets(
    'undoAndRebuild and redoAndRebuild cancel active gesture before tool switch',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _FillGraphicCommand prior;
      late _FillGraphicCommand redoCmd;
      late ui.Rect boxAfterRedo;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(10, 10));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        prior = _FillGraphicCommand(const ui.Color(0xFF123456));
        manager.undoStack.add(prior);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final brush = container.read(brushToolProvider);
        toolbox.didTapDown(const ui.Offset(1, 1));
        final activePath = brush.pathToDraw;
        final actionsBeforeUndo = activePath.actions.length;
        expect(container.read(toolBoxStateProvider).isDown, isTrue);
        expect(brush.isDrawing, isTrue);

        await toolbox.undoAndRebuild();
        toolbox.didDrag(const ui.Offset(8, 8));
        toolbox.didTapUp(const ui.Offset(8, 8));

        expect(container.read(toolBoxStateProvider).isDown, isFalse);
        expect(brush.isDrawing, isFalse);
        expect(activePath.actions.length, actionsBeforeUndo);
        expect(manager.undoStack, isEmpty);
        expect(manager.redoStack, [prior]);

        redoCmd = _FillGraphicCommand(const ui.Color(0xFF654321));
        manager.redoStack.clear();
        manager.redoStack.add(redoCmd);
        toolbox.switchTool(ToolData.TRANSFORM);
        final transformTool = container.read(transformToolProvider);
        transformTool.resetToCanvas(const ui.Size(10, 10));
        toolbox.didTapDown(const ui.Offset(10, 10));
        expect(container.read(toolBoxStateProvider).isDown, isTrue);
        expect(
          transformTool.transformBox.activeHandle,
          isNot(BoundingBoxResizeAction.none),
        );

        await toolbox.redoAndRebuild();
        boxAfterRedo = transformTool.transformBox.rect;
        toolbox.didDrag(const ui.Offset(4, 4));
        toolbox.didTapUp(const ui.Offset(4, 4));

        expect(container.read(toolBoxStateProvider).isDown, isFalse);
        expect(
          transformTool.transformBox.activeHandle,
          BoundingBoxResizeAction.none,
        );
        expect(transformTool.transformBox.rect, boxAfterRedo);
        expect(manager.undoStack, [redoCmd]);
        expect(manager.redoStack, isEmpty);
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));
    },
  );

  test(
    'overlapping failed rotations restore original canvas-consistent selection',
    () async {
      final firstRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      expect(originalRect, const ui.Rect.fromLTWH(10, 15, 80, 20));

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      await firstRotate.started.future;
      final r2 = optionsNotifier.applyRotation(clockwise: true);
      final r1Expect = expectLater(r1, throwsStateError);
      final r2Expect = expectLater(r2, throwsStateError);
      firstRotate.release.complete();
      await secondRotate.started.future;
      secondRotate.release.complete();

      await Future.wait([r1Expect, r2Expect]);
      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  test(
    'overlapping rotations where first succeeds and second fails restore rotated selection',
    () async {
      final firstRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      await firstRotate.started.future;
      final r2 = optionsNotifier.applyRotation(clockwise: true);
      final r2Expect = expectLater(r2, throwsStateError);
      firstRotate.release.complete();
      await secondRotate.started.future;
      secondRotate.release.complete();

      await r1;
      await r2Expect;
      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 20, 80));
    },
  );

  test(
    'failed overlapping rotation restores rotated selection after noOpaquePixels autoCrop',
    () async {
      final firstRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final delayedCrop = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(delayedCrop),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      await firstRotate.started.future;
      final r2 = optionsNotifier.applyRotation(clockwise: true);
      final r2Expect = expectLater(r2, throwsStateError);
      final autoCropFuture = optionsNotifier.applyAutoCrop();
      await delayedCrop.started.future;

      firstRotate.release.complete();
      await r1;
      await secondRotate.started.future;
      delayedCrop.release.complete();
      expect(await autoCropFuture, TransformActionStatus.noOpaquePixels);
      secondRotate.release.complete();
      await r2Expect;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 20, 80));
    },
  );

  testWidgets(
    'rejected transform moved to redoStack by Undo is removed from both stacks',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _FillGraphicCommand stroke;
      late _FailingRotateCommand failingRotate;

      await tester.runAsync(() async {
        failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
        container = ProviderContainer(
          overrides: [
            IDeviceService.sizeProvider.overrideWith(
              (_) async => const ui.Size(100, 50),
            ),
            commandFactoryProvider.overrideWith(
              () => _FailingCommandFactoryNotifier(
                _FailingRotateCommandFactory(failingRotate),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});
        await container.read(IDeviceService.sizeProvider.future);
        container
            .read(canvasStateProvider.notifier)
            .clearBackgroundImageAndResetDimensions();

        final manager = container.read(commandManagerProvider);
        stroke = _FillGraphicCommand(const ui.Color(0xFF123456));
        manager.undoStack.add(stroke);

        final tool = container.read(transformToolProvider);
        tool.resetToCanvas(const ui.Size(100, 50));
        final rotateFuture = container
            .read(transformToolOptionsStateProvider.notifier)
            .applyRotation(clockwise: true);
        final rotateExpect = expectLater(rotateFuture, throwsStateError);
        await failingRotate.started.future;

        final undoFuture = container
            .read(toolBoxStateProvider.notifier)
            .undoAndRebuild();
        await Future<void>.delayed(Duration.zero);
        expect(manager.redoStack, [failingRotate]);

        failingRotate.release.complete();
        await rotateExpect;
        await undoFuture;
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(manager.undoStack, [stroke]);
      expect(manager.redoStack, isEmpty);
    },
  );

  test(
    'failed rotation restores original selection when overlapping autoCrop later returns noOpaquePixels',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final delayedCrop = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(delayedCrop),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final autoCropFuture = optionsNotifier.applyAutoCrop();
      await delayedCrop.started.future;

      failingRotate.release.complete();
      await rotateExpect;
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 20, 80));

      delayedCrop.release.complete();
      expect(await autoCropFuture, TransformActionStatus.noOpaquePixels);
      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  testWidgets(
    'failed undoAndRebuild restores LineTool vertexStack and continues from last vertex',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late LineTool lineTool;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(100, 100));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        manager.undoStack.add(_ThrowingReplayTransformCommand());

        final toolbox = container.read(toolBoxStateProvider.notifier);
        toolbox.switchTool(ToolData.LINE);
        lineTool = container.read(lineToolProvider);
        final paint = container.read(paintProvider);
        lineTool.onDown(const ui.Offset(10, 10), paint);
        lineTool.onUp(const ui.Offset(40, 10), paint);
        lineTool.onPlus();
        lineTool.onDown(const ui.Offset(80, 10), paint);
        lineTool.onUp(const ui.Offset(80, 10), paint);
        expect(lineTool.vertexStack.length, 3);
        expect(lineTool.vertexStack.last.vertexCenter, const ui.Offset(80, 10));

        await expectLater(toolbox.undoAndRebuild(), throwsStateError);
        expect(lineTool.vertexStack.length, 3);
        expect(lineTool.vertexStack.last.vertexCenter, const ui.Offset(80, 10));
        expect(lineTool.movingVertex, same(lineTool.vertexStack.last));

        lineTool.onPlus();
        lineTool.onDown(const ui.Offset(80, 50), paint);
        expect(lineTool.vertexStack.length, 4);
        expect(
          lineTool.vertexStack.last.ingoingPathCommand?.startPoint,
          const ui.Offset(80, 10),
        );
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'failed redoAndRebuild restores LineTool vertexStack without dangling redo command reference',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late LineTool lineTool;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(100, 100));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        manager.undoStack.add(_ThrowingReplayTransformCommand());

        final toolbox = container.read(toolBoxStateProvider.notifier);
        toolbox.switchTool(ToolData.LINE);
        lineTool = container.read(lineToolProvider);
        final paint = container.read(paintProvider);
        lineTool.onDown(const ui.Offset(10, 10), paint);
        lineTool.onUp(const ui.Offset(40, 10), paint);
        lineTool.onPlus();
        lineTool.onDown(const ui.Offset(80, 10), paint);
        lineTool.onUp(const ui.Offset(80, 10), paint);
        lineTool.onUndo();
        lineTool.vertexStack.last.outgoingPathCommand = null;
        expect(lineTool.vertexStack.length, 2);
        expect(lineTool.vertexStack.last.vertexCenter, const ui.Offset(40, 10));
        final redoCmd = manager.redoStack.last;

        await expectLater(toolbox.redoAndRebuild(), throwsStateError);
        expect(lineTool.vertexStack.length, 2);
        expect(lineTool.vertexStack.last.vertexCenter, const ui.Offset(40, 10));
        expect(lineTool.vertexStack.last.outgoingPathCommand, isNull);
        expect(manager.redoStack, [redoCmd]);
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'undone pending transform clears captured redo entries when redone',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late _FillGraphicCommand stroke;
      late _FillGraphicCommand abandoned;
      late _DelayedRotateCommand delayedRotate;

      await tester.runAsync(() async {
        delayedRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
        container = ProviderContainer(
          overrides: [
            IDeviceService.sizeProvider.overrideWith(
              (_) async => const ui.Size(100, 50),
            ),
            commandFactoryProvider.overrideWith(
              () => _FailingCommandFactoryNotifier(
                _FailingRotateCommandFactory(delayedRotate),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});
        await container.read(IDeviceService.sizeProvider.future);
        container
            .read(canvasStateProvider.notifier)
            .clearBackgroundImageAndResetDimensions();

        final manager = container.read(commandManagerProvider);
        stroke = _FillGraphicCommand(const ui.Color(0xFF123456));
        abandoned = _FillGraphicCommand(const ui.Color(0xFFABCDEF));
        manager.undoStack.add(stroke);
        manager.redoStack.add(abandoned);

        final tool = container.read(transformToolProvider);
        tool.resetToCanvas(const ui.Size(100, 50));
        final rotateFuture = container
            .read(transformToolOptionsStateProvider.notifier)
            .applyRotation(clockwise: true);
        await delayedRotate.started.future;

        final toolbox = container.read(toolBoxStateProvider.notifier);
        final undoFuture = toolbox.undoAndRebuild();
        await Future<void>.delayed(Duration.zero);
        expect(manager.redoStack, [abandoned, delayedRotate]);

        delayedRotate.release.complete();
        await rotateFuture;
        await undoFuture;
        expect(manager.redoStack, [abandoned, delayedRotate]);

        await toolbox.redoAndRebuild();
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));

      final manager = container.read(commandManagerProvider);
      expect(manager.undoStack, [stroke, delayedRotate]);
      expect(manager.redoStack, isEmpty);
    },
  );

  test(
    'failed rotation resets selection when overlapping autoCrop already applied bounds',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 5, top: 10, right: 34, bottom: 39);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));

      failingRotate.release.complete();
      await rotateExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));
    },
  );

  testWidgets(
    'Plus tapped during failing undoAndRebuild still restores LineTool vertex and preserves Plus intent',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      late ProviderContainer container;
      late LineTool lineTool;
      late _DelayedThrowingReplayTransformCommand pending;

      await tester.runAsync(() async {
        container = await createContainer(const ui.Size(100, 100));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final manager = container.read(commandManagerProvider);
        pending = _DelayedThrowingReplayTransformCommand();
        manager.undoStack.add(pending);

        final toolbox = container.read(toolBoxStateProvider.notifier);
        toolbox.switchTool(ToolData.LINE);
        lineTool = container.read(lineToolProvider);
        final paint = container.read(paintProvider);
        lineTool.onDown(const ui.Offset(10, 10), paint);
        lineTool.onUp(const ui.Offset(40, 10), paint);
        lineTool.onPlus();
        lineTool.onDown(const ui.Offset(80, 10), paint);
        lineTool.onUp(const ui.Offset(80, 10), paint);
        expect(lineTool.vertexStack.length, 3);
        expect(lineTool.addNewPath, isFalse);

        final undoFuture = toolbox.undoAndRebuild();
        final undoExpect = expectLater(undoFuture, throwsStateError);
        await pending.started.future;

        lineTool.onPlus();
        expect(lineTool.addNewPath, isTrue);

        pending.release.complete();
        await undoExpect;

        expect(lineTool.vertexStack.length, 3);
        expect(lineTool.vertexStack.last.vertexCenter, const ui.Offset(80, 10));
        expect(lineTool.addNewPath, isTrue);

        lineTool.onDown(const ui.Offset(80, 50), paint);
        expect(lineTool.vertexStack.length, 4);
        expect(
          lineTool.vertexStack.last.ingoingPathCommand?.startPoint,
          const ui.Offset(80, 10),
        );
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));
    },
  );

  test(
    'overlapping failed then succeeding rotation after autoCrop applied resets box to final canvas',
    () async {
      final firstRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 5, top: 10, right: 34, bottom: 39);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      final r1Expect = expectLater(r1, throwsStateError);
      await firstRotate.started.future;
      final r2 = optionsNotifier.applyRotation(clockwise: true);

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);

      firstRotate.release.complete();
      await r1Expect;
      await secondRotate.started.future;
      secondRotate.release.complete();
      await r2;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));
    },
  );

  test(
    'all-success rotation after autoCrop applied preserves applied bounds',
    () async {
      final rotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 5, top: 10, right: 34, bottom: 39);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(rotate),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      await rotate.started.future;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));

      rotate.release.complete();
      await rotateFuture;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));
    },
  );

  test(
    'all-success overlapping rotations after autoCrop applied preserve applied bounds',
    () async {
      final firstRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 5, top: 10, right: 34, bottom: 39);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      await firstRotate.started.future;
      final r2 = optionsNotifier.applyRotation(clockwise: true);

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));

      firstRotate.release.complete();
      await r1;
      await secondRotate.started.future;
      secondRotate.release.complete();
      await r2;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));
    },
  );

  test(
    'overlapping R1 then autoCrop applied then R2 where both fail resets box to unrotated canvas',
    () async {
      final firstRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 5, top: 10, right: 34, bottom: 39);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      final r1Expect = expectLater(r1, throwsStateError);
      await firstRotate.started.future;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));

      final r2 = optionsNotifier.applyRotation(clockwise: true);
      final r2Expect = expectLater(r2, throwsStateError);

      firstRotate.release.complete();
      await r1Expect;
      await secondRotate.started.future;
      secondRotate.release.complete();
      await r2Expect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));
    },
  );

  test(
    'overlapping R1 then autoCrop applied then R2 where R1 succeeds and R2 fails resets box to rotated canvas',
    () async {
      final firstRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 5, top: 10, right: 34, bottom: 39);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final r1 = optionsNotifier.applyRotation(clockwise: true);
      await firstRotate.started.future;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(5, 10, 30, 30));

      final r2 = optionsNotifier.applyRotation(clockwise: true);
      final r2Expect = expectLater(r2, throwsStateError);

      firstRotate.release.complete();
      await r1;
      await secondRotate.started.future;
      secondRotate.release.complete();
      await r2Expect;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));
    },
  );

  test(
    'failed rotation restores options isSetCenter alongside tool isSetCenter',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;
      failingRotate.release.complete();
      await rotateExpect;

      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'autoCrop noOpaquePixels in set center mode preserves tool and options isSetCenter',
    () async {
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;
      cropAlgorithm.release.complete();
      final status = await cropFuture;

      expect(status, TransformActionStatus.noOpaquePixels);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  testWidgets(
    'switching back to transform tool resets options isSetCenter alongside tool isSetCenter',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ToastContext().init(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      await tester.runAsync(() async {
        final container = await createContainer(const ui.Size(100, 50));
        addTearDown(container.dispose);
        container.listen(toolBoxStateProvider, (_, __) {});

        final toolbox = container.read(toolBoxStateProvider.notifier);
        toolbox.switchTool(ToolData.TRANSFORM);
        final tool = container.read(transformToolProvider);
        final optionsNotifier = container.read(
          transformToolOptionsStateProvider.notifier,
        );
        tool.enterSetCenterMode();
        optionsNotifier.setCenterMode(true);

        toolbox.switchTool(ToolData.BRUSH);
        toolbox.switchTool(ToolData.TRANSFORM);

        expect(tool.isSetCenter, isFalse);
        expect(
          container.read(transformToolOptionsStateProvider).isSetCenter,
          isFalse,
        );
      });
      await tester.pumpAndSettle(const Duration(seconds: 3));
    },
  );

  test(
    'autoCrop noOpaquePixels after entering set center mode mid-rotation keeps tool and options isSetCenter in sync',
    () async {
      final rotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(rotate),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      await rotate.started.future;

      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;
      cropAlgorithm.release.complete();
      final status = await cropFuture;

      expect(status, TransformActionStatus.noOpaquePixels);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );

      rotate.release.complete();
      await rotateFuture;

      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'applyTransformCommand failing after resetCanvasWithNewCommands preserves same command and does not reject it',
    () async {
      final failOnceRotate = _FailOnceRotateCommand(
        RotateDirection.rotateRight,
      );
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failOnceRotate),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      final canvasNotifier = container.read(canvasStateProvider.notifier);
      canvasNotifier.clearBackgroundImageAndResetDimensions();

      final manager = container.read(commandManagerProvider);
      manager.undoStack.add(failOnceRotate);
      final rotateFuture = canvasNotifier.applyTransformCommand(
        failOnceRotate,
        clearRedoOnSuccess: true,
      );
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failOnceRotate.started.future;

      final resetFuture = canvasNotifier.resetCanvasWithNewCommands([
        failOnceRotate,
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(canvasNotifier.historyGeneration, 1);
      var appBarUpdates = 0;
      final appBarSub = container.listen(
        appBarProvider,
        (_, __) => appBarUpdates++,
      );
      addTearDown(appBarSub.close);

      failOnceRotate.release.complete();
      await rotateExpect;
      expect(manager.undoStack, [failOnceRotate]);
      expect(appBarUpdates, 0);

      await resetFuture;
      expect(manager.undoStack, [failOnceRotate]);
      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(container.read(canvasStateProvider).isCachingCommand, isFalse);
    },
  );

  test(
    'applyTransformCommand succeeding after resetCanvasWithNewCommands discards stale images without overwriting new state',
    () async {
      final staleCommand = _DelayedImageTransformCommand();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      final canvasNotifier = container.read(canvasStateProvider.notifier);
      canvasNotifier.clearBackgroundImageAndResetDimensions();

      final manager = container.read(commandManagerProvider);
      manager.undoStack.add(staleCommand);
      final staleFuture = canvasNotifier.applyTransformCommand(
        staleCommand,
        clearRedoOnSuccess: true,
      );
      await staleCommand.started.future;

      final newStroke = _FillGraphicCommand(const ui.Color(0xFF112233));
      final resetFuture = canvasNotifier.resetCanvasWithNewCommands([
        newStroke,
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(canvasNotifier.historyGeneration, 1);

      staleCommand.release.complete();
      await staleFuture;
      expect(
        (await staleCommand.createdForeground.future).debugDisposed,
        isTrue,
      );
      expect(
        (await staleCommand.createdBackground.future).debugDisposed,
        isTrue,
      );

      await resetFuture;
      expect(manager.undoStack, [newStroke]);
      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(container.read(canvasStateProvider).isCachingCommand, isFalse);
    },
  );

  test(
    'overlapping autoCrop export failure restores selection when rotation fails first',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final exportCompleter = Completer<void>();
      final exportStarted = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _DelayedThrowingRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
              started: exportStarted,
              release: exportCompleter,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      final cropExpect = expectLater(cropFuture, throwsStateError);
      await exportStarted.future;

      failingRotate.release.complete();
      await rotateExpect;

      exportCompleter.complete();
      await cropExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  test(
    'overlapping autoCrop export failure restores selection when export fails first',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final exportCompleter = Completer<void>();
      final exportStarted = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _DelayedThrowingRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
              started: exportStarted,
              release: exportCompleter,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      final cropExpect = expectLater(cropFuture, throwsStateError);
      await exportStarted.future;

      exportCompleter.complete();
      await cropExpect;

      failingRotate.release.complete();
      await rotateExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  test(
    'overlapping autoCrop export failure resets box when rotation succeeds first',
    () async {
      final rotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final exportCompleter = Completer<void>();
      final exportStarted = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(rotate),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _DelayedThrowingRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
              started: exportStarted,
              release: exportCompleter,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      await rotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      final cropExpect = expectLater(cropFuture, throwsStateError);
      await exportStarted.future;

      rotate.release.complete();
      await rotateFuture;

      exportCompleter.complete();
      await cropExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));
    },
  );

  test(
    'overlapping autoCrop export failure preserves manual box edit made after rotation fails',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final exportCompleter = Completer<void>();
      final exportStarted = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _DelayedThrowingRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
              started: exportStarted,
              release: exportCompleter,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      final cropExpect = expectLater(cropFuture, throwsStateError);
      await exportStarted.future;

      failingRotate.release.complete();
      await rotateExpect;

      tool.setBoxWidth(40);
      tool.setBoxHeight(30);
      final editedRect = tool.transformBox.rect;

      exportCompleter.complete();
      await cropExpect;

      expect(tool.transformBox.rect, editedRect);
    },
  );

  test(
    'overlapping flips that both fail restore original set center mode',
    () async {
      final firstFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final secondFlip = _DelayedFlipCommand(
        FlipDirection.flipVertical,
        shouldFail: true,
      );
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([firstFlip, secondFlip]),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final f1 = optionsNotifier.applyFlip(horizontal: true);
      final f1Expect = expectLater(f1, throwsStateError);
      await firstFlip.started.future;

      final f2 = optionsNotifier.applyFlip(horizontal: false);
      final f2Expect = expectLater(f2, throwsStateError);

      firstFlip.release.complete();
      await f1Expect;
      await secondFlip.started.future;
      secondFlip.release.complete();
      await f2Expect;

      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'overlapping flips keep set center mode disabled when one flip succeeds',
    () async {
      final firstFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final secondFlip = _DelayedFlipCommand(
        FlipDirection.flipVertical,
        shouldFail: false,
      );
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([firstFlip, secondFlip]),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final f1 = optionsNotifier.applyFlip(horizontal: true);
      final f1Expect = expectLater(f1, throwsStateError);
      await firstFlip.started.future;

      final f2 = optionsNotifier.applyFlip(horizontal: false);

      firstFlip.release.complete();
      await f1Expect;
      await secondFlip.started.future;
      secondFlip.release.complete();
      await f2;

      expect(tool.isSetCenter, isFalse);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isFalse,
      );
    },
  );

  test(
    'overlapping flips keep set center mode disabled when first succeeds and second fails',
    () async {
      final firstFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: false,
      );
      final secondFlip = _DelayedFlipCommand(
        FlipDirection.flipVertical,
        shouldFail: true,
      );
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([firstFlip, secondFlip]),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final f1 = optionsNotifier.applyFlip(horizontal: true);
      await firstFlip.started.future;

      final f2 = optionsNotifier.applyFlip(horizontal: false);
      final f2Expect = expectLater(f2, throwsStateError);

      firstFlip.release.complete();
      await f1;
      await secondFlip.started.future;
      secondFlip.release.complete();
      await f2Expect;

      expect(tool.isSetCenter, isFalse);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isFalse,
      );
    },
  );

  test(
    'overlapping autoCrop calls during failing rotation recover selection when second throws first',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final export1Started = Completer<void>();
      final export1Release = Completer<void>();
      final export2Started = Completer<void>();
      final export2Release = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FailingRotateCommandFactory(failingRotate),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _QueuedDelayedThrowingRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
              startedList: [export1Started, export2Started],
              releaseList: [export1Release, export2Release],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;

      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final crop1Future = optionsNotifier.applyAutoCrop();
      final crop1Expect = expectLater(crop1Future, throwsStateError);
      await export1Started.future;

      final crop2Future = optionsNotifier.applyAutoCrop();
      final crop2Expect = expectLater(crop2Future, throwsStateError);
      await export2Started.future;

      export2Release.complete();
      await crop2Expect;

      export1Release.complete();
      await crop1Expect;

      failingRotate.release.complete();
      await rotateExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  test(
    'failed rotation with queued flip restores rect without re-enabling set center mode',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final flip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: false,
      );
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(failingRotate, flip),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);

      failingRotate.release.complete();
      await rotateExpect;
      await flip.started.future;
      flip.release.complete();
      await flipFuture;

      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isFalse);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isFalse,
      );
    },
  );

  test(
    'failed rotation then failed queued flip restores original set center mode',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(failingRotate, failingFlip),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);

      failingRotate.release.complete();
      await rotateExpect;
      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isFalse);

      await failingFlip.started.future;
      failingFlip.release.complete();
      await flipExpect;

      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'failed flip resets mirrored autoCrop bounds to live canvas size',
    () async {
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      const cropBounds = PixelBounds(left: 60, top: 5, right: 89, bottom: 14);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([failingFlip]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);
      await failingFlip.started.future;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(60, 5, 30, 10));

      failingFlip.release.complete();
      await flipExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));
    },
  );

  test('succeeding flip preserves mirrored autoCrop bounds', () async {
    final flip = _DelayedFlipCommand(
      FlipDirection.flipHorizontal,
      shouldFail: false,
    );
    const cropBounds = PixelBounds(left: 60, top: 5, right: 89, bottom: 14);
    final container = ProviderContainer(
      overrides: [
        IDeviceService.sizeProvider.overrideWith(
          (_) async => const ui.Size(100, 50),
        ),
        commandFactoryProvider.overrideWith(
          () =>
              _FailingCommandFactoryNotifier(_QueuedFlipCommandFactory([flip])),
        ),
        transformToolProvider.overrideWith(
          () => _CustomTransformToolNotifier(
            const _FixedCropAlgorithm(cropBounds),
          ),
        ),
        RenderImageForExport.provider.overrideWith(
          (ref) => _StubRenderImageForExport(
            ref,
            ref.watch(graphicFactoryProvider),
            ref.watch(commandManagerProvider),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(IDeviceService.sizeProvider.future);
    container
        .read(canvasStateProvider.notifier)
        .clearBackgroundImageAndResetDimensions();

    final tool = container.read(transformToolProvider);
    tool.resetToCanvas(const ui.Size(100, 50));
    final optionsNotifier = container.read(
      transformToolOptionsStateProvider.notifier,
    );

    final flipFuture = optionsNotifier.applyFlip(horizontal: true);
    await flip.started.future;

    final status = await optionsNotifier.applyAutoCrop();
    expect(status, TransformActionStatus.applied);
    expect(tool.transformBox.rect, const ui.Rect.fromLTWH(60, 5, 30, 10));

    flip.release.complete();
    await flipFuture;

    expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
    expect(tool.transformBox.rect, const ui.Rect.fromLTWH(60, 5, 30, 10));
  });

  test(
    'overlapping flip chain where first fails and second succeeds resets autoCrop bounds',
    () async {
      final firstFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final secondFlip = _DelayedFlipCommand(
        FlipDirection.flipVertical,
        shouldFail: false,
      );
      const cropBounds = PixelBounds(left: 60, top: 5, right: 89, bottom: 14);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([firstFlip, secondFlip]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final f1 = optionsNotifier.applyFlip(horizontal: true);
      final f1Expect = expectLater(f1, throwsStateError);
      await firstFlip.started.future;
      final f2 = optionsNotifier.applyFlip(horizontal: false);

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(60, 5, 30, 10));

      firstFlip.release.complete();
      await f1Expect;
      await secondFlip.started.future;
      secondFlip.release.complete();
      await f2;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));
    },
  );

  test(
    'failed rotation then no-op autoCrop then failed queued flip restores original set center mode',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(failingRotate, failingFlip),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);

      failingRotate.release.complete();
      await rotateExpect;
      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isFalse);

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;
      cropAlgorithm.release.complete();
      expect(await cropFuture, TransformActionStatus.noOpaquePixels);

      await failingFlip.started.future;
      failingFlip.release.complete();
      await flipExpect;

      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'failed rotation while flip pending then in-flight autoCrop then flip fails restores set center mode',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(failingRotate, failingFlip),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);

      failingRotate.release.complete();
      await rotateExpect;
      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isFalse);

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;

      await failingFlip.started.future;
      failingFlip.release.complete();
      await flipExpect;

      cropAlgorithm.release.complete();
      expect(await cropFuture, TransformActionStatus.noOpaquePixels);

      expect(tool.transformBox.rect, originalRect);
      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'flip failure resetting applied autoCrop during pending rotation still resets box when rotation succeeds',
    () async {
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final rotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 60, top: 5, right: 89, bottom: 14);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(rotate, failingFlip),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);
      await failingFlip.started.future;

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(60, 5, 30, 10));

      failingFlip.release.complete();
      await flipExpect;
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));

      await rotate.started.future;
      rotate.release.complete();
      await rotateFuture;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));
    },
  );

  test(
    'set center flip then no-op autoCrop then failed flip restores set center mode',
    () async {
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final cropAlgorithm = _DelayedNullCropAlgorithm();
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([failingFlip]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);
      await failingFlip.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;
      cropAlgorithm.release.complete();
      expect(await cropFuture, TransformActionStatus.noOpaquePixels);

      failingFlip.release.complete();
      await flipExpect;

      expect(tool.isSetCenter, isTrue);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isTrue,
      );
    },
  );

  test(
    'autoCrop applied after earlier flip failure is preserved when remaining queued flip succeeds',
    () async {
      final firstFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final secondFlip = _DelayedFlipCommand(
        FlipDirection.flipVertical,
        shouldFail: false,
      );
      const cropBounds = PixelBounds(left: 10, top: 5, right: 39, bottom: 14);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([firstFlip, secondFlip]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final f1 = optionsNotifier.applyFlip(horizontal: true);
      final f1Expect = expectLater(f1, throwsStateError);
      await firstFlip.started.future;
      final f2 = optionsNotifier.applyFlip(horizontal: false);

      firstFlip.release.complete();
      await f1Expect;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(10, 5, 30, 10));

      await secondFlip.started.future;
      secondFlip.release.complete();
      await f2;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(10, 5, 30, 10));
    },
  );

  test(
    'flip failure resetting applied autoCrop followed by overlapping failing second rotation matches live rotated canvas',
    () async {
      final failingFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final firstRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 60, top: 5, right: 89, bottom: 14);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _FlipAndQueuedRotateCommandFactory(failingFlip, [
                firstRotate,
                secondRotate,
              ]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);
      final flipExpect = expectLater(flipFuture, throwsStateError);
      await failingFlip.started.future;

      final r1 = optionsNotifier.applyRotation(clockwise: true);

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(60, 5, 30, 10));

      failingFlip.release.complete();
      await flipExpect;
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));

      final r2 = optionsNotifier.applyRotation(clockwise: true);
      final r2Expect = expectLater(r2, throwsStateError);

      await firstRotate.started.future;
      firstRotate.release.complete();
      await r1;

      await secondRotate.started.future;
      secondRotate.release.complete();
      await r2Expect;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));
    },
  );

  test(
    'autoCrop returning opaque bounds after pending rotation fails restores pre-rotation selection',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 10, top: 5, right: 29, bottom: 34);
      final cropAlgorithm = _DelayedCropAlgorithm(cropBounds);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([failingRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;

      failingRotate.release.complete();
      await rotateExpect;

      cropAlgorithm.release.complete();
      final status = await cropFuture;

      expect(status, TransformActionStatus.superseded);
      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  test(
    'autoCrop returning opaque bounds after pending resize fails restores pre-resize selection',
    () async {
      final failingResize = _DelayedResizeCommand(50, 25, shouldFail: true);
      const cropBounds = PixelBounds(left: 5, top: 5, right: 24, bottom: 14);
      final cropAlgorithm = _DelayedCropAlgorithm(cropBounds);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _ResizeAndRotateCommandFactory(
                failingResize,
                _FailingRotateCommand(RotateDirection.rotateRight),
              ),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final previousSelection = tool.captureSelection();
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final canvasState = container.read(canvasStateProvider);
      expect(
        tool.applyResize(
          canvasState.size,
          50,
          baseSize: canvasState.effectiveBaseSize,
        ),
        TransformActionStatus.applied,
      );
      final command =
          container.read(commandManagerProvider).undoStack.last
              as TransformCommand;
      final postSelectionVersion = tool.selectionVersion;
      final postBoxMutationVersion = tool.boxMutationVersion;
      final flipSuccessVersionBefore = optionsNotifier.flipSuccessVersion;
      optionsNotifier.beginBoxTransform();

      final resizeFuture = container
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
      final resizeExpect = expectLater(resizeFuture, throwsStateError);
      await failingResize.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;

      failingResize.release.complete();
      await resizeExpect;
      optionsNotifier.rollbackFailedBoxTransform(
        tool,
        previousSelection: previousSelection,
        postSelectionVersion: postSelectionVersion,
        postBoxMutationVersion: postBoxMutationVersion,
        flipSuccessVersionBefore: flipSuccessVersionBefore,
      );

      cropAlgorithm.release.complete();
      final status = await cropFuture;

      expect(status, TransformActionStatus.superseded);
      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, previousSelection.rect);
    },
  );

  test(
    'resize failure followed by queued rotation failure restores pre-resize selection',
    () async {
      final failingResize = _DelayedResizeCommand(50, 25, shouldFail: true);
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _ResizeAndRotateCommandFactory(failingResize, failingRotate),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final previousSelection = tool.captureSelection();
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final canvasState = container.read(canvasStateProvider);
      expect(
        tool.applyResize(
          canvasState.size,
          50,
          baseSize: canvasState.effectiveBaseSize,
        ),
        TransformActionStatus.applied,
      );
      final command =
          container.read(commandManagerProvider).undoStack.last
              as TransformCommand;
      final postSelectionVersion = tool.selectionVersion;
      final postBoxMutationVersion = tool.boxMutationVersion;
      final flipSuccessVersionBefore = optionsNotifier.flipSuccessVersion;
      optionsNotifier.beginBoxTransform();

      final resizeFuture = container
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
      final resizeExpect = expectLater(resizeFuture, throwsStateError);
      await failingResize.started.future;

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);

      failingResize.release.complete();
      await resizeExpect;
      optionsNotifier.rollbackFailedBoxTransform(
        tool,
        previousSelection: previousSelection,
        postSelectionVersion: postSelectionVersion,
        postBoxMutationVersion: postBoxMutationVersion,
        flipSuccessVersionBefore: flipSuccessVersionBefore,
      );

      await failingRotate.started.future;
      failingRotate.release.complete();
      await rotateExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, previousSelection.rect);
    },
  );

  test(
    'resize success followed by queued rotation failure restores resized selection',
    () async {
      final resizeCommand = _DelayedResizeCommand(50, 25, shouldFail: false);
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _ResizeAndRotateCommandFactory(resizeCommand, failingRotate),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      final canvasState = container.read(canvasStateProvider);
      expect(
        tool.applyResize(
          canvasState.size,
          50,
          baseSize: canvasState.effectiveBaseSize,
        ),
        TransformActionStatus.applied,
      );
      final command =
          container.read(commandManagerProvider).undoStack.last
              as TransformCommand;
      optionsNotifier.beginBoxTransform();

      final resizeFuture = container
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
      await resizeCommand.started.future;

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);

      resizeCommand.release.complete();
      await resizeFuture;

      await failingRotate.started.future;
      failingRotate.release.complete();
      await rotateExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 25));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 25));
    },
  );

  test(
    'autoCrop applied after earlier rotation failure is preserved when remaining queued rotation succeeds',
    () async {
      final firstRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final secondRotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      const cropBounds = PixelBounds(left: 10, top: 5, right: 39, bottom: 14);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedRotateCommandFactory([firstRotate, secondRotate]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(
              const _FixedCropAlgorithm(cropBounds),
            ),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final r1 = optionsNotifier.applyRotation(clockwise: true);
      final r1Expect = expectLater(r1, throwsStateError);
      await firstRotate.started.future;
      final r2 = optionsNotifier.applyRotation(clockwise: true);

      firstRotate.release.complete();
      await r1Expect;

      final status = await optionsNotifier.applyAutoCrop();
      expect(status, TransformActionStatus.applied);
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(10, 5, 30, 10));

      await secondRotate.started.future;
      secondRotate.release.complete();
      await r2;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(10, 5, 30, 10));
    },
  );

  test(
    'autoCrop returning opaque bounds after flip chain settles with earlier failure resets to live canvas',
    () async {
      final firstFlip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: true,
      );
      final secondFlip = _DelayedFlipCommand(
        FlipDirection.flipVertical,
        shouldFail: false,
      );
      const cropBounds = PixelBounds(left: 10, top: 5, right: 39, bottom: 14);
      final cropAlgorithm = _DelayedCropAlgorithm(cropBounds);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _QueuedFlipCommandFactory([firstFlip, secondFlip]),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final f1 = optionsNotifier.applyFlip(horizontal: true);
      final f1Expect = expectLater(f1, throwsStateError);
      await firstFlip.started.future;
      final f2 = optionsNotifier.applyFlip(horizontal: false);

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;

      firstFlip.release.complete();
      await f1Expect;
      await secondFlip.started.future;
      secondFlip.release.complete();
      await f2;

      cropAlgorithm.release.complete();
      final status = await cropFuture;

      expect(status, TransformActionStatus.superseded);
      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 100, 50));
    },
  );

  test(
    'resize with set center then flip succeeds then queued rotation fails keeps set center disabled',
    () async {
      final failingResize = _DelayedResizeCommand(50, 25, shouldFail: true);
      final flip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: false,
      );
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _ResizeFlipAndRotateCommandFactory(
                failingResize,
                flip,
                failingRotate,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );
      tool.enterSetCenterMode();
      optionsNotifier.setCenterMode(true);
      final previousSelection = tool.captureSelection();
      final flipSuccessVersionBefore = optionsNotifier.flipSuccessVersion;

      final canvasState = container.read(canvasStateProvider);
      expect(
        tool.applyResize(
          canvasState.size,
          50,
          baseSize: canvasState.effectiveBaseSize,
        ),
        TransformActionStatus.applied,
      );
      final command =
          container.read(commandManagerProvider).undoStack.last
              as TransformCommand;
      final postSelectionVersion = tool.selectionVersion;
      final postBoxMutationVersion = tool.boxMutationVersion;
      optionsNotifier.beginBoxTransform();

      final resizeFuture = container
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
      final resizeExpect = expectLater(resizeFuture, throwsStateError);
      await failingResize.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);

      failingResize.release.complete();
      await resizeExpect;

      await flip.started.future;
      flip.release.complete();
      await flipFuture;

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);

      optionsNotifier.rollbackFailedBoxTransform(
        tool,
        previousSelection: previousSelection,
        postSelectionVersion: postSelectionVersion,
        postBoxMutationVersion: postBoxMutationVersion,
        flipSuccessVersionBefore: flipSuccessVersionBefore,
      );

      await failingRotate.started.future;
      failingRotate.release.complete();
      await rotateExpect;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, previousSelection.rect);
      expect(tool.isSetCenter, isFalse);
      expect(
        container.read(transformToolOptionsStateProvider).isSetCenter,
        isFalse,
      );
    },
  );

  test(
    'queued flip superseding autoCrop before pending rotation fails restores partial selection',
    () async {
      final failingRotate = _FailingRotateCommand(RotateDirection.rotateRight);
      final flip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: false,
      );
      const cropBounds = PixelBounds(left: 10, top: 5, right: 29, bottom: 34);
      final cropAlgorithm = _DelayedCropAlgorithm(cropBounds);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(failingRotate, flip),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final originalRect = tool.transformBox.rect;
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      final rotateExpect = expectLater(rotateFuture, throwsStateError);
      await failingRotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);

      cropAlgorithm.release.complete();
      expect(await cropFuture, TransformActionStatus.superseded);

      failingRotate.release.complete();
      await rotateExpect;
      expect(tool.transformBox.rect, originalRect);

      await flip.started.future;
      flip.release.complete();
      await flipFuture;

      expect(container.read(canvasStateProvider).size, const ui.Size(100, 50));
      expect(tool.transformBox.rect, originalRect);
    },
  );

  test(
    'queued flip superseding autoCrop before pending rotation succeeds resets to rotated canvas',
    () async {
      final rotate = _DelayedRotateCommand(RotateDirection.rotateRight);
      final flip = _DelayedFlipCommand(
        FlipDirection.flipHorizontal,
        shouldFail: false,
      );
      const cropBounds = PixelBounds(left: 10, top: 5, right: 29, bottom: 34);
      final cropAlgorithm = _DelayedCropAlgorithm(cropBounds);
      final container = ProviderContainer(
        overrides: [
          IDeviceService.sizeProvider.overrideWith(
            (_) async => const ui.Size(100, 50),
          ),
          commandFactoryProvider.overrideWith(
            () => _FailingCommandFactoryNotifier(
              _RotateAndFlipCommandFactory(rotate, flip),
            ),
          ),
          transformToolProvider.overrideWith(
            () => _CustomTransformToolNotifier(cropAlgorithm),
          ),
          RenderImageForExport.provider.overrideWith(
            (ref) => _StubRenderImageForExport(
              ref,
              ref.watch(graphicFactoryProvider),
              ref.watch(commandManagerProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(IDeviceService.sizeProvider.future);
      container
          .read(canvasStateProvider.notifier)
          .clearBackgroundImageAndResetDimensions();

      final tool = container.read(transformToolProvider);
      tool.resetToCanvas(const ui.Size(100, 50));
      tool.setBoxWidth(80);
      tool.setBoxHeight(20);
      final optionsNotifier = container.read(
        transformToolOptionsStateProvider.notifier,
      );

      final rotateFuture = optionsNotifier.applyRotation(clockwise: true);
      await rotate.started.future;

      final cropFuture = optionsNotifier.applyAutoCrop();
      await cropAlgorithm.started.future;

      final flipFuture = optionsNotifier.applyFlip(horizontal: true);

      cropAlgorithm.release.complete();
      expect(await cropFuture, TransformActionStatus.superseded);

      rotate.release.complete();
      await rotateFuture;
      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));

      await flip.started.future;
      flip.release.complete();
      await flipFuture;

      expect(container.read(canvasStateProvider).size, const ui.Size(50, 100));
      expect(tool.transformBox.rect, const ui.Rect.fromLTWH(0, 0, 50, 100));
    },
  );
}

class _ResizeFlipAndRotateCommandFactory extends CommandFactory {
  final ResizeCommand resizeCommand;
  final FlipCommand flipCommand;
  final RotateCommand rotateCommand;

  const _ResizeFlipAndRotateCommandFactory(
    this.resizeCommand,
    this.flipCommand,
    this.rotateCommand,
  );

  @override
  ResizeCommand createResizeCommand(int newWidth, int newHeight) =>
      resizeCommand;

  @override
  FlipCommand createFlipCommand(FlipDirection flipDirection) => flipCommand;

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) =>
      rotateCommand;
}

class _DelayedCropAlgorithm extends CropAlgorithm {
  final PixelBounds bounds;
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  _DelayedCropAlgorithm(this.bounds);

  @override
  Future<PixelBounds?> crop(ui.Image? compositeImage) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    return bounds;
  }
}

class _DelayedResizeCommand extends ResizeCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final bool shouldFail;

  _DelayedResizeCommand(
    super.newWidth,
    super.newHeight, {
    required this.shouldFail,
  });

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    if (shouldFail) {
      throw StateError('resize failed');
    }
    return super.apply(source, currentSize);
  }
}

class _ResizeAndRotateCommandFactory extends CommandFactory {
  final ResizeCommand resizeCommand;
  final RotateCommand rotateCommand;

  const _ResizeAndRotateCommandFactory(this.resizeCommand, this.rotateCommand);

  @override
  ResizeCommand createResizeCommand(int newWidth, int newHeight) =>
      resizeCommand;

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) =>
      rotateCommand;
}

class _FlipAndQueuedRotateCommandFactory extends CommandFactory {
  final FlipCommand flipCommand;
  final List<RotateCommand> rotateCommands;
  final List<int> _calls = [];

  _FlipAndQueuedRotateCommandFactory(this.flipCommand, this.rotateCommands);

  @override
  FlipCommand createFlipCommand(FlipDirection flipDirection) => flipCommand;

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) {
    final index = _calls.length;
    _calls.add(1);
    return rotateCommands[index];
  }
}

class _DelayedThrowingRenderImageForExport extends RenderImageForExport {
  final Completer<void> started;
  final Completer<void> release;

  const _DelayedThrowingRenderImageForExport(
    super.ref,
    super.graphicFactory,
    super.commandManager, {
    required this.started,
    required this.release,
  });

  @override
  Future<ui.Image> call({bool keepTransparency = true}) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    throw StateError('export failed');
  }
}

class _QueuedDelayedThrowingRenderImageForExport extends RenderImageForExport {
  final List<Completer<void>> startedList;
  final List<Completer<void>> releaseList;
  final List<int> _calls = [];

  _QueuedDelayedThrowingRenderImageForExport(
    super.ref,
    super.graphicFactory,
    super.commandManager, {
    required this.startedList,
    required this.releaseList,
  });

  @override
  Future<ui.Image> call({bool keepTransparency = true}) async {
    final index = _calls.length;
    _calls.add(1);
    if (!startedList[index].isCompleted) {
      startedList[index].complete();
    }
    await releaseList[index].future;
    throw StateError('export failed $index');
  }
}

class _DelayedFlipCommand extends FlipCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final bool shouldFail;

  _DelayedFlipCommand(super.flipDirection, {required this.shouldFail});

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    if (shouldFail) {
      throw StateError('flip failed');
    }
    return super.apply(source, currentSize);
  }
}

class _QueuedFlipCommandFactory extends CommandFactory {
  final List<FlipCommand> commands;
  final List<int> _calls = [];

  _QueuedFlipCommandFactory(this.commands);

  @override
  FlipCommand createFlipCommand(FlipDirection flipDirection) {
    final index = _calls.length;
    _calls.add(1);
    return commands[index];
  }
}

class _RotateAndFlipCommandFactory extends CommandFactory {
  final RotateCommand rotateCommand;
  final FlipCommand flipCommand;

  const _RotateAndFlipCommandFactory(this.rotateCommand, this.flipCommand);

  @override
  RotateCommand createRotateCommand(RotateDirection rotateDirection) =>
      rotateCommand;

  @override
  FlipCommand createFlipCommand(FlipDirection flipDirection) => flipCommand;
}

class _FailOnceRotateCommand extends RotateCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final List<int> _calls = [];

  _FailOnceRotateCommand(super.rotateDirection);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    _calls.add(1);
    if (_calls.length == 1) {
      if (!started.isCompleted) {
        started.complete();
      }
      await release.future;
      throw StateError('rotate failed once');
    }
    return super.apply(source, currentSize);
  }
}

class _DelayedImageTransformCommand extends TransformCommand {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  final Completer<ui.Image> createdForeground = Completer<ui.Image>();
  final Completer<ui.Image> createdBackground = Completer<ui.Image>();
  final List<int> _calls = [];

  Future<ui.Image> _makeImage(ui.Size size, ui.Color color) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, size.width, size.height),
      ui.Paint()..color = color,
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(size.width.toInt(), size.height.toInt());
    } finally {
      picture.dispose();
    }
  }

  @override
  ui.Size transformSize(ui.Size currentSize) =>
      ui.Size(currentSize.height, currentSize.width);

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    _calls.add(1);
    if (_calls.length == 1) {
      final image = await _makeImage(currentSize, const ui.Color(0xFFFF0000));
      createdForeground.complete(image);
      if (!started.isCompleted) {
        started.complete();
      }
      await release.future;
      return image;
    }
    final image = await _makeImage(currentSize, const ui.Color(0xFF00FF00));
    createdBackground.complete(image);
    return image;
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}
