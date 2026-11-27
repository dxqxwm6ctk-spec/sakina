import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../services/tafsir.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'shell.dart';
import '../l10n/tr.dart';

enum SearchMode { ayat, surahs, tafsir, root }

/// «البحث» (screen 06): offline search over the bundled Mushaf text.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ctrl = TextEditingController();
  SearchMode mode = SearchMode.ayat;
  List<Ayah> ayat = [];
  List<Surah> surahs = [];
  List<(Ayah, String)> tafsir = [];
  bool busy = false;
  Timer? _debounce;

  static final Map<int, List<String>> _wordNorm = {};
  static List<String> _words(Ayah a) => _wordNorm[a.id] ??= a.text.split(RegExp(r'[\s ]+')).map(normalizeArabic).toList();

  @override
  void dispose() {
    _debounce?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _run);
  }

  Future<void> _run() async {
    final q = normalizeArabic(ctrl.text);
    if (q.isEmpty) {
      setState(() {
        ayat = [];
        surahs = [];
        tafsir = [];
      });
      return;
    }
    switch (mode) {
      case SearchMode.ayat:
        final res = <Ayah>[];
        for (final a in Quran.I.ayat) {
          if (a.norm.contains(q) || _words(a).join(' ').contains(q)) res.add(a);
          if (res.length >= 300) break;
        }
        setState(() => ayat = res);
      case SearchMode.root:
        final re = rootPattern(q);
        final res = <Ayah>[];
        for (final a in Quran.I.ayat) {
          if (_words(a).any(re.hasMatch) || a.norm.split(' ').any(re.hasMatch)) res.add(a);
          if (res.length >= 300) break;
        }
        setState(() => ayat = res);
      case SearchMode.surahs:
        setState(() => surahs = Quran.I.surahs.where((s) => normalizeArabic(s.name).contains(q) || s.en.toLowerCase().contains(ctrl.text.toLowerCase())).toList());
      case SearchMode.tafsir:
        setState(() => busy = true);
        final r = await TafsirService.I.search(16, ctrl.text);
        if (mounted) {
          setState(() {
            tafsir = r;
            busy = false;
          });
        }
    }
  }

  bool _hit(String w, String q) => mode == SearchMode.root ? rootPattern(q).hasMatch(w) : (!q.contains(' ') && w.contains(q));

  Widget _ayahText(Ayah a, Sk t) {
    final q = normalizeArabic(ctrl.text);
    final words = a.text.split(RegExp(r'[\s ]+'));
    final norms = _words(a);
    return Text.rich(
      TextSpan(children: [
        for (var i = 0; i < words.length; i++) ...[
          if (i > 0) const TextSpan(text: ' '),
          TextSpan(
            text: words[i],
            style: q.isNotEmpty && i < norms.length && _hit(norms[i], q) ? TextStyle(color: t.accent, backgroundColor: t.hl) : null,
          ),
        ],
      ]),
      style: quranText(20, color: t.ink, height: 1.9),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final shell = context.read<ShellController>();
    final q = normalizeArabic(ctrl.text);
    final label = switch (mode) {
      SearchMode.root when q.isNotEmpty => tr('نتائج مطابقة لجذر «{0}» · {1}', [q.replaceAll(' ', '').split('').join(' '), ar(ayat.length)]),
      SearchMode.ayat when q.isNotEmpty => tr('{0}{1} آية', [ar(ayat.length), ayat.length >= 300 ? '+' : '']),
      SearchMode.surahs when q.isNotEmpty => tr('{0} سورة', [ar(surahs.length)]),
      SearchMode.tafsir when q.isNotEmpty => busy ? tr('يبحث…') : tr('{0} نتيجة في التفسير الميسّر المحمّل', [ar(tafsir.length)]),
      _ => tr('ابحث بكلمة من الآية، أو باسم سورة، أو بجذر ثلاثي'),
    };

    final Widget results = switch (mode) {
      SearchMode.ayat || SearchMode.root => ListView.builder(
          itemCount: ayat.length,
          itemBuilder: (_, i) {
            final a = ayat[i];
            return InkWell(
              onTap: () => shell.openPage(context, a.page, ayahId: a.id),
              child: Container(
                padding: const EdgeInsets.only(top: 6, bottom: 14),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _ayahText(a, t),
                  const SizedBox(height: 6),
                  Row(children: [
                    Text('${Quran.I.surah(a.surah).name} · ${ar(a.number)}', style: sans(12, color: t.faint)),
                    const Spacer(),
                    Text(tr('ص {0}', [ar(a.page)]), style: sans(12, color: t.faint)),
                  ]),
                ]),
              ),
            );
          },
        ),
      SearchMode.surahs => ListView.builder(
          itemCount: surahs.length,
          itemBuilder: (_, i) {
            final s = surahs[i];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: DiamondNumber(ar(s.n)),
              title: Text(s.name, style: amiri(20, color: t.ink)),
              subtitle: Text(tr('{0} · {1} آية', [s.typeLabel, ar(s.verses)]), style: sans(11, color: t.faint)),
              trailing: Text(tr('ص {0}', [ar(s.page)]), style: sans(12, color: t.muted)),
              onTap: () => shell.openPage(context, s.page),
            );
          },
        ),
      SearchMode.tafsir => ListView.builder(
          itemCount: tafsir.length,
          itemBuilder: (_, i) {
            final (a, text) = tafsir[i];
            return InkWell(
              onTap: () => shell.openPage(context, a.page, ayahId: a.id),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${Quran.I.surah(a.surah).name} · ${ar(a.number)}', style: sans(12, color: t.gold, w: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: sans(14, color: t.body, height: 1.8)),
                ]),
              ),
            );
          },
        ),
    };

    return SkScaffold(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.muted, width: 1.5))),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    autofocus: true,
                    onChanged: _changed,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _run(),
                    cursorColor: t.accent,
                    style: sans(16, color: t.ink),
                    decoration: InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: tr('رحمة'), hintStyle: sans(16, color: t.faint)),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(onTap: () => Navigator.maybePop(context), child: Text(tr('إلغاء'), style: sans(14, color: t.accent))),
        ]),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (m, l) in [(SearchMode.ayat, tr('الآيات')), (SearchMode.surahs, tr('السور')), (SearchMode.tafsir, tr('التفسير')), (SearchMode.root, tr('مطابقة الجذر'))]) ...[
              SkChip(l, selected: mode == m, onTap: () {
                setState(() => mode = m);
                _run();
              }),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        const SizedBox(height: 16),
        Text(label, style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        Expanded(child: results),
      ]),
    );
  }
}
