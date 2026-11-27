import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/quran.dart';
import '../../services/audio.dart';
import '../../services/files.dart';
import '../../services/tafsir.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../downloads_screen.dart';
import '../tafsir_screen.dart';
import 'ayah_sheet.dart';
import 'mushaf_overlay.dart';
import 'share_screen.dart';
import '../../l10n/tr.dart';

/// Long-press on an ayah: a glass card with the ayah and its actions, and a
/// tafsir sheet under it. [onAyah] follows the sheet's next/previous so the
/// page can move its highlight.
Future<void> showAyahActions(BuildContext context, Ayah a, {ValueChanged<Ayah>? onAyah}) => showGeneralDialog(
  context: context,
  barrierDismissible: true,
  barrierLabel: tr('إغلاق'),
  barrierColor: Colors.black.withValues(alpha: .22),
  transitionDuration: const Duration(milliseconds: 240),
  pageBuilder: (_, _, _) => _AyahActions(ayah: a, onAyah: onAyah),
  transitionBuilder: (_, anim, _, child) {
    final c = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: c,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .06), end: Offset.zero).animate(c),
        child: child,
      ),
    );
  },
);

/// (label, tafsir book id); -1 = English translation (Saheeh International).
final _sources = <(String, int)>[('English', -1), (tr('التفسير الميسّر'), 16), (tr('ابن كثير'), 14), (tr('السعدي'), 91), (tr('الطبري'), 15)];

final _bmColors = <(String, int)>[(tr('علامة حمراء'), 0xFFC4525A), (tr('علامة بنفسجية'), 0xFF6E62C9), (tr('علامة زرقاء'), 0xFF3F8FB8), (tr('علامة خضراء'), 0xFF2F8A62)];

final Map<String, String> _english = {};

Future<String> _englishOf(Ayah a) async {
  final k = '${a.surah}:${a.number}';
  final hit = _english[k];
  if (hit != null) return hit;
  final r = await getOk('https://api.quran.com/api/v4/quran/translations/20?verse_key=$k');
  final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  final raw = ((j['translations'] as List).first as Map)['text'] as String? ?? '';
  return _english[k] = TafsirService.stripHtml(raw.replaceAll(RegExp(r'<sup[^>]*>.*?</sup>'), ''));
}

class _AyahActions extends StatefulWidget {
  const _AyahActions({required this.ayah, this.onAyah});
  final Ayah ayah;
  final ValueChanged<Ayah>? onAyah;
  @override
  State<_AyahActions> createState() => _AyahActionsState();
}

class _AyahActionsState extends State<_AyahActions> {
  late Ayah a = widget.ayah;
  int src = 1;
  late Future<(String, String?)> text = _load();
  String _current = '';
  double _drag = 0;
  bool _picking = false; // the sheet shows the bookmark colours

  Future<(String, String?)> _load() async {
    final (_, book) = _sources[src];
    final r = book < 0 ? (await _englishOf(a), null) : await TafsirService.I.ayah(book, a);
    _current = r.$1;
    return r;
  }

  void _setSource(int i) => setState(() {
    src = i;
    text = _load();
  });

  void _step(int d) {
    final id = a.id + d;
    if (id < 1 || id > 6236) return;
    HapticFeedback.selectionClick();
    setState(() {
      a = Quran.I.byId(id);
      text = _load();
    });
    widget.onAyah?.call(a);
  }

