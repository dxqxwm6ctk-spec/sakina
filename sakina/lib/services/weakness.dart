import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/quran.dart';
import '../state/app_state.dart';

/// Where the reader's memorisation is weak, ayah by ayah, learnt from recitation
/// tests: a hint adds half a point to its ayah, reading a similar ayah instead a
/// whole one, and each clean recitation of the ayah
/// halves it, so a mended place fades away.
class Weakness extends ChangeNotifier {
  Weakness._();
  static final I = Weakness._();

  // A new key: the scores under 'weakness' counted words the model misheard.
  static const _key = 'weakness2';

  Map<int, double>? _s;
  Map<int, double> get _scores => _s ??= _load();

  static Map<int, double> _load() {
    try {
      final raw = jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
      return {for (final e in raw.entries) int.parse(e.key): (e.value as num).toDouble()};
    } catch (_) {
      return {};
    }
  }

  bool get isEmpty => _scores.isEmpty;

  double ayah(int id) => _scores[id] ?? 0;

  double page(int p) {
    var sum = 0.0;
    for (final a in Quran.I.ayatStartingOn(p)) {
      sum += ayah(a.id);
    }
    return sum;
  }

  /// Up to [n] of [pages] with the most weight, in Mushaf order.
  List<int> weakestPages(Iterable<int> pages, int n) {
    final scored = [
      for (final p in pages)
        if (page(p) >= .5) (p, page(p)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final x in scored.take(n)) x.$1]..sort();
  }

  /// Adds the weight of a finished test: [add] per weak ayah, [clean] ayat recited without a slip.
  void record(Map<int, double> add, Set<int> clean) {
    final s = _scores;
    add.forEach((id, v) => s[id] = (s[id] ?? 0) + v);
    for (final id in clean) {
      final v = s[id];
      if (v == null) continue;
      if (v / 2 < .3) {
        s.remove(id);
      } else {
        s[id] = v / 2;
      }
    }
    _save();
  }

  void clear() {
    _scores.clear();
    _save();
  }

  void _save() {
    prefs.setString(_key, jsonEncode({for (final e in _scores.entries) '${e.key}': double.parse(e.value.toStringAsFixed(2))}));
    notifyListeners();
  }
}
