/// Adhan voices bundled for the prayer alert, all freely licensed (Wikimedia Commons).
///
/// Each voice ships as:
/// - assets/adhan/{id}.mp3: the whole adhan (previews in the app);
/// - assets/adhan/{id}_full.caf and {id}_takbir.caf: iOS alert sounds (≤30 s, Apple's limit),
///   copied to Library/Sounds when chosen;
/// - android/app/src/main/res/raw/adhan_{id}_full.mp3 and adhan_{id}_takbir.mp3.
class AdhanVoice {
  const AdhanVoice(this.id, this.name, this.credit, this.takbirEnd);
  final String id, name, credit;

  /// Seconds into the recording where the opening two takbirs end.
  final double takbirEnd;
}

const adhanVoices = <AdhanVoice>[
  AdhanVoice('makkah', 'المسجد الحرام', 'أذان المغرب ٢٠١٢ · 3omar Faruq · CC BY 3.0', 14.6),
  AdhanVoice('fakhry', 'صباح فخري', 'Sabah Fakhri · ملكية عامة', 11.0),
  AdhanVoice('azeez', 'عاقب عزيز', 'Atcovi · CC BY-SA 4.0', 5.0),
];

AdhanVoice? adhanVoiceOf(String id) {
  if (adhanVoices.isEmpty) return null;
  return adhanVoices.firstWhere((v) => v.id == id, orElse: () => adhanVoices.first);
}
