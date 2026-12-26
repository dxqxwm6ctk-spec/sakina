import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'dhikr_count.dart';
import 'dhikr_engine_stub.dart' if (dart.library.ffi) 'dhikr_engine_io.dart';
import 'files.dart';
import 'recitation_follow.dart';

/// «عدّ بالصوت»: counts a dhikr said aloud, on the device.
///
/// The microphone is cut into pieces at the pauses between passes; each piece
/// is transcribed on its own by OpenAI's multilingual Whisper base (MIT, q8_0,
/// 82 MB, downloaded once) and [DhikrCounter] counts the dhikr in it. Hearing
/// pieces apart matters: Whisper drops repeated text inside one transcription.
/// Measured on adhkar said 3–8 times by four Arabic voices: every count exact,
/// and nothing counted on other speech or Quran recitation (ci/dhikr_eval.py).
class DhikrListen extends ChangeNotifier {
  DhikrListen._();
  static final I = DhikrListen._();

  static const modelUrl = 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q8_0.bin';
  static const _rel = 'models/ggml-base-q8_0.bin';
  static const _minModelBytes = 70 * 1000 * 1000;

  bool get supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  bool active = false;
  String? error; // 'mic' | 'model'
  double? downloadProgress;

  /// What the model heard in the last piece (shown faintly, for trust).
  String heard = '';

  /// Loudness of the microphone, 0..1, for the listening indicator.
  double level = 0;

  final _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  DhikrCounter? _counter;
  void Function(int passes)? _onPasses;
  final _vad = PauseSplitter();
  final List<Int16List> _queue = [];
  bool _busy = false;
  int _gen = 0;

  // ------------------------------------------------------------ model

  Future<bool> get modelReady async {
    final f = await Files.file(_rel);
    return f != null && await f.exists() && await f.length() >= _minModelBytes;
  }

