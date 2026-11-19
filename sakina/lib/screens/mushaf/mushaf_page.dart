import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../../data/quran.dart';
import '../../services/mushaf_source.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';

typedef AyahCallback = void Function(Ayah ayah);

/// One printed Mushaf page (15 lines), as on screen 01 / prototype.
class MushafPage extends StatefulWidget {
  const MushafPage({super.key, required this.page, this.highlight, this.onAyahLongPress});
  final int page;

  /// Ayah key ("s:a") to highlight (selected or being recited).
  final String? highlight;
  final AyahCallback? onAyahLongPress;

  @override
  State<MushafPage> createState() => _MushafPageState();
}

class _MushafPageState extends State<MushafPage> {
  PageLayout? layout;
  Timer? _slowTimer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(MushafPage old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _start();
  }

  void _start() {
    final src = MushafSource.I;
    layout = src.cached(widget.page);
    _slowTimer?.cancel();
    if (layout?.isQcf ?? false) return;
    // Show the offline layout if the exact page takes more than a moment.
    _slowTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && !(layout?.isQcf ?? false)) setState(() => layout ??= src.offline(widget.page));
    });
    final p = widget.page;
    src.load(p).then((l) {
      if (mounted && widget.page == p) setState(() => layout = l);
    });
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final l = layout;
    if (l == null) {
      return Center(
        child: Text('جارٍ تحميل الصفحة ${ar(widget.page)}…', style: sans(13, color: t.muted)),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final rows = l.isShort ? l.lines.length : 15;
        final rowH = l.isShort ? math.min(c.maxHeight / 15, 52.0) : c.maxHeight / rows;
        final sizes = _fit(l, c.maxWidth - 4, rowH);
        return Column(
          mainAxisAlignment: l.isShort ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [for (final (i, line) in l.lines.indexed) SizedBox(height: rowH, child: _line(context, l, line, sizes[i], rowH))],
        );
      },
    );
  }

  // Font sizes: each line gets the largest size that fits, then capped by the
  // page median so lines look even (mirrors the prototype's fit()).
  final Map<String, List<double>> _fitCache = {};
  List<double> _fit(PageLayout l, double width, double rowH) {
    final key = '${l.page}|${l.fontFamily}|${width.round()}|${rowH.round()}';
    final hit = _fitCache[key];
    if (hit != null) return hit;
    const base = 20.0;
    final cap = rowH * (l.isQcf ? .6 : .52);
    final sizes = <double>[];
    for (final line in l.lines) {
      if (line.kind != LineKind.text) {
        sizes.add(0);
        continue;
      }
      var natural = 0.0;
      for (final w in line.words) {
        natural += w.isEnd && !l.isQcf ? base * 1.05 : _measure(w.glyph, l.fontFamily ?? kUthmani, base);
      }
      final gaps = l.isShort ? (line.words.length - 1) * 6.0 : (l.isQcf ? 0 : (line.words.length - 1) * 3.0);
      sizes.add(math.min(cap, base * (width - gaps) / math.max(natural, 1)));
    }
    final text = [
      for (final s in sizes)
        if (s > 0) s,
    ]..sort();
    final med = text.isEmpty ? cap : text[text.length ~/ 2];
    return _fitCache[key] = [for (final s in sizes) s == 0 ? 0.0 : math.min(s, l.isShort ? cap : med)];
  }

  static final Map<String, double> _mCache = {};
  static double _measure(String s, String fam, double size) => _mCache['$fam|$s'] ??=
      (TextPainter(
              text: TextSpan(
                text: s,
                style: TextStyle(fontFamily: fam, fontSize: size),
              ),
            )
            ..textDirection = TextDirection.rtl
            ..layout())
          .width;

  Widget _line(BuildContext context, PageLayout l, MLine line, double size, double rowH) {
    final t = context.sk;
    switch (line.kind) {
      case LineKind.empty:
        return const SizedBox.shrink();
      case LineKind.header:
        return SurahHeader(surah: line.surah, height: math.min(rowH - 4, 44));
      case LineKind.basmala:
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
              style: TextStyle(fontFamily: kUthmani, fontSize: rowH * .5, color: t.ink, height: 1.2),
            ),
          ),
        );
      case LineKind.text:
        final fam = l.fontFamily ?? kUthmani;
        final words = <Widget>[];
        for (final w in line.words) {
          final on = widget.highlight == '${w.surah}:${w.ayah}';
          words.add(
            Container(
              height: rowH,
              alignment: Alignment.center,
              color: on ? t.mushafGold.withValues(alpha: .22) : Colors.transparent,
              child: w.isEnd && !l.isQcf
                  ? AyahMarker(number: w.glyph, size: size)
                  : Text(
                      w.glyph,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontFamily: fam, fontSize: size, height: 1, color: w.isEnd ? t.mushafGold : t.ink),
                    ),
            ),
          );
        }
        final rowKey = GlobalObjectKey(line);
        // Long-press anywhere on the line (including the justified gaps) selects the nearest word's ayah.
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: widget.onAyahLongPress == null
              ? null
              : (d) {
                  final box = rowKey.currentContext?.findRenderObject();
                  if (box is! RenderFlex) return;
                  final local = box.globalToLocal(d.globalPosition);
                  var best = 0, i = 0;
                  var bestDist = double.infinity;
                  var child = box.firstChild;
                  while (child != null) {
                    final pd = child.parentData as FlexParentData;
                    final dist = (pd.offset.dx + child.size.width / 2 - local.dx).abs();
                    if (dist < bestDist) {
                      bestDist = dist;
                      best = i;
                    }
                    child = pd.nextSibling;
                    i++;
                  }
                  final idx = l.isShort ? best ~/ 2 : best; // short pages interleave spacers
                  final w = line.words[math.min(idx, line.words.length - 1)];
                  widget.onAyahLongPress!(Quran.I.at(w.surah, w.ayah));
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              key: rowKey,
              mainAxisAlignment: l.isShort ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
              children: l.isShort
                  ? [
                      for (final (i, w) in words.indexed) ...[if (i > 0) const SizedBox(width: 6), w],
                    ]
                  : words,
            ),
          ),
        );
    }
  }
}

