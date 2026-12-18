import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/pantry/pantry_use.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

final sat = Day(2026, 12, 19);

PantryItem item(
  String id,
  String name,
  String key, {
  double? quantity,
  String? unit,
  double left = 1,
  PantryPlace place = PantryPlace.fridge,
  Day? addedOn,
  Day? expiresOn,
}) => PantryItem(
  id: id,
  name: name,
  key: key,
  quantity: quantity,
  unit: unit,
  left: left,
  place: place,
  addedOn: addedOn ?? sat,
  expiresOn: expiresOn,
);

ShoppingSource line(
  String name, {
  double? quantity,
  double? quantityMax,
  String? unit,
  Day? day,
  bool optional = false,
  double factor = 1,
  bool made = false,
}) => ShoppingSource(
  mealId: 'm',
  day: day ?? sat,
  slot: MealSlot.dinner,
  recipeTitle: 'Recipe',
  name: name,
  quantity: quantity,
  quantityMax: quantityMax,
  unit: unit,
  optional: optional,
  factor: factor,
  made: made,
);

void main() {
  group('where it goes and how long it keeps', () {
    test('by aisle; produce that keeps stays out of the fridge', () {
      expect(placeFor('chicken thigh'), PantryPlace.fridge);
      expect(placeFor('milk'), PantryPlace.fridge);
      expect(placeFor('cheddar'), PantryPlace.fridge);
      expect(placeFor('rice'), PantryPlace.cupboard);
      expect(placeFor('onion'), PantryPlace.cupboard);
      expect(placeFor('potato'), PantryPlace.cupboard);
      expect(placeFor('spinach'), PantryPlace.fridge);
      expect(placeFor('pea', name: 'frozen peas'), PantryPlace.freezer);
    });

    test('fresh herbs and greens in the fridge with no date; bananas out; '
        'bread in the cupboard keeps 3 days (session 28)', () {
      for (final k in ['parsley', 'cilantro', 'bean sprout', 'kale']) {
        expect(placeFor(k), PantryPlace.fridge, reason: k);
        expect(keepsUntil(k, PantryPlace.fridge, sat), isNull, reason: k);
      }
      expect(placeFor('dried oregano'), PantryPlace.cupboard);
      expect(placeFor('banana'), PantryPlace.cupboard);
      expect(keepsUntil('banana', PantryPlace.cupboard, sat), sat.add(3));
      expect(placeFor('bread'), PantryPlace.cupboard);
      expect(keepsUntil('bread', PantryPlace.cupboard, sat), sat.add(3));
      expect(keepsUntil('bread', PantryPlace.fridge, sat), sat.add(14));
      expect(keepsUntil('milk', PantryPlace.cupboard, sat), sat.add(7));
    });

    test(
      'the storage table gives the date; the freezer and dry goods none',
      () {
        expect(keepsUntil('milk', PantryPlace.fridge, sat), Day(2026, 12, 26));
        expect(keepsUntil('milk', PantryPlace.freezer, sat), isNull);
        expect(keepsUntil('rice', PantryPlace.cupboard, sat), isNull);
        expect(
          keepsUntil('ground beef', PantryPlace.fridge, sat),
          Day(2026, 12, 20),
        );
      },
    );

    test('good on its last day, not after; use soon from 2 days left', () {
      final milk = item('1', 'milk', 'milk', expiresOn: Day(2026, 12, 22));
      expect(milk.goodOn(Day(2026, 12, 22)), isTrue);
      expect(milk.goodOn(Day(2026, 12, 23)), isFalse);
      expect(milk.useSoon(Day(2026, 12, 19)), isFalse);
      expect(milk.useSoon(Day(2026, 12, 20)), isTrue);
      expect(milk.useSoon(Day(2026, 12, 25)), isTrue);
      expect(item('2', 'rice', 'rice').useSoon(sat), isFalse);
      expect(item('2', 'rice', 'rice').goodOn(Day(2027, 6, 1)), isTrue);
    });
  });

  group('what is left, in words', () {
    test('whole, counts, a share of a measure, unknown amounts', () {
      String t(double? q, String? unit, double left) =>
          leftText(item('1', 'x', 'x', quantity: q, unit: unit, left: left));
      expect(t(2, 'lb', 1), '2 lb');
      expect(t(12, null, 1), '12');
      expect(t(12, null, 0.5), '6');
      expect(t(1, null, 0.5), '½');
      expect(t(1, 'gallon', 0.5), 'about ½ of 1 gallon');
      expect(t(1, 'gallon', 0.7), 'about ¾ of 1 gallon');
      expect(t(1, 'gallon', 0.05), 'a little of 1 gallon');
      expect(t(null, null, 1), '');
      expect(t(null, null, 0.5), 'about ½ left');
      expect(t(null, null, 0.1), 'a little left');
    });
  });

  group('what was bought from the list', () {
    test('a weight, a number or a pack; not a recipe\'s spoons, cups or '
        'slices; not several amounts', () {
      Amount? b(List<(double, String?)> a) =>
          boughtAmount([for (final (q, u) in a) Amount(q, u)]);
      expect(b([(1, 'lb')]), const Amount(1, 'lb'));
      expect(b([(8, null)]), const Amount(8, null));
      expect(b([(2, 'can')]), const Amount(2, 'can'));
      expect(b([(1, 'bunch')]), const Amount(1, 'bunch'));
      expect(b([(2 / 3, 'tbsp')]), isNull);
      expect(b([(3, 'cup')]), isNull);
      expect(b([(1, 'slice')]), isNull);
      expect(b([(2, 'clove')]), isNull);
      expect(b([(4, 'slice'), (1, 'cup')]), isNull);
      expect(b([(1, 'lb'), (2, 'cup')]), isNull);
      expect(b([]), isNull);
      expect(b([(1, 'no-such-unit')]), isNull);
    });
  });

  group('comparing amounts', () {
    test('the same unit, converted units, and grams of the same food', () {
      expect(
        inCommon(
          const Portion(2, 'lb', 'butter'),
          const Portion(1, 'lb', 'butter'),
        ),
        (2.0, 1.0),
      );
      final (gal, cup) = inCommon(
        const Portion(1, 'gallon', 'milk'),
        const Portion(1, 'cup', 'milk'),
      )!;
      expect(gal / cup, closeTo(16, 0.01));
      final thighs = inCommon(
        const Portion(2, 'lb', 'chicken thighs'),
        const Portion(4, null, 'chicken thighs'),
      );
      expect(thighs, isNotNull);
      expect(
        inCommon(
          const Portion(1, null, 'paper towels'),
          const Portion(2, 'cup', 'paper towels'),
        ),
        isNull,
      );
    });

    test('the same food by key or by the food table', () {
      final milk = item('1', 'milk', 'milk');
      expect(sameFood(milk, 'milk'), isTrue);
      expect(sameFood(milk, 'whole milk'), isTrue);
      expect(sameFood(milk, 'coconut milk'), isFalse);
      expect(sameFood(milk, 'butter'), isFalse);
    });
  });

  group('what cooking takes', () {
    test('2 cups of a gallon of milk is an eighth', () {
      final takes = takesFor(
        [line('milk', quantity: 2, unit: 'cup')],
        [item('milk', 'milk', 'milk', quantity: 1, unit: 'gallon')],
      );
      expect(takes, hasLength(1));
      expect(takes.single.itemId, 'milk');
      expect(takes.single.taken, closeTo(0.125, 0.001));
      expect(takes.single.finished, isFalse);
    });

    test('the soonest date first, then the next one', () {
      final takes = takesFor(
        [line('eggs', quantity: 8)],
        [
          item('new', 'eggs', 'egg', quantity: 12, expiresOn: Day(2027, 1, 9)),
          item(
            'old',
            'eggs',
            'egg',
            quantity: 6,
            left: 0.5,
            expiresOn: Day(2026, 12, 30),
          ),
        ],
      );
      expect(takes.map((t) => t.itemId), ['old', 'new']);
      expect(takes[0].finished, isTrue);
      expect(takes[0].taken, 0.5);
      expect(takes[1].taken, closeTo(5 / 12, 0.001));
    });

    test('a range takes its middle, scaled', () {
      final takes = takesFor(
        [line('rice', quantity: 1, quantityMax: 3, unit: 'cup', factor: 0.5)],
        [item('r', 'rice', 'rice', quantity: 4, unit: 'cup')],
      );
      expect(takes.single.taken, closeTo(0.25, 0.001));
    });

    test('nothing for optional lines, lines without an amount, other food, '
        'or an item without an amount', () {
      final takes = takesFor(
        [
          line('milk', quantity: 1, unit: 'cup', optional: true),
          line('salt'),
          line('butter', quantity: 2, unit: 'tbsp'),
          line('chicken thighs', quantity: 1, unit: 'lb'),
        ],
        [
          item('milk', 'milk', 'milk', quantity: 1, unit: 'gallon'),
          item('salt', 'salt', 'salt', quantity: 1, unit: 'lb'),
          item('chicken', 'chicken thighs', 'chicken thigh'),
        ],
      );
      expect(takes, isEmpty);
    });
  });

  group('what the shopping list can count on', () {
    PantryCover cover(
      List<ShoppingSource> needs,
      List<PantryItem> items, {
      List<ShoppingSource> before = const [],
    }) {
      final lines = buildShoppingLines(needs);
      expect(lines, hasLength(1));
      return pantryCover(lines, items, before: before)[lines.single.key]!;
    }

    final tue = Day(2026, 12, 22);
    final milk = item(
      'milk',
      'milk',
      'milk',
      quantity: 1,
      unit: 'gallon',
      expiresOn: Day(2026, 12, 26),
    );

    test('enough that keeps until the meal: all of it', () {
      final c = cover(
        [line('milk', quantity: 1, unit: 'cup', day: tue)],
        [milk],
      );
      expect(c.kind, CoverKind.full);
      expect(c.items.single.id, 'milk');
    });

    test('gone off before the meal: none', () {
      final c = cover(
        [line('milk', quantity: 1, unit: 'cup', day: Day(2026, 12, 28))],
        [milk],
      );
      expect(c.kind, CoverKind.none);
    });

    test('not enough: part, and two meals on either side of the date', () {
      expect(
        cover(
          [line('milk', quantity: 2, unit: 'gallon', day: tue)],
          [milk],
        ).kind,
        CoverKind.part,
      );
      expect(
        cover(
          [
            line('milk', quantity: 1, unit: 'cup', day: tue),
            line('milk', quantity: 1, unit: 'cup', day: Day(2026, 12, 28)),
          ],
          [milk],
        ).kind,
        CoverKind.part,
      );
    });

    test('meals before the shopping day use it first', () {
      final c = cover(
        [line('milk', quantity: 2, unit: 'cup', day: tue)],
        [milk],
        before: [line('milk', quantity: 15, unit: 'cup', day: sat)],
      );
      expect(c.kind, CoverKind.part);
    });

    test('a meal on the list already made took its food: what the rest '
        'need counts', () {
      final c = cover(
        [
          line('milk', quantity: 15, unit: 'cup', day: sat, made: true),
          line('milk', quantity: 2, unit: 'cup', day: tue),
        ],
        [milk],
      );
      expect(c.kind, CoverKind.full);
      // All of them made: nothing left to cover.
      expect(
        cover(
          [line('milk', quantity: 2, unit: 'cup', day: tue, made: true)],
          [milk],
        ).kind,
        CoverKind.none,
      );
    });

    test('no amount on either side: any of it will do', () {
      expect(
        cover(
          [line('milk', quantity: 3, unit: 'cup', day: tue)],
          [item('m', 'milk', 'milk', expiresOn: Day(2026, 12, 26))],
        ).kind,
        CoverKind.full,
      );
      expect(
        cover(
          [line('salt', day: tue)],
          [item('s', 'salt', 'salt', quantity: 1, unit: 'lb')],
        ).kind,
        CoverKind.full,
      );
    });

    test('used-up items and other food cover nothing', () {
      expect(
        cover(
          [line('milk', quantity: 1, unit: 'cup', day: tue)],
          [
            milk.copyWith(left: 0.01),
            item('b', 'butter', 'butter', quantity: 1, unit: 'lb'),
          ],
        ).kind,
        CoverKind.none,
      );
    });
  });
}
