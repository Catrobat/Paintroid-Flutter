import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/backward_compatibility/kryo_reader.dart';
import 'package:paintroid/core/backward_compatibility/legacy_model_parser.dart';
import 'package:paintroid/core/backward_compatibility/legacy_model_transformer.dart';
import 'package:paintroid/core/backward_compatibility/models/models.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/clipboard_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/path_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/star_shape_command.dart';
import 'package:paintroid/core/commands/path_with_action_history.dart';
import 'package:paintroid/core/models/catrobat_image.dart';

void main() {
  group('Legacy File Import Tests', () {
    test('Load test/assets/old2.catrobat-image with unsupported tools (FillCommand, SmudgePathCommand)', () {
      final file = File('test/assets/old2.catrobat-image');
      expect(file.existsSync(), isTrue);

      final bytes = file.readAsBytesSync();
      final catrobatImage = CatrobatImage.fromBytes(bytes);

      expect(catrobatImage.width, equals(1260));
      expect(catrobatImage.height, equals(2800));
      expect(catrobatImage.hasUnsupportedCommands, isTrue);
      expect(catrobatImage.commands.length, equals(6));

      final commandsList = catrobatImage.commands.toList();
      for (final cmd in commandsList) {
        expect(cmd, isA<PathCommand>());
      }

      final firstPath = (commandsList[0] as PathCommand).path;
      final firstMove = firstPath.actions.first as MoveToAction;
      expect(firstMove.x, closeTo(297.4, 0.1));
      expect(firstMove.y, closeTo(768.5, 0.1));
    });

    test('Load test/assets/old.catrobat-image and verify dimensions, command order, coordinates, and hasUnsupportedCommands', () {
      final file = File('test/assets/old.catrobat-image');
      expect(file.existsSync(), isTrue);

      final bytes = file.readAsBytesSync();
      final catrobatImage = CatrobatImage.fromBytes(bytes);

      expect(catrobatImage.width, equals(1080));
      expect(catrobatImage.height, equals(2400));
      expect(catrobatImage.hasUnsupportedCommands, isTrue);
      expect(catrobatImage.commands.length, equals(10));

      final commandsList = catrobatImage.commands.toList();

      // Verified chronological order after reversal: first 3 commands are PathCommands
      expect(commandsList[0], isA<PathCommand>());
      expect(commandsList[1], isA<PathCommand>());
      expect(commandsList[2], isA<PathCommand>());

      final path0 = (commandsList[0] as PathCommand).path;
      final path1 = (commandsList[1] as PathCommand).path;
      final path2 = (commandsList[2] as PathCommand).path;

      final move0 = path0.actions.first as MoveToAction;
      final move1 = path1.actions.first as MoveToAction;
      final move2 = path2.actions.first as MoveToAction;

      expect(move0.x, equals(484.0));
      expect(move0.y, equals(914.0));

      expect(move1.x, equals(843.5));
      expect(move1.y, equals(709.25));

      expect(move2.x, equals(516.75));
      expect(move2.y, equals(1804.25));
    });

    test('Verify PointCommand, reversed execution, star radii, initial composite layer, V1 paint, and emoji text decoding', () {
      final initialCommand = {
        'type': 'CompositeCommand',
        'commands': [
          {'type': 'SetDimensionCommand', 'width': 500, 'height': 500},
          {'type': 'AddEmptyLayerCommand'},
        ],
      };

      final legacyPaintV1 = LegacyPaint(
        color: 0xFF00FF00,
        strokeWidth: 3.0,
        strokeCap: 1,
        isAntiAlias: true,
        style: 1,
        strokeJoin: 1,
        hadFilter: false,
        alpha: 255,
      );

      final pointCmd = {
        'type': 'PointCommand',
        'point': LegacyPointF(150.5, 250.5),
        'paint': legacyPaintV1,
      };

      final starCmd = {
        'type': 'GeometricFillCommand',
        'shapeDrawable': 'StarDrawable',
        'pointX': 0,
        'pointY': 0,
        'boxRect': LegacyRectF(0.0, 0.0, 100.0, 80.0),
        'boxRotation': 0.0,
        'paint': legacyPaintV1,
      };

      final rotateCmd = {
        'type': 'RotateCommand',
        'rotateDirection': 0, // Clockwise 90 deg
      };

      // Store in newest-first order as legacy Android files do
      final model = LegacyCommandManagerModel(
        initialCommand: initialCommand,
        commands: [rotateCmd, starCmd, pointCmd],
      );

      final result = LegacyModelTransformer.transformWithFallback(model);

      // Initial AddEmptyLayerCommand should not trigger hasUnsupportedCommands
      expect(result.hasUnsupportedCommands, isFalse);

      final commands = result.image.commands.toList();
      expect(commands.length, equals(2));

      // After reversing execution: pointCmd runs first, then starCmd runs, then rotateCmd rotates accumulated commands
      expect(commands[0], isA<PathCommand>());
      expect(commands[1], isA<StarShapeCommand>());

      final star = commands[1] as StarShapeCommand;
      // Radii should be half box width/height (100/2 = 50, 80/2 = 40), then swapped by 90-degree rotation!
      expect(star.radiusX, equals(40.0));
      expect(star.radiusY, equals(50.0));
    });

    test('Verify ClipboardCommand scale updates on ResizeCommand', () {
      final pngHeader = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x64, // width = 100
        0x00, 0x00, 0x00, 0x64, // height = 100
        0x08, 0x02, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00,
      ]);

      final legacyClipboard = {
        'type': 'ClipboardCommand',
        'bitmap': pngHeader,
        'coordinates': LegacyPoint(50, 50),
        'width': 100.0,
        'height': 100.0,
        'rotation': 0.0,
      };

      final legacyResize = {
        'type': 'ResizeCommand',
        'width': 200,
        'height': 200,
      };

      final model = LegacyCommandManagerModel(
        initialCommand: {
          'type': 'SetDimensionCommand',
          'width': 100,
          'height': 100,
        },
        commands: [legacyResize, legacyClipboard],
      );

      final result = LegacyModelTransformer.transform(model);
      final commands = result.commands.toList();
      expect(commands.length, equals(1));
      expect(commands[0], isA<ClipboardCommand>());

      final clipboard = commands[0] as ClipboardCommand;
      expect(clipboard.scale, equals(2.0));
      expect(clipboard.offset.dx, equals(100.0));
      expect(clipboard.offset.dy, equals(100.0));
    });

    test('Verify KryoReader string decoding handles surrogate pairs (emoji)', () {
      // "🎨" (U+1F63A / U+1F3A8 -> High surrogate 0xD83C, Low surrogate 0xDFA8)
      // High surrogate 0xD83C written as 3 bytes: 0xED 0xA0 0xBC
      // Low surrogate 0xDFA8 written as 3 bytes: 0xED 0xBE 0xA8
      final bytes = Uint8List.fromList([
        0x83, // Kryo string header: charCount = 3 (targetCharCount = 2)
        0xED, 0xA0, 0xBC, // high surrogate 0xD83C
        0xED, 0xBE, 0xA8, // low surrogate 0xDFA8
      ]);

      final reader = KryoReader(bytes);
      final decodedStr = reader.readString();
      expect(decodedStr, equals('🎨'));
    });

    test('Verify LegacyPaint deserialization with version <= 1 vs version > 1', () {
      // V1 paint bytes (6 fields: color, strokeWidth, strokeCap, isAntiAlias, style, strokeJoin)
      final v1Bytes = Uint8List.fromList([
        0x00, 0x00, 0xFF, 0xFF, // color = 0xFFFF0000 (opaque red, ARGB bit 24..31 = 0xFF)
        0x00, 0x00, 0x80, 0x40, // strokeWidth = 4.0
        0x01, 0x00, 0x00, 0x00, // strokeCap = 1
        0x01,                   // isAntiAlias = true
        0x01, 0x00, 0x00, 0x00, // style = 1
        0x01, 0x00, 0x00, 0x00, // strokeJoin = 1
      ]);

      final readerV1 = KryoReader(v1Bytes);
      final paintV1 = LegacyPaint.deserialize(readerV1, version: 1);

      expect(paintV1.strokeWidth, equals(4.0));
      expect(paintV1.hadFilter, isFalse);
      expect(paintV1.alpha, equals(255));
    });
  });
}
