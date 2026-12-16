import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/shopping/aisles.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';
import 'package:meal_planner/domain/shopping/trips.dart';

late AppDatabase db;
late RecipeRepository recipes;
late PlanRepository plans;
late ShoppingRepository shop;

/// Monday 21 to Sunday 27 December 2026.
final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
final mon = week.start;

Future<String> recipe(String title, String ingredients, {int servings = 4}) =>
    recipes.saveRecipe(
      RecipeDraft(
        title: title,
        servings: servings,
        ingredients: ingredientDraftsFromText(ingredients, newId: newId),
      ),
    );

Future<String> meal(
  Day day,
  String? recipeId, {
  MealMode mode = MealMode.cook,
  int servings = 2,
}) => plans.addMeal(
  day: day,
  slot: MealSlot.dinner,
  mode: mode,
  recipeId: recipeId,
  servings: servings,
  people: 1,
);

/// The list's lines as "name: amount (recipes)".
Future<List<String>> listOf(PlanPeriod period) async => [
  for (final l in buildShoppingLines(await shop.watchSources(period).first))
    '${l.name}: ${l.amountText} (${l.recipeTitles.join(', ')})',
];

void main() {
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    recipes = RecipeRepository(db);
    plans = PlanRepository(db);
    shop = ShoppingRepository(db);
  });
  tearDown(() => db.close());

  test('the meals cooked in the trip, scaled to their servings', () async {
    final chili = await recipe('Chili', '2 onions\n1 lb ground beef');
    final soup = await recipe(
      'Soup',
      '1 onion\n1 cup red lentils',
      servings: 2,
    );
    final gone = await recipe('Gone', '1 cup rice');

    final cooked = await meal(mon, chili); // 2 of 4 servings: half
    await meal(mon.add(1), chili, mode: MealMode.leftovers);
    final skipped = await meal(mon.add(2), soup);
    await plans.setStatus(skipped, MealStatus.skipped);
    await meal(mon.add(3), soup, servings: 4); // twice the recipe
    await meal(mon.add(4), null, mode: MealMode.eatOut);
    await meal(mon.add(5), gone);
    await recipes.delete(gone);
    await meal(mon.add(7), chili); // the next week
    final deleted = await meal(mon.add(6), chili);
    await plans.deleteMeal(deleted);

    expect(await listOf(week), [
      'Onions: 3 (Chili, Soup)',
      'Ground beef: ½ lb (Chili)',
      'Red lentils: 2 cups (Soup)',
    ]);

    // Made still counts: the trip bought for it.
    await plans.setStatus(cooked, MealStatus.made);
    expect(await listOf(week), contains('Ground beef: ½ lb (Chili)'));
  });

  test('ticks belong to a trip, and untick all has an undo', () async {
    final end = week.end;
    await shop.setTicked(end, 'onion', true);
    await shop.setTicked(end, 'onion', true); // twice is still one
    await shop.setTicked(end, 'garlic', true);
    var items = await shop.watchItems(end).first;
    expect(items.map((i) => i.itemKey), ['onion', 'garlic']);
    expect(items.every((i) => i.checkedAt != null), isTrue);
    expect(await shop.watchItems(end.add(7)).first, isEmpty);

    await shop.setTicked(end, 'onion', false);
    items = await shop.watchItems(end).first;
    expect(items.firstWhere((i) => i.itemKey == 'onion').checkedAt, isNull);

    final ids = await shop.untickAll(end);
    expect(ids, hasLength(1));
    items = await shop.watchItems(end).first;
    expect(items.every((i) => i.checkedAt == null), isTrue);
    await shop.retick(ids);
    items = await shop.watchItems(end).first;
    expect(items.firstWhere((i) => i.itemKey == 'garlic').checkedAt, isNotNull);
  });

  test('items added by hand carry over until ticked', () async {
    final end = week.end, later = week.end.add(7);
    final lemons = (await shop.addItem(end, ' 2 lemons '))!;
    final towels = (await shop.addItem(end, 'Paper towels'))!;
    expect(await shop.addItem(end, '  '), isNull);

    var items = await shop.watchItems(end).first;
    expect(items.map((i) => (i.name, i.itemKey)), [
      ('2 lemons', 'lemon'),
      ('Paper towels', 'paper towel'),
    ]);
    // Not bought this week: still on next week's list.
    expect((await shop.watchItems(later).first).map((i) => i.name), [
      '2 lemons',
      'Paper towels',
    ]);

    await shop.setItemTicked(lemons, true);
    expect((await shop.watchItems(later).first).map((i) => i.name), [
      'Paper towels',
    ]);
    expect(await shop.watchItems(end).first, hasLength(2));

    await shop.deleteItem(towels);
    expect((await shop.watchItems(end).first).map((i) => i.name), ['2 lemons']);
    await shop.restoreItem(towels);
    expect(await shop.watchItems(end).first, hasLength(2));
  });

  test('the owner marks staples and moves items to another aisle', () async {
    await shop.setStaple('olive oil', false);
    await shop.setStaple('tahini', true);
    await shop.setAisle('tofu', Aisle.dairy);
    await shop.setAisle('tahini', Aisle.other);
    var prefs = await shop.watchPrefs().first;
    expect(prefs['olive oil']?.staple, isFalse);
    expect(prefs['tahini']?.staple, isTrue);
    expect(prefs['tahini']?.aisle, Aisle.other);
    expect(prefs['tofu']?.aisle, Aisle.dairy);
    expect(prefs['tofu']?.staple, isNull);

    await shop.setStaple('olive oil', null);
    prefs = await shop.watchPrefs().first;
    expect(prefs['olive oil']?.staple, isNull);
    expect(await db.select(db.shoppingPrefs).get(), hasLength(3));
  });

  test('saved plans are trips', () async {
    await plans.savePlan(
      period: week,
      shoppingDay: Day(2026, 12, 20),
      settings: const PlanSettings(),
      seed: 1,
      meals: const [],
    );
    expect(await shop.watchPlanTrips(Day(2026, 12, 15)).first, [
      ShoppingTrip(Day(2026, 12, 20), week),
    ]);
    expect(await shop.watchPlanTrips(week.end.add(1)).first, isEmpty);
  });

  test('a typed line is keyed by the ingredient it names', () {
    expect(ShoppingRepository.keyOfTyped('2 lemons'), 'lemon');
    expect(
      ShoppingRepository.keyOfTyped('1 can diced tomatoes'),
      'diced tomato',
    );
    expect(ShoppingRepository.keyOfTyped('Dish soap'), 'dish soap');
  });
}
