import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/quran.dart';
import '../../services/audio.dart';
import '../../services/prayer.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../khatma_screen.dart';
import '../search_screen.dart';
import '../settings_screen.dart';
import '../shell.dart';
import '../tafsir_screen.dart';
import '../../l10n/tr.dart';
import 'browse_pages.dart';
import 'reciter_sheet.dart';
import '../../services/recitation_follow.dart';
import 'follow_bar.dart';
import 'ink_layer.dart' show PageInk;
import 'write_recite.dart' show WriteRecite;
import 'page_share.dart';

/// Floating controls shown over the Mushaf when the middle of the page is tapped:
/// index, title, search and settings on top; the prayer strip; surah, page progress,
/// more and reading options; and a recitation bar for the current page.
/// The page behind is dimmed; tapping the dimmed page hides the controls.
class MushafOverlay extends StatelessWidget {
  const MushafOverlay({super.key, required this.visible, required this.page, required this.onHide, required this.onJump});
  final bool visible;
  final int page;
  final VoidCallback onHide;
  final VoidCallback onJump;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final mq = MediaQuery.of(context);
    final tabBarH = tabBarExtent(context);
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onHide,
              child: ColoredBox(color: t.page.withValues(alpha: t.dark ? .62 : .55)),
            ),
          ),
          Positioned(
            top: mq.padding.top + 8,
            left: 16,
            right: 16,
            child: _TopBar(page: page),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: tabBarH + 10,
            // One panel: the page and its ruler, then listening to a reciter or
            // reciting yourself (التسميع) — switching changes only the last row.
            child: GlassBox(
              radius: 28,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _PageScrubber(page: page, onJump: onJump),
                ListenableBuilder(
                  listenable: RecitationFollow.I,
                  builder: (context, _) {
                    final f = RecitationFollow.I;
                    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (f.supported) ...[
                        const SizedBox(height: 10),
                        _ModeSwitch(reciting: f.open),
                      ],
                      const SizedBox(height: 4),
                      f.open ? const RecitationRow() : _PlayerBar(page: page),
                    ]);
                  },
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Frosted pill used by every control in the overlay.
class GlassBox extends StatelessWidget {
  const GlassBox({super.key, required this.child, this.radius = 28, this.padding = EdgeInsets.zero, this.height});
  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final dark = context.sk.dark;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .4 : .1), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            height: height,
            padding: padding,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF2B2B2B).withValues(alpha: .74) : Colors.white.withValues(alpha: .72),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: dark ? Colors.white.withValues(alpha: .09) : Colors.black.withValues(alpha: .06)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Text/icon colours on the glass pills (same as the tab bar).
Color glassInk(BuildContext c) => c.sk.dark ? const Color(0xFFF4F4F4) : const Color(0xFF1C1C1E);
Color glassMuted(BuildContext c) => c.sk.dark ? const Color(0xFFA6A6A6) : const Color(0xFF6E6E73);
Color glassGold(BuildContext c) => c.sk.dark ? const Color(0xFFD9B26F) : const Color(0xFFA67C3D);

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.label, required this.onTap, this.size = 24});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      icon: Icon(icon, size: size, color: glassInk(context)),
      constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
    );
  }
}

