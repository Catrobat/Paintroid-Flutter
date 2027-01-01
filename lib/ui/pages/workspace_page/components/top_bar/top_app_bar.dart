import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/paint_provider.dart';
import 'package:paintroid/core/providers/state/tool_options_visibility_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/implementation/import_tool.dart';
import 'package:paintroid/core/tools/line_tool/line_tool.dart';
import 'package:paintroid/core/tools/implementation/text_tool.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:paintroid/core/tools/tool.dart';
import 'package:paintroid/ui/pages/workspace_page/components/top_bar/overflow_menu.dart';
import 'package:paintroid/ui/shared/action_button.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:paintroid/ui/utils/top_bar_action_data.dart';
import 'package:toast/toast.dart';

class TopAppBar extends ConsumerWidget implements PreferredSizeWidget {
  final String title;

  const TopAppBar({super.key, required this.title});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  void Function()? _onUndo(
    BuildContext context,
    Tool currentTool,
    CommandManager commandManager,
    WidgetRef ref,
  ) {
    if (commandManager.undoStack.isNotEmpty) {
      return () async {
        try {
          await ref.read(toolBoxStateProvider.notifier).undoAndRebuild();
        } catch (e, st) {
          Logger('TopAppBar').severe('Failed to undo canvas command', e, st);
        }
      };
    }
    return null;
  }

  void Function()? _onRedo(
    BuildContext context,
    Tool currentTool,
    CommandManager commandManager,
    WidgetRef ref,
  ) {
    if (commandManager.redoStack.isNotEmpty) {
      return () async {
        try {
          await ref.read(toolBoxStateProvider.notifier).redoAndRebuild();
        } catch (e, st) {
          Logger('TopAppBar').severe('Failed to redo canvas command', e, st);
        }
      };
    }
    return null;
  }

