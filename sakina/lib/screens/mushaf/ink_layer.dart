import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/tr.dart';
import '../../services/mushaf_source.dart' show MLine;
import '../../state/app_state.dart' show prefs;
import '../../theme/tokens.dart';
import 'mushaf_overlay.dart' show GlassBox, glassInk, glassMuted, glassGold;
import 'write_recite.dart';

/// Freehand writing on the printed Mushaf pages (الكتابة بالقلم).
///
/// The writing is anchored to the words, not to the screen. Each point is kept as
/// a position among the page's text lines (which line, or how far between two) and,
/// along each of the two nearest lines, a position among the edges of its words. When
/// the page is laid out differently (the iPad turned, another screen size, larger
/// gaps between the words) the points are placed again from where the words now are,
/// so a word underlined or circled stays underlined or circled.
///
/// Each page is saved under its own `ink.<edition>.<page>` key in the preferences,
/// so the backup in «المزيد» carries the writing along with everything else.

enum InkTool { pen, marker, eraser }

class InkStroke {
  InkStroke(this.color, this.width, this.marker, this.pts, {this.band = false});

  /// Format of [pts]; strokes in another format are skipped when read.
  static const version = 3;

  /// ARGB colour (the marker's transparency is applied when painting).
  final int color;

  /// Base width, in line heights (so it grows and shrinks with the text).
  final double width;
  final bool marker;

  /// A tidied highlight over whole words: square ends that stop at the words'
  /// edges, where a freehand stroke's round ends would spill onto the next word.
  final bool band;

  /// v, u0, u1, pressure for each point: see [InkGeom].
  final List<double> pts;

  int get length => pts.length ~/ 4;

  Map<String, Object> toJson() => {
        'v': version,
        'c': color,
        'w': width,
        if (marker) 'm': 1,
        if (band) 'b': 1,
        'p': [for (final v in pts) (v * 1000).round() / 1000],
      };

  factory InkStroke.fromJson(Map<String, dynamic> j) => InkStroke(
        j['c'] as int,
        (j['w'] as num).toDouble(),
        j['m'] == 1,
        [for (final v in j['p'] as List) (v as num).toDouble()],
        band: j['b'] == 1,
      );
}

/// Widths in line heights.
const kPenWidth = .055, kMarkerWidth = .5;

/// v as a position among sorted [e]dges: 3.5 is half-way between the 4th and 5th
/// edge; beyond the first or last it counts [unit]s past it.
double _toIndex(List<double> e, double v, double unit) {
  final n = e.length;
  if (v <= e.first) return (v - e.first) / unit;
  if (v >= e.last) return (n - 1) + (v - e.last) / unit;
  var i = 0;
  while (i < n - 2 && e[i + 1] <= v) {
    i++;
  }
  final span = e[i + 1] - e[i];
  return i + (span <= 0 ? 0 : (v - e[i]) / span);
}

double _fromIndex(List<double> e, double i, double unit) {
  final n = e.length;
  if (i <= 0) return e.first + i * unit;
  if (i >= n - 1) return e.last + (i - (n - 1)) * unit;
  final k = i.floor();
  return e[k] + (i - k) * (e[k + 1] - e[k]);
}

/// One text line as laid out now: the top and bottom of its words, and their
/// left and right edges, sorted from left to right.
class InkRow {
  InkRow(this.top, this.bottom, this.edges, [this.words = const []]);
  final double top, bottom;
  final List<double> edges;

  /// The words with their ayah ("surah:ayah"), when the line says which.
  final List<InkWord> words;

  /// The word under x (a few points of slack), if any.
  InkWord? wordAt(double x) {
    for (final w in words) {
      if (x >= w.left - 3 && x <= w.right + 3) return w;
    }
    return null;
  }

  double get height => math.max(bottom - top, 1);

  /// x as a position among the word edges (see [_toIndex]), in line heights
  /// beyond the outer words.
  double xToU(double x) => _toIndex(edges, x, height);
  double uToX(double u) => _fromIndex(edges, u, height);
}

