
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_factory/command_factory.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/heart_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/ellipse_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/square_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/star_shape_command.dart';
import 'package:paintroid/core/commands/command_manager/command_manager.dart';
import 'package:paintroid/core/enums/bounding_box_action.dart';
import 'package:paintroid/core/enums/shape_style.dart';
import 'package:paintroid/core/enums/shape_type.dart';
import 'package:paintroid/core/enums/tool_types.dart';
import 'package:paintroid/core/tools/bounding_box.dart';
import 'package:paintroid/core/tools/implementation/shapes_tool.dart';

void main() {
  late ShapesTool sut;
  late BoundingBox boundingBox;

  const Offset rectTopLeft = Offset(0, 0);
  const Offset rectBottomRight = Offset(200, 200);
  Paint paint = Paint();

  setUp(() {
    final Rect initialRect = Rect.fromPoints(rectTopLeft, rectBottomRight);
    boundingBox = BoundingBox.fromRect(initialRect);
    sut = ShapesTool(
      type: ToolType.SHAPES,
      commandFactory: const CommandFactory(),
      commandManager: CommandManager(),
      boundingBox: boundingBox,
      shapeType: ShapeType.square,
    );
  });

  test('onCheckmark: should generate HearthShapeCommand', () {
    sut.shapeType = ShapeType.heart;
    sut.onCheckmark(paint);
    final command = sut.commandManager.undoStack.last;
    expect(command.runtimeType, HeartShapeCommand);
  });

  test('onCheckmark: should generate StarShapeCommand', () {
    sut.shapeType = ShapeType.star;
    sut.onCheckmark(paint);
    final command = sut.commandManager.undoStack.last;
    expect(command.runtimeType, StarShapeCommand);
  });

  test('onCheckmark: should generate EllipseShapeCommand', () {
    sut.shapeType = ShapeType.ellipse;
    sut.onCheckmark(paint);
    final command = sut.commandManager.undoStack.last;
    expect(command.runtimeType, EllipseShapeCommand);
  });

  test('onCheckmark: should generate SquareShapeCommand', () {
    sut.shapeType = ShapeType.square;
    sut.onCheckmark(paint);
    final command = sut.commandManager.undoStack.last;
    expect(command.runtimeType, SquareShapeCommand);
  });

  test('onCheckmark: should add command to command manager', () {
    expect(sut.commandManager.undoStack.length, 0);
    sut.onCheckmark(paint);
    expect(sut.commandManager.undoStack.length, 1);
  });

  group('opacity of the shape', () {
    const center = Offset(100, 100);
    // Lies on the edge of the square, where fill and outline overlap.
    const edge = Offset(100, 18);
    const corner = Offset(200, 200);
    final paint = Paint()
      ..color = const Color(0xFF0000FF)
      ..strokeWidth = 10;

    Future<List<int>> alphaAt(List<Offset> points) async {
      final recorder = PictureRecorder();
      sut.drawShape(Canvas(recorder), paint);
      final image = await recorder.endRecording().toImage(300, 300);
      final data = (await image.toByteData())!;
      return [
        for (final point in points)
          data.getUint8((point.dy.toInt() * 300 + point.dx.toInt()) * 4 + 3)
      ];
    }

    setUp(() => sut.style = ShapeStyle.fill);

    test('is 50 percent while the shape is moved', () async {
      sut.onDown(center, paint);
      expect(await alphaAt([center, edge]), everyElement(closeTo(128, 1)));
    });

    test('is 100 percent after the shape was moved', () async {
      expect(await alphaAt([center, edge]), [255, 255]);
      sut.onDown(center, paint);
      sut.onUp(center, paint);
      expect(await alphaAt([center, edge]), [255, 255]);
      sut.onDown(center, paint);
      sut.onCancel();
      expect(await alphaAt([center, edge]), [255, 255]);
    });

    test('is 100 percent while the shape is resized', () async {
      sut.onDown(corner, paint);
      expect(boundingBox.currentAction, BoundingBoxAction.resize);
      expect(await alphaAt([center, edge]), [255, 255]);
    });
  });
}
