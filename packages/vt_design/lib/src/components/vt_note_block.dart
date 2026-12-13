import 'package:flutter/material.dart';

import '../tokens.dart';

/// A quiet inset note under a day. With [warn] it becomes the amber
/// "Check the label" variant; both carry an icon and a written heading.
class VtNoteBlock extends StatelessWidget {
  const VtNoteBlock({
    super.key,
    required this.text,
    this.warn = false,
    this.label = 'Note',
  });

  final String text;
  final bool warn;

  /// The heading of a note that is not a warning.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fg = warn ? c.caution : c.ink;

    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: warn ? c.cautionContainer : c.sunken,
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
              Icon(
                warn ? Icons.warning_amber_rounded : Icons.info_outline,
                color: fg,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      warn ? 'Check the label' : label,
                      style: VtText.caption.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                    Text(text, style: VtText.body.copyWith(color: fg)),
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
