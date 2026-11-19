import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/azkar_audio.dart';
import '../services/files.dart';
import '../services/mushaf_source.dart';
import '../services/tafsir.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'reciters_screen.dart';

/// Offline content: Mushaf pages (QCF fonts + layout), tafsir books, recitations.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int mushafBytes = 0, audioBytes = 0, tafsirBytes = 0, azkarBytes = 0;
  bool azkarBusy = false;
  final Map<int, int> tafsirDone = {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await MushafSource.I.countDownloaded();
    final m = await Files.usage('mushaf'), a = await Files.usage('audio'), tf = await Files.usage('tafsir'), az = await Files.usage('azkar');
    for (final b in tafsirBooks) {
      tafsirDone[b.id] = await TafsirService.I.downloadedSurahs(b.id);
    }
    if (mounted) {
      setState(() {
        mushafBytes = m;
        audioBytes = a;
        tafsirBytes = tf;
        azkarBytes = az;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final src = context.watch<MushafSource>();
    final taf = context.watch<TafsirService>();
    final total = mushafBytes + audioBytes + tafsirBytes + azkarBytes;

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        const BackHeader(title: ''),
        PageTitle('التحميلات', action: formatBytes(total), onAction: _refresh),
        const SizedBox(height: 8),
        Text('المصحف يعمل دون اتصال دائماً بخط الحفص العثماني. حمّل صفحات مجمع الملك فهد (QCF) لتطابق المصحف المطبوع حرفاً بحرف.',
            style: sans(13, color: t.muted, height: 1.8)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('صفحات المصحف', style: amiri(20, color: t.ink)),
              const Spacer(),
              Text('${ar(src.downloaded)} / ٦٠٤', style: sans(13, color: t.muted)),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(value: src.downloaded / 604, minHeight: 4, backgroundColor: t.line, valueColor: AlwaysStoppedAnimation(t.gold)),
            ),
            const SizedBox(height: 8),
            Text(
              src.downloadError ?? (mushafBytes > 0 ? 'المستخدم: ${formatBytes(mushafBytes)} · الحجم الكامل نحو ١٥٠ م.ب' : 'الحجم الكامل نحو ١٥٠ م.ب'),
              style: sans(11, color: src.downloadError != null ? t.errInk : t.faint),
            ),
            const SizedBox(height: 14),
            if (kIsWeb)
              Text('التحميل للقراءة دون اتصال متاح في تطبيق الجوال.', style: sans(12, color: t.muted))
            else
              Row(children: [
                Expanded(
                  child: PrimaryButton(
                    src.downloading ? 'إيقاف' : (src.downloaded >= 604 ? 'مكتمل' : 'تحميل المصحف كاملاً'),
                    height: 46,
                    radius: 14,
                    fontSize: 14,
                    filled: !src.downloading,
                    onTap: src.downloading ? src.cancelDownload : (src.downloaded >= 604 ? null : () => src.downloadAll().then((_) => _refresh())),
                  ),
                ),
                if (src.downloaded > 0 && !src.downloading) ...[
                  const SizedBox(width: 10),
                  TextButton(
                    onPressed: () async {
                      await src.deleteAll();
                      _refresh();
                    },
                    child: Text('حذف', style: sans(14, color: t.errInk)),
                  ),
                ],
              ]),
          ]),
        ),
        const SizedBox(height: 22),
        Text('التفسير', style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          for (final b in tafsirBooks)
            RowTile(
              label: 'تفسير ${b.name}',
              sub: taf.downloading == b.id
                  ? 'يُحمَّل… ${ar(taf.progress)} / ١١٤'
                  : ((tafsirDone[b.id] ?? 0) >= 114 ? 'محمّل للقراءة دون اتصال' : '${ar(tafsirDone[b.id] ?? 0)} / ١١٤ سورة'),
              trailing: taf.downloading == b.id
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, value: taf.progress / 114, color: t.gold))
                  : Icon((tafsirDone[b.id] ?? 0) >= 114 ? Icons.download_done_rounded : Icons.download_rounded,
                      color: (tafsirDone[b.id] ?? 0) >= 114 ? t.accent : t.muted, size: 20),
              onTap: taf.downloading != 0 || kIsWeb
                  ? null
                  : () async {
                      final ok = await taf.download(b.id);
                      if (!ok && context.mounted) toast(context, 'تعذّر تحميل بعض السور. أعد المحاولة عند توفر الاتصال.');
                      _refresh();
                    },
            ),
        ]),
        const SizedBox(height: 22),
        Text('التلاوات', style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          RowTile(
            label: 'القرّاء والتحميل',
            value: formatBytes(audioBytes),
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())).then((_) => _refresh()),
          ),
        ]),
        const SizedBox(height: 22),
        Text('الأذكار الصوتية', style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          RowTile(
            label: 'أذكار الصباح والمساء والنوم والصلاة',
            sub: azkarBusy ? 'يُحمَّل…' : (azkarBytes > 100000 ? 'محمّلة · ${formatBytes(azkarBytes)}' : 'من حصن المسلم'),
            trailing: azkarBusy
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: t.gold))
                : Icon(azkarBytes > 100000 ? Icons.download_done_rounded : Icons.download_rounded, color: azkarBytes > 100000 ? t.accent : t.muted, size: 20),
            onTap: azkarBusy || kIsWeb
                ? null
                : () async {
                    setState(() => azkarBusy = true);
                    try {
                      await AzkarAudio.downloadMain();
                    } catch (_) {
                      if (context.mounted) toast(context, 'تعذّر التحميل. أعد المحاولة عند توفر الاتصال.');
                    }
                    if (mounted) setState(() => azkarBusy = false);
                    _refresh();
                  },
          ),
          if (azkarBytes > 100000 && !azkarBusy)
            RowTile(
              label: 'حذف الأذكار الصوتية',
              onTap: () async {
                await Files.clear('azkar');
                _refresh();
              },
            ),
        ]),
      ]),
    );
  }
}
