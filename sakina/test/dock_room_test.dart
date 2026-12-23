import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/screens/mushaf/follow_bar.dart';
import 'package:sakina/screens/mushaf/mushaf_screen.dart';
import 'package:sakina/screens/shell.dart';
import 'package:sakina/services/audio.dart';
import 'package:sakina/services/mushaf_source.dart';
import 'package:sakina/services/mutashabih.dart';
import 'package:sakina/services/prayer.dart';
import 'package:sakina/services/recitation_follow.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The reader's page keeps every line above the recitation dock.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pageNo = 523;
  final f = RecitationFollow.I;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await Quran.load();
    await MushafSource.I.loadBundled();
    await (FontLoader('QCF2_$pageNo')..addFont(rootBundle.load('assets/mushaf/p$pageNo.ttf'))).load();
  });

  testWidgets('no line is under the dock, with or without the similar-ayah notice', (t) async {
    final report = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.exceptionAsString().contains('overflowed by')) report?.call(d);
    };
    addTearDown(() => FlutterError.onError = report);
    t.view.physicalSize = const Size(393, 852);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(t.view.reset);
    final app = AppState()..setPage(pageNo);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: app),
        ChangeNotifierProvider.value(value: f),
        ChangeNotifierProvider.value(value: AudioService.I),
        ChangeNotifierProvider(create: (_) => PrayerService(app)),
        ChangeNotifierProvider(create: (_) => ShellController()),
      ],
      child: MaterialApp(theme: buildTheme(Sk.darkGold).copyWith(platform: TargetPlatform.iOS), home: const Scaffold(body: MushafScreen())),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    final rows = find.byWidgetPredicate((w) => w is Row && w.key is GlobalObjectKey);
    double lastLine() => [for (final e in rows.evaluate()) e.renderObject! as RenderBox].map((b) => b.localToGlobal(Offset(0, b.size.height)).dy).reduce((a, b) => a > b ? a : b);
    await settle();
    expect(rows, findsWidgets);
    final open = lastLine();

    f.openDock(Quran.I.firstAyahOnPage(pageNo));
    await settle();
    double dockTop() => t.getTopLeft(find.byType(RecitationDock)).dy;
    expect(open, greaterThan(dockTop())); // what the dock used to cover
    expect(lastLine(), lessThanOrEqualTo(dockTop()));

    f.drift = Drift(Quran.I.firstAyahOnPage(pageNo), Quran.I.byId(100));
    f.setPeek(true);
    await settle();
    expect(lastLine(), lessThanOrEqualTo(dockTop()));

    f.dismissDrift();
    await f.closeDock();
    await settle();
    expect(lastLine(), closeTo(open, .5));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4));
  });
}
