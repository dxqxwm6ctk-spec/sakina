import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/quran.dart';
import '../../l10n/tr.dart';
import '../../services/handwriting_stub.dart' if (dart.library.ffi) '../../services/handwriting_io.dart';
import '../../services/mushaf_source.dart';
import '../../state/write_matcher.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import 'ink_layer.dart' show PageInk;
import 'mushaf_overlay.dart' show GlassBox, glassInk, glassMuted, glassGold;

export '../../state/write_matcher.dart' show WriteMark, WriteMatcher;

/// «التسميع بالكتابة»: the page's text fades, the reader writes the ayat from
/// memory with the pencil, and each word written turns into the printed word:
/// bright when right, red when wrong. The handwriting is read on the device and
/// is not kept; only this session's progress on each page is.
class WriteRecite extends ChangeNotifier {
  WriteRecite._() {
    PageInk.I.addListener(() {
      // Leaving writing mode (or the pages) ends the test too.
      if (on && !PageInk.I.active) stop();
    });
  }
  static final I = WriteRecite._();

  final _engine = HandwritingEngine();

  bool on = false;

  /// What the toolbar says while there is nothing to count yet (the model
  /// downloading, a reading that failed…); null shows the score.
  String? note;
  bool _noteIsError = false;
  bool get noteIsError => _noteIsError;

  /// The model is on the device and recognition works.
  bool ready = false;

  /// A reading is under way.
  bool busy = false;

  /// Starts the test (with writing mode, which takes the pencil's strokes).
  void start() {
    on = true;
    _pages.clear();
    PageInk.I.setActive(true);
    notifyListeners();
    _prepare();
  }

  void stop() {
    if (!on) return;
    on = false;
    _timer?.cancel();
    _pending.clear();
    _inFlight.clear();
    _pages.clear();
    note = null;
    if (PageInk.I.active) PageInk.I.setActive(false);
    notifyListeners();
  }

  Future<void> _prepare() async {
    if (ready) return;
    if (!_engine.supported) {
      _say(tr('التعرف على خط اليد متاح على iPhone وiPad وأندرويد فقط'), error: true);
      return;
    }
    _say(tr('جارٍ تجهيز التعرف على الخط العربي… (مرة واحدة)'));
    ready = await _engine.ensureModel();
    if (!on) return;
    _say(ready ? null : tr('تعذّر تنزيل نموذج الخط؛ تحقق من الاتصال وأعد المحاولة'), error: !ready);
  }

  void _say(String? s, {bool error = false}) {
    note = s;
    _noteIsError = error;
    notifyListeners();
  }

  // ------------------------------------------------------------------ the pages

  final Map<int, _PageWords> _pages = {};

  /// Called by the page as it builds: the words of [l] in reading order, and
  /// where each printed word sits among them.
  Map<MWord, int> register(int page, PageLayout l) {
    final had = _pages[page];
    if (had != null && identical(had.layout, l)) return had.index;
    final (words, index) = _wordsOf(page, l);
    // The same page in another font (the printed glyphs arrived): keep the progress.
    final m = had != null && had.matcher.words.length == words.length ? had.matcher : WriteMatcher(words);
    _pages[page] = _PageWords(l, index, m);
    return index;
  }

  WriteMatcher? matcher(int page) => _pages[page]?.matcher;

