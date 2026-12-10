import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../screens/tasbeeh_screen.dart';
import '../../../theme/tokens.dart';
import '../../../util/arabic.dart';
import '../../../widgets/common.dart';
import '../models/dhikr_models.dart';
import '../state/dhikr_bank_state.dart';
import '../widgets/dhikr_sheets.dart';

class DhikrBankScreen extends StatefulWidget {
  const DhikrBankScreen({super.key});

  @override
  State<DhikrBankScreen> createState() => _DhikrBankScreenState();
}

class _DhikrBankScreenState extends State<DhikrBankScreen> {
  int _tab = 0; // 0: أذكاري | 1: السجل | 2: الإحصائيات
  DhikrSource? _sourceFilter;
  String? _dhikrFilter;

  @override
  void initState() {
    super.initState();
    final bank = context.read<DhikrBankState>();
    if (!bank.initialized) {
      bank.init();
    } else {
      bank.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final bank = context.watch<DhikrBankState>();

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const BackHeader(title: ''),
        PageTitle(
          'بنك الذكر',
          action: '+ ذكر مخصص',
          onAction: () => showCustomDhikrSheet(context),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            padding: EdgeInsets.only(bottom: 28 + MediaQuery.paddingOf(context).bottom),
            children: [
              _HeroCard(bank: bank),
              const SizedBox(height: 16),
              Segmented<int>(
                options: const [
                  (0, 'أذكاري'),
                  (1, 'السجل'),
                  (2, 'الإحصائيات'),
                ],
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              const SizedBox(height: 16),
              if (_tab == 0) _buildMyDhikrs(context, t, bank),
              if (_tab == 1) _buildLogTab(context, t, bank),
              if (_tab == 2) _buildStatsTab(context, t, bank),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildMyDhikrs(BuildContext context, Sk t, DhikrBankState bank) {
    final list = bank.activeTypes;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final d in list) ...[
        _DhikrCard(
          dhikr: d,
          balance: bank.balanceOf(d.id),
          selected: d.id == bank.selectedDhikrId,
          onTasbeeh: () {
            bank.selectDhikr(d.id);
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasbeehScreen()));
          },
          onManualAdd: () => showManualDhikrSheet(context, initialDhikrId: d.id),
          onEdit: () => showCustomDhikrSheet(context, editing: d),
          onArchive: () async {
            await bank.setArchived(d.id, true);
            if (context.mounted) {
              toast(context, 'تمت أرشفة «${d.name}» مع حفظ رصيده');
            }
          },
        ),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 6),
      PrimaryButton(
        '+ إضافة ذكر مخصص',
        filled: false,
        onTap: () => showCustomDhikrSheet(context),
      ),
    ]);
  }

  Widget _buildLogTab(BuildContext context, Sk t, DhikrBankState bank) {
    final filtered = bank.entries.where((e) {
      if (_sourceFilter != null && e.source != _sourceFilter) return false;
      if (_dhikrFilter != null && e.dhikrId != _dhikrFilter) return false;
      return true;
    }).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          SkChip(
            'الكل',
            selected: _sourceFilter == null && _dhikrFilter == null,
            height: 34,
            fontSize: 12,
            onTap: () => setState(() {
              _sourceFilter = null;
              _dhikrFilter = null;
            }),
          ),
          const SizedBox(width: 8),
          SkChip(
            'مسبحة',
            selected: _sourceFilter == DhikrSource.tasbeeh,
            height: 34,
            fontSize: 12,
            onTap: () => setState(() =>
                _sourceFilter = _sourceFilter == DhikrSource.tasbeeh ? null : DhikrSource.tasbeeh),
          ),
          const SizedBox(width: 8),
          SkChip(
            'يدوي',
            selected: _sourceFilter == DhikrSource.manual,
            height: 34,
            fontSize: 12,
            onTap: () => setState(() =>
                _sourceFilter = _sourceFilter == DhikrSource.manual ? null : DhikrSource.manual),
          ),
          const SizedBox(width: 8),
          for (final d in bank.activeTypes) ...[
            SkChip(
              d.name,
              selected: _dhikrFilter == d.id,
              height: 34,
              fontSize: 12,
              onTap: () => setState(() => _dhikrFilter = _dhikrFilter == d.id ? null : d.id),
            ),
            const SizedBox(width: 8),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      if (filtered.isEmpty)
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: t.soft,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(children: [
            Icon(Icons.history_rounded, size: 32, color: t.muted),
            const SizedBox(height: 8),
            Text('لا توجد عمليات مسجلة بعد', style: sans(14, color: t.ink, w: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('كل تسبيحة أو إضافة يدوية ستظهر هنا في سجلك الدائم', style: sans(12, color: t.muted), textAlign: TextAlign.center),
          ]),
        )
      else ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: t.soft,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Row(children: [
            SizedBox(width: 78, child: Text('التاريخ', style: sans(11, color: t.muted, w: FontWeight.w600))),
            Expanded(child: Text('نوع العملية', style: sans(11, color: t.muted, w: FontWeight.w600))),
            Text('العدد', style: sans(11, color: t.muted, w: FontWeight.w600)),
          ]),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: t.line),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
          ),
          child: Column(children: [
            for (var i = 0; i < filtered.length; i++) ...[
              if (i > 0) Divider(height: 1, color: t.line),
              _EntryRow(
                entry: filtered[i],
                dhikrName: bank.typeOf(filtered[i].dhikrId)?.name ?? 'ذكر',
                onTap: () => showEditEntrySheet(context, filtered[i]),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 8),
        Text('اضغط على أي عملية لتعديلها أو تصحيحها', style: sans(11, color: t.faint), textAlign: TextAlign.center),
      ],
    ]);
  }

