import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../data/adhan_voices.dart';
import '../data/azkar.dart';
import '../data/quran.dart';
import '../state/app_state.dart';
import '../util/arabic.dart';
import 'azkar_audio.dart';
import 'files.dart';
import '../l10n/tr.dart';

class Reciter {
  Reciter(this.id, this.nameAr, this.style, {this.nameEn, this.riwaya = 'حفص', this.server, this.surahs});
  final int id;

  /// Arabic name (may be Latin when no Arabic name is known) and English name.
  final String nameAr;
  final String? nameEn;

  /// Style and riwaya are kept in Arabic; show them with tr().
  final String style, riwaya;

  static final _arabic = RegExp('[\u0600-\u06FF]');

  /// Name in the app language: Arabic in Arabic, English in English.
  String get name {
    if (L10n.en) return nameEn ?? nameAr;
    if (_arabic.hasMatch(nameAr)) return nameAr;
    return arabicReciterName(nameEn ?? nameAr) ?? nameAr;
  }

  /// mp3quran.net folder (whole-surah files «001.mp3»); null for Quran.com reciters.
  final String? server;

  /// Surahs this recording has (some mp3quran recordings are partial); null = all 114.
  final Set<int>? surahs;

  bool get isMp3Quran => server != null;
  int get total => surahs?.length ?? 114;
  bool has(int ch) => surahs == null || surahs!.contains(ch);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': nameAr,
        if (nameEn != null) 'nameEn': nameEn,
        'style': style,
        'riwaya': riwaya,
        if (server != null) 'server': server,
        if (surahs != null) 'surahs': surahs!.join(','),
      };
  static Reciter fromJson(Map<String, dynamic> j) => Reciter(
        j['id'],
        j['name'],
        j['style'],
        nameEn: j['nameEn'],
        riwaya: j['riwaya'] ?? 'حفص',
        server: j['server'],
        surahs: j['surahs'] == null ? null : parseSurahList(j['surahs']),
      );
}

Set<int>? parseSurahList(String s) {
  final set = {for (final x in s.split(',')) ?int.tryParse(x.trim())}..removeWhere((x) => x < 1 || x > 114);
  return set.isEmpty || set.length >= 114 ? null : set;
}

/// Parses mp3quran.net `/api/v3/reciters`: one [Reciter] per recording (moshaf), skipping
/// names+styles already offered by Quran.com (those have ayah timings).
List<Reciter> parseMp3QuranReciters(Map<String, dynamic> j, List<Reciter> existing, {Map<int, String> english = const {}}) {
  final have = {for (final r in existing) '${normalizeArabic(r.nameAr)}|${r.style}'};
  final out = <Reciter>[];
  final ids = <int>{};
  for (final r in (j['reciters'] as List? ?? [])) {
    final name = (r['name'] ?? '').toString().trim();
    if (name.isEmpty) continue;
    for (final m in (r['moshaf'] as List? ?? [])) {
      final server = (m['server'] ?? '').toString();
      if (!server.startsWith('http')) continue;
      final mname = (m['name'] ?? '').toString();
      final style = mname.contains('مجود') ? 'مجوّد' : (mname.contains('معلم') ? 'معلّم' : (mname.contains('حدر') ? 'حدر' : 'مرتّل'));
      var riwaya = mname.split(' - ').first.replaceFirst('رواية ', '').trim();
      if (riwaya.isEmpty || riwaya.contains('مرتل') || riwaya.contains('مجود')) riwaya = 'حفص عن عاصم';
      final key = '${normalizeArabic(name)}|$style';
      if (riwaya.startsWith('حفص') && have.contains(key)) continue;
      var id = 1000000 + (r['id'] as num).toInt() * 1000 + (m['id'] as num? ?? 0).toInt() % 1000;
      while (!ids.add(id)) {
        id++;
      }
      out.add(Reciter(id, name, style,
          nameEn: english[(r['id'] as num).toInt()],
          riwaya: riwaya.startsWith('حفص') ? 'حفص' : riwaya,
          server: server.endsWith('/') ? server : '$server/',
          surahs: parseSurahList((m['surah_list'] ?? '').toString())));
      if (riwaya.startsWith('حفص')) have.add(key);
    }
  }
  out.sort((a, b) => a.nameAr.compareTo(b.nameAr));
  return out;
}

class VerseTiming {
  const VerseTiming(this.ayah, this.from, this.to);
  final int ayah;
  final Duration from, to;
}

