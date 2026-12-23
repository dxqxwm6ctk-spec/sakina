import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/quran.dart';
import '../../l10n/tr.dart';
import '../../services/recitation_follow.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import 'mushaf_overlay.dart';
import 'mutashabih_sheet.dart';

const _green = Color(0xFF5FB37A);
const _red = Color(0xFFE5675F);

/// Opens the recitation dock on the page being read (listening starts from the mic).
void openRecitation(BuildContext context, {bool hidden = false}) {
  final app = context.read<AppState>();
  RecitationFollow.I.openDock(Quran.I.firstAyahOnPage(app.page), hidden: hidden);
}

/// Starts or stops listening from the page being read.
Future<void> toggleListening(BuildContext context) async {
  final f = RecitationFollow.I;
  if (f.active) return f.stop();
  HapticFeedback.mediumImpact();
  final app = context.read<AppState>();
  await f.start(Quran.I.firstAyahOnPage(app.page));
  if (f.error != null && context.mounted) {
    final msg = f.error == 'mic' ? tr('اسمح لسَكِينة باستخدام الميكروفون من الإعدادات.') : tr('تعذّر تحميل نموذج التلاوة. تحقق من الاتصال وأعد المحاولة.');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// «التسميع»: the recitation dock. A large microphone to start and stop
/// listening, the ayah reached and the mistakes so far, and the memorisation
/// tools: hide the ayat not yet recited, hold to peek at the page, a word or
/// the rest of the ayah as a hint, and the list of mistakes. The page turns
/// with the reader.
class RecitationDock extends StatefulWidget {
  const RecitationDock({super.key});
  @override
  State<RecitationDock> createState() => _RecitationDockState();
}

class _RecitationDockState extends State<RecitationDock> {
  int _lastPos = -1;
  Object? _lastDrift;
  Timer? _tick; // redraws the reading timer each second while listening

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _syncTick(bool listening) {
    if (listening && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!listening && _tick != null) {
      _tick!.cancel();
      _tick = null;
    }
  }



  @override
  Widget build(BuildContext context) {
    final f = context.watch<RecitationFollow>();
    _syncTick(f.open && f.active);
    if (!f.open) return const SizedBox.shrink();
    final ink = glassInk(context), gold = glassGold(context), muted = glassMuted(context);
    final cur = f.current;
    // Turn the page with the reader (while listening, or after a hint).
    if (cur != null && (f.active || f.pos != _lastPos)) {
      final app = context.read<AppState>();
      if (cur.ayah.page != app.page && _lastPos != -1) {
        WidgetsBinding.instance.addPostFrameCallback((_) => app.setPage(cur.ayah.page, record: true));
      }
    }
    _lastPos = f.pos;
    if (f.drift != null && !identical(f.drift, _lastDrift)) HapticFeedback.heavyImpact();
    _lastDrift = f.drift;
    final ayahWords = cur == null ? const <FollowWord>[] : f.wordsOf(cur.ayah.id);
    final mistakes = f.mistakes;
    final status = f.downloadProgress != null
        ? tr('يُحمَّل نموذج التلاوة… {0}٪', [ar((f.downloadProgress! * 100).round())])
        : cur == null
            ? tr('أحسنت، انتهى المقطع')
            : tr('{0} · الآية {1}', [Quran.I.surah(cur.ayah.surah).name, ar(cur.ayah.number)]);

    return GlassBox(
      radius: 30,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsetsDirectional.only(start: 4, end: 8),
              decoration: BoxDecoration(color: f.active ? _red : muted.withValues(alpha: .5), shape: BoxShape.circle),
            ),
            Expanded(child: Text(f.active || f.pos > 0 ? status : tr('التسميع · اضغط الميكروفون وابدأ القراءة'), maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(14, w: FontWeight.w600, color: ink))),
            // How long you have been reciting.
            if (f.active || f.readingTime > Duration.zero)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.timer_outlined, size: 15, color: f.active ? ink : muted),
                  const SizedBox(width: 3),
                  Text(
                    _clock(f.readingTime),
                    style: sans(13, w: FontWeight.w600, color: f.active ? ink : muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ]),
              ),
            if (mistakes > 0) Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: Text(tr('{0} أخطاء', [ar(mistakes)]), style: sans(13, w: FontWeight.w600, color: _red))),
            IconButton(
              tooltip: tr('إغلاق التسميع'),
              visualDensity: VisualDensity.compact,
              onPressed: f.closeDock,
              icon: Icon(Icons.close_rounded, color: muted, size: 22),
            ),
          ]),
          if (f.drift != null) _DriftBanner(f),
          if (f.downloadProgress != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
              child: LinearProgressIndicator(value: f.downloadProgress, color: gold, backgroundColor: ink.withValues(alpha: .1)),
            )
          // The words of the ayah, in the views whose page does not track them itself.
          else if (context.read<AppState>().readingMode != ReadingMode.pages && ayahWords.isNotEmpty && !f.hide && (f.active || f.pos > 0))
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
              child: Wrap(spacing: 6, runSpacing: 2, children: [
                for (final w in ayahWords)
                  Text(
                    w.text,
                    style: sans(18, w: identical(w, cur) ? FontWeight.w700 : FontWeight.w500, color: _wordColor(w, cur, gold, muted, ink)),
                  ),
              ]),
            ),
          Row(children: [
            _Mic(listening: f.active, loading: f.downloadProgress != null, onTap: () => toggleListening(context)),
            const Spacer(),
            // Memorisation tools, grouped like the reading controls.
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(26)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _Tool(
                  icon: f.hide ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                  label: f.hide ? tr('إظهار الآيات') : tr('إخفاء الآيات'),
                  on: f.hide,
                  onTap: () {
                    f.toggleHide();
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(f.hide ? tr('الآيات المخفية: مفعّل') : tr('الآيات المخفية: متوقف')), duration: const Duration(seconds: 1)));
                  },
                ),
                _Tool(icon: Icons.chevron_right_rounded, label: tr('تلميح بكلمة'), onTap: cur == null ? null : f.hintWord),
                _Tool(icon: Icons.keyboard_double_arrow_left_rounded, label: tr('تلميح بالآية'), onTap: cur == null ? null : f.hintAyah),
              ]),
            ),
            const SizedBox(width: 8),
            // Hold to see the page while the ayat are hidden.
            Tooltip(
              message: tr('اضغط مطولاً لرؤية الصفحة'),
              child: GestureDetector(
                onLongPressStart: (_) => f.setPeek(true),
                onLongPressEnd: (_) => f.setPeek(false),
                onTap: () {
                  if (!f.hide) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(tr('اضغط مطولاً لرؤية الصفحة')), duration: const Duration(seconds: 1)));
                },
                child: _circle(ink, f.peek ? gold : ink, Icons.auto_stories_rounded, f.peek),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => _mistakesSheet(context),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(22)),
                child: Text(tr('أخطاء'), style: sans(13, w: FontWeight.w600, color: mistakes > 0 ? _red : ink)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  // A missed word is not marked red while reciting: it keeps the plain text colour.
  Color _wordColor(FollowWord w, FollowWord? cur, Color gold, Color muted, Color ink) => switch (w.state) {
        WordState.read => _green,
        WordState.missed => ink,
        WordState.hinted => gold,
        WordState.pending => identical(w, cur) ? gold : muted,
      };

  Widget _circle(Color ink, Color fg, IconData i, bool on) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: on ? fg.withValues(alpha: .18) : ink.withValues(alpha: .06), shape: BoxShape.circle),
        child: Icon(i, size: 21, color: fg),
      );
}