class InkWord {
  const InkWord(this.left, this.right, this.ayah);
  final double left, right;
  final String? ayah;
}

/// Where the page's words are now, in the writing layer's coordinates.
///
/// A point is kept as v, u0, u1. v places it among the tops and bottoms of the
/// lines' words (2.5 is half-way down the second line's words, 3.5 half-way
/// down the gap below them). u0 and u1 place it among the word edges of the line
/// it is on, or of the lines above and below it when it is between two, so a
/// stroke running from one line to the next stays smooth.
class InkGeom {
  InkGeom(this.rows) : assert(rows.isNotEmpty), _ys = [for (final r in rows) ...[r.top, r.bottom]];
  final List<InkRow> rows;
  final List<double> _ys;

  /// The text line height, for stroke widths and the eraser.
  double get unit {
    final h = [for (final r in rows) r.height]..sort();
    return h[h.length ~/ 2];
  }

  /// Reads the lines' word positions from their render boxes ([lines] are the
  /// keys of the lines' rows of words, in reading order). Null before layout.
  static InkGeom? measure(List<GlobalKey> lines, RenderBox to) {
    if (!to.attached || !to.hasSize) return null;
    final rows = <InkRow>[];
    for (final k in lines) {
      final flex = k.currentContext?.findRenderObject();
      if (flex is! RenderFlex || !flex.attached || !flex.hasSize) continue;
      Offset map(RenderBox b, Offset o) => to.globalToLocal(b.localToGlobal(o));
      final top = map(flex, Offset.zero).dy, bottom = map(flex, Offset(0, flex.size.height)).dy;
      final edges = <double>[];
      final words = <InkWord>[];
      // The Mushaf keys each row by its line, which knows each word's ayah.
      final line = k is GlobalObjectKey && k.value is MLine ? k.value as MLine : null;
      // The row's children alternate word, gap, word, gap…
      var child = flex.firstChild;
      var i = 0;
      while (child != null) {
        if (i.isEven && child.hasSize && child.size.width > 0) {
          final a = map(child, Offset.zero).dx, b = map(child, Offset(child.size.width, 0)).dx;
          edges..add(math.min(a, b))..add(math.max(a, b));
          final w = line != null && i ~/ 2 < line.words.length ? line.words[i ~/ 2] : null;
          words.add(InkWord(math.min(a, b), math.max(a, b), w == null ? null : '${w.surah}:${w.ayah}'));
        }
        child = flex.childAfter(child);
        i++;
      }
      if (edges.length < 2 || bottom <= top) continue;
      edges.sort();
      rows.add(InkRow(top, bottom, edges, words));
    }
    if (rows.isEmpty) return null;
    rows.sort((a, b) => a.top.compareTo(b.top));
    // Lines never overlap; a rounding overlap would make the edges go backwards.
    for (var i = 1; i < rows.length; i++) {
      if (rows[i].top < rows[i - 1].bottom) {
        rows[i] = InkRow(rows[i - 1].bottom, math.max(rows[i].bottom, rows[i - 1].bottom + 1), rows[i].edges, rows[i].words);
      }
    }
    return InkGeom(rows);
  }

  double _unitAt(double v) => (v < 0 ? rows.first : rows.last).height;

  /// The lines a point at [v] is placed from, and how far it is from the first
  /// towards the second (0 on or above the first line's words).
  (int, int, double) _lines(double v) {
    final n = rows.length;
    final k = (v / 2).floor().clamp(0, n - 1);
    final k1 = math.min(k + 1, n - 1);
    final f = k1 == k ? 0.0 : (v - 2 * k - 1).clamp(0.0, 1.0);
    return (k, k1, f);
  }

  List<double> encode(Offset p) {
    final v = _toIndex(_ys, p.dy, _unitAt(p.dy - _ys.first));
    final (k, k1, _) = _lines(v);
    return [v, rows[k].xToU(p.dx), rows[k1].xToU(p.dx)];
  }

  Offset decode(double v, double u0, double u1) {
    final (k, k1, f) = _lines(v);
    final x0 = rows[k].uToX(u0), x1 = rows[k1].uToX(u1);
    return Offset(x0 + (x1 - x0) * f, _fromIndex(_ys, v, _unitAt(v)));
  }

