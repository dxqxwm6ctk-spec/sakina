import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/tr.dart';
import '../services/notify.dart';
import '../services/tasbeeh_remote.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';

/// The row on «المسبحة» that turns on counting with the phone locked. While it
/// shows, presses made outside the app come in every second.
class TasbeehRemoteRow extends StatefulWidget {
  const TasbeehRemoteRow({super.key});
  @override
  State<TasbeehRemoteRow> createState() => _TasbeehRemoteRowState();
}

class _TasbeehRemoteRowState extends State<TasbeehRemoteRow> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (!TasbeehRemote.supported) return;
    TasbeehRemote.I.sync();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => TasbeehRemote.I.sync());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _toggle(bool on) async {
    if (!on) return TasbeehRemote.I.stop();
    await Notify.requestPermission(); // the session's notification has the stop button
    final ok = await TasbeehRemote.I.start();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? tr('اقفل الهاتف وسبّح: كل كبسة رفع صوت تسبيحة') : tr('تعذّر تشغيل التسبيح بزر الصوت')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (!TasbeehRemote.supported) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GroupCard(children: [
        if (TasbeehRemote.android)
          ListenableBuilder(
            listenable: TasbeehRemote.I,
            builder: (_, _) => RowTile(
              label: tr('التسبيح بزر الصوت'),
              sub: tr('والهاتف مقفل · زر الرفع يعدّ ولا يغيّر الصوت'),
              trailing: SkSwitch(value: TasbeehRemote.I.running, onChanged: _toggle),
            ),
          )
        else
          RowTile(
            label: tr('التسبيح بالنقر على ظهر الآيفون'),
            sub: tr('دون فتح التطبيق · طريقة التفعيل'),
            chevron: true,
            onTap: () => _backTapSheet(context),
          ),
      ]),
    );
  }
}

/// How to assign the «تسبيحة» shortcut to Back Tap; iOS lets no app do it itself.
void _backTapSheet(BuildContext context) {
  final t = context.sk;
  final steps = [
    tr('افتح تطبيق «الاختصارات» واضغط ＋ لاختصار جديد.'),
    tr('ابحث عن «مصحف يقين» واختر «تسبيحة»، ثم احفظ.'),
    tr('افتح الإعدادات ← تسهيلات الاستخدام ← اللمس ← النقر على الخلفية.'),
    tr('اختر «نقر مزدوج» ثم الاختصار الذي أنشأته.'),
  ];
  showModalBottomSheet(
    context: context,
    backgroundColor: t.bg,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('التسبيح بالنقر على ظهر الآيفون'), style: amiri(22, color: t.ink)),
          const SizedBox(height: 14),
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                DiamondNumber(ar(i + 1), size: 34, square: 22, textStyle: sans(12, w: FontWeight.w600, color: t.gold)),
                const SizedBox(width: 12),
                Expanded(child: Text(s, style: sans(15, color: t.ink, height: 1.7))),
              ]),
            ),
          Text(tr('كل نقرة مزدوجة تسبيحة، وتُضاف إلى الذكر المختار هنا. يحتاج آيفون 8 أو أحدث وiOS 16. وفي الأجهزة التي فيها زر الإجراء يمكنك ربط الاختصار به.'),
              style: sans(13, color: t.muted, height: 1.7)),
        ]),
      ),
    ),
  );
}
