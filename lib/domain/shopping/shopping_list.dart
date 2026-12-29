/// Building the shopping list from the planned meals' ingredients: merged
/// by shopping key, amounts added up and rounded to something you can buy,
/// grouped by aisle, staples set apart (D-036).
library;

import '../ingredients/scaler.dart';
import '../ingredients/units.dart';
import '../planner/day.dart';
import '../planner/plan_enums.dart';
import '../storage/shelf_life.dart';
import 'aisles.dart';
import 'shopping_key.dart';

/// Items most kitchens already have. The owner can mark others or unmark
/// these (`ShoppingPref.staple`).
const defaultStaples = {
  'black pepper',
  'canola oil',
  'cooking oil',
  'cooking spray',
  'olive oil',
  'salt',
  'vegetable oil',
  'water',
};

/// One ingredient line of one planned meal, already scaled by [factor]
/// (the meal's servings over the recipe's).
class ShoppingSource {
  const ShoppingSource({
    required this.mealId,
    required this.day,
    required this.slot,
    required this.recipeTitle,
    required this.name,
    this.quantity,
    this.quantityMax,
    this.unit,
    this.factor = 1,
    this.optional = false,
    this.addedOn,
    this.made = false,
    this.sharedPlanId,
    this.chosenId,
  });

  final String mealId;
  final Day day;

  /// The day its meal was put on the plan: food for a meal planned after
  /// the shop is bought then ([foodBoughtOn], D-050). Null: before it.
  final Day? addedOn;
  final MealSlot slot;
  final String recipeTitle;

  /// As the recipe wrote it ("large onion").
  final String name;
  final double? quantity;
  final double? quantityMax;
  final String? unit;
  final double factor;
  final bool optional;

  /// Its meal is marked made: its food has come off the pantry already
  /// (D-065).
  final bool made;

  /// The shared plan its meal is on (null: your own), which decides the
  /// pantry it checks (D-279).
  final String? sharedPlanId;

  /// The chosen recipe it's for (1d2, D-300): no meal and no day of its
  /// own, so [mealId] is this too and [day] is when it would be bought.
  /// Null for a planned meal's line.
  final String? chosenId;

  /// What to buy for this line: the top of a range, scaled. Null when the
  /// recipe gives no amount ("salt").
  double? get scaled {
    final q = quantityMax ?? quantity;
    return q == null ? null : q * factor;
  }

  /// "2 cloves" or "" — this line's own amount, for the item's sheet.
  String get amountText => formatAmount(
    quantity: quantity,
    quantityMax: quantityMax,
    unitKey: unit,
    factor: factor,
  );

  ShoppingSource _withUnit(String unit, String name) => ShoppingSource(
    mealId: mealId,
    day: day,
    slot: slot,
    recipeTitle: recipeTitle,
    name: name,
    quantity: quantity,
    quantityMax: quantityMax,
    unit: unit,
    factor: factor,
    optional: optional,
    addedOn: addedOn,
    made: made,
    sharedPlanId: sharedPlanId,
    chosenId: chosenId,
  );
}

/// Sizes written between a number and its unit ("1 large bunch").
const _sizeWords = {'big', 'extra-large', 'jumbo', 'large', 'medium', 'small'};

/// [s] with a unit the ingredient parser left in the name: because a size
/// came first ("1 large bunch fresh thyme" was read as 1 × "large bunch
/// fresh thyme"), or because the unit was added to `units.dart` after the
/// recipe was saved ("1 bulb of fennel"). Here it's 1 bunch of "fresh
/// thyme", so it merges with "1 bunch thyme" and the list says "1 bunch".
/// The size goes: it was the bunch's, not the thyme's. Anything else is
/// returned as it is.
ShoppingSource unitFromName(ShoppingSource s) {
  if (s.unit != null || s.quantity == null) return s;
  final words = s.name.trim().split(RegExp(r'\s+'));
  var i = 0;
  while (i < words.length && _sizeWords.contains(words[i].toLowerCase())) {
    i++;
  }
  // One letter is too risky: "t" alone means teaspoon.
  if (i >= words.length || words[i].length < 2) return s;
  final unit = unitFromWord(words[i]);
  if (unit == null) return s;
  var rest = i + 1;
  if (rest < words.length && words[rest].toLowerCase() == 'of') rest++;
  if (rest >= words.length) return s;
  return s._withUnit(unit.key, words.sublist(rest).join(' '));
}

