/// No handwriting recognition on this platform (web preview).
class HandwritingEngine {
  bool get supported => false;
  Future<bool> ensureModel() async => false;
  Future<List<String>> recognize(List<List<(double, double, int)>> strokes, {String? preContext, double? width, double? height}) async =>
      const [];
}
