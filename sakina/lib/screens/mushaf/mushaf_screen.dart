import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/quran.dart';
import '../../services/audio.dart';
import '../../services/mushaf_source.dart';
import '../../services/tafsir.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../shell.dart';
import 'ayah_actions.dart';
import 'zoomed_mushaf.dart';
import 'mushaf_overlay.dart';
import 'mushaf_page.dart';
import '../../l10n/tr.dart';
import '../../services/recitation_follow.dart';
import 'follow_bar.dart';
import 'ink_layer.dart';
import 'write_recite.dart';
import 'page_share.dart';

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key});
  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen> {
  late final PageController _pc;
  late final AppState app;
  String? _selected; // ayah key selected by long-press
  final _focus = FocusNode();
  final _dockHeight = ValueNotifier<double>(0); // the recitation dock's, 0 while closed

  // Pinch: spreading two fingers on the page switches to the large reflowed text
  // (ZoomedMushaf); pinching it small again returns to the printed pages.
  bool _zoom = false;
  late double _zoomSize = app.zoomSize;
  int _zoomAnchor = 1, _zoomReported = 1;
  final Map<int, Offset> _pts = {};
  double? _pinchStart;
  double _sizeStart = 0;

  double get _dist {
    final v = _pts.values.toList();
    return (v[0] - v[1]).distance;
  }

  void _down(PointerDownEvent e) {
    if (PageInk.I.active) return; // two fingers on the page while writing do not zoom
    _pts[e.pointer] = e.position;
    if (_pts.length == 2) {
      _pinchStart = _dist;
      _sizeStart = _zoomSize;
      setState(() {});
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_pts.containsKey(e.pointer)) return;
    _pts[e.pointer] = e.position;
    if (_pts.length < 2 || _pinchStart == null || _pinchStart! < 1) return;
    final r = _dist / _pinchStart!;
    if (!_zoom) {
      if (r > 1.18) {
        HapticFeedback.selectionClick();
        setState(() {
          _zoom = true;
          _zoomAnchor = _zoomReported = app.page;
          _zoomSize = app.zoomSize;
        });
        app.setPageZoom(true);
        _pinchStart = _dist;
        _sizeStart = _zoomSize;
      }
      return;
    }
    final next = (_sizeStart * r).clamp(18.0, 64.0);
    if ((next - _zoomSize).abs() > .3) setState(() => _zoomSize = next);
  }

  void _up(PointerEvent e) {
    final was = _pts.length;
    _pts.remove(e.pointer);
    if (was >= 2 && _pts.length < 2) {
      _pinchStart = null;
      if (_zoom && _zoomSize < 24) {
        HapticFeedback.selectionClick();
        setState(() => _zoom = false);
        app.setPageZoom(false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pc.hasClients) _pc.jumpToPage(app.page - 1);
        });
      } else {
        if (_zoom) app.setZoomSize(_zoomSize);
        setState(() {});
      }
    }
  }

  @override
  void initState() {
    super.initState();
    app = context.read<AppState>();
    _pc = PageController(initialPage: app.page - 1);
    app.addListener(_syncFromState);
    app.addListener(_syncInk);
    PageInk.I.onTurn = _go;
    app.setPage(app.page);
  }

  // Jumps requested elsewhere (index, bookmarks, search…) move the PageView.
  int _edition = Quran.edition;

  void _syncFromState() {
    // The font-size slider (page mode) turns the enlarged text on/off and sets its size.
    if (app.pageZoom != _zoom || (_zoom && _pts.length < 2 && (app.zoomSize - _zoomSize).abs() > .3)) {
      final entering = app.pageZoom && !_zoom;
      setState(() {
        _zoom = app.pageZoom;
        _zoomSize = app.zoomSize;
        if (entering) _zoomAnchor = _zoomReported = app.page;
      });
      if (!_zoom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pc.hasClients) _pc.jumpToPage(app.page - 1);
        });
      }
    }
    if (app.edition != _edition) {
      // The PageView is rebuilt for the other edition: put it on the converted page.
      _edition = app.edition;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pc.hasClients) _pc.jumpToPage(app.page - 1);
      });
    }
    if (_zoom && app.page != _zoomReported) {
      setState(() => _zoomAnchor = _zoomReported = app.page);
    }
    if (!_pc.hasClients) return;
    final cur = (_pc.page ?? _pc.initialPage.toDouble()).round() + 1;
    if (cur != app.page) _pc.jumpToPage(app.page - 1);
    if (app.focusAyah != null) {
      final a = Quran.I.byId(app.focusAyah!);
      setState(() => _selected = a.key);
      app.focusAyah = null;
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && _selected == a.key) setState(() => _selected = null);
      });
    }
  }

  @override
  void dispose() {
    app.removeListener(_syncFromState);
    app.removeListener(_syncInk);
    PageInk.I.setActive(false);
    if (PageInk.I.onTurn == _go) PageInk.I.onTurn = null;
    _pc.dispose();
    _focus.dispose();
    _dockHeight.dispose();
    super.dispose();
  }

  void _go(int d) {
    final p = (app.page + d).clamp(1, 604);
    _pc.animateToPage(p - 1, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  // Pages turn only by swiping; a tap anywhere shows or hides the controls.
  void _onTapUp(TapUpDetails d, BoxConstraints c) {
    if (PageInk.I.active) return;
    context.read<ShellController>().toggleChrome();
  }

  // Writing happens on the printed pages only: leaving them ends it.
  void _syncInk() {
    if (PageInk.I.active && (_zoom || app.readingMode != ReadingMode.pages)) PageInk.I.setActive(false);
  }

  Future<void> _longPress(Ayah a) async {
    HapticFeedback.mediumImpact();
    setState(() => _selected = a.key);
    await showAyahActions(context, a, onAyah: (n) {
      if (mounted) setState(() => _selected = n.key);
    });
    if (mounted) setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    // Only what the pages themselves need is watched here; the page number, header
    // and badge rebuild on their own (Consumer below), so turning a page does not
    // rebuild the PageView and the pages around it.
    final st = context.read<AppState>();
    final shell = context.watch<ShellController>();
    final mode = context.select<AppState, ReadingMode>((a) => a.readingMode);
    final stopAyah = context.select<AppState, int?>((a) => a.stopAyah);
    final stopKey = stopAyah == null ? null : Quran.I.byId(stopAyah).key;
    final edition = context.select<AppState, int>((a) => a.edition);
    final material = context.isMaterial;

    // Below the page: the badge's row and the safe area. The dock floats higher than
    // that, over the last lines; the page leaves it that much room.
    final badgeH = material ? 48.0 : 52.0;
    final dockBottom = tabBarExtent(context) + 8;
    final below = badgeH + MediaQuery.paddingOf(context).bottom;
    Widget aboveDock(Widget Function(double inset) build) => ValueListenableBuilder<double>(
          valueListenable: _dockHeight,
          builder: (_, h, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: h == 0 ? 0 : math.max(0, h + dockBottom + 6 - below)),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, inset, _) => build(inset),
          ),
        );

    Widget pageTop(int p) {
    final surah = Quran.I.headerSurahOfPage(p);
    final juz = Quran.I.juzOfPage(p);
    final bm = st.bookmarkOnPage(p) != null;
    return SizedBox(
      height: material ? 56 : 48,
      child: Padding(
        // The iOS row reaches the screen edges so the corners answer too; its
        // controls keep their inset inside their own tap areas.
        padding: material ? const EdgeInsetsDirectional.only(start: 12, end: 12) : EdgeInsets.zero,
        child: material
            ? Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => shell.go(AppTab.fihris),
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(surah.name, style: amiri(19, color: t.ink))),
                  ),
                  Expanded(
                    child: Text(
                      tr('الجزء {0} · الحزب {1}', [ar(juz), ar(Quran.I.hizbOfPage(p))]),
                      textAlign: TextAlign.center,
                      style: sans(13, color: t.muted),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => st.toggleBookmark(p),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                      child: Ribbon(color: t.mushafGold, width: 12, height: 18, inner: bm ? null : t.page),
                    ),
                  ),
                ],
              )
            // Each control answers anywhere in its share of the row (the full
            // height, with room around it), not only on its glyphs.
            : Row(
                // Stretched, so each tap area spans the row's full height.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => shell.go(AppTab.fihris),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 20),
                        child: Row(
                        children: [
                          Flexible(child: Text(surah.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(15, color: t.ink))),
                          const SizedBox(width: 8),
                          Container(
                            width: 12,
                            height: 12,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: t.mushafGold, borderRadius: BorderRadius.circular(3)),
                            child: Text(
                              '‹',
                              style: TextStyle(fontSize: 9, height: 1, fontWeight: FontWeight.w700, color: t.page),
                            ),
                          ),
                        ],
                      ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => shell.go(AppTab.more), // the grid opens the tools (prayer, qibla, adhkar…)
                    child: SizedBox(
                      width: 72,
                      height: double.infinity,
                      child: Center(
                        child: SizedBox(
                          width: 19,
                          height: 19,
                          child: Wrap(
                            spacing: 3,
                            runSpacing: 3,
                            children: [
                              for (var i = 0; i < 4; i++)
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    border: Border.all(color: t.mushafGold, width: 1.5),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        st.toggleBookmark(p);
                        HapticFeedback.selectionClick();
                      },
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 18),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(tr('الجزء {0}', [ar(juz)]), style: sans(15, color: t.ink)),
                            const SizedBox(width: 8),
                            Ribbon(color: t.mushafGold, inner: bm ? t.mushafGold : t.page),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
    }


    final body = _zoom
        ? Listener(
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTapUp: (_) => shell.toggleChrome(),
              child: ZoomedMushaf(
                key: ValueKey(_zoomAnchor),
                initialPage: _zoomAnchor,
                size: _zoomSize,
                pinching: _pts.length >= 2,
                header: pageTop,
                highlight: _selected ?? AudioService.I.currentKey.value,
                stop: stopKey,
                onPage: (q) {
                  _zoomReported = q;
                  if (q != app.page) app.setPage(q);
                },
                onAyahLongPress: _longPress,
              ),
            ),
          )
        : Listener(
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: LayoutBuilder(
      builder: (context, c) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (d) => _onTapUp(d, c),
          child: ListenableBuilder(
            listenable: PageInk.I,
            builder: (context, pageView) => ScrollConfiguration(
              // While writing, a stylus never turns the page; a finger turns it only
              // once a stylus is the one writing.
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: PageInk.I.active
                    ? {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad}
                    : null,
                physics: PageInk.I.fingerDraws ? const NeverScrollableScrollPhysics() : null,
              ),
              child: pageView!,
            ),
            child: PageView.builder(
            key: ValueKey('edition$edition'),
            controller: _pc,
            itemCount: 604,
            // Keeps the pages on both sides built, so their fonts and layout are ready before the swipe.
            allowImplicitScrolling: true,
            // In RTL, the next page is on the left, so a rightward swipe turns forward.
            onPageChanged: (i) {
              app.setPage(i + 1);
              MushafSource.I.prefetch(i + 1);
              // The pages two away are the next ones built during a swipe: prepare them now.
              for (final q in [i + 3, i - 1]) {
                SchedulerBinding.instance.scheduleTask(() => warmMushafPage(q), Priority.idle);
              }
            },
            itemBuilder: (context, i) => ListenableBuilder(
              listenable: Listenable.merge([AudioService.I.currentKey, RecitationFollow.I]),
              builder: (context, _) {
                final playing = AudioService.I.currentKey.value;
                final following = RecitationFollow.I.active ? RecitationFollow.I.current?.ayah.key : null;
                final hl = _selected ?? following ?? playing;
                return switch (mode) {
                  // The binding edge sits on the right of odd pages and the left of even ones, like a book.
                  ReadingMode.pages => Stack(
                    children: [
                      Positioned(
                        top: 0,
                        bottom: 0,
                        left: (i + 1).isEven ? 3 : null,
                        right: (i + 1).isOdd ? 3 : null,
                        child: _BindingEdge(color: t.edge),
                      ),
                      Positioned.fill(
                        child: Padding(
                          padding: EdgeInsets.only(left: (i + 1).isEven ? 12 : 8, right: (i + 1).isOdd ? 12 : 8),
                          // A boundary of its own, so «مشاركة الصفحة كصورة» can take the page with its writing.
                          child: RepaintBoundary(
                            key: pageShotKey(i + 1),
                            child: aboveDock((inset) => MushafPage(
                              page: i + 1,
                              bottomInset: inset,
                              // The page follows a recitation word by word, not with a wash over the ayah.
                              highlight: _selected ?? (following == null ? playing : null),
                              stop: stopKey,
                              onAyahLongPress: _longPress,
                              follow: true,
                              ink: (lines) => InkLayer(edition: edition, page: i + 1, lines: lines),
                            )),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ReadingMode.flow => aboveDock((inset) => FlowPage(page: i + 1, highlight: hl, onAyahLongPress: _longPress, bottomInset: inset)),
                  ReadingMode.tafsir => aboveDock((inset) => TafsirPage(page: i + 1, highlight: hl, onAyahLongPress: _longPress, bottomInset: inset)),
                };
              },
            ),
          ),
          ),
        );
      },
    ),
          );

    // Page badge: right on odd pages, left on even pages (as in the printed Mushaf).
    Widget bottom(int p) => SizedBox(
          height: badgeH,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Align(
              alignment: p.isOdd ? Alignment.centerRight : Alignment.centerLeft,
              child: GestureDetector(onTap: () => _jumpDialog(context), child: PageBadge(page: p)),
            ),
          ),
        );

    // Keyboard: ← next page, → previous page (RTL Mushaf).
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(-1),
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Stack(
          children: [
            Container(
              color: t.page,
              child: SafeArea(
                child: Column(
                  children: [
                    // Hidden while the tap overlay shows its own floating top bar.
                    AnimatedOpacity(
                      opacity: shell.chrome ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: _zoom ? const SizedBox.shrink() : Consumer<AppState>(builder: (_, a, _) => pageTop(a.page)),
                    ),
                    // The Mushaf itself is always right-to-left, whatever the app language.
                    Expanded(child: Directionality(textDirection: TextDirection.rtl, child: body)),
                    if (!_zoom) Consumer<AppState>(builder: (_, a, _) => bottom(a.page)),
                  ],
                ),
              ),
            ),
            // Reciting (التسميع): the dock floats over the page while the overlay is hidden.
            Positioned(
              left: 12,
              right: 12,
              bottom: tabBarExtent(context) + 8,
              child: IgnorePointer(
                ignoring: shell.chrome,
                child: AnimatedOpacity(opacity: shell.chrome ? 0 : 1, duration: const Duration(milliseconds: 200), child: _HeightReporter(height: _dockHeight, child: const RecitationDock())),
              ),
            ),
            // Writing on the page: the pen's tools float at the bottom.
            Positioned(
              left: 12,
              right: 12,
              bottom: tabBarExtent(context) + 8,
              child: ListenableBuilder(
                listenable: Listenable.merge([PageInk.I, WriteRecite.I]),
                builder: (_, _) => !PageInk.I.active
                    ? const SizedBox.shrink()
                    : Center(
                        child: Consumer<AppState>(
                          builder: (_, a, _) => WriteRecite.I.on
                              ? WriteReciteToolbar(page: a.page)
                              : InkToolbar(edition: a.edition, page: a.page),
                        ),
                      ),
              ),
            ),
            // Tap the middle of the page: floating controls over a dimmed page.
            Positioned.fill(
              child: Consumer<AppState>(
                builder: (_, a, _) => MushafOverlay(
                visible: shell.chrome && shell.tab == AppTab.mushaf,
                page: a.page,
                onHide: shell.toggleChrome,
                onJump: () => _jumpDialog(context),
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _jumpDialog(BuildContext context) async {
    final t = context.sk;
    final ctrl = TextEditingController();
    final p = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: t.bg,
        title: Text(tr('الانتقال إلى صفحة'), style: amiri(22, color: t.ink)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: tr('١ – ٦٠٤'),
            hintStyle: sans(14, color: t.faint),
          ),
          onSubmitted: (v) => Navigator.pop(c, _parse(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('إلغاء'), style: sans(14, color: t.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, _parse(ctrl.text)),
            child: Text(tr('انتقال'), style: sans(14, color: t.accent)),
          ),
        ],
      ),
    );
    if (p != null && p >= 1 && p <= 604) _pc.jumpToPage(p - 1);
  }

  int? _parse(String v) {
    final w = v.replaceAllMapped(RegExp(tr('[٠-٩]')), (m) => '${tr('٠١٢٣٤٥٦٧٨٩').indexOf(m[0]!)}');
    return int.tryParse(w.trim());
  }
}

/// «نص متدفق» mode: the page's ayat as continuous justified text at the chosen font size.
class FlowPage extends StatefulWidget {
  const FlowPage({super.key, required this.page, this.highlight, this.onAyahLongPress, this.bottomInset = 0});
  final double bottomInset;
  final int page;
  final String? highlight;
  final AyahCallback? onAyahLongPress;
  @override
  State<FlowPage> createState() => _FlowPageState();
}

class _FlowPageState extends State<FlowPage> {
  final _recognizers = <LongPressGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  LongPressGestureRecognizer _rec(Ayah a) {
    final r = LongPressGestureRecognizer()..onLongPress = () => widget.onAyahLongPress?.call(a);
    _recognizers.add(r);
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final size = context.watch<AppState>().fontSize;
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final children = <Widget>[];
    final spans = <InlineSpan>[];
    void flush() {
      if (spans.isEmpty) return;
      children.add(
        Text.rich(
          TextSpan(children: List.of(spans)),
          textAlign: TextAlign.justify,
          textDirection: TextDirection.rtl,
          style: quranText(size, color: t.ink, height: 2.1),
        ),
      );
      spans.clear();
    }

    for (final a in Quran.I.ayatOnPage(widget.page)) {
      if (a.number == 1) {
        flush();
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SurahHeader(surah: a.surah),
          ),
        );
        if (a.surah != 1 && a.surah != 9) {
          children.add(
            Center(
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Basmala(height: size * 1.25, color: t.ink)),
            ),
          );
        }
      }
      final on = widget.highlight == a.key;
      spans.add(
        TextSpan(
          text: a.text,
          recognizer: _rec(a),
          style: on ? TextStyle(backgroundColor: t.mushafGold.withValues(alpha: .22)) : null,
        ),
      );
      spans.add(const TextSpan(text: ' '));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: AyahMarker(number: ar(a.number), size: size, stop: context.read<AppState>().stopAyah == a.id),
        ),
      );
      spans.add(const TextSpan(text: ' '));
    }
    flush();
    return ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + widget.bottomInset), children: children);
  }
}

