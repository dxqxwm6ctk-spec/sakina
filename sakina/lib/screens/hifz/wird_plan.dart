import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/tr.dart';
import '../../services/notify.dart';
import '../../services/prayer.dart';
import '../../state/app_state.dart';
import '../../state/wird_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../shell.dart';

const _padding = EdgeInsets.fromLTRB(22, 14, 22, 104);

/// «خطط الورد»: how much to read each day.
class WirdPlans extends StatelessWidget {
  const WirdPlans({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.read<WirdState>();
    return ListView(padding: _padding, children: [
      Text(tr('خطط الورد'), style: amiri(30, color: t.ink, height: 1.3)),
      const SizedBox(height: 4),
      Text(tr('اختر وردك اليومي من القراءة ثم عدّله على وقتك. تقدر تغيّره أي وقت.'), style: sans(13, color: t.muted, height: 1.7)),
      const SizedBox(height: 18),
      for (final p in wirdPresets)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => w.pick(p),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(border: Border.all(color: p.custom ? t.gold.withValues(alpha: .4) : t.line), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.custom ? t.gold.withValues(alpha: .12) : t.soft, borderRadius: BorderRadius.circular(14)),
                  child: p.custom
                      ? Icon(Icons.edit_note_rounded, color: t.gold, size: 26)
                      : DiamondNumber(p.badge, size: 46, square: 26, textStyle: sans(13, w: FontWeight.w700, color: t.gold)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, style: amiri(19, color: t.ink, height: 1.35)),
                    Text(p.sub, style: sans(12, color: t.muted)),
                  ]),
                ),
                Text('‹', style: sans(18, color: t.muted)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class WirdSetup extends StatelessWidget {
  const WirdSetup({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.watch<WirdState>();
    final app = context.watch<AppState>();
    final prayer = context.read<PrayerService>();
    final d = w.draft;
    // Fading out after the change of screen.
    if (d == null) return const SizedBox.shrink();
    final read = app.khatmaPages.length;
    final fromStart = d.restart || w.finished;
    final e = WirdState.estimate(fromStart ? 604 : 604 - read, d.per);
    Widget label(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: sans(12, color: t.muted)));
    Widget step(IconData i, String tip, int by) {
      final to = (d.per + by).clamp(1, 100);
      return IconButton(
        tooltip: tip,
        onPressed: to == d.per ? null : () => w.updateDraft((x) => x.per = to),
        icon: Icon(i, color: to == d.per ? t.faint : t.accent),
      );
    }

    Future<void> pickTime() async {
      final at = await showTimePicker(context: context, initialTime: app.wirdTime);
      if (at == null) return;
      app.setWird(true, at);
      await Notify.reschedule(app, prayer);
    }

    Future<void> remind(bool on) async {
      if (on) await Notify.requestPermission();
      app.setWird(on);
      await Notify.reschedule(app, prayer);
    }

    return ListView(padding: _padding, children: [
      Row(children: [
        GestureDetector(onTap: w.cancelDraft, child: Text(tr('رجوع'), style: sans(13, color: t.accent))),
        const Spacer(),
        Text(tr('إعداد الخطة'), style: sans(13, color: t.muted)),
        const Spacer(),
        const SizedBox(width: 30),
      ]),
      const SizedBox(height: 18),
      Text(tr('وردك اليومي'), style: amiri(30, color: t.ink, height: 1.3)),
      const SizedBox(height: 18),
      label(tr('المقدار اليومي')),
      Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          step(Icons.remove_rounded, tr('أقل'), -1),
          Expanded(child: Text(pagesLabel(d.per), textAlign: TextAlign.center, style: sans(20, w: FontWeight.w600, color: t.ink))),
          step(Icons.add_rounded, tr('أكثر'), 1),
        ]),
      ),
      const SizedBox(height: 10),
      Segmented<int>(
        options: [(5, tr('٥ صفحات')), (10, tr('١٠ صفحات')), (20, tr('جزء')), (40, tr('جزءان'))],
        value: d.per,
        onChanged: (v) => w.updateDraft((x) => x.per = v),
      ),
      if (read > 0 && !w.finished) ...[
        const SizedBox(height: 18),
        label(tr('نقطة البداية')),
        Segmented<bool>(
          options: [(false, tr('من حيث وصلت · ص {0}', [ar(app.khatmaNextPage)])), (true, tr('من الفاتحة'))],
          value: d.restart,
          onChanged: (v) => w.updateDraft((x) => x.restart = v),
        ),
        if (d.restart)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(tr('سيُصفَّر تقدّمك في الختمة الحالية ({0}).', [pagesLabel(read)]), style: sans(12, color: t.errInk)),
          ),
      ],
      const SizedBox(height: 18),
      GroupCard(children: [
        RowTile(
          label: tr('وزّعه على الصلوات'),
          sub: d.per >= 5 ? tr('نحو {0} بعد كل صلاة', [pagesLabel((d.per / 5).ceil())]) : tr('يحتاج خمس صفحات في اليوم أو أكثر'),
          trailing: SkSwitch(value: d.split && d.per >= 5, onChanged: d.per >= 5 ? (v) => w.updateDraft((x) => x.split = v) : null),
        ),
        RowTile(
          label: tr('تذكير الورد'),
          sub: app.wirdReminder ? tr('كل يوم {0} · اضغط للتغيير', [arTime(DateTime(2000, 1, 1, app.wirdTime.hour, app.wirdTime.minute))]) : null,
          onTap: app.wirdReminder ? pickTime : null,
          trailing: SkSwitch(value: app.wirdReminder, onChanged: remind),
        ),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('بهذا المعدّل تختم خلال'), style: sans(12, color: t.muted)),
          const SizedBox(height: 6),
          Text(e.span, style: sans(26, w: FontWeight.w600, color: t.gold)),
          const SizedBox(height: 6),
          Text(tr('في {0}', [e.date]), style: sans(12, color: t.muted)),
        ]),
      ),
      const SizedBox(height: 18),
      PrimaryButton(w.active ? tr('احفظ التعديل') : tr('ابدأ الخطة'), onTap: () {
        w.start();
        // The reminder says how much is left of the day's amount.
        Notify.reschedule(app, prayer).ignore();
      }),
    ]);
  }
}

