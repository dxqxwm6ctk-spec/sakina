import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/screens/mushaf/follow_ink.dart';
import 'package:sakina/screens/mushaf/mushaf_page.dart';
import 'package:sakina/services/mushaf_source.dart';
import 'package:sakina/services/recitation_follow.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Word-by-word tracking of a recitation on the real Mushaf page.
/// FOLLOW_SHOTS=dir writes pictures of the page along the way.
const pageNo = 523;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;
  final f = RecitationFollow.I;
  final shots = Platform.environment['FOLLOW_SHOTS'];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await Quran.load();
    await MushafSource.I.loadBundled();
    await (FontLoader('QCF2_$pageNo')..addFont(rootBundle.load('assets/mushaf/p$pageNo.ttf'))).load();
    app = AppState();
  });

  tearDown(() async {
    f.active = false;
    await f.closeDock();
  });

  Future<void> show(WidgetTester t, Sk sk, {double inset = 0}) async {
    final report = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.exceptionAsString().contains('overflowed by 0.')) report?.call(d);
    };
    addTearDown(() => FlutterError.onError = report);
    t.view.physicalSize = const Size(390, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: MaterialApp(
        theme: buildTheme(sk),
        home: RepaintBoundary(
          key: const Key('shot'),
          child: ColoredBox(
            color: sk.page,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: ListenableBuilder(listenable: f, builder: (_, _) => MushafPage(page: pageNo, follow: true, bottomInset: inset)),
            ),
          ),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final img = await t.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage(pixelRatio: 2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  String say(int n) => f.words.take(n).map((w) => w.text).join(' ');

  for (final (sk, name) in [(Sk.light, 'light'), (Sk.darkGold, 'dark')]) {
    testWidgets('words are uncovered one after another ($name)', (t) async {
      f.openDock(Quran.I.firstAyahOnPage(pageNo), hidden: true);
      await t.pump(const Duration(milliseconds: 500));
      await show(t, sk);
      await shot(t, '$name-0-hidden');
      final front = FollowFront.I;
      expect(find.byType(FollowWordGlyph), findsWidgets);
      expect(front.reveal(0), 0);

      f.active = true;
      f.debugPartial(say(6));
      expect(f.pos, 6);
      // Handed over all at once, but shown in order: the last is still covered.
      for (var k = 0; k < 12; k++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(front.at, inExclusiveRange(0, 6));
      expect(front.reveal(5), 0);
      await t.pumpAndSettle();
      expect(front.at, 6);
      expect([for (var i = 0; i < 6; i++) front.settled(i)], everyElement(1));
      expect(front.reveal(6), 0);

      f.debugPartial(say(19));
      for (var k = 0; k < 85; k++) {
        await t.pump(const Duration(milliseconds: 16));
        if (front.at > 16.4) break;
      }
      await shot(t, '$name-1-moving');
      await t.pumpAndSettle();
      await shot(t, '$name-2-settled');

      f.toggleHide();
      await t.pump();
      await shot(t, '$name-3-visible');
    });
  }

  testWidgets('every line stays above the dock, at the same text size', (t) async {
    final row = find.byWidgetPredicate((w) => w is Row && w.key is GlobalObjectKey);
    double bottom() => row.evaluate().map((e) {
          final box = e.renderObject! as RenderBox;
          return MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size).bottom;
        }).reduce((a, b) => a > b ? a : b);
    double? size() => t.widget<Text>(find.descendant(of: row.first, matching: find.byType(Text)).first).style!.fontSize;
    await show(t, Sk.darkGold);
    expect(bottom(), greaterThan(650));
    final before = size()!;
    await show(t, Sk.darkGold, inset: 140);
    await shot(t, 'dock-inset');
    expect(bottom(), lessThanOrEqualTo(700 - 140 + .5));
    expect(size(), closeTo(before, 1));
    expect(find.byType(SingleChildScrollView), findsNothing);
  });

  testWidgets('following does not move the words', (t) async {
    await show(t, Sk.light);
    final row = find.byWidgetPredicate((w) => w is Row && w.key is GlobalObjectKey);
    List<Rect> rects() => [
          for (final e in row.evaluate())
            for (final c in (e.renderObject! as RenderFlex).getChildrenAsList()) MatrixUtils.transformRect(c.getTransformTo(null), Offset.zero & c.size),
        ];
    final before = rects();
    f.openDock(Quran.I.firstAyahOnPage(pageNo), hidden: true);
    await t.pump(const Duration(milliseconds: 500));
    expect(rects(), before);
  });
}
