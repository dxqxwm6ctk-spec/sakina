import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../data/quran.dart';
import '../../state/tasmee_matcher.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../l10n/tr.dart';

enum HideMode { full, firstWord, none }

/// «التسميع بالصوت» (screen 20): recite from memory; words appear as they are
/// recognised and mistakes are flagged with what was heard.
class TasmeeScreen extends StatefulWidget {
  const TasmeeScreen({super.key, required this.ayat, required this.title});
  final List<Ayah> ayat;
  final String title;
  @override
  State<TasmeeScreen> createState() => _TasmeeScreenState();
}

class _TasmeeScreenState extends State<TasmeeScreen> {
  late final TasmeeMatcher m = TasmeeMatcher(widget.ayat);
  final stt = SpeechToText();
  bool available = false, wantListening = false, listening = false;
  String? status;
  (TWord, String)? lastWrong;
  HideMode hide = HideMode.full;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      available = await stt.initialize(
        onStatus: (s) {
          if (mounted) setState(() => listening = s == 'listening');
          // Engines stop after a pause; keep listening until the user taps stop.
          if ((s == 'done' || s == 'notListening') && wantListening && !m.done) {
            Future.delayed(const Duration(milliseconds: 250), _listen);
          }
        },
        onError: (e) {
          if (mounted && e.permanent) setState(() => status = tr('تعذّر الوصول إلى الميكروفون أو خدمة التعرف على الكلام'));
        },
      );
    } catch (_) {
      available = false;
    }
    if (mounted) setState(() => status = available ? null : tr('التعرف على الكلام غير متاح على هذا الجهاز'));
  }

  Future<void> _listen() async {
    if (!available || stt.isListening) return;
    final locales = await stt.locales();
    final arabic = locales.where((l) => l.localeId.toLowerCase().startsWith('ar')).toList();
    final id = arabic.where((l) => l.localeId.contains('SA')).firstOrNull?.localeId ?? arabic.firstOrNull?.localeId ?? 'ar-SA';
    await stt.listen(
      onResult: _onResult,
      listenOptions: SpeechListenOptions(
        localeId: id,
        partialResults: true,
        listenMode: ListenMode.dictation,
        cancelOnError: false,
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 6),
      ),
    );
  }

  void _onResult(SpeechRecognitionResult r) {
    final w = m.apply(r.recognizedWords, isFinal: r.finalResult);
    if (w != null && r.finalResult) {
      lastWrong = w;
      HapticFeedback.heavyImpact();
    }
    if (m.done) {
      wantListening = false;
      stt.stop();
    }
    setState(() {});
  }

  Future<void> _toggle() async {
    if (wantListening) {
      wantListening = false;
      await stt.stop();
    } else {
      wantListening = true;
      await _listen();
    }
    setState(() {});
  }

  @override
  void dispose() {
    wantListening = false;
    stt.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final hideLabel = switch (hide) { HideMode.full => tr('كامل'), HideMode.firstWord => tr('جزئي'), HideMode.none => tr('بلا') };

    final spans = <InlineSpan>[];
    Ayah? cur;
    for (final w in m.words) {
      final isFirst = cur == null || w.ayah.id != cur.id;
      if (cur != null && isFirst) spans.add(TextSpan(text: ' ﴿${ar(cur.number)}﴾ ', style: TextStyle(color: t.gold)));
      if (!isFirst) spans.add(const TextSpan(text: ' '));
      cur = w.ayah;
      final visible = w.state != WordState.hidden || hide == HideMode.none || (hide == HideMode.firstWord && isFirst);
      if (w.state == WordState.wrong) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: t.errBg, borderRadius: BorderRadius.circular(6)),
            child: Text(w.text, style: quranText(22, color: t.errInk, height: 1.6)),
          ),
        ));
      } else if (visible) {
        spans.add(TextSpan(text: w.text, style: TextStyle(color: w.state == WordState.hinted ? t.gold : t.ink)));
      } else {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: 10.0 + w.text.length * 5,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(7)),
          ),
        ));
      }
    }
    if (cur != null) spans.add(TextSpan(text: ' ﴿${ar(cur.number)}﴾', style: TextStyle(color: t.gold)));

    final wrong = lastWrong;
    final alert = wrong == null
        ? null
        : wrong.$2.isEmpty
            ? tr('تنبيه في الآية {0}: تجاوزت «{1}»', [ar(wrong.$1.ayah.number), wrong.$1.text])
            : tr('تنبيه في الآية {0}: قرأت «{1}» والصواب «{2}»', [ar(wrong.$1.ayah.number), wrong.$2, wrong.$1.text]);

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 34),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              GestureDetector(onTap: () => Navigator.maybePop(context), child: Text(tr('إنهاء'), style: sans(13, color: t.accent))),
              Expanded(child: Text(widget.title, textAlign: TextAlign.center, style: sans(13, w: FontWeight.w600, color: t.ink))),
              GestureDetector(
                onTap: () => setState(() => hide = HideMode.values[(hide.index + 1) % 3]),
                child: Text(tr('إخفاء: {0}', [hideLabel]), style: sans(13, color: t.faint)),
              ),
            ]),
            const SizedBox(height: 18),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Text.rich(TextSpan(children: spans), textAlign: TextAlign.center, style: quranText(22, color: t.ink, height: 2.3)),
                ),
              ),
            ),
            if (m.done)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  m.mistakes == 0 ? tr('أحسنت! سمّعت المقطع دون أخطاء') : tr('انتهى التسميع · {0}', [arCount(m.mistakes, tr('خطأ واحد'), tr('خطآن'), tr('أخطاء'), tr('خطأً'))]),
                  textAlign: TextAlign.center,
                  style: amiri(20, color: t.accent),
                ),
              ),
            if (alert != null)
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: t.errInk, shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(alert, style: sans(13, color: t.body2, height: 1.7))),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                GestureDetector(onTap: () => setState(m.hint), child: Text(tr('تلميح'), style: sans(13, color: t.muted))),
                const Spacer(),
                GestureDetector(
                  onTap: available ? _toggle : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 84,
                    height: 84,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: listening ? t.hl : t.soft, shape: BoxShape.circle),
                    child: Container(
                      width: 64,
                      height: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: available ? t.accent : t.line, shape: BoxShape.circle),
                      child: wantListening
                          ? Container(width: 18, height: 18, decoration: BoxDecoration(color: t.onAccent, borderRadius: BorderRadius.circular(3)))
                          : Container(width: 14, height: 24, decoration: BoxDecoration(color: t.onAccent, borderRadius: BorderRadius.circular(7))),
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() {
                    m.reset();
                    lastWrong = null;
                  }),
                  child: Text(tr('إعادة'), style: sans(13, color: t.muted)),
                ),
              ]),
            ),
            const SizedBox(height: 4),
            Text(
              status ?? (wantListening ? tr('يستمع… اقرأ من حفظك') : tr('اضغط الميكروفون وابدأ القراءة')),
              textAlign: TextAlign.center,
              style: sans(12, color: status != null ? t.errInk : t.faint),
            ),
          ]),
        ),
      ),
    );
  }
}
