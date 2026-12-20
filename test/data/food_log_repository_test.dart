import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/log/day_log.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

late AppDatabase db;
late RecipeRepository recipes;
late PlanRepository plans;
late FoodLogRepository log;

/// The app's clock: Tuesday 22 December 2026, noon.
late DateTime clock;
final tue = Day(2026, 12, 22);
final mon = tue.add(-1);
final sun = tue.add(-2);
final wed = tue.add(1);

Future<String> recipe(
  String title,
  String ingredients, {
  int servings = 2,
  double? kcal,
  int? cents,
}) => recipes.saveRecipe(
  RecipeDraft(
    title: title,
    servings: servings,
    costPerServingCents: cents,
    nutrition: ServingNutrition(kcal: kcal),
    ingredients: ingredientDraftsFromText(ingredients, newId: newId),
  ),
);

Future<String> meal(
  Day day,
  String? recipeId, {
  MealMode mode = MealMode.cook,
  MealSlot slot = MealSlot.dinner,
  String? title,
}) => plans.addMeal(
  day: day,
  slot: slot,
  mode: mode,
  recipeId: recipeId,
  title: title,
  servings: 2,
  people: 1,
);

Future<Map<Day, DayLog>> days(Day from, Day to) async => buildDayLogs(
  days: [for (var d = from; !d.isAfter(to); d = d.add(1)) d],
  today: Day.of(clock),
  meals: await log.watchPlanFoods(from, to).first,
  logged: await log.watchLogged(from, to).first,
);

Future<List<FoodLogRow>> rows() =>
    (db.select(db.foodLog)..where((r) => r.deletedAt.isNull())).get();

