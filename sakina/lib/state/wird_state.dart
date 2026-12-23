import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/quran.dart';
import '../l10n/tr.dart';
import '../util/arabic.dart';
import '../widgets/common.dart' show pagesLabel;
import 'app_state.dart';
import 'hifz_state.dart' show Estimate;

class WirdPreset {
  const WirdPreset(this.id, this.name, this.badge, this.sub, this.per, {this.custom = false});
  final String id, name, badge, sub;
  final int per; // pages a day
  final bool custom;
}

/// Read in the language in use, so a getter rather than a constant.
List<WirdPreset> get wirdPresets => [
      WirdPreset('juz', tr('جزء كل يوم'), ar(20), tr('٢٠ صفحة · ختمة كل شهر تقريباً'), 20),
      WirdPreset('half', tr('نصف جزء كل يوم'), ar(10), tr('١٠ صفحات · ختمة كل شهرين تقريباً'), 10),
      WirdPreset('light', tr('ورد خفيف'), ar(5), tr('٥ صفحات · صفحة بعد كل صلاة'), 5),
      WirdPreset('double', tr('جزءان كل يوم'), ar(40), tr('٤٠ صفحة · ختمة كل نصف شهر تقريباً'), 40),
      WirdPreset('week', tr('ختمة كل أسبوع'), ar(87), tr('٨٧ صفحة في اليوم'), 87),
      WirdPreset('custom', tr('ورد على قدر وقتك'), '✦', tr('اختر عدد الصفحات بنفسك'), 3, custom: true),
    ];

class WirdDraft {
  WirdDraft({required this.id, required this.per, this.split = false, this.restart = false});
  final String id;
  int per;
  bool split; // spread over the five prayers
  bool restart; // from al-Fatiha, instead of where the khatma has got to
}

/// A piece of the day's wird: all of it, or the part after one prayer.
class WirdTask {
  const WirdTask(this.kind, this.title, this.sub, this.pages);
  final String kind, title, sub;
  final List<int> pages;
}

