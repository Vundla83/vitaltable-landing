import 'package:flutter/material.dart';

import '../icons.dart';
import '../tokens.dart';
import 'vt_button.dart';

/// Centred empty or error state: a round mark, a title, a line of body
/// text and one action. Without an [icon] the mark holds the logo; with
/// [error] it uses the error colours.
class VtEmptyState extends StatelessWidget {
  const VtEmptyState({
    super.key,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.error = false,
  });

  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final body = this.body;
    final actionLabel = this.actionLabel;
    final defaultIcon = error ? Icons.warning_amber_rounded : null;
    final markIcon = icon ?? defaultIcon;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, VtSpace.x14, 28, VtSpace.x6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: error ? c.errorContainer : c.brandContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: markIcon == null
                ? const VtLogoMark(size: 40)
                : Icon(
                    markIcon,
                    size: 32,
                    color: error ? c.error : c.onBrandContainer,
                  ),
          ),
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: VtText.titleM.copyWith(color: c.ink),
            ),
          ),
          if (body != null && body.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              body,
              textAlign: TextAlign.center,
              style: VtText.body.copyWith(color: c.muted),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 22),
            VtButton(label: actionLabel, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}
