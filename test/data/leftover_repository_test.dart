import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/leftovers/leftovers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

late AppDatabase db;
late PlanRepository plans;
late LeftoverRepository leftovers;

/// The app's clock: Saturday 19 December 2026, noon, unless a test moves it.
late DateTime clock;
final sat = Day(2026, 12, 19);

Future<String> recipe(String title, {int? fridgeDays}) => RecipeRepository(
  db,
).saveRecipe(RecipeDraft(title: title, servings: 4, fridgeDays: fridgeDays));

Future<String> cook(
  String? recipeId, {
  Day? day,
  int servings = 4,
  int people = 1,
}) => plans.addMeal(
  day: day ?? sat,
  slot: MealSlot.dinner,
  recipeId: recipeId,
  servings: servings,
  people: people,
);

/// A meal eating the leftovers of [mealId], the day after unless [day].
Future<String> eatLater(String mealId, String recipeId, {Day? day}) async {
  final id = await plans.addMeal(
    day: day ?? sat.add(1),
    slot: MealSlot.lunch,
    mode: MealMode.leftovers,
    recipeId: recipeId,
    servings: 1,
    people: 1,
  );
  await (db.update(db.plannedMeals)..where((m) => m.id.equals(id))).write(
    PlannedMealsCompanion(leftoverOfId: Value(mealId)),
  );
  return id;
}

Future<void> made(String id) => plans.setStatus(id, MealStatus.made);
Future<void> unmade(String id) => plans.setStatus(id, MealStatus.planned);

Future<List<LeftoverDish>> all() => leftovers.watch().first;

/// "Chili 3, Soup 1".
Future<String> list() async =>
    [for (final d in await all()) '${d.title} ${d.left}'].join(', ');

Future<int> servingsOf(String mealId) async =>
    (await plans.watchMeal(mealId).first)!.meal.servings;

