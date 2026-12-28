import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/quran.dart';
import '../../l10n/tr.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';

/// «مشاركة الصفحة كصورة»: the printed page as it is on the screen, with the
/// pen's writing on it, on the page colour with its surah and number beneath.

final Map<int, GlobalKey> _shots = {};

/// The key of page [page]'s repaint boundary in the Mushaf.
GlobalKey pageShotKey(int page) => _shots.putIfAbsent(page, () => GlobalKey(debugLabel: 'page $page'));

/// The page as a PNG, or null when it is not on the screen.
Future<Uint8List?> pageImage(int page, {required Color paper, required Color ink, required Color gold, double scale = 3}) async {
  final b = _shots[page]?.currentContext?.findRenderObject();
  if (b is! RenderRepaintBoundary || !b.hasSize) return null;
  final img = await b.toImage(pixelRatio: scale);
  final pad = 20 * scale, footer = 52 * scale;
  final w = img.width + pad * 2, h = img.height + pad * 2 + footer;

  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = paper);
  c.drawImage(img, Offset(pad, pad), Paint()..filterQuality = FilterQuality.high);

  final s = Quran.I.headerSurahOfPage(page);
  final caption = TextPainter(
    text: TextSpan(children: [
      TextSpan(text: tr('سورة {0} · الصفحة {1}', [s.name, ar(page)]), style: sans(14 * scale, color: ink)),
      TextSpan(text: '   ·   ', style: sans(14 * scale, color: gold)),
      TextSpan(text: tr('مصحف يقين'), style: amiri(16 * scale, color: gold)),
    ]),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
  )..layout(maxWidth: w - pad * 2);
  caption.paint(c, Offset((w - caption.width) / 2, h - footer / 2 - caption.height / 2 - pad / 3));

  final out = await rec.endRecording().toImage(w.round(), h.round());
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}

Future<void> sharePageImage(BuildContext context, int page) async {
  final t = context.sk;
  try {
    final png = await pageImage(page, paper: t.page, ink: t.muted, gold: t.mushafGold);
    if (png == null) throw StateError('page $page is not on screen');
    final s = Quran.I.headerSurahOfPage(page);
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(png, mimeType: 'image/png', name: 'page-$page.png')],
      text: tr('سورة {0} · الصفحة {1}', [s.name, ar(page)]),
    ));
  } catch (_) {
    if (context.mounted) toast(context, tr('تعذّرت مشاركة الصورة'));
  }
}
