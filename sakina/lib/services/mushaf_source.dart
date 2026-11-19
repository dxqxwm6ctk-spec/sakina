import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/quran.dart';
import '../util/arabic.dart';
import 'files.dart';

enum LineKind { header, basmala, text, empty }

class MWord {
  const MWord(this.glyph, this.surah, this.ayah, this.isEnd);
  final String glyph; // QCF v2 code (qcf layout) or Uthmani word/number (offline layout)
  final int surah, ayah;
  final bool isEnd;
}

class MLine {
  const MLine(this.kind, {this.surah = 0, this.words = const []});
  final LineKind kind;
  final int surah;
  final List<MWord> words;
}

class PageLayout {
  const PageLayout(this.page, this.lines, {this.fontFamily});
  final int page;
  final List<MLine> lines;

  /// QCF v2 page font family, or null for the offline Uthmani layout.
  final String? fontFamily;
  bool get isQcf => fontFamily != null;
  bool get isShort => page <= 2;
}

/// Loads Mushaf pages.
///
/// * Exact layout: word-level line data from the Quran.com API rendered with the
///   King Fahd Complex QCF v2 page fonts. Both are cached on the device after the
///   first view, and [downloadAll] fetches all 604 pages for full offline use.
/// * Offline fallback: the bundled KFGQPC Hafs text (page + line of every ayah),
///   laid out with the Uthmanic Hafs font; line breaks inside long ayat are balanced.
class MushafSource extends ChangeNotifier {
  MushafSource._();
  static final I = MushafSource._();

  static const _api = 'https://api.quran.com/api/v4';
  static List<String> fontUrls(int p) => [
    'https://verses.quran.com/fonts/quran/hafs/v2/ttf/p$p.ttf',
    'https://verses.quran.foundation/fonts/quran/hafs/v2/ttf/p$p.ttf',
    'https://raw.githubusercontent.com/nuqayah/qpc-fonts/master/mushaf-v2/QCF2${p.toString().padLeft(3, '0')}.ttf',
  ];

  final Map<int, PageLayout> _cache = {};
  final Map<int, Future<PageLayout>> _pending = {};
  final Set<String> _loadedFonts = {};
  final Map<int, PageLayout> _offline = {};

  /// Set to false when a network attempt fails, so we stop retrying constantly while offline.
  bool _online = true;
  DateTime _lastFail = DateTime(2000);

  PageLayout? cached(int p) => _cache[p];

  Future<PageLayout> load(int p) {
    final c = _cache[p];
    if (c != null && c.isQcf) return Future.value(c);
    return _pending[p] ??= _load(p).whenComplete(() => _pending.remove(p));
  }

  Future<PageLayout> _load(int p) async {
    try {
      final stored = await _fromDisk(p);
      if (stored != null) return _cache[p] = stored;
    } catch (_) {}
    if (_online || DateTime.now().difference(_lastFail).inSeconds > 30) {
      try {
        final l = await _fromNetwork(p);
        _online = true;
        return _cache[p] = l;
      } catch (e) {
        _online = false;
        _lastFail = DateTime.now();
        debugPrint('QCF page $p unavailable, using offline layout: $e');
      }
    }
    return _cache[p] = offline(p);
  }

  void prefetch(int p) {
    for (final q in [p + 1, p - 1, p + 2]) {
      if (q >= 1 && q <= 604 && !(_cache[q]?.isQcf ?? false)) load(q).ignore();
    }
  }

  // ---------------------------------------------------------------- disk

  Future<bool> isDownloaded(int p) async => await Files.exists('mushaf/p$p.json') && await Files.exists('mushaf/p$p.ttf');

  Future<PageLayout?> _fromDisk(int p) async {
    final jf = await Files.file('mushaf/p$p.json');
    final ff = await Files.file('mushaf/p$p.ttf');
    if (jf == null || ff == null || !await jf.exists() || !await ff.exists()) return null;
    final fam = await _registerFont(p, await ff.readAsBytes());
    return _decode(p, jsonDecode(await jf.readAsString()), fam);
  }

  Future<String> _registerFont(int p, Uint8List bytes) async {
    final fam = 'QCF2_$p';
    if (_loadedFonts.add(fam)) {
      final loader = FontLoader(fam)..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }
    return fam;
  }

  // ------------------------------------------------------------- network

