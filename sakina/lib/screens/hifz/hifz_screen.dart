import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/mutashabihat.dart';
import '../../data/quran.dart';
import '../mutashabihat_screen.dart';
import '../../services/recitation_follow.dart';
import '../../state/hifz_state.dart';
import '../../state/wird_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../shell.dart';
import 'tasmee_screen.dart';
import 'wird_plan.dart';
import '../../l10n/tr.dart';

/// «الحفظ» tab (prototype): plan presets → setup → dashboard, for memorising
/// and, beside it, for the daily reading («الورد»).
class HifzScreen extends StatelessWidget {
  const HifzScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final h = context.watch<HifzState>();
    final w = context.watch<WirdState>();
    final Widget body = w.showing
        ? (w.draft != null ? const WirdSetup() : (w.active ? const WirdDashboard() : const WirdPlans()))
        : h.pickingSurahs
            ? const _SurahPicker()
            : h.draft != null
                ? const _Setup()
                : (h.plan == null ? const _Plans() : const _Dashboard());
    final settingUp = w.showing ? w.draft != null : h.draft != null || h.pickingSurahs;
    return SafeArea(
      bottom: false,
      child: Column(children: [
        if (!settingUp)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
            child: Segmented<bool>(options: [(false, tr('الحفظ')), (true, tr('الورد'))], value: w.showing, onChanged: w.show),
          ),
        Expanded(
          child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: KeyedSubtree(key: ValueKey('${body.runtimeType}${h.pickingSurahs}'), child: body)),
        ),
      ]),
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
      Text(tr('خطط الحفظ'), style: amiri(30, color: t.ink, height: 1.3)),
      const SizedBox(height: 4),
      Text(tr('اختر خطة ثم عدّل مقدارها على وقتك. تقدر تغيّرها أي وقت.'), style: sans(13, color: t.muted, height: 1.7)),
      const SizedBox(height: 18),
      for (final p in hifzPresets)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: () => h.pick(p),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(border: Border.all(color: p.custom ? t.gold.withValues(alpha: .4) : t.line), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                if (p.custom)
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: t.gold.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
                    child: Icon(Icons.edit_note_rounded, color: t.gold, size: 26),
                  )
                else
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
    final d = h.draft;
    // Fading out after the change of screen.
    if (d == null) return const SizedBox.shrink();
    final pre = d.preset;
    final total = HifzState.planPages(d.id, d.dir, surahs: d.surahs).length;
    final e = HifzState.estimate(total, 0, d.per, d.days);
    Widget label(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: sans(12, color: t.muted)));

    return ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 104), children: [
      Row(children: [
        GestureDetector(onTap: h.cancelDraft, child: Text(tr('رجوع'), style: sans(13, color: t.accent))),
        const Spacer(),
        Text(tr('إعداد الخطة'), style: sans(13, color: t.muted)),
        const Spacer(),
        const SizedBox(width: 30),
      ]),
      const SizedBox(height: 18),
      Text(d.id == 'custom' ? HifzState.customDraftName(d.surahs) : pre.name, style: amiri(30, color: t.ink, height: 1.3)),
      Text(pagesLabel(total), style: sans(13, color: t.muted)),
      const SizedBox(height: 18),
      label(tr('المقدار اليومي')),
      Segmented<double>(
        options: [(.25, tr('ربع صفحة')), (.5, tr('نصف صفحة')), (1, tr('صفحة')), (2, tr('صفحتان'))],
        value: d.per,
        onChanged: (v) => h.updateDraft((x) => x.per = v),
      ),
      const SizedBox(height: 18),
      label(tr('أيام الحفظ في الأسبوع')),
      Segmented<int>(options: [(5, tr('٥ أيام')), (6, tr('٦ أيام')), (7, tr('كل يوم'))], value: d.days, onChanged: (v) => h.updateDraft((x) => x.days = v)),
      if (pre.full) ...[
        const SizedBox(height: 18),
        label(tr('نقطة البداية')),
        Segmented<String>(options: [('amma', tr('من جزء عمّ')), ('fatiha', tr('من الفاتحة'))], value: d.dir, onChanged: (v) => h.updateDraft((x) => x.dir = v)),
      ],
      const SizedBox(height: 18),
      GroupCard(children: [
        RowTile(label: tr('مراجعة قريبة'), sub: tr('آخر ٥ صفحات حفظتها، كل يوم'), trailing: SkSwitch(value: d.near, onChanged: (v) => h.updateDraft((x) => x.near = v))),
        RowTile(label: tr('مراجعة بعيدة'), sub: tr('تدور على كل محفوظك مرة في الأسبوع'), trailing: SkSwitch(value: d.far, onChanged: (v) => h.updateDraft((x) => x.far = v))),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('بهذا المعدّل تُتمّ الحفظ خلال'), style: sans(12, color: t.muted)),
          const SizedBox(height: 6),
          Text(e.span, style: sans(26, w: FontWeight.w600, color: t.gold)),
          const SizedBox(height: 6),
          Text(tr('تقريباً في {0} · نحو {1} دقيقة يومياً', [e.date, ar(HifzState.dailyMinutes(d))]), style: sans(12, color: t.muted)),
        ]),
      ),
      const SizedBox(height: 18),
      PrimaryButton(tr('ابدأ الخطة'), onTap: h.start),
    ]);
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard();
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final h = context.watch<HifzState>();
    final p = h.plan;
    // Fading out after the change of screen.
    if (p == null) return const SizedBox.shrink();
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
            Text(tr('خطتك · اليوم {0}', [ar(p.day)]), style: sans(12, color: t.muted)),
            Text(p.name, style: amiri(26, color: t.ink, height: 1.35)),
          ]),
        ),
        GestureDetector(onTap: h.edit, child: Text(tr('تعديل'), style: sans(13, color: t.accent))),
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
              Text(tr('{0}٪', [ar(pct)]), style: sans(24, w: FontWeight.w600, color: t.ink, height: 1.1)),
              Text(tr('محفوظ'), style: sans(10, color: t.muted)),
            ]),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(children: [
              stat(tr('المحفوظ'), HifzState.pagesLabelShort(h.done)),
              const SizedBox(height: 8),
              stat(tr('المتبقي'), HifzState.pagesLabelShort(h.total - h.done)),
              const SizedBox(height: 8),
              stat(tr('الختم المتوقع'), h.finished ? tr('تمّت') : e.date),
              const SizedBox(height: 8),
              stat(tr('أيام متتالية'), tr('{0} يوم', [ar(p.streak)]), c: t.gold),
            ]),
          ),
        ]),
      ),
      if (h.finished) ...[
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(18)),
          child: Text(tr('أتممت الخطة، بارك الله فيك وفي حفظك'), textAlign: TextAlign.center, style: amiri(20, color: t.onAccent)),
        ),
      ],
      const SizedBox(height: 18),
      Row(children: [
        Text(tr('مهام اليوم'), style: sans(12, color: t.muted)),
        const Spacer(),
        Text(tr('{0} من {1}', [ar(nDone), ar(tasks.length)]), style: sans(12, color: t.muted)),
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
                child: Text(tr('افتح'), style: sans(12, color: t.ink)),
              ),
            ),
          ]),
        ),
      // The similar ayat of the surah being memorised, with their rules.
      if (testTask != null)
        Builder(builder: (context) {
          final sn = Quran.I.surahOfPage(testTask.fromPage).n;
          final n = Mutashabihat.loaded?.groups.where((g) => g.ayat.any((a) => a.surah == sn)).length ?? 0;
          if (n == 0) return const SizedBox.shrink();
          return GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MutashabihatScreen(surah: sn))),
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.compare_arrows_rounded, size: 20, color: t.gold),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('متشابهات سورة {0} · {1} مجموعة', [Quran.I.surah(sn).name, ar(n)]), style: sans(14, w: FontWeight.w600, color: t.ink))),
                Text('‹', style: sans(18, color: t.muted)),
              ]),
            ),
          );
        }),
      const SizedBox(height: 14),
      if (testTask != null) ...[
        PrimaryButton(tr('ابدأ التسميع'), height: 50, radius: 14, fontSize: 15, onTap: () {
          final ayat = [for (final pg in testTask.allPages) ...Quran.I.ayatOnPage(pg)];
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => TasmeeScreen(ayat: ayat, title: testTask.title)));
        }),
        if (RecitationFollow.I.supported) ...[
          const SizedBox(height: 8),
          // The same test on the Mushaf page itself: the ayat hidden, revealed as you recite.
          GestureDetector(
            onTap: () {
              shell.openPage(context, testTask.fromPage);
              RecitationFollow.I.openDock(Quran.I.firstAyahOnPage(testTask.fromPage), hidden: true);
            },
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(14)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.visibility_off_rounded, size: 18, color: t.ink),
                const SizedBox(width: 8),
                Text(tr('سمّع على المصحف والآيات مخفية'), style: sans(14, w: FontWeight.w600, color: t.ink)),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 10),
      ],
      GestureDetector(
        onTap: h.nextDay,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: all ? t.accent : t.soft, borderRadius: BorderRadius.circular(14)),
          child: Text(all ? tr('أنهيت ورد اليوم · انتقل لليوم التالي') : tr('انتقل لليوم التالي'), style: sans(14, w: FontWeight.w600, color: all ? t.onAccent : t.muted)),
        ),
      ),
      const SizedBox(height: 18),
      Text(p.id == 'full' ? tr('الأجزاء') : tr('الصفحات'), style: sans(12, color: t.muted)),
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
      Center(child: TextButton(onPressed: h.reset, child: Text(tr('اختيار خطة أخرى'), style: sans(13, color: t.muted)))),
    ]);
  }
}

