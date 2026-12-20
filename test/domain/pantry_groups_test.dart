import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/pantry/pantry_groups.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/shopping/aisles.dart';
import 'package:meal_planner/domain/shopping/shopping_key.dart';

var _n = 0;

PantryItem item(
  String name, {
  double? quantity,
  String? unit,
  double left = 1,
  PantryPlace place = PantryPlace.fridge,
}) => PantryItem(
  id: '${_n++}',
  name: name,
  key: shoppingKeys(name).first,
  quantity: quantity,
  unit: unit,
  left: left,
  place: place,
  addedOn: Day(2026, 12, 18),
);

void main() {
  group('finding things in the pantry (D-089)', () {
    test('the food group is the shopping list aisle', () {
      expect(foodGroupOf(item('2% milk')), Aisle.dairy);
      expect(foodGroupOf(item('ground cumin')), Aisle.baking);
      expect(foodGroupOf(item('80/20 beef patties')), Aisle.meat);
      expect(foodGroupLabel(Aisle.baking), 'Spices & baking');
      expect(foodGroupLabel(Aisle.pantry), 'Cans, jars & dry');
      expect(foodGroupLabel(Aisle.dairy), 'Dairy & eggs');
    });

    test('typed words find the start of a word in the name', () {
      bool finds(String typed, String name) =>
          PantryFilter(text: typed).matches(item(name));
      expect(finds('chi', 'chicken thighs'), isTrue);
      expect(finds('thi chi', 'chicken thighs'), isTrue);
      expect(finds('milk', '2% milk'), isTrue);
      expect(finds('2%', '2% milk'), isTrue);
      expect(finds('ilk', 'milk'), isFalse);
      expect(finds('Cheese', 'cream cheese'), isTrue);
      expect(finds('  ', 'rice'), isTrue);
    });

    test('places and groups: none picked is all; several are either', () {
      final peas = item('frozen peas', place: PantryPlace.freezer);
      final milk = item('milk');
      const fridge = PantryFilter(places: {PantryPlace.fridge});
      expect(fridge.matches(milk), isTrue);
      expect(fridge.matches(peas), isFalse);
      expect(
        const PantryFilter(
          places: {PantryPlace.fridge, PantryPlace.freezer},
        ).matches(peas),
        isTrue,
      );
      expect(
        const PantryFilter(
          places: {PantryPlace.fridge},
          groups: {Aisle.frozen},
        ).matches(milk),
        isFalse,
      );
      expect(const PantryFilter().isEmpty, isTrue);
      expect(const PantryFilter(text: 'x').isEmpty, isFalse);
      expect(foodGroupsIn([peas, milk, item('cheese')]), [
        Aisle.dairy,
        Aisle.frozen,
      ]);
    });

    test('the same name in the same place is one row, in the given order', () {
      final a = item('2% milk', quantity: 1, unit: 'gallon');
      final b = item('Rice', place: PantryPlace.cupboard);
      final c = item('2% Milk ', quantity: 1, unit: 'gallon', left: 0.5);
      final d = item(
        '2% milk',
        quantity: 1,
        unit: 'gallon',
        place: PantryPlace.freezer,
      );
      final rows = sameFoodTogether([a, b, c, d]);
      expect(
        [for (final r in rows) r.map((i) => i.id).toList()],
        [
          [a.id, c.id],
          [b.id],
          [d.id],
        ],
      );
      expect(leftTogetherText([a, c]), '1½ gallons');
      expect(leftTogetherText([a]), leftText(a));
    });

    test('amounts that can\'t be added are listed', () {
      expect(
        leftTogetherText([item('eggs', quantity: 6), item('eggs')]),
        '6 + some',
      );
      expect(
        leftTogetherText([
          item('cheese', quantity: 8, unit: 'oz'),
          item('cheese', quantity: 1, unit: 'lb'),
        ]),
        '8 oz + 1 lb',
      );
    });
  });
}
