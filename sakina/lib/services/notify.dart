import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/adhan_voices.dart';
import '../data/azkar.dart';
import '../data/daily.dart';
import '../data/quran.dart';
import '../state/app_state.dart';
import '../util/arabic.dart';
import 'prayer.dart';
import '../l10n/tr.dart';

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

  /// The adhan alert in the chosen mode and voice. Android fixes a channel's sound when it
  /// is created, so each mode/voice has its own channel and the unused ones are removed.
  static Future<NotificationDetails> _adhanDetails(AppState app) async {
    final v = adhanVoiceOf(app.adhanVoice);
    final silent = app.adhanSound == 'silent' || v == null;
    final mode = app.adhanSound == 'takbir' ? 'takbir' : 'full';
    final sound = silent ? null : 'adhan_${v.id}_$mode';
    final channel = sound ?? 'adhan_silent';
    final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      for (final c in await android.getNotificationChannels() ?? const <AndroidNotificationChannel>[]) {
        if (c.id.startsWith('adhan') && c.id != channel) await android.deleteNotificationChannel(channelId: c.id);
      }
    }
    if (sound != null && defaultTargetPlatform == TargetPlatform.iOS) await _installIosSound(v!.id, mode, sound);
    final label = silent ? tr('بدون صوت') : '${mode == 'takbir' ? tr('تكبيرتان') : tr('الأذان كاملاً')} · ${tr(v.name)}';
    return NotificationDetails(
      android: AndroidNotificationDetails(channel, tr('تنبيه الأذان · {0}', [label]),
          channelDescription: tr('تنبيه عند دخول وقت الصلاة'),
          importance: Importance.high,
          priority: Priority.high,
          playSound: !silent,
          sound: sound == null ? null : RawResourceAndroidNotificationSound(sound)),
      // Time Sensitive: the adhan alert still arrives during Focus / Do Not Disturb.
      iOS: DarwinNotificationDetails(
          presentSound: !silent, sound: sound == null ? null : '$sound.caf', interruptionLevel: InterruptionLevel.timeSensitive),
    );
  }

  /// iOS plays alert sounds from the app's Library/Sounds folder.
  static Future<void> _installIosSound(String id, String mode, String name) async {
    try {
      final dir = Directory('${(await getLibraryDirectory()).path}/Sounds');
      final f = File('${dir.path}/$name.caf');
      if (await f.exists()) return;
      await dir.create(recursive: true);
      final data = await rootBundle.load('assets/adhan/${id}_$mode.caf');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
    } catch (e) {
      debugPrint('adhan sound install failed: $e');
    }
  }

  static NotificationDetails get _remindDetails => NotificationDetails(
    android: AndroidNotificationDetails('reminders', tr('التذكيرات'), channelDescription: tr('الكهف وآية اليوم والأذكار')),
    iOS: DarwinNotificationDetails(),
  );
  static NotificationDetails get _wirdDetails => NotificationDetails(
    android: AndroidNotificationDetails('wird', tr('تذكير الورد'), channelDescription: tr('تذكير يومي بورد القراءة')),
    iOS: DarwinNotificationDetails(),
  );

  /// Every notification is titled with the app name; the body says what is due.
  static final _app = tr('سَكِينة');

  /// Reschedules everything from the current settings (next 7 days of prayers).
  static Future<void> reschedule(AppState app, PrayerService prayer) async {
    if (!supported) return;
    await init();
    await _p.cancelAll();
    final now = DateTime.now();
    if (app.adhanAlerts) {
      final details = await _adhanDetails(app);
      var id = 100;
      for (var d = 0; d < 7; d++) {
        for (final s in prayer.slotsOn(now.add(Duration(days: d)), sunrise: false)) {
          if (s.time.isBefore(now)) continue;
          await _p.zonedSchedule(
            id: id++,
            title: _app,
            body: tr('حان الآن موعد صلاة {0}', [s.name]),
            scheduledDate: tz.TZDateTime.from(s.time, tz.local),
            notificationDetails: details,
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
        title: _app,
        body: tr('حان موعد وردك اليومي، بقي {0} صفحة', [left]),
        scheduledDate: at,
        notificationDetails: _wirdDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }

    Future<void> at(int id, DateTime when, String body, {DateTimeComponents? repeat}) => _p.zonedSchedule(
          id: id,
          title: _app,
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
      await at(2, fri, tr('جمعة مباركة، لا تنسَ قراءة سورة الكهف'), repeat: DateTimeComponents.dayOfWeekAndTime);
    }
    for (var d = 0; d < 7; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      if (app.dailyAyahReminder) {
        final a = ayahOfDay(day);
        final when = day.add(const Duration(hours: 8));
        if (when.isAfter(now)) await at(200 + d, when, tr('آية اليوم من سورة {0}: {1}', [Quran.I.surah(a.surah).name, a.text]));
      }
      if (app.adhkarReminder) {
        final slots = prayer.slotsOn(day, sunrise: false);
        final morning = slots.firstWhere((x) => x.key == 'fajr').time.add(const Duration(minutes: 30));
        final evening = slots.firstWhere((x) => x.key == 'asr').time.add(const Duration(minutes: 30));
        final mLeft = d == 0 ? _adhkarLeft('morning') : null;
        final eLeft = d == 0 ? _adhkarLeft('evening') : null;
        if (morning.isAfter(now) && mLeft != 0) await at(300 + d, morning, _adhkarText(tr('الصباح'), mLeft));
        if (evening.isAfter(now) && eLeft != 0) await at(310 + d, evening, _adhkarText(tr('المساء'), eLeft));
      }
    }
    if (app.quranDaily) {
      for (var d = 0; d < 7; d++) {
        final when = DateTime(now.year, now.month, now.day + d, 9);
        if (!when.isAfter(now)) continue;
        final i = when.difference(DateTime(when.year)).inDays % quranVirtues.length;
        await at(500 + d, when, quranVirtues[i]);
      }
    }
    if (app.smartReminders) await _smart(app, prayer, at);
  }

  // ------------------------------------------------------------ smart reminders

  /// How many adhkar of today's [cat] are left: null if not started, 0 if done.
  static int? _adhkarLeft(String cat) {
    try {
      final all = jsonDecode(prefs.getString('azkarProgress') ?? '{}') as Map<String, dynamic>;
      final s = (all[dayKey(DateTime.now())] as Map?)?[cat] as Map?;
      if (s == null) return null;
      if (s['done'] != null) return 0;
      final i = s['i'] as int? ?? 0;
      if (i == 0 && (s['c'] as int? ?? 0) == 0) return null;
      return Azkar.byId(cat).items.length - i;
    } catch (_) {
      return null;
    }
  }

  static String _adhkarText(String when, int? left) {
    if (left == null) return tr('حان الآن موعد أذكار {0}', [when]);
    if (left == 1) return tr('بقي ذكر واحد من أذكار {0}، أكملها', [when]);
    if (left == 2) return tr('بقي ذكران من أذكار {0}، أكملها', [when]);
    return tr('بقي {0} أذكار من أذكار {1}، أكملها', [ar(left), when]);
  }

  /// Reminders worked out from what the reader is doing; rescheduled each time the
  /// app opens or goes to the background, so they only fire if nothing changed.
  static Future<void> _smart(AppState app, PrayerService prayer, Future<void> Function(int, DateTime, String, {DateTimeComponents? repeat}) at) async {
    final now = DateTime.now();
    DateTime evening(int days) => DateTime(now.year, now.month, now.day + days, 21);

    // 1) Close to the end of the juz.
    final p = app.page;
    final j = Quran.I.juzOfPage(p);
    final end = j < 30 ? Quran.I.juzStartPage(j + 1) - 1 : 604;
    final left = end - p + 1;
    if (left >= 1 && left <= 5 && app.pagesToday > 0) {
      final when = evening(0).isAfter(now.add(const Duration(minutes: 30))) ? evening(0) : evening(1);
      final pages = left == 1 ? tr('صفحة واحدة') : (left == 2 ? tr('صفحتان') : tr('{0} صفحات', [ar(left)]));
      await at(400, when, tr('بقي لك {0} وتختم الجزء {1}، أكمله الآن', [pages, ar(j)]));
    }

    // 2) Two days without opening the Mushaf (pushed forward every time the app opens).
    final back = DateTime(now.year, now.month, now.day + 2, now.hour < 20 ? now.hour : 19, now.minute);
    final s = Quran.I.headerSurahOfPage(p).name;
    await at(401, back, tr('صار لك يومان لم تفتح المصحف، سورة {0} بانتظارك في الصفحة {1}', [s, ar(p)]));
    await at(402, back.add(const Duration(days: 5)), tr('اشتقنا لتلاوتك، ورد قليل كل يوم خير من كثير منقطع'));

    // 3) Adhkar started but not finished: a nudge an hour after leaving them.
    final slots = prayer.slotsOn(now, sunrise: false);
    final t = {for (final x in slots) x.key: x.time};
    for (final (cat, label, from, to, id) in [('morning', tr('الصباح'), t['fajr']!, t['dhuhr']!, 403), ('evening', tr('المساء'), t['asr']!, t['isha']!, 404)]) {
      final l = _adhkarLeft(cat);
      final nudge = now.add(const Duration(hours: 1));
      if (l != null && l > 0 && now.isAfter(from) && nudge.isBefore(to)) await at(id, nudge, _adhkarText(label, l));
    }
  }
}

/// One a day, at 9 am: a verse or an authentic hadith on reading the Quran.
final quranVirtues = [
  tr('«اقرؤوا القرآن، فإنه يأتي يوم القيامة شفيعاً لأصحابه» رواه مسلم'),
  tr('«خيركم من تعلّم القرآن وعلّمه» رواه البخاري'),
  tr('«من قرأ حرفاً من كتاب الله فله به حسنة، والحسنة بعشر أمثالها» رواه الترمذي'),
  '﴿أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ﴾ الرعد ٢٨',
  tr('«الماهر بالقرآن مع السفرة الكرام البررة، والذي يقرؤه ويتتعتع فيه وهو عليه شاق له أجران» متفق عليه'),
  tr('«يُقال لصاحب القرآن: اقرأ وارتقِ ورتّل كما كنت ترتّل في الدنيا، فإن منزلتك عند آخر آية تقرؤها» رواه أبو داود والترمذي'),
  '﴿إِنَّ هَٰذَا ٱلْقُرْءَانَ يَهْدِى لِلَّتِى هِىَ أَقْوَمُ﴾ الإسراء ٩',
  tr('«إن الله يرفع بهذا الكتاب أقواماً ويضع به آخرين» رواه مسلم'),
  tr('«مثل المؤمن الذي يقرأ القرآن كمثل الأترجّة، ريحها طيب وطعمها طيب» متفق عليه'),
  '﴿وَرَتِّلِ ٱلْقُرْءَانَ تَرْتِيلًا﴾ المزمل ٤',
  tr('«ما اجتمع قوم في بيت من بيوت الله يتلون كتاب الله ويتدارسونه بينهم إلا نزلت عليهم السكينة» رواه مسلم'),
  '﴿كِتَٰبٌ أَنزَلْنَٰهُ إِلَيْكَ مُبَٰرَكٌ لِّيَدَّبَّرُوٓا۟ ءَايَٰتِهِۦ﴾ ص ٢٩',
];