  /// A stroke's points (x, y, pressure) on the page as laid out now.
  List<double> place(InkStroke s) {
    final out = <double>[];
    for (var i = 0; i + 3 < s.pts.length; i += 4) {
      final o = decode(s.pts[i], s.pts[i + 1], s.pts[i + 2]);
      out.addAll([o.dx, o.dy, s.pts[i + 3]]);
    }
    return out;
  }
}

/// The writing over one page. It only paints unless writing mode is on.
class InkLayer extends StatefulWidget {
  const InkLayer({super.key, required this.edition, required this.page, required this.lines});
  final int edition, page;

  /// Keys of the page's rows of words, from [MushafPage].
  final List<GlobalKey> lines;

  @override
  State<InkLayer> createState() => _InkLayerState();
}

class _InkLayerState extends State<InkLayer> {
  final ink = PageInk.I;
  int? _pointer;
  List<double>? _live; // anchored v, u0, u1, p
  List<double>? _livePx; // x, y, p on screen, for painting while drawing
  List<int>? _liveT; // each point's time (ms), for the handwriting recogniser
  bool _erased = false;
  InkGeom? _g; // the layout the current touch is measured against
  final _tick = ValueNotifier(0);

  String get _key => PageInk.key(widget.edition, widget.page);

  /// The words' positions now (called while painting and on touch down).
  InkGeom? geom() {
    final box = context.findRenderObject();
    return box is RenderBox ? InkGeom.measure(widget.lines, box) : null;
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  bool _takes(PointerEvent e) {
    final stylus = e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;
    if (stylus) ink.sawStylus();
    // With a stylus in use, fingers are left to turn the pages.
    return stylus || !ink.stylusSeen;
  }

  double _pressure(PointerEvent e) {
    if (e.kind != PointerDeviceKind.stylus || e.pressureMax <= e.pressureMin) return .5;
    return ((e.pressure - e.pressureMin) / (e.pressureMax - e.pressureMin)).clamp(0.0, 1.0);
  }

  // The back of the pencil (or the eraser button) erases, whatever the tool.
  // While reciting in writing the pencil only writes.
  bool _erasing(PointerEvent e) =>
      !WriteRecite.I.on && (ink.tool == InkTool.eraser || e.kind == PointerDeviceKind.invertedStylus);

  // ------------------------------------------------- two fingers while writing
  //
  // When a finger writes, the page holds still under it. Two fingers then move
  // the page instead: swiped sideways they turn it, up or down they scroll a page
  // taller than the screen (landscape). The stroke the first finger began is dropped.

  final Map<int, Offset> _fingers = {};
  Offset? _panStart, _panLast;

  bool get _panning => _panStart != null;

  Offset get _centroid => _fingers.values.reduce((a, b) => a + b) / _fingers.length.toDouble();

  void _startPan() {
    if (_pointer != null) {
      if (_live == null && _erased) ink.save(_key);
      _pointer = null;
      _live = _livePx = null;
      _liveT = null;
      _tick.value++;
    }
    _panStart = _panLast = _centroid;
  }

  void _panMove() {
    final c = _centroid, dy = c.dy - _panLast!.dy;
    _panLast = c;
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos != null && pos.axis == Axis.vertical && dy != 0) {
      pos.jumpTo((pos.pixels - dy).clamp(pos.minScrollExtent, pos.maxScrollExtent));
    }
  }

  void _endPan() {
    final d = _panLast! - _panStart!;
    _panStart = _panLast = null;
    if (d.dx.abs() > 60 && d.dx.abs() > d.dy.abs() * 1.2) {
      HapticFeedback.selectionClick();
      // In the right-to-left Mushaf, a rightward swipe turns forward.
      ink.onTurn?.call(d.dx > 0 ? 1 : -1);
    }
  }

  bool _finger(PointerEvent e) => e.kind == PointerDeviceKind.touch && !ink.stylusSeen;

