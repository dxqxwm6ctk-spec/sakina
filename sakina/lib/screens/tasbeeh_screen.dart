import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/worship_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';

/// «المسبحة» (screen 18).
class TasbeehScreen extends StatelessWidget {
  const TasbeehScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.watch<WorshipState>();
    void tap() => w.tap() ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const BackHeader(title: ''),
        PageTitle(tr('المسبحة'), action: tr('السجل'), onAction: () => _history(context, w)),
        const SizedBox(height: 22),
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (i, p) in tasbeehPhrases.indexed) ...[
              SkChip(p.$1, selected: w.phrase == i, height: 36, fontSize: 13, onTap: () => w.setPhrase(i)),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: tap,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Ring(
                value: w.target == 0 ? 0 : w.count / w.target,
                size: 250,
                thickness: 6,
                color: t.gold,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(ar(w.count), style: sans(64, w: FontWeight.w600, color: t.ink, height: 1)),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () => _target(context, w),
                      child: Text(w.target == 0 ? tr('بلا حد') : tr('من {0}', [ar(w.target)]), style: sans(13, color: t.muted)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 22),
              Text(tasbeehPhrases[w.phrase].$2, textAlign: TextAlign.center, style: amiri(26, color: t.ink)),
            ]),
          ),
        ),
        Container(
          margin: EdgeInsets.only(bottom: 18 + MediaQuery.paddingOf(context).bottom),
          decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(18)),
          child: IntrinsicHeight(
            child: Row(children: [
              _stat(t, ar(w.cycles), tr('دورات')),
              VerticalDivider(width: 1, color: t.line),
              _stat(t, ar(w.today), tr('اليوم')),
              VerticalDivider(width: 1, color: t.line),
              Expanded(
                child: InkWell(
                  onTap: () {
                    w.reset();
                    HapticFeedback.lightImpact();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      Text(tr('تصفير'), style: sans(18, w: FontWeight.w600, color: t.accent)),
                      Text(tr('العدّاد'), style: sans(11, color: t.faint)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stat(Sk t, String v, String l) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [Text(v, style: sans(18, w: FontWeight.w600, color: t.ink)), Text(l, style: sans(11, color: t.faint))]),
        ),
      );

  void _target(BuildContext context, WorshipState w) {
    final t = context.sk;
    showModalBottomSheet(
      context: context,
      backgroundColor: t.bg,
      builder: (c) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('عدد الدورة'), style: amiri(22, color: t.ink)),
          const SizedBox(height: 14),
          Segmented<int>(
            options: [(33, tr('٣٣')), (99, tr('٩٩')), (100, tr('١٠٠')), (0, tr('بلا حد'))],
            value: w.target,
            onChanged: (v) {
              w.setTarget(v);
              Navigator.pop(c);
            },
          ),
        ]),
      ),
    );
  }

  void _history(BuildContext context, WorshipState w) {
    final t = context.sk;
    final now = DateTime.now();
    showModalBottomSheet(
      context: context,
      backgroundColor: t.bg,
      builder: (c) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('سجل التسبيح'), style: amiri(22, color: t.ink)),
          const SizedBox(height: 10),
          GroupCard(children: [
            for (var i = 0; i < 7; i++)
              RowTile(
                height: 44,
                label: i == 0 ? tr('اليوم') : (i == 1 ? tr('أمس') : arWeekdays[now.subtract(Duration(days: i)).weekday - 1]),
                value: ar(w.history[dayKey(now.subtract(Duration(days: i)))] ?? 0),
              ),
          ]),
        ]),
      ),
    );
  }
}
