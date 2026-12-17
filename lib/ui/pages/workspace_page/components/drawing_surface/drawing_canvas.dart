import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/providers/object/canvas_painter_provider.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/core/tools/implementation/smudge_tool.dart';
import 'package:paintroid/ui/pages/workspace_page/components/drawing_surface/canvas_painter.dart';
import 'package:paintroid/ui/pages/workspace_page/components/drawing_surface/magnifier_glass.dart';

class DrawingCanvas extends ConsumerStatefulWidget {
  const DrawingCanvas({super.key});

  @override
  ConsumerState<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends ConsumerState<DrawingCanvas> {
  late final _toolBoxStateNotifier = ref.read(toolBoxStateProvider.notifier);
  late final _canvasStateNotifier = ref.read(canvasStateProvider.notifier);

  final _canvasPainterKey = GlobalKey(debugLabel: 'CanvasPainter');
  final _transformationController = TransformationController();
  final _focalPointNotifier = ValueNotifier<Offset>(Offset.zero);
  var _pointersOnScreen = 0;
  var _isZooming = false;
  var _wasZooming = false;
  Offset _lastPointerUpPosition = Offset.zero;

  void _resetCanvasScale({bool fitToScreen = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = context.findRenderObject() as RenderBox;
        final widgetCenterOffset = Alignment.center.alongSize(box.size);
        final scale = fitToScreen ? 1.0 : 0.85;
        final scaledMatrix = _transformationController.value.clone()
          ..setEntry(0, 0, scale)
          ..setEntry(1, 1, scale);
        _transformationController.value = scaledMatrix;
        final scaleAdjustedCenterOffset =
            _transformationController.toScene(widgetCenterOffset) -
                widgetCenterOffset;
        final centeredMatrix = _transformationController.value.clone()
          ..translateByDouble(
              scaleAdjustedCenterOffset.dx, scaleAdjustedCenterOffset.dy,0.0,1.0);
        _transformationController.value = centeredMatrix;
      });

  Future<void> _onPointerDown(PointerDownEvent _) async {
    _pointersOnScreen++;
    if (_pointersOnScreen >= 2) {
      _isZooming = true;
      await _toolBoxStateNotifier.didSwitchToZooming();
    }
  }

  Future<void> _onPointerUp(PointerUpEvent event) async {
    _pointersOnScreen--;
    _lastPointerUpPosition = event.position;
    if (_isZooming && _pointersOnScreen == 0) {
      _wasZooming = true;
      _isZooming = false;
    }

    if (_pointersOnScreen == 0 &&
        ref.read(toolBoxStateProvider).currentTool.type == ToolType.PIPETTE) {
      await _toolBoxStateNotifier.didTapUp(_globalToCanvas(_lastPointerUpPosition));
    }
  }

  Offset _globalToCanvas(Offset global) {
    final canvasBox =
        _canvasPainterKey.currentContext!.findRenderObject() as RenderBox;
    return canvasBox.globalToLocal(global);
  }

  Future<void> _onInteractionStart(ScaleStartDetails details) async {
    if (!_isZooming) {
      if (details.pointerCount == 1) {
        _focalPointNotifier.value = details.localFocalPoint;
        await _toolBoxStateNotifier.didTapDown(_globalToCanvas(details.focalPoint));
      }
    }
  }

  Future<void> _onInteractionUpdate(ScaleUpdateDetails details) async {
    if (!_isZooming) {
      if (details.pointerCount == 1) {
        _focalPointNotifier.value = details.localFocalPoint;
        await _toolBoxStateNotifier.didDrag(_globalToCanvas(details.focalPoint));
        ref.read(canvasPainterProvider.notifier).repaint();
      }
    }
  }

  Future<void> _onInteractionEnd(ScaleEndDetails details) async {
    if (_wasZooming) {
      _wasZooming = false;
      return;
    }
    if (!_isZooming) {
      final canvasPainterNotifier = ref.read(canvasPainterProvider.notifier);
      final canvasStateNotifier = _canvasStateNotifier;
      await _toolBoxStateNotifier.didTapUp(
        _globalToCanvas(_lastPointerUpPosition),
        afterUp: (currentTool) async {
          canvasPainterNotifier.repaint();
          if (currentTool is SmudgeTool &&
              !currentTool.didAddCommandInLastStroke) {
            return;
          }
          switch (currentTool.type) {
            case ToolType.LINE:
              await canvasStateNotifier.resetCanvasWithExistingCommands();
              break;
            default:
              await canvasStateNotifier.updateCachedImage();
              break;
          }
        },
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _resetCanvasScale();
  }

  @override
  void dispose() {
    _focalPointNotifier.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DrawingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resetCanvasScale();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      workspaceStateProvider.select((state) => state.isFullscreen),
      (wasFullscreen, isFullscreen) {
        _resetCanvasScale(fitToScreen: isFullscreen);
      },
    );
    ref.listen<int>(
      canvasStateProvider.select((state) => state.resetViewSignal),
      (_, __) => _resetCanvasScale(),
    );
    return Listener(
      onPointerDown: (event) async {
        await _onPointerDown(event);
        if (!_isZooming &&
            ref.read(toolBoxStateProvider).currentTool.type ==
                ToolType.PIPETTE) {
          _focalPointNotifier.value = event.localPosition;
          await _toolBoxStateNotifier.didTapDown(_globalToCanvas(event.position));
        }
      },
      onPointerMove: (event) async {
        if (!_isZooming &&
            ref.read(toolBoxStateProvider).currentTool.type ==
                ToolType.PIPETTE) {
          _focalPointNotifier.value = event.localPosition;
          await _toolBoxStateNotifier.didDrag(_globalToCanvas(event.position));
          ref.read(canvasPainterProvider.notifier).repaint();
        }
      },
      onPointerUp: _onPointerUp,
      child: MagnifierGlass(
        focalPointNotifier: _focalPointNotifier,
        child: InteractiveViewer(
          clipBehavior: Clip.none,
          transformationController: _transformationController,
          minScale: 0.2,
          maxScale: 100,
          boundaryMargin: const EdgeInsets.all(double.infinity),
          interactionEndFrictionCoefficient: double.minPositive,
          panEnabled:
              ref.watch(toolBoxStateProvider).currentTool.type == ToolType.HAND,
          onInteractionStart: (details) async {
            if (ref.read(toolBoxStateProvider).currentTool.type !=
                ToolType.PIPETTE) {
              await _onInteractionStart(details);
            }
          },
          onInteractionUpdate: (details) async {
            if (ref.read(toolBoxStateProvider).currentTool.type !=
                ToolType.PIPETTE) {
              await _onInteractionUpdate(details);
            }
          },
          onInteractionEnd: (details) async {
            if (ref.read(toolBoxStateProvider).currentTool.type !=
                ToolType.PIPETTE) {
              await _onInteractionEnd(details);
            }
          },
          child: Center(
            child: ref.watch(IDeviceService.sizeProvider).map(
                  data: (_) => FittedBox(
                    fit: BoxFit.contain,
                    child: CanvasPainter(key: _canvasPainterKey),
                  ),
                  error: (_) => Container(),
                  loading: (_) => Container(),
                ),
          ),
        ),
      ),
    );
  }
}
