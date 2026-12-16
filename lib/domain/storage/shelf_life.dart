/// How long fresh food keeps once it's bought, so the planner can put a
/// meal only on a day its ingredients still keep, and say what to freeze
/// when you shop (D-040, D-048). Estimates, labelled as such (D-016).
///
/// Days are the **lower** end of what the sources give for the fridge,
/// counted from the shopping day: an ingredient that keeps 1–2 days has
/// [ShelfLife.days] 1, so it's fine for a meal on the shopping day or the
/// day after. Sources, read in session 15 (2026-12-15):
/// - **FS:** FoodSafety.gov's Cold Food Storage Chart (reviewed 2021, the
///   copy hosted by the Virginia Department of Health): meat, poultry,
///   fish, shellfish, eggs.
/// - **UNL:** University of Nebraska–Lincoln Extension, Home Food Storage
///   Chart (food.unl.edu/food-storage): meat, dairy, bread, produce.
/// - **OSU:** Ohio State Extension HYG-5403: cream.
/// - **Guides:** produce guides found by search (a chart based on USDA's
///   FoodKeeper; UConn's garden produce guide): bell peppers, mushrooms,
///   berries other than strawberries and blueberries, green beans, green
///   onions, eggplant, tofu. Less authoritative; the lower end again.
///
/// Left out, because no source gave a number (they count as keeping):
/// fresh herbs (mostly a garnish), bean sprouts, kale and other cooking
/// greens, leeks, mangoes, lemons and limes, ginger, tomatoes (kept on the
/// counter; the chart only gives ripe ones in the fridge, 1–2 days).
library;

import '../planner/day.dart';
import '../shopping/shopping_key.dart';

/// How long an ingredient keeps in the fridge once bought.
class ShelfLife {
  const ShelfLife(this.days, {this.freezes = false});

  /// It keeps until this many days after the shopping day, at the least.
  final int days;

  /// Freezes well as bought, to thaw before cooking (meat, fish, bread).
  /// Vegetables don't count: freezing them takes blanching first.
  final bool freezes;

  @override
  bool operator ==(Object other) =>
      other is ShelfLife && other.days == days && other.freezes == freezes;

  @override
  int get hashCode => Object.hash(days, freezes);

  @override
  String toString() => '$days days${freezes ? ', freezes' : ''}';
}

/// Keeps for longer than any shopping period (28 days): never matters.
const ShelfLife? _keeps = null;

/// Words that mean it's in a can, jar or bottle, dried, frozen or another
/// shelf product: it keeps, whatever else it names ("frozen shrimp",
/// "chicken broth", "fish sauce", "bread flour", "cream of tartar").
const _keepWords = {
  'bouillon',
  'broth',
  'canned',
  'chip',
  'chocolate',
  'coconut cream',
  'coconut milk',
  'condensed',
  'cracker',
  'cream of tartar',
  'crouton',
  'crumb',
  'dried',
  'dressing',
  'evaporated',
  'extract',
  'flour',
  'frozen',
  'ice cream',
  'jerky',
  'juice',
  'oil',
  'paste',
  'pesto',
  'powder',
  'salsa',
  'sauce',
  'seasoning',
  'soup',
  'spice',
  'stock',
  'sugar',
  'syrup',
  'vinegar',
};

/// Meats that, ground, keep only 1–2 days (FS: ground beef, turkey,
/// chicken, veal, pork, lamb); "ground cumin" is a spice.
const _groundable = {
  'beef',
  'chicken',
  'chuck',
  'lamb',
  'meat',
  'pork',
  'sirloin',
  'turkey',
  'veal',
};

/// Units an ingredient is bought in that keep it on a shelf ("1 can tuna").
const _shelfUnits = {'can', 'jar', 'bottle'};

/// Cured or dry meats that keep for weeks (FS: prosciutto 2–3 months).
const _curedMeat = {'pepperoni', 'prosciutto', 'salami', 'serrano ham'};

