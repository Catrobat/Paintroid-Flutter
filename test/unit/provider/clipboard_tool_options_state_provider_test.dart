import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_factory/command_factory_provider.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/delete_region_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/graphic_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/clipboard_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/object/tools/clipboard_tool_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/tools/bounding_box.dart';
import 'package:paintroid/core/tools/implementation/clipboard_tool.dart';

class _FakeClipboardTool extends ClipboardTool {
  int copyCalls = 0;
  int pasteCalls = 0;
  int clearCalls = 0;
  bool copySucceeds = true;
  ui.Image? imageToStore;

  _FakeClipboardTool({
    required super.commandManager,
    required super.commandFactory,
  }) : super(
         boundingBox: BoundingBox.fromRect(
           const ui.Rect.fromLTWH(0, 0, 50, 50),
         ),
         type: ToolType.CLIPBOARD,
       );

  @override
  Future<void> copy(ui.Image fullCanvasImage) async {
    copyCalls++;
    copiedImageData = copySucceeds ? imageToStore : null;
  }

  @override
  Future<void> paste(ui.Paint paint) async {
    pasteCalls++;
  }

  @override
  void clearClipboard() {
    clearCalls++;
    super.clearClipboard();
  }
}

class _FakeCommandManager extends Fake implements CommandManager {
  final List<GraphicCommand> addedCommands = [];

  @override
  void addGraphicCommand(GraphicCommand command) {
    addedCommands.add(command);
  }
}

class _FakeCommandFactoryProvider extends CommandFactoryProvider {
  @override
  CommandFactory build() => const CommandFactory();
}

class _FakeCommandManagerProvider extends CommandManagerProvider {
  final CommandManager _manager;

  _FakeCommandManagerProvider(this._manager);

  @override
  CommandManager build() => _manager;
}

class _FakeClipboardToolProvider extends ClipboardToolProvider {
  final ClipboardTool _tool;

  _FakeClipboardToolProvider(this._tool);

  @override
  ClipboardTool build() => _tool;
}

class _FakeCanvasPainterProvider extends CanvasPainterProvider {
  final void Function() _onRepaint;

  _FakeCanvasPainterProvider(this._onRepaint);

  @override
  CanvasPainterProvider build() => this;

  @override
  void repaint() {
    _onRepaint();
  }
}

class _FakeCanvasStateProvider extends CanvasStateProvider {
  final CommandManager _commandManager;
  final void Function() _onCacheUpdate;

  _FakeCanvasStateProvider(this._commandManager, this._onCacheUpdate);

  @override
  CanvasStateData build() => CanvasStateData(
    size: const ui.Size(100, 100),
    commandManager: _commandManager,
    graphicFactory: const GraphicFactory(),
  );

  @override
  Future<void> updateCachedImage() async {
    _onCacheUpdate();
  }
}

Future<ui.Image> _createImage() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(const ui.Rect.fromLTWH(0, 0, 2, 2), ui.Paint());
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(2, 2);
  } finally {
    picture.dispose();
  }
}

