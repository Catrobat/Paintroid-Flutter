// ignore_for_file: must_be_immutable

import 'dart:ui';

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/line_command.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/commands/path_with_action_history.dart';
import 'package:paintroid/core/tools/line_tool/vertex.dart';
import 'package:paintroid/core/tools/line_tool/vertex_stack.dart';
import 'package:paintroid/core/tools/tool.dart';

class LineToolStateSnapshot {
  final List<Vertex> vertices;
  final int? movingIndex;
  final int? predecessorIndex;
  final int? successorIndex;
  final LineCommand? ingoingGhostPathCommand;
  final LineCommand? outgoingGhostPathCommand;
  final bool addNewPath;

  const LineToolStateSnapshot({
    required this.vertices,
    required this.movingIndex,
    required this.predecessorIndex,
    required this.successorIndex,
    required this.ingoingGhostPathCommand,
    required this.outgoingGhostPathCommand,
    required this.addNewPath,
  });
}

class LineTool extends Tool with EquatableMixin {
  LineTool({
    required super.commandFactory,
    required super.commandManager,
    required this.graphicFactory,
    required this.drawingSurfaceSize,
    required super.type,
    super.hasAddFunctionality = true,
    super.hasFinalizeFunctionality = true,
  });

  final GraphicFactory graphicFactory;
  final Size drawingSurfaceSize;

  VertexStack vertexStack = VertexStack();

  Vertex? movingVertex;
  Vertex? predecessorVertex;
  Vertex? successorVertex;

  LineCommand? ingoingGhostPathCommand;
  LineCommand? outgoingGhostPathCommand;

  bool addNewPath = false;

  int? _indexOfVertex(List<Vertex> vertices, Vertex? target) {
    if (target == null) return null;
    for (var i = 0; i < vertices.length; i++) {
      if (identical(vertices[i], target)) return i;
    }
    return null;
  }

  LineToolStateSnapshot captureState() {
    final currentVertices = vertexStack.toList(growable: false);
    final clonedVertices = [
      for (final vertex in currentVertices)
        Vertex(
          vertexCenter: vertex.vertexCenter,
          outgoingPathCommand: vertex.outgoingPathCommand,
          ingoingPathCommand: vertex.ingoingPathCommand,
        ),
    ];
    return LineToolStateSnapshot(
      vertices: clonedVertices,
      movingIndex: _indexOfVertex(currentVertices, movingVertex),
      predecessorIndex: _indexOfVertex(currentVertices, predecessorVertex),
      successorIndex: _indexOfVertex(currentVertices, successorVertex),
      ingoingGhostPathCommand: ingoingGhostPathCommand,
      outgoingGhostPathCommand: outgoingGhostPathCommand,
      addNewPath: addNewPath,
    );
  }

  bool matchesState(
    LineToolStateSnapshot snapshot, {
    bool ignoreAddNewPath = false,
  }) {
    final currentVertices = vertexStack.toList(growable: false);
    if (currentVertices.length != snapshot.vertices.length) return false;
    for (var i = 0; i < currentVertices.length; i++) {
      final current = currentVertices[i];
      final expected = snapshot.vertices[i];
      if (current.vertexCenter != expected.vertexCenter ||
          !identical(
            current.ingoingPathCommand,
            expected.ingoingPathCommand,
          ) ||
          !identical(
            current.outgoingPathCommand,
            expected.outgoingPathCommand,
          )) {
        return false;
      }
    }
    return _indexOfVertex(currentVertices, movingVertex) ==
            snapshot.movingIndex &&
        _indexOfVertex(currentVertices, predecessorVertex) ==
            snapshot.predecessorIndex &&
        _indexOfVertex(currentVertices, successorVertex) ==
            snapshot.successorIndex &&
        identical(ingoingGhostPathCommand, snapshot.ingoingGhostPathCommand) &&
        identical(
          outgoingGhostPathCommand,
          snapshot.outgoingGhostPathCommand,
        ) &&
        (ignoreAddNewPath || addNewPath == snapshot.addNewPath);
  }

  void restoreState(
    LineToolStateSnapshot snapshot, {
    bool? addNewPathOverride,
  }) {
    final restoredVertices = [
      for (final vertex in snapshot.vertices)
        Vertex(
          vertexCenter: vertex.vertexCenter,
          outgoingPathCommand: vertex.outgoingPathCommand,
          ingoingPathCommand: vertex.ingoingPathCommand,
        ),
    ];
    vertexStack.clear();
    for (final vertex in restoredVertices) {
      vertexStack.add(vertex);
    }
    movingVertex = snapshot.movingIndex != null
        ? restoredVertices[snapshot.movingIndex!]
        : null;
    predecessorVertex = snapshot.predecessorIndex != null
        ? restoredVertices[snapshot.predecessorIndex!]
        : null;
    successorVertex = snapshot.successorIndex != null
        ? restoredVertices[snapshot.successorIndex!]
        : null;
    ingoingGhostPathCommand = snapshot.ingoingGhostPathCommand;
    outgoingGhostPathCommand = snapshot.outgoingGhostPathCommand;
    addNewPath = addNewPathOverride ?? snapshot.addNewPath;
  }

