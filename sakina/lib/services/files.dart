import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../util/arabic.dart';
import '../l10n/tr.dart';

/// App-private storage for downloaded Mushaf pages, fonts, audio and tafsir.
/// Returns null on web, where everything stays in memory.
class Files {
  static Directory? _root;

  static Future<Directory?> root() async {
    if (kIsWeb) return null;
    return _root ??= await getApplicationSupportDirectory();
  }

  static Future<File?> file(String rel) async {
    final r = await root();
    if (r == null) return null;
    final f = File('${r.path}/$rel');
    await f.parent.create(recursive: true);
    return f;
  }

  static Future<bool> exists(String rel) async {
    final f = await file(rel);
    return f != null && await f.exists() && await f.length() > 0;
  }

  /// Total bytes used under [dir] (relative).
  static Future<int> usage(String dir) async {
    final r = await root();
    if (r == null) return 0;
    final d = Directory('${r.path}/$dir');
    if (!await d.exists()) return 0;
    var total = 0;
    await for (final e in d.list(recursive: true)) {
      if (e is File) total += await e.length();
    }
    return total;
  }

  /// Number of non-empty files under [dir] ending with [suffix].
  static Future<int> count(String dir, String suffix) async {
    final r = await root();
    if (r == null) return 0;
    final d = Directory('${r.path}/$dir');
    if (!await d.exists()) return 0;
    var n = 0;
    await for (final e in d.list()) {
      if (e is File && e.path.endsWith(suffix) && await e.length() > 0) n++;
    }
    return n;
  }

  static Future<void> clear(String dir) async {
    final r = await root();
    if (r == null) return;
    final d = Directory('${r.path}/$dir');
    if (await d.exists()) await d.delete(recursive: true);
  }
}

class NetError implements Exception {
  const NetError(this.message);
  final String message;
  @override
  String toString() => message;
}

final http.Client net = http.Client();

/// GET with a timeout; throws on non-200.
Future<http.Response> getOk(String url, {Duration timeout = const Duration(seconds: 20)}) async {
  final r = await net.get(Uri.parse(url)).timeout(timeout);
  if (r.statusCode != 200) throw NetError('HTTP ${r.statusCode} for $url');
  return r;
}

/// Tries each URL in turn and returns the first successful body.
Future<Uint8List> getFirst(List<String> urls, {Duration timeout = const Duration(seconds: 30)}) async {
  Object? last;
  for (final u in urls) {
    try {
      return (await getOk(u, timeout: timeout)).bodyBytes;
    } catch (e) {
      last = e;
    }
  }
  throw last ?? const NetError('no url');
}

String formatBytes(int b) {
  if (b >= 1 << 30) return tr('{0} غ.ب', [ar((b / (1 << 30)).toStringAsFixed(1))]);
  if (b >= 1 << 20) return tr('{0} م.ب', [ar((b / (1 << 20)).round())]);
  return tr('{0} ك.ب', [ar((b / 1024).round())]);
}
