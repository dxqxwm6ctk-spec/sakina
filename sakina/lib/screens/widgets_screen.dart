import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'today_screen.dart';
import '../l10n/tr.dart';

/// «أدوات الشاشة الرئيسية»: live previews of the home/lock-screen widgets and how to add them.
class WidgetsScreen extends StatelessWidget {
  const WidgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final steps = ios
        ? [tr('اضغط مطوّلاً على مكان فارغ في الشاشة الرئيسية'), tr('اضغط «تعديل» ثم «إضافة أداة»'), tr('ابحث عن «مصحف يقين» واختر الأداة والحجم'), tr('لشاشة القفل: اضغط مطوّلاً عليها ← تخصيص ← إضافة أدوات')]
        : [tr('اضغط مطوّلاً على مكان فارغ في الشاشة الرئيسية'), tr('اختر «الأدوات» أو «Widgets»'), tr('ابحث عن «مصحف يقين» واسحب الأداة إلى الشاشة')];

    Widget label(String title, String sub) => Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 10),
          child: Row(children: [
            Text(title, style: sans(14, w: FontWeight.w600, color: t.ink)),
            const SizedBox(width: 8),
            Text(sub, style: sans(12, color: t.faint)),
          ]),
        );

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        const BackHeader(title: ''),
        PageTitle(tr('أدوات الشاشة')),
        const SizedBox(height: 6),
        Text(tr('أضف مواقيت الصلاة والورد وآية اليوم إلى شاشتك الرئيسية، وتتحدّث وحدها مع كل صلاة.'), style: sans(13, color: t.muted, height: 1.8)),
        label(tr('مواقيت اليوم'), tr('متوسطة')),
        const TimelinePreview(dark: true),
        const SizedBox(height: 10),
        const TimelinePreview(dark: false),
        label(tr('تابع القراءة والصلاة القادمة'), tr('صغيرة')),
        const Row(children: [
          Expanded(child: _ContinuePreview()),
          SizedBox(width: 12),
          Expanded(child: _NextPreview()),
        ]),
        if (ios) ...[
          label(tr('شاشة القفل'), tr('iOS 16 وما بعده')),
          const _LockPreview(),
        ],
        label(tr('طريقة الإضافة'), ''),
        GroupCard(filled: true, children: [
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: t.gold.withValues(alpha: .15)),
                  child: Text(ar(i + 1), style: sans(12, w: FontWeight.w600, color: t.gold)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(s, style: sans(13, color: t.ink, height: 1.6))),
              ]),
            ),
        ]),
      ]),
    );
  }
}

class _WidgetColors {
  const _WidgetColors(this.bg, this.ink, this.muted, this.gold, this.cell, this.next, this.rule);
  final Color bg, ink, muted, gold, cell, next, rule;
  static const dark = _WidgetColors(Color(0xFF1C1B19), Color(0xFFF2EEE6), Color(0xFF9A958B), Color(0xFFD9B26F), Color(0xFF2C2A27), Color(0xFF3A3122), Color(0xFF3A3833));
  static const light = _WidgetColors(Color(0xFFFCF6EA), Color(0xFF1E2420), Color(0xFF6B6A62), Color(0xFF9E7440), Color(0xFFEFE6D4), Color(0xFFF3E3C2), Color(0xFFDCCFB6));
}