/// The owner's choices about an item, by shopping key.
class ShoppingPref {
  const ShoppingPref({this.staple, this.aisle});

  /// True: always have it. False: not a staple, even a default one. Null:
  /// [defaultStaples] decides.
  final bool? staple;

  /// Where the owner moved it; null: [aisleFor] guesses.
  final Aisle? aisle;
}

/// An amount to buy: a [quantity] of [unitKey] (null: a plain number).
class Amount {
  const Amount(this.quantity, this.unitKey);
  final double quantity;
  final String? unitKey;

  @override
  String toString() {
    final unit = unitByKey(unitKey);
    final number = formatQuantity(quantity, metric: unit?.metric ?? false);
    return unit == null ? number : '$number ${unit.label(quantity)}';
  }

  @override
  bool operator ==(Object other) =>
      other is Amount && other.quantity == quantity && other.unitKey == unitKey;

  @override
  int get hashCode => Object.hash(quantity, unitKey);
}

/// One line of the shopping list.
class ShoppingLine {
  const ShoppingLine({
    required this.key,
    required this.name,
    required this.aisle,
    required this.amounts,
    required this.sources,
    required this.optional,
    required this.staple,
  });

  final String key;

  /// "Eggs", "Olive oil".
  final String name;
  final Aisle aisle;
  final List<Amount> amounts;

  /// The ingredient lines it comes from, by day.
  final List<ShoppingSource> sources;

  /// Every recipe that uses it calls it optional.
  final bool optional;
  final bool staple;

  /// "4 slices + 1 cup", or "" when no recipe gives an amount.
  String get amountText => amounts.join(' + ');

  /// The recipes that need it, once each, by day.
  List<String> get recipeTitles => [
    ...{for (final s in sources) s.recipeTitle},
  ];

  /// The same line for only [some] of its [sources].
  ShoppingLine only(List<ShoppingSource> some) => ShoppingLine(
    key: key,
    name: name,
    aisle: aisle,
    amounts: addUpAmounts(some),
    sources: some,
    optional: some.every((s) => s.optional),
    staple: staple,
  );

  /// Whether what's bought for [s] must go in the freezer to keep until
  /// its meal (D-048): bought on [shoppingDay], or on the day its meal was
  /// planned when that's later (D-050).
  bool mustFreeze(ShoppingSource s, Day shoppingDay) {
    final life = shelfLifeFor(key, unitKeys: [s.unit], name: s.name);
    final bought = switch (s.addedOn) {
      final added? => foodBoughtOn(shoppingDay, added),
      null => shoppingDay,
    };
    return life != null && life.freezes && life.days < s.day.difference(bought);
  }

  /// The days of the meals it must be frozen for, once each, in order.
  List<Day> freezeDays(Day shoppingDay) => [
    ...{
      for (final s in sources)
        if (mustFreeze(s, shoppingDay)) s.day,
    },
  ];
}

