import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/azkar.dart';
import '../services/audio.dart';
import '../services/azkar_audio.dart';
import '../services/prayer.dart';
import '../state/worship_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';

String dhikrCount(int n) => arCount(n, tr('ذكر واحد'), tr('ذكران'), tr('أذكار'), tr('ذكراً'));
String timesLabel(int n) => arCount(n, tr('مرة واحدة'), tr('مرتان'), tr('مرات'), tr('مرة'));

/// «الأذكار» (screen 16).
class AzkarScreen extends StatelessWidget {
  const AzkarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.watch<WorshipState>();
    final prayer = context.watch<PrayerService>();
    final now = DateTime.now();
    final times = prayer.today;
    DateTime at(String k) => times.firstWhere((s) => s.key == k).time;

    // Morning adhkar: Fajr → Dhuhr; evening adhkar: Asr → Isha; then sleep.
    String? current;
    var hint = tr('اختر ورداً من الأذكار');
    if (now.isAfter(at('fajr')) && now.isBefore(at('dhuhr'))) {
      current = 'morning';
      hint = tr('وقت أذكار الصباح · يُستحب قبل الشروق {0}', [arTime(at('sunrise'))]);
    } else if (now.isAfter(at('asr')) && now.isBefore(at('isha'))) {
      current = 'evening';
      hint = now.isBefore(at('maghrib')) ? tr('وقت أذكار المساء · تنتهي عند المغرب {0}', [arTime(at('maghrib'))]) : tr('وقت أذكار المساء');
    } else if (now.isAfter(at('isha')) || now.hour < 4) {
      current = 'sleep';
      hint = tr('قبل النوم');
    }

    final cats = [...Azkar.main];
    if (current != null) cats.insert(0, cats.removeAt(cats.indexWhere((c) => c.id == current)));
    void open(AzkarCategory c) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DhikrReader(category: c)));

    Widget card(AzkarCategory c) {
      final hi = c.id == current;
      final idx = w.azkarIndex(c.id), n = c.items.length;
      final doneAt = w.azkarDoneAt(c.id);
      final mins = (c.items.fold<int>(0, (a, d) => a + d.count.clamp(1, 10)) * 7 / 60).ceil();
      final sub = doneAt != null ? tr('{0} · أنجزتها {1}', [dhikrCount(n), arTime(doneAt)]) : '${dhikrCount(n)}${hi ? tr(' · {0} دقائق', [ar(mins)]) : ''}';
      final right = doneAt != null ? tr('تمت') : (idx > 0 ? '${ar(idx)} / ${ar(n)}' : '');
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          onTap: () => open(c),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: hi ? t.accent : t.card, border: hi ? null : Border.all(color: t.line), borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.title, style: amiri(20, color: hi ? t.onAccent : t.ink, height: 1.35)),
                  Text(sub, style: sans(12, color: hi ? t.accentSub : t.faint)),
                ]),
              ),
              Text(right, style: sans(12, w: FontWeight.w600, color: hi ? (t.dark ? t.onAccent : t.accentHi) : t.muted)),
            ]),
          ),
        ),
      );
    }

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        const BackHeader(title: ''),
        PageTitle(tr('الأذكار'), action: tr('حصن المسلم'), onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MoreAzkarScreen()))),
        const SizedBox(height: 6),
        Text(hint, style: sans(13, color: t.muted)),
        const SizedBox(height: 16),
        for (final c in cats) card(c),
      ]),
    );
  }
}

/// All other Hisn al-Muslim categories.
class MoreAzkarScreen extends StatefulWidget {
  const MoreAzkarScreen({super.key});
  @override
  State<MoreAzkarScreen> createState() => _MoreAzkarScreenState();
}

class _MoreAzkarScreenState extends State<MoreAzkarScreen> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final nq = normalizeArabic(q);
    final list = Azkar.other.where((c) => nq.isEmpty || normalizeArabic(c.title).contains(nq)).toList();
    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        BackHeader(title: tr('حصن المسلم')),
        const SizedBox(height: 8),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(14)),
          child: TextField(
            onChanged: (v) => setState(() => q = v),
            style: sans(14, color: t.ink),
            decoration: InputDecoration(border: InputBorder.none, hintText: tr('ابحث في الأدعية'), hintStyle: sans(14, color: t.faint)),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => RowTile(
              label: list[i].title,
              value: ar(list[i].items.length),
              chevron: true,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DhikrReader(category: list[i]))),
            ),
          ),
        ),
      ]),
    );
  }
}

/// «قراءة الذكر مع العدّاد» (screen 17).
class DhikrReader extends StatefulWidget {
  const DhikrReader({super.key, required this.category});
  final AzkarCategory category;
  @override
  State<DhikrReader> createState() => _DhikrReaderState();
}

