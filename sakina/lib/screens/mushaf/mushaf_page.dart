import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/quran.dart';
import '../../services/mushaf_source.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';

typedef AyahCallback = void Function(Ayah ayah);

/// One printed Mushaf page (15 lines), as on screen 01 / prototype.
class MushafPage extends StatefulWidget {
  const MushafPage({super.key, required this.page, this.highlight, this.stop, this.onAyahLongPress});
  final int page;

  /// Ayah key ("s:a") to highlight (selected or being recited).
  final String? highlight;

  /// Ayah key of the reading-stop mark (علامة التوقف); its end marker turns green.
  final String? stop;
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
      return Center(child: Text('جارٍ تحميل الصفحة ${ar(widget.page)}…', style: sans(13, color: t.muted)));
    }
    return LayoutBuilder(
      builder: (context, c) {
        if (l.isShort) return _shortPage(context, l, c);
        final rowH = c.maxHeight / 15;
        final sizes = _fit(l, c.maxWidth - 4, rowH, rowH * (l.isQcf ? .6 : .52));
        return Column(
          children: [for (final (i, line) in l.lines.indexed) SizedBox(height: rowH, child: _line(context, l, line, sizes[i], rowH))],
        );
      },
    );
  }

  /// Al-Fatiha and the opening of al-Baqara (pages 1–2), laid out as in the printed
  /// Mushaf: space above, the title frame about a third of the way down, then
  /// larger centred lines.
  Widget _shortPage(BuildContext context, PageLayout l, BoxConstraints c) {
    final h = c.maxHeight;
    final rowH = math.min(h * .068, 62.0);
    final headerH = math.min(h * .058, 50.0);
    final width = math.min(c.maxWidth * .9, 560.0);
    final sizes = _fit(l, width, rowH, rowH * .52);
    final children = <Widget>[SizedBox(height: h * .2)];
    for (final (i, line) in l.lines.indexed) {
      if (line.kind == LineKind.header) {
        children
          ..add(SizedBox(height: headerH, child: SurahHeader(surah: line.surah, height: headerH)))
          ..add(SizedBox(height: rowH * .9));
      } else if (line.kind != LineKind.empty) {
        children.add(
          SizedBox(height: rowH, child: Center(child: SizedBox(width: width, child: _line(context, l, line, sizes[i], rowH)))),
        );
      }
    }
    return Column(children: children);
  }

  // Font sizes: each line gets the largest size that fits, then capped by the
  // page median so lines look even (mirrors the prototype's fit()).
  final Map<String, List<double>> _fitCache = {};
  List<double> _fit(PageLayout l, double width, double rowH, double cap) {
    final key = '${l.page}|${l.fontFamily}|${width.round()}|${rowH.round()}';
    final hit = _fitCache[key];
    if (hit != null) return hit;
    const base = 20.0;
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
    // Short pages use one size for every line, like the printed opening pages.
    final shortSize = text.isEmpty ? cap : text.first;
    return _fitCache[key] = [for (final s in sizes) s == 0 ? 0.0 : (l.isShort ? shortSize : math.min(s, med))];
  }

  static final Map<String, double> _mCache = {};
  static double _measure(String s, String fam, double size) => _mCache['$fam|$s'] ??=
      (TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: fam, fontSize: size)))
            ..textDirection = TextDirection.rtl
            ..layout())
          .width;

  Widget _line(BuildContext context, PageLayout l, MLine line, double size, double rowH) {
    final t = context.sk;
    switch (line.kind) {
      case LineKind.empty:
        return const SizedBox.shrink();
      case LineKind.header:
        return SurahHeader(surah: line.surah, height: math.min(rowH - 4, 46));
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
          final key = '${w.surah}:${w.ayah}';
          final on = widget.highlight == key;
          final stop = w.isEnd && widget.stop == key;
          Widget glyph;
          if (w.isEnd && !l.isQcf) {
            glyph = AyahMarker(number: w.glyph, size: size, stop: stop);
          } else if (stop) {
            // QCF end-of-ayah glyph drawn light on a green disc, like a reading-stop mark.
            glyph = Container(
              padding: EdgeInsets.symmetric(horizontal: size * .06),
              decoration: const BoxDecoration(color: Sk.stopGreen, shape: BoxShape.circle),
              child: Text(w.glyph, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: fam, fontSize: size, height: 1.15, color: Colors.white)),
            );
          } else {
            glyph = Text(
              w.glyph,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: fam, fontSize: size, height: 1, color: w.isEnd ? t.mushafGold : t.ink),
            );
          }
          words.add(
            Container(
              height: rowH,
              alignment: Alignment.center,
              color: on ? t.mushafGold.withValues(alpha: .22) : Colors.transparent,
              child: glyph,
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
/// used by the offline layout and flowing-text mode. [stop] fills it green.
class AyahMarker extends StatelessWidget {
  const AyahMarker({super.key, required this.number, required this.size, this.stop = false});
  final String number;
  final double size;
  final bool stop;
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
          if (stop)
            Container(
              width: size * .8,
              height: size * .8,
              margin: EdgeInsets.only(top: size * .08),
              decoration: const BoxDecoration(color: Sk.stopGreen, shape: BoxShape.circle),
            ),
          Text('۝', style: TextStyle(fontFamily: kUthmani, fontSize: size * .9, color: stop ? Sk.stopGreen : t.mushafGold, height: 1)),
          Padding(
            padding: EdgeInsets.only(top: size * .08),
            child: Text(
              number,
              style: TextStyle(
                fontFamily: kSans,
                fontSize: size * (number.length > 2 ? .3 : .38),
                color: stop ? Colors.white : t.ink,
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

/// Surah title cartouche: a double-ruled frame with ornamental medallions at both
/// ends and a rounded band holding the name (as in the printed Madinah Mushaf).
class SurahHeader extends StatelessWidget {
  const SurahHeader({super.key, required this.surah, this.height = 42});
  final int surah;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final s = Quran.I.surah(surah);
    return CustomPaint(
      painter: _CartouchePainter(line: t.mushafGold, fill: t.banner, band: Color.lerp(t.banner, t.page, .55)!),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 2.2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('سُورَةُ ${s.name}', style: amiri(math.min(21, height * .46), color: t.ink, height: 1.1)),
            ),
          ),
        ),
      ),
    );
  }
}

class _CartouchePainter extends CustomPainter {
  _CartouchePainter({required this.line, required this.fill, required this.band});
  final Color line, fill, band;

  @override
  void paint(Canvas canvas, Size s) {
    final h = s.height, w = s.width;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final thin = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    final outer = RRect.fromRectAndRadius(Rect.fromLTWH(.7, .7, w - 1.4, h - 1.4), const Radius.circular(2));
    canvas.drawRRect(outer, Paint()..color = fill);
    canvas.drawRRect(outer, stroke);
    canvas.drawRRect(outer.deflate(3), thin);

    // Central band with pointed ends that reach towards the medallions.
    final bx = h * 1.9, by = h * .17, bh = h - 2 * by;
    final band = Path()
      ..moveTo(bx, by)
      ..lineTo(w - bx, by)
      ..quadraticBezierTo(w - bx + bh * .55, h / 2, w - bx, h - by)
      ..lineTo(bx, h - by)
      ..quadraticBezierTo(bx - bh * .55, h / 2, bx, by)
      ..close();
    canvas.drawPath(band, Paint()..color = this.band);
    canvas.drawPath(band, stroke);

    for (final left in [true, false]) {
      final dir = left ? 1.0 : -1.0;
      final edge = left ? 0.0 : w;
      final cx = edge + dir * h * .95;
      final cy = h / 2;
      // Concentric medallion.
      canvas.drawCircle(Offset(cx, cy), h * .2, stroke);
      canvas.drawCircle(Offset(cx, cy), h * .1, Paint()..color = line);
      // Scrolls above and below the medallion.
      for (final sy in [-1.0, 1.0]) {
        final scroll = Path()
          ..moveTo(cx - dir * h * .2, cy + sy * h * .06)
          ..quadraticBezierTo(cx - dir * h * .05, cy + sy * h * .42, cx + dir * h * .4, cy + sy * h * .22)
          ..quadraticBezierTo(cx + dir * h * .62, cy + sy * h * .12, cx + dir * h * .78, cy + sy * h * .26);
        canvas.drawPath(scroll, thin);
        canvas.drawCircle(Offset(cx + dir * h * .38, cy + sy * h * .3), h * .045, thin);
      }
      // Pointed tip at the outer edge.
      final tip = Path()
        ..moveTo(edge + dir * h * .2, cy)
        ..lineTo(edge + dir * h * .48, cy - h * .13)
        ..lineTo(edge + dir * h * .6, cy)
        ..lineTo(edge + dir * h * .48, cy + h * .13)
        ..close();
      canvas.drawPath(tip, thin);
    }
  }

  @override
  bool shouldRepaint(_CartouchePainter o) => o.line != line || o.fill != fill || o.band != band;
}

/// Ornamental page-number badge (with «الحزب n» on the page where a hizb begins).
class PageBadge extends StatelessWidget {
  const PageBadge({super.key, required this.page});
  final int page;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final hizb = Quran.I.hizbStartingOnPage(page);
    return CustomPaint(
      painter: _BadgePainter(line: t.mushafGold, fill: t.marker),
      child: Container(
        height: 30,
        constraints: const BoxConstraints(minWidth: 60),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.center,
        child: Text(
          hizb == null ? ar(page) : 'الحزب ${ar(hizb)}   ${ar(page)}',
          style: sans(13, w: FontWeight.w600, color: t.markerInk, height: 1),
        ),
      ),
    );
  }
}

class _BadgePainter extends CustomPainter {
  _BadgePainter({required this.line, required this.fill});
  final Color line, fill;
  @override
  void paint(Canvas canvas, Size s) {
    final r = s.height / 2;
    final outer = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r));
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    canvas.drawRRect(outer, Paint()..color = fill);
    canvas.drawRRect(outer.deflate(.7), stroke);
    canvas.drawRRect(outer.deflate(3.5), stroke..strokeWidth = .7);
    // Small scalloped ornaments at both ends.
    for (final x in [r * .55, s.width - r * .55]) {
      for (final dy in [-.32, 0.0, .32]) {
        canvas.drawCircle(Offset(x, s.height / 2 + dy * s.height), 1.6, Paint()..color = line);
      }
    }
  }

  @override
  bool shouldRepaint(_BadgePainter o) => o.line != line || o.fill != fill;
}
