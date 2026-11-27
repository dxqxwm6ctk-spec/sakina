import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/tr.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../util/arabic.dart';
import '../shell.dart';
import 'mushaf_overlay.dart';
import 'mushaf_page.dart';

const _gold = Color(0xFFE2B33C);

void openBrowsePages(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const BrowsePages()));

/// «وضع التصفح»: every page as a thumbnail, two per row like an open Mushaf (odd page on the right);
/// the current page is framed in gold; tap a page to open it.
class BrowsePages extends StatefulWidget {
  const BrowsePages({super.key});
  @override
  State<BrowsePages> createState() => _BrowsePagesState();
}

class _BrowsePagesState extends State<BrowsePages> {
  final _scroll = ScrollController();
  double _rowH = 0;

  void _toCurrent({bool animate = false}) {
    if (!_scroll.hasClients || _rowH == 0) return;
    final row = (context.read<AppState>().page - 1) ~/ 2;
    final target = (row * _rowH - 120).clamp(0.0, _scroll.position.maxScrollExtent);
    animate ? _scroll.animateTo(target, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic) : _scroll.jumpTo(target);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _toCurrent());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final current = context.select<AppState, int>((a) => a.page);
    final w = MediaQuery.sizeOf(context).width;
    final pageW = (w - 32 - 2) / 2;
    final pageH = pageW * 1.62;
    _rowH = pageH + 16 + 44;
    final ink = glassInk(context);

    Widget thumb(int p) {
      final on = p == current;
      return GestureDetector(
        onTap: () {
          context.read<ShellController>().openPage(context, p);
        },
        child: Container(
          width: pageW,
          height: pageH,
          decoration: BoxDecoration(
            color: t.page,
            border: Border.all(color: on ? _gold : ink.withValues(alpha: .08), width: on ? 2.5 : 1),
            borderRadius: BorderRadius.circular(on ? 14 : 4),
          ),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
          child: IgnorePointer(child: RepaintBoundary(child: MushafPage(page: p))),
        ),
      );
    }

    return Scaffold(
      backgroundColor: t.dark ? Colors.black : const Color(0xFFF2F2F7),
      body: Stack(children: [
        ListView.builder(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 80, 16, 40),
          itemExtent: _rowH,
          itemCount: 302,
          itemBuilder: (_, row) {
            final a = row * 2 + 1, b = a + 1;
            return Column(children: [
              Directionality(
                textDirection: TextDirection.rtl,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [thumb(a), const SizedBox(width: 2), thumb(b)]),
              ),
              SizedBox(
                height: 44,
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(ar(a), style: sans(17, w: a == current ? FontWeight.w700 : FontWeight.w500, color: a == current ? _gold : ink.withValues(alpha: .6))),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('—', style: sans(15, color: ink.withValues(alpha: .4)))),
                    Text(ar(b), style: sans(17, w: b == current ? FontWeight.w700 : FontWeight.w500, color: b == current ? _gold : ink.withValues(alpha: .6))),
                  ]),
                ),
              ),
            ]);
          },
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            color: (t.dark ? Colors.black : const Color(0xFFF2F2F7)).withValues(alpha: .85),
            padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 10),
            child: Row(children: [
              GlassBox(
                radius: 28,
                child: IconButton(tooltip: tr('الصفحة الحالية'), onPressed: () => _toCurrent(animate: true), icon: const Icon(Icons.my_location_rounded, color: _gold, size: 26)),
              ),
              Expanded(child: Text(tr('وضع التصفح'), textAlign: TextAlign.center, style: sans(20, w: FontWeight.w700, color: ink))),
              GlassBox(
                radius: 28,
                child: IconButton(tooltip: tr('إغلاق'), onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: _gold, size: 28)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
