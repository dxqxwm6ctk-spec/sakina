import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme/tokens.dart';
import '../../../util/arabic.dart';
import '../../../widgets/common.dart';
import '../models/dhikr_models.dart';
import '../state/dhikr_bank_state.dart';

String formatDhikrDate(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(d.year, d.month, d.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) return 'اليوم';
  if (diff == 1) return 'أمس';
  return ar('${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}');
}

String formatCount(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('٬');
    buf.write(s[i]);
  }
  return ar(buf.toString());
}

/// Bottom sheet for manually adding dhikr done outside the app.
Future<void> showManualDhikrSheet(
  BuildContext context, {
  String? initialDhikrId,
}) {
  final t = context.sk;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ManualDhikrSheet(initialDhikrId: initialDhikrId),
  );
}

class _ManualDhikrSheet extends StatefulWidget {
  const _ManualDhikrSheet({this.initialDhikrId});
  final String? initialDhikrId;

  @override
  State<_ManualDhikrSheet> createState() => _ManualDhikrSheetState();
}

class _ManualDhikrSheetState extends State<_ManualDhikrSheet> {
  late String _dhikrId;
  final _countCtrl = TextEditingController(text: '100');
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final bank = context.read<DhikrBankState>();
    _dhikrId = widget.initialDhikrId ?? bank.selectedDhikr.id;
  }

  @override
  void dispose() {
    _countCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day, now.hour, now.minute));
    }
  }

  Future<void> _save() async {
    final count = int.tryParse(_countCtrl.text.trim()) ?? 0;
    if (count <= 0) {
      toast(context, 'أدخل عدداً صحيحاً أكبر من صفر');
      return;
    }
    setState(() => _saving = true);
    await context.read<DhikrBankState>().addManualEntry(
          dhikrId: _dhikrId,
          count: count,
          recordedAt: _date,
          note: _noteCtrl.text,
        );
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, 'تمت إضافة ${formatCount(count)} إلى رصيدك');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final bank = context.watch<DhikrBankState>();
    final active = bank.activeTypes;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(22, 14, 22, 24 + bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text('إضافة ذكر يدوي', style: amiri(24, color: t.ink)),
            Text('سجّل ما ذكرته خارج التطبيق ليُضاف إلى رصيدك التراكمي', style: sans(12, color: t.muted)),
            const SizedBox(height: 16),
            Text('نوع الذكر', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in active)
                SkChip(
                  d.name,
                  selected: d.id == _dhikrId,
                  height: 36,
                  fontSize: 13,
                  onTap: () => setState(() => _dhikrId = d.id),
                ),
            ]),
            const SizedBox(height: 18),
            Text('العدد', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final preset in [33, 100, 300, 500, 1000])
                GestureDetector(
                  onTap: () => setState(() => _countCtrl.text = '$preset'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _countCtrl.text == '$preset' ? t.accentSub : t.soft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _countCtrl.text == '$preset' ? t.accent : t.line),
                    ),
                    child: Text(ar(preset), style: sans(12, color: t.ink, w: FontWeight.w600)),
                  ),
                ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _countCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: sans(18, color: t.ink, w: FontWeight.w600),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                hintText: 'مثال: 500',
                hintStyle: sans(14, color: t.faint),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent)),
              ),
            ),
            const SizedBox(height: 16),
            Text('التاريخ', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(children: [
              SkChip(
                'اليوم',
                selected: formatDhikrDate(_date) == 'اليوم',
                height: 36,
                fontSize: 13,
                onTap: () => setState(() => _date = DateTime.now()),
              ),
              const SizedBox(width: 8),
              SkChip(
                'أمس',
                selected: formatDhikrDate(_date) == 'أمس',
                height: 36,
                fontSize: 13,
                onTap: () => setState(() => _date = DateTime.now().subtract(const Duration(days: 1))),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: t.soft,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.line),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.calendar_today_rounded, size: 14, color: t.accent),
                      const SizedBox(width: 6),
                      Text(formatDhikrDate(_date), style: sans(12, color: t.ink)),
                    ]),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _noteCtrl,
              style: sans(14, color: t.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                hintText: 'ملاحظة اختيارية (مثلاً: بعد صلاة الفجر)',
                hintStyle: sans(13, color: t.faint),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent)),
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              _saving ? 'جارٍ الحفظ…' : 'حفظ في بنك الذكر',
              onTap: _saving ? null : _save,
            ),
          ]),
        ),
      ),
    );
  }
}

/// Bottom sheet for creating a new custom dhikr or editing an existing one.
Future<void> showCustomDhikrSheet(
  BuildContext context, {
  DhikrType? editing,
}) {
  final t = context.sk;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CustomDhikrSheet(editing: editing),
  );
}

class _CustomDhikrSheet extends StatefulWidget {
  const _CustomDhikrSheet({this.editing});
  final DhikrType? editing;

  @override
  State<_CustomDhikrSheet> createState() => _CustomDhikrSheetState();
}

