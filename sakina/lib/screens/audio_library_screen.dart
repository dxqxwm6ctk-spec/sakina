import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../l10n/tr.dart';
import '../services/audio.dart';
import '../services/reciter_photos.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import 'listen_screen.dart';
import 'mushaf/mushaf_overlay.dart';

const _gold = Color(0xFFE2B33C);

Color _ink(BuildContext c) => c.sk.dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
Color _card(BuildContext c) => c.sk.dark ? const Color(0xFF1C1C1E) : Colors.white;

/// Imams of the Masjid al-Haram (matched in Arabic names).
const _haram = ['السديس', 'الشريم', 'المعيقلي', 'الدوسري', 'بليلة', 'الجهني', 'غزاوي', 'الحرم', 'تراويح', 'الخياط', 'السبيل', 'الكلباني', 'الحذيفي'];
const _suggested = ['العفاسي', 'الحصري', 'المنشاوي', 'عبد الباسط', 'عبدالباسط', 'المعيقلي', 'الدوسري', 'السديس', 'القطامي', 'الفار', 'صوفي', 'الطنيجي'];

bool _has(Reciter r, List<String> words) => words.any((w) => r.nameAr.contains(w));

/// «المكتبة الصوتية»: reciters grouped (favourites, recent, suggested, murattal, mujawwad,
/// hadr, al-Haram, teaching, translated), each group showing three and «+N آخرين».
class AudioLibraryScreen extends StatefulWidget {
  const AudioLibraryScreen({super.key});
  @override
  State<AudioLibraryScreen> createState() => _AudioLibraryScreenState();
}

class _AudioLibraryScreenState extends State<AudioLibraryScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioService>();
    final app = context.watch<AppState>();
    final ink = _ink(context);
    final all = audio.reciters;
    Reciter? byId(int id) => all.where((r) => r.id == id).firstOrNull;
    final translated = all.where((r) => r.nameAr.contains('مترجم')).toList();
    final plain = all.where((r) => !r.nameAr.contains('مترجم')).toList();
    final sections = <(String, List<Reciter>)>[
      (tr('القرّاء المفضّلون لديّ'), [for (final id in app.favReciters) ?byId(id)]),
      (tr('استمعت مؤخراً'), [for (final id in app.recentReciters) ?byId(id)]),
      (tr('تلاوات مقترحة'), [for (final w in _suggested) ?plain.where((r) => r.nameAr.contains(w) && r.style == 'مرتّل').firstOrNull].fold<List<Reciter>>([], (a, r) => a.contains(r) ? a : [...a, r])),
      (tr('تلاوات مرتلة'), plain.where((r) => r.style == 'مرتّل' && !_has(r, const ['تراويح'])).toList()),
      (tr('تلاوات مجودة'), plain.where((r) => r.style == 'مجوّد').toList()),
      (tr('تلاوات الحدر'), plain.where((r) => r.style == 'حدر').toList()),
      (tr('تلاوات الحرم المكي'), plain.where((r) => _has(r, _haram)).toList()),
      (tr('تلاوات تعليمية'), plain.where((r) => r.style == 'معلّم').toList()),
      (tr('تلاوات مترجمة'), translated),
      (tr('روايات أخرى'), plain.where((r) => r.riwaya != 'حفص' && !r.riwaya.startsWith('حفص')).toList()),
    ];
    final q = query.trim().toLowerCase();
    final nq = normalizeArabic(query);
    final results = q.isEmpty
        ? const <Reciter>[]
        : all.where((r) => (nq.isNotEmpty && normalizeArabic(r.nameAr).contains(nq)) || (r.nameEn ?? '').toLowerCase().contains(q)).toList();

    return Scaffold(
      backgroundColor: context.sk.dark ? Colors.black : const Color(0xFFF2F2F7),
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          Row(children: [
            GlassBox(
              radius: 26,
              child: IconButton(
                tooltip: tr('رجوع'),
                onPressed: () => Navigator.maybePop(context),
                icon: Icon(Icons.arrow_back_rounded, color: glassInk(context)),
              ),
            ),
            const Spacer(),
            if (audio.surah != null)
              GlassBox(
                radius: 26,
                child: IconButton(
                  tooltip: tr('يُتلى الآن'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ListenScreen())),
                  icon: const Icon(Icons.graphic_eq_rounded, color: _gold),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          Text(tr('المكتبة الصوتية'), style: sans(34, w: FontWeight.w700, color: ink, height: 1.2)),
          const SizedBox(height: 14),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: _card(context), borderRadius: BorderRadius.circular(26)),
            child: Row(children: [
              Icon(Icons.search_rounded, color: ink.withValues(alpha: .5)),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => query = v),
                  style: sans(17, color: ink),
                  cursorColor: _gold,
                  decoration: InputDecoration(border: InputBorder.none, hintText: tr('ابحث في المكتبة الصوتية'), hintStyle: sans(17, color: ink.withValues(alpha: .4))),
                ),
              ),
            ]),
          ),
          if (q.isNotEmpty) ...[
            const SizedBox(height: 20),
            if (results.isEmpty)
              Center(child: Padding(padding: const EdgeInsets.all(30), child: Text(tr('لا نتائج'), style: sans(16, color: ink.withValues(alpha: .5)))))
            else
              _Group(reciters: results, max: results.length),
          ] else
            for (final (title, list) in sections)
              if (list.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 28, 6, 12),
                  child: Text(title, style: sans(20, w: FontWeight.w700, color: ink)),
                ),
                _Group(reciters: list, title: title),
              ],
        ]),
      ),
    );
  }
}

