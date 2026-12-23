import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/recitation_follow.dart';
import '../../theme/tokens.dart';

/// Colours of the word-by-word recitation tracking.
class FollowColors {
  const FollowColors._(this.fresh, this.read, this.hint, this.bar, this.glass, this.glassEdge, this.glassShadow);

  /// A word as it appears, before it settles into [read].
  final Color fresh;
  final Color read, hint, bar, glass, glassEdge, glassShadow;

  factory FollowColors.of(Sk t) => FollowColors._(
        t.ink,
        t.dark ? const Color(0xFF9DA6FF) : const Color(0xFF3A35B5),
        t.mushafGold,
        t.ink.withValues(alpha: t.dark ? .17 : .13),
        Colors.white.withValues(alpha: t.dark ? .16 : .5),
        Colors.white.withValues(alpha: t.dark ? .38 : .95),
        Colors.black.withValues(alpha: t.dark ? .45 : .16),
      );
}

/// Where the tracking has got to on screen, as a running position among the
/// session's words: 12.4 is four tenths of the way through word 12.
///
/// The model hands over several words at a time, so the position runs after
/// [RecitationFollow.pos] smoothly, uncovering the words one after another
/// instead of all at once. It ticks only while something is moving.
class FollowFront extends ChangeNotifier {
  FollowFront._() {
    RecitationFollow.I.addListener(_onSession);
  }
  static final I = FollowFront._();

  static const _hold = .7, _fade = .9; // seconds a word stays fresh, then turns to its read colour
  static const _wake = .3; // seconds for the capsule to come and go

  late final Ticker _ticker = Ticker(_tick, debugLabel: 'FollowFront');
  Duration _last = Duration.zero;
  double _now = 0;
  double at = 0;

  /// How present the capsule is, 0..1: it shows only while listening.
  double glow = 0;

  /// Words already uncovered → when.
  final Map<int, double> _shownAt = {};

  void _onSession() {
    final f = RecitationFollow.I;
    final target = f.pos.toDouble();
    // A new session, the place where the reader began, or going back to re-read:
    // go straight there.
    final fresh = f.words.isEmpty || (f.pos > 0 && f.words[f.pos - 1].state == WordState.pending);
    if (fresh || f.pos == 0) {
      _shownAt.clear();
      at = target;
    } else {
      _shownAt.removeWhere((i, _) => i >= f.words.length || f.words[i].state == WordState.pending);
      if (target < at) at = target;
    }
    // No page on screen to move on.
    if (!hasListeners) {
      _ticker.stop();
      at = target;
      glow = _glowTarget;
      return;
    }
    if (_moving && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    notifyListeners();
  }

  double get _glowTarget => RecitationFollow.I.active ? 1 : 0;

  bool get _moving => at < RecitationFollow.I.pos || glow != _glowTarget || _shownAt.values.any((t) => _now - t < _hold + _fade);

  void _tick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, .05);
    _last = elapsed;
    _now += dt;
    final target = RecitationFollow.I.pos.toDouble();
    if (at < target) {
      // Faster the further behind it is, so it never trails the reader.
      final next = math.min(target, at + dt * math.max(4.5, (target - at) * 2.8));
      for (var i = at.floor(); i < next.floor(); i++) {
        _shownAt.putIfAbsent(i, () => _now);
      }
      at = next;
    }
    final g = _glowTarget;
    glow = g > glow ? math.min(g, glow + dt / _wake) : math.max(g, glow - dt / _wake);
    if (!_moving) _ticker.stop();
    notifyListeners();
  }

  /// How much of word [i] is uncovered, from its right edge: 0..1.
  double reveal(int i) {
    final ws = RecitationFollow.I.words;
    if (i >= ws.length || ws[i].state == WordState.pending) return 0;
    if (_shownAt.containsKey(i)) return 1;
    return (at - i).clamp(0.0, 1.0);
  }

  /// How far word [i] has turned from fresh ink to its read colour: 0..1.
  double settled(int i) {
    final t = _shownAt[i];
    if (t == null) return at > i + 1 ? 1 : 0;
    return ((_now - t - _hold) / _fade).clamp(0.0, 1.0);
  }
}

