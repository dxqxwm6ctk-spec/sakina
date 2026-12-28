import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/quran.dart';
import '../services/audio.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../widgets/desktop.dart';
import '../widgets/common.dart';
import 'hifz/hifz_screen.dart';
import 'index_screen.dart';
import 'listen_screen.dart';
import 'more_screen.dart';
import 'mushaf/mushaf_screen.dart';
import 'today_screen.dart';
import '../l10n/tr.dart';

enum AppTab { mushaf, fihris, hifz, today, more }

final tabLabels = {
  AppTab.mushaf: tr('المصحف'),
  AppTab.fihris: tr('الفهرس'),
  AppTab.hifz: tr('الحفظ'),
  AppTab.today: tr('اليوم'),
  AppTab.more: tr('الأدوات'),
};

class ShellController extends ChangeNotifier {
  AppTab tab = AppTab.mushaf;
  bool chrome = false; // tab bar shown over the Mushaf
  int splashTick = 0;

  void go(AppTab t) {
    tab = t;
    chrome = false;
    notifyListeners();
  }

  void replaySplash() {
    splashTick++;
    notifyListeners();
  }

  void toggleChrome() {
    chrome = !chrome;
    notifyListeners();
  }

  /// Opens the Mushaf at a page (used by index, bookmarks, search, hifz tasks…).
  void openPage(BuildContext context, int page, {int? ayahId}) {
    context.read<AppState>().jumpTo(page, ayahId: ayahId);
    Navigator.of(context).popUntil((r) => r.isFirst);
    go(AppTab.mushaf);
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = context.watch<ShellController>();
    final keepAwake = context.select<AppState, bool>((a) => a.keepAwake);
    final showClock = context.select<AppState, bool>((a) => a.showClock);
    final t = context.sk;
    final onMushaf = shell.tab == AppTab.mushaf;
    final showTabs = !onMushaf || shell.chrome;
    WakelockPlus.toggle(enable: onMushaf && keepAwake).catchError((_) {});
    AudioService.I.askDownload = (label) => askDownloadDialog(context, label);
    // «إظهار الساعة»: when off, the status bar (clock) is hidden while reading.
    SystemChrome.setEnabledSystemUIMode(onMushaf && !showClock ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    const pages = {
      AppTab.mushaf: MushafScreen(),
      AppTab.fihris: IndexScreen(),
      AppTab.hifz: HifzScreen(),
      AppTab.today: TodayScreen(),
      AppTab.more: MoreScreen(),
    };
    final material = context.isMaterial;
    if (desktopWide(context)) {
      // A window: the sections sit in a side rail, and every section but the
      // Mushaf keeps a readable column in the middle instead of stretching.
      return Scaffold(
        backgroundColor: onMushaf ? t.page : t.bg,
        body: Row(children: [
          _SideRail(shell: shell),
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: IndexedStack(index: shell.tab.index, children: [
                  for (final tab in AppTab.values) tab == AppTab.mushaf ? pages[tab]! : DesktopColumn(child: pages[tab]!),
                ]),
              ),
              if (!onMushaf)
                const Positioned(left: 0, right: 0, bottom: 8, child: DesktopColumn(child: MiniPlayer())),
            ]),
          ),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: onMushaf ? t.page : t.bg,
      body: Stack(children: [
        Positioned.fill(child: IndexedStack(index: shell.tab.index, children: [for (final tab in AppTab.values) pages[tab]!])),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            offset: showTabs ? Offset.zero : const Offset(0, 1.2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // On the Mushaf, the recitation bar lives in the tap overlay instead.
              if (!onMushaf) const MiniPlayer(),
              material ? _MaterialNav(shell: shell) : _TabBar(shell: shell),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Height the floating tab bar takes from the bottom of the screen (bar + gap below it).
double tabBarExtent(BuildContext context) {
  if (desktopWide(context)) return 64; // room for the mini player; the tabs are in the side rail
  final bottom = MediaQuery.paddingOf(context).bottom;
  return context.isMaterial ? 80 + bottom : 64 + math.max(bottom, 10.0) + 4;
}

/// Filled icon for each section (four rounded tiles for «المزيد»).
Widget _tabIcon(AppTab tab, Color c) => switch (tab) {
      AppTab.mushaf => Icon(Icons.menu_book_rounded, size: 27, color: c),
      AppTab.fihris => Icon(Icons.view_list_rounded, size: 27, color: c),
      AppTab.hifz => Icon(Icons.school_rounded, size: 27, color: c),
      AppTab.today => Icon(Icons.wb_twilight_rounded, size: 27, color: c),
      AppTab.more => SizedBox(
          width: 27,
          height: 27,
          child: Padding(
            padding: const EdgeInsets.all(2.5),
            child: GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [for (var i = 0; i < 4; i++) DecoratedBox(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3.5)))],
            ),
          ),
        ),
    };

/// Floating frosted tab bar: a translucent pill with filled white icons and labels; the
/// active section sits on a darker inner pill with its icon and label in gold.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.shell});
  final ShellController shell;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 10.0);
    final dark = t.dark;
    final barColor = dark ? const Color(0xFF2B2B2B).withValues(alpha: .74) : const Color(0xFFFFFFFF).withValues(alpha: .72);
    final activeColor = dark ? const Color(0xFF111111).withValues(alpha: .88) : const Color(0xFF000000).withValues(alpha: .07);
    final ink = dark ? const Color(0xFFF4F4F4) : const Color(0xFF1C1C1E);
    final gold = dark ? const Color(0xFFD9B26F) : const Color(0xFFA67C3D);
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 4, 14, bottom),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .45 : .12), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              height: 64,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: dark ? Colors.white.withValues(alpha: .09) : Colors.black.withValues(alpha: .06)),
              ),
              child: Row(children: [
                for (final tab in AppTab.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: shell.tab == tab,
                      label: tabLabels[tab],
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => shell.go(tab),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            color: shell.tab == tab ? activeColor : Colors.transparent,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            _tabIcon(tab, shell.tab == tab ? gold : ink),
                            const SizedBox(height: 3),
                            Text(
                              tabLabels[tab]!,
                              maxLines: 1,
                              style: sans(13, color: shell.tab == tab ? gold : ink, w: FontWeight.w600, height: 1.1),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop: the sections down the side of the window (on the right in Arabic).
class _SideRail extends StatelessWidget {
  const _SideRail({required this.shell});
  final ShellController shell;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Container(
      width: 96,
      decoration: BoxDecoration(
        color: t.dark ? const Color(0xFF141414) : t.soft,
        border: BorderDirectional(end: BorderSide(color: t.line, width: 1)),
      ),
      child: SafeArea(
        child: Column(children: [
          const SizedBox(height: 22),
          Text(tr('مصحف يقين'), style: TextStyle(fontFamily: 'Amiri', fontSize: 26, height: 1.2, color: t.gold, fontWeight: FontWeight.w700)),
          const SizedBox(height: 26),
          for (final tab in AppTab.values) _RailItem(tab: tab, shell: shell),
        ]),
      ),
    );
  }
}

class _RailItem extends StatefulWidget {
  const _RailItem({required this.tab, required this.shell});
  final AppTab tab;
  final ShellController shell;
  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final on = widget.shell.tab == widget.tab;
    final c = on ? t.gold : (hover ? t.ink : t.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Semantics(
        button: true,
        selected: on,
        label: tabLabels[widget.tab],
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => hover = true),
          onExit: (_) => setState(() => hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.shell.go(widget.tab),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: double.infinity,
              height: 68,
              decoration: BoxDecoration(
                color: on ? t.hl : (hover ? t.ink.withValues(alpha: .05) : Colors.transparent),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                _tabIcon(widget.tab, c),
                const SizedBox(height: 4),
                Text(tabLabels[widget.tab]!, maxLines: 1, style: sans(12.5, color: c, w: on ? FontWeight.w700 : FontWeight.w500, height: 1.1)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Material 3 navigation bar (Android design A2/A3): pill indicator behind the icon.
class _MaterialNav extends StatelessWidget {
  const _MaterialNav({required this.shell});
  final ShellController shell;

  Widget _icon(AppTab tab, Color c) => switch (tab) {
        AppTab.mushaf => Diamond(size: 12, color: c, outline: true, stroke: 2),
        AppTab.fihris => Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 3; i++) Container(width: 16, height: 2, margin: const EdgeInsets.symmetric(vertical: 1.5), color: c)
          ]),
        AppTab.hifz => Container(
            width: 16, height: 16, decoration: BoxDecoration(border: Border.all(color: c, width: 2), borderRadius: BorderRadius.circular(4))),
        AppTab.today => Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c, width: 2))),
        AppTab.more => Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 3; i++)
              Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: c, shape: BoxShape.circle))
          ]),
      };

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: 80 + bottom,
      padding: EdgeInsets.only(bottom: bottom),
      color: t.soft,
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        for (final tab in AppTab.values)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => shell.go(tab),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 64,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: shell.tab == tab ? t.hl : Colors.transparent, borderRadius: BorderRadius.circular(16)),
                child: _icon(tab, shell.tab == tab ? t.ink : t.muted),
              ),
              const SizedBox(height: 4),
              Text(tabLabels[tab]!, style: sans(12, color: shell.tab == tab ? t.ink : t.muted, w: shell.tab == tab ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
      ]),
    );
  }
}