/// Daily reading plan («الورد»), the reading counterpart of [HifzState].
///
/// It is a plan over the khatma, not a second record of what was read: the
/// amount is [AppState.khatmaDaily] and a page is done once it is in
/// [AppState.khatmaPages], so the khatma screen, the home-screen widgets and
/// the reminder always agree with it. A missed day does not pile up: the next
/// day's portion starts at the first unread page.
class WirdState extends ChangeNotifier {
  WirdState(this.app) {
    final raw = prefs.getString('wirdPlan');
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _id = j['id'];
      split = j['split'] ?? false;
      _start = DateTime.fromMillisecondsSinceEpoch(j['start']);
      _streak = j['streak'] ?? 0;
      _lastDone = j['lastDone'];
      _day = j['day'];
      _pages = List<int>.from(j['pages'] ?? const []);
    }
    app.addListener(_onApp);
  }

  final AppState app;

  /// Today, replaceable in tests.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  String? _id;
  bool split = false;
  DateTime _start = DateTime.now();
  int _streak = 0;
  String? _lastDone; // day key of the last completed wird
  String? _day; // the day [_pages] was set for
  List<int> _pages = [];

  WirdDraft? draft;

  /// The plans tab is on «الورد» rather than «الحفظ».
  bool showing = prefs.getBool('planTabWird') ?? false;

  void show(bool wird) {
    showing = wird;
    prefs.setBool('planTabWird', wird);
    notifyListeners();
  }

  bool get active => _id != null;
  WirdPreset? get preset => wirdPresets.where((p) => p.id == _id).firstOrNull;
  int get per => app.khatmaDaily;
  bool get finished => app.khatmaPages.length >= 604;

  @override
  void dispose() {
    app.removeListener(_onApp);
    super.dispose();
  }

  // --------------------------------------------------------------- setup

  void pick(WirdPreset p) {
    draft = WirdDraft(id: p.id, per: p.per, split: p.per >= 5);
    notifyListeners();
  }

  void edit() {
    draft = WirdDraft(id: _id!, per: per, split: split);
    notifyListeners();
  }

  void updateDraft(void Function(WirdDraft d) f) {
    f(draft!);
    notifyListeners();
  }

  void cancelDraft() {
    draft = null;
    notifyListeners();
  }

  /// Starts (or updates) the plan; the streak is kept when only its settings change.
  void start() {
    final d = draft!;
    if (!active) {
      _start = clock();
      _streak = 0;
      _lastDone = null;
      _day = null;
      _pages = [];
    }
    _id = d.id;
    split = d.split && d.per >= 5;
    draft = null;
    if (d.restart || finished) {
      if (finished) {
        app.completeKhatma();
      } else {
        app.restartKhatma();
      }
      _day = null;
    }
    app.setKhatmaDaily(d.per);
    _sync();
    _save();
    notifyListeners();
  }

  /// Leaves the plan; what was read stays in the khatma.
  void reset() {
    _id = null;
    prefs.remove('wirdPlan');
    notifyListeners();
  }

  void newKhatma() {
    _day = null;
    app.completeKhatma();
  }

  // --------------------------------------------------------------- today

  bool isRead(int page) => app.khatmaPages.contains(page);

  /// Today's portion. Set once a day and kept, so it does not slide forward
  /// as its pages are read.
  List<int> get today {
    _sync();
    return List.unmodifiable(_pages);
  }

  int get readToday => today.where(isRead).length;
  bool get allDone => today.isNotEmpty && today.every(isRead);
  int get day => _date(clock()).difference(_date(_start)).inDays + 1;

  /// Days in a row with the wird completed; still standing until today is over.
  int get streak {
    final now = clock();
    return _lastDone == dayKey(now) || _lastDone == dayKey(_yesterday(now)) ? _streak : 0;
  }

  static DateTime _date(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  static DateTime _yesterday(DateTime d) => DateTime(d.year, d.month, d.day - 1);

  List<int> _unread(int n, Set<int> except) => [
        for (var p = 1; p <= 604; p++)
          if (!app.khatmaPages.contains(p) && !except.contains(p)) p,
      ].take(n).toList();

  /// Brings the portion and the streak up to date; true when something changed.
  bool _sync() {
    if (!active) return false;
    final key = dayKey(clock());
    var changed = false;
    if (_day != key) {
      _day = key;
      _pages = _unread(per, const {});
      changed = true;
    } else {
      final target = math.min(per, _pages.length + 604 - app.khatmaPages.union(_pages.toSet()).length);
      if (_pages.length != target) {
        // The amount was changed today: what has been read of it stays.
        final read = _pages.where(isRead).toList();
        final next = [...read, ..._unread(math.max(0, per - read.length), const {})]..sort();
        if (!listEquals(next, _pages)) {
          _pages = next;
          changed = true;
        }
      }
    }
    final done = _pages.isNotEmpty && _pages.every(isRead);
    if (done && _lastDone != key) {
      _streak = _lastDone == dayKey(_yesterday(clock())) ? _streak + 1 : 1;
      _lastDone = key;
      changed = true;
    } else if (!done && _lastDone == key) {
      // A page was unticked, or the amount raised, after it was completed.
      _streak--;
      _lastDone = _streak > 0 ? dayKey(_yesterday(clock())) : null;
      changed = true;
    }
    if (changed) _save();
    return changed;
  }

  void _onApp() {
    if (!active) return;
    _sync();
    notifyListeners();
  }

  void _save() {
    if (!active) return;
    prefs.setString(
        'wirdPlan',
        jsonEncode({
          'id': _id, 'split': split, 'start': _start.millisecondsSinceEpoch, 'streak': _streak,
          'lastDone': _lastDone, 'day': _day, 'pages': _pages,
        }));
  }

  /// Ticks a part read outside the app, or unticks it.
  void toggle(WirdTask x) => app.markPages(x.pages, read: !x.pages.every(isRead));

  static List<String> get _prayers => [tr('بعد الفجر'), tr('بعد الظهر'), tr('بعد العصر'), tr('بعد المغرب'), tr('بعد العشاء')];

  static String pagesTitle(List<int> pages) {
    final a = pages.first, b = pages.last, s = Quran.I.surahOfPage(a).name;
    return a == b ? tr('{0} · ص {1}', [s, ar(a)]) : tr('{0} · ص {1} – {2}', [s, ar(a), ar(b)]);
  }

  List<WirdTask> get tasks {
    final pages = today;
    if (pages.isEmpty) return const [];
    WirdTask task(String kind, List<int> ps) {
      final left = ps.where((p) => !isRead(p)).length;
      final n = pagesLabel(ps.length);
      return WirdTask(kind, pagesTitle(ps), left == 0 || left == ps.length ? n : tr('{0} · بقي {1}', [n, ar(left)]), ps);
    }

    if (!split || pages.length < 5) return [task(tr('ورد اليوم'), pages)];
    // Shares differ by a page at most, the larger ones first.
    final base = pages.length ~/ 5, extra = pages.length % 5;
    var at = 0;
    return [
      for (final (i, name) in _prayers.indexed) task(name, pages.sublist(at, at += base + (i < extra ? 1 : 0))),
    ];
  }

  // ------------------------------------------------------------ progress

  static Estimate estimate(int left, int per, {DateTime? from}) {
    final days = (left / per).ceil();
    final d = (from ?? DateTime.now()).add(Duration(days: math.max(0, days - 1)));
    return Estimate(tr('{0} يوم', [ar(days)]), '${ar(d.day)} ${arMonths[d.month - 1]} ${ar(d.year)}');
  }

  /// Pages left once today's portion is read, then a portion a day.
  Estimate get estimateNow => estimate(604 - app.khatmaPages.length, per, from: allDone ? clock().add(const Duration(days: 1)) : clock());

  double juzFraction(int j) {
    final q = Quran.I, a = q.juzStartPage(j), b = j < 30 ? q.juzStartPage(j + 1) - 1 : 604;
    var n = 0;
    for (var p = a; p <= b; p++) {
      if (isRead(p)) n++;
    }
    return n / (b - a + 1);
  }
}