/// One word of the page while a recitation is followed: a bar in its place
/// until it is recited ([hidden]), then the word, uncovered from the right.
/// Takes exactly the room a [Text] of the same style takes.
class FollowWordGlyph extends LeafRenderObjectWidget {
  const FollowWordGlyph({super.key, required this.glyph, required this.index, required this.style, required this.hidden, required this.colors});
  final String glyph;
  final int index; // among the session's words
  final TextStyle style;
  final bool hidden;
  final FollowColors colors;

  @override
  RenderFollowWord createRenderObject(BuildContext context) => RenderFollowWord()..update(this, _style(context), MediaQuery.textScalerOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderFollowWord renderObject) =>
      renderObject.update(this, _style(context), MediaQuery.textScalerOf(context));

  TextStyle _style(BuildContext context) => DefaultTextStyle.of(context).style.merge(style);
}

class RenderFollowWord extends RenderBox {
  FollowWordGlyph? _w;
  TextStyle _style = const TextStyle();
  final _tp = TextPainter(textDirection: TextDirection.rtl);
  Color? _color;
  bool _uncovered = false;
  (double, double)? _drawn; // (reveal, settled) as last painted

  void update(FollowWordGlyph w, TextStyle style, TextScaler scaler) {
    final old = _w;
    _w = w;
    if (old?.glyph != w.glyph || _style != style || _tp.textScaler != scaler) {
      _style = style;
      _tp.textScaler = scaler;
      _color = null;
      markNeedsLayout();
    }
    if (old?.hidden != w.hidden || old?.glyph != w.glyph) markNeedsSemanticsUpdate();
    markNeedsPaint();
  }

  void _setColor(Color c) {
    if (_color == c) return;
    _color = c;
    _tp
      ..text = TextSpan(text: _w!.glyph, style: _style.copyWith(color: c))
      ..layout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    FollowFront.I.addListener(_onFront);
  }

  @override
  void detach() {
    FollowFront.I.removeListener(_onFront);
    super.detach();
  }

  @override
  void dispose() {
    _tp.dispose();
    super.dispose();
  }

  void _onFront() {
    final f = FollowFront.I, i = _w!.index;
    final now = (f.reveal(i), f.settled(i));
    if (now != _drawn) markNeedsPaint();
    if ((now.$1 >= 1) != _uncovered) {
      _uncovered = now.$1 >= 1;
      markNeedsSemanticsUpdate();
    }
  }

  @override
  void performLayout() {
    _setColor(_color ?? _w!.colors.fresh);
    size = constraints.constrain(_tp.size);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    _setColor(_color ?? _w!.colors.fresh);
    return constraints.constrain(_tp.size);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    // A hidden word is not given away to a screen reader either.
    if (_w!.hidden && FollowFront.I.reveal(_w!.index) < 1) return;
    config
      ..isSemanticBoundary = false
      ..label = _w!.glyph
      ..textDirection = TextDirection.rtl;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final w = _w!, c = w.colors, f = FollowFront.I;
    final r = f.reveal(w.index), s = f.settled(w.index);
    _drawn = (r, s);
    final ws = RecitationFollow.I.words;
    final hinted = w.index < ws.length && ws[w.index].state == WordState.hinted;
    final canvas = context.canvas;
    if (w.hidden && r < 1) {
      final h = math.min(size.height * .5, 13.0);
      final inset = math.min(1.5, size.width * .06);
      final bar = RRect.fromRectAndRadius(
        Rect.fromLTWH(offset.dx + inset, offset.dy + (size.height - h) / 2, size.width - inset * 2, h),
        Radius.circular(h * .38),
      );
      canvas.save();
      if (r > 0) canvas.clipRect(Rect.fromLTRB(bar.left, bar.top, offset.dx + size.width * (1 - r), bar.bottom));
      canvas.drawRRect(bar, Paint()..color = c.bar);
      canvas.restore();
      if (r == 0) return;
    }
    _setColor(hinted ? c.hint : (r < 1 ? c.fresh : Color.lerp(c.fresh, c.read, s)!));
    if (!w.hidden || r >= 1) {
      _tp.paint(canvas, offset);
      return;
    }
    // Uncovering: the word fades in behind a soft edge moving to the left. The
    // marks of a word reach outside its box, so the layer is taller and wider.
    final area = (offset & size).inflate(size.height);
    final soft = math.min(14.0, size.width * .5);
    final edge = offset.dx + size.width + soft - (size.width + soft * 2) * r;
    canvas.saveLayer(area, Paint());
    _tp.paint(canvas, offset);
    canvas.drawRect(
      area,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(Offset(edge - soft, 0), Offset(edge + soft, 0), const [Color(0x00000000), Color(0xFF000000)]),
    );
    canvas.restore();
  }
}