/// The rules, checked in order; the first that matches wins. Single words
/// match a word of the key, phrases match within it. Keys are singular.
final List<(Set<String>, ShelfLife?)> _rules = [
  // Names that would otherwise be read as a meat or fish.
  ({'mushroom'}, const ShelfLife(3)), // "oyster mushrooms"; see below.
  ({'hamburger bun', 'hot dog bun', 'burger bun'}, _bread),
  // Meat and fish: they all freeze well.
  // FS fin fish 1–3 days, UNL fish and shellfish 1–2 days.
  (
    {
      'catfish',
      'cod',
      'fish',
      'flounder',
      'haddock',
      'halibut',
      'mackerel',
      'mahi',
      'pollock',
      'salmon',
      'sea bass',
      'snapper',
      'sole',
      'swordfish',
      'tilapia',
      'trout',
      'tuna',
      'calamari',
      'clam',
      'crab',
      'lobster',
      'mussel',
      'oyster',
      'prawn',
      'scallop',
      'shrimp',
      'squid',
    },
    const ShelfLife(1, freezes: true),
  ),
  // FS bacon 1 week; cooked sausages and hot dogs 1 week opened.
  (
    {'bacon', 'hot dog', 'frank', 'kielbasa', 'smoked sausage'},
    const ShelfLife(7, freezes: true),
  ),
  // FS ground meat and ground poultry 1–2 days (ground beef and the like
  // are caught before the rules), raw sausage 1–2 days; fresh poultry 1–2
  // days.
  (
    {
      'mince',
      'hamburger',
      'meatball',
      'stew meat',
      'sausage',
      'chorizo',
      'bratwurst',
      'chicken',
      'turkey',
      'duck',
      'poultry',
    },
    const ShelfLife(1, freezes: true),
  ),
  // FS cooked ham, slices or spiral cut, 3–5 days; luncheon meat opened
  // 3–5 days.
  (
    {'ham', 'deli', 'lunch meat', 'luncheon', 'cold cut'},
    const ShelfLife(3, freezes: true),
  ),
  // FS steaks, chops and roasts of beef, veal, lamb and pork 3–5 days.
  (
    {
      'beef',
      'brisket',
      'lamb',
      'pork',
      'sirloin',
      'steak',
      'tenderloin',
      'veal',
    },
    const ShelfLife(3, freezes: true),
  ),
  // Dairy and eggs: they don't freeze well for cooking.
  // UNL cream cheese 2 weeks; sour cream, yogurt 1–2 weeks; OSU cream
  // (light, heavy, half-and-half) about 3 days.
  ({'cream cheese'}, const ShelfLife(14)),
  ({'sour cream', 'yogurt', 'yoghurt'}, const ShelfLife(7)),
  ({'cream', 'half-and-half', 'half and half'}, const ShelfLife(3)),
  // UNL milk 7 days (buttermilk isn't listed; taken as milk).
  ({'milk', 'buttermilk'}, const ShelfLife(7)),
  // UNL ricotta and cottage cheese 1 week opened; soft cheese (brie) 1–2
  // weeks. Hard and shredded cheese keep (3–4 weeks opened, 1 month).
  (
    {
      'brie',
      'burrata',
      'camembert',
      'cottage cheese',
      'feta',
      'goat cheese',
      'ricotta',
    },
    const ShelfLife(7),
  ),
  // Guides: tofu, opened, about 3–4 days.
  ({'tofu'}, const ShelfLife(3)),
  // Produce (UNL unless noted).
  // Corn on the cob 1–2 days; plain "corn" is usually frozen or canned.
  (
    {'corn on the cob', 'corn cob', 'ear of corn', 'ears corn'},
    const ShelfLife(1),
  ),
  // Strawberries 2–3 days (guides: raspberries, blackberries 2–3 days);
  // blueberries 1–2 weeks.
  ({'blueberry'}, const ShelfLife(7)),
  ({'berry', 'blackberry', 'raspberry', 'strawberry'}, const ShelfLife(2)),
  // Spinach and leaf lettuce 3–7 days; bagged greens 3–5 days; avocado
  // (ripe) 3–4 days; asparagus 3–4; broccoli, cauliflower 3–5; guides:
  // mushrooms 3–7 (first in the list), green beans 3–7, green onions 3–5.
  (
    {
      'arugula',
      'asparagus',
      'avocado',
      'baby greens',
      'broccoli',
      'cauliflower',
      'green bean',
      'green onion',
      'lettuce',
      'mixed green',
      'romaine',
      'salad green',
      'salad mix',
      'spinach',
      'spring mix',
    },
    const ShelfLife(3),
  ),
  // Bananas (ripe) 3 days; peaches, nectarines, plums, pears 3–5.
  ({'banana', 'nectarine', 'peach', 'pear', 'plum'}, const ShelfLife(3)),
  // Zucchini 4–5 days; cucumbers 4–6; guides: bell peppers 4–14.
  (
    {'bell pepper', 'courgette', 'cucumber', 'summer squash', 'zucchini'},
    const ShelfLife(4),
  ),
  // Celery, cabbage 1–2 weeks; grapes 1 week; guides: eggplant 1 week.
  ({'cabbage', 'celery', 'eggplant', 'grape'}, const ShelfLife(7)),
  // Oranges and other citrus 10–21 days (lemons and limes aren't listed).
  ({'clementine', 'grapefruit', 'orange'}, const ShelfLife(10)),
  // Carrots 2–3 weeks.
  ({'carrot'}, const ShelfLife(14)),
  // Dry goods before eggs: "egg noodles" keep.
  ({'noodle', 'pasta', 'rice', 'bean', 'lentil', 'oat'}, _keeps),
  // FS eggs in shell 3–5 weeks; don't freeze in the shell.
  ({'egg'}, const ShelfLife(21)),
  // Tortillas keep (3 months).
  (
    {
      'bagel',
      'baguette',
      'bread',
      'brioche',
      'bun',
      'ciabatta',
      'croissant',
      'english muffin',
      'naan',
      'pita',
      'roll',
      'sourdough',
    },
    _bread,
  ),
];

