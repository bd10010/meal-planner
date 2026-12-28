import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/sharing/shared_meals.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// Shared dishes in the rest of the app (5c-1, D-279 to D-281): what
/// counts as "mine", the shopping list, servings, and the dish actions.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeSyncServer server;
  late Phone ben;
  late Phone sam;
  late String plan;
  late String chili;
  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'u-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'u-sam');
    await ben.signIn('Ben');
    await sam.signIn('Sam');
    plan = await gameNight(server, ben, sam);
    chili = await ben.sharedDish(
      plan,
      sat9,
      await ben.recipe('Chili', lines: ['1 lb beef', '1 onion']),
    );
    await ben.sync.syncNow();
    await sam.sync.syncNow();
  });
  tearDown(() async {
    await ben.close();
    await sam.close();
  });

  Future<List<String>> mine(Phone p) async => [
    for (final v in await p.plans.watchDays(sat9, sat9).first) v.meal.id,
  ];
  Future<List<String>> onList(Phone p) async => [
    for (final s in await ShoppingRepository(
      p.db,
    ).watchSources(PlanPeriod(sat9, sat9)).first)
      s.name,
  ];

  test(
    'Mine shows only the shared dishes you\'re eating; Shared shows them '
    'all; deleting one on Mine means you\'re not eating it, with Undo',
    () async {
      expect(await mine(sam), [chili]);
      final deleted = await sam.plans.deleteMeal(chili);
      expect(deleted, [chili]);
      expect(await mine(sam), isEmpty);
      final shared = await sam.plans.watchSharedDays(plan).first;
      expect([for (final v in shared) v.meal.id], [chili]);
      expect((await sam.meal(chili))!.deletedAt, isNull);
      expect((await sam.meal(chili))!.people, 1, reason: 'only Ben now');

      await sam.sync.syncNow();
      await ben.sync.syncNow();
      expect(await mine(ben), [chili], reason: 'Ben still eats it');
      expect((await ben.meal(chili))!.servings, 1);

      await sam.plans.restoreMeals(deleted);
      expect(await mine(sam), [chili]);
      await sam.sync.syncNow();
      await ben.sync.syncNow();
      expect((await ben.meal(chili))!.servings, 2);
      final month = await sam.plans.watchShared(sat9, sat9).first;
      expect([for (final v in month) v.meal.id], [chili]);
    },
  );

  test('a shared dish is on nobody\'s list until someone says they\'ll '
      'make it; then only theirs, for everyone eating', () async {
    expect(await onList(ben), isEmpty);
    expect(await onList(sam), isEmpty);
    await sam.shared.claim([chili]);
    expect(await onList(sam), ['1 lb beef', '1 onion']);
    final sources = await ShoppingRepository(
      sam.db,
    ).watchSources(PlanPeriod(sat9, sat9)).first;
    expect(sources.first.factor, 1, reason: '2 servings of a 2-serving recipe');
    await sam.sync.syncNow();
    await ben.sync.syncNow();
    expect(await onList(ben), isEmpty, reason: 'Sam makes it');
    expect((await ben.meal(chili))!.claimedBy, 'p-sam');

    await sam.shared.unclaim(chili);
    expect(await onList(sam), isEmpty);
    await ben.shared.unclaim(chili); // not Ben's: nothing happens
    expect((await sam.meal(chili))!.claimedBy, isNull);
  });

  group('a dish you said you\'d make, with no shopping period (D-283)', () {
    final thu7 = Day(2027, 1, 7);
    late ShoppingRepository list;
    late PeriodRepository periods;
    setUp(() async {
      list = ShoppingRepository(sam.db);
      periods = PeriodRepository(sam.db, sam.plans);
      await sam.shared.claim([chili]);
    });
    Future<List<String>> keys(Future<List<ShoppingSource>> sources) async => [
      for (final l in buildShoppingLines(await sources)) l.key,
    ];
    Future<Set<String>> ticked(Day end, {String? sharedPlanId}) async => {
      for (final i
          in await list.watchItems(end, sharedPlanId: sharedPlanId).first)
        if (i.name == null && i.checkedAt != null) i.itemKey,
    };

    test('is on the shared plan\'s own list, only yours and only until its '
        'day; a period that covers it takes it over', () async {
      final trip = (await list.watchSharedTrips(thu7).first).single;
      expect(trip.sharedPlanId, plan);
      expect(trip.name, 'Game night');
      expect(trip.range, PlanPeriod(sat9, sat9));
      expect(trip.shoppingDay, thu7);
      final sources = await list.watchSharedSources(plan, thu7).first;
      expect([for (final s in sources) s.name], ['1 lb beef', '1 onion']);

      expect(await list.watchSharedTrips(sat9).first, hasLength(1));
      expect(await list.watchSharedTrips(sat9.add(1)).first, isEmpty);
      await sam.sync.syncNow();
      await ben.sync.syncNow();
      expect(
        await ShoppingRepository(ben.db).watchSharedTrips(thu7).first,
        isEmpty,
      );

      // A period next to it changes nothing; making one was never automatic.
      expect(await periods.periods(), isEmpty);
      final p = await periods.addPeriod(thu7, thu7.add(1));
      expect(await list.watchSharedTrips(thu7).first, hasLength(1));
      await periods.changeDates(p.id, thu7, sat9);
      expect(await list.watchSharedTrips(thu7).first, isEmpty);
      expect(await list.watchSharedSources(plan, thu7).first, isEmpty);
      expect(await onList(sam), ['1 lb beef', '1 onion']);

      await periods.deletePeriod(p.id);
      expect(await list.watchSharedTrips(thu7).first, hasLength(1));
      await sam.shared.unclaim(chili);
      expect(await list.watchSharedTrips(thu7).first, isEmpty);
    });

    test('keeps its ticks and hand-added items when a period takes it over, '
        'and unticking there stays unticked', () async {
      final [beef, onion] = await keys(
        list.watchSharedSources(plan, thu7).first,
      );
      await list.setTicked(sat9, beef, true, sharedPlanId: plan);
      await list.setTicked(sat9, 'not in the chili', true, sharedPlanId: plan);
      await list.addItem(sat9, 'paper towels');
      expect(await ticked(sat9, sharedPlanId: plan), contains(beef));

      final p = await periods.addPeriod(thu7, sat9);
      expect(await ticked(sat9), {beef});
      expect(onion, isNot(beef));
      final added = await list.watchItems(sat9).first;
      expect([for (final i in added) ?i.name], ['paper towels']);

      await list.setTicked(sat9, beef, false);
      await periods.changeDates(p.id, thu7.add(1), sat9);
      expect(await ticked(sat9), isEmpty);
    });

    test('a period ending on the plan\'s last day has ticks of its own; '
        'Untick all on one leaves the other\'s', () async {
      final [beef, _] = await keys(list.watchSharedSources(plan, thu7).first);
      await list.setTicked(sat9, beef, true, sharedPlanId: plan);
      expect(await ticked(sat9), isEmpty);
      await list.setTicked(sat9, 'milk', true);
      expect(await ticked(sat9, sharedPlanId: plan), {beef});

      final undo = await list.untickAll(sat9, sharedPlanId: plan);
      expect(undo, hasLength(1));
      expect(await ticked(sat9, sharedPlanId: plan), isEmpty);
      expect(await ticked(sat9), {'milk'});
      await list.retick(undo);
      expect(await ticked(sat9, sharedPlanId: plan), {beef});
    });

    test('hand-added items come along to a period that ends before the '
        'plan does', () async {
      final trip = await sam.shared.create(
        name: 'Trip',
        start: Day(2027, 1, 12),
        end: Day(2027, 1, 20),
      );
      final soup = await sam.sharedDish(
        trip,
        Day(2027, 1, 13),
        await sam.recipe('Soup', lines: ['1 leek']),
      );
      await sam.shared.claim([soup]);
      expect(
        [for (final t in await list.watchSharedTrips(thu7).first) t.name],
        ['Game night', 'Trip'],
      );
      await list.addItem(Day(2027, 1, 20), 'ice');
      await periods.addPeriod(Day(2027, 1, 11), Day(2027, 1, 15));
      final items = await list.watchItems(Day(2027, 1, 15)).first;
      expect([for (final i in items) i.name], ['ice']);
    });
  });

  test('your portion is yours: your day shows it, and the servings and the '
      'server don\'t change', () async {
    await sam.plans.setPortion(chili, 1.5);
    final view = (await sam.plans.watchDays(sat9, sat9).first).single;
    expect(view.meal.portion, 1.5);
    expect(view.meal.servings, 2);
    expect(await sam.outboxCount(), 0, reason: 'a portion never goes up');
  });

  test('servings follow who\'s eating, guests, the cook\'s extra and the '
      'leftovers\' eaters', () async {
    await ben.shared.setGuests(chili, 2);
    expect((await ben.meal(chili))!.people, 4);
    expect((await ben.meal(chili))!.servings, 4);
    await ben.shared.setExtraServings(chili, 1);
    expect((await ben.meal(chili))!.servings, 5);
    await ben.shared.setEating(chili, 'p-sam', false);
    expect((await ben.meal(chili))!.people, 3);
    expect((await ben.meal(chili))!.servings, 4);

    // Leftovers on Sunday for both: two more servings cooked on Saturday.
    final sun = sat9.add(1);
    await ben.db.customUpdate(
      'UPDATE shared_plans SET end_day = ? WHERE id = ?',
      variables: [Variable(sun.iso), Variable(plan)],
      updates: {ben.db.sharedPlans},
    );
    final leftovers = await ben.shared.addDish(
      planId: plan,
      day: sun,
      slot: MealSlot.lunch,
      mode: MealMode.leftovers,
      recipeId: (await ben.meal(chili))!.recipeId,
    );
    await ben.db.customUpdate(
      'UPDATE planned_meals SET leftover_of_id = ? WHERE id = ?',
      variables: [Variable(chili), Variable(leftovers)],
      updates: {ben.db.plannedMeals},
    );
    await refreshSharedServings(ben.db, [plan]);
    expect((await ben.meal(leftovers))!.servings, 2);
    expect((await ben.meal(chili))!.servings, 6);

    // All of it reaches Sam, worked out the same there.
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect((await sam.meal(chili))!.servings, 6);
    expect(await mine(sam), isEmpty, reason: 'Sam is tapped off');
  });

  test(
    'a new plan keeps shared dishes; changing or deleting a period '
    'leaves them alone; past meals aren\'t counted made for others',
    () async {
      final kept = await sam.plans.keptMeals(PlanPeriod(sat9, sat9));
      expect(
        [for (final k in kept) k.recipeId],
        [(await sam.meal(chili))!.recipeId],
      );
      await sam.plans.savePlan(
        period: PlanPeriod(sat9, sat9),
        shoppingDay: sat9,
        settings: const PlanSettings(),
        seed: 1,
        meals: const [],
      );
      expect((await sam.meal(chili))!.deletedAt, isNull);

      final periods = PeriodRepository(sam.db, sam.plans);
      final period = (await periods.periods()).single;
      final edit = await periods.deletePeriod(period.id);
      expect(edit.mealIds, isEmpty);
      expect((await sam.meal(chili))!.deletedAt, isNull);

      // Not eating it: the planner doesn't count it as yours.
      await sam.shared.setEating(chili, 'p-sam', false);
      expect(await sam.plans.keptMeals(PlanPeriod(sat9, sat9)), isEmpty);
    },
  );

  test('others\' recipes stay out of your Library, its count and the '
      'planner, and don\'t block a name', () async {
    final library = await sam.recipes.watchLibrary(const LibraryFilter()).first;
    expect([for (final c in library) c.title], isNot(contains('Chili')));
    expect(await sam.recipes.watchCount().first, 0);
    expect(await sam.plans.plannerRecipes(), isEmpty);
    expect(await sam.recipes.sameNameAs('Chili'), isNull);
    // Its page still opens: the dish needs it.
    final recipeId = (await sam.meal(chili))!.recipeId!;
    expect((await sam.recipes.loadRecipe(recipeId))!.recipe.title, 'Chili');
  });

  test('Just me, Put on the plan and Delete for everyone, each with Undo, '
      'each reaching the other phone', () async {
    // Just me: off the plan for everyone, a copy on Sam's own week.
    final copy = await sam.shared.justMe(chili);
    expect((await sam.meal(chili))!.deletedAt, isNotNull);
    expect((await sam.meal(copy))!.sharedPlanId, isNull);
    expect(await mine(sam), [copy]);
    await sam.shared.undoJustMe(chili, copy);
    expect(await mine(sam), [chili]);

    // Put on: Sam's own lunch goes on Game night.
    final lunch = await sam.plans.addMeal(
      day: sat9,
      slot: MealSlot.lunch,
      title: 'Nachos',
      servings: 1,
      people: 1,
    );
    final onPlan = await sam.shared.putOn(lunch, plan);
    expect((await sam.meal(lunch))!.deletedAt, isNotNull);
    expect((await sam.meal(onPlan))!.sharedPlanId, plan);
    expect((await sam.meal(onPlan))!.claimedBy, isNull);
    await sam.sync.syncNow();
    await ben.sync.syncNow();
    expect((await ben.meal(onPlan))!.title, 'Nachos');
    await sam.shared.undoPutOn(lunch, onPlan);
    expect((await sam.meal(lunch))!.deletedAt, isNull);
    await sam.sync.syncNow();
    await ben.sync.syncNow();
    expect((await ben.meal(onPlan))!.deletedAt, isNotNull);

    // Delete for everyone, then Undo.
    final gone = await ben.shared.deleteDishes([chili]);
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect((await sam.meal(chili))!.deletedAt, isNotNull);
    await ben.shared.restoreDishes(gone);
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect((await sam.meal(chili))!.deletedAt, isNull);
  });

  test(
    'a shared dish moves only within its plan\'s days, for everyone',
    () async {
      await sam.plans.moveMeal(chili, sat9.add(3), MealSlot.lunch);
      final moved = (await sam.meal(chili))!;
      expect((moved.day, moved.slot), (sat9, MealSlot.lunch));
    },
  );

  test('marking past meals made leaves shared dishes alone: each phone '
      'says for itself', () async {
    final soup = await sam.recipe('Soup');
    final own = await sam.plans.addMeal(
      day: sat9,
      slot: MealSlot.lunch,
      recipeId: soup,
      servings: 1,
      people: 1,
    );
    await SettingsRepository(sam.db).setAutoMadeSince(Day(2027, 1, 1));
    final later = PlanRepository(sam.db, now: () => DateTime(2027, 1, 11));
    await later.markPastMealsMade();
    expect((await sam.meal(own))!.status, MealStatus.made);
    expect((await sam.meal(chili))!.status, MealStatus.planned);
  });

  test('Made takes a shared dish\'s food only from the pantry of whoever '
      'makes it', () async {
    final tacos = await ben.recipes.saveRecipe(
      RecipeDraft(
        title: 'Tacos',
        servings: 2,
        ingredients: ingredientDraftsFromText('1 lb ground beef', newId: newId),
      ),
    );
    final dish = await ben.sharedDish(plan, sat9, tacos);
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    final pantry = PantryRepository(sam.db);
    final beef = (await pantry.add('2 lb ground beef'))!;
    Future<double> left() async => (await (sam.db.select(
      sam.db.pantryItems,
    )..where((i) => i.id.equals(beef))).getSingle()).shareLeft;

    await sam.plans.setStatus(dish, MealStatus.made);
    expect(await left(), 1, reason: 'nobody claimed it');
    await sam.plans.setStatus(dish, MealStatus.planned);
    await sam.shared.claim([dish]);
    await sam.plans.setStatus(dish, MealStatus.made);
    expect(await left(), lessThan(1), reason: 'Sam makes it');
  });
}
