import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/tr.dart';
import '../../state/app_state.dart' show prefs;
import '../../theme/tokens.dart';
import 'mushaf_overlay.dart' show GlassBox, glassInk, glassMuted, glassGold;

/// Freehand writing on the printed Mushaf pages (الكتابة بالقلم).
///
/// Strokes are kept per edition and page, in coordinates relative to the page box
/// (0–1 on both axes), so they stay on the same words whatever the screen size.
/// Each page is saved under its own `ink.<edition>.<page>` key in the preferences,
/// so the backup in «المزيد» carries the writing along with everything else.

enum InkTool { pen, marker, eraser }

class InkStroke {
  InkStroke(this.color, this.width, this.marker, this.pts);

  /// ARGB colour (the marker's transparency is applied when painting).
  final int color;

  /// Base width, as a fraction of the page width.
  final double width;
  final bool marker;

  /// x, y, pressure triples; x and y are 0–1 in the page box, pressure 0–1.
  final List<double> pts;

  int get length => pts.length ~/ 3;

  Map<String, Object> toJson() => {
        'c': color,
        'w': width,
        if (marker) 'm': 1,
        'p': [for (final v in pts) (v * 10000).round() / 10000],
      };

  factory InkStroke.fromJson(Map<String, dynamic> j) => InkStroke(
        j['c'] as int,
        (j['w'] as num).toDouble(),
        j['m'] == 1,
        [for (final v in j['p'] as List) (v as num).toDouble()],
      );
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

  /// Once a stylus has touched the page, only the stylus writes and fingers turn
  /// the pages again (as in note-taking apps on the iPad).
  bool stylusSeen = false;

  InkTool tool = InkTool.values[(prefs.getInt('inkTool') ?? 0).clamp(0, 2)];
  int penColor = prefs.getInt('inkPenColor') ?? penColors.first;
  int markerColor = prefs.getInt('inkMarkerColor') ?? markerColors.first;

  /// True while a finger draws: the pages must not scroll under it.
  bool get fingerDraws => active && !stylusSeen;

  int get color => tool == InkTool.marker ? markerColor : penColor;

  void setActive(bool on) {
    if (active == on) return;
    active = on;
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
  final Map<String, List<List<InkStroke>>> _undo = {};

  static String key(int edition, int page) => 'ink.$edition.$page';

  List<InkStroke> strokes(String k) => _pages.putIfAbsent(k, () {
        final s = prefs.getString(k);
        if (s == null) return [];
        try {
          return [for (final e in jsonDecode(s) as List) InkStroke.fromJson(e as Map<String, dynamic>)];
        } catch (_) {
          return [];
        }
      });

  bool canUndo(String k) => _undo[k]?.isNotEmpty ?? false;

  /// Remembers the page as it is, for «تراجع».
  void checkpoint(String k) {
    final u = _undo.putIfAbsent(k, () => []);
    u.add(List.of(strokes(k)));
    if (u.length > 60) u.removeAt(0);
  }

  void dropCheckpoint(String k) => _undo[k]?.removeLast();

  void add(String k, InkStroke s) {
    checkpoint(k);
    strokes(k).add(s);
    save(k);
  }

  /// Removes the strokes [hit] picks, without saving (the eraser saves on lift).
  bool erase(String k, bool Function(InkStroke) hit) {
    final list = strokes(k);
    final n = list.length;
    list.removeWhere(hit);
    if (list.length == n) return false;
    notifyListeners();
    return true;
  }

  void undo(String k) {
    final u = _undo[k];
    if (u == null || u.isEmpty) return;
    _pages[k] = u.removeLast();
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
    notifyListeners();
  }
}

/// The writing over one page. It only paints unless writing mode is on.
class InkLayer extends StatefulWidget {
  const InkLayer({super.key, required this.edition, required this.page});
  final int edition, page;

  @override
  State<InkLayer> createState() => _InkLayerState();
}

class _InkLayerState extends State<InkLayer> {
  final ink = PageInk.I;
  int? _pointer;
  List<double>? _live;
  bool _erased = false;
  final _tick = ValueNotifier(0);
  Size _size = Size.zero;

  String get _key => PageInk.key(widget.edition, widget.page);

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
  bool _erasing(PointerEvent e) => ink.tool == InkTool.eraser || e.kind == PointerDeviceKind.invertedStylus;

