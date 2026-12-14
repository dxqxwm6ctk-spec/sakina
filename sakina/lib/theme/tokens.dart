import 'package:material_ui/material_ui.dart';
import '../widgets/desktop.dart';

/// Design tokens from the Claude Design handoff. Light values are the
/// "paper" palette of screens 02–20; dark values follow the design's
/// dark-mode mapping table (black + gold).
@immutable
class Sk extends ThemeExtension<Sk> {
  const Sk({
    required this.dark,
    required this.bg,
    required this.page,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.line,
    required this.lineSoft,
    required this.border,
    required this.soft,
    required this.card,
    required this.accent,
    required this.onAccent,
    required this.accentSub,
    required this.accentHi,
    required this.accentTrack,
    required this.gold,
    required this.mushafGold,
    required this.gold2,
    required this.banner,
    required this.marker,
    required this.markerInk,
    required this.edge,
    required this.hl,
    required this.body,
    required this.body2,
    required this.errBg,
    required this.errInk,
  });

  final bool dark;
  final Color bg, page, ink, muted, faint, line, lineSoft, border, soft, card;
  final Color accent, onAccent, accentSub, accentHi, accentTrack;
  final Color gold, mushafGold, gold2, banner, marker, markerInk, edge, hl;
  final Color body, body2, errBg, errInk;

  static const light = Sk(
    dark: false,
    bg: Color(0xFFF6F2EA),
    page: Color(0xFFFCF6EA),
    ink: Color(0xFF1E2420),
    muted: Color(0xFF6B6A62),
    faint: Color(0xFF8A877D),
    line: Color(0xFFE1D9C8),
    lineSoft: Color(0xFFE6DFD0),
    border: Color(0xFFD6CDBA),
    soft: Color(0xFFEDE7DA),
    card: Color(0xFFFBF9F4),
    accent: Color(0xFF2F5A4B),
    onAccent: Color(0xFFF6F2EA),
    accentSub: Color(0xFFC9D6CE),
    accentHi: Color(0xFFD9B97E),
    accentTrack: Color(0x33F6F2EA),
    gold: Color(0xFFB08A4E),
    mushafGold: Color(0xFF9E7440),
    gold2: Color(0xFFA27B45),
    banner: Color(0xFFF6EBD6),
    marker: Color(0xFFFBF3E3),
    markerInk: Color(0xFF6E5420),
    edge: Color(0xFFC8A26B),
    hl: Color(0xFFE4DCC4),
    body: Color(0xFF2A2F2B),
    body2: Color(0xFF4A4E48),
    errBg: Color(0xFFF3DCD2),
    errInk: Color(0xFF8A3B2A),
  );

  static const darkGold = Sk(
    dark: true,
    bg: Color(0xFF000000),
    page: Color(0xFF000000),
    ink: Color(0xFFECEBE7),
    muted: Color(0xFF8E8E93),
    faint: Color(0xFF6E6E73),
    line: Color(0xFF38383A),
    lineSoft: Color(0xFF2C2C2E),
    border: Color(0xFF3A3A3C),
    soft: Color(0xFF1C1C1E),
    card: Color(0xFF1C1C1E),
    accent: Color(0xFFC9A038),
    onAccent: Color(0xFF000000),
    accentSub: Color(0xFF3A2E12),
    accentHi: Color(0xFF000000),
    accentTrack: Color(0x330C0B09),
    gold: Color(0xFFC9A038),
    mushafGold: Color(0xFFC9A038),
    gold2: Color(0xFFB8912F),
    banner: Color(0xFF0B0A07),
    marker: Color(0xFF1C1C1E),
    markerInk: Color(0xFFF0D68A),
    edge: Color(0xFF6E5A2A),
    hl: Color(0xFF3A3016),
    body: Color(0xFFEBEBF0),
    body2: Color(0xFFC7C7CC),
    errBg: Color(0xFF3A1E17),
    errInk: Color(0xFFE59A80),
  );

  /// Neutral palette for the settings and tools pages: black, raised dark grey
  /// cards and grey text in dark mode (system greys in light mode), no gold.
  Sk get neutral => dark
      ? Sk(
          dark: true, bg: const Color(0xFF000000), page: page, ink: const Color(0xFFF2F2F7), muted: const Color(0xFF8E8E93),
          faint: const Color(0xFF6E6E73), line: const Color(0xFF38383A), lineSoft: const Color(0xFF2C2C2E), border: const Color(0xFF3A3A3C),
          soft: const Color(0xFF2C2C2E), card: const Color(0xFF1C1C1E), accent: const Color(0xFF8E8E93), onAccent: const Color(0xFF000000),
          accentSub: const Color(0xFF3A3A3C), accentHi: const Color(0xFF000000), accentTrack: const Color(0x33000000),
          gold: const Color(0xFF8E8E93), mushafGold: mushafGold, gold2: const Color(0xFF8E8E93), banner: banner, marker: marker,
          markerInk: markerInk, edge: edge, hl: const Color(0xFF3A3A3C), body: const Color(0xFFEBEBF0), body2: const Color(0xFFC7C7CC),
          errBg: errBg, errInk: errInk,
        )
      : Sk(
          dark: false, bg: const Color(0xFFF2F2F7), page: page, ink: const Color(0xFF1C1C1E), muted: const Color(0xFF6E6E73),
          faint: const Color(0xFF8E8E93), line: const Color(0xFFE5E5EA), lineSoft: const Color(0xFFEDEDF0), border: const Color(0xFFD1D1D6),
          soft: const Color(0xFFE5E5EA), card: const Color(0xFFFFFFFF), accent: const Color(0xFF1C1C1E), onAccent: const Color(0xFFFFFFFF),
          accentSub: const Color(0xFFD1D1D6), accentHi: const Color(0xFFFFFFFF), accentTrack: const Color(0x33FFFFFF),
          gold: const Color(0xFF6E6E73), mushafGold: mushafGold, gold2: const Color(0xFF6E6E73), banner: banner, marker: marker,
          markerInk: markerInk, edge: edge, hl: const Color(0xFFE5E5EA), body: const Color(0xFF1C1C1E), body2: const Color(0xFF3A3A3C),
          errBg: errBg, errInk: errInk,
        );