/// Quran.com chapter reciters that are always offered; the full list is refreshed online.
final defaultReciters = [
  Reciter(7, 'مشاري راشد العفاسي', 'مرتّل', nameEn: 'Mishary Rashid Alafasy'),
  Reciter(6, 'محمود خليل الحصري', 'مرتّل', nameEn: 'Mahmoud Khalil Al-Husary'),
  Reciter(1, 'عبد الباسط عبد الصمد', 'مجوّد', nameEn: 'Abdul Basit Abdul Samad'),
  Reciter(2, 'عبد الباسط عبد الصمد', 'مرتّل', nameEn: 'Abdul Basit Abdul Samad'),
  Reciter(3, 'عبد الرحمن السديس', 'مرتّل', nameEn: 'Abdul Rahman Al-Sudais'),
  Reciter(4, 'أبو بكر الشاطري', 'مرتّل', nameEn: 'Abu Bakr Al-Shatri'),
  Reciter(5, 'هاني الرفاعي', 'مرتّل', nameEn: 'Hani Ar-Rifai'),
  Reciter(8, 'محمد صديق المنشاوي', 'مجوّد', nameEn: 'Muhammad Siddiq Al-Minshawi'),
  Reciter(9, 'محمد صديق المنشاوي', 'مرتّل', nameEn: 'Muhammad Siddiq Al-Minshawi'),
  Reciter(10, 'سعود الشريم', 'مرتّل', nameEn: 'Saud Al-Shuraim'),
  Reciter(12, 'محمود خليل الحصري', 'معلّم', nameEn: 'Mahmoud Khalil Al-Husary'),
  Reciter(161, 'خليفة الطنيجي', 'مرتّل', nameEn: 'Khalifa Al-Tunaiji'),
];

/// Arabic names for reciters Quran.com lists in Latin letters only.
String? arabicReciterName(String latin) {
  final n = latin.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  const known = {
    'dussary': 'ياسر الدوسري', 'dosari': 'ياسر الدوسري', 'dossary': 'ياسر الدوسري',
    'tunaiji': 'خليفة الطنيجي', 'taniji': 'خليفة الطنيجي', 'tunaiji2': 'خليفة الطنيجي',
    'qatami': 'ناصر القطامي', 'muaiqly': 'ماهر المعيقلي', 'muaiqli': 'ماهر المعيقلي', 'muaiqlee': 'ماهر المعيقلي',
    'ajamy': 'أحمد بن علي العجمي', 'ajmi': 'أحمد بن علي العجمي', 'basfar': 'عبد الله بصفر',
    'ayyub': 'محمد أيوب', 'ayyoub': 'محمد أيوب', 'alijaber': 'علي جابر', 'baleela': 'بندر بليلة', 'balilah': 'بندر بليلة',
    'ghamdi': 'سعد الغامدي', 'hudhaify': 'علي الحذيفي', 'huthaify': 'علي الحذيفي', 'shuraym': 'سعود الشريم', 'shuraim': 'سعود الشريم',
    'sudais': 'عبد الرحمن السديس', 'shatri': 'أبو بكر الشاطري', 'rifai': 'هاني الرفاعي', 'afasy': 'مشاري راشد العفاسي',
    'alafasy': 'مشاري راشد العفاسي', 'husary': 'محمود خليل الحصري', 'hussary': 'محمود خليل الحصري',
    'minshawi': 'محمد صديق المنشاوي', 'minshawy': 'محمد صديق المنشاوي', 'basit': 'عبد الباسط عبد الصمد', 'baset': 'عبد الباسط عبد الصمد',
    'akhdar': 'إبراهيم الأخضر', 'jibreel': 'محمد جبريل', 'jibril': 'محمد جبريل', 'tablawi': 'محمد الطبلاوي',
    'abkar': 'إدريس أبكر', 'yasser': 'ياسر الدوسري',
  };
  for (final e in known.entries) {
    if (n.contains(e.key)) return e.value;
  }
  return null;
}

class ReciterDownload {
  int done = 0;
  int total = 114;
  bool running = false;
  bool cancel = false;
  String? error;
  double get progress => total == 0 ? 0 : done / total;
}

class AudioService extends ChangeNotifier {
  AudioService._();
  static final I = AudioService._();

  static const _api = 'https://api.quran.com/api/v4';
  static const _qdc = 'https://api.qurancdn.com/api/qdc';

