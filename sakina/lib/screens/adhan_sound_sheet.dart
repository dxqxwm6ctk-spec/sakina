import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/adhan_voices.dart';
import '../l10n/tr.dart';
import '../services/audio.dart';
import '../services/notify.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';

String adhanSoundLabel(AppState app) {
  final v = adhanVoiceOf(app.adhanVoice);
  if (app.adhanSound == 'silent' || v == null) return tr('بدون صوت');
  return '${app.adhanSound == 'takbir' ? tr('تكبيرتان') : tr('الأذان كاملاً')} · ${tr(v.name)}';
}

/// «صوت الأذان»: silent, the two opening takbirs, or the whole adhan, and the voice.
Future<void> showAdhanSoundSheet(BuildContext context) async {
  await showModalBottomSheet(context: context, backgroundColor: context.sk.bg, isScrollControlled: true, builder: (_) => const _AdhanSoundSheet());
  final audio = context.mounted ? context.read<AudioService>() : null;
  final tag = audio?.player.sequenceState.currentSource?.tag;
  if (tag is MediaItem && tag.id.startsWith('adhan/')) audio!.player.stop();
}

class _AdhanSoundSheet extends StatelessWidget {
  const _AdhanSoundSheet();

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final audio = context.read<AudioService>();
    final current = adhanVoiceOf(app.adhanVoice);
    final silent = app.adhanSound == 'silent';

    void save({String? sound, String? voice}) {
      app.setAdhanSound(sound: sound, voice: voice);
      if (app.adhanAlerts) Notify.reschedule(app, context.read<PrayerService>());
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      builder: (context, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(22, 16, 22, 30), children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 16),
        Text(tr('صوت الأذان'), style: amiri(24, color: t.ink, height: 1.3)),
        const SizedBox(height: 14),
        Segmented<String>(
          options: [('silent', tr('بدون صوت')), ('takbir', tr('تكبيرتان')), ('full', tr('الأذان كاملاً'))],
          value: app.adhanSound,
          onChanged: (v) {
            save(sound: v);
            audio.player.stop();
          },
        ),
        const SizedBox(height: 8),
        Text(
          silent
              ? tr('يظهر التنبيه عند دخول الوقت دون أي صوت')
              : app.adhanSound == 'takbir'
                  ? tr('«الله أكبر، الله أكبر» فقط عند دخول الوقت')
                  : defaultTargetPlatform == TargetPlatform.iOS
                      ? tr('على iPhone يُسمع أول ٣٠ ثانية من الأذان، وهو أقصى ما تسمح به Apple لصوت التنبيه')
                      : tr('يُرفع الأذان كاملاً عند دخول الوقت'),
          style: sans(12, color: t.muted, height: 1.6),
        ),
        if (!silent && adhanVoices.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(tr('المؤذن'), style: sans(12, color: t.faint)),
          const SizedBox(height: 8),
          GroupCard(children: [
            for (final v in adhanVoices)
              RowTile(
                label: tr(v.name),
                sub: v.credit,
                height: 58,
                onTap: () => save(voice: v.id),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: tr('استمع'),
                    icon: Icon(Icons.play_circle_outline_rounded, color: t.gold, size: 26),
                    onPressed: () => audio.playAdhanPreview(v, takbir: app.adhanSound == 'takbir'),
                  ),
                  SizedBox(width: 24, child: current?.id == v.id ? Icon(Icons.check_rounded, color: t.accent, size: 20) : null),
                ]),
              ),
          ]),
        ],
      ]),
    );
  }
}