/// Flutter twin of the native «مواقيت اليوم» widget (same data and layout).
class TimelinePreview extends StatelessWidget {
  const TimelinePreview({super.key, required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final c = dark ? _WidgetColors.dark : _WidgetColors.light;
    final prayer = context.watch<PrayerService>();
    final now = DateTime.now();
    final slots = prayer.slotsOn(now);
    final next = slots.where((s) => s.time.isAfter(now)).firstOrNull ?? prayer.slotsOn(now.add(const Duration(days: 1))).first;
    final current = slots.where((s) => !s.time.isAfter(now)).lastOrNull;
    final left = next.time.difference(now);
    final hijri = hijriToday(now).split(' ');
    final day = tr('{0}، {1} {2}', [arWeekdays[now.weekday - 1], ar(now.day), arMonths[now.month - 1]]);

    return AspectRatio(
      aspectRatio: 2.15,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: BorderRadius.circular(24),
          border: dark ? null : Border.all(color: c.rule),
          boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Column(children: [
          Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(next.name, style: sans(17, w: FontWeight.w700, color: c.gold, height: 1.3)),
              Text(arTime(next.time, suffix: false), style: sans(16, w: FontWeight.w500, color: c.ink, height: 1.3)),
            ]),
            Container(width: 1, height: 36, margin: const EdgeInsets.symmetric(horizontal: 12), color: c.rule),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hijri.first, style: sans(18, w: FontWeight.w700, color: c.ink, height: 1.3)),
              Text(hijri.length > 2 ? hijri.sublist(1, hijri.length - 1).join(' ') : '', style: sans(12, color: c.muted, height: 1.3)),
            ]),
            const Spacer(),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(tr('بعد'), style: sans(12, color: c.ink, height: 1.3)),
              Text(ar('${left.inHours}:${(left.inMinutes % 60).toString().padLeft(2, '0')}'),
                  textDirection: TextDirection.ltr, style: sans(19, w: FontWeight.w700, color: c.gold, height: 1.3)),
            ]),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: Row(children: [
              for (final s in slots)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: s.time == next.time ? c.next : (s.time == current?.time ? c.cell : Colors.transparent),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(s.name, style: sans(12, w: s.time == next.time ? FontWeight.w600 : FontWeight.w400, color: s.time == next.time ? c.gold : c.ink)),
                          const SizedBox(height: 2),
                          Text(arTime(s.time, suffix: false),
                              style: sans(13, w: s.time == next.time ? FontWeight.w700 : FontWeight.w500, color: s.time == next.time ? c.gold : c.ink)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          Text('$day · ${prayer.cityLabel}', maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(10, color: c.muted)),
        ]),
      ),
    );
  }
}

class _SmallCard extends StatelessWidget {
  const _SmallCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.sk.dark ? _WidgetColors.dark : _WidgetColors.light;
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: c.rule),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: child,
      ),
    );
  }
}

class _ContinuePreview extends StatelessWidget {
  const _ContinuePreview();
  @override
  Widget build(BuildContext context) {
    final c = context.sk.dark ? _WidgetColors.dark : _WidgetColors.light;
    final app = context.watch<AppState>();
    final s = Quran.I.surahOfPage(app.page);
    return _SmallCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('تابع القراءة'), style: sans(11, color: c.muted)),
        const Spacer(),
        FittedBox(child: Text(tr('سورة {0}', [s.name]), style: amiri(22, color: c.ink, height: 1.3))),
        Text(tr('الصفحة {0} · الجزء {1}', [ar(app.page), ar(Quran.I.juzOfPage(app.page))]), maxLines: 1, style: sans(11, color: c.muted)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: app.wirdProgress, minHeight: 3, backgroundColor: c.rule, valueColor: AlwaysStoppedAnimation(c.gold)),
        ),
        const SizedBox(height: 4),
        Text(tr('ورد اليوم {0}٪', [ar((app.wirdProgress * 100).round())]), style: sans(10, color: c.gold)),
      ]),
    );
  }
}

class _NextPreview extends StatelessWidget {
  const _NextPreview();
  @override
  Widget build(BuildContext context) {
    final c = context.sk.dark ? _WidgetColors.dark : _WidgetColors.light;
    final next = context.watch<PrayerService>().next;
    return _SmallCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('الصلاة القادمة'), style: sans(11, color: c.muted)),
        const Spacer(),
        Text(next.name, style: amiri(28, color: c.ink, height: 1.2)),
        Text(arTime(next.time), style: sans(15, w: FontWeight.w600, color: c.ink)),
        Text(tr('بعد {0}', [arCountdown(next.time.difference(DateTime.now()))]), style: sans(11, color: c.gold)),
      ]),
    );
  }
}

class _LockPreview extends StatelessWidget {
  const _LockPreview();
  @override
  Widget build(BuildContext context) {
    final next = context.watch<PrayerService>().next;
    final app = context.watch<AppState>();
    final left = next.time.difference(DateTime.now());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF2B3A4A), Color(0xFF15202B)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
      ),
      child: Row(children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(next.name, style: sans(15, w: FontWeight.w700, color: Colors.white)),
              Text(arTime(next.time), style: sans(13, color: Colors.white)),
              Text(tr('بعد {0}', [arCountdown(left)]), style: sans(12, color: Colors.white70)),
            ]),
          ),
        ),
        const SizedBox(width: 14),
        SizedBox(
          width: 58,
          height: 58,
          child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: app.wirdProgress, strokeWidth: 5, color: Colors.white, backgroundColor: Colors.white24),
            Text(ar((app.wirdProgress * 100).round()), style: sans(14, w: FontWeight.w700, color: Colors.white)),
          ]),
        ),
      ]),
    );
  }
}
