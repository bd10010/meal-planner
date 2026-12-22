import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/ingredients/ingredient_line_parser.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/grams.dart';
import 'package:meal_planner/domain/nutrition/ingredient_suggestions.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/nutrition/shopping_cost.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';

OwnFood bar({int? price, String? priceFor}) => OwnFood(
  id: 'b1',
  name: 'Kroger protein bar',
  per: parseFoodAmount('1 bar')!,
  kcal: 190,
  protein: 20,
  fat: 7,
  carbs: 22,
  priceCents: price,
  priceFor: priceFor == null ? null : parseFoodAmount(priceFor),
);

void main() {
  tearDown(() => useOwnFoods(const []));

  group('parseFoodAmount', () {
    test('a count of something', () {
      expect(parseFoodAmount('1 bar'), const FoodAmount(1, word: 'bar'));
      expect(parseFoodAmount('6 bars'), const FoodAmount(6, word: 'bars'));
      expect(parseFoodAmount('bar'), const FoodAmount(1, word: 'bar'));
      expect(parseFoodAmount('2'), const FoodAmount(2));
    });

    test('units, fractions and a weight beside them', () {
      expect(parseFoodAmount('100 g'), const FoodAmount(100, unit: 'g'));
      expect(parseFoodAmount('100g'), const FoodAmount(100, unit: 'g'));
      expect(
        parseFoodAmount('2 tbsp (32 g)'),
        const FoodAmount(2, unit: 'tbsp', grams: 32),
      );
      expect(parseFoodAmount('½ cup'), const FoodAmount(0.5, unit: 'cup'));
      expect(parseFoodAmount('1 1/2 cups'), const FoodAmount(1.5, unit: 'cup'));
      expect(parseFoodAmount('1 slice'), const FoodAmount(1, unit: 'slice'));
      expect(
        parseFoodAmount('1 bar (60 g)'),
        const FoodAmount(1, word: 'bar', grams: 60),
      );
      expect(parseFoodAmount('1 oz')!.unit, 'oz');
      expect(parseFoodAmount('8 fl oz')!.unit, 'floz');
    });

    test('nothing, or nothing of it', () {
      expect(parseFoodAmount(''), isNull);
      expect(parseFoodAmount('  '), isNull);
      expect(parseFoodAmount('0 g'), isNull);
    });

    test('text reads back the same', () {
      for (final t in ['2 tbsp (32 g)', '1 bar', '100 g', '6 bars']) {
        expect(parseFoodAmount(parseFoodAmount(t)!.text), parseFoodAmount(t));
      }
    });
  });

  group('OwnFood.toFood', () {
    test('per item: counts of it', () {
      useOwnFoods([bar().toFood()]);
      final m = measure(name: 'Kroger protein bars', quantity: 2)!;
      expect(m.kcal, closeTo(380, 0.01));
      expect(m.protein, closeTo(40, 0.01));
      expect(m.food.priced, isFalse);
      expect(m.cents, 0);
    });

    test('per volume with a weight: spoons and weights both work', () {
      final pb = OwnFood(
        id: 'p',
        name: 'my peanut butter',
        per: parseFoodAmount('2 tbsp (32 g)')!,
        kcal: 190,
        protein: 7,
        fat: 16,
        carbs: 8,
      );
      useOwnFoods([pb.toFood()]);
      expect(
        measure(name: 'my peanut butter', quantity: 1, unit: 'tbsp')!.kcal,
        closeTo(95, 0.5),
      );
      expect(
        measure(name: 'my peanut butter', quantity: 64, unit: 'g')!.kcal,
        closeTo(380, 0.5),
      );
      expect(
        measure(name: 'my peanut butter', quantity: 0.25, unit: 'cup')!.kcal,
        closeTo(380, 1),
      );
    });

    test('per weight: a volume of it is not counted', () {
      final rice = OwnFood(
        id: 'r',
        name: 'jasmine rice blend',
        per: parseFoodAmount('100 g')!,
        kcal: 360,
      );
      useOwnFoods([rice.toFood()]);
      expect(
        measure(name: 'jasmine rice blend', quantity: 200, unit: 'g')!.kcal,
        closeTo(720, 0.01),
      );
      expect(
        measure(name: 'jasmine rice blend', quantity: 1, unit: 'cup'),
        isNull,
      );
    });

    test('a price for a box of 6 is a package; for one, each', () {
      final box = bar(price: 599, priceFor: '6 bars');
      expect(box.priceProblem, isNull);
      useOwnFoods([box.toFood()]);
      final m = measure(name: 'kroger protein bar', quantity: 1)!;
      expect(m.cents, closeTo(99.8, 0.1));
      // The shopping list buys the whole box.
      expect(buyingCents(m.food, m.grams), closeTo(599, 0.01));
      final one = bar(price: 150).toFood();
      expect(one.buyEach, isTrue);
      expect(buyingCents(one, 200), closeTo(300, 0.01));
    });

    test('a price it cannot convert is not used, and says why', () {
      final b = bar(price: 400, priceFor: '1 lb');
      expect(b.priceGrams, isNull);
      expect(b.priceProblem, contains('add its weight'));
      expect(b.toFood().priced, isFalse);
      expect(bar(price: 400, priceFor: '1 box (360 g)').priceGrams, 360);
    });

    test('no price: not priced on the shopping list', () {
      final f = bar().toFood();
      expect(buyingCents(f, 100), isNull);
      // "kroger milk" is the table's milk until their own one is known.
      final milk = OwnFood(
        id: 'm',
        name: 'kroger milk',
        per: parseFoodAmount('1 cup')!,
        kcal: 120,
      );
      expect(typedItemCost('1 gallon kroger milk'), isNotNull);
      useOwnFoods([f, milk.toFood()]);
      expect(typedItemCost('1 kroger protein bar'), isNull);
      expect(typedItemCost('1 gallon kroger milk'), isNull);
    });
  });

  group('matching own foods', () {
    test('beat the table at the same length, not a longer phrase', () {
      final tortilla = OwnFood(
        id: 't',
        name: 'tortilla',
        per: parseFoodAmount('1 tortilla (45 g)')!,
        kcal: 140,
      );
      useOwnFoods([tortilla.toFood()]);
      expect(matchFood('2 tortillas')!.id, 'own:t');
      expect(matchFood('flour tortilla')!.id, isNot('own:t'));
      expect(foodById('own:t'), isNotNull);
      useOwnFoods(const []);
      expect(foodById('own:t'), isNull);
      expect(matchFood('tortilla')!.id, isNot('own:t'));
    });

    test('a recipe counts them', () {
      useOwnFoods([bar().toFood()]);
      final lines = ingredientDraftsFromText(
        '2 Kroger protein bars\n1 cup milk',
        newId: () => 'x',
      );
      final e = estimateRecipe(lines, 2);
      expect(e.notCounted, isEmpty);
      expect(e.kcal, greaterThan(190));
    });
    test('no calories typed in (D-241): its line counts toward the cost, '
        'never as 0 toward nutrition', () {
      final cookies = OwnFood(
        id: 'c',
        name: 'Grandma cookies',
        per: parseFoodAmount('1 cookie')!,
        priceCents: 600,
        priceFor: parseFoodAmount('12 cookies'),
      );
      expect(cookies.hasNumbers, isFalse);
      useOwnFoods([cookies.toFood()]);
      final alone = estimateRecipe(
        ingredientDraftsFromText('2 Grandma cookies', newId: () => 'x'),
        1,
      );
      // Nothing to count: no numbers at all, not 0 kcal.
      expect(alone.isEmpty, isTrue);
      expect(alone.notCounted, ['Grandma cookies']);
      expect(alone.cents, closeTo(100, 0.01));
      final withMilk = estimateRecipe(
        ingredientDraftsFromText(
          '2 Grandma cookies\n1 cup milk',
          newId: () => 'x',
        ),
        1,
      );
      expect(withMilk.isEmpty, isFalse);
      expect(withMilk.notCounted, ['Grandma cookies']);
      expect(
        withMilk.kcal,
        closeTo(
          estimateRecipe(
            ingredientDraftsFromText('1 cup milk', newId: () => 'x'),
            1,
          ).kcal,
          0.01,
        ),
      );
    });

    test("no calories, but the table knows the name: the table's numbers "
        'count, with its own price (D-241)', () {
      final banana = OwnFood(
        id: 'b',
        name: 'banana',
        per: parseFoodAmount('1 medium')!,
        priceCents: 25,
      );
      useOwnFoods(const []);
      final table = estimateRecipe(
        ingredientDraftsFromText('1 banana', newId: () => 'x'),
        1,
      );
      useOwnFoods([banana.toFood()]);
      final own = estimateRecipe(
        ingredientDraftsFromText('1 banana', newId: () => 'x'),
        1,
      );
      expect(own.lines.single.measured!.food.id, 'own:b');
      expect(own.notCounted, isEmpty);
      // The table's banana per gram, at the own food's weight of one (none
      // typed: [ownCountGrams]; its own measures win, D-130).
      final perGram = table.kcal / table.lines.single.measured!.grams;
      expect(own.kcal, closeTo(perGram * ownCountGrams, 0.5));
      expect(own.cents, closeTo(25, 0.01));
    });
  });

  group('suggestIngredients', () {
    test('own first, then recipe names, then the table; word starts', () {
      useOwnFoods([bar().toFood()]);
      final s = suggestIngredients('protein', used: ['protein powder']);
      // "protein powder" starts with what's typed; the own bar has it as a
      // later word, ahead of the table's that don't start with it either.
      expect(s.first.name, 'protein powder');
      expect(s[1].name, 'Kroger protein bar');
      expect(s[1].own, isTrue);
      final bars = suggestIngredients('bar', used: ['barley']);
      expect(bars.first.name, 'barley');
      expect(bars[1].own, isTrue);
      expect(
        suggestIngredients('chick th').map((s) => s.name),
        contains('chicken thigh'),
      );
    });

    test('names that start with what is typed come first; one per name', () {
      final s = suggestIngredients(
        'rice',
        used: ['brown rice', 'rice', 'Rice'],
      );
      expect(s.first.name, 'rice');
      expect(s.where((x) => x.name.toLowerCase() == 'rice'), hasLength(1));
      expect(s.first.food, isNotNull);
    });

    test('nothing typed: own and used only', () {
      final s = suggestIngredients('', used: ['eggs']);
      expect(s.map((x) => x.name), ['eggs']);
      expect(suggestIngredients('zzzz'), isEmpty);
    });
  });

  test('ingredientLineText reads back as the same parts', () {
    final text = ingredientLineText(
      amount: '1½ cups',
      name: 'flour',
      note: 'sifted',
      optional: true,
    );
    expect(text, '1½ cups flour, sifted (optional)');
    final line = parseIngredientLine(text)! as IngredientLine;
    expect(line.quantity, 1.5);
    expect(line.unit, 'cup');
    expect(line.name, 'flour');
    expect(line.note, 'sifted');
    expect(line.optional, isTrue);
    expect(ingredientLineText(amount: '', name: 'salt'), 'salt');
  });
}