/// A card with up to [max] reciter rows and a «+N آخرين» row with stacked photos.
class _Group extends StatelessWidget {
  const _Group({required this.reciters, this.title, this.max = 3});
  final List<Reciter> reciters;
  final String? title;
  final int max;
  @override
  Widget build(BuildContext context) {
    final ink = _ink(context);
    final shown = reciters.take(max).toList();
    final rest = reciters.skip(max).toList();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _card(context), borderRadius: BorderRadius.circular(30)),
      child: Column(children: [
        for (final (i, r) in shown.indexed) ...[
          if (i > 0) Divider(height: 1, indent: 20, endIndent: 96, color: ink.withValues(alpha: .1)),
          _Row(reciter: r),
        ],
        if (rest.isNotEmpty) ...[
          Divider(height: 1, indent: 20, endIndent: 96, color: ink.withValues(alpha: .1)),
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _AllScreen(title: title ?? '', reciters: reciters))),
            child: SizedBox(
              height: 66,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(
                  width: 34.0 + 22 * (rest.length.clamp(1, 3) - 1),
                  height: 40,
                  child: Stack(children: [
                    for (final (i, r) in rest.take(3).indexed)
                      PositionedDirectional(start: i * 22.0, child: ReciterPhoto(reciter: r, size: 40, border: true)),
                  ]),
                ),
                const SizedBox(width: 10),
                Text(tr('+{0} آخرين', [ar(rest.length)]), style: sans(17, color: ink.withValues(alpha: .55))),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.reciter});
  final Reciter reciter;
  @override
  Widget build(BuildContext context) {
    final ink = _ink(context);
    final r = reciter;
    final sub = [if (r.style != 'مرتّل') tr(r.style), if (r.riwaya != 'حفص') tr(r.riwaya), if (r.surahs != null) tr('{0} سورة', [ar(r.total)])].join(' · ');
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReciterPage(reciter: r))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          ReciterPhoto(reciter: r, size: 60),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(18, w: FontWeight.w600, color: ink)),
              if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(13, color: ink.withValues(alpha: .5))),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: ink.withValues(alpha: .35)),
        ]),
      ),
    );
  }
}

class _AllScreen extends StatelessWidget {
  const _AllScreen({required this.title, required this.reciters});
  final String title;
  final List<Reciter> reciters;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.sk.dark ? Colors.black : const Color(0xFFF2F2F7),
        appBar: AppBar(backgroundColor: Colors.transparent, title: Text(title, style: sans(19, w: FontWeight.w700, color: _gold))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [_Group(reciters: reciters, max: reciters.length)]),
      );
}

