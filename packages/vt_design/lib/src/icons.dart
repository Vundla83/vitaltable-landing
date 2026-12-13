import 'package:flutter/material.dart';

import 'meal.dart' show MealSlot;
import 'tokens.dart';

/// The bowl-and-leaf brand mark. Decorative: carries no semantics.
class VtLogoMark extends StatelessWidget {
  const VtLogoMark({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _LogoPainter(bowl: c.brand, leaf: c.leaf),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.bowl, required this.leaf});

  final Color bowl;
  final Color leaf;

  @override
  void paint(Canvas canvas, Size size) {
    // Paths are the mockup's 48x48 SVG.
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);

    final leafPaint = Paint()..color = leaf;
    final small = Path()
      ..moveTo(23, 24)
      ..relativeCubicTo(-7.5, 0, -12, -4.5, -12, -12)
      ..relativeCubicTo(7.5, 0, 12, 4.5, 12, 12)
      ..close();
    final large = Path()
      ..moveTo(25, 24)
      ..relativeCubicTo(0, -10, 5, -15.5, 14, -16.5)
      ..relativeCubicTo(0, 10, -5, 15.5, -14, 16.5)
      ..close();
    canvas.drawPath(small, leafPaint);
    canvas.drawPath(large, leafPaint);

    final bowlPath = Path()
      ..moveTo(5, 27)
      ..lineTo(43, 27)
      ..arcToPoint(const Offset(5, 27), radius: const Radius.circular(19))
      ..close();
    canvas.drawPath(bowlPath, Paint()..color = bowl);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.bowl != bowl || old.leaf != leaf;
}

/// Small tinted circle marking a meal slot: sun for breakfast, leaf for
/// lunch, moon for dinner, a neutral mark for snacks. Decorative; the slot
/// name is always written next to it.
class VtSlotIcon extends StatelessWidget {
  const VtSlotIcon({super.key, required this.slot});

  /// One of [MealSlot.all].
  final String slot;

  static const double _size = 26;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final (IconData icon, Color bg, Color fg) = switch (slot) {
      MealSlot.breakfast => (
        Icons.wb_sunny_outlined,
        c.slotBreakfastBg,
        c.slotBreakfastFg,
      ),
      MealSlot.lunch => (Icons.eco_outlined, c.slotLunchBg, c.slotLunchFg),
      MealSlot.dinner => (
        Icons.nightlight_outlined,
        c.slotDinnerBg,
        c.slotDinnerFg,
      ),
      _ => (Icons.restaurant_outlined, c.sunken, c.muted),
    };
    return ExcludeSemantics(
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(icon, size: 16, color: fg),
      ),
    );
  }
}
