import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/quran.dart';
import '../../services/mushaf_source.dart';
import '../../services/recitation_follow.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../util/platform.dart';
import '../../l10n/tr.dart';
import 'follow_ink.dart';
import 'ink_layer.dart';
import 'write_recite.dart';

typedef AyahCallback = void Function(Ayah ayah);

/// One printed Mushaf page (15 lines), as on screen 01 / prototype.
/// Lays out page [p]'s glyphs once (loads its font, fills the width cache), so
/// building it later, mid-swipe, is cheap. Run while the app is idle.
void warmMushafPage(int p) {
  if (p < 1 || p > 604) return;
  // Measuring before the page's font is registered would cache wrong widths.
  if (!MushafSource.I.fontReady(p)) {
    MushafSource.I.ensureFont(p).ignore();
    return;
  }
  final l = MushafSource.I.page(p);
  final fam = l.fontFamily ?? kUthmani;
  for (final line in l.lines) {
    for (final w in line.words) {
      if (!(w.isEnd && !l.isQcf)) _MushafPageState._measure(w.glyph, fam, 20);
    }
  }
}

class MushafPage extends StatefulWidget {
  const MushafPage({super.key, required this.page, this.highlight, this.stop, this.onAyahLongPress, this.follow = false, this.ink, this.bottomInset = 0});
  final int page;

  /// Height covered at the bottom by something floating over the page (the recitation
  /// dock): the lines are set closer together so all of them stay above it.
  final double bottomInset;

  /// Painted over the lines (the pen's writing), scrolling with them in landscape.
  /// It is given the keys of the page's rows of words, to anchor the writing to them.
  final Widget Function(List<GlobalKey> lines)? ink;

  /// Reflects the recitation session: hints gold (missed words are not coloured), and the
  /// words not yet recited hidden while the memorisation test is on.
  final bool follow;

  /// Ayah key ("s:a") to highlight (selected or being recited).
  final String? highlight;

  /// Ayah key of the reading-stop mark (علامة التوقف); its end marker turns green.
  final String? stop;
  final AyahCallback? onAyahLongPress;

  @override
  State<MushafPage> createState() => _MushafPageState();
}

class _MushafPageState extends State<MushafPage> {
  final src = MushafSource.I;
  PageLayout? layout;
  Timer? _fallback;

  @override
  void initState() {
    super.initState();
    src.addListener(_onSource);
    WriteRecite.I.addListener(_onRecite);
    _start();
  }

  @override
  void didUpdateWidget(MushafPage old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _start();
  }

  @override
  void dispose() {
    _fallback?.cancel();
    src.removeListener(_onSource);
    WriteRecite.I.removeListener(_onRecite);
    super.dispose();
  }

  void _onRecite() {
    if (mounted) setState(() {});
  }

  /// QCF page from the device when downloaded; the Hafs layout otherwise. A short
  /// wait before falling back avoids a font flash while the page loads from disk.
  void _start() {
    final p = widget.page;
    layout = src.cached(p);
    _fallback?.cancel();
    if (layout != null) return;
    // A bundled page waits for its font to unpack (a fraction of a second, once per
    // run of twenty pages) rather than flash the Hafs layout.
    _fallback = Timer(Duration(milliseconds: src.bundled ? 1500 : 180), () {
      if (mounted && layout == null) setState(() => layout = src.cached(p) ?? src.hafsPage(p));
    });
    src.prioritize(p);
    src.load(p).then((l) {
      if (!mounted || widget.page != p) return;
      _fallback?.cancel();
      setState(() => layout = l ?? layout ?? src.hafsPage(p));
    });
  }

