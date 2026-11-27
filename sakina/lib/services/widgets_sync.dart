import 'package:flutter/foundation.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:home_widget/home_widget.dart';

import '../data/daily.dart';
import '../data/quran.dart';
import '../state/app_state.dart';
import '../util/arabic.dart';
import 'prayer.dart';
import '../l10n/tr.dart';

/// Pushes the data shown by the home-screen / lock-screen widgets (design «الودجت»).
class WidgetsSync {
  static const appGroup = 'group.app.alhasan.sakina';
  static const iosKind = 'SakinaWidgets';
  static const androidProviders = ['NextPrayerWidget', 'WirdWidget', 'AyahWidget', 'PrayerDayWidget', 'PrayerTimelineWidget', 'ContinueWidget'];
  static const iosKinds = ['SakinaWidgets', 'SakinaWird', 'SakinaAyah', 'SakinaPrayerDay', 'SakinaTimeline', 'SakinaContinue', 'SakinaLock'];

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
        'wird_label': tr('ورد اليوم · بقي {0} ص', [ar(left)]),
        'ayah_text': a.text,
        'ayah_ref': '${Quran.I.surah(a.surah).name} · ${ar(a.number)}',
        'continue_label': tr('{0} · ص {1}', [s.name, ar(app.page)]),
        'continue_surah': tr('سورة {0}', [s.name]),
        'continue_sub': tr('الصفحة {0} · الجزء {1}', [ar(app.page), ar(Quran.I.juzOfPage(app.page))]),
        // Three days of prayer slots, so widgets move to the next prayer on their own.
        for (var d = 0; d < 3; d++) 'tl_$d': timelineDay(prayer, DateTime.now().add(Duration(days: d)), app.hijriOffset),
        'prayers': prayer.today
            .where((p) => p.key != 'sunrise')
            .map((p) => '${p.name}|${arTime(p.time, suffix: false)}|${p.key == next.key ? 1 : 0}')
            .join(';'),
      };
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData(e.key, e.value);
      }
      // Each platform rejects a call without its own widget name, so only refresh the current one's.
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (final k in iosKinds) {
          await HomeWidget.updateWidget(iOSName: k);
        }
      } else {
        for (final p in androidProviders) {
          await HomeWidget.updateWidget(qualifiedAndroidName: 'app.sakina.sakina.$p');
        }
      }
    } catch (e) {
      debugPrint('widget sync skipped: $e');
    }
  }
}

/// One day for the timeline widgets:
/// `yyyy-MM-dd|hijri day|hijri month|date label` then one `key|name|time|epoch` line per slot.
String timelineDay(PrayerService prayer, DateTime day, int hijriOffset) {
  HijriCalendar.setLocal('ar');
  final h = HijriCalendar.fromDate(day.add(Duration(days: hijriOffset)));
  String two(int n) => n.toString().padLeft(2, '0');
  final head = tr('{0}-{1}-{2}|{3}|{4}|{5}، {6} {7}', [day.year, two(day.month), two(day.day), ar(h.hDay), hijriMonths[h.hMonth - 1], arWeekdays[day.weekday - 1], ar(day.day), arMonths[day.month - 1]]);
  return [
    head,
    for (final p in prayer.slotsOn(day)) '${p.key}|${p.name}|${arTime(p.time, suffix: false)}|${p.time.millisecondsSinceEpoch}',
  ].join('\n');
}