/// The shopping list for [sources]: one line per shopping key, sorted by
/// aisle (store order), then name.
List<ShoppingLine> buildShoppingLines(
  Iterable<ShoppingSource> sources, {
  Map<String, ShoppingPref> prefs = const {},
}) {
  final byKey = <String, List<ShoppingSource>>{};
  // The planned meals by day and meal, then the chosen recipes (they have
  // no day), else as given (Dart's sort isn't stable).
  final indexed = sources.map(unitFromName).indexed.toList()
    ..sort((a, b) {
      final chosen = a.$2.chosenId != null;
      if (chosen != (b.$2.chosenId != null)) return chosen ? 1 : -1;
      final d = a.$2.day.compareTo(b.$2.day);
      if (d != 0) return d;
      final s = a.$2.slot.index.compareTo(b.$2.slot.index);
      return s != 0 ? s : a.$1.compareTo(b.$1);
    });
  for (final (_, s) in indexed) {
    for (final key in shoppingKeys(s.name)) {
      byKey.putIfAbsent(key, () => []).add(s);
    }
  }
  final lines = [
    for (final MapEntry(:key, value: list) in byKey.entries)
      ShoppingLine(
        key: key,
        name: shoppingName(key, list.map((s) => s.name)),
        aisle:
            prefs[key]?.aisle ??
            aisleFor(key, unitKeys: list.map((s) => s.unit)),
        amounts: addUpAmounts(list),
        sources: list,
        optional: list.every((s) => s.optional),
        staple: prefs[key]?.staple ?? defaultStaples.contains(key),
      ),
  ];
  lines.sort((a, b) {
    final c = a.aisle.index.compareTo(b.aisle.index);
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return lines;
}

/// The amounts of [sources] added up: weights together, volumes together,
/// each count unit on its own (cloves, cans, plain numbers), in the order
/// they first appear. Rounded up to what can be bought: whole counts, and
/// kitchen fractions for cups and spoons.
List<Amount> addUpAmounts(Iterable<ShoppingSource> sources) {
  final groups = <String, _Group>{};
  for (final s in sources) {
    final q = s.scaled;
    if (q == null || q <= 0) continue;
    final unit = unitByKey(s.unit);
    final id = switch (unit?.dimension) {
      Dimension.mass => 'mass',
      Dimension.volume => 'volume',
      _ => 'count:${unit?.key ?? ''}',
    };
    groups.putIfAbsent(id, () => _Group(unit)).add(q, unit);
  }
  return [for (final g in groups.values) g.amount];
}

class _Group {
  _Group(this.firstUnit);

  final Unit? firstUnit;
  final _units = <Unit>{};
  double _total = 0; // base units for mass and volume, else the count

  void add(double q, Unit? unit) {
    if (unit == null || unit.toBase == null) {
      _total += q;
      return;
    }
    _units.add(unit);
    _total += q * unit.toBase!;
  }

  Amount get amount {
    final unit = firstUnit;
    if (unit == null || unit.toBase == null) {
      return Amount(_total.ceilToDouble(), unit?.key);
    }
    final show = _displayUnit();
    final q = _total / show.toBase!;
    return Amount(show.metric ? _roundMetric(q) : _ceilKitchen(q), show.key);
  }

  /// Metric if any recipe used metric (g or kg, ml or l by size). Else the
  /// largest unit used that makes at least half of one (else the smallest),
  /// moved up while the next size makes enough: teaspoons to tablespoons
  /// from one, tablespoons to cups from half a cup, ounces to pounds from
  /// one ("21 tbsp" → "1⅓ cups").
  Unit _displayUnit() {
    final metric = _units.where((u) => u.metric).toList();
    if (metric.isNotEmpty) {
      final dim = metric.first.dimension;
      final big = unitByKey(dim == Dimension.mass ? 'kg' : 'l')!;
      final small = unitByKey(dim == Dimension.mass ? 'g' : 'ml')!;
      return _total >= big.toBase! ? big : small;
    }
    final bySize = _units.toList()
      ..sort((a, b) => b.toBase!.compareTo(a.toBase!));
    var show = bySize.firstWhere(
      (u) => _total / u.toBase! >= 0.5,
      orElse: () => bySize.last,
    );
    while (true) {
      final (next, from) = switch (show.key) {
        'tsp' => ('tbsp', 1.0),
        'tbsp' => ('cup', 0.5),
        'oz' => ('lb', 1.0),
        _ => ('', 0.0),
      };
      final bigger = unitByKey(next);
      if (bigger == null || _total / bigger.toBase! < from - 0.001) break;
      show = bigger;
    }
    return show;
  }
}

/// The fractions a shopping amount is rounded up to: the ones measuring
/// cups and spoons come in.
const _kitchenFractions = [1 / 4, 1 / 3, 1 / 2, 2 / 3, 3 / 4, 1.0];

/// Up to the next kitchen fraction below 10 ("0.9" → 1, "1.3" → 1⅓), up
/// to a whole number from 10. Within 0.03 of a fraction counts as it
/// (3 tbsp + ⅓ cup is 0.52 cup: "½ cup"), as in `formatQuantity`.
double _ceilKitchen(double q) {
  if (q >= 10) return (q - 0.03).ceilToDouble();
  final whole = q.floorToDouble();
  final frac = q - whole;
  if (frac <= 0.03) return whole;
  for (final f in _kitchenFractions) {
    if (f >= frac - 0.03) return whole + f;
  }
  return whole + 1;
}

/// Whole grams or millilitres; a kilo or litre to the nearest tenth up.
double _roundMetric(double q) =>
    q >= 10 ? (q - 0.001).ceilToDouble() : ((q * 10) - 0.001).ceil() / 10;
