import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../features/dhikr_bank/state/dhikr_bank_state.dart';
import '../l10n/tr.dart';
import '../state/app_state.dart';
import '../state/worship_state.dart';
import 'widgets_sync.dart';

/// Tasbeeh counted while the app is closed or the phone locked:
/// * Android: the volume-up key, in a session started here (TasbeehService.kt);
/// * iPhone: «تسبيحة», a shortcut for Back Tap or the Action button
///   (TasbeehIntent.swift). iOS gives no app the volume keys.
///
/// Either side only ever adds to a total of its own. The app remembers how much
/// of it it has counted and adds the rest, so no press is lost or counted twice.
class TasbeehRemote extends ChangeNotifier {
  TasbeehRemote._();
  static final I = TasbeehRemote._();

  static const _ch = MethodChannel('sakina/tasbeeh');
  static const _seen = 'tasbeehSeen';

  static bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get supported => android || ios;

  WorshipState? _worship;
  DhikrBankState? _bank;

  /// The volume-key session is on (Android).
  bool running = false;
  bool _busy = false;

  void init(WorshipState worship, DhikrBankState bank) {
    _worship = worship;
    _bank = bank;
    sync().ignore();
  }

  Future<int> _total() async {
    if (android) {
      final s = await _ch.invokeMapMethod<String, dynamic>('state') ?? const {};
      final on = s['running'] == true;
      if (on != running) {
        running = on;
        notifyListeners();
      }
      return (s['total'] as int?) ?? 0;
    }
    await HomeWidget.setAppGroupId(WidgetsSync.appGroup);
    return await HomeWidget.getWidgetData<int>('tasbeeh_tap_total', defaultValue: 0) ?? 0;
  }

  /// Adds what was counted outside the app to the chosen dhikr.
  Future<void> sync() async {
    final w = _worship, b = _bank;
    if (!supported || _busy || w == null || b == null) return;
    _busy = true;
    try {
      await apply(await _total(), w, b);
    } catch (e) {
      debugPrint('tasbeeh remote: $e');
    } finally {
      _busy = false;
    }
  }

  @visibleForTesting
  static Future<void> apply(int total, WorshipState w, DhikrBankState b) async {
    final n = total - (prefs.getInt(_seen) ?? 0);
    if (n == 0) return;
    prefs.setInt(_seen, total);
    // A smaller total is a fresh install or another phone's backup: start from it.
    for (var i = 0; i < n; i++) {
      w.tap();
      await b.recordTasbeehTap(b.selectedDhikr.id); // one at a time: they join one entry
    }
  }

  Future<bool> start() async {
    try {
      await sync();
      await _ch.invokeMethod('start', {
        'name': _bank!.selectedDhikr.name,
        'target': _worship!.target,
        'stop': tr('إيقاف'),
        'channel': tr('التسبيح بزر الصوت'),
      });
      running = true;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('tasbeeh start: $e');
      return false;
    }
  }

  Future<void> stop() async {
    await sync();
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
    running = false;
    notifyListeners();
  }
}
