/// The restaurant and store food the app starts with (D-180): common items
/// from big US chains, and a few ready meals from any grocery store, so
/// logging "a McDonald's cheeseburger" needs no looking up.
///
/// Numbers: the chains' published nutrition for the standard item as it
/// comes (2025–2026 US menus; a few checked against nutrition databases in
/// session "Restaurant and store food"), rounded as the chains print them.
/// Prices are typical US prices, late 2026; they differ by place, so the
/// owner may change them. None is ticked for a meal: plans use one only
/// once the owner ticks it. Changing a number here changes only items
/// added after: saved ones are the owner's.
library;

import '../../domain/nutrition/own_food.dart';
import '../repositories/own_food_repository.dart';
import '../repositories/settings_repository.dart';

/// One item of the starter list.
class StarterBought {
  const StarterBought(
    this.place,
    this.name,
    this.amount, {
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.cents,
    this.from = BoughtFrom.restaurant,
  });

  /// Empty for store food sold everywhere.
  final String place;
  final String name;

  /// One serving, as the owner would type it ("1 sandwich").
  final String amount;
  final double kcal, protein, fat, carbs;

  /// The price of [amount].
  final int cents;
  final BoughtFrom from;

  OwnFood toOwnFood() => OwnFood(
    id: '',
    name: name,
    per: parseFoodAmount(amount)!,
    kcal: kcal,
    protein: protein,
    fat: fat,
    carbs: carbs,
    priceCents: cents,
    place: place,
    bought: from,
  );
}

const _mcd = "McDonald's";
const _cfa = 'Chick-fil-A';
const _tb = 'Taco Bell';
const _wendys = "Wendy's";
const _bk = 'Burger King';
const _subway = 'Subway';
const _chipotle = 'Chipotle';
const _sbux = 'Starbucks';
const _panda = 'Panda Express';
const _store = BoughtFrom.store;

