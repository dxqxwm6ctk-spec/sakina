import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/daily.dart';
import '../data/quran.dart';
import '../state/app_state.dart';
import 'prayer.dart';

/// Adhan alerts and the daily wird reminder, scheduled locally.
class Notify {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {}
    await _p.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );
    _ready = true;
  }

  static Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final ok = await android.requestNotificationsPermission() ?? false;
      await android.requestExactAlarmsPermission();
      return ok;
    }
    final ios = _p.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true, badge: false) ?? false;
  }

  static const _adhanDetails = NotificationDetails(
    android: AndroidNotificationDetails('adhan', 'تنبيه الأذان',
        channelDescription: 'تنبيه عند دخول وقت الصلاة', importance: Importance.high, priority: Priority.high),
    // Time Sensitive: the adhan alert still arrives during Focus / Do Not Disturb.
    iOS: DarwinNotificationDetails(presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
  );
  static const _remindDetails = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'التذكيرات', channelDescription: 'الكهف وآية اليوم والأذكار'),
    iOS: DarwinNotificationDetails(),
  );
  static const _wirdDetails = NotificationDetails(
    android: AndroidNotificationDetails('wird', 'تذكير الورد', channelDescription: 'تذكير يومي بورد القراءة'),
    iOS: DarwinNotificationDetails(),
  );

  /// Shows a notification right away (Firebase announcements received in the foreground).
  static Future<void> showNow(String title, String body) async {
    if (!supported) return;
    await init();
    await _p.show(id: 900, title: title, body: body, notificationDetails: _remindDetails);
  }

  /// Reschedules everything from the current settings (next 7 days of prayers).
  static Future<void> reschedule(AppState app, PrayerService prayer) async {
    if (!supported) return;
    await init();
    await _p.cancelAll();
    final now = DateTime.now();
    if (app.adhanAlerts) {
      var id = 100;
      for (var d = 0; d < 7; d++) {
        for (final s in prayer.slotsOn(now.add(Duration(days: d)), sunrise: false)) {
          if (s.time.isBefore(now)) continue;
          await _p.zonedSchedule(
            id: id++,
            title: 'حان وقت صلاة ${s.name}',
            body: prayer.cityLabel,
            scheduledDate: tz.TZDateTime.from(s.time, tz.local),
            notificationDetails: _adhanDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
    }
    if (app.wirdReminder) {
      var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, app.wirdTime.hour, app.wirdTime.minute);
      if (at.isBefore(now)) at = at.add(const Duration(days: 1));
      final left = (app.khatmaDaily - app.pagesToday).clamp(0, 999);
      await _p.zonedSchedule(
        id: 1,
        title: 'ورد اليوم',
        body: 'بقي $left صفحة من وردك. «أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ»',
        scheduledDate: at,
        notificationDetails: _wirdDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }

    Future<void> at(int id, DateTime when, String title, String body, {DateTimeComponents? repeat}) => _p.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(when, tz.local),
          notificationDetails: _remindDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: repeat,
        );
    if (app.kahfReminder) {
      var fri = DateTime(now.year, now.month, now.day, 9);
      while (fri.weekday != DateTime.friday || fri.isBefore(now)) {
        fri = fri.add(const Duration(days: 1));
      }
      await at(2, fri, 'يوم الجمعة', 'لا تنسَ قراءة سورة الكهف', repeat: DateTimeComponents.dayOfWeekAndTime);
    }
    for (var d = 0; d < 7; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      if (app.dailyAyahReminder) {
        final a = ayahOfDay(day);
        final when = day.add(const Duration(hours: 8));
        if (when.isAfter(now)) await at(200 + d, when, 'آية اليوم · ${Quran.I.surah(a.surah).name}', a.text);
      }
      if (app.adhkarReminder) {
        final slots = prayer.slotsOn(day, sunrise: false);
        final morning = slots.firstWhere((x) => x.key == 'fajr').time.add(const Duration(minutes: 30));
        final evening = slots.firstWhere((x) => x.key == 'asr').time.add(const Duration(minutes: 30));
        if (morning.isAfter(now)) await at(300 + d, morning, 'أذكار الصباح', 'حصّن يومك بأذكار الصباح');
        if (evening.isAfter(now)) await at(310 + d, evening, 'أذكار المساء', 'حان وقت أذكار المساء');
      }
    }
  }
}
