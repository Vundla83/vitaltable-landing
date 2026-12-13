import 'package:flutter/material.dart';

import '../tokens.dart';

enum VtBannerKind { info, caution, error }

/// An inline message box. Each kind has its own icon as well as colour.
class VtBanner extends StatelessWidget {
  const VtBanner({
    super.key,
    required this.text,
    this.kind = VtBannerKind.info,
  });

  final String text;
  final VtBannerKind kind;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final (Color bg, Color fg, IconData icon) = switch (kind) {
      VtBannerKind.info => (c.sunken, c.ink, Icons.info_outline),
      VtBannerKind.caution => (
        c.cautionContainer,
        c.caution,
        Icons.warning_amber_rounded,
      ),
      VtBannerKind.error => (c.errorContainer, c.error, Icons.error_outline),
    };

    return Semantics(
      container: true,
      liveRegion: kind == VtBannerKind.error,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: fg),
              const SizedBox(width: VtSpace.x3),
              Expanded(
                child: Text(text, style: VtText.body.copyWith(color: fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