void main() {
  setUp(() {
    clock = DateTime(2026, 12, 22, 12);
    db = AppDatabase(NativeDatabase.memory());
    recipes = RecipeRepository(db);
    plans = PlanRepository(db, now: () => clock);
    log = FoodLogRepository(db, now: () => clock);
  });
  tearDown(() => db.close());

  test('a planned meal brings its recipe\'s numbers per serving', () async {
    final chili = await recipe(
      'Chili',
      '1 lb ground beef\n1 can black beans',
      servings: 4,
    );
    await meal(mon, chili);
    final foods = await log.watchPlanFoods(mon, mon).first;
    final f = foods.single;
    expect(f.title, 'Chili');
    expect(f.estimated, isTrue);
    expect(f.perServing.kcal, greaterThan(200));
    expect(f.perServing.protein, greaterThan(20));
    expect(f.perServing.cents, greaterThan(50));

    // Own numbers win where it has them (D-085), and a typed cost.
    final own = await recipe(
      'Soup',
      '1 can black beans',
      kcal: 333,
      cents: 250,
    );
    await meal(mon, own, slot: MealSlot.lunch);
    final soup = (await log.watchPlanFoods(mon, mon).first).firstWhere(
      (f) => f.title == 'Soup',
    );
    expect(soup.perServing.kcal, 333);
    expect(soup.perServing.cents, 250);
    expect(soup.estimated, isTrue, reason: 'protein, fat, carbs estimated');
  });

  test('keepPastMeals keeps the numbers of meals whose day is over, '
      'once, and leaves skipped and Skip meals', () async {
    final chili = await recipe('Chili', '1 lb ground beef', servings: 4);
    final sunday = await meal(sun, chili);
    await meal(mon, chili, slot: MealSlot.lunch, mode: MealMode.leftovers);
    final skipped = await meal(mon, chili);
    await plans.setStatus(skipped, MealStatus.skipped);
    await meal(mon, null, mode: MealMode.skip, slot: MealSlot.breakfast);
    await meal(
      mon,
      null,
      mode: MealMode.eatOut,
      slot: MealSlot.snack,
      title: 'Pizza',
    );
    await meal(tue, chili);

    expect(await log.keepPastMeals(), 3);
    final kept = await rows();
    expect({for (final r in kept) r.name}, {'Chili', 'Pizza'});
    expect(kept.where((r) => r.mealId == sunday).single.kcal, greaterThan(0));
    expect(await log.keepPastMeals(), 0, reason: 'once');

    // A change to the recipe later doesn't change the past day.
    final before = (await days(sun, sun))[sun]!.total.kcal;
    await recipes.saveRecipe(
      RecipeDraft(
        id: chili,
        title: 'Chili',
        servings: 4,
        ingredients: ingredientDraftsFromText('3 lb ground beef', newId: newId),
      ),
    );
    expect((await days(sun, sun))[sun]!.total.kcal, before);
    final today = (await days(tue, tue))[tue]!.total.kcal!;
    expect(today, closeTo(before! * 3, 1), reason: "today's follows it");
  });

  test('a meal of a deleted recipe is not kept', () async {
    final chili = await recipe('Chili', '1 lb ground beef');
    await meal(mon, chili);
    await recipes.delete(chili);
    expect(await log.keepPastMeals(), 0);
  });

  test('Ate half keeps the numbers once and changes the amount', () async {
    final chili = await recipe('Chili', '1 lb ground beef', servings: 4);
    await meal(tue, chili);
    var entry = (await days(tue, tue))[tue]!.entries.single;
    final full = entry.total.kcal!;
    final id = await log.setMealServings(entry, tue, 0.5);
    entry = (await days(tue, tue))[tue]!.entries.single;
    expect(entry.logId, id);
    expect(entry.total.kcal, closeTo(full / 2, 0.01));
    await log.setMealServings(entry, tue, 2);
    expect((await rows()).single.servings, 2);
    expect((await days(tue, tue))[tue]!.total.kcal, closeTo(full * 2, 0.01));
    expect(await log.keepPastMeals(), 0);
  });

  test('own numbers for an Eat out meal', () async {
    await meal(mon, null, mode: MealMode.eatOut, title: 'Chipotle');
    var entry = (await days(mon, mon))[mon]!.entries.single;
    expect(entry.missingCalories, isTrue);
    await log.setNumbers(entry, mon, const FoodNumbers(kcal: 900, protein: 45));
    entry = (await days(mon, mon))[mon]!.entries.single;
    expect(entry.total.kcal, 900);
    expect(entry.estimated, isFalse);
    expect(await log.keepPastMeals(), 0, reason: 'it has its row');
  });

  test(
    'food off the plan: typed, a recipe, recents, delete and restore',
    () async {
      final typed = FoodLogRepository.readTyped('an apple')!;
      await log.addFood(
        day: mon,
        slot: MealSlot.snack,
        name: 'an apple',
        numbers: typed.numbers,
        estimated: true,
        foodId: typed.foodId,
      );
      final soup = await recipe('Soup', '1 can black beans', kcal: 300);
      await log.addRecipe(
        day: mon,
        slot: MealSlot.lunch,
        recipeId: soup,
        servings: 2,
      );
      final burrito = await log.addFood(
        day: tue,
        slot: MealSlot.lunch,
        name: 'Burrito',
        numbers: const FoodNumbers(kcal: 1000),
      );
      clock = clock.add(const Duration(minutes: 1));
      await log.addFood(day: tue, slot: MealSlot.snack, name: 'AN APPLE');

      final monday = (await days(mon, mon))[mon]!;
      expect(monday.entries.map((e) => e.title), ['Soup', 'an apple']);
      expect(monday.total.kcal, closeTo(600 + typed.numbers.kcal!, 0.01));

      expect(
        [for (final r in await log.recents()) r.name],
        ['AN APPLE', 'Burrito', 'Soup'],
      );

      await log.delete(burrito);
      expect((await days(tue, tue))[tue]!.entries.map((e) => e.title), [
        'AN APPLE',
      ]);
      await log.restore(burrito);
      expect((await days(tue, tue))[tue]!.entries.length, 2);
    },
  );

  test('Same as yesterday copies a meal, skipped dishes left out', () async {
    final chili = await recipe('Chili', '1 lb ground beef');
    await meal(mon, chili, slot: MealSlot.breakfast);
    final no = await meal(mon, chili, slot: MealSlot.breakfast);
    await plans.setStatus(no, MealStatus.skipped);
    await log.addFood(
      day: mon,
      slot: MealSlot.breakfast,
      name: 'Coffee',
      numbers: const FoodNumbers(kcal: 5),
    );
    final yesterday = (await days(mon, mon))[mon]!.inSlot(MealSlot.breakfast);
    final ids = await log.copy(yesterday, tue, MealSlot.breakfast);
    expect(ids.length, 2);
    final today = (await days(tue, tue))[tue]!;
    expect(today.entries.map((e) => e.title), ['Chili', 'Coffee']);
    expect(today.entries.every((e) => !e.fromPlan), isTrue);
    await log.deleteAll(ids);
    expect((await days(tue, tue))[tue]!.isEmpty, isTrue);
  });

  test('a day still to come counts what is planned', () async {
    final chili = await recipe('Chili', '1 lb ground beef');
    await meal(wed, chili);
    final day = (await days(wed, wed))[wed]!;
    expect(day.future, isTrue);
    expect(day.entries.single.state, EntryState.planned);
    expect(day.total.kcal, greaterThan(0));
  });
}