  Future<String> _modelPath() async {
    final f = (await Files.file(_rel))!;
    if (await f.exists() && await f.length() >= _minModelBytes) return f.path;
    downloadProgress = 0;
    notifyListeners();
    try {
      final res = await http.Client().send(http.Request('GET', Uri.parse(modelUrl)));
      if (res.statusCode != 200) throw HttpException('model ${res.statusCode}');
      final total = res.contentLength ?? 81800000;
      final tmp = File('${f.path}.part');
      await tmp.parent.create(recursive: true);
      final sink = tmp.openWrite();
      var got = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        downloadProgress = got / total;
        notifyListeners();
      }
      await sink.close();
      if (await tmp.length() < _minModelBytes) throw const HttpException('model incomplete');
      await tmp.rename(f.path);
      return f.path;
    } finally {
      downloadProgress = null;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------ session

  /// Starts counting [dhikr]; [onPasses] is called with each new count.
  Future<void> start(String dhikr, void Function(int passes) onPasses) async {
    if (active) return;
    error = null;
    heard = '';
    _counter = DhikrCounter(dhikr);
    _onPasses = onPasses;
    active = true;
    final gen = ++_gen;
    notifyListeners();
    try {
      // One microphone: the recitation follower lets go of it first.
      if (RecitationFollow.I.active) await RecitationFollow.I.stop();
      if (!await _recorder.hasPermission()) throw Exception('mic');
      final path = await _modelPath();
      if (!active || gen != _gen) return;
      _vad.reset();
      final stream = await _recorder.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
      _sub = stream.listen((chunk) {
        if (gen != _gen) return;
        final piece = _vad.feed(chunk);
        final l = _vad.level;
        if ((l - level).abs() > .04) {
          level = l;
          notifyListeners();
        }
        if (piece != null) {
          _queue.add(piece);
          _drain(path, gen);
        }
      });
      WakelockPlus.enable().catchError((_) {});
    } catch (e) {
      error = e.toString().contains('mic') ? 'mic' : 'model';
      await stop();
    }
  }

  /// The dhikr changed while listening: count the new one from here.
  void setDhikr(String dhikr) {
    _counter = DhikrCounter(dhikr);
    heard = '';
    notifyListeners();
  }

  Future<void> stop() async {
    if (!active) return;
    active = false;
    _gen++;
    level = 0;
    _queue.clear();
    notifyListeners();
    await _sub?.cancel();
    _sub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    WakelockPlus.disable().catchError((_) {});
  }

  /// Transcribes the waiting pieces one at a time.
  Future<void> _drain(String model, int gen) async {
    if (_busy) return;
    _busy = true;
    try {
      while (_queue.isNotEmpty && gen == _gen) {
        final pcm = _queue.removeAt(0);
        final text = await _transcribe(model, pcm);
        if (gen != _gen || text == null) continue;
        heard = text.trim();
        final n = _counter?.add(text) ?? 0;
        if (n > 0) _onPasses?.call(n);
        notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  Future<String?> _transcribe(String model, Int16List pcm) async {
    final dir = await getTemporaryDirectory();
    final wav = File('${dir.path}/dhikr_${DateTime.now().microsecondsSinceEpoch}.wav');
    try {
      await wav.writeAsBytes(wavBytes(pcm, 16000), flush: true);
      return await transcribePiece(model, wav.path);
    } catch (e) {
      debugPrint('dhikr transcribe: $e');
      return null;
    } finally {
      wav.delete().catchError((_) => wav);
    }
  }
}

/// Cuts 16 kHz mono PCM16 into stretches of speech at pauses: 20 ms frames
/// against a running noise floor (the quietest tenth of the last five seconds).
class PauseSplitter {
  static const _frame = 320; // 20 ms
  static const _minGap = 13; // 0.26 s of quiet ends a piece
  static const _minSpeech = 15; // 0.3 s of speech, or it was a click
  static const _maxFrames = 750; // 15 s: a piece with no pause is cut anyway
  static const _pad = 5; // 100 ms kept either side

  final List<double> _recent = [];
  final List<int> _carry = [];
  final List<Int16List> _pre = [];
  final List<Int16List> _cur = [];
  int _speech = 0, _quiet = 0;
  bool _on = false;
  double level = 0;

  void reset() {
    _recent.clear();
    _carry.clear();
    _pre.clear();
    _cur.clear();
    _speech = _quiet = 0;
    _on = false;
    level = 0;
  }

  /// Feeds raw little-endian PCM16 bytes; returns a finished piece, if one ended.
  Int16List? feed(Uint8List bytes) {
    _carry.addAll(bytes);
    Int16List? out;
    while (_carry.length >= _frame * 2) {
      final b = Uint8List.fromList(_carry.sublist(0, _frame * 2));
      _carry.removeRange(0, _frame * 2);
      final f = b.buffer.asInt16List();
      out = _frameIn(Int16List.fromList(f)) ?? out;
    }
    return out;
  }

  Int16List? _frameIn(Int16List f) {
    var e = 0.0;
    for (final s in f) {
      e += s * s;
    }
    e /= f.length;
    _recent.add(e);
    if (_recent.length > 250) _recent.removeAt(0);
    final sorted = [..._recent]..sort();
    final floor = sorted[sorted.length ~/ 10];
    final loud = e > (floor * 8 > 1.2e4 ? floor * 8 : 1.2e4);
    level = (e / 4e6).clamp(0.0, 1.0);

    if (!_on) {
      _pre.add(f);
      if (_pre.length > _pad) _pre.removeAt(0);
      if (loud) {
        _on = true;
        _cur
          ..clear()
          ..addAll(_pre);
        _pre.clear();
        _speech = 1;
        _quiet = 0;
      }
      return null;
    }
    _cur.add(f);
    if (loud) {
      _speech++;
      _quiet = 0;
    } else {
      _quiet++;
    }
    if (_quiet >= _minGap || _cur.length >= _maxFrames) {
      _on = false;
      final keep = _cur.length - (_quiet > _pad ? _quiet - _pad : 0);
      final piece = _speech >= _minSpeech ? _join(_cur.sublist(0, keep)) : null;
      _cur.clear();
      _speech = _quiet = 0;
      return piece;
    }
    return null;
  }

  static Int16List _join(List<Int16List> frames) {
    final out = Int16List(frames.fold(0, (n, f) => n + f.length));
    var o = 0;
    for (final f in frames) {
      out.setAll(o, f);
      o += f.length;
    }
    return out;
  }
}

/// A 16-bit mono WAV file of [pcm].
Uint8List wavBytes(Int16List pcm, int rate) {
  final data = pcm.lengthInBytes;
  final b = ByteData(44 + data);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + data, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, data, Endian.little);
  final out = b.buffer.asUint8List();
  out.setAll(44, pcm.buffer.asUint8List(pcm.offsetInBytes, pcm.lengthInBytes));
  return out;
}