class WirdDashboard extends StatelessWidget {
  const WirdDashboard({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.watch<WirdState>();
    final app = context.watch<AppState>();
    final shell = context.read<ShellController>();
    final pct = (app.khatmaProgress * 100).floor();
    final tasks = w.tasks;
    final read = w.readToday, total = w.today.length;

    Widget stat(String l, String v, {Color? c}) => Row(children: [
          Text(l, style: sans(13, color: t.muted)),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerEnd, child: Text(v, style: sans(13, w: FontWeight.w600, color: c ?? t.ink))),
          ),
        ]);

    return ListView(padding: _padding, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('وردك · اليوم {0}', [ar(w.day)]), style: sans(12, color: t.muted)),
            Text(tr('{0} كل يوم', [pagesLabel(w.per)]), style: amiri(26, color: t.ink, height: 1.35)),
          ]),
        ),
        GestureDetector(onTap: w.edit, child: Text(tr('تعديل'), style: sans(13, color: t.accent))),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Ring(
            value: total == 0 ? 1 : read / total,
            size: 104,
            thickness: 6,
            color: t.gold,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('{0} من {1}', [ar(read), ar(total)]), style: sans(19, w: FontWeight.w600, color: t.ink, height: 1.1)),
              const SizedBox(height: 2),
              Text(tr('ورد اليوم'), style: sans(10, color: t.muted)),
            ]),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(children: [
              stat(tr('الختمة'), tr('{0}٪', [ar(pct)])),
              const SizedBox(height: 8),
              stat(tr('المتبقي'), pagesLabel(604 - app.khatmaPages.length)),
              const SizedBox(height: 8),
              stat(tr('الختم المتوقع'), w.finished ? tr('تمّت') : w.estimateNow.date),
              const SizedBox(height: 8),
              stat(tr('أيام متتالية'), tr('{0} يوم', [ar(w.streak)]), c: t.gold),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      if (w.finished) ...[
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(18)),
          child: Text(tr('أتممت الختمة، تقبّل الله منك'), textAlign: TextAlign.center, style: amiri(20, color: t.onAccent)),
        ),
        const SizedBox(height: 14),
        PrimaryButton(tr('ابدأ ختمة جديدة'), height: 50, radius: 14, fontSize: 15, onTap: w.newKhatma),
        const SizedBox(height: 18),
      ] else ...[
        Text(w.allDone ? tr('أتممت ورد اليوم، تقبّل الله') : tr('تُعلَّم الصفحة تلقائياً حين تفتحها في المصحف'), style: sans(12, color: w.allDone ? t.gold : t.muted)),
        for (final x in tasks)
          Builder(builder: (context) {
            final done = x.pages.every(w.isRead);
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
              child: Row(children: [
                Semantics(
                  button: true,
                  checked: done,
                  label: x.kind,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => w.toggle(x),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: done ? t.accent : Colors.transparent,
                        border: done ? null : Border.all(color: t.line, width: 1.5),
                      ),
                      child: done ? Icon(Icons.check_rounded, size: 16, color: t.onAccent) : null,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Opacity(
                    opacity: done ? .55 : 1,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.kind, style: sans(11, w: FontWeight.w600, color: t.gold)),
                      Text(x.title, style: sans(15, w: FontWeight.w600, color: t.ink)),
                      Text(x.sub, style: sans(11, color: t.muted)),
                    ]),
                  ),
                ),
                GestureDetector(
                  // Carries on from the first page of it not read yet.
                  onTap: () => shell.openPage(context, x.pages.firstWhere((p) => !w.isRead(p), orElse: () => x.pages.first)),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(17)),
                    child: Text(tr('افتح'), style: sans(12, color: t.ink)),
                  ),
                ),
              ]),
            );
          }),
        const SizedBox(height: 14),
        if (!w.allDone && total > 0) ...[
          PrimaryButton(read == 0 ? tr('ابدأ الورد') : tr('أكمل الورد'), height: 50, radius: 14, fontSize: 15,
              onTap: () => shell.openPage(context, w.today.firstWhere((p) => !w.isRead(p)))),
          const SizedBox(height: 18),
        ],
      ],
      Text(tr('الأجزاء'), style: sans(12, color: t.muted)),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 10,
        mainAxisSpacing: 5,
        crossAxisSpacing: 5,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var j = 1; j <= 30; j++)
            Builder(builder: (_) {
              final f = w.juzFraction(j);
              final full = f >= 1;
              return Pie(
                value: f,
                color: full ? t.accent : t.gold,
                track: t.soft,
                child: Center(child: Text(ar(j), style: sans(11, w: FontWeight.w600, color: full ? t.onAccent : t.ink))),
              );
            }),
        ],
      ),
      const SizedBox(height: 10),
      Center(child: TextButton(onPressed: w.reset, child: Text(tr('اختيار خطة أخرى'), style: sans(13, color: t.muted)))),
    ]);
  }
}