/// The recitation row inside the overlay's panel, in place of the player:
/// the mic, the ayah reached with the timer and mistakes (tap for the list),
/// the memorisation tools and the hold-to-peek button.
class RecitationRow extends StatefulWidget {
  const RecitationRow({super.key});
  @override
  State<RecitationRow> createState() => _RecitationRowState();
}

class _RecitationRowState extends State<RecitationRow> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<RecitationFollow>();
    if (f.active && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!f.active && _tick != null) {
      _tick!.cancel();
      _tick = null;
    }
    final ink = glassInk(context), gold = glassGold(context), muted = glassMuted(context);
    final cur = f.current;
    final mistakes = f.mistakes;
    final title = f.downloadProgress != null
        ? tr('يُحمَّل النموذج… {0}٪', [ar((f.downloadProgress! * 100).round())])
        : cur == null
            ? tr('أحسنت، انتهى المقطع')
            : (f.active || f.pos > 0)
                ? tr('{0} · الآية {1}', [Quran.I.surah(cur.ayah.surah).name, ar(cur.ayah.number)])
                : tr('اضغط المايك وابدأ');
    return SizedBox(
      height: 66,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(children: [
          _Mic(listening: f.active, loading: f.downloadProgress != null, size: 54, onTap: () => toggleListening(context)),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => f.drift != null ? showDriftSheet(context, f.drifts) : _mistakesSheet(context),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                f.drift != null
                    ? Text(tr('تشابه: انتقلت إلى {0}', [ayahRef(f.drift!.said)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(14, w: FontWeight.w700, color: gold))
                    : Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(14, w: FontWeight.w600, color: ink)),
                if (f.active || f.readingTime > Duration.zero || mistakes > 0)
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '⏱ ${_clock(f.readingTime)}'),
                    if (mistakes > 0) TextSpan(text: '  ·  ${tr('{0} أخطاء', [ar(mistakes)])}', style: const TextStyle(color: _red, fontWeight: FontWeight.w600)),
                  ]),
                  maxLines: 1,
                  style: sans(12, color: muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _Tool(
                icon: f.hide ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                label: f.hide ? tr('إظهار الآيات') : tr('إخفاء الآيات'),
                on: f.hide,
                size: 34,
                onTap: f.toggleHide,
              ),
              _Tool(icon: Icons.chevron_right_rounded, label: tr('تلميح بكلمة'), size: 34, onTap: cur == null ? null : f.hintWord),
              _Tool(icon: Icons.keyboard_double_arrow_left_rounded, label: tr('تلميح بالآية'), size: 34, onTap: cur == null ? null : f.hintAyah),
            ]),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: tr('اضغط مطولاً لرؤية الصفحة'),
            child: GestureDetector(
              onLongPressStart: (_) => f.setPeek(true),
              onLongPressEnd: (_) => f.setPeek(false),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: f.peek ? gold.withValues(alpha: .2) : ink.withValues(alpha: .06), shape: BoxShape.circle),
                child: Icon(Icons.auto_stories_rounded, size: 19, color: f.peek ? gold : ink),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// «تشابه»: the reader went on with a similar ayah; tap to compare the two.