/// «آية وتفسيرها» mode: each ayah followed by al-Muyassar.
class TafsirPage extends StatelessWidget {
  const TafsirPage({super.key, required this.page, this.highlight, this.onAyahLongPress, this.bottomInset = 0});
  final double bottomInset;
  final int page;
  final String? highlight;
  final AyahCallback? onAyahLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final size = context.watch<AppState>().fontSize;
    final ayat = Quran.I.ayatOnPage(page);
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(22, 8, 22, 24 + bottomInset),
      itemCount: ayat.length,
      separatorBuilder: (_, _) => Divider(color: t.line, height: 28),
      itemBuilder: (context, i) {
        final a = ayat[i];
        return GestureDetector(
          onLongPress: onAyahLongPress == null ? null : () => onAyahLongPress!(a),
          child: Container(
            color: highlight == a.key ? t.mushafGold.withValues(alpha: .15) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (a.number == 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SurahHeader(surah: a.surah),
                  ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${a.text} '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: AyahMarker(number: ar(a.number), size: size * .9),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: quranText(size * .9, color: t.ink, height: 2),
                ),
                const SizedBox(height: 8),
                FutureBuilder<(String, String?)>(
                  future: TafsirService.I.ayah(16, a),
                  builder: (context, s) => Text(
                    s.hasData ? s.data!.$1 : (s.hasError ? tr('التفسير يحتاج اتصالاً أو تحميله من «التحميلات».') : '…'),
                    style: sans(15, color: t.body, height: 1.9),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// Keeps the toast helper imported for screens that compose this file.
void mushafToast(BuildContext c, String m) => toast(c, m);

/// Tells [height] how tall its child is laid out, after each change.
class _HeightReporter extends SingleChildRenderObjectWidget {
  const _HeightReporter({required this.height, required super.child});
  final ValueNotifier<double> height;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeightReporter(height);
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.height);
  final ValueNotifier<double> height;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == height.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) height.value = size.height;
    });
  }
}

/// Double gold rule along the binding side of the page.
class _BindingEdge extends StatelessWidget {
  const _BindingEdge({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 1.4, color: color),
          const SizedBox(width: 2),
          Container(width: .8, color: color.withValues(alpha: .7)),
        ],
      );
}