/// Round reciter photo (Quran.com portrait when known), initial letter otherwise.
class ReciterPhoto extends StatelessWidget {
  const ReciterPhoto({super.key, required this.reciter, this.size = 56, this.border = false});
  final Reciter reciter;
  final double size;
  final bool border;
  @override
  Widget build(BuildContext context) {
    final url = ReciterPhotos.urlFor(reciter);
    final words = reciter.name.split(' ').where((w) => w.isNotEmpty).toList();
    final key = words.isEmpty ? '' : (words.length > 2 && words.first == 'عبد' ? words[2] : words.last);
    final initial = key.isEmpty ? '' : (key.startsWith('ال') && key.length > 2 ? key.substring(2) : key).characters.first;
    final fallback = Container(
      color: _gold.withValues(alpha: .18),
      alignment: Alignment.center,
      child: Text(initial, style: sans(size * .38, w: FontWeight.w700, color: _gold)),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, border: border ? Border.all(color: _card(context), width: 2) : null),
      child: ClipOval(
        child: url == null
            ? fallback
            : FutureBuilder<File>(
                future: ReciterPhotos.file(url),
                builder: (_, s) => s.hasData ? Image.file(s.data!, fit: BoxFit.cover, alignment: const Alignment(0, -.4), errorBuilder: (_, _, _) => fallback) : fallback,
              ),
      ),
    );
  }
}

/// A reciter: photo, name, favourite, and the surahs to play.
class ReciterPage extends StatelessWidget {
  const ReciterPage({super.key, required this.reciter});
  final Reciter reciter;
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final audio = context.read<AudioService>();
    final ink = _ink(context);
    final r = reciter;
    final fav = app.favReciters.contains(r.id);
    final surahs = [for (final s in Quran.I.surahs) if (r.has(s.n)) s];
    void play(int ch) {
      HapticFeedback.selectionClick();
      app.setReciter(r.id, r.name);
      audio.playSurah(ch);
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ListenScreen()));
    }

    return Scaffold(
      backgroundColor: context.sk.dark ? Colors.black : const Color(0xFFF2F2F7),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: fav ? tr('إزالة من المفضلة') : tr('إضافة إلى المفضلة'),
            onPressed: () => app.toggleFavReciter(r.id),
            icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: fav ? const Color(0xFFE5675F) : ink),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        Center(child: ReciterPhoto(reciter: r, size: 120)),
        const SizedBox(height: 14),
        Text(r.name, textAlign: TextAlign.center, style: sans(24, w: FontWeight.w700, color: ink)),
        Text('${tr(r.style)} · ${tr(r.riwaya)} · ${tr('{0} سورة', [ar(surahs.length)])}', textAlign: TextAlign.center, style: sans(14, color: ink.withValues(alpha: .55))),
        const SizedBox(height: 18),
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: surahs.isEmpty ? null : () => play(surahs.first.n),
            style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: const Color(0xFF1A1407), shape: const StadiumBorder()),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(tr('تشغيل'), style: sans(18, w: FontWeight.w700, color: const Color(0xFF1A1407))),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: _card(context), borderRadius: BorderRadius.circular(28)),
          child: Column(children: [
            for (final (i, s) in surahs.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 20, endIndent: 20, color: ink.withValues(alpha: .08)),
              ListTile(
                onTap: () => play(s.n),
                leading: SizedBox(width: 34, child: Center(child: Text(ar(s.n), style: sans(15, w: FontWeight.w600, color: _gold)))),
                title: Text(s.name, style: sans(17, w: FontWeight.w600, color: ink)),
                subtitle: Text(tr('{0} · {1} آية', [s.meccan ? tr('مكيّة') : tr('مدنيّة'), ar(s.verses)]), style: sans(13, color: ink.withValues(alpha: .5))),
                trailing: FutureBuilder<bool>(
                  future: audio.isDownloaded(r.id, s.n),
                  builder: (_, d) => Icon(d.data == true ? Icons.download_done_rounded : Icons.play_circle_outline_rounded, color: d.data == true ? _gold : ink.withValues(alpha: .4)),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
