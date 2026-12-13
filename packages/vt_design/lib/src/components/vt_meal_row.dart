import 'package:flutter/material.dart';

import '../meal.dart';
import '../icons.dart';
import '../tokens.dart';

/// One meal in a day: slot marker and name, the dish, and its description
/// clamped to four lines with a "Show more" toggle when it runs longer.
class VtMealRow extends StatefulWidget {
  const VtMealRow({super.key, required this.meal, this.showDivider = true});

  final Meal meal;

  /// Hairline under the row; [VtDaySection] turns it off for the last meal.
  final bool showDivider;

  static const int clampLines = 4;

  @override
  State<VtMealRow> createState() => _VtMealRowState();
}

class _VtMealRowState extends State<VtMealRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final meal = widget.meal;
    final description = meal.description.trim();
    final descriptionStyle = VtText.bodyL.copyWith(color: c.ink);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: widget.showDivider
            ? Border(bottom: BorderSide(color: c.line))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VtSpace.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                VtSlotIcon(slot: meal.slot),
                const SizedBox(width: VtSpace.x2),
                Expanded(
                  child: Text(
                    MealSlot.label(meal.slot),
                    style: VtText.caption.copyWith(
                      color: c.muted,
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(meal.name, style: VtText.titleS.copyWith(color: c.ink)),
            if (description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: VtSpace.x1),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final painter = TextPainter(
                      text: TextSpan(
                        text: description,
                        style: descriptionStyle,
                      ),
                      maxLines: VtMealRow.clampLines,
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                    )..layout(maxWidth: constraints.maxWidth);
                    final long = painter.didExceedMaxLines;
                    painter.dispose();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          description,
                          style: descriptionStyle,
                          maxLines: _open ? null : VtMealRow.clampLines,
                          overflow: _open ? null : TextOverflow.ellipsis,
                        ),
                        if (long)
                          TextButton(
                            onPressed: () => setState(() => _open = !_open),
                            style: TextButton.styleFrom(
                              foregroundColor: c.brand,
                              minimumSize: const Size(0, kVtMinTap),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.padded,
                              alignment: AlignmentDirectional.centerStart,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(VtRadius.s),
                              ),
                              textStyle: VtText.label.copyWith(
                                decoration: TextDecoration.underline,
                              ),
                            ),
                            child: Text(_open ? 'Show less' : 'Show more'),
                          ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