/// The glass capsule riding just ahead of the reader, over one line of words.
/// It glides from word to word; moving to another line, it fades out at the end
/// of the one and in at the start of the other.
class FollowCapsulePainter extends CustomPainter {
  FollowCapsulePainter({required this.row, required this.words, required this.colors, required this.hidden}) : super(repaint: FollowFront.I);
  final GlobalKey row;

  /// Session word index → its child in the row.
  final Map<int, int> words;
  final FollowColors colors;

  /// Over a word that shows, the glass is thinner, to keep it easy to read.
  final bool hidden;

  @override
  void paint(Canvas canvas, Size size) {
    final f = FollowFront.I;
    if (f.glow <= 0 || words.isEmpty) return;
    final i = f.at.floor(), u = Curves.easeInOut.transform(f.at - i);
    final a = words[i], b = words[i + 1];
    if (a == null && (b == null || u == 0)) return;
    final box = row.currentContext?.findRenderObject();
    if (box is! RenderFlex) return;
    final ra = a == null ? null : _rect(box, a), rb = b == null ? null : _rect(box, b);
    final Rect rect;
    var alpha = f.glow;
    if (ra != null && rb != null) {
      rect = Rect.lerp(ra, rb, u)!;
    } else if (ra != null) {
      rect = ra.shift(Offset(-ra.width * .5 * u, 0));
      alpha *= 1 - u;
    } else if (rb != null) {
      rect = rb.shift(Offset(rb.width * .5 * (1 - u), 0));
      alpha *= u;
    } else {
      return;
    }
    if (alpha <= 0) return;
    Color fade(Color c) => c.withValues(alpha: c.a * alpha);
    final h = math.min(size.height * .74, 36.0);
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(rect.center.dx, size.height / 2), width: math.max(rect.width + 10, h), height: h),
      Radius.circular(h / 2),
    );
    // The shadow stays outside, so the glass itself is clear.
    canvas.save();
    canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect(pill.outerRect.inflate(16)), Path()..addRRect(pill)));
    canvas.drawRRect(
      pill.shift(const Offset(0, 2)),
      Paint()
        ..color = fade(colors.glassShadow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();
    canvas.drawRRect(
      pill,
      Paint()
        ..shader = ui.Gradient.linear(
          pill.outerRect.topCenter,
          pill.outerRect.bottomCenter,
          [for (final k in hidden ? const [1.0, .5] : const [.35, .15]) fade(colors.glass.withValues(alpha: colors.glass.a * k))],
        ),
    );
    canvas.drawRRect(
      pill.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = fade(colors.glassEdge),
    );
  }

  static Rect? _rect(RenderFlex row, int n) {
    var child = row.firstChild;
    for (var k = 0; k < n && child != null; k++) {
      child = row.childAfter(child);
    }
    return child == null ? null : (child.parentData as FlexParentData).offset & child.size;
  }

  @override
  bool shouldRepaint(FollowCapsulePainter old) => true;
}
