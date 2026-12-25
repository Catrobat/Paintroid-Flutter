import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/text_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import '../utils/dummy_paint_factory.dart';

void main() {
  group('Version 1', () {
    test('Test TextCommand serialization', () {
      final originalPaint = DummyPaintFactory.createPaint(version: Version.v1);
      final command = TextCommand(
        const Offset(12.5, 30),
        'Pocket Paint äöü',
        const TextStyle(
          color: Color(0xFF123456),
          fontSize: 90,
          fontWeight: FontWeight.bold,
          fontStyle: FontStyle.italic,
          decoration: TextDecoration.underline,
          fontFamily: 'Roboto',
        ),
        90,
        originalPaint,
        rotationAngle: 0.75,
        scaleX: 1.5,
        scaleY: 0.5,
        version: Version.v1,
      );

      final json = jsonDecode(jsonEncode(command.toJson()));
      final deserializedCommand = Command.fromJson(json) as TextCommand;

      expect(deserializedCommand.version, equals(command.version));
      expect(deserializedCommand.type, equals(command.type));
      expect(deserializedCommand.point, equals(command.point));
      expect(deserializedCommand.text, equals(command.text));
      expect(deserializedCommand.style, equals(command.style));
      expect(deserializedCommand.fontSize, equals(command.fontSize));
      expect(deserializedCommand.rotationAngle, equals(command.rotationAngle));
      expect(deserializedCommand.scaleX, equals(command.scaleX));
      expect(deserializedCommand.scaleY, equals(command.scaleY));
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
