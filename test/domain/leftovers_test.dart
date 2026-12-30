import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/leftovers/leftovers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

final sat = Day(2026, 12, 19);

LeftoverDish dish(
  String title, {
  double left = 1,
  Day? until,
  PantryPlace place = PantryPlace.fridge,
  List<PlannedLeftover> plannedFor = const [],
}) => LeftoverDish(
  id: title,
  title: title,
  left: left,
  madeOn: sat,
  place: place,
  expiresOn: until,
  plannedFor: plannedFor,
);

/// What's left over (3a, D-350).
void main() {
  test('a meal leaves what nobody ate; the bit extra from rounding up '
      "isn't leftovers", () {
    expect(servingsLeftOver(cooked: 4, eaten: 1), 3);
    expect(servingsLeftOver(cooked: 3, eaten: 1.5), 1.5);
    expect(servingsLeftOver(cooked: 2, eaten: 1.5), 0);
    expect(servingsLeftOver(cooked: 1, eaten: 2), 0);
  });

  test('a date in the fridge, none in the freezer', () {
    expect(leftoverKeepsUntil(PantryPlace.fridge, sat, 3), sat.add(3));
    expect(leftoverKeepsUntil(PantryPlace.freezer, sat, 3), isNull);
  });

  test('use soon first (2 days or fewer, and past), then fridge and freezer, '
      'by date', () {
    final sections = leftoverSections([
      dish('Curry', until: sat.add(4)),
      dish('Soup', place: PantryPlace.freezer),
      dish('Chili', until: sat.add(2)),
      dish('Stew', until: sat.add(3)),
      dish('Pasta', until: sat.add(-1)),
    ], sat);
    expect(
      [
        for (final (title, list) in sections)
          (title, [for (final d in list) d.title].join(', ')),
      ],
      [
        ('Use soon', 'Pasta, Chili'),
        ('Fridge', 'Stew, Curry'),
        ('Freezer', 'Soup'),
      ],
    );
  });

  test('one tap eats what today\'s meal needs, else 1, and never more than '
      'there is', () {
    PlannedLeftover meal(Day day, double servings) =>
        (mealId: 'm', day: day, slot: MealSlot.lunch, servings: servings);
    expect(dish('A', left: 3).bite(sat), 1);
    expect(dish('A', left: 0.5).bite(sat), 0.5);
    final planned = dish(
      'A',
      left: 3,
      plannedFor: [meal(sat.add(-1), 1), meal(sat, 2), meal(sat.add(1), 1.5)],
    );
    expect(planned.bite(sat), 2);
    expect(planned.nextMeal(sat)!.day, sat);
    // Another day's meal isn't the one being eaten.
    expect(planned.bite(sat.add(2)), 1);
    expect(planned.nextMeal(sat.add(1))!.servings, 1.5);
  });
}