void _push(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

class _TopBar extends StatelessWidget {
  const _TopBar({required this.page});
  final int page;
  @override
  Widget build(BuildContext context) {
    final shell = context.read<ShellController>();
    return SizedBox(
      height: 48,
      child: Row(children: [
        GlassBox(
          radius: 24,
          child: SizedBox(width: 48, height: 48, child: _IconBtn(icon: Icons.sort_rounded, label: tr('الفهرس'), size: 24, onTap: () => shell.go(AppTab.fihris))),
        ),
        const SizedBox(width: 10),
        // Where you are, and the prayer times under it.
        Expanded(child: _TitleBlock(page: page)),
        const SizedBox(width: 8),
        GlassBox(
          radius: 24,
          child: SizedBox(
            height: 48,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(width: 2),
              _IconBtn(icon: Icons.more_horiz_rounded, label: tr('المزيد'), size: 22, onTap: () => _moreSheet(context, page)),
              _IconBtn(icon: Icons.text_fields_rounded, label: tr('خيارات القراءة'), size: 22, onTap: () => _readingSheet(context)),
              _IconBtn(icon: Icons.search_rounded, label: tr('البحث'), size: 22, onTap: () => _push(context, const SearchScreen())),
              _IconBtn(icon: Icons.settings, label: tr('الإعدادات'), size: 22, onTap: () => _push(context, const SettingsScreen())),
              const SizedBox(width: 2),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// «التوبة · ص ٢٠٤» with the prayer just passed and the next one under it.
class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.page});
  final int page;
  @override
  Widget build(BuildContext context) {
    final prayer = context.watch<PrayerService>();
    final ink = glassInk(context), muted = glassMuted(context), gold = glassGold(context);
    final now = DateTime.now();
    final slots = prayer.today.where((s) => s.key != 'sunrise').toList();
    final current = slots.where((s) => !s.time.isAfter(now)).lastOrNull;
    final next = prayer.next;
    final s = Quran.I.headerSurahOfPage(page);
    return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('{0} · ص {1}', [s.name, ar(page)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(17, w: FontWeight.w700, color: ink, height: 1.25)),
      Text.rich(
        // The next prayer first, so a narrow line cuts the one that has passed.
        TextSpan(children: [
          TextSpan(text: tr('{0} بعد {1}', [next.name, arCountdown(next.time.difference(now))]), style: TextStyle(color: gold, fontWeight: FontWeight.w600)),
          if (current != null) TextSpan(text: tr(' · {0} منذ {1}', [current.name, arCountdown(now.difference(current.time))])),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: sans(12, color: muted, height: 1.3),
      ),
    ]);
  }
}

/// «استماع | تسميع»: what the bar at the bottom of the overlay controls.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.reciting});
  final bool reciting;
  @override
  Widget build(BuildContext context) {
    final ink = glassInk(context), gold = glassGold(context);
    Widget seg(String label, IconData icon, bool on, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: on ? null : onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 32,
              decoration: BoxDecoration(color: on ? gold.withValues(alpha: .22) : Colors.transparent, borderRadius: BorderRadius.circular(14)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 16, color: on ? gold : ink.withValues(alpha: .65)),
                const SizedBox(width: 6),
                Text(label, style: sans(13, w: FontWeight.w600, color: on ? gold : ink.withValues(alpha: .65))),
              ]),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(17)),
      child: Row(children: [
        seg(tr('استماع'), Icons.headphones_rounded, !reciting, () => RecitationFollow.I.closeDock()),
        seg(tr('تسميع'), Icons.mic_rounded, reciting, () => openRecitation(context)),
      ]),
    );
  }
}

class _PlayerBar extends StatelessWidget {
  const _PlayerBar({required this.page});
  final int page;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final audio = context.watch<AudioService>();
    final loaded = audio.surah != null;
    final playing = loaded && audio.player.playing;
    final sub = loaded && audio.clipTitle == null
        ? tr('سورة {0} · الآية {1}', [Quran.I.surah(audio.surah!).name, ar(audio.currentAyah)])
        : tr('تشغيل من الصفحة {0}', [ar(page)]);
    return SizedBox(
      height: 66, // same as the recitation row, so switching does not move the panel
      child: Row(children: [
        // The reciter's name opens the reciter picker.
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showReciterSheet(context),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text((audio.playingReciter ?? audio.reciter).name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(14, w: FontWeight.w600, color: t.ink))),
                Icon(Icons.expand_more_rounded, size: 18, color: t.muted),
              ]),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(12, color: t.muted)),
            ]),
          ),
        ),
        _IconBtn(icon: Icons.skip_next_rounded, label: tr('الآية السابقة'), onTap: loaded ? audio.prev : () {}),
        GestureDetector(
          onTap: () => loaded ? audio.toggle() : audio.playFrom(Quran.I.firstAyahOnPage(page)),
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: t.gold, shape: BoxShape.circle),
            child: audio.loading
                ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 30),
          ),
        ),
        _IconBtn(icon: Icons.skip_previous_rounded, label: tr('الآية التالية'), onTap: loaded ? audio.next : () {}),
        Stack(alignment: Alignment.center, children: [
          _IconBtn(icon: Icons.repeat_rounded, label: tr('تكرار الآية'), size: 22, onTap: audio.cycleRepeat),
          if (audio.repeatEach > 1)
            Positioned(bottom: 8, child: Text('×${ar(audio.repeatEach)}', style: sans(9, w: FontWeight.w600, color: t.gold))),
        ]),
        if (loaded) _IconBtn(icon: Icons.stop_rounded, label: tr('إيقاف'), size: 22, onTap: audio.stop),
      ]),
    );
  }
}

