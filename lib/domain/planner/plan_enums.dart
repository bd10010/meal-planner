/// Enums of the meal plan. Stored by name (D-020): add values freely, never
/// rename one.
library;

import 'day.dart';

/// The meals of a day, in the order they're eaten.
enum MealSlot {
  breakfast('Breakfast', 8),

  /// Off by default; recipes tagged Brunch, Breakfast or Lunch fit it
  /// (D-110).
  brunch('Brunch', 11),
  lunch('Lunch', 12),
  dinner('Dinner', 18),
  snack('Snack', 15);

  const MealSlot(this.label, this.usualHour);
  final String label;

  /// When the meal is usually eaten (8:00, 11:00, 12:00, 18:00, 15:00): the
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

/// What a dish is in its meal (D-110): a main, or one of the dishes that
/// go with it. Only plans know it; once saved, a meal's dishes are its
/// rows in order (`planned_meals.position`).
enum DishCourse {
  main('Main'),
  side('Side'),
  dessert('Dessert'),
  drink('Drink'),

  /// A single item making up the meal in place of a main (D-108): a banana
  /// and a yogurt for breakfast.
  item('Item');

  const DishCourse(this.label);
  final String label;

  /// Whether a recipe with these course tag names (lower case) is this
  /// kind of dish. A main is any recipe that isn't only part of a meal
  /// (D-035); the others go by their course tag ("Side", "Dessert",
  /// "Drink"). Single items aren't told by tags (`PlannerRecipe.isItem`).
  bool fits(Set<String> courses, {required bool sideOnly}) => switch (this) {
    main => !sideOnly,
    side => courses.contains('side'),
    dessert => courses.contains('dessert'),
    drink => courses.contains('drink'),
    item => false,
  };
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

/// How much a plan leans on the food at home (D-420). Stored by name (D-020):
/// never rename one.
enum UseHome {
  off('Off'),

  /// Recipes that use it come up more, the sooner it goes off the more.
  prefer('Prefer'),

  /// Whatever uses the most of it nearly always wins, and leftovers in the
  /// freezer are eaten too.
  most('As much as possible');

  const UseHome(this.label);
  final String label;
}
