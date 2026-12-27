import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';

/// Restaurant food in plans (D-180): a main at the meals it's ticked for,
/// nothing added to it, never cooked for leftovers.

final mon = Day(2026, 12, 21);
final week = PlanPeriod(mon, mon.add(6));

/// McDonald's Cheeseburger, ticked for Lunch.
const burger = PlannerRecipe(
  id: 'burger',
  title: "McDonald's Cheeseburger",
  servings: 1,
  mealSlots: {MealSlot.lunch},
  eatenOut: true,
  kcal: 300,
  cents: 279,
);

const salad = PlannerRecipe(
  id: 'salad',
  title: 'Side salad',
  courses: {'side'},
  isSide: true,
  sideOnly: true,
  kcal: 80,
);

/// A home recipe for lunch and dinner (untagged).
const chili = PlannerRecipe(id: 'chili', title: 'Chili', kcal: 450);

void main() {
  test('a main at the meals it is ticked for, and no other', () {
    final r = generatePlan(
      settings: const PlanSettings(
        meals: {MealSlot.lunch, MealSlot.dinner},
        people: 1,
        leftovers: LeftoverRule.off,
      ),
      period: week,
      recipes: const [burger],
      seed: 3,
    );
    final at = {for (final m in r.meals) m.slot};
    expect(at, {MealSlot.lunch});
    expect(r.meals.every((m) => m.recipeId == 'burger'), isTrue);
  });

  test('gets no sides, even when the meal asks for one', () {
    for (var seed = 1; seed <= 5; seed++) {
      final r = generatePlan(
        settings: const PlanSettings(
          meals: {MealSlot.lunch},
          people: 1,
          leftovers: LeftoverRule.off,
          mealRules: {MealSlot.lunch: MealRule(dishes: Dishes(sides: 1))},
        ),
        period: PlanPeriod(mon, mon),
        recipes: const [burger, salad],
        seed: seed,
      );
      expect([for (final m in r.meals) m.recipeId], ['burger']);
    }
    // A home main still gets its side.
    final home = generatePlan(
      settings: const PlanSettings(
        meals: {MealSlot.lunch},
        people: 1,
        leftovers: LeftoverRule.off,
        mealRules: {MealSlot.lunch: MealRule(dishes: Dishes(sides: 1))},
      ),
      period: PlanPeriod(mon, mon),
      recipes: const [chili, salad],
      seed: 1,
    );
    expect({for (final m in home.meals) m.recipeId}, {'chili', 'salad'});
  });

  test('never the dish a meal cooks extra of for leftovers', () {
    // Restaurant food ticked for Dinner; Monday's dinner cooks extra for
    // Tuesday's lunch, so it's the chili; Tuesday's dinner may be the
    // burger.
    const dinnerBurger = PlannerRecipe(
      id: 'burger',
      title: "McDonald's Cheeseburger",
      servings: 1,
      mealSlots: {MealSlot.dinner},
      eatenOut: true,
      kcal: 300,
    );
    for (var seed = 1; seed <= 5; seed++) {
      final r = generatePlan(
        settings: const PlanSettings(
          meals: {MealSlot.lunch, MealSlot.dinner},
          people: 1,
          mealRules: {
            MealSlot.dinner: MealRule(
              leftovers: MealLeftovers.cookExtra(MealSlot.lunch),
            ),
          },
        ),
        period: PlanPeriod(mon, mon.add(1)),
        recipes: const [dinnerBurger, chili],
        seed: seed,
      );
      final monDinner = r.meals.singleWhere(
        (m) => m.day == mon && m.slot == MealSlot.dinner,
      );
      expect(monDinner.recipeId, 'chili', reason: 'seed $seed');
      expect(
        r.meals.any((m) => m.recipeId == 'burger' && m.leftoverOf != null),
        isFalse,
      );
    }
  });

  test('sidesWith: none for restaurant food, else the meal\'s or its own', () {
    expect(burger.sidesWith(2), 0);
    expect(burger.sidesWith(null), 0);
    const own = PlannerRecipe(id: 'x', title: 'x', sideCount: 1);
    expect(own.sidesWith(null), 1);
    expect(own.sidesWith(2), 2);
  });
}
