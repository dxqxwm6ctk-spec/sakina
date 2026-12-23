import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/quran.dart';
import '../l10n/tr.dart';
import '../screens/mushaf/ink_layer.dart' show PageInk;

late SharedPreferences prefs;

Future<void> initPrefs() async => prefs = await SharedPreferences.getInstance();

String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Appearance: follow the system, or one of the three Mushaf looks from Settings.
enum Appearance { auto, paper, day, night }

enum ReadingMode { pages, flow, tafsir }

class Bookmark {
  Bookmark({required int page, required this.surah, required this.ayah, required this.color, this.label = '', DateTime? at})
      : savedPage = page,
        at = at ?? DateTime.now();
  final int savedPage, surah, ayah, color;

  /// Page in the edition being read.
  int get page => Quran.I.at(surah, ayah).page;
  final String label;
  final DateTime at;
  Map<String, dynamic> toJson() => {'p': savedPage, 's': surah, 'a': ayah, 'c': color, 'l': label, 't': at.millisecondsSinceEpoch};
  static Bookmark fromJson(Map<String, dynamic> j) =>
      Bookmark(page: j['p'], surah: j['s'], ayah: j['a'], color: j['c'], label: j['l'] ?? '', at: DateTime.fromMillisecondsSinceEpoch(j['t']));
}

class Note {
  Note(this.ayahId, this.text, this.at);
  final int ayahId;
  final String text;
  final DateTime at;
  Map<String, dynamic> toJson() => {'i': ayahId, 'x': text, 't': at.millisecondsSinceEpoch};
  static Note fromJson(Map<String, dynamic> j) => Note(j['i'], j['x'], DateTime.fromMillisecondsSinceEpoch(j['t']));
}

const bookmarkColors = [0xFFB08A4E, 0xFF2F5A4B, 0xFF9A5B4A, 0xFF5B6E8A];

class AppState extends ChangeNotifier {
  AppState() {
    _load();
  }

  // ---- settings
  late Appearance appearance;
  late ReadingMode readingMode;
  late double fontSize;
  late double zoomSize; // pinch-zoomed Mushaf text size
  late int edition; // 2 = Madinah 1422 (shipped), 1 = Madinah 1405 (downloaded)
  late String lang; // 'ar' or 'en'
  late bool keepAwake;
  late bool onboarded;
  late int reciterId;
  late String reciterName;
  late bool wirdReminder;
  late TimeOfDay wirdTime;
  late bool adhanAlerts;
  late String adhanSound; // 'silent' | 'takbir' | 'full'
  late String adhanVoice; // id in adhanVoices
  late String calcMethod;
  late bool hanafiAsr;
  late int pageTint; // index into pageTints (light mode)
  late bool showClock; // status bar visible while reading
  late bool showWeak; // weakness map tint on the Mushaf
  bool? autoDownloadAudio; // null until the first «حمّل التسجيل؟» answer
  late int hijriOffset; // manual Hijri adjustment in days (−2…+2)
  late bool kahfReminder, dailyAyahReminder, adhkarReminder, smartReminders, quranDaily;
  late bool announcements; // Firebase topic «all»
  int? stopAyah; // علامة التوقف: ayah id where the reader stopped

  // ---- reading
  late int page;
  int? focusAyah; // ayah to highlight briefly after jumping
  late List<Bookmark> bookmarks;
  late Set<int> favorites;
  late Map<int, Note> notes;
  late Map<String, Set<int>> readLog; // day -> pages read
  late int khatmaNo;
  late DateTime khatmaStart;
  late int khatmaDaily;
  late Set<int> khatmaPages;

