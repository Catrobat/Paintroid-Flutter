import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/delete_region_command.dart';
import 'package:paintroid/core/json_serialization/versioning/serializer_version.dart';
import '../utils/dummy_paint_factory.dart';

void main() {
  group('Version 1', () {
    test('Test DeleteRegionCommand serialization', () {
      final originalPaint = DummyPaintFactory.createPaint(version: Version.v1);
      final command = DeleteRegionCommand(
        originalPaint,
        const Rect.fromLTRB(10, 20.5, 110, 220),
        version: Version.v1,
      );

      final json = jsonDecode(jsonEncode(command.toJson()));
      final deserializedCommand = Command.fromJson(json) as DeleteRegionCommand;

      expect(deserializedCommand.version, equals(command.version));
      expect(deserializedCommand.type, equals(command.type));
      expect(deserializedCommand.region, equals(command.region));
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