// ---------------------------------------------------------------- sheets

Future<void> _sheet(BuildContext context, String title, List<Widget> children) => showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (c) {
        final t = c.sk;
        return Container(
          decoration: BoxDecoration(color: t.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 14),
            Text(title, style: amiri(22, color: t.ink)),
            const SizedBox(height: 12),
            ...children,
          ]),
        );
      },
    );

void _readingSheet(BuildContext context) => _sheet(context, tr('خيارات القراءة'), [const _ReadingOptions()]);

class _ReadingOptions extends StatelessWidget {
  const _ReadingOptions();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final dark = app.appearance == Appearance.night;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('طريقة القراءة'), style: sans(13, color: t.muted)),
      const SizedBox(height: 8),
      Segmented<ReadingMode>(
        height: 38,
        options: [(ReadingMode.pages, tr('صفحات')), (ReadingMode.flow, tr('نص متدفق')), (ReadingMode.tafsir, tr('مع التفسير'))],
        value: app.readingMode,
        onChanged: app.setReadingMode,
      ),
      const SizedBox(height: 18),
      if (app.readingMode == ReadingMode.pages) ...[
        // Page mode: the smallest step is the printed page; larger steps reflow the text bigger.
        Row(children: [
          Text(tr('حجم الخط'), style: sans(13, color: t.muted)),
          const Spacer(),
          Text(app.pageZoom ? ar(app.zoomSize.round()) : tr('صفحة كاملة'), style: sans(13, color: t.muted)),
        ]),
        Slider(
          min: 22,
          max: 60,
          divisions: 19,
          value: app.pageZoom ? app.zoomSize.clamp(22.0, 60.0) : 22,
          activeColor: t.gold,
          onChanged: (v) => v <= 22 ? app.setPageZoom(false) : app.setPageZoom(true, v),
        ),
        Text(tr('أقصى اليمين صفحة المصحف كاملة؛ كبّر لتصير الآيات نصاً كبيراً بالتمرير. يمكنك أيضاً التكبير بإصبعين.'), style: sans(11, color: t.faint)),
      ] else ...[
        Row(children: [
          Text(tr('حجم الخط'), style: sans(13, color: t.muted)),
          const Spacer(),
          Text(ar(app.fontSize.round()), style: sans(13, color: t.muted)),
        ]),
        Slider(min: 18, max: 36, divisions: 18, value: app.fontSize, activeColor: t.gold, onChanged: app.setFontSize),
      ],
      const SizedBox(height: 16),
      Text(tr('لون الصفحة'), style: sans(13, color: t.muted)),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i <= pageTints.length; i++)
          GestureDetector(
            onTap: () => app.setPageTint(i),
            child: Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: (i == pageTints.length ? dark : (!dark && app.appearance != Appearance.auto && app.pageTint == i)) ? t.gold : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i == pageTints.length ? const Color(0xFF0C0B09) : pageTints[i],
                  border: Border.all(color: t.line),
                ),
              ),
            ),
          ),
      ]),
    ]);
  }
}

