import 'quran.dart';

/// Short ayat for «آية اليوم», rotated by day of year.
const _daily = [
  (13, 28), (2, 152), (94, 6), (3, 139), (20, 114), (93, 5), (94, 5), (2, 153), (15, 99), (16, 128),
  (33, 41), (55, 13), (73, 8), (87, 1), (94, 8), (39, 10), (29, 69), (11, 88), (12, 87), (65, 3),
  (2, 186), (40, 60), (3, 173), (9, 51), (18, 46), (25, 63), (28, 24), (31, 17), (49, 10), (57, 20),
];

Ayah ayahOfDay([DateTime? d]) {
  final now = d ?? DateTime.now();
  final doy = now.difference(DateTime(now.year)).inDays;
  final (s, a) = _daily[doy % _daily.length];
  return Quran.I.at(s, a);
}
