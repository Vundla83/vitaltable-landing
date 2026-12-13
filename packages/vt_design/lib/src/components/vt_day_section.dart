import 'package:flutter/material.dart';

import '../meal.dart';
import '../tokens.dart';
import 'vt_meal_row.dart';
import 'vt_note_block.dart';

/// One day of a plan: a "Day N" heading, its meals, and the day's note.
/// With [date] that is the heading and "Day N" goes under it; [today] marks
/// it in words.
class VtDaySection extends StatelessWidget {
  const VtDaySection({
    super.key,
    required this.day,
    this.date,
    this.today = false,
  });

  final DayPlan day;
  final String? date;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final note = day.note?.trim() ?? '';
    final meals = day.meals;
    final date = this.date;

    return Padding(
      padding: const EdgeInsets.only(top: VtSpace.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: VtSpace.x1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          date ?? 'Day ${day.day}',
                          style: VtText.titleM.copyWith(color: c.ink),
                        ),
                      ),
                      if (today)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(VtRadius.full),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            child: Text(
                              'Today',
                              style: VtText.caption.copyWith(
                                color: c.onAccent,
                                fontWeight: FontWeight.w600,
                                fontVariations: const [
                                  FontVariation('wght', 600),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (date != null)
                    Text(
                      'Day ${day.day}',
                      style: VtText.caption.copyWith(color: c.muted),
                    ),
                ],
              ),
            ),
          ),
          for (var i = 0; i < meals.length; i++)
            VtMealRow(meal: meals[i], showDivider: i < meals.length - 1),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: VtSpace.x1),
              child: VtNoteBlock(text: note),
            ),
        ],
      ),
    );
  }
}
