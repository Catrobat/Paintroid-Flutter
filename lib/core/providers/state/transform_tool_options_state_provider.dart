import 'dart:ui' as ui;

import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/render_image_for_export.dart';
import 'package:paintroid/core/providers/object/tools/transform_tool_provider.dart';
import 'package:paintroid/core/providers/state/app_bar_provider.dart';
import 'package:paintroid/core/providers/state/canvas_state_data.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/transform_tool_options_state_data.dart';
import 'package:paintroid/core/tools/implementation/transform_tool.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'transform_tool_options_state_provider.g.dart';

@Riverpod(keepAlive: true)
class TransformToolOptionsStateProvider
    extends _$TransformToolOptionsStateProvider {
  bool _disposed = false;
  int _activeAutoCropCount = 0;
  int _activeRotationCount = 0;
  int _activeFlipCount = 0;
  int _flipChainId = 0;
  bool _flipChainHasSuccess = false;
  int _transformFailureVersion = 0;
  bool? _flipBaselineIsSetCenter;
  int? _flipBaselineSelectionVersion;
  int? _flipBaselineBoxMutationVersion;
  int _flipSuccessVersion = 0;
  int? _appliedAutoCropDuringFlipBoxVersion;
  int? _appliedAutoCropDuringFlipFailureVersion;
  int? _flipResetDuringRotationBoxVersion;
  bool _pendingCenterRestoreFromFailedOp = false;
  int? _pendingCenterRestoreSelectionVersion;
  int? _pendingCenterRestoreBoxMutationVersion;
  int _rotationChainId = 0;
  int? _deferredRotationResetBoxVersion;
  int? _deferredRotationRollbackBoxVersion;
  TransformSelectionSnapshot? _deferredRotationRollbackSelection;
  int? _deferredRotationRollbackFlipSuccessVersion;
  int? _appliedAutoCropDuringRotationBoxVersion;
  int? _appliedAutoCropDuringRotationFailureVersion;
  int? _noOpAutoCropSelectionVersion;
  TransformSelectionSnapshot? _rotationRollbackSelection;
  int? _rotationRollbackBoxVersion;

  int get flipSuccessVersion => _flipSuccessVersion;

  @override
  TransformToolOptionsStateData build() {
    _disposed = false;
    _activeAutoCropCount = 0;
    _activeRotationCount = 0;
    _activeFlipCount = 0;
    _flipChainId = 0;
    _flipChainHasSuccess = false;
    _transformFailureVersion = 0;
    _flipBaselineIsSetCenter = null;
    _flipBaselineSelectionVersion = null;
    _flipBaselineBoxMutationVersion = null;
    _flipSuccessVersion = 0;
    _appliedAutoCropDuringFlipBoxVersion = null;
    _appliedAutoCropDuringFlipFailureVersion = null;
    _flipResetDuringRotationBoxVersion = null;
    _pendingCenterRestoreFromFailedOp = false;
    _pendingCenterRestoreSelectionVersion = null;
    _pendingCenterRestoreBoxMutationVersion = null;
    _rotationChainId = 0;
    _deferredRotationResetBoxVersion = null;
    _deferredRotationRollbackBoxVersion = null;
    _deferredRotationRollbackSelection = null;
    _deferredRotationRollbackFlipSuccessVersion = null;
    _appliedAutoCropDuringRotationBoxVersion = null;
    _appliedAutoCropDuringRotationFailureVersion = null;
    _noOpAutoCropSelectionVersion = null;
    _rotationRollbackSelection = null;
    _rotationRollbackBoxVersion = null;
    ref.onDispose(() => _disposed = true);
    return const TransformToolOptionsStateData();
  }

  TransformSelectionSnapshot _swapSelectionSnapshot(
    TransformSelectionSnapshot snapshot,
  ) {
    final swappedRect = ui.Rect.fromLTWH(
      0,
      0,
      snapshot.rect.height,
      snapshot.rect.width,
    );
    return TransformSelectionSnapshot(
      rect: swappedRect,
      isSetCenter: false,
      setCenterPoint: swappedRect.center,
      maxResolution: snapshot.maxResolution,
    );
  }

  void setDimensions(int width, int height) {
    if (_disposed) return;
    state = state.copyWith(
      width: width,
      height: height,
      isWidthValid: true,
      isHeightValid: true,
    );
  }

  void setWidthValid(bool isValid) {
    if (state.isWidthValid != isValid) {
      state = state.copyWith(isWidthValid: isValid);
    }
  }

  void setHeightValid(bool isValid) {
    if (state.isHeightValid != isValid) {
      state = state.copyWith(isHeightValid: isValid);
    }
  }

  void setResizePercentage(int percentage) {
    state = state.copyWith(resizePercentage: percentage.clamp(1, 100));
  }

  void setCenterMode(bool isSetCenter) {
    if (_disposed) return;
    state = state.copyWith(isSetCenter: isSetCenter);
  }

  void notifyBoxSynced() {
    if (_disposed) return;
    state = state.copyWith(boxSyncSignal: state.boxSyncSignal + 1);
  }

  void _clearDeferredAndNoOp() {
    _deferredRotationRollbackBoxVersion = null;
    _deferredRotationRollbackSelection = null;
    _deferredRotationRollbackFlipSuccessVersion = null;
    _deferredRotationResetBoxVersion = null;
    _noOpAutoCropSelectionVersion = null;
  }

  void beginBoxTransform() {
    _clearDeferredAndNoOp();
    _pendingCenterRestoreFromFailedOp = false;
    _pendingCenterRestoreSelectionVersion = null;
    _pendingCenterRestoreBoxMutationVersion = null;
  }

  void _restoreSelectionWithFlipGuard(
    TransformTool tool,
    TransformSelectionSnapshot snapshot, {
    required int flipSuccessVersionBefore,
  }) {
    final flipSucceeded = _flipSuccessVersion != flipSuccessVersionBefore;
    final flipPending = !flipSucceeded && _activeFlipCount > 0;
    final target = snapshot.isSetCenter && (flipSucceeded || flipPending)
        ? TransformSelectionSnapshot(
            rect: snapshot.rect,
            isSetCenter: false,
            setCenterPoint: snapshot.setCenterPoint,
            maxResolution: snapshot.maxResolution,
          )
        : snapshot;
    tool.restoreSelection(target);
    if (snapshot.isSetCenter && flipPending) {
      _pendingCenterRestoreFromFailedOp = true;
      _pendingCenterRestoreSelectionVersion = tool.selectionVersion;
      _pendingCenterRestoreBoxMutationVersion = tool.boxMutationVersion;
    } else if (snapshot.isSetCenter && flipSucceeded) {
      _pendingCenterRestoreFromFailedOp = false;
      _pendingCenterRestoreSelectionVersion = null;
      _pendingCenterRestoreBoxMutationVersion = null;
    }
    setCenterMode(target.isSetCenter);
  }

  bool rollbackFailedBoxTransform(
    TransformTool tool, {
    required TransformSelectionSnapshot previousSelection,
    required int postSelectionVersion,
    required int postBoxMutationVersion,
    required int flipSuccessVersionBefore,
  }) {
    _transformFailureVersion++;
    final noOpVersion = _noOpAutoCropSelectionVersion;
    final shouldRollbackAfterNoOp =
        noOpVersion != null &&
        tool.isSelectionCurrent(noOpVersion) &&
        tool.isBoxMutationCurrent(postBoxMutationVersion);
    if (tool.isSelectionCurrent(postSelectionVersion) ||
        shouldRollbackAfterNoOp) {
      _clearDeferredAndNoOp();
      if (_disposed) return false;
      _restoreSelectionWithFlipGuard(
        tool,
        previousSelection,
        flipSuccessVersionBefore: flipSuccessVersionBefore,
      );
      return true;
    }
    if (_activeRotationCount > 0 &&
        _rotationRollbackSelection != null &&
        _rotationRollbackBoxVersion != null &&
        tool.isBoxMutationCurrent(_rotationRollbackBoxVersion!)) {
      _rotationRollbackSelection =
          previousSelection.isSetCenter &&
              _flipSuccessVersion != flipSuccessVersionBefore
          ? TransformSelectionSnapshot(
              rect: previousSelection.rect,
              isSetCenter: false,
              setCenterPoint: previousSelection.setCenterPoint,
              maxResolution: previousSelection.maxResolution,
            )
          : previousSelection;
      return false;
    }
    if (_activeAutoCropCount > 0 &&
        tool.isBoxMutationCurrent(postBoxMutationVersion)) {
      _deferredRotationRollbackSelection = previousSelection;
      _deferredRotationRollbackBoxVersion = postBoxMutationVersion;
      _deferredRotationRollbackFlipSuccessVersion = flipSuccessVersionBefore;
    }
    return false;
  }

  bool _reconcileDeferredRotation(TransformTool tool) {
    final deferredRollbackVersion = _deferredRotationRollbackBoxVersion;
    final deferredRollbackSelection = _deferredRotationRollbackSelection;
    final deferredRollbackFlipVersion =
        _deferredRotationRollbackFlipSuccessVersion;
    final deferredVersion = _deferredRotationResetBoxVersion;
    _deferredRotationRollbackBoxVersion = null;
    _deferredRotationRollbackSelection = null;
    _deferredRotationRollbackFlipSuccessVersion = null;
    _deferredRotationResetBoxVersion = null;
    if (_disposed) return false;
    if (deferredRollbackVersion != null &&
        deferredRollbackSelection != null &&
        tool.isBoxMutationCurrent(deferredRollbackVersion)) {
      _restoreSelectionWithFlipGuard(
        tool,
        deferredRollbackSelection,
        flipSuccessVersionBefore:
            deferredRollbackFlipVersion ?? _flipSuccessVersion,
      );
      ref.read(canvasPainterProvider.notifier).repaint();
      return true;
    }
    if (deferredVersion != null && tool.isBoxMutationCurrent(deferredVersion)) {
      final canvasState = ref.read(canvasStateProvider);
      tool.resetToCanvas(
        canvasState.size,
        baseSize: canvasState.effectiveBaseSize,
      );
      setCenterMode(false);
      ref.read(canvasPainterProvider.notifier).repaint();
      return true;
    }
    return false;
  }

  Future<TransformActionStatus> applyAutoCrop() async {
    final tool = ref.read(transformToolProvider);
    final token = tool.beginAsyncOperation();
    final autoCropSelectionVersion = tool.selectionVersion;
    final transformFailureVersionBeforeExport = _transformFailureVersion;
    var handledBoxMutation = false;
    _activeAutoCropCount++;
    try {
      final snapshot = await ref
          .read(RenderImageForExport.provider)
          .call(keepTransparency: true);
      final boxMutationVersionBeforeCrop = tool.boxMutationVersion;
      TransformActionStatus status;
      try {
        if (_disposed || !tool.isOperationCurrent(token)) {
          return TransformActionStatus.superseded;
        }
        status = await tool.autoCrop(snapshot, expectedToken: token);
      } finally {
        snapshot.dispose();
      }
      if (_disposed || status == TransformActionStatus.superseded) {
        return status;
      }
      if (status == TransformActionStatus.noOpaquePixels) {
        if (_reconcileDeferredRotation(tool)) {
          handledBoxMutation = true;
          return status;
        }
        setCenterMode(tool.isSetCenter);
      } else if (status == TransformActionStatus.applied) {
        handledBoxMutation = true;
        final transformFailedDuringAutoCrop =
            _transformFailureVersion != transformFailureVersionBeforeExport;
        if (transformFailedDuringAutoCrop) {
          final deferredRollbackVersion = _deferredRotationRollbackBoxVersion;
          final deferredRollbackSelection = _deferredRotationRollbackSelection;
          final deferredRollbackFlipVersion =
              _deferredRotationRollbackFlipSuccessVersion;
          final deferredResetVersion = _deferredRotationResetBoxVersion;
          _clearDeferredAndNoOp();
          if (deferredRollbackSelection != null &&
              deferredRollbackVersion == boxMutationVersionBeforeCrop) {
            _restoreSelectionWithFlipGuard(
              tool,
              deferredRollbackSelection,
              flipSuccessVersionBefore:
                  deferredRollbackFlipVersion ?? _flipSuccessVersion,
            );
          } else if (deferredResetVersion == boxMutationVersionBeforeCrop) {
            final canvasState = ref.read(canvasStateProvider);
            tool.resetToCanvas(
              canvasState.size,
              baseSize: canvasState.effectiveBaseSize,
            );
            setCenterMode(false);
          } else {
            final canvasState = ref.read(canvasStateProvider);
            tool.resetToCanvas(
              canvasState.size,
              baseSize: canvasState.effectiveBaseSize,
            );
            if (_activeRotationCount > 0) {
              _appliedAutoCropDuringRotationBoxVersion = null;
              _appliedAutoCropDuringRotationFailureVersion = null;
              _flipResetDuringRotationBoxVersion = tool.boxMutationVersion;
            }
            setCenterMode(false);
          }
          ref.read(canvasPainterProvider.notifier).repaint();
          return TransformActionStatus.superseded;
        }
        _clearDeferredAndNoOp();
        if (_activeRotationCount > 0) {
          _appliedAutoCropDuringRotationBoxVersion = tool.boxMutationVersion;
          _appliedAutoCropDuringRotationFailureVersion =
              transformFailureVersionBeforeExport;
        }
        if (_activeFlipCount > 0) {
          _appliedAutoCropDuringFlipBoxVersion = tool.boxMutationVersion;
          _appliedAutoCropDuringFlipFailureVersion =
              transformFailureVersionBeforeExport;
        }
        setCenterMode(false);
      } else {
        setCenterMode(tool.isSetCenter);
      }
      ref.read(canvasPainterProvider.notifier).repaint();
      return status;
    } finally {
      _activeAutoCropCount--;
      if (_activeAutoCropCount == 0) {
        final hasDeferred =
            _deferredRotationRollbackBoxVersion != null ||
            _deferredRotationResetBoxVersion != null;
        if (hasDeferred) {
          if (_reconcileDeferredRotation(tool)) {
            handledBoxMutation = true;
          }
        } else {
          _deferredRotationRollbackBoxVersion = null;
          _deferredRotationRollbackSelection = null;
          _deferredRotationRollbackFlipSuccessVersion = null;
          _deferredRotationResetBoxVersion = null;
        }
      }
      if (!handledBoxMutation &&
          !_disposed &&
          tool.isSelectionCurrent(autoCropSelectionVersion)) {
        _noOpAutoCropSelectionVersion = autoCropSelectionVersion;
      }
    }
  }

  Future<void> applyFlip({required bool horizontal}) async {
    if (ref.read(toolBoxStateProvider.notifier).isHistoryTransitionInProgress) {
      return;
    }
    final tool = ref.read(transformToolProvider);
    final currentSelectionVersion = tool.selectionVersion;
    final currentBoxMutationVersion = tool.boxMutationVersion;
    final isContinuingFlipChain =
        _activeFlipCount > 0 &&
        _flipBaselineSelectionVersion == currentSelectionVersion;
    final baselineCenter = tool.isSetCenter;
    final command = horizontal ? tool.flipHorizontal() : tool.flipVertical();
    if (!isContinuingFlipChain) {
      _flipChainId++;
      _flipChainHasSuccess = false;
      _flipBaselineIsSetCenter = baselineCenter;
      _flipBaselineSelectionVersion = currentSelectionVersion;
      _flipBaselineBoxMutationVersion = currentBoxMutationVersion;
    }
    final chainId = _flipChainId;
    setCenterMode(false);
    _activeFlipCount++;
    var succeeded = false;
    try {
      await ref
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
      succeeded = true;
      _flipSuccessVersion++;
      _pendingCenterRestoreFromFailedOp = false;
      _pendingCenterRestoreSelectionVersion = null;
      _pendingCenterRestoreBoxMutationVersion = null;
      if (chainId == _flipChainId) {
        _flipChainHasSuccess = true;
      }
    } catch (_) {
      _transformFailureVersion++;
      rethrow;
    } finally {
      _activeFlipCount--;
      if (_activeFlipCount == 0) {
        final appliedFlipCropVersion = _appliedAutoCropDuringFlipBoxVersion;
        final appliedFlipCropFailureVersion =
            _appliedAutoCropDuringFlipFailureVersion;
        final flipFailedSinceCrop =
            appliedFlipCropFailureVersion != null &&
            _transformFailureVersion != appliedFlipCropFailureVersion;
        final pendingCenter = _pendingCenterRestoreFromFailedOp;
        final pendingCenterSelV = _pendingCenterRestoreSelectionVersion;
        final pendingCenterBoxMutV = _pendingCenterRestoreBoxMutationVersion;
        final sameChain = chainId == _flipChainId;
        final chainBaselineCenter = _flipBaselineIsSetCenter;
        final chainBaselineSelV = _flipBaselineSelectionVersion;
        final chainBaselineBoxMutV = _flipBaselineBoxMutationVersion;
        final chainSucceeded = _flipChainHasSuccess;
        _appliedAutoCropDuringFlipBoxVersion = null;
        _appliedAutoCropDuringFlipFailureVersion = null;
        _pendingCenterRestoreFromFailedOp = false;
        _pendingCenterRestoreSelectionVersion = null;
        _pendingCenterRestoreBoxMutationVersion = null;
        if (sameChain) {
          _flipBaselineIsSetCenter = null;
          _flipBaselineSelectionVersion = null;
          _flipBaselineBoxMutationVersion = null;
          _flipChainHasSuccess = false;
        }
        if (!_disposed &&
            flipFailedSinceCrop &&
            appliedFlipCropVersion != null &&
            tool.isBoxMutationCurrent(appliedFlipCropVersion)) {
          final canvasState = ref.read(canvasStateProvider);
          tool.resetToCanvas(
            canvasState.size,
            baseSize: canvasState.effectiveBaseSize,
          );
          if (_activeRotationCount > 0) {
            _appliedAutoCropDuringRotationBoxVersion = null;
            _appliedAutoCropDuringRotationFailureVersion = null;
            _flipResetDuringRotationBoxVersion = tool.boxMutationVersion;
          }
          setCenterMode(false);
          ref.read(canvasPainterProvider.notifier).repaint();
        } else if (!_disposed && !succeeded) {
          final noOpVersion = _noOpAutoCropSelectionVersion;
          final pendingMatchesNoOp =
              noOpVersion != null &&
              pendingCenterBoxMutV != null &&
              tool.isSelectionCurrent(noOpVersion) &&
              tool.isBoxMutationCurrent(pendingCenterBoxMutV);
          final chainMatchesNoOp =
              noOpVersion != null &&
              chainBaselineBoxMutV != null &&
              tool.isSelectionCurrent(noOpVersion) &&
              tool.isBoxMutationCurrent(chainBaselineBoxMutV);
          final restoreFromPending =
              pendingCenter &&
              pendingCenterSelV != null &&
              (tool.isSelectionCurrent(pendingCenterSelV) ||
                  pendingMatchesNoOp);
          final restoreFromChain =
              sameChain &&
              !chainSucceeded &&
              chainBaselineCenter == true &&
              chainBaselineSelV != null &&
              (tool.isSelectionCurrent(chainBaselineSelV) || chainMatchesNoOp);
          final deferBoxVersion = pendingCenter && pendingCenterBoxMutV != null
              ? pendingCenterBoxMutV
              : (sameChain && !chainSucceeded && chainBaselineCenter == true
                    ? chainBaselineBoxMutV
                    : null);
          if (restoreFromPending || restoreFromChain) {
            tool.isSetCenter = true;
            setCenterMode(true);
            ref.read(canvasPainterProvider.notifier).repaint();
          } else if (_activeAutoCropCount > 0 &&
              deferBoxVersion != null &&
              tool.isBoxMutationCurrent(deferBoxVersion)) {
            final snap = tool.captureSelection();
            _deferredRotationRollbackSelection = TransformSelectionSnapshot(
              rect: snap.rect,
              isSetCenter: true,
              setCenterPoint: snap.setCenterPoint,
              maxResolution: snap.maxResolution,
            );
            _deferredRotationRollbackBoxVersion = deferBoxVersion;
            _deferredRotationRollbackFlipSuccessVersion = _flipSuccessVersion;
          }
        }
      }
    }
    if (_disposed) return;
    ref.read(appBarProvider.notifier).update();
    ref.read(canvasPainterProvider.notifier).repaint();
  }

  Future<void> applyRotation({required bool clockwise}) async {
    if (ref.read(toolBoxStateProvider.notifier).isHistoryTransitionInProgress) {
      return;
    }
    final tool = ref.read(transformToolProvider);
    final continuesFromAppliedCrop =
        _activeRotationCount > 0 &&
        _appliedAutoCropDuringRotationBoxVersion != null &&
        tool.isBoxMutationCurrent(_appliedAutoCropDuringRotationBoxVersion!);
    final continuesFromFlipReset =
        _activeRotationCount > 0 &&
        _flipResetDuringRotationBoxVersion != null &&
        tool.isBoxMutationCurrent(_flipResetDuringRotationBoxVersion!);
    final continuesFromRotationBox =
        _activeRotationCount > 0 &&
        _rotationRollbackSelection != null &&
        _rotationRollbackBoxVersion != null &&
        tool.isBoxMutationCurrent(_rotationRollbackBoxVersion!);
    final isContinuingChain =
        continuesFromAppliedCrop ||
        continuesFromFlipReset ||
        continuesFromRotationBox;
    if (!isContinuingChain) {
      _rotationChainId++;
      _appliedAutoCropDuringRotationBoxVersion = null;
      _appliedAutoCropDuringRotationFailureVersion = null;
      _flipResetDuringRotationBoxVersion = null;
    }
    final chainId = _rotationChainId;
    final rollbackSelection = continuesFromRotationBox
        ? _rotationRollbackSelection!
        : tool.captureSelection();
    final command = clockwise ? tool.rotateRight() : tool.rotateLeft();
    final postSelectionVersion = tool.selectionVersion;
    final postBoxMutationVersion = tool.boxMutationVersion;
    final flipSuccessVersionBefore = _flipSuccessVersion;
    if (continuesFromAppliedCrop) {
      _appliedAutoCropDuringRotationBoxVersion = postBoxMutationVersion;
      _rotationRollbackSelection = null;
      _rotationRollbackBoxVersion = null;
    } else if (continuesFromFlipReset) {
      _flipResetDuringRotationBoxVersion = postBoxMutationVersion;
      _rotationRollbackSelection = null;
      _rotationRollbackBoxVersion = null;
    } else {
      _rotationRollbackSelection = rollbackSelection;
      _rotationRollbackBoxVersion = postBoxMutationVersion;
    }
    _deferredRotationRollbackBoxVersion = null;
    _deferredRotationRollbackSelection = null;
    _deferredRotationRollbackFlipSuccessVersion = null;
    _deferredRotationResetBoxVersion = null;
    _noOpAutoCropSelectionVersion = null;
    int? appliedCropBoxVersionOnSuccess;
    int? flipResetBoxVersionOnSuccess;
    var rotationFailedSinceCropOnSuccess = false;
    setCenterMode(false);
    _activeRotationCount++;
    try {
      await ref
          .read(canvasStateProvider.notifier)
          .applyTransformCommand(command, clearRedoOnSuccess: true);
    } catch (_) {
      _transformFailureVersion++;
      final restoreTarget =
          chainId == _rotationChainId &&
              _rotationRollbackSelection != null &&
              _rotationRollbackBoxVersion != null &&
              tool.isBoxMutationCurrent(_rotationRollbackBoxVersion!)
          ? _rotationRollbackSelection!
          : rollbackSelection;
      final noOpVersion = _noOpAutoCropSelectionVersion;
      final shouldRollbackAfterNoOp =
          noOpVersion != null &&
          tool.isSelectionCurrent(noOpVersion) &&
          tool.isBoxMutationCurrent(postBoxMutationVersion);
      final appliedCropBoxVersion = _appliedAutoCropDuringRotationBoxVersion;
      final flipResetBoxVersion = _flipResetDuringRotationBoxVersion;
      final shouldResetAfterAppliedCrop =
          _activeRotationCount == 1 &&
          ((appliedCropBoxVersion != null &&
                  tool.isBoxMutationCurrent(appliedCropBoxVersion)) ||
              (flipResetBoxVersion != null &&
                  tool.isBoxMutationCurrent(flipResetBoxVersion)));
      if (shouldResetAfterAppliedCrop) {
        _appliedAutoCropDuringRotationBoxVersion = null;
        _appliedAutoCropDuringRotationFailureVersion = null;
        _flipResetDuringRotationBoxVersion = null;
        _deferredRotationRollbackBoxVersion = null;
        _deferredRotationRollbackSelection = null;
        _deferredRotationRollbackFlipSuccessVersion = null;
        _deferredRotationResetBoxVersion = null;
        _noOpAutoCropSelectionVersion = null;
        if (chainId == _rotationChainId) {
          _rotationRollbackSelection = null;
          _rotationRollbackBoxVersion = null;
        }
        if (!_disposed) {
          final canvasState = ref.read(canvasStateProvider);
          tool.resetToCanvas(
            canvasState.size,
            baseSize: canvasState.effectiveBaseSize,
          );
          setCenterMode(false);
          ref.read(canvasPainterProvider.notifier).repaint();
        }
      } else if (tool.isSelectionCurrent(postSelectionVersion) ||
          shouldRollbackAfterNoOp) {
        if (shouldRollbackAfterNoOp) {
          _deferredRotationResetBoxVersion = null;
          _noOpAutoCropSelectionVersion = null;
        }
        _deferredRotationRollbackBoxVersion = null;
        _deferredRotationRollbackSelection = null;
        _deferredRotationRollbackFlipSuccessVersion = null;
        if (chainId == _rotationChainId) {
          _rotationRollbackSelection = null;
          _rotationRollbackBoxVersion = null;
        }
        if (!_disposed) {
          _restoreSelectionWithFlipGuard(
            tool,
            restoreTarget,
            flipSuccessVersionBefore: flipSuccessVersionBefore,
          );
          ref.read(canvasPainterProvider.notifier).repaint();
        }
      } else if (_activeAutoCropCount > 0 &&
          tool.isBoxMutationCurrent(postBoxMutationVersion)) {
        _deferredRotationRollbackSelection = restoreTarget;
        _deferredRotationRollbackBoxVersion = postBoxMutationVersion;
        _deferredRotationRollbackFlipSuccessVersion = flipSuccessVersionBefore;
      }
      rethrow;
    } finally {
      _activeRotationCount--;
      if (_activeRotationCount == 0) {
        appliedCropBoxVersionOnSuccess =
            _appliedAutoCropDuringRotationBoxVersion;
        final appliedCropFailureVersionOnSuccess =
            _appliedAutoCropDuringRotationFailureVersion;
        flipResetBoxVersionOnSuccess = _flipResetDuringRotationBoxVersion;
        rotationFailedSinceCropOnSuccess =
            appliedCropFailureVersionOnSuccess != null &&
            _transformFailureVersion != appliedCropFailureVersionOnSuccess;
        _rotationRollbackSelection = null;
        _rotationRollbackBoxVersion = null;
        _appliedAutoCropDuringRotationBoxVersion = null;
        _appliedAutoCropDuringRotationFailureVersion = null;
        _flipResetDuringRotationBoxVersion = null;
      }
    }
    if (_activeRotationCount > 0 &&
        chainId == _rotationChainId &&
        _rotationRollbackSelection != null &&
        _rotationRollbackBoxVersion != null &&
        tool.isBoxMutationCurrent(_rotationRollbackBoxVersion!)) {
      _rotationRollbackSelection = _swapSelectionSnapshot(
        _rotationRollbackSelection!,
      );
    }
    if (_disposed) return;
    final noOpVersion = _noOpAutoCropSelectionVersion;
    final shouldResetAfterNoOp =
        noOpVersion != null &&
        tool.isSelectionCurrent(noOpVersion) &&
        tool.isBoxMutationCurrent(postBoxMutationVersion);
    final shouldResetAfterFailedCrop =
        _activeRotationCount == 0 &&
        rotationFailedSinceCropOnSuccess &&
        appliedCropBoxVersionOnSuccess != null &&
        tool.isBoxMutationCurrent(appliedCropBoxVersionOnSuccess);
    final shouldResetAfterFailedFlip =
        _activeRotationCount == 0 &&
        flipResetBoxVersionOnSuccess != null &&
        tool.isBoxMutationCurrent(flipResetBoxVersionOnSuccess);
    if (tool.isSelectionCurrent(postSelectionVersion) ||
        shouldResetAfterNoOp ||
        shouldResetAfterFailedCrop ||
        shouldResetAfterFailedFlip) {
      _deferredRotationResetBoxVersion = null;
      _noOpAutoCropSelectionVersion = null;
      final canvasState = ref.read(canvasStateProvider);
      tool.resetToCanvas(
        canvasState.size,
        baseSize: canvasState.effectiveBaseSize,
      );
    } else if (_activeAutoCropCount > 0 &&
        tool.isBoxMutationCurrent(postBoxMutationVersion)) {
      _deferredRotationResetBoxVersion = postBoxMutationVersion;
    }
    ref.read(appBarProvider.notifier).update();
    ref.read(canvasPainterProvider.notifier).repaint();
  }

  void notifyMaxResolutionReached() {
    if (_disposed) return;
    state = state.copyWith(
      maxResolutionWarningSignal: state.maxResolutionWarningSignal + 1,
    );
  }
}
