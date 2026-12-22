/// The common single items the app starts with in My ingredients (D-130):
/// fruit, dried fruit, nuts, canned sides, chips and breads, each with the
/// meals it's planned for (D-108) as the owner asked ("fruits ... lunch or
/// breakfast, nuts (lunch), raisins (lunch or breakfast), canned goods
/// ... (dinner), chips (dinner), breads (dinner)").
///
/// The second batch (D-210, the owner: "add drinks as single items as
/// well ... white rice, quinoa, toast"): white rice, quinoa and toast, and
/// drinks (2% milk, chocolate milk, orange and apple juice, soda, a sports
/// drink, a protein shake), each a meal's drink at the meals ticked. Rice
/// and quinoa are dry amounts (⅓ cup dry is about 1 cup cooked), so the
/// shopping list and the pantry count what's bought, and recipes' "white
/// rice" counts as before.
///
/// Numbers: foods the table has (fruit, nuts, beans, corn, breads) take
/// its USDA numbers and price for the amount; the rest are typical US
/// labels and shelf prices (late 2026). Every amount gives its weight, so
/// the numbers count in recipes too. Changing a number here changes only
/// items added after: saved ones are the owner's.
library;

import '../../domain/nutrition/own_food.dart';
import '../../domain/planner/plan_enums.dart';
import '../repositories/own_food_repository.dart';
import '../repositories/settings_repository.dart';

/// One item of the starter list.
class StarterItem {
  const StarterItem(
    this.name,
    this.amount, {
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.cents,
    this.priceFor,
    required this.meals,
    this.course = ItemCourse.food,
    this.batch = 1,
  });

  final String name;

  /// A food or a drink (D-210).
  final ItemCourse course;

  /// Which list it came with: 1 D-130's, 2 D-210's. Each batch is added
  /// once ([addStarterItemsOnce]), so a phone that had the first gets the
  /// second too.
  final int batch;

  /// The amount the numbers are for, as the owner would type it.
  final String amount;
  final double kcal, protein, fat, carbs;

  /// The price, for [priceFor] (or [amount] when that's null).
  final int cents;
  final String? priceFor;
  final Set<MealSlot> meals;

  OwnFood toOwnFood() => OwnFood(
    id: '',
    name: name,
    per: parseFoodAmount(amount)!,
    kcal: kcal,
    protein: protein,
    fat: fat,
    carbs: carbs,
    priceCents: cents,
    priceFor: priceFor == null ? null : parseFoodAmount(priceFor!),
    meals: meals,
    course: course,
  );
}

/// The last batch of [starterItems].
const starterBatches = 2;

const _bl = {MealSlot.breakfast, MealSlot.lunch};
const _b = {MealSlot.breakfast};
const _l = {MealSlot.lunch};
const _ld = {MealSlot.lunch, MealSlot.dinner};
const _d = {MealSlot.dinner};
const _bld = {MealSlot.breakfast, MealSlot.lunch, MealSlot.dinner};

