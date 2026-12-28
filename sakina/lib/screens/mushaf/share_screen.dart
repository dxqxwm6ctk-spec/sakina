import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/quran.dart';
import '../../services/files.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../widgets/common.dart';
import 'mushaf_overlay.dart';
import '../../l10n/tr.dart';

void openShare(BuildContext context, Ayah a) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ShareScreen(ayah: a)));

enum _Mode { image, audio, print, text }

class _Design {
  const _Design(this.name, this.colors, this.ink, this.accent, {this.dark = false, this.pattern = false});
  final String name;
  final List<Color> colors;
  final Color ink, accent;
  final bool dark, pattern;
}

final _designs = [
  _Design(tr('سماوي'), [Color(0xFFEDEBF3), Color(0xFFD9DEEC), Color(0xFFBFC9E0)], Color(0xFF1C1C24), Color(0xFF9A6F2E)),
  _Design(tr('ورقي'), [Color(0xFFFBF6EC), Color(0xFFF3EAD8)], Color(0xFF2A2116), Color(0xFFA67C3D), pattern: true),
  _Design(tr('رملي'), [Color(0xFFF6E7CC), Color(0xFFE6C99A)], Color(0xFF3A2A14), Color(0xFF8A5A1E)),
  _Design(tr('ليلي ذهبي'), [Color(0xFF16302A), Color(0xFF0B1714)], Color(0xFFF4EDE0), Color(0xFFD9B26F), dark: true, pattern: true),
  _Design(tr('أسود'), [Color(0xFF151515), Color(0xFF000000)], Color(0xFFF4F4F4), Color(0xFFD9B26F), dark: true),
  _Design(tr('فجر'), [Color(0xFF2B2350), Color(0xFF6A4E7C), Color(0xFFE2A77A)], Color(0xFFFFF8EE), Color(0xFFFFD79A), dark: true),
];

final _print = _Design(tr('طباعة'), [Colors.white, Colors.white], Color(0xFF111111), Color(0xFF8A6A2E));