/// Now-playing strip shown above the tab bar while a recitation is loaded.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.watch<AudioService>();
    if (a.surah == null && a.clipTitle == null) return const SizedBox.shrink();
    final t = context.sk;
    final title = a.clipTitle ?? tr('سورة {0}', [Quran.I.surah(a.surah!).name]);
    return GestureDetector(
      onTap: a.clipTitle != null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ListenScreen())),
      child: Container(
        height: 52,
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.line),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Row(children: [
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: amiri(16, color: t.ink, height: 1.2)),
              Text(a.clipTitle != null ? tr('حصن المسلم') : (a.playingReciter ?? a.reciter).name, style: sans(11, color: t.muted)),
            ]),
          ),
          IconButton(onPressed: a.toggle, icon: Icon(a.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: t.accent)),
          IconButton(onPressed: a.stop, icon: Icon(Icons.close_rounded, color: t.muted, size: 20)),
        ]),
      ),
    );
  }
}

/// Asked once, the first time a streamed recording plays. The answer is kept as the
/// «تحميل التسجيلات عند تشغيلها» setting; dismissing it asks again next time.
Future<bool?> askDownloadDialog(BuildContext context, String label) {
  final t = context.sk;
  return showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: t.bg,
      icon: Icon(Icons.download_rounded, color: t.gold, size: 30),
      title: Text(tr('تحميل التسجيل؟'), textAlign: TextAlign.center, style: amiri(22, color: t.ink)),
      content: Text(
        tr('تشغيل «{0}» يحتاج اتصالاً.\nهل تريد تحميل التسجيلات اللي تشغّلها لتسمعها دون اتصال؟\n\nيمكنك تغيير هذا لاحقاً من الإعدادات.', [label]),
        textAlign: TextAlign.center,
        style: sans(13, color: t.body2, height: 1.9),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('استماع فقط'), style: sans(14, color: t.muted))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: t.onAccent),
          onPressed: () => Navigator.pop(c, true),
          child: Text(tr('نعم، حمّل'), style: sans(14, w: FontWeight.w600, color: t.onAccent)),
        ),
      ],
    ),
  );
}
