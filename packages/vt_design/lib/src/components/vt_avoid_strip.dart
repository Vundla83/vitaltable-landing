import 'package:flutter/material.dart';

import '../tokens.dart';

/// What the plan was asked to avoid, on the plan header band. It is only
/// what was asked for: nothing checks the plan, so it never reads as a
/// promise, and it always says to check. Sits on [VtColors.band], so it uses
/// the on-band colours.
class VtAvoidStrip extends StatelessWidget {
  const VtAvoidStrip({
    super.key,
    required this.foods,
    this.typed = false,
    this.subtitle,
  });

  /// As they should be shown. Never shortened.
  final List<String> foods;

  /// Some of them are in the person's own words.
  final bool typed;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final subtitle = this.subtitle;
    final base = VtText.body.copyWith(color: c.onBand);
    final strong = base.copyWith(
      fontWeight: FontWeight.w700,
      fontVariations: const [FontVariation('wght', 700)],
    );

    final spans = <InlineSpan>[];
    if (foods.isEmpty) {
      spans.add(
        const TextSpan(text: 'No foods to avoid are saved with this plan'),
      );
    } else {
      spans.add(
        TextSpan(text: 'You asked this plan to avoid${typed ? ':' : ''} '),
      );
      for (final (i, food) in foods.indexed) {
        if (i > 0) {
          spans.add(
            TextSpan(text: i == foods.length - 1 && !typed ? ' and ' : ', '),
          );
        }
        spans.add(TextSpan(text: food, style: strong));
      }
    }
    spans.add(const TextSpan(text: '. Check every meal and every label.'));
    final text = TextSpan(style: base, children: spans);

    return Semantics(
      container: true,
      label: [text.toPlainText(), ?subtitle].join(' '),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.bandChip,
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: VtSpace.x3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: c.onBand),
              const SizedBox(width: VtSpace.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(text),
                    if (subtitle != null && subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle,
                          style: VtText.caption.copyWith(color: c.onBandMuted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
