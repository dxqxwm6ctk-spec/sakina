import 'package:material_ui/material_ui.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:provider/provider.dart';

import '../data/daily.dart';
import '../data/quran.dart';
import '../features/dhikr_bank/screens/dhikr_bank_screen.dart';
import '../features/dhikr_bank/state/dhikr_bank_state.dart';
import '../features/dhikr_bank/widgets/dhikr_sheets.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'azkar_screen.dart';
import 'khatma_screen.dart';
import 'listen_screen.dart';
import 'prayer_screen.dart';
import 'search_screen.dart';
import 'shell.dart';
import 'tafsir_screen.dart';
import 'tasbeeh_screen.dart';
import '../l10n/tr.dart';

String hijriToday([DateTime? d]) {
  HijriCalendar.setLocal('ar');
  // Settings → التعديل اليدوي للتاريخ الهجري shifts the calculated date by whole days.
  final h = HijriCalendar.fromDate((d ?? DateTime.now()).add(Duration(days: prefs.getInt('hijriOffset') ?? 0)));
  return '${ar(h.hDay)} ${hijriMonths[h.hMonth - 1]} ${ar(h.hYear)}';
}

String dateLine([DateTime? d]) {
  final now = d ?? DateTime.now();
  return '${arWeekdays[now.weekday - 1]} · ${hijriToday(now)}';
}

