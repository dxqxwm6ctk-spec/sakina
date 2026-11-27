import 'dart:math' as math;

import '../data/quran.dart';
import '../util/arabic.dart';
import '../l10n/tr.dart';

enum WordState { hidden, correct, wrong, hinted }

class TWord {
  TWord(this.ayah, this.text) : norm = normalizeArabic(text);
  final Ayah ayah;
  final String text, norm;
  WordState state = WordState.hidden;
  String? heard; // what was recognised instead (for wrong words)
}

/// Aligns recognised speech with the expected ayat, word by word.
///
/// Speech engines return standard (imlaei) spelling while the Mushaf uses Uthmani
/// spelling, so words are compared on a consonant skeleton with a small edit
/// distance, and two recognised words may match one Mushaf word (e.g. «يا أيها»).
class TasmeeMatcher {
  TasmeeMatcher(List<Ayah> ayat)
      : words = [
          for (final a in ayat)
            for (final w in a.text.split(RegExp(r'[\s ]+')))
              if (normalizeArabic(w).isNotEmpty) TWord(a, w),
        ];

  final List<TWord> words;
  int committed = 0; // index reached by finished recognition segments
  int cursor = 0; // index reached including the current partial segment

  bool get done => cursor >= words.length;

  static String skeleton(String n) {
    var s = n.replaceAll(' ', '');
    if (s.startsWith(tr('ال'))) s = s.substring(2);
    return s.replaceAll(RegExp(tr('[اويىه]')), '');
  }

  static int _dist(String a, String b) {
    if (a == b) return 0;
    final m = a.length, n = b.length;
    var prev = List<int>.generate(n + 1, (i) => i);
    for (var i = 1; i <= m; i++) {
      final cur = List<int>.filled(n + 1, 0);
      cur[0] = i;
      for (var j = 1; j <= n; j++) {
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce(math.min);
      }
      prev = cur;
    }
    return prev[n];
  }

  static bool same(String heard, String expected) {
    if (heard.isEmpty || expected.isEmpty) return false;
    if (heard == expected) return true;
    final a = skeleton(heard), b = skeleton(expected);
    if (a == b && a.isNotEmpty) return true;
    final tol = math.max(1, (math.max(heard.length, expected.length) / 4).floor());
    return _dist(heard, expected) <= tol || (a.isNotEmpty && b.isNotEmpty && _dist(a, b) <= math.max(0, tol - 1));
  }

  /// Applies a transcript for the current recognition segment. When [isFinal],
  /// the segment's progress becomes permanent. Returns the newest mistake, if any.
  (TWord, String)? apply(String transcript, {required bool isFinal}) {
    for (var k = committed; k < words.length; k++) {
      if (words[k].state != WordState.hinted) {
        words[k].state = WordState.hidden;
        words[k].heard = null;
      }
    }
    var i = committed;
    (TWord, String)? lastWrong;
    final heard = normalizeArabic(transcript).split(' ').where((w) => w.isNotEmpty).toList();
    var h = 0;
    while (h < heard.length && i < words.length) {
      final w = heard[h];
      if (words[i].state == WordState.hinted) {
        if (same(w, words[i].norm)) h++;
        i++;
        continue;
      }
      if (same(w, words[i].norm)) {
        words[i].state = WordState.correct;
        i++;
        h++;
      } else if (h + 1 < heard.length && same('$w${heard[h + 1]}', words[i].norm)) {
        words[i].state = WordState.correct;
        i++;
        h += 2;
      } else if (i + 1 < words.length && same(w, words[i + 1].norm)) {
        // a word was skipped
        words[i]
          ..state = WordState.wrong
          ..heard = '';
        lastWrong = (words[i], '');
        words[i + 1].state = WordState.correct;
        i += 2;
        h++;
      } else if (h + 1 < heard.length && same(heard[h + 1], words[i].norm)) {
        // an extra word was said; ignore it
        h++;
      } else {
        words[i]
          ..state = WordState.wrong
          ..heard = w;
        lastWrong = (words[i], w);
        i++;
        h++;
      }
    }
    cursor = i;
    if (isFinal) committed = i;
    return lastWrong;
  }

  /// Reveals the next expected word.
  void hint() {
    if (cursor >= words.length) return;
    words[cursor].state = WordState.hinted;
    cursor++;
    committed = cursor;
  }

  void reset() {
    for (final w in words) {
      w.state = WordState.hidden;
      w.heard = null;
    }
    committed = cursor = 0;
  }

  int get mistakes => words.where((w) => w.state == WordState.wrong).length;
  int get correct => words.where((w) => w.state == WordState.correct).length;
}
