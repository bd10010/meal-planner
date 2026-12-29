/// How many a shared dish feeds and how many servings to cook (5c-1,
/// D-281). Each person eating counts 1 serving, whatever their own
/// portion: portions stay on each phone and change only that person's
/// nutrition.
library;

import 'dart:math';

/// [people] eating a shared dish (at least 1, as every reader of
/// `planned_meals.people` expects) and its [servings]: one per person,
/// plus the people eating its leftovers on other days, plus the cook's
/// [extra] (which may be negative), and never fewer than 1.
({int people, int servings}) sharedServings({
  required int membersEating,
  required int guests,
  int leftoverPeople = 0,
  int extra = 0,
}) {
  final people = max<int>(1, membersEating + max<int>(0, guests));
  return (
    people: people,
    servings: max<int>(
      1,
      membersEating + max<int>(0, guests) + leftoverPeople + extra,
    ),
  );
}
