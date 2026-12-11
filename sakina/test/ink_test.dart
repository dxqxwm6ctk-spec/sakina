import 'dart:convert';
import 'dart:math' as math;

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

  final rows = [for (var i = 0; i < 4; i++) GlobalObjectKey('row$i')];

  // A page like the Mushaf's: rows of words with flexible gaps between them.
  Widget page(double width, double rowH, double wordW) => MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: rowH * rows.length,
              child: Stack(children: [
                Column(children: [
                  for (final (i, k) in rows.indexed)
                    SizedBox(
                      height: rowH,
                      child: Row(key: k, children: [
                        for (var j = 0; j < 4; j++) ...[
                          if (j > 0) const Expanded(child: SizedBox()),
                          SizedBox(key: ValueKey('w$i.$j'), width: wordW, height: rowH),
                        ],
                      ]),
                    ),
                ]),
                Positioned.fill(child: InkLayer(edition: 2, page: 5, lines: rows)),
              ]),
            ),
          ),
        ),
      );

  Future<void> pump(WidgetTester t) => t.pumpWidget(page(400, 40, 50));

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
    expect(ink.strokes(k).single.length, 11);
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

  Rect rectOf(WidgetTester t, String word) => t.getRect(find.byKey(ValueKey(word))).shift(-t.getTopLeft(find.byType(InkLayer)));

  InkGeom geomNow(WidgetTester t) => InkGeom.measure(rows, t.renderObject<RenderBox>(find.byType(InkLayer)))!;

  testWidgets('the writing stays on its word when the page is laid out again (iPad turned)', (t) async {
    ink.setActive(true);
    await t.pumpWidget(page(400, 40, 50));
    // Underline the second word of the third line, just below it.
    final w = rectOf(t, 'w2.1');
    final o = t.getTopLeft(find.byType(InkLayer));
    final g = await t.startGesture(o + Offset(w.left + 5, w.bottom - 4));
    for (var x = w.left + 5; x <= w.right - 5; x += 4) {
      await g.moveTo(o + Offset(x, w.bottom - 4));
    }
    await g.up();
    await t.pump();
    expect(ink.strokes(k), hasLength(1));

    // Landscape: wider, taller lines, bigger words, other gaps between them.
    await t.pumpWidget(page(900, 70, 90));
    final w2 = rectOf(t, 'w2.1');
    final pts = geomNow(t).place(ink.strokes(k).single);
    for (var i = 0; i < pts.length; i += 3) {
      expect(pts[i], inInclusiveRange(w2.left, w2.right), reason: 'x stays under the word');
      expect(pts[i + 1], closeTo(w2.bottom - 4 * 70 / 40, 1.5), reason: 'y keeps its place in the line');
    }
    // And back to portrait: where it was drawn.
    await t.pumpWidget(page(400, 40, 50));
    final back = geomNow(t).place(ink.strokes(k).single);
    expect(back[0], closeTo(w.left + 5, .5));
    expect(back[1], closeTo(w.bottom - 4, .5));
  });

  testWidgets('a stroke across two lines stays between the same words', (t) async {
    ink.setActive(true);
    await t.pumpWidget(page(400, 40, 50));
    final a = rectOf(t, 'w0.2'), b = rectOf(t, 'w1.2');
    final o = t.getTopLeft(find.byType(InkLayer));
    final g = await t.startGesture(o + a.center);
    for (var f = .1; f <= 1; f += .1) {
      await g.moveTo(o + Offset.lerp(a.center, b.center, f)!);
    }
    await g.up();
    await t.pump();
    await t.pumpWidget(page(900, 70, 90));
    final a2 = rectOf(t, 'w0.2'), b2 = rectOf(t, 'w1.2');
    final pts = geomNow(t).place(ink.strokes(k).single);
    expect(Offset(pts[0], pts[1]), within(distance: 1, from: a2.center));
    expect(Offset(pts[pts.length - 3], pts[pts.length - 2]), within(distance: 1, from: b2.center));
  });

  testWidgets('the eraser finds the writing where it is after the page turned', (t) async {
    ink.setActive(true);
    await t.pumpWidget(page(400, 40, 50));
    await stroke(t, PointerDeviceKind.touch);
    await t.pumpWidget(page(900, 70, 90));
    final pts = geomNow(t).place(ink.strokes(k).single);
    ink.setTool(InkTool.eraser);
    final o = t.getTopLeft(find.byType(InkLayer));
    final g = await t.startGesture(o + Offset(pts[6], pts[7]), pointer: 3);
    await g.up();
    await t.pump();
    expect(ink.strokes(k), isEmpty);
  });

  testWidgets('strokes in an older format are skipped', (t) async {
    prefs.setString(k, '[{"c":1,"w":0.01,"p":[0.1,0.1,0.5]}]');
    ink.reload();
    expect(ink.strokes(k), isEmpty);
  });

  for (final (screen, name) in [(320.0, 'iPhone SE (1st)'), (375.0, 'iPhone SE / mini'), (390.0, 'iPhone 15'), (360.0, 'Android')]) {
    testWidgets('on a $name the whole toolbar fits, colours folded', (t) async {
      ink.setActive(true);
      ink.setTool(InkTool.pen);
      t.view.physicalSize = Size(screen, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      // As in the Mushaf screen: 12 px from each edge.
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(Sk.light),
        home: const Scaffold(body: Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Center(child: InkToolbar(edition: 2, page: 5)))),
      ));
      final bar = t.getRect(find.byType(InkToolbar));
      expect(bar.width, lessThanOrEqualTo(screen - 24));
      for (final tip in ['تم', 'قلم', 'تظليل', 'ممحاة', 'الألوان', 'تراجع', 'إعادة', 'مسح الصفحة']) {
        final r = t.getRect(find.byTooltip(tip));
        expect(r.left >= bar.left - .5 && r.right <= bar.right + .5, isTrue, reason: '«$tip» is in view');
      }
      // The folded colours open above, and choosing one closes them.
      await t.tap(find.byTooltip('الألوان'));
      await t.pump();
      expect(find.bySemanticsLabel('لون'), findsNWidgets(4));
      await t.tap(find.bySemanticsLabel('لون').at(1));
      await t.pump();
      expect(ink.penColor, PageInk.penColors[1]);
      expect(find.bySemanticsLabel('لون'), findsNothing);
    });
  }

  testWidgets('on an iPad the colours sit in the toolbar', (t) async {
    ink.setActive(true);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Sk.light), home: const Scaffold(body: Center(child: InkToolbar(edition: 2, page: 5)))));
    expect(find.byTooltip('الألوان'), findsNothing);
    expect(find.bySemanticsLabel('لون'), findsNWidgets(4));
  });

  Future<void> twoFingers(WidgetTester t, Offset move) async {
    final o = t.getTopLeft(find.byType(InkLayer));
    final a = await t.startGesture(o + const Offset(150, 60), pointer: 21);
    await a.moveBy(const Offset(4, 0)); // the first finger has begun a stroke
    final b = await t.startGesture(o + const Offset(150, 110), pointer: 22);
    for (var i = 1; i <= 8; i++) {
      await a.moveBy(move / 8);
      await b.moveBy(move / 8);
    }
    await a.up();
    await b.up();
    await t.pump();
  }

  group('two fingers while a finger writes', () {
    final turns = <int>[];
    setUp(() {
      turns.clear();
      ink.onTurn = turns.add;
      ink.setActive(true);
    });
    tearDown(() => ink.onTurn = null);

    testWidgets('a swipe to the right turns forward, and writes nothing', (t) async {
      await pump(t);
      await twoFingers(t, const Offset(120, 6));
      expect(turns, [1]);
      expect(ink.strokes(k), isEmpty);
      expect(ink.canUndo(k), isFalse);
    });

    testWidgets('a swipe to the left turns back', (t) async {
      await pump(t);
      await twoFingers(t, const Offset(-120, -4));
      expect(turns, [-1]);
    });

    testWidgets('a small move turns nothing', (t) async {
      await pump(t);
      await twoFingers(t, const Offset(30, 0));
      expect(turns, isEmpty);
      expect(ink.strokes(k), isEmpty);
    });

    testWidgets('one finger still writes afterwards', (t) async {
      await pump(t);
      await twoFingers(t, const Offset(120, 0));
      await stroke(t, PointerDeviceKind.touch, pointer: 30);
      expect(ink.strokes(k), hasLength(1));
    });

    testWidgets('up or down, two fingers scroll a page taller than the screen', (t) async {
      final sc = ScrollController();
      await t.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 120,
            child: SingleChildScrollView(
              controller: sc,
              physics: const NeverScrollableScrollPhysics(),
              child: SizedBox(height: 600, child: Stack(children: [Positioned.fill(child: InkLayer(edition: 2, page: 5, lines: rows))])),
            ),
          ),
        ),
      ));
      final o = t.getTopLeft(find.byType(InkLayer));
      final a = await t.startGesture(o + const Offset(150, 30), pointer: 41);
      final b = await t.startGesture(o + const Offset(200, 30), pointer: 42);
      for (var i = 0; i < 5; i++) {
        await a.moveBy(const Offset(0, -10));
        await b.moveBy(const Offset(0, -10));
      }
      await a.up();
      await b.up();
      await t.pump();
      expect(sc.offset, closeTo(50, 1));
      expect(turns, isEmpty);
    });
  });

  testWidgets('redo brings back what undo took, until a new change', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    ink.undo(k);
    expect(ink.strokes(k), isEmpty);
    expect(ink.canRedo(k), isTrue);
    ink.redo(k);
    expect(ink.strokes(k), hasLength(1));
    ink.undo(k);
    await stroke(t, PointerDeviceKind.touch, pointer: 2);
    expect(ink.canRedo(k), isFalse);
  });

  testWidgets('an eraser touch that erases nothing keeps redo', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    ink.undo(k);
    ink.setTool(InkTool.eraser);
    await stroke(t, PointerDeviceKind.touch, pointer: 2);
    expect(ink.canRedo(k), isTrue);
  });

  testWidgets('hidden writing is kept, and writing mode shows it again', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    ink.setActive(false);
    ink.setVisible(false);
    await t.pump();
    expect(find.byType(RepaintBoundary).evaluate().where((e) => e.widget is RepaintBoundary && (e.widget as RepaintBoundary).child is CustomPaint), isEmpty);
    expect(ink.strokes(k), hasLength(1));
    expect(prefs.getBool('inkVisible'), isFalse);
    ink.setActive(true);
    expect(ink.visible, isTrue);
  });

  testWidgets('the pages written on are listed', (t) async {
    ink.setActive(true);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch);
    expect(ink.pages(2), [5]);
    expect(ink.pages(1), isEmpty);
    ink.clear(k);
    expect(ink.pages(2), isEmpty);
  });

  testWidgets('the highlighter straightens a stroke along one line, over whole words', (t) async {
    ink.setActive(true);
    ink.setTool(InkTool.marker);
    await pump(t);
    final a = rectOf(t, 'w2.1'), b = rectOf(t, 'w2.2');
    final o = t.getTopLeft(find.byType(InkLayer));
    // A wobbly stroke from the middle of one word to the middle of the next.
    final g = await t.startGesture(o + Offset(a.center.dx, a.center.dy));
    for (var i = 1; i <= 12; i++) {
      final x = a.center.dx + (b.center.dx - a.center.dx) * i / 12;
      await g.moveTo(o + Offset(x, a.center.dy + (i.isEven ? 4 : -3)));
    }
    await g.up();
    await t.pump();
    final s = ink.strokes(k).single;
    expect(s.length, 2, reason: 'a straight band');
    final pts = geomNow(t).place(s);
    final xs = [pts[0], pts[3]]..sort();
    expect(xs[0], closeTo(math.min(a.left, b.left), .5));
    expect(xs[1], closeTo(math.max(a.right, b.right), .5));
    expect(pts[1], closeTo(a.center.dy, .5));
    expect(pts[4], closeTo(a.center.dy, .5));
  });

  testWidgets('a highlighter circle or a stroke over two lines stays as drawn', (t) async {
    ink.setActive(true);
    ink.setTool(InkTool.marker);
    await pump(t);
    await stroke(t, PointerDeviceKind.touch); // 100,100 → 200,130: crosses lines
    expect(ink.strokes(k).single.length, 11);
  });
}
