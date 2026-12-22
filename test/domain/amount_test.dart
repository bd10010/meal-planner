import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/log/amount.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';

OwnFood food(String name, String per) =>
    OwnFood(id: 'x', name: name, per: parseFoodAmount(per)!, kcal: 100);

ServingMeasure measure(String name, String per) {
  final f = food(name, per);
  return ServingMeasure.of(f, table: tableFoodNamed(f.name));
}

void main() {
  group('a serving\'s weight (D-260)', () {
    test('from the label beside the amount', () {
      final m = measure('Chips', '1 bag (454 g)');
      expect(m.grams, 454);
      expect(m.countLabel, 'bags');
    });

    test('from a weight unit', () {
      expect(measure('Almonds', '1 oz').grams, closeTo(28.35, 0.01));
      expect(measure('Rice', '100 g').grams, 100);
    });

    test(
      "a count with no weight borrows the table food's of the same name",
      () {
        final m = measure('Banana', '1 medium');
        expect(m.grams, isNotNull);
        expect(m.grams, greaterThan(80));
        expect(m.countLabel, 'medium');
      },
    );

    test('no weight when nothing tells it: never the 100 g guess', () {
      final m = measure('Kroger protein bar', '1 bar');
      expect(m.grams, isNull);
      expect(m.weighable, isFalse);
      expect(m.servingsOfGrams(50), isNull);
    });

    test("a plain count with no word counts the food's name", () {
      expect(measure('Granola bar thing', '1').countLabel, 'Granola bar thing');
    });
  });

  group('amounts in the item\'s own words', () {
    test('a fraction, a unit\'s plural, and the weight beside it', () {
      final m = measure('Chips', '1 bag (454 g)');
      expect(amountText(1, m), '1 bag (454 g)');
      expect(amountText(0.5, m), '½ bag (227 g)');
      expect(amountText(2, m), '2 bags (908 g)');
    });

    test('a serving of several: "2 slices" eaten 1½ times is 3 slices', () {
      final m = measure('Bread', '2 slices (60 g)');
      expect(amountText(1.5, m), '3 slices (90 g)');
      expect(m.countOf(1.5), 3);
      expect(m.servingsOfCount(1), 0.5);
    });

    test('grams aren\'t written twice', () {
      expect(amountText(1.5, measure('Rice', '100 g')), '150 g');
    });

    test('a word or a name says more than one above 1; a size never', () {
      expect(
        amountText(2, measure('Banana', '1 banana (118 g)')),
        '2 bananas (236 g)',
      );
      expect(measure('Banana', '1').countText(2), '2 Bananas');
      expect(measure('Banana', '1').countText(0.5), '½ Banana');
      expect(measure('Kroger protein bar', '1 bar').countText(3), '3 bars');
      expect(measure('Banana', '1 medium').countText(2), '2 medium');
      expect(measure('Peach', '1').countText(2), '2 Peaches');
      expect(measure('Chips', '1').countText(2), '2 Chips');
      expect(pluralWord('berry', 2), 'berries');
      expect(pluralWord('box', 1), 'box');
    });

    test('a recipe: servings', () {
      expect(amountText(0.75, null), '¾ serving');
      expect(amountText(2, null), '2 servings');
    });
  });

  test('a weight read back into servings', () {
    final m = measure('Chips', '1 bag (28 g)');
    expect(m.servingsOfGrams(14), 0.5);
    expect(m.servingsOfGrams(42), 1.5);
  });

  test('numbers typed in a box', () {
    expect(readAmount('1.5'), 1.5);
    expect(readAmount('1,5'), 1.5);
    expect(readAmount('.75'), 0.75);
    expect(readAmount(' 2 '), 2);
    expect(readAmount('½'), 0.5);
    expect(readAmount('1½'), 1.5);
    expect(readAmount('3/4'), 0.75);
    expect(readAmount('1 1/2'), 1.5);
    expect(readAmount(''), isNull);
    expect(readAmount('0'), isNull);
    expect(readAmount('abc'), isNull);
    expect(readAmount('1/0'), isNull);
    expect(boxText(1.5), '1.5');
    expect(boxText(2), '2');
    expect(boxText(0.333333), '0.33');
  });
}
