import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/repositories/settings_repository.dart';
import 'package:meal_planner/data/seed/starter_bought.dart';
import 'package:meal_planner/data/seed/starter_items.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';

import '../helpers.dart';

void main() {
  group('the list (D-180)', () {
    test('every food reads, is priced, ticked for no meal, and its '
        'calories agree with its macros', () {
      final keys = <String>{};
      for (final s in starterBought) {
        final f = s.toOwnFood();
        expect(keys.add(sameFoodKey(f)), isTrue, reason: s.name);
        expect(f.per.text, s.amount, reason: s.name);
        expect(f.meals, isEmpty, reason: s.name);
        expect(f.bought, isNotNull, reason: s.name);
        if (f.isRestaurant) {
          expect(s.place, isNotEmpty, reason: s.name);
          expect(f.servingCents, s.cents, reason: s.name);
        } else {
          // Store food counts in recipes and the shopping list by weight.
          expect(f.per.grams, isNotNull, reason: s.name);
          expect(f.priceProblem, isNull, reason: s.name);
        }
        final fromMacros = 4 * s.protein + 9 * s.fat + 4 * s.carbs;
        expect(
          (fromMacros - s.kcal).abs(),
          lessThan(s.kcal * 0.12 + 10),
          reason: '${s.name}: $fromMacros from macros, ${s.kcal} kcal',
        );
      }
      expect(starterBought.length, greaterThanOrEqualTo(50));
      expect(
        starterBought
            .firstWhere((s) => s.name == 'Cheeseburger')
            .toOwnFood()
            .itemTitle,
        "McDonald's Cheeseburger",
      );
    });
  });

  test('names sort by their numbers: 8 Nuggets before 12 Nuggets', () {
    final names = ['12 Nuggets', 'Chicken Sandwich', '8 Nuggets', '8 grilled'];
    names.sort(compareNames);
    expect(names, ['8 grilled', '8 Nuggets', '12 Nuggets', 'Chicken Sandwich']);
  });

  group('adding and removing', () {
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

    test('once at the first start; a deleted one stays deleted; the single '
        'items beside them untouched', () async {
      await addStarterItemsOnce(foods, settings);
      expect(await addStarterBoughtOnce(foods, settings), starterBought.length);
      final burger = (await foods.all()).firstWhere(
        (f) => f.place == "McDonald's" && f.name == 'Cheeseburger',
      );
      await foods.delete(burger.id);
      expect(await addStarterBoughtOnce(foods, settings), 0);
      expect(
        (await foods.all()).where((f) => f.name == 'Cheeseburger'),
        isEmpty,
      );
      // The menu brings it back.
      expect(await addStarterBought(foods), 1);

      // Remove takes only the list's, as the list made them, and leaves
      // the single items (and the single items' Remove leaves these).
      final mine = await foods.save(
        OwnFood(
          id: '',
          name: 'Bacon Egg Cheese Bagel',
          per: parseFoodAmount('1 bagel')!,
          kcal: 610,
          place: "McDonald's",
          bought: BoughtFrom.restaurant,
        ),
      );
      final changed = (await foods.all()).firstWhere(
        (f) => f.name == 'Big Mac',
      );
      await foods.save(
        OwnFood(
          id: changed.id,
          name: 'Big Mac',
          per: changed.per,
          kcal: 600,
          place: "McDonald's",
          bought: BoughtFrom.restaurant,
        ),
      );
      final removedItems = await removeStarterItems(foods);
      expect(removedItems.length, starterItems.length);
      final removed = await removeStarterBought(foods);
      expect(removed.length, starterBought.length - 1);
      expect(
        {for (final f in await foods.all()) f.name},
        {'Bacon Egg Cheese Bagel', 'Big Mac'},
      );
      await foods.restoreAll(removed);
      expect(
        (await foods.all()).where((f) => f.bought != null).length,
        starterBought.length + 1,
      );
      expect(mine, isNotEmpty);
    });
  });
}
