/// Store aisles for grouping the shopping list, and a first guess at an
/// item's aisle from its name (D-036). The owner can move an item; that
/// choice is stored and wins over the guess.
library;

/// In the order a shop is usually walked. Stored by name (D-020): add
/// values freely, never rename one.
enum Aisle {
  produce('Produce'),
  meat('Meat & fish'),
  dairy('Dairy & eggs'),
  bakery('Bakery'),
  pantry('Pantry'),
  baking('Baking & spices'),
  frozen('Frozen'),
  other('Other');

  const Aisle(this.label);
  final String label;
}

/// Sauces, oils and other jars and bottles. Checked early, because many
/// of them name a vegetable or a meat ("tomato sauce", "chicken broth").
const _condiments = {
  'bouillon',
  'broth',
  'coconut milk',
  'dressing',
  'honey',
  'horseradish',
  'jam',
  'ketchup',
  'mayo',
  'mayonnaise',
  'mustard',
  'oil',
  'paste',
  'peanut butter',
  'almond butter',
  'pesto',
  'relish',
  'salsa',
  'sauce',
  'soup',
  'soy',
  'sriracha',
  'stock',
  'syrup',
  'tahini',
  'vinegar',
  'crushed tomato',
  'diced tomato',
  'tomato puree',
};

const _meat = {
  'bacon',
  'beef',
  'chicken',
  'chorizo',
  'cod',
  'fish',
  'ham',
  'lamb',
  'meatball',
  'mince',
  'pork',
  'prawn',
  'prosciutto',
  'salmon',
  'sausage',
  'shrimp',
  'steak',
  'tilapia',
  'tuna',
  'turkey',
};

/// Fresh peppers, checked before the spices so they don't count as
/// "pepper".
const _freshPeppers = {
  'bell pepper',
  'chile pepper',
  'chili pepper',
  'jalapeno',
  'jalapeño',
  'poblano',
  'serrano',
};

const _spicesAndBaking = {
  'baking soda',
  'black pepper',
  'chocolate chip',
  'cinnamon',
  'cocoa',
  'cornstarch',
  'cumin',
  'curry',
  'extract',
  'flake',
  'flour',
  'garam masala',
  'nutmeg',
  'oregano',
  'paprika',
  'pepper',
  'powder',
  'salt',
  'seasoning',
  'spice',
  'sugar',
  'turmeric',
  'vanilla',
  'yeast',
};

const _dairy = {
  'butter',
  'buttermilk',
  'cheddar',
  'cheese',
  'cream',
  'egg',
  'feta',
  'ghee',
  'gruyere',
  'halloumi',
  'milk',
  'monterey jack',
  'mozzarella',
  'paneer',
  'parmesan',
  'ricotta',
  'yogurt',
  'yoghurt',
};

const _bakery = {
  'bagel',
  'baguette',
  'bread',
  'brioche',
  'bun',
  'croissant',
  'naan',
  'pita',
  'roll',
  'tortilla',
  'wrap',
};

const _produce = {
  'apple',
  'arugula',
  'asparagus',
  'avocado',
  'banana',
  'basil',
  'bean sprout',
  'beet',
  'berry',
  'blueberry',
  'bok choy',
  'broccoli',
  'cabbage',
  'carrot',
  'cauliflower',
  'celery',
  'chard',
  'chive',
  'cilantro',
  'corn',
  'cucumber',
  'dill',
  'eggplant',
  'fennel',
  'garlic',
  'ginger',
  'grape',
  'green bean',
  'green',
  'green onion',
  'herb',
  'kale',
  'leek',
  'lemon',
  'lettuce',
  'lime',
  'mango',
  'mint',
  'mushroom',
  'okra',
  'onion',
  'orange',
  'parsley',
  'parsnip',
  'pea',
  'peach',
  'pear',
  'pineapple',
  'potato',
  'pumpkin',
  'radish',
  'raspberry',
  'rosemary',
  'sage',
  'salad',
  'scallion',
  'shallot',
  'spinach',
  'sprout',
  'squash',
  'strawberry',
  'thyme',
  'tofu',
  'tomato',
  'turnip',
  'watercress',
  'zucchini',
};

/// Dry goods, checked after the produce ("green bean" is fresh, "black
/// bean" is dry).
const _dryGoods = {
  'almond',
  'bean',
  'breadcrumb',
  'cashew',
  'cereal',
  'chickpea',
  'cracker',
  'granola',
  'lentil',
  'macaroni',
  'noodle',
  'nut',
  'oat',
  'olive',
  'panko',
  'pasta',
  'peanut',
  'penne',
  'quinoa',
  'raisin',
  'rice',
  'rotini',
  'seed',
  'spaghetti',
  'walnut',
};

/// Units an item is bought in that put it on a shelf, whatever it is
/// ("1 can tuna").
const _shelfUnits = {'can', 'jar', 'bottle'};

/// A first guess at where [key] (a shopping key) is in the shop. [unitKeys]
/// are the units the recipes measure it in.
Aisle aisleFor(String key, {Iterable<String?> unitKeys = const []}) {
  final words = key.split(' ').toSet();
  final padded = ' $key ';
  bool any(Set<String> terms) => terms.any(
    (t) => t.contains(' ') ? padded.contains(' $t ') : words.contains(t),
  );

  // Fries and tots are sold frozen ("KRO FRIES" on a receipt, D-088).
  if (words.contains('frozen') ||
      padded.contains(' ice cream ') ||
      key == 'fry' ||
      key == 'french fry' ||
      padded.contains(' tater tot ')) {
    return Aisle.frozen;
  }
  if (unitKeys.any(_shelfUnits.contains)) return Aisle.pantry;
  if (any(_condiments)) return Aisle.pantry;
  if (any(_meat)) return Aisle.meat;
  if (any(_freshPeppers)) return Aisle.produce;
  if (key.startsWith('ground ') || key.startsWith('dried ')) {
    return Aisle.baking;
  }
  if (any(_spicesAndBaking)) return Aisle.baking;
  if (any(_dairy)) return Aisle.dairy;
  if (any(_bakery)) return Aisle.bakery;
  if (any(_produce)) return Aisle.produce;
  if (any(_dryGoods)) return Aisle.pantry;
  return Aisle.other;
}