/// UNL commercial bread 2–3 weeks in the fridge, freezes 3–5 months.
const _bread = ShelfLife(14, freezes: true);

/// FS ground meat 1–2 days.
const _ground = ShelfLife(1, freezes: true);

/// How long the ingredient with shopping key [key] keeps, or null when it
/// keeps longer than any shopping period (dry goods, cans, spices, hard
/// cheese, onions, potatoes) or no source gave a number. [unitKeys] are
/// the units the recipes measure it in; [name] is the name as written,
/// for what the key drops ("fresh mozzarella").
ShelfLife? shelfLifeFor(
  String key, {
  Iterable<String?> unitKeys = const [],
  String? name,
}) {
  final words = key.split(' ').toSet();
  final padded = ' $key ';
  bool any(Set<String> terms) => terms.any(
    (t) => t.contains(' ') ? padded.contains(' $t ') : words.contains(t),
  );

  if (unitKeys.any(_shelfUnits.contains)) return _keeps;
  if (any(_keepWords) || any(_curedMeat)) return _keeps;
  if (words.contains('ground') && any(_groundable)) return _ground;
  // "Fresh" isn't in the key, but fresh mozzarella is a soft cheese
  // (shredded mozzarella keeps a month, UNL).
  final written = name?.toLowerCase() ?? '';
  if (written.contains('fresh mozzarella') ||
      written.contains('mozzarella ball') ||
      written.contains('mozzarella pearl') ||
      written.contains('bocconcini')) {
    return const ShelfLife(7);
  }
  for (final (terms, life) in _rules) {
    if (any(terms)) return life;
  }
  return _keeps;
}

/// A recipe's ingredient that doesn't keep for a whole shopping period.
class Perishable {
  const Perishable(this.name, this.life);

  /// For showing: "salmon fillets", "chicken thighs".
  final String name;
  final ShelfLife life;

  @override
  bool operator ==(Object other) =>
      other is Perishable && other.name == name && other.life == life;

  @override
  int get hashCode => Object.hash(name, life);

  @override
  String toString() => '$name ($life)';
}

/// One ingredient line, as far as storage cares.
typedef StorageLine = ({String name, String? unit, bool optional});

/// Words left out of a perishable's name when showing it ("Freeze the
/// chicken thighs"): they matter when buying, not when freezing.
const _cutWords = {'boneless', 'skinless', 'bone-in', 'skin-on', 'raw'};

/// The perishables among a recipe's ingredient [lines], once per shopping
/// key, in recipe order. Optional lines don't count: the meal works
/// without them.
List<Perishable> perishablesOf(Iterable<StorageLine> lines) {
  final seen = <String>{};
  final out = <Perishable>[];
  for (final line in lines) {
    if (line.optional) continue;
    for (final key in shoppingKeys(line.name)) {
      final life = shelfLifeFor(key, unitKeys: [line.unit], name: line.name);
      if (life == null) continue;
      final words = cleanIngredientName(
        line.name,
      ).split(' ').where((w) => !_cutWords.contains(w));
      final name = words.isEmpty ? key : words.join(' ');
      // Once per thing as shown: "boneless chicken thighs" and "chicken
      // thigh" are both "chicken thighs" here.
      if (!seen.add(shoppingKeys(name).firstOrNull ?? key)) continue;
      out.add(Perishable(name, life));
    }
  }
  return out;
}

/// The day the food for a meal is bought (D-050): its shopping period's
/// first day ([shoppingDay]), or the day the meal was put on the plan
/// ([addedOn]) when that's later. A meal planned after the shop needs its
/// food bought then, so it's fresh from that day.
Day foodBoughtOn(Day shoppingDay, Day addedOn) =>
    addedOn.isAfter(shoppingDay) ? addedOn : shoppingDay;

/// What it takes to keep a recipe's [perishables] until a meal
/// [daysAfterShopping] days after the shop.
class Storage {
  const Storage({this.freeze = const [], this.spoils = const []});

  /// Keep only if frozen when you shop (thawed the day before).
  final List<Perishable> freeze;

  /// Don't keep that long, and don't freeze.
  final List<Perishable> spoils;

  /// Everything keeps (frozen or not).
  bool get keeps => spoils.isEmpty;

  /// Nothing to do: everything keeps in the fridge.
  bool get fresh => freeze.isEmpty && spoils.isEmpty;
}

Storage storageFor(List<Perishable> perishables, int daysAfterShopping) {
  final late = [
    for (final p in perishables)
      if (p.life.days < daysAfterShopping) p,
  ];
  if (late.isEmpty) return const Storage();
  return Storage(
    freeze: [
      for (final p in late)
        if (p.life.freezes) p,
    ],
    spoils: [
      for (final p in late)
        if (!p.life.freezes) p,
    ],
  );
}

/// "cucumber", "cucumber and feta", "cream, milk and spinach"; with [the]:
/// "the salmon and the bacon".
String perishableNames(List<Perishable> items, {bool the = false}) {
  final names = [for (final p in items) the ? 'the ${p.name}' : p.name];
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}
