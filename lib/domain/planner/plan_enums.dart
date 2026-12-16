/// Enums of the meal plan. Stored by name (D-020): add values freely, never
/// rename one.
library;

import 'day.dart';

/// The meals of a day, in the order they're eaten.
enum MealSlot {
  breakfast('Breakfast', 8),
  lunch('Lunch', 12),
  dinner('Dinner', 18),
  snack('Snack', 15);

  const MealSlot(this.label, this.usualHour);
  final String label;

  /// When the meal is usually eaten (8:00, 12:00, 18:00, 15:00): the
  /// planner checks against it that prep ahead can still start in time
  /// (D-051). Prep reminders (1e) are meant to start from it too.
  final int usualHour;

  /// When this meal on [day] is usually eaten, in local time.
  DateTime timeOn(Day day) => DateTime(day.year, day.month, day.day, usualHour);

  /// The slot a meal-type tag stands for ("Dinner" → dinner), if any.
  static MealSlot? fromTagName(String name) {
    final n = name.trim().toLowerCase();
    for (final s in values) {
      if (n == s.name || n == '${s.name}s') return s;
    }
    return null;
  }

  /// The meal to offer first when adding a recipe tagged for [tagged]
  /// meals: dinner, unless it's only tagged for others (then the first of
  /// those, breakfast before lunch before a snack).
  static MealSlot usual(Set<MealSlot> tagged) =>
      tagged.isEmpty || tagged.contains(dinner)
      ? dinner
      : values.firstWhere(tagged.contains);
}

/// What happens at a planned meal.
enum MealMode {
  /// Cook [recipe].
  cook('Cook'),

  /// Eat the extra servings of another planned meal ("cook once, eat
  /// twice").
  leftovers('Leftovers'),

  /// Something from the freezer (Phase 3 links it to what's there).
  frozen('From the freezer'),
  eatOut('Eat out'),

  /// Nothing planned on purpose.
  skip('Skip');

  const MealMode(this.label);
  final String label;
}

/// Whether a planned meal happened.
enum MealStatus { planned, made, skipped }

/// Where a dinner's extra servings go (D-030). [auto]: the next day's lunch
/// when lunches are planned, else the next day's dinner.
enum LeftoverRule {
  auto('Automatic'),
  nextDayLunch("Next day's lunch"),
  nextDayDinner("Next day's dinner"),
  off('No leftovers');

  const LeftoverRule(this.label);
  final String label;

  /// The slot leftovers go to when [meals] are planned; null for none.
  MealSlot? targetFor(Set<MealSlot> meals) {
    final slot = switch (this) {
      auto => meals.contains(MealSlot.lunch) ? MealSlot.lunch : MealSlot.dinner,
      nextDayLunch => MealSlot.lunch,
      nextDayDinner => MealSlot.dinner,
      off => null,
    };
    return slot != null && meals.contains(slot) ? slot : null;
  }
}