class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, required this.ayah});
  final Ayah ayah;
  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _key = GlobalKey();
  _Mode mode = _Mode.image;
  int design = 0;
  bool square = false;
  int size = 1; // 0 small, 1 medium, 2 large
  late int from = widget.ayah.number, to = widget.ayah.number;
  int? open; // which option row is expanded
  bool busy = false;

  Surah get surah => Quran.I.surah(widget.ayah.surah);
  List<Ayah> get ayat => [for (var n = from; n <= to; n++) Quran.I.at(widget.ayah.surah, n)];
  String get rangeLabel => from == to ? ar(from) : '${ar(from)}–${ar(to)}';
  static final _sizes = [tr('صغير'), tr('متوسط'), tr('كبير')];
  static const _maxAyat = 20;

  String get _text {
    final body = ayat.map((a) => '${a.text} ﴿${ar(a.number)}﴾').join(' ');
    return tr('{0}\n[سورة {1}: {2}]', [body, surah.name, rangeLabel]);
  }

  Size get _card => switch (mode) {
    _Mode.print => const Size(360, 509),
    _ when square => const Size(360, 360),
    _ => const Size(360, 640),
  };

  _Design get _d => mode == _Mode.print ? _print : _designs[design];

  Future<void> _share() async {
    setState(() => busy = true);
    try {
      switch (mode) {
        case _Mode.text:
          await SharePlus.instance.share(ShareParams(text: _text));
        case _Mode.image:
        case _Mode.print:
          final boundary = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final ratio = mode == _Mode.print ? 2480 / _card.width : 1080 / _card.width;
          final img = await boundary.toImage(pixelRatio: ratio);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile.fromData(data!.buffer.asUint8List(), mimeType: 'image/png', name: 'sakina-${surah.n}-$from-$to.png')],
              text: tr('سورة {0} · {1}', [surah.name, rangeLabel]),
            ),
          );
        case _Mode.audio:
          final files = <XFile>[];
          for (final a in ayat) {
            final k = '${a.surah}:${a.number}';
            final r = await getOk('https://api.quran.com/api/v4/recitations/7/by_ayah/$k');
            final url = ((jsonDecode(utf8.decode(r.bodyBytes))['audio_files'] as List).first as Map)['url'] as String;
            final full = url.startsWith('http') ? url : 'https://verses.quran.com/$url';
            final bytes = (await getOk(full, timeout: const Duration(seconds: 40))).bodyBytes;
            files.add(XFile.fromData(bytes, mimeType: 'audio/mpeg', name: '${surah.name}-${a.number}.mp3'));
          }
          await SharePlus.instance.share(ShareParams(files: files, text: tr('سورة {0} · {1} · مشاري العفاسي', [surah.name, rangeLabel])));
      }
    } catch (_) {
      if (mounted) toast(context, mode == _Mode.audio ? tr('تعذّر تحميل التلاوة، تأكد من الاتصال') : tr('تعذّرت المشاركة'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final ink = glassInk(context);
    final gold = glassGold(context);
    final bg = t.dark ? Colors.black : const Color(0xFFF2F2F7);
    return Scaffold(
      backgroundColor: bg,
      body: Directionality(
        textDirection: L10n.dir,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              SizedBox(
                height: 64,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(child: Text(tr('مشاركة'), style: sans(20, w: FontWeight.w700, color: gold))),
                    PositionedDirectional(
                      end: 16,
                      top: 0,
                      bottom: 0,
                      child: Center(child: _pillButton(context, tr('إغلاق'), () => Navigator.pop(context))),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Center(child: _preview(context)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    _modes(context),
                    const SizedBox(height: 10),
                    if (mode == _Mode.image) ...[
                      _option(
                        context,
                        id: 0,
                        leading: Container(
                          width: 34,
                          height: 50,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(7),
                            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _d.colors),
                            border: Border.all(color: ink.withValues(alpha: .15)),
                          ),
                        ),
                        title: tr('التصميم'),
                        subtitle: tr('صورة · {0} · {1}', [_d.name, square ? tr('مربع') : tr('عمودي')]),
                        body: _designPicker(context),
                      ),
                      const SizedBox(height: 10),
                    ],
                    _option(
                      context,
                      id: 1,
                      leading: Icon(Icons.menu_book_rounded, color: gold, size: 30),
                      title: tr('النطاق'),
                      subtitle: tr('سورة {0} {1}{2}', [surah.name, rangeLabel, mode == _Mode.image || mode == _Mode.print ? ' · ${_sizes[size]}' : '']),
                      body: _rangePicker(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                color: t.dark ? const Color(0xFF111111) : Colors.white,
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
                child: SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy ? null : _share,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE2B33C),
                      foregroundColor: const Color(0xFF1A1407),
                      shape: const StadiumBorder(),
                    ),
                    child: busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1407)))
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                mode == _Mode.print ? tr('طباعة أو حفظ') : tr('مشاركة'),
                                style: sans(18, w: FontWeight.w700, color: const Color(0xFF1A1407)),
                              ),
                              const SizedBox(width: 10),
                              Icon(mode == _Mode.print ? Icons.print_rounded : Icons.ios_share_rounded),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pillButton(BuildContext context, String label, VoidCallback onTap) {
    final ink = glassInk(context);
    return Material(
      color: ink.withValues(alpha: .1),
      shape: StadiumBorder(side: BorderSide(color: ink.withValues(alpha: .08))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Text(
            label,
            style: sans(17, w: FontWeight.w600, color: glassGold(context)),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ preview

  Widget _preview(BuildContext context) {
    if (mode == _Mode.text || mode == _Mode.audio) {
      final ink = glassInk(context);
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(24)),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (mode == _Mode.audio) ...[
                Icon(Icons.graphic_eq_rounded, size: 48, color: glassGold(context)),
                const SizedBox(height: 8),
                Text(
                  tr('تلاوة مشاري العفاسي'),
                  style: sans(17, w: FontWeight.w600, color: ink),
                ),
                Text(
                  tr('{0} · سورة {1} {2}', [ayat.length == 1 ? tr('ملف صوتي واحد') : tr('{0} ملفات صوتية', [ar(ayat.length)]), surah.name, rangeLabel]),
                  style: sans(14, color: glassMuted(context)),
                ),
              ] else
                Text(
                  _text,
                  textAlign: TextAlign.center,
                  style: quranText(22, color: ink, height: 2),
                ),
            ],
          ),
        ),
      );
    }
    final c = _card;
    return Stack(
      children: [
        AspectRatio(
          aspectRatio: c.width / c.height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: FittedBox(
              child: RepaintBoundary(
                key: _key,
                child: SizedBox.fromSize(
                  size: c,
                  child: _ShareCard(design: _d, ayat: ayat, surah: surah, size: size),
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: 10,
          bottom: 10,
          child: Material(
            color: Colors.black.withValues(alpha: .45),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: tr('تكبير'),
              onPressed: () => showDialog(
                context: context,
                barrierColor: Colors.black.withValues(alpha: .9),
                builder: (d) => GestureDetector(
                  onTap: () => Navigator.pop(d),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: c.width / c.height,
                      child: FittedBox(
                        child: SizedBox.fromSize(
                          size: c,
                          child: _ShareCard(design: _d, ayat: ayat, surah: surah, size: size),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.open_in_full_rounded, color: Color(0xFFE2B33C), size: 20),
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ controls

  Widget _modes(BuildContext context) {
    final ink = glassInk(context);
    final gold = glassGold(context);
    final items = [
      (_Mode.image, Icons.image_rounded, tr('صورة')),
      (_Mode.audio, Icons.graphic_eq_rounded, tr('صوت')),
      (_Mode.print, Icons.print_rounded, tr('طباعة')),
      (_Mode.text, Icons.description_rounded, tr('نص')),
    ];
    return Container(
      height: 72,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: context.sk.dark ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(36)),
      child: Row(
        children: [
          for (final (m, icon, label) in items)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() {
                  mode = m;
                  open = null;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    color: m == mode ? (context.sk.dark ? Colors.black : const Color(0xFFF2F2F7)) : Colors.transparent,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 26, color: m == mode ? gold : ink.withValues(alpha: .55)),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: sans(14, w: FontWeight.w600, color: m == mode ? gold : ink.withValues(alpha: .55)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _option(BuildContext context, {required int id, required Widget leading, required String title, required String subtitle, required Widget body}) {
    final ink = glassInk(context);
    final expanded = open == id;
    return Container(
      decoration: BoxDecoration(color: context.sk.dark ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(30)),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => setState(() => open = expanded ? null : id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  SizedBox(width: 40, child: Center(child: leading)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: sans(19, w: FontWeight.w700, color: ink),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(14, color: glassMuted(context)),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: expanded ? .5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.keyboard_arrow_down_rounded, color: glassGold(context), size: 28),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: expanded ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: body) : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _designPicker(BuildContext context) {
    final gold = glassGold(context);
    return Column(
      children: [
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _designs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final d = _designs[i];
              return GestureDetector(
                onTap: () => setState(() => design = i),
                child: Column(
                  children: [
                    Container(
                      width: 46,
                      height: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: d.colors),
                        border: Border.all(color: i == design ? gold : Colors.transparent, width: 2.5),
                      ),
                      child: Text('ﷲ', style: TextStyle(fontSize: 18, color: d.accent)),
                    ),
                    const SizedBox(height: 4),
                    Text(d.name, style: sans(12, color: i == design ? gold : glassMuted(context))),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        _segmented(context, [tr('عمودي'), tr('مربع')], square ? 1 : 0, (i) => setState(() => square = i == 1)),
      ],
    );
  }

  Widget _rangePicker(BuildContext context) {
    final max = surah.verses;
    return Column(
      children: [
        _stepper(
          context,
          tr('من الآية'),
          from,
          () {
            if (from > 1) setState(() => from--);
          },
          () {
            if (from < max) {
              setState(() {
                from++;
                if (to < from) to = from;
              });
            }
          },
        ),
        const SizedBox(height: 8),
        _stepper(
          context,
          tr('إلى الآية'),
          to,
          () {
            if (to > from) setState(() => to--);
          },
          () {
            if (to < max && to - from + 1 < _maxAyat) setState(() => to++);
          },
        ),
        if (mode == _Mode.image || mode == _Mode.print) ...[const SizedBox(height: 10), _segmented(context, _sizes, size, (i) => setState(() => size = i))],
      ],
    );
  }

  Widget _stepper(BuildContext context, String label, int v, VoidCallback dec, VoidCallback inc) {
    final ink = glassInk(context);
    final gold = glassGold(context);
    return Row(
      children: [
        Expanded(
          child: Text(label, style: sans(16, color: ink)),
        ),
        IconButton(
          onPressed: dec,
          icon: Icon(Icons.remove_circle_outline_rounded, color: gold),
        ),
        SizedBox(
          width: 44,
          child: Text(
            ar(v),
            textAlign: TextAlign.center,
            style: sans(18, w: FontWeight.w700, color: ink),
          ),
        ),
        IconButton(
          onPressed: inc,
          icon: Icon(Icons.add_circle_outline_rounded, color: gold),
        ),
      ],
    );
  }

  Widget _segmented(BuildContext context, List<String> labels, int sel, ValueChanged<int> on) {
    final ink = glassInk(context);
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => on(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == sel ? const Color(0xFFE2B33C) : Colors.transparent, borderRadius: BorderRadius.circular(17)),
                  child: Text(
                    labels[i],
                    style: sans(14, w: FontWeight.w600, color: i == sel ? const Color(0xFF1A1407) : ink),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The picture that is shared: fixed logical size, rendered at 1080px wide.
class _ShareCard extends StatelessWidget {
  const _ShareCard({required this.design, required this.ayat, required this.surah, required this.size});
  final _Design design;
  final List<Ayah> ayat;
  final Surah surah;
  final int size;

  @override
  Widget build(BuildContext context) {
    final d = design;
    final fs = [22.0, 27.0, 32.0][size];
    final range = ayat.length == 1 ? ar(ayat.first.number) : '${ar(ayat.first.number)}–${ar(ayat.last.number)}';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: d.colors),
        ),
        child: Stack(
          children: [
            if (d.pattern)
              Positioned.fill(
                child: CustomPaint(painter: _Octagram(d.accent.withValues(alpha: d.dark ? .16 : .12))),
              ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
                child: Column(
                  children: [
                    Text(
                      tr('سورة {0}', [surah.name]),
                      style: TextStyle(fontFamily: 'Amiri', fontSize: 22, fontWeight: FontWeight.w700, color: d.ink, height: 1.3),
                    ),
                    Container(width: 70, height: 1.2, margin: const EdgeInsets.symmetric(vertical: 4), color: d.accent),
                    Text(
                      '($range)',
                      style: TextStyle(fontSize: 12, color: d.accent, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 312,
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  for (final a in ayat) ...[
                                    TextSpan(text: '${a.text} '),
                                    TextSpan(
                                      text: '﴿${ar(a.number)}﴾ ',
                                      style: TextStyle(color: d.accent, fontSize: fs * .8),
                                    ),
                                  ],
                                ],
                              ),
                              textAlign: TextAlign.center,
                              style: quranText(fs, color: d.ink, height: 2.05),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr('مصحف يقين'),
                      style: TextStyle(fontFamily: 'Amiri', fontSize: 15, fontWeight: FontWeight.w700, color: d.accent),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Octagram extends CustomPainter {
  _Octagram(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    final c = Offset(s.width / 2, s.height * .5);
    for (final r in [s.width * .62, s.width * .44]) {
      final a = Rect.fromCenter(center: c, width: r * 1.42, height: r * 1.42);
      canvas.drawRect(a, p);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(.785398);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: r * 1.42, height: r * 1.42), p);
      canvas.restore();
    }
    canvas.drawCircle(c, s.width * .2, p);
    final f = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(10, 10, s.width - 20, s.height - 20), const Radius.circular(10)), f);
  }

  @override
  bool shouldRepaint(_Octagram o) => o.color != color;
}
