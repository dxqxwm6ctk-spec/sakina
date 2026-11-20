import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/services/audio.dart';
import 'package:sakina/services/reciter_photos.dart';

void main() {
  test('every built-in reciter has a portrait', () {
    for (final r in defaultReciters) {
      expect(ReciterPhotos.urlFor(r), isNotNull, reason: r.name);
    }
  });

  test('names match across spelling variants (mp3quran)', () {
    String? url(String name) => ReciterPhotos.urlFor(Reciter(999, name, 'مرتّل'));
    expect(url('عبدالرحمن السديس'), contains('abdul-rahman-al-sudais'));
    expect(url('أبو بكر الشاطرى'), contains('abu-bakr-al-shatri'));
    // mp3quran.net spellings of the same sheikhs.
    expect(url('مشاري العفاسي'), contains('alafasy'));
    expect(url('شيخ أبو بكر الشاطري'), contains('abu-bakr-al-shatri'));
    expect(url('عبدالباسط عبدالصمد'), contains('abdelbasset'));
    // Different sheikhs with similar names keep the placeholder.
    expect(url('محمود الرفاعي'), isNull);
    expect(url('نبيل الرفاعي'), isNull);
    expect(url('خالد الشريمي'), isNull);
    expect(url('ياسر الدوسري'), isNull);
  });
}
