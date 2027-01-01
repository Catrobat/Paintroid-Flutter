import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager_provider.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/tools/transform_tool_provider.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/tool_options_visibility_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_provider.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:paintroid/ui/shared/icon_svg.dart';
import 'package:paintroid/ui/theme/data/paintroid_theme.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:toast/toast.dart';

class TransformToolOptions extends ConsumerStatefulWidget {
  const TransformToolOptions({super.key});

  @override
  ConsumerState<TransformToolOptions> createState() =>
      _TransformToolOptionsState();
}

class _TransformToolOptionsState extends ConsumerState<TransformToolOptions> {
  late final TextEditingController _widthController;
  late final TextEditingController _heightController;
  late final TextEditingController _percentageController;
  final FocusNode _widthFocus = FocusNode();
  final FocusNode _heightFocus = FocusNode();
  final FocusNode _percentageFocus = FocusNode();
  int _percentageEditVersion = 0;

  void _forceSyncController(TextEditingController controller, String text) {
    if (controller.text != text) {
      controller.text = text;
      controller.selection = TextSelection.collapsed(offset: text.length);
    }
  }

  void _onWidthFocusChanged() {
    if (!_widthFocus.hasFocus && mounted) {
      final widthText = ref
          .read(transformToolOptionsStateProvider)
          .width
          .toString();
      _forceSyncController(_widthController, widthText);
      ref.read(transformToolOptionsStateProvider.notifier).setWidthValid(true);
    }
  }

  void _onHeightFocusChanged() {
    if (!_heightFocus.hasFocus && mounted) {
      final heightText = ref
          .read(transformToolOptionsStateProvider)
          .height
          .toString();
      _forceSyncController(_heightController, heightText);
      ref.read(transformToolOptionsStateProvider.notifier).setHeightValid(true);
    }
  }

  @override
  void initState() {
    super.initState();
    final options = ref.read(transformToolOptionsStateProvider);
    _widthController = TextEditingController(text: options.width.toString());
    _heightController = TextEditingController(text: options.height.toString());
    _percentageController = TextEditingController(
      text: options.resizePercentage.toString(),
    );
    _widthFocus.addListener(_onWidthFocusChanged);
    _heightFocus.addListener(_onHeightFocusChanged);
  }

  @override
  void dispose() {
    _widthFocus.removeListener(_onWidthFocusChanged);
    _heightFocus.removeListener(_onHeightFocusChanged);
    _widthController.dispose();
    _heightController.dispose();
    _percentageController.dispose();
    _widthFocus.dispose();
    _heightFocus.dispose();
    _percentageFocus.dispose();
    super.dispose();
  }

  void _syncController(
    TextEditingController controller,
    FocusNode focusNode,
    String text,
  ) {
    if (!focusNode.hasFocus && controller.text != text) {
      controller.text = text;
      controller.selection = TextSelection.collapsed(offset: text.length);
    }
  }

  void _hideOptionsIfVisible() {
    _widthFocus.unfocus();
    _heightFocus.unfocus();
    _percentageFocus.unfocus();
    if (ref.read(toolOptionsVisibilityStateProvider)) {
      ref.read(toolOptionsVisibilityStateProvider.notifier).toggleVisibility();
    }
  }

  void _showToast(BuildContext context, String message) {
    ToastContext().init(context);
    ToastUtils.showShortToast(message: message);
  }

  Future<void> _onAutoCrop(BuildContext context) async {
    final localizations = AppLocalizations.of(context);
    TransformActionStatus status;
    try {
      status = await ref
          .read(transformToolOptionsStateProvider.notifier)
          .applyAutoCrop();
    } catch (e, st) {
      Logger('TransformToolOptions').severe('Failed to apply auto crop', e, st);
      return;
    }
    if (!context.mounted || status == TransformActionStatus.superseded) return;
    _hideOptionsIfVisible();
    if (status == TransformActionStatus.applied) {
      _showToast(context, localizations.transformInfoText);
    } else {
      _showToast(context, localizations.resizeNothingToResize);
    }
  }

  void _onSetCenter(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    ref.read(transformToolProvider).enterSetCenterMode();
    ref.read(transformToolOptionsStateProvider.notifier).setCenterMode(true);
    ref.read(canvasPainterProvider.notifier).repaint();
    _hideOptionsIfVisible();
    _showToast(context, localizations.setCenterInfoText);
  }