const starterItems = <StarterItem>[
  // Fruit: breakfast or lunch.
  StarterItem(
    'Banana',
    '1 medium (118 g)',
    kcal: 105,
    protein: 1.3,
    fat: 0.4,
    carbs: 27,
    cents: 26,
    meals: _bl,
  ),
  StarterItem(
    'Apple',
    '1 medium (182 g)',
    kcal: 95,
    protein: 0.5,
    fat: 0.3,
    carbs: 25.1,
    cents: 87,
    meals: _bl,
  ),
  StarterItem(
    'Orange',
    '1 medium (140 g)',
    kcal: 69,
    protein: 1.3,
    fat: 0.2,
    carbs: 17.6,
    cents: 73,
    meals: _bl,
  ),
  StarterItem(
    'Clementine',
    '1 clementine (74 g)',
    kcal: 36,
    protein: 0.7,
    fat: 0.1,
    carbs: 9.3,
    cents: 39,
    meals: _bl,
  ),
  StarterItem(
    'Pear',
    '1 medium (177 g)',
    kcal: 112,
    protein: 0.7,
    fat: 0.3,
    carbs: 26.6,
    cents: 87,
    meals: _bl,
  ),
  StarterItem(
    'Peach',
    '1 medium (150 g)',
    kcal: 59,
    protein: 1.4,
    fat: 0.4,
    carbs: 14.3,
    cents: 89,
    meals: _bl,
  ),
  StarterItem(
    'Grapes',
    '1 cup (151 g)',
    kcal: 104,
    protein: 1.1,
    fat: 0.2,
    carbs: 27.3,
    cents: 472,
    priceFor: '2 lb',
    meals: _bl,
  ),
  StarterItem(
    'Strawberries',
    '1 cup (152 g)',
    kcal: 49,
    protein: 1,
    fat: 0.5,
    carbs: 11.7,
    cents: 377,
    priceFor: '1 box (454 g)',
    meals: _bl,
  ),
  StarterItem(
    'Blueberries',
    '1 cup (148 g)',
    kcal: 84,
    protein: 1.1,
    fat: 0.5,
    carbs: 21.4,
    cents: 371,
    priceFor: '1 container (312 g)',
    meals: _bl,
  ),
  StarterItem(
    'Applesauce cup',
    '1 container (113 g)',
    kcal: 50,
    protein: 0.2,
    fat: 0.1,
    carbs: 13,
    cents: 248,
    priceFor: '6 containers (678 g)',
    meals: _bl,
  ),
  StarterItem(
    'Fruit cup',
    '1 container (113 g)',
    kcal: 50,
    protein: 0.5,
    fat: 0,
    carbs: 13,
    cents: 328,
    priceFor: '4 containers (452 g)',
    meals: _bl,
  ),

  // Dried fruit: breakfast or lunch.
  StarterItem(
    'Raisins',
    '¼ cup (36 g)',
    kcal: 108,
    protein: 1.2,
    fat: 0.1,
    carbs: 28.6,
    cents: 341,
    priceFor: '1 container (340 g)',
    meals: _bl,
  ),
  StarterItem(
    'Dried cranberries',
    '¼ cup (40 g)',
    kcal: 123,
    protein: 0.1,
    fat: 0.4,
    carbs: 33.1,
    cents: 207,
    priceFor: '1 bag (170 g)',
    meals: _bl,
  ),

  // Nuts: lunch.
  StarterItem(
    'Almonds',
    '¼ cup (36 g)',
    kcal: 208,
    protein: 7.6,
    fat: 18,
    carbs: 7.8,
    cents: 612,
    priceFor: '1 bag (454 g)',
    meals: _l,
  ),
  StarterItem(
    'Cashews',
    '¼ cup (34 g)',
    kcal: 188,
    protein: 6.2,
    fat: 14.9,
    carbs: 10.3,
    cents: 714,
    priceFor: '1 bag (454 g)',
    meals: _l,
  ),
  StarterItem(
    'Peanuts',
    '¼ cup (37 g)',
    kcal: 217,
    protein: 9,
    fat: 18.4,
    carbs: 7.9,
    cents: 356,
    priceFor: '1 jar (454 g)',
    meals: _l,
  ),
  StarterItem(
    'Walnuts',
    '¼ cup (29 g)',
    kcal: 190,
    protein: 4.4,
    fat: 18.9,
    carbs: 4,
    cents: 612,
    priceFor: '1 bag (454 g)',
    meals: _l,
  ),
  StarterItem(
    'Mixed nuts',
    '¼ cup (34 g)',
    kcal: 202,
    protein: 5.9,
    fat: 17.5,
    carbs: 8.6,
    cents: 748,
    priceFor: '1 can (425 g)',
    meals: _l,
  ),
  StarterItem(
    'Trail mix',
    '¼ cup (38 g)',
    kcal: 176,
    protein: 5.2,
    fat: 11.2,
    carbs: 17.1,
    cents: 898,
    priceFor: '1 bag (737 g)',
    meals: _l,
  ),

  // More for lunch.
  StarterItem(
    'String cheese',
    '1 stick (28 g)',
    kcal: 80,
    protein: 7,
    fat: 6,
    carbs: 1,
    cents: 448,
    priceFor: '12 sticks (336 g)',
    meals: _l,
  ),
  StarterItem(
    'Baby carrots',
    '1 cup (128 g)',
    kcal: 52,
    protein: 1.2,
    fat: 0.3,
    carbs: 12.3,
    cents: 119,
    priceFor: '1 bag (454 g)',
    meals: _ld,
  ),
  StarterItem(
    'Crackers',
    '10 crackers (30 g)',
    kcal: 125,
    protein: 2.8,
    fat: 2.6,
    carbs: 22.2,
    cents: 254,
    priceFor: '1 box (454 g)',
    meals: _l,
  ),

  // More for breakfast.
  StarterItem(
    'Greek yogurt cup',
    '1 container (150 g)',
    kcal: 120,
    protein: 12,
    fat: 0,
    carbs: 16,
    cents: 125,
    meals: _bl,
  ),
  StarterItem(
    'Granola bar',
    '1 bar (24 g)',
    kcal: 100,
    protein: 1,
    fat: 3.5,
    carbs: 17,
    cents: 298,
    priceFor: '8 bars (192 g)',
    meals: _bl,
  ),
  StarterItem(
    'Hard-boiled egg',
    '1 egg (50 g)',
    kcal: 78,
    protein: 6.3,
    fat: 5.3,
    carbs: 0.6,
    cents: 348,
    priceFor: '12 eggs (600 g)',
    meals: _b,
  ),
  StarterItem(
    'Bagel',
    '1 bagel (95 g)',
    kcal: 244,
    protein: 9.6,
    fat: 1.5,
    carbs: 48,
    cents: 298,
    priceFor: '6 bagels (570 g)',
    meals: _b,
  ),
  StarterItem(
    'English muffin',
    '1 muffin (57 g)',
    kcal: 129,
    protein: 4.4,
    fat: 1,
    carbs: 25,
    cents: 248,
    priceFor: '6 muffins (342 g)',
    meals: _b,
  ),
  StarterItem(
    'Instant oatmeal',
    '1 package (43 g)',
    kcal: 160,
    protein: 4,
    fat: 2,
    carbs: 32,
    cents: 348,
    priceFor: '10 packages (430 g)',
    meals: _b,
  ),

  // Canned goods: dinner. Beans and vegetables are drained weights.
  StarterItem(
    'Black beans',
    '½ can (130 g)',
    kcal: 118,
    protein: 7.8,
    fat: 0.4,
    carbs: 21.5,
    cents: 121,
    priceFor: '1 can (260 g)',
    meals: _d,
  ),
  StarterItem(
    'Refried beans',
    '½ cup (120 g)',
    kcal: 110,
    protein: 6,
    fat: 1.5,
    carbs: 18,
    cents: 128,
    priceFor: '1 can (454 g)',
    meals: _d,
  ),
  StarterItem(
    'Baked beans',
    '½ cup (130 g)',
    kcal: 140,
    protein: 6,
    fat: 0.5,
    carbs: 29,
    cents: 168,
    priceFor: '1 can (454 g)',
    meals: _d,
  ),
  StarterItem(
    'Canned corn',
    '½ can (140 g)',
    kcal: 94,
    protein: 3.2,
    fat: 1.7,
    carbs: 20.1,
    cents: 120,
    priceFor: '1 can (280 g)',
    meals: _d,
  ),
  StarterItem(
    'Canned peas',
    '½ can (125 g)',
    kcal: 86,
    protein: 5.6,
    fat: 0.4,
    carbs: 15.7,
    cents: 98,
    priceFor: '1 can (250 g)',
    meals: _d,
  ),
  StarterItem(
    'Canned green beans',
    '½ can (120 g)',
    kcal: 25,
    protein: 1.3,
    fat: 0.5,
    carbs: 4.9,
    cents: 98,
    priceFor: '1 can (240 g)',
    meals: _d,
  ),
  StarterItem(
    'Chicken noodle soup',
    '1 can (305 g)',
    kcal: 150,
    protein: 7.5,
    fat: 4,
    carbs: 20,
    cents: 148,
    meals: _d,
  ),
  StarterItem(
    'Tomato soup',
    '1 can (305 g)',
    kcal: 225,
    protein: 5,
    fat: 0,
    carbs: 50,
    cents: 128,
    meals: _d,
  ),

  // Chips: dinner.
  StarterItem(
    'Potato chips',
    '1 oz (28 g)',
    kcal: 160,
    protein: 2,
    fat: 10,
    carbs: 15,
    cents: 348,
    priceFor: '1 bag (227 g)',
    meals: _d,
  ),
  StarterItem(
    'Tortilla chips',
    '1 oz (28 g)',
    kcal: 140,
    protein: 2,
    fat: 7,
    carbs: 18,
    cents: 328,
    priceFor: '1 bag (369 g)',
    meals: _d,
  ),
  StarterItem(
    'Pretzels',
    '1 oz (28 g)',
    kcal: 110,
    protein: 3,
    fat: 1,
    carbs: 23,
    cents: 298,
    priceFor: '1 bag (454 g)',
    meals: _d,
  ),

  // Breads: dinner.
  StarterItem(
    'Dinner roll',
    '1 roll (35 g)',
    kcal: 98,
    protein: 3.4,
    fat: 1.4,
    carbs: 17.5,
    cents: 298,
    priceFor: '12 rolls (420 g)',
    meals: _d,
  ),
  StarterItem(
    'French bread',
    '2 slices (60 g)',
    kcal: 163,
    protein: 6.5,
    fat: 1.5,
    carbs: 31.1,
    cents: 254,
    priceFor: '1 loaf (454 g)',
    meals: _d,
  ),
  StarterItem(
    'Garlic bread',
    '1 slice (40 g)',
    kcal: 150,
    protein: 3,
    fat: 7,
    carbs: 18,
    cents: 298,
    priceFor: '8 slices (320 g)',
    meals: _d,
  ),
  StarterItem(
    'Biscuit',
    '1 biscuit (58 g)',
    kcal: 180,
    protein: 4,
    fat: 8,
    carbs: 24,
    cents: 298,
    priceFor: '8 biscuits (464 g)',
    meals: _d,
  ),
  StarterItem(
    'Naan',
    '1 naan (90 g)',
    kcal: 262,
    protein: 8.7,
    fat: 5.1,
    carbs: 45.4,
    cents: 356,
    priceFor: '4 naan (360 g)',
    meals: _d,
  ),

  // Batch 2 (D-210). Rice and quinoa: dry, as the table's (⅓ cup dry is
  // about 1 cup cooked); lunch and dinner. Toast: the table's white bread.
  StarterItem(
    'White rice',
    '⅓ cup (62 g)',
    kcal: 226,
    protein: 4.4,
    fat: 0.4,
    carbs: 49.6,
    cents: 217,
    priceFor: '1 bag (907 g)',
    meals: _ld,
    batch: 2,
  ),
  StarterItem(
    'Quinoa',
    '⅓ cup (57 g)',
    kcal: 210,
    protein: 8,
    fat: 3.5,
    carbs: 36.6,
    cents: 509,
    priceFor: '1 bag (454 g)',
    meals: _ld,
    batch: 2,
  ),
  StarterItem(
    'Toast',
    '2 slices (58 g)',
    kcal: 154,
    protein: 5.1,
    fat: 1.9,
    carbs: 28.7,
    cents: 230,
    priceFor: '1 loaf (567 g)',
    meals: _b,
    batch: 2,
  ),
  // Drinks: a meal's drink at the meals ticked. 2% milk and orange juice
  // are the table's; the rest typical US labels.
  StarterItem(
    '2% milk',
    '1 cup (244 g)',
    kcal: 122,
    protein: 8.1,
    fat: 4.8,
    carbs: 11.7,
    cents: 357,
    priceFor: '1 gallon (3903 g)',
    meals: _bld,
    course: ItemCourse.drink,
    batch: 2,
  ),
  StarterItem(
    'Chocolate milk',
    '1 cup (250 g)',
    kcal: 160,
    protein: 8,
    fat: 2.5,
    carbs: 26,
    cents: 298,
    priceFor: '½ gallon (1950 g)',
    meals: _bl,
    course: ItemCourse.drink,
    batch: 2,
  ),
  StarterItem(
    'Orange juice',
    '1 cup (249 g)',
    kcal: 122,
    protein: 1.7,
    fat: 0.3,
    carbs: 28.7,
    cents: 426,
    priceFor: '1 bottle (1750 g)',
    meals: _b,
    course: ItemCourse.drink,
    batch: 2,
  ),
  StarterItem(
    'Apple juice',
    '1 cup (248 g)',
    kcal: 114,
    protein: 0.2,
    fat: 0.3,
    carbs: 28,
    cents: 298,
    priceFor: '1 bottle (1950 g)',
    meals: _bl,
    course: ItemCourse.drink,
    batch: 2,
  ),
  StarterItem(
    'Soda',
    '1 can (368 g)',
    kcal: 140,
    protein: 0,
    fat: 0,
    carbs: 39,
    cents: 698,
    priceFor: '12 cans (4416 g)',
    meals: _ld,
    course: ItemCourse.drink,
    batch: 2,
  ),
  StarterItem(
    'Sports drink',
    '1 bottle (591 g)',
    kcal: 140,
    protein: 0,
    fat: 0,
    carbs: 36,
    cents: 698,
    priceFor: '8 bottles (4728 g)',
    meals: _l,
    course: ItemCourse.drink,
    batch: 2,
  ),
  StarterItem(
    'Protein shake',
    '1 bottle (325 g)',
    kcal: 160,
    protein: 30,
    fat: 3,
    carbs: 5,
    cents: 748,
    priceFor: '4 bottles (1300 g)',
    meals: _b,
    course: ItemCourse.drink,
    batch: 2,
  ),
];