  static (List<WriteWord>, Map<MWord, int>) _wordsOf(int page, PageLayout l) {
    final onPage = <int, int>{};
    for (final line in l.lines) {
      for (final w in line.words) {
        if (w.isEnd) continue;
        final id = Quran.I.at(w.surah, w.ayah).id;
        onPage[id] = (onPage[id] ?? 0) + 1;
      }
    }
    final seen = <int, int>{};
    final words = <WriteWord>[];
    final index = Map<MWord, int>.identity();
    for (final line in l.lines) {
      for (final w in line.words) {
        if (w.isEnd) continue;
        final a = Quran.I.at(w.surah, w.ayah);
        final parts = a.text.split(' ').where((x) => x.isNotEmpty).toList();
        final plain = a.plain.split(' ').where((x) => x.isNotEmpty).toList();
        final n = math.max(parts.length, 1);
        // An ayah carried over from the previous page shows only its last words here.
        final offset = a.page < page ? math.max(0, n - (onPage[a.id] ?? 0)) : 0;
        final g = offset + (seen[a.id] ?? 0);
        seen[a.id] = (seen[a.id] ?? 0) + 1;
        final uth = g < parts.length ? parts[g] : (l.isQcf ? '' : w.glyph);
        final pi = plain.isEmpty ? -1 : (g * plain.length / n).round().clamp(0, plain.length - 1);
        index[w] = words.length;
        words.add(WriteWord(uth, pi < 0 ? '' : plain[pi]));
      }
    }
    return (words, index);
  }

  // ------------------------------------------------------------ the handwriting

  /// Strokes written and not read yet (x, y, ms per point, in the page's
  /// writing layer), and the page they are on.
  final List<List<(double, double, int)>> _pending = [], _inFlight = [];
  int? _pendingPage;
  Timer? _timer;

  /// Strokes to paint over [page] until they are read.
  Iterable<List<(double, double, int)>> strokesOn(int page) => _pendingPage == page ? [..._inFlight, ..._pending] : const [];

  /// The pause after the last stroke before the writing is read.
  static const pause = Duration(milliseconds: 900);

  void addStroke(int page, List<(double, double, int)> pts) {
    if (!on || pts.isEmpty) return;
    if (_pendingPage != page) {
      _pending.clear();
      _pendingPage = page;
    }
    _pending.add(pts);
    _timer?.cancel();
    _timer = Timer(pause, _read);
    notifyListeners();
  }

  /// A new stroke began: hold the reading until it is finished.
  void penDown() => _timer?.cancel();

  Future<void> _read() async {
    final page = _pendingPage;
    final m = page == null ? null : matcher(page);
    if (busy || _pending.isEmpty || page == null || m == null) return;
    if (!ready) {
      _pending.clear();
      notifyListeners();
      _prepare();
      return;
    }
    busy = true;
    _inFlight.addAll(_pending);
    _pending.clear();
    // The words just before help the recogniser read the next ones.
    final before = [for (var i = math.max(0, m.cursor - 3); i < m.cursor; i++) m.words[i].plainNorm].join(' ');
    final readings = await _engine.recognize(
      List.of(_inFlight),
      preContext: before.length > 20 ? before.substring(before.length - 20) : before,
    );
    busy = false;
    _inFlight.clear();
    if (!on) return;
    if (_pendingPage == page) {
      final got = m.apply(readings);
      if (got.isEmpty) {
        _say(tr('لم أتمكن من قراءة الكتابة؛ اكتبها بوضوح أكبر'), error: true);
      } else {
        note = null;
        got.containsValue(WriteMark.wrong) ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
      }
    }
    notifyListeners();
    // Written while this was being read.
    if (_pending.isNotEmpty && !(_timer?.isActive ?? false)) _read();
  }

  // ---------------------------------------------------------------- the toolbar

  void hint(int page) {
    matcher(page)?.hint();
    note = null;
    notifyListeners();
  }

  void undo(int page) {
    matcher(page)?.undo();
    notifyListeners();
  }

  void restart(int page) {
    matcher(page)?.reset();
    _pending.clear();
    note = null;
    notifyListeners();
  }
}

class _PageWords {
  _PageWords(this.layout, this.index, this.matcher);
  final PageLayout layout;
  final Map<MWord, int> index;
  final WriteMatcher matcher;
}

/// Paints the handwriting waiting to be read, in the page's ink.
class WriteRecitePainter extends CustomPainter {
  WriteRecitePainter(this.page, this.color, this.width) : super(repaint: WriteRecite.I);
  final int page;
  final Color color;

