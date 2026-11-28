import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/tr.dart';
import '../../services/audio.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../audio_library_screen.dart';

/// Picks the reciter from the Mushaf: favourites and recent ones first, then
/// everyone, with search. Choosing one while a recitation plays carries on
/// from the same ayah with the new voice.
Future<void> showReciterSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReciterSheet(),
    );

class _ReciterSheet extends StatefulWidget {
  const _ReciterSheet();
  @override
  State<_ReciterSheet> createState() => _ReciterSheetState();
}

class _ReciterSheetState extends State<_ReciterSheet> {
  String query = '';

  void _choose(Reciter r) {
    HapticFeedback.selectionClick();
    final audio = AudioService.I;
    context.read<AppState>().setReciter(r.id, r.name);
    if (audio.surah != null && audio.clipTitle == null) {
      audio.playSurah(audio.surah!, fromAyah: audio.currentAyah == 0 ? 1 : audio.currentAyah);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final audio = context.watch<AudioService>();
    final app = context.watch<AppState>();
    final current = audio.reciter;
    final byId = {for (final r in audio.reciters) r.id: r};
    final fav = app.favReciters;
    final recent = app.recentReciters;

    final q = query.trim().toLowerCase(), nq = normalizeArabic(query);
    bool match(Reciter r) =>
        q.isEmpty || (nq.isNotEmpty && normalizeArabic(r.name).contains(nq)) || (r.nameEn ?? '').toLowerCase().contains(q) || r.name.toLowerCase().contains(q);

    // Favourites, then recent, as a row of photos (when not searching).
    final top = <Reciter>[
      for (final id in [...fav, ...recent.where((x) => !fav.contains(x))])
        if (byId[id] != null) byId[id]!,
    ];
    final all = audio.reciters.where(match).toList();

    return DraggableScrollableSheet(
      initialChildSize: .72,
      minChildSize: .4,
      maxChildSize: .94,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: BoxDecoration(color: t.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
        child: Directionality(
          textDirection: L10n.dir,
          child: CustomScrollView(controller: scroll, slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: Text(tr('اختر القارئ'), style: amiri(22, color: t.ink))),
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AudioLibraryScreen()));
                      },
                      child: Text(tr('المكتبة الصوتية ›'), style: sans(13, w: FontWeight.w600, color: t.gold)),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      Icon(Icons.search_rounded, size: 20, color: t.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => query = v),
                          style: sans(15, color: t.ink),
                          decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: tr('ابحث عن قارئ'), hintStyle: sans(15, color: t.faint)),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
            if (q.isEmpty && top.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                  child: Text(tr('المفضلة والأخيرة'), style: sans(13, w: FontWeight.w600, color: t.muted)),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 108,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    children: [
                      for (final r in top)
                        GestureDetector(
                          onTap: () => _choose(r),
                          child: SizedBox(
                            width: 84,
                            child: Column(children: [
                              Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: r.id == current.id ? t.gold : Colors.transparent, width: 2)),
                                child: ReciterPhoto(reciter: r, size: 60),
                              ),
                              const SizedBox(height: 6),
                              Text(r.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: sans(11.5, color: r.id == current.id ? t.gold : t.ink, height: 1.3)),
                            ]),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                  child: Text(tr('كل القرّاء'), style: sans(13, w: FontWeight.w600, color: t.muted)),
                ),
              ),
            ],
            SliverList.builder(
              itemCount: all.length,
              itemBuilder: (_, i) {
                final r = all[i];
                final on = r.id == current.id;
                return InkWell(
                  onTap: () => _choose(r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(children: [
                      ReciterPhoto(reciter: r, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(15, w: on ? FontWeight.w700 : FontWeight.w500, color: on ? t.gold : t.ink)),
                          Text(r.riwaya == 'حفص' ? tr(r.style) : '${tr(r.style)} · ${tr(r.riwaya)}', style: sans(12, color: t.muted)),
                        ]),
                      ),
                      if (fav.contains(r.id)) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: Icon(Icons.favorite_rounded, size: 16, color: t.gold.withValues(alpha: .7))),
                      if (on) Icon(Icons.check_circle_rounded, size: 22, color: t.gold),
                    ]),
                  ),
                );
              },
            ),
            SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
          ]),
        ),
      ),
    );
  }
}