  void _load() {
    appearance = Appearance.values[prefs.getInt('appearance') ?? Appearance.night.index];
    readingMode = ReadingMode.values[prefs.getInt('readingMode') ?? 0];
    fontSize = prefs.getDouble('fontSize') ?? 24;
    zoomSize = prefs.getDouble('zoomSize') ?? 34;
    lang = prefs.getString('lang') ?? 'ar';
    L10n.code = lang;
    edition = prefs.getInt('edition') ?? 2;
    if (edition == 1 && !(prefs.getBool('qcf1Complete') ?? false)) edition = 2;
    Quran.edition = edition;
    keepAwake = prefs.getBool('keepAwake') ?? true;
    onboarded = prefs.getBool('onboarded') ?? false;
    reciterId = prefs.getInt('reciterId') ?? 7;
    reciterName = prefs.getString('reciterName') ?? tr('مشاري راشد العفاسي');
    wirdReminder = prefs.getBool('wirdReminder') ?? false;
    final wt = prefs.getInt('wirdTime') ?? (20 * 60);
    wirdTime = TimeOfDay(hour: wt ~/ 60, minute: wt % 60);
    adhanAlerts = prefs.getBool('adhanAlerts') ?? false;
    adhanSound = prefs.getString('adhanSound') ?? 'full';
    adhanVoice = prefs.getString('adhanVoice') ?? '';
    calcMethod = prefs.getString('calcMethod') ?? 'muslim_world_league';
    hanafiAsr = prefs.getBool('hanafiAsr') ?? false;
    pageTint = prefs.getInt('pageTint') ?? 0;
    if (appearance == Appearance.day) {
      // Older «نهاري» setting = paper appearance with the white tint.
      appearance = Appearance.paper;
      pageTint = 3;
    }
    showClock = prefs.getBool('showClock') ?? true;
    showWeak = prefs.getBool('showWeak') ?? true;
    autoDownloadAudio = prefs.getBool('autoDownloadAudio');
    hijriOffset = prefs.getInt('hijriOffset') ?? 0;
    kahfReminder = prefs.getBool('kahfReminder') ?? false;
    dailyAyahReminder = prefs.getBool('dailyAyahReminder') ?? false;
    adhkarReminder = prefs.getBool('adhkarReminder') ?? false;
    smartReminders = prefs.getBool('smartReminders') ?? true;
    quranDaily = prefs.getBool('quranDaily') ?? true;
    announcements = prefs.getBool('announcements') ?? true;
    stopAyah = prefs.getInt('stopAyah');

    page = prefs.getInt('page') ?? 1;
    bookmarks = (jsonDecode(prefs.getString('bookmarks') ?? '[]') as List).map((e) => Bookmark.fromJson(e)).toList();
    favorites = Set<int>.from(jsonDecode(prefs.getString('favorites') ?? '[]'));
    notes = {for (final n in (jsonDecode(prefs.getString('notes') ?? '[]') as List).map((e) => Note.fromJson(e))) n.ayahId: n};
    readLog = (jsonDecode(prefs.getString('readLog') ?? '{}') as Map<String, dynamic>).map((k, v) => MapEntry(k, Set<int>.from(v as List)));
    khatmaNo = prefs.getInt('khatmaNo') ?? 1;
    khatmaStart = DateTime.fromMillisecondsSinceEpoch(prefs.getInt('khatmaStart') ?? DateTime.now().millisecondsSinceEpoch);
    khatmaDaily = prefs.getInt('khatmaDaily') ?? 20;
    khatmaPages = Set<int>.from(jsonDecode(prefs.getString('khatmaPages') ?? '[]'));
  }

  // ---------------------------------------------------------------- theme

  ThemeMode get themeMode => switch (appearance) {
        Appearance.auto => ThemeMode.system,
        Appearance.night => ThemeMode.dark,
        _ => ThemeMode.light,
      };

  void setAppearance(Appearance a) {
    appearance = a;
    prefs.setInt('appearance', a.index);
    notifyListeners();
  }

  /// Page colour swatch; the last (black) swatch selects the dark Mushaf.
  void setPageTint(int i) {
    if (i >= 5) {
      setAppearance(Appearance.night);
      return;
    }
    pageTint = i;
    prefs.setInt('pageTint', i);
    if (appearance == Appearance.night) appearance = Appearance.paper;
    prefs.setInt('appearance', appearance.index);
    notifyListeners();
  }

  void setAutoDownloadAudio(bool v) {
    autoDownloadAudio = v;
    prefs.setBool('autoDownloadAudio', v);
    notifyListeners();
  }

  void setAnnouncements(bool v) {
    announcements = v;
    prefs.setBool('announcements', v);
    notifyListeners();
  }

  void setShowClock(bool v) {
    showClock = v;
    prefs.setBool('showClock', v);
    notifyListeners();
  }

  void setShowWeak(bool v) {
    showWeak = v;
    prefs.setBool('showWeak', v);
    notifyListeners();
  }

  void setHijriOffset(int v) {
    hijriOffset = v.clamp(-2, 2);
    prefs.setInt('hijriOffset', hijriOffset);
    notifyListeners();
  }

  void setReminder(String key, bool v) {
    switch (key) {
      case 'kahf':
        kahfReminder = v;
      case 'dailyAyah':
        dailyAyahReminder = v;
      case 'adhkar':
        adhkarReminder = v;
      case 'quranDaily':
        quranDaily = v;
        prefs.setBool('quranDaily', v);
        notifyListeners();
        return;
      case 'smart':
        smartReminders = v;
        prefs.setBool('smartReminders', v);
        notifyListeners();
        return;
    }
    prefs.setBool('${key}Reminder', v);
    notifyListeners();
  }

  /// Sets (or clears, when the same ayah is chosen again) the reading-stop mark.
  void setStop(int ayahId) {
    stopAyah = stopAyah == ayahId ? null : ayahId;
    stopAyah == null ? prefs.remove('stopAyah') : prefs.setInt('stopAyah', ayahId);
    notifyListeners();
  }

