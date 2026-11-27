import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/quran.dart';
import '../services/tafsir.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';

/// «التفسير» (screen 05): ayah, tafsir book tabs, text, previous/next ayah.
class TafsirScreen extends StatefulWidget {
  const TafsirScreen({super.key, required this.ayah});
  final Ayah ayah;
  @override
  State<TafsirScreen> createState() => _TafsirScreenState();
}

class _TafsirScreenState extends State<TafsirScreen> {
  late Ayah a = widget.ayah;
  int book = 0;

  void _step(int d) => setState(() => a = Quran.I.byId((a.id + d).clamp(1, 6236)));

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final s = Quran.I.surah(a.surah);
    return SkScaffold(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(tr('{0} · الآية {1}', [s.name, ar(a.number)]), style: sans(13, color: t.muted)),
          const Spacer(),
          GestureDetector(onTap: () => Navigator.maybePop(context), child: Text(tr('إغلاق'), style: sans(13, color: t.accent, w: FontWeight.w600))),
        ]),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.only(top: 10, bottom: 18),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(child: Text(a.text, textAlign: TextAlign.center, style: quranText(26, color: t.ink, height: 2.1))),
        ),
        const SizedBox(height: 18),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: UnderlineTabs(labels: [for (final b in tafsirBooks) b.name], index: book, onChanged: (i) => setState(() => book = i)),
        ),
        const SizedBox(height: 18),
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 300) _step(v > 0 ? 1 : -1);
            },
            child: FutureBuilder<(String, String?)>(
              key: ValueKey('${a.id}/$book'),
              future: TafsirService.I.ayah(tafsirBooks[book].id, a),
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return Center(child: CircularProgressIndicator(strokeWidth: 2, color: t.accent));
                }
                if (snap.hasError) {
                  return Center(
                    child: Text(tr('تعذّر تحميل التفسير. تحقق من الاتصال، أو حمّله من «المزيد ← التحميلات» ليعمل دون اتصال.'),
                        textAlign: TextAlign.center, style: sans(14, color: t.muted, height: 1.8)),
                  );
                }
                final (text, range) = snap.data!;
                return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
                  if (range != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(range, style: sans(12, color: t.gold, w: FontWeight.w600))),
                  SelectableText(text.isEmpty ? tr('لا يوجد تفسير لهذه الآية في هذا الكتاب.') : text, style: sans(16, color: t.body, height: 2)),
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: tr('{0}\n\n{1}\n— تفسير {2}', [a.text, text, tafsirBooks[book].name])));
                        toast(context, tr('نُسخ التفسير'));
                      },
                      icon: Icon(Icons.copy_rounded, size: 16, color: t.muted),
                      label: Text(tr('نسخ'), style: sans(13, color: t.muted)),
                    ),
                  ),
                ]);
              },
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: 30 + MediaQuery.paddingOf(context).bottom * .5, top: 8),
          child: Row(children: [
            Expanded(child: PrimaryButton(tr('الآية السابقة'), filled: false, height: 48, radius: 14, fontSize: 14, onTap: a.id > 1 ? () => _step(-1) : null)),
            const SizedBox(width: 10),
            Expanded(child: PrimaryButton(tr('الآية التالية'), height: 48, radius: 14, fontSize: 14, onTap: a.id < 6236 ? () => _step(1) : null)),
          ]),
        ),
      ]),
    );
  }
}
