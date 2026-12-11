import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'search_screen.dart';
import 'shell.dart';
import 'mushaf/ayah_sheet.dart';
import 'mushaf/editions_sheet.dart';
import 'mushaf/ink_layer.dart' show PageInk;
import '../l10n/tr.dart';

/// Android keeps the original index (surahs, juz, hizb).
class _LegacyIndex extends StatefulWidget {
  const _LegacyIndex();
  @override
  State<_LegacyIndex> createState() => _IndexScreenState();
}

class _IndexScreenState extends State<_LegacyIndex> {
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

    Widget row({required String n, required String title, required String meta, required String page, required VoidCallback onTap, bool on = false}) => InkWell(
      onTap: onTap,
      child: Container(
        height: material ? 64 : 62,
        decoration: material
            ? null
            : BoxDecoration(
                border: Border(bottom: BorderSide(color: t.lineSoft)),
              ),
        child: Row(
          children: [
            DiamondNumber(n),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: amiri(tab == 0 ? 20 : 19, color: on ? t.accent : t.ink, height: 1.35),
                  ),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(material ? 12 : 11, color: t.faint),
                  ),
                ],
              ),
            ),
            Text(tr('ص {0}', [page]), style: sans(12, color: t.muted)),
          ],
        ),
      ),
    );

    final list = switch (tab) {
      0 => ListView.builder(
        padding: pad,
        itemCount: 114,
        itemBuilder: (_, i) {
          final s = q.surahs[i];
          return row(
            n: ar(s.n),
            title: s.name,
            meta: tr('{0} · {1} آية', [s.typeLabel, ar(s.verses)]),
            page: ar(s.page),
            on: s.n == curSurah,
            onTap: () => _open(s.page),
          );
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
            meta: tr('يبدأ من {0} {1}', [q.surah(a.surah).name, ar(a.number)]),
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
            title: tr('الحزب {0}', [ar(i + 1)]),
            meta: tr('{0} {1} · الأرباع: {2}', [q.surah(a.surah).name, ar(a.number), quarters.map((x) => tr('ص {0}', [ar(x.page)])).join(tr('، '))]),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(material ? 16 : 22, material ? 8 : 18, material ? 16 : 22, material ? 0 : 14),
            child: material
                ? Column(
                    children: [
                      GestureDetector(
                        onTap: search,
                        child: Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(28)),
                          child: Row(
                            children: [
                              Icon(Icons.search_rounded, color: t.body2, size: 20),
                              const SizedBox(width: 14),
                              Text(tr('ابحث في السور والآيات'), style: sans(15, color: t.muted)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      UnderlineTabs(labels: [tr('السور'), tr('الأجزاء'), tr('الأحزاب')], index: tab, onChanged: (i) => setState(() => tab = i)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PageTitle(tr('الفهرس'), action: tr('بحث'), onAction: search),
                      const SizedBox(height: 16),
                      Segmented<int>(
                        height: 36,
                        options: [(0, tr('السور')), (1, tr('الأجزاء')), (2, tr('الأحزاب'))],
                        value: tab,
                        onChanged: (i) => setState(() => tab = i),
                      ),
                    ],
                  ),
          ),
          Expanded(child: list),
        ],
      ),
    );
  }
}

// ============================================================ «فهرس» (iOS)

const _gold = Color(0xFFE2B33C);

/// «فهرس»: surah list by juz, the juz in hizb quarters, notes and bookmarks.
class IndexScreen extends StatefulWidget {
  const IndexScreen({super.key});
  @override
  State<IndexScreen> createState() => _NewIndexState();
}

class _NewIndexState extends State<IndexScreen> {
  int tab = 0;
  String query = '';
  bool byPage = false; // notes/bookmarks sort
  bool editing = false;
  int? colorFilter;
  final _currentJuzKey = GlobalKey();
  final _juzScroll = ScrollController();

  void _open(int page, {int? ayahId}) => context.read<ShellController>().openPage(context, page, ayahId: ayahId);

  void _setTab(int i) {
    setState(() => tab = i);
    if (i == 1) {
      // Jump near the current juz (rows are lazily built), then align its header exactly.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final j = Quran.I.juzOfPage(context.read<AppState>().page);
        if (_juzScroll.hasClients) _juzScroll.jumpTo(((j - 1) * 960.0).clamp(0, _juzScroll.position.maxScrollExtent));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final c = _currentJuzKey.currentContext;
          if (c != null) Scrollable.ensureVisible(c, alignment: .02);
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (context.isMaterial) return const _LegacyIndex();
    final t = context.sk;
    final ink = t.dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
    final bg = t.dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
    final edition = context.select<AppState, int>((a) => a.edition);
    final tabs = [
      (Icons.format_list_bulleted_rounded, tr('قائمة السور')),
      (Icons.apps_rounded, tr('الأجزاء')),
      (Icons.edit_note_rounded, tr('الملاحظات')),
      (Icons.bookmark_rounded, tr('المرجعيات')),
    ];
    return ColoredBox(
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Directionality(
          textDirection: L10n.dir,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 64,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: Text(
                        tr('فهرس'),
                        style: sans(20, w: FontWeight.w700, color: _gold),
                      ),
                    ),
                    PositionedDirectional(
                      end: 16,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Material(
                          color: ink.withValues(alpha: .1),
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: tr('إغلاق'),
                            onPressed: () => context.read<ShellController>().go(AppTab.mushaf),
                            icon: const Icon(Icons.close_rounded, color: _gold, size: 28),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // «مصحف التلاوة»: the edition being read; «تغيير» opens the editions.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Material(
                  color: ink.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(30),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: () => showEditions(context),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 22, 8),
                      child: Row(children: [
                        MushafCover(color: editionOf(edition).cover, width: 30),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tr('مصحف التلاوة'), style: sans(17, w: FontWeight.w600, color: ink)),
                            Text(editionOf(edition).short, style: sans(13, color: ink.withValues(alpha: .55))),
                          ]),
                        ),
                        Text(tr('تغيير'), style: sans(17, w: FontWeight.w600, color: _gold)),
                      ]),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  children: [
                    for (final (i, (icon, label)) in tabs.indexed)
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _setTab(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: i == tab ? _gold.withValues(alpha: .18) : Colors.transparent,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Column(
                              children: [
                                Icon(icon, color: i == tab ? _gold : ink.withValues(alpha: .55), size: 26),
                                const SizedBox(height: 4),
                                Text(
                                  label,
                                  style: sans(14, w: FontWeight.w600, color: i == tab ? _gold : ink.withValues(alpha: .55)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: ink.withValues(alpha: .1)),
              Expanded(
                child: switch (tab) {
                  0 => _surahs(context, ink),
                  1 => _juz(context, ink),
                  2 => _notes(context, ink),
                  _ => _bookmarks(context, ink),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  EdgeInsets get _pad => EdgeInsets.fromLTRB(16, 12, 16, tabBarExtent(context) + 20);

  Widget _card(Color ink, List<Widget> rows) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(28)),
    child: Column(
      children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) Divider(height: 1, indent: 20, endIndent: 20, color: ink.withValues(alpha: .1)), r],
      ],
    ),
  );

  Widget _juzHeader(Color ink, int j, {Key? key}) => InkWell(
    key: key,
    onTap: () => _open(Quran.I.juzStartPage(j)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr('الجزء {0}', [ar(j)]),
              style: sans(19, w: FontWeight.w700, color: _gold),
            ),
          ),
          Icon(Icons.chevron_left_rounded, color: _gold.withValues(alpha: .8)),
        ],
      ),
    ),
  );

  Widget _pageTag(Color ink, int page, {bool on = false}) => Container(
    width: 46,
    height: 46,
    alignment: Alignment.center,
    decoration: on ? const BoxDecoration(color: _gold, shape: BoxShape.circle) : null,
    child: Text(
      ar(page),
      style: sans(17, w: FontWeight.w600, color: on ? const Color(0xFF1A1407) : ink),
    ),
  );

  // ------------------------------------------------------------ surahs

  Widget _surahs(BuildContext context, Color ink) {
    final q = Quran.I;
    final norm = normalizeArabic(query.trim());
    final matches = [
      for (final s in q.surahs)
        if (norm.isEmpty && query.trim().isEmpty ||
            (norm.isNotEmpty && normalizeArabic(s.nameAr).contains(norm)) ||
            s.en.toLowerCase().replaceAll(RegExp(r"[-' ]"), '').contains(query.trim().toLowerCase().replaceAll(RegExp(r"[-' ]"), '')) && query.trim().isNotEmpty ||
            '${s.n}' == query.trim())
          s,
    ];
    final byJuz = <int, List<Surah>>{};
    for (final s in matches) {
      (byJuz[q.juzOfAyah(s.start)] ??= []).add(s);
    }
    final children = <Widget>[
      Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(26)),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: ink.withValues(alpha: .5)),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                style: sans(17, color: ink),
                cursorColor: _gold,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: tr('بحث في أسماء السور'),
                  hintStyle: sans(17, color: ink.withValues(alpha: .4)),
                ),
              ),
            ),
          ],
        ),
      ),
    ];
    for (var j = 1; j <= 30; j++) {
      final list = byJuz[j];
      if (list == null && norm.isNotEmpty) continue;
      children.add(_juzHeader(ink, j));
      if (list == null) continue;
      children.add(
        _card(ink, [
          for (final s in list)
            InkWell(
              onTap: () => _open(s.page),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: sans(20, w: FontWeight.w700, color: ink),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr('رقمها {0} · آياتها {1} · {2}', [ar(s.n), ar(s.verses), s.meccan ? tr('مكيّة') : tr('مدنيّة')]),
                            style: sans(14, color: ink.withValues(alpha: .55)),
                          ),
                        ],
                      ),
                    ),
                    _pageTag(ink, s.page),
                  ],
                ),
              ),
            ),
        ]),
      );
    }
    return ListView(padding: _pad, children: children);
  }

  // ------------------------------------------------------------ juz / quarters

  Widget _juz(BuildContext context, Color ink) {
    final q = Quran.I;
    final page = context.select<AppState, int>((a) => a.page);
    // The last quarter starting on or before the current page.
    var curRub = 0;
    for (var i = 0; i < q.rubStart.length; i++) {
      if (q.byId(q.rubStart[i]).page <= page) curRub = i;
    }
    final curJuz = q.juzOfPage(page);
    final children = <Widget>[];
    for (var j = 1; j <= 30; j++) {
      children.add(_juzHeader(ink, j, key: j == curJuz ? _currentJuzKey : null));
      final rows = <Widget>[];
      for (var r = (j - 1) * 8; r < j * 8 && r < q.rubStart.length; r++) {
        final a = q.byId(q.rubStart[r]);
        final s = q.surah(a.surah);
        final on = r == curRub;
        rows.add(
          InkWell(
            onTap: () => _open(a.page, ayahId: a.id),
            child: Container(
              color: on ? _gold.withValues(alpha: .14) : null,
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(
                children: [
                  _QuarterRing(index: r, ink: ink),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: quranText(19, color: ink, height: 1.7),
                        ),
                        Text(tr('رقمها {0} · {1}: {2}', [ar(s.n), s.name, ar(a.number)]), style: sans(13, color: ink.withValues(alpha: .55))),
                      ],
                    ),
                  ),
                  _pageTag(ink, a.page, on: on),
                ],
              ),
            ),
          ),
        );
      }
      children.add(_card(ink, rows));
    }
    return ListView(controller: _juzScroll, padding: _pad, children: children);
  }

  // ------------------------------------------------------------ notes / bookmarks

  Widget _sortBar(Color ink, {Widget? trailing}) => Row(
    children: [
      Expanded(
        child: Container(
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(22)),
          child: Row(
            children: [
              for (final (v, label) in [(false, tr('ترتيب بحسب التاريخ')), (true, tr('ترتيب بحسب رقم الصفحة'))])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => byPage = v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: byPage == v ? ink.withValues(alpha: .3) : Colors.transparent, borderRadius: BorderRadius.circular(19)),
                      child: Text(
                        label,
                        maxLines: 1,
                        style: sans(14, w: FontWeight.w600, color: ink),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 12), trailing],
    ],
  );

  Widget _empty(Color ink, IconData icon, String title, String sub) => Container(
    margin: const EdgeInsets.only(top: 120),
    padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
    decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(30)),
    child: Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(color: _gold.withValues(alpha: .14), shape: BoxShape.circle),
          child: Icon(icon, color: _gold.withValues(alpha: .7), size: 44),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          style: sans(20, w: FontWeight.w700, color: ink),
        ),
        const SizedBox(height: 4),
        Text(
          sub,
          textAlign: TextAlign.center,
          style: sans(15, color: ink.withValues(alpha: .55)),
        ),
      ],
    ),
  );

  Widget _notes(BuildContext context, Color ink) {
    final app = context.watch<AppState>();
    final q = Quran.I;
    final notes = app.notes.values.toList()..sort((a, b) => byPage ? a.ayahId.compareTo(b.ayahId) : b.at.compareTo(a.at));
    return ListenableBuilder(
      listenable: PageInk.I,
      builder: (context, _) => ListView(
      padding: _pad,
      children: [
        _sortBar(ink),
        // «صفحاتي المكتوب عليها»: the pages written on with the pen.
        if (PageInk.I.pages(app.edition) case final written when written.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8, bottom: 8),
            child: Text(tr('صفحاتي المكتوب عليها'), style: sans(13, w: FontWeight.w600, color: ink.withValues(alpha: .55))),
          ),
          _card(ink, [
            for (final p in written)
              InkWell(
                onTap: () => _open(p),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 14, 12),
                  child: Row(children: [
                    Icon(Icons.draw_rounded, color: _gold, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(q.headerSurahOfPage(p).name, style: sans(18, w: FontWeight.w700, color: ink)),
                        Text(tr('الجزء {0}', [ar(q.juzOfPage(p))]), style: sans(13, color: ink.withValues(alpha: .5))),
                      ]),
                    ),
                    _pageTag(ink, p),
                  ]),
                ),
              ),
          ]),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, top: 18),
              child: Text(tr('ملاحظاتي'), style: sans(13, w: FontWeight.w600, color: ink.withValues(alpha: .55))),
            ),
        ],
        if (notes.isEmpty && PageInk.I.pages(app.edition).isEmpty)
          _empty(ink, Icons.sticky_note_2_outlined, tr('لا توجد ملاحظات'), tr('اضغط مطولاً على أي آية لإضافة ملاحظة'))
        else if (notes.isNotEmpty) ...[
          const SizedBox(height: 16),
          _card(ink, [
            for (final n in notes)
              Builder(
                builder: (context) {
                  final a = q.byId(n.ayahId);
                  return InkWell(
                    onTap: () => _open(a.page, ayahId: a.id),
                    onLongPress: () => editNote(context, a),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
                      child: Row(
                        children: [
                          Icon(Icons.edit_note_rounded, color: _gold, size: 26),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('{0} — الآية {1}', [q.surah(a.surah).name, ar(a.number)]),
                                  style: sans(18, w: FontWeight.w700, color: ink),
                                ),
                                Text(
                                  n.text,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: sans(15, color: ink, height: 1.6),
                                ),
                                Text(_ago(n.at), style: sans(13, color: ink.withValues(alpha: .5))),
                              ],
                            ),
                          ),
                          _pageTag(ink, a.page),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ]),
        ],
      ],
    ),
    );
  }

  Widget _bookmarks(BuildContext context, Color ink) {
    final app = context.watch<AppState>();
    final q = Quran.I;
    final colors = <int>{for (final b in app.bookmarks) b.color}.toList();
    final list = [
      for (final b in app.bookmarks)
        if (colorFilter == null || b.color == colorFilter) b,
    ]..sort((a, b) => byPage ? a.page.compareTo(b.page) : b.at.compareTo(a.at));
    final current = app.page;
    return ListView(
      padding: _pad,
      children: [
        _sortBar(
          ink,
          trailing: app.bookmarks.isEmpty
              ? null
              : GestureDetector(
                  onTap: () => setState(() => editing = !editing),
                  child: Text(
                    editing ? tr('تم') : tr('تعديل'),
                    style: sans(18, w: FontWeight.w600, color: _gold),
                  ),
                ),
        ),
        if (colors.length > 1) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => colorFilter = null),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: colorFilter == null ? _gold : ink.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    tr('الكل'),
                    style: sans(16, w: FontWeight.w700, color: colorFilter == null ? const Color(0xFF1A1407) : ink),
                  ),
                ),
              ),
              for (final c in colors)
                GestureDetector(
                  onTap: () => setState(() => colorFilter = colorFilter == c ? null : c),
                  child: Container(
                    width: 40,
                    height: 40,
                    margin: const EdgeInsetsDirectional.only(start: 10),
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(color: colorFilter == c ? ink : Colors.transparent, width: 2.5),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (list.isEmpty)
          _empty(ink, Icons.bookmark_border_rounded, tr('لا توجد مرجعيات'), tr('اضغط مطولاً على أي آية واختر «علامة»'))
        else ...[
          const SizedBox(height: 18),
          _card(ink, [
            for (final b in list)
              Builder(
                builder: (context) {
                  final a = q.at(b.surah, b.ayah);
                  final on = b.page == current;
                  return InkWell(
                    onTap: editing ? null : () => _open(b.page, ayahId: a.id),
                    child: Container(
                      color: on ? _gold.withValues(alpha: .12) : null,
                      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                      child: Row(
                        children: [
                          if (editing)
                            IconButton(
                              tooltip: tr('حذف'),
                              onPressed: () => app.removeBookmark(b),
                              icon: const Icon(Icons.remove_circle_rounded, color: Color(0xFFE5675F)),
                            ),
                          Icon(Icons.bookmark_rounded, color: Color(b.color), size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('{0} — الآية {1}', [q.surah(b.surah).name, ar(b.ayah)]),
                                  style: sans(18, w: FontWeight.w700, color: ink),
                                ),
                                Text(
                                  a.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: quranText(18, color: ink, height: 1.7),
                                ),
                                Text(_ago(b.at), style: sans(13, color: ink.withValues(alpha: .5))),
                              ],
                            ),
                          ),
                          _pageTag(ink, b.page),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ]),
        ],
      ],
    );
  }
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return tr('الآن');
  if (d.inHours < 1) return d.inMinutes == 1 ? tr('قبل دقيقة') : (d.inMinutes == 2 ? tr('قبل دقيقتين') : tr('قبل {0} دقيقة', [ar(d.inMinutes)]));
  if (d.inDays < 1) return d.inHours == 1 ? tr('قبل ساعة') : (d.inHours == 2 ? tr('قبل ساعتين') : tr('قبل {0} ساعات', [ar(d.inHours)]));
  if (d.inDays < 7) return d.inDays == 1 ? tr('أمس') : (d.inDays == 2 ? tr('قبل يومين') : tr('قبل {0} أيام', [ar(d.inDays)]));
  final w = d.inDays ~/ 7;
  if (w < 5) return w == 1 ? tr('قبل أسبوع واحد') : (w == 2 ? tr('قبل أسبوعين') : tr('قبل {0} أسابيع', [ar(w)]));
  final m = d.inDays ~/ 30;
  return m <= 1 ? tr('قبل شهر') : (m == 2 ? tr('قبل شهرين') : tr('قبل {0} أشهر', [ar(m)]));
}

/// Hizb-quarter mark: the hizb number in a full ring at its start, then ¼, ½ and ¾ arcs.
class _QuarterRing extends StatelessWidget {
  const _QuarterRing({required this.index, required this.ink});
  final int index;
  final Color ink;
  @override
  Widget build(BuildContext context) {
    final r = index % 4;
    return SizedBox(
      width: 50,
      height: 50,
      child: CustomPaint(
        painter: _RingPainter(fraction: r == 0 ? 1 : r / 4, track: ink.withValues(alpha: .12)),
        child: Center(
          child: Text(
            r == 0 ? '${index ~/ 4 + 1}' : ['', '1/4', '1/2', '3/4'][r],
            style: sans(r == 0 ? 17 : 14, w: FontWeight.w700, color: ink),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.track});
  final double fraction;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final c = rect.deflate(3);
    canvas.drawCircle(c.center, c.width / 2, Paint()..color = track);
    canvas.drawArc(
      c,
      -1.5708,
      6.28318 * fraction,
      false,
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.fraction != fraction || o.track != track;
}
