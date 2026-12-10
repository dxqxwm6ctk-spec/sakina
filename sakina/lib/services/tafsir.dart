import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/quran.dart';
import '../util/arabic.dart';
import 'files.dart';
import '../l10n/tr.dart';
import '../state/app_state.dart';

class TafsirBook {
  const TafsirBook(this.id, this.name);
  final int id;
  final String name;
}

/// Quran.com tafsir resources (Arabic).
final tafsirBooks = [
  TafsirBook(16, tr('الميسّر')),
  TafsirBook(91, tr('السعدي')),
  TafsirBook(14, tr('ابن كثير')),
  TafsirBook(15, tr('الطبري')),
];

/// A tafsir or translation from the Quran.com catalogue. Translations use negative ids.
class LibBook {
  const LibBook(this.id, this.name, this.author, this.lang);
  final int id;
  final String name, author, lang;
  bool get isTranslation => id < 0;
  static const _rtl = {'arabic', 'urdu', 'persian', 'farsi', 'pashto', 'kurdish', 'uyghur', 'divehi', 'hebrew', 'sindhi'};
  bool get rtl => _rtl.contains(lang.toLowerCase());
  Map<String, dynamic> toJson() => {'i': id, 'n': name, 'a': author, 'l': lang};
  static LibBook fromJson(Map<String, dynamic> j) => LibBook(j['i'], j['n'], j['a'] ?? '', j['l'] ?? '');
}

class TafsirService extends ChangeNotifier {
  TafsirService._() {
    _ensureBundled(16);
  }
  static final I = TafsirService._();
  static const _api = 'https://api.quran.com/api/v4';

  /// book -> surah -> ayah -> text
  final Map<int, Map<int, Map<int, String>>> _mem = {};
  final Map<String, Future<Map<int, String>>> _pending = {};

  Future<void> preload() async {
    await _ensureBundled(16);
    await _ensureBundled(91);
  }

  Future<void> _ensureBundled(int book) async {
    if (_mem[book] != null) return;
    try {
      final str = await rootBundle.loadString('assets/data/tafsir_$book.json');
      final raw = jsonDecode(str) as Map<String, dynamic>;
      final bookMap = <int, Map<int, String>>{};
      raw.forEach((sStr, ayahs) {
        final sNum = int.tryParse(sStr) ?? 0;
        final aMap = <int, String>{};
        (ayahs as Map<String, dynamic>).forEach((aStr, text) {
          final aNum = int.tryParse(aStr) ?? 0;
          aMap[aNum] = text.toString();
        });
        bookMap[sNum] = aMap;
      });
      _mem[book] = bookMap;
    } catch (_) {}
  }

  String _rel(int book, int surah) => 'tafsir/$book/$surah.json';

  // --------------------------------------------------------- library

  List<LibBook> tafsirCatalog = [], translationCatalog = [];

  /// Books shown in the ayah sheet, in order (tafsir ids, translations negative).
  List<int> get added => [for (final x in prefs.getStringList('libBooks') ?? const ['-20', '16', '14', '91', '15']) ?int.tryParse(x)];

  void setAdded(List<int> ids) {
    prefs.setStringList('libBooks', [for (final x in ids) '$x']);
    notifyListeners();
  }

  void toggleAdded(int id) {
    final a = added;
    if (!a.remove(id)) a.add(id);
    setAdded(a);
  }

