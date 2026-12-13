import 'package:flutter/material.dart';

import '../tokens.dart';

/// A pill that toggles. Selected chips gain a tick as well as a tint, and
/// announce "selected" to screen readers.
class VtChoiceChip extends StatelessWidget {
  const VtChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fg = selected ? c.onBrandContainer : c.ink;
    const shape = StadiumBorder();

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: VtMotion.of(context, VtMotion.state),
        curve: VtMotion.curve,
        decoration: ShapeDecoration(
          color: selected ? c.brandContainer : c.surface,
          shape: StadiumBorder(
            side: BorderSide(color: selected ? c.brand : c.lineStrong),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kVtMinTap),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  selected ? VtSpace.x3 : VtSpace.x4,
                  10,
                  VtSpace.x4,
                  10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      Icon(Icons.check, size: 18, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        style: VtText.label.copyWith(color: fg),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