/// Ayah-end ornament (U+06DD in the Uthmanic Hafs font) with the number inside,
/// used by the offline layout and flowing-text mode.
class AyahMarker extends StatelessWidget {
  const AyahMarker({super.key, required this.number, required this.size});
  final String number;
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return SizedBox(
      width: size * 1.05,
      height: size * 1.4,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Text(
            '۝',
            style: TextStyle(fontFamily: kUthmani, fontSize: size * .9, color: t.mushafGold, height: 1),
          ),
          Padding(
            padding: EdgeInsets.only(top: size * .08),
            child: Text(
              number,
              style: TextStyle(
                fontFamily: kSans,
                fontSize: size * (number.length > 2 ? .3 : .38),
                color: t.ink,
                height: 1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gold surah title frame: ornaments at both ends and a rounded band in the middle.
class SurahHeader extends StatelessWidget {
  const SurahHeader({super.key, required this.surah, this.height = 42});
  final int surah;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final s = Quran.I.surah(surah);
    Widget orn({bool flip = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: flip ? TextDirection.ltr : TextDirection.rtl,
      children: [
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(border: Border.all(color: t.mushafGold, width: 1.5)),
          ),
        ),
        const SizedBox(width: 3),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: t.mushafGold, width: 1.5),
          ),
        ),
      ],
    );
    return Center(
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: t.banner,
          border: Border.all(color: t.gold2, width: 1.5),
        ),
        child: Row(
          children: [
            orn(),
            const SizedBox(width: 4),
            Expanded(
              child: Container(
                height: height - 10,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: t.gold2, width: 1.5),
                  borderRadius: BorderRadius.circular((height - 10) / 2),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('سُورَةُ ${s.name}', style: amiri(math.min(20, height * .48), color: t.ink, height: 1.1)),
                ),
              ),
            ),
            const SizedBox(width: 4),
            orn(flip: true),
          ],
        ),
      ),
    );
  }
}
