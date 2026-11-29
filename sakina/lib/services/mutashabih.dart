import '../data/quran.dart';
import 'recitation_follow.dart' show followNorm, skeleton;

/// A slip into a similar ayah: the reader was on [expected] and went on with [said].
class Drift {
  const Drift(this.expected, this.said);
  final Ayah expected, said;
}

/// Every word of the Quran in reading order, indexed by three-word runs, to find
/// where heard words come from once they leave the ayah being recited.
class QuranIndex {
  QuranIndex(Iterable<Ayah> ayat) {
    for (final a in ayat) {
      for (final w in a.plain.split(RegExp(r'\s+'))) {
        if (w.trim().isEmpty) continue;
        final n = followNorm(w);
        norm.add(n);
        skel.add(skeleton(n));
        ayah.add(a);
      }
    }
    for (var i = 0; i + 2 < skel.length; i++) {
      (_tri['${skel[i]}|${skel[i + 1]}|${skel[i + 2]}'] ??= []).add(i);
    }
  }

  static QuranIndex? _all;
  static QuranIndex get all => _all ??= QuranIndex(Quran.I.ayat);

  final norm = <String>[], skel = <String>[];
  final ayah = <Ayah>[];
  final Map<String, List<int>> _tri = {};

  /// Places where the [heard] words (normalised, three or more) are read, best
  /// first, with the mean word similarity given by [sim].
  List<(int, double)> find(List<String> heard, double Function(String, String, String, String) sim) {
    final hs = [for (final h in heard) skeleton(h)];
    final seen = <int>{};
    final out = <(int, double)>[];
    for (var o = 0; o + 3 <= heard.length; o++) {
      for (final c in _tri['${hs[o]}|${hs[o + 1]}|${hs[o + 2]}'] ?? const <int>[]) {
        final start = c - o;
        if (start < 0 || !seen.add(start)) continue;
        var sum = 0.0;
        for (var q = 0; q < heard.length && start + q < norm.length; q++) {
          sum += sim(heard[q], hs[q], norm[start + q], skel[start + q]);
        }
        out.add((start, sum / heard.length));
      }
    }
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  /// Skeletons of the words of the ayah around word [i].
  Set<String> ayahSkeletons(int i) {
    final a = ayah[i];
    var s = i, e = i;
    while (s > 0 && ayah[s - 1].id == a.id) {
      s--;
    }
    while (e + 1 < ayah.length && ayah[e + 1].id == a.id) {
      e++;
    }
    return skel.sublist(s, e + 1).toSet();
  }
}

/// Word-by-word difference of two ayat: for each word of [a] and of [b],
/// whether it is shared. The comparison is anchored on their longest run of
/// identical words and kept to a few words around it, so a frequent word far
/// away (الله، من) is not paired across the ayah.
(List<bool>, List<bool>) wordDiff(List<String> a, List<String> b, {int reach = 6}) {
  final sa = [for (final w in a) skeleton(followNorm(w))], sb = [for (final w in b) skeleton(followNorm(w))];
  final n = sa.length, m = sb.length;
  final ka = List<bool>.filled(n, false), kb = List<bool>.filled(m, false);
  // Longest common run of words.
  var best = 0, ai = 0, bj = 0;
  var prev = List<int>.filled(m + 1, 0);
  for (var i = 1; i <= n; i++) {
    final cur = List<int>.filled(m + 1, 0);
    for (var j = 1; j <= m; j++) {
      if (sa[i - 1] == sb[j - 1]) {
        cur[j] = prev[j - 1] + 1;
        if (cur[j] > best) (best, ai, bj) = (cur[j], i - cur[j], j - cur[j]);
      }
    }
    prev = cur;
  }
  if (best == 0) return (ka, kb);
  // Longest common subsequence within the window around that run.
  final a0 = (ai - reach).clamp(0, n), a1 = (ai + best + reach).clamp(0, n);
  final b0 = (bj - reach).clamp(0, m), b1 = (bj + best + reach).clamp(0, m);
  final wn = a1 - a0, wm = b1 - b0;
  final dp = List.generate(wn + 1, (_) => List<int>.filled(wm + 1, 0));
  for (var i = wn - 1; i >= 0; i--) {
    for (var j = wm - 1; j >= 0; j--) {
      dp[i][j] = sa[a0 + i] == sb[b0 + j] ? dp[i + 1][j + 1] + 1 : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  var i = 0, j = 0;
  while (i < wn && j < wm) {
    if (sa[a0 + i] == sb[b0 + j]) {
      ka[a0 + i++] = true;
      kb[b0 + j++] = true;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return (ka, kb);
}

enum WordMark { outside, shared, differs }

/// How each word of a group of similar ayat reads against the others: within the
/// stretch they share, [WordMark.shared] if every other ayah has it there and
/// [WordMark.differs] if not; [WordMark.outside] before or after that stretch.
List<List<WordMark>> groupDiff(List<List<String>> ayat) {
  final n = ayat.length;
  if (n < 2) return [for (final a in ayat) List.filled(a.length, WordMark.shared)];
  final any = [for (final a in ayat) List.filled(a.length, false)];
  final all = [for (final a in ayat) List.filled(a.length, true)];
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final (ka, kb) = wordDiff(ayat[i], ayat[j]);
      for (var k = 0; k < ka.length; k++) {
        any[i][k] |= ka[k];
        all[i][k] &= ka[k];
      }
      for (var k = 0; k < kb.length; k++) {
        any[j][k] |= kb[k];
        all[j][k] &= kb[k];
      }
    }
  }
  return [
    for (var i = 0; i < n; i++)
      () {
        final (s, e) = _sharedStretch(any[i]);
        return [
          for (var k = 0; k < ayat[i].length; k++)
            k < s || k > e ? WordMark.outside : (all[i][k] ? WordMark.shared : WordMark.differs),
        ];
      }(),
  ];
}

/// The run of words with the most shared ones, bridging gaps of up to three
/// words, so a common word far away (الله، من) does not stretch it.
(int, int) _sharedStretch(List<bool> kept) {
  var best = (0, kept.length - 1), bestCount = 0;
  var s = -1, last = -1, count = 0;
  for (var k = 0; k <= kept.length; k++) {
    final on = k < kept.length && kept[k];
    if (on && s >= 0 && k - last > 4) {
      if (count > bestCount) (best, bestCount) = ((s, last), count);
      s = -1;
    }
    if (on) {
      if (s < 0) {
        s = k;
        count = 0;
      }
      count++;
      last = k;
    }
  }
  if (s >= 0 && count > bestCount) (best, bestCount) = ((s, last), count);
  return bestCount == 0 ? (0, kept.length - 1) : best;
}
