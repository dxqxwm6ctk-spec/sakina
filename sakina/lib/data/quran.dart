import 'dart:convert';

import 'package:flutter/services.dart';

import '../l10n/tr.dart';
import '../util/arabic.dart';

/// One ayah from the bundled KFGQPC Uthmanic Hafs v18 data (Madinah Mushaf 1421H layout).
class Ayah {
  Ayah(this.id, this.surah, this.number, this.page2, this.lineStart, this.lineEnd, this.juz, this.text, this.plain)
      : norm = normalizeArabic(plain);
  final int id; // 1..6236
  final int surah, number, page2, lineStart, lineEnd, juz;

  /// Page in the 1405 Madinah edition (0 until its layout is loaded).
  int page1 = 0;

  /// Page in the edition being read (1422 by default, 1405 when chosen).
  int get page => Quran.edition == 1 && page1 > 0 ? page1 : page2;
  final String text; // Uthmani text for the UthmanicHafs font (no end marker)
  final String plain; // imlaei text without diacritics
  final String norm; // normalised for search
  String get key => '$surah:$number';
}

class Surah {
  Surah(this.n, this.nameAr, this.uthmani, this.en, this.meccan, this.verses, this.start);
  final int n, verses, start;
  int get page => Quran.I.byId(start).page;
  final String nameAr, uthmani, en;

  /// Name in the app language (transliterated in English).
  String get name => L10n.en ? en : nameAr;
  final bool meccan;
  int get end => start + verses - 1;
  String get typeLabel => meccan ? 'مكية' : 'مدنية';
}

const juzNames = [
  'الم', 'سيقول', 'تلك الرسل', 'لن تنالوا', 'والمحصنات', 'لا يحب الله', 'وإذا سمعوا', 'ولو أننا', 'قال الملأ', 'واعلموا',
  'يعتذرون', 'وما من دابة', 'وما أبرئ', 'ربما', 'سبحان الذي', 'قال ألم', 'اقترب للناس', 'قد أفلح', 'وقال الذين', 'أمن خلق',
  'اتل ما أوحي', 'ومن يقنت', 'وما لي', 'فمن أظلم', 'إليه يرد', 'حم', 'قال فما خطبكم', 'قد سمع الله', 'تبارك الذي', 'عم',
];

class Quran {
  Quran._(this.ayat, this.surahs, this.juzStart, this.rubStart, this.sajda) {
    for (var p = 1; p <= 604; p++) {
      _pageAyat2[p] = [];
    }
    for (final a in ayat) {
      _pageAyat2[a.page2]!.add(a);
    }
  }

  static late Quran I;

  /// Mushaf edition being read: 2 = Madinah 1422 (QCF v2, shipped), 1 = Madinah 1405 (QCF v1).
  static int edition = 2;

  /// Sets each ayah's page in the 1405 edition (the page where its first word is).
  void setPages1(Map<int, int> ayahPage) {
    _pageAyat1.clear();
    for (var p = 1; p <= 604; p++) {
      _pageAyat1[p] = [];
    }
    for (final a in ayat) {
      a.page1 = ayahPage[a.id] ?? a.page2;
      _pageAyat1[a.page1]!.add(a);
    }
  }

  final List<Ayah> ayat;
  final List<Surah> surahs;
  final List<int> juzStart; // 30 ayah ids
  final List<int> rubStart; // 240 ayah ids (hizb quarters)
  final Set<int> sajda;
  final Map<int, List<Ayah>> _pageAyat2 = {}, _pageAyat1 = {};
  Map<int, List<Ayah>> get _pageAyat => edition == 1 && _pageAyat1.isNotEmpty ? _pageAyat1 : _pageAyat2;

  static const pages = 604;

  static Future<void> load() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/data/quran.json')) as Map<String, dynamic>;
    var id = 0;
    final ayat = (raw['ayat'] as List).map((e) {
      final l = e as List;
      id++;
      return Ayah(id, l[0], l[1], l[2], l[3], l[4], l[5], l[6], l[7]);
    }).toList();
    final surahs = (raw['surahs'] as List)
        .map((e) => Surah(e['n'], e['name'], e['uthmani'], e['en'], e['type'] == 'm', e['verses'], e['start']))
        .toList();
    I = Quran._(ayat, surahs, List<int>.from(raw['juz']), List<int>.from(raw['rub']), Set<int>.from(raw['sajda']));
  }

  Ayah byId(int id) => ayat[id - 1];
  Ayah at(int surah, int number) => ayat[surahs[surah - 1].start + number - 2];
  Ayah? tryAt(int surah, int number) {
    if (surah < 1 || surah > 114) return null;
    final s = surahs[surah - 1];
    if (number < 1 || number > s.verses) return null;
    return at(surah, number);
  }

  Surah surah(int n) => surahs[n - 1];

  /// Ayat that start on page [p].
  List<Ayah> ayatStartingOn(int p) => _pageAyat[p] ?? const [];

  /// First ayah on page [p]. In the Madinah Mushaf every page ends at an ayah end,
  /// so no ayah carries over between pages.
  Ayah firstAyahOnPage(int p) => ayatStartingOn(p).first;
  Ayah lastAyahOnPage(int p) => ayatStartingOn(p).last;

  Surah surahOfPage(int p) => surah(firstAyahOnPage(p).surah);

  /// Surah named in the Mushaf's top bar: the first surah that begins on the page,
  /// otherwise the surah the page continues (page 595 → الشمس, as in print).
  Surah headerSurahOfPage(int p) {
    for (final a in ayatStartingOn(p)) {
      if (a.number == 1) return surah(a.surah);
    }
    return surahOfPage(p);
  }

  int juzOfPage(int p) {
    var j = 1;
    for (var i = 0; i < 30; i++) {
      if (byId(juzStart[i]).page <= p) j = i + 1;
    }
    return j;
  }

  int juzStartPage(int j) => byId(juzStart[j - 1]).page;

  /// Hizb (1..60) of the given ayah.
  int hizbOfAyah(int id) {
    var q = 0;
    for (var i = 0; i < rubStart.length; i++) {
      if (rubStart[i] <= id) q = i;
    }
    return q ~/ 4 + 1;
  }

  int hizbOfPage(int p) => hizbOfAyah(firstAyahOnPage(p).id);

  /// Hizb (1..60) whose first ayah is on page [p], for the «الحزب» page badge.
  int? hizbStartingOnPage(int p) {
    for (var h = 0; h < 60; h++) {
      if (byId(rubStart[h * 4]).page == p) return h + 1;
    }
    return null;
  }

  int juzOfAyah(int id) {
    var j = 1;
    for (var i = 0; i < 30; i++) {
      if (juzStart[i] <= id) j = i + 1;
    }
    return j;
  }

  List<Ayah> ayatOnPage(int p) => ayatStartingOn(p);

  List<int> range(int a, int b) => [for (var i = a; i <= b; i++) i];
}