  void setReadingMode(ReadingMode m) {
    readingMode = m;
    prefs.setInt('readingMode', m.index);
    notifyListeners();
  }

  void setFontSize(double v) {
    fontSize = v;
    prefs.setDouble('fontSize', v);
    notifyListeners();
  }

  /// App language; the whole app rebuilds in it.
  void setLang(String code) {
    lang = code;
    L10n.code = code;
    prefs.setString('lang', code);
    notifyListeners();
  }

  /// Switches the Mushaf edition, staying on the same ayah.
  void setEdition(int e) {
    if (e == edition) return;
    final first = Quran.I.firstAyahOnPage(page);
    edition = e;
    Quran.edition = e;
    prefs.setInt('edition', e);
    page = first.page;
    prefs.setInt('page', page);
    notifyListeners();
  }

  void setZoomSize(double v) {
    zoomSize = v;
    prefs.setDouble('zoomSize', v);
  }

  /// Enlarged Mushaf text (pinch or the font-size slider in page mode).
  bool pageZoom = false;
  void setPageZoom(bool on, [double? size]) {
    if (size != null) setZoomSize(size);
    if (on == pageZoom && size == null) return;
    pageZoom = on;
    notifyListeners();
  }

  void setKeepAwake(bool v) {
    keepAwake = v;
    prefs.setBool('keepAwake', v);
    notifyListeners();
  }

  void finishOnboarding() {
    onboarded = true;
    prefs.setBool('onboarded', true);
    notifyListeners();
  }

  /// Favourite reciters and the ones played recently (newest first).
  Set<int> get favReciters => {for (final x in prefs.getStringList('favReciters') ?? const <String>[]) ?int.tryParse(x)};
  List<int> get recentReciters => [for (final x in prefs.getStringList('recentReciters') ?? const <String>[]) ?int.tryParse(x)];

  void toggleFavReciter(int id) {
    final f = favReciters;
    if (!f.remove(id)) f.add(id);
    prefs.setStringList('favReciters', [for (final x in f) '$x']);
    notifyListeners();
  }

  void setReciter(int id, String name) {
    final recent = [id, ...recentReciters.where((x) => x != id)].take(12);
    prefs.setStringList('recentReciters', [for (final x in recent) '$x']);
    reciterId = id;
    reciterName = name;
    prefs.setInt('reciterId', id);
    prefs.setString('reciterName', name);
    notifyListeners();
  }

  void setWird(bool on, [TimeOfDay? t]) {
    wirdReminder = on;
    if (t != null) wirdTime = t;
    prefs.setBool('wirdReminder', on);
    prefs.setInt('wirdTime', wirdTime.hour * 60 + wirdTime.minute);
    notifyListeners();
  }

  void setAdhanAlerts(bool v) {
    adhanAlerts = v;
    prefs.setBool('adhanAlerts', v);
    notifyListeners();
  }

  void setAdhanSound({String? sound, String? voice}) {
    if (sound != null) prefs.setString('adhanSound', adhanSound = sound);
    if (voice != null) prefs.setString('adhanVoice', adhanVoice = voice);
    notifyListeners();
  }

  void setCalc(String method, bool hanafi) {
    calcMethod = method;
    hanafiAsr = hanafi;
    prefs.setString('calcMethod', method);
    prefs.setBool('hanafiAsr', hanafi);
    notifyListeners();
  }

  // -------------------------------------------------------------- reading

  /// Called whenever a Mushaf page is shown; records reading for the Khatma.
  void setPage(int p, {bool record = true}) {
    p = p.clamp(1, 604);
    final changed = p != page;
    page = p;
    prefs.setInt('page', p);
    if (record) {
      final today = readLog[dayKey(DateTime.now())] ??= {};
      if (today.add(p) | khatmaPages.add(p)) _saveReading();
    }
    if (changed) notifyListeners();
  }

  void jumpTo(int p, {int? ayahId}) {
    focusAyah = ayahId;
    setPage(p);
    notifyListeners();
  }

  void _saveReading() {
    if (readLog.length > 60) {
      final keys = readLog.keys.toList()..sort();
      for (final k in keys.take(readLog.length - 60)) {
        readLog.remove(k);
      }
    }
    prefs.setString('readLog', jsonEncode(readLog.map((k, v) => MapEntry(k, v.toList()))));
    prefs.setString('khatmaPages', jsonEncode(khatmaPages.toList()));
  }

  int pagesReadOn(DateTime d) => readLog[dayKey(d)]?.length ?? 0;
  int get pagesToday => pagesReadOn(DateTime.now());
  double get khatmaProgress => khatmaPages.length / 604;
  double get wirdProgress => (pagesToday / khatmaDaily).clamp(0, 1).toDouble();

