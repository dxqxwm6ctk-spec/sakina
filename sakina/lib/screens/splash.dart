import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../theme/tokens.dart';
import '../l10n/tr.dart';

/// Animated splash (≈4.5 s), a port of the prototype's CSS keyframes:
/// star spin-in, rings, rising particles, moon → crescent cut, gold pulse,
/// name reveal with a light sweep, then zoom/blur/fade into the app.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double t = 0; // seconds since start
  bool _done = false;

  static const _outAt = 3.9, _end = 4.5;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) {
      setState(() => t = e.inMicroseconds / 1e6);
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

  /// Progress of an animation with the given delay and duration (fill-mode both).
  double seg(double delay, double dur, [Curve c = _ease]) => c.transform(((t - delay) / dur).clamp(0.0, 1.0));
  double lin(double delay, double dur) => ((t - delay) / dur).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final sk = context.sk;
    final size = MediaQuery.sizeOf(context);
    final k = size.width / 390;
    final cy = size.height / 2 - 90;

    // skStar: 0% op0 s.25 r-120 · 55% op1 · 100% op.16 s1 r0
    final ps = lin(.1, 1.6), es = _ease.transform(ps);
    final starOp = ps < .55 ? ps / .55 : 1 - (ps - .55) / .45 * .84;
    final star = Positioned(
      left: size.width / 2 - 115,
      top: cy - 115,
      child: Opacity(
        opacity: t < .1 ? 0 : starOp.clamp(0, 1),
        child: Transform.rotate(
          angle: -120 * (1 - es) * math.pi / 180,
          child: Transform.scale(
            scale: .25 + .75 * es,
            child: SizedBox(
              width: 230,
              height: 230,
              child: Stack(children: [
                for (final r in [0.0, 45.0])
                  Positioned.fill(
                    child: Transform.rotate(
                      angle: r * math.pi / 180,
                      child: Container(decoration: BoxDecoration(border: Border.all(color: sk.gold, width: 1.5))),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );

    Widget ring(double s, double o, double d) {
      final p = seg(d, 1.8);
      return Positioned(
        left: size.width / 2 - s / 2,
        top: cy - s / 2,
        child: Opacity(
          opacity: p,
          child: Transform.scale(
            scale: .7 + .3 * p,
            child: Container(
              width: s,
              height: s,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: sk.gold.withValues(alpha: o))),
            ),
          ),
        ),
      );
    }

    final dots = <Widget>[];
    for (var i = 0; i < 16; i++) {
      final x = ((i * 37) % 100) / 100, s = 2.0 + (i % 3);
      final dur = 2.4 + (i % 5) * .35, delay = .8 + (i % 7) * .22;
      if (t < delay) continue;
      final ph = ((t - delay) % dur) / dur;
      final eo = Curves.easeOut.transform(ph);
      final op = ph < .25 ? ph / .25 : 1 - (ph - .25) / .75;
      dots.add(Positioned(
        left: (60 + x * 270) * k,
        bottom: 180.0 + (i * 23) % 120 + 220 * eo,
        child: Opacity(
          opacity: op.clamp(0, 1),
          child: Transform.scale(
            scale: .6 + .4 * eo,
            child: Container(width: s, height: s, decoration: BoxDecoration(color: sk.gold, shape: BoxShape.circle)),
          ),
        ),
      ));
    }

    // Moon: glow, pulse, disc and the sliding cut that turns it into a crescent.
    final pg = lin(.5, 1.8), eg = _ease.transform(pg);
    final glowOp = pg < .45 ? pg / .45 : 1 - (pg - .45) / .55 * .55;
    final pp = seg(1.35, 1.3, Curves.easeOut);
    final pd = lin(.45, .9);
    // Clamp: float division can land at 1.0000000000000002, which Curve.transform asserts against.
    final discScale = pd < .7
        ? .3 + (1.06 - .3) * _ease.transform((pd / .7).clamp(0.0, 1.0))
        : 1.06 - .06 * _ease.transform(((pd - .7) / .3).clamp(0.0, 1.0));
    final pc = seg(1.15, .9, const Cubic(.7, 0, .2, 1));
    final moon = SizedBox(
      width: 140,
      height: 140,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned(
          left: -40,
          top: -40,
          right: -40,
          bottom: -40,
          child: Opacity(
            opacity: t < .5 ? 0 : glowOp.clamp(0, 1),
            child: Transform.scale(
              scale: .4 + .8 * eg,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [sk.gold.withValues(alpha: .35), sk.gold.withValues(alpha: 0)], stops: const [0, .65]),
                ),
              ),
            ),
          ),
        ),
        if (t >= 1.35)
          Opacity(
            opacity: .7 * (1 - pp),
            child: Transform.scale(
              scale: .5 + 2.1 * pp,
              child: Container(
                  width: 110, height: 110, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: sk.gold, width: 1.5))),
            ),
          ),
        Opacity(
          opacity: pd,
          child: CustomPaint(
            size: const Size(112, 112),
            // Disc minus a circle sliding in from the right = the crescent (skDisc + skCut).
            painter: _MoonPainter(color: sk.gold, scale: discScale, cut: 90 * (1 - pc)),
          ),
        ),
      ]),
    );

    // Name: right-to-left reveal with letter-spacing tightening, then a gold sweep.
    final pr = seg(1.7, 1, const Cubic(.6, 0, .2, 1));
    final sh = seg(2.5, 1.4, Curves.easeInOut);
    final name = ClipRect(
      clipper: _RevealClipper(pr),
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) {
          final centre = r.width * (1.3 - 1.6 * sh);
          final band = r.width * .35;
          return LinearGradient(colors: [sk.ink, sk.gold, sk.ink], stops: const [0, .5, 1])
              .createShader(Rect.fromLTWH(centre - band, 0, band * 2, r.height));
        },
        child: Text(tr('سَكِينة'),
            style: TextStyle(fontFamily: kAmiri, fontWeight: FontWeight.w700, fontSize: 60, height: 1.2, color: sk.ink, letterSpacing: 6 * (1 - pr))),
      ),
    );

    Widget fade(double d, double dur, Widget c) {
      final p = seg(d, dur);
      return Opacity(opacity: p, child: Transform.translate(offset: Offset(0, 10 * (1 - p)), child: c));
    }

    final content = Stack(children: [
      star,
      ring(300, .14, .3),
      ring(460, .08, .5),
      ...dots,
      Positioned.fill(
        child: Column(children: [
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -90),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                moon,
                const SizedBox(height: 26),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: name),
                const SizedBox(height: 14),
                Container(height: 1, width: 36 * seg(2.4, .8), color: sk.gold2),
                const SizedBox(height: 14),
                fade(2.6, .9, Text(tr('مصحف · تلاوة · حفظ'), style: sans(13, color: sk.muted).copyWith(letterSpacing: .5))),
              ]),
            ),
          ),
          fade(
            2.9,
            1,
            Padding(
              padding: EdgeInsets.fromLTRB(40, 0, 40, 58 + MediaQuery.paddingOf(context).bottom * .3),
              child: Column(children: [
                Text('هُوَ ٱلَّذِىٓ أَنزَلَ ٱلسَّكِينَةَ فِى قُلُوبِ ٱلْمُؤْمِنِينَ',
                    textAlign: TextAlign.center, style: TextStyle(fontFamily: kAmiriQuran, fontSize: 19, height: 2, color: sk.muted)),
                Text(tr('الفتح · ٤'), style: sans(11, color: sk.muted.withValues(alpha: .7))),
              ]),
            ),
          ),
        ]),
      ),
    ]);

    // skOut: fade, zoom and blur into the app.
    final po = Curves.easeIn.transform(((t - _outAt) / (_end - _outAt)).clamp(0.0, 1.0));
    Widget out = ColoredBox(color: sk.bg, child: content);
    if (po > 0) {
      out = Opacity(
        opacity: 1 - po,
        child: Transform.scale(
          scale: 1 + .12 * po,
          child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 8 * po, sigmaY: 8 * po), child: out),
        ),
      );
    }
    return IgnorePointer(ignoring: po > .5, child: Material(type: MaterialType.transparency, child: out));
  }
}

class _RevealClipper extends CustomClipper<Rect> {
  _RevealClipper(this.p);
  final double p;
  @override
  Rect getClip(Size s) => Rect.fromLTRB(s.width * (1 - p), -20, s.width, s.height + 20);
  @override
  bool shouldReclip(_RevealClipper o) => o.p != p;
}

class _MoonPainter extends CustomPainter {
  _MoonPainter({required this.color, required this.scale, required this.cut});
  final Color color;
  final double scale, cut;
  @override
  void paint(Canvas canvas, Size s) {
    // Geometry from the design: disc 100px at (6,6); cut 88px at (36,0) in a 112px box.
    const c = Offset(56, 56);
    final disc = Path()..addOval(Rect.fromCircle(center: c, radius: 50 * scale));
    final bite = Path()..addOval(Rect.fromLTWH(36 + cut, 0, 88, 88));
    final clip = Path()..addRect(Offset.zero & s);
    canvas.drawPath(Path.combine(PathOperation.intersect, Path.combine(PathOperation.difference, disc, bite), clip), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MoonPainter o) => o.scale != scale || o.cut != cut || o.color != color;
}