class _CustomDhikrSheetState extends State<_CustomDhikrSheet> {
  late final _nameCtrl = TextEditingController(text: widget.editing?.name ?? '');
  late final _textCtrl = TextEditingController(text: widget.editing?.text ?? '');
  late DhikrCategory _category = widget.editing?.category ?? DhikrCategory.custom;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final text = _textCtrl.text.trim();
    if (name.isEmpty) {
      toast(context, 'أدخل اسم الذكر');
      return;
    }
    setState(() => _saving = true);
    final bank = context.read<DhikrBankState>();
    if (widget.editing != null) {
      await bank.updateDhikr(
        widget.editing!.id,
        name: name,
        text: text.isEmpty ? name : text,
        category: _category,
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'تم تحديث الذكر');
    } else {
      final created = await bank.addCustomDhikr(
        name: name,
        text: text.isEmpty ? name : text,
        category: _category,
      );
      bank.selectDhikr(created.id);
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'تمت إضافة «${created.name}»');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final isEdit = widget.editing != null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(22, 14, 22, 24 + bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text(isEdit ? 'تعديل الذكر' : 'إضافة ذكر مخصص', style: amiri(24, color: t.ink)),
            Text(
              isEdit ? 'يمكنك تعديل اسم الذكر أو نصه مع بقاء رصيده محفوظاً' : 'أضف أي ذكر أو ورد تريد متابعة رصيده مدى الحياة',
              style: sans(12, color: t.muted),
            ),
            const SizedBox(height: 16),
            Text('اسم الذكر', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _nameCtrl,
              style: sans(15, color: t.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                hintText: 'مثال: الحوقلة أو الباقيات الصالحات',
                hintStyle: sans(13, color: t.faint),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent)),
              ),
            ),
            const SizedBox(height: 14),
            Text('نص الذكر', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _textCtrl,
              maxLines: 2,
              style: amiri(20, color: t.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                hintText: 'مثال: لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
                hintStyle: sans(13, color: t.faint),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent)),
              ),
            ),
            const SizedBox(height: 14),
            Text('التصنيف', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final cat in DhikrCategory.values)
                SkChip(
                  cat.arabicLabel,
                  selected: _category == cat,
                  height: 34,
                  fontSize: 12,
                  onTap: () => setState(() => _category = cat),
                ),
            ]),
            const SizedBox(height: 20),
            PrimaryButton(
              _saving ? 'جارٍ الحفظ…' : (isEdit ? 'حفظ التعديلات' : 'إضافة الذكر'),
              onTap: _saving ? null : _save,
            ),
          ]),
        ),
      ),
    );
  }
}

/// Bottom sheet for correcting or deleting an existing log entry.
Future<void> showEditEntrySheet(BuildContext context, DhikrEntry entry) {
  final t = context.sk;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _EditEntrySheet(entry: entry),
  );
}

class _EditEntrySheet extends StatefulWidget {
  const _EditEntrySheet({required this.entry});
  final DhikrEntry entry;

  @override
  State<_EditEntrySheet> createState() => _EditEntrySheetState();
}

class _EditEntrySheetState extends State<_EditEntrySheet> {
  late String _dhikrId = widget.entry.dhikrId;
  late final _countCtrl = TextEditingController(text: '${widget.entry.count}');
  late final _noteCtrl = TextEditingController(text: widget.entry.note ?? '');
  late DateTime _date = widget.entry.recordedAt;
  bool _saving = false;

  @override
  void dispose() {
    _countCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final count = int.tryParse(_countCtrl.text.trim()) ?? 0;
    if (count <= 0) {
      toast(context, 'أدخل عدداً صحيحاً أكبر من صفر');
      return;
    }
    setState(() => _saving = true);
    await context.read<DhikrBankState>().updateEntry(
          widget.entry.copyWith(
            dhikrId: _dhikrId,
            count: count,
            recordedAt: _date,
            note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          ),
        );
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, 'تم تصحيح العملية وتحديث الرصيد');
  }

  Future<void> _delete() async {
    setState(() => _saving = true);
    await context.read<DhikrBankState>().deleteEntry(widget.entry.id);
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, 'تم حذف العملية وتحديث الرصيد');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final bank = context.watch<DhikrBankState>();
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(22, 14, 22, 24 + bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text('تصحيح عملية', style: amiri(24, color: t.ink)),
            Text('عدّل العدد أو النوع أو احذف الإدخال الخاطئ', style: sans(12, color: t.muted)),
            const SizedBox(height: 16),
            Text('نوع الذكر', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in bank.allTypes)
                SkChip(
                  d.name,
                  selected: d.id == _dhikrId,
                  height: 34,
                  fontSize: 12,
                  onTap: () => setState(() => _dhikrId = d.id),
                ),
            ]),
            const SizedBox(height: 14),
            Text('العدد', style: sans(12, color: t.muted, w: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _countCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: sans(18, color: t.ink, w: FontWeight.w600),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent)),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Text('التاريخ: ', style: sans(12, color: t.muted, w: FontWeight.w600)),
              const SizedBox(width: 8),
              SkChip(
                formatDhikrDate(_date),
                selected: true,
                height: 34,
                fontSize: 12,
                onTap: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: now,
                  );
                  if (picked != null && mounted) {
                    setState(() => _date = DateTime(picked.year, picked.month, picked.day, _date.hour, _date.minute));
                  }
                },
              ),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              style: sans(14, color: t.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.soft,
                hintText: 'ملاحظة اختيارية',
                hintStyle: sans(13, color: t.faint),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent)),
              ),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: PrimaryButton(
                  'حذف',
                  filled: false,
                  onTap: _saving ? null : _delete,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  _saving ? 'جارٍ الحفظ…' : 'حفظ التصحيح',
                  onTap: _saving ? null : _save,
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