  void Function()? _onCheckmark(
    BuildContext context,
    Tool currentTool,
    WidgetRef ref,
  ) {
    final isLineTool =
        currentTool is LineTool && currentTool.vertexStack.isNotEmpty;
    final isShapeTool = currentTool.type == ToolType.SHAPES;
    final isTextTool = currentTool is TextTool;
    final isImportTool = currentTool is ImportTool &&
        currentTool.importedImage != null;
    final isTransformTool = currentTool is TransformTool;
    if (isTransformTool) {
      return () async {
        final localizations = AppLocalizations.of(context);
        if (currentTool.isSetCenter) {
          final token = currentTool.beginAsyncOperation();
          TransformActionStatus status;
          try {
            final snapshot = await ref
                .read(RenderImageForExport.provider)
                .call(keepTransparency: true);
            try {
              if (!context.mounted ||
                  !currentTool.isOperationCurrent(token) ||
                  !identical(
                    ref.read(toolBoxStateProvider).currentTool,
                    currentTool,
                  )) {
                return;
              }
              status = await currentTool.applySetCenter(
                snapshot,
                expectedToken: token,
              );
            } finally {
              snapshot.dispose();
            }
          } catch (e, st) {
            Logger('TopAppBar').severe('Failed to apply set center', e, st);
            return;
          }
          if (!context.mounted ||
              status == TransformActionStatus.superseded ||
              !identical(
                ref.read(toolBoxStateProvider).currentTool,
                currentTool,
              )) {
            return;
          }
          ref
              .read(transformToolOptionsStateProvider.notifier)
              .setCenterMode(false);
          ref.read(canvasPainterProvider.notifier).repaint();
          if (ref.read(toolOptionsVisibilityStateProvider)) {
            ref
                .read(toolOptionsVisibilityStateProvider.notifier)
                .toggleVisibility();
          }
          ToastContext().init(context);
          ToastUtils.showShortToast(
            message: switch (status) {
              TransformActionStatus.applied => localizations.transformInfoText,
              TransformActionStatus.maxResolutionReached =>
                localizations.resizeMaxImageResolutionReached,
              _ => localizations.resizeNothingToResize,
            },
          );
          return;
        }
        final canvasState = ref.read(canvasStateProvider);
        if (canvasState.isCachingCommand ||
            ref
                .read(toolBoxStateProvider.notifier)
                .isHistoryTransitionInProgress) {
          return;
        }
        final options = ref.read(transformToolOptionsStateProvider);
        if (!options.isWidthValid || !options.isHeightValid) {
          ToastContext().init(context);
          ToastUtils.showShortToast(
            message: localizations.resizeCannotResizeToThisSize,
          );
          return;
        }
        final previousSelection = currentTool.captureSelection();
        final status = currentTool.applyCrop(
          canvasState.size,
          baseSize: canvasState.effectiveBaseSize,
        );
        if (status == TransformActionStatus.maxResolutionReached) {
          ToastContext().init(context);
          ToastUtils.showShortToast(
            message: localizations.resizeMaxImageResolutionReached,
          );
          return;
        }
        if (status == TransformActionStatus.nothingToResize) {
          ToastContext().init(context);
          ToastUtils.showShortToast(
            message: localizations.resizeNothingToResize,
          );
          return;
        }
        final command =
            ref.read(commandManagerProvider).undoStack.last as TransformCommand;
        final optionsNotifier = ref.read(
          transformToolOptionsStateProvider.notifier,
        );
        final postSelectionVersion = currentTool.selectionVersion;
        final postBoxMutationVersion = currentTool.boxMutationVersion;
        final flipSuccessVersionBefore = optionsNotifier.flipSuccessVersion;
        optionsNotifier.beginBoxTransform();
        try {
          await ref
              .read(canvasStateProvider.notifier)
              .applyTransformCommand(command, clearRedoOnSuccess: true);
        } catch (e, st) {
          final restored = optionsNotifier.rollbackFailedBoxTransform(
            currentTool,
            previousSelection: previousSelection,
            postSelectionVersion: postSelectionVersion,
            postBoxMutationVersion: postBoxMutationVersion,
            flipSuccessVersionBefore: flipSuccessVersionBefore,
          );
          if (restored && context.mounted) {
            ref.read(canvasPainterProvider.notifier).repaint();
          }
          Logger('TopAppBar').severe('Failed to apply crop command', e, st);
          return;
        }
        if (!context.mounted) return;
        ref.read(appBarProvider.notifier).update();
        ref.read(canvasPainterProvider.notifier).repaint();
      };
    }
    if (isLineTool || isShapeTool || isTextTool || isImportTool) {
      return () async {
        await currentTool.onCheckmark(ref.read(paintProvider));
        ref.read(appBarProvider.notifier).update();
        ref
            .read(canvasStateProvider.notifier)
            .resetCanvasWithExistingCommands();
      };
    }
    return null;
  }

  void Function()? _onPlus(Tool currentTool) {
    if (currentTool is LineTool && currentTool.vertexStack.isNotEmpty) {
      return () {
        currentTool.onPlus();
      };
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTool = ref.watch(toolBoxStateProvider).currentTool;
    final commandManager = ref.read(commandManagerProvider);
    ref.watch(appBarProvider);

    return AppBar(
      title: Text(title),
      centerTitle: false,
      actions: [
        if (currentTool.hasAddFunctionality)
          ActionButton(
            onPressed: _onPlus(currentTool),
            icon: TopBarActionData.PLUS.iconData,
            valueKey: TopBarActionData.PLUS.name,
          ),
        if (currentTool.hasFinalizeFunctionality)
          ActionButton(
            onPressed: _onCheckmark(context, currentTool, ref),
            icon: TopBarActionData.CHECKMARK.iconData,
            valueKey: TopBarActionData.CHECKMARK.name,
          ),
        ActionButton(
          onPressed: _onUndo(context, currentTool, commandManager, ref),
          icon: TopBarActionData.UNDO.iconData,
          valueKey: TopBarActionData.UNDO.name,
        ),
        ActionButton(
          onPressed: _onRedo(context, currentTool, commandManager, ref),
          icon: TopBarActionData.REDO.iconData,
          valueKey: TopBarActionData.REDO.name,
        ),
        const OverflowMenu(),
      ],
    );
  }
}
