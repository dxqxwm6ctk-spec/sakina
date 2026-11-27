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
import '../l10n/tr.dart';

/// Offline content: the Mushaf page fonts, tafsir books, recitations and azkar audio.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int audioBytes = 0, tafsirBytes = 0, azkarBytes = 0, mushafBytes = 0;
  bool azkarBusy = false;
  final Map<int, int> tafsirDone = {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final a = await Files.usage('audio'), tf = await Files.usage('tafsir'), az = await Files.usage('azkar'), m = await Files.usage('mushaf');
    for (final b in tafsirBooks) {
      tafsirDone[b.id] = await TafsirService.I.downloadedSurahs(b.id);
    }
    if (mounted) {
      setState(() {
        audioBytes = a;
        tafsirBytes = tf;
        azkarBytes = az;
        mushafBytes = m;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final taf = context.watch<TafsirService>();
    final total = audioBytes + tafsirBytes + azkarBytes + mushafBytes;

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        const BackHeader(title: ''),
        PageTitle(tr('التحميلات'), action: formatBytes(total), onAction: _refresh),
        const SizedBox(height: 14),
        Text(tr('المصحف'), style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: MushafSource.I,
          builder: (context, _) {
            final src = MushafSource.I;
            final done = src.complete;
            return GroupCard(children: [
              RowTile(
                label: tr('خط مصحف المدينة (مجمع الملك فهد)'),
                sub: src.bundled
                    ? tr('مضمّن في التطبيق · لا يحتاج تحميلاً')
                    : done
                    ? tr('محمّل على جهازك · {0}', [formatBytes(mushafBytes)])
                    : src.downloading
                        ? tr('يُحمَّل… {0} / ٦٠٤ صفحة', [ar(src.downloaded)])
                        : (src.downloadError ?? tr('{0} / ٦٠٤ صفحة · اضغط للمتابعة', [ar(src.downloaded)])),
                trailing: src.downloading
                    ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, value: src.downloaded / 604, color: t.gold))
                    : Icon(done ? Icons.download_done_rounded : Icons.refresh_rounded, color: done ? t.accent : t.muted, size: 20),
                onTap: done || src.downloading || kIsWeb ? null : () => src.ensureDownloaded().then((_) => _refresh()),
              ),
            ]);
          },
        ),
        const SizedBox(height: 22),
        Text(tr('التفسير'), style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          for (final b in tafsirBooks)
            RowTile(
              label: tr('تفسير {0}', [b.name]),
              sub: taf.downloading == b.id
                  ? tr('يُحمَّل… {0} / ١١٤', [ar(taf.progress)])
                  : ((tafsirDone[b.id] ?? 0) >= 114 ? tr('محمّل للقراءة دون اتصال') : tr('{0} / ١١٤ سورة', [ar(tafsirDone[b.id] ?? 0)])),
              trailing: taf.downloading == b.id
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, value: taf.progress / 114, color: t.gold))
                  : Icon((tafsirDone[b.id] ?? 0) >= 114 ? Icons.download_done_rounded : Icons.download_rounded,
                      color: (tafsirDone[b.id] ?? 0) >= 114 ? t.accent : t.muted, size: 20),
              onTap: taf.downloading != 0 || kIsWeb
                  ? null
                  : () async {
                      final ok = await taf.download(b.id);
                      if (!ok && context.mounted) toast(context, tr('تعذّر تحميل بعض السور. أعد المحاولة عند توفر الاتصال.'));
                      _refresh();
                    },
            ),
        ]),
        const SizedBox(height: 22),
        Text(tr('التلاوات'), style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          RowTile(
            label: tr('القرّاء والتحميل'),
            value: formatBytes(audioBytes),
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())).then((_) => _refresh()),
          ),
        ]),
        const SizedBox(height: 22),
        Text(tr('الأذكار الصوتية'), style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          RowTile(
            label: tr('أذكار الصباح والمساء والنوم والصلاة'),
            sub: azkarBusy ? tr('يُحمَّل…') : (azkarBytes > 100000 ? tr('محمّلة · {0}', [formatBytes(azkarBytes)]) : tr('من حصن المسلم')),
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
                      if (context.mounted) toast(context, tr('تعذّر التحميل. أعد المحاولة عند توفر الاتصال.'));
                    }
                    if (mounted) setState(() => azkarBusy = false);
                    _refresh();
                  },
          ),
          if (azkarBytes > 100000 && !azkarBusy)
            RowTile(
              label: tr('حذف الأذكار الصوتية'),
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
