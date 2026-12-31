import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

late AppDatabase db;
late RecipeRepository recipes;
late PlanRepository plans;
late PantryRepository pantry;
late SettingsRepository settings;

/// The app's clock: Saturday 19 December 2026, noon, unless a test moves it.
late DateTime clock;
final sat = Day(2026, 12, 19);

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
  int servings = 4,
  MealSlot slot = MealSlot.dinner,
}) => plans.addMeal(
  day: day,
  slot: slot,
  mode: mode,
  recipeId: recipeId,
  servings: servings,
  people: 1,
);

Future<PantryItemRow> row(String id) =>
    (db.select(db.pantryItems)..where((p) => p.id.equals(id))).getSingle();

Future<List<PantryUseRow>> usesOf(String mealId) => (db.select(
  db.pantryUses,
)..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())).get();

Future<List<String>> names() async => [
  for (final i in await pantry.items()) i.name,
];

void main() {
  setUp(() {
    clock = DateTime(2026, 12, 19, 12);
    db = AppDatabase(NativeDatabase.memory());
    recipes = RecipeRepository(db);
    plans = PlanRepository(db, now: () => clock);
    pantry = PantryRepository(db, now: () => clock);
    settings = SettingsRepository(db);
  });
  tearDown(() => db.close());

  group('adding', () {
    test(
      'a typed line becomes an item with its amount, place and date',
      () async {
        final milk = await pantry.add('1 gallon milk');
        final eggs = await pantry.add('a dozen eggs');
        final rice = await pantry.add('rice');
        final thyme = await pantry.add('1 large bunch thyme');
        expect(await pantry.add('   '), isNull);

        final m = await row(milk!);
        expect(
          (m.name, m.itemKey, m.quantity, m.unit),
          ('milk', 'milk', 1.0, 'gallon'),
        );
        expect(m.place, PantryPlace.fridge);
        expect(m.addedOn, sat);
        expect(m.expiresOn, Day(2026, 12, 26));
        expect(m.shareLeft, 1);

        final e = await row(eggs!);
        expect((e.name, e.quantity, e.unit), ('eggs', 12.0, null));

        final r = await row(rice!);
        expect(
          (r.quantity, r.unit, r.place, r.expiresOn),
          (null, null, PantryPlace.cupboard, null),
        );

        final t = await row(thyme!);
        expect((t.name, t.quantity, t.unit), ('thyme', 1.0, 'bunch'));
        expect(await names(), ['milk', 'eggs', 'rice', 'thyme']);
      },
    );

    test('amounts in words', () {
      expect(typedAmount('a dozen eggs'), '12 eggs');
      expect(typedAmount('2 dozen eggs'), '24 eggs');
      expect(typedAmount('Dozen eggs'), '12 eggs');
      expect(typedAmount('an onion'), '1 onion');
      expect(typedAmount('a bag of spinach'), '1 bag of spinach');
      expect(typedAmount('a little milk'), 'a little milk');
      expect(typedAmount('apples'), 'apples');
    });
  });

  group('changing and removing', () {
    test('into the freezer the date goes; out of it, a fresh one', () async {
      final milk = (await pantry.add('1 gallon milk'))!;
      await pantry.setPlace(milk, PantryPlace.freezer);
      expect((await row(milk)).expiresOn, isNull);
      clock = DateTime(2026, 12, 21, 9);
      await pantry.setPlace(milk, PantryPlace.fridge);
      expect((await row(milk)).expiresOn, Day(2026, 12, 28));
      // From the fridge to the cupboard the date stays.
      await pantry.setPlace(milk, PantryPlace.cupboard);
      expect((await row(milk)).expiresOn, Day(2026, 12, 28));
      await pantry.setExpiry(milk, null);
      expect((await row(milk)).expiresOn, isNull);
    });

    test('used up and thrown out leave the pantry; Undo brings them back; '
        'delete is for mistakes', () async {
      final milk = (await pantry.add('milk'))!;
      final eggs = (await pantry.add('6 eggs'))!;
      final rice = (await pantry.add('rice'))!;

      await pantry.markGone([milk], PantryGone.used);
      await pantry.markGone([eggs], PantryGone.thrownOut);
      expect(await names(), ['rice']);
      expect((await row(eggs)).goneReason, PantryGone.thrownOut);
      expect((await row(milk)).goneAt, isNotNull);

      await pantry.restoreGone([milk, eggs]);
      expect(await names(), ['milk', 'eggs', 'rice']);
      expect((await row(eggs)).goneReason, isNull);

      await pantry.delete(rice);
      expect(await names(), ['milk', 'eggs']);
      await pantry.restore(rice);
      expect(await names(), ['milk', 'eggs', 'rice']);

      await pantry.setLeft(eggs, 0.5);
      expect((await row(eggs)).shareLeft, 0.5);
    });
  });

  group('marking a meal made', () {
    test('takes its food off the pantry; un-marking puts it back', () async {
      final pancakes = await recipe(
        'Pancakes',
        '2 cups milk\n2 eggs\n1 cup flour\n1 tbsp sugar, optional',
      );
      final milk = (await pantry.add('1 gallon milk'))!;
      final eggs = (await pantry.add('12 eggs'))!;
      final sugar = (await pantry.add('1 lb sugar'))!;
      final m = await meal(sat, pancakes);

      await plans.setStatus(m, MealStatus.made);
      expect((await row(milk)).shareLeft, closeTo(0.875, 0.001));
      expect((await row(eggs)).shareLeft, closeTo(10 / 12, 0.001));
      expect((await row(sugar)).shareLeft, 1); // optional
      expect(await usesOf(m), hasLength(2));

      await plans.setStatus(m, MealStatus.planned);
      expect((await row(milk)).shareLeft, closeTo(1, 0.001));
      expect((await row(eggs)).shareLeft, closeTo(1, 0.001));
      expect(await usesOf(m), isEmpty);

      // Made again takes it again; skipped from made puts it back.
      await plans.setStatus(m, MealStatus.made);
      expect((await row(milk)).shareLeft, closeTo(0.875, 0.001));
      await plans.setStatus(m, MealStatus.skipped);
      expect((await row(milk)).shareLeft, closeTo(1, 0.001));
    });

    test(
      'scaled to the meal; an item it uses up is gone until un-marked',
      () async {
        final omelette = await recipe('Omelette', '3 eggs', servings: 1);
        final eggs = (await pantry.add('4 eggs'))!;
        final m = await meal(sat, omelette, servings: 2); // 6 eggs

        await plans.setStatus(m, MealStatus.made);
        final gone = await row(eggs);
        expect(gone.goneReason, PantryGone.used);
        expect(gone.shareLeft, 0);
        expect(await names(), isEmpty);
        expect((await usesOf(m)).single.finished, isTrue);

        await plans.setStatus(m, MealStatus.planned);
        final back = await row(eggs);
        expect(back.goneAt, isNull);
        expect(back.shareLeft, 1);
      },
    );

    test('an item thrown out after it was used up stays out', () async {
      final omelette = await recipe('Omelette', '3 eggs', servings: 1);
      final eggs = (await pantry.add('2 eggs'))!;
      final m = await meal(sat, omelette, servings: 1);
      await plans.setStatus(m, MealStatus.made);
      await pantry.markGone([eggs], PantryGone.thrownOut);
      await plans.setStatus(m, MealStatus.planned);
      expect((await row(eggs)).goneReason, PantryGone.thrownOut);
    });

    test('for more or fewer once made: the pantry follows (D-455)', () async {
      final egg = await recipe('Boiled egg', '1 egg', servings: 1);
      final eggs = (await pantry.add('12 eggs'))!;
      final m = await meal(sat, egg, servings: 1);
      await plans.setStatus(m, MealStatus.made);
      expect((await row(eggs)).shareLeft, closeTo(11 / 12, 0.001));
      await plans.setPortion(m, 2);
      expect((await row(eggs)).shareLeft, closeTo(10 / 12, 0.001));
      await plans.setServings(m, 4);
      expect((await row(eggs)).shareLeft, closeTo(8 / 12, 0.001));
      await plans.setPortion(m, 0.5); // 3 to cook
      expect((await row(eggs)).shareLeft, closeTo(9 / 12, 0.001));
      expect(await usesOf(m), hasLength(1));
      await plans.setStatus(m, MealStatus.planned);
      expect((await row(eggs)).shareLeft, closeTo(1, 0.001));
      // Not made: changing it takes nothing.
      await plans.setPortion(m, 2);
      expect((await row(eggs)).shareLeft, closeTo(1, 0.001));
    });

    test('that took nothing still takes nothing when it changes, '
        'whatever was bought since', () async {
      final egg = await recipe('Boiled egg', '1 egg', servings: 1);
      final m = await meal(sat, egg, servings: 1);
      await plans.setStatus(m, MealStatus.made);
      final eggs = (await pantry.add('12 eggs'))!;
      await plans.setServings(m, 3);
      expect((await row(eggs)).shareLeft, 1);
      // Nor when it's deleted and brought back.
      await plans.restoreMeals(await plans.deleteMeal(m));
      expect((await row(eggs)).shareLeft, 1);
      await plans.restoreMeals(await plans.deleteMeals([m]));
      expect((await row(eggs)).shareLeft, 1);
    });

    test('another dish once made: its food comes off, and the first one\'s '
        'goes back', () async {
      final egg = await recipe('Boiled egg', '1 egg', servings: 1);
      final rice = await recipe('Rice', '1 lb rice', servings: 1);
      final eggs = (await pantry.add('12 eggs'))!;
      final bag = (await pantry.add('2 lb rice'))!;
      final m = await meal(sat, egg, servings: 1);
      await plans.setStatus(m, MealStatus.made);
      await plans.changeRecipe(m, rice);
      expect((await row(eggs)).shareLeft, closeTo(1, 0.001));
      expect((await row(bag)).shareLeft, closeTo(0.5, 0.001));
    });

    test('deleted on its own gives its food back, and Undo takes it again; '
        'several at once keep it off', () async {
      final egg = await recipe('Boiled egg', '1 egg', servings: 1);
      final eggs = (await pantry.add('12 eggs'))!;
      final m = await meal(sat, egg, servings: 1);
      await plans.setStatus(m, MealStatus.made);
      final ids = await plans.deleteMeal(m);
      expect((await row(eggs)).shareLeft, closeTo(1, 0.001));
      await plans.restoreMeals(ids);
      expect((await row(eggs)).shareLeft, closeTo(11 / 12, 0.001));

      final many = await plans.deleteMeals([m]);
      expect((await row(eggs)).shareLeft, closeTo(11 / 12, 0.001));
      await plans.restoreMeals(many);
      expect((await row(eggs)).shareLeft, closeTo(11 / 12, 0.001));
    });

    test('leftovers and eating out take nothing', () async {
      final chili = await recipe('Chili', '1 lb ground beef');
      final beef = (await pantry.add('2 lb ground beef'))!;
      final left = await meal(sat, chili, mode: MealMode.leftovers);
      final out = await meal(sat, null, mode: MealMode.eatOut);
      await plans.setStatus(left, MealStatus.made);
      await plans.setStatus(out, MealStatus.made);
      expect((await row(beef)).shareLeft, 1);
    });
  });

  group('Count meals as made', () {
    test('off: nothing changes', () async {
      final toast = await recipe('Toast', '2 slices bread');
      final m = await meal(sat.add(-1), toast);
      clock = DateTime(2026, 12, 21, 8);
      expect(await plans.markPastMealsMade(), 0);
      final status = await (db.select(
        db.plannedMeals,
      )..where((p) => p.id.equals(m))).getSingle();
      expect(status.status, MealStatus.planned);
    });

    test('from the day it was turned on up to yesterday, planned meals '
        'become made and take their food', () async {
      final omelette = await recipe('Omelette', '2 eggs', servings: 1);
      final eggs = (await pantry.add('12 eggs'))!;
      await settings.setAutoMadeSince(sat);
      expect(await settings.autoMadeSinceDay(), sat);

      final before = await meal(sat.add(-1), omelette, servings: 1);
      final satMeal = await meal(sat, omelette, servings: 1);
      final sunMeal = await meal(sat.add(1), omelette, servings: 1);
      final skipped = await meal(sat.add(1), omelette, slot: MealSlot.lunch);
      await plans.setStatus(skipped, MealStatus.skipped);
      final nothing = await meal(sat, null, mode: MealMode.skip);
      final today = await meal(sat.add(2), omelette, servings: 1);

      // On the day it's turned on, nothing is over yet.
      expect(await plans.markPastMealsMade(), 0);

      clock = DateTime(2026, 12, 21, 8); // Monday
      expect(await plans.markPastMealsMade(), 2);
      Future<MealStatus> status(String id) async => (await (db.select(
        db.plannedMeals,
      )..where((p) => p.id.equals(id))).getSingle()).status;
      expect(await status(before), MealStatus.planned);
      expect(await status(satMeal), MealStatus.made);
      expect(await status(sunMeal), MealStatus.made);
      expect(await status(skipped), MealStatus.skipped);
      expect(await status(nothing), MealStatus.planned);
      expect(await status(today), MealStatus.planned);
      expect((await row(eggs)).shareLeft, closeTo(8 / 12, 0.001));

      // Again: nothing more.
      expect(await plans.markPastMealsMade(), 0);

      await settings.setAutoMadeSince(null);
      expect(await settings.autoMadeSinceDay(), isNull);
    });
  });
}
