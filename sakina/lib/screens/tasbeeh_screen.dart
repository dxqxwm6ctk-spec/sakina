import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../features/dhikr_bank/screens/dhikr_bank_screen.dart';
import '../features/dhikr_bank/state/dhikr_bank_state.dart';
import '../features/dhikr_bank/widgets/dhikr_sheets.dart';
import '../state/worship_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';
import 'dhikr_voice_row.dart';
import 'tasbeeh_remote_sheet.dart';

/// «المسبحة» (screen 18) — linked directly to the selected dhikr in Dhikr Bank.
class TasbeehScreen extends StatelessWidget {
  const TasbeehScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.watch<WorshipState>();
    final bank = context.watch<DhikrBankState>();
    final selected = bank.selectedDhikr;
    final bal = bank.balanceOf(selected.id);

    void tap() {
      final cycleDone = w.tap();
      bank.recordTasbeehTap(selected.id);
      cycleDone ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();
    }

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const BackHeader(title: ''),
        PageTitle(
          tr('المسبحة'),
          action: tr('بنك الذكر'),
          onAction: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const DhikrBankScreen()),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final d in bank.activeTypes) ...[
              SkChip(
                d.name,
                selected: d.id == selected.id,
                height: 36,
                fontSize: 13,
                onTap: () {
                  if (d.id != selected.id) {
                    bank.selectDhikr(d.id);
                    w.reset();
                  }
                },
              ),
              const SizedBox(width: 8),
            ],
            SkChip(
              '+ مخصص',
              selected: false,
              height: 36,
              fontSize: 13,
              onTap: () => showCustomDhikrSheet(context),
            ),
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
              const SizedBox(height: 20),
              Text(selected.text, textAlign: TextAlign.center, style: amiri(26, color: t.ink)),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DhikrBankScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: t.soft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: t.line),
                  ),
                  child: Text(
                    'رصيد ${selected.name} مدى الحياة: ${formatCount(bal.lifetime)}',
                    style: sans(12, color: t.gold, w: FontWeight.w600),
                  ),
                ),
              ),
            ]),
          ),
        ),
        DhikrVoiceRow(dhikr: selected.text, name: selected.name, onPass: tap),
        const TasbeehRemoteRow(),
        Container(
          margin: EdgeInsets.only(bottom: 18 + MediaQuery.paddingOf(context).bottom),
          decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(18)),
          child: IntrinsicHeight(
            child: Row(children: [
              _stat(t, ar(w.cycles), tr('دورات')),
              VerticalDivider(width: 1, color: t.line),
              _stat(t, formatCount(bal.today), '${selected.name} ${tr('اليوم')}'),
              VerticalDivider(width: 1, color: t.line),
              Expanded(
                child: InkWell(
                  onTap: () {
                    w.reset();
                    bank.resetTasbeehSession();
                    HapticFeedback.lightImpact();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      Text(tr('تصفير'), style: sans(18, w: FontWeight.w600, color: t.accent)),
                      Text('الدورة', style: sans(11, color: t.faint)),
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
          child: Column(children: [
            Text(v, style: sans(18, w: FontWeight.w600, color: t.ink)),
            Text(l, style: sans(11, color: t.faint), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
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
}
