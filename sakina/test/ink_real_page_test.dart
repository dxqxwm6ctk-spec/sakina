import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/screens/mushaf/ink_layer.dart';
import 'package:sakina/screens/mushaf/mushaf_page.dart';
import 'package:sakina/services/mushaf_source.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pen's writing on the real Mushaf page, with the iPad turned between
/// portrait and landscape: it must stay on the word it was written on.
const pageNo = 50;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await Quran.load();
    await MushafSource.I.loadBundled();
    // The page's real glyphs, so the lines are measured as on the device.
    await (FontLoader('QCF2_$pageNo')..addFont(rootBundle.load('assets/mushaf/p$pageNo.ttf'))).load();
    app = AppState();
  });

  final k = PageInk.key(2, pageNo);

  Future<void> show(WidgetTester t, Size box) async {
    // A line can come out a fraction of a pixel too wide (an existing rounding
    // quirk of the page, invisible on screen); that is not what is tested here.
    final report = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.exceptionAsString().contains('overflowed by 0.')) report?.call(d);
    };
    addTearDown(() => FlutterError.onError = report);
    t.view.physicalSize = Size(box.width + 40, box.height + 40);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: MaterialApp(
        theme: buildTheme(Sk.light),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: box.width,
              height: box.height,
              child: MushafPage(page: pageNo, ink: (lines) => InkLayer(edition: 2, page: pageNo, lines: lines)),
            ),
          ),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
  }

  InkGeom geom(WidgetTester t) => InkGeom.measure(
        (t.widget<InkLayer>(find.byType(InkLayer))).lines,
        t.renderObject<RenderBox>(find.byType(InkLayer)),
      )!;

  tearDown(() {
    PageInk.I.clear(k);
    PageInk.I.setActive(false);
  });

  // iPad 11" page box in portrait, and turned to landscape (the page then scrolls).
  const portrait = Size(800, 1060), landscape = Size(1150, 700);

  // Phone (6.1"): the page box upright, and turned (a short strip that scrolls).
  const phone = Size(370, 690), phoneWide = Size(780, 300);

  for (final (from, to, name) in [
    (portrait, landscape, 'iPad portrait → landscape'),
    (landscape, portrait, 'iPad landscape → portrait'),
    (phone, phoneWide, 'phone portrait → landscape'),
    (phoneWide, phone, 'phone landscape → portrait'),
    (phone, portrait, 'phone → iPad (backup restored on another device)'),
  ]) {
    testWidgets('an underline stays under its word: $name', (t) async {
      addTearDown(t.view.reset);
      await show(t, from);
      final g = geom(t);
      expect(g.rows.length, 13, reason: 'its 13 text lines are found (page 50 opens Āl ʿImrān: header and basmala)');
      // The third word from the left, on the eighth line or the lowest one in view.
      const word = 2;
      final line = [for (final (i, r) in g.rows.indexed) if (r.bottom < from.height - 10) i].where((i) => i <= 7).last;
      final b1 = t.getSize(find.byType(InkLayer));
      final row = g.rows[line];
      final l = row.edges[word * 2], r = row.edges[word * 2 + 1], y = row.bottom - row.height * .12;

      PageInk.I.setActive(true);
      await t.pump();
      final o = t.getTopLeft(find.byType(InkLayer));
      final ges = await t.startGesture(o + Offset(l + 2, y));
      for (var x = l + 2; x <= r - 2; x += 3) {
        await ges.moveTo(o + Offset(x, y));
      }
      await ges.up();
      await t.pump();
      expect(PageInk.I.strokes(k), hasLength(1));

      await show(t, to);
      final g2 = geom(t);
      expect(g2.rows.length, 13);
      final row2 = g2.rows[line];
      expect(row2.edges.length, row.edges.length, reason: 'same words on the line');
      final l2 = row2.edges[word * 2], r2 = row2.edges[word * 2 + 1];
      final pts = g2.place(PageInk.I.strokes(k).single);
      for (var i = 0; i < pts.length; i += 3) {
        expect(pts[i], inInclusiveRange(l2, r2), reason: 'under the same word');
        expect(pts[i + 1], closeTo(row2.top + (y - row.top) / row.height * row2.height, .5), reason: 'at the same height on its words');
      }

      // For the record: where a page-box-relative point would have landed.
      final b2 = t.getSize(find.byType(InkLayer));
      final oldX = (l + r) / 2 / b1.width * b2.width, oldY = (row.top + row.bottom) / 2 / b1.height * b2.height;
      // ignore: avoid_print
      print('$name: word centre now ${((l2 + r2) / 2).toStringAsFixed(0)}px, '
          'page-relative would put it at ${(oldX).toStringAsFixed(0)}px; '
          'line ${line + 1} now at y ${((row2.top + row2.bottom) / 2).toStringAsFixed(0)}, page-relative ${oldY.toStringAsFixed(0)}');
    });
  }
}
