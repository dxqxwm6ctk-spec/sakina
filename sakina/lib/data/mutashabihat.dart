import 'dart:convert';

import 'package:flutter/services.dart';

import 'quran.dart';

/// One group of similar ayat with its «ضابط»: the note on how to tell them apart.
class MGroup {
  MGroup(this.note, this.ayat);
  final String note;
  final List<Ayah> ayat;
}

/// المتشابهات from الموسوعة القرآنية (quranpedia.net, «نظائر كل آية»), bundled
/// in assets/data/mutashabihat.json: free to use in apps.
class Mutashabihat {
  Mutashabihat._(this.groups, this.version) {
    for (final g in groups) {
      for (final a in g.ayat) {
        (_byAyah[a.id] ??= []).add(g);
      }
    }
  }

  static Mutashabihat? _i;
  static Future<Mutashabihat>? _loading;
  static Mutashabihat? get loaded => _i;

  static Future<Mutashabihat> load() => _loading ??= () async {
        final raw = jsonDecode(await rootBundle.loadString('assets/data/mutashabihat.json')) as Map<String, dynamic>;
        final q = Quran.I;
        final groups = [
          for (final g in raw['groups'] as List)
            MGroup(g['n'] as String, [for (final r in g['a'] as List) q.at(r[0] as int, r[1] as int)]),
        ];
        return _i = Mutashabihat._(groups, raw['version'] as String? ?? '');
      }();

  final List<MGroup> groups;
  final String version;
  final Map<int, List<MGroup>> _byAyah = {};

  List<MGroup> ofAyah(int id) => _byAyah[id] ?? const [];

  /// The group that has both ayat, if the source pairs them.
  MGroup? pair(int a, int b) {
    for (final g in ofAyah(a)) {
      if (g.ayat.any((x) => x.id == b)) return g;
    }
    return null;
  }
}
