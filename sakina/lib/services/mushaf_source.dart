import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart' show XZDecoder;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/quran.dart';
import '../state/app_state.dart';
import '../util/arabic.dart';
import 'files.dart';
import '../l10n/tr.dart';

enum LineKind { header, basmala, text, empty }

class MWord {
  const MWord(this.glyph, this.surah, this.ayah, this.isEnd);
  final String glyph; // QCF v2 glyph code, or (Hafs layout) the Uthmani word / ayah number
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

  /// QCF v2 page font family, or null for the Uthmanic Hafs layout.
  final String? fontFamily;
  bool get isQcf => fontFamily != null;
  bool get isShort => page <= 2;
}

/// Mushaf pages.
///
/// * King Fahd Complex QCF v2 pages (the printed Madinah Mushaf, one font per page):
///   downloaded once in the background on first launch (word/line data from the
///   Quran.com API + the page fonts), stored on the device, then read from disk.
/// * Uthmanic Hafs layout from the bundled KFGQPC text: shown for any page that is
///   not downloaded yet, so the Mushaf always works, online or not.
class MushafSource extends ChangeNotifier {
  MushafSource._();
  static final I = MushafSource._();

  static const _api = 'https://api.quran.com/api/v4';
  static List<String> fontUrls(int p) => [
        'https://verses.quran.com/fonts/quran/hafs/v2/ttf/p$p.ttf',
        'https://verses.quran.foundation/fonts/quran/hafs/v2/ttf/p$p.ttf',
        'https://raw.githubusercontent.com/nuqayah/qpc-fonts/master/mushaf-v2/QCF2${p.toString().padLeft(3, '0')}.ttf',
      ];

  final Map<int, PageLayout> _pages = {};
  final Map<int, PageLayout> _qcf = {};
  final Map<int, Future<PageLayout?>> _pending = {};
  final Set<String> _fonts = {};

  /// QCF v2 word layout shipped with the app (assets/mushaf/layout.json), page → line → words.
  /// Its page fonts ship xz-packed twenty pages to a file (assets/mushaf/fonts, made
  /// by ci/pack_mushaf_fonts.py) and are registered as «QCF2_N» once unpacked.
  Map<String, dynamic>? _bundled;
  bool get bundled => _bundled != null;

  /// 1405 edition (QCF v1): layout shipped, fonts downloaded when the edition is added.
  Map<String, dynamic>? _bundledV1;
  final Map<int, PageLayout> _qcf1 = {};
  bool get v1Available => _bundledV1 != null;

  /// Reads the bundled layout at launch; without it the app falls back to downloading.
  Future<void> loadBundled() async {
    try {
      final text = await rootBundle.loadString('assets/mushaf/layout.json');
      _bundled = await compute((String t) => jsonDecode(t) as Map<String, dynamic>, text);
      _fontIndex = (jsonDecode(await rootBundle.loadString('assets/mushaf/fonts/index.json')) as Map<String, dynamic>)['pages'] as Map<String, dynamic>;
      downloaded = 604;
    } catch (_) {
      _bundled = null;
    }
    try {
      final text = await rootBundle.loadString('assets/mushaf/layout_v1.json');
      _bundledV1 = await compute((String t) => jsonDecode(t) as Map<String, dynamic>, text);
      // Each ayah's 1405 page is where its first word is.
      final pageOf = <int, int>{};
      for (var p = 1; p <= 604; p++) {
        final lines = _bundledV1!['$p'] as Map<String, dynamic>? ?? const {};
        final keys = lines.keys.map(int.parse).toList()..sort();
        for (final ln in keys) {
          for (final w in lines['$ln'] as List) {
            final a = Quran.I.at(w[1] as int, w[2] as int);
            pageOf.putIfAbsent(a.id, () => p);
          }
        }
      }
      Quran.I.setPages1(pageOf);
      v1Downloaded = prefs.getBool('qcf1Complete') ?? false ? 604 : 0;
    } catch (e) {
      debugPrint('1405 layout unavailable: $e');
      _bundledV1 = null;
    }
  }

  // ------------------------------------------------------------- 1405 edition

  int v1Downloaded = 0;
  bool v1Downloading = false;
  String? v1Error;
  bool get v1Complete => v1Downloaded >= 604;

  static List<String> v1FontUrls(int p) => [
        'https://verses.quran.com/fonts/quran/hafs/v1/ttf/p$p.ttf',
        'https://verses.quran.foundation/fonts/quran/hafs/v1/ttf/p$p.ttf',
      ];

