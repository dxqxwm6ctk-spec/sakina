import 'package:whisper_ggml/whisper_ggml.dart';

/// One piece of speech → text, with the model kept loaded between pieces.
Future<String> transcribePiece(String modelPath, String wavPath) async {
  final res = await const Whisper(model: WhisperModel.base).transcribe(
    transcribeRequest: TranscribeRequest(
      audio: wavPath,
      language: 'ar',
      isNoTimestamps: true,
      noContext: true,
      suppressNonSpeechTokens: true,
      keepModelLoaded: true,
      threads: 4,
    ),
    modelPath: modelPath,
  );
  return res.text;
}
