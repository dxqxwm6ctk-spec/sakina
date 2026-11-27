import 'dart:ui' as ui;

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
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _TopBar(page: page),
              const SizedBox(height: 12),
              const _PrayerStrip(),
            ]),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: tabBarH + 10,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _PageRow(page: page, onJump: onJump),
              const SizedBox(height: 10),
              _PlayerBar(page: page),
            ]),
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
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
    final s = Quran.I.headerSurahOfPage(page);
    return SizedBox(
      height: 56,
      child: Row(children: [
        GlassBox(
          radius: 28,
          child: SizedBox(width: 56, height: 56, child: _IconBtn(icon: Icons.sort_rounded, label: 'الفهرس', size: 28, onTap: () => shell.go(AppTab.fihris))),
        ),
        Expanded(
          child: Text('سورة ${s.name}',
              textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(19, w: FontWeight.w600, color: glassInk(context))),
        ),
        GlassBox(
          radius: 28,
          child: SizedBox(
            height: 56,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(width: 6),
              _IconBtn(icon: Icons.search_rounded, label: 'البحث', size: 28, onTap: () => _push(context, const SearchScreen())),
              _IconBtn(icon: Icons.settings, label: 'الإعدادات', size: 28, onTap: () => _push(context, const SettingsScreen())),
              const SizedBox(width: 6),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _PrayerStrip extends StatelessWidget {
  const _PrayerStrip();
  @override
  Widget build(BuildContext context) {
    final prayer = context.watch<PrayerService>();
    final ink = glassInk(context), muted = glassMuted(context), gold = glassGold(context);
    final now = DateTime.now();
    final slots = prayer.today.where((s) => s.key != 'sunrise').toList();
    final current = slots.where((s) => !s.time.isAfter(now)).lastOrNull;
    final next = prayer.next;
    return GlassBox(
      radius: 22,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        if (current != null) ...[
          Icon(Icons.wb_sunny_outlined, size: 18, color: gold),
          const SizedBox(width: 8),
          Text(current.name, style: sans(15, w: FontWeight.w700, color: ink)),
          const SizedBox(width: 6),
          Text('· منذ ${arCountdown(now.difference(current.time))}', style: sans(14, color: muted)),
        ],
        const Spacer(),
        Icon(Icons.wb_sunny_outlined, size: 18, color: gold),
        const SizedBox(width: 8),
        Text(next.name, style: sans(14, color: muted)),
        const SizedBox(width: 6),
        Text('بعد ${arCountdown(next.time.difference(now))}', style: sans(15, w: FontWeight.w700, color: ink)),
      ]),
    );
  }
}

class _PageRow extends StatelessWidget {
  const _PageRow({required this.page, required this.onJump});
  final int page;
  final VoidCallback onJump;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final shell = context.read<ShellController>();
    final s = Quran.I.headerSurahOfPage(page);
    return SizedBox(
      height: 56,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          flex: 5,
          child: GestureDetector(
            onTap: () => shell.go(AppTab.fihris),
            child: GlassBox(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Icon(Icons.menu_book_rounded, size: 20, color: t.ink),
                const SizedBox(width: 10),
                Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: amiri(19, color: t.ink, height: 1.2))),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: GestureDetector(
            onTap: onJump,
            child: GlassBox(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('الصفحة ${ar(page)}', style: sans(15, w: FontWeight.w600, color: t.gold)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(value: page / 604, minHeight: 3, backgroundColor: t.line, valueColor: AlwaysStoppedAnimation(t.gold)),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GlassBox(radius: 28, child: _IconBtn(icon: Icons.more_horiz_rounded, label: 'المزيد', onTap: () => _moreSheet(context, page))),
        const SizedBox(width: 8),
        GlassBox(radius: 28, child: _IconBtn(icon: Icons.text_fields_rounded, label: 'خيارات القراءة', onTap: () => _readingSheet(context))),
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
        ? 'سورة ${Quran.I.surah(audio.surah!).name} · الآية ${ar(audio.currentAyah)}'
        : 'تشغيل من الصفحة ${ar(page)}';
    return GlassBox(
      radius: 30,
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((audio.playingReciter ?? audio.reciter).name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(15, w: FontWeight.w600, color: t.ink)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(12, color: t.muted)),
          ]),
        ),
        _IconBtn(icon: Icons.skip_next_rounded, label: 'الآية السابقة', onTap: loaded ? audio.prev : () {}),
        GestureDetector(
          onTap: () => loaded ? audio.toggle() : audio.playFrom(Quran.I.firstAyahOnPage(page)),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: t.gold, shape: BoxShape.circle),
            child: audio.loading
                ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 30),
          ),
        ),
        _IconBtn(icon: Icons.skip_previous_rounded, label: 'الآية التالية', onTap: loaded ? audio.next : () {}),
        Stack(alignment: Alignment.center, children: [
          _IconBtn(icon: Icons.repeat_rounded, label: 'تكرار الآية', size: 22, onTap: audio.cycleRepeat),
          if (audio.repeatEach > 1)
            Positioned(bottom: 8, child: Text('×${ar(audio.repeatEach)}', style: sans(9, w: FontWeight.w600, color: t.gold))),
        ]),
        if (loaded) _IconBtn(icon: Icons.stop_rounded, label: 'إيقاف', size: 22, onTap: audio.stop),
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

void _readingSheet(BuildContext context) => _sheet(context, 'خيارات القراءة', [const _ReadingOptions()]);

class _ReadingOptions extends StatelessWidget {
  const _ReadingOptions();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final dark = app.appearance == Appearance.night;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('طريقة القراءة', style: sans(13, color: t.muted)),
      const SizedBox(height: 8),
      Segmented<ReadingMode>(
        height: 38,
        options: const [(ReadingMode.pages, 'صفحات'), (ReadingMode.flow, 'نص متدفق'), (ReadingMode.tafsir, 'مع التفسير')],
        value: app.readingMode,
        onChanged: app.setReadingMode,
      ),
      const SizedBox(height: 18),
      Row(children: [
        Text('حجم الخط', style: sans(13, color: t.muted)),
        const Spacer(),
        Text(ar(app.fontSize.round()), style: sans(13, color: t.muted)),
      ]),
      Slider(min: 18, max: 36, divisions: 18, value: app.fontSize, activeColor: t.gold, onChanged: app.setFontSize),
      Text('لنص متدفق ومع التفسير؛ صفحات المصحف تتسع للشاشة تلقائياً.', style: sans(11, color: t.faint)),
      const SizedBox(height: 16),
      Text('لون الصفحة', style: sans(13, color: t.muted)),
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
  _sheet(context, 'المزيد', [
    GroupCard(children: [
      row(bookmarked ? Icons.bookmark_remove_rounded : Icons.bookmark_add_rounded, bookmarked ? 'إزالة علامة الصفحة' : 'علامة على هذه الصفحة',
          () => app.toggleBookmark(page)),
      if (stop != null)
        row(Icons.flag_rounded, 'الانتقال إلى علامة التوقف', () => shell.openPage(context, stop.page, ayahId: stop.id),
            sub: '${Quran.I.surah(stop.surah).name} · الآية ${ar(stop.number)}'),
      row(Icons.menu_book_outlined, 'تفسير الصفحة', () => nav.push(MaterialPageRoute(builder: (_) => TafsirScreen(ayah: Quran.I.firstAyahOnPage(page))))),
      row(Icons.track_changes_rounded, 'الختمة والورد', () => nav.push(MaterialPageRoute(builder: (_) => const KhatmaScreen()))),
    ]),
  ]);
}