/// What's left over (3a, D-350).
void main() {
  setUp(() {
    clock = DateTime(2026, 12, 19, 12);
    db = AppDatabase(NativeDatabase.memory());
    plans = PlanRepository(db, now: () => clock);
    leftovers = LeftoverRepository(db, now: () => clock);
  });
  tearDown(() => db.close());

  group('a cooked meal', () {
    test('marked Made leaves what nobody ate, good for its recipe\'s days or '
        '3; un-marking takes it off, marking again brings it back', () async {
      final chili = await cook(await recipe('Chili', fridgeDays: 5));
      expect(await all(), isEmpty);
      await made(chili);
      final d = (await all()).single;
      expect((d.title, d.left, d.place), ('Chili', 3.0, PantryPlace.fridge));
      expect((d.madeOn, d.expiresOn), (sat, sat.add(5)));

      await unmade(chili);
      expect(await all(), isEmpty);
      await made(chili);
      expect(await list(), 'Chili 3.0');
      await plans.setStatus(chili, MealStatus.skipped);
      expect(await all(), isEmpty);

      await made(await cook(await recipe('Soup')));
      expect((await all()).single.expiresOn, sat.add(3));
    });

    test('that was all eaten leaves nothing', () async {
      await made(await cook(await recipe('Chili'), servings: 2, people: 2));
      expect(await all(), isEmpty);
    });

    test('from two days ago keeps from its own day; one marked ahead of its '
        'day keeps from today', () async {
      await made(await cook(await recipe('Chili'), day: sat.add(-2)));
      expect((await all()).single.expiresOn, sat.add(1));
      await made(await cook(await recipe('Soup'), day: sat.add(2)));
      expect((await all()).last.madeOn, sat);
    });

    test('changed after it was made changes what is left by the difference, '
        'and keeps what was eaten off', () async {
      final chili = await cook(await recipe('Chili'));
      await made(chili);
      await plans.eatLeftover((await all()).single);
      expect(await list(), 'Chili 2.0');
      await plans.setServings(chili, 5);
      expect(await list(), 'Chili 3.0');
      await plans.setPortion(chili, 2); // cooks 1 more, eats 1 more
      expect(await list(), 'Chili 3.0');
      await plans.changeRecipe(chili, await recipe('Stew'));
      expect(await list(), 'Stew 3.0');
    });

    test('all eaten, or thrown out, or deleted, stays so when the meal '
        'changes without more to eat', () async {
      final chili = await cook(await recipe('Chili'));
      await made(chili);
      await plans.eatLeftover((await all()).single, all: true);
      await plans.setPeople(chili, 2);
      expect(await all(), isEmpty);
      await plans.setServings(chili, 6);
      expect(await list(), 'Chili 1.0');

      await leftovers.markGone((await all()).single.id, LeftoverGone.thrownOut);
      await plans.setServings(chili, 8);
      expect(await all(), isEmpty);

      final soup = await cook(await recipe('Soup'));
      await made(soup);
      await leftovers.delete((await all()).single.id);
      await plans.setServings(soup, 8);
      expect(await all(), isEmpty);
    });

    test(
      'its sheet sets what is left, also when nothing was planned to be',
      () async {
        final chili = await cook(await recipe('Chili'), servings: 1);
        expect(await leftovers.watchLeftOf(chili).first, isNull);
        await made(chili);
        expect(await leftovers.watchLeftOf(chili).first, 0);
        await leftovers.setLeftOf(chili, 2);
        expect(await leftovers.watchLeftOf(chili).first, 2);
        expect(await list(), 'Chili 2.0');
        await leftovers.setLeftOf(chili, 0);
        expect(await all(), isEmpty);
        await leftovers.setLeftOf(chili, 1);
        expect(await list(), 'Chili 1.0');
      },
    );

    test('a single item leaves nothing; restaurant food does', () async {
      final foods = db.into(db.ownFoods);
      final store = await foods.insertReturning(
        OwnFoodsCompanion.insert(name: 'Chips', amount: '1 bag'),
      );
      final out = await foods.insertReturning(
        OwnFoodsCompanion.insert(
          name: 'Pizza',
          amount: '1 slice',
          bought: const Value('restaurant'),
        ),
      );
      for (final (food, title) in [(store, 'Chips'), (out, 'Pizza')]) {
        final id = await recipe(title);
        await (db.update(db.recipes)..where((r) => r.id.equals(id))).write(
          RecipesCompanion(ownFoodId: Value(food.id)),
        );
        await made(await cook(id));
      }
      expect(await list(), 'Pizza 3.0');
    });

    test("a shared dish is on the cook's phone only", () async {
      final me = await (db.select(
        db.profiles,
      )..where((p) => p.isMe.equals(true))).getSingle();
      await db
          .into(db.sharedPlans)
          .insert(
            SharedPlansCompanion.insert(
              id: const Value('p'),
              name: 'Home',
              startDay: sat,
              endDay: sat.add(6),
              ownerId: me.id,
              inviteCode: 'K7QM4X2P',
            ),
          );
      final chili = await recipe('Chili');
      Future<String> shared(String? by) async {
        final id = await cook(chili, servings: 4, people: 2);
        await (db.update(db.plannedMeals)..where((m) => m.id.equals(id))).write(
          PlannedMealsCompanion(
            sharedPlanId: const Value('p'),
            claimedBy: Value(by),
          ),
        );
        return id;
      }

      await made(await shared('sam'));
      await made(await shared(null));
      expect(await all(), isEmpty);
      await made(await shared(me.id));
      expect(await list(), 'Chili 2.0');
    });
  });

  group('a leftovers meal', () {
    test('shows on its dish until it is made; then it takes its servings, '
        'and un-marking puts them back', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, servings: 2);
      final lunch = await eatLater(chili, r);
      await made(chili);
      final d = (await all()).single;
      expect(d.plannedFor.single, (
        mealId: lunch,
        day: sat.add(1),
        slot: MealSlot.lunch,
        servings: 1.0,
      ));
      await made(lunch);
      expect(await all(), isEmpty);
      await unmade(lunch);
      expect(await list(), 'Chili 1.0');
      await plans.setStatus(lunch, MealStatus.skipped);
      expect(await list(), 'Chili 1.0');
      expect((await all()).single.plannedFor, isEmpty);
    });

    test('made before the meal it comes from was marked counts all the '
        'same', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, servings: 3);
      final lunch = await eatLater(chili, r);
      await made(lunch);
      expect(await all(), isEmpty);
      await made(chili);
      expect(await list(), 'Chili 1.0');
    });

    test('is not put back into a dish thrown out since', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, servings: 3);
      final lunch = await eatLater(chili, r);
      await made(chili);
      await made(lunch);
      await leftovers.markGone((await all()).single.id, LeftoverGone.thrownOut);
      await unmade(lunch);
      expect(await all(), isEmpty);
    });

    test('deleted, or eaten in another amount, once its dish is cooked: '
        'what was cooked stays', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, servings: 3);
      final lunch = await eatLater(chili, r);
      await made(chili);
      final ids = await plans.deleteMeal(lunch);
      expect(await servingsOf(chili), 3);
      expect(await list(), 'Chili 2.0');
      await plans.restoreMeals(ids);
      expect(await servingsOf(chili), 3);
      await made(lunch);
      await plans.setPortion(lunch, 1.5);
      expect(await servingsOf(chili), 3);
      expect(await list(), 'Chili 0.5');
    });

    test('a meal not made yet is still cooked for fewer', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, servings: 2);
      final lunch = await eatLater(chili, r);
      await plans.deleteMeal(lunch);
      expect(await servingsOf(chili), 1);
    });

    test('"Count meals as made" does both, in order', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, servings: 3);
      await eatLater(chili, r);
      await SettingsRepository(db).setAutoMadeSince(sat);
      clock = DateTime(2026, 12, 21, 8);
      expect(await plans.markPastMealsMade(), 2);
      expect(await list(), 'Chili 1.0');
    });
  });

  group('eating from the list', () {
    test("today's planned leftovers become Made, so they are not taken "
        'twice; Undo plans them again', () async {
      final r = await recipe('Chili');
      final chili = await cook(r, day: sat.add(-1), servings: 4);
      final lunch = await eatLater(chili, r, day: sat);
      await made(chili);
      final eaten = await plans.eatLeftover((await all()).single);
      expect(await list(), 'Chili 2.0');
      Future<MealStatus> status() async =>
          (await plans.watchMeal(lunch).first)!.meal.status;
      expect(await status(), MealStatus.made);
      await plans.undoEat(eaten);
      expect(await list(), 'Chili 3.0');
      expect(await status(), MealStatus.planned);

      final gone = await plans.eatLeftover((await all()).single, all: true);
      expect(await all(), isEmpty);
      expect(await status(), MealStatus.made);
      await plans.undoEat(gone);
      expect(await list(), 'Chili 3.0');
      expect(await status(), MealStatus.planned);
    });

    test("another day's stay planned", () async {
      final r = await recipe('Chili');
      final chili = await cook(r);
      final lunch = await eatLater(chili, r);
      await made(chili);
      await plans.eatLeftover((await all()).single);
      expect(await list(), 'Chili 2.0');
      expect(
        (await plans.watchMeal(lunch).first)!.meal.status,
        MealStatus.planned,
      );
    });

    test('the last serving takes it off; Undo brings it back', () async {
      await leftovers.add('Pizza');
      final eaten = await plans.eatLeftover((await all()).single);
      expect(await all(), isEmpty);
      await plans.undoEat(eaten);
      expect(await list(), 'Pizza 1.0');
    });
  });

  test('added by hand: 3 days in the fridge, no date in the freezer, a fresh '
      'one out of it; a blank name adds nothing', () async {
    expect(await leftovers.add('  '), isNull);
    final pizza = (await leftovers.add(' Pizza ', servings: 2))!;
    expect((await all()).single.expiresOn, sat.add(3));
    final before = await leftovers.row(pizza);
    await leftovers.setPlace(pizza, PantryPlace.freezer);
    expect((await all()).single.expiresOn, isNull);
    clock = DateTime(2026, 12, 29, 12);
    await leftovers.setPlace(pizza, PantryPlace.fridge);
    expect((await all()).single.expiresOn, Day(2027, 1, 1));
    await leftovers.putBack(before);
    expect((await all()).single.expiresOn, sat.add(3));
    expect(await list(), 'Pizza 2.0');
  });
}