  /// Downloads the 604 page fonts of the 1405 edition (about 90 MB), resumable.
  Future<void> downloadV1() async {
    if (kIsWeb || v1Downloading || v1Complete) return;
    v1Downloading = true;
    v1Error = null;
    notifyListeners();
    final missing = <int>[];
    for (var p = 1; p <= 604; p++) {
      if (!await Files.exists('mushaf1/p$p.ttf')) missing.add(p);
    }
    v1Downloaded = 604 - missing.length;
    notifyListeners();
    var failures = 0;
    Future<void> worker() async {
      while (missing.isNotEmpty && failures < 12) {
        final p = missing.removeAt(0);
        try {
          final bytes = await getFirst(v1FontUrls(p));
          await (await Files.file('mushaf1/p$p.ttf'))!.writeAsBytes(bytes);
          v1Downloaded++;
          notifyListeners();
        } catch (e) {
          failures++;
          await Future.delayed(Duration(seconds: 2 * failures));
          if (failures < 12) missing.add(p);
        }
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
    v1Downloading = false;
    if (v1Complete) {
      prefs.setBool('qcf1Complete', true);
    } else {
      v1Error = tr('لم يكتمل تحميل طبعة ١٤٠٥. سيُستأنف عند الاتصال بالإنترنت.');
    }
    notifyListeners();
  }

  /// Removes the downloaded 1405 fonts.
  Future<void> removeV1() async {
    for (var p = 1; p <= 604; p++) {
      final f = await Files.file('mushaf1/p$p.ttf');
      if (f != null && await f.exists()) await f.delete();
    }
    prefs.remove('qcf1Complete');
    v1Downloaded = 0;
    _qcf1.clear();
    notifyListeners();
  }

  Future<PageLayout?> _loadV1(int p) async {
    final hit = _qcf1[p];
    if (hit != null) return hit;
    final lines = _bundledV1?['$p'];
    if (lines == null) return null;
    final f = await Files.file('mushaf1/p$p.ttf');
    if (f == null || !await f.exists()) return null;
    final fam = 'QCF1_$p';
    if (_fonts.add(fam)) {
      await (FontLoader(fam)..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())))).load();
    }
    return _qcf1[p] = _decode(p, {'lines': lines}, fam);
  }

  // ------------------------------------------------------------- packed page fonts

  /// Page → [run, offset, length] in the packed fonts.
  Map<String, dynamic>? _fontIndex;
  final Map<int, Future<void>> _runs = {};

  /// The bundled page's font is registered (always true for other sources).
  bool fontReady(int p) => _fontIndex == null || Quran.edition == 1 || _fonts.contains('QCF2_$p');

  /// Unpacks the run of twenty pages holding page [p]'s font, once.
  Future<void> ensureFont(int p) {
    if (fontReady(p)) return SynchronousFuture(null);
    final at = _fontIndex!['$p'] as List?;
    if (at == null) return SynchronousFuture(null);
    final run = at[0] as int;
    return _runs[run] ??= _unpackRun(run).catchError((Object e) {
      debugPrint('page fonts run $run unreadable: $e');
      _runs.remove(run);
    });
  }

  Future<void> _unpackRun(int run) async {
    final packed = await rootBundle.load('assets/mushaf/fonts/q${run.toString().padLeft(2, '0')}.xz');
    final bytes = await compute(_unxz, Uint8List.sublistView(packed));
    for (final e in _fontIndex!.entries) {
      final at = e.value as List;
      if (at[0] != run) continue;
      final fam = 'QCF2_${e.key}';
      if (_fonts.contains(fam)) continue;
      await (FontLoader(fam)..addFont(Future.value(ByteData.sublistView(bytes, at[1] as int, (at[1] as int) + (at[2] as int))))).load();
      _fonts.add(fam);
    }
    notifyListeners();
  }

  static Uint8List _unxz(Uint8List b) => Uint8List.fromList(XZDecoder().decodeBytes(b));

  PageLayout? _fromBundle(int p) {
    if (Quran.edition == 1) return _qcf1[p];
    final lines = _bundled?['$p'];
    if (lines == null) return null;
    return _qcf[p] ??= _decode(p, {'lines': lines}, 'QCF2_$p');
  }

  /// The page's layout: the bundled King Fahd page, else the Hafs-font layout.
  /// (To draw a bundled page its font must be ready: see [cached] and [load].)
  PageLayout page(int p) {
    final b = _fromBundle(p);
    if (b != null) return b;
    // 1405 pages not loaded yet stay blank for a moment (the Hafs layout follows 1422 pagination).
    if (Quran.edition == 1) return PageLayout(p, const []);
    return hafsPage(p);
  }

  /// The page in the Uthmanic Hafs font, always drawable.
  PageLayout hafsPage(int p) => _pages[p] ??= PageLayout(p, _withHeaders(p, _balance(p)));

  /// The QCF page if it can be drawn now (in memory, its font registered).
  PageLayout? cached(int p) {
    if (!fontReady(p)) {
      ensureFont(p).ignore();
      return null;
    }
    return _fromBundle(p) ?? _qcf[p];
  }

  /// The QCF page from disk, or null if it is not downloaded yet.
  Future<PageLayout?> load(int p) {
    final c = cached(p);
    if (c != null) return SynchronousFuture(c);
    if (Quran.edition == 1) return _pending[-p] ??= _loadV1(p).whenComplete(() => _pending.remove(-p));
    if (_fontIndex != null) return _pending[p] ??= ensureFont(p).then((_) => fontReady(p) ? _fromBundle(p) : null).whenComplete(() => _pending.remove(p));
    return _pending[p] ??= _fromDisk(p).whenComplete(() => _pending.remove(p));
  }

  /// Loads the neighbours from disk so turning the page shows the QCF glyphs at once.
  void prefetch(int p) {
    for (final q in [p + 1, p - 1, p + 2, p - 2]) {
      if (q >= 1 && q <= 604 && !_qcf.containsKey(q)) load(q).ignore();
    }
  }

  Future<bool> isDownloaded(int p) async => await Files.exists('mushaf/p$p.json') && await Files.exists('mushaf/p$p.ttf');

  Future<PageLayout?> _fromDisk(int p) async {
    try {
      final jf = await Files.file('mushaf/p$p.json');
      final ff = await Files.file('mushaf/p$p.ttf');
      if (jf == null || ff == null || !await jf.exists() || !await ff.exists()) return null;
      final fam = await _register(p, await ff.readAsBytes());
      return _qcf[p] = _decode(p, jsonDecode(await jf.readAsString()) as Map<String, dynamic>, fam);
    } catch (e) {
      debugPrint('QCF page $p unreadable: $e');
      return null;
    }
  }

  Future<String> _register(int p, Uint8List bytes) async {
    final fam = 'QCF2_$p';
    if (_fonts.add(fam)) {
      await (FontLoader(fam)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    return fam;
  }

  PageLayout _decode(int p, Map<String, dynamic> data, String fam) {
    final raw = (data['lines'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(int.parse(k), [
        for (final w in v as List) MWord((w as List)[0] as String, w[1] as int, w[2] as int, w[3] == 1),
      ]),
    );
    return PageLayout(p, _withHeaders(p, raw), fontFamily: fam);
  }

  // ------------------------------------------------------------- download

  /// Word data for page p (QCF v2 / 1421H pagination): {line: [[glyph, surah, ayah, isEnd], ...]}.
  Future<Map<String, dynamic>> _fetchWords(int p) async {
    final want = Quran.I.ayatOnPage(p).map((a) => a.key).toSet();
    final lines = <String, List<List<Object>>>{};
    final seen = <String>{};
    // Quran.com's by_page endpoint paginates by an older Mushaf, so the neighbours are
    // fetched too and the words are filtered by their v2 page.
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

  Future<void> _download(int p) async {
    final results = await Future.wait([_fetchWords(p), getFirst(fontUrls(p))]);
    final jf = await Files.file('mushaf/p$p.json');
    final ff = await Files.file('mushaf/p$p.ttf');
    // Font first, layout last: a page counts as downloaded only once both are written.
    await ff!.writeAsBytes(results[1] as Uint8List);
    await jf!.writeAsString(jsonEncode(results[0]));
  }

  bool downloading = false;
  int downloaded = 0;
  String? downloadError;
  bool get complete => bundled || downloaded >= 604;
  final List<int> _queue = [];

  /// Starts (or resumes) downloading every page not on the device yet, nearest to
  /// [around] first. Called at launch and when the Mushaf opens; a no-op once complete.
  Future<void> ensureDownloaded({int around = 1}) async {
    if (bundled) return; // shipped with the app
    if (kIsWeb || downloading) return;
    if (prefs.getBool('qcfComplete') ?? false) {
      downloaded = 604;
      return;
    }
    downloading = true;
    downloadError = null;
    notifyListeners();
    final missing = <int>[];
    for (var p = 1; p <= 604; p++) {
      if (!await isDownloaded(p)) missing.add(p);
    }
    downloaded = 604 - missing.length;
    _queue
      ..clear()
      ..addAll(missing..sort((a, b) => (a - around).abs().compareTo((b - around).abs())));
    notifyListeners();
    var failures = 0;
    Future<void> worker() async {
      while (_queue.isNotEmpty && failures < 12) {
        final p = _queue.removeAt(0);
        try {
          await _download(p);
          downloaded++;
          notifyListeners(); // a page on screen swaps to its QCF glyphs
        } catch (e) {
          failures++;
          debugPrint('QCF download p$p failed: $e');
          await Future.delayed(Duration(seconds: 2 * failures));
          if (failures < 12) _queue.add(p);
        }
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
    downloading = false;
    if (complete) {
      prefs.setBool('qcfComplete', true);
    } else {
      downloadError = tr('لم يكتمل تحميل خط المصحف. سيُستأنف عند الاتصال بالإنترنت.');
    }
    notifyListeners();
  }

  /// Moves the pages around [p] to the front of the download queue (the reader jumped there).
  void prioritize(int p) {
    if (_queue.isEmpty) return;
    final near = [for (final q in [p, p + 1, p - 1, p + 2]) if (_queue.remove(q)) q];
    _queue.insertAll(0, near);
  }

  /// Fills the empty physical lines with surah headers and the basmala.
  List<MLine> _withHeaders(int p, Map<int, List<MWord>> text) {
    final starts = <int, int>{}; // surah -> line where its first ayah begins
    for (final e in text.entries) {
      for (final w in e.value) {
        if (w.ayah == 1 && (starts[w.surah] ?? 99) > e.key) starts[w.surah] = e.key;
      }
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

}
