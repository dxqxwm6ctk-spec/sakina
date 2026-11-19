import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/azkar.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/services/audio.dart';
import 'package:sakina/services/azkar_audio.dart';
import 'package:sakina/services/mushaf_source.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/state/hifz_state.dart';
import 'package:sakina/state/tasmee_matcher.dart';
import 'package:sakina/util/arabic.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    await Quran.load();
    await Azkar.load();
  });

  group('Quran data', () {
    test('counts', () {
      final q = Quran.I;
      expect(q.ayat.length, 6236);
      expect(q.surahs.length, 114);
      expect(q.juzStart.length, 30);
      expect(q.rubStart.length, 240);
      for (var p = 1; p <= 604; p++) {
        expect(q.ayatStartingOn(p), isNotEmpty, reason: 'page $p');
      }
    });

    test('page 595 matches the reference screenshot', () {
      final q = Quran.I;
      expect(q.firstAyahOnPage(595).key, '90:19');
      expect(q.headerSurahOfPage(595).name, 'الشمس');
      expect(q.juzOfPage(595), 30);
      expect(q.at(91, 1).lineStart, 4);
    });

    test('juz starts match the design index', () {
      final q = Quran.I;
      expect([for (var j = 1; j <= 10; j++) q.juzStartPage(j)], [1, 22, 42, 62, 82, 102, 121, 142, 162, 182]);
      expect(q.byId(q.juzStart[3]).key, '3:92');
    });

    test('surah metadata', () {
      final q = Quran.I;
      expect(q.surah(2).page, 2);
      expect(q.surah(18).page, 293);
      expect(q.surah(114).page, 604);
      expect(q.surah(1).meccan, isTrue);
      expect(q.surah(2).meccan, isFalse);
    });
  });

  group('offline Mushaf layout', () {
    test('page 595 has the printed structure', () {
      final l = MushafSource.I.offline(595);
      expect(l.lines.length, 15);
      final kinds = l.lines.map((x) => x.kind).toList();
      expect(kinds[0], LineKind.text);
      expect(kinds[1], LineKind.header);
      expect(l.lines[1].surah, 91);
      expect(kinds[2], LineKind.basmala);
      expect(kinds.sublist(3, 10).every((k) => k == LineKind.text), isTrue);
      expect(kinds[10], LineKind.header);
      expect(l.lines[10].surah, 92);
      expect(kinds[11], LineKind.basmala);
      expect(kinds.sublist(12).every((k) => k == LineKind.text), isTrue);
      expect(l.lines[0].words.every((w) => w.surah == 90), isTrue);
      expect(l.lines[0].words.last.isEnd, isTrue);
    });

    test('pages respect KFGQPC line ranges', () {
      for (final p in [1, 2, 3, 50, 77, 187, 293, 440, 582, 604]) {
        final l = MushafSource.I.offline(p);
        for (final (i, line) in l.lines.indexed) {
          for (final w in line.words) {
            final a = Quran.I.at(w.surah, w.ayah);
            expect(i + 1 >= a.lineStart && i + 1 <= a.lineEnd, isTrue, reason: 'page $p line ${i + 1} ${a.key}');
          }
        }
        expect(l.lines.expand((x) => x.words).where((w) => w.isEnd).length, Quran.I.ayatOnPage(p).length, reason: 'page $p');
      }
    });

    test('Fatiha and at-Tawbah headers have no basmala line', () {
      expect(MushafSource.I.offline(1).lines.first.kind, LineKind.header);
      final kinds = MushafSource.I.offline(Quran.I.surah(9).page).lines.map((l) => l.kind).toList();
      expect(kinds.contains(LineKind.basmala), isFalse);
    });
  });

  group('Hifz', () {
    test('plan pages', () {
      expect(HifzState.planPages('amma', 'amma').length, 23);
      final full = HifzState.planPages('full', 'amma');
      expect(full.length, 604);
      expect(full.first, 582);
      expect(HifzState.planPages('full', 'fatiha').first, 1);
    });

    test('tasks: new, near and far review', () {
      final h = HifzState();
      h.pick(hifzPresets[0]);
      h.start();
      h.plan!.done = 20;
      final tasks = h.tasks;
      expect(tasks.map((t) => t.key), ['new', 'near', 'far']);
      expect(tasks.first.page, HifzState.planPages('full', 'amma')[20]);
      h.toggleTask('new');
      h.nextDay();
      expect(h.plan!.done, 21);
      expect(h.plan!.day, 2);
    });

    test('estimate', () {
      final from = DateTime(2026, 9, 30);
      expect(HifzState.estimate(604, 0, 1, 7, from: from).span, '٢٠ شهراً');
      expect(HifzState.estimate(604, 0, 1, 7, from: from).date, 'أيار ٢٠٢٨');
      expect(HifzState.estimate(604, 0, .5, 6, from: from).span, '٣٫٩ سنة');
      expect(HifzState.estimate(23, 0, 1, 7, from: from).span, '٣ أسابيع');
    });
  });

  group('Tasmee matcher', () {
    test('accepts imlaei recognition of Uthmani text', () {
      final m = TasmeeMatcher([Quran.I.at(1, 1), Quran.I.at(1, 2)]);
      m.apply('بسم الله الرحمن الرحيم الحمد لله رب العالمين', isFinal: true);
      expect(m.mistakes, 0);
      expect(m.done, isTrue);
    });

    test('flags a wrong word', () {
      final m = TasmeeMatcher([Quran.I.at(1, 2)]);
      expect(m.apply('الحمد لله رب الناس', isFinal: true), isNotNull);
      expect(m.mistakes, 1);
    });
  });

  group('Arabic helpers', () {
    test('digits', () {
      expect(ar(595), '٥٩٥');
      expect(ar('1.5'), '١٫٥');
    });
    test('normalise', () {
      expect(normalizeArabic('ٱلرَّحۡمَٰنِ'), 'الرحمن');
      expect(normalizeArabic('إِيَّاكَ'), 'اياك');
    });
    test('root search', () {
      final re = rootPattern('رحم');
      expect(re.hasMatch(normalizeArabic('رَحۡمَتِي')), isTrue);
      expect(re.hasMatch(normalizeArabic('ٱلرَّحِيمِ')), isTrue);
      expect(re.hasMatch(normalizeArabic('ٱلۡحَمۡدُ')), isFalse);
    });
  });

  test('azkar', () {
    expect(Azkar.main.map((c) => c.id), ['evening', 'morning', 'prayer', 'sleep', 'wake', 'quran']);
    expect(Azkar.byId('morning').items.length, greaterThan(20));
  });

  test('Hisn al-Muslim index: parse and match categories', () {
    const body = '\uFEFF{"العربية":[{"ID":1,"TITLE":"أذكار الاستيقاظ من النوم","AUDIO_URL":"http://www.hisnmuslim.com/audio/ar/1.mp3"},'
        '{"ID":27,"TITLE":"أذكار الصباح والمساء","AUDIO_URL":"http://www.hisnmuslim.com/audio/ar/27.mp3"},'
        '{"ID":28,"TITLE":"أذكار النوم","AUDIO_URL":"http://www.hisnmuslim.com/audio/ar/28.mp3"},'
        '{"ID":7,"TITLE":"دعاء دخول الخلاء","AUDIO_URL":"http://www.hisnmuslim.com/audio/ar/7.mp3"}]}';
    final list = AzkarAudio.parse(body);
    expect(list.length, 4);
    expect(AzkarAudio.match(list, const AzkarCategory('morning', 'أذكار الصباح', []))!.file, '27.mp3');
    expect(AzkarAudio.match(list, const AzkarCategory('evening', 'أذكار المساء', []))!.file, '27.mp3');
    expect(AzkarAudio.match(list, const AzkarCategory('sleep', 'أذكار النوم', []))!.file, '28.mp3');
    expect(AzkarAudio.match(list, const AzkarCategory('wake', 'أذكار الاستيقاظ', []))!.file, '1.mp3');
    expect(AzkarAudio.match(list, const AzkarCategory('c3', 'دعاء دخول الخلاء', []))!.file, '7.mp3');
    expect(AzkarAudio.match(list, const AzkarCategory('quran', 'أدعية من القرآن', [])), isNull);
    expect(list.first.https, startsWith('https://'));
  });

  test('mp3quran reciters: one entry per recording, riwaya and partial lists', () {
    final j = {
      'reciters': [
        {
          'id': 123, 'name': 'ماهر المعيقلي',
          'moshaf': [
            {'id': 1, 'name': 'حفص عن عاصم - مرتل', 'server': 'https://server12.mp3quran.net/maher/', 'surah_total': 114,
             'surah_list': List.generate(114, (i) => i + 1).join(',')},
            {'id': 21, 'name': 'رواية ورش عن نافع - مرتل', 'server': 'https://server12.mp3quran.net/maher/warsh', 'surah_list': '1,2,112,113,114'},
          ]
        },
        {
          'id': 7, 'name': 'مشاري راشد العفاسي',
          'moshaf': [{'id': 1, 'name': 'حفص عن عاصم - مرتل', 'server': 'https://server8.mp3quran.net/afs/', 'surah_list': '1,2'}]
        },
      ]
    };
    final list = parseMp3QuranReciters(j, defaultReciters);
    expect(list.length, 2); // Alafasy (Hafs, murattal) is already a Quran.com reciter
    final hafs = list.firstWhere((r) => r.riwaya == 'حفص');
    expect(hafs.surahs, isNull);
    expect(hafs.total, 114);
    final warsh = list.firstWhere((r) => r.riwaya != 'حفص');
    expect(warsh.riwaya, 'ورش عن نافع');
    expect(warsh.server, endsWith('/'));
    expect(warsh.total, 5);
    expect(warsh.has(3), isFalse);
    expect(Reciter.fromJson(warsh.toJson()).surahs, warsh.surahs);
  });
}
