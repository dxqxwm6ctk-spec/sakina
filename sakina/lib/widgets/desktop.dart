import 'package:material_ui/material_ui.dart';

import '../util/platform.dart';

/// A desktop window wide enough for the side rail and a centred column.
bool desktopWide(BuildContext context) => isDesktop && MediaQuery.sizeOf(context).width >= 820;

/// Keeps a phone-shaped screen at a readable width in the middle of a desktop window.
class DesktopColumn extends StatelessWidget {
  const DesktopColumn({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (!isDesktop || size.width <= maxWidth) return child;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        // Sheets and dialogs opened from here measure the column, not the window.
        child: MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(maxWidth, size.height)), child: child),
      ),
    );
  }
}

/// Desktop: a pushed screen keeps the same centred column over the window's
/// background, so settings, adhkar and the rest do not stretch across it.
class DesktopPageTransitions extends PageTransitionsBuilder {
  const DesktopPageTransitions();
  static const _base = FadeForwardsPageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final framed = route.isFirst || !desktopWide(context)
        ? child
        : ColoredBox(color: Theme.of(context).scaffoldBackgroundColor, child: DesktopColumn(child: child));
    return _base.buildTransitions(route, context, animation, secondaryAnimation, framed);
  }
}
