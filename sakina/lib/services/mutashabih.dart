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
/// whether it is shared (in their longest common run of words).
(List<bool>, List<bool>) wordDiff(List<String> a, List<String> b) {
  final sa = [for (final w in a) skeleton(followNorm(w))], sb = [for (final w in b) skeleton(followNorm(w))];
  final n = sa.length, m = sb.length;
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = sa[i] == sb[j] ? dp[i + 1][j + 1] + 1 : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  final ka = List<bool>.filled(n, false), kb = List<bool>.filled(m, false);
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (sa[i] == sb[j]) {
      ka[i++] = true;
      kb[j++] = true;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return (ka, kb);
}
