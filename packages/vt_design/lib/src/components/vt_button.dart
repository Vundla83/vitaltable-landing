import 'package:flutter/material.dart';

import '../tokens.dart';

enum VtButtonKind { primary, secondary, text, destructive }

/// The app's button. Full width and at least 52 high (48 for [text]); grows
/// with the label at large text sizes.
///
/// While [loading] the label stays, a small spinner replaces the icon and
/// taps are ignored. Set [expand] to false to size to the label, for example
/// inside a `Row`.
class VtButton extends StatelessWidget {
  const VtButton({
    super.key,
    required this.label,
    this.onPressed,
    this.kind = VtButtonKind.primary,
    this.loading = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final VtButtonKind kind;
  final bool loading;
  final IconData? icon;
  final bool expand;

  static const double minHeight = 52;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final enabled = onPressed != null;

    final (Color bg, Color fg, Color pressed) = switch (kind) {
      VtButtonKind.primary => (c.brand, c.onBrand, c.brandPressed),
      VtButtonKind.secondary => (c.surface, c.ink, c.sunken),
      VtButtonKind.text => (Colors.transparent, c.brand, c.brandContainer),
      VtButtonKind.destructive => (c.error, c.onError, c.error),
    };
    // A loading button keeps its colours; only a button with no action
    // looks disabled.
    final Color restBg = enabled
        ? bg
        : switch (kind) {
            VtButtonKind.text => Colors.transparent,
            VtButtonKind.secondary => c.surface,
            _ => c.sunken,
          };
    final Color restFg = enabled ? fg : c.muted;
    final BorderSide side = kind == VtButtonKind.secondary
        ? BorderSide(color: enabled ? c.lineStrong : c.line)
        : BorderSide.none;

    final button = TextButton(
      onPressed: enabled && !loading ? onPressed : null,
      style: ButtonStyle(
        animationDuration: VtMotion.of(context, VtMotion.press),
        minimumSize: WidgetStatePropertyAll(
          Size(0, kind == VtButtonKind.text ? kVtMinTap : minHeight),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: VtSpace.x5, vertical: VtSpace.x3),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: WidgetStatePropertyAll(VtText.label),
        foregroundColor: WidgetStatePropertyAll(restFg),
        iconColor: WidgetStatePropertyAll(restFg),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed) ? pressed : restBg,
        ),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.focused) ||
                  states.contains(WidgetState.hovered)
              ? restFg.withValues(alpha: 0.08)
              : Colors.transparent,
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VtRadius.m),
            side: side,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading) ...[
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: restFg,
                semanticsLabel: 'Loading',
              ),
            ),
            const SizedBox(width: VtSpace.x2),
          ] else if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: VtSpace.x2),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
