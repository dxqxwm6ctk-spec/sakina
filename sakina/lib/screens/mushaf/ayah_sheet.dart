import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/quran.dart';
import '../../services/audio.dart';
import '../../services/tafsir.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import '../tafsir_screen.dart';
import 'mushaf_page.dart';
import '../../l10n/tr.dart';

String ayahRef(Ayah a) => '${Quran.I.surah(a.surah).name} · ${ar(a.number)}';
String ayahShareText(Ayah a) => '﴿${a.text}﴾\n[${Quran.I.surah(a.surah).name}: ${ar(a.number)}]';

Future<void> showAyahSheet(BuildContext context, Ayah a) => showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .35),
      isScrollControlled: true,
      builder: (_) => AyahSheet(ayah: a),
    );

/// «خيارات الآية» (screen 14): opened by a long-press on an ayah.
class AyahSheet extends StatelessWidget {
  const AyahSheet({super.key, required this.ayah});
  final Ayah ayah;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final a = ayah;
    final s = Quran.I.surah(a.surah);
    final fav = app.isFavorite(a.id);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void say(String m) => messenger.showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 2)));
    final actions = <(String, VoidCallback)>[
      (tr('تفسير'), () {
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => TafsirScreen(ayah: a)));
      }),
      (tr('استماع'), () {
        nav.pop();
        AudioService.I.playFrom(a);
      }),
      (tr('علامة'), () {
        app.toggleBookmark(a.page, ayahId: a.id);
        nav.pop();
        say(tr('أُضيفت علامة على {0}', [ayahRef(a)]));
      }),
      (tr('ملاحظة'), () {
        final ctx = nav.context;
        nav.pop();
        editNote(ctx, a);
      }),
      (tr('نسخ'), () {
        Clipboard.setData(ClipboardData(text: ayahShareText(a)));
        nav.pop();
        say(tr('نُسخت الآية'));
      }),
      (tr('مشاركة'), () {
        nav.pop();
        SharePlus.instance.share(ShareParams(text: ayahShareText(a)));
      }),
      (tr('صورة'), () {
        final ctx = nav.context;
        nav.pop();
        shareAyahImage(ctx, a);
      }),
      (tr('تكرار'), () {
        nav.pop();
        AudioService.I.playAyah(a, repeat: 3);
        say(tr('تكرار الآية ثلاث مرات'));
      }),
    ];
    return Container(
      decoration: BoxDecoration(
        color: t.marker,
        border: Border(top: BorderSide(color: t.dark ? const Color(0xFF2A2620) : t.border)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(22, 12, 22, 34 + MediaQuery.paddingOf(context).bottom * .5),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('{0} · الآية {1}', [s.name, ar(a.number)]), style: amiri(20, color: t.ink)),
              Text(tr('الجزء {0} · الصفحة {1}', [ar(Quran.I.juzOfAyah(a.id)), ar(a.page)]), style: sans(12, color: t.muted)),
            ]),
          ),
          IconButton(
            tooltip: fav ? tr('إزالة من المفضلة') : tr('إضافة إلى المفضلة'),
            onPressed: () => app.toggleFavorite(a.id),
            icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded, color: t.gold),
          ),
          GestureDetector(onTap: () => Navigator.pop(context), child: Text(tr('إغلاق'), style: sans(13, color: t.gold))),
        ]),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: .95,
          children: [
            for (final (label, fn) in actions)
              GestureDetector(
                onTap: fn,
                child: Column(children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: t.line)),
                    child: Diamond(size: 8, color: t.gold),
                  ),
                  const SizedBox(height: 8),
                  Text(label, style: sans(12, color: t.ink)),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 14),
        // علامة التوقف: one mark for where you stopped; tapping again removes it.
        Material(
          color: app.stopAyah == a.id ? Sk.stopGreen : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              final set = app.stopAyah != a.id;
              app.setStop(a.id);
              nav.pop();
              say(set ? tr('وُضعت علامة التوقف عند {0}', [ayahRef(a)]) : tr('أُزيلت علامة التوقف'));
            },
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Sk.stopGreen)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(app.stopAyah == a.id ? Icons.bookmark_remove_rounded : Icons.bookmark_add_rounded,
                    size: 18, color: app.stopAyah == a.id ? Colors.white : Sk.stopGreen),
                const SizedBox(width: 8),
                Text(app.stopAyah == a.id ? tr('إزالة علامة التوقف') : tr('علامة التوقف هنا'),
                    style: sans(14, w: FontWeight.w600, color: app.stopAyah == a.id ? Colors.white : Sk.stopGreen)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: t.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('التفسير الميسّر'), style: sans(11, color: t.gold, w: FontWeight.w600)),
            const SizedBox(height: 6),
            FutureBuilder<(String, String?)>(
              future: TafsirService.I.ayah(16, a),
              initialData: TafsirService.I.cachedMuyassar(a) != null ? (TafsirService.I.cachedMuyassar(a)!, null) : null,
              builder: (context, snap) => Text(
                snap.hasData ? snap.data!.$1 : (snap.hasError ? tr('يحتاج التفسير اتصالاً، أو حمّله من «التحميلات» ليعمل دون اتصال.') : '…'),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: sans(13, color: t.body2, height: 1.9),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

Future<void> editNote(BuildContext context, Ayah a) async {
  final t = context.sk;
  final app = context.read<AppState>();
  final ctrl = TextEditingController(text: app.notes[a.id]?.text ?? '');
  final res = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: t.bg,
      title: Text(tr('ملاحظة · {0}', [ayahRef(a)]), style: amiri(20, color: t.ink)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: 5,
        minLines: 3,
        style: sans(15, color: t.ink),
        decoration: InputDecoration(hintText: tr('اكتب ملاحظتك…'), hintStyle: sans(14, color: t.faint)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('إلغاء'), style: sans(14, color: t.muted))),
        TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(tr('حفظ'), style: sans(14, color: t.accent))),
      ],
    ),
  );
  if (res != null) app.setNote(a.id, res);
}