  void _down(PointerDownEvent e) {
    if (_finger(e)) {
      _fingers[e.pointer] = e.position;
      if (_fingers.length == 2 && !_panning) _startPan();
      if (_panning) return;
    }
    if (_pointer != null || !_takes(e)) return;
    final g = geom();
    if (g == null) return; // the page is not laid out yet: nothing to anchor to
    _g = g;
    _pointer = e.pointer;
    if (_erasing(e)) {
      _erased = false;
      _eraseAt(e.localPosition);
    } else {
      _live = [];
      _livePx = [];
      _liveT = [];
      if (WriteRecite.I.on) WriteRecite.I.penDown();
      _addPoint(e);
    }
  }

  void _move(PointerMoveEvent e) {
    if (_fingers.containsKey(e.pointer)) {
      _fingers[e.pointer] = e.position;
      if (_panning) return _panMove();
    }
    if (e.pointer != _pointer) return;
    if (_live == null) {
      _eraseAt(e.localPosition);
    } else {
      _addPoint(e);
    }
  }

  void _up(PointerEvent e) {
    _fingers.remove(e.pointer);
    if (_panning) {
      // The page moves once both fingers are lifted; one left down does not write.
      if (_fingers.isEmpty) _endPan();
      return;
    }
    if (e.pointer != _pointer) return;
    _pointer = null;
    final live = _live;
    _live = null;
    final px = _livePx;
    _livePx = null;
    final times = _liveT;
    _liveT = null;
    if (WriteRecite.I.on) {
      // The handwriting waits to be read; it is never kept on the page.
      if (px != null && times != null && px.isNotEmpty) {
        WriteRecite.I.addStroke(widget.page, [for (var i = 0; i < times.length; i++) (px[i * 3], px[i * 3 + 1], times[i])]);
      }
      _tick.value++;
      return;
    }
    if (live != null && live.isNotEmpty) {
      final marker = ink.tool == InkTool.marker;
      final smart = marker ? _smartMarker(px!) : null;
      if (smart != null) {
        ink.addAll(_key, smart);
      } else {
        ink.add(_key, InkStroke(ink.color, marker ? kMarkerWidth : kPenWidth, marker, live));
      }
    } else if (_erased) {
      ink.save(_key);
    }
    _tick.value++;
  }

  void _addPoint(PointerEvent e) {
    final px = _livePx!, pos = e.localPosition;
    if (px.isNotEmpty) {
      final dx = pos.dx - px[px.length - 3], dy = pos.dy - px[px.length - 2];
      if (dx * dx + dy * dy < 1.5) return;
    }
    final p = _pressure(e);
    px.addAll([pos.dx, pos.dy, p]);
    _liveT?.add(e.timeStamp.inMilliseconds);
    _live!..addAll(_g!.encode(pos))..add(p);
    _tick.value++;
  }

  // ----------------------------------------------------------- smart highlighter

  /// A straight band along line [row] from x [a] to [b], as one marker stroke.
  InkStroke _band(InkRow row, double a, double b) {
    final g = _g!, y = (row.top + row.bottom) / 2;
    return InkStroke(ink.markerColor, kMarkerWidth, true, [...g.encode(Offset(a, y)), .5, ...g.encode(Offset(b, y)), .5], band: true);
  }

