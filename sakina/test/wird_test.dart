import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/screens/hifz/hifz_screen.dart';
import 'package:sakina/screens/shell.dart';
import 'package:sakina/services/prayer.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/state/hifz_state.dart';
import 'package:sakina/state/wird_state.dart';
import 'package:sakina/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;
  late WirdState w;
  var now = DateTime(2026, 12, 23, 10);

  setUpAll(() async {
    await Quran.load();
    final sans = FontLoader(kSans);
    for (final f in const ['assets/fonts/IBMPlexSansArabic-Bold.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf', 'assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-SemiBold.ttf']) {
      sans.addFont(rootBundle.load(f));
    }
    await sans.load();
    await (FontLoader(kAmiri)..addFont(rootBundle.load('assets/fonts/Amiri-Regular.ttf'))).load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await prefs.clear();
    now = DateTime(2026, 12, 23, 10);
    app = AppState();
    w = WirdState(app)..clock = () => now;
  });

  void begin(int per, {bool split = false}) {
    w.pick(wirdPresets.first);
    w.updateDraft((d) => d
      ..per = per
      ..split = split);
    w.start();
  }

  void readAll() => w.today.where((p) => !w.isRead(p)).toList().forEach(app.setPage);

  test('the portion stays put as its pages are read', () {
    begin(5);
    expect(w.today, [1, 2, 3, 4, 5]);
    app.setPage(1);
    app.setPage(2);
    expect(w.today, [1, 2, 3, 4, 5]);
    expect(w.readToday, 2);
    expect(w.allDone, isFalse);
  });

  test('a missed day does not pile up, and ends the streak', () {
    begin(5);
    readAll();
    expect(w.streak, 1);
    now = now.add(const Duration(days: 1));
    expect(w.today, [6, 7, 8, 9, 10]);
    readAll();
    expect(w.streak, 2);
    now = now.add(const Duration(days: 2));
    expect(w.streak, 0);
    expect(w.today, [11, 12, 13, 14, 15]);
    readAll();
    expect(w.streak, 1);
  });

  test('unticking a completed part takes the day back from the streak', () {
    begin(5, split: true);
    readAll();
    expect(w.streak, 1);
    w.toggle(w.tasks.last);
    expect(w.isRead(5), isFalse);
    expect(w.streak, 0);
    w.toggle(w.tasks.last);
    expect(w.streak, 1);
  });

  test('the parts after the prayers cover the portion once', () {
    begin(87, split: true);
    final t = w.tasks;
    expect([for (final x in t) x.pages.length], [18, 18, 17, 17, 17]);
    expect([for (final x in t) ...x.pages], w.today);
  });

  test('changing the amount keeps what was read today', () {
    begin(5);
    app.setPage(1);
    app.setPage(2);
    app.setKhatmaDaily(10);
    expect(w.today, [for (var p = 1; p <= 10; p++) p]);
    app.setKhatmaDaily(3);
    expect(w.today, [1, 2, 3]);
  });

  test('starts where the khatma has got to, or over when asked', () {
    app.markPages([for (var p = 1; p <= 100; p++) p], read: true);
    begin(5);
    expect(w.today.first, 101);
    w.edit();
    w.updateDraft((d) => d.restart = true);
    w.start();
    expect(w.today.first, 1);
    expect(app.khatmaNo, 1);
  });

  test('the last days, and a new khatma', () {
    app.markPages([for (var p = 1; p <= 601; p++) p], read: true);
    begin(5);
    expect(w.today, [602, 603, 604]);
    readAll();
    expect(w.finished, isTrue);
    w.newKhatma();
    expect(app.khatmaNo, 2);
    expect(w.today, [1, 2, 3, 4, 5]);
  });

  test('the plan is there after a restart', () {
    begin(5, split: true);
    app.setPage(1);
    final again = WirdState(app)..clock = () => now;
    expect(again.active, isTrue);
    expect(again.split, isTrue);
    expect(again.today, w.today);
  });

  testWidgets('plans → setup → dashboard on a small phone', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    w.show(true);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: app),
        ChangeNotifierProvider.value(value: w),
        ChangeNotifierProvider(create: (_) => HifzState()),
        ChangeNotifierProvider(create: (_) => ShellController()),
        ChangeNotifierProvider(create: (_) => PrayerService(app)),
      ],
      child: MaterialApp(
        theme: buildTheme(Sk.light),
        home: const Directionality(textDirection: TextDirection.rtl, child: RepaintBoundary(key: Key('shot'), child: Scaffold(body: HifzScreen()))),
      ),
    ));
    await t.pumpAndSettle();
    // WIRD_SHOTS=dir writes pictures of the screens.
    Future<void> shot(String name) async {
      final dir = Platform.environment['WIRD_SHOTS'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await t.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    expect(find.text('خطط الورد'), findsOneWidget);
    await shot('w1');
    await t.tap(find.text('جزء كل يوم'));
    await t.pumpAndSettle();
    expect(find.text('وردك اليومي'), findsOneWidget);
    await shot('w2');
    w.start();
    await t.pumpAndSettle();
    expect(find.text('بعد الفجر'), findsOneWidget);
    expect(w.today.length, 20);
    for (var p = 1; p <= 6; p++) {
      app.setPage(p);
    }
    await t.pumpAndSettle();
    await shot('w3');
  });
}
