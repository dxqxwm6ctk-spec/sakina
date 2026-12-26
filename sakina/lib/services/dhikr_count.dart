import 'dart:math' as math;

import '../util/arabic.dart';

/// Counts a dhikr in what the speech model heard, piece by piece.
///
/// Each piece is one stretch of speech between pauses, transcribed on its own:
/// Whisper drops repeated text inside one transcription, so a dhikr said many
/// times in one breath would otherwise count once. A pass counts when, starting
/// on one of the dhikr's first two words, at least [need] of its words are heard
/// in order (a word lost or misheard still counts). Words of a pass cut in two at
/// a pause wait for the next piece, so the two halves count once together.
class DhikrCounter {
  DhikrCounter(String dhikr, {this.need = .6}) : _d = _words(dhikr);

  final double need;
  final List<String> _d;
  List<String> _pending = [];

  bool get isEmpty => _d.isEmpty;

  static List<String> _words(String s) => normalizeArabic(s).split(' ').where((w) => w.isNotEmpty).toList();

  /// Adds the words heard in one piece; returns how many passes they complete.
  int add(String heard) {
    if (_d.isEmpty) return 0;
    _pending = [..._pending, ..._words(heard)];
    final (n, end) = _scan(_pending);
    if (n > 0) _pending = _pending.sublist(end);
    // Keep only a tail long enough to finish a pass that was cut at a pause.
    final keep = _d.length + 4;
    if (_pending.length > keep) _pending = _pending.sublist(_pending.length - keep);
    return n;
  }

  /// Passes in [w], and the index just after the last one.
  (int, int) _scan(List<String> w) {
    final m = _d.length;
    final want = math.max((need * m).ceil(), math.min(m, 2));
    var i = 0, n = 0, end = 0;
    while (i < w.length) {
      final k0 = _sim(w[i], _d[0]) >= .7 ? 0 : (m > 1 && _sim(w[i], _d[1]) >= .7 ? 1 : -1);
      if (k0 < 0) {
        i++;
        continue;
      }
      var j = i, k = k0, got = 0, last = i;
      while (k < m && j < math.min(w.length, i + m + 3)) {
        // This dhikr word or, past words that were lost, one of the next three.
        int? hit;
        for (var q = k; q < math.min(m, k + 4); q++) {
          if (_sim(w[j], _d[q]) >= .7) {
            hit = q;
            break;
          }
        }
        if (hit != null) {
          got++;
          last = j;
          k = hit + 1;
        }
        j++;
      }
      if (got >= want) {
        n++;
        i = end = last + 1;
      } else {
        i++;
      }
    }
    return (n, end);
  }

  static double _sim(String a, String b) => math.max(_similar(a, b), _similar(a.replaceAll('ا', ''), b.replaceAll('ا', '')));

  /// Levenshtein similarity in 0..1.
  static double _similar(String a, String b) {
    if (a == b) return 1;
    if (a.isEmpty || b.isEmpty) return 0;
    var prev = List<int>.generate(b.length + 1, (j) => j);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
      }
      prev = cur;
    }
    return 1 - prev[b.length] / math.max(a.length, b.length);
  }
}