class _SurahPicker extends StatefulWidget {
  const _SurahPicker();
  @override
  State<_SurahPicker> createState() => _SurahPickerState();
}

class _SurahPickerState extends State<_SurahPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final h = context.watch<HifzState>();
    final d = h.draft;
    // Fading out after the change of screen.
    if (d == null) return const SizedBox.shrink();
    final q = Quran.I;
    final surahs = q.surahs;
    final filtered = _query.isEmpty
        ? surahs
        : surahs.where((s) => s.nameAr.contains(_query) || s.en.toLowerCase().contains(_query.toLowerCase()) || '${s.n}' == _query).toList();
    final totalPages = d.surahs.isEmpty ? 0 : HifzState.customPages(d.surahs).length;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
        child: Row(children: [
          GestureDetector(onTap: h.cancelDraft, child: Text(tr('رجوع'), style: sans(13, color: t.accent))),
          const Spacer(),
          Text(tr('اختر السور'), style: sans(13, color: t.muted)),
          const Spacer(),
          const SizedBox(width: 30),
        ]),
      ),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Container(
          height: 40,
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(12)),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            textDirection: TextDirection.rtl,
            style: sans(14, color: t.ink),
            decoration: InputDecoration(
              hintText: tr('ابحث عن سورة'),
              hintStyle: sans(14, color: t.muted),
              prefixIcon: Icon(Icons.search, size: 20, color: t.muted),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
      ),
      if (d.surahs.isNotEmpty) ...[
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(children: [
            Text(tr('{0} سورة · {1}', [ar(d.surahs.length), pagesLabel(totalPages)]), style: sans(12, color: t.gold)),
            const Spacer(),
            GestureDetector(
              onTap: h.clearSurahs,
              child: Text(tr('مسح الكل'), style: sans(12, color: t.muted)),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 8),
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
          itemCount: filtered.length,
          itemBuilder: (_, i) {
            final s = filtered[i];
            final sel = d.surahs.contains(s.n);
            return GestureDetector(
              onTap: () => h.toggleSurah(s.n),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line.withValues(alpha: .3)))),
                child: Row(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: sel ? t.accent : Colors.transparent,
                      border: sel ? null : Border.all(color: t.line, width: 1.5),
                    ),
                    child: sel ? Icon(Icons.check_rounded, size: 14, color: t.onAccent) : null,
                  ),
                  const SizedBox(width: 12),
                  DiamondNumber(ar(s.n), size: 34, square: 22, textStyle: sans(10, w: FontWeight.w600, color: t.gold)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.nameAr, style: amiri(17, color: t.ink, height: 1.3)),
                      Text('${ar(s.verses)} ${tr('آية')} · ${s.meccan ? tr('مكية') : tr('مدنية')}', style: sans(11, color: t.muted)),
                    ]),
                  ),
                  Text(tr('ص {0}', [ar(s.page)]), style: sans(11, color: t.muted)),
                ]),
              ),
            );
          },
        ),
      ),
      Container(
        // Clears the floating tab bar, which overlays the tab's bottom.
        padding: EdgeInsets.fromLTRB(22, 12, 22, MediaQuery.paddingOf(context).bottom + 96),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: t.line))),
        child: PrimaryButton(
          tr('التالي · {0} سورة', [ar(d.surahs.length)]),
          onTap: d.surahs.isEmpty ? null : h.confirmSurahs,
        ),
      ),
    ]);
  }
}