/// «اليوم» (screen 02 / A2): continue reading, today's wird, next prayer, shortcuts, ayah of the day.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final prayer = context.watch<PrayerService>();
    final dhikrBank = context.watch<DhikrBankState>();
    final shell = context.read<ShellController>();
    final material = context.isMaterial;
    final q = Quran.I;
    final now = DateTime.now();
    // «تابع القراءة» resumes at the reading-stop mark when one is set, else at the last page.
    final stop = app.stopAyah == null ? null : q.byId(app.stopAyah!);
    final readPage = stop?.page ?? app.page;
    final s = stop != null ? q.surah(stop.surah) : q.surahOfPage(app.page);
    final a0 = stop ?? q.firstAyahOnPage(app.page);
    final next = prayer.next;
    final left = next.time.difference(now);
    final wirdLeft = (app.khatmaDaily - app.pagesToday).clamp(0, 999);
    final daily = ayahOfDay(now);
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

    final continueCard = GestureDetector(
      onTap: () => stop != null ? shell.openPage(context, stop.page, ayahId: stop.id) : shell.go(AppTab.mushaf),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(material ? 28 : 22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(stop != null ? tr('تابع من علامة التوقف') : tr('تابع القراءة'), style: sans(12, color: t.accentSub)),
            const Spacer(),
            Text(tr('الجزء {0} · الحزب {1}', [ar(q.juzOfPage(readPage)), ar(q.hizbOfPage(readPage))]), style: sans(12, color: t.accentSub)),
          ]),
          const SizedBox(height: 18),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('سورة {0}', [s.name]), style: amiri(34, color: t.onAccent, height: 1.2)),
                Text(tr('الآية {0} · الصفحة {1}', [ar(a0.number), ar(readPage)]), style: sans(13, color: t.accentSub)),
              ]),
            ),
            Container(
              height: material ? 40 : 44,
              padding: EdgeInsets.symmetric(horizontal: material ? 24 : 20),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: t.onAccent, borderRadius: BorderRadius.circular(22)),
              child: Text(tr('افتح'), style: sans(14, w: FontWeight.w600, color: t.accent)),
            ),
          ]),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: app.wirdProgress,
              minHeight: material ? 4 : 3,
              backgroundColor: t.accentTrack,
              valueColor: AlwaysStoppedAnimation(t.dark ? t.onAccent : t.accentHi),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            wirdLeft == 0 ? tr('أتممت ورد اليوم، تقبّل الله') : tr('ورد اليوم {0}٪ — بقي {1}', [ar((app.wirdProgress * 100).round()), pagesLabel(wirdLeft)]),
            style: sans(11, color: t.accentSub),
          ),
        ]),
      ),
    );

    final prayerCard = GestureDetector(
      onTap: () => push(const PrayerScreen()),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('الصلاة القادمة · {0}', [prayer.cityLabel]), style: sans(12, color: t.muted)),
              Text.rich(TextSpan(children: [
                TextSpan(text: '${next.name} ', style: sans(18, w: FontWeight.w600, color: t.ink)),
                TextSpan(text: arTime(next.time), style: sans(15, color: t.muted)),
              ])),
            ]),
          ),
          // «−١:٢٤» as in the design; under an hour the unit is Arabic text, so it reads «بعد ١٤ د».
          left.inHours > 0
              ? Text('−${arCountdown(left)}', textDirection: TextDirection.ltr, style: sans(22, w: FontWeight.w500, color: t.gold))
              : Text(tr('بعد {0}', [arCountdown(left)]), style: sans(20, w: FontWeight.w500, color: t.gold)),
          ]),
          Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: t.line)),
          Row(children: [
            for (final s in prayer.slotsOn(DateTime.now(), sunrise: false))
              Expanded(
                child: Builder(builder: (_) {
                  final on = s.key == next.key;
                  return Column(children: [
                    Text(s.name, style: sans(11, color: on ? t.gold : t.muted)),
                    const SizedBox(height: 2),
                    Text(arTime(s.time, suffix: false), style: sans(14, w: on ? FontWeight.w700 : FontWeight.w500, color: on ? t.gold : t.ink)),
                  ]);
                }),
              ),
          ]),
        ]),
      ),
    );

    Widget tile(String label, Widget icon, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(16)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [icon, const SizedBox(height: 8), Text(label, style: sans(12, color: t.ink))]),
              ),
            ),
          ),
        );
    const gap = SizedBox(width: 10);
    final ic = t.accent;
    final grid = Column(children: [
      Row(children: [
        tile(tr('الفهرس'), Diamond(size: 10, color: ic, outline: true), () => shell.go(AppTab.fihris)),
        gap,
        tile(tr('استماع'), Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ic, width: 1.5))),
            () => push(const ListenScreen())),
        gap,
        tile(tr('التفسير'), Container(width: 12, height: 9, decoration: BoxDecoration(border: Border.all(color: ic, width: 1.5))), () => push(TafsirScreen(ayah: a0))),
        gap,
        tile(tr('القبلة'), Container(width: 2, height: 12, color: ic), () => push(const PrayerScreen())),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        tile(tr('الأذكار'), Crescent(size: 12, color: ic), () => push(const AzkarScreen())),
        gap,
        tile(
            tr('المسبحة'),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++)
                Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: ic, shape: BoxShape.circle))
            ]),
            () => push(const TasbeehScreen())),
        gap,
        tile(tr('الختمة'), SizedBox(width: 12, height: 12, child: CircularProgressIndicator(value: .6, strokeWidth: 1.5, color: ic, backgroundColor: t.line)),
            () => push(const KhatmaScreen())),
        gap,
        tile(tr('البحث'), Icon(Icons.search_rounded, size: 14, color: ic), () => push(const SearchScreen())),
      ]),
    ]);

    final dhikrBankCard = GestureDetector(
      onTap: () => push(const DhikrBankScreen()),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: t.soft,
          border: Border.all(color: t.line),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('بنك الذكر والاستغفار', style: sans(14, w: FontWeight.w700, color: t.ink)),
              Text(
                'اليوم ${formatCount(dhikrBank.grandTotalToday)} · الإجمالي ${formatCount(dhikrBank.grandTotalLifetime)}',
                style: sans(12, color: t.muted),
              ),
            ]),
          ),
          GestureDetector(
            onTap: () => showManualDhikrSheet(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(14)),
              child: Text('+ إضافة', style: sans(12, color: t.onAccent, w: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    );

    final ayahBlock = Column(children: [
      Row(children: [
        Text(tr('آية اليوم'), style: sans(12, color: t.muted)),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: t.line)),
      ]),
      const SizedBox(height: 12),
      GestureDetector(
        onTap: () => shell.openPage(context, daily.page, ayahId: daily.id),
        child: Text(daily.text, textAlign: TextAlign.center, style: quranText(24, color: t.ink, height: 2)),
      ),
      Text('${q.surah(daily.surah).name} · ${ar(daily.number)}', style: sans(12, color: t.muted)),
    ]);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(material ? 16 : 22, 18, material ? 16 : 22, 110),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(dateLine(now), style: sans(13, color: t.muted)),
                const SizedBox(height: 4),
                Text(greeting(now), style: amiri(30, color: t.ink, height: 1.3)),
              ]),
            ),
            GestureDetector(
              onTap: () => push(const SearchScreen()),
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.border)),
                child: Text(tr('بحث'), style: sans(12, color: t.muted)),
              ),
            ),
          ]),
          const SizedBox(height: 22),
          continueCard,
          const SizedBox(height: 22),
          prayerCard,
          const SizedBox(height: 22),
          grid,
          const SizedBox(height: 16),
          dhikrBankCard,
          const SizedBox(height: 22),
          ayahBlock,
        ],
      ),
    );
  }
}