/// The list. Grouped by place; names as on the chain's menu.
const starterBought = <StarterBought>[
  // McDonald's
  StarterBought(
    _mcd,
    'Cheeseburger',
    '1 burger',
    kcal: 300,
    protein: 15,
    fat: 13,
    carbs: 32,
    cents: 279,
  ),
  StarterBought(
    _mcd,
    'Hamburger',
    '1 burger',
    kcal: 250,
    protein: 12,
    fat: 9,
    carbs: 31,
    cents: 249,
  ),
  StarterBought(
    _mcd,
    'McDouble',
    '1 burger',
    kcal: 400,
    protein: 22,
    fat: 20,
    carbs: 33,
    cents: 329,
  ),
  StarterBought(
    _mcd,
    'Big Mac',
    '1 burger',
    kcal: 590,
    protein: 25,
    fat: 34,
    carbs: 46,
    cents: 629,
  ),
  StarterBought(
    _mcd,
    'Quarter Pounder with Cheese',
    '1 burger',
    kcal: 520,
    protein: 30,
    fat: 26,
    carbs: 42,
    cents: 699,
  ),
  StarterBought(
    _mcd,
    'McChicken',
    '1 sandwich',
    kcal: 400,
    protein: 14,
    fat: 21,
    carbs: 39,
    cents: 299,
  ),
  StarterBought(
    _mcd,
    'Filet-O-Fish',
    '1 sandwich',
    kcal: 390,
    protein: 16,
    fat: 19,
    carbs: 38,
    cents: 579,
  ),
  StarterBought(
    _mcd,
    '6 Chicken McNuggets',
    '1 order',
    kcal: 250,
    protein: 14,
    fat: 15,
    carbs: 15,
    cents: 499,
  ),
  StarterBought(
    _mcd,
    '10 Chicken McNuggets',
    '1 order',
    kcal: 410,
    protein: 23,
    fat: 24,
    carbs: 26,
    cents: 649,
  ),
  StarterBought(
    _mcd,
    'Small Fries',
    '1 order',
    kcal: 230,
    protein: 3,
    fat: 11,
    carbs: 31,
    cents: 289,
  ),
  StarterBought(
    _mcd,
    'Medium Fries',
    '1 order',
    kcal: 320,
    protein: 4,
    fat: 15,
    carbs: 43,
    cents: 399,
  ),
  StarterBought(
    _mcd,
    'Large Fries',
    '1 order',
    kcal: 480,
    protein: 6,
    fat: 23,
    carbs: 65,
    cents: 499,
  ),
  StarterBought(
    _mcd,
    'Egg McMuffin',
    '1 sandwich',
    kcal: 310,
    protein: 17,
    fat: 13,
    carbs: 30,
    cents: 479,
  ),
  StarterBought(
    _mcd,
    'Sausage McMuffin with Egg',
    '1 sandwich',
    kcal: 480,
    protein: 20,
    fat: 31,
    carbs: 30,
    cents: 499,
  ),
  StarterBought(
    _mcd,
    'Hash Browns',
    '1 order',
    kcal: 140,
    protein: 2,
    fat: 8,
    carbs: 16,
    cents: 249,
  ),
  StarterBought(
    _mcd,
    'Medium Coke',
    '1 drink',
    kcal: 200,
    protein: 0,
    fat: 0,
    carbs: 55,
    cents: 199,
  ),
  // Chick-fil-A
  StarterBought(
    _cfa,
    'Chicken Sandwich',
    '1 sandwich',
    kcal: 420,
    protein: 29,
    fat: 18,
    carbs: 41,
    cents: 589,
  ),
  StarterBought(
    _cfa,
    'Spicy Chicken Sandwich',
    '1 sandwich',
    kcal: 450,
    protein: 28,
    fat: 19,
    carbs: 43,
    cents: 629,
  ),
  StarterBought(
    _cfa,
    '8 Nuggets',
    '1 order',
    kcal: 250,
    protein: 27,
    fat: 11,
    carbs: 11,
    cents: 559,
  ),
  StarterBought(
    _cfa,
    '12 Nuggets',
    '1 order',
    kcal: 380,
    protein: 40,
    fat: 17,
    carbs: 16,
    cents: 809,
  ),
  StarterBought(
    _cfa,
    '8 Grilled Nuggets',
    '1 order',
    kcal: 130,
    protein: 25,
    fat: 3,
    carbs: 1,
    cents: 649,
  ),
  StarterBought(
    _cfa,
    'Medium Waffle Fries',
    '1 order',
    kcal: 420,
    protein: 5,
    fat: 24,
    carbs: 45,
    cents: 319,
  ),
  StarterBought(
    _cfa,
    'Chicken Biscuit',
    '1 sandwich',
    kcal: 460,
    protein: 19,
    fat: 23,
    carbs: 45,
    cents: 469,
  ),
  // Taco Bell
  StarterBought(
    _tb,
    'Crunchy Taco',
    '1 taco',
    kcal: 170,
    protein: 8,
    fat: 10,
    carbs: 13,
    cents: 219,
  ),
  StarterBought(
    _tb,
    'Soft Taco',
    '1 taco',
    kcal: 180,
    protein: 9,
    fat: 9,
    carbs: 18,
    cents: 219,
  ),
  StarterBought(
    _tb,
    'Bean Burrito',
    '1 burrito',
    kcal: 350,
    protein: 13,
    fat: 9,
    carbs: 54,
    cents: 229,
  ),
  StarterBought(
    _tb,
    'Burrito Supreme',
    '1 burrito',
    kcal: 390,
    protein: 16,
    fat: 14,
    carbs: 51,
    cents: 489,
  ),
  StarterBought(
    _tb,
    'Crunchwrap Supreme',
    '1 wrap',
    kcal: 530,
    protein: 16,
    fat: 21,
    carbs: 71,
    cents: 569,
  ),
  StarterBought(
    _tb,
    'Chicken Quesadilla',
    '1 quesadilla',
    kcal: 510,
    protein: 26,
    fat: 27,
    carbs: 37,
    cents: 569,
  ),
  StarterBought(
    _tb,
    'Cheesy Gordita Crunch',
    '1 taco',
    kcal: 500,
    protein: 20,
    fat: 28,
    carbs: 41,
    cents: 529,
  ),
  // Wendy's
  StarterBought(
    _wendys,
    "Dave's Single",
    '1 burger',
    kcal: 590,
    protein: 29,
    fat: 37,
    carbs: 37,
    cents: 699,
  ),
  StarterBought(
    _wendys,
    'Jr. Cheeseburger',
    '1 burger',
    kcal: 280,
    protein: 14,
    fat: 14,
    carbs: 25,
    cents: 249,
  ),
  StarterBought(
    _wendys,
    'Spicy Chicken Sandwich',
    '1 sandwich',
    kcal: 500,
    protein: 28,
    fat: 20,
    carbs: 50,
    cents: 729,
  ),
  StarterBought(
    _wendys,
    'Medium Fries',
    '1 order',
    kcal: 350,
    protein: 5,
    fat: 16,
    carbs: 47,
    cents: 389,
  ),
  StarterBought(
    _wendys,
    'Small Chili',
    '1 cup',
    kcal: 250,
    protein: 17,
    fat: 7,
    carbs: 23,
    cents: 349,
  ),
  StarterBought(
    _wendys,
    'Small Chocolate Frosty',
    '1 small',
    kcal: 350,
    protein: 9,
    fat: 9,
    carbs: 58,
    cents: 299,
  ),
  // Burger King
  StarterBought(
    _bk,
    'Whopper',
    '1 burger',
    kcal: 670,
    protein: 31,
    fat: 39,
    carbs: 54,
    cents: 699,
  ),
  StarterBought(
    _bk,
    'Whopper Jr.',
    '1 burger',
    kcal: 340,
    protein: 15,
    fat: 18,
    carbs: 30,
    cents: 349,
  ),
  StarterBought(
    _bk,
    'Medium Fries',
    '1 order',
    kcal: 370,
    protein: 5,
    fat: 15,
    carbs: 53,
    cents: 409,
  ),
  // Subway (6-inch, on its usual bread, as the menu lists them)
  StarterBought(
    _subway,
    '6" Oven Roasted Turkey',
    '1 sandwich',
    kcal: 260,
    protein: 20,
    fat: 3,
    carbs: 39,
    cents: 749,
  ),
  StarterBought(
    _subway,
    '6" Italian B.M.T.',
    '1 sandwich',
    kcal: 380,
    protein: 18,
    fat: 17,
    carbs: 40,
    cents: 799,
  ),
  StarterBought(
    _subway,
    '6" Meatball Marinara',
    '1 sandwich',
    kcal: 460,
    protein: 21,
    fat: 19,
    carbs: 50,
    cents: 749,
  ),
  // Chipotle (chicken or steak, white rice, black beans, mild salsa,
  // cheese, lettuce: the menu's numbers added up)
  StarterBought(
    _chipotle,
    'Chicken Burrito Bowl',
    '1 bowl',
    kcal: 660,
    protein: 50,
    fat: 21,
    carbs: 68,
    cents: 1149,
  ),
  StarterBought(
    _chipotle,
    'Steak Burrito Bowl',
    '1 bowl',
    kcal: 630,
    protein: 39,
    fat: 20,
    carbs: 69,
    cents: 1299,
  ),
  StarterBought(
    _chipotle,
    'Chicken Burrito',
    '1 burrito',
    kcal: 980,
    protein: 58,
    fat: 30,
    carbs: 118,
    cents: 1149,
  ),
  StarterBought(
    _chipotle,
    'Chips & Guacamole',
    '1 order',
    kcal: 770,
    protein: 9,
    fat: 47,
    carbs: 81,
    cents: 599,
  ),
  // Starbucks
  StarterBought(
    _sbux,
    'Grande Caffè Latte',
    '1 drink',
    kcal: 190,
    protein: 13,
    fat: 7,
    carbs: 19,
    cents: 545,
  ),
  StarterBought(
    _sbux,
    'Spinach, Feta & Egg White Wrap',
    '1 wrap',
    kcal: 290,
    protein: 20,
    fat: 8,
    carbs: 34,
    cents: 545,
  ),
  StarterBought(
    _sbux,
    'Turkey Bacon, Cheddar & Egg White Sandwich',
    '1 sandwich',
    kcal: 230,
    protein: 17,
    fat: 5,
    carbs: 28,
    cents: 545,
  ),
  StarterBought(
    _sbux,
    'Butter Croissant',
    '1 croissant',
    kcal: 260,
    protein: 5,
    fat: 14,
    carbs: 28,
    cents: 375,
  ),
  // Panda Express (à la carte)
  StarterBought(
    _panda,
    'Orange Chicken',
    '1 entrée',
    kcal: 490,
    protein: 25,
    fat: 23,
    carbs: 51,
    cents: 649,
  ),
  StarterBought(
    _panda,
    'Chow Mein',
    '1 side',
    kcal: 510,
    protein: 13,
    fat: 20,
    carbs: 80,
    cents: 499,
  ),
  // Popeyes
  StarterBought(
    'Popeyes',
    'Classic Chicken Sandwich',
    '1 sandwich',
    kcal: 700,
    protein: 28,
    fat: 42,
    carbs: 50,
    cents: 599,
  ),
  // Store food: ready to eat or heat, from any grocery store.
  StarterBought(
    '',
    'Frozen pepperoni pizza',
    '1 pizza (560 g)',
    kcal: 1320,
    protein: 52,
    fat: 60,
    carbs: 140,
    cents: 599,
    from: _store,
  ),
  StarterBought(
    '',
    'Frozen burrito',
    '1 burrito (142 g)',
    kcal: 300,
    protein: 9,
    fat: 9,
    carbs: 46,
    cents: 129,
    from: _store,
  ),
  StarterBought(
    '',
    'Frozen dinner',
    '1 tray (283 g)',
    kcal: 360,
    protein: 18,
    fat: 10,
    carbs: 48,
    cents: 399,
    from: _store,
  ),
  StarterBought(
    '',
    'Instant ramen',
    '1 package (85 g)',
    kcal: 380,
    protein: 9,
    fat: 14,
    carbs: 54,
    cents: 50,
    from: _store,
  ),
  StarterBought(
    '',
    'Microwave mac and cheese',
    '1 cup (58 g)',
    kcal: 230,
    protein: 6,
    fat: 5,
    carbs: 40,
    cents: 129,
    from: _store,
  ),
  StarterBought(
    '',
    'Deli sandwich',
    '1 sandwich (220 g)',
    kcal: 450,
    protein: 22,
    fat: 18,
    carbs: 48,
    cents: 599,
    from: _store,
  ),
  StarterBought(
    '',
    'Sushi roll pack',
    '1 package (230 g)',
    kcal: 350,
    protein: 9,
    fat: 7,
    carbs: 62,
    cents: 799,
    from: _store,
  ),
];

