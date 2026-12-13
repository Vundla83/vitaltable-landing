import 'package:flutter/material.dart';

import '../tokens.dart';

/// Header for a multi-step flow: a back button, "Step 2 of 5", and a thin
/// progress bar. The step text is a live region so a change is announced.
class VtStepHeader extends StatelessWidget {
  const VtStepHeader({
    super.key,
    required this.step,
    required this.total,
    this.onBack,
    this.label,
  });

  /// 1-based.
  final int step;
  final int total;
  final VoidCallback? onBack;

  /// Shown instead of "Step n of total", for example "Review".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fraction = total <= 0 ? 0.0 : (step / total).clamp(0.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: VtSpace.x14),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              onBack == null ? VtSpace.gutter : VtSpace.x2,
              0,
              VtSpace.gutter,
              VtSpace.x1,
            ),
            child: Row(
              children: [
                if (onBack != null) ...[
                  IconButton(
                    onPressed: onBack,
                    tooltip: 'Back',
                    color: c.ink,
                    constraints: const BoxConstraints(
                      minWidth: kVtMinTap,
                      minHeight: kVtMinTap,
                    ),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: VtSpace.x1),
                ],
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      label ?? 'Step $step of $total',
                      style: VtText.caption.copyWith(color: c.muted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: VtSpace.gutter),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(VtRadius.full),
              child: ColoredBox(
                color: c.sunken,
                child: AnimatedFractionallySizedBox(
                  duration: VtMotion.of(context, VtMotion.screen),
                  curve: VtMotion.curve,
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: fraction,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.brand,
                      borderRadius: BorderRadius.circular(VtRadius.full),
                    ),
                    child: const SizedBox(height: 4),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
