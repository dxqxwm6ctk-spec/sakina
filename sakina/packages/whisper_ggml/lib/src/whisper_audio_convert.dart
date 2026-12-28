import 'package:universal_io/io.dart';

/// Converted other audio formats to a 16 kHz mono WAV with FFmpeg.
///
/// sakina: FFmpeg is not bundled (it was ~7 MB of the app download, and the app
/// only ever passes 16 kHz PCM16 WAV or a PCM stream), so nothing is converted:
/// [convert] returns null and [Whisper.transcribe] refuses other files.
class WhisperAudioConvert {
  const WhisperAudioConvert({required this.audioInput, required this.audioOutput});

  final File audioInput;
  final File audioOutput;

  Future<File?> convert() async => null;
}
