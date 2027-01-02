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

class _BufferedStroke {
  final Offset downPoint;
  final List<Offset> dragPoints = [];
  Offset? upPoint;

  _BufferedStroke(this.downPoint);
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
  bool _isCachingInProgress = false;
  bool _isBufferingStroke = false;
  bool _hasDispatchedActiveStroke = false;
  final List<_BufferedStroke> _bufferedStrokes = [];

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

  void _onPointerDown(PointerDownEvent _) {
    _pointersOnScreen++;
    if (_pointersOnScreen >= 2) {
      _isZooming = true;
      _clearBufferedStroke();
      if (_hasDispatchedActiveStroke) {
        _hasDispatchedActiveStroke = false;
        _toolBoxStateNotifier.didSwitchToZooming();
      }
    }
  }

  void _clearBufferedStroke() {
    _isBufferingStroke = false;
    _bufferedStrokes.clear();
  }

  void _trackCacheUpdate(Future<void> cacheFuture) {
    if (_isCachingInProgress) return;
    _isCachingInProgress = true;
    cacheFuture.whenComplete(() {
      if (!mounted) return;
      _isCachingInProgress = false;
      while (_bufferedStrokes.isNotEmpty && !_isCachingInProgress) {
        final nextStroke = _bufferedStrokes.removeAt(0);
        _hasDispatchedActiveStroke = true;
        _toolBoxStateNotifier.didTapDown(nextStroke.downPoint);
        for (final dragPoint in nextStroke.dragPoints) {
          _toolBoxStateNotifier.didDrag(dragPoint);
        }
        ref.read(canvasPainterProvider.notifier).repaint();

        if (nextStroke.upPoint != null) {
          _finalizeStroke(nextStroke.upPoint!);
        } else {
          _isBufferingStroke = false;
          break;
        }
      }
      if (_bufferedStrokes.isEmpty && !_isCachingInProgress) {
        _isBufferingStroke = false;
      }
    });
  }

  void _finalizeStroke(Offset canvasUpPoint) {
    _hasDispatchedActiveStroke = false;
    _toolBoxStateNotifier.didTapUp(canvasUpPoint);
    ref.read(canvasPainterProvider.notifier).repaint();
    final currentTool = ref.read(toolBoxStateProvider).currentTool;
    switch (currentTool.type) {
      case ToolType.LINE:
        _trackCacheUpdate(_canvasStateNotifier.resetCanvasWithExistingCommands());
        break;
      case ToolType.SMUDGE:
        if ((currentTool as SmudgeTool).consumeHasActiveStroke()) {
          _trackCacheUpdate(_canvasStateNotifier.updateCachedImage());
        }
        break;
      default:
        _trackCacheUpdate(_canvasStateNotifier.updateCachedImage());
        break;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _pointersOnScreen--;
    _lastPointerUpPosition = event.position;
    if (_isZooming && _pointersOnScreen == 0) {
      _wasZooming = true;
      _isZooming = false;
    }

    if (_pointersOnScreen == 0 &&
        ref.read(toolBoxStateProvider).currentTool.type == ToolType.PIPETTE) {
      _hasDispatchedActiveStroke = false;
      _toolBoxStateNotifier.didTapUp(_globalToCanvas(_lastPointerUpPosition));
    }
  }

  Offset _globalToCanvas(Offset global) {
    final canvasBox =
        _canvasPainterKey.currentContext!.findRenderObject() as RenderBox;
    return canvasBox.globalToLocal(global);
  }

  void _onInteractionStart(ScaleStartDetails details) {
    if (!_isZooming) {
      if (details.pointerCount == 1) {
        _focalPointNotifier.value = details.localFocalPoint;
        final canvasPoint = _globalToCanvas(details.focalPoint);
        if (_isCachingInProgress ||
            ref.read(canvasStateProvider).isCachingCommand) {
          _isBufferingStroke = true;
          _bufferedStrokes.add(_BufferedStroke(canvasPoint));
          if (!_isCachingInProgress) {
            _trackCacheUpdate(_canvasStateNotifier.pendingCacheUpdate);
          }
          return;
        }
        _hasDispatchedActiveStroke = true;
        _toolBoxStateNotifier.didTapDown(canvasPoint);
      }
    }
  }

  void _onInteractionUpdate(ScaleUpdateDetails details) {
    if (!_isZooming) {
      if (details.pointerCount == 1) {
        _focalPointNotifier.value = details.localFocalPoint;
        final canvasPoint = _globalToCanvas(details.focalPoint);
        if (_isBufferingStroke && _bufferedStrokes.isNotEmpty) {
          _bufferedStrokes.last.dragPoints.add(canvasPoint);
          return;
        }
        _toolBoxStateNotifier.didDrag(canvasPoint);
        ref.read(canvasPainterProvider.notifier).repaint();
      }
    }
  }

  void _onInteractionEnd(ScaleEndDetails details) {
    if (_wasZooming) {
      _wasZooming = false;
      return;
    }
    if (!_isZooming) {
      final canvasUpPoint = _globalToCanvas(_lastPointerUpPosition);
      if (_isBufferingStroke && _bufferedStrokes.isNotEmpty) {
        _bufferedStrokes.last.upPoint = canvasUpPoint;
        return;
      }
      _finalizeStroke(canvasUpPoint);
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
      onPointerDown: (event) {
        _onPointerDown(event);
        if (!_isZooming &&
            ref.read(toolBoxStateProvider).currentTool.type ==
                ToolType.PIPETTE) {
          _focalPointNotifier.value = event.localPosition;
          _hasDispatchedActiveStroke = true;
          _toolBoxStateNotifier.didTapDown(_globalToCanvas(event.position));
        }
      },
      onPointerMove: (event) {
        if (!_isZooming &&
            ref.read(toolBoxStateProvider).currentTool.type ==
                ToolType.PIPETTE) {
          _focalPointNotifier.value = event.localPosition;
          _toolBoxStateNotifier.didDrag(_globalToCanvas(event.position));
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
          onInteractionStart: (details) {
            if (ref.read(toolBoxStateProvider).currentTool.type !=
                ToolType.PIPETTE) {
              _onInteractionStart(details);
            }
          },
          onInteractionUpdate: (details) {
            if (ref.read(toolBoxStateProvider).currentTool.type !=
                ToolType.PIPETTE) {
              _onInteractionUpdate(details);
            }
          },
          onInteractionEnd: (details) {
            if (ref.read(toolBoxStateProvider).currentTool.type !=
                ToolType.PIPETTE) {
              _onInteractionEnd(details);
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
