import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/tr.dart';
import '../services/tafsir.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import 'mushaf/editions_sheet.dart';
import 'mushaf/mushaf_overlay.dart';

const _gold = Color(0xFFE2B33C);
const _green = Color(0xFF4F9A7A);
Color _ink(BuildContext c) => c.sk.dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
Color _card(BuildContext c) => c.sk.dark ? const Color(0xFF1C1C1E) : Colors.white;
Color _bg(BuildContext c) => c.sk.dark ? Colors.black : const Color(0xFFF2F2F7);

/// A small book spine: tafsir in gold, translations in green.
class _Book extends StatelessWidget {
  const _Book({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        height: 60,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, .25)!]),
          borderRadius: BorderRadius.circular(5),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2))],
        ),
        padding: const EdgeInsets.all(6),
        child: Container(decoration: BoxDecoration(border: Border.all(color: _gold.withValues(alpha: .6)), borderRadius: BorderRadius.circular(3))),
      );
}

Color _bookColor(int id) => id < 0 ? _green : const Color(0xFFA9863A);

/// «المكتبة المقروءة»: the Mushaf edition, the books added, and the tafsir and translation catalogues.
class ReadingLibraryScreen extends StatefulWidget {
  const ReadingLibraryScreen({super.key});
  @override
  State<ReadingLibraryScreen> createState() => _ReadingLibraryScreenState();
}

class _ReadingLibraryScreenState extends State<ReadingLibraryScreen> {
  @override
  void initState() {
    super.initState();
    TafsirService.I.loadCatalog();
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<TafsirService>();
    final app = context.watch<AppState>();
    final ink = _ink(context);
    final edition = editionOf(app.edition);
    Widget heading(String s, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(6, 28, 6, 12),
          child: Row(children: [Expanded(child: Text(s, style: sans(20, w: FontWeight.w700, color: ink))), ?trailing]),
        );
    // Suggested: a translation in the app language not added yet.
    final lang = L10n.en ? 'english' : 'arabic';
    final suggestion = lib.translationCatalog.where((b) => b.lang.toLowerCase() == lang && !lib.added.contains(b.id)).firstOrNull ??
        lib.tafsirCatalog.where((b) => !lib.added.contains(b.id)).firstOrNull;
    return Scaffold(
      backgroundColor: _bg(context),
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          Row(children: [
            GlassBox(
              radius: 26,
              child: IconButton(tooltip: tr('رجوع'), onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_back_rounded, color: glassInk(context))),
            ),
          ]),
          const SizedBox(height: 14),
          Text(tr('المكتبة المقروءة'), style: sans(34, w: FontWeight.w700, color: ink, height: 1.2)),
          heading(tr('نُسَخ المصاحف الخاصة بي'), trailing: GestureDetector(onTap: () => showEditions(context), child: Text(tr('تغيير'), style: sans(16, w: FontWeight.w600, color: _gold)))),
          _Card(children: [
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              leading: MushafCover(color: edition.cover, width: 40),
              title: Text(tr('مصحف التلاوة'), style: sans(18, w: FontWeight.w600, color: ink)),
              subtitle: Text(tr(edition.title), style: sans(13, color: ink.withValues(alpha: .55))),
              trailing: Text(tr('الحالية'), style: sans(14, color: ink.withValues(alpha: .55))),
              onTap: () => showEditions(context),
            ),
          ]),
          heading(tr('الكتب المضافة')),
          _Card(children: [for (final id in lib.added) _BookRow(id: id)]),
          if (suggestion != null) ...[
            heading(tr('مقترحة لك')),
            _Card(children: [_BookRow(id: suggestion.id, subtitle: suggestion.isTranslation ? tr('ترجمة · {0}', [suggestion.lang]) : tr('تفسير'))]),
          ],
          heading(tr('كتب')),
          _Card(children: [
            _CategoryRow(icon: Icons.menu_book_rounded, color: const Color(0xFF6E9A2E), title: tr('كتب التفسير'), count: lib.tafsirCatalog.length, books: lib.tafsirCatalog),
            _CategoryRow(icon: Icons.translate_rounded, color: const Color(0xFF2E8A9A), title: tr('ترجمات'), count: lib.translationCatalog.length, books: lib.translationCatalog),
          ]),
          if (lib.tafsirCatalog.isEmpty)
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(tr('تُحمَّل قائمة الكتب عند الاتصال بالإنترنت.'), textAlign: TextAlign.center, style: sans(14, color: ink.withValues(alpha: .5))),
            ),
        ]),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final ink = _ink(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _card(context), borderRadius: BorderRadius.circular(28)),
      child: Column(children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) Divider(height: 1, indent: 20, endIndent: 20, color: ink.withValues(alpha: .1)), c],
      ]),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.icon, required this.color, required this.title, required this.count, required this.books});
  final IconData icon;
  final Color color;
  final String title;
  final int count;
  final List<LibBook> books;
  @override
  Widget build(BuildContext context) {
    final ink = _ink(context);
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      leading: Icon(icon, color: color, size: 36),
      title: Text(title, style: sans(18, w: FontWeight.w600, color: ink)),
      subtitle: Text(tr('({0}) كتب', [ar(count)]), style: sans(13, color: ink.withValues(alpha: .55))),
      trailing: Icon(Icons.chevron_right_rounded, color: ink.withValues(alpha: .35)),
      onTap: count == 0 ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _CatalogScreen(title: title, books: books))),
    );
  }
}