  Widget _buildStatsTab(BuildContext context, Sk t, DhikrBankState bank) {
    final months = bank.monthlyStats;
    final years = bank.yearlyStats;
    final archived = bank.archivedTypes;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('إحصائيات هذا العام (${ar(DateTime.now().year)})', style: sans(13, color: t.muted, w: FontWeight.w600)),
      const SizedBox(height: 8),
      if (months.isEmpty)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
          child: Text('لا توجد إحصائيات شهرية بعد', style: sans(13, color: t.muted)),
        )
      else
        GroupCard(
          filled: true,
          children: [
            for (final m in months)
              RowTile(
                height: 46,
                label: _formatMonthLabel(m.periodKey),
                value: formatCount(m.total),
              ),
          ],
        ),
      const SizedBox(height: 18),
      Text('الإحصائيات السنوية', style: sans(13, color: t.muted, w: FontWeight.w600)),
      const SizedBox(height: 8),
      if (years.isEmpty)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
          child: Text('لا توجد إحصائيات سنوية بعد', style: sans(13, color: t.muted)),
        )
      else
        GroupCard(
          filled: true,
          children: [
            for (final y in years)
              RowTile(
                height: 46,
                label: 'سنة ${ar(y.periodKey)}',
                value: formatCount(y.total),
              ),
          ],
        ),
      if (archived.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('الأذكار المؤرشفة', style: sans(13, color: t.muted, w: FontWeight.w600)),
        const SizedBox(height: 8),
        GroupCard(
          filled: true,
          children: [
            for (final d in archived)
              RowTile(
                height: 52,
                label: '${d.name} (${formatCount(bank.balanceOf(d.id).lifetime)})',
                trailing: GestureDetector(
                  onTap: () => bank.setArchived(d.id, false),
                  child: Text('استعادة', style: sans(12, color: t.accent, w: FontWeight.w600)),
                ),
              ),
          ],
        ),
      ],
      const SizedBox(height: 20),
      Text('النسخ الاحتياطي المحلي', style: sans(13, color: t.muted, w: FontWeight.w600)),
      const SizedBox(height: 8),
      GroupCard(
        filled: true,
        children: [
          RowTile(
            height: 48,
            label: 'تصدير نسخة احتياطية',
            chevron: true,
            onTap: () async {
              final json = await bank.exportBackupJson();
              if (!context.mounted) return;
              await SharePlus.instance.share(ShareParams(text: json));
            },
          ),
          RowTile(
            height: 48,
            label: 'استيراد نسخة احتياطية',
            chevron: true,
            onTap: () => _showImportDialog(context, bank),
          ),
        ],
      ),
    ]);
  }

  String _formatMonthLabel(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) return ar(monthKey);
    final m = int.tryParse(parts[1]) ?? 1;
    final name = (m >= 1 && m <= 12) ? arMonths[m - 1] : parts[1];
    return '$name ${ar(parts[0])}';
  }

  Future<void> _showImportDialog(BuildContext context, DhikrBankState bank) async {
    final t = context.sk;
    final ctrl = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: t.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(22, 16, 22, 24 + MediaQuery.viewInsetsOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('استيراد نسخة احتياطية', style: amiri(22, color: t.ink)),
            Text('الصق نص النسخة الاحتياطية لدمجها مع رصيدك الحالي', style: sans(12, color: t.muted)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 4,
              style: sans(12, color: t.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                hintText: '{"version":1,...}',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton('استيراد ودمج', onTap: () async {
              try {
                await bank.importBackupJson(ctrl.text.trim(), replace: false);
                if (c.mounted) Navigator.pop(c);
                if (context.mounted) toast(context, 'تم استيراد النسخة الاحتياطية بنجاح');
              } catch (_) {
                if (context.mounted) toast(context, 'تنسيق النسخة غير صالح');
              }
            }),
          ]),
        ),
      ),
    );
    ctrl.dispose();
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.bank});
  final DhikrBankState bank;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.accent,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('بنك الذكر والاستغفار', style: sans(13, color: t.accentSub, w: FontWeight.w600)),
          const Spacer(),
          const Crescent(size: 16, color: Color(0xFFD9B97E)),
        ]),
        const SizedBox(height: 4),
        Text('كل ذكر تسجّله، يبقى محفوظاً في رحلتك.', style: sans(12, color: t.accentSub)),
        const SizedBox(height: 16),
        Text('إجمالي جميع الأذكار', style: sans(12, color: t.accentSub)),
        const SizedBox(height: 2),
        Text(
          formatCount(bank.grandTotalLifetime),
          style: sans(42, color: t.onAccent, w: FontWeight.w700, height: 1.1),
        ),
        Text('ذكر مسجّل مدى الحياة', style: sans(12, color: t.accentSub)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: t.accentTrack,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            _miniStat(t, 'اليوم', formatCount(bank.grandTotalToday)),
            Container(width: 1, height: 22, color: t.accentSub.withValues(alpha: .3)),
            _miniStat(t, 'هذا الشهر', formatCount(bank.grandTotalMonth)),
            Container(width: 1, height: 22, color: t.accentSub.withValues(alpha: .3)),
            _miniStat(t, 'هذه السنة', formatCount(bank.grandTotalYear)),
          ]),
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () => showManualDhikrSheet(context),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.onAccent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text('+ إضافة ذكر يدوي', style: sans(14, color: t.accent, w: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }

  Widget _miniStat(Sk t, String label, String val) => Expanded(
        child: Column(children: [
          Text(val, style: sans(14, color: t.onAccent, w: FontWeight.w700)),
          Text(label, style: sans(10, color: t.accentSub)),
        ]),
      );
}