class _DriftBanner extends StatelessWidget {
  const _DriftBanner(this.f);
  final RecitationFollow f;
  @override
  Widget build(BuildContext context) {
    final gold = glassGold(context), muted = glassMuted(context);
    return GestureDetector(
      onTap: () => showDriftSheet(context, f.drifts),
      child: Container(
        margin: const EdgeInsets.fromLTRB(2, 2, 2, 8),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 4, 6),
        decoration: BoxDecoration(color: gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(16), border: Border.all(color: gold.withValues(alpha: .4))),
        child: Row(children: [
          Icon(Icons.compare_arrows_rounded, color: gold, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('تشابه: انتقلت إلى {0}', [ayahRef(f.drift!.said)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(13, w: FontWeight.w700, color: gold)),
              Text(tr('اضغط للمقارنة بين الآيتين'), style: sans(11, color: muted)),
            ]),
          ),
          IconButton(visualDensity: VisualDensity.compact, onPressed: f.dismissDrift, icon: Icon(Icons.close_rounded, size: 18, color: muted)),
        ]),
      ),
    );
  }
}

String _clock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return ar(h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}');
}

/// The microphone; while listening, a stop button with colours flowing round it.
class _Mic extends StatefulWidget {
  const _Mic({required this.listening, required this.loading, required this.onTap, this.size = 60});
  final bool listening, loading;
  final VoidCallback onTap;
  final double size;
  @override
  State<_Mic> createState() => _MicState();
}

class _MicState extends State<_Mic> with SingleTickerProviderStateMixin {
  static const _flow = [Color(0xFF6F7BFF), Color(0xFFB57BFF), Color(0xFF7FC4FF), Color(0xFF6F7BFF)];
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  bool get _flowing => widget.listening && !widget.loading;

  @override
  void initState() {
    super.initState();
    if (_flowing) _turn.repeat();
  }

