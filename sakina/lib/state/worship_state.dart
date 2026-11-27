import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'app_state.dart';
import '../l10n/tr.dart';

final tasbeehPhrases = [
  (tr('سبحان الله'), tr('سُبْحَانَ اللَّهِ')),
  (tr('الحمد لله'), tr('الْحَمْدُ لِلَّهِ')),
  (tr('الله أكبر'), tr('اللَّهُ أَكْبَرُ')),
  (tr('أستغفر الله'), tr('أَسْتَغْفِرُ اللَّهَ')),
  (tr('لا إله إلا الله'), 'لَا إِلَٰهَ إِلَّا اللَّهُ'),
  (tr('الصلاة على النبي'), tr('اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ')),
];

/// Adhkar progress (per category, per day) and the tasbeeh counter.
class WorshipState extends ChangeNotifier {
  WorshipState() {
    final a = jsonDecode(prefs.getString('azkarProgress') ?? '{}') as Map<String, dynamic>;
    _azkar = a.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v)));
    final t = jsonDecode(prefs.getString('tasbeeh') ?? '{}') as Map<String, dynamic>;
    phrase = t['phrase'] ?? 0;
    count = t['count'] ?? 0;
    cycles = t['cycles'] ?? 0;
    target = t['target'] ?? 33;
    history = Map<String, int>.from(t['history'] ?? {});
  }

  // ------------------------------------------------------------ adhkar

  /// day -> {categoryId: {'i': index reached, 'c': count on current item, 'done': epochMs}}
  late Map<String, Map<String, dynamic>> _azkar;

  Map<String, dynamic> _today(String cat) {
    final d = _azkar[dayKey(DateTime.now())] ??= {};
    return (d[cat] ??= <String, dynamic>{'i': 0, 'c': 0}) as Map<String, dynamic>;
  }

  int azkarIndex(String cat) => _today(cat)['i'] as int;
  int azkarCount(String cat) => _today(cat)['c'] as int;
  DateTime? azkarDoneAt(String cat) {
    final v = _azkar[dayKey(DateTime.now())]?[cat]?['done'];
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
  }

  /// Counts one repetition; returns true when the current dhikr is completed.
  bool azkarTap(String cat, int needed, int total) {
    final s = _today(cat);
    s['c'] = (s['c'] as int) + 1;
    var completed = false;
    if (s['c'] >= needed) {
      completed = true;
      s['c'] = 0;
      s['i'] = (s['i'] as int) + 1;
      if (s['i'] >= total) {
        s['i'] = total;
        s['done'] = DateTime.now().millisecondsSinceEpoch;
      }
    }
    _saveAzkar();
    return completed;
  }

  void azkarGoto(String cat, int i) {
    final s = _today(cat);
    s['i'] = i;
    s['c'] = 0;
    _saveAzkar();
  }

  void azkarReset(String cat) {
    _azkar[dayKey(DateTime.now())]?.remove(cat);
    _saveAzkar();
  }

  void _saveAzkar() {
    final keep = dayKey(DateTime.now().subtract(const Duration(days: 7)));
    _azkar.removeWhere((k, _) => k.compareTo(keep) < 0);
    prefs.setString('azkarProgress', jsonEncode(_azkar));
    notifyListeners();
  }

  // ------------------------------------------------------------ tasbeeh

  late int phrase, count, cycles, target;
  late Map<String, int> history; // day -> total

  int get today => history[dayKey(DateTime.now())] ?? 0;

  /// Returns true when a cycle completes (for a stronger haptic).
  bool tap() {
    count++;
    final k = dayKey(DateTime.now());
    history[k] = (history[k] ?? 0) + 1;
    var cycle = false;
    if (target > 0 && count >= target) {
      count = 0;
      cycles++;
      cycle = true;
    }
    _saveTasbeeh();
    return cycle;
  }

  void setPhrase(int i) {
    phrase = i;
    count = 0;
    cycles = 0;
    _saveTasbeeh();
  }

  void setTarget(int t) {
    target = t;
    count = 0;
    _saveTasbeeh();
  }

  void reset() {
    count = 0;
    cycles = 0;
    _saveTasbeeh();
  }

  void _saveTasbeeh() {
    prefs.setString('tasbeeh', jsonEncode({'phrase': phrase, 'count': count, 'cycles': cycles, 'target': target, 'history': history}));
    notifyListeners();
  }
}
