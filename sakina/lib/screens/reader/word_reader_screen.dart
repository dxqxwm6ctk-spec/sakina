import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/quran.dart';
import '../../l10n/tr.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../mushaf/mushaf_page.dart' show AyahMarker;

/// Every word of the Mushaf in order (Uthmani spelling, waqf marks attached),
/// with the ayah it belongs to. Built once, on first use.
class _Words {
  _Words._() {
    for (final a in Quran.I.ayat) {
      ayahFirst.add(text.length);
      for (final w in a.text.split(' ')) {
        if (w.isEmpty) continue;
        text.add(w);
        ayah.add(a.id);
      }
    }
  }
  static _Words? _i;
  static _Words get I => _i ??= _Words._();

  final List<String> text = [];
  final List<int> ayah = []; // ayah id of each word
  final List<int> ayahFirst = []; // first word index of each ayah (by id - 1)

  int get length => text.length;
  int firstOf(int ayahId) => ayahFirst[ayahId - 1];
  int lastOf(int ayahId) => ayahId == 6236 ? length - 1 : ayahFirst[ayahId] - 1;
  int firstOfSurah(Surah s) => firstOf(s.start);
  int lastOfSurah(Surah s) => lastOf(s.end);
}

/// «كلمة كلمة»: the Quran shown one word at a time at a steady pace, so the
/// eye stays still and the reading flows. Speed in words a minute, with a
/// short rest at each ayah end; the place and the speed are remembered.
class WordReaderScreen extends StatefulWidget {
  const WordReaderScreen({super.key, this.startAyah});

  /// Ayah id to start from; the last place read when null.
  final int? startAyah;

  @override
  State<WordReaderScreen> createState() => _WordReaderScreenState();
}