void _moreSheet(BuildContext context, int page) {
  final app = context.read<AppState>();
  final shell = context.read<ShellController>();
  final nav = Navigator.of(context);
  final stop = app.stopAyah == null ? null : Quran.I.byId(app.stopAyah!);
  final bookmarked = app.bookmarkOnPage(page) != null;
  Widget row(IconData icon, String label, VoidCallback onTap, {String? sub}) => Builder(
        builder: (c) => RowTile(
          label: label,
          sub: sub,
          chevron: true,
          trailing: Icon(icon, color: c.sk.gold, size: 20),
          onTap: () {
            Navigator.pop(c);
            onTap();
          },
        ),
      );
  _sheet(context, tr('المزيد'), [
    GroupCard(children: [
      row(bookmarked ? Icons.bookmark_remove_rounded : Icons.bookmark_add_rounded, bookmarked ? tr('إزالة علامة الصفحة') : tr('علامة على هذه الصفحة'),
          () => app.toggleBookmark(page)),
      if (stop != null)
        row(Icons.flag_rounded, tr('الانتقال إلى علامة التوقف'), () => shell.openPage(context, stop.page, ayahId: stop.id),
            sub: tr('{0} · الآية {1}', [Quran.I.surah(stop.surah).name, ar(stop.number)])),
      if (app.readingMode == ReadingMode.pages && !app.pageZoom) ...[
        row(Icons.draw_rounded, tr('الكتابة على الصفحة'), () {
          PageInk.I.setActive(true);
          if (shell.chrome) shell.toggleChrome();
        }, sub: tr('بالقلم أو بالإصبع: اكتب وظلّل وامسح')),
        row(Icons.edit_note_rounded, tr('التسميع بالكتابة'), () {
          WriteRecite.I.start();
          if (shell.chrome) shell.toggleChrome();
        }, sub: tr('تخفت الصفحة، فاكتب الآيات من حفظك بالقلم لتظهر كلمةً كلمة')),
        if (PageInk.I.pages(app.edition).isNotEmpty)
          row(
            PageInk.I.visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            PageInk.I.visible ? tr('إخفاء الكتابة') : tr('إظهار الكتابة'),
            () => PageInk.I.setVisible(!PageInk.I.visible),
            sub: PageInk.I.visible ? tr('صفحات نظيفة للقراءة؛ لا يُحذف شيء') : null,
          ),
        row(Icons.ios_share_rounded, tr('مشاركة الصفحة كصورة'), () => sharePageImage(context, page),
            sub: PageInk.I.strokes(PageInk.key(app.edition, page)).isNotEmpty && PageInk.I.visible ? tr('مع كتابتك عليها') : null),
      ],
      row(Icons.menu_book_outlined, tr('تفسير الصفحة'), () => nav.push(MaterialPageRoute(builder: (_) => TafsirScreen(ayah: Quran.I.firstAyahOnPage(page))))),
      row(Icons.track_changes_rounded, tr('الختمة والورد'), () => nav.push(MaterialPageRoute(builder: (_) => const KhatmaScreen()))),
    ]),
  ]);
}

/// «وضع التصفح»: surah, page and juz over a tick ruler; drag it right or left to run
/// through the pages (one tick per page), with a light tick of haptics per page.
/// Pages per pixel multiplier for the page ruler at a finger speed in px/ms:
/// 1× up to an easy drag (~0.25), ~6× at 1 px/ms, capped at 12× for a swipe.
double scrubAcceleration(double pxPerMs) => (1 + math.pow(math.max(0, pxPerMs - .25), 1.4) * 7).clamp(1.0, 12.0).toDouble();

class _PageScrubber extends StatefulWidget {
  const _PageScrubber({required this.page, required this.onJump});
  final int page;
  final VoidCallback onJump;
  @override
  State<_PageScrubber> createState() => _PageScrubberState();
}

class _PageScrubberState extends State<_PageScrubber> with SingleTickerProviderStateMixin {
  static const _gap = 15.0; // px per page at a slow drag
  double? _drag; // fractional page while dragging
  double _start = 0;
  Duration? _lastT; // time of the previous drag update

  // A flick carries on and eases out.
  late final AnimationController _fling = AnimationController(vsync: this)..addListener(_onFling);
  double _flingFrom = 0, _flingTo = 0;

  @override
  void dispose() {
    _fling.dispose();
    super.dispose();
  }

  /// Pages per pixel grows with the finger's speed: a slow drag moves page by
  /// page, a quick one sweeps through the Mushaf (up to ~12× faster).
  final _clock = Stopwatch()..start(); // when the platform gives no timestamp

  double _accel(double dx, Duration? stamp) {
    final t = stamp ?? _clock.elapsed;
    final last = _lastT;
    _lastT = t;
    if (last == null) return 1;
    final ms = (t - last).inMicroseconds / 1000;
    if (ms <= 0) return 1;
    return scrubAcceleration(dx.abs() / ms);
  }

