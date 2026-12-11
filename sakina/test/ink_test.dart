import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/screens/mushaf/ink_layer.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/theme/tokens.dart';

PageInk get ink => PageInk.I;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  final k = PageInk.key(2, 5);

  Future<void> pump(WidgetTester t) => t.pumpWidget(const MaterialApp(
        home: Center(child: SizedBox(width: 400, height: 600, child: InkLayer(edition: 2, page: 5))),
      ));

  Future<void> stroke(WidgetTester t, PointerDeviceKind kind, {int pointer = 1}) async {
    final g = await t.createGesture(kind: kind, pointer: pointer);
    final o = t.getTopLeft(find.byType(InkLayer));
    await g.down(o + const Offset(100, 100));
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(o + Offset(100 + i * 10, 100 + i * 3));
    }
    await g.up();
    await t.pump();
  }

  setUp(() {
    ink.reload();
    ink.active = false;
    ink.stylusSeen = false;
    ink.setTool(InkTool.pen);
    prefs.remove(k);
  });

  testWidgets('nothing is written while writing mode is off', (t) async {
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    expect(ink.strokes(k), isEmpty);
  });

  testWidgets('a finger writes, and the stroke is saved relative to the page', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    expect(ink.strokes(k), hasLength(1));
    final s = ink.strokes(k).single;
    expect(s.length, 11);
    expect(s.pts[0], closeTo(100 / 400, 1e-3));
    expect(s.pts[1], closeTo(100 / 600, 1e-3));
    final saved = jsonDecode(prefs.getString(k)!) as List;
    expect(saved, hasLength(1));
  });

  testWidgets('once a stylus writes, fingers no longer do', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.stylus);
    expect(ink.stylusSeen, isTrue);
    expect(ink.fingerDraws, isFalse);
    expect(ink.strokes(k), hasLength(1));
    await stroke(t, PointerDeviceKind.touch, pointer: 2);
    expect(ink.strokes(k), hasLength(1));
  });

  testWidgets('marker, eraser, undo and clear', (t) async {
    ink.setActive(true);
    await pump(t);
    ink.setTool(InkTool.marker);
    await stroke(t, PointerDeviceKind.touch);
    expect(ink.strokes(k).single.marker, isTrue);

    ink.setTool(InkTool.eraser);
    await stroke(t, PointerDeviceKind.touch, pointer: 2);
    expect(ink.strokes(k), isEmpty);
    expect(prefs.getString(k), isNull);

    ink.undo(k);
    expect(ink.strokes(k), hasLength(1));

    ink.clear(k);
    expect(ink.strokes(k), isEmpty);
    ink.undo(k);
    expect(ink.strokes(k), hasLength(1));
  });

  testWidgets('the back of the pencil erases whatever the tool', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.stylus);
    expect(ink.strokes(k), hasLength(1));
    await stroke(t, PointerDeviceKind.invertedStylus, pointer: 2);
    expect(ink.strokes(k), isEmpty);
  });

  testWidgets('erasing empty space leaves nothing to undo', (t) async {
    ink.setActive(true);
    ink.setTool(InkTool.eraser);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    expect(ink.canUndo(k), isFalse);
  });

  testWidgets('writing is read back from the preferences after a restore', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    ink.reload();
    expect(ink.strokes(k), hasLength(1));
  });

  testWidgets('the toolbar switches tools and colours', (t) async {
    ink.setActive(true);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Sk.light), home: const Scaffold(body: Center(child: InkToolbar(edition: 2, page: 5)))));
    await t.tap(find.byTooltip('تظليل'));
    await t.pump();
    expect(ink.tool, InkTool.marker);
    await t.tap(find.byTooltip('تم'));
    await t.pump();
    expect(ink.active, isFalse);
  });
}
