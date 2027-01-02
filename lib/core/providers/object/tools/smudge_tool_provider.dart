import 'package:paintroid/core/commands/command_factory/command_factory_provider.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory_provider.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/object/tools/smudge_tool_options_state_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'smudge_tool_provider.g.dart';

@riverpod
class SmudgeToolProvider extends _$SmudgeToolProvider {
  @override
  SmudgeTool build() {
    return SmudgeTool(
      type: ToolType.SMUDGE,
      commandManager: ref.watch(commandManagerProvider),
      commandFactory: ref.watch(commandFactoryProvider),
      graphicFactory: ref.watch(graphicFactoryProvider),
      canvasStateProvider: ref.watch(canvasStateProvider.notifier),
      optionsStateProvider: ref.watch(smudgeToolOptionsStateProvider.notifier),
    );
  }
}