/// Renders the ayah on a styled card and opens the share sheet with the PNG.
Future<void> shareAyahImage(BuildContext context, Ayah a) async {
  final key = GlobalKey();
  final overlay = Overlay.of(context);
  final t = context.sk;
  final bg = t.dark ? const Color(0xFF0C0B09) : const Color(0xFFF6F2EA);
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -2000,
      top: 0,
      child: RepaintBoundary(
        key: key,
        child: Material(type: MaterialType.transparency, child: Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            width: 360,
            padding: const EdgeInsets.fromLTRB(28, 34, 28, 26),
            color: bg,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Crescent(size: 26, color: t.gold),
              const SizedBox(height: 18),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${a.text} '),
                  WidgetSpan(alignment: PlaceholderAlignment.middle, child: AyahMarker(number: ar(a.number), size: 22)),
                ]),
                textAlign: TextAlign.center,
                style: quranText(22, color: t.ink, height: 2),
              ),
              const SizedBox(height: 14),
              Text(tr('سورة {0} · {1}', [Quran.I.surah(a.surah).name, ar(a.number)]), style: sans(12, color: t.muted)),
              const SizedBox(height: 18),
              Text(tr('مصحف يقين'), style: amiri(16, color: t.gold)),
            ]),
          ),
        )),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    await Future.delayed(const Duration(milliseconds: 120));
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(data!.buffer.asUint8List(), mimeType: 'image/png', name: 'ayah-${a.surah}-${a.number}.png')],
      text: '${Quran.I.surah(a.surah).name} ${ar(a.number)}',
    ));
  } catch (e) {
    if (context.mounted) toast(context, tr('تعذّرت مشاركة الصورة'));
  } finally {
    entry.remove();
  }
}
