import 'dart:ui';

import 'package:paintroid/core/commands/command_factory/command_factory_provider.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/helper/transform_box.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'transform_tool_provider.g.dart';

@Riverpod(keepAlive: true)
class TransformToolProvider extends _$TransformToolProvider {
  bool _disposed = false;

  @override
  TransformTool build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    final canvasSize = ref.read(canvasStateProvider).size;
    final safeSize = canvasSize.width > 0 && canvasSize.height > 0
        ? canvasSize
        : const Size(1, 1);
    return TransformTool(
      commandManager: ref.watch(commandManagerProvider),
      commandFactory: ref.watch(commandFactoryProvider),
      type: ToolType.TRANSFORM,
      transformBox: TransformBox(
        rect: Rect.fromLTWH(0, 0, safeSize.width, safeSize.height),
        maxResolution: TransformTool.computeMaxResolution(safeSize),
      ),
      onBoxChanged: (width, height) {
        if (_disposed) return;
        ref
            .read(transformToolOptionsStateProvider.notifier)
            .setDimensions(width, height);
      },
      onExternalBoxChanged: () {
        if (_disposed) return;
        ref.read(transformToolOptionsStateProvider.notifier).notifyBoxSynced();
      },
      onMaxResolutionReached: () {
        if (_disposed) return;
        ref
            .read(transformToolOptionsStateProvider.notifier)
            .notifyMaxResolutionReached();
      },
    );
  }
}