  void _onFling() {
    final v = _flingFrom + (_flingTo - _flingFrom) * Curves.easeOutCubic.transform(_fling.value);
    setState(() => _drag = v);
    _go(v);
    if (_fling.isCompleted) setState(() => _drag = null);
  }

  void _go(double v) {
    final p = v.round().clamp(1, 604);
    final app = context.read<AppState>();
    if (p != app.page) {
      HapticFeedback.selectionClick();
      app.setPage(p, record: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = _drag ?? widget.page.toDouble();
    final p = value.round().clamp(1, 604);
    final s = Quran.I.headerSurahOfPage(p);
    final ink = glassInk(context), muted = glassMuted(context), gold = glassGold(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) {
        _fling.stop();
        _lastT = null;
        setState(() => _drag = _start = _drag ?? widget.page.toDouble());
      },
      // The ruler follows the finger, faster the faster it moves; later pages
      // lie to the left, as in the printed Mushaf.
      onHorizontalDragUpdate: (d) {
        final k = _accel(d.delta.dx, d.sourceTimeStamp);
        final v = ((_drag ?? _start) + d.delta.dx / _gap * k).clamp(1.0, 604.0);
        setState(() => _drag = v);
        _go(v);
      },
      onHorizontalDragEnd: (d) {
        final from = _drag ?? widget.page.toDouble();
        final vel = d.primaryVelocity ?? 0; // px per second
        if (vel.abs() > 500) {
          // Momentum: the faster the flick, the further it carries.
          final pages = vel / _gap * .18 * (1 + vel.abs() / 2500);
          _flingFrom = from;
          _flingTo = (from + pages).clamp(1.0, 604.0);
          _fling
            ..duration = Duration(milliseconds: (350 + vel.abs() / 8).clamp(350, 900).round())
            ..forward(from: 0);
          return;
        }
        _go(from);
        setState(() => _drag = null);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            // Surah name: opens «وضع التصفح» (all pages as thumbnails).
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: GestureDetector(
                  onTap: () => openBrowsePages(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(color: gold.withValues(alpha: .16), borderRadius: BorderRadius.circular(16)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.auto_stories_rounded, size: 16, color: gold),
                      const SizedBox(width: 6),
                      Flexible(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(14, w: FontWeight.w700, color: gold))),
                    ]),
                  ),
                ),
              ),
            ),
            GestureDetector(
              onTap: widget.onJump,
              child: Text(tr('الصفحة {0}', [ar(p)]), style: amiri(24, color: gold, height: 1.2)),
            ),
            Expanded(child: Text(tr('الجزء {0}', [ar(Quran.I.juzOfPage(p))]), textAlign: TextAlign.end, maxLines: 1, style: sans(13, color: muted))),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 28,
            child: CustomPaint(size: Size.infinite, painter: _Ruler(value: value, gap: _gap, tick: ink.withValues(alpha: .35), mark: gold)),
          ),
        ]),
      ),
    );
  }
}

class _Ruler extends CustomPainter {
  _Ruler({required this.value, required this.gap, required this.tick, required this.mark});
  final double value, gap;
  final Color tick, mark;
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final p = Paint()
      ..color = tick
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final n = (size.width / gap / 2).ceil() + 1;
    final base = value.floor();
    final frac = value - base;
    for (var i = -n; i <= n; i++) {
      final page = base + i;
      if (page < 1 || page > 604) continue;
      // Higher pages sit to the left of the centre.
      final x = cx - (i - frac) * gap;
      if (x < 0 || x > size.width) continue;
      final edge = (1 - ((x - cx).abs() / cx)).clamp(0.25, 1.0);
      p.color = tick.withValues(alpha: tick.a * edge);
      final h = page % 5 == 0 ? size.height * .7 : size.height * .5;
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), p);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, size.height / 2), width: 5, height: size.height), const Radius.circular(3)),
      Paint()..color = mark,
    );
  }

  @override
  bool shouldRepaint(_Ruler o) => o.value != value || o.tick != tick || o.mark != mark;
}