  void _say(String m) => toast(context, m);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final sheetH = (mq.size.height * .56).clamp(360.0, 620.0);
    return Directionality(
      textDirection: L10n.dir,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned(left: 10, right: 10, bottom: sheetH + 10 + mq.padding.bottom * .4 + 14, child: _card(context)),
            Positioned(left: 10, right: 10, bottom: 10 + mq.padding.bottom * .4 - _drag, height: sheetH, child: _sheet(context)),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ top card

  Widget _card(BuildContext context) {
    final app = context.watch<AppState>();
    final mark = app.bookmarkOfAyah(a.id);
    final nav = Navigator.of(context);
    final gold = glassGold(context);
    final muted = glassMuted(context);
    final actions = <(IconData, String, VoidCallback, VoidCallback?)>[
      (
        Icons.ios_share_rounded,
        tr('مشاركة'),
        () {
          final ctx = nav.context;
          nav.pop();
          openShare(ctx, a);
        },
        () {
          nav.pop();
          SharePlus.instance.share(ShareParams(text: ayahShareText(a)));
        },
      ),
      (
        Icons.copy_rounded,
        tr('نسخ'),
        () {
          Clipboard.setData(ClipboardData(text: ayahShareText(a)));
          _say(tr('نُسخت الآية'));
        },
        null,
      ),
      (Icons.bookmark_rounded, tr('علامة'), () => setState(() => _picking = !_picking), null),
      (
        Icons.auto_stories_rounded,
        tr('فاصل'),
        () {
          final set = app.stopAyah != a.id;
          app.setStop(a.id);
          _say(set ? tr('وُضع الفاصل عند {0}', [ayahRef(a)]) : tr('أُزيل الفاصل'));
        },
        null,
      ),
      (
        Icons.edit_note_rounded,
        tr('ملاحظة'),
        () {
          final ctx = nav.context;
          nav.pop();
          editNote(ctx, a);
        },
        null,
      ),
      (
        Icons.play_arrow_rounded,
        tr('تلاوة'),
        () {
          nav.pop();
          AudioService.I.playFrom(a);
        },
        null,
      ),
    ];
    return GlassBox(
      radius: 30,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0, .86, 1],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: Text(a.text, maxLines: 1, softWrap: false, style: quranText(26, color: glassInk(context), height: 1.9)),
            ),
          ),
          Divider(height: 18, thickness: 1, color: glassInk(context).withValues(alpha: .1)),
          Row(
            children: [
              for (final (icon, label, fn, long) in actions)
                Expanded(
                  child: Builder(builder: (context) {
                    // «علامة» is framed while its colour list is open, and takes the ayah's bookmark colour.
                    final isMark = label == tr('علامة');
                    final framed = isMark && _picking;
                    return InkResponse(
                      onTap: fn,
                      onLongPress: long,
                      radius: 34,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: framed ? gold.withValues(alpha: .14) : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: framed ? gold.withValues(alpha: .75) : Colors.transparent, width: 1.6),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 30, color: isMark && mark != null ? Color(mark.color) : gold),
                            const SizedBox(height: 6),
                            Text(label, style: sans(13, w: framed ? FontWeight.w600 : FontWeight.w400, color: framed ? glassInk(context) : muted)),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ tafsir sheet

  Widget _round(BuildContext context, {required Widget child, required VoidCallback onTap, required String label, double size = 52}) {
    final ink = glassInk(context);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: ink.withValues(alpha: .07),
        shape: CircleBorder(side: BorderSide(color: ink.withValues(alpha: .08))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }

  Widget _pill(BuildContext context, List<Widget> children) {
    final ink = glassInk(context);
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: ink.withValues(alpha: .08)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  Widget _sheet(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 200),
    child: _picking
        ? KeyedSubtree(key: const ValueKey('bm'), child: _bookmarkSheet(context))
        : KeyedSubtree(key: const ValueKey('tf'), child: _tafsirSheet(context)),
  );

  Widget _bookmarkSheet(BuildContext context) {
    final app = context.watch<AppState>();
    final ink = glassInk(context);
    final gold = glassGold(context);
    final nav = Navigator.of(context);
    final current = app.bookmarkOfAyah(a.id);
    final rows = <(String, Color, VoidCallback, bool)>[
      for (final (name, c) in _bmColors)
        (
          name,
          Color(c),
          () {
            app.setAyahBookmark(a.id, c);
            nav.pop();
            toast(nav.context, tr('أُضيفت {0} على {1}', [name, ayahRef(a)]));
          },
          current?.color == c,
        ),
    ];
    return GlassBox(
      radius: 34,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: ink.withValues(alpha: .25), borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: Row(
              children: [
                const SizedBox(width: 52),
                Expanded(
                  child: Text(
                    tr('علامة'),
                    textAlign: TextAlign.center,
                    style: sans(19, w: FontWeight.w700, color: gold),
                  ),
                ),
                _round(
                  context,
                  label: tr('رجوع'),
                  onTap: () => setState(() => _picking = false),
                  child: Icon(Icons.close_rounded, size: 28, color: gold),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 30, 16, 20),
              children: [
                Container(
                  decoration: BoxDecoration(color: ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(26)),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) Divider(height: 1, thickness: 1, indent: 66, endIndent: 20, color: ink.withValues(alpha: .1)),
                        InkWell(
                          onTap: rows[i].$3,
                          borderRadius: BorderRadius.vertical(top: Radius.circular(i == 0 ? 26 : 0), bottom: Radius.circular(i == rows.length - 1 ? 26 : 0)),
                          child: SizedBox(
                            height: 64,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: Row(
                                children: [
                                  Icon(
                                    rows[i].$4 ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                                    size: 30,
                                    color: rows[i].$2,
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Text(rows[i].$1, style: sans(19, color: ink)),
                                  ),
                                  if (rows[i].$4) Icon(Icons.check_rounded, color: rows[i].$2),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (current != null) ...[
                  const SizedBox(height: 22),
                  Material(
                    color: ink.withValues(alpha: .06),
                    shape: const StadiumBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        app.removeBookmark(current);
                        nav.pop();
                        toast(nav.context, tr('أُزيلت العلامة'));
                      },
                      child: SizedBox(
                        height: 60,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.delete_rounded, color: Color(0xFFE5675F), size: 26),
                            const SizedBox(width: 10),
                            Text(tr('إزالة العلامة'), style: sans(19, w: FontWeight.w500, color: const Color(0xFFE5675F))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tafsirSheet(BuildContext context) {
    final t = context.sk;
    final ink = glassInk(context);
    final gold = glassGold(context);
    final nav = Navigator.of(context);
    final s = Quran.I.surah(a.surah);
    return GlassBox(
      radius: 34,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) => setState(() => _drag = (_drag - d.delta.dy).clamp(-400.0, 0.0)),
            onVerticalDragEnd: (d) {
              if (_drag < -90 || d.primaryVelocity! > 700) {
                nav.pop();
              } else {
                setState(() => _drag = 0);
              }
            },
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: ink.withValues(alpha: .25), borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Row(
                    children: [
                      _round(
                        context,
                        label: tr('فتح التفسير كاملًا'),
                        onTap: () {
                          nav.pop();
                          nav.push(MaterialPageRoute(builder: (_) => TafsirScreen(ayah: a)));
                        },
                        child: Icon(Icons.chevron_left_rounded, size: 30, color: gold),
                      ),
                      Expanded(
                        child: Text(
                          tr('سورة {0} · الآية {1}', [s.name, ar(a.number)]),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(19, w: FontWeight.w600, color: ink),
                        ),
                      ),
                      _round(
                        context,
                        label: tr('إغلاق'),
                        onTap: nav.pop,
                        child: Icon(Icons.close_rounded, size: 28, color: gold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () => nav.push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        tr('إضافة جديد'),
                        style: sans(16, w: FontWeight.w600, color: gold),
                      ),
                    ),
                  ),
                ),
                for (var i = 0; i < _sources.length; i++)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: GestureDetector(
                      onTap: () => _setSource(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == src ? (t.dark ? const Color(0xFFE2B33C) : const Color(0xFFD9A62E)) : Colors.transparent,
                          borderRadius: BorderRadius.circular(21),
                          border: Border.all(color: i == src ? Colors.transparent : ink.withValues(alpha: .28)),
                        ),
                        child: Text(
                          _sources[i].$1,
                          style: sans(16, w: i == src ? FontWeight.w700 : FontWeight.w500, color: i == src ? const Color(0xFF1A1407) : ink),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<(String, String?)>(
              key: ValueKey('${a.id}/$src'),
              future: text,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return Center(
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: gold)),
                  );
                }
                final body = snap.hasError
                    ? tr('يحتاج هذا اتصالاً بالإنترنت، أو حمّل التفسير من «إدارة التحميلات» في الإعدادات ليعمل دون اتصال.')
                    : (snap.data!.$1.isEmpty ? tr('لا يوجد نص لهذه الآية في هذا المصدر.') : snap.data!.$1);
                final english = _sources[src].$2 < 0 && !snap.hasError;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(26, 18, 26, 20),
                  children: [
                    if (snap.data?.$2 != null) ...[
                      Text(
                        snap.data!.$2!,
                        style: sans(13, w: FontWeight.w600, color: gold),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      body,
                      textDirection: english ? TextDirection.ltr : TextDirection.rtl,
                      textAlign: english ? TextAlign.left : TextAlign.start,
                      style: english ? TextStyle(fontSize: 19, height: 1.6, color: ink) : sans(20, color: ink, height: 1.75),
                    ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Row(
              children: [
                _round(
                  context,
                  size: 56,
                  label: tr('قراءة بالتفسير'),
                  onTap: () {
                    context.read<AppState>().setReadingMode(ReadingMode.tafsir);
                    nav.pop();
                  },
                  child: Icon(Icons.menu_book_rounded, size: 28, color: gold),
                ),
                const Spacer(),
                _pill(context, [
                  TextButton.icon(
                    onPressed: () => _step(1),
                    icon: Icon(Icons.keyboard_arrow_down_rounded, color: gold),
                    label: Text(tr('التالي'), style: sans(15, color: gold)),
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16)),
                  ),
                  TextButton.icon(
                    onPressed: () => _step(-1),
                    icon: Icon(Icons.keyboard_arrow_up_rounded, color: gold),
                    label: Text(tr('السابق'), style: sans(15, color: gold)),
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16)),
                  ),
                ]),
                const Spacer(),
                _pill(context, [
                  IconButton(
                    tooltip: tr('مشاركة التفسير'),
                    onPressed: () => SharePlus.instance.share(ShareParams(text: '${ayahShareText(a)}\n\n${_sources[src].$1}:\n$_current')),
                    icon: Icon(Icons.ios_share_rounded, color: gold),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  IconButton(
                    tooltip: tr('نسخ التفسير'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: '${ayahShareText(a)}\n\n${_sources[src].$1}:\n$_current'));
                      _say(tr('نُسخ التفسير'));
                    },
                    icon: Icon(Icons.copy_rounded, color: gold),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
