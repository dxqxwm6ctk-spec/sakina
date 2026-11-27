import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/quran.dart';
import '../util/arabic.dart';
import 'app_state.dart';
import '../l10n/tr.dart';

List<int> _range(int a, int b) => [for (var i = a; i <= b; i++) i];

class HifzPreset {
  const HifzPreset(this.id, this.name, this.badge, this.sub, {this.pages, this.full = false});
  final String id, name, badge, sub;
  final List<int>? pages;
  final bool full;
}

final hifzPresets = [
  HifzPreset('full', tr('القرآن الكريم كاملاً'), tr('٣٠'), tr('٦٠٤ صفحة · خطة طويلة بمراجعة ثابتة'), full: true),
  HifzPreset('amma', tr('جزء عمّ'), tr('٣٠'), tr('٢٣ صفحة · البداية المعتادة للحفظ'), pages: _range(582, 604)),
  HifzPreset('tabarak', tr('جزء تبارك'), tr('٢٩'), tr('٢٠ صفحة'), pages: _range(562, 581)),
  HifzPreset('munjiyat', tr('سور مختارة'), tr('٥'), tr('يس · السجدة · الدخان · الواقعة · الملك'),
      pages: [..._range(415, 417), ..._range(440, 445), ..._range(496, 498), ..._range(534, 537), ..._range(562, 564)]),
  HifzPreset('kahf', tr('سورة الكهف'), tr('١٨'), tr('١٢ صفحة · لقراءة الجمعة'), pages: _range(293, 304)),
  HifzPreset('baqara', tr('سورة البقرة'), tr('٢'), tr('٤٨ صفحة · ٢٨٦ آية'), pages: _range(2, 49)),
];

class HifzDraft {
  HifzDraft({required this.id, this.per = .5, this.days = 6, this.dir = 'amma', this.near = true, this.far = true});
  String id;
  double per; // pages per study day
  int days; // study days per week
  String dir; // 'amma' | 'fatiha' (full plan only)
  bool near, far;
  HifzPreset get preset => hifzPresets.firstWhere((p) => p.id == id);
}

class HifzPlan {
  HifzPlan({
    required this.id,
    required this.name,
    required this.per,
    required this.days,
    required this.dir,
    required this.near,
    required this.far,
    this.done = 0,
    this.day = 1,
    this.streak = 0,
    Map<String, bool>? today,
    DateTime? lastDay,
  })  : today = today ?? {},
        lastDay = lastDay ?? DateTime.now();

  final String id, name, dir;
  final double per;
  final int days;
  final bool near, far;
  double done; // pages memorised (may be fractional)
  int day, streak;
  Map<String, bool> today;
  DateTime lastDay;

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'per': per, 'days': days, 'dir': dir, 'near': near, 'far': far,
        'done': done, 'day': day, 'streak': streak, 'today': today, 'lastDay': lastDay.millisecondsSinceEpoch,
      };

  static HifzPlan fromJson(Map<String, dynamic> j) => HifzPlan(
        id: j['id'], name: j['name'], per: (j['per'] as num).toDouble(), days: j['days'], dir: j['dir'],
        near: j['near'], far: j['far'], done: (j['done'] as num).toDouble(), day: j['day'], streak: j['streak'],
        today: Map<String, bool>.from(j['today'] ?? {}),
        lastDay: j['lastDay'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['lastDay']),
      );
}

class HifzTask {
  const HifzTask(this.key, this.kind, this.title, this.sub, this.page, this.fromPage, this.toPage);
  final String key, kind, title, sub;
  final int page, fromPage, toPage;
}

class Estimate {
  const Estimate(this.span, this.date);
  final String span, date;
}

/// Memorisation plans (prototype «الحفظ» tab): presets, setup, daily tasks with
/// near/far review, progress grid and finish estimate.
class HifzState extends ChangeNotifier {
  HifzState() {
    final raw = prefs.getString('hifz');
    if (raw != null) plan = HifzPlan.fromJson(jsonDecode(raw));
  }

  HifzPlan? plan;
  HifzDraft? draft;

  static List<int> planPages(String id, String dir) {
    final p = hifzPresets.firstWhere((x) => x.id == id);
    if (!p.full) return p.pages!;
    final q = Quran.I;
    List<int> juzP(int j) => _range(q.juzStartPage(j), j < 30 ? q.juzStartPage(j + 1) - 1 : 604);
    return dir == 'amma' ? [for (final j in _range(1, 30).reversed) ...juzP(j)] : _range(1, 604);
  }

  static Estimate estimate(int total, double done, double per, int days, {DateTime? from}) {
    final studyDays = ((total - done) / per).ceil();
    final cal = (studyDays / days * 7).ceil();
    final d = (from ?? DateTime.now()).add(Duration(days: cal));
    final months = cal / 30.4;
    final span = cal < 60
        ? tr('{0} أسابيع', [ar((cal / 7).round().clamp(1, 99))])
        : months < 24
            ? tr('{0} شهراً', [ar(months.round())])
            : tr('{0} سنة', [ar((months / 12).toStringAsFixed(1))]);
    return Estimate(span, '${arMonths[d.month - 1]} ${ar(d.year)}');
  }

  static int dailyMinutes(HifzDraft d) => (d.per * 12 + (d.near ? 6 : 0) + (d.far ? 10 : 0)).round();

  void pick(HifzPreset p) {
    draft = HifzDraft(id: p.id, per: p.full ? 1 : .5);
    notifyListeners();
  }