  /// The highlighter tidies itself: a tap on a word highlights its whole ayah,
  /// and a stroke along one line becomes a straight band covering the words it
  /// touched. Anything else (a circle, a stroke over two lines) stays as drawn.
  List<InkStroke>? _smartMarker(List<double> px) {
    final g = _g;
    if (g == null || px.isEmpty) return null;
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (var i = 0; i < px.length; i += 3) {
      minX = math.min(minX, px[i]);
      maxX = math.max(maxX, px[i]);
      minY = math.min(minY, px[i + 1]);
      maxY = math.max(maxY, px[i + 1]);
    }
    InkRow? rowAt(double y) {
      for (final r in g.rows) {
        final pad = r.height * .35;
        if (y >= r.top - pad && y <= r.bottom + pad) return r;
      }
      return null;
    }

    // A tap: the whole ayah of the word under it, line by line.
    if (maxX - minX < 8 && maxY - minY < 8) {
      final row = rowAt(px[1]);
      final hit = row?.wordAt(px[0]);
      if (hit == null || hit.ayah == null) return null;
      HapticFeedback.selectionClick();
      return [
        for (final r in g.rows)
          if (r.words.any((w) => w.ayah == hit.ayah))
            _band(
              r,
              r.words.where((w) => w.ayah == hit.ayah).map((w) => w.left).reduce(math.min),
              r.words.where((w) => w.ayah == hit.ayah).map((w) => w.right).reduce(math.max),
            ),
      ];
    }

    // Along one line: straight, from the start of the first word touched to the end of the last.
    final row = rowAt(minY);
    if (row == null || rowAt(maxY) != row || maxY - minY > row.height * .6) return null;
    if (maxX - minX < 12 || maxX - minX < (maxY - minY) * 2) return null;
    final a = row.wordAt(minX)?.left ?? minX, b = row.wordAt(maxX)?.right ?? maxX;
    return [_band(row, a, b)];
  }

  void _eraseAt(Offset p) {
    final g = _g!;
    final hit = ink.erase(_key, before: _erased ? null : () => ink.checkpoint(_key), (s) {
      final r = 12 + s.width * g.unit / 2;
      final pts = g.place(s);
      for (var i = 0; i < pts.length; i += 3) {
        if ((Offset(pts[i], pts[i + 1]) - p).distance < r) return true;
      }
      return false;
    });
    if (hit) {
      _erased = true;
      HapticFeedback.selectionClick();
    }
  }

  /// The handwriting's width while reciting in writing: a pen a little bolder
  /// than the page's own, so it reads well over the faded words.
  double _reciteWidth() => kPenWidth * 1.3 * ((_g ?? geom())?.unit ?? 30);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ink, WriteRecite.I]),
      builder: (context, _) {
        final reciting = WriteRecite.I.on;
        // Reciting in writing shows a clean page: the saved writing waits underneath.
        final strokes = !reciting && (ink.visible || ink.active) ? ink.strokes(_key) : const <InkStroke>[];
        final paint = Stack(fit: StackFit.expand, children: [
          if (strokes.isNotEmpty) RepaintBoundary(child: CustomPaint(painter: _InkPainter(this, strokes, ink))),
          if (reciting) CustomPaint(painter: WriteRecitePainter(widget.page, context.sk.ink, _reciteWidth)),
          CustomPaint(painter: _LivePainter(this, reciting ? context.sk.ink : null)),
        ]);
        if (!ink.active) return IgnorePointer(child: paint);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: paint,
        );
      },
    );
  }
}