  /// A download finished: swap this page to its QCF glyphs if it just arrived.
  void _onSource() {
    if (layout?.isQcf ?? false) return;
    final p = widget.page;
    src.load(p).then((l) {
      if (mounted && widget.page == p && l != null) setState(() => layout = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = layout;
    if (l == null) return const SizedBox.expand();
    _prepFollow(l);
    _prepRecite(l);
    // Bookmarked ayat on this page: their end marker takes the bookmark's colour.
    // Selected as a string so the page rebuilds only when a bookmark changes.
    final marks = context.select<AppState, String>((a) => [for (final b in a.bookmarks) '${b.surah}:${b.ayah}=${b.color}'].join(','));
    _marks
      ..clear()
      ..addEntries([
        for (final m in marks.split(','))
          if (m.contains('=')) MapEntry(m.split('=')[0], Color(int.parse(m.split('=')[1]))),
      ]);
    return LayoutBuilder(
      builder: (context, c) {
        // A desktop window is wider than a page: show the whole page at the window's
        // height, in the printed proportions, rather than a full-width strip to scroll.
        if (isDesktop && c.maxWidth > c.maxHeight * .72) {
          return Center(
            child: SizedBox(width: c.maxHeight * .66, child: LayoutBuilder(builder: (context, c) => _sized(context, l, c))),
          );
        }
        return _sized(context, l, c);
      },
    );
  }

  Widget _sized(BuildContext context, PageLayout l, BoxConstraints c) {
    if (l.isShort) {
      final short = _shortPage(context, l, c);
      return widget.ink == null ? short : Stack(children: [short, Positioned.fill(child: widget.ink!(_lineKeys(l)))]);
    }
    final width = c.maxWidth - 4;
    final ratio = l.isQcf ? .6 : .52;
    // A box wider than it is tall (landscape) would squash the fifteen lines
    // into a strip, so the page keeps the printed proportions instead: the
    // glyphs fill the width and the page scrolls under the viewport.
    final rowH = c.maxWidth > c.maxHeight
        ? math.max(c.maxHeight / 15, _naturalRow(l, width, ratio))
        : math.max(c.maxHeight - widget.bottomInset, c.maxHeight * .5) / 15;
    // Closer lines keep the size of the words as long as they do not touch.
    final cap = widget.bottomInset > 0 ? math.min(c.maxHeight / 15 * ratio, rowH * .78) : rowH * ratio;
    final sizes = _fit(l, width, rowH, math.max(cap, rowH * ratio));
    final lines = Column(
      children: [for (final (i, line) in l.lines.indexed) SizedBox(height: rowH, child: _line(context, l, line, sizes[i], rowH))],
    );
    final page = widget.ink == null ? lines : Stack(children: [lines, Positioned.fill(child: widget.ink!(_lineKeys(l)))]);
    final full = rowH * l.lines.length;
    if (full + widget.bottomInset <= c.maxHeight + 1) return page;
    // A finger writing on the page must not scroll it.
    return ListenableBuilder(
      listenable: PageInk.I,
      builder: (context, _) => SingleChildScrollView(
        physics: PageInk.I.fingerDraws ? const NeverScrollableScrollPhysics() : null,
        padding: EdgeInsets.only(bottom: widget.bottomInset),
        child: SizedBox(height: full, child: page),
      ),
    );
  }

  /// The keys of the text lines' rows of words (see [_line]), for the pen's writing.
  List<GlobalKey> _lineKeys(PageLayout l) => [
        for (final line in l.lines)
          if (line.kind == LineKind.text) GlobalObjectKey(line),
      ];

  // ---------------------------------------------------------------- recitation

  final Map<String, Color> _marks = {}; // "s:a" → bookmark colour

  bool _following = false, _hidden = false;

  /// Page word → its place among the session's words (only words it covers).
  final Map<MWord, int> _followIndex = Map.identity();

  static final Map<int, int> _uthmaniCount = {};

  /// Matches the page's words to the session's expected (plain-spelling) words,
  /// by position in the ayah.
  void _prepFollow(PageLayout l) {
    final f = RecitationFollow.I;
    _following = widget.follow && f.open && f.words.isNotEmpty;
    _hidden = _following && f.hide && !f.peek;
    _followIndex.clear();
    if (!_following) return;
    final byAyah = <int, List<MWord>>{};
    for (final line in l.lines) {
      for (final w in line.words) {
        if (!w.isEnd) (byAyah[Quran.I.at(w.surah, w.ayah).id] ??= []).add(w);
      }
    }
    for (final MapEntry(key: id, value: ws) in byAyah.entries) {
      final first = f.firstWordOf(id);
      final k = f.wordsOf(id).length;
      if (first == null || k == 0) continue;
      final a = Quran.I.byId(id);
      final n = _uthmaniCount[id] ??= a.text.split(' ').where((x) => x.isNotEmpty).length;
      // An ayah carried over from the previous page shows only its last words here.
      final offset = a.page < widget.page ? math.max(0, n - ws.length) : 0;
      for (final (g, w) in ws.indexed) {
        _followIndex[w] = first + math.min(k - 1, (offset + g) * k ~/ math.max(n, 1));
      }
    }
  }

  // ------------------------------------------------------- reciting in writing

  /// «التسميع بالكتابة» is on for this page (the reader's pages, which take the pen).
  bool _reciting = false;
  Map<MWord, int> _reciteIndex = const {};
  WriteMatcher? _recite;

  void _prepRecite(PageLayout l) {
    _reciting = WriteRecite.I.on && widget.ink != null;
    if (!_reciting) return;
    _reciteIndex = WriteRecite.I.register(widget.page, l);
    _recite = WriteRecite.I.matcher(widget.page);
  }

  /// A word's colour while reciting in writing: faint (or hidden, writing from
  /// memory) until written; a word written right stays in the reader's own hand
  /// over the faint print; gold when given as a hint, red when wrong.
  Color _reciteInk(MWord w, Sk t) {
    final i = _reciteIndex[w];
    final m = i == null ? null : _recite?.marks[i];
    final faint = WriteRecite.I.guide ? t.ink.withValues(alpha: .16) : Colors.transparent;
    return switch (m) {
      null => faint,
      WriteMark.right => WriteRecite.I.handwritten(widget.page, i!) ? faint : t.ink,
      WriteMark.hinted => t.mushafGold,
      WriteMark.wrong => const Color(0xFFE5675F),
    };
  }

  /// Al-Fatiha and the opening of al-Baqara (pages 1–2), laid out as in the printed
  /// Mushaf: space above, the title frame about a third of the way down, then
  /// larger centred lines.
  Widget _shortPage(BuildContext context, PageLayout l, BoxConstraints c) {
    // Landscape: the page keeps its upright proportions and scrolls, rather than
    // shrinking to a strip the width of the screen.
    final wide = c.maxWidth > c.maxHeight;
    // On a tablet the opening pages grow with the screen; on a phone the caps
    // keep the lines from outgrowing the narrow page.
    final tablet = MediaQuery.sizeOf(context).shortestSide >= 600;
    final h = wide ? c.maxWidth * 1.25 : c.maxHeight;
    final rowH = wide || tablet ? h * .068 : math.min(h * .068, 62.0);
    final headerH = wide || tablet ? h * .058 : math.min(h * .058, 50.0);
    final width = wide ? c.maxWidth * .62 : (tablet ? c.maxWidth * .72 : math.min(c.maxWidth * .9, 560.0));
    final sizes = _fit(l, width, rowH, rowH * .52);
    final children = <Widget>[SizedBox(height: wide ? h * .1 : math.max(h * .2 - widget.bottomInset, h * .02))];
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
    if (!wide) return Column(children: children);
    // Landscape: the page is taller than the viewport, so it scrolls and ends
    // with its last line instead of a stretch of empty paper.
    return SingleChildScrollView(padding: EdgeInsets.only(bottom: widget.bottomInset), child: Column(mainAxisSize: MainAxisSize.min, children: children));
  }

  /// Row height the page wants when its glyphs fill [width]: the median line is
  /// sized to the width, and the row follows it by the same ratio the upright
  /// layout uses. Fifteen of these make a page with the printed proportions.
  final Map<String, double> _rowCache = {};
  double _naturalRow(PageLayout l, double width, double ratio) {
    final key = '${l.page}|${l.fontFamily}|${width.round()}';
    final hit = _rowCache[key];
    if (hit != null) return hit;
    const base = 20.0;
    final sizes = <double>[];
    for (final line in l.lines) {
      if (line.kind != LineKind.text) continue;
      var natural = 0.0;
      for (final w in line.words) {
        natural += w.isEnd && !l.isQcf ? base * 1.05 : _measure(w.glyph, l.fontFamily ?? kUthmani, base);
      }
      final gaps = l.isQcf ? 0.0 : (line.words.length - 1) * 3.0;
      sizes.add(base * (width - gaps) / math.max(natural, 1));
    }
    sizes.sort();
    final med = sizes.isEmpty ? 0.0 : sizes[sizes.length ~/ 2];
    return _rowCache[key] = med / ratio;
  }

  // Font sizes: each line gets the largest size that fits, then capped by the
  // page median so lines look even (mirrors the prototype's fit()).
  final Map<String, List<double>> _fitCache = {};
  List<double> _fit(PageLayout l, double width, double rowH, double cap) {
    final key = '${l.page}|${l.fontFamily}|${width.round()}|${rowH.round()}|${cap.round()}';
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
      final gaps = l.isShort ? (line.words.length - 1) * 6.0 : (l.isQcf ? 0.0 : (line.words.length - 1) * 3.0);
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

  /// The space between two words; filled when both belong to the highlighted ayah
  /// (or the same weak ayah) so the wash runs unbroken along the line.
  Widget _gap(MWord a, MWord b, bool short, double rowH) {
    final key = widget.highlight;
    final same = a.surah == b.surah && a.ayah == b.ayah;
    final fill = key != null && same && '${a.surah}:${a.ayah}' == key;
    final box = Container(height: rowH, width: short ? (widget.page <= 2 ? 6 : 0) : null, color: fill ? context.sk.mushafGold.withValues(alpha: .22) : Colors.transparent);
    return short ? box : Expanded(child: box);
  }

  /// The glass capsule of the recitation over a line's [row] of words.
  Widget _capsule(MLine line, GlobalKey key, Widget row) {
    if (!_following) return row;
    final at = <int, int>{};
    for (final (n, w) in line.words.indexed) {
      final i = _followIndex[w];
      if (i != null) at.putIfAbsent(i, () => n * 2); // words are interleaved with gap fillers
    }
    return CustomPaint(foregroundPainter: FollowCapsulePainter(row: key, words: at, colors: FollowColors.of(context.sk), hidden: _hidden), child: row);
  }

  Widget _line(BuildContext context, PageLayout l, MLine line, double size, double rowH) {
    final t = context.sk;
    switch (line.kind) {
      case LineKind.empty:
        return const SizedBox.shrink();
      case LineKind.header:
        return SurahHeader(surah: line.surah, height: rowH - 4);
      case LineKind.basmala:
        return Center(child: Basmala(height: rowH * .78, color: t.ink));
      case LineKind.text:
        final fam = l.fontFamily ?? kUthmani;
        final words = <Widget>[];
        for (final w in line.words) {
          final key = '${w.surah}:${w.ayah}';
          final on = widget.highlight == key;
          final stop = w.isEnd && widget.stop == key;
          final mark = w.isEnd ? _marks[key] : null;
          final Widget glyph;
          if (w.isEnd && !l.isQcf) {
            glyph = AyahMarker(number: w.glyph, size: size, stop: stop, fill: mark);
          } else if (stop || mark != null) {
            // QCF end-of-ayah glyph drawn light on a coloured disc: green for the
            // reading-stop mark, the bookmark's colour for a bookmarked ayah.
            glyph = Container(
              padding: EdgeInsets.symmetric(horizontal: size * .06),
              decoration: BoxDecoration(color: stop ? Sk.stopGreen : mark, shape: BoxShape.circle),
              child: Text(w.glyph, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: fam, fontSize: size, height: 1.15, color: Colors.white)),
            );
          } else {
            final fi = _followIndex[w];
            final style = TextStyle(fontFamily: fam, fontSize: size, height: 1, color: _reciting ? _reciteInk(w, t) : (w.isEnd ? t.mushafGold : t.ink));
            glyph = fi == null || _reciting
                ? Text(w.glyph, textDirection: TextDirection.rtl, style: style)
                : FollowWordGlyph(glyph: w.glyph, index: fi, style: style, hidden: _hidden, colors: FollowColors.of(t));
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
                  final idx = best ~/ 2; // words are interleaved with gap fillers
                  final w = line.words[math.min(idx, line.words.length - 1)];
                  widget.onAyahLongPress!(Quran.I.at(w.surah, w.ayah));
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            // Reciting in writing rules each line, like a blank page to recite onto.
            decoration: _reciting ? BoxDecoration(border: Border(bottom: BorderSide(color: t.line.withValues(alpha: .8)))) : null,
            // A line a few pixels wider than the screen is scaled down instead of overflowing;
            // lines that fit keep the full width so spaceBetween still justifies them.
            child: LayoutBuilder(
              builder: (context, bc) {
                // Natural width of the words alone; a line that fits gets the full width
                // with flexible gaps (justified), one that does not is scaled down.
                var natural = 0.0;
                for (final w in line.words) {
                  natural += w.isEnd && !l.isQcf ? size * 1.05 : _measure(w.glyph, fam, size);
                }
                if (l.isShort) natural += (line.words.length - 1) * 6;
                Widget row(bool flex) => _capsule(line, rowKey, Row(
                      key: rowKey,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final (i, w) in words.indexed) ...[
                          if (i > 0) _gap(line.words[i - 1], line.words[i], l.isShort || !flex, rowH),
                          w,
                        ],
                      ],
                    ));
                if (!l.isShort && natural < bc.maxWidth - 1) return SizedBox(width: bc.maxWidth, child: row(true));
                return FittedBox(fit: BoxFit.scaleDown, child: row(false));
              },
            ),
          ),
        );
    }
  }
}

/// Ayah-end ornament (U+06DD in the Uthmanic Hafs font) with the number inside,
/// used by the offline layout and flowing-text mode. [stop] fills it green.
class AyahMarker extends StatelessWidget {
  const AyahMarker({super.key, required this.number, required this.size, this.stop = false, this.fill});
  final String number;
  final double size;
  final bool stop;

