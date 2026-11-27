import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/quran.dart';
import '../util/arabic.dart';
import 'files.dart';
import '../l10n/tr.dart';

class TafsirBook {
  const TafsirBook(this.id, this.name);
  final int id;
  final String name;
}

/// Quran.com tafsir resources (Arabic).
final tafsirBooks = [
  TafsirBook(16, tr('الميسّر')),
  TafsirBook(14, tr('ابن كثير')),
  TafsirBook(91, tr('السعدي')),
  TafsirBook(15, tr('الطبري')),
];

class TafsirService extends ChangeNotifier {
  TafsirService._();
  static final I = TafsirService._();
  static const _api = 'https://api.quran.com/api/v4';

  /// book -> surah -> ayah -> text
  final Map<int, Map<int, Map<int, String>>> _mem = {};
  final Map<String, Future<Map<int, String>>> _pending = {};

  String _rel(int book, int surah) => 'tafsir/$book/$surah.json';

  static String stripHtml(String s) => s
      .replaceAll(RegExp(r'<br\s*/?>'), '\n')
      .replaceAll(RegExp(r'</p>'), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  Future<Map<int, String>> surah(int book, int s) {
    final hit = _mem[book]?[s];
    if (hit != null) return Future.value(hit);
    return _pending['$book/$s'] ??= _load(book, s).whenComplete(() => _pending.remove('$book/$s'));
  }

  Future<Map<int, String>> _load(int book, int s) async {
    final f = await Files.file(_rel(book, s));
    if (f != null && await f.exists()) {
      final m = (jsonDecode(await f.readAsString()) as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), v as String));
      return (_mem[book] ??= {})[s] = m;
    }
    final out = <int, String>{};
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
