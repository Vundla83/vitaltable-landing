import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// A full-width checklist row (shopping list item). Checked rows get a
/// ticked box and struck-through text, and are exposed as a checkbox.
/// Includes the screen gutter, so place it edge to edge. With large text
/// [trailing] goes under the label, so the label keeps the full width.
class VtChecklistRow extends StatelessWidget {
  const VtChecklistRow({
    super.key,
    required this.label,
    this.trailing,
    required this.checked,
    required this.onTap,
    this.gutter = VtSpace.gutter,
  });

  final String label;
  final String? trailing;
  final bool checked;
  final VoidCallback onTap;

  /// Space at each side of the content; see [VtSpace.gutterFor].
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final trailing = this.trailing;
    final duration = VtMotion.of(context, VtMotion.press);
    final scaler = MediaQuery.textScalerOf(context);
    final large = vtLargeText(context);
    final name = Text(
      label,
      style: VtText.body.copyWith(
        fontWeight: FontWeight.w500,
        fontVariations: const [FontVariation('wght', 500)],
        color: checked ? c.muted : c.ink,
        decoration: checked ? TextDecoration.lineThrough : TextDecoration.none,
        decorationColor: c.muted,
      ),
    );
    final quantity = trailing == null || trailing.isEmpty
        ? null
        : Text(
            trailing,
            textAlign: large ? TextAlign.start : TextAlign.end,
            style: VtText.caption.copyWith(color: c.muted),
          );

    return Semantics(
      container: true,
      checked: checked,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          highlightColor: c.sunken,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: VtSpace.x14),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: gutter,
                  vertical: large ? VtSpace.x3 : VtSpace.x2,
                ),
                child: Row(
                  crossAxisAlignment: large
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      // Level with the first line of a large label.
                      margin: large
                          ? EdgeInsets.only(
                              top: math.max(0, (scaler.scale(24) - 26) / 2),
                            )
                          : EdgeInsets.zero,
                      duration: duration,
                      curve: VtMotion.curve,
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: checked ? c.brand : c.surface,
                        borderRadius: BorderRadius.circular(VtRadius.s),
                        border: Border.all(
                          color: checked ? c.brand : c.lineStrong,
                          width: 2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: checked
                          ? Icon(Icons.check, size: 16, color: c.onBrand)
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: quantity == null
                          ? name
                          : large
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [name, quantity],
                            )
                          : Row(
                              children: [
                                Expanded(child: name),
                                const SizedBox(width: VtSpace.x3),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: math.min(
                                      200,
                                      MediaQuery.sizeOf(context).width * 0.34,
                                    ),
                                  ),
                                  child: quantity,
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
