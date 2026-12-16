/// Units of measure: their keys (stored in the database), how they're
/// written, and conversions within mass and volume.
library;

enum Dimension { mass, volume, count }

class Unit {
  const Unit(
    this.key, {
    required this.singular,
    required this.plural,
    required this.dimension,
    this.toBase,
    this.metric = false,
    this.aliases = const [],
  });

  /// Stored in the database, e.g. `tbsp`. Never rename one.
  final String key;
  final String singular;
  final String plural;
  final Dimension dimension;

  /// Grams (mass) or millilitres (volume) per unit. Null for count units,
  /// which only convert to themselves.
  final double? toBase;

  /// Metric units are shown as decimals ("337.5 g"); others as fractions.
  final bool metric;

  /// Lower-case words that mean this unit (plurals included).
  final List<String> aliases;

  String label(double quantity) =>
      (quantity > 1 || quantity == 0) ? plural : singular;
}

final List<Unit> units = [
  // Volume (base: ml)
  Unit(
    'tsp',
    singular: 'tsp',
    plural: 'tsp',
    dimension: Dimension.volume,
    toBase: 4.92892,
    aliases: ['tsp', 'tsps', 'teaspoon', 'teaspoons', 'tspn'],
  ),
  Unit(
    'tbsp',
    singular: 'tbsp',
    plural: 'tbsp',
    dimension: Dimension.volume,
    toBase: 14.7868,
    aliases: ['tbsp', 'tbsps', 'tablespoon', 'tablespoons', 'tbs', 'tbl'],
  ),
  Unit(
    'cup',
    singular: 'cup',
    plural: 'cups',
    dimension: Dimension.volume,
    toBase: 236.588,
    aliases: ['cup', 'cups', 'c'],
  ),
  Unit(
    'floz',
    singular: 'fl oz',
    plural: 'fl oz',
    dimension: Dimension.volume,
    toBase: 29.5735,
    aliases: ['fl oz', 'fl. oz', 'fluid ounce', 'fluid ounces', 'floz'],
  ),
  Unit(
    'pint',
    singular: 'pint',
    plural: 'pints',
    dimension: Dimension.volume,
    toBase: 473.176,
    aliases: ['pint', 'pints', 'pt'],
  ),
  Unit(
    'quart',
    singular: 'quart',
    plural: 'quarts',
    dimension: Dimension.volume,
    toBase: 946.353,
    aliases: ['quart', 'quarts', 'qt'],
  ),
  Unit(
    'gallon',
    singular: 'gallon',
    plural: 'gallons',
    dimension: Dimension.volume,
    toBase: 3785.41,
    aliases: ['gallon', 'gallons', 'gal'],
  ),
  Unit(
    'ml',
    singular: 'ml',
    plural: 'ml',
    dimension: Dimension.volume,
    toBase: 1,
    metric: true,
    aliases: [
      'ml',
      'mls',
      'milliliter',
      'milliliters',
      'millilitre',
      'millilitres',
    ],
  ),
  Unit(
    'l',
    singular: 'l',
    plural: 'l',
    dimension: Dimension.volume,
    toBase: 1000,
    metric: true,
    aliases: ['l', 'liter', 'liters', 'litre', 'litres'],
  ),
  // Mass (base: g)
  Unit(
    'g',
    singular: 'g',
    plural: 'g',
    dimension: Dimension.mass,
    toBase: 1,
    metric: true,
    aliases: ['g', 'gr', 'gram', 'grams', 'gramme', 'grammes'],
  ),
  Unit(
    'kg',
    singular: 'kg',
    plural: 'kg',
    dimension: Dimension.mass,
    toBase: 1000,
    metric: true,
    aliases: ['kg', 'kgs', 'kilogram', 'kilograms', 'kilo', 'kilos'],
  ),
  Unit(
    'oz',
    singular: 'oz',
    plural: 'oz',
    dimension: Dimension.mass,
    toBase: 28.3495,
    aliases: ['oz', 'ounce', 'ounces'],
  ),
  Unit(
    'lb',
    singular: 'lb',
    plural: 'lb',
    dimension: Dimension.mass,
    toBase: 453.592,
    aliases: ['lb', 'lbs', 'pound', 'pounds'],
  ),
  // Count-like units: each one only converts to itself.
  _count('pinch', 'pinches'),
  _count('dash', 'dashes'),
  _count('clove', 'cloves'),
  _count('can', 'cans', ['tin', 'tins']),
  _count('package', 'packages', [
    'pkg',
    'pkgs',
    'packet',
    'packets',
    'pack',
    'packs',
  ]),
  _count('bunch', 'bunches'),
  _count('slice', 'slices'),
  _count('piece', 'pieces', ['pc', 'pcs']),
  _count('stick', 'sticks'),
  _count('head', 'heads'),
  _count('bulb', 'bulbs'),
  _count('sprig', 'sprigs'),
  _count('handful', 'handfuls'),
  _count('jar', 'jars'),
  _count('bottle', 'bottles'),
  _count('bag', 'bags'),
  _count('box', 'boxes'),
  _count('stalk', 'stalks'),
  _count('fillet', 'fillets'),
  _count('sheet', 'sheets'),
];

Unit _count(String singular, String plural, [List<String> more = const []]) =>
    Unit(
      singular,
      singular: singular,
      plural: plural,
      dimension: Dimension.count,
      aliases: [singular, plural, ...more],
    );

final Map<String, Unit> _byKey = {for (final u in units) u.key: u};

final Map<String, Unit> _byAlias = {
  for (final u in units)
    for (final a in u.aliases) a: u,
};

/// The unit with this stored key, or null.
Unit? unitByKey(String? key) => key == null ? null : _byKey[key];

/// The unit a word (or two words, like "fl oz") means, or null. Matching
/// ignores case and a trailing dot, except that a capital "T" alone means
/// tablespoon and a small "t" alone means teaspoon (an old recipe-card
/// convention).
Unit? unitFromWord(String word) {
  var w = word.trim();
  if (w.endsWith('.')) w = w.substring(0, w.length - 1);
  if (w == 'T' || w == 'Tbsp' || w == 'TBSP') return _byKey['tbsp'];
  if (w == 't') return _byKey['tsp'];
  return _byAlias[w.toLowerCase()];
}

/// Converts [quantity] from one unit to another of the same dimension.
/// Returns null when they can't be converted (different dimensions, or
/// count units that differ).
double? convert(double quantity, Unit from, Unit to) {
  if (from.key == to.key) return quantity;
  if (from.dimension != to.dimension) return null;
  final a = from.toBase, b = to.toBase;
  if (a == null || b == null) return null;
  return quantity * a / b;
}
