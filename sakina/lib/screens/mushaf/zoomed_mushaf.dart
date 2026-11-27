import 'package:material_ui/material_ui.dart';

import '../../data/quran.dart';
import '../../services/mushaf_source.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import 'mushaf_page.dart';

typedef AyahTap = void Function(Ayah a);

/// Pinch-zoomed Mushaf: the pages one under the other in a vertical scroll, each
/// with its header row, its words reflowed at a large size (King Fahd glyphs when
/// downloaded, Uthmanic Hafs otherwise), the page number and a gold divider.
class ZoomedMushaf extends StatefulWidget {
  const ZoomedMushaf({
    super.key,
    required this.initialPage,
    required this.size,
    required this.header,
    required this.onPage,
    this.pinching = false,
    this.highlight,
    this.stop,
    this.onAyahLongPress,
  });
  final int initialPage;
  final double size;
  final bool pinching;
  final Widget Function(int page) header;
  final ValueChanged<int> onPage;
  final String? highlight, stop;
  final AyahTap? onAyahLongPress;

  @override
  State<ZoomedMushaf> createState() => _ZoomedMushafState();
}

class _ZoomedMushafState extends State<ZoomedMushaf> {
  final _center = UniqueKey();
  final Map<int, BuildContext> _live = {};
  int _reported = 0;

  @override
  void initState() {
    super.initState();
    _reported = widget.initialPage;
    MushafSource.I.prefetch(widget.initialPage);
  }

  // The current page is the last one whose top has scrolled above a third of the viewport.
  bool _onScroll(ScrollNotification n) {
    final viewport = context.findRenderObject() as RenderBox?;
    if (viewport == null) return false;
    final line = viewport.size.height / 3;
    int? best;
    double bestTop = -double.infinity;
    _live.forEach((p, c) {
      final box = c.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) return;
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top <= line && top > bestTop) {
        bestTop = top;
        best = p;
      }
    });
    if (best != null && best != _reported) {
      _reported = best!;
      widget.onPage(best!);
      MushafSource.I.prefetch(best!);
    }
    return false;
  }

  Widget _item(int p) => _ZoomPage(
        key: ValueKey(p),
        page: p,
        size: widget.size,
        header: widget.header(p),
        highlight: widget.highlight,
        stop: widget.stop,
        onAyahLongPress: widget.onAyahLongPress,
        register: (c) => c == null ? _live.remove(p) : _live[p] = c,
      );

  @override
  Widget build(BuildContext context) {
    final start = widget.initialPage;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        center: _center,
        physics: widget.pinching ? const NeverScrollableScrollPhysics() : null,
        slivers: [
          // Pages before the starting one, growing upwards.
          SliverList(delegate: SliverChildBuilderDelegate((_, i) => _item(start - 1 - i), childCount: start - 1)),
          SliverList(key: _center, delegate: SliverChildBuilderDelegate((_, i) => _item(start + i), childCount: 605 - start)),
        ],
      ),
    );
  }
}

class _ZoomPage extends StatefulWidget {
  const _ZoomPage({
    super.key,
    required this.page,
    required this.size,
    required this.header,
    required this.register,
    this.highlight,
    this.stop,
    this.onAyahLongPress,
  });
  final int page;
  final double size;
  final Widget header;
  final void Function(BuildContext?) register;
  final String? highlight, stop;
  final AyahTap? onAyahLongPress;

  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  late PageLayout layout = MushafSource.I.cached(widget.page) ?? MushafSource.I.page(widget.page);

  @override
  void initState() {
    super.initState();
    widget.register(context);
    if (!layout.isQcf) {
      MushafSource.I.load(widget.page).then((l) {
        if (l != null && mounted) setState(() => layout = l);
      });
    }
  }

  @override
  void dispose() {
    widget.register(null);
    super.dispose();
  }

  Widget _word(MWord w, PageLayout l, double size) {
    final t = context.sk;
    final key = '${w.surah}:${w.ayah}';
    final on = widget.highlight == key;
    final fam = l.fontFamily ?? kUthmani;
    Widget g;
    if (w.isEnd && !l.isQcf) {
      g = AyahMarker(number: w.glyph, size: size, stop: widget.stop == key);
    } else if (w.isEnd && widget.stop == key) {
      g = Container(
        padding: EdgeInsets.symmetric(horizontal: size * .06),
        decoration: const BoxDecoration(color: Sk.stopGreen, shape: BoxShape.circle),
        child: Text(w.glyph, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: fam, fontSize: size, height: 1.15, color: Colors.white)),
      );
    } else {
      g = Text(
        w.glyph,
        textDirection: TextDirection.rtl,
        style: TextStyle(fontFamily: fam, fontSize: size, height: l.isQcf ? 1.45 : 1.6, color: w.isEnd ? t.mushafGold : t.ink),
      );
    }
    return GestureDetector(
      onLongPress: widget.onAyahLongPress == null ? null : () => widget.onAyahLongPress!(Quran.I.at(w.surah, w.ayah)),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: size * (l.isQcf ? .06 : .12)),
        decoration: BoxDecoration(color: on ? t.mushafGold.withValues(alpha: .22) : null, borderRadius: BorderRadius.circular(6)),
        child: g,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final l = layout;
    final size = widget.size;
    final children = <Widget>[widget.header, const SizedBox(height: 6)];
    var run = <Widget>[];
    void flush() {
      if (run.isEmpty) return;
      children.add(Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        textDirection: TextDirection.rtl,
        runSpacing: 0,
        children: run,
      ));
      run = [];
    }

    for (final line in l.lines) {
      switch (line.kind) {
        case LineKind.empty:
          break;
        case LineKind.header:
          flush();
          children.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SurahHeader(surah: line.surah, height: (size * 1.5).clamp(40.0, 70.0)),
          ));
        case LineKind.basmala:
          flush();
          children.add(Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ', style: TextStyle(fontFamily: kUthmani, fontSize: size * .9, color: t.ink, height: 1.9)),
            ),
          ));
        case LineKind.text:
          for (final w in line.words) {
            run.add(_word(w, l, size));
          }
      }
    }
    flush();
    final p = widget.page;
    children.addAll([
      const SizedBox(height: 14),
      Align(
        alignment: p.isOdd ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: t.mushafGold, width: 1.4),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(ar(p), style: sans(15, w: FontWeight.w600, color: t.ink)),
        ),
      ),
      const SizedBox(height: 26),
      Container(
        height: 2,
        margin: const EdgeInsets.symmetric(horizontal: 30),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [t.mushafGold.withValues(alpha: 0), t.mushafGold.withValues(alpha: .8), t.mushafGold.withValues(alpha: 0)]),
        ),
      ),
      const SizedBox(height: 18),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