  /// Fetches word data for page p (1421H / QCF v2 pagination) and returns a
  /// compact map {line: [[glyph, surah, ayah, isEnd], ...]}.
  Future<Map<String, dynamic>> _fetchWords(int p) async {
    final want = Quran.I.ayatOnPage(p).map((a) => a.key).toSet();
    final lines = <String, List<List<Object>>>{};
    final seen = <String>{};
    // Quran.com's by_page endpoint paginates by the older Mushaf, so neighbours are
    // fetched too and words are filtered by their v2 page (as in the prototype).
    final pages = [p, p - 1, p + 1].where((x) => x >= 1 && x <= 604);
    final bodies = await Future.wait(
      pages.map((x) => getOk('$_api/verses/by_page/$x?words=true&word_fields=code_v2,line_number,v2_page&fields=verse_key&per_page=50')),
    );
    for (final b in bodies) {
      final j = jsonDecode(utf8.decode(b.bodyBytes)) as Map<String, dynamic>;
      for (final v in (j['verses'] as List)) {
        final key = v['verse_key'] as String;
        if (!want.contains(key) || !seen.add(key)) continue;
        final parts = key.split(':');
        final s = int.parse(parts[0]), a = int.parse(parts[1]);
        for (final w in (v['words'] as List)) {
          if (w['v2_page'] != p) continue;
          (lines['${w['line_number']}'] ??= []).add([w['code_v2'] as String, s, a, w['char_type_name'] == 'end' ? 1 : 0]);
        }
      }
    }
    if (!seen.containsAll(want)) throw StateError('page $p incomplete (${seen.length}/${want.length})');
    return {'v': 1, 'lines': lines};
  }

  Future<PageLayout> _fromNetwork(int p) async {
    final results = await Future.wait([_fetchWords(p), getFirst(fontUrls(p))]);
    final data = results[0] as Map<String, dynamic>;
    final font = results[1] as Uint8List;
    final jf = await Files.file('mushaf/p$p.json');
    final ff = await Files.file('mushaf/p$p.ttf');
    await jf?.writeAsString(jsonEncode(data));
    await ff?.writeAsBytes(font);
    final fam = await _registerFont(p, font);
    notifyListeners();
    return _decode(p, data, fam);
  }