/// Adds the starter items (of [batches], else all) whose names aren't
/// among the own ingredients (any case); returns how many were added. Ones
/// the owner deleted come back: this is the menu's "Add common single
/// items".
Future<int> addStarterItems(OwnFoodRepository foods, {Set<int>? batches}) =>
    foods.addMissing([
      for (final s in starterItems)
        if (batches == null || batches.contains(s.batch)) s.toOwnFood(),
    ]);

/// Each batch of [addStarterItems] once, the first time the app starts
/// with it (D-130, D-210); later starts change nothing, so deleting one
/// keeps it deleted.
Future<int> addStarterItemsOnce(
  OwnFoodRepository foods,
  SettingsRepository settings,
) async {
  final batches = {
    for (var b = 1; b <= starterBatches; b++)
      if (!await settings.starterItemsAdded(b)) b,
  };
  if (batches.isEmpty) return 0;
  final added = await addStarterItems(foods, batches: batches);
  for (final b in batches) {
    await settings.setStarterItemsAdded(b);
  }
  return added;
}

/// Deletes (soft) the own ingredients that are still a starter item as
/// the list made it (its name, amount and calories; meals and price may
/// be the owner's); returns their ids, for Undo.
Future<List<String>> removeStarterItems(OwnFoodRepository foods) async {
  final starters = {
    for (final s in starterItems)
      s.name.toLowerCase(): (parseFoodAmount(s.amount), s.kcal),
  };
  final ids = [
    for (final f in await foods.all())
      if (f.bought == null)
        if (starters[f.name.trim().toLowerCase()] case (
          final per,
          final kcal,
        ) when per == f.per && kcal == f.kcal)
          f.id,
  ];
  await foods.deleteAll(ids);
  return ids;
}
