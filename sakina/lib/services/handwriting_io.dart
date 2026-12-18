import 'dart:io' show Platform;

import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart' as mlkit;

/// Arabic handwriting recognition on the device (Google ML Kit Digital Ink), for
/// «التسميع بالكتابة». The Arabic model (about 20 MB) is downloaded once, then
/// everything runs offline. iOS and Android only.
class HandwritingEngine {
  static const _lang = 'ar';
  mlkit.DigitalInkRecognizer? _rec;
  bool _ready = false;

  bool get supported => Platform.isIOS || Platform.isAndroid;

  /// Downloads the Arabic model if it is not on the device yet. False when it
  /// cannot be had (no network on first use, or an unsupported platform).
  Future<bool> ensureModel() async {
    if (_ready) return true;
    if (!supported) return false;
    try {
      final m = mlkit.DigitalInkRecognizerModelManager();
      if (!await m.isModelDownloaded(_lang)) {
        if (!await m.downloadModel(_lang, isWifiRequired: false)) return false;
      }
      _rec ??= mlkit.DigitalInkRecognizer(languageCode: _lang);
      return _ready = true;
    } catch (_) {
      return false;
    }
  }

  /// The recogniser's readings of [strokes] (x, y, time in ms per point), best first.
  Future<List<String>> recognize(List<List<(double, double, int)>> strokes, {String? preContext, double? width, double? height}) async {
    if (!await ensureModel()) return const [];
    final ink = mlkit.Ink()
      ..strokes = [
        for (final s in strokes)
          if (s.isNotEmpty) mlkit.Stroke()..points = [for (final (x, y, t) in s) mlkit.StrokePoint(x: x, y: y, t: t)],
      ];
    if (ink.strokes.isEmpty) return const [];
    try {
      final c = await _rec!.recognize(
        ink,
        context: mlkit.DigitalInkRecognitionContext(
          preContext: preContext,
          writingArea: width != null && height != null ? mlkit.WritingArea(width: width, height: height) : null,
        ),
      );
      return [for (final x in c) x.text];
    } catch (_) {
      return const [];
    }
  }
}
