import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'audio.dart';

/// Reciter portraits published by Quran.com (static.qurancdn.com). Matched by the
/// reciter's Arabic name, so mp3quran.net recordings by the same sheikh get one too.
/// Each photo is downloaded once and kept in the on-device cache.
class ReciterPhotos {
  static const _base = 'https://static.qurancdn.com/images/reciters/';

  static const Map<String, String> _byName = {
    'محمود خليل الحصري': '5/mahmoud-khalil-al-hussary-profile.png',
    'خليفة الطنيجي': '11/khalifa-al-tunaiji-profile.jpeg',
    'عبد الباسط عبد الصمد': '1/abdelbasset-profile.jpeg',
    'سعود الشريم': '8/saoud-shuraim-profile.jpeg',
    'مشاري راشد العفاسي': '6/mishary-rashid-alafasy-profile.jpeg',
    'مشاري العفاسي': '6/mishary-rashid-alafasy-profile.jpeg', // mp3quran.net spelling
    'محمد صديق المنشاوي': '7/mohamed-siddiq-el-minshawi-profile.jpeg',
    'أبو بكر الشاطري': '3/abu-bakr-al-shatri-pofile.jpeg',
    'هاني الرفاعي': '4/hani-ar-rifai-profile.jpeg',
    'عبد الرحمن السديس': '2/abdul-rahman-al-sudais-profile.jpeg',
    // English names (app in English)
    'Mahmoud Khalil Al-Husary': '5/mahmoud-khalil-al-hussary-profile.png',
    'Abdul Basit Abdul Samad': '1/abdelbasset-profile.jpeg',
    'Saud Al-Shuraim': '8/saoud-shuraim-profile.jpeg',
    'Mishary Rashid Alafasy': '6/mishary-rashid-alafasy-profile.jpeg',
    'Muhammad Siddiq Al-Minshawi': '7/mohamed-siddiq-el-minshawi-profile.jpeg',
    'Abu Bakr Al-Shatri': '3/abu-bakr-al-shatri-pofile.jpeg',
    'Hani Ar-Rifai': '4/hani-ar-rifai-profile.jpeg',
    'Abdul Rahman Al-Sudais': '2/abdul-rahman-al-sudais-profile.jpeg',
  };

  /// Letters only, with spelling variants folded («عبدالرحمن» = «عبد الرحمن», ى = ي, …).
  static String _norm(String s) => s
      .replaceAll(RegExp('[ً-ْٰ\\s]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .toLowerCase();

  static final Map<String, String> _index = {for (final e in _byName.entries) _norm(e.key): e.value};

  static String? urlFor(Reciter r) {
    final n = _norm(r.name);
    final path = _index[n] ?? _index.entries.where((e) => n.contains(e.key)).firstOrNull?.value;
    return path == null ? null : '$_base$path';
  }

  static final Map<String, Future<File>> _files = {};

  /// The cached file for [url]; fails when it is not cached yet and the device is offline.
  static Future<File> file(String url) => _files[url] ??= DefaultCacheManager().getSingleFile(url).catchError((Object e) {
        _files.remove(url); // allow a retry later (e.g. once back online)
        throw e;
      });
}