  PageLayout _decode(int p, Map<String, dynamic> data, String fam) {
    final raw = (data['lines'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(
        int.parse(k),
        (v as List).map((w) {
          final l = w as List;
          return MWord(l[0] as String, l[1] as int, l[2] as int, l[3] == 1);
        }).toList(),
      ),
    );
    return PageLayout(p, _withHeaders(p, raw), fontFamily: fam);
  }

  /// Fills the empty physical lines with surah headers and the basmala.
  List<MLine> _withHeaders(int p, Map<int, List<MWord>> text) {
    final starts = <int, int>{}; // surah -> line where its first ayah begins
    for (final a in Quran.I.ayatOnPage(p)) {
      if (a.number == 1) starts[a.surah] = a.lineStart;
    }
    final maxLn = p <= 2 ? text.keys.fold(0, math.max) : 15;
    final out = <MLine>[];
    for (var ln = 1; ln <= maxLn; ln++) {
      final w = text[ln];
      if (w != null && w.isNotEmpty) {
        out.add(MLine(LineKind.text, words: w));
        continue;
      }
      int? c1, c2;
      starts.forEach((s, l) {
        if (l == ln + 1) c1 = s;
        if (l == ln + 2) c2 = s;
      });
      if (c1 != null && (c1 == 1 || c1 == 9)) {
        out.add(MLine(LineKind.header, surah: c1!));
      } else if (c1 != null) {
        out.add(MLine(LineKind.basmala, surah: c1!));
      } else if (c2 != null) {
        out.add(MLine(LineKind.header, surah: c2!));
      } else {
        out.add(const MLine(LineKind.empty));
      }
    }
    return out;
  }

  // ------------------------------------------------------------- offline

  /// Word widths in the Uthmanic Hafs font, used to balance line breaks.
  final Map<String, double> _widthCache = {};
  double _width(String s) => _widthCache[s] ??=
      (TextPainter(
              text: TextSpan(
                text: s,
                style: const TextStyle(fontFamily: 'UthmanicHafs', fontSize: 20),
              ),
            )
            ..textDirection = TextDirection.rtl
            ..layout())
          .width;

  PageLayout offline(int p) => _offline[p] ??= PageLayout(p, _withHeaders(p, _balance(p)));

  /// Distributes the words of each ayah over its known lines so that every line of
  /// the page ends up about the same width (the printed Mushaf is fully justified).
  Map<int, List<MWord>> _balance(int p) {
    final ayat = Quran.I.ayatOnPage(p);
    final toks = <MWord>[];
    final lo = <int>[], hi = <int>[];
    for (final a in ayat) {
      for (final w in a.text.split(RegExp(r'[\s ]+')).where((w) => w.isNotEmpty)) {
        toks.add(MWord(w, a.surah, a.number, false));
        lo.add(a.lineStart);
        hi.add(a.lineEnd);
      }
      toks.add(MWord(ar(a.number), a.surah, a.number, true));
      lo.add(a.lineStart);
      hi.add(a.lineEnd);
    }
    final textLines = <int>{
      for (final a in ayat)
        for (var l = a.lineStart; l <= a.lineEnd; l++) l,
    }.toList()..sort();
    final n = toks.length, m = textLines.length;
    final widths = [for (final t in toks) (t.isEnd ? 21.0 : _width(t.glyph)) + 4];
    final prefix = List<double>.filled(n + 1, 0);
    for (var i = 0; i < n; i++) {
      prefix[i + 1] = prefix[i] + widths[i];
    }
    final target = prefix[n] / m;
    // dp[k][i]: best cost placing tokens [0, i) on the first k text lines.
    const inf = double.infinity;
    final dp = List.generate(m + 1, (_) => List<double>.filled(n + 1, inf));
    final back = List.generate(m + 1, (_) => List<int>.filled(n + 1, -1));
    dp[0][0] = 0;
    for (var k = 1; k <= m; k++) {
      final ln = textLines[k - 1];
      for (var i = 1; i <= n; i++) {
        // tokens [j, i) go on line ln; each must be allowed there
        for (var j = i - 1; j >= 0; j--) {
          if (lo[j] > ln || hi[j] < ln) break;
          if (dp[k - 1][j] == inf) continue;
          final w = prefix[i] - prefix[j];
          final c = dp[k - 1][j] + (w - target) * (w - target);
          if (c < dp[k][i]) {
            dp[k][i] = c;
            back[k][i] = j;
          }
        }
      }
    }
    final out = <int, List<MWord>>{};
    if (dp[m][n] == inf) {
      // Constraints unsatisfiable (should not happen): one ayah range per line.
      for (var i = 0; i < n; i++) {
        (out[lo[i]] ??= []).add(toks[i]);
      }
      return out;
    }
    var i = n;
    for (var k = m; k >= 1; k--) {
      final j = back[k][i];
      out[textLines[k - 1]] = toks.sublist(j, i);
      i = j;
    }
    return out;
  }

  // ------------------------------------------------------------ bulk download

  bool downloading = false;
  int downloaded = 0;
  String? downloadError;
  bool _cancel = false;

  Future<int> countDownloaded() async {
    var c = 0;
    for (var p = 1; p <= 604; p++) {
      if (await isDownloaded(p)) c++;
    }
    downloaded = c;
    notifyListeners();
    return c;
  }

  Future<void> downloadAll() async {
    if (downloading || kIsWeb) return;
    downloading = true;
    downloadError = null;
    _cancel = false;
    notifyListeners();
    await countDownloaded();
    final queue = [for (var p = 1; p <= 604; p++) p];
    Future<void> worker() async {
      while (queue.isNotEmpty && !_cancel) {
        final p = queue.removeAt(0);
        if (await isDownloaded(p)) continue;
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            _cache[p] = await _fromNetwork(p);
            downloaded++;
            notifyListeners();
            break;
          } catch (e) {
            if (attempt == 2) downloadError = 'تعذّر تحميل بعض الصفحات. تحقق من الاتصال وأعد المحاولة.';
            await Future.delayed(Duration(seconds: 1 << attempt));
          }
        }
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
    downloading = false;
    notifyListeners();
  }

  void cancelDownload() => _cancel = true;

  Future<void> deleteAll() async {
    await Files.clear('mushaf');
    _cache.clear();
    downloaded = 0;
    notifyListeners();
  }
}
