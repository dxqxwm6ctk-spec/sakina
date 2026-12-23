import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../l10n/tr.dart';

/// Rotated-square number badge (index rows, plan presets).
class DiamondNumber extends StatelessWidget {
  const DiamondNumber(this.n, {super.key, this.size = 34, this.square = 24, this.color, this.textStyle});
  final String n;
  final double size, square;
  final Color? color;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    if (context.isMaterial && textStyle == null) {
      return Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
        child: Text(n, style: sans(13, w: FontWeight.w600, color: t.ink)),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(width: square, height: square, decoration: BoxDecoration(border: Border.all(color: color ?? t.gold))),
        ),
        Text(n, style: textStyle ?? sans(12, w: FontWeight.w600, color: t.ink)),
      ]),
    );
  }
}

/// Small filled (or outlined) diamond: tab bar dot, sheet icons.
class Diamond extends StatelessWidget {
  const Diamond({super.key, this.size = 6, this.color, this.outline = false, this.stroke = 1.5});
  final double size, stroke;
  final Color? color;
  final bool outline;
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: math.pi / 4,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: outline ? null : (color ?? context.sk.gold),
            border: outline ? Border.all(color: color ?? context.sk.gold, width: stroke) : null,
          ),
        ),
      );
}

class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged, this.height = 40, this.fontSize = 13});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final double height, fontSize;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final (i, o) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(o.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: height,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: o.$1 == value ? (t.dark ? t.bg : t.card) : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: o.$1 == value && !t.dark ? const [BoxShadow(color: Color(0x0F000000), blurRadius: 2, offset: Offset(0, 1))] : null,
                ),
                child: Text(o.$2,
                    style: sans(fontSize, color: o.$1 == value ? t.ink : t.muted, w: o.$1 == value ? FontWeight.w600 : FontWeight.w400)),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// The design's 46×28 toggle.
class SkSwitch extends StatelessWidget {
  const SkSwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return GestureDetector(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 46,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(color: value ? t.accent : (t.dark ? t.line : t.border), borderRadius: BorderRadius.circular(14)),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          // RTL: "on" sits at the visual left, like the design (justify-content:flex-end)
          alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
          child: Container(width: 22, height: 22, decoration: const BoxDecoration(color: Color(0xFFFBF9F4), shape: BoxShape.circle)),
        ),
      ),
    );
  }
}

class SkChip extends StatelessWidget {
  const SkChip(this.label, {super.key, required this.selected, this.onTap, this.height = 34, this.fontSize = 12});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double height, fontSize;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final material = context.isMaterial;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? (material ? t.hl : t.ink) : Colors.transparent,
          border: selected && !material ? null : Border.all(color: selected ? t.hl : t.border),
          borderRadius: BorderRadius.circular(material ? 8 : height / 2),
        ),
        child: Text(label, style: sans(fontSize, color: selected ? (material ? t.ink : t.bg) : t.ink)),
      ),
    );
  }
}

/// Conic progress ring with an inner disc, as used across the design.
class Ring extends StatelessWidget {
  const Ring({super.key, required this.value, required this.size, this.thickness = 6, this.color, this.track, this.inner, this.child});
  final double value, size, thickness;
  final Color? color, track, inner;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(value.clamp(0, 1).toDouble(), color ?? t.accent, track ?? t.line),
        child: Padding(
          padding: EdgeInsets.all(thickness),
          child: Container(
            decoration: BoxDecoration(color: inner ?? t.bg, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.c, this.track);
  final double v;
  final Color c, track;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawOval(r, Paint()..color = track);
    // conic-gradient starts at 12 o'clock and runs clockwise
    if (v > 0) canvas.drawArc(r, -math.pi / 2, 2 * math.pi * v, true, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.c != c || o.track != track;
}

/// Filled pie (conic) used for partially memorised juz squares and the week row.
class Pie extends StatelessWidget {
  const Pie({super.key, required this.value, required this.color, required this.track, this.radius = 8, this.child});
  final double value, radius;
  final Color color, track;
  final Widget? child;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(painter: _PieRect(value, color, track), child: child),
      );
}

class _PieRect extends CustomPainter {
  _PieRect(this.v, this.c, this.t);
  final double v;
  final Color c, t;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = t);
    final d = math.sqrt(s.width * s.width + s.height * s.height);
    final r = Rect.fromCenter(center: s.center(Offset.zero), width: d, height: d);
    canvas.drawArc(r, -math.pi / 2, 2 * math.pi * v, true, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_PieRect o) => o.v != v || o.c != c;
}

/// Bordered group of rows (settings, more).
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children, this.filled = false});
  final List<Widget> children;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: filled ? t.card : null, border: Border.all(color: t.line), borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: t.lineSoft),
          c,
        ],
      ]),
    );
  }
}

class RowTile extends StatelessWidget {
  const RowTile({super.key, required this.label, this.value, this.trailing, this.onTap, this.height = 52, this.chevron = false, this.sub});
  final String label;
  final String? value, sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double height;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: sans(15, color: t.ink)),
              if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: sans(11, color: t.muted))),
            ]),
          ),
          if (value != null) Text(value!, style: sans(chevron ? 13 : 14, color: chevron ? t.faint : t.muted)),
          ?trailing,
          if (chevron) Padding(padding: const EdgeInsetsDirectional.only(start: 10), child: Text('‹', style: sans(16, color: t.faint))),
        ]),
      ),
    );
  }
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.action, this.onAction, this.size = 30});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Text(text, style: amiri(size, color: t.ink, height: 1.3))),
      if (action != null)
        GestureDetector(
          onTap: onAction,
          child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(action!, style: sans(13, color: t.accent))),
        ),
    ]);
  }
}