  /// Measured while painting, once the page is laid out.
  final double Function() width;

  @override
  void paint(Canvas canvas, Size size) {
    final width = this.width();
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in WriteRecite.I.strokesOn(page)) {
      if (s.length == 1) {
        canvas.drawCircle(Offset(s[0].$1, s[0].$2), width / 2, Paint()..color = color);
        continue;
      }
      final path = Path()..moveTo(s[0].$1, s[0].$2);
      for (var i = 1; i < s.length - 1; i++) {
        final a = s[i], b = s[i + 1];
        path.quadraticBezierTo(a.$1, a.$2, (a.$1 + b.$1) / 2, (a.$2 + b.$2) / 2);
      }
      path.lineTo(s.last.$1, s.last.$2);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(WriteRecitePainter old) => true;
}

/// The floating tools while reciting in writing: done, the score, a hint,
/// undo and start the page again.
class WriteReciteToolbar extends StatelessWidget {
  const WriteReciteToolbar({super.key, required this.page});
  final int page;

  @override
  Widget build(BuildContext context) {
    final r = WriteRecite.I;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        final m = r.matcher(page);
        final gold = glassGold(context);
        final screen = MediaQuery.sizeOf(context).width;
        final bw = screen < 340 ? 32.0 : (screen < 400 ? 36.0 : 40.0);
        Widget btn(IconData icon, String label, VoidCallback? onTap) => Tooltip(
          message: label,
          child: Semantics(
            button: true,
            label: label,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: SizedBox(
                width: bw,
                height: bw,
                child: Icon(icon, size: 22, color: onTap == null ? glassMuted(context).withValues(alpha: .5) : glassInk(context)),
              ),
            ),
          ),
        );
        final Widget status;
        if (r.note != null) {
          status = Text(
            r.note!,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: sans(12.5, color: r.noteIsError ? const Color(0xFFE5675F) : glassMuted(context)),
          );
        } else if (m == null) {
          status = const SizedBox.shrink();
        } else if (m.done) {
          status = Text(
            tr('أتممت الصفحة · {0} صحيحة · {1} خطأ', [ar(m.right), ar(m.wrong)]),
            style: sans(13, w: FontWeight.w600, color: gold),
          );
        } else {
          status = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (r.busy) ...[
                SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: gold)),
                const SizedBox(width: 6),
              ],
              Icon(Icons.check_rounded, size: 16, color: glassInk(context)),
              Text(
                ar(m.right),
                style: sans(14, w: FontWeight.w600, color: glassInk(context)),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.close_rounded, size: 16, color: Color(0xFFE5675F)),
              Text(
                ar(m.wrong),
                style: sans(14, w: FontWeight.w600, color: const Color(0xFFE5675F)),
              ),
              const SizedBox(width: 10),
              Text('${ar(m.cursor)}/${ar(m.words.length)}', style: sans(12, color: glassMuted(context))),
            ],
          );
        }
        return GlassBox(
          radius: 26,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              btn(Icons.check_rounded, tr('تم'), r.stop),
              _sep(context),
              ConstrainedBox(
                constraints: BoxConstraints(minWidth: 90, maxWidth: math.max(120, screen - 24 - 12 - bw * 4 - 30)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Center(widthFactor: 1, child: status),
                ),
              ),
              _sep(context),
              btn(Icons.lightbulb_outline_rounded, tr('تلميح: أظهر الكلمة التالية'), m == null || m.done ? null : () => r.hint(page)),
              btn(Icons.undo_rounded, tr('تراجع'), m != null && m.canUndo ? () => r.undo(page) : null),
              btn(Icons.restart_alt_rounded, tr('إعادة الصفحة'), m != null && m.cursor > 0 ? () => r.restart(page) : null),
            ],
          ),
        );
      },
    );
  }

  Widget _sep(BuildContext context) =>
      Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 4), color: glassMuted(context).withValues(alpha: .35));
}
