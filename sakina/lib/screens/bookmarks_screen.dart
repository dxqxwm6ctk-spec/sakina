import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'mushaf/ayah_sheet.dart';
import 'mushaf/ink_layer.dart' show PageInk;
import 'shell.dart';
import '../l10n/tr.dart';

String whenLabel(DateTime at) {
  final now = DateTime.now();
  final d = DateTime(now.year, now.month, now.day).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (d == 0) return now.difference(at).inMinutes < 5 ? tr('الآن') : arTime(at);
  if (d == 1) return tr('أمس');
  if (d < 7) return arWeekdays[at.weekday - 1].replaceFirst(tr('ال'), '');
  return tr('{0} يوماً', [ar(d)]);
}

/// «محفوظاتي» (screen 07): bookmarks, favourite ayat and notes.
class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  late int tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    PageInk.I.addListener(_inkChanged);
  }

  @override
  void dispose() {
    PageInk.I.removeListener(_inkChanged);
    super.dispose();
  }

  void _inkChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final shell = context.read<ShellController>();
    final q = Quran.I;

    Widget empty(String s) => Padding(padding: const EdgeInsets.only(top: 40), child: Text(s, textAlign: TextAlign.center, style: sans(14, color: t.muted, height: 1.8)));

    Widget dismiss(Key k, VoidCallback onDelete, Widget child) => Dismissible(
          key: k,
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: AlignmentDirectional.centerEnd,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            color: t.errBg,
            child: Text(tr('حذف'), style: sans(13, color: t.errInk)),
          ),
          onDismissed: (_) => onDelete(),
          child: child,
        );

    final bookmarkRows = [
      for (final b in app.bookmarks)
        dismiss(
          ValueKey('b${b.surah}:${b.ayah}'),
          () => app.removeBookmark(b),
          InkWell(
            onTap: () => shell.openPage(context, b.page, ayahId: q.at(b.surah, b.ayah).id),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
              child: Row(children: [
                Ribbon(color: Color(b.color), width: 12, height: 30, notch: .78),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(q.surah(b.surah).name, style: amiri(19, color: t.ink, height: 1.3)),
                    Text(tr('الآية {0} · ص {1}{2}', [ar(b.ayah), ar(b.page), b.label.isNotEmpty ? ' · ${b.label}' : '']), style: sans(12, color: t.faint)),
                  ]),
                ),
                Text(whenLabel(b.at), style: sans(12, color: t.muted)),
              ]),
            ),
          ),
        ),
    ];

    // علامة التوقف is shown first, in green, above the page bookmarks.
    final stop = app.stopAyah == null ? null : q.byId(app.stopAyah!);
    final stopRow = stop == null
        ? null
        : dismiss(
            const ValueKey('stop'),
            () => app.setStop(stop.id),
            InkWell(
              onTap: () => shell.openPage(context, stop.page, ayahId: stop.id),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
                child: Row(children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Sk.stopGreen, shape: BoxShape.circle),
                    child: Text(ar(stop.number), style: sans(11, w: FontWeight.w600, color: Colors.white)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('علامة التوقف · {0}', [q.surah(stop.surah).name]), style: amiri(19, color: t.ink, height: 1.3)),
                      Text(tr('الآية {0} · ص {1}', [ar(stop.number), ar(stop.page)]), style: sans(12, color: t.faint)),
                    ]),
                  ),
                ]),
              ),
            ),
          );

    final List<Widget> items = switch (tab) {
      0 => [
          ?stopRow,
          if (app.bookmarks.isEmpty)
            empty(stopRow == null ? tr('لا توجد علامات بعد.\nاضغط الشريط أعلى صفحة المصحف، أو اضغط مطوّلاً على آية.') : tr('لا توجد علامات أخرى.'))
          else
            ...bookmarkRows,
        ],
      1 => app.favorites.isEmpty
          ? [empty(tr('لا توجد آيات مفضلة.\nأضفها من نجمة لوحة خيارات الآية.'))]
          : [
              for (final id in app.favorites.toList().reversed)
                dismiss(
                  ValueKey('f$id'),
                  () => app.toggleFavorite(id),
                  InkWell(
                    onTap: () => shell.openPage(context, q.byId(id).page, ayahId: id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text(q.byId(id).text, style: quranText(19, color: t.ink, height: 1.9)),
                        Text(ayahRef(q.byId(id)), style: sans(12, color: t.faint)),
                      ]),
                    ),
                  ),
                ),
            ],
      3 => PageInk.I.pages(app.edition).isEmpty
          ? [empty(tr('لا توجد صفحات مكتوب عليها.\nمن «المزيد» في المصحف اختر «الكتابة على الصفحة».'))]
          : [
              for (final p in PageInk.I.pages(app.edition))
                dismiss(
                  ValueKey('ink$p'),
                  () => PageInk.I.clear(PageInk.key(app.edition, p)),
                  InkWell(
                    onTap: () => shell.openPage(context, p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
                      child: Row(children: [
                        Icon(Icons.draw_rounded, color: t.gold, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(q.headerSurahOfPage(p).name, style: sans(16, w: FontWeight.w600, color: t.ink)),
                            Text(tr('الصفحة {0} · الجزء {1}', [ar(p), ar(q.juzOfPage(p))]), style: sans(12, color: t.faint)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
            ],
      _ => app.notes.isEmpty
          ? [empty(tr('لا توجد ملاحظات.\nاضغط مطوّلاً على آية ثم «ملاحظة».'))]
          : [
              for (final n in (app.notes.values.toList()..sort((a, b) => b.at.compareTo(a.at))))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: dismiss(
                    ValueKey('n${n.ayahId}'),
                    () => app.setNote(n.ayahId, ''),
                    GestureDetector(
                      onTap: () => editNote(context, q.byId(n.ayahId)),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(16)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Text(tr('ملاحظة · {0}', [ayahRef(q.byId(n.ayahId))]), style: sans(12, color: t.muted)),
                            const Spacer(),
                            Text(whenLabel(n.at), style: sans(12, color: t.muted)),
                          ]),
                          const SizedBox(height: 10),
                          Text(q.byId(n.ayahId).text, maxLines: 3, overflow: TextOverflow.ellipsis, style: quranText(19, color: t.ink, height: 1.9)),
                          const SizedBox(height: 6),
                          Text(n.text, style: sans(14, color: t.body2, height: 1.8)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
    };

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const BackHeader(title: ''),
        PageTitle(tr('محفوظاتي')),
        const SizedBox(height: 18),
        UnderlineTabs(labels: [tr('العلامات'), tr('الآيات المفضلة'), tr('ملاحظاتي'), tr('كتاباتي')], index: tab, onChanged: (i) => setState(() => tab = i)),
        const SizedBox(height: 6),
        Expanded(child: ListView(padding: const EdgeInsets.only(top: 6, bottom: 30), children: items)),
      ]),
    );
  }
}
