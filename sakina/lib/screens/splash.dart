import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/tr.dart';
import '../theme/tokens.dart';

/// Splash (≈1.9 s), «النجمة»: a line of light draws the eight-pointed star,
/// the crescent fills inside it, the name is written right to left with a
/// glint, and the star then opens as a window onto the app underneath.
/// A tap skips straight to the opening.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double t = 0; // seconds since start
  double _skip = 0; // time jumped ahead by a tap
  bool _done = false, _buzzed = false;

  static const _openAt = 1.35, _end = 1.9;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) {
      setState(() => t = e.inMicroseconds / 1e6 + _skip);
      if (!_buzzed && t >= .62) {
        _buzzed = true;
        HapticFeedback.lightImpact();
      }
      if (t >= _end && !_done) {
        _done = true;
        _ticker.stop();
        widget.onDone();
      }
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  static const _ease = Cubic(.2, .8, .2, 1);

  /// Progress of a step with the given start and length.
  double seg(double at, double dur, [Curve c = _ease]) => c.transform(((t - at) / dur).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final k = (size.width / 390).clamp(.85, 1.6);
    final center = Offset(size.width / 2, size.height * .42);
    final r = 70.0 * k;

    final draw = seg(0, .55, Curves.easeInOutCubic); // the star's outline
    final fill = seg(.3, .45); // circle, crescent and glow
    final write = seg(.6, .5, const Cubic(.6, 0, .25, 1)); // the name, right to left
    final tagline = seg(.9, .35);
    final open = seg(_openAt, _end - _openAt, Curves.easeInCubic); // the window opening
    final fadeOut = 1 - seg(_openAt, .25, Curves.easeOut);

    // The window grows from the star to beyond the screen's corners.
    final far = math.sqrt(size.width * size.width + size.height * size.height);
    final hole = open == 0 ? 0.0 : r * .9 + (far * 1.25 - r * .9) * open;

    // The splash sits above the app with no Scaffold: a transparent Material
    // gives its text a proper style (otherwise Flutter underlines it in yellow).
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (t < _openAt) _skip += _openAt - t;
      },
      child: Stack(children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _StarPainter(center: center, r: r, draw: draw, fill: fill * fadeOut, hole: hole, ring: open),
          ),
        ),
        // «مصحف يقين», written right to left with a glint running ahead of it.
        Positioned(
          left: 0,
          right: 0,
          top: center.dy + r + 34 * k,
          child: Opacity(
            opacity: fadeOut,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _Written(progress: write, size: 56 * k),
              SizedBox(height: 10 * k),
              Opacity(
                opacity: tagline,
                child: Text(tr('مصحف · تلاوة · حفظ'), style: sans(13 * k, color: const Color(0xFF9B9B9B)).copyWith(letterSpacing: 1)),
              ),
            ]),
          ),
        ),
        // The ayah of certainty (al-Hijr 99), quietly at the foot.
        Positioned(
          left: 24,
          right: 24,
          bottom: MediaQuery.paddingOf(context).bottom + 40,
          child: Opacity(
            opacity: tagline * fadeOut * .85,
            child: Text(
              'وَٱعۡبُدۡ رَبَّكَ حَتَّىٰ يَأۡتِيَكَ ٱلۡيَقِينُ',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: kAmiriQuran, fontSize: 15 * k, height: 2, color: const Color(0xFF7E7E7E)),
            ),
          ),
        ),
      ]),
      ),
    );
  }
}

const _gold = Color(0xFFE2BE76);

/// The name revealed from the right edge, with a soft bar of light at the edge.
class _Written extends StatelessWidget {
  const _Written({required this.progress, required this.size});
  final double progress, size;
  @override
  Widget build(BuildContext context) {
    final text = ShaderMask(
      shaderCallback: (b) => const LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: [Color(0xFFB98B3E), Color(0xFFFBE7B0), Color(0xFFC79A4A)],
        stops: [0, .45, 1],
      ).createShader(b),
      child: Text(
        'مصحف يقين',
        textDirection: TextDirection.rtl,
        style: TextStyle(fontFamily: kAmiri, fontWeight: FontWeight.w700, fontSize: size, height: 1.35, color: Colors.white),
      ),
    );
    return Stack(alignment: Alignment.center, children: [
        ClipRect(child: Align(alignment: Alignment.centerRight, widthFactor: progress, child: text)),
        if (progress > 0 && progress < 1)
          // The glint sits at the writing edge; its offset follows the revealed width.
          Positioned.fill(
            child: Align(
              alignment: Alignment.center,
              child: _Glint(progress: progress, size: size),
            ),
          ),
      ]);
  }
}

