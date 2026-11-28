import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/quran.dart';
import '../util/arabic.dart';
import 'files.dart';
import 'recitation_engine_stub.dart' if (dart.library.ffi) 'recitation_engine_io.dart';

/// State of one expected word while following a recitation.
enum WordState { pending, read, missed }

class FollowWord {
  FollowWord(this.ayah, this.text) : norm = normalizeArabic(text);
  final Ayah ayah;
  final String text, norm;
  WordState state = WordState.pending;
}

/// Follows the reader's recitation on the device: the microphone feeds a Quran-trained
/// Whisper model (tarteel-ai/whisper-base-ar-quran, Apache-2.0, whisper.cpp format,
/// downloaded once), and each transcript is aligned to the expected words.
class RecitationFollow extends ChangeNotifier {
  RecitationFollow._();
  static final I = RecitationFollow._();

  static const modelUrl = 'https://sakina-quran.github.io/sakina-app.github.io/models/ggml-quran-base-q5_1.bin';
  static const _rel = 'models/ggml-quran-base-q5_1.bin';

  bool get supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  // ------------------------------------------------------------ model

  double? downloadProgress; // null when not downloading
  Future<bool> get modelReady async => Files.exists(_rel);

  Future<String> _modelPath() async {
    final f = (await Files.file(_rel))!;
    if (await f.exists()) return f.path;
    downloadProgress = 0;
    notifyListeners();
    try {
      final req = await http.Client().send(http.Request('GET', Uri.parse(modelUrl)));
      if (req.statusCode != 200) throw HttpException('model ${req.statusCode}');
      final total = req.contentLength ?? 60000000;
      final tmp = File('${f.path}.part');
      await tmp.parent.create(recursive: true);
      final sink = tmp.openWrite();
      var got = 0;
      await for (final chunk in req.stream) {
        sink.add(chunk);
        got += chunk.length;
        downloadProgress = got / total;
        notifyListeners();
      }
      await sink.close();
      await tmp.rename(f.path);
      return f.path;
    } finally {
      downloadProgress = null;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------ session

  bool active = false;
  int _gen = 0; // bumps on stop; stale callbacks from an old session are ignored
  bool _listening = false;
  String? error;
  final List<FollowWord> words = [];
  int pos = 0; // next expected word
  int _base = 0; // first word of the current whisper session

  final _engine = RecitationEngine();

  FollowWord? get current => pos < words.length ? words[pos] : null;

  /// Starts following from [from] (the first ayah on the page being read).
  Future<void> start(Ayah from) async {
    if (active) return;
    error = null;
    words.clear();
    for (var id = from.id; id <= math.min(from.id + 400, 6236); id++) {
      final a = Quran.I.byId(id);
      for (final w in a.plain.split(RegExp(r'\s+'))) {
        if (w.trim().isNotEmpty) words.add(FollowWord(a, w));
      }
    }
    pos = 0;
    active = true;
    notifyListeners();
    try {
      if (!await _engine.hasPermission()) throw Exception('mic');
      final path = await _modelPath();
      await _open(path);
    } catch (e) {
      error = e.toString().contains('mic') ? 'mic' : 'model';
      active = true;
      await stop();
    }
  }

  Future<void> _open(String path) async {
    if (!active) return;
    _base = pos;
    _listening = true;
    final gen = _gen;
    // Bias decoding toward the words that should come next.
    await _engine.open(path, words.skip(pos).take(30).map((w) => w.text).join(' '), (t) {
      if (active && gen == _gen) _align(t, path);
    });
  }

  /// Re-aligns the whole transcript of this session from [_base].
  void _align(String transcript, String path) {
    final heard = normalizeArabic(transcript).split(' ').where((w) => w.isNotEmpty).toList();
    var p = _base;
    for (final h in heard) {
      // Look a few words ahead for the best match; skipped words count as missed.
      var best = -1;
      var bestScore = 0.0;
      for (var j = p; j < math.min(p + 6, words.length); j++) {
        final s = _similar(h, words[j].norm);
        if (s > bestScore) {
          bestScore = s;
          best = j;
        }
        if (s >= .95) break;
      }
      if (best >= 0 && bestScore >= .68) {
        for (var k = p; k < best; k++) {
          words[k].state = WordState.missed;
        }
        words[best].state = WordState.read;
        p = best + 1;
      }
    }
    if (p != pos) {
      pos = p;
      notifyListeners();
    }
    // Keep each whisper session short so decoding stays fast.
    if (heard.length > 45) _restart(path);
  }

  bool _restarting = false;
  Future<void> _restart(String path) async {
    if (_restarting) return;
    _restarting = true;
    final gen = _gen;
    await _close();
    if (active && gen == _gen) await _open(path);
    _restarting = false;
  }

  Future<void> _close() async {
    _listening = false;
    await _engine.close();
  }

  /// Stops at once: the bar hides and the microphone closes; the model is freed
  /// in the background (finishing a whisper pass can take a moment).
  Future<void> stop() async {
    if (!active && !_listening) return;
    active = false;
    _gen++;
    notifyListeners();
    try {
      await _close().timeout(const Duration(seconds: 3));
    } catch (_) {}
    unawaited(_engine.release().catchError((_) {}));
  }

  /// Levenshtein similarity in 0..1.
  static double _similar(String a, String b) {
    if (a == b) return 1;
    if (a.isEmpty || b.isEmpty) return 0;
    final m = a.length, n = b.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    for (var i = 1; i <= m; i++) {
      final cur = List<int>.filled(n + 1, 0)..[0] = i;
      for (var j = 1; j <= n; j++) {
        cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
      }
      prev = cur;
    }
    return 1 - prev[n] / math.max(m, n);
  }
}
