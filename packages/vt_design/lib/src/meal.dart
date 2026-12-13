import 'package:flutter/foundation.dart';

/// Meal slots, in display order.
abstract final class MealSlot {
  static const breakfast = 'breakfast';
  static const lunch = 'lunch';
  static const dinner = 'dinner';
  static const snack = 'snack';

  static const all = [breakfast, lunch, dinner, snack];

  static String label(String slot) => switch (slot) {
        breakfast => 'Breakfast',
        lunch => 'Lunch',
        dinner => 'Dinner',
        snack => 'Snack',
        _ => slot,
      };
}

@immutable
class Meal {
  const Meal({required this.slot, required this.name, this.description = ''});

  /// One of [MealSlot.all].
  final String slot;
  final String name;
  final String description;
}

@immutable
class DayPlan {
  const DayPlan({required this.day, required this.meals, this.note});

  /// 1-based day number.
  final int day;
  final List<Meal> meals;
  final String? note;
}
