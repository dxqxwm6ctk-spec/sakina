import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/quran.dart';
import '../services/audio.dart';
import '../services/reciter_photos.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'reciters_screen.dart';
import '../l10n/tr.dart';

/// «التلاوة» (screen 04): now playing, current ayah, transport controls, reciter chips.
class ListenScreen extends StatelessWidget {
  const ListenScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final audio = context.watch<AudioService>();
    final app = context.watch<AppState>();
    final q = Quran.I;
    final ch = audio.surah ?? q.surahOfPage(app.page).n;
    final s = q.surah(ch);
    final ayahNo = audio.surah == null ? q.firstAyahOnPage(app.page).number : (audio.currentAyah == 0 ? 1 : audio.currentAyah);
    final ayah = q.at(ch, ayahNo.clamp(1, s.verses));
    final r = audio.reciter;

    Future<void> pickSurah() async {
      final picked = await showModalBottomSheet<int>(
        context: context,
        backgroundColor: t.bg,
        showDragHandle: true,
        builder: (c) => ListView.builder(
          itemCount: 114,
          itemBuilder: (_, i) => ListTile(
            leading: DiamondNumber(ar(i + 1)),
            title: Text(q.surahs[i].name, style: amiri(19, color: t.ink)),
            trailing: FutureBuilder<bool>(
              future: audio.isDownloaded(r.id, i + 1),
              builder: (_, d) => d.data == true ? Icon(Icons.download_done_rounded, size: 18, color: t.accent) : const SizedBox.shrink(),
            ),
            onTap: () => Navigator.pop(c, i + 1),
          ),
        ),
      );
      if (picked != null) audio.playSurah(picked);
    }

