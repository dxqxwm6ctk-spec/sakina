import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/daily.dart';
import '../data/quran.dart';
import '../state/app_state.dart';
import '../util/arabic.dart';
import 'prayer.dart';

/// Pushes the data shown by the home-screen / lock-screen widgets (design «الودجت»).
class WidgetsSync {
  static const appGroup = 'group.app.sakina';
  static const iosKind = 'SakinaWidgets';
  static const androidProviders = ['NextPrayerWidget', 'WirdWidget', 'AyahWidget', 'PrayerDayWidget'];

  static DateTime _last = DateTime(2000);

  static Future<void> update(AppState app, PrayerService prayer, {bool force = false}) async {
    if (kIsWeb || !(defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) return;
    if (!force && DateTime.now().difference(_last).inSeconds < 20) return;
    _last = DateTime.now();
    try {
      await HomeWidget.setAppGroupId(appGroup);
      final next = prayer.next;
      final a = ayahOfDay();
      final s = Quran.I.surahOfPage(app.page);
      final left = (app.khatmaDaily - app.pagesToday).clamp(0, 999);
      final data = <String, Object>{
        'next_name': next.name,
        'next_time': arTime(next.time),
        'next_epoch': next.time.millisecondsSinceEpoch,
        'city': prayer.cityLabel,
        'wird_pct': (app.wirdProgress * 100).round(),
        'wird_label': 'ورد اليوم · بقي ${ar(left)} ص',
        'ayah_text': a.text,
        'ayah_ref': '${Quran.I.surah(a.surah).name} · ${ar(a.number)}',
        'continue_label': '${s.name} · ص ${ar(app.page)}',
        'prayers': prayer.today
            .where((p) => p.key != 'sunrise')
            .map((p) => '${p.name}|${arTime(p.time, suffix: false)}|${p.key == next.key ? 1 : 0}')
            .join(';'),
      };
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData(e.key, e.value);
      }
      await HomeWidget.updateWidget(iOSName: iosKind);
      for (final p in androidProviders) {
        await HomeWidget.updateWidget(qualifiedAndroidName: 'app.sakina.sakina.$p');
      }
    } catch (e) {
      debugPrint('widget sync skipped: $e');
    }
  }
}
