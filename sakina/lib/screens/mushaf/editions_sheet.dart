import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/mushaf_source.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../../l10n/tr.dart';

const _gold = Color(0xFFE2B33C);

class MushafEdition {
  const MushafEdition(this.id, this.title, this.short, this.cover);
  final int id;
  final String title, short;
  final Color cover;
}

final editions = [
  MushafEdition(2, tr('رواية حفص عن عاصم طبعة المدينة الثانية ١٤٢٢ هـ - ٢٠٠١'), tr('طبعة المدينة ١٤٢٢ هـ'), Color(0xFF14204A)),
  MushafEdition(1, tr('رواية حفص عن عاصم طبعة المدينة الأولى ١٤٠٥ هـ - ١٩٨٥'), tr('طبعة المدينة ١٤٠٥ هـ'), Color(0xFF1E4A2A)),
];

MushafEdition editionOf(int id) => editions.firstWhere((e) => e.id == id);

/// A small Mushaf cover: coloured binding, gold frame and medallion.
class MushafCover extends StatelessWidget {
  const MushafCover({super.key, required this.color, this.width = 44});
  final Color color;
  final double width;
  @override
  Widget build(BuildContext context) {
    final h = width * 1.42;
    return Container(
      width: width,
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0xFFC9A038), width: width * .07),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 3))],
      ),
      alignment: Alignment.center,
      child: Transform.rotate(
        angle: .785,
        child: Container(
          width: width * .38,
          height: width * .38,
          decoration: BoxDecoration(border: Border.all(color: const Color(0xFFC9A038), width: 1.4), color: const Color(0xFFC9A038).withValues(alpha: .25)),
        ),
      ),
    );
  }
}

Color _ink(BuildContext c) => c.sk.dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.sk.dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
      builder: (_) => Directionality(textDirection: L10n.dir, child: child),
    );

Widget _header(BuildContext context, String title) => SizedBox(
      height: 72,
      child: Stack(fit: StackFit.expand, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 100),
          child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(title, style: sans(19, w: FontWeight.w700, color: _gold)))),
        ),
        PositionedDirectional(
          end: 16,
          top: 0,
          bottom: 0,
          child: Center(
            child: Material(
              color: _ink(context).withValues(alpha: .1),
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => Navigator.pop(context),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10), child: Text(tr('إلغاء'), style: sans(18, w: FontWeight.w600, color: _gold))),
              ),
            ),
          ),
        ),
      ]),
    );

/// «مصحف التلاوة»: the editions on the device, and adding another.
Future<void> showEditions(BuildContext context) => _sheet(context, const _EditionsSheet());

class _EditionsSheet extends StatelessWidget {
  const _EditionsSheet();
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final src = context.watch<MushafSource>();
    final ink = _ink(context);
    final installed = [for (final e in editions) if (e.id == 2 || src.v1Complete) e];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _header(context, tr('مصحف التلاوة')),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(28)),
            child: Column(children: [
              for (final (i, e) in installed.indexed) ...[
                if (i > 0) Divider(height: 1, indent: 20, endIndent: 20, color: ink.withValues(alpha: .1)),
                InkWell(
                  onTap: () {
                    app.setEdition(e.id);
                    Navigator.pop(context);
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 18, 14),
                    child: Row(children: [
                      MushafCover(color: e.cover),
                      const SizedBox(width: 16),
                      Expanded(child: Text(e.title, style: sans(17, w: FontWeight.w500, color: ink, height: 1.5))),
                      if (app.edition == e.id) const Icon(Icons.check_circle_rounded, color: _gold, size: 28),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          Material(
            color: ink.withValues(alpha: .07),
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () {
                Navigator.pop(context);
                _sheet(context, const _AddSheet());
              },
              child: SizedBox(
                height: 58,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.add_circle_rounded, color: _gold),
                  const SizedBox(width: 10),
                  Text(tr('أضف نسخة مصحف جديدة'), style: sans(18, w: FontWeight.w600, color: _gold)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// «أضف نسخة مصحف جديدة»: Hafs editions to add (download); other riwayat later.
class _AddSheet extends StatefulWidget {
  const _AddSheet();
  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final src = context.watch<MushafSource>();
    final app = context.read<AppState>();
    final ink = _ink(context);
    Widget trailing(MushafEdition e) {
      if (e.id == 2 || src.v1Complete) {
        return const Icon(Icons.check_circle_rounded, color: _gold, size: 32);
      }
      if (src.v1Downloading) {
        return SizedBox(
          width: 34,
          height: 34,
          child: CircularProgressIndicator(value: src.v1Downloaded / 604, strokeWidth: 3, color: _gold, backgroundColor: ink.withValues(alpha: .15)),
        );
      }
      return Material(
        color: _gold,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () async {
            await src.downloadV1();
            if (src.v1Complete) app.setEdition(1);
          },
          child: const SizedBox(width: 34, height: 34, child: Icon(Icons.add_rounded, color: Color(0xFF1A1407), size: 26)),
        ),
      );
    }

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(children: [
            _header(context, tr('أضف نسخة مصحف جديدة')),
            Container(
              height: 44,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                for (final (i, label) in [tr('طبعات رواية حفص'), tr('روايات أخرى')].indexed)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => tab = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: tab == i ? ink.withValues(alpha: .3) : Colors.transparent, borderRadius: BorderRadius.circular(19)),
                        child: Text(label, style: sans(16, w: FontWeight.w600, color: ink)),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            if (tab == 0)
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(28)),
                child: Column(children: [
                  for (final (i, e) in editions.indexed) ...[
                    if (i > 0) Divider(height: 1, indent: 20, endIndent: 20, color: ink.withValues(alpha: .1)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
                      child: Row(children: [
                        MushafCover(color: e.cover, width: 52),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.title, style: sans(17, w: FontWeight.w500, color: ink, height: 1.5)),
                            if (e.id == 1 && src.v1Downloading)
                              Text(tr('يُحمَّل… {0} من ٦٠٤ صفحة', [ar(src.v1Downloaded)]), style: sans(13, color: ink.withValues(alpha: .55))),
                            if (e.id == 1 && !src.v1Downloading && !src.v1Complete)
                              Text(src.v1Error ?? tr('تحميل حوالي ٩٠ ميغابايت'), style: sans(13, color: ink.withValues(alpha: .55))),
                            if (e.id == 2) Text(tr('مضمّنة في التطبيق'), style: sans(13, color: ink.withValues(alpha: .55))),
                          ]),
                        ),
                        const SizedBox(width: 10),
                        trailing(e),
                      ]),
                    ),
                  ],
                ]),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
                decoration: BoxDecoration(color: ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(28)),
                child: Column(children: [
                  const Icon(Icons.menu_book_rounded, color: _gold, size: 40),
                  const SizedBox(height: 10),
                  Text(tr('روايتا قالون وورش قريباً'), style: sans(18, w: FontWeight.w700, color: ink)),
                  const SizedBox(height: 4),
                  Text(tr('نعمل على إضافتهما بمصادر موثوقة من مجمع الملك فهد.'), textAlign: TextAlign.center, style: sans(14, color: ink.withValues(alpha: .55))),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
