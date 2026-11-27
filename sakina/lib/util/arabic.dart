const _digits = '٠١٢٣٤٥٦٧٨٩';

/// Western → Arabic-Indic digits, also converting '.' to the Arabic decimal separator.
String ar(Object n) => n.toString().replaceAllMapped(RegExp(r'[0-9.]'), (m) {
      final c = m[0]!;
      return c == '.' ? '٫' : _digits[int.parse(c)];
    });

final _tashkeel = RegExp('[ؐ-ًؚ-ٰٟۖ-ۭـ]');

/// Normalises Arabic text for search: strips diacritics and Quranic marks,
/// unifies alef/ya/ta-marbuta/hamza variants.
String normalizeArabic(String s) {
  var t = s.replaceAll(_tashkeel, '');
  t = t
      .replaceAll(RegExp('[ٱأإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp('[ؤ]'), 'و')
      .replaceAll(RegExp('[ئ]'), 'ي')
      .replaceAll('ء', '')
      .replaceAll(RegExp('[^ء-ي\\s]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  return t.trim();
}

/// Pattern that matches words built from [root] letters in order, allowing weak
/// letters, alef, ta and hamza carriers between them (an approximation of root search).
RegExp rootPattern(String root) {
  final letters = normalizeArabic(root).replaceAll(' ', '').split('');
  const gap = '[اويتنهم]{0,2}';
  return RegExp(letters.map(RegExp.escape).join(gap));
}

/// Hijri month names as printed in Arabic calendars (جمادى الآخرة, not «الثاني»).
const hijriMonths = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'];

const arMonths = ['كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'];
const arWeekdays = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const arWeekdaysShort = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];

/// 18:05 → «٦:٠٥ م»
String arTime(DateTime t, {bool suffix = true}) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return ar('$h:$m') + (suffix ? (t.hour < 12 ? ' ص' : ' م') : '');
}

/// Duration → «١:٢٤» (h:mm) or «٢٤ د».
String arCountdown(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  return h > 0 ? ar('$h:${m.toString().padLeft(2, '0')}') : '${ar(m)} د';
}

String arClock(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return ar('$m:${s.toString().padLeft(2, '0')}');
}

String arCount(int n, String one, String two, String few, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n >= 3 && n <= 10) return '${ar(n)} $few';
  return '${ar(n)} $many';
}
