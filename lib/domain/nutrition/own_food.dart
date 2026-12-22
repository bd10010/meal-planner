/// The owner's own ingredients (D-104): a name, the nutrition on its label
/// for an amount ("1 bar", "2 tbsp (32 g)", "100 g"), and maybe a price.
/// They become a [Food] the estimator counts like the table's.
library;

import '../ingredients/scaler.dart';
import '../planner/plan_enums.dart';
import '../ingredients/units.dart';
import 'food.dart';

/// An amount as the owner typed it for their own ingredient: "1 bar",
/// "2 tbsp (32 g)", "100 g", "½ cup".
class FoodAmount {
  const FoodAmount(this.quantity, {this.unit, this.word, this.grams});

  final double quantity;

  /// A units.dart key ("tbsp", "g", "slice"), or null for a plain count.
  final String? unit;

  /// What's counted when there's no unit ("bar", "cookies"), as typed.
  final String? word;

  /// A weight written beside it ("(32 g)"), in grams.
  final double? grams;

  Dimension? get dimension => unitByKey(unit)?.dimension;

  /// "2 tbsp (32 g)", "1 bar", "100 g".
  String get text {
    final amount = formatAmount(quantity: quantity, unitKey: unit);
    final w = grams;
    return [amount, ?word, if (w != null) '(${_trim(w)} g)'].join(' ');
  }

  @override
  bool operator ==(Object other) =>
      other is FoodAmount &&
      other.quantity == quantity &&
      other.unit == unit &&
      other.word == word &&
      other.grams == grams;

  @override
  int get hashCode => Object.hash(quantity, unit, word, grams);

  @override
  String toString() => 'FoodAmount($text)';
}

