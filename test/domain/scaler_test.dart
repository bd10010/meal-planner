import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/format/durations.dart';
import 'package:meal_planner/domain/ingredients/scaler.dart';
import 'package:meal_planner/domain/ingredients/units.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

void main() {
  group('formatQuantity', () {
    test('kitchen fractions', () {
      expect(formatQuantity(0.5), '½');
      expect(formatQuantity(1.5), '1½');
      expect(formatQuantity(1 / 3), '⅓');
      expect(formatQuantity(0.66), '⅔');
      expect(formatQuantity(2.25), '2¼');
      expect(formatQuantity(0.125), '⅛');
      expect(formatQuantity(3), '3');
      expect(formatQuantity(2.98), '3');
      expect(formatQuantity(2.02), '2');
    });

    test('decimals when no fraction fits', () {
      expect(formatQuantity(0.2), '0.2');
      expect(formatQuantity(1.45), '1.45');
    });

    test('metric amounts are rounded decimals', () {
      expect(formatQuantity(337.5, metric: true), '338');
      expect(formatQuantity(12.25, metric: true), '12.3');
      expect(formatQuantity(1.25, metric: true), '1.25');
      expect(formatQuantity(2.0, metric: true), '2');
    });
  });

  group('formatAmount / formatIngredient', () {
    test('unit labels follow the amount', () {
      expect(formatAmount(quantity: 1, unitKey: 'cup'), '1 cup');
      expect(formatAmount(quantity: 2, unitKey: 'cup'), '2 cups');
      expect(formatAmount(quantity: 0.5, unitKey: 'cup'), '½ cup');
      expect(formatAmount(quantity: 2, unitKey: 'tbsp'), '2 tbsp');
      expect(formatAmount(quantity: 1, unitKey: 'clove'), '1 clove');
    });

    test('ranges', () {
      expect(
        formatAmount(quantity: 2, quantityMax: 3, unitKey: 'clove'),
        '2–3 cloves',
      );
    });

    test('scaling', () {
      // A 4-serving recipe made for 6.
      final f = scaleFactor(4, 6);
      expect(formatAmount(quantity: 1, unitKey: 'cup', factor: f), '1½ cups');
      expect(formatAmount(quantity: 250, unitKey: 'g', factor: f), '375 g');
      expect(formatAmount(quantity: 2, unitKey: null, factor: f), '3');
    });

    test('no quantity: just the name', () {
      expect(formatIngredient(name: 'salt'), 'salt');
      expect(
        formatIngredient(name: 'flour', quantity: 2, unitKey: 'cup'),
        '2 cups flour',
      );
    });

    test('scaleFactor with a bad base is 1', () {
      expect(scaleFactor(0, 4), 1);
    });
  });

  group('units', () {
    test('conversions within a dimension', () {
      final tsp = unitByKey('tsp')!, tbsp = unitByKey('tbsp')!;
      final cup = unitByKey('cup')!, g = unitByKey('g')!, kg = unitByKey('kg')!;
      expect(convert(3, tsp, tbsp), closeTo(1, 0.001));
      expect(convert(16, tbsp, cup), closeTo(1, 0.001));
      expect(convert(1500, g, kg), closeTo(1.5, 0.0001));
      expect(convert(1, cup, g), isNull);
      expect(convert(1, unitByKey('can')!, unitByKey('jar')!), isNull);
    });

    test('every alias points to one unit, and keys are unique', () {
      final keys = units.map((u) => u.key).toList();
      expect(keys.toSet().length, keys.length);
      final aliases = [for (final u in units) ...u.aliases];
      expect(aliases.toSet().length, aliases.length);
    });
  });

  group('times', () {
    test('formatMinutes', () {
      expect(formatMinutes(45), '45 min');
      expect(formatMinutes(60), '1 h');
      expect(formatMinutes(75), '1 h 15 min');
      expect(formatMinutes(12 * 60), '12 h');
      expect(formatMinutes(3 * 24 * 60), '3 days');
    });

    test('formatSeconds', () {
      expect(formatSeconds(45), '45 s');
      expect(formatSeconds(300), '5 min');
      expect(formatSeconds(750), '12 min 30 s');
    });

    test('effectiveTotalMinutes', () {
      expect(effectiveTotalMinutes(90, 10, 20), 90);
      expect(effectiveTotalMinutes(null, 10, 20), 30);
      expect(effectiveTotalMinutes(null, 10, null), 10);
      expect(effectiveTotalMinutes(null, null, null), isNull);
    });

    test('wayTotalMinutes: a variant\'s own times win, the rest comes from '
        'the recipe', () {
      // No variant: the recipe's own time.
      expect(wayTotalMinutes(prep: 20, cook: 35), 55);
      expect(wayTotalMinutes(total: 60, prep: 20, cook: 35), 60);
      // A variant with its own cook time: the recipe's prep, not its total.
      expect(
        wayTotalMinutes(total: 60, prep: 20, cook: 35, variantCook: 10),
        30,
      );
      expect(wayTotalMinutes(total: 60, variantTotal: 25), 25);
      // A variant with no times of its own is the recipe's way.
      expect(wayTotalMinutes(total: 60, prep: 20, cook: 35), 60);
      expect(wayTotalMinutes(), isNull);
    });
  });
}
