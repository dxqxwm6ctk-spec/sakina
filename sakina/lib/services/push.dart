import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'notify.dart';

/// Firebase Cloud Messaging: announcements sent from the Firebase console
/// (Messaging → New campaign → topic «all»). Prayer, wird and adhkar alerts stay local.
class Push {
  static const topic = 'all';
  static bool _ready = false;

  static bool get supported => Notify.supported;

  /// Background messages with a notification payload are shown by the system;
  /// nothing else to do here, but the handler must exist and be top-level.
  @pragma('vm:entry-point')
  static Future<void> _background(RemoteMessage m) async {}

  static Future<void> init({required bool announcements}) async {
    if (!supported || _ready) return;
    try {
      await Firebase.initializeApp(); // reads google-services.json / GoogleService-Info.plist
      _ready = true;
      FirebaseMessaging.onBackgroundMessage(_background);
      final fm = FirebaseMessaging.instance;
      // iOS: show announcements while the app is open too.
      await fm.setForegroundNotificationPresentationOptions(alert: true, sound: true, badge: false);
      // Android: foreground messages are not displayed by the system, so show them locally.
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n != null && defaultTargetPlatform == TargetPlatform.android) {
          Notify.showNow(n.title ?? 'سَكِينة', n.body ?? '');
        }
      });
      await setAnnouncements(announcements);
    } catch (e) {
      debugPrint('push unavailable: $e');
    }
  }

  /// Subscribes to / leaves the «all» topic (Settings → الإشعارات → إشعارات من سَكِينة).
  static Future<void> setAnnouncements(bool on) async {
    if (!_ready) return;
    final fm = FirebaseMessaging.instance;
    try {
      if (on) {
        final s = await fm.requestPermission(alert: true, sound: true, badge: false);
        if (s.authorizationStatus == AuthorizationStatus.denied) return;
        // iOS needs the APNs token before topic calls; it can take a moment after launch.
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          for (var i = 0; i < 10 && await fm.getAPNSToken() == null; i++) {
            await Future.delayed(const Duration(seconds: 1));
          }
        }
        await fm.subscribeToTopic(topic);
      } else {
        await fm.unsubscribeFromTopic(topic);
      }
    } catch (e) {
      debugPrint('push topic: $e');
    }
  }
}
