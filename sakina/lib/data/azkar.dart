import 'dart:convert';

import 'package:flutter/services.dart';

class Dhikr {
  const Dhikr(this.text, this.count, this.ref, this.virtue, {this.quran = false});
  final String text, ref, virtue;
  final int count;
  final bool quran;
}

class AzkarCategory {
  const AzkarCategory(this.id, this.title, this.items);
  final String id, title;
  final List<Dhikr> items;
}

/// Hisn al-Muslim adhkar (with references) + Quranic duas taken from the bundled Mushaf text.
class Azkar {
  static late List<AzkarCategory> main;
  static late List<AzkarCategory> other;

  static Future<void> load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/data/azkar.json')) as Map<String, dynamic>;
    List<AzkarCategory> parse(List l) => l
        .map((c) => AzkarCategory(
              c['id'],
              c['title'],
              (c['items'] as List).map((d) => Dhikr(d['t'], d['n'] as int, d['r'] ?? '', d['d'] ?? '', quran: d['q'] == true)).toList(),
            ))
        .toList();
    main = parse(j['main']);
    other = parse(j['other']);
  }

  static AzkarCategory byId(String id) => [...main, ...other].firstWhere((c) => c.id == id);
}
