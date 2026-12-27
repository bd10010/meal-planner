import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/food.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/shopping_cost.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

const lb = 453.592;

ShoppingSource src(
  String name, {
  double? q,
  double? max,
  String? unit,
  double factor = 1,
  bool optional = false,
}) => ShoppingSource(
  mealId: 'm-$name',
  day: Day(2026, 12, 15),
  slot: MealSlot.dinner,
  recipeTitle: 'Chili',
  name: name,
  quantity: q,
  quantityMax: max,
  unit: unit,
  factor: factor,
  optional: optional,
);

ShoppingCost cost(List<ShoppingSource> sources) =>
    shoppingCost(buildShoppingLines(sources));

double centsOf(Food f, double gramsBought) => gramsBought * f.centsPerKg / 1000;

void main() {
  final onion = foodById('onion')!;
  final beef = foodById('ground beef')!;
  final soy = foodById('soy sauce')!;

  test('food bought one by one: whole items', () {
    // 2.5 onions' worth → 3 onions.
    final c = cost([src('onion', q: 2), src('onion', q: 0.5)]);
    final one = onion.gramsEach! / onion.trim;
    expect(c.cents, closeTo(centsOf(onion, 3 * one), 0.001));
    expect(c.notPriced, 0);
  });

  test('exactly whole items stay as they are', () {
    final c = cost([src('onions', q: 3)]);
    expect(
      c.cents,
      closeTo(centsOf(onion, 3 * onion.gramsEach! / onion.trim), 0.001),
    );
  });

  test('food bought in packages: the whole package', () {
    final c = cost([src('soy sauce', q: 2, unit: 'tbsp')]);
    expect(c.cents, closeTo(centsOf(soy, soy.packageGrams!), 0.001));
  });

  test('more than a package: two', () {
    final pack = soy.packageGrams!;
    final cups = pack * 1.5 / soy.gramsPerCup!;
    final c = cost([src('soy sauce', q: cups, unit: 'cup')]);
    expect(c.cents, closeTo(centsOf(soy, 2 * pack), 0.001));
  });

  test('food sold by weight: the weight', () {
    final c = cost([src('ground beef', q: 1.5, unit: 'lb')]);
    expect(c.cents, closeTo(centsOf(beef, 1.5 * lb), 0.001));
  });

  test("a line's amounts are added up before buying, scaled", () {
    final c = cost([
      src('ground beef', q: 1, unit: 'lb', factor: 2),
      src('ground beef', q: 8, unit: 'oz'),
    ]);
    expect(c.cents, closeTo(centsOf(beef, 2.5 * lb), 0.01));
  });

  test('the top of a range, like the list', () {
    final c = cost([src('ground beef', q: 1, max: 2, unit: 'lb')]);
    expect(c.cents, closeTo(centsOf(beef, 2 * lb), 0.01));
  });

  test('staples and optional lines are left out', () {
    final c = cost([
      src('olive oil', q: 2, unit: 'tbsp'),
      src('salt', q: 1, unit: 'tsp'),
      src('parmesan', q: 0.25, unit: 'cup', optional: true),
    ]);
    expect(c.cents, 0);
    expect(c.notPriced, 0);
  });

  test("lines it can't price are counted", () {
    final c = cost([
      src('fenugreek', q: 1, unit: 'pinch'),
      // Sold by weight, and no amount.
      src('ground beef'),
      src('onion', q: 1),
    ]);
    expect(c.notPriced, 2);
    expect(
      c.cents,
      closeTo(centsOf(onion, onion.gramsEach! / onion.trim), 0.001),
    );
  });

  test('no amount: one item or one package', () {
    final lime = foodById('lime')!;
    final parsley = foodById('parsley')!;
    final c = cost([src('lime'), src('parsley')]);
    expect(
      c.cents,
      closeTo(
        centsOf(lime, lime.gramsEach! / lime.trim) +
            centsOf(parsley, parsley.packageGrams!),
        0.001,
      ),
    );
  });

  test('cooked rice and rice on one line are priced as what they are', () {
    final rice = foodById('rice')!;
    final cooked = foodById('cooked rice')!;
    final lines = buildShoppingLines([
      src('rice', q: 1, unit: 'cup'),
      src('cooked rice', q: 2, unit: 'cup'),
    ]);
    expect(lines, hasLength(1));
    final c = lineCost(lines.single)!;
    expect(
      c.cents,
      closeTo(
        centsOf(rice, rice.packageGrams!) +
            centsOf(cooked, 2 * cooked.gramsPerCup!),
        0.001,
      ),
    );
  });

  test('whether a guessed price is in the total', () {
    expect(
      cost([src('ground beef', q: 1, unit: 'lb')]).priceIsEstimate,
      isFalse,
    );
    expect(
      cost([src('soy sauce', q: 1, unit: 'tbsp')]).priceIsEstimate,
      isTrue,
    );
  });

  group('items typed in by hand (D-086)', () {
    test('a count of items bought one by one', () {
      final lemon = foodById('lemon')!;
      final c = typedItemCost('2 lemons')!;
      expect(
        c.cents,
        closeTo(centsOf(lemon, 2 * lemon.gramsEach! / lemon.trim), 0.001),
      );
    });

    test('a weight of food sold by weight', () {
      expect(
        typedItemCost('1 lb ground beef')!.cents,
        closeTo(centsOf(beef, lb), 0.01),
      );
    });

    test('no amount: one package, or nothing for food sold by weight', () {
      final c = typedItemCost('soy sauce')!;
      expect(c.cents, closeTo(centsOf(soy, soy.packageGrams!), 0.001));
      expect(c.estimate, isTrue);
      expect(typedItemCost('ground beef'), isNull);
    });

    test('no food, or an amount it can\'t weigh: not priced', () {
      expect(typedItemCost('paper towels'), isNull);
      expect(typedItemCost('3 cloves ground beef'), isNull);
    });

    test('the total adds them and counts the ones it can\'t price', () {
      final lemon = foodById('lemon')!;
      final c = shoppingCost(
        buildShoppingLines([src('onion', q: 1)]),
        typed: ['2 lemons', 'paper towels', 'ground beef'],
      );
      expect(
        c.cents,
        closeTo(
          centsOf(onion, onion.gramsEach! / onion.trim) +
              centsOf(lemon, 2 * lemon.gramsEach! / lemon.trim),
          0.001,
        ),
      );
      expect(c.notPriced, 2);
    });
  });
}