  void edit() {
    final p = plan!;
    draft = HifzDraft(id: p.id, per: p.per, days: p.days, dir: p.dir, near: p.near, far: p.far);
    notifyListeners();
  }

  void updateDraft(void Function(HifzDraft d) f) {
    f(draft!);
    notifyListeners();
  }

  void cancelDraft() {
    draft = null;
    notifyListeners();
  }

  /// Starts (or updates) the plan; progress is kept when the plan and direction are unchanged.
  void start() {
    final d = draft!;
    final old = plan != null && plan!.id == d.id && plan!.dir == d.dir ? plan : null;
    plan = HifzPlan(
      id: d.id, name: d.preset.name, per: d.per, days: d.days, dir: d.dir, near: d.near, far: d.far,
      done: old?.done ?? 0, day: old?.day ?? 1, streak: old?.streak ?? 0, today: old?.today, lastDay: old?.lastDay,
    );
    draft = null;
    _save();
  }

  void reset() {
    plan = null;
    prefs.remove('hifz');
    notifyListeners();
  }

  void _save() {
    if (plan != null) prefs.setString('hifz', jsonEncode(plan!.toJson()));
    notifyListeners();
  }

  List<int> get order => plan == null ? const [] : planPages(plan!.id, plan!.dir);
  int get total => order.length;
  double get done => plan == null ? 0 : plan!.done.clamp(0, total.toDouble()).toDouble();
  bool get finished => plan != null && done >= total;

  String _surahAt(int p) => Quran.I.surahOfPage(p).name;
  String pageLabel(int a, int b) => a == b ? tr('{0} · ص {1}', [_surahAt(a), ar(a)]) : tr('{0} · ص {1} – {2}', [_surahAt(a), ar(a), ar(b)]);

  static String unitLabel(double n) => n == .25 ? tr('ربع صفحة') : n == .5 ? tr('نصف صفحة') : n == 1 ? tr('صفحة') : n == 2 ? tr('صفحتان') : tr('{0} صفحات', [ar(n)]);

  List<HifzTask> get tasks {
    final p = plan;
    if (p == null) return const [];
    final o = order, i0 = done.floor();
    final out = <HifzTask>[];
    if (!finished) {
      String title, sub;
      int to;
      if (p.per < 1) {
        final parts = (1 / p.per).round(), k = ((done - i0) / p.per).round() + 1;
        title = pageLabel(o[i0], o[i0]);
        sub = '${parts == 2 ? (k == 1 ? tr('النصف الأول') : tr('النصف الثاني')) : tr('الربع {0} من ٤', [ar(k)])} · ${unitLabel(p.per)}';
        to = o[i0];
      } else {
        final b = (i0 + p.per.round() - 1).clamp(0, total - 1);
        title = pageLabel(o[i0], o[b]);
        sub = tr('{0} جديدة', [unitLabel(p.per)]);
        to = o[b];
      }
      out.add(HifzTask('new', tr('حفظ جديد'), title, sub, o[i0], o[i0], to));
    }
    if (p.near && i0 > 0) {
      final a = (i0 - 5).clamp(0, total);
      out.add(HifzTask('near', tr('مراجعة قريبة'), pageLabel(o[a], o[i0 - 1]), pagesLabelShort(i0 - a), o[a], o[a], o[i0 - 1]));
    }
    final pool = o.sublist(0, (i0 - 5).clamp(0, total));
    if (p.far && pool.isNotEmpty) {
      final ch = (pool.length / 7).ceil().clamp(1, pool.length);
      final s = ((p.day - 1) * ch) % pool.length;
      final e2 = (s + ch - 1).clamp(0, pool.length - 1);
      out.add(HifzTask('far', tr('مراجعة بعيدة'), pageLabel(pool[s], pool[e2]), tr('{0} من محفوظك القديم', [pagesLabelShort(e2 - s + 1)]), pool[s],
          pool[s], pool[e2]));
    }
    return out;
  }

  static String pagesLabelShort(num n) {
    final v = (n * 4).round() / 4;
    if (v == 1) return tr('صفحة واحدة');
    return tr('{0} صفحة', [ar(v == v.roundToDouble() ? v.round() : v)]);
  }

  bool isDone(String key) => plan?.today[key] ?? false;

  void toggleTask(String key) {
    final p = plan!;
    p.today[key] = !(p.today[key] ?? false);
    _save();
  }

  bool get allDone {
    final t = tasks;
    return t.isNotEmpty && t.every((x) => isDone(x.key));
  }

  /// Advances to the next study day: the new portion counts as memorised if ticked.
  void nextDay() {
    final p = plan!;
    final all = allDone;
    if (p.today['new'] == true) p.done = (p.done + p.per).clamp(0, total.toDouble()).toDouble();
    p.day++;
    p.streak = all ? p.streak + 1 : 0;
    p.today = {};
    p.lastDay = DateTime.now();
    _save();
  }

  /// Fraction memorised of each juz (full plan) — used by the 30-cell grid.
  double juzFraction(int j) {
    final q = Quran.I;
    final pages = _range(q.juzStartPage(j), j < 30 ? q.juzStartPage(j + 1) - 1 : 604);
    final doneSet = order.sublist(0, done.floor()).toSet();
    return pages.where(doneSet.contains).length / pages.length;
  }

  Estimate get estimateNow => estimate(total, done, plan!.per, plan!.days);
}
