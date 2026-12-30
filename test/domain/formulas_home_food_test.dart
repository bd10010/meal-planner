import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/shopping/shopping_key.dart';

/// Meal formulas (D-415) and the food at home (D-420) together.
void main() {
  final monday = Day(2026, 12, 21);
  final week = PlanPeriod(monday, monday.add(6));
  final oneDay = PlanPeriod(monday, monday);
  final key = (monday, MealSlot.dinner);

  const dinner = {MealSlot.dinner};
  final recipes = [
    for (var i = 0; i < 20; i++)
      PlannerRecipe(
        id: 'bowl$i',
        title: 'Bowl $i',
        tagIds: const {'bowl'},
        mealSlots: dinner,
      ),
  ];
  const bowlNight = MealFormula(
    id: 'f1',
    name: 'Bowl night',
    meals: dinner,
    parts: [
      FormulaPart(tagIds: ['bowl']),
    ],
  );

  /// Only 'bowl7' uses the spinach, which is good until Tuesday.
  final spinach = PantryItem(
    id: 'spinach',
    name: 'spinach',
    key: shoppingKeys('spinach').first,
    place: PantryPlace.fridge,
    addedOn: monday,
    expiresOn: monday.add(1),
  );
  HomeFood home({List<HomeLeftover> leftovers = const []}) => HomeFood.of(
    items: [spinach],
    recipes: {
      'bowl7': (
        servings: 1,
        lines: const [
          IngredientDraft(id: 'l', rawText: 'spinach', name: 'spinach'),
        ],
      ),
    },
    leftovers: leftovers,
  );

  PlanSettings settings(UseHome use) => PlanSettings(
    meals: dinner,
    useHome: use,
    mealRules: const {
      MealSlot.dinner: MealRule(dishes: Dishes(mainFrom: MainFrom.formulas)),
    },
  );

  test("a formula's dish is picked for the food at home", () {
    int saved(UseHome use) => [
      for (var seed = 0; seed < 60; seed++)
        generatePlan(
          settings: settings(use),
          period: oneDay,
          recipes: recipes,
          formulas: const [bowlNight],
          home: home(),
          seed: seed,
        ).meals.single,
    ].where((m) => m.formulaId == 'f1' && m.recipeId == 'bowl7').length;

    final off = saved(UseHome.off);
    expect(off, lessThan(12));
    expect(saved(UseHome.most), greaterThan(off + 12));
  });

  test('a whole formula suggested for an empty meal looks at it too', () {
    int saved(UseHome use) {
      var n = 0;
      for (var seed = 0; seed < 60; seed++) {
        final e = PlanEditor(
          settings: settings(use),
          period: oneDay,
          recipes: recipes,
          formulas: const [bowlNight],
          home: home(),
          seed: seed,
        )..remove(key);
        expect(e.suggestAnother((monday, MealSlot.dinner, 0), seed), isTrue);
        if (e.draftAt(key)!.recipeId == 'bowl7') n++;
      }
      return n;
    }

    final off = saved(UseHome.off);
    expect(off, lessThan(12));
    expect(saved(UseHome.most), greaterThan(off + 12));
  });

  test("leftovers at home don't take the place of a meal that is only "
      'formulas', () {
    final there = HomeLeftover(
      mealId: 'made',
      recipeId: 'bowl1',
      servings: 2,
      cookedOn: monday.add(-1),
      cookedFor: MealSlot.dinner,
      until: monday.add(2),
      frozen: false,
    );
    List<PlannedMealDraft> meals(PlanSettings s) => generatePlan(
      settings: s,
      period: week,
      recipes: recipes,
      formulas: const [bowlNight],
      home: home(leftovers: [there]),
      seed: 1,
    ).meals;

    // With recipes allowed they go first, as ever.
    expect(meals(const PlanSettings(meals: dinner)).first.madeMealId, 'made');
    for (final use in [UseHome.prefer, UseHome.most]) {
      final only = meals(settings(use));
      expect(only.map((m) => m.madeMealId), everyElement(isNull));
      expect(only.map((m) => m.formulaId), everyElement('f1'));
    }
  });
}