  @override
  List<Object?> get props => [commandManager, commandFactory, graphicFactory];

  @override
  void onDown(Offset point, Paint paint) {
    if (vertexWasClicked(point)) {
      return;
    }

    if (vertexStack.isEmpty) {
      _createSourceAndDestinationCommandAndVertices(point, paint);
      return;
    }

    if (addNewPath) {
      _createDestinationCommandAndVertex(point, paint);
      addNewPath = false;
      return;
    }
  }

  @override
  void onDrag(Offset point, Paint paint) => _setGhostPaths(point);

  @override
  void onUp(Offset point, Paint paint) => _updateMovingVertices(point);

  @override
  void onCancel() {}

  @override
  void onPlus() => addNewPath = true;

  @override
  void onCheckmark(Paint paint) => resetLineToolData();

  @override
  void onRedo() {
    final redoneCommand = commandManager.redo() as LineCommand;
    if (redoneCommand.isSourcePath && vertexStack.isNotEmpty) {
      resetLineToolData();
    }
    if (redoneCommand.isSourcePath) {
      _createSourceAndDestinationVertices(
        redoneCommand.startPoint,
        redoneCommand.endPoint,
        redoneCommand,
      );
    } else {
      _createDestinationVertex(redoneCommand.endPoint, redoneCommand);
    }
  }

  @override
  void onUndo() {
    if (vertexStack.isEmpty) {
      _rebuildVertexStack();
      return;
    }
    if (vertexStack.length == 2) {
      commandManager.undo();
      resetLineToolData();
      return;
    }
    vertexStack.removeLast();
    _setLastMovingAndPredecessorVertex();
    commandManager.undo();
  }

  void _setGhostPaths(Offset point) {
    if (movingVertex == null) return;

    point = getMovingVertexCenter(point);
    movingVertex?.updateVertexCenter(point);

    if (movingVertex?.ingoingPathCommand != null) {
      _updateGhostPath(
        movingVertex?.ingoingPathCommand,
        predecessorVertex?.vertexCenter,
        point,
        (path) => ingoingGhostPathCommand = path,
      );
    }

    if (movingVertex?.outgoingPathCommand != null) {
      _updateGhostPath(
        movingVertex?.outgoingPathCommand,
        point,
        successorVertex?.vertexCenter,
        (path) => outgoingGhostPathCommand = path,
      );
    }
  }

  void _updateGhostPath(
    LineCommand? pathCommand,
    Offset? ghostStartPoint,
    Offset? ghostEndPoint,
    Function(LineCommand) setGhostPath,
  ) {
    if (pathCommand == null ||
        ghostStartPoint == null ||
        ghostEndPoint == null) {
      return;
    }

    Paint paint = graphicFactory.copyPaint(pathCommand.paint);
    paint.color = paint.color.withAlpha(Vertex.PAINT_ALPHA);
    setGhostPath(_createLineCommand(paint, ghostStartPoint, ghostEndPoint));
  }

  void _updateMovingVertices(Offset point) {
    if (movingVertex == null) return;

    point = getMovingVertexCenter(point);
    movingVertex?.updateVertexCenter(point);

    if (movingVertex?.ingoingPathCommand != null) {
      _updatePath(
        movingVertex?.ingoingPathCommand,
        predecessorVertex?.vertexCenter,
        point,
      );
    }

    if (movingVertex?.outgoingPathCommand != null) {
      _updatePath(
        movingVertex?.outgoingPathCommand,
        point,
        successorVertex?.vertexCenter,
      );
    }
    ingoingGhostPathCommand = null;
    outgoingGhostPathCommand = null;
  }

  void _updatePath(
    LineCommand? pathCommand,
    Offset? newStartPoint,
    Offset? newEndPoint,
  ) {
    if (pathCommand == null || newStartPoint == null || newEndPoint == null) {
      return;
    }
    updateLineCommand(pathCommand, newStartPoint, newEndPoint);
  }

  void resetLineToolData() {
    vertexStack.clear();
    predecessorVertex = null;
    movingVertex = null;
    successorVertex = null;
    ingoingGhostPathCommand = null;
    outgoingGhostPathCommand = null;
  }

  PathWithActionHistory _createPath(Offset startPoint, Offset endPoint) {
    var pathToDraw = graphicFactory.createPathWithActionHistory()
      ..moveTo(startPoint.dx, startPoint.dy)
      ..lineTo(endPoint.dx, endPoint.dy);
    return pathToDraw;
  }

  void _createSourceAndDestinationCommandAndVertices(
      Offset point, Paint paint) {
    final command = _createLineCommand(
      graphicFactory.copyPaint(paint),
      point,
      point,
    );
    commandManager.addGraphicCommand(command);
    command.setAsSourcePath();
    _createSourceAndDestinationVertices(point, point, command);
  }