  final player = AudioPlayer();
  AppState? app;

  List<Reciter> qdcReciters = List.of(defaultReciters);
  List<Reciter> mp3Reciters = []; // mp3quran.net: many more reciters and riwayat
  List<Reciter> get reciters => [...qdcReciters, ...mp3Reciters];
  Reciter? byId(int id) {
    for (final r in reciters) {
      if (r.id == id) return r;
    }
    return null;
  }

  Map<int, int> reciterSizes = {}; // total bytes of all 114 surahs
  final Map<int, ReciterDownload> downloads = {};

  int? surah; // loaded chapter
  String? clipTitle; // an adhkar recording is loaded instead of a surah
  Reciter? playingReciter; // may differ from [reciter] for single-ayah plays
  /// Shown once, the first time a streamed recording plays: «حمّل هذا التسجيل؟».
  /// Returns null when dismissed (ask again next time). Set by the shell.
  Future<bool?> Function(String label)? askDownload;
  List<VerseTiming> timings = [];
  final currentKey = ValueNotifier<String?>(null);
  int currentAyah = 0;
  double speed = 1.0;
  int repeatEach = 1; // times each ayah is played
  int _repeatLeft = 0;
  int? stopAfterAyah; // for «تكرار» on a single ayah
  bool loading = false;
  String? error;
  StreamSubscription? _posSub;

  Reciter get reciter => reciters.firstWhere((r) => r.id == app?.reciterId, orElse: () => reciters.first);

