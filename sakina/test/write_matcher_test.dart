import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/screens/mushaf/write_recite.dart';
import 'package:sakina/services/mushaf_source.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/state/write_matcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await Quran.load();
    await MushafSource.I.loadBundled();
  });

  test('every page lines its printed words up with the ayat\'s words', () {
    for (var p = 1; p <= 604; p++) {
      final l = MushafSource.I.page(p);
      final index = WriteRecite.I.register(p, l);
      final words = WriteRecite.I.matcher(p)!.words;
      final printed = [for (final line in l.lines) ...line.words.where((w) => !w.isEnd)];
      expect(index.length, printed.length, reason: 'page $p');
      // A few ayat are split over more printed words than their text has; the
      // standard spelling still gives those a word to match.
      expect(words.where((w) => w.norm.isEmpty && w.plainNorm.isEmpty), isEmpty, reason: 'page $p');
    }
    // Al-Baqara 182, as in the handwriting tests below.
    final words = WriteRecite.I.matcher(Quran.I.at(2, 182).page)!.words;
    final i = words.indexWhere((w) => w.matches('جنفا'));
    expect(i, greaterThan(0));
    expect(words[i - 1].matches('موص'), isTrue);
    expect(words[i + 1].matches('أو'), isTrue);
  });

  // البقرة ١٨٢: فَمَنْ خَافَ مِن مُّوصٍ جَنَفًا أَوْ إِثْمًا
  WriteMatcher m() => WriteMatcher([
    WriteWord('فَمَنْ', 'فمن'),
    WriteWord('خَافَ', 'خاف'),
    WriteWord('مِن', 'من'),
    WriteWord('مُّوصٍ', 'موص'),
    WriteWord('جَنَفًا', 'جنفا'),
    WriteWord('أَوْ', 'أو'),
    WriteWord('إِثْمًا', 'إثما'),
  ]);

  test('words written right are revealed and the cursor moves on', () {
    final w = m();
    expect(w.apply(['فمن خاف']), {0: WriteMark.right, 1: WriteMark.right});
    expect(w.cursor, 2);
    w.apply(['من موص جنفا']);
    expect(w.cursor, 5);
    expect(w.right, 5);
    expect(w.wrong, 0);
  });

  test('the reading that fits the page wins over the first one', () {
    final w = m();
    w.apply(['فمن خاف']);
    // The recogniser's first guess is off; its second is the word on the page.
    w.apply(['منن', 'من']);
    expect(w.marks[2], WriteMark.right);
  });

  test('a wrong word is marked and a skipped word counts as wrong', () {
    final w = m();
    w.apply(['فمن قال']);
    expect(w.marks[1], WriteMark.wrong);
    expect(w.cursor, 2);
    w.apply(['موص']); // «من» left out
    expect(w.marks[2], WriteMark.wrong);
    expect(w.marks[3], WriteMark.right);
    expect(w.cursor, 4);
  });

  test('hint, undo and restart', () {
    final w = m();
    w.hint();
    expect(w.marks[0], WriteMark.hinted);
    w.apply(['خاف']);
    w.undo();
    expect(w.cursor, 1);
    w.undo();
    expect(w.cursor, 0);
    expect(w.marks, isEmpty);
    w.apply(['فمن']);
    w.reset();
    expect(w.cursor, 0);
    w.undo();
    expect(w.cursor, 1);
  });

  test('nothing readable changes nothing', () {
    final w = m();
    expect(w.apply(['', '...']), isEmpty);
    expect(w.canUndo, isFalse);
  });

  test('steps count readings, hints and restarts; undo takes one back', () {
    final w = m();
    expect(w.steps, 0);
    w.apply(['فمن خاف']);
    w.hint();
    expect(w.steps, 2);
    w.reset();
    expect(w.steps, 3);
    w.undo();
    expect(w.steps, 2);
    expect(w.marks[0], WriteMark.right);
  });

  test('the faint guide text is on by default', () {
    expect(WriteRecite.I.guide, isTrue);
  });
}
