import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/repositories/settings_repository.dart';
import 'package:meal_planner/data/seed/starter_items.dart';
import 'package:meal_planner/domain/nutrition/grams.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../helpers.dart';

void main() {
  group('the list (D-130)', () {
    test('every item reads, weighs, prices and has meals', () {
      final names = <String>{};
      for (final s in starterItems) {
        final f = s.toOwnFood();
        expect(names.add(s.name.toLowerCase()), isTrue, reason: s.name);
        expect(f.per.grams, isNotNull, reason: '${s.name}: a weight');
        // Written as it reads back, so the sheet shows what's here.
        expect(f.per.text, s.amount, reason: s.name);
        expect(f.priceProblem, isNull, reason: s.name);
        if (s.priceFor case final p?) {
          expect(f.priceFor!.text, p, reason: s.name);
        }
        expect(f.priceGrams, greaterThan(0), reason: s.name);
        expect(s.meals, isNotEmpty, reason: s.name);
        expect(s.meals, isNot(contains(MealSlot.snack)), reason: s.name);
        // The calories agree with the macros (4/9/4), so a typo shows.
        final fromMacros = 4 * s.protein + 9 * s.fat + 4 * s.carbs;
        expect(
          (fromMacros - s.kcal).abs(),
          lessThan(s.kcal * 0.2 + 10),
          reason: '${s.name}: $fromMacros from macros, ${s.kcal} kcal',
        );
      }
      expect(starterItems.length, greaterThanOrEqualTo(40));
    });

    test('the meals the owner asked for', () {
      Set<MealSlot> of(String name) =>
          starterItems.firstWhere((s) => s.name == name).meals;
      const bl = {MealSlot.breakfast, MealSlot.lunch};
      expect(of('Banana'), bl);
      expect(of('Raisins'), bl);
      expect(of('Almonds'), {MealSlot.lunch});
      expect(of('Black beans'), {MealSlot.dinner});
      expect(of('Chicken noodle soup'), {MealSlot.dinner});
      expect(of('Potato chips'), {MealSlot.dinner});
      expect(of('Dinner roll'), {MealSlot.dinner});
    });

    test('their one line, as the shopping list will read it', () {
      String line(String name) => itemLine(
        starterItems.firstWhere((s) => s.name == name).toOwnFood(),
      ).rawText;
      expect(line('Banana'), '1 Banana');
      expect(line('Black beans'), '½ can Black beans');
      expect(line('Almonds'), '¼ cup Almonds');
      expect(line('Crackers'), '10 Crackers');
      expect(line('Potato chips'), '1 oz Potato chips');
    });

    test('a price per package buys the package', () {
      final grapes = starterItems
          .firstWhere((s) => s.name == 'Grapes')
          .toOwnFood();
      expect(grapes.priceGrams, closeTo(907.2, 0.1));
      expect(grapes.priceFor!.text, '2 lb');
      final beans = starterItems
          .firstWhere((s) => s.name == 'Black beans')
          .toOwnFood()
          .toFood();
      expect(beans.packageGrams, 260);
      expect(beans.centsFor(130), closeTo(60.5, 0.1));
      final banana = starterItems
          .firstWhere((s) => s.name == 'Banana')
          .toOwnFood()
          .toFood();
      expect(banana.buyEach, isTrue);
    });
  });

  group('own foods borrow the table\'s measures (D-130)', () {
    tearDown(() => useOwnFoods(const []));

    test('a banana by the piece still knows a cup of it', () {
      useOwnFoods([
        starterItems.firstWhere((s) => s.name == 'Banana').toOwnFood().toFood(),
      ]);
      final cup = measure(name: 'mashed banana', quantity: 1, unit: 'cup')!;
      expect(cup.food.id, startsWith('own:'));
      expect(cup.grams, 225);
      expect(cup.kcal, closeTo(105 / 118 * 225, 0.5));
      // Its own amount still wins.
      expect(measure(name: 'banana', quantity: 2)!.grams, 236);
    });

    test('black beans by the half can: a cup and a can', () {
      useOwnFoods([
        starterItems
            .firstWhere((s) => s.name == 'Black beans')
            .toOwnFood()
            .toFood(),
      ]);
      expect(
        measure(name: 'black beans', quantity: 1, unit: 'cup')!.grams,
        172,
      );
      expect(
        measure(name: 'black beans', quantity: 1, unit: 'can')!.grams,
        260,
      );
    });

    test('only an exact name borrows', () {
      final soup = OwnFood(
        id: 's',
        name: 'Chicken tortilla soup',
        per: parseFoodAmount('1 can (305 g)')!,
        kcal: 150,
      );
      useOwnFoods([soup.toFood()]);
      // Not the chicken's cup or "1 piece" (227 g): only its own can.
      final food = matchFood('chicken tortilla soup')!;
      expect(food.id, 'own:s');
      expect(food.gramsPerCup, isNull);
      expect(food.units.keys, ['can']);
      expect(
        measure(name: 'chicken tortilla soup', quantity: 1, unit: 'cup'),
        isNull,
      );
    });
  });

  group('batch 2: rice, quinoa, toast and drinks (D-210)', () {
    tearDown(() => useOwnFoods(const []));
    StarterItem of(String name) =>
        starterItems.firstWhere((s) => s.name == name);

    test('the drinks are drinks, the rest foods', () {
      final drinks = {
        for (final s in starterItems)
          if (s.course == ItemCourse.drink) s.name,
      };
      expect(drinks, {
        '2% milk',
        'Chocolate milk',
        'Orange juice',
        'Apple juice',
        'Soda',
        'Sports drink',
        'Protein shake',
      });
      for (final s in starterItems) {
        if (drinks.contains(s.name)) {
          expect((s.batch, s.toOwnFood().isDrink), (2, true), reason: s.name);
        }
      }
      for (final name in ['White rice', 'Quinoa', 'Toast']) {
        expect((of(name).batch, of(name).course), (2, ItemCourse.food));
      }
      expect(of('Toast').meals, {MealSlot.breakfast});
      expect(of('White rice').meals, {MealSlot.lunch, MealSlot.dinner});
    });

    test("rice, quinoa, toast, 2% milk and orange juice: the table's numbers "
        'for the amount', () {
      for (final (name, id) in [
        ('White rice', 'rice'),
        ('Quinoa', 'quinoa'),
        ('Toast', 'bread'),
        ('2% milk', 'low-fat milk'),
        ('Orange juice', 'orange juice'),
      ]) {
        final own = of(name).toOwnFood();
        final table = foodById(id)!;
        final g = own.per.grams!;
        expect(own.kcal, closeTo(table.kcal * g / 100, 1), reason: name);
        expect(own.protein, closeTo(table.protein * g / 100, 0.1));
        expect(own.carbs, closeTo(table.carbs * g / 100, 0.1));
        expect(
          own.priceCents! / own.priceGrams! * 1000,
          closeTo(table.centsPerKg, table.centsPerKg * 0.01),
          reason: '$name: price',
        );
      }
    });

    test("an own White rice is dry rice in recipes, and still knows "
        'cooked rice', () {
      useOwnFoods([of('White rice').toOwnFood().toFood()]);
      final cup = measure(name: 'white rice', quantity: 1, unit: 'cup')!;
      expect(cup.food.id, startsWith('own:'));
      expect(cup.grams, closeTo(185, 2));
      expect(cup.kcal, closeTo(675, 10));
      // "Steamed" is cooked: the table's cooked rice, not 3 times the
      // calories.
      final steamed = measure(
        name: 'steamed white rice',
        quantity: 1,
        unit: 'cup',
      )!;
      expect(steamed.food.id, 'cooked rice');
      expect(steamed.kcal, closeTo(205, 5));
    });

    test('toast by the slice, as bread', () {
      useOwnFoods([of('Toast').toOwnFood().toFood()]);
      final two = measure(name: 'toast', quantity: 2, unit: 'slice')!;
      expect(two.food.id, startsWith('own:'));
      expect(two.grams, 58);
    });
  });

  group('adding them', () {
    late AppDatabase db;
    late OwnFoodRepository foods;
    late SettingsRepository settings;

    setUp(() {
      db = testDatabase();
      foods = OwnFoodRepository(db);
      settings = SettingsRepository(db);
    });
    tearDown(() async {
      useOwnFoods(const []);
      await db.close();
    });

    Future<int> itemRecipes() async =>
        (await (db.select(
                  db.recipes,
                )..where((r) => r.ownFoodId.isNotNull() & r.deletedAt.isNull()))
                .get())
            .length;

    test('all of them, once; a saved name is kept as it is', () async {
      final mine = OwnFood(
        id: '',
        name: 'banana',
        per: parseFoodAmount('1 large (136 g)')!,
        kcal: 121,
      );
      await foods.save(mine);
      final added = await addStarterItems(foods);
      expect(added, starterItems.length - 1);
      final all = await foods.all();
      expect(all, hasLength(starterItems.length));
      expect(
        all.where((f) => f.name.toLowerCase() == 'banana').single.kcal,
        121,
      );
      // Each is a single item for its meals, with its hidden recipe.
      final beans = all.firstWhere((f) => f.name == 'Black beans');
      expect(beans.meals, {MealSlot.dinner});
      expect(beans.priceCents, 121);
      expect(await itemRecipes(), starterItems.length);
      expect(await addStarterItems(foods), 0);
    });

    test('at start only the first time: a deleted one stays deleted', () async {
      expect(await addStarterItemsOnce(foods, settings), starterItems.length);
      final apple = (await foods.all()).firstWhere((f) => f.name == 'Apple');
      await foods.delete(apple.id);
      expect(await addStarterItemsOnce(foods, settings), 0);
      expect((await foods.all()).map((f) => f.name), isNot(contains('Apple')));
      // The menu's "Add common single items" brings it back.
      expect(await addStarterItems(foods), 1);
    });

    test('a phone that had the first batch gets the second, once', () async {
      // As the phone was: batch 1 added (D-130), one deleted since.
      await addStarterItems(foods, batches: {1});
      await settings.setStarterItemsAdded();
      final first = starterItems.where((s) => s.batch == 1).length;
      final second = starterItems.length - first;
      expect(second, 10);
      expect(await addStarterItemsOnce(foods, settings), second);
      expect(await addStarterItemsOnce(foods, settings), 0);
      final milk = (await foods.all()).firstWhere((f) => f.name == '2% milk');
      expect(milk.isDrink, isTrue);
      expect(milk.meals, {MealSlot.breakfast, MealSlot.lunch, MealSlot.dinner});
      expect(await itemRecipes(), starterItems.length);
    });

    test('remove: only those still as the list made them, with Undo', () async {
      await addStarterItems(foods);
      final all = await foods.all();
      final pear = all.firstWhere((f) => f.name == 'Pear');
      // New meals and price: still the list's pear.
      await foods.save(
        OwnFood(
          id: pear.id,
          name: pear.name,
          per: pear.per,
          kcal: pear.kcal,
          protein: pear.protein,
          fat: pear.fat,
          carbs: pear.carbs,
          priceCents: 120,
          meals: const {MealSlot.snack},
        ),
      );
      final chips = all.firstWhere((f) => f.name == 'Potato chips');
      // Their own numbers: theirs now.
      await foods.save(
        OwnFood(
          id: chips.id,
          name: chips.name,
          per: parseFoodAmount('1 bag (28 g)')!,
          kcal: 150,
        ),
      );
      final ids = await removeStarterItems(foods);
      expect(ids, hasLength(starterItems.length - 1));
      expect((await foods.all()).map((f) => f.name), ['Potato chips']);
      expect(await itemRecipes(), 1);
      await foods.restoreAll(ids);
      expect(await foods.all(), hasLength(starterItems.length));
      expect(await itemRecipes(), starterItems.length);
    });
  });
}
