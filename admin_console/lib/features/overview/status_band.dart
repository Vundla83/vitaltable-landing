import 'package:flutter/material.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/models.dart';
import 'watch_common.dart';

/// The band at the top of Overview: is plan creation working, who writes
/// the plans, and what happens if that provider fails.
///
/// Three looks, from `status.state`: `ok` is the green band, `covered`
/// (the fallback has taken over) is amber, `down` is red. The headline and
/// the sentence under it come from the server.
class StatusBand extends StatelessWidget {
  const StatusBand({super.key, required this.status, required this.onOpen});

  final PlanStatus status;

  /// Called with the route the band's button leads to.
  final ValueChanged<String> onOpen;

  /// The button's wording and where it goes, by state.
  static (String label, String route) actionFor(String state) =>
      switch (state) {
        'down' => ('Fix it in AI provider', '/provider'),
        'covered' => ('Open AI provider', '/provider'),
        _ => ('Open plan health', '/health'),
      };

  /// "Plans are written by": the provider doing the work right now.
  static String writtenBy(PlanStatus s) {
    final fallback = s.fallback;
    if (s.state == 'down') return 'Nobody right now';
    if (s.state == 'covered' && fallback != null) {
      return '${fallback.name}, covering for ${s.active.name}';
    }
    final model = s.active.modelLabel;
    return model == null || model.isEmpty
        ? s.active.name
        : '${s.active.name}, $model';
  }

  /// "If that fails": what stands behind the provider doing the work.
  static String ifThatFails(PlanStatus s) {
    final fallback = s.fallback;
    if (fallback == null) return 'No fallback set';
    if (s.state == 'covered') return 'Nothing else is set';
    return s.state == 'down' ? '${fallback.name}, not working' : fallback.name;
  }

  static String firstTime(PlanStatus s) {
    final pct = s.firstTimePct;
    return pct == null ? 'No plans yet' : '${fmtOneDp(pct)}% of plans';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    final (Color bg, Color fg, Color soft, Color chip) = switch (status.state) {
      'covered' => (
        c.cautionContainer,
        c.caution,
        c.caution,
        c.caution.withValues(alpha: 0.10),
      ),
      'down' => (
        c.errorContainer,
        c.error,
        c.error,
        c.error.withValues(alpha: 0.10),
      ),
      _ => (c.band, c.onBand, c.onBandMuted, c.bandChip),
    };
    final (label, route) = actionFor(status.state);

    Widget fact(String name, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, style: VtText.caption.copyWith(color: soft)),
        Text(value, style: VtText.label.copyWith(color: fg, height: 1.5)),
      ],
    );

    final facts = Wrap(
      spacing: 36,
      runSpacing: 12,
      children: [
        fact('Plans are written by', writtenBy(status)),
        fact('If that fails', ifThatFails(status)),
        fact('Worked first time today', firstTime(status)),
      ],
    );

    final open = TextButton(
      onPressed: () => onOpen(route),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, kAcControl)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: WidgetStatePropertyAll(VtText.label),
        foregroundColor: WidgetStatePropertyAll(fg),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.hovered) || s.contains(WidgetState.pressed)
              ? chip
              : Colors.transparent,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStateProperty.resolveWith(
          (s) => BorderSide(
            color: fg,
            width: s.contains(WidgetState.focused) ? 3 : 1,
          ),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VtRadius.m),
          ),
        ),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );

    return Semantics(
      container: true,
      label: 'Plan creation status',
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(VtRadius.l),
        ),
        padding: EdgeInsets.all(stacked ? 18 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: ExcludeSemantics(
                    child: Icon(
                      status.state == 'ok'
                          ? Icons.check_circle_outline
                          : Icons.warning_amber_rounded,
                      size: 28,
                      color: fg,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          status.headline,
                          style: VtText.titleM.copyWith(color: fg),
                        ),
                      ),
                      if (status.detail.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: Text(
                            status.detail,
                            style: VtText.body.copyWith(color: soft),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: chip,
                borderRadius: BorderRadius.circular(VtRadius.m),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [facts, const SizedBox(height: 12), open],
                    )
                  : Row(
                      children: [
                        Expanded(child: facts),
                        const SizedBox(width: 16),
                        open,
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
