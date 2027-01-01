import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/clipboard_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import '../utils/dummy_paint_factory.dart';

void main() {
  group('Version 1', () {
    test('Test ClipboardCommand serialization', () {
      final originalPaint = DummyPaintFactory.createPaint(version: Version.v1);
      final command = ClipboardCommand(
        originalPaint,
        Uint8List.fromList([0, 1, 127, 128, 255]),
        const Offset(12.5, 30),
        1.5,
        0.75,
        version: Version.v1,
      );

      final json = jsonDecode(jsonEncode(command.toJson()));
      final deserializedCommand = Command.fromJson(json) as ClipboardCommand;

      expect(deserializedCommand.version, equals(command.version));
      expect(deserializedCommand.type, equals(command.type));
      expect(deserializedCommand.imageData, equals(command.imageData));
      expect(deserializedCommand.offset, equals(command.offset));
      expect(deserializedCommand.scale, equals(command.scale));
      expect(deserializedCommand.rotation, equals(command.rotation));
      expect(
        DummyPaintFactory.comparePaint(
          originalPaint,
          deserializedCommand.paint,
          version: Version.v1,
        ),
        isTrue,
      );
    });
  });
}