  Future<void> _onApplyResize(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final localizations = AppLocalizations.of(context);
    final canvasState = ref.read(canvasStateProvider);
    if (canvasState.isCachingCommand ||
        ref.read(toolBoxStateProvider.notifier).isHistoryTransitionInProgress) {
      return;
    }
    final percentage = int.tryParse(_percentageController.text.trim());
    if (percentage == null || percentage < 1 || percentage > 100) {
      _showToast(context, localizations.resizeCannotResizeToThisSize);
      return;
    }
    final optionsNotifier = ref.read(
      transformToolOptionsStateProvider.notifier,
    );
    optionsNotifier.setResizePercentage(percentage);
    final tool = ref.read(transformToolProvider);
    final previousSelection = tool.captureSelection();
    final status = tool.applyResize(
      canvasState.size,
      percentage,
      baseSize: canvasState.effectiveBaseSize,
    );
    if (status == TransformActionStatus.invalidResizeSize) {
      _showToast(context, localizations.resizeCannotResizeToThisSize);
      return;
    }
    if (status == TransformActionStatus.nothingToResize) {
      _showToast(context, localizations.resizeNothingToResize);
      return;
    }
    final command =
        ref.read(commandManagerProvider).undoStack.last as TransformCommand;
    final postSelectionVersion = tool.selectionVersion;
    final postBoxMutationVersion = tool.boxMutationVersion;
    final flipSuccessVersionBefore = optionsNotifier.flipSuccessVersion;
    optionsNotifier.beginBoxTransform();
    final previousPercentageText = _percentageController.text;
    final percentageVersion = _percentageEditVersion;
    optionsNotifier
      ..setResizePercentage(100)
      ..setCenterMode(false);
    _percentageController.text = '100';
    _percentageController.selection = const TextSelection.collapsed(offset: 3);
    try {
      await ref
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
    } catch (e, st) {
      final restored = optionsNotifier.rollbackFailedBoxTransform(
        tool,
        previousSelection: previousSelection,
        postSelectionVersion: postSelectionVersion,
        postBoxMutationVersion: postBoxMutationVersion,
        flipSuccessVersionBefore: flipSuccessVersionBefore,
      );
      if (restored && mounted) {
        ref.read(canvasPainterProvider.notifier).repaint();
      }
      if (mounted && _percentageEditVersion == percentageVersion) {
        optionsNotifier.setResizePercentage(percentage);
        _percentageController.text = previousPercentageText;
        _percentageController.selection = TextSelection.collapsed(
          offset: previousPercentageText.length,
        );
      }
      Logger(
        'TransformToolOptions',
      ).severe('Failed to apply resize command', e, st);
      return;
    }
    if (!mounted) return;
    ref.read(appBarProvider.notifier).update();
    ref.read(canvasPainterProvider.notifier).repaint();
    _hideOptionsIfVisible();
  }

  Future<void> _onRotate({required bool clockwise}) async {
    try {
      await ref
          .read(transformToolOptionsStateProvider.notifier)
          .applyRotation(clockwise: clockwise);
    } catch (e, st) {
      Logger(
        'TransformToolOptions',
      ).severe('Failed to apply rotate command', e, st);
    }
  }

