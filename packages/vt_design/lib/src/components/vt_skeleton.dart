import 'package:flutter/material.dart';

import '../tokens.dart';

/// A loading placeholder bar with a slow shimmer. The shimmer stops, and
/// the bar stays a flat tint, when the system asks to reduce motion.
class VtSkeleton extends StatefulWidget {
  const VtSkeleton({super.key, this.width, this.height = 12});

  /// Fills the available width when null.
  final double? width;
  final double height;

  @override
  State<VtSkeleton> createState() => _VtSkeletonState();
}

class _VtSkeletonState extends State<VtSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final radius = BorderRadius.circular(widget.height / 2);

    return ExcludeSemantics(
      child: SizedBox(
        width: widget.width ?? double.infinity,
        height: widget.height,
        child: still
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: c.sunken,
                  borderRadius: radius,
                ),
              )
            : AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      colors: [c.sunken, c.line, c.sunken],
                      stops: const [0, 0.5, 1],
                      transform: _Sweep(_controller.value),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Slides the highlight from just off the left edge to just off the right.
class _Sweep extends GradientTransform {
  const _Sweep(this.t);

  final double t;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues((2 * t - 1) * bounds.width, 0, 0);
}
