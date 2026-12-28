import '../util/arabic.dart';
import 'tasmee_matcher.dart' show TasmeeMatcher;

/// How a word of the page stands in «التسميع بالكتابة».
enum WriteMark { right, wrong, hinted }

/// One word of the page as the reader is expected to write it.
class WriteWord {
  WriteWord(this.uthmani, String plain) : norm = normalizeArabic(uthmani), plainNorm = normalizeArabic(plain);

  /// The word as printed (Uthmani spelling), and in standard spelling when known.
  final String uthmani;
  final String norm, plainNorm;

  /// Handwriting comes in standard spelling and the Mushaf is in Uthmani
  /// spelling: either one counts (الصلاة / الصلوة).
  bool matches(String written) => TasmeeMatcher.same(written, norm) || (plainNorm.isNotEmpty && TasmeeMatcher.same(written, plainNorm));
}

/// Follows what the reader writes from memory over a page, word by word.
///
/// Each time the recogniser reads what was written, its readings are lined up
/// with the next words of the page: a word written right is revealed, one
/// written wrong (or skipped) is revealed in red, and the page moves on.
class WriteMatcher {
  WriteMatcher(this.words);
  final List<WriteWord> words;
  final Map<int, WriteMark> marks = {};

  /// The next word to write.
  int cursor = 0;

  final List<(int, Map<int, WriteMark>)> _history = [];

  bool get done => cursor >= words.length;
  bool get canUndo => _history.isNotEmpty;

  /// Steps taken so far (each reading, hint or restart is one; undo takes one back).
  int get steps => _dropped + _history.length;
  int _dropped = 0;
  int get right => marks.values.where((m) => m == WriteMark.right).length;
  int get wrong => marks.values.where((m) => m == WriteMark.wrong).length;

  /// Lines up [written] (one reading, in words) from the cursor, without changing
  /// anything: the marks it would give and where the cursor would end.
  (Map<int, WriteMark>, int) _align(List<String> written) {
    final out = <int, WriteMark>{};
    var i = cursor, j = 0;
    while (j < written.length && i < words.length) {
      final w = written[j];
      if (words[i].matches(w)) {
        out[i++] = WriteMark.right;
        j++;
      } else if (j + 1 < written.length && words[i].matches('$w${written[j + 1]}')) {
        // One Mushaf word written as two (يا أيها → يٰأيها).
        out[i++] = WriteMark.right;
        j += 2;
      } else if (i + 1 < words.length && words[i + 1].matches(w)) {
        // A word was left out.
        out[i] = WriteMark.wrong;
        out[i + 1] = WriteMark.right;
        i += 2;
        j++;
      } else if (j + 1 < written.length && words[i].matches(written[j + 1])) {
        // A stray word (a slip of the pen read as a word): passed over.
        j++;
      } else {
        out[i++] = WriteMark.wrong;
        j++;
      }
    }
    return (out, i);
  }

  /// Takes the recogniser's [readings] (best first) of what was just written and
  /// applies the one that fits the page best. Returns the marks it gave, by word.
  Map<int, WriteMark> apply(List<String> readings) {
    if (done) return const {};
    (Map<int, WriteMark>, int)? best;
    var bestScore = -1 << 30;
    for (final (k, r) in readings.indexed) {
      final written = normalizeArabic(r).split(' ').where((w) => w.isNotEmpty).toList();
      if (written.isEmpty) continue;
      final a = _align(written);
      final rights = a.$1.values.where((m) => m == WriteMark.right).length;
      // Right words count most; the recogniser's own order breaks ties.
      final score = rights * 100 - (a.$1.length - rights) * 60 - k;
      if (score > bestScore) {
        bestScore = score;
        best = a;
      }
    }
    if (best == null || best.$1.isEmpty) return const {};
    _remember();
    marks.addAll(best.$1);
    cursor = best.$2;
    return best.$1;
  }

  /// Reveals the next word (as a hint).
  void hint() {
    if (done) return;
    _remember();
    marks[cursor++] = WriteMark.hinted;
  }

  void undo() {
    if (_history.isEmpty) return;
    final (c, m) = _history.removeLast();
    cursor = c;
    marks
      ..clear()
      ..addAll(m);
  }

  void reset() {
    if (cursor == 0 && marks.isEmpty) return;
    _remember();
    cursor = 0;
    marks.clear();
  }

  void _remember() {
    _history.add((cursor, Map.of(marks)));
    if (_history.length > 80) {
      _history.removeAt(0);
      _dropped++;
    }
  }
}