/// Adds the starter items not among the bought food (same place and
/// name, any case); returns how many were added. Ones the owner deleted
/// come back: this is the menu's "Add common restaurant food".
Future<int> addStarterBought(OwnFoodRepository foods) =>
    foods.addMissing([for (final s in starterBought) s.toOwnFood()]);

/// [addStarterBought] once, the first time the app starts with it (as
/// D-130's single items); later starts change nothing, so a deleted one
/// stays deleted.
Future<int> addStarterBoughtOnce(
  OwnFoodRepository foods,
  SettingsRepository settings,
) async {
  if (await settings.starterBoughtAdded()) return 0;
  final added = await addStarterBought(foods);
  await settings.setStarterBoughtAdded();
  return added;
}

/// Deletes (soft) the bought food still as the list made it (place, name,
/// amount and calories; price and meals may be the owner's); returns
/// their ids, for Undo.
Future<List<String>> removeStarterBought(OwnFoodRepository foods) async {
  final starters = {
    for (final s in starterBought)
      sameFoodKey(s.toOwnFood()): (parseFoodAmount(s.amount), s.kcal),
  };
  final ids = [
    for (final f in await foods.all())
      if (f.bought != null)
        if (starters[sameFoodKey(f)] case (
          final per,
          final kcal,
        ) when per == f.per && kcal == f.kcal)
          f.id,
  ];
  await foods.deleteAll(ids);
  return ids;
}