  /// Mushaf page tint (Settings → اللون); the title frame and badge follow the tint.
  Sk withPage(Color c) => copyWith(page: c, banner: Color.lerp(c, mushafGold, .10)!, marker: Color.lerp(c, Colors.white, .35)!);

  @override
  Sk copyWith({Color? page, Color? banner, Color? marker}) => Sk(
        dark: dark, bg: bg, page: page ?? this.page, ink: ink, muted: muted, faint: faint,
        line: line, lineSoft: lineSoft, border: border, soft: soft, card: card, accent: accent,
        onAccent: onAccent, accentSub: accentSub, accentHi: accentHi, accentTrack: accentTrack,
        gold: gold, mushafGold: mushafGold, gold2: gold2, banner: banner ?? this.banner, marker: marker ?? this.marker,
        markerInk: markerInk, edge: edge, hl: hl, body: body, body2: body2, errBg: errBg, errInk: errInk,
      );

  /// Colour of the reading-stop mark (علامة التوقف) on the ayah marker.
  static const stopGreen = Color(0xFF2A8A6A);

  @override
  Sk lerp(Sk? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// Gives [child] the neutral palette (see [Sk.neutral]).
class NeutralTheme extends StatelessWidget {
  const NeutralTheme({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context);
    final n = th.extension<Sk>()!.neutral;
    return Theme(
      data: th.copyWith(extensions: [n], scaffoldBackgroundColor: n.bg),
      child: ColoredBox(color: n.bg, child: child),
    );
  }
}

extension SkContext on BuildContext {
  Sk get sk => Theme.of(this).extension<Sk>()!;
  bool get isMaterial => Theme.of(this).platform == TargetPlatform.android;
}

/// Page background choices from Settings → اللون (the black swatch selects dark mode).
const pageTints = [
  Color(0xFFFCF6EA), // ورقي
  Color(0xFFEAF4EA), // أخضر فاتح
  Color(0xFFDDEBF6), // أزرق فاتح
  Color(0xFFF5F2EF), // أبيض
  Color(0xFFFBEEEC), // وردي
];

const kSans = 'IBMPlexSansArabic';
const kAmiri = 'Amiri';
const kAmiriQuran = 'AmiriQuran';
const kUthmani = 'UthmanicHafs';

ThemeData buildTheme(Sk t) {
  final base = ThemeData(
    brightness: t.dark ? Brightness.dark : Brightness.light,
    useMaterial3: true,
    fontFamily: kSans,
    scaffoldBackgroundColor: t.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: t.accent,
      brightness: t.dark ? Brightness.dark : Brightness.light,
      primary: t.accent,
      onPrimary: t.onAccent,
      surface: t.bg,
      onSurface: t.ink,
    ),
    extensions: [t],
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: t.ink, displayColor: t.ink, fontFamily: kSans),
    dividerColor: t.line,
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      ...base.pageTransitionsTheme.builders,
      for (final p in [TargetPlatform.windows, TargetPlatform.linux, TargetPlatform.macOS]) p: const DesktopPageTransitions(),
    }),
    textSelectionTheme: TextSelectionThemeData(cursorColor: t.accent, selectionColor: t.hl, selectionHandleColor: t.accent),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.ink,
      contentTextStyle: TextStyle(color: t.bg, fontFamily: kSans, fontSize: 14),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Text style helpers mirroring the prototype's CSS shorthands.
TextStyle amiri(double size, {Color? color, FontWeight w = FontWeight.w700, double? height}) =>
    TextStyle(fontFamily: kAmiri, fontSize: size, fontWeight: w, color: color, height: height);

TextStyle sans(double size, {Color? color, FontWeight w = FontWeight.w400, double? height}) =>
    TextStyle(fontFamily: kSans, fontSize: size, fontWeight: w, color: color, height: height);

TextStyle quranText(double size, {Color? color, double height = 2}) =>
    TextStyle(fontFamily: kUthmani, fontSize: size, color: color, height: height);
