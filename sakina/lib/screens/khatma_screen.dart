import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'shell.dart';
import 'today_screen.dart';

const _ordinals = ['الأولى', 'الثانية', 'الثالثة', 'الرابعة', 'الخامسة', 'السادسة', 'السابعة', 'الثامنة', 'التاسعة', 'العاشرة'];

/// «الورد اليومي والختمة» (screen 08).
class KhatmaScreen extends StatelessWidget {
  const KhatmaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final q = Quran.I;
    final pct = app.khatmaProgress;
    final from = app.khatmaNextPage;
    final to = math.min(604, from + app.khatmaDaily - 1);
    final finished = app.khatmaPages.length >= 604;

    // Saturday-first week, as in the design.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sat = today.subtract(Duration(days: (today.weekday + 1) % 7));
    final days = [for (var i = 0; i < 7; i++) sat.add(Duration(days: i))];

    Widget dayCell(DateTime d) {
      final read = app.pagesReadOn(d);
      final isToday = d == today;
      final future = d.isAfter(today);
      final goal = app.khatmaDaily;
      Widget circle;
      if (isToday) {
        circle = SizedBox(width: 30, height: 30, child: Pie(value: (read / goal).clamp(0, 1), color: t.gold, track: t.line, radius: 15));
      } else if (!future && read >= goal) {
        circle = Container(width: 30, height: 30, decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle));
      } else if (!future && read > 0) {
        circle = SizedBox(width: 30, height: 30, child: Pie(value: read / goal, color: t.accent, track: t.soft, radius: 15));
      } else if (!future) {
        circle = CustomPaint(size: const Size(30, 30), painter: _Dashed(t.gold));
      } else {
        circle = Container(width: 30, height: 30, decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle));
      }
      return Column(children: [
        circle,
        const SizedBox(height: 6),
        Text(isToday ? 'اليوم' : arWeekdaysShort[d.weekday - 1], style: sans(11, color: isToday ? t.ink : t.faint, w: isToday ? FontWeight.w600 : FontWeight.w400)),
      ]);
    }

    // Estimate from the last 7 days' average (or the daily goal when that is higher).
    final last7 = [for (var i = 0; i < 7; i++) app.pagesReadOn(today.subtract(Duration(days: i)))].fold<int>(0, (a, b) => a + b);
    final rate = math.max(last7 / 7, app.khatmaDaily.toDouble());
    final daysLeft = ((604 - app.khatmaPages.length) / rate).ceil();

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        const BackHeader(title: ''),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text('الختمة', style: amiri(30, color: t.ink, height: 1.3))),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('الختمة ${app.khatmaNo <= 10 ? _ordinals[app.khatmaNo - 1] : ar(app.khatmaNo)}', style: sans(13, color: t.muted)),
          ),
        ]),
        const SizedBox(height: 22),
        Center(
          child: Ring(
            value: pct,
            size: 220,
            thickness: 8,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${ar((pct * 100).floor())}٪', style: sans(48, w: FontWeight.w600, color: t.ink, height: 1)),
              const SizedBox(height: 4),
              Text('الجزء ${ar(app.khatmaJuz)} من ٣٠', style: sans(13, color: t.muted)),
            ]),
          ),
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('ورد اليوم', style: sans(12, color: t.muted)),
              const Spacer(),
              Text('${pagesLabel(app.khatmaDaily)} · قرأت ${ar(app.pagesToday)}', style: sans(12, color: t.muted)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('من', style: sans(11, color: t.faint)),
                Text('${q.surahOfPage(from).name} · ص ${ar(from)}', style: amiri(19, color: t.ink)),
              ]),
              Expanded(child: Container(height: 1, color: t.border, margin: const EdgeInsets.symmetric(horizontal: 14))),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('إلى', style: sans(11, color: t.faint)),
                Text('${q.surahOfPage(to).name} · ص ${ar(to)}', style: amiri(19, color: t.ink)),
              ]),
            ]),
            const SizedBox(height: 14),
            finished
                ? PrimaryButton('أتممت الختمة · ابدأ ختمة جديدة', height: 48, radius: 14, fontSize: 14, onTap: app.completeKhatma)
                : PrimaryButton('ابدأ الورد', height: 48, radius: 14, fontSize: 14, onTap: () => context.read<ShellController>().openPage(context, from)),
          ]),
        ),
        const SizedBox(height: 22),
        Text('هذا الأسبوع', style: sans(12, color: t.muted)),
        const SizedBox(height: 12),
        Row(children: [for (final d in days) Expanded(child: dayCell(d))]),
        const SizedBox(height: 22),
        Text(finished ? 'تقبّل الله منك' : 'بهذا المعدل تختم يوم ${hijriToday(now.add(Duration(days: daysLeft)))}',
            textAlign: TextAlign.center, style: sans(12, color: t.faint)),
        const SizedBox(height: 22),
        Text('مقدار الورد اليومي', style: sans(12, color: t.muted)),
        const SizedBox(height: 10),
        Segmented<int>(
          options: const [(5, '٥ صفحات'), (10, '١٠ صفحات'), (20, 'جزء'), (40, 'جزءان')],
          value: app.khatmaDaily,
          onChanged: app.setKhatmaDaily,
        ),
      ]),
    );
  }
}

class _Dashed extends CustomPainter {
  _Dashed(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    const n = 14;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromLTWH(.75, .75, s.width - 1.5, s.height - 1.5), i * 2 * math.pi / n, math.pi / n, false, p);
    }
  }

  @override
  bool shouldRepaint(_Dashed o) => o.c != c;
}