  Future<void> _onFlip({required bool horizontal}) async {
    try {
      await ref
          .read(transformToolOptionsStateProvider.notifier)
          .applyFlip(horizontal: horizontal);
    } catch (e, st) {
      Logger(
        'TransformToolOptions',
      ).severe('Failed to apply flip command', e, st);
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = PaintroidTheme.of(context);
    final options = ref.watch(transformToolOptionsStateProvider);
    final optionsNotifier = ref.read(
      transformToolOptionsStateProvider.notifier,
    );
    final tool = ref.read(transformToolProvider);

    ref.listen<int>(
      transformToolOptionsStateProvider.select(
        (s) => s.maxResolutionWarningSignal,
      ),
      (_, __) =>
          _showToast(context, localizations.resizeMaxImageResolutionReached),
    );

    ref.listen<int>(
      transformToolOptionsStateProvider.select((s) => s.boxSyncSignal),
      (_, __) {
        _widthFocus.unfocus();
        _heightFocus.unfocus();
        final current = ref.read(transformToolOptionsStateProvider);
        _forceSyncController(_widthController, current.width.toString());
        _forceSyncController(_heightController, current.height.toString());
      },
    );

    _syncController(_widthController, _widthFocus, options.width.toString());
    _syncController(_heightController, _heightFocus, options.height.toString());
    _syncController(
      _percentageController,
      _percentageFocus,
      options.resizePercentage.toString(),
    );

    final screenCap = MediaQuery.of(context).size.height * 0.45;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = math.min(constraints.maxHeight, screenCap);
        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Material(
                color: theme.surfaceColor,
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SectionHeader(
                        title: localizations.transformToolAutoCropText,
                        color: theme.onSurfaceColor,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _DimensionField(
                              fieldKey: const Key('transform_width_input'),
                              label: localizations.transformWidthText,
                              suffix: localizations.pixel,
                              controller: _widthController,
                              focusNode: _widthFocus,
                              onChanged: (value) {
                                final parsed = int.tryParse(value);
                                final accepted =
                                    parsed != null &&
                                    parsed > 0 &&
                                    tool.setBoxWidth(parsed.toDouble());
                                optionsNotifier.setWidthValid(accepted);
                                if (accepted) {
                                  ref
                                      .read(canvasPainterProvider.notifier)
                                      .repaint();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _DimensionField(
                              fieldKey: const Key('transform_height_input'),
                              label: localizations.transformHeightText,
                              suffix: localizations.pixel,
                              controller: _heightController,
                              focusNode: _heightFocus,
                              onChanged: (value) {
                                final parsed = int.tryParse(value);
                                final accepted =
                                    parsed != null &&
                                    parsed > 0 &&
                                    tool.setBoxHeight(parsed.toDouble());
                                optionsNotifier.setHeightValid(accepted);
                                if (accepted) {
                                  ref
                                      .read(canvasPainterProvider.notifier)
                                      .repaint();
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            key: const Key('transform_auto_crop_btn'),
                            onPressed: () => _onAutoCrop(context),
                            icon: IconSvg(
                              path: 'assets/svg/ic_auto_crop.svg',
                              width: 20,
                              height: 20,
                              color: theme.primaryColor,
                            ),
                            label: Text(localizations.transformAutoCropText),
                          ),
                          TextButton.icon(
                            key: const Key('transform_set_center_btn'),
                            onPressed: () => _onSetCenter(context),
                            icon: Icon(
                              Icons.center_focus_strong,
                              size: 20,
                              color: theme.primaryColor,
                            ),
                            label: Text(localizations.transformSetCenterText),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _SectionHeader(
                        title: localizations.transformToolResizeText,
                        color: theme.onSurfaceColor,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Slider(
                              key: const Key('transform_resize_slider'),
                              min: 1,
                              max: 100,
                              value: options.resizePercentage.toDouble(),
                              onChanged: (value) {
                                _percentageEditVersion++;
                                _percentageFocus.unfocus();
                                final parsed = value.round().clamp(1, 100);
                                optionsNotifier.setResizePercentage(parsed);
                              },
                            ),
                          ),
                          SizedBox(
                            width: 64,
                            child: TextField(
                              key: const Key(
                                'transform_resize_percentage_input',
                              ),
                              controller: _percentageController,
                              focusNode: _percentageFocus,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 6,
                                ),
                                suffixText: '%',
                              ),
                              onChanged: (value) {
                                _percentageEditVersion++;
                                final parsed = int.tryParse(value);
                                if (parsed != null && parsed > 0) {
                                  optionsNotifier.setResizePercentage(
                                    parsed.clamp(1, 100),
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            key: const Key('transform_apply_resize_btn'),
                            onPressed: () => _onApplyResize(context),
                            child: Text(localizations.buttonApply),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _SectionHeader(
                        title: localizations.buttonTransform,
                        color: theme.onSurfaceColor,
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            key: const Key('transform_rotate_left_btn'),
                            tooltip: localizations.transformToolRotateLeft,
                            onPressed: () => _onRotate(clockwise: false),
                            icon: IconSvg(
                              path: 'assets/svg/ic_rotate_left.svg',
                              width: 24,
                              height: 24,
                              color: theme.onSurfaceColor,
                            ),
                          ),
                          IconButton(
                            key: const Key('transform_rotate_right_btn'),
                            tooltip: localizations.transformToolRotateRight,
                            onPressed: () => _onRotate(clockwise: true),
                            icon: IconSvg(
                              path: 'assets/svg/ic_rotate_right.svg',
                              width: 24,
                              height: 24,
                              color: theme.onSurfaceColor,
                            ),
                          ),
                          IconButton(
                            key: const Key('transform_flip_vertical_btn'),
                            tooltip: localizations.transformToolFlipVertical,
                            onPressed: () => _onFlip(horizontal: false),
                            icon: IconSvg(
                              path: 'assets/svg/ic_flip_vertical.svg',
                              width: 24,
                              height: 24,
                              color: theme.onSurfaceColor,
                            ),
                          ),
                          IconButton(
                            key: const Key('transform_flip_horizontal_btn'),
                            tooltip: localizations.transformToolFlipHorizontal,
                            onPressed: () => _onFlip(horizontal: true),
                            icon: IconSvg(
                              path: 'assets/svg/ic_flip_horizontal.svg',
                              width: 24,
                              height: 24,
                              color: theme.onSurfaceColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Color color;

  const _SectionHeader({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        const Divider(),
      ],
    );
  }
}

class _DimensionField extends StatelessWidget {
  final Key fieldKey;
  final String label;
  final String suffix;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  const _DimensionField({
    required this.fieldKey,
    required this.label,
    required this.suffix,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textAlign: TextAlign.end,
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        suffixText: suffix,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      onChanged: onChanged,
    );
  }
}
