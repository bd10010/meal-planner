import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/food.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/food_table.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/nutrition/usual_serving.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';

/// The app's foods as simple foods, for the Plan tab's "+" (D-445).
void main() {
  tearDown(() {
    useOwnFoods(const []);
    usePrices(const {});
  });

  Food table(String id) => builtInFood(id)!;

  test('usual servings are in the words people use', () {
    expect(
      {
        for (final id in const [
          'butter',
          'egg',
          'apple',
          'bread',
          'whole milk',
          'cola',
          'olive oil',
          'peanut butter',
          'cooked rice',
          'almonds',
          'cheddar',
          'cheese pizza',
          'coffee',
        ])
          id: usualServing(table(id)).text,
      },
      {
        'butter': '1 tbsp (14 g)',
        'egg': '1 large (50 g)',
        'apple': '1 medium (182 g)',
        'bread': '1 slice (29 g)',
        'whole milk': '1 cup (244 g)',
        'cola': '1 can (370 g)',
        'olive oil': '1 tbsp (14 g)',
        'peanut butter': '2 tbsp (32 g)',
        'cooked rice': '1 cup (158 g)',
        'almonds': '1 oz (28 g)',
        'cheddar': '1 slice (21 g)',
        'cheese pizza': '1 slice (100 g)',
        'coffee': '1 cup (237 g)',
      },
    );
  });

  test('every food of the table has a serving that reads back as saved, and '
      'is no more than a meal', () {
    for (final f in foodTable) {
      final food = simpleFoodOf(f, name: f.id);
      expect(parseFoodAmount(food.per.text), food.per, reason: f.id);
      expect(food.per.grams, inInclusiveRange(0.1, 620), reason: f.id);
      expect(food.kcal, inInclusiveRange(0, 700), reason: f.id);
      expect(food.meals, isEmpty);
    }
  });

  test('a recipe counts and costs the same with the simple food saved, and '
      'receipts still move its price', () {
    const lines =
        '2 tbsp butter\n1 lb chicken wings\n1 can green beans\n'
        '3 bananas\n1 cup rice';
    RecipeEstimate estimate() =>
        estimateRecipe(ingredientDraftsFromText(lines, newId: () => 'x'), 1);
    void same(RecipeEstimate a, RecipeEstimate b) {
      expect(a.notCounted, isEmpty);
      expect(a.kcal, closeTo(b.kcal, b.kcal * 0.01));
      expect(a.cents, closeTo(b.cents, b.cents * 0.01));
    }

    void save() => useOwnFoods([
      for (final id in const [
        'butter',
        'chicken wing',
        'green beans',
        'banana',
        'rice',
      ])
        simpleFoodOf(table(id), name: id).toFood(),
    ]);
    final before = estimate();
    save();
    same(estimate(), before);

    useOwnFoods(const []);
    usePrices({'butter': table('butter').centsPerKg * 2});
    final dearer = estimate();
    expect(dearer.cents, greaterThan(before.cents));
    save();
    same(estimate(), dearer);
  });

  group('findBuiltIn', () {
    List<String> names(String q, {Set<String> have = const {}}) => [
      for (final h in findBuiltIn(q, have: have)) h.name,
    ];

    test('the food typed comes first, then what starts with it', () {
      expect(names('butter').first, 'Butter');
      expect(names('eggs').first, 'Egg');
      expect(names('apples'), contains('Apple'));
      expect(names('rice').take(2), ['Rice', 'Cooked rice']);
      expect(names('milk').take(2), ['Milk', 'Milkshake']);
      expect(names(''), isEmpty);
      expect(names('zzz'), isEmpty);
    });

    test('found by another name, it goes by that name', () {
      expect(names('salted butter').first, 'Salted butter');
      expect(names('tilapia'), ['Tilapia']);
      expect(findBuiltIn('tilapia').single.food.id, 'white fish');
    });

    test('not one that is a simple food already', () {
      expect(names('banana'), contains('Banana'));
      expect(
        names('banana', have: {sameNameKey('Bananas')}),
        isNot(contains('Banana')),
      );
    });
  });
}