  Future<void> init(AppState a) async {
    app = a;
    final cached = prefs.getString('reciters');
    if (cached != null) {
      try {
        qdcReciters = (jsonDecode(cached) as List).map((e) => Reciter.fromJson(e)).toList();
      } catch (_) {}
    }
    final cached2 = prefs.getString('recitersMp3q');
    if (cached2 != null) {
      try {
        mp3Reciters = (jsonDecode(cached2) as List).map((e) => Reciter.fromJson(e)).toList();
      } catch (_) {}
    }
    if (mp3Reciters.isEmpty) {
      try {
        final str = await rootBundle.loadString('assets/data/reciters_mp3q.json');
        mp3Reciters = (jsonDecode(str) as List).map((e) => Reciter.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {}
    }
    reciterSizes = (jsonDecode(prefs.getString('reciterSizes') ?? '{}') as Map).map((k, v) => MapEntry(int.parse(k), v as int));
    _posSub = player.positionStream.listen(_onPosition);
    player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) _onCompleted();
      notifyListeners();
    });
    refreshReciters().ignore();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    player.dispose();
    super.dispose();
  }

  /// Refreshes the reciter list from Quran.com (Arabic names when available).
  Future<void> refreshReciters() async {
    try {
      final r = await getOk('$_api/resources/chapter_reciters?language=ar');
      final list = (jsonDecode(utf8.decode(r.bodyBytes))['reciters'] as List).map((e) {
        final en = '${e['name'] ?? ''} ${e['style'] is Map ? e['style']['name'] : e['style'] ?? ''}';
        final tn = e['translated_name'];
        var name = (tn is Map ? tn['name'] : null) ?? e['arabic_name'] ?? e['name'] ?? '';
        final known = defaultReciters.where((d) => d.id == e['id']);
        final latin = (e['name'] ?? e['reciter_name'] ?? '').toString();
        if (known.isNotEmpty) name = known.first.nameAr;
        final style = en.contains('Mujawwad') ? 'مجوّد' : (en.contains('Muallim') || en.contains('Teacher') ? 'معلّم' : 'مرتّل');
        return Reciter(e['id'] as int, name.toString(), known.isNotEmpty ? known.first.style : style,
            nameEn: known.isNotEmpty ? known.first.nameEn : (latin.isEmpty ? null : latin));
      }).toList();
      if (list.isNotEmpty) {
        qdcReciters = list;
        prefs.setString('reciters', jsonEncode(list.map((e) => e.toJson()).toList()));
        notifyListeners();
      }
    } catch (e) {
      debugPrint('reciters refresh failed: $e');
    }
    try {
      final r = await getOk('https://www.mp3quran.net/api/v3/reciters?language=ar', timeout: const Duration(seconds: 30));
      // English names from the same list in English (same reciter ids).
      final english = <int, String>{};
      try {
        final e = await getOk('https://www.mp3quran.net/api/v3/reciters?language=eng', timeout: const Duration(seconds: 30));
        for (final x in (jsonDecode(utf8.decode(e.bodyBytes))['reciters'] as List? ?? [])) {
          english[(x['id'] as num).toInt()] = (x['name'] ?? '').toString().trim();
        }
      } catch (_) {}
      final list = parseMp3QuranReciters(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>, qdcReciters, english: english);
      if (list.isNotEmpty) {
        mp3Reciters = list;
        prefs.setString('recitersMp3q', jsonEncode(list.map((e) => e.toJson()).toList()));
        notifyListeners();
      }
    } catch (e) {
      debugPrint('mp3quran reciters refresh failed: $e');
    }
  }

  // ------------------------------------------------------------- sources

  String _audioRel(int rid, int ch) => 'audio/$rid/$ch.mp3';
  String _timRel(int rid, int ch) => 'audio/$rid/$ch.json';

  Future<bool> isDownloaded(int rid, int ch) => Files.exists(_audioRel(rid, ch));

  /// Returns (url, timings, local file path if downloaded) for a chapter.
  Future<(String, List<VerseTiming>, String?)> _chapter(int rid, int ch) async {
    List<VerseTiming> parse(Map<String, dynamic> j) => [
          for (final t in (j['verse_timings'] as List? ?? []))
            VerseTiming(
              int.parse((t['verse_key'] as String).split(':')[1]),
              Duration(milliseconds: (t['timestamp_from'] as num).round()),
              Duration(milliseconds: (t['timestamp_to'] as num).round()),
            )
        ];
    final mp3 = byId(rid);
    if (mp3 != null && mp3.isMp3Quran) {
      if (!mp3.has(ch)) throw NetError(tr('هذه السورة غير متاحة بصوت هذا القارئ'));
      final local = await isDownloaded(rid, ch) ? (await Files.file(_audioRel(rid, ch)))?.path : null;
      return ('${mp3.server}${ch.toString().padLeft(3, '0')}.mp3', <VerseTiming>[], local);
    }
    final tf = await Files.file(_timRel(rid, ch));
    final af = await Files.file(_audioRel(rid, ch));
    if (tf != null && await tf.exists()) {
      final j = jsonDecode(await tf.readAsString()) as Map<String, dynamic>;
      final local = af != null && await af.exists() ? af.path : null;
      return (j['audio_url'] as String, parse(j), local);
    }
    Map<String, dynamic> j;
    try {
      final r = await getOk('$_qdc/audio/reciters/$rid/audio_files?chapter=$ch&segments=true');
      j = (jsonDecode(utf8.decode(r.bodyBytes))['audio_files'] as List).first as Map<String, dynamic>;
    } catch (_) {
      final r = await getOk('$_api/chapter_recitations/$rid/$ch');
      j = jsonDecode(utf8.decode(r.bodyBytes))['audio_file'] as Map<String, dynamic>;
    }
    var url = j['audio_url'] as String;
    if (!url.startsWith('http')) url = 'https://download.quranicaudio.com/$url';
    j['audio_url'] = url;
    await tf?.writeAsString(jsonEncode({'audio_url': url, 'verse_timings': j['verse_timings'] ?? []}));
    return (url, parse(j), null);
  }

  // ------------------------------------------------------------- playback

  Future<void> playSurah(int ch, {int fromAyah = 1, int? onlyAyah, int repeat = 1}) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      // Whole-surah mp3quran files have no ayah timings: a single-ayah play (repeat, hifz)
      // uses the first Quran.com reciter instead.
      final rc = onlyAyah != null && reciter.isMp3Quran ? qdcReciters.first : reciter;
      playingReciter = rc;
      final rid = rc.id;
      final (url, t, local) = await _chapter(rid, ch);
      final s = Quran.I.surah(ch);
      final item = MediaItem(id: '$rid/$ch', title: tr('سورة {0}', [s.name]), artist: rc.name, album: tr('مصحف يقين'));
      final src = local != null ? AudioSource.file(local, tag: item) : AudioSource.uri(Uri.parse(url), tag: item);
      surah = ch;
      clipTitle = null;
      timings = t;
      await player.setAudioSource(src);
      await player.setSpeed(speed);
      stopAfterAyah = onlyAyah;
      if (onlyAyah != null) {
        _repeatLeft = repeat - 1;
        fromAyah = onlyAyah;
      } else {
        _repeatLeft = repeatEach - 1;
      }
      await _seekAyah(fromAyah);
      player.play();
      if (local == null) _offerDownload(tr('سورة {0} بصوت {1}', [s.name, rc.name]), () => downloadReciter(rid, chapters: [ch]));
    } catch (e) {
      error = e is NetError && !e.message.startsWith('HTTP') ? e.message : tr('تعذّر تشغيل التلاوة. تحقق من الاتصال أو حمّل السورة.');
      debugPrint('play failed: $e');
    }
    loading = false;
    notifyListeners();
  }

  /// Plays the Hisn al-Muslim recording of an adhkar category (local file when downloaded).
  Future<bool> playAzkar(AzkarCategory c) async {
    loading = true;
    error = null;
    notifyListeners();
    var ok = false;
    try {
      final rec = await AzkarAudio.find(c);
      if (rec == null) throw const NetError('no recording');
      final local = await AzkarAudio.localPath(rec);
      final item = MediaItem(id: 'azkar/${rec.file}', title: c.title, artist: tr('حصن المسلم'), album: tr('مصحف يقين'));
      surah = null;
      timings = [];
      stopAfterAyah = null;
      currentKey.value = null;
      clipTitle = c.title;
      if (local != null) {
        await player.setAudioSource(AudioSource.file(local, tag: item));
      } else {
        try {
          await player.setAudioSource(AudioSource.uri(Uri.parse(rec.https), tag: item));
        } catch (_) {
          await player.setAudioSource(AudioSource.uri(Uri.parse(rec.http), tag: item));
        }
      }
      await player.setSpeed(speed);
      player.play();
      ok = true;
      if (local == null) _offerDownload(c.title, () => AzkarAudio.download(rec).then((_) => notifyListeners()));
    } catch (e) {
      clipTitle = null;
      error = tr('تعذّر تشغيل التسجيل. تحقق من الاتصال.');
      debugPrint('azkar play failed: $e');
    }
    loading = false;
    notifyListeners();
    return ok;
  }

  /// Plays a bundled adhan voice in the sound settings: the two takbirs only, or all of it.
  Future<void> playAdhanPreview(AdhanVoice v, {required bool takbir}) async {
    final item = MediaItem(id: 'adhan/${v.id}/${takbir ? 't' : 'f'}', title: tr('الأذان'), artist: tr(v.name), album: tr('مصحف يقين'));
    surah = null;
    timings = [];
    stopAfterAyah = null;
    currentKey.value = null;
    clipTitle = tr('الأذان · {0}', [tr(v.name)]);
    final src = AudioSource.asset('assets/adhan/${v.id}.mp3', tag: item);
    await player.setAudioSource(takbir ? ClippingAudioSource(child: src, end: Duration(milliseconds: (v.takbirEnd * 1000).round()), tag: item) : src);
    await player.setSpeed(1);
    player.play();
    notifyListeners();
  }

  bool _asking = false;

  /// First time: asks; the answer becomes the «تحميل التسجيلات عند تشغيلها» setting.
  Future<void> _offerDownload(String label, Future<void> Function() download) async {
    if (kIsWeb || app == null || _asking) return;
    var v = app!.autoDownloadAudio;
    if (v == null) {
      _asking = true;
      v = await askDownload?.call(label);
      _asking = false;
      if (v == null) return;
      app!.setAutoDownloadAudio(v);
    }
    if (v) download().ignore();
  }

  Future<void> playAyah(Ayah a, {int repeat = 1}) => playSurah(a.surah, onlyAyah: a.number, repeat: repeat);
  Future<void> playFrom(Ayah a) => playSurah(a.surah, fromAyah: a.number);

  Future<void> _seekAyah(int ayah) async {
    currentAyah = ayah;
    final t = timings.where((x) => x.ayah == ayah);
    await player.seek(t.isNotEmpty ? t.first.from : Duration.zero);
    currentKey.value = surah == null ? null : '$surah:$ayah';
    notifyListeners();
  }

  void _onPosition(Duration pos) {
    if (timings.isEmpty || surah == null) return;
    final cur = timings.where((t) => t.ayah == currentAyah);
    if (cur.isNotEmpty && pos >= cur.first.to - const Duration(milliseconds: 60)) {
      if (_repeatLeft > 0) {
        _repeatLeft--;
        player.seek(cur.first.from);
        return;
      }
      if (stopAfterAyah == currentAyah) {
        player.pause();
        stopAfterAyah = null;
        _repeatLeft = 0;
        return;
      }
    }
    for (final t in timings) {
      if (pos >= t.from && pos < t.to) {
        if (t.ayah != currentAyah) {
          currentAyah = t.ayah;
          _repeatLeft = repeatEach - 1;
          currentKey.value = '$surah:${t.ayah}';
          notifyListeners();
        }
        break;
      }
    }
  }

  void _onCompleted() {
    if (clipTitle != null) {
      clipTitle = null;
      notifyListeners();
      return;
    }
    // Continue with the next surah.
    if (surah != null && surah! < 114 && stopAfterAyah == null) {
      var n = surah! + 1;
      while (n < 114 && !reciter.has(n)) {
        n++;
      }
      playSurah(n);
    } else {
      currentKey.value = null;
    }
  }

  void toggle() => player.playing ? player.pause() : player.play();

  Future<void> next() async {
    if (surah == null) return;
    if (currentAyah < Quran.I.surah(surah!).verses) {
      await _seekAyah(currentAyah + 1);
    } else if (surah! < 114) {
      await playSurah(surah! + 1);
    }
  }

  Future<void> prev() async {
    if (surah == null) return;
    if (currentAyah > 1) {
      await _seekAyah(currentAyah - 1);
    } else if (surah! > 1) {
      await playSurah(surah! - 1, fromAyah: Quran.I.surah(surah! - 1).verses);
    }
  }

  Future<void> cycleSpeed() async {
    const s = [1.0, 1.25, 1.5, 0.75];
    speed = s[(s.indexOf(speed) + 1) % s.length];
    await player.setSpeed(speed);
    notifyListeners();
  }

  void cycleRepeat() {
    repeatEach = repeatEach >= 5 ? 1 : (repeatEach == 1 ? 3 : repeatEach + 2);
    _repeatLeft = repeatEach - 1;
    notifyListeners();
  }

  Future<void> stop() async {
    await player.stop();
    surah = null;
    clipTitle = null;
    currentKey.value = null;
    notifyListeners();
  }

  // ------------------------------------------------------------- downloads

  Future<List<Map<String, dynamic>>> _chapterFiles(int rid) async {
    final r = await getOk('$_api/chapter_recitations/$rid');
    final files = (jsonDecode(utf8.decode(r.bodyBytes))['audio_files'] as List).cast<Map<String, dynamic>>();
    final total = files.fold<int>(0, (a, f) => a + ((f['file_size'] as num?)?.round() ?? 0));
    if (total > 0) {
      reciterSizes[rid] = total;
      prefs.setString('reciterSizes', jsonEncode(reciterSizes.map((k, v) => MapEntry('$k', v))));
      notifyListeners();
    }
    return files;
  }

  Future<void> fetchSize(int rid) async {
    if (reciterSizes.containsKey(rid) || (byId(rid)?.isMp3Quran ?? false)) return;
    try {
      await _chapterFiles(rid);
    } catch (_) {}
  }

  Future<int> downloadedCount(int rid) => Files.count('audio/$rid', '.mp3');

  Future<void> downloadReciter(int rid, {List<int>? chapters}) async {
    if (kIsWeb) return;
    final d = downloads[rid] ??= ReciterDownload();
    if (d.running) return;
    d
      ..running = true
      ..cancel = false
      ..error = null;
    final rc = byId(rid);
    final list = chapters ?? [for (var i = 1; i <= 114; i++) if (rc == null || rc.has(i)) i];
    d.total = list.length;
    d.done = 0;
    notifyListeners();
    try {
      for (final ch in list) {
        if (d.cancel) break;
        if (!await isDownloaded(rid, ch)) {
          final (url, _, _) = await _chapter(rid, ch);
          final bytes = (await getOk(url, timeout: const Duration(minutes: 5))).bodyBytes;
          final f = await Files.file(_audioRel(rid, ch));
          await f!.writeAsBytes(bytes);
        }
        d.done++;
        notifyListeners();
      }
    } catch (e) {
      d.error = tr('توقف التحميل');
    }
    d.running = false;
    notifyListeners();
  }

  void cancelDownload(int rid) => downloads[rid]?.cancel = true;

  Future<void> deleteReciter(int rid) async {
    await Files.clear('audio/$rid');
    downloads.remove(rid);
    notifyListeners();
  }
}
