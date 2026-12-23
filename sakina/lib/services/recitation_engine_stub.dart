/// No on-device recognition on this platform (web preview).
class RecitationEngine {
  int get hardCuts => 0;
  Future<bool> hasPermission() async => false;
  Future<void> open(String modelPath, String prompt, void Function(String) onText) async => throw UnsupportedError('recitation');
  Future<void> close() async {}
  Future<void> release() async {}
}
