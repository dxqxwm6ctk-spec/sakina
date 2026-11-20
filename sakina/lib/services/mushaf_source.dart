import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../data/quran.dart';
import '../util/arabic.dart';
import 'files.dart';

enum LineKind { header, basmala, text, empty }

class MWord {
  const MWord(this.glyph, this.surah, this.ayah, this.isEnd);
  final String glyph; // Uthmani word, or the ayah number for an end marker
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
  const PageLayout(this.page, this.lines);
  final int page;
  final List<MLine> lines;
  bool get isShort => page <= 2;
}

/// Mushaf pages, fully local: the bundled KFGQPC Hafs text (page + line of every
/// ayah) laid out with the Uthmanic Hafs font, with line breaks inside long ayat
/// balanced. Nothing is fetched from the network and the font never changes.
class MushafSource {
  MushafSource._();
  static final I = MushafSource._();

  final Map<int, PageLayout> _pages = {};

  PageLayout page(int p) => _pages[p] ??= PageLayout(p, _withHeaders(p, _balance(p)));

  /// Removes Mushaf pages/fonts downloaded by older versions (they are no longer used).
  static Future<void> clearLegacyDownloads() => Files.clear('mushaf');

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
