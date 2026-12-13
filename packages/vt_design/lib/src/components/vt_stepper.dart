import 'package:flutter/material.dart';

import '../tokens.dart';

/// A large number with round "Decrease" and "Increase" buttons. The value
/// never leaves [min]..[max]; the button at a limit is disabled.
class VtStepper extends StatelessWidget {
  const VtStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  void _step(int delta) {
    final next = (value + delta).clamp(min, max);
    if (next != value) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _RoundButton(
          icon: Icons.remove,
          label: 'Decrease',
          onTap: value > min ? () => _step(-1) : null,
        ),
        const SizedBox(width: VtSpace.x5),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 96),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: VtText.numeral.copyWith(
                    color: c.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: VtSpace.x5),
        _RoundButton(
          icon: Icons.add,
          label: 'Increase',
          onTap: value < max ? () => _step(1) : null,
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      label: label,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: c.surface,
          shape: CircleBorder(side: BorderSide(color: c.lineStrong)),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: VtSpace.x14,
              child: Icon(icon, color: c.ink),
            ),
          ),
        ),
      ),
    );
  }
}