  void _down(PointerDownEvent e) {
    if (_pointer != null || !_takes(e) || _size.isEmpty) return;
    _pointer = e.pointer;
    if (_erasing(e)) {
      _erased = false;
      ink.checkpoint(_key);
      _eraseAt(e.localPosition);
    } else {
      _live = [];
      _addPoint(e);
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (_live == null) {
      _eraseAt(e.localPosition);
    } else {
      _addPoint(e);
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final live = _live;
    _live = null;
    if (live != null && live.isNotEmpty) {
      final marker = ink.tool == InkTool.marker;
      ink.add(_key, InkStroke(ink.color, marker ? 18 / 400 : 2.4 / 400, marker, live));
    } else if (_erased) {
      ink.save(_key);
    } else {
      ink.dropCheckpoint(_key); // nothing was erased
    }
    _tick.value++;
  }

  void _addPoint(PointerEvent e) {
    final live = _live!;
    final x = e.localPosition.dx / _size.width, y = e.localPosition.dy / _size.height;
    if (live.isNotEmpty) {
      final dx = (x - live[live.length - 3]) * _size.width, dy = (y - live[live.length - 2]) * _size.height;
      if (dx * dx + dy * dy < 1.5) return;
    }
    live.addAll([x, y, _pressure(e)]);
    _tick.value++;
  }

  void _eraseAt(Offset p) {
    final w = _size.width, h = _size.height;
    final hit = ink.erase(_key, (s) {
      final r = 12 + s.width * w / 2;
      for (var i = 0; i < s.pts.length; i += 3) {
        if ((Offset(s.pts[i] * w, s.pts[i + 1] * h) - p).distance < r) return true;
      }
      return false;
    });
    if (hit) {
      _erased = true;
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      _size = c.biggest;
      return ListenableBuilder(
        listenable: ink,
        builder: (context, _) {
          final strokes = ink.strokes(_key);
          final paint = Stack(fit: StackFit.expand, children: [
            if (strokes.isNotEmpty) RepaintBoundary(child: CustomPaint(painter: _InkPainter(strokes, strokes.length, ink))),
            CustomPaint(painter: _LivePainter(this)),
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
    });
  }
}

void _paintStroke(Canvas canvas, Size size, int color, double width, bool marker, List<double> pts) {
  final w = size.width, h = size.height;
  final n = pts.length ~/ 3;
  if (n == 0) return;
  final base = width * w;
  if (marker) {
    final p = Paint()
      ..color = Color(color).withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = base
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(pts[0] * w, pts[1] * h);
    if (n == 1) path.lineTo(pts[0] * w + .1, pts[1] * h);
    // Through the midpoints, so the line is smooth rather than a polyline.
    for (var i = 1; i < n - 1; i++) {
      final a = Offset(pts[i * 3] * w, pts[i * 3 + 1] * h), b = Offset(pts[i * 3 + 3] * w, pts[i * 3 + 4] * h);
      path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    }
    if (n > 1) path.lineTo(pts[(n - 1) * 3] * w, pts[(n - 1) * 3 + 1] * h);
    canvas.drawPath(path, p);
    return;
  }
  final p = Paint()
    ..color = Color(color)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  if (n == 1) {
    canvas.drawCircle(Offset(pts[0] * w, pts[1] * h), base * (.55 + .9 * pts[2]) / 2, p..style = PaintingStyle.fill);
    return;
  }
  // Segment by segment, so the width follows the pencil's pressure.
  for (var i = 0; i < n - 1; i++) {
    final j = i * 3;
    p.strokeWidth = base * (.55 + .9 * (pts[j + 2] + pts[j + 5]) / 2);
    canvas.drawLine(Offset(pts[j] * w, pts[j + 1] * h), Offset(pts[j + 3] * w, pts[j + 4] * h), p);
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes, this.count, Listenable repaint) : super(repaint: repaint);
  final List<InkStroke> strokes;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    // Markers first, so the pen's lines stay crisp on top of them.
    for (final s in strokes) {
      if (s.marker) _paintStroke(canvas, size, s.color, s.width, true, s.pts);
    }
    for (final s in strokes) {
      if (!s.marker) _paintStroke(canvas, size, s.color, s.width, false, s.pts);
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => true;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.s) : super(repaint: s._tick);
  final _InkLayerState s;

  @override
  void paint(Canvas canvas, Size size) {
    final live = s._live;
    if (live == null || live.isEmpty) return;
    final marker = s.ink.tool == InkTool.marker;
    _paintStroke(canvas, size, s.ink.color, marker ? 18 / 400 : 2.4 / 400, marker, live);
  }

  @override
  bool shouldRepaint(_LivePainter old) => true;
}

/// The floating tools while writing: done, pen, marker, eraser, colours, undo, clear.
class InkToolbar extends StatelessWidget {
  const InkToolbar({super.key, required this.edition, required this.page});
  final int edition, page;

  @override
  Widget build(BuildContext context) {
    final ink = PageInk.I;
    return ListenableBuilder(
      listenable: ink,
      builder: (context, _) {
        final k = PageInk.key(edition, page);
        final gold = glassGold(context);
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
                    width: 40,
                    height: 40,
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
        return GlassBox(
          radius: 26,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              btn(Icons.check_rounded, tr('تم'), () => ink.setActive(false)),
              _sep(context),
              btn(Icons.edit_rounded, tr('قلم'), () => ink.setTool(InkTool.pen), on: ink.tool == InkTool.pen),
              btn(Icons.border_color_rounded, tr('تظليل'), () => ink.setTool(InkTool.marker), on: ink.tool == InkTool.marker),
              btn(Icons.auto_fix_normal_rounded, tr('ممحاة'), () => ink.setTool(InkTool.eraser), on: ink.tool == InkTool.eraser),
              _sep(context),
              for (final c in colors) dot(c),
              _sep(context),
              btn(Icons.undo_rounded, tr('تراجع'), ink.canUndo(k) ? () => ink.undo(k) : null),
              btn(Icons.delete_outline_rounded, tr('مسح الصفحة'), ink.strokes(k).isEmpty ? null : () => _confirmClear(context, k)),
            ]),
          ),
        );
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