  @override
  void didUpdateWidget(_Mic old) {
    super.didUpdateWidget(old);
    if (_flowing && !_turn.isAnimating) _turn.repeat();
    if (!_flowing && _turn.isAnimating) _turn.stop();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _Mic(:listening, :loading, :size, :onTap) = widget;
    final c = _flowing ? _flow.first : glassGold(context);
    return Semantics(
      button: true,
      label: listening ? tr('إيقاف الاستماع') : tr('ابدأ التسميع'),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: c.withValues(alpha: listening ? .55 : .25), blurRadius: listening ? 22 : 10)],
          ),
          child: loading
              ? Padding(padding: EdgeInsets.all(size * .3), child: const CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Stack(alignment: Alignment.center, children: [
                  if (_flowing)
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: RotationTransition(
                          turns: _turn,
                          child: const DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: _flow))),
                        ),
                      ),
                    ),
                  Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: size * .53),
                ]),
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.label, required this.onTap, this.on = false, this.size = 38});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool on;
  final double size;
  @override
  Widget build(BuildContext context) {
    final ink = glassInk(context), gold = glassGold(context);
    return Tooltip(
      message: label,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Container(
          width: size + 2,
          height: size,
          decoration: BoxDecoration(color: on ? gold.withValues(alpha: .2) : Colors.transparent, borderRadius: BorderRadius.circular(size / 2)),
          child: Icon(icon, size: size * .56, color: onTap == null ? ink.withValues(alpha: .3) : (on ? gold : ink)),
        ),
      ),
    );
  }
}

/// Mistakes of this session, ayah by ayah, with the missed words in red.
void _mistakesSheet(BuildContext context) {
  final t = context.sk;
  final f = RecitationFollow.I;
  final app = context.read<AppState>();
  final byAyah = <Ayah>{for (final w in f.words) if (w.state == WordState.missed) w.ayah};
  showModalBottomSheet(
    context: context,
    backgroundColor: t.bg,
    isScrollControlled: true,
    builder: (c) => SizedBox(
      height: MediaQuery.sizeOf(c).height * .6,
      child: Directionality(
        textDirection: L10n.dir,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 10),
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Text(tr('أخطاء التسميع'), style: amiri(22, color: t.ink)),
          ),
          if (f.drifts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.pop(c);
                  showDriftSheet(context, f.drifts);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: t.gold.withValues(alpha: .12), borderRadius: BorderRadius.circular(16), border: Border.all(color: t.gold.withValues(alpha: .4))),
                  child: Row(children: [
                    Icon(Icons.compare_arrows_rounded, color: t.gold, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(tr('آيات متشابهة انتقلت إليها: {0}', [ar(f.drifts.length)]), style: sans(14, w: FontWeight.w600, color: t.ink))),
                    Icon(Icons.chevron_right_rounded, color: t.muted),
                  ]),
                ),
              ),
            ),
          Expanded(
            child: byAyah.isEmpty
                ? Center(child: Text(tr('لا أخطاء حتى الآن، بارك الله فيك'), style: sans(14, color: t.muted)))
                : ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), children: [
                    for (final a in byAyah)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.pop(c);
                          app.setPage(a.page, record: true);
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.line)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text(tr('{0} · الآية {1}', [Quran.I.surah(a.surah).name, ar(a.number)]), style: sans(12, w: FontWeight.w600, color: t.muted)),
                            const SizedBox(height: 6),
                            Directionality(
                              textDirection: TextDirection.rtl,
                              child: Wrap(spacing: 6, runSpacing: 2, children: [
                                for (final w in f.wordsOf(a.id))
                                  Text(w.text, style: sans(18, w: w.state == WordState.missed ? FontWeight.w700 : FontWeight.w400, color: w.state == WordState.missed ? _red : t.ink)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                  ]),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.paddingOf(c).bottom),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: t.ink, side: BorderSide(color: t.line), shape: const StadiumBorder()),
              onPressed: () {
                Navigator.pop(c);
                f.restart(Quran.I.firstAyahOnPage(app.page));
              },
              icon: const Icon(Icons.restart_alt_rounded),
              label: Text(tr('ابدأ من جديد من هذه الصفحة')),
            ),
          ),
        ]),
      ),
    ),
  );
}
