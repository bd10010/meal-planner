import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/features/plan/plan_format.dart';

/// Drinks as single items, a drink with every meal but a snack, and a
/// meal's own drinks (D-210).

final wed = Day(2026, 12, 23);
final thu = Day(2026, 12, 24);

/// A single item ticked for [meals]; a drink when [drink].
PlannerRecipe item(
  String id, {
  Set<MealSlot> meals = const {MealSlot.breakfast},
  bool drink = false,
  double kcal = 120,
}) => PlannerRecipe(
  id: id,
  title: id,
  isItem: true,
  // As PlanRepository makes them: a drink is course "drink", not a side.
  isSide: !drink,
  sideOnly: true,
  courses: {if (drink) 'drink'},
  mealSlots: meals,
  kcal: kcal,
);

PlannerRecipe recipe(String id, Set<MealSlot> meals) =>
    PlannerRecipe(id: id, title: id, mealSlots: meals, kcal: 500);

final milk = item(
  'milk',
  meals: {MealSlot.breakfast, MealSlot.dinner},
  drink: true,
);
final juice = item('juice', drink: true);
final banana = item('banana', meals: {MealSlot.breakfast, MealSlot.lunch});
final library = [
  recipe('pancakes', {MealSlot.breakfast}),
  recipe('chili', {MealSlot.lunch, MealSlot.dinner}),
  recipe('tacos', {MealSlot.lunch, MealSlot.dinner}),
  recipe('trail mix', {MealSlot.snack}),
  milk,
  juice,
  banana,
];

const allMeals = {
  MealSlot.breakfast,
  MealSlot.lunch,
  MealSlot.dinner,
  MealSlot.snack,
};

PlanResult run(PlanSettings s, {List<PlannerRecipe>? recipes, int seed = 1}) =>
    generatePlan(
      settings: s,
      period: PlanPeriod(wed, thu),
      recipes: recipes ?? library,
      seed: seed,
    );

List<PlannedMealDraft> at(PlanResult r, Day d, MealSlot s, DishCourse c) => [
  for (final m in r.meals)
    if (m.day == d && m.slot == s && m.course == c) m,
];

