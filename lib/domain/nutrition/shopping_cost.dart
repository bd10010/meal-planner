/// What the shopping list costs (D-080, D-082): whole items, whole packages
/// or by weight, as they're bought ("the cost of the jar if bought").
library;

import 'dart:math' as math;

import '../shopping/shopping_key.dart';
import '../shopping/shopping_list.dart';
import 'food.dart';
import 'food_match.dart';
import 'grams.dart';

/// The total of a shopping list.
class ShoppingCost {
  const ShoppingCost({
    required this.cents,
    required this.notPriced,
    required this.priceIsEstimate,
  });

  final double cents;

  /// Lines it couldn't price: no food matches, or no amount for something
  /// sold by weight. The total says "≈ $34, 3 items not priced".
  final int notPriced;

  /// True when some of it comes from a guessed price (D-081).
  final bool priceIsEstimate;
}

/// The total for [lines], leaving out staples (D-036) and lines every
/// recipe calls optional (as a recipe's estimate does, D-082).
ShoppingCost shoppingCost(Iterable<ShoppingLine> lines) {
  var cents = 0.0;
  var notPriced = 0;
  var estimate = false;
  for (final line in lines) {
    if (line.staple || line.optional) continue;
    final cost = lineCost(line);
    if (cost == null) {
      notPriced++;
    } else {
      cents += cost.cents;
      estimate = estimate || cost.estimate;
    }
  }
  return ShoppingCost(
    cents: cents,
    notPriced: notPriced,
    priceIsEstimate: estimate,
  );
}

/// What buying [line] costs, or null when it can't be priced. Each source
/// is matched by its own name ("cooked rice" and "rice" are different
/// foods), except one that makes two lines ("salt and pepper"), which goes
/// by the line's key. The grams of each food are added up, then bought.
({double cents, bool estimate})? lineCost(ShoppingLine line) {
  final foods = <String, Food>{};
  final eaten = <String, double>{};
  for (final s in line.sources) {
    final name = shoppingKeys(s.name).length > 1 ? line.key : s.name;
    final q = s.scaled;
    if (q == null || q <= 0) {
      final food = matchFood(name, unitKey: s.unit);
      if (food != null) foods[food.id] = food;
      continue;
    }
    final m = measure(name: name, quantity: q, unit: s.unit);
    if (m == null) continue;
    foods[m.food.id] = m.food;
    eaten.update(m.food.id, (g) => g + m.grams, ifAbsent: () => m.grams);
  }
  double? cents;
  var estimate = false;
  for (final food in foods.values) {
    final c = buyingCents(food, eaten[food.id] ?? 0);
    if (c == null) continue;
    cents = (cents ?? 0) + c;
    estimate = estimate || (food.priceIsEstimate && c > 0);
  }
  return cents == null ? null : (cents: cents, estimate: estimate);
}

/// What it costs to buy enough [food] for [gramsEaten]: whole items for
/// food bought one by one (3 onions for 2.4), whole packages for food
/// bought in them (the whole jar), else the weight. At least one item or
/// package when the recipe gives no amount. Null for food sold by weight
/// with no amount.
double? buyingCents(Food food, double gramsEaten) {
  final bought = gramsEaten / food.trim;
  final each = food.gramsEach;
  final perKg = food.centsPerKg;
  if (food.buyEach && each != null) {
    final one = each / food.trim;
    return _wholeOnes(bought / one) * one * perKg / 1000;
  }
  final pack = food.packageGrams;
  if (pack != null) return _wholeOnes(bought / pack) * pack * perKg / 1000;
  return bought <= 0 ? null : bought * perKg / 1000;
}

/// Up to a whole number, at least one; a hair over counts as under (2.004
/// packages is 2).
int _wholeOnes(double n) => math.max(1, (n - 0.01).ceil());
