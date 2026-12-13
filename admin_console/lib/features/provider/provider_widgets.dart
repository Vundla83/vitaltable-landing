import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/models.dart';

const viewOnlyReason = 'You have view-only access';

const semiBold = TextStyle(
  fontWeight: FontWeight.w600,
  fontVariations: [FontVariation('wght', 600)],
);

/// The one-line state of a provider, as the list and the detail panel show
/// it. Tone is never the only signal: the words say it.
(String text, AcTone tone, IconData icon) providerStatus(AiProvider p) {
  final test = p.test;
  final failed = p.key != null && test != null && !test.ok;
  final unreachable = failed && test.errorKind == 'unreachable';
  if (p.isActive) {
    return failed
        ? ('Active, but failing', AcTone.bad, Icons.warning_amber_rounded)
        : ('Active', AcTone.ok, Icons.check);
  }
  if (p.key == null) return ('No key saved', AcTone.neutral, Icons.key);
  if (failed) {
    return (
      p.isFallback
          ? (unreachable ? 'Fallback, not reachable' : 'Fallback, key failing')
          : (unreachable ? 'Not reachable' : 'Key failed its test'),
      AcTone.bad,
      Icons.warning_amber_rounded,
    );
  }
  if (test == null) return ('Not tested yet', AcTone.warn, Icons.info_outline);
  if (p.isFallback) return ('Fallback', AcTone.ok, Icons.refresh);
  return ('Ready', AcTone.neutral, Icons.check);
}

class ProviderStatusPill extends StatelessWidget {
  const ProviderStatusPill(this.provider, {super.key});

  final AiProvider provider;

  @override
  Widget build(BuildContext context) {
    final (text, tone, icon) = providerStatus(provider);
    return AcPill(text, tone: tone, icon: icon);
  }
}

/// A drop-down styled like the console's inputs. [label] is its accessible
/// name; a null [onChanged] disables it.
class ProviderSelect<T> extends StatelessWidget {
  const ProviderSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.disabledReason,
  });

  final String label;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final enabled = onChanged != null;
    final style = VtText.body.copyWith(color: enabled ? c.ink : c.muted);
    final box = Semantics(
      container: true,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: kAcControl),
        padding: const EdgeInsets.only(left: 14, right: 8),
        decoration: BoxDecoration(
          color: enabled ? c.surface : c.sunken,
          border: Border.all(color: enabled ? c.lineStrong : c.line),
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            isDense: false,
            icon: Icon(Icons.expand_more, color: c.muted),
            style: style,
            dropdownColor: c.surface,
            focusColor: c.sunken,
            borderRadius: BorderRadius.circular(VtRadius.m),
            onChanged: enabled
                ? (v) {
                    if (v != null && v != value) onChanged!(v);
                  }
                : null,
            items: [
              for (final (v, text) in options)
                DropdownMenuItem<T>(
                  value: v,
                  child: Text(text, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
        ),
      ),
    );
    final reason = disabledReason;
    return !enabled && reason != null
        ? Tooltip(message: reason, child: box)
        : box;
  }
}

/// One provider in the list: name, model and state. The chosen one has a
/// brand outline and is announced as selected.
class ProviderListItem extends StatelessWidget {
  const ProviderListItem({
    super.key,
    required this.provider,
    required this.modelLabel,
    required this.selected,
    required this.onTap,
  });

  final AiProvider provider;
  final String modelLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(VtRadius.m),
      side: BorderSide(
        color: selected ? c.brand : c.line,
        width: selected ? 2 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: c.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: c.sunken,
          focusColor: c.sunken,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  provider.name,
                  style: VtText.label.copyWith(color: c.ink, height: 1.5),
                ),
                const SizedBox(height: 4),
                Text(
                  modelLabel,
                  style: VtText.caption.copyWith(color: c.muted),
                ),
                const SizedBox(height: 4),
                ProviderStatusPill(provider),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Label-and-figure pairs in as many columns as fit (each at least 140
/// wide), like the mockup's `.facts` grid.
class FactGrid extends StatelessWidget {
  const FactGrid(this.facts, {super.key});

  final List<(String label, String value)> facts;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 24.0;
        final columns = math.max(
          1,
          math.min(facts.length, ((box.maxWidth + gap) / (140 + gap)).floor()),
        );
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 20,
          children: [
            for (final (label, value) in facts)
              SizedBox(
                width: width,
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: VtText.caption.copyWith(color: c.muted),
                      ),
                      Text(
                        value,
                        style: VtText.titleM.copyWith(
                          color: c.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A large figure followed by muted words: "$14.21 against your $15.00
/// warning level".
class BigFigure extends StatelessWidget {
  const BigFigure(this.figure, this.rest, {super.key});

  final String figure;
  final String rest;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final small = AcBreakpoints.stacked(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: figure,
            style: VtText.titleL.copyWith(
              color: c.ink,
              fontSize: small ? 26 : 30,
              height: small ? 32 / 26 : 36 / 30,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(text: ' $rest'),
        ],
      ),
      style: VtText.body.copyWith(color: c.muted),
    );
  }
}

/// An icon and a line of text, for the key and connection lines.
class IconLine extends StatelessWidget {
  const IconLine({
    super.key,
    required this.icon,
    required this.child,
    this.color,
  });

  final Widget icon;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: IconTheme.merge(
          data: IconThemeData(size: 20, color: color ?? context.vt.muted),
          child: icon,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(child: child),
    ],
  );
}

/// A sub-heading inside the detail panel.
class SubHeading extends StatelessWidget {
  const SubHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: VtText.label.copyWith(color: context.vt.ink, height: 1.5),
    ),
  );
}