  /// Next unread page of the current Khatma (in order), starting from 1.
  int get khatmaNextPage {
    for (var p = 1; p <= 604; p++) {
      if (!khatmaPages.contains(p)) return p;
    }
    return 604;
  }

  int get khatmaJuz => Quran.I.juzOfPage(khatmaNextPage);

  void setKhatmaDaily(int n) {
    khatmaDaily = n;
    prefs.setInt('khatmaDaily', n);
    notifyListeners();
  }

  /// Marks pages read (away from the app), or takes the mark back.
  void markPages(Iterable<int> pages, {required bool read}) {
    final today = readLog[dayKey(DateTime.now())] ??= {};
    if (read) {
      // Pages already in the khatma were read on their own day.
      today.addAll(pages.where((p) => !khatmaPages.contains(p)));
      khatmaPages.addAll(pages);
    } else {
      today.removeAll(pages);
      khatmaPages.removeAll(pages);
    }
    _saveReading();
    notifyListeners();
  }

  /// Starts the current khatma over from al-Fatiha, without counting it as completed.
  void restartKhatma() {
    khatmaPages = {};
    khatmaStart = DateTime.now();
    prefs.setInt('khatmaStart', khatmaStart.millisecondsSinceEpoch);
    _saveReading();
    notifyListeners();
  }

  void completeKhatma() {
    khatmaNo++;
    khatmaPages = {};
    khatmaStart = DateTime.now();
    prefs.setInt('khatmaNo', khatmaNo);
    prefs.setInt('khatmaStart', khatmaStart.millisecondsSinceEpoch);
    _saveReading();
    notifyListeners();
  }

  // ------------------------------------------------------------ bookmarks

  Bookmark? bookmarkOnPage(int p) {
    for (final b in bookmarks) {
      if (b.page == p) return b;
    }
    return null;
  }

  void toggleBookmark(int p, {int? ayahId}) {
    final existing = bookmarkOnPage(p);
    if (existing != null && ayahId == null) {
      bookmarks.remove(existing);
    } else {
      final a = ayahId != null ? Quran.I.byId(ayahId) : Quran.I.firstAyahOnPage(p);
      bookmarks.removeWhere((b) => b.surah == a.surah && b.ayah == a.number);
      bookmarks.insert(0, Bookmark(page: a.page, surah: a.surah, ayah: a.number, color: bookmarkColors[bookmarks.length % 4]));
    }
    _saveBookmarks();
  }

  Bookmark? bookmarkOfAyah(int ayahId) {
    final a = Quran.I.byId(ayahId);
    for (final b in bookmarks) {
      if (b.surah == a.surah && b.ayah == a.number) return b;
    }
    return null;
  }

  /// Bookmark an ayah with a chosen colour (replaces its earlier bookmark).
  void setAyahBookmark(int ayahId, int color) {
    final a = Quran.I.byId(ayahId);
    bookmarks.removeWhere((b) => b.surah == a.surah && b.ayah == a.number);
    bookmarks.insert(0, Bookmark(page: a.page, surah: a.surah, ayah: a.number, color: color));
    _saveBookmarks();
  }

  void removeBookmark(Bookmark b) {
    bookmarks.remove(b);
    _saveBookmarks();
  }

  void _saveBookmarks() {
    prefs.setString('bookmarks', jsonEncode(bookmarks.map((b) => b.toJson()).toList()));
    notifyListeners();
  }

  bool isFavorite(int ayahId) => favorites.contains(ayahId);

  void toggleFavorite(int ayahId) {
    if (!favorites.remove(ayahId)) favorites.add(ayahId);
    prefs.setString('favorites', jsonEncode(favorites.toList()));
    notifyListeners();
  }

  void setNote(int ayahId, String text) {
    if (text.trim().isEmpty) {
      notes.remove(ayahId);
    } else {
      notes[ayahId] = Note(ayahId, text.trim(), DateTime.now());
    }
    prefs.setString('notes', jsonEncode(notes.values.map((n) => n.toJson()).toList()));
    notifyListeners();
  }

  // --------------------------------------------------------------- backup

  /// Everything personal, as JSON, for the backup/transfer feature in «المزيد».
  String exportBackup() => jsonEncode({'v': 1, for (final k in prefs.getKeys()) k: prefs.get(k)});

  Future<void> importBackup(String json) async {
    final m = jsonDecode(json) as Map<String, dynamic>;
    for (final e in m.entries) {
      final v = e.value;
      if (e.key == 'v') continue;
      if (v is bool) await prefs.setBool(e.key, v);
      if (v is int) await prefs.setInt(e.key, v);
      if (v is double) await prefs.setDouble(e.key, v);
      if (v is String) await prefs.setString(e.key, v);
      if (v is List) await prefs.setStringList(e.key, v.cast<String>());
    }
    _load();
    PageInk.I.reload();
    notifyListeners();
  }
}