void main() {
  const s = PlanSettings(
    meals: allMeals,
    people: 1,
    leftovers: LeftoverRule.off,
  );

  group('a drink with every meal (the owner, D-210)', () {
    test('every meal but a snack has one by default', () {
      expect(s.askAt(wed, MealSlot.breakfast).dishes.drinks, 1);
      expect(s.askAt(wed, MealSlot.brunch).dishes.drinks, 1);
      expect(s.askAt(wed, MealSlot.lunch).dishes.drinks, 1);
      expect(s.askAt(wed, MealSlot.dinner).dishes.drinks, 1);
      expect(s.askAt(wed, MealSlot.snack).dishes.drinks, 0);
    });

    test('a drink item at the meals it is ticked for, as the drink; none '
        'where nothing fits, without a warning', () {
      for (var seed = 0; seed < 10; seed++) {
        final r = run(s, seed: seed);
        for (final day in [wed, thu]) {
          final b = at(r, day, MealSlot.breakfast, DishCourse.drink);
          expect(b.single.recipeId, isIn(['milk', 'juice']));
          expect(
            at(r, day, MealSlot.dinner, DishCourse.drink).single.recipeId,
            'milk',
          );
          // Neither is ticked for lunch; a snack has no drink.
          expect(at(r, day, MealSlot.lunch, DishCourse.drink), isEmpty);
          expect(at(r, day, MealSlot.snack, DishCourse.drink), isEmpty);
        }
        expect(r.warnings.where((w) => w.contains('drink')), isEmpty);
      }
    });

    test('never a side, nor an item of a meal of single items', () {
      final items = s.withMealRule(
        MealSlot.breakfast,
        const MealRule(dishes: Dishes(mainFrom: MainFrom.items, items: 3)),
      );
      for (var seed = 0; seed < 10; seed++) {
        final r = run(items, seed: seed);
        for (final m in r.meals) {
          if (m.recipeId == 'milk' || m.recipeId == 'juice') {
            expect(m.course, DishCourse.drink, reason: '$m');
          }
        }
      }
      // With sides at random, a drink is still never one.
      final sides = s.withMealRule(
        MealSlot.dinner,
        const MealRule(dishes: Dishes(sides: 2, sidesFromList: false)),
      );
      for (var seed = 0; seed < 10; seed++) {
        final r = run(sides, seed: seed);
        expect(
          at(r, wed, MealSlot.dinner, DishCourse.side).map((m) => m.recipeId),
          isNot(contains('milk')),
        );
      }
    });

    test("a drink listed in a recipe's Goes with is still never a side", () {
      final chili = PlannerRecipe(
        id: 'chili',
        title: 'chili',
        mealSlots: const {MealSlot.dinner},
        kcal: 500,
        sideCount: 1,
        goesWithRecipeIds: const {'milk', 'banana'},
      );
      final only = const PlanSettings(
        meals: {MealSlot.dinner},
        people: 1,
        leftovers: LeftoverRule.off,
      );
      for (var seed = 0; seed < 10; seed++) {
        final r = run(only, recipes: [chili, milk, banana], seed: seed);
        expect(
          at(r, wed, MealSlot.dinner, DishCourse.side).single.recipeId,
          'banana',
        );
        expect(
          at(r, wed, MealSlot.dinner, DishCourse.drink).single.recipeId,
          'milk',
        );
      }
    });

    test('the usual drink left out at a meal: none, and no warning', () {
      final out = s.withMealRule(
        MealSlot.dinner,
        const MealRule(leaveOut: LeaveOut(recipeIds: {'milk'})),
      );
      final r = run(out);
      expect(at(r, wed, MealSlot.dinner, DishCourse.drink), isEmpty);
      expect(r.warnings.where((w) => w.contains('drink')), isEmpty);
    });

    test('a number asked for and not met warns', () {
      final two = s.withMealRule(
        MealSlot.dinner,
        const MealRule(dishes: Dishes(drinks: 2)),
      );
      final r = run(two);
      expect(at(r, wed, MealSlot.dinner, DishCourse.drink), hasLength(1));
      expect(
        r.warnings,
        contains('Only 1 of 2 drinks fit dinner on Wed 23 Dec.'),
      );
    });

    test('no drinks at all: meals are planned as before, the usual drink '
        "takes nothing from the meal's share", () {
      final r = run(s, recipes: [...library]..removeWhere((x) => x.isItem));
      expect(r.meals.where((m) => m.course == DishCourse.drink), isEmpty);
      expect(r.warnings.where((w) => w.contains('drink')), isEmpty);
      expect(at(r, wed, MealSlot.dinner, DishCourse.main), hasLength(1));
    });

    test('a meal with no main is its drink alone: no leftovers come to '
        'it, and without a drink it is not planned', () {
      final off = s.withMealRule(
        MealSlot.lunch,
        const MealRule(dishes: Dishes(mains: 0)),
      );
      final lunchDrink = item('lemonade', meals: {MealSlot.lunch}, drink: true);
      final r = run(off, recipes: [...library, lunchDrink]);
      for (final day in [wed, thu]) {
        expect(
          [
            for (final m in r.meals)
              if (m.day == day && m.slot == MealSlot.lunch) m.recipeId,
          ],
          ['lemonade'],
        );
      }
      // No drink for lunch: nothing at lunch at all.
      final none = run(off);
      expect(none.meals.where((m) => m.slot == MealSlot.lunch), isEmpty);
    });
  });

  test('"Another drink" on a planned drink: another one ticked for that '
      'meal (the emulator, D-210)', () {
    final e = PlanEditor(
      settings: s,
      period: PlanPeriod(wed, wed),
      recipes: library,
      seed: 1,
    );
    final drink = e
        .dishesAt((wed, MealSlot.breakfast))
        .singleWhere((m) => m.course == DishCourse.drink);
    expect(e.suggestAnother(drink.dish, 3), isTrue);
    final now = e.dishAt(drink.dish)!;
    expect(now.course, DishCourse.drink);
    expect({now.recipeId, drink.recipeId}, {'milk', 'juice'});
    // Both offered: the round starts again, back to the first.
    expect(e.suggestAnother(drink.dish, 4), isTrue);
    expect(e.dishAt(drink.dish)!.recipeId, drink.recipeId);
  });

  group("a meal's own drinks (D-210)", () {
    test('each on every such meal, ticked or not, past the number', () {
      final own = s.withMealRule(
        MealSlot.lunch,
        const MealRule(drinkIds: {'milk', 'juice'}),
      );
      final r = run(own);
      for (final day in [wed, thu]) {
        expect(
          {
            for (final m in at(r, day, MealSlot.lunch, DishCourse.drink))
              m.recipeId,
          },
          {'milk', 'juice'},
        );
      }
      expect(r.warnings.where((w) => w.contains('drink')), isEmpty);
    });

    test('one named, two asked: one more picked', () {
      final own = s.withMealRule(
        MealSlot.breakfast,
        const MealRule(drinkIds: {'juice'}, dishes: Dishes(drinks: 2)),
      );
      final r = run(own);
      expect(
        {
          for (final m in at(r, wed, MealSlot.breakfast, DishCourse.drink))
            m.recipeId,
        },
        {'juice', 'milk'},
      );
    });

    test("a day's meal takes every day's; its own wins, and none is none", () {
      final every = s.withMealRule(
        MealSlot.lunch,
        const MealRule(drinkIds: {'milk'}),
      );
      expect(every.askAt(wed, MealSlot.lunch).drinkIds, {'milk'});
      final day = const MealRule(
        drinkIds: {'juice'},
      ).applyTo(every.askEvery(MealSlot.lunch));
      expect(day.drinkIds, {'juice'});
      expect(
        const MealRule(
          drinkIds: {},
        ).applyTo(every.askEvery(MealSlot.lunch)).drinkIds,
        isEmpty,
      );
      expect(const MealRule(drinkIds: {}).isPlain, isFalse);
    });
  });

  group('saved settings (D-210)', () {
    test('a meal saved before drinks had a default gets one; a number '
        'above 0 stays; a meal with no dishes stays without', () {
      Dishes? read(Map<String, Object?> j, [MealSlot slot = MealSlot.lunch]) =>
          MealRule.fromJson({'dishes': j}, slot: slot).dishes;
      // As 1k to 1v saved them: "drinks" always written, 0 unless asked.
      expect(read({'mains': 2, 'drinks': 0})!.drinks, 1);
      expect(read({'mains': 1, 'drinks': 0}, MealSlot.snack)!.drinks, 0);
      expect(read({'mains': 1, 'drinks': 2})!.drinks, 2);
      expect(
        read({'mains': 0, 'desserts': 0, 'drinks': 0})!.drinks,
        0,
        reason: 'a meal turned off stays off',
      );
      // Saved from now on: 0 is 0.
      const none = Dishes(drinks: 0, mains: 2);
      expect(Dishes.fromJson(none.toJson()), none);
      expect(none.toJson().containsKey('drinks'), isFalse);
    });

    test('drinkIds round-trip; absent is "as above"', () {
      const r = MealRule(drinkIds: {'b', 'a'});
      expect(r.toJson()['drinkIds'], ['a', 'b']);
      expect(MealRule.fromJson(r.toJson()), r);
      expect(MealRule.fromJson(const {}).drinkIds, isNull);
      expect(MealRule.fromJson(const {'drinkIds': []}).drinkIds, isEmpty);
    });

    test('the usual drink goes without saying in a summary', () {
      expect(dishesText(Dishes.usual, MealSlot.lunch), isNull);
      expect(dishesText(Dishes.usualSnack, MealSlot.snack), isNull);
      expect(
        dishesText(const Dishes(drinks: 0), MealSlot.lunch),
        '1 main, no drinks',
      );
      expect(dishesText(const Dishes(mains: 2), MealSlot.lunch), '2 mains');
      expect(dishesText(Dishes.usual, MealSlot.snack), '1 main, 1 drink');
    });
  });
}
