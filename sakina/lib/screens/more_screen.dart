import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/azkar.dart';
import '../features/dhikr_bank/screens/dhikr_bank_screen.dart';
import '../features/dhikr_bank/state/dhikr_bank_state.dart';
import '../features/dhikr_bank/widgets/dhikr_sheets.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../state/worship_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'audio_library_screen.dart';
import 'azkar_screen.dart';
import 'bookmarks_screen.dart';
import 'downloads_screen.dart';
import 'khatma_screen.dart';
import 'mutashabihat_screen.dart';
import 'mushaf/mushaf_overlay.dart';
import 'prayer_month_screen.dart';
import 'prayer_screen.dart';
import 'reading_library_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'reader/word_reader_screen.dart';
import 'tasbeeh_screen.dart';
import 'today_screen.dart';
import 'widgets_screen.dart';
import '../l10n/tr.dart';

/// «أدوات المسلم» (the «الأدوات» tab): today's worship up front (khatma, adhkar,
/// prayer times with a live countdown, qibla), the week's reading in a chart,
/// then every tool as a card. Search and settings sit in the top bar.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) => NeutralTheme(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final prayer = context.watch<PrayerService>();
    final w = context.watch<WorshipState>();
    final dhikrBank = context.watch<DhikrBankState>();
    void push(Widget x) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => x));
    Widget heading(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
      child: Text(
        s,
        style: sans(20, w: FontWeight.w700, color: t.ink),
      ),
    );

    // Which adhkar are due now.
    final now = DateTime.now();
    final times = {for (final x in prayer.today) x.key: x.time};
    String? cat;
    if (now.isAfter(times['fajr']!) && now.isBefore(times['dhuhr']!)) {
      cat = 'morning';
    } else if (now.isAfter(times['asr']!) && now.isBefore(times['isha']!)) {
      cat = 'evening';
    } else if (now.isAfter(times['isha']!) || now.hour < 4) {
      cat = 'sleep';
    }

    final tools = <_Tool>[
      _Tool(tr('كلمة كلمة'), Icons.text_fields_rounded, const Color(0xFFB08A3E), tr('اقرأ القرآن كلمة بكلمة بسرعتك'), () => push(const WordReaderScreen())),
      _Tool(tr('المتشابهات'), Icons.compare_arrows_rounded, const Color(0xFF8A5A9A), tr('الآيات المتشابهة وضوابطها'), () => push(const MutashabihatScreen())),
      _Tool(tr('بنك الذكر'), Icons.spa_rounded, const Color(0xFF2F5A4B), tr('{0} مدى الحياة', [formatCount(dhikrBank.grandTotalLifetime)]), () => push(const DhikrBankScreen())),
      _Tool(tr('المسبحة'), Icons.apps_rounded, const Color(0xFF7A8B3C), tr('{0} اليوم · {1} دورة', [ar(w.today), ar(w.cycles)]), () => push(const TasbeehScreen())),
      _Tool(
        tr('التقويم الهجري'),
        Icons.calendar_month_rounded,
        const Color(0xFF4E6A9A),
        _hijriLine(app),
        () => push(const PrayerMonthScreen()),
        big: hijriToday().replaceAll(RegExp(r' [٠-٩]+$'), ''),
      ),
      _Tool(
        tr('العلامات والمحفوظات'),
        Icons.bookmarks_rounded,
        const Color(0xFF8C4A55),
        tr('{0} محفوظة', [ar(app.bookmarks.length + app.favorites.length + app.notes.length)]),
        () => push(const BookmarksScreen()),
      ),
      _Tool(
        tr('الختمة والورد'),
        Icons.auto_stories_rounded,
        const Color(0xFFB0654A),
        tr('ورد اليوم {0} من {1}', [ar(app.pagesToday), ar(app.khatmaDaily)]),
        () => push(const KhatmaScreen()),
      ),
      _Tool(tr('جدول المواقيت'), Icons.table_rows_rounded, const Color(0xFF6B7889), tr('شهر هجري كامل'), () => push(const PrayerMonthScreen())),
      _Tool(tr('الاستماع'), Icons.headphones_rounded, const Color(0xFF7A69A8), tr('التلاوات والقرّاء'), () => push(const AudioLibraryScreen())),
      _Tool(tr('المكتبة المقروءة'), Icons.local_library_rounded, const Color(0xFF9A6A3A), tr('التفاسير والترجمات'), () => push(const ReadingLibraryScreen())),
      _Tool(tr('البحث في القرآن'), Icons.manage_search_rounded, const Color(0xFF4C5F8C), tr('بالكلمة أو المعنى'), () => push(const SearchScreen())),
      _Tool(tr('التحميلات'), Icons.download_rounded, const Color(0xFF6F8A4A), tr('للقراءة دون اتصال'), () => push(const DownloadsScreen())),
      _Tool(tr('أدوات الشاشة'), Icons.widgets_rounded, const Color(0xFF9A7A3A), tr('الويدجت على الشاشة الرئيسية'), () => push(const WidgetsScreen())),
      _Tool(
        tr('النسخ والنقل'),
        Icons.sync_rounded,
        const Color(0xFF5B7A8C),
        tr('نقل بياناتك لجهاز آخر'),
        () => showModalBottomSheet(context: context, backgroundColor: t.bg, builder: (_) => const BackupSheet()),
      ),
      _Tool(
        tr('الأجر بالنشر'),
        Icons.ios_share_rounded,
        const Color(0xFF7A8B3C),
        tr('ادعُ الأصدقاء'),
        () => SharePlus.instance.share(ShareParams(text: tr('مصحف يقين — مصحف · تلاوة · حفظ\nمصحف المدينة بصفحاته الـ٦٠٤، مع التلاوة والتفسير وخطط الحفظ.'))),
      ),
      _Tool(tr('عن التطبيق'), Icons.info_outline_rounded, const Color(0xFF6B7889), tr('الإصدار ١٫٠'), () => _about(context)),
    ];

    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 76, 16, tabBarExtent(context) + 24),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                tr('أدوات المسلم'),
                style: sans(36, w: FontWeight.w700, color: t.ink, height: 1.2),
              ),
            ),
            heading(tr('عبادات اليوم')),
            SizedBox(
              height: 230,
              child: Row(
                children: [
                  Expanded(
                    child: _AdhkarCard(
                      cat: cat,
                      w: w,
                      onOpen: (c) => push(c == null ? const AzkarScreen() : DhikrReader(category: Azkar.byId(c))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KhatmaCard(app: app, onTap: () => push(const KhatmaScreen())),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _PrayerCard(onTap: () => push(const PrayerScreen())),
            const SizedBox(height: 14),
            _Card(
              onTap: () => push(const PrayerScreen()),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('القبلة'),
                          style: sans(19, w: FontWeight.w700, color: t.ink),
                        ),
                        const SizedBox(height: 6),
                        Text('${ar(prayer.qibla.round())}° · ${compassName(prayer.qibla)}', style: sans(15, color: t.muted)),
                        const SizedBox(height: 4),
                        Text(prayer.cityLabel, style: sans(13, color: t.faint)),
                      ],
                    ),
                  ),
                  QiblaCompass(qibla: prayer.qibla, size: 120),
                ],
              ),
            ),
            heading(tr('الإحصائيات')),
            SizedBox(
              height: 330,
              child: PageView(
                // Side by side on a wide screen, one at a time on a phone.
                controller: PageController(viewportFraction: MediaQuery.sizeOf(context).width >= 700 ? .5 : .92),
                padEnds: false,
                children: [
                  _WeekChart(
                    title: tr('القراءة'),
                    icon: Icons.menu_book_rounded,
                    unit: tr('معدل الصفحات اليومي'),
                    values: [for (var i = 6; i >= 0; i--) app.pagesReadOn(now.subtract(Duration(days: i)))],
                    previous: [for (var i = 13; i >= 7; i--) app.pagesReadOn(now.subtract(Duration(days: i)))],
                  ),
                  _WeekChart(
                    title: tr('التسبيح'),
                    icon: Icons.apps_rounded,
                    unit: tr('معدل التسبيح اليومي'),
                    values: [for (var i = 6; i >= 0; i--) w.history[dayKey(now.subtract(Duration(days: i)))] ?? 0],
                    previous: [for (var i = 13; i >= 7; i--) w.history[dayKey(now.subtract(Duration(days: i)))] ?? 0],
                  ),
                ],
              ),
            ),
            heading(tr('استكشف')),
            GridView.count(
              // Two cards a row on a phone; more on wider screens (iPad), each about 250 wide.
              crossAxisCount: ((MediaQuery.sizeOf(context).width - 20) / 262).floor().clamp(2, 5),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.35,
              children: [for (final x in tools) _ToolCard(tool: x)],
            ),
          ],
        ),
        // Frosted strip under the top bar so scrolled cards don't clash with the buttons.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top + 72,
          child: IgnorePointer(
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        (t.dark ? Colors.black : const Color(0xFFF2F2F7)).withValues(alpha: .85),
                        (t.dark ? Colors.black : const Color(0xFFF2F2F7)).withValues(alpha: .55),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Top bar: back to the Mushaf on the right; search and settings on the left.
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 16,
          right: 16,
          child: Row(
            children: [
              GlassBox(
                radius: 28,
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: IconButton(
                    tooltip: tr('المصحف'),
                    onPressed: () => context.read<ShellController>().go(AppTab.mushaf),
                    icon: Icon(Icons.chrome_reader_mode_rounded, color: glassInk(context), size: 26),
                  ),
                ),
              ),
              const Spacer(),
              GlassBox(
                radius: 28,
                child: SizedBox(
                  height: 56,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: tr('البحث'),
                        onPressed: () => push(const SearchScreen()),
                        icon: Icon(Icons.search_rounded, color: glassInk(context), size: 28),
                      ),
                      IconButton(
                        tooltip: tr('الإعدادات'),
                        onPressed: () => push(const SettingsScreen()),
                        icon: Icon(Icons.settings, color: glassInk(context), size: 26),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _hijriLine(AppState app) {
    HijriCalendar.setLocal('ar');
    final today = DateTime.now();
    for (var d = 0; d < 360; d++) {
      final h = HijriCalendar.fromDate(today.add(Duration(days: d + app.hijriOffset)));
      if (h.hMonth == 9 && h.hDay == 1) return d == 0 ? tr('أول أيام رمضان') : tr('بداية رمضان بعد {0} يوم', [ar(d)]);
      if (h.hMonth == 9 && d == 0) return tr('رمضان مبارك');
    }
    return '';
  }

  void _about(BuildContext context) {
    final t = context.sk;
    showAboutDialog(
      context: context,
      applicationName: tr('مصحف يقين'),
      applicationVersion: tr('١٫٠'),
      applicationIcon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: const Color(0xFF0C0B09), borderRadius: BorderRadius.circular(12)),
        alignment: Alignment.center,
        child: const Crescent(size: 28, color: Color(0xFFC9A038)),
      ),
      children: [
        Text(
          tr('نص المصحف وبيانات صفحاته وخط الحفص العثماني من مجمع الملك فهد لطباعة المصحف الشريف. ') +
          tr('خطوط صفحات المصحف (QCF) وبيانات الأسطر والتلاوات والتفاسير من Quran.com. ') +
          tr('الأذكار من «حصن المسلم».'),
          style: sans(13, color: t.body2, height: 1.8),
        ),
      ],
    );
  }
}

/// Backup / transfer of personal data (bookmarks, notes, khatma, hifz, settings).
class BackupSheet extends StatelessWidget {
  const BackupSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.read<AppState>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('نسخ بياناتك ونقلها'), style: amiri(22, color: t.ink)),
          const SizedBox(height: 6),
          Text(tr('صدّر العلامات والملاحظات والختمة وخطة الحفظ في ملف، ثم استوردها على جهازك الآخر.'), style: sans(13, color: t.muted, height: 1.8)),
          const SizedBox(height: 18),
          PrimaryButton(
            tr('تصدير نسخة'),
            height: 48,
            radius: 14,
            fontSize: 14,
            onTap: () {
              final data = utf8.encode(app.exportBackup());
              SharePlus.instance.share(
                ShareParams(
                  files: [XFile.fromData(data, mimeType: 'application/json', name: 'sakina-backup.json')],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            tr('استيراد من الحافظة'),
            filled: false,
            height: 48,
            radius: 14,
            fontSize: 14,
            onTap: () async {
              final clip = await Clipboard.getData('text/plain');
              try {
                await app.importBackup(clip?.text ?? '');
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, tr('تم استيراد بياناتك'));
                }
              } catch (_) {
                if (context.mounted) toast(context, tr('انسخ محتوى ملف النسخة أولاً ثم أعد المحاولة'));
              }
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================ tools tab widgets

class _Tool {
  const _Tool(this.title, this.icon, this.color, this.sub, this.onTap, {this.big});
  final String title, sub;
  final String? big;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap, this.padding = const EdgeInsets.all(18), this.gradient, this.borderColor});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Gradient? gradient;
  final Color? borderColor;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: gradient == null ? (t.dark ? const Color(0xFF1C1C1E) : Colors.white) : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: borderColor ?? (t.dark ? Colors.white.withValues(alpha: .07) : Colors.black.withValues(alpha: .05))),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool});
  final _Tool tool;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return _Card(
      onTap: tool.onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: tool.color, borderRadius: BorderRadius.circular(13)),
                child: Icon(tool.icon, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tool.title,
                  maxLines: 2,
                  style: sans(17, w: FontWeight.w600, color: t.ink, height: 1.35),
                ),
              ),
            ],
          ),
          const Spacer(),
          if (tool.big != null)
            Text(
              tool.big!,
              maxLines: 1,
              style: sans(17, w: FontWeight.w600, color: t.ink),
            ),
          Text(
            tool.sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sans(13, color: t.muted),
          ),
        ],
      ),
    );
  }
}

