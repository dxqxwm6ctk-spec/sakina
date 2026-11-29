import 'package:material_ui/material_ui.dart';

import '../../data/mutashabihat.dart';
import '../../data/quran.dart';
import '../../l10n/tr.dart';
import '../../services/mutashabih.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';

const _green = Color(0xFF5FB37A);
const _red = Color(0xFFE5675F);

String ayahRef(Ayah a) => tr('{0} · الآية {1}', [Quran.I.surah(a.surah).name, ar(a.number)]);

/// The ayah being recited and the similar one the reader slipped into, one above
/// the other, with the words that differ coloured: green in the right one, red in the other.
class MutashabihCompare extends StatelessWidget {
  const MutashabihCompare(this.d, {super.key});
  final Drift d;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final a = d.expected.text.split(' '), b = d.said.text.split(' ');
    final rule = Mutashabihat.loaded?.pair(d.expected.id, d.said.id);
    final (ka, kb) = wordDiff(a, b);
    Widget block(String label, Ayah ayah, List<String> ws, List<bool> keep, Color mark) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: mark, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(label, style: sans(12, w: FontWeight.w700, color: mark)),
              const Spacer(),
              Text(ayahRef(ayah), style: sans(12, color: t.muted)),
            ]),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                for (final (i, w) in ws.indexed)
                  Text(w, style: TextStyle(fontFamily: kAmiriQuran, fontSize: 19, height: 1.9, color: keep[i] ? t.ink : mark, fontWeight: keep[i] ? FontWeight.w400 : FontWeight.w700)),
              ]),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      block(tr('الصواب هنا'), d.expected, a, ka, _green),
      const SizedBox(height: 10),
      block(tr('ما قرأته يشبه'), d.said, b, kb, _red),
      if (rule != null) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: t.gold.withValues(alpha: .1), borderRadius: BorderRadius.circular(16), border: Border.all(color: t.gold.withValues(alpha: .35))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('الضابط'), style: sans(12, w: FontWeight.w700, color: t.gold)),
            const SizedBox(height: 4),
            Text(rule.note, style: sans(14, color: t.ink, height: 1.8)),
            const SizedBox(height: 4),
            Text(tr('الموسوعة القرآنية'), style: sans(10, color: t.faint)),
          ]),
        ),
      ],
    ]);
  }
}

/// The similar ayat the reader slipped into in this session.
void showDriftSheet(BuildContext context, List<Drift> drifts) {
  final t = context.sk;
  showModalBottomSheet(
    context: context,
    backgroundColor: t.bg,
    isScrollControlled: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      builder: (c, sc) => Directionality(
        textDirection: L10n.dir,
        child: ListView(controller: sc, padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.paddingOf(c).bottom), children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          Text(tr('آيات متشابهة'), style: amiri(22, color: t.ink)),
          const SizedBox(height: 4),
          Text(tr('انتقلت أثناء التسميع إلى آية تشبه الآية التي كنت فيها. قارن بينهما لتثبت الفرق.'), style: sans(13, color: t.muted, height: 1.6)),
          const SizedBox(height: 14),
          for (final d in drifts.reversed) ...[MutashabihCompare(d), const SizedBox(height: 22)],
        ]),
      ),
    ),
  );
}