  LibBook? book(int id) {
    for (final b in [...tafsirCatalog, ...translationCatalog]) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// Display name: the known Arabic names for the classic tafsirs, otherwise the catalogue's.
  String bookName(int id) {
    if (id == -20) return 'Saheeh International';
    for (final b in tafsirBooks) {
      if (b.id == id) return tr(b.name);
    }
    return book(id)?.name ?? '#$id';
  }

  bool isRtl(int id) => id > 0 ? (book(id)?.rtl ?? true) : (book(id)?.rtl ?? false);

  /// Loads (cached, then online) the Quran.com tafsir and translation lists.
  Future<void> loadCatalog() async {
    List<LibBook> read(String k) => [for (final e in jsonDecode(prefs.getString(k) ?? '[]') as List) LibBook.fromJson(e)];
    tafsirCatalog = read('catTafsir');
    translationCatalog = read('catTrans');
    notifyListeners();
    Future<List<LibBook>> fetch(String kind, int sign) async {
      final r = await getOk('$_api/resources/$kind?language=${L10n.en ? 'en' : 'ar'}');
      return [
        for (final e in (jsonDecode(utf8.decode(r.bodyBytes))[kind] as List))
          LibBook(sign * (e['id'] as int), ((e['translated_name'] is Map ? e['translated_name']['name'] : null) ?? e['name'] ?? '').toString(),
              (e['author_name'] ?? '').toString(), (e['language_name'] ?? '').toString()),
      ];
    }

    try {
      tafsirCatalog = await fetch('tafsirs', 1);
      prefs.setString('catTafsir', jsonEncode([for (final b in tafsirCatalog) b.toJson()]));
      translationCatalog = await fetch('translations', -1);
      prefs.setString('catTrans', jsonEncode([for (final b in translationCatalog) b.toJson()]));
      notifyListeners();
    } catch (e) {
      debugPrint('library catalogue: $e');
    }
  }

  static String stripHtml(String s) => s
      .replaceAll(RegExp(r'<br\s*/?>'), '\n')
      .replaceAll(RegExp(r'</p>'), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  Future<Map<int, String>> surah(int book, int s) async {
    final hit = _mem[book]?[s];
    if (hit != null) return hit;
    await _ensureBundled(book);
    final bundledHit = _mem[book]?[s];
    if (bundledHit != null) return bundledHit;
    return _pending['$book/$s'] ??= _load(book, s).whenComplete(() => _pending.remove('$book/$s'));
  }

  Future<Map<int, String>> _load(int book, int s) async {
    final f = await Files.file(_rel(book, s));
    if (f != null && await f.exists()) {
      final m = (jsonDecode(await f.readAsString()) as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), v as String));
      return (_mem[book] ??= {})[s] = m;
    }
    final out = <int, String>{};
    if (book < 0) {
      // Translation: one text per ayah, in order; footnote markers removed.
      final r = await getOk('$_api/quran/translations/${-book}?chapter_number=$s');
      final list = (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['translations'] as List;
      for (final (i, t) in list.indexed) {
        out[i + 1] = stripHtml((t['text'] as String? ?? '').replaceAll(RegExp(r'<sup[^>]*>.*?</sup>'), ''));
      }
      await f?.writeAsString(jsonEncode(out.map((k, v) => MapEntry('$k', v))));
      return (_mem[book] ??= {})[s] = out;
    }
    int? page = 1;
    while (page != null) {
      final r = await getOk('$_api/tafsirs/$book/by_chapter/$s?per_page=50&page=$page');
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      for (final t in (j['tafsirs'] as List)) {
        final key = (t['verse_key'] as String).split(':');
        out[int.parse(key[1])] = stripHtml(t['text'] as String? ?? '');
      }
      page = (j['pagination'] as Map?)?['next_page'] as int?;
    }
    await f?.writeAsString(jsonEncode(out.map((k, v) => MapEntry('$k', v))));
    return (_mem[book] ??= {})[s] = out;
  }

  /// Tafsir text for an ayah. Books like Ibn Kathir explain a group of ayat
  /// once; the group's text is returned with its range.
  Future<(String, String?)> ayah(int book, Ayah a) async {
    final m = await surah(book, a.surah);
    final own = m[a.number] ?? '';
    if (own.isNotEmpty) return (own, null);
    for (var n = a.number - 1; n >= 1; n--) {
      final t = m[n] ?? '';
      if (t.isNotEmpty) return (t, tr('تفسير الآيات {0}–{1}', [ar(n), ar(a.number)]));
    }
    return ('', null);
  }

  /// Muyassar text if already in memory (used in the ayah sheet without waiting).
  String? cachedMuyassar(Ayah a) => _mem[16]?[a.surah]?[a.number];

  // --------------------------------------------------------- download

  int downloading = 0; // book id being downloaded
  int progress = 0;

  Future<int> downloadedSurahs(int book) async {
    if (book == 16 || book == 91) return 114;
    var c = 0;
    for (var s = 1; s <= 114; s++) {
      if (await Files.exists(_rel(book, s))) c++;
    }
    return c;
  }

  Future<bool> download(int book) async {
    if (downloading != 0 || kIsWeb) return false;
    downloading = book;
    progress = 0;
    notifyListeners();
    var ok = true;
    for (var s = 1; s <= 114; s++) {
      try {
        await surah(book, s);
      } catch (_) {
        ok = false;
      }
      progress = s;
      notifyListeners();
    }
    downloading = 0;
    notifyListeners();
    return ok;
  }

  /// Offline search over downloaded tafsir text.
  Future<List<(Ayah, String)>> search(int book, String q, {int limit = 60}) async {
    final n = normalizeArabic(q);
    if (n.length < 2) return [];
    final out = <(Ayah, String)>[];
    for (var s = 1; s <= 114 && out.length < limit; s++) {
      Map<int, String>? m = _mem[book]?[s];
      if (m == null && await Files.exists(_rel(book, s))) m = await surah(book, s);
      if (m == null) continue;
      for (final e in m.entries) {
        if (normalizeArabic(e.value).contains(n)) {
          out.add((Quran.I.at(s, e.key), e.value));
          if (out.length >= limit) break;
        }
      }
    }
    return out;
  }
}
