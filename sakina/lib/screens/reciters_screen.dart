import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/audio.dart';
import '../services/files.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';

/// «القرّاء والتحميل» (screen 12).
class RecitersScreen extends StatefulWidget {
  const RecitersScreen({super.key});
  @override
  State<RecitersScreen> createState() => _RecitersScreenState();
}

class _RecitersScreenState extends State<RecitersScreen> {
  String query = '';
  String filter = tr('الكل');
  final Map<int, int> _downloaded = {};

  @override
  void initState() {
    super.initState();
    _refreshCounts();
  }

  Future<void> _refreshCounts() async {
    final a = AudioService.I;
    final counts = <int, int>{};
    for (final r in List.of(a.reciters)) {
      counts[r.id] = await a.downloadedCount(r.id);
      a.fetchSize(r.id).ignore();
    }
    if (mounted) setState(() => _downloaded.addAll(counts));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final audio = context.watch<AudioService>();
    final app = context.watch<AppState>();
    final nq = normalizeArabic(query);
    final list = audio.reciters.where((r) {
      if (filter == tr('روايات أخرى')) {
        if (r.riwaya == 'حفص') return false;
      } else if (filter != tr('الكل') && tr(r.style) != filter) {
        return false;
      }
      final q = query.trim().toLowerCase();
      return q.isEmpty ||
          (nq.isNotEmpty && normalizeArabic(r.name).contains(nq)) ||
          (r.nameEn ?? '').toLowerCase().contains(q) ||
          r.name.toLowerCase().contains(q);
    }).toList();

    Widget trailing(Reciter r) {
      final d = audio.downloads[r.id];
      if (d != null && d.running) {
        return GestureDetector(
          onTap: () => audio.cancelDownload(r.id),
          child: Ring(
            value: d.progress,
            size: 40,
            thickness: 3,
            color: t.gold,
            child: Text(tr('{0}٪', [ar((d.progress * 100).round())]), style: sans(10, color: t.muted)),
          ),
        );
      }
      final count = _downloaded[r.id] ?? 0;
      if (count >= r.total) {
        return GestureDetector(
          onLongPress: () => _confirmDelete(r),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(tr('محمّل'), style: sans(12, w: FontWeight.w600, color: t.accent)),
          ]),
        );
      }
      final size = audio.reciterSizes[r.id];
      return GestureDetector(
        onTap: () async {
          await audio.downloadReciter(r.id);
          final c = await audio.downloadedCount(r.id);
          if (mounted) setState(() => _downloaded[r.id] = c);
        },
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: t.border), borderRadius: BorderRadius.circular(16)),
          child: Text(
            count > 0 ? tr('أكمل · {0}/{1}', [ar(count), ar(r.total)]) : (size != null ? tr('تحميل · {0}', [formatBytes(size)]) : tr('تحميل')),
            style: sans(11, color: t.muted),
          ),
        ),
      );
    }

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageTitle(tr('القرّاء'), action: tr('تم'), onAction: () => Navigator.maybePop(context)),
        const SizedBox(height: 14),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.faint, width: 1.5))),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                style: sans(14, color: t.ink),
                decoration: InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: tr('ابحث عن قارئ'), hintStyle: sans(14, color: t.faint)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final f in [tr('الكل'), tr('مرتّل'), tr('مجوّد'), tr('معلّم'), tr('روايات أخرى')]) ...[
              SkChip(f, selected: filter == f, onTap: () => setState(() => filter = f)),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        const SizedBox(height: 8),
        Text(tr('{0} قارئاً{1}', [ar(list.length), audio.mp3Reciters.isEmpty ? tr(' · تُحمَّل القائمة الكاملة عند الاتصال') : '']), style: sans(12, color: t.faint)),
        const SizedBox(height: 6),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 30),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final r = list[i];
              final selected = r.id == app.reciterId;
              return InkWell(
                onTap: () {
                  app.setReciter(r.id, r.name);
                  toast(context, tr('القارئ الافتراضي: {0}', [r.name]));
                },
                child: Container(
                  height: 68,
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.lineSoft))),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: t.soft, border: selected ? Border.all(color: t.accent, width: 2) : null),
                      alignment: Alignment.center,
                      child: Text(r.name.characters.first, style: amiri(18, color: t.muted)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(15, w: FontWeight.w600, color: t.ink)),
                        Text(
                          '${tr(r.style)} · ${tr(r.riwaya)}${r.surahs != null ? tr(' · {0} سورة', [ar(r.total)]) : ''}${selected ? tr(' · الافتراضي') : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(12, color: t.faint),
                        ),
                      ]),
                    ),
                    trailing(r),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _confirmDelete(Reciter r) async {
    final t = context.sk;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: t.bg,
        title: Text(tr('حذف التلاوات المحمّلة؟'), style: amiri(20, color: t.ink)),
        content: Text(r.name, style: sans(14, color: t.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'), style: sans(14, color: t.muted))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('حذف'), style: sans(14, color: t.errInk))),
        ],
      ),
    );
    if (ok == true) {
      await AudioService.I.deleteReciter(r.id);
      if (mounted) setState(() => _downloaded[r.id] = 0);
    }
  }
}
