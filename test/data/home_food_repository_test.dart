import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/leftovers/leftovers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/pantry/pantry_choice.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

late AppDatabase db;
late PlanRepository plans;
late PantryRepository pantry;
late LeftoverRepository leftovers;

/// The app's clock: Monday 21 December 2026, noon, unless a test moves it.
late DateTime clock;
final monday = Day(2026, 12, 21);

/// Tuesday to Friday.
final days = PlanPeriod(monday.add(1), monday.add(4));

Future<String> recipe(String title, String ingredients) =>
    RecipeRepository(db).saveRecipe(
      RecipeDraft(
        title: title,
        servings: 2,
        ingredients: ingredientDraftsFromText(ingredients, newId: newId),
      ),
    );

Future<String> dinner(String recipeId, Day day, {int servings = 2}) =>
    plans.addMeal(
      day: day,
      slot: MealSlot.dinner,
      recipeId: recipeId,
      servings: servings,
      people: 1,
    );

/// "chicken thighs 0.5".
Future<String> left() async => [
  for (final i in (await plans.homeFood(days)).items)
    '${i.name} ${i.left.toStringAsFixed(2)}',
].join(', ');

Future<LeftoverDish> dish() async => (await leftovers.dishes()).single;

/// Plans [days] and saves it.
Future<PlanEditor> planAndSave({int seed = 1}) async {
  final e = PlanEditor(
    settings: const PlanSettings(),
    period: days,
    recipes: await plans.plannerRecipes(),
    kept: await plans.keptMeals(days),
    home: await plans.homeFood(days),
    seed: seed,
  );
  await plans.savePlan(
    period: days,
    shoppingDay: days.start,
    settings: e.settings,
    seed: seed,
    meals: e.meals,
  );
  return e;
}

/// The food at home for a new plan (D-420).
void main() {
  setUp(() {
    clock = DateTime(2026, 12, 21, 12);
    db = AppDatabase(NativeDatabase.memory());
    plans = PlanRepository(db, now: () => clock);
    pantry = PantryRepository(db, now: () => clock);
    leftovers = LeftoverRepository(db, now: () => clock);
  });
  tearDown(() => db.close());

  group('the pantry', () {
    late String curry;
    setUp(() async {
      curry = await recipe('Curry', '1 lb chicken thighs\n1 cup rice\nsalt');
      await pantry.addItem(
        'chicken thighs',
        quantity: 2,
        unit: 'lb',
        place: PantryPlace.freezer,
      );
    });

    test('less what meals before the plan and kept in it still take; not '
        'what it replaces, nor made meals', () async {
      expect(await left(), 'chicken thighs 1.00');
      final tonight = await dinner(curry, monday);
      expect(await left(), 'chicken thighs 0.50');
      // Made: the food comes off the pantry itself.
      await plans.setStatus(tonight, MealStatus.made);
      expect(await left(), 'chicken thighs 0.50');
      await plans.setStatus(tonight, MealStatus.planned);

      // One added by hand stays in the plan; a generated one is replaced.
      final kept = await dinner(curry, days.start, servings: 1);
      expect(await left(), 'chicken thighs 0.25');
      final plan = await db
          .into(db.mealPlans)
          .insertReturning(
            MealPlansCompanion.insert(
              startDay: days.start,
              endDay: days.end,
              shoppingDay: days.start,
              settings: '{}',
              seed: 1,
            ),
          );
      await (db.update(db.plannedMeals)..where((m) => m.id.equals(kept))).write(
        PlannedMealsCompanion(planId: Value(plan.id)),
      );
      expect(await left(), 'chicken thighs 0.50');
      // After the plan's last day it's a later shop's.
      await dinner(curry, days.end.add(1));
      expect(await left(), 'chicken thighs 0.50');
    });

    test('a recipe asks for what it lists, scaled, without staples', () async {
      final home = await plans.homeFood(days);
      final use = HomePool(home).use(curry, 2, days.start);
      expect([for (final i in use.items) i.name], ['chicken thighs']);
      expect(use.have, 0.5); // chicken of chicken and rice
      await ShoppingRepository(db).setStaple('rice', true);
      expect(
        HomePool(await plans.homeFood(days)).use(curry, 2, days.start).have,
        1,
      );
    });

    test('only the pantry your own meals use', () async {
      await pantry.pick(null, PantryChoice.none);
      expect(await left(), '');
    });
  });

  group('leftovers', () {
    late String chili, sunday;
    setUp(() async {
      chili = await recipe('Chili', '1 lb ground beef');
      // Cooked yesterday for 3, one eaten: 2 left, good until Wednesday.
      sunday = await dinner(chili, monday.add(-1), servings: 3);
      await plans.setStatus(sunday, MealStatus.made);
      await recipe('Soup', '1 cup lentils');
      await recipe('Pasta', '1 lb penne');
      await recipe('Tacos', '8 tortillas');
    });

    test('from cooked meals, not yet planned to be eaten', () async {
      final l = (await plans.homeFood(days)).leftovers.single;
      expect((l.mealId, l.recipeId, l.servings), (sunday, chili, 2));
      expect((l.cookedOn, l.cookedFor), (monday.add(-1), MealSlot.dinner));
      expect(l.until, monday.add(2));
      // Tonight's meal eats one of them.
      final tonight = await plans.addMeal(
        day: monday,
        slot: MealSlot.dinner,
        mode: MealMode.leftovers,
        recipeId: chili,
        servings: 1,
        people: 1,
      );
      await (db.update(db.plannedMeals)..where((m) => m.id.equals(tonight)))
          .write(PlannedMealsCompanion(leftoverOfId: Value(sunday)));
      expect((await plans.homeFood(days)).leftovers.single.servings, 1);
      // One added by hand has no meal to point at (D-420).
      await leftovers.add("Mom's lasagna");
      expect((await plans.homeFood(days)).leftovers, hasLength(1));
    });

    test('planned, saved, eaten: they come off the list, and planning again '
        'finds them there', () async {
      final e = await planAndSave();
      final planned = [
        for (final m in e.meals)
          if (m.madeMealId != null) m.day,
      ];
      expect(planned, [monday.add(1), monday.add(2)]);
      expect((await dish()).plannedFor, hasLength(2));

      // Planned again before any is eaten: the same servings, once.
      final again = await planAndSave(seed: 9);
      expect(again.meals.where((m) => m.madeMealId != null), hasLength(2));
      expect((await dish()).plannedFor, hasLength(2));

      final first = (await dish()).plannedFor.first;
      await plans.setStatus(first.mealId, MealStatus.made);
      expect((await dish()).left, 1);
      await plans.setStatus(
        (await dish()).plannedFor.first.mealId,
        MealStatus.made,
      );
      expect(await leftovers.dishes(), isEmpty);
      // Sunday's dinner stays as cooked.
      expect((await plans.watchMeal(sunday).first)!.meal.servings, 3);
    });

    test('un-marked, the dish is gone from the next plan', () async {
      await plans.setStatus(sunday, MealStatus.planned);
      expect((await plans.homeFood(days)).leftovers, isEmpty);
    });
  });
}
