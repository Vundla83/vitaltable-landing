import 'package:flutter/material.dart';

import '../tokens.dart';

/// The bar pinned to the bottom of a screen that holds its main action.
/// Pads for the bottom safe area.
class VtStickyBar extends StatelessWidget {
  const VtStickyBar({super.key, required this.child, this.plain = false});

  final Widget child;

  /// Without the top hairline and shadow, for screens whose content does
  /// not scroll under the bar (the welcome screen).
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.canvas,
        border: plain ? null : Border(top: BorderSide(color: c.line)),
        boxShadow: plain ? null : c.e2,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VtSpace.gutter,
            vertical: VtSpace.x3,
          ),
          child: child,
        ),
      ),
    );
  }
}