void main() {
  group('ClipboardToolOptionsStateProvider', () {
    late ui.Image canvasImage;
    late ui.Image copiedImage;
    late _FakeCommandManager commandManager;
    late _FakeClipboardTool clipboardTool;
    late int repaintCalls;
    late int cacheUpdateCalls;
    late ProviderContainer container;

    List<bool> listenToState() {
      final notifications = <bool>[];
      final sub = container.listen<bool>(
        clipboardToolOptionsStateProvider,
        (_, next) => notifications.add(next),
      );
      addTearDown(sub.close);
      return notifications;
    }

    setUp(() async {
      canvasImage = await _createImage();
      copiedImage = await _createImage();
      commandManager = _FakeCommandManager();
      clipboardTool = _FakeClipboardTool(
        commandManager: commandManager,
        commandFactory: const CommandFactory(),
      )..imageToStore = copiedImage;
      repaintCalls = 0;
      cacheUpdateCalls = 0;
      container = ProviderContainer(
        overrides: [
          commandFactoryProvider.overrideWith(_FakeCommandFactoryProvider.new),
          commandManagerProvider.overrideWith(
            () => _FakeCommandManagerProvider(commandManager),
          ),
          clipboardToolProvider.overrideWith(
            () => _FakeClipboardToolProvider(clipboardTool),
          ),
          canvasPainterProvider.overrideWith(
            () => _FakeCanvasPainterProvider(() => repaintCalls++),
          ),
          canvasStateProvider.overrideWith(
            () => _FakeCanvasStateProvider(
              commandManager,
              () => cacheUpdateCalls++,
            ),
          ),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      canvasImage.dispose();
      copiedImage.dispose();
    });

    test('builds false when clipboard is empty', () {
      expect(container.read(clipboardToolOptionsStateProvider), isFalse);
    });

    test('builds true when clipboard already has copied content', () {
      clipboardTool.copiedImageData = copiedImage;
      expect(container.read(clipboardToolOptionsStateProvider), isTrue);
    });

    test(
      'performCopy updates bool state, suppresses duplicate notifications, and repaints',
      () async {
        final notifications = listenToState();
        final notifier = container.read(
          clipboardToolOptionsStateProvider.notifier,
        );

        await notifier.performCopy(canvasImage);
        await notifier.performCopy(canvasImage);
        expect(clipboardTool.copyCalls, 2);
        expect(container.read(clipboardToolOptionsStateProvider), isTrue);
        expect(notifications, [true]);
        expect(repaintCalls, 2);
        expect(cacheUpdateCalls, 0);

        clipboardTool.copySucceeds = false;
        await notifier.performCopy(canvasImage);
        expect(container.read(clipboardToolOptionsStateProvider), isFalse);
        expect(notifications, [true, false]);
        expect(repaintCalls, 3);
      },
    );

    test(
      'performPaste pastes and updates cache only when content exists',
      () async {
        final notifications = listenToState();
        final notifier = container.read(
          clipboardToolOptionsStateProvider.notifier,
        );

        await notifier.performPaste(ui.Paint());
        expect(clipboardTool.pasteCalls, 0);
        expect(repaintCalls, 0);
        expect(cacheUpdateCalls, 0);
        expect(notifications, isEmpty);

        clipboardTool.copiedImageData = copiedImage;
        await notifier.performPaste(ui.Paint());
        expect(clipboardTool.pasteCalls, 1);
        expect(repaintCalls, 1);
        expect(cacheUpdateCalls, 1);
        expect(notifications, isEmpty);
      },
    );

    test(
      'performCut adds DeleteRegionCommand only when copy succeeds',
      () async {
        final notifications = listenToState();
        final notifier = container.read(
          clipboardToolOptionsStateProvider.notifier,
        );

        await notifier.performCut(canvasImage);
        expect(clipboardTool.copyCalls, 1);
        expect(container.read(clipboardToolOptionsStateProvider), isTrue);
        final command = commandManager.addedCommands.single;
        expect(command, isA<DeleteRegionCommand>());
        expect(
          (command as DeleteRegionCommand).region,
          const ui.Rect.fromLTWH(0, 0, 50, 50),
        );
        expect(notifications, [true]);
        expect(repaintCalls, 1);
        expect(cacheUpdateCalls, 1);

        clipboardTool.copySucceeds = false;
        await notifier.performCut(canvasImage);
        expect(clipboardTool.copyCalls, 2);
        expect(container.read(clipboardToolOptionsStateProvider), isFalse);
        expect(commandManager.addedCommands.length, 1);
        expect(notifications, [true, false]);
        expect(repaintCalls, 2);
        expect(cacheUpdateCalls, 2);
      },
    );

    test(
      'clearClipboard clears tool state, resets bool state, and repaints',
      () {
        clipboardTool.copiedImageData = copiedImage;
        final notifications = listenToState();
        final notifier = container.read(
          clipboardToolOptionsStateProvider.notifier,
        );
        expect(container.read(clipboardToolOptionsStateProvider), isTrue);

        notifier.clearClipboard();
        notifier.clearClipboard();

        expect(clipboardTool.clearCalls, 2);
        expect(clipboardTool.copiedImageData, isNull);
        expect(container.read(clipboardToolOptionsStateProvider), isFalse);
        expect(notifications, [false]);
        expect(repaintCalls, 2);
      },
    );
  });
}
