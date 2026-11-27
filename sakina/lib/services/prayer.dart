import 'dart:async';

import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../state/app_state.dart';
import '../l10n/tr.dart';

class PrayerSlot {
  const PrayerSlot(this.key, this.name, this.time);
  final String key, name;
  final DateTime time;
}

Map<String, String> get calcMethods => {
  'muslim_world_league': tr('رابطة العالم الإسلامي'),
  'umm_al_qura': tr('أم القرى'),
  'egyptian': tr('الهيئة المصرية العامة للمساحة'),
  'karachi': tr('جامعة العلوم الإسلامية بكراتشي'),
  'dubai': tr('دبي'),
  'kuwait': tr('الكويت'),
  'qatar': tr('قطر'),
  'turkey': tr('رئاسة الشؤون الدينية التركية'),
  'north_america': tr('أمريكا الشمالية (ISNA)'),
  'singapore': tr('سنغافورة'),
};

/// Prayer times (offline, via the adhan algorithm), location and Qibla.
class PrayerService extends ChangeNotifier {
  PrayerService(this.app) {
    lat = prefs.getDouble('lat');
    lng = prefs.getDouble('lng');
    city = prefs.getString('city');
    app.addListener(_recalc);
    _recalc();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners());
  }

  final AppState app;
  Timer? _timer;
  double? lat, lng;
  String? city;
  bool locating = false;
  String? error;
  String _methodKey = '';

  bool get hasLocation => lat != null;

  /// Makkah is used until the user shares a location.
  Coordinates get coords => Coordinates(lat ?? 21.4225, lng ?? 39.8262);
  String get cityLabel => city ?? (hasLocation ? tr('موقعك') : tr('مكة المكرمة'));

  double get qibla => Qibla(coords).direction;

  CalculationParameters get params {
    final m = CalculationMethod.values.firstWhere((e) => e.name == app.calcMethod, orElse: () => CalculationMethod.muslim_world_league);
    final p = m.getParameters();
    p.madhab = app.hanafiAsr ? Madhab.hanafi : Madhab.shafi;
    return p;
  }

  PrayerTimes timesOn(DateTime d) => PrayerTimes(coords, DateComponents.from(d), params);

  List<PrayerSlot> slotsOn(DateTime d, {bool sunrise = true}) {
    final t = timesOn(d);
    return [
      PrayerSlot('fajr', tr('الفجر'), t.fajr.toLocal()),
      if (sunrise) PrayerSlot('sunrise', tr('الشروق'), t.sunrise.toLocal()),
      PrayerSlot('dhuhr', d.weekday == DateTime.friday ? tr('الجمعة') : tr('الظهر'), t.dhuhr.toLocal()),
      PrayerSlot('asr', tr('العصر'), t.asr.toLocal()),
      PrayerSlot('maghrib', tr('المغرب'), t.maghrib.toLocal()),
      PrayerSlot('isha', tr('العشاء'), t.isha.toLocal()),
    ];
  }

  List<PrayerSlot> get today => slotsOn(DateTime.now());

  /// Next prayer (sunrise excluded), rolling over to tomorrow's Fajr.
  PrayerSlot get next {
    final now = DateTime.now();
    for (final s in slotsOn(now, sunrise: false)) {
      if (s.time.isAfter(now)) return s;
    }
    return slotsOn(now.add(const Duration(days: 1)), sunrise: false).first;
  }

  void _recalc() {
    final k = '${app.calcMethod}|${app.hanafiAsr}';
    if (k != _methodKey) {
      _methodKey = k;
      notifyListeners();
    }
  }

  Future<bool> locate() async {
    locating = true;
    error = null;
    notifyListeners();
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw tr('خدمة الموقع متوقفة');
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw tr('لم يُسمح بالوصول إلى الموقع');
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.low));
      lat = pos.latitude;
      lng = pos.longitude;
      prefs.setDouble('lat', lat!);
      prefs.setDouble('lng', lng!);
      try {
        final pm = await Geocoding(locale: const Locale('ar')).placemarkFromCoordinates(lat!, lng!);
        if (pm.isNotEmpty) {
          final p = pm.first;
          city = [p.locality, p.subAdministrativeArea, p.administrativeArea].firstWhere((e) => e != null && e.isNotEmpty, orElse: () => null);
          if (city != null) prefs.setString('city', city!);
        }
      } catch (_) {}
      locating = false;
      notifyListeners();
      return true;
    } catch (e) {
      error = e is String ? e : tr('تعذّر تحديد الموقع');
      locating = false;
      notifyListeners();
      return false;
    }
  }

  void setManual(double la, double lo, String name) {
    lat = la;
    lng = lo;
    city = name;
    prefs.setDouble('lat', la);
    prefs.setDouble('lng', lo);
    prefs.setString('city', name);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    app.removeListener(_recalc);
    super.dispose();
  }
}

/// Major cities for manual selection when location permission is not given.
List<(String, double, double)> get presetCities => [
  (tr('مكة المكرمة'), 21.4225, 39.8262),
  (tr('المدينة المنورة'), 24.4672, 39.6111),
  (tr('القدس'), 31.7683, 35.2137),
  (tr('عمّان'), 31.9539, 35.9106),
  (tr('الرياض'), 24.7136, 46.6753),
  (tr('القاهرة'), 30.0444, 31.2357),
  (tr('دمشق'), 33.5138, 36.2765),
  (tr('بغداد'), 33.3152, 44.3661),
  (tr('بيروت'), 33.8938, 35.5018),
  (tr('الكويت'), 29.3759, 47.9774),
  (tr('الدوحة'), 25.2854, 51.5310),
  (tr('دبي'), 25.2048, 55.2708),
  (tr('الدار البيضاء'), 33.5731, -7.5898),
  (tr('الجزائر'), 36.7538, 3.0588),
  (tr('تونس'), 36.8065, 10.1815),
  (tr('إسطنبول'), 41.0082, 28.9784),
  (tr('كوالالمبور'), 3.1390, 101.6869),
  (tr('لندن'), 51.5074, -0.1278),
];
