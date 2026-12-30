import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/food_table.dart';
import 'package:meal_planner/domain/nutrition/receipt_prices.dart';
import 'package:meal_planner/domain/nutrition/shopping_cost.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

final jan5 = Day(2027, 1, 5);
const lb = 453.592;

PaidLine paid(
  String name,
  int cents, {
  double? q,
  String? unit,
  Day? day,
  String? store = 'Kroger',
}) => PaidLine(
  name: name,
  cents: cents,
  day: day ?? jan5,
  quantity: q,
  unit: unit,
  store: store,
);

double? perKg(PaidLine line) => paidPrice(line)?.centsPerKg;

void main() {
  tearDown(() {
    usePrices(const {});
    useOwnFoods(const []);
  });

  group("a line's price", () {
    test('by weight: as bought', () {
      final p = paidPrice(paid('bananas', 136, q: 2.31, unit: 'lb'))!;
      expect(p.food.id, 'banana');
      expect(p.centsPerKg, closeTo(136 / (2.31 * lb) * 1000, 0.01));
    });

    test('by volume: through the weight of a cup', () {
      final p = paidPrice(paid('whole milk', 349, q: 1, unit: 'gallon'))!;
      expect(p.food.id, 'whole milk');
      // A gallon is 16 cups of 244 g.
      expect(p.centsPerKg, closeTo(349 / 3904 * 1000, 0.5));
    });

    test('one bell pepper for \$1.29 costs \$1.29 in a recipe', () {
      final prices = pricesNow([paid('bell pepper', 129, q: 1)], today: jan5);
      expect(prices.keys, ['bell pepper']);
      expect(prices['bell pepper']!.source, PriceSource.yours);
      final before = matchFood('bell pepper')!;
      usePrices({for (final e in prices.entries) e.key: e.value.centsPerKg});
      final now = matchFood('bell pepper')!;
      expect(before.centsFor(119), closeTo(57, 2));
      expect(now.centsFor(119), closeTo(129, 0.01));
      expect(now.priceIsEstimate, isFalse);
      expect(foodById('bell pepper')!.centsPerKg, now.centsPerKg);
      expect(typedItemCost('2 bell peppers')!.cents, closeTo(258, 0.01));
      final recipe = estimateRecipe(const [
        IngredientDraft(
          id: 'a',
          rawText: '1 bell pepper',
          name: 'bell pepper',
          quantity: 1,
        ),
      ], 1);
      expect(recipe.cents, closeTo(129, 0.01));
      // Its nutrition is as before.
      expect(now.kcal, before.kcal);
      usePrices(const {});
      expect(matchFood('bell pepper')!.centsPerKg, before.centsPerKg);
    });

    test('a count: packages or pieces, whichever is nearer', () {
      // A dozen eggs, not twelve cartons.
      expect(perKg(paid('eggs', 289, q: 12)), closeTo(289 / 600 * 1000, 0.01));
      // Two boxes of pasta.
      expect(
        perKg(paid('pasta', 258, q: 2)),
        closeTo(258 / (2 * 453.59) * 1000, 0.01),
      );
    });

    test('no amount: one usual package, so the list says what was paid', () {
      usePrices({'whole milk': perKg(paid('whole milk', 249))!});
      expect(typedItemCost('whole milk')!.cents, closeTo(249, 0.01));
    });

    test("nothing from a line that can't be read as a price", () {
      // Sold by weight, and no weight on it.
      expect(perKg(paid('chicken breast', 832)), isNull);
      // A bag, not one onion.
      expect(perKg(paid('onion', 399, q: 1)), isNull);
      // Misread: 100 times too high.
      expect(perKg(paid('bananas', 13600, q: 2.31, unit: 'lb')), isNull);
      expect(perKg(paid('almonds', 0, q: 16, unit: 'oz')), isNull);
      expect(perKg(paid('almonds', -200, q: 16, unit: 'oz')), isNull);
      expect(perKg(paid('hny bnch ots', 450)), isNull);
    });

    test("the owner's own food of the same name doesn't take the line", () {
      useOwnFoods([matchFood('banana')!.withPrice(1)]);
      final p = paidPrice(paid('banana', 136, q: 2.31, unit: 'lb'))!;
      expect(p.centsPerKg, greaterThan(100));
    });

    test('every price stays within its limits of the built-in one', () {
      for (final f in foodTable) {
        for (final cents in [50, 200, 600, 1500]) {
          for (final (q, unit) in [
            (null, null),
            (1.0, null),
            (3.0, null),
            (1.0, 'can'),
            (2.0, 'bag'),
          ]) {
            final p = paidPrice(paid(f.id, cents, q: q, unit: unit));
            if (p == null) continue;
            final off = p.centsPerKg / p.food.centsPerKg;
            final most = !p.food.buyEach || unit != null
                ? 2.0
                : q == 3
                ? 4.0
                : 3.0;
            expect(
              off,
              inInclusiveRange(1 / most - 0.001, most + 0.001),
              reason: '${f.id} $q $unit $cents',
            );
          }
        }
      }
    });
  });

  group("the owner's price", () {
    PaidLine bananas(int cents, Day day) =>
        paid('banana', cents, q: 1, unit: 'kg', day: day);

    test('is the middle of what was paid', () {
      expect(
        ownPrices([bananas(150, jan5)], today: jan5)['banana'],
        closeTo(150, 0.01),
      );
      expect(
        ownPrices([
          bananas(150, jan5),
          bananas(190, jan5.add(-7)),
        ], today: jan5)['banana'],
        closeTo(170, 0.01),
      );
      // One on sale doesn't throw it off.
      expect(
        ownPrices([
          bananas(60, jan5),
          bananas(150, jan5.add(-7)),
          bananas(160, jan5.add(-14)),
        ], today: jan5)['banana'],
        closeTo(150, 0.01),
      );
    });

    test('counts the newest five, from the last year', () {
      final lines = [
        for (var i = 0; i < 5; i++) bananas(200, jan5.add(-i)),
        for (var i = 10; i < 30; i++) bananas(100, jan5.add(-i)),
      ];
      expect(ownPrices(lines, today: jan5)['banana'], closeTo(200, 0.01));
      expect(ownPrices([bananas(150, jan5.add(-365))], today: jan5), {
        'banana': closeTo(150, 0.01),
      });
      expect(ownPrices([bananas(150, jan5.add(-366))], today: jan5), isEmpty);
    });
  });

  group("other people's prices", () {
    final almonds = foodById('almonds')!; // A guess (D-081).
    final milk = foodById('whole milk')!; // From a survey.

    test('move the built-in one more, the more people there are', () {
      double at(int people) => towardsOthers(milk, (
        centsPerKg: milk.centsPerKg * 2,
        people: people,
      ))!;
      expect(at(2), closeTo(milk.centsPerKg * 1.5, 0.01));
      expect(at(6), closeTo(milk.centsPerKg * 1.75, 0.01));
      expect(
        towardsOthers(almonds, (centsPerKg: almonds.centsPerKg * 2, people: 2)),
        closeTo(almonds.centsPerKg * 5 / 3, 0.01),
      );
    });

    test("one that can't be is left out", () {
      for (final factor in [0.1, 10.0]) {
        expect(
          towardsOthers(milk, (
            centsPerKg: milk.centsPerKg * factor,
            people: 10,
          )),
          isNull,
        );
      }
      expect(
        pricesNow(
          const [],
          others: {'no such food': (centsPerKg: 100, people: 5)},
          today: jan5,
        ),
        isEmpty,
      );
    });

    test("the owner's own receipt comes first", () {
      final now = pricesNow(
        [paid('almonds', 799, q: 1, unit: 'lb')],
        others: {
          'almonds': (centsPerKg: 1200, people: 4),
          'whole milk': (centsPerKg: 100, people: 4),
        },
        today: jan5,
      );
      expect(now['almonds']!.source, PriceSource.yours);
      expect(now['almonds']!.centsPerKg, closeTo(799 / lb * 1000, 0.01));
      expect(now['whole milk']!.source, PriceSource.others);
    });
  });

  group("what's shared", () {
    test('food, store, month and price, one for each', () {
      final rows = pricesToShare([
        paid('almonds', 700, q: 1, unit: 'kg', day: Day(2027, 1, 2)),
        paid('almonds', 900, q: 1, unit: 'kg', day: Day(2027, 1, 20)),
        paid('almonds', 800, q: 1, unit: 'kg', day: Day(2026, 12, 30)),
        paid('banana', 150, q: 1, unit: 'kg', store: 'Aldi'),
      ], today: Day(2027, 1, 31));
      expect(
        [for (final r in rows) r.toJson()],
        [
          {
            'food': 'almonds',
            'store': 'Kroger',
            'month': '2026-12-01',
            'cents': 800.0,
          },
          {
            'food': 'almonds',
            'store': 'Kroger',
            'month': '2027-01-01',
            'cents': 800.0,
          },
          {
            'food': 'banana',
            'store': 'Aldi',
            'month': '2027-01-01',
            'cents': 150.0,
          },
        ],
      );
    });

    test('never a store somebody typed, or what they drink', () {
      final rows = pricesToShare([
        paid('banana', 150, q: 1, unit: 'kg', store: "Mom's on Elm St"),
        paid('apple', 350, q: 1, unit: 'kg', store: null),
        for (final f in neverSharedFoods) paid(f, 900),
      ], today: jan5);
      expect(
        [for (final r in rows) (r.food, r.store)],
        [('apple', ''), ('banana', '')],
      );
      // Each is a food of the table's: a renamed one would go out.
      for (final f in neverSharedFoods) {
        expect(builtInFood(f), isNotNull, reason: f);
      }
    });

    test('this month and the five before it', () {
      List<SharedPrice> on(Day day) => pricesToShare([
        paid('banana', 150, q: 1, unit: 'kg', day: day),
      ], today: jan5);
      expect(on(Day(2026, 8, 1)), hasLength(1));
      expect(on(Day(2026, 7, 31)), isEmpty);
      expect(on(Day(2027, 2, 1)), isEmpty);
    });
  });
}
