import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/quran.dart';
import '../../state/hifz_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../shell.dart';
import 'tasmee_screen.dart';

/// «الحفظ» tab (prototype): plan presets → setup → dashboard.
class HifzScreen extends StatelessWidget {
  const HifzScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final h = context.watch<HifzState>();
    final Widget body = h.draft != null ? const _Setup() : (h.plan == null ? const _Plans() : const _Dashboard());
    return SafeArea(
      bottom: false,
      child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: KeyedSubtree(key: ValueKey(body.runtimeType), child: body)),
    );
  }
}

class _Plans extends StatelessWidget {
  const _Plans();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final h = context.read<HifzState>();
    return ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 104), children: [
      Text('خطط الحفظ', style: amiri(30, color: t.ink, height: 1.3)),
      const SizedBox(height: 4),
      Text('اختر خطة ثم عدّل مقدارها على وقتك. تقدر تغيّرها أي وقت.', style: sans(13, color: t.muted, height: 1.7)),
      const SizedBox(height: 18),
      for (final p in hifzPresets)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: () => h.pick(p),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
                  child: DiamondNumber(p.badge, size: 46, square: 26, textStyle: sans(13, w: FontWeight.w700, color: t.gold)),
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

class _Setup extends StatelessWidget {
  const _Setup();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final h = context.watch<HifzState>();
    final d = h.draft!;
    final pre = d.preset;
    final total = HifzState.planPages(d.id, d.dir).length;
    final e = HifzState.estimate(total, 0, d.per, d.days);
    Widget label(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: sans(12, color: t.muted)));

    return ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 104), children: [
      Row(children: [
        GestureDetector(onTap: h.cancelDraft, child: Text('رجوع', style: sans(13, color: t.accent))),
        const Spacer(),
        Text('إعداد الخطة', style: sans(13, color: t.muted)),
        const Spacer(),
        const SizedBox(width: 30),
      ]),
      const SizedBox(height: 18),
      Text(pre.name, style: amiri(30, color: t.ink, height: 1.3)),
      Text(pagesLabel(total), style: sans(13, color: t.muted)),
      const SizedBox(height: 18),
      label('المقدار اليومي'),
      Segmented<double>(
        options: const [(.25, 'ربع صفحة'), (.5, 'نصف صفحة'), (1, 'صفحة'), (2, 'صفحتان')],
        value: d.per,
        onChanged: (v) => h.updateDraft((x) => x.per = v),
      ),
      const SizedBox(height: 18),
      label('أيام الحفظ في الأسبوع'),
      Segmented<int>(options: const [(5, '٥ أيام'), (6, '٦ أيام'), (7, 'كل يوم')], value: d.days, onChanged: (v) => h.updateDraft((x) => x.days = v)),
      if (pre.full) ...[
        const SizedBox(height: 18),
        label('نقطة البداية'),
        Segmented<String>(options: const [('amma', 'من جزء عمّ'), ('fatiha', 'من الفاتحة')], value: d.dir, onChanged: (v) => h.updateDraft((x) => x.dir = v)),
      ],
      const SizedBox(height: 18),
      GroupCard(children: [
        RowTile(label: 'مراجعة قريبة', sub: 'آخر ٥ صفحات حفظتها، كل يوم', trailing: SkSwitch(value: d.near, onChanged: (v) => h.updateDraft((x) => x.near = v))),
        RowTile(label: 'مراجعة بعيدة', sub: 'تدور على كل محفوظك مرة في الأسبوع', trailing: SkSwitch(value: d.far, onChanged: (v) => h.updateDraft((x) => x.far = v))),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('بهذا المعدّل تُتمّ الحفظ خلال', style: sans(12, color: t.muted)),
          const SizedBox(height: 6),
          Text(e.span, style: sans(26, w: FontWeight.w600, color: t.gold)),
          const SizedBox(height: 6),
          Text('تقريباً في ${e.date} · نحو ${ar(HifzState.dailyMinutes(d))} دقيقة يومياً', style: sans(12, color: t.muted)),
        ]),
      ),
      const SizedBox(height: 18),
      PrimaryButton('ابدأ الخطة', onTap: h.start),
    ]);
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final h = context.watch<HifzState>();
    final p = h.plan!;
    final shell = context.read<ShellController>();
    final pct = h.total == 0 ? 0 : (h.done / h.total * 100).round();
    final e = h.estimateNow;
    final tasks = h.tasks;
    final nDone = tasks.where((x) => h.isDone(x.key)).length;
    final all = h.allDone;
    final testTask = tasks.where((x) => x.key == 'new').firstOrNull ?? tasks.firstOrNull;

    Widget stat(String l, String v, {Color? c}) => Row(children: [
          Text(l, style: sans(13, color: t.muted)),
          const Spacer(),
          Text(v, style: sans(13, w: FontWeight.w600, color: c ?? t.ink)),
        ]);

    return ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 104), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('خطتك · اليوم ${ar(p.day)}', style: sans(12, color: t.muted)),
            Text(p.name, style: amiri(26, color: t.ink, height: 1.35)),
          ]),
        ),
        GestureDetector(onTap: h.edit, child: Text('تعديل', style: sans(13, color: t.accent))),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Ring(
            value: pct / 100,
            size: 104,
            thickness: 6,
            color: t.gold,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${ar(pct)}٪', style: sans(24, w: FontWeight.w600, color: t.ink, height: 1.1)),
              Text('محفوظ', style: sans(10, color: t.muted)),
            ]),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(children: [
              stat('المحفوظ', HifzState.pagesLabelShort(h.done)),
              const SizedBox(height: 8),
              stat('المتبقي', HifzState.pagesLabelShort(h.total - h.done)),
              const SizedBox(height: 8),
              stat('الختم المتوقع', h.finished ? 'تمّت' : e.date),
              const SizedBox(height: 8),
              stat('أيام متتالية', '${ar(p.streak)} يوم', c: t.gold),
            ]),
          ),
        ]),
      ),
      if (h.finished) ...[
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(18)),
          child: Text('أتممت الخطة، بارك الله فيك وفي حفظك', textAlign: TextAlign.center, style: amiri(20, color: t.onAccent)),
        ),
      ],
      const SizedBox(height: 18),
      Row(children: [
        Text('مهام اليوم', style: sans(12, color: t.muted)),
        const Spacer(),
        Text('${ar(nDone)} من ${ar(tasks.length)}', style: sans(12, color: t.muted)),
      ]),
      for (final x in tasks)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          child: Row(children: [
            GestureDetector(
              onTap: () => h.toggleTask(x.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: h.isDone(x.key) ? t.accent : Colors.transparent,
                  border: h.isDone(x.key) ? null : Border.all(color: t.line, width: 1.5),
                ),
                child: h.isDone(x.key) ? Icon(Icons.check_rounded, size: 16, color: t.onAccent) : null,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Opacity(
                opacity: h.isDone(x.key) ? .55 : 1,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.kind, style: sans(11, w: FontWeight.w600, color: t.gold)),
                  Text(x.title, style: sans(15, w: FontWeight.w600, color: t.ink)),
                  Text(x.sub, style: sans(11, color: t.muted)),
                ]),
              ),
            ),
            GestureDetector(
              onTap: () => shell.openPage(context, x.page),
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(17)),
                child: Text('افتح', style: sans(12, color: t.ink)),
              ),
            ),
          ]),
        ),
      const SizedBox(height: 14),
      if (testTask != null) ...[
        PrimaryButton('ابدأ التسميع', height: 50, radius: 14, fontSize: 15, onTap: () {
          final ayat = [for (var pg = testTask.fromPage; pg <= testTask.toPage; pg++) ...Quran.I.ayatOnPage(pg)];
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => TasmeeScreen(ayat: ayat, title: testTask.title)));
        }),
        const SizedBox(height: 10),
      ],
      GestureDetector(
        onTap: h.nextDay,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: all ? t.accent : t.soft, borderRadius: BorderRadius.circular(14)),
          child: Text(all ? 'أنهيت ورد اليوم · انتقل لليوم التالي' : 'انتقل لليوم التالي', style: sans(14, w: FontWeight.w600, color: all ? t.onAccent : t.muted)),
        ),
      ),
      const SizedBox(height: 18),
      Text(p.id == 'full' ? 'الأجزاء' : 'الصفحات', style: sans(12, color: t.muted)),
      const SizedBox(height: 10),
      if (p.id == 'full')
        GridView.count(
          crossAxisCount: 10,
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var j = 1; j <= 30; j++)
              Builder(builder: (_) {
                final f = h.juzFraction(j);
                final full = f >= 1;
                return Pie(
                  value: full ? 1 : f,
                  color: full ? t.accent : t.gold,
                  track: t.soft,
                  child: Center(child: Text(ar(j), style: sans(11, w: FontWeight.w600, color: full ? t.onAccent : t.ink))),
                );
              }),
          ],
        )
      else
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final (k, pg) in h.order.indexed)
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: k < h.done.floor() ? t.accent : (k == h.done.floor() ? t.gold2 : t.soft), borderRadius: BorderRadius.circular(7)),
              child: Text(ar(pg), style: sans(9, color: k <= h.done.floor() ? t.onAccent : t.muted)),
            ),
        ]),
      const SizedBox(height: 10),
      Center(child: TextButton(onPressed: h.reset, child: Text('اختيار خطة أخرى', style: sans(13, color: t.muted)))),
    ]);
  }
}