class _AdhkarCard extends StatelessWidget {
  const _AdhkarCard({required this.cat, required this.w, required this.onOpen});
  final String? cat;
  final WorshipState w;
  final void Function(String?) onOpen;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    const blue = Color(0xFF8E9CF0);
    final names = {'morning': tr('الصباح'), 'evening': tr('المساء'), 'sleep': tr('النوم')};
    final done = cat != null && w.azkarDoneAt(cat!) != null;
    final due = cat != null && !done;
    final total = cat == null ? 0 : Azkar.byId(cat!).items.length;
    final idx = cat == null ? 0 : w.azkarIndex(cat!);
    final label = cat == null
        ? tr('اختر ورداً من الأذكار')
        : done
        ? tr('تمت أذكار {0} ✓', [names[cat]])
        : idx > 0
        ? tr('أكمل أذكار {0} · {1} باقية', [names[cat], ar(total - idx)])
        : tr('اقرأ أذكار {0}', [names[cat]]);
    return _Card(
      onTap: () => onOpen(done ? null : cat),
      gradient: due
          ? LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: t.dark ? [const Color(0xFF262B48), const Color(0xFF1A1C2A)] : [const Color(0xFFE6E9FB), Colors.white],
            )
          : null,
      borderColor: due ? blue.withValues(alpha: .45) : null,
      child: Column(
        children: [
          SizedBox(
            height: 96,
            width: 130,
            child: Stack(
              children: [
                Positioned(
                  right: 8,
                  top: 0,
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: const BoxDecoration(color: Color(0xFFD9B26F), shape: BoxShape.circle),
                    child: const Icon(Icons.wb_twilight_rounded, color: Colors.white, size: 30),
                  ),
                ),
                Positioned(
                  left: 14,
                  bottom: 0,
                  child: Container(
                    width: 74,
                    height: 74,
                    decoration: BoxDecoration(
                      color: const Color(0xFF5C67C7),
                      shape: BoxShape.circle,
                      border: Border.all(color: t.dark ? const Color(0xFF1C1C1E) : Colors.white, width: 3),
                    ),
                    child: const Icon(Icons.dark_mode_outlined, color: Colors.white, size: 34),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Text(
            tr('الأذكار'),
            style: sans(24, w: FontWeight.w700, color: t.ink),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: sans(14, w: FontWeight.w600, color: due ? blue : t.muted),
          ),
        ],
      ),
    );
  }
}

class _KhatmaCard extends StatelessWidget {
  const _KhatmaCard({required this.app, required this.onTap});
  final AppState app;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final gold = t.ink; // neutral page: no gold
    final pct = app.khatmaProgress;
    final started = app.khatmaPages.isNotEmpty;
    return _Card(
      onTap: onTap,
      child: Column(
        children: [
          SizedBox(
            width: 96,
            height: 96,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: pct,
                    strokeWidth: 6,
                    backgroundColor: t.ink.withValues(alpha: .1),
                    valueColor: AlwaysStoppedAnimation(gold),
                  ),
                ),
                Text(
                  started ? tr('{0}٪', [ar((pct * 100).floor())]) : '—',
                  style: sans(20, w: FontWeight.w700, color: started ? t.ink : t.muted),
                ),
              ],
            ),
          ),
          const Spacer(),
          Icon(Icons.auto_stories_rounded, color: gold, size: 26),
          Text(
            tr('الختمة'),
            style: sans(24, w: FontWeight.w700, color: t.ink),
          ),
          const SizedBox(height: 4),
          Text(
            started ? tr('الجزء {0} · ورد اليوم {1}/{2}', [ar(app.khatmaJuz), ar(app.pagesToday), ar(app.khatmaDaily)]) : tr('ابدأ ختمة'),
            textAlign: TextAlign.center,
            maxLines: 2,
            style: sans(14, w: FontWeight.w600, color: gold),
          ),
        ],
      ),
    );
  }
}

