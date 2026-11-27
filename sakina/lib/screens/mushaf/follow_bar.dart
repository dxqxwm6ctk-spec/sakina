import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/quran.dart';
import '../../l10n/tr.dart';
import '../../services/recitation_follow.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import 'mushaf_overlay.dart';

const _green = Color(0xFF5FB37A);
const _red = Color(0xFFE5675F);

/// Starts following the recitation from the page being read.
Future<void> startFollow(BuildContext context) async {
  final app = context.read<AppState>();
  final f = RecitationFollow.I;
  await f.start(Quran.I.firstAyahOnPage(app.page));
  if (f.error != null && context.mounted) {
    final msg = f.error == 'mic' ? tr('اسمح لسَكِينة باستخدام الميكروفون من الإعدادات.') : tr('تعذّر تحميل نموذج التلاوة. تحقق من الاتصال وأعد المحاولة.');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Floating bar while following: the current ayah with words read (green), missed (red)
/// and still to read; the page turns by itself.
class FollowBar extends StatelessWidget {
  const FollowBar({super.key});
  @override
  Widget build(BuildContext context) {
    final f = context.watch<RecitationFollow>();
    if (!f.active) return const SizedBox.shrink();
    final ink = glassInk(context), gold = glassGold(context), muted = glassMuted(context);
    final cur = f.current;
    // Turn the page with the reader.
    if (cur != null) {
      final app = context.read<AppState>();
      if (cur.ayah.page != app.page) WidgetsBinding.instance.addPostFrameCallback((_) => app.setPage(cur.ayah.page, record: true));
    }
    final ayahWords = cur == null ? <FollowWord>[] : f.words.where((w) => w.ayah.id == cur.ayah.id).toList();
    final missed = f.words.where((w) => w.state == WordState.missed).length;
    return GlassBox(
      radius: 28,
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.mic_rounded, color: _red, size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              f.downloadProgress != null
                  ? tr('يُحمَّل نموذج التلاوة… {0}٪', [ar((f.downloadProgress! * 100).round())])
                  : cur == null
                      ? tr('أحسنت، انتهى المقطع')
                      : tr('{0} · الآية {1}', [Quran.I.surah(cur.ayah.surah).name, ar(cur.ayah.number)]),
              style: sans(14, w: FontWeight.w600, color: ink),
            ),
          ),
          if (missed > 0) Text(tr('{0} تنبيه', [ar(missed)]), style: sans(13, color: _red)),
          IconButton(
            tooltip: tr('إيقاف'),
            onPressed: f.stop,
            icon: Icon(Icons.stop_circle_rounded, color: gold, size: 30),
          ),
        ]),
        if (f.downloadProgress != null)
          LinearProgressIndicator(value: f.downloadProgress, color: gold, backgroundColor: ink.withValues(alpha: .1))
        else if (ayahWords.isNotEmpty)
          Directionality(
            textDirection: TextDirection.rtl,
            child: Wrap(spacing: 6, runSpacing: 2, children: [
              for (final w in ayahWords)
                Text(
                  w.text,
                  style: sans(
                    19,
                    w: identical(w, cur) ? FontWeight.w700 : FontWeight.w500,
                    color: switch (w.state) {
                      WordState.read => _green,
                      WordState.missed => _red,
                      WordState.pending => identical(w, cur) ? gold : muted,
                    },
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}
