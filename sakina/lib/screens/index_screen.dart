import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'search_screen.dart';
import 'shell.dart';

/// «الفهرس» (screens 03, 13, A3): surahs, juz and hizb.
class IndexScreen extends StatefulWidget {
  const IndexScreen({super.key});
  @override
  State<IndexScreen> createState() => _IndexScreenState();
}

class _IndexScreenState extends State<IndexScreen> {
  int tab = 0;

  void _open(int page, {int? ayahId}) => context.read<ShellController>().openPage(context, page, ayahId: ayahId);

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final material = context.isMaterial;
    final q = Quran.I;
    final current = context.select<AppState, int>((a) => a.page);
    final curSurah = q.surahOfPage(current).n;
    final pad = EdgeInsets.fromLTRB(material ? 16 : 22, 0, material ? 16 : 22, 100);

    Widget row({required String n, required String title, required String meta, required String page, required VoidCallback onTap, bool on = false}) =>
        InkWell(
          onTap: onTap,
          child: Container(
            height: material ? 64 : 62,
            decoration: material ? null : BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
            child: Row(children: [
              DiamondNumber(n),
              const SizedBox(width: 16),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: amiri(tab == 0 ? 20 : 19, color: on ? t.accent : t.ink, height: 1.35)),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(material ? 12 : 11, color: t.faint)),
                ]),
              ),
              Text('ص $page', style: sans(12, color: t.muted)),
            ]),
          ),
        );

    final list = switch (tab) {
      0 => ListView.builder(
          padding: pad,
          itemCount: 114,
          itemBuilder: (_, i) {
            final s = q.surahs[i];
            return row(n: ar(s.n), title: s.name, meta: '${s.typeLabel} · ${ar(s.verses)} آية', page: ar(s.page), on: s.n == curSurah, onTap: () => _open(s.page));
          },
        ),
      1 => ListView.builder(
          padding: pad,
          itemCount: 30,
          itemBuilder: (_, i) {
            final a = q.byId(q.juzStart[i]);
            return row(
              n: ar(i + 1),
              title: juzNames[i],
              meta: 'يبدأ من ${q.surah(a.surah).name} ${ar(a.number)}',
              page: ar(a.page),
              on: q.juzOfPage(current) == i + 1,
              onTap: () => _open(a.page, ayahId: a.id),
            );
          },
        ),
      _ => ListView.builder(
          padding: pad,
          itemCount: 60,
          itemBuilder: (_, i) {
            final a = q.byId(q.rubStart[i * 4]);
            final quarters = [for (var r = 1; r < 4; r++) q.byId(q.rubStart[i * 4 + r])];
            return row(
              n: ar(i + 1),
              title: 'الحزب ${ar(i + 1)}',
              meta: '${q.surah(a.surah).name} ${ar(a.number)} · الأرباع: ${quarters.map((x) => 'ص ${ar(x.page)}').join('، ')}',
              page: ar(a.page),
              on: q.hizbOfPage(current) == i + 1,
              onTap: () => _open(a.page, ayahId: a.id),
            );
          },
        ),
    };

    void search() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()));

    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(material ? 16 : 22, material ? 8 : 18, material ? 16 : 22, material ? 0 : 14),
          child: material
              ? Column(children: [
                  GestureDetector(
                    onTap: search,
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(28)),
                      child: Row(children: [
                        Icon(Icons.search_rounded, color: t.body2, size: 20),
                        const SizedBox(width: 14),
                        Text('ابحث في السور والآيات', style: sans(15, color: t.muted)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  UnderlineTabs(labels: const ['السور', 'الأجزاء', 'الأحزاب'], index: tab, onChanged: (i) => setState(() => tab = i)),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  PageTitle('الفهرس', action: 'بحث', onAction: search),
                  const SizedBox(height: 16),
                  Segmented<int>(height: 36, options: const [(0, 'السور'), (1, 'الأجزاء'), (2, 'الأحزاب')], value: tab, onChanged: (i) => setState(() => tab = i)),
                ]),
        ),
        Expanded(child: list),
      ]),
    );
  }
}