class _DhikrReaderState extends State<DhikrReader> {
  bool _showVirtue = false;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final w = context.watch<WorshipState>();
    final c = widget.category;
    final n = c.items.length;
    final idx = w.azkarIndex(c.id);

    if (idx >= n) {
      return SkScaffold(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BackHeader(title: c.title, trailing: Text('${ar(n)} / ${ar(n)}', style: sans(13, color: t.faint))),
          const Spacer(),
          Center(child: Crescent(size: 56, color: t.gold)),
          const SizedBox(height: 18),
          Text(tr('أتممت {0}', [c.title]), textAlign: TextAlign.center, style: amiri(26, color: t.ink)),
          const SizedBox(height: 6),
          Text(tr('تقبّل الله منك'), textAlign: TextAlign.center, style: sans(14, color: t.muted)),
          const Spacer(),
          PrimaryButton(tr('إعادة من البداية'), filled: false, onTap: () => w.azkarReset(c.id)),
          const SizedBox(height: 10),
          PrimaryButton(tr('رجوع'), onTap: () => Navigator.maybePop(context)),
          const SizedBox(height: 30),
        ]),
      );
    }

    final d = c.items[idx];
    final cnt = w.azkarCount(c.id);
    final ref = d.ref.isEmpty ? '' : (d.quran || d.ref.startsWith(tr('سورة')) || d.ref.startsWith(tr('آية')) ? d.ref : tr('رواه {0}', [d.ref]));

    void tap() {
      final done = w.azkarTap(c.id, d.count, n);
      done ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
      if (done) setState(() => _showVirtue = false);
    }

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        BackHeader(title: c.title, trailing: Text('${ar(idx + 1)} / ${ar(n)}', style: sans(13, color: t.faint))),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: (idx + cnt / d.count) / n, minHeight: 3, backgroundColor: t.line, valueColor: AlwaysStoppedAnimation(t.gold)),
        ),
        if (AzkarAudio.hasAudio(c)) ...[
          const SizedBox(height: 12),
          Center(child: _ListenButton(category: c)),
        ],
        const SizedBox(height: 18),
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: (e) {
              final v = e.primaryVelocity ?? 0;
              if (v > 300 && idx < n - 1) w.azkarGoto(c.id, idx + 1);
              if (v < -300 && idx > 0) w.azkarGoto(c.id, idx - 1);
            },
            child: Center(
              child: SingleChildScrollView(
                child: Column(children: [
                  Text(d.text,
                      textAlign: TextAlign.center,
                      style: d.quran ? quranText(24, color: t.ink, height: 2.1) : amiri(24, color: t.ink, w: FontWeight.w400, height: 2.1)),
                  const SizedBox(height: 18),
                  if (ref.isNotEmpty) Text(ref, style: sans(12, color: t.faint)),
                  if (d.virtue.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => setState(() => _showVirtue = !_showVirtue),
                      child: Text(_showVirtue ? d.virtue : tr('الفضل ‹'), textAlign: TextAlign.center, style: sans(12, color: _showVirtue ? t.body2 : t.accent, height: 1.8)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: GestureDetector(
            onTap: tap,
            child: Ring(
              value: cnt / d.count,
              size: 132,
              thickness: 5,
              inner: t.accent,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(ar(d.count - cnt), style: sans(38, w: FontWeight.w600, color: t.onAccent, height: 1)),
                const SizedBox(height: 2),
                Text(timesLabel(d.count), style: sans(11, color: t.accentSub)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(tr('اضغط للعدّ · اهتزاز خفيف عند الإتمام'), textAlign: TextAlign.center, style: sans(12, color: t.faint)),
      ]),
    );
  }
}

/// «استماع»: plays the Hisn al-Muslim recording of this category through the shared player.
class _ListenButton extends StatelessWidget {
  const _ListenButton({required this.category});
  final AzkarCategory category;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final a = context.watch<AudioService>();
    final mine = a.clipTitle == category.title;
    final playing = mine && a.player.playing;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: a.loading
            ? null
            : () async {
                if (mine) return a.toggle();
                final ok = await a.playAzkar(category);
                if (!ok && context.mounted) toast(context, a.error ?? tr('تعذّر تشغيل التسجيل'));
              },
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: t.line)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (a.loading && !mine)
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.gold))
            else
              Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 20, color: t.gold),
            const SizedBox(width: 6),
            Text(playing ? tr('إيقاف مؤقت') : tr('استماع'), style: sans(13, color: t.ink)),
          ]),
        ),
      ),
    );
  }
}
