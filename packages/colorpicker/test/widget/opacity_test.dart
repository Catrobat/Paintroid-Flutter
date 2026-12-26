import 'dart:ui' as ui;

import 'package:colorpicker/colorpicker.dart';
import 'package:colorpicker/src/components/checkerboard_square.dart';
import 'package:colorpicker/src/components/pipette_tool_button.dart';
import 'package:colorpicker/src/pages/pipette_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const presetRed = Color(0xffc5060e);

  Future<void> pumpColorPicker(
    WidgetTester tester, {
    required Color currentColor,
    ValueChanged<Color>? onColorChanged,
    ui.Image? snapshotImage,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates:
              ColorPickerLocalizations.localizationsDelegates,
          home: Scaffold(
            body: ColorPicker(
              currentColor: currentColor,
              onColorChanged: onColorChanged ?? (_) {},
              snapshotImage: snapshotImage,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  int newColor(WidgetTester tester) => tester
      .widget<ColorComparison>(find.byType(ColorComparison))
      .newColor
      .toARGB32();

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder presetFinder(Color color) => find.byWidgetPredicate((widget) =>
      widget is Container &&
      widget.decoration is BoxDecoration &&
      (widget.decoration as BoxDecoration).color == color);

  testWidgets('Transparent preset applies a fully transparent color',
      (WidgetTester tester) async {
    Color? appliedColor;
    await pumpColorPicker(
      tester,
      currentColor: Colors.blue,
      onColorChanged: (color) => appliedColor = color,
    );

    await tapVisible(tester, find.byType(CheckerboardSquare));
    await tapVisible(tester, find.text('APPLY'));

    expect(appliedColor?.a, 0.0);
  });

  testWidgets('Color preset is opaque after the transparent preset',
      (WidgetTester tester) async {
    await pumpColorPicker(tester, currentColor: Colors.blue);

    await tapVisible(tester, find.byType(CheckerboardSquare));
    await tapVisible(tester, presetFinder(presetRed));

    expect(newColor(tester), presetRed.toARGB32());
  });

  testWidgets('Pipette keeps the color of a semi-transparent pixel',
      (WidgetTester tester) async {
    const semiTransparentRed = Color(0x80ff0000);
    final snapshot = await _createImage(semiTransparentRed);
    await pumpColorPicker(
      tester,
      currentColor: Colors.blue,
      snapshotImage: snapshot,
    );

    await tester.tap(find.byType(PipetteToolButton));
    await tester.pumpAndSettle();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    await tester.drag(
      find.descendant(
        of: find.byType(PipettePage),
        matching: find.byWidgetPredicate(
            (widget) => widget is GestureDetector && widget.child is Stack),
      ),
      const Offset(10, 10),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(newColor(tester), semiTransparentRed.toARGB32());
  });
}

Future<ui.Image> _createImage(Color color) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
      .drawRect(const Rect.fromLTWH(0, 0, 10, 10), Paint()..color = color);
  return recorder.endRecording().toImage(10, 10);
}
