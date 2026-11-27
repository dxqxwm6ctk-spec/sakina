import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/tr.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';

const _gold = Color(0xFFE2B33C);

/// «اختر لغتك»: the app language (Arabic or English for now).
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dark = context.sk.dark;
    final ink = dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
    final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    final langs = [('ar', 'العربية'), ('en', 'English')];
    Widget option(String code, String name) {
      final on = app.lang == code;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: on ? _gold.withValues(alpha: .1) : ink.withValues(alpha: .07),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: on ? _gold : ink.withValues(alpha: .08), width: on ? 2 : 1)),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            onTap: () {
              app.setLang(code);
              Navigator.of(context).maybePop();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 18, 16),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: sans(20, w: FontWeight.w700, color: on ? _gold : ink)),
                    if (device == code) Text(tr('لغة جهازك'), style: sans(14, color: ink.withValues(alpha: .55))),
                  ]),
                ),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? _gold : Colors.transparent,
                    border: Border.all(color: on ? _gold : ink.withValues(alpha: .25), width: 2),
                  ),
                  child: on ? const Icon(Icons.check_rounded, size: 20, color: Color(0xFF1A1407)) : null,
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: dark ? Colors.black : const Color(0xFFF2F2F7),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 30), children: [
          SizedBox(
            height: 72,
            child: Stack(fit: StackFit.expand, children: [
              Center(child: Text(tr('اختر لغتك'), style: sans(20, w: FontWeight.w700, color: _gold))),
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Material(
                    color: ink.withValues(alpha: .1),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: tr('إغلاق'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded, color: _gold, size: 28),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          Center(child: Text(tr('يمكنك تغييرها في أي وقت من الإعدادات.'), style: sans(15, color: ink.withValues(alpha: .6)))),
          const SizedBox(height: 22),
          Padding(padding: const EdgeInsetsDirectional.only(start: 8, bottom: 8), child: Text(tr('اللغات'), style: sans(14, color: ink.withValues(alpha: .55)))),
          for (final (c, n) in langs) option(c, n),
          const SizedBox(height: 8),
          Center(child: Text(tr('لغات أخرى قريباً'), style: sans(14, color: ink.withValues(alpha: .45)))),
        ]),
      ),
    );
  }
}
