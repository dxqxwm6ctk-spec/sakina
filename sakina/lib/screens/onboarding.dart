import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/notify.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';

/// First-run setup (screen 15): welcome → reading mode & appearance → reminders.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int step = 0;

  void _next() {
    if (step < 2) {
      setState(() => step++);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    final app = context.read<AppState>();
    final prayer = context.read<PrayerService>();
    app.finishOnboarding();
    await Notify.reschedule(app, prayer);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 22,
                  height: 4,
                  decoration: BoxDecoration(color: i <= step ? t.accent : t.line, borderRadius: BorderRadius.circular(2)),
                ),
              ],
              const Spacer(),
              GestureDetector(onTap: _finish, child: Text(tr('تخطٍّ'), style: sans(13, color: t.faint))),
            ]),
            const SizedBox(height: 22),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [...prev, ?cur]),
                child: KeyedSubtree(key: ValueKey(step), child: [const _Welcome(), const _Reading(), const _Reminders()][step]),
              ),
            ),
            PrimaryButton(step == 0 ? tr('ابدأ') : (step == 1 ? tr('التالي') : tr('ابدأ القراءة')), onTap: _next, height: 54),
          ]),
        ),
      ),
    );
  }
}

class _StepHead extends StatelessWidget {
  const _StepHead(this.n, this.title, this.sub);
  final int n;
  final String title, sub;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('{0} من ٣', [ar(n)]), style: sans(12, color: t.gold, w: FontWeight.w600)),
      const SizedBox(height: 8),
      Text(title, style: amiri(32, color: t.ink, height: 1.3)),
      const SizedBox(height: 8),
      Text(sub, style: sans(14, color: t.muted, height: 1.8)),
    ]);
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _StepHead(1, tr('أهلاً بك في مصحف يقين'), tr('مصحف المدينة كما تعرفه بصفحاته الـ٦٠٤، مع التلاوة والتفسير وخطط الحفظ والأذكار.')),
      const SizedBox(height: 60),
      Center(
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(color: const Color(0xFF0C0B09), borderRadius: BorderRadius.circular(28)),
          alignment: Alignment.center,
          child: const Crescent(size: 62, color: Color(0xFFC9A038)),
        ),
      ),
      const SizedBox(height: 26),
      Text('أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ',
          textAlign: TextAlign.center, style: TextStyle(fontFamily: kAmiriQuran, fontSize: 24, height: 2, color: t.ink)),
      Text(tr('الرعد · ٢٨'), textAlign: TextAlign.center, style: sans(12, color: t.muted)),
    ]);
  }
}

class _Reading extends StatelessWidget {
  const _Reading();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    Widget option(ReadingMode m, String title, String sub) {
      final on = app.readingMode == m;
      return GestureDetector(
        onTap: () => app.setReadingMode(m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: on ? t.card : null,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? t.accent : t.line, width: on ? 1.5 : 1),
          ),
          child: Row(children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? t.accent : t.border, width: on ? 6 : 1.5)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: sans(15, w: FontWeight.w600, color: t.ink)),
                const SizedBox(height: 3),
                Text(sub, style: sans(12, color: t.faint, height: 1.6)),
              ]),
            ),
          ]),
        ),
      );
    }

    final appearance = app.appearance == Appearance.auto ? 1 : (app.appearance == Appearance.night ? 2 : 0);
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _StepHead(2, tr('كيف تحب أن تقرأ؟'), tr('تقدر تغيّر هذا لاحقاً من الإعدادات.')),
        const SizedBox(height: 22),
        option(ReadingMode.pages, tr('صفحات المصحف'), tr('مطابق لمصحف المدينة، ٦٠٤ صفحات، ١٥ سطراً في الصفحة')),
        const SizedBox(height: 12),
        option(ReadingMode.flow, tr('نص متدفق'), tr('حجم خط أكبر ومناسب للشاشات الصغيرة')),
        const SizedBox(height: 12),
        option(ReadingMode.tafsir, tr('آية وتفسيرها'), tr('كل آية ومعها التفسير الميسّر')),
        const SizedBox(height: 22),
        Text(tr('المظهر'), style: sans(12, color: t.faint)),
        const SizedBox(height: 10),
        Segmented<int>(
          height: 38,
          options: [(0, tr('فاتح')), (1, tr('تلقائي')), (2, tr('داكن'))],
          value: appearance,
          onChanged: (v) => app.setAppearance([Appearance.paper, Appearance.auto, Appearance.night][v]),
        ),
      ]),
    );
  }
}

class _Reminders extends StatelessWidget {
  const _Reminders();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final prayer = context.watch<PrayerService>();
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _StepHead(3, tr('التذكير وأوقات الصلاة'), tr('نحسب أوقات الصلاة على جهازك دون اتصال، ونذكّرك بوردك اليومي.')),
        const SizedBox(height: 22),
        GroupCard(children: [
          RowTile(
            label: tr('موقعك'),
            sub: prayer.hasLocation ? prayer.cityLabel : (prayer.error ?? tr('لحساب أوقات الصلاة واتجاه القبلة')),
            trailing: prayer.locating
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: t.accent))
                : GestureDetector(
                    onTap: prayer.locate,
                    child: Text(prayer.hasLocation ? tr('تحديث') : tr('تحديد'), style: sans(14, color: t.accent, w: FontWeight.w600)),
                  ),
          ),
          RowTile(
            label: tr('تنبيه الأذان'),
            trailing: SkSwitch(
              value: app.adhanAlerts,
              onChanged: (v) async {
                if (v) await Notify.requestPermission();
                app.setAdhanAlerts(v);
              },
            ),
          ),
          RowTile(
            label: tr('تذكير الورد'),
            sub: tr('كل يوم الساعة {0}', [arTime(DateTime(2000, 1, 1, app.wirdTime.hour, app.wirdTime.minute))]),
            trailing: SkSwitch(
              value: app.wirdReminder,
              onChanged: (v) async {
                if (v) await Notify.requestPermission();
                app.setWird(v);
              },
            ),
          ),
        ]),
        const SizedBox(height: 18),
        Text(tr('وردك اليومي'), style: sans(12, color: t.faint)),
        const SizedBox(height: 10),
        Segmented<int>(
          options: [(5, tr('٥ صفحات')), (10, tr('١٠ صفحات')), (20, tr('جزء')), (40, tr('جزءان'))],
          value: app.khatmaDaily,
          onChanged: app.setKhatmaDaily,
        ),
      ]),
    );
  }
}
