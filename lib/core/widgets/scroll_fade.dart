import 'package:flutter/material.dart';

/// Adds a soft bottom fade over [child] whenever its scrollable has more
/// content below the fold.
///
/// The fade is painted *over* the bottom of the scroll viewport (not part of
/// the scroll content), so it hints "there is more" without hiding the fact
/// that content continues behind the pinned action bar. It listens to both
/// scroll updates and metrics changes, so it appears as soon as the viewport
/// is laid out and disappears at the end of the list.
class ScrollFade extends StatefulWidget {
  final Widget child;

  /// Height of the gradient. Kept small so it never obscures a whole row.
  final double height;

  const ScrollFade({super.key, required this.child, this.height = 28});

  @override
  State<ScrollFade> createState() => _ScrollFadeState();
}

class _ScrollFadeState extends State<ScrollFade> {
  bool _moreBelow = false;

  bool _update(ScrollMetrics metrics) {
    final more = metrics.extentAfter > 4;
    if (more != _moreBelow && mounted) {
      // Scroll notifications arrive during layout/build; defer the state
      // change to the end of the frame to avoid setState-during-build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && more != _moreBelow) {
          setState(() => _moreBelow = more);
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final fadeColor =
        Theme.of(context).bottomSheetTheme.backgroundColor ??
        Theme.of(context).colorScheme.surfaceContainerLow;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _update(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _update(n.metrics),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: widget.height,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  key: const ValueKey('scroll-fade'),
                  opacity: _moreBelow ? 1 : 0,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 140),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          fadeColor.withValues(alpha: 0),
                          fadeColor.withValues(alpha: 0.92),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