/// Paints one stroke from its on-screen points (x, y, pressure) and width in pixels.
void _paintStroke(Canvas canvas, int color, double base, bool marker, List<double> pts, {bool band = false}) {
  final n = pts.length ~/ 3;
  if (n == 0) return;
  if (marker) {
    final p = Paint()
      ..color = Color(color).withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = base
      ..strokeCap = band ? StrokeCap.butt : StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(pts[0], pts[1]);
    if (n == 1) path.lineTo(pts[0] + .1, pts[1]);
    // Through the midpoints, so the line is smooth rather than a polyline.
    for (var i = 1; i < n - 1; i++) {
      final a = Offset(pts[i * 3], pts[i * 3 + 1]), b = Offset(pts[i * 3 + 3], pts[i * 3 + 4]);
      path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    }
    if (n > 1) path.lineTo(pts[(n - 1) * 3], pts[(n - 1) * 3 + 1]);
    canvas.drawPath(path, p);
    return;
  }
  final p = Paint()
    ..color = Color(color)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  if (n == 1) {
    canvas.drawCircle(Offset(pts[0], pts[1]), base * (.55 + .9 * pts[2]) / 2, p..style = PaintingStyle.fill);
    return;
  }
  // Segment by segment, so the width follows the pencil's pressure.
  for (var i = 0; i < n - 1; i++) {
    final j = i * 3;
    p.strokeWidth = base * (.55 + .9 * (pts[j + 2] + pts[j + 5]) / 2);
    canvas.drawLine(Offset(pts[j], pts[j + 1]), Offset(pts[j + 3], pts[j + 4]), p);
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.layer, this.strokes, Listenable repaint) : super(repaint: repaint);
  final _InkLayerState layer;
  final List<InkStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    // Measured while painting, after the lines are laid out: a turned iPad or a
    // new page size places the writing on the words where they are now.
    final g = layer.geom();
    if (g == null) return;
    // Markers first, so the pen's lines stay crisp on top of them.
    for (final marker in [true, false]) {
      for (final s in strokes) {
        if (s.marker == marker) _paintStroke(canvas, s.color, s.width * g.unit, marker, g.place(s), band: s.band);
      }
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => true;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.s, this.recite) : super(repaint: s._tick);
  final _InkLayerState s;

  /// The handwriting's colour while reciting in writing (a plain pen in the page's ink).
  final Color? recite;

  @override
  void paint(Canvas canvas, Size size) {
    final px = s._livePx, g = s._g;
    if (px == null || px.isEmpty || g == null) return;
    if (recite != null) {
      _paintStroke(canvas, recite!.toARGB32(), s._reciteWidth(), false, [for (var i = 0; i < px.length; i += 3) ...[px[i], px[i + 1], .5]]);
      return;
    }
    final marker = s.ink.tool == InkTool.marker;
    _paintStroke(canvas, s.ink.color, (marker ? kMarkerWidth : kPenWidth) * g.unit, marker, px);
  }

  @override
  bool shouldRepaint(_LivePainter old) => true;
}

/// The writing itself and the pen's state (on/off, tool, colour).
class PageInk extends ChangeNotifier {
  PageInk._();
  static final I = PageInk._();

  static const penColors = [0xFF1F4E9C, 0xFFB03A2E, 0xFF2E7D4F, 0xFF8A6D1F];
  static const markerColors = [0xFFF2C230, 0xFF6CCB8F, 0xFFF08A9B, 0xFF7DB9E8];

  // ------------------------------------------------------------------ pen state

  /// Writing mode: the page takes the strokes instead of turning or opening ayat.
  bool active = false;

  /// The writing is shown on the pages (hidden: a clean page to read; nothing is
  /// deleted). Writing mode always shows it.
  bool visible = prefs.getBool('inkVisible') ?? true;

  void setVisible(bool on) {
    visible = on;
    prefs.setBool('inkVisible', on);
    notifyListeners();
  }

  /// Once a stylus has touched the page, only the stylus writes and fingers turn
  /// the pages again (as in note-taking apps on the iPad).
  bool stylusSeen = false;

  InkTool tool = InkTool.values[(prefs.getInt('inkTool') ?? 0).clamp(0, 2)];
  int penColor = prefs.getInt('inkPenColor') ?? penColors.first;
  int markerColor = prefs.getInt('inkMarkerColor') ?? markerColors.first;

  /// Turns the Mushaf by a page (+1 forward), set by the Mushaf screen: a
  /// two-finger swipe while a finger writes.
  void Function(int delta)? onTurn;

  /// True while a finger draws: the pages must not scroll under it.
  bool get fingerDraws => active && !stylusSeen;

  int get color => tool == InkTool.marker ? markerColor : penColor;

  void setActive(bool on) {
    if (active == on) return;
    active = on;
    if (on && !visible) {
      visible = true;
      prefs.setBool('inkVisible', true);
    }
    notifyListeners();
  }

  void sawStylus() {
    if (stylusSeen) return;
    stylusSeen = true;
    notifyListeners();
  }

  void setTool(InkTool t) {
    tool = t;
    prefs.setInt('inkTool', t.index);
    notifyListeners();
  }

  void setColor(int c) {
    if (tool == InkTool.marker) {
      markerColor = c;
      prefs.setInt('inkMarkerColor', c);
    } else {
      penColor = c;
      prefs.setInt('inkPenColor', c);
      if (tool == InkTool.eraser) tool = InkTool.pen;
    }
    notifyListeners();
  }

  // ------------------------------------------------------------------ strokes

