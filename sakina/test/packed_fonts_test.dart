import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/services/mushaf_source.dart';
import 'package:sakina/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await Quran.load();
    await MushafSource.I.loadBundled();
  });

  test('a page\'s font unpacks with its whole run of twenty pages', () async {
    final s = MushafSource.I;
    expect(s.fontReady(604), isFalse);
    expect(s.cached(604), isNull); // not drawable before its font is there
    await s.ensureFont(604);
    // Runs are pages 1–20, 21–40, …, 581–600, then 601–604.
    for (final p in [601, 602, 604]) {
      expect(s.fontReady(p), isTrue, reason: 'page $p');
    }
    expect(s.fontReady(600), isFalse); // the run before
    expect(s.cached(604)?.isQcf, isTrue);
    expect((await s.load(602))?.isQcf, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2))); // registering fonts is slow under test
}
