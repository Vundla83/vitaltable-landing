import 'package:flutter/material.dart';

import '../tokens.dart';

/// The three-tab bottom navigation: Plans, Shopping, Profile. Every tab is
/// labelled; the current tab has a pill behind a filled icon.
class VtBottomNav extends StatelessWidget {
  const VtBottomNav({super.key, required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  static const labels = ['Plans', 'Shopping', 'Profile'];

  static const _icons = [
    (Icons.calendar_today_outlined, Icons.calendar_today),
    (Icons.shopping_basket_outlined, Icons.shopping_basket),
    (Icons.person_outline, Icons.person),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            VtSpace.x2,
            6,
            VtSpace.x2,
            VtSpace.x1,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: _Tab(
                    label: labels[i],
                    icon: i == index ? _icons[i].$2 : _icons[i].$1,
                    selected: i == index,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fg = selected ? c.onBrandContainer : c.muted;
    final radius = BorderRadius.circular(VtRadius.m);

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: VtSpace.x14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: VtSpace.x1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: VtMotion.of(context, VtMotion.state),
                    curve: VtMotion.curve,
                    width: 60,
                    height: 30,
                    decoration: BoxDecoration(
                      color: selected ? c.brandContainer : Colors.transparent,
                      borderRadius: BorderRadius.circular(VtRadius.full),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, color: fg),
                  ),
                  const SizedBox(height: 2),
                  // Three labels share the width; larger text would break
                  // words across lines.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: VtText.caption.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