  /// Bookmark colour: the ornament sits on a disc of it (the stop mark wins).
  final Color? fill;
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
          if (stop || fill != null)
            Container(
              width: size * .8,
              height: size * .8,
              margin: EdgeInsets.only(top: size * .08),
              decoration: BoxDecoration(color: stop ? Sk.stopGreen : fill, shape: BoxShape.circle),
            ),
          Text('۝', style: TextStyle(fontFamily: kUthmani, fontSize: size * .9, color: stop ? Sk.stopGreen : (fill ?? t.mushafGold), height: 1)),
          Padding(
            padding: EdgeInsets.only(top: size * .08),
            child: Text(
              number,
              style: TextStyle(
                fontFamily: kSans,
                fontSize: size * (number.length > 2 ? .3 : .38),
                color: stop || fill != null ? Colors.white : t.ink,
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

/// Surah name banner (design «إطار اسم السورة»): a fixed 940×100 frame with mirrored
/// end ornaments and a capsule; the name is laid out as text inside the safe area
/// (19.2% in from each side, 12% top and bottom) and scaled down, never wrapped.
/// The Mushaf basmala (calligraphy, tinted to the text colour).
class Basmala extends StatelessWidget {
  const Basmala({super.key, required this.height, this.color});
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/basmala.png',
        height: height,
        fit: BoxFit.contain,
        color: color ?? context.sk.ink,
        colorBlendMode: BlendMode.srcIn,
        semanticLabel: tr('بسم الله الرحمن الرحيم'),
      );
}

class SurahHeader extends StatelessWidget {
  const SurahHeader({super.key, required this.surah, this.height});
  final int surah;

  /// Upper bound on the banner height; null lets it follow the available width.
  final double? height;

  static const _ratio = 940 / 100;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final s = Quran.I.surah(surah);
    final colors = dark ? _BannerColors.dark : _BannerColors.light;
    return LayoutBuilder(builder: (context, c) {
      var w = c.maxWidth.isFinite ? c.maxWidth : 366.0;
      if (height != null) w = math.min(w, height! * _ratio);
      final h = w / _ratio;
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            painter: _SurahBannerPainter(colors),
            child: Padding(
              padding: EdgeInsets.fromLTRB(w * .192, h * .12, w * .192, h * .12),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  // Calligraphic surah title from the Mushaf surah-names font: «006» is the
                  // name, «surah» the word سورة; laid out left-to-right so سورة sits on the right.
                  child: Text(
                    '${s.n.toString().padLeft(3, '0')}surah',
                    maxLines: 1,
                    softWrap: false,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontFamily: 'SuraNames', fontSize: w * .1, color: dark ? const Color(0xFFECEBE7) : t.ink, height: 1.2),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _BannerColors {
  const _BannerColors({required this.gold, required this.bg, required this.capsule});
  final Color gold, bg, capsule;
  static const dark = _BannerColors(gold: Color(0xFFC9A038), bg: Color(0xFF0D0B07), capsule: Color(0xFF090805));
  static const light = _BannerColors(gold: Color(0xFFA8842F), bg: Color(0xFFEFE8D6), capsule: Color(0xFFFBF9F4));
}

/// A direct port of assets/surah-banner-{dark,light}.svg (viewBox 0 0 940 100).
class _SurahBannerPainter extends CustomPainter {
  _SurahBannerPainter(this.c);
  final _BannerColors c;

  Paint _stroke(double w, [Color? color]) => Paint()
    ..color = color ?? c.gold
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// The upper half of one end ornament (`#half`).
  void _half(Canvas canvas) {
    canvas.drawPath(Path()..moveTo(10, 50)..cubicTo(30, 33, 54, 25, 82, 23), _stroke(2));
    canvas.drawPath(
        Path()
          ..moveTo(66, 35)
          ..cubicTo(70, 21, 86, 13, 101, 16)
          ..cubicTo(112, 18, 115, 30, 106, 33)
          ..cubicTo(99, 35, 96, 28, 101, 26),
        _stroke(1.8));
    canvas.drawPath(Path()..moveTo(52, 34)..cubicTo(48, 24, 38, 21, 33, 26)..cubicTo(29, 30, 34, 35, 38, 32), _stroke(1.5));
    canvas.drawPath(Path()..moveTo(84, 41)..cubicTo(94, 33, 108, 31, 120, 36), _stroke(1.5));
    canvas.drawPath(Path()..moveTo(112, 22)..cubicTo(118, 20, 124, 21, 128, 25), _stroke(1.4));
  }

  /// One end ornament (`#cap`): the half, its mirror, and the central medallions.
  void _cap(Canvas canvas) {
    _half(canvas);
    canvas
      ..save()
      ..translate(0, 100)
      ..scale(1, -1);
    _half(canvas);
    canvas.restore();
    final line = Paint()
      ..color = c.gold
      ..style = PaintingStyle.stroke;
    canvas
      ..drawCircle(const Offset(30, 50), 8, line..strokeWidth = 1.6)
      ..drawCircle(const Offset(66, 50), 15, line..strokeWidth = 2)
      ..drawCircle(const Offset(66, 50), 9, line..strokeWidth = 1.3);
    line.strokeWidth = 1.4;
    canvas
      ..drawPath(Path()..moveTo(43, 50)..lineTo(47.5, 45.5)..lineTo(52, 50)..lineTo(47.5, 54.5)..close(), line)
      ..drawPath(Path()..moveTo(82, 50)..cubicTo(92, 50, 110, 50, 127, 50), line)
      ..drawPath(Path()..moveTo(96, 50)..cubicTo(102, 43.5, 110, 43.5, 116, 50)..cubicTo(110, 56.5, 102, 56.5, 96, 50)..close(), line);
    final dot = Paint()..color = c.gold;
    canvas
      ..drawCircle(const Offset(30, 50), 3, dot)
      ..drawCircle(const Offset(66, 50), 3.6, dot);
  }

  @override
  void paint(Canvas canvas, Size s) {
    canvas
      ..save()
      ..scale(s.width / 940, s.height / 100);
    final outer = RRect.fromRectAndRadius(const Rect.fromLTWH(1.5, 1.5, 937, 97), const Radius.circular(5));
    canvas
      ..drawRRect(outer, Paint()..color = c.bg)
      ..drawRRect(outer, _stroke(2.5)..strokeCap = StrokeCap.butt)
      ..drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(6, 6, 928, 88), const Radius.circular(3)),
          _stroke(.8, c.gold.withValues(alpha: .45)));
    _cap(canvas);
    canvas
      ..save()
      ..translate(940, 0)
      ..scale(-1, 1);
    _cap(canvas);
    canvas.restore();
    final capsule = Path()
      ..moveTo(175, 9)
      ..lineTo(765, 9)
      ..cubicTo(800, 9, 812, 30, 812, 50)
      ..cubicTo(812, 70, 800, 91, 765, 91)
      ..lineTo(175, 91)
      ..cubicTo(140, 91, 128, 70, 128, 50)
      ..cubicTo(128, 30, 140, 9, 175, 9)
      ..close();
    canvas
      ..drawPath(capsule, Paint()..color = c.capsule)
      ..drawPath(capsule, _stroke(2.2)..strokeCap = StrokeCap.butt..strokeJoin = StrokeJoin.miter)
      ..restore();
  }

  @override
  bool shouldRepaint(_SurahBannerPainter o) => o.c != c;
}

/// Page number under the page: plain numerals, no frame.
class PageBadge extends StatelessWidget {
  const PageBadge({super.key, required this.page});
  final int page;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Container(
      height: 30,
      constraints: const BoxConstraints(minWidth: 44), // keeps a comfortable tap target
      alignment: Alignment.center,
      child: Text(ar(page), style: sans(14, w: FontWeight.w600, color: t.muted, height: 1)),
    );
  }
}