/// «رجوع · title · extra» header row for pushed screens.
class BackHeader extends StatelessWidget {
  const BackHeader({super.key, required this.title, this.back = 'رجوع', this.trailing, this.onBack});
  final String title, back;
  final Widget? trailing;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return SizedBox(
      height: 40,
      child: Row(children: [
        GestureDetector(
          onTap: onBack ?? () => Navigator.of(context).maybePop(),
          child: SizedBox(width: 72, child: Text(tr(back), style: sans(13, color: t.accent))),
        ),
        Expanded(child: Text(title, textAlign: TextAlign.center, style: sans(13, color: t.ink, w: FontWeight.w600))),
        SizedBox(width: 72, child: Align(alignment: AlignmentDirectional.centerEnd, child: trailing)),
      ]),
    );
  }
}

class UnderlineTabs extends StatelessWidget {
  const UnderlineTabs({super.key, required this.labels, required this.index, required this.onChanged, this.expand = false});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final bool expand;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final material = context.isMaterial || expand;
    Widget tab(int i) {
      final on = i == index;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(i),
        child: Container(
          height: material ? 48 : null,
          padding: EdgeInsets.only(bottom: material ? 0 : 12),
          alignment: material ? Alignment.bottomCenter : null,
          decoration: material ? null : BoxDecoration(border: on ? Border(bottom: BorderSide(color: t.gold, width: 2)) : null),
          child: material
              ? Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(labels[i], style: sans(14, color: on ? t.accent : t.muted, w: on ? FontWeight.w600 : FontWeight.w400)),
                  const SizedBox(height: 10),
                  Container(
                    width: 48,
                    height: 3,
                    decoration: BoxDecoration(color: on ? t.accent : Colors.transparent, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                  ),
                ])
              : Text(labels[i], style: sans(14, color: on ? t.ink : t.faint, w: on ? FontWeight.w600 : FontWeight.w400)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
      child: material
          ? Row(children: [for (var i = 0; i < labels.length; i++) Expanded(child: tab(i))])
          : Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < labels.length; i++) ...[if (i > 0) const SizedBox(width: 22), tab(i)]]),
    );
  }
}

/// Crescent logo: gold disc with an offset cut-out, as in the splash and «المزيد» card.
class Crescent extends StatelessWidget {
  const Crescent({super.key, required this.size, this.color, this.cut});
  final double size;
  final Color? color, cut;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _CrescentPainter(color ?? context.sk.gold));
}

class _CrescentPainter extends CustomPainter {
  _CrescentPainter(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final disc = Path()..addOval(Rect.fromLTWH(w * .08, 0, w * .9, w * .9));
    final bite = Path()..addOval(Rect.fromLTWH(w * .36, -w * .05, w * .8, w * .8));
    canvas.drawPath(Path.combine(PathOperation.difference, disc, bite), Paint()..color = c);
  }

  @override
  bool shouldRepaint(_CrescentPainter o) => o.c != c;
}

/// The bookmark ribbon shape (clip-path polygon from the design).
class Ribbon extends StatelessWidget {
  const Ribbon({super.key, required this.color, this.width = 14, this.height = 20, this.inner, this.notch = .76});
  final Color color;
  final Color? inner;
  final double width, height, notch;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, height), painter: _RibbonPainter(color, inner, notch));
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.c, this.inner, this.notch);
  final Color c;
  final Color? inner;
  final double notch;
  Path _shape(Rect r, double n) => Path()
    ..moveTo(r.left, r.top)
    ..lineTo(r.right, r.top)
    ..lineTo(r.right, r.bottom)
    ..lineTo(r.center.dx, r.top + r.height * n)
    ..lineTo(r.left, r.bottom)
    ..close();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(_shape(Offset.zero & s, notch), Paint()..color = c);
    if (inner != null) canvas.drawPath(_shape(Rect.fromLTWH((s.width - 8) / 2, 2, 8, s.height - 6), .70), Paint()..color = inner!);
  }

  @override
  bool shouldRepaint(_RibbonPainter o) => o.c != c || o.inner != inner;
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label, {super.key, this.onTap, this.height = 52, this.radius = 16, this.filled = true, this.fontSize = 16});
  final String label;
  final VoidCallback? onTap;
  final double height, radius, fontSize;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return Material(
      color: filled ? t.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: filled ? null : BoxDecoration(border: Border.all(color: t.border), borderRadius: BorderRadius.circular(radius)),
          child: Text(label, style: sans(fontSize, w: FontWeight.w600, color: filled ? t.onAccent : t.ink)),
        ),
      ),
    );
  }
}

/// Screen scaffold for pushed routes with the design's padding.
class SkScaffold extends StatelessWidget {
  const SkScaffold({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(22, 14, 22, 0), this.background});
  final Widget child;
  final EdgeInsets padding;
  final Color? background;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: background ?? context.sk.bg,
        body: SafeArea(bottom: false, child: Padding(padding: padding, child: child)),
      );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg, textDirection: L10n.dir), duration: const Duration(seconds: 2)));
}

String greeting(DateTime now) => now.hour < 12 ? tr('صباح الخير') : (now.hour < 17 ? tr('طاب يومك') : tr('مساء النور'));

String pagesLabel(num n) {
  final v = (n * 4).round() / 4;
  if (v == 1) return tr('صفحة واحدة');
  if (v == 2) return tr('صفحتان');
  if (v >= 3 && v <= 10 && v == v.roundToDouble()) return tr('{0} صفحات', [ar(v.round())]);
  final s = v == v.roundToDouble() ? v.round().toString() : v.toString();
  return tr('{0} صفحة', [ar(s)]);
}