String _trim(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

const _fractions = {
  '½': 0.5,
  '⅓': 1 / 3,
  '⅔': 2 / 3,
  '¼': 0.25,
  '¾': 0.75,
  '⅛': 0.125,
};

/// A weight beside the amount: "(32 g)", "/ 32g", ", 1.1 oz".
final _weight = RegExp(
  r'[(/,]?\s*(\d+(?:[.,]\d+)?)\s*(g|grams?|kg|oz|ounces?|lbs?|pounds?)\b\.?\s*\)?\s*$',
  caseSensitive: false,
);

final _number = RegExp(
  r'^(\d+\s+\d+/\d+|\d+/\d+|\d+(?:[.,]\d+)?)?\s*([½⅓⅔¼¾⅛])?',
);

/// Reads an amount the owner typed for their own ingredient, or null when
/// there's none ("", "0 g").
FoodAmount? parseFoodAmount(String text) {
  var rest = text.trim();
  if (rest.isEmpty) return null;
  double? quantity;
  final n = _number.firstMatch(rest)!;
  if (n[1] != null || n[2] != null) {
    quantity =
        (n[1] == null ? 0 : _parseNumber(n[1]!)) + (_fractions[n[2]] ?? 0);
    rest = rest.substring(n.end).trim();
  }
  double? grams;
  // The weight beside it: only when something else is the amount ("2 tbsp
  // (32 g)"), not when it is the amount ("100 g").
  final w = _weight.firstMatch(rest);
  if (w != null && w.start > 0) {
    final unit = unitFromWord(w[2]!);
    grams = _parseNumber(w[1]!) * (unit?.toBase ?? 1);
    rest = rest.substring(0, w.start).trim();
  }
  String? unitKey;
  String? word;
  if (rest.isNotEmpty) {
    final words = rest.split(RegExp(r'\s+'));
    final two = words.length >= 2
        ? unitFromWord('${words[0]} ${words[1]}')
        : null;
    final one = unitFromWord(words[0].replaceAll(RegExp(r'[.,]$'), ''));
    if (two != null) {
      unitKey = two.key;
    } else if (one != null) {
      unitKey = one.key;
    } else {
      word = rest;
    }
  }
  quantity ??= 1;
  if (quantity <= 0) return null;
  return FoodAmount(quantity, unit: unitKey, word: word, grams: grams);
}

double _parseNumber(String text) {
  final t = text.trim().replaceAll(',', '.');
  final mixed = RegExp(r'^(\d+)\s+(\d+)/(\d+)$').firstMatch(t);
  if (mixed != null) {
    final den = int.parse(mixed[3]!);
    return int.parse(mixed[1]!) + (den == 0 ? 0 : int.parse(mixed[2]!) / den);
  }
  final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(t);
  if (frac != null) {
    final den = int.parse(frac[2]!);
    return den == 0 ? 0 : int.parse(frac[1]!) / den;
  }
  return double.parse(t);
}

const _cupMl = 236.588;

/// Grams taken for one of something counted with no weight given ("1
/// bar"): only counts of it come out right (D-104).
const ownCountGrams = 100.0;

/// Where food bought ready to eat comes from (D-180): a store's (a frozen
/// pizza, a deli sandwich: on the shopping list like any single item) or a
/// restaurant's (a cheeseburger: never on the shopping list or in the
/// pantry). Saved by name.
enum BoughtFrom {
  store('Store'),
  restaurant('Restaurant');

  const BoughtFrom(this.label);
  final String label;

  static BoughtFrom? fromName(String name) =>
      values.where((b) => b.name == name).firstOrNull;
}

/// What a plan uses a single item as (D-210): a food (a side, or part of
/// a meal of single items, D-108) or a meal's drink. Saved by name, the
/// food as ''.
enum ItemCourse {
  food(''),
  drink('drink');

  const ItemCourse(this.saved);

  /// As saved in `own_foods.course`.
  final String saved;

  static ItemCourse fromSaved(String saved) =>
      values.where((c) => c.saved == saved).firstOrNull ?? food;
}

/// One of the owner's own ingredients, as saved. With [bought] set, it's
/// restaurant or store food (D-180) instead, kept in its own list.
class OwnFood {
  const OwnFood({
    required this.id,
    required this.name,
    required this.per,
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
    this.priceCents,
    this.priceFor,
    this.meals = const {},
    this.place = '',
    this.bought,
    this.course = ItemCourse.food,
  });

  final String id;
  final String name;

  /// A food or a drink, as a plan uses it (D-210).
  final ItemCourse course;

  bool get isDrink => course == ItemCourse.drink;

  /// Where it's bought ("McDonald's"); empty: not said (D-180).
  final String place;

  /// Null: one of My foods. Else restaurant or store food (D-180).
  final BoughtFrom? bought;

  bool get isRestaurant => bought == BoughtFrom.restaurant;

  /// The name its one-line recipe goes by on the plan and in the log:
  /// "McDonald's Cheeseburger" for a restaurant's, else its name.
  String get itemTitle {
    final n = name.trim(), p = place.trim();
    if (!isRestaurant || p.isEmpty) return n;
    if (n.toLowerCase().startsWith(p.toLowerCase())) return n;
    return '$p $n';
  }

  /// What a restaurant's serving ([per]) costs, in cents: its price as is
  /// when that's for one serving, else in step with [priceFor]; null
  /// when not known.
  int? get servingCents {
    final cents = priceCents;
    if (cents == null) return null;
    final p = priceFor;
    if (p == null || p == per) return cents;
    if (p.unit == per.unit && p.word == per.word && p.quantity > 0) {
      return (cents * per.quantity / p.quantity).round();
    }
    final g = priceGrams;
    if (g == null || g <= 0) return null;
    return (cents * perGrams / g).round();
  }

  /// The meals a plan may use it for as a single item (D-108): a side, or
  /// part of a meal of single items. Empty: never planned on its own.
  final Set<MealSlot> meals;

  /// The amount the numbers are for.
  final FoodAmount per;

  /// Calories, and grams of protein, fat and carbs, for [per]. Null: left
  /// blank, not known (D-241): never counted as 0. Only the calories
  /// decide whether the food counts: with them, a blank protein, fat or
  /// carbs counts as 0 in a recipe's estimate.
  final double? kcal, protein, fat, carbs;

  /// Whether its calories are known, so its numbers count (D-241).
  bool get hasNumbers => kcal != null;

  /// The price, for [priceFor] (or [per] when that's null).
  final int? priceCents;
  final FoodAmount? priceFor;

  /// Its id among foods: apart from the table's.
  String get foodId => 'own:$id';

  /// The grams [per] is taken as.
  double get perGrams => _gramsOf(per);

  static double _gramsOf(FoodAmount a) {
    if (a.grams case final g? when g > 0) return g;
    final u = unitByKey(a.unit);
    return switch (u?.dimension) {
      Dimension.mass || Dimension.volume => a.quantity * u!.toBase!,
      _ => a.quantity * ownCountGrams,
    };
  }

  /// As a [Food] for the estimator.
  Food toFood() {
    final g = perGrams;
    final per100 = 100 / g;
    final u = unitByKey(per.unit);
    final dim = u?.dimension;
    final gramsPerCup = dim == Dimension.volume
        ? g / (per.quantity * u!.toBase! / _cupMl)
        : null;
    final counted = dim == null || dim == Dimension.count;
    final each = counted ? g / per.quantity : null;
    Food food({
      double centsPerKg = 0,
      bool priced = false,
      bool buyEach = false,
      double? packageGrams,
    }) => Food(
      foodId,
      match: [name],
      kcal: (kcal ?? 0) * per100,
      protein: (protein ?? 0) * per100,
      fat: (fat ?? 0) * per100,
      carbs: (carbs ?? 0) * per100,
      hasNumbers: hasNumbers,
      gramsPerCup: gramsPerCup,
      gramsEach: each,
      units: {if (dim == Dimension.count) u!.key: each!},
      centsPerKg: centsPerKg,
      priced: priced,
      buyEach: buyEach,
      packageGrams: packageGrams,
    );
    final cents = priceCents;
    final pg = priceGrams;
    if (cents == null || pg == null || pg <= 0) return food();
    final p = priceFor ?? per;
    final one = p.unit == null && p.quantity == 1 && each != null;
    return food(
      centsPerKg: cents / pg * 1000,
      priced: true,
      buyEach: one,
      packageGrams: one ? null : pg,
    );
  }

  /// The grams the price is for, or null when it can't be told ("$5.99
  /// for 1 box" of something whose numbers are per 100 g): the price isn't
  /// used then ([priceProblem]).
  double? get priceGrams {
    if (priceCents == null) return null;
    final p = priceFor ?? per;
    if (p.grams case final g? when g > 0) return g;
    final u = unitByKey(p.unit);
    final pu = unitByKey(per.unit);
    // Whether [perGrams] is a weight (or a volume's ml), not the guess for
    // a count.
    final weighed =
        per.grams != null ||
        pu?.dimension == Dimension.mass ||
        pu?.dimension == Dimension.volume;
    switch (u?.dimension) {
      case Dimension.mass:
        return weighed ? p.quantity * u!.toBase! : null;
      case Dimension.volume:
        if (pu?.dimension == Dimension.volume) {
          return p.quantity *
              u!.toBase! /
              (per.quantity * pu!.toBase!) *
              perGrams;
        }
        return weighed ? p.quantity * u!.toBase! : null;
      case Dimension.count:
        // The same unit as the numbers' ("2 slices" of "1 slice").
        if (p.unit == per.unit) return p.quantity / per.quantity * perGrams;
        return null;
      case null:
        // A plain count of the same thing ("6 bars" of "1 bar").
        if (pu == null) return p.quantity / per.quantity * perGrams;
        return null;
    }
  }

  /// Why the price can't be used, or null.
  String? get priceProblem {
    if (priceCents == null || priceGrams != null) return null;
    final p = priceFor ?? per;
    return "Can't tell how much ${p.text} is next to ${per.text}: "
        'add its weight, like "${p.text} (200 g)".';
  }
}

/// [meals] as saved: `MealSlot` names joined by commas, in meal order.
String mealsText(Set<MealSlot> meals) => [
  for (final m in MealSlot.values)
    if (meals.contains(m)) m.name,
].join(',');

/// The meals saved by [mealsText]; unknown names are skipped.
Set<MealSlot> mealsFromText(String text) => {
  for (final name in text.split(','))
    ?MealSlot.values.where((m) => m.name == name.trim()).firstOrNull,
};

/// The ingredient line of the one-line recipe that stands for [food] as a
/// single item (D-108): its amount without the label's weight and without
/// a counted word ("1 bag", "1", "2 tbsp"), then its name. So the shopping
/// list says "1 bag Chips" and "1 Kroger protein bar", and the estimate
/// matches the food by its whole name.
({double quantity, String? unit, String name, String rawText}) itemLine(
  OwnFood food,
) {
  final amount = formatAmount(
    quantity: food.per.quantity,
    unitKey: food.per.unit,
  );
  final name = food.name.trim();
  return (
    quantity: food.per.quantity,
    unit: food.per.unit,
    name: name,
    rawText: '$amount $name',
  );
}

/// What makes two own foods the same one when adding a list (D-130,
/// D-180): the name, any case; for bought food, at the same place too.
String sameFoodKey(OwnFood f) => [
  if (f.bought != null) f.place.trim().toLowerCase(),
  f.name.trim().toLowerCase(),
].join('|');

/// Restaurant or store food (D-180) with the one-line recipe that stands
/// for it on the plan and in the log.
class BoughtItem {
  const BoughtItem(this.food, this.recipeId);

  final OwnFood food;
  final String recipeId;
}

/// [a] before [b] by name, any case, numbers by their value: "8 Nuggets"
/// before "12 Nuggets".
int compareNames(String a, String b) {
  final digits = RegExp(r'\d+|\D+');
  final x = digits.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = digits.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final n = int.tryParse(x[i]), m = int.tryParse(y[i]);
    final c = n != null && m != null ? n.compareTo(m) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length - y.length;
}
