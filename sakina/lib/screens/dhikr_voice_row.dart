import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/tr.dart';
import '../services/dhikr_listen.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';

const _red = Color(0xFFE5675F);

/// «عدّ بالصوت» in the tasbeeh: say the dhikr aloud and each full pass counts,
/// understood by the speech model, not by tapping.
class DhikrVoiceRow extends StatefulWidget {
  const DhikrVoiceRow({super.key, required this.dhikr, required this.name, required this.onPass});

  /// The dhikr's text, as said; [name] is how it is shown.
  final String dhikr, name;

  /// One pass heard: count it as a tap.
  final VoidCallback onPass;

  @override
  State<DhikrVoiceRow> createState() => _DhikrVoiceRowState();
}

class _DhikrVoiceRowState extends State<DhikrVoiceRow> {
  final _l = DhikrListen.I;

  @override
  void didUpdateWidget(DhikrVoiceRow old) {
    super.didUpdateWidget(old);
    if (old.dhikr != widget.dhikr && _l.active) _l.setDhikr(widget.dhikr);
  }

  @override
  void dispose() {
    _l.stop();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_l.active) return _l.stop();
    // The model is downloaded once (82 MB): ask before the first time.
    if (!await _l.modelReady && mounted) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('عدّ الذكر بالصوت')),
          content: Text(tr('يحتاج أول مرة إلى تحميل نموذج فهم الكلام (٨٢ ميغابايت)، ثم يعمل على جهازك دون إنترنت ولا يُرسل صوتك إلى أي مكان.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('تحميل'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    HapticFeedback.mediumImpact();
    await _l.start(widget.dhikr, (n) {
      for (var i = 0; i < n; i++) {
        widget.onPass();
      }
    });
    if (_l.error != null && mounted) {
      toast(context, _l.error == 'mic' ? tr('اسمح لمصحف يقين باستخدام الميكروفون من الإعدادات.') : tr('تعذّر تحميل نموذج فهم الكلام. تحقق من الاتصال وأعد المحاولة.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_l.supported) return const SizedBox.shrink();
    final t = context.sk;
    return ListenableBuilder(
      listenable: _l,
      builder: (context, _) {
        final on = _l.active;
        final dl = _l.downloadProgress;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            onTap: dl == null ? _toggle : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: on ? t.gold.withValues(alpha: .1) : null,
                border: Border.all(color: on ? t.gold.withValues(alpha: .55) : t.line),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(children: [
                // The microphone, its glow following the voice.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: on ? _red : t.soft,
                    shape: BoxShape.circle,
                    boxShadow: on ? [BoxShadow(color: _red.withValues(alpha: .25 + .5 * _l.level), blurRadius: 6 + 22 * _l.level)] : null,
                  ),
                  child: Icon(on ? Icons.stop_rounded : Icons.mic_rounded, color: on ? Colors.white : t.gold, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      dl != null
                          ? tr('يُحمَّل نموذج فهم الكلام… {0}٪', [ar((dl * 100).round())])
                          : on
                              ? tr('يستمع… قل «{0}»', [widget.name])
                              : tr('عدّ بالصوت'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sans(15, w: FontWeight.w600, color: t.ink),
                    ),
                    const SizedBox(height: 2),
                    if (dl != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: LinearProgressIndicator(value: dl, color: t.gold, backgroundColor: t.line, minHeight: 3),
                      )
                    else
                      Text(
                        on
                            ? (_l.heard.isEmpty ? tr('كل مرة تتمّ فيها الذكر تُعدّ وحدها') : tr('سمعت: {0}', [_l.heard]))
                            : tr('قل الذكر بصوتك فيفهمه ويعدّه، على جهازك'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(12, color: t.muted),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}