class _WordReaderScreenState extends State<WordReaderScreen> {
  final _w = _Words.I;
  late int _i; // current word
  int _wpm = prefs.getInt('wr.wpm') ?? 200;
  bool _playing = false, _repeat = false, _focus = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final start = widget.startAyah;
    _i = start != null ? _w.firstOf(start) : (prefs.getInt('wr.pos') ?? 0).clamp(0, _w.length - 1);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WakelockPlus.disable().catchError((_) {});
    _save();
    super.dispose();
  }

  void _save() => prefs.setInt('wr.pos', _i);

  Ayah get _ayah => Quran.I.byId(_w.ayah[_i]);
  Surah get _surah => Quran.I.surah(_ayah.surah);
  bool get _ayahEnd => _i == _w.lastOf(_ayah.id);

  /// Time on the current word: longer words and ayah ends hold a little longer.
  Duration get _hold {
    final base = 60000 / _wpm;
    final letters = _w.text[_i].replaceAll(RegExp('[ً-ٰٟۖ-ۭـ]'), '').length;
    var f = 1.0 + math.max(0, letters - 5) * .08;
    if (_ayahEnd) f += 1.2;
    return Duration(milliseconds: (base * f).round());
  }

  void _play() {
    if (_i >= _w.length - 1 && !_repeat) _i = 0;
    setState(() => _playing = true);
    WakelockPlus.enable().catchError((_) {});
    _tick();
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _playing = false);
    WakelockPlus.disable().catchError((_) {});
    _save();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer(_hold, () {
      if (!mounted || !_playing) return;
      if (_repeat && _ayahEnd) {
        setState(() => _i = _w.firstOf(_ayah.id));
      } else if (_i >= _w.length - 1) {
        _pause();
        return;
      } else {
        setState(() => _i++);
      }
      if (_i % 20 == 0) _save();
      _tick();
    });
  }

  void _go(int i) {
    setState(() => _i = i.clamp(0, _w.length - 1));
    _save();
    if (_playing) _tick();
  }

  void _speed(int d) {
    setState(() => _wpm = (_wpm + d).clamp(60, 600));
    prefs.setInt('wr.wpm', _wpm);
  }

  /// Reading time for [words] words holding [ayahs] ayah ends (each rests a
  /// little longer, as [_hold] does).
  String _duration(int words, int ayahs) {
    final min = ((words + ayahs * 1.2) * 1.04 / _wpm).ceil();
    if (min < 60) return tr('{0} دقيقة', [ar(math.max(min, 1))]);
    return tr('{0} ساعة', ['${ar(min ~/ 60)}:${ar((min % 60).toString().padLeft(2, '0'))}']);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final a = _ayah, s = _surah;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(children: [
          // A soft gold glow behind the word.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: .7,
                    colors: [t.gold.withValues(alpha: t.dark ? .10 : .08), t.bg.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, pad.top + 6, 20, pad.bottom + 14),
            child: Column(children: [
              _fade(_header(t, a, s)),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // In focus mode a tap brings the controls back; otherwise it plays or pauses.
                  onTap: () => _focus ? setState(() => _focus = false) : (_playing ? _pause() : _play()),
                  child: _wordArea(t, a),
                ),
              ),
              _fade(_controls(t, a, s)),
            ]),
          ),
        ]),
      ),
    );
  }

  /// Focus mode hides everything but the word; a tap brings it back.
  Widget _fade(Widget child) => AnimatedOpacity(
        opacity: _focus ? 0 : 1,
        duration: const Duration(milliseconds: 250),
        child: IgnorePointer(ignoring: _focus, child: child),
      );

  Widget _header(Sk t, Ayah a, Surah s) {
    return Column(children: [
      Row(children: [
        _iconBtn(t, Icons.close_rounded, () => Navigator.of(context).maybePop()),
        const SizedBox(width: 6),
        Expanded(
          child: GestureDetector(
            onTap: _pickSurah,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(s.nameAr == s.name ? 'سورة ${s.nameAr}' : s.name, overflow: TextOverflow.ellipsis, style: amiri(24, color: t.gold))),
              const SizedBox(width: 6),
              Icon(Icons.expand_more_rounded, size: 20, color: t.gold),
            ]),
          ),
        ),
        _pill(t, Icons.repeat_rounded, tr('تكرار'), _repeat, () => setState(() => _repeat = !_repeat)),
        const SizedBox(width: 8),
        _pill(t, Icons.center_focus_strong_rounded, tr('تركيز'), _focus, () {
          setState(() => _focus = true);
          if (!_playing) _play();
        }),
      ]),
      const SizedBox(height: 14),
      GestureDetector(
        onTap: _pickAyah,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(tr('الجزء {0}', [ar(a.juz)]), style: sans(13, color: t.muted)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('۞', style: TextStyle(color: t.gold.withValues(alpha: .7), fontSize: 12))),
          Text(tr('الآية {0} من {1}', [ar(a.number), ar(s.verses)]), style: sans(15, w: FontWeight.w600, color: t.ink)),
          Icon(Icons.expand_more_rounded, size: 18, color: t.muted),
        ]),
      ),
    ]);
  }

  Widget _wordArea(Sk t, Ayah a) {
    final first = _w.firstOf(a.id), last = _w.lastOf(a.id);
    return Column(children: [
      const SizedBox(height: 18),
      _rule(t),
      Expanded(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                Text(_w.text[_i], style: TextStyle(fontFamily: kUthmani, fontSize: 72, height: 1.9, color: t.ink)),
                if (_ayahEnd) ...[
                  const SizedBox(width: 10),
                  AyahMarker(number: ar(a.number), size: 50),
                ],
              ]),
            ),
          ),
        ),
      ),
      // Where in the ayah: one dot per word.
      if (last - first < 40)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(alignment: WrapAlignment.center, spacing: 5, runSpacing: 5, children: [
            for (var k = first; k <= last; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: k == _i ? 14 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: k <= _i ? t.gold.withValues(alpha: k == _i ? 1 : .55) : t.line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ),
      _rule(t),
      const SizedBox(height: 10),
    ]);
  }

  Widget _rule(Sk t) => Row(children: [
        Expanded(child: Container(height: 1, decoration: BoxDecoration(gradient: LinearGradient(colors: [t.gold.withValues(alpha: 0), t.gold.withValues(alpha: .35)])))),
        Container(width: 2, height: 16, color: t.gold.withValues(alpha: .8)),
        Expanded(child: Container(height: 1, decoration: BoxDecoration(gradient: LinearGradient(colors: [t.gold.withValues(alpha: .35), t.gold.withValues(alpha: 0)])))),
      ]);

  Widget _controls(Sk t, Ayah a, Surah s) {
    final sFirst = _w.firstOfSurah(s), sLast = _w.lastOfSurah(s);
    final span = math.max(1, sLast - sFirst);
    return Column(children: [
      // Through the surah, word by word; the thumb names the ayah.
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 3,
          activeTrackColor: t.gold,
          inactiveTrackColor: t.line,
          thumbColor: t.gold,
          overlayColor: t.gold.withValues(alpha: .12),
          thumbShape: _AyahThumb(ar(a.number), t.dark ? Colors.black : Colors.white),
          showValueIndicator: ShowValueIndicator.never,
        ),
        child: Slider(
          value: (_i - sFirst).clamp(0, span).toDouble(),
          max: span.toDouble(),
          onChangeStart: (_) => _timer?.cancel(),
          onChanged: (v) => setState(() => _i = sFirst + v.round()),
          onChangeEnd: (_) => _go(_i),
        ),
      ),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround, crossAxisAlignment: CrossAxisAlignment.center, children: [
        _ctrl(t, Icons.skip_next_rounded, tr('بداية الآية'), () => _go(_i == _w.firstOf(a.id) && a.id > 1 ? _w.firstOf(a.id - 1) : _w.firstOf(a.id))),
        _ctrl(t, Icons.fast_forward_rounded, tr('١٠ كلمات'), () => _go(_i - 10)),
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            _playing ? _pause() : _play();
          },
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.dark ? const Color(0xFF151515) : t.card,
              border: Border.all(color: t.gold.withValues(alpha: .8), width: 1.6),
              boxShadow: [if (_playing) BoxShadow(color: t.gold.withValues(alpha: .25), blurRadius: 28)],
            ),
            child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 42, color: t.gold),
          ),
        ),
        _ctrl(t, Icons.fast_rewind_rounded, tr('١٠ كلمات'), () => _go(_i + 10)),
        _ctrl(t, Icons.skip_previous_rounded, tr('نهاية الآية'), () => _go(_ayahEnd && a.id < 6236 ? _w.lastOf(a.id + 1) : _w.lastOf(a.id))),
      ]),
      const SizedBox(height: 18),
      // Speed, words a minute.
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(color: t.dark ? const Color(0xFF111111) : t.soft, borderRadius: BorderRadius.circular(30), border: Border.all(color: t.line)),
        child: Row(children: [
          _round(t, Icons.remove_rounded, () => _speed(-20)),
          Expanded(
            child: Column(children: [
              Text(ar(_wpm), style: sans(22, w: FontWeight.w700, color: t.ink, height: 1.1)),
              Text(tr('كلمة في الدقيقة'), style: sans(11, color: t.muted)),
            ]),
          ),
          _round(t, Icons.add_rounded, () => _speed(20)),
        ]),
      ),
      const SizedBox(height: 14),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: tr('ختم السورة '), style: sans(13, color: t.muted)),
          TextSpan(text: _duration(sLast - _i + 1, s.end - a.id + 1), style: sans(13, w: FontWeight.w700, color: t.gold)),
          TextSpan(text: '   ۞   ', style: TextStyle(fontSize: 10, color: t.gold.withValues(alpha: .6))),
          TextSpan(text: tr('ختم القرآن '), style: sans(13, color: t.muted)),
          TextSpan(text: _duration(_w.length - _i, 6236 - a.id + 1), style: sans(13, w: FontWeight.w700, color: t.gold)),
        ]),
        textAlign: TextAlign.center,
      ),
    ]);
  }

  Widget _iconBtn(Sk t, IconData i, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.line)),
          child: Icon(i, size: 20, color: t.muted),
        ),
      );

  Widget _pill(Sk t, IconData i, String label, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? t.gold.withValues(alpha: .16) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? t.gold : t.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 16, color: on ? t.gold : t.muted),
            const SizedBox(width: 5),
            Text(label, style: sans(12, w: FontWeight.w600, color: on ? t.gold : t.muted)),
          ]),
        ),
      );

  Widget _ctrl(Sk t, IconData i, String label, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 62,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 26, color: t.ink.withValues(alpha: .85)),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, style: sans(11, color: t.muted)),
          ]),
        ),
      );

  Widget _round(Sk t, IconData i, VoidCallback onTap) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.gold.withValues(alpha: .6))),
          child: Icon(i, size: 20, color: t.gold),
        ),
      );

  // ------------------------------------------------------------ pickers

  void _pickSurah() {
    final t = context.sk;
    final cur = _surah.n;
    _pause();
    showModalBottomSheet(
      context: context,
      backgroundColor: t.bg,
      isScrollControlled: true,
      builder: (c) => SizedBox(
        height: MediaQuery.sizeOf(c).height * .7,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 36, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2))),
          Padding(padding: const EdgeInsets.all(14), child: Text(tr('اختر السورة'), style: amiri(20, color: t.ink))),
          Expanded(
            child: ListView.builder(
              controller: ScrollController(initialScrollOffset: math.max(0, (cur - 4) * 56.0)),
              itemExtent: 56,
              itemCount: 114,
              itemBuilder: (_, k) {
                final s = Quran.I.surah(k + 1);
                final on = s.n == cur;
                return ListTile(
                  onTap: () {
                    Navigator.pop(c);
                    _go(_w.firstOfSurah(s));
                  },
                  leading: SizedBox(width: 32, child: Text(ar(s.n), textAlign: TextAlign.center, style: sans(13, color: on ? t.gold : t.muted))),
                  title: Text(s.name, style: sans(16, w: on ? FontWeight.w700 : FontWeight.w500, color: on ? t.gold : t.ink)),
                  trailing: Text(tr('{0} آية', [ar(s.verses)]), style: sans(12, color: t.faint)),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }

  void _pickAyah() {
    final t = context.sk;
    final s = _surah, cur = _ayah.number;
    _pause();
    showModalBottomSheet(
      context: context,
      backgroundColor: t.bg,
      isScrollControlled: true,
      builder: (c) => SizedBox(
        height: MediaQuery.sizeOf(c).height * .55,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 36, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2))),
          Padding(padding: const EdgeInsets.all(14), child: Text(tr('اختر الآية'), style: amiri(20, color: t.ink))),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 6, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: s.verses,
              itemBuilder: (_, k) {
                final on = k + 1 == cur;
                return GestureDetector(
                  onTap: () {
                    Navigator.pop(c);
                    _go(_w.firstOf(s.start + k));
                  },
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? t.gold.withValues(alpha: .18) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: on ? t.gold : t.line),
                    ),
                    child: Text(ar(k + 1), style: sans(14, w: FontWeight.w600, color: on ? t.gold : t.ink)),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

/// Slider thumb: a gold pill with the ayah number.
class _AyahThumb extends SliderComponentShape {
  const _AyahThumb(this.label, this.ink);
  final String label;
  final Color ink;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(52, 30);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    final c = context.canvas;
    final tp = TextPainter(
      text: TextSpan(text: label, style: TextStyle(fontFamily: kSans, fontSize: 13, fontWeight: FontWeight.w700, color: ink)),
      textDirection: TextDirection.rtl,
    )..layout();
    final w = math.max(44.0, tp.width + 26);
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: w, height: 28), const Radius.circular(14));
    c.drawRRect(r.shift(const Offset(0, 2)), Paint()..color = Colors.black.withValues(alpha: .25)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    c.drawRRect(r, Paint()..color = sliderTheme.thumbColor ?? const Color(0xFFD4AF37));
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }
}