/// A book with its state: ✓ added (tap the cloud to download for offline), + to add.
class _BookRow extends StatelessWidget {
  const _BookRow({required this.id, this.subtitle});
  final int id;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final lib = context.watch<TafsirService>();
    final ink = _ink(context);
    final b = lib.book(id);
    final added = lib.added.contains(id);
    final busy = lib.downloading == id;
    return Container(
      color: added ? _gold.withValues(alpha: .08) : null,
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(children: [
        _Book(color: _bookColor(id)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(lib.bookName(id), maxLines: 2, overflow: TextOverflow.ellipsis, style: sans(17, w: FontWeight.w600, color: ink)),
            if ((subtitle ?? b?.author ?? '').isNotEmpty)
              Text(subtitle ?? b!.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(13, color: ink.withValues(alpha: .55))),
            if (busy) Text(tr('يُحمَّل… {0} / ١١٤', [ar(lib.progress)]), style: sans(12, color: _gold)),
          ]),
        ),
        if (added)
          FutureBuilder<int>(
            future: lib.downloadedSurahs(id),
            builder: (_, d) => busy
                ? SizedBox(width: 26, height: 26, child: CircularProgressIndicator(value: lib.progress / 114, strokeWidth: 2.5, color: _gold))
                : d.data == 114
                    ? const Icon(Icons.download_done_rounded, color: _green)
                    : IconButton(tooltip: tr('تحميل'), onPressed: () => lib.download(id), icon: const Icon(Icons.cloud_download_rounded, color: _gold)),
          ),
        IconButton(
          tooltip: added ? tr('إزالة') : tr('إضافة'),
          onPressed: () => lib.toggleAdded(id),
          icon: Icon(added ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded, color: added ? _gold : ink.withValues(alpha: .5), size: 28),
        ),
      ]),
    );
  }
}

/// All books of a kind, grouped by language (the app language first), with search.
class _CatalogScreen extends StatefulWidget {
  const _CatalogScreen({required this.title, required this.books});
  final String title;
  final List<LibBook> books;
  @override
  State<_CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<_CatalogScreen> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final ink = _ink(context);
    final query = q.trim().toLowerCase();
    final list = widget.books.where((b) => query.isEmpty || b.name.toLowerCase().contains(query) || b.author.toLowerCase().contains(query) || b.lang.contains(query)).toList();
    final first = L10n.en ? 'english' : 'arabic';
    final byLang = <String, List<LibBook>>{};
    for (final b in list) {
      (byLang[b.lang.toLowerCase()] ??= []).add(b);
    }
    final langs = byLang.keys.toList()..sort((a, b) => a == first ? -1 : (b == first ? 1 : a.compareTo(b)));
    return Scaffold(
      backgroundColor: _bg(context),
      appBar: AppBar(backgroundColor: Colors.transparent, centerTitle: true, title: Text(widget.title, style: sans(19, w: FontWeight.w700, color: _gold))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: _card(context), borderRadius: BorderRadius.circular(25)),
          child: Row(children: [
            Icon(Icons.search_rounded, color: ink.withValues(alpha: .5)),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => q = v),
                style: sans(16, color: ink),
                cursorColor: _gold,
                decoration: InputDecoration(border: InputBorder.none, hintText: tr('بحث'), hintStyle: sans(16, color: ink.withValues(alpha: .4))),
              ),
            ),
          ]),
        ),
        for (final l in langs) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 24, 6, 10),
            child: Text(l.isEmpty ? '—' : '${l[0].toUpperCase()}${l.substring(1)}', style: sans(19, w: FontWeight.w700, color: ink)),
          ),
          _Card(children: [for (final b in byLang[l]!) _BookRow(id: b.id)]),
        ],
      ]),
    );
  }
}
