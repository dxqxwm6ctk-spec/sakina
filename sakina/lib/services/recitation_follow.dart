import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/quran.dart';
import '../util/arabic.dart';
import 'files.dart';
import 'mutashabih.dart';
import 'weakness.dart';
import 'recitation_engine_stub.dart' if (dart.library.ffi) 'recitation_engine_io.dart';

/// State of one expected word while following a recitation.
enum WordState { pending, read, missed, hinted }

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

  // q8_0: as accurate as the full-precision model and faster than q5_1 on
  // EveryAyah clips (5.0% vs 5.6% word errors), for 22 MB more.
  static const modelUrl = 'https://sakina-quran.github.io/sakina-app.github.io/models/ggml-quran-base-q8_0.bin';
  static const _rel = 'models/ggml-quran-base-q8_0.bin';

  /// Earlier model files, removed once the current one is in place.
  static const _old = ['models/ggml-quran-base-q5_1.bin'];

  bool get supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  // ------------------------------------------------------------ model

  double? downloadProgress; // null when not downloading
  Future<bool> get modelReady async => Files.exists(_rel);

  Future<String> _modelPath() async {
    final f = (await Files.file(_rel))!;
    if (await f.exists()) {
      _dropOld();
      return f.path;
    }
    downloadProgress = 0;
    notifyListeners();
    try {
      final req = await http.Client().send(http.Request('GET', Uri.parse(modelUrl)));
      if (req.statusCode != 200) throw HttpException('model ${req.statusCode}');
      final total = req.contentLength ?? 82000000;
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
      _dropOld();
      return f.path;
    } finally {
      downloadProgress = null;
      notifyListeners();
    }
  }

  /// Frees the space of a previous model file, if the phone still has one.
  void _dropOld() {
    for (final rel in _old) {
      Files.file(rel).then((f) async {
        if (f != null && await f.exists()) await f.delete();
      }).catchError((_) {});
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

  /// The recitation dock is open (listening or not).
  bool open = false;

  /// Words not yet recited are hidden on the page (memorisation test).
  bool hide = false;

  /// Held down: the hidden words show for a moment.
  bool peek = false;

  String? _path;
  final Map<int, (int, int)> _ayahRange = {}; // ayah id → [first, end) word index


  /// Time spent reciting in this session: runs while listening, pauses with
  /// the mic, starts over with a new session (another page, restart, close).
  final _reading = Stopwatch();
  Duration get readingTime => _reading.elapsed;

  /// Expected words of [ayahId] in this session (empty when outside it).
  List<FollowWord> wordsOf(int ayahId) {
    final r = _ayahRange[ayahId];
    return r == null ? const [] : words.sublist(r.$1, r.$2);
  }

  /// Where [ayahId]'s words start among [words].
  int? firstWordOf(int ayahId) => _ayahRange[ayahId]?.$1;

  /// Ayah id where the session starts.
  int? get firstAyah => words.isEmpty ? null : words.first.ayah.id;

  void _build(Ayah from) {
    _commitWeakness();
    drifts.clear();
    _driftsCommitted = 0;
    drift = null;
    _driftSeen.clear();
    _driftTried.clear();
    _committed.clear();
    words.clear();
    _ayahRange.clear();
    for (var id = from.id; id <= math.min(from.id + 400, 6236); id++) {
      final a = Quran.I.byId(id);
      final first = words.length;
      for (final w in a.plain.split(RegExp(r'\s+'))) {
        if (w.trim().isNotEmpty) words.add(FollowWord(a, w));
      }
      _ayahRange[id] = (first, words.length);
    }
    pos = 0;
    _base = 0;
    _marked = 0;
    _seeking = true;
    _skipHeard = 0;
    _unfreeze();
    _reading
      ..stop()
      ..reset();
  }

  /// Opens the recitation dock on the page that starts with [from].
  void openDock(Ayah from, {bool hidden = false}) {
    final cur = current;
    if (words.isEmpty || (!active && (cur == null || cur.ayah.page != from.page))) _build(from);
    open = true;
    hide = hidden || hide;
    notifyListeners();
    // Builds the whole-Quran word index ahead of the first similar-ayah check.
    Future.delayed(const Duration(milliseconds: 400), () => _index);
  }

  /// Closes the dock: stops listening and forgets the session.
  Future<void> closeDock() async {
    open = false;
    hide = false;
    peek = false;
    await stop();
    _commitWeakness();
    words.clear();
    _ayahRange.clear();
    drifts.clear();
    drift = null;
    pos = 0;
    _reading.reset();
    notifyListeners();
  }

  /// Starts again from [from]: every mark cleared.
  Future<void> restart(Ayah from) async {
    final was = active;
    if (was) await stop();
    _build(from);
    notifyListeners();
    if (was) await start(from);
  }

  void toggleHide() {
    hide = !hide;
    notifyListeners();
  }

  void setPeek(bool on) {
    if (peek == on) return;
    peek = on;
    notifyListeners();
  }

  /// Shows the next word as a hint (gold), and moves on past it.
  void hintWord() => _hint(pos + 1);

  /// Shows the rest of the current ayah as a hint.
  void hintAyah() {
    final cur = current;
    if (cur == null) return;
    _hint(_ayahRange[cur.ayah.id]!.$2);
  }

  void _hint(int end) {
    if (pos >= words.length) return;
    _seeking = false;
    end = math.min(end, words.length);
    for (var k = pos; k < end; k++) {
      words[k].state = WordState.hinted;
    }
    pos = end;
    _marked = math.max(_marked, pos);
    _expireDrift();
    notifyListeners();
    // A live whisper session would re-read its transcript from the old start and
    // undo the hint: begin a fresh one from here.
    if (active && _path != null) {
      _gen++;
      _base = pos;
      _restart(_path!);
    }
  }

  /// Starts listening from the place reached, or from [from] when the session
  /// has not started yet or the reader moved to another page.
  Future<void> start(Ayah from) async {
    if (active) return;
    error = null;
    final cur = current;
    // Resuming on the page where the reader stopped carries on; anywhere else starts afresh there.
    if (words.isEmpty || cur == null || cur.ayah.page != from.page) _build(from);
    open = true;
    active = true;
    notifyListeners();
    try {
      if (!await _engine.hasPermission()) throw Exception('mic');
      final path = _path = await _modelPath();
      await _open(path);
      if (active) _reading.start();
    } catch (e) {
      error = e.toString().contains('mic') ? 'mic' : 'model';
      active = true;
      await stop();
    }
  }

  Future<void> _open(String path) async {
    if (!active) return;
    _base = pos;
    _skipHeard = 0;
    _seeking = pos == 0 && words.every((w) => w.state == WordState.pending);
    _unfreeze();
    _commits.clear();
    _cuts = 0;
    _listening = true;
    final gen = _gen;
    // Bias decoding toward the words that should come next.
    await _engine.open(path, words.skip(pos).take(30).map((w) => w.text).join(' '), (t) {
      if (!active || gen != _gen) return;
      _noteCommit(t);
      _align(t, path);
    });
  }

  int _marked = 0; // one past the last word the previous pass coloured

  // The transcript only grows: all but its last words stop changing. The
  // alignment of that settled prefix is kept, so each partial re-reads only
  // its tail (and a long recitation never needs a fresh whisper session).
  List<String> _fzHeard = const [];
  int _fzP = 0;

  void _unfreeze() {
    _fzHeard = const [];
    _fzP = _base;
  }

  // ---------------------------------------------------------------- start

  /// A fresh session first finds where the reader began: anywhere from the
  /// page's first ayah on, not necessarily its start.
  bool _seeking = false;

  /// Heard words before the place found (أعوذ بالله، البسملة، a false start).
  int _skipHeard = 0;

  /// Where the first heard words sit among the expected ones: (word index,
  /// heard words to skip), or null until three words agree clearly.
  (int, int)? _seek(List<String> heard) {
    const n = 3, maxSkip = 14; // أعوذ بالله (5) and the basmala (4), with room to spare
    if (heard.length < n) return null;
    final cands = <(double, int, int)>[]; // (score, word, skipped)
    final skipEnd = math.min(maxSkip, heard.length - n);
    for (var k = 0; k <= skipEnd; k++) {
      final h0 = heard[k], h0s = skeleton(h0);
      // The page being read and a few after it (~800 words): fast, and a
      // similar phrase far away cannot take the place.
      for (var j = 0; j + n <= math.min(words.length, 800); j++) {
        final first = _sim(h0, h0s, words[j].norm, words[j].skel);
        if (first < .7) continue;
        var sum = first;
        for (var q = 1; q < n; q++) {
          final h = heard[k + q];
          sum += _sim(h, skeleton(h), words[j + q].norm, words[j + q].skel);
        }
        // Prefer an ayah's first word, the nearer place, and fewer skipped words.
        final ayahStart = _ayahRange[words[j].ayah.id]?.$1 == j;
        cands.add((sum / n + (ayahStart ? .04 : 0) - j * .00002 - k * .01, j, k));
      }
    }
    if (cands.isEmpty) return null;
    cands.sort((a, b) => b.$1.compareTo(a.$1));
    final top = cands.first;
    // The best place somewhere else (a repeated phrase): it must be clearly behind.
    final other = cands.where((c) => (c.$2 - top.$2).abs() > n).firstOrNull;
    if (top.$1 < .8 || (other != null && top.$1 - other.$1 < .05)) return null;
    return (top.$2, top.$3);
  }

  // The live model decodes a window of audio and starts a new one at a breath.
  // A reader who takes none for ~25 s is cut mid-speech, and a word straddling
  // that cut can be lost: only there is a short gap forgiven.
  int _cuts = 0;
  final List<int> _commits = []; // heard-word index of each such cut

  void _noteCommit(String transcript) {
    if (_engine.hardCuts == _cuts) return;
    _cuts = _engine.hardCuts;
    _commits.add(normalizeArabic(transcript).split(' ').where((w) => w.isNotEmpty).length);
  }

  bool _nearCommit(int heardIndex) => _commits.any((c) => (heardIndex - c).abs() <= 4);

  @visibleForTesting
  void debugAlign(List<FollowWord> ws, String transcript, {List<int> commits = const [], bool seek = false}) {
    words
      ..clear()
      ..addAll(ws);
    pos = _base = _marked = 0;
    drifts.clear();
    drift = null;
    _driftSeen.clear();
    _driftTried.clear();
    _seeking = seek;
    _skipHeard = 0;
    _unfreeze();
    _commits
      ..clear()
      ..addAll(commits);
    _align(transcript, '');
  }

  @visibleForTesting
  void debugPartial(String transcript) => _align(transcript, '');

  /// Words at the end of a partial that may still change.
  static const _unsettled = 12;

  /// Aligns the session transcript with the expected words from [_base].
  ///
  /// The model's transcript is noisy and it drops a word now and then
  /// (notably where it commits a window every ~25 s), so:
  /// * the next expected word is preferred, even when spelled a little off;
  /// * a jump ahead needs a strong match on a word of three letters or more,
  ///   confirmed by the next heard word following on; the last heard word
  ///   (still being decoded) never jumps;
  /// * a skipped word counts as missed, except a gap of one or two words
  ///   right at one of the model's window cuts, where it drops words itself,
  ///   and a lone short word (two letters or fewer) between two read ones;
  /// * going back to re-read is followed: the place moves back, what was read
  ///   stays read, and a missed word read again turns right.
  void _align(String transcript, String path) {
    final heard = normalizeArabic(transcript).split(' ').where((w) => w.isNotEmpty).toList();
    if (_seeking) {
      final found = _seek(heard);
      if (found == null) return; // not sure yet where the reader began
      _seeking = false;
      _base = pos = _marked = found.$1;
      _skipHeard = found.$2;
      _unfreeze();
      notifyListeners();
    }
    var i0 = _skipHeard, p = _base;
    final fz = _fzHeard.length;
    if (fz > 0 && heard.length >= fz && _samePrefix(heard, _fzHeard)) {
      i0 = fz;
      p = _fzP;
    } else {
      _unfreeze();
    }
    // Clear what the last pass coloured after the settled point.
    for (var k = p; k < math.min(_marked, words.length); k++) {
      if (words[k].state != WordState.hinted) words[k].state = WordState.pending;
    }
    var settledI = 0, settledP = p;
    var run = -1; // first of the heard words in a row that fit nowhere near
    for (var i = i0; i < heard.length; i++) {
      final before = p;
      final h = heard[i];
      final next = i + 1 < heard.length ? heard[i + 1] : null;
      final last = i == heard.length - 1;
      final m = _match(h, next, p, allowSkip: !last && h.length >= 3);
      // Going back to re-read (the ayah again, or a few words to fix a slip):
      // follow the reader back. Words already read stay shown, and a word
      // marked missed turns right once it is read.
      if (m == null || m.start > p) {
        final b = _backTo(heard, i, p);
        if (b != null) {
          run = -1;
          words[b].state = WordState.read;
          p = b + 1;
          if (i + 1 <= heard.length - _unsettled) {
            settledI = i + 1;
            settledP = p;
          }
          continue;
        }
      }
      if (m != null) {
        final gap = m.start - p;
        final after = i + (m.usedNext ? 2 : 1);
        if (gap > 0 && !_followsOn(heard, after, m.end)) {
          // An unconfirmed jump: more likely noise than a skip.
        } else {
          // A word or two lost at a window cut is the model's, not the reader's;
          // so is a lone short word (ما، من، لا، في…), which the model often
          // drops or glues onto its neighbour.
          final forgiven = (gap <= 2 && _nearCommit(i)) || (gap == 1 && words[p].norm.length <= 2);
          // A real skip may be a similar ayah's wording (فإن الله غفور رحيم for
          // فلا إثم عليه إن الله غفور رحيم): look where the heard words come from.
          if (gap > 0 && !forgiven) _checkDrift(heard, math.max(0, run >= 0 ? run : i - 1), math.min(heard.length - 1, i + 3), p);
          for (var k = p; k < m.start; k++) {
            words[k].state = forgiven ? WordState.read : WordState.missed;
          }
          for (var k = m.start; k < m.end; k++) {
            words[k].state = WordState.read;
          }
          p = m.end;
          if (m.usedNext) i++;
        }
      }
      if (p != before) {
        run = -1;
      } else if (!last) {
        if (run < 0) run = i;
        if (i - run >= 2) _checkDrift(heard, run, i, p);
      }
      if (i + 1 <= heard.length - _unsettled) {
        settledI = i + 1;
        settledP = p;
      }
    }
    if (settledI > fz) {
      _fzHeard = heard.sublist(0, settledI);
      _fzP = settledP;
    }
    _marked = math.max(p, _marked);
    if (p != pos) pos = p;
    _expireDrift();
    notifyListeners();
  }

  // ------------------------------------------------------------ similar ayat

  /// Slips into a similar ayah in this session, and the latest one (shown until
  /// dismissed, or left behind: see [_expireDrift]).
  final List<Drift> drifts = [];
  Drift? drift;
  final Set<String> _driftSeen = {}, _driftTried = {};

  @visibleForTesting
  QuranIndex? debugIndex;
  QuranIndex? get _index {
    if (debugIndex != null) return debugIndex;
    try {
      return QuranIndex.all;
    } catch (_) {
      return null; // the Quran text is not loaded (tests)
    }
  }

  /// The notice goes by itself once the reader has finished the two ayat after
  /// the slip, or gone on to the next page, whichever comes first.
  void _expireDrift() {
    final d = drift;
    if (d == null || words.isEmpty) return;
    final cur = current?.ayah;
    final reached = cur?.id ?? words.last.ayah.id + 1;
    if (reached > d.expected.id + 2 || (cur != null && cur.page > d.expected.page)) drift = null;
  }

  void dismissDrift() {
    drift = null;
    notifyListeners();
  }

  /// Heard words [from]..[to] fit nowhere near expected word [p]: when they are
  /// read in another ayah that carries on from the same words (or shares most of
  /// its words with this one), the reader has slipped into a similar ayah.
  void _checkDrift(List<String> heard, int from, int to, int p) {
    if (p <= 0 || p >= words.length) return;
    final run = heard.sublist(from, math.min(to + 1, from + 6));
    if (!_driftTried.add('$p|${run.join(' ')}')) return;
    final idx = _index;
    if (idx == null) return;
    final exp = words[p].ayah;
    final near0 = words[math.max(0, p - _backReach)].ayah.id, near1 = words[math.min(words.length - 1, p + 8)].ayah.id;
    for (final (start, score) in idx.find(run, _sim)) {
      if (score < .8) break;
      final said = idx.ayah[start];
      if (said.id >= near0 && said.id <= near1) continue; // re-reading or a skip on the page
      if (!_sameLeadIn(idx, start, p) && !_sharedWords(idx, start, exp)) continue;
      if (_driftSeen.add('${exp.id}-${said.id}')) {
        drift = Drift(exp, said);
        drifts.add(drift!);
      }
      return;
    }
  }

  bool _sameLeadIn(QuranIndex idx, int start, int p) {
    final need = math.min(2, math.min(p, start));
    if (need == 0) return false;
    for (var k = 1; k <= need; k++) {
      final w = words[p - k];
      if (_sim(w.norm, w.skel, idx.norm[start - k], idx.skel[start - k]) < .85) return false;
    }
    return true;
  }

  bool _sharedWords(QuranIndex idx, int start, Ayah exp) {
    final a = {for (final w in wordsOf(exp.id)) w.skel}, b = idx.ayahSkeletons(start);
    final union = a.union(b).length;
    return union > 0 && a.intersection(b).length / union >= .5;
  }

  // ------------------------------------------------------------ weakness

  final Set<int> _committed = {}; // ayat already recorded this session
  int _driftsCommitted = 0;

  /// Records each ayah recited through in this session into [Weakness]: once
  /// per ayah, when none of its words is still waiting.
  void _commitWeakness() {
    if (words.isEmpty) return;
    final add = <int, double>{}, clean = <int>{};
    for (final e in _ayahRange.entries) {
      if (_committed.contains(e.key)) continue;
      final ws = words.sublist(e.value.$1, e.value.$2);
      if (ws.isEmpty || ws.any((w) => w.state == WordState.pending)) continue;
      _committed.add(e.key);
      // Not the words it did not hear: those are too often the model's own slips.
      final weight = ws.where((w) => w.state == WordState.hinted).length * .5;
      if (weight == 0) {
        clean.add(e.key);
      } else {
        add[e.key] = weight;
      }
    }
    for (final d in drifts.skip(_driftsCommitted)) {
      add[d.expected.id] = (add[d.expected.id] ?? 0) + 1;
      clean.remove(d.expected.id);
    }
    _driftsCommitted = drifts.length;
    if (add.isEmpty && clean.isEmpty) return;
    try {
      Weakness.I.record(add, clean);
    } catch (e) {
      debugPrint('weakness: $e');
    }
  }

  /// How far back a re-reading is looked for: about the ayah before.
  static const _backReach = 30;

  /// The earlier word heard word [i] re-reads, when the reader went back:
  /// a close match on the nearest earlier word, with the next heard word
  /// following on from it (so a common word heard alone does not pull back).
  int? _backTo(List<String> heard, int i, int p) {
    if (p == 0 || i + 1 >= heard.length) return null;
    final h = heard[i], hs = skeleton(h);
    for (var b = p - 1; b >= math.max(0, p - _backReach); b--) {
      final w = words[b];
      final s = _sim(h, hs, w.norm, w.skel);
      if (s < (h.length >= 3 ? .8 : .99)) continue;
      if (_followsOn(heard, i + 1, b + 1)) return b;
    }
    return null;
  }

  static bool _samePrefix(List<String> a, List<String> prefix) {
    for (var k = 0; k < prefix.length; k++) {
      if (a[k] != prefix[k]) return false;
    }
    return true;
  }

  /// Whether heard word [i] carries on from expected word [e] (or the one after).
  bool _followsOn(List<String> heard, int i, int e) {
    if (i >= heard.length || e >= words.length) return false;
    final h = heard[i], hs = skeleton(h);
    if (_sim(h, hs, words[e].norm, words[e].skel) >= .6) return true;
    return e + 1 < words.length && _sim(h, hs, words[e + 1].norm, words[e + 1].skel) >= .75;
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
    _reading.stop();
    _commitWeakness();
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