/// Next prayer with a live countdown, the Hijri date and the day's six times.
class _PrayerCard extends StatefulWidget {
  const _PrayerCard({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_PrayerCard> createState() => _PrayerCardState();
}

class _PrayerCardState extends State<_PrayerCard> {
  late final Timer _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final prayer = context.watch<PrayerService>();
    final gold = t.ink;
    final now = DateTime.now();
    final slots = prayer.slotsOn(now);
    final next = prayer.next;
    final left = next.time.difference(now);
    String two(int n) => n.toString().padLeft(2, '0');
    final countdown = '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    String? current;
    for (final s in slots) {
      if (s.time.isBefore(now)) current = s.key;
    }
    HijriCalendar.setLocal('ar');
    final h = HijriCalendar.fromDate(now.add(Duration(days: context.read<AppState>().hijriOffset)));
    return _Card(
      onTap: widget.onTap,
      child: Column(
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                    next.name,
                    style: sans(24, w: FontWeight.w700, color: gold)),

                  ),
                  Text(arTime(next.time), style: sans(17, color: t.ink)),
                ],
              ),
              Container(width: 1, height: 52, margin: const EdgeInsets.symmetric(horizontal: 14), color: t.ink.withValues(alpha: .15)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ar(h.hDay),
                    style: sans(24, w: FontWeight.w700, color: t.ink),
                  ),
                  Text(hijriMonths[h.hMonth - 1], style: sans(15, color: t.muted)),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(tr('بعد'), style: sans(15, color: t.ink)),
                  Text(
                    countdown,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: gold, fontFeatures: const [ui.FontFeature.tabularFigures()]),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final s in slots)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: s.key == next.key
                          ? gold.withValues(alpha: .16)
                          : s.key == current
                          ? t.ink.withValues(alpha: .08)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.name,
                            maxLines: 1,
                            style: sans(
                              15,
                              w: s.key == current || s.key == next.key ? FontWeight.w700 : FontWeight.w500,
                              color: s.key == next.key ? gold : t.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          arTime(s.time, suffix: false),
                          style: sans(16, w: FontWeight.w600, color: s.key == next.key ? gold : t.ink),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Seven days as bars, the daily average as a dashed line, and the change from the week before.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.title, required this.icon, required this.unit, required this.values, required this.previous});
  final String title, unit;
  final IconData icon;
  final List<int> values, previous;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final gold = t.dark ? const Color(0xFFD1D1D6) : const Color(0xFF636366);
    const red = Color(0xFFE5675F);
    const green = Color(0xFF5FB37A);
    final avg = values.fold<int>(0, (a, b) => a + b) / 7;
    final prevAvg = previous.fold<int>(0, (a, b) => a + b) / 7;
    final diff = avg - prevAvg;
    final maxV = [...values, avg.ceil(), 5].reduce((a, b) => a > b ? a : b).toDouble();
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 6));
    final months = [tr('يناير'), tr('فبراير'), tr('مارس'), tr('أبريل'), tr('مايو'), tr('يونيو'), tr('يوليو'), tr('أغسطس'), tr('سبتمبر'), tr('أكتوبر'), tr('نوفمبر'), tr('ديسمبر')];
    String fmt(double v) => v == v.roundToDouble() ? ar(v.round()) : ar(v.toStringAsFixed(1));
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: gold.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: gold, size: 22),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: sans(19, w: FontWeight.w700, color: t.ink),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${ar(from.day)} – ${ar(now.day)} ${months[now.month - 1]}', style: sans(14, color: gold)),
                      Text(
                        '$unit: ${fmt(avg)}',
                        style: sans(16, w: FontWeight.w700, color: t.ink),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${diff > 0
                          ? '+'
                          : diff < 0
                          ? '−'
                          : ''}${fmt(diff.abs())}',
                      textDirection: TextDirection.ltr,
                      style: sans(22, w: FontWeight.w700, color: diff < 0 ? red : (diff > 0 ? green : t.muted)),
                    ),
                    Text(tr('عن الأسبوع السابق'), style: sans(12, color: t.muted)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  final barMax = c.maxHeight - 40;
                  return Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 22 + barMax * (avg / maxV),
                        child: CustomPaint(size: const Size(double.infinity, 2), painter: _Dash(red.withValues(alpha: .8))),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < 7; i++)
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (values[i] > 0)
                                    Text(
                                      ar(values[i]),
                                      style: sans(12, w: FontWeight.w600, color: t.ink),
                                    ),
                                  Container(
                                    height: values[i] == 0 ? 3 : (barMax * values[i] / maxV).clamp(6.0, barMax),
                                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: values[i] == 0 ? t.ink.withValues(alpha: .12) : gold,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 18,
                                    child: Text(
                                      arWeekdaysShort[from.add(Duration(days: i)).weekday - 1],
                                      style: sans(11, color: t.muted),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dash extends CustomPainter {
  _Dash(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.6;
    for (var x = 0.0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, 0), Offset(x + 5, 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dash o) => o.color != color;
}
