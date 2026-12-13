import 'package:flutter/material.dart';

import '../tokens.dart';

/// A single-choice card: behaves as a radio item. The chosen card gets a
/// filled, ticked radio and a heavier border as well as a tint.
class VtOptionCard extends StatelessWidget {
  const VtOptionCard({
    super.key,
    required this.title,
    this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final duration = VtMotion.of(context, VtMotion.state);
    final fg = selected ? c.onBrandContainer : c.ink;
    final description = this.description;
    // The border thickens when selected; the padding gives the pixel back
    // so the content does not shift.
    final double borderWidth = selected ? 2 : 1;
    final radius = BorderRadius.circular(VtRadius.m);

    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: AnimatedContainer(
        duration: duration,
        curve: VtMotion.curve,
        decoration: BoxDecoration(
          color: selected ? c.brandContainer : c.surface,
          borderRadius: radius,
          border: Border.all(
            color: selected ? c.brand : c.lineStrong,
            width: borderWidth,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: 64 - borderWidth * 2),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: VtSpace.x4 + 1 - borderWidth,
                  vertical: VtSpace.x3 + 1 - borderWidth,
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      curve: VtMotion.curve,
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? c.brand : Colors.transparent,
                        border: Border.all(
                          color: selected ? c.brand : c.lineStrong,
                          width: 2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: selected
                          ? Icon(Icons.check, size: 14, color: c.onBrand)
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title, style: VtText.label.copyWith(color: fg)),
                          if (description != null && description.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                description,
                                style: VtText.caption.copyWith(
                                  color: selected ? fg : c.muted,
                                ),
                              ),
                            ),
                        ],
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