class _DhikrCard extends StatelessWidget {
  const _DhikrCard({
    required this.dhikr,
    required this.balance,
    required this.selected,
    required this.onTasbeeh,
    required this.onManualAdd,
    required this.onEdit,
    required this.onArchive,
  });

  final DhikrType dhikr;
  final DhikrBalance balance;
  final bool selected;
  final VoidCallback onTasbeeh;
  final VoidCallback onManualAdd;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.soft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: selected ? t.gold : t.line, width: selected ? 1.4 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(dhikr.name, style: sans(16, color: t.ink, w: FontWeight.w700)),
                if (dhikr.isCustom) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: t.accentSub, borderRadius: BorderRadius.circular(8)),
                    child: Text('مخصص', style: sans(10, color: t.accent, w: FontWeight.w600)),
                  ),
                ],
              ]),
              const SizedBox(height: 4),
              Text(dhikr.text, style: amiri(19, color: t.body)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatCount(balance.lifetime), style: sans(22, color: t.gold, w: FontWeight.w700)),
            Text('مدى الحياة', style: sans(10, color: t.muted)),
          ]),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Text('اليوم: ${formatCount(balance.today)}', style: sans(11, color: t.muted)),
          const SizedBox(width: 12),
          Text('الشهر: ${formatCount(balance.thisMonth)}', style: sans(11, color: t.muted)),
          const Spacer(),
          _actionPill(t, 'مسبحة', Icons.touch_app_rounded, onTasbeeh, primary: true),
          const SizedBox(width: 6),
          _actionPill(t, 'إضافة', Icons.add_rounded, onManualAdd),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, size: 18, color: t.muted),
            color: t.card,
            onSelected: (v) {
              if (v == 'edit') onEdit();
              if (v == 'archive') onArchive();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text('تعديل الاسم والنص', style: sans(13, color: t.ink))),
              PopupMenuItem(value: 'archive', child: Text('أرشفة (مع حفظ التاريخ)', style: sans(13, color: t.muted))),
            ],
          ),
        ]),
      ]),
    );
  }

  Widget _actionPill(Sk t, String label, IconData icon, VoidCallback onTap, {bool primary = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: primary ? t.accent : t.card,
          borderRadius: BorderRadius.circular(12),
          border: primary ? null : Border.all(color: t.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: primary ? t.onAccent : t.ink),
          const SizedBox(width: 4),
          Text(label, style: sans(11, color: primary ? t.onAccent : t.ink, w: FontWeight.w600)),
        ]),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.dhikrName,
    required this.onTap,
  });

  final DhikrEntry entry;
  final String dhikrName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          SizedBox(
            width: 78,
            child: Text(formatDhikrDate(entry.recordedAt), style: sans(12, color: t.muted)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$dhikrName – ${entry.source.arabicLabel}', style: sans(13, color: t.ink, w: FontWeight.w600)),
              if (entry.note != null && entry.note!.isNotEmpty)
                Text(entry.note!, style: sans(11, color: t.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          Text(formatCount(entry.count), style: sans(14, color: t.gold, w: FontWeight.w700)),
        ]),
      ),
    );
  }
}
