import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/mutashabihat.dart';
import '../data/quran.dart';
import '../l10n/tr.dart';
import '../services/mutashabih.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'shell.dart';

String _ref(Ayah a) => tr('{0} {1}', [Quran.I.surah(a.surah).name, ar(a.number)]);

/// «المتشابهات»: the similar ayat of the Quran, surah by surah, each group with
/// its «ضابط» from الموسوعة القرآنية and the ayat side by side.
class MutashabihatScreen extends StatefulWidget {
  const MutashabihatScreen({super.key, this.surah, this.only, this.title});
  final int? surah;

  /// Just these groups (the similar ayat of one ayah), titled [title].
  final List<MGroup>? only;
  final String? title;
  @override
  State<MutashabihatScreen> createState() => _MutashabihatScreenState();
}

class _MutashabihatScreenState extends State<MutashabihatScreen> {
  String _q = '';
  int? _surah;

  @override
  void initState() {
    super.initState();
    _surah = widget.surah;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: FutureBuilder<Mutashabihat>(
        future: Mutashabihat.load(),
        builder: (context, snap) {
          final m = snap.data;
          final q = normalizeArabic(_q);
          final list = m == null
              ? const <MGroup>[]
              : [
                  for (final g in widget.only ?? m.groups)
                    if ((_surah == null || g.ayat.any((a) => a.surah == _surah)) &&
                        (q.isEmpty || normalizeArabic(g.note).contains(q) || g.ayat.any((a) => a.norm.contains(q) || normalizeArabic(Quran.I.surah(a.surah).nameAr).contains(q))))
                      g,
                ];
          return CustomScrollView(slivers: [
            const SliverToBoxAdapter(child: BackHeader(title: '')),
            SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title ?? tr('المتشابهات'), style: amiri(30, color: t.ink, height: 1.3)),
                const SizedBox(height: 4),
                Text(tr('الآيات المتشابهة في اللفظ، ولكلِّ مجموعة ضابطٌ يفرّق بينها'), style: sans(13, color: t.muted, height: 1.6)),
                const SizedBox(height: 14),
                Container(
                  height: 42,
                  decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(12)),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    style: sans(14, color: t.ink),
                    decoration: InputDecoration(
                      hintText: tr('ابحث بكلمة أو باسم سورة'),
                      hintStyle: sans(14, color: t.muted),
                      prefixIcon: Icon(Icons.search, size: 20, color: t.muted),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (widget.only == null)
                SizedBox(
                  height: 36,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: SkChip(tr('كل السور'), selected: _surah == null, onTap: () => setState(() => _surah = null))),
                    for (final s in Quran.I.surahs)
                      if (m != null && m.groups.any((g) => g.ayat.any((a) => a.surah == s.n)))
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: SkChip(s.name, selected: _surah == s.n, onTap: () => setState(() => _surah = s.n)),
                        ),
                  ]),
                ),
                const SizedBox(height: 10),
                if (m != null) Text(tr('{0} مجموعة', [ar(list.length)]), style: sans(12, color: t.faint)),
                const SizedBox(height: 6),
              ]),
            ),
            if (m == null)
              const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
            else
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (_, i) => _GroupTile(list[i]),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(0, 18, 0, 30 + MediaQuery.paddingOf(context).bottom),
                child: Text(tr('المصدر: الموسوعة القرآنية quranpedia.net'), textAlign: TextAlign.center, style: sans(11, color: t.faint)),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile(this.g);
  final MGroup g;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MGroupScreen(g))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(g.note.split('\n').first, maxLines: 2, overflow: TextOverflow.ellipsis, style: sans(14, w: FontWeight.w600, color: t.ink, height: 1.6)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final a in g.ayat)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(9)),
                child: Text(_ref(a), style: sans(11, color: t.gold)),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// One group: the «ضابط», then each ayah with the words that differ from the
/// others coloured, inside the stretch they share.
class MGroupScreen extends StatelessWidget {
  const MGroupScreen(this.g, {super.key});
  final MGroup g;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final marks = groupDiff([for (final a in g.ayat) a.text.split(' ')]);
    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: EdgeInsets.only(bottom: 30 + MediaQuery.paddingOf(context).bottom), children: [
        const BackHeader(title: ''),
        Text(tr('الضابط'), style: sans(12, w: FontWeight.w700, color: t.gold)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(16)),
          child: SelectableText(g.note, style: sans(15, color: t.ink, height: 1.9)),
        ),
        const SizedBox(height: 18),
        Text(g.ayat.length == 1 ? tr('الآية') : tr('الآيات ({0})', [ar(g.ayat.length)]), style: sans(12, w: FontWeight.w700, color: t.muted)),
        const SizedBox(height: 8),
        for (final (i, a) in g.ayat.indexed)
          GestureDetector(
            onTap: () => context.read<ShellController>().openPage(context, a.page, ayahId: a.id),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text(_ref(a), style: sans(12, w: FontWeight.w700, color: t.gold)),
                  const Spacer(),
                  Text(tr('ص {0}', [ar(a.page)]), style: sans(11, color: t.muted)),
                  const SizedBox(width: 4),
                  Icon(Icons.open_in_new_rounded, size: 14, color: t.muted),
                ]),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text.rich(
                    TextSpan(children: [
                      for (final (k, w) in a.text.split(' ').indexed)
                        TextSpan(
                          text: '$w ',
                          style: TextStyle(
                            color: switch (marks[i][k]) { WordMark.outside => t.muted, WordMark.differs => t.accent, WordMark.shared => t.ink },
                            fontWeight: marks[i][k] == WordMark.differs ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                    ]),
                    style: TextStyle(fontFamily: kAmiriQuran, fontSize: 20, height: 2.1, color: t.ink),
                  ),
                ),
              ]),
            ),
          ),
        if (g.ayat.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(tr('بالأسود ما تشترك فيه الآيات، وبلون مميَّز ما تختلف فيه. اضغط الآية لفتحها في المصحف.'), style: sans(12, color: t.faint, height: 1.6)),
          ),
      ]),
    );
  }
}