  void _createSourceAndDestinationVertices(
    Offset startPoint,
    Offset endPoint,
    LineCommand command,
  ) {
    predecessorVertex = _createAndAddVertex(startPoint, command, null);
    movingVertex = _createAndAddVertex(endPoint, null, command);
  }

  void _createDestinationCommandAndVertex(Offset point, Paint paint) {
    final startPoint = vertexStack.last.vertexCenter;
    final command = _createLineCommand(
      graphicFactory.copyPaint(paint),
      startPoint,
      startPoint,
    );
    commandManager.addGraphicCommand(command);
    _createDestinationVertex(startPoint, command);
  }

  void _createDestinationVertex(Offset endPoint, LineCommand command) {
    vertexStack.last.setOutgoingPath(command);
    _createAndAddVertex(endPoint, null, command);
    _setLastMovingAndPredecessorVertex();
  }

  LineCommand _createLineCommand(
    Paint paint,
    Offset startPoint,
    Offset endPoint,
  ) {
    final path = _createPath(startPoint, endPoint);
    final command = commandFactory.createLineCommand(
      path,
      paint,
      startPoint,
      endPoint,
    );
    return command;
  }

  Vertex _createAndAddVertex(
    Offset vertexCenter,
    LineCommand? outgoingPathCommand,
    LineCommand? ingoingPathCommand,
  ) {
    Vertex vertex = Vertex(
      vertexCenter: vertexCenter,
      outgoingPathCommand: outgoingPathCommand,
      ingoingPathCommand: ingoingPathCommand,
    );
    vertexStack.add(vertex);
    return vertex;
  }

  void _setLastMovingAndPredecessorVertex() {
    if (vertexStack.isEmpty) return;
    predecessorVertex = vertexStack.getPredecessor(vertexStack.last);
    movingVertex = vertexStack.last;
  }

  void updateLineCommand(LineCommand? command, newStartPoint, newEndPoint) {
    var path = _createPath(newStartPoint, newEndPoint);
    command?.updatePath(path);
  }

  void updateStrokeWidth(double newValue) {
    if (vertexStack.isEmpty) return;
    vertexStack.last.ingoingPathCommand?.paint.strokeWidth = newValue;
  }

  bool vertexWasClicked(Offset point) {
    if (vertexStack.isEmpty) return false;
    for (var vertex in vertexStack) {
      if (vertex.wasClicked(point)) {
        movingVertex = vertex;
        predecessorVertex = vertexStack.getPredecessor(vertex);
        successorVertex = vertexStack.getSuccessor(vertex);
        return true;
      }
    }
    return false;
  }

  Offset getMovingVertexCenter(Offset movingCoordinate) {
    var insidePoint =
        predecessorVertex?.vertexCenter ?? successorVertex?.vertexCenter;
    var outsidePoint = movingCoordinate;
    return calculateMovingVertexCenter(insidePoint, outsidePoint);
  }

  Offset calculateMovingVertexCenter(Offset? insidePoint, Offset outsidePoint) {
    if (insidePoint == null) return outsidePoint;

    var slope =
        (outsidePoint.dy - insidePoint.dy) / (outsidePoint.dx - insidePoint.dx);
    var yIntercept = insidePoint.dy - slope * insidePoint.dx;
    var surfaceHeight = drawingSurfaceSize.height;
    var surfaceWidth = drawingSurfaceSize.width;

    if (outsidePoint.dy < 0) {
      var x = -yIntercept / slope;
      if (x >= 0.0 && x <= surfaceWidth) {
        return Offset(x, 0.0);
      }
    }

    if (outsidePoint.dy > surfaceHeight) {
      var x = (surfaceHeight - yIntercept) / slope;
      if (x >= 0.0 && x <= surfaceWidth) {
        return Offset(x, surfaceHeight);
      }
    }

    if (outsidePoint.dx < 0 &&
        yIntercept >= 0.0 &&
        yIntercept <= surfaceHeight) {
      return Offset(0.0, yIntercept);
    }

    if (outsidePoint.dx > surfaceWidth) {
      var y = slope * surfaceWidth + yIntercept;
      if (y >= 0.0 && y <= surfaceHeight) {
        return Offset(surfaceWidth, y);
      }
    }

    return outsidePoint;
  }

  void _rebuildVertexStack() {
    resetLineToolData();
    final lineCommandSequence = commandManager.getTopLineCommandSequence();
    for (var lineCommand in lineCommandSequence) {
      if (lineCommand.isSourcePath) {
        _createSourceAndDestinationVertices(
          lineCommand.startPoint,
          lineCommand.endPoint,
          lineCommand,
        );
      } else {
        _createDestinationVertex(lineCommand.endPoint, lineCommand);
      }
    }
  }
}