    return SkScaffold(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          GestureDetector(onTap: () => Navigator.maybePop(context), child: Text(tr('رجوع'), style: sans(13, color: t.accent))),
          const SizedBox(width: 14),
          Text(tr('يُتلى الآن'), style: sans(13, color: t.muted)),
          const Spacer(),
          GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: t.border), borderRadius: BorderRadius.circular(16)),
              child: Text(tr('تغيير القارئ'), style: sans(13, color: t.muted)),
            ),
          ),
        ]),
        const SizedBox(height: 20),
        Expanded(
          child: ListView(padding: EdgeInsets.zero, children: [
            _Cover(reciter: r),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: pickSurah,
              child: Column(children: [
                Text(tr('سورة {0}', [s.name]), style: amiri(30, color: t.ink, height: 1.3)),
                Text('${r.name} · ${r.style}', style: sans(14, color: t.muted)),
              ]),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(18)),
              child: Text(ayah.text, textAlign: TextAlign.center, style: quranText(21, color: t.ink, height: 2)),
            ),
            const SizedBox(height: 20),
            StreamBuilder<Duration>(
              stream: audio.player.positionStream,
              builder: (context, snap) {
                final pos = snap.data ?? Duration.zero;
                final dur = audio.player.duration ?? Duration.zero;
                final v = dur.inMilliseconds == 0 ? 0.0 : (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
                return Column(children: [
                  SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 3,
                      activeTrackColor: t.accent,
                      inactiveTrackColor: t.line,
                      thumbColor: t.accent,
                      overlayShape: SliderComponentShape.noOverlay,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                    ),
                    child: Slider(value: v, onChanged: dur == Duration.zero ? null : (x) => audio.player.seek(dur * x)),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text(arClock(pos), style: sans(11, color: t.faint)),
                    const Spacer(),
                    Text(tr('الآية {0} من {1}', [ar(ayah.number), ar(s.verses)]), style: sans(11, color: t.faint)),
                    const Spacer(),
                    Text(arClock(dur), style: sans(11, color: t.faint)),
                  ]),
                ]);
              },
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                GestureDetector(
                  onTap: audio.cycleSpeed,
                  child: SizedBox(width: 56, child: Text('×${ar(audio.speed.toStringAsFixed(audio.speed == 1.25 ? 2 : 1))}', style: sans(12, color: t.muted))),
                ),
                const Spacer(),
                GestureDetector(onTap: audio.prev, child: Text(tr('السابقة'), style: sans(13, color: t.ink))),
                const Spacer(),
                GestureDetector(
                  onTap: () => audio.surah == null ? audio.playFrom(ayah) : audio.toggle(),
                  child: Container(
                    width: 72,
                    height: 72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
                    child: audio.loading
                        ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: t.onAccent))
                        : audio.player.playing
                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                Container(width: 5, height: 22, decoration: BoxDecoration(color: t.onAccent, borderRadius: BorderRadius.circular(1))),
                                const SizedBox(width: 6),
                                Container(width: 5, height: 22, decoration: BoxDecoration(color: t.onAccent, borderRadius: BorderRadius.circular(1))),
                              ])
                            : Icon(Icons.play_arrow_rounded, size: 38, color: t.onAccent),
                  ),
                ),
                const Spacer(),
                GestureDetector(onTap: audio.next, child: Text(tr('التالية'), style: sans(13, color: t.ink))),
                const Spacer(),
                GestureDetector(
                  onTap: audio.cycleRepeat,
                  child: SizedBox(
                    width: 56,
                    child: Text(audio.repeatEach == 1 ? tr('بلا تكرار') : tr('تكرار {0}', [ar(audio.repeatEach)]),
                        textAlign: TextAlign.left, style: sans(12, color: audio.repeatEach == 1 ? t.muted : t.gold)),
                  ),
                ),
              ]),
            ),
            if (audio.error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(audio.error!, textAlign: TextAlign.center, style: sans(12, color: t.errInk))),
            const SizedBox(height: 20),
            SizedBox(
              height: 36,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final rc in audio.reciters.take(12)) ...[
                  SkChip(_short(rc), selected: rc.id == r.id, height: 36, onTap: () {
                    app.setReciter(rc.id, rc.name);
                    if (audio.surah != null) audio.playSurah(audio.surah!, fromAyah: audio.currentAyah == 0 ? 1 : audio.currentAyah);
                  }),
                  const SizedBox(width: 8),
                ],
              ]),
            ),
            const SizedBox(height: 30),
          ]),
        ),
      ]),
    );
  }

  static String _short(Reciter r) {
    final parts = r.name.split(' ');
    final base = parts.length >= 3 && parts[0] == tr('عبد') ? '${parts[0]} ${parts[1]}' : parts.length > 1 ? parts.last : r.name;
    return r.style == tr('مرتّل') ? base : '$base · ${r.style}';
  }
}

/// Reciter banner: the sheikh's photo when one is known (cached on the device);
/// otherwise, or while offline, the design's placeholder (diagonal stripes + crescent).
class _Cover extends StatelessWidget {
  const _Cover({required this.reciter});
  final Reciter reciter;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final url = ReciterPhotos.urlFor(reciter);
    final placeholder = Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _Stripes(t.lineSoft))),
      Center(child: Crescent(size: 64, color: t.gold)),
      Positioned(right: 14, bottom: 14, child: Text(reciter.name, style: sans(11, color: t.faint))),
    ]);
    return Container(
      height: 220,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), color: t.soft),
      child: url == null
          ? placeholder
          : FutureBuilder<File>(
              key: ValueKey(url),
              future: ReciterPhotos.file(url),
              builder: (context, snap) {
                if (!snap.hasData) return placeholder;
                return Stack(fit: StackFit.expand, children: [
                  // Portraits are square: keep the face in frame inside the wide banner.
                  Image.file(snap.data!, fit: BoxFit.cover, alignment: const Alignment(0, -.45), errorBuilder: (_, _, _) => placeholder),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x00000000), Color(0xB3000000)],
                        stops: [0, .55, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 14,
                    child: Text(reciter.name, style: sans(13, w: FontWeight.w600, color: Colors.white)),
                  ),
                ]);
              },
            ),
    );
  }
}

class _Stripes extends CustomPainter {
  _Stripes(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = c
      ..strokeWidth = 10;
    for (var x = -s.height; x < s.width + s.height; x += 20) {
      canvas.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(_Stripes o) => o.c != c;
}
