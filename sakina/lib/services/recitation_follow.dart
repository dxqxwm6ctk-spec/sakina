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
  FollowWord(this.ayah, this.text) : norm = followNorm(text) {
    skel = skeleton(norm);
  }
  final Ayah ayah;
  final String text, norm;
  late final String skel;
  WordState state = WordState.pending;
}

/// Uthmani spelling brought to the plain spelling the model writes: the dagger
/// alef is read as an alef (ٱلْكِتَٰبُ → الكتاب), except on a waw or alef maqsura
/// where it replaces the letter (ٱلصَّلَوٰةَ → الصلاة, مُوسَىٰ → موسى).
String followNorm(String s) => normalizeArabic(s
    .replaceAll(RegExp('و[\u064B-\u065F]*\u0670'), 'ا')
    .replaceAll(RegExp('ى[\u064B-\u065F]*\u0670'), 'ى')
    .replaceAll('\u0670', 'ا'));

/// The word without alefs: what is left when spellings differ only in a long
/// vowel (الرحمن / الرحمان, ذلك / ذالك, هذا / هاذا).
String skeleton(String w) => w.replaceAll('ا', '');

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

  late final _engine = RecitationEngine();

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
    _marked = 0;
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

  int _marked = 0; // one past the last word the previous pass coloured

  @visibleForTesting
  void debugAlign(List<FollowWord> ws, String transcript) {
    words
      ..clear()
      ..addAll(ws);
    pos = _base = _marked = 0;
    _align(transcript, '');
  }

  /// Re-aligns the whole transcript of this session from [_base].
  ///
  /// The model's transcript is noisy, so a word only counts as missed when the
  /// reader clearly went on past it: the next word is preferred, a jump ahead
  /// needs a strong match on a word of three letters or more, and the last
  /// heard word (still being decoded) never jumps.
  void _align(String transcript, String path) {
    final heard = normalizeArabic(transcript).split(' ').where((w) => w.isNotEmpty).toList();
    // Each pass reads the session from its start: clear what the last pass coloured.
    for (var k = _base; k < math.min(_marked, words.length); k++) {
      words[k].state = WordState.pending;
    }
    var p = _base;
    for (var i = 0; i < heard.length; i++) {
      final h = heard[i];
      final next = i + 1 < heard.length ? heard[i + 1] : null;
      final last = i == heard.length - 1;
      final m = _match(h, next, p, allowSkip: !last && h.length >= 3);
      if (m == null) continue;
      for (var k = p; k < m.start; k++) {
        words[k].state = WordState.missed;
      }
      for (var k = m.start; k < m.end; k++) {
        words[k].state = WordState.read;
      }
      p = m.end;
      if (m.usedNext) i++;
    }
    _marked = math.max(p, _marked);
    if (p != pos) pos = p;
    notifyListeners();
    // Keep each whisper session short so decoding stays fast.
    if (heard.length > 45) _restart(path);
  }

  /// Best place for heard word [h] at or after expected word [p]. Also tries the
  /// model joining two words (يا أيها → ياايها) or splitting one (ياأيها → يا أيها).
  ({int start, int end, bool usedNext})? _match(String h, String? next, int p, {required bool allowSkip}) {
    final hs = skeleton(h);
    ({int start, int end, bool usedNext})? best;
    var bestScore = -1.0;
    final reach = allowSkip ? math.min(p + 5, words.length) : math.min(p + 1, words.length);
    for (var j = p; j < reach; j++) {
      final w = words[j];
      // (similarity, end, uses the next heard word, joined/split guess)
      final cands = <(double, int, bool, bool)>[
        (_sim(h, hs, w.norm, w.skel), j + 1, false, false),
        if (j + 1 < words.length) (_sim(h, hs, w.norm + words[j + 1].norm, w.skel + words[j + 1].skel), j + 2, false, true),
        if (next != null) (_sim(h + next, hs + skeleton(next), w.norm, w.skel), j + 1, true, true),
      ];
      for (final (s, end, usedNext, joined) in cands) {
        // The next word needs a fair match; skipping words, or guessing that the
        // model joined or split words, needs a strong one.
        final need = joined ? .88 : (j == p ? .6 : .82);
        if (s < need) continue;
        final score = s - .05 * (j - p) - (joined ? .1 : 0);
        if (score > bestScore) {
          bestScore = score;
          best = (start: j, end: end, usedNext: usedNext);
        }
      }
      if (j == p && bestScore >= .9) break; // the next word itself: take it
    }
    return best;
  }

  static double _sim(String a, String as, String b, String bs) => math.max(_similar(a, b), _similar(as, bs));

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
