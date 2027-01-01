import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:paintroid/core/commands/command_executor.dart';
import 'package:paintroid/core/commands/command_implementation/command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/delete_region_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/line_command.dart';
import 'package:paintroid/core/commands/command_implementation/graphic/shape/square_shape_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/crop_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/flip_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/resize_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/rotate_command.dart';
import 'package:paintroid/core/commands/command_implementation/transform/transform_command.dart';
import 'package:paintroid/core/commands/graphic_factory/graphic_factory.dart';
import 'package:paintroid/core/commands/path_with_action_history.dart';
import 'package:paintroid/core/enums/flip_direction.dart';
import 'package:paintroid/core/enums/rotate_direction.dart';
import 'package:paintroid/core/enums/shape_style.dart';
import 'package:paintroid/core/models/catrobat_image.dart';

class _MutatingTransformCommand extends TransformCommand {
  final void Function() onApply;

  _MutatingTransformCommand(this.onApply);

  @override
  ui.Size transformSize(ui.Size currentSize) => currentSize;

  @override
  Future<ui.Image?> apply(ui.Image? source, ui.Size currentSize) async {
    onApply();
    return source;
  }

  @override
  List<Object?> get props => const [];

  @override
  Map<String, dynamic> toJson() => const {};
}

Future<ui.Image> _solidImage(int w, int h, int argb) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = ui.Color(argb),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w, h);
  } finally {
    picture.dispose();
  }
}

void main() {
  test(
    'replays draw, transform, and background consistently across undo/redo',
    () async {
      final baseBg = await _solidImage(10, 6, 0xFF112233);
      addTearDown(baseBg.dispose);

      final path = PathWithActionHistory()
        ..moveTo(0, 0)
        ..lineTo(4, 0);
      final drawCmd = LineCommand(
        path,
        ui.Paint()
          ..color = const ui.Color(0xFFFF0000)
          ..strokeWidth = 2,
        const ui.Offset(0, 0),
        const ui.Offset(4, 0),
      );
      final cropCmd = CropCommand(0, 0, 7, 5, 1000);
      final rotateCmd = RotateCommand(RotateDirection.rotateRight);
      final flipCmd = FlipCommand(FlipDirection.flipVertical);
      final resizeCmd = ResizeCommand(12, 16);
      final eraseCmd = DeleteRegionCommand(
        ui.Paint(),
        const ui.Rect.fromLTWH(0, 0, 2, 2),
      );

      final fullReplay = await CommandExecutor.replay(
        commands: [drawCmd, cropCmd, rotateCmd, flipCmd, resizeCmd, eraseCmd],
        initialSize: const ui.Size(10, 6),
        initialBackground: baseBg,
        graphicFactory: const GraphicFactory(),
      );
      addTearDown(fullReplay.foregroundImage!.dispose);
      addTearDown(fullReplay.backgroundImage!.dispose);

      expect(fullReplay.size, const ui.Size(12, 16));
      expect(fullReplay.foregroundImage!.width, 12);
      expect(fullReplay.foregroundImage!.height, 16);
      expect(fullReplay.backgroundImage!.width, 12);
      expect(fullReplay.backgroundImage!.height, 16);
      expect(baseBg.width, 10);
      expect(baseBg.height, 6);

      final undoReplay = await CommandExecutor.replay(
        commands: [drawCmd, cropCmd],
        initialSize: const ui.Size(10, 6),
        initialBackground: baseBg,
        graphicFactory: const GraphicFactory(),
      );
      addTearDown(undoReplay.foregroundImage!.dispose);
      addTearDown(undoReplay.backgroundImage!.dispose);
      expect(undoReplay.size, const ui.Size(8, 6));
    },
  );

  test('CatrobatImage preserves baseWidth and baseHeight when provided', () {
    final image = CatrobatImage(
      [RotateCommand(RotateDirection.rotateRight)],
      20,
      10,
      '',
      baseWidth: 10,
      baseHeight: 20,
    );
    final decoded = CatrobatImage.fromBytes(image.toBytes());
    expect(decoded.width, 20);
    expect(decoded.height, 10);
    expect(decoded.baseWidth, 10);
    expect(decoded.baseHeight, 20);
    expect(decoded.commands.single, isA<RotateCommand>());
  });

  test(
    'CatrobatImage omits null baseWidth and baseHeight for legacy v1 JSON',
    () {
      final image = CatrobatImage(const [], 10, 20, '');
      final json = image.toJson();
      expect(json.containsKey('baseWidth'), isFalse);
      expect(json.containsKey('baseHeight'), isFalse);
    },
  );

  test(
    'pixel survives enlarge, rotate, flip, save, and reload exactly',
    () async {
      final drawRedPixel = SquareShapeCommand(
        ui.Paint()
          ..color = const ui.Color(0xFFFF0000)
          ..style = ui.PaintingStyle.fill
          ..isAntiAlias = false,
        const ui.Offset(0, 0),
        const ui.Offset(1, 0),
        const ui.Offset(0, 1),
        const ui.Offset(1, 1),
        ShapeStyle.fill,
      );
      final enlarge = CropCommand(-2, -1, 3, 3, 1000);
      final rotateRight = RotateCommand(RotateDirection.rotateRight);
      final flipVertical = FlipCommand(FlipDirection.flipVertical);

      final saved = CatrobatImage(
        [drawRedPixel, enlarge, rotateRight, flipVertical],
        5,
        6,
        '',
        baseWidth: 4,
        baseHeight: 4,
      );
      final reloaded = CatrobatImage.fromBytes(saved.toBytes());
      final replay = await CommandExecutor.replay(
        commands: reloaded.commands,
        initialSize: ui.Size(
          reloaded.baseWidth!.toDouble(),
          reloaded.baseHeight!.toDouble(),
        ),
        initialBackground: null,
        graphicFactory: const GraphicFactory(),
      );
      addTearDown(replay.foregroundImage!.dispose);

      expect(replay.size, const ui.Size(5, 6));
      final data = await replay.foregroundImage!.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final rgba = data!.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final idx = (2 * 5 + 1) * 4;
      expect(rgba[idx], 255);
      expect(rgba[idx + 1], 0);
      expect(rgba[idx + 2], 0);
      expect(rgba[idx + 3], 255);
    },
  );

  test(
    'replay iterates a snapshot and ignores mutations to the source list',
    () async {
      final liveCommands = <Command>[];
      var mutated = false;
      liveCommands.add(
        _MutatingTransformCommand(() {
          if (!mutated) {
            mutated = true;
            liveCommands.add(RotateCommand(RotateDirection.rotateRight));
          }
        }),
      );

      final result = await CommandExecutor.replay(
        commands: liveCommands,
        initialSize: const ui.Size(10, 6),
        initialBackground: null,
        graphicFactory: const GraphicFactory(),
      );
      expect(result.size, const ui.Size(10, 6));
      expect(liveCommands.length, 2);
    },
  );
}