  final Map<String, List<InkStroke>> _pages = {};
  final Map<String, List<List<InkStroke>>> _undo = {}, _redo = {};

  static String key(int edition, int page) => 'ink.$edition.$page';

  List<InkStroke> strokes(String k) => _pages.putIfAbsent(k, () {
        final s = prefs.getString(k);
        if (s == null) return [];
        try {
          return [
            for (final e in jsonDecode(s) as List)
              if ((e as Map<String, dynamic>)['v'] == InkStroke.version) InkStroke.fromJson(e),
          ];
        } catch (_) {
          return [];
        }
      });

  /// Pages of [edition] with writing on them, in order.
  List<int> pages(int edition) {
    final pre = 'ink.$edition.';
    return [
      for (final k in prefs.getKeys())
        if (k.startsWith(pre) && strokes(k).isNotEmpty) int.parse(k.substring(pre.length)),
    ]..sort();
  }

  bool canUndo(String k) => _undo[k]?.isNotEmpty ?? false;
  bool canRedo(String k) => _redo[k]?.isNotEmpty ?? false;

  /// Remembers the page as it is, for «تراجع»; a new change ends «إعادة».
  void checkpoint(String k) {
    final u = _undo.putIfAbsent(k, () => []);
    u.add(List.of(strokes(k)));
    if (u.length > 60) u.removeAt(0);
    _redo.remove(k);
  }

  void add(String k, InkStroke s) => addAll(k, [s]);

  /// Adds strokes as one change (one «تراجع» takes them all back).
  void addAll(String k, List<InkStroke> s) {
    if (s.isEmpty) return;
    checkpoint(k);
    strokes(k).addAll(s);
    save(k);
  }

  /// Removes the strokes [hit] picks, without saving (the eraser saves on lift).
  /// [before] runs just before the first removal of a touch, for its checkpoint.
  bool erase(String k, bool Function(InkStroke) hit, {VoidCallback? before}) {
    final list = strokes(k);
    if (!list.any(hit)) return false;
    before?.call();
    strokes(k).removeWhere(hit);
    notifyListeners();
    return true;
  }

  void undo(String k) {
    final u = _undo[k];
    if (u == null || u.isEmpty) return;
    _redo.putIfAbsent(k, () => []).add(List.of(strokes(k)));
    _pages[k] = u.removeLast();
    save(k);
  }

  void redo(String k) {
    final r = _redo[k];
    if (r == null || r.isEmpty) return;
    _undo.putIfAbsent(k, () => []).add(List.of(strokes(k)));
    _pages[k] = r.removeLast();
    save(k);
  }

  void clear(String k) {
    if (strokes(k).isEmpty) return;
    checkpoint(k);
    _pages[k] = [];
    save(k);
  }

  void save(String k) {
    final list = strokes(k);
    if (list.isEmpty) {
      prefs.remove(k);
    } else {
      prefs.setString(k, jsonEncode([for (final s in list) s.toJson()]));
    }
    notifyListeners();
  }

  /// After a backup is restored: read the pages again from the preferences.
  void reload() {
    _pages.clear();
    _undo.clear();
    _redo.clear();
    notifyListeners();
  }
}

/// The writing over one page. It only paints unless writing mode is on.

/// The floating tools while writing: done, pen, marker, eraser, colours, undo, redo, clear.
///
/// On a phone the four colours do not fit beside the tools: they fold into one dot
/// with the colour in use, which opens them in a row just above.
class InkToolbar extends StatefulWidget {
  const InkToolbar({super.key, required this.edition, required this.page});
  final int edition, page;

  /// Below this width the colours fold into one dot.
  static const compactBelow = 420.0;

  @override
  State<InkToolbar> createState() => _InkToolbarState();
}

class _InkToolbarState extends State<InkToolbar> {
  bool _colors = false; // the folded colours are open

  int get edition => widget.edition;
  int get page => widget.page;

