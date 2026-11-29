
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/mutashabihat.dart';
import '../../data/quran.dart';
import '../mutashabihat_screen.dart';
import '../../services/audio.dart';
import '../../services/tafsir.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../reading_library_screen.dart';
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
List<(String, int)> get _sources => [for (final id in TafsirService.I.added) (TafsirService.I.bookName(id), id)];

final _bmColors = <(String, int)>[(tr('علامة حمراء'), 0xFFC4525A), (tr('علامة بنفسجية'), 0xFF6E62C9), (tr('علامة زرقاء'), 0xFF3F8FB8), (tr('علامة خضراء'), 0xFF2F8A62)];

class _AyahActions extends StatefulWidget {
  const _AyahActions({required this.ayah, this.onAyah});
  final Ayah ayah;
  final ValueChanged<Ayah>? onAyah;
  @override
  State<_AyahActions> createState() => _AyahActionsState();
}

class _AyahActionsState extends State<_AyahActions> {
  late Ayah a = widget.ayah;
  late int src = () {
    final i = TafsirService.I.added.indexOf(16);
    return i < 0 ? 0 : i;
  }();
  late Future<(String, String?)> text = _load();
  String _current = '';
  double _drag = 0;
  bool _picking = false; // the sheet shows the bookmark colours

  Future<(String, String?)> _load() async {
    final (_, book) = _sources[src];
    final r = await TafsirService.I.ayah(book, a);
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

  bool _dragging = false;

  void _dragBy(double dy) => setState(() {
    _dragging = true;
    _drag = (_drag + dy).clamp(0.0, 800.0);
  });

  /// Let go: far or fast enough closes; otherwise the sheet springs back.
  void _release(double velocity) {
    if (_drag > 110 || (velocity > 700 && _drag > 10)) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _dragging = false;
      _drag = 0;
    });
  }

  /// The tafsir text pulled down from its top drags the sheet down too.
  bool _onBodyScroll(ScrollNotification n) {
    if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
      _dragBy(-n.overscroll);
    } else if (n is ScrollUpdateNotification && _drag > 0 && n.dragDetails != null && (n.scrollDelta ?? 0) > 0) {
      _dragBy(-(n.scrollDelta ?? 0));
    } else if (n is ScrollEndNotification && _dragging) {
      _release(n.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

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
            // Swiping down moves the card and the sheet together; far enough closes them.
            AnimatedPositioned(
              duration: _dragging ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: 10,
              right: 10,
              bottom: sheetH + 10 + mq.padding.bottom * .4 + 14 - _drag,
              child: GestureDetector(
                onVerticalDragUpdate: (d) => _dragBy(d.delta.dy),
                onVerticalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
                child: _card(context),
              ),
            ),
            AnimatedPositioned(
              duration: _dragging ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: 10,
              right: 10,
              bottom: 10 + mq.padding.bottom * .4 - _drag,
              height: sheetH,
              child: _sheet(context),
            ),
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
          if (Mutashabihat.loaded?.ofAyah(a.id) case final gs? when gs.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GestureDetector(
                onTap: () {
                  final ctx = nav.context;
                  nav.pop();
                  Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => gs.length == 1 ? MGroupScreen(gs.first) : MutashabihatScreen(only: gs, title: ayahRef(a))));
                },
                child: Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.compare_arrows_rounded, size: 15, color: gold),
                    const SizedBox(width: 5),
                    Text(tr('متشابهات هذه الآية: {0}', [ar(gs.fold<int>(0, (n, g) => n + g.ayat.length - 1))]), style: sans(12, w: FontWeight.w600, color: gold)),
                  ]),
                ),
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

  // A vertical drag anywhere on the sheet moves it; inside the tafsir text the
  // list scrolls first and hands over a pull from its top (see _onBodyScroll).
  Widget _sheet(BuildContext context) => GestureDetector(
    onVerticalDragUpdate: (d) => _dragBy(d.delta.dy),
    onVerticalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: _picking
          ? KeyedSubtree(key: const ValueKey('bm'), child: _bookmarkSheet(context))
          : KeyedSubtree(key: const ValueKey('tf'), child: _tafsirSheet(context)),
    ),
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
            onVerticalDragUpdate: (d) => _dragBy(d.delta.dy),
            onVerticalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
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
                    onTap: () => nav.push(MaterialPageRoute(builder: (_) => const ReadingLibraryScreen())),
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
                final english = !TafsirService.I.isRtl(_sources[src].$2) && !snap.hasError;
                return NotificationListener<ScrollNotification>(
                  onNotification: _onBodyScroll,
                  child: ListView(
                  // Clamping, so a pull down at the top reaches the sheet instead of bouncing.
                  physics: const ClampingScrollPhysics(),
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
                  ),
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