class _Glint extends StatelessWidget {
  const _Glint({required this.progress, required this.size});
  final double progress, size;
  @override
  Widget build(BuildContext context) {
    // Width of the written word, measured once at this size.
    final tp = TextPainter(
      text: TextSpan(text: 'مصحف يقين', style: TextStyle(fontFamily: kAmiri, fontWeight: FontWeight.w700, fontSize: size, height: 1.35)),
      textDirection: TextDirection.rtl,
    )..layout();
    final w = tp.width;
    // From the right edge (+w/2) to the left edge (−w/2).
    final x = w / 2 - w * progress;
    return Transform.translate(
      offset: Offset(x, 0),
      child: Container(
        width: 3,
        height: size * 1.05,
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3D0),
          borderRadius: BorderRadius.circular(2),
          boxShadow: [BoxShadow(color: const Color(0xFFF3D9A0).withValues(alpha: .6), blurRadius: 12, spreadRadius: 2)],
        ),
      ),
    );
  }
}

class _StarPainter extends CustomPainter {
  _StarPainter({required this.center, required this.r, required this.draw, required this.fill, required this.hole, required this.ring});
  final Offset center;
  final double r, draw, fill, hole, ring;

  static Path star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 16; i++) {
      final a = math.pi / 8 * i - math.pi / 2;
      final rr = i.isOdd ? r * .77 : r;
      final pt = c + Offset(rr * math.cos(a), rr * math.sin(a));
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    // Black, with a star-shaped window onto the app once it opens.
    if (hole > 0) {
      final bg = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(full)
        ..addPath(star(center, hole), Offset.zero);
      canvas.drawPath(bg, Paint()..color = Colors.black);
      // The window's gold edge, fading as it grows.
      canvas.drawPath(
        star(center, hole),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = _gold.withValues(alpha: (1 - ring).clamp(0.0, 1.0)),
      );
      return;
    }
    canvas.drawRect(full, Paint()..color = Colors.black);

    // Soft glow behind the emblem.
    if (fill > 0) {
      canvas.drawCircle(
        center,
        r * 2.6,
        Paint()
          ..shader = ui.Gradient.radial(center, r * 2.6, [
            const Color(0xFFC9A25A).withValues(alpha: .22 * fill),
            const Color(0xFFC9A25A).withValues(alpha: 0),
          ]),
      );
    }

    // The outline, drawn by a moving point of light.
    final outline = star(center, r);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _gold;
    if (draw >= 1) {
      canvas.drawPath(outline, stroke);
    } else if (draw > 0) {
      for (final m in outline.computeMetrics()) {
        final len = m.length * draw;
        canvas.drawPath(m.extractPath(0, len), stroke);
        final tip = m.getTangentForOffset(len)?.position;
        if (tip != null) {
          canvas.drawCircle(tip, 11, Paint()..color = const Color(0xFFF3D9A0).withValues(alpha: .22));
          canvas.drawCircle(tip, 3, Paint()..color = const Color(0xFFFFF3D0));
        }
      }
    }

    if (fill <= 0) return;
    // Inner ring.
    canvas.drawCircle(
      center,
      r * .56,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _gold.withValues(alpha: .45 * fill),
    );
    // Crescent, growing into place.
    final cr = r * .34 * (.6 + .4 * fill);
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: center, radius: cr)),
      Path()..addOval(Rect.fromCircle(center: center + Offset(cr * .42, -cr * .24), radius: cr * .84)),
    );
    canvas.drawPath(
      moon,
      Paint()
        ..shader = ui.Gradient.linear(center - Offset(cr, cr), center + Offset(cr, cr), [
          const Color(0xFFF7E2A6).withValues(alpha: fill),
          const Color(0xFFE0B866).withValues(alpha: fill),
          const Color(0xFFA97E36).withValues(alpha: fill),
        ], [0, .55, 1]),
    );
  }

  @override
  bool shouldRepaint(_StarPainter o) => o.draw != draw || o.fill != fill || o.hole != hole || o.ring != ring;
}