  @override
  Widget build(BuildContext context) {
    final ink = PageInk.I;
    return ListenableBuilder(
      listenable: ink,
      builder: (context, _) {
        final k = PageInk.key(edition, page);
        final gold = glassGold(context);
        // Phones get slightly smaller buttons (the smallest, 320 pt wide, smaller
        // still), so the whole toolbar fits without scrolling.
        final screen = MediaQuery.sizeOf(context).width;
        final bw = screen < 340 ? 32.0 : (screen < 400 ? 36.0 : 40.0);
        Widget btn(IconData icon, String label, VoidCallback? onTap, {bool on = false}) => Tooltip(
              message: label,
              child: Semantics(
                button: true,
                selected: on,
                label: label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: Container(
                    width: bw,
                    height: bw,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? gold.withValues(alpha: .18) : null,
                    ),
                    child: Icon(icon, size: 22, color: onTap == null ? glassMuted(context).withValues(alpha: .5) : (on ? gold : glassInk(context))),
                  ),
                ),
              ),
            );
        final colors = ink.tool == InkTool.marker ? PageInk.markerColors : PageInk.penColors;
        final current = ink.tool == InkTool.eraser ? null : ink.color;
        Widget dot(int c) => Semantics(
              button: true,
              selected: c == current,
              label: tr('لون'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ink.setColor(c);
                  setState(() => _colors = false);
                },
                child: SizedBox(
                  width: 32,
                  height: 40,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: c == current ? 24 : 18,
                      height: c == current ? 24 : 18,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(color: c == current ? glassInk(context) : Colors.transparent, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
            );
        return LayoutBuilder(builder: (context, c) {
          final compact = c.maxWidth < InkToolbar.compactBelow;
          final shown = current ?? ink.penColor;
          final bar = GlassBox(
            radius: 26,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            // Scrolls only on the narrowest screens, rather than cutting tools off.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                btn(Icons.check_rounded, tr('تم'), () => ink.setActive(false)),
                _sep(context),
                btn(Icons.edit_rounded, tr('قلم'), () => ink.setTool(InkTool.pen), on: ink.tool == InkTool.pen),
                btn(Icons.border_color_rounded, tr('تظليل'), () => ink.setTool(InkTool.marker), on: ink.tool == InkTool.marker),
                btn(Icons.auto_fix_normal_rounded, tr('ممحاة'), () => ink.setTool(InkTool.eraser), on: ink.tool == InkTool.eraser),
                _sep(context),
                if (compact)
                  Tooltip(
                    message: tr('الألوان'),
                    child: Semantics(
                      button: true,
                      label: tr('الألوان'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _colors = !_colors),
                        child: SizedBox(
                          width: bw,
                          height: bw,
                          child: Center(
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Color(shown),
                                shape: BoxShape.circle,
                                border: Border.all(color: _colors ? glassGold(context) : glassInk(context).withValues(alpha: .25), width: 2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  for (final c in colors) dot(c),
                _sep(context),
                btn(Icons.undo_rounded, tr('تراجع'), ink.canUndo(k) ? () => ink.undo(k) : null),
                btn(Icons.redo_rounded, tr('إعادة'), ink.canRedo(k) ? () => ink.redo(k) : null),
                btn(Icons.delete_outline_rounded, tr('مسح الصفحة'), ink.strokes(k).isEmpty ? null : () => _confirmClear(context, k)),
              ]),
            ),
          );
          if (!compact || !_colors) return bar;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            GlassBox(
              radius: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [for (final c in colors) dot(c)]),
            ),
            const SizedBox(height: 8),
            bar,
          ]);
        });
      },
    );
  }

  Widget _sep(BuildContext context) =>
      Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 4), color: glassMuted(context).withValues(alpha: .35));

  Future<void> _confirmClear(BuildContext context, String k) async {
    final t = context.sk;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: t.bg,
        title: Text(tr('مسح كتابة هذه الصفحة؟'), style: amiri(20, color: t.ink)),
        content: Text(tr('يمكنك التراجع بعدها.'), style: sans(14, color: t.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'), style: sans(14, color: t.muted))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('مسح'), style: sans(14, color: t.errInk))),
        ],
      ),
    );
    if (ok == true) PageInk.I.clear(k);
  }
}
