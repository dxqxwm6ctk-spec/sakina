import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/azkar.dart';
import 'files.dart';
import '../l10n/tr.dart';

/// One Hisn al-Muslim chapter recording.
class AzkarRecording {
  const AzkarRecording(this.title, this.url);
  final String title, url;
  String get file => url.split('/').last;
  String get https => url.replaceFirst('http://', 'https://');
  String get http => url.replaceFirst('https://', 'http://');
}

/// Audio for the adhkar, from the Hisn al-Muslim index (hisnmuslim.com).
/// The index is cached on disk so downloaded recordings play with no connection.
class AzkarAudio {
  static const _index = 'https://www.hisnmuslim.com/api/ar/husn_ar.json';
  static const _indexRel = 'azkar/index.json';
  static List<AzkarRecording>? _list;

  /// Our categories whose title differs from the Hisn al-Muslim chapter title.
  static final _alias = {
    'morning': tr('أذكار الصباح والمساء'),
    'evening': tr('أذكار الصباح والمساء'),
    'sleep': tr('أذكار النوم'),
    'wake': tr('أذكار الاستيقاظ من النوم'),
    'prayer': tr('الأذكار بعد السلام من الصلاة'),
  };

  /// Categories that have no recording (Quranic duas are read from the Mushaf).
  static bool hasAudio(AzkarCategory c) => c.id != 'quran';

  static String norm(String s) => s
      .replaceAll(RegExp(r'[ً-ٰٟـ]'), '')
      .replaceAll(RegExp('[أإآٱ]'), tr('ا'))
      .replaceAll(tr('ة'), tr('ه'))
      .replaceAll(tr('ى'), tr('ي'))
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static List<AzkarRecording> parse(String body) {
    final out = <AzkarRecording>[];
    void walk(Object? j) {
      if (j is Map) {
        final t = j['TITLE'], u = j['AUDIO_URL'];
        if (t is String && u is String && u.isNotEmpty) {
          out.add(AzkarRecording(t, u));
        } else {
          j.values.forEach(walk);
        }
      } else if (j is List) {
        j.forEach(walk);
      }
    }

    walk(jsonDecode(body.replaceFirst('﻿', '')));
    return out;
  }

  static Future<List<AzkarRecording>> recordings() async {
    if (_list != null) return _list!;
    final f = await Files.file(_indexRel);
    if (f != null && await f.exists()) {
      try {
        return _list = parse(await f.readAsString());
      } catch (_) {}
    }
    final r = await getOk(_index);
    final body = utf8.decode(r.bodyBytes);
    _list = parse(body);
    await f?.writeAsString(body);
    return _list!;
  }

  static Future<AzkarRecording?> find(AzkarCategory c) async {
    if (!hasAudio(c)) return null;
    return match(await recordings(), c);
  }

  static AzkarRecording? match(List<AzkarRecording> list, AzkarCategory c) {
    if (!hasAudio(c)) return null;
    final want = norm(_alias[c.id] ?? c.title);
    for (final r in list) {
      if (norm(r.title) == want) return r;
    }
    for (final r in list) {
      final n = norm(r.title);
      if (n.contains(want) || want.contains(n)) return r;
    }
    return null;
  }

  static String _rel(AzkarRecording r) => 'azkar/${r.file}';

  static Future<String?> localPath(AzkarRecording r) async {
    if (kIsWeb || !await Files.exists(_rel(r))) return null;
    return (await Files.file(_rel(r)))!.path;
  }

  static Future<void> download(AzkarRecording r) async {
    if (kIsWeb || await Files.exists(_rel(r))) return;
    final bytes = await getFirst([r.https, r.http], timeout: const Duration(minutes: 3));
    await (await Files.file(_rel(r)))!.writeAsBytes(bytes);
  }

  /// Downloads the recordings of the main adhkar (morning/evening, sleep, waking, after prayer).
  static Future<int> downloadMain() async {
    var n = 0;
    final seen = <String>{};
    for (final c in Azkar.main) {
      final r = await find(c);
      if (r == null || !seen.add(r.file)) continue;
      await download(r);
      n++;
    }
    return n;
  }
}
