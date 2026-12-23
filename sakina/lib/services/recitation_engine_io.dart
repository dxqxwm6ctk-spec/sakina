import 'dart:async';

import 'package:record/record.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

/// Microphone → on-device Whisper (mobile).
class RecitationEngine {
  final _recorder = AudioRecorder();
  final _whisper = WhisperController();
  WhisperLiveSession? _session;
  StreamSubscription<String>? _sub;

  /// Times the model cut its audio window mid-speech, where it may lose a word.
  int get hardCuts => _session?.hardCuts ?? 0;

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<void> open(String modelPath, String prompt, void Function(String) onText) async {
    final stream = await _recorder.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
    _session = await _whisper.transcribeLive(
      modelPath: modelPath,
      pcm16Stream: stream,
      lang: 'ar',
      keepModelLoaded: true,
      suppressNonSpeechTokens: true,
      initialPrompt: prompt,
    );
    _sub = _session!.partials.listen(onText);
  }

  Future<void> close() async {
    await _sub?.cancel();
    _sub = null;
    // Microphone first, so recording ends immediately even if the model is mid-pass.
    try {
      await _recorder.stop();
    } catch (_) {}
    final s = _session;
    _session = null;
    try {
      await s?.stop().timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<void> release() => _whisper.releaseModel();
}
