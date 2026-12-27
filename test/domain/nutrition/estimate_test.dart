import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';

const lb = 453.592;

RecipeEstimate estimate(String ingredients, {int servings = 2}) {
  var i = 0;
  return estimateRecipe(
    ingredientDraftsFromText(ingredients, newId: () => '${i++}'),
    servings,
  );
}

void main() {
  final rice = foodById('rice')!;
  final beef = foodById('ground beef')!;

  test('totals per serving from each line\'s grams', () {
    final e = estimate('2 cups uncooked rice\n1 lb ground beef');
    final riceG = 2 * rice.gramsPerCup!;
    expect(e.servings, 2);
    expect(
      e.kcal,
      closeTo((rice.kcal * riceG + beef.kcal * lb) / 100 / 2, 0.01),
    );
    expect(
      e.protein,
      closeTo((rice.protein * riceG + beef.protein * lb) / 100 / 2, 0.01),
    );
    expect(e.fat, closeTo((rice.fat * riceG + beef.fat * lb) / 100 / 2, 0.01));
    expect(
      e.carbs,
      closeTo((rice.carbs * riceG + beef.carbs * lb) / 100 / 2, 0.01),
    );
    expect(
      e.cents,
      closeTo((rice.centsFor(riceG) + beef.centsFor(lb)) / 2, 0.01),
    );
    expect(e.notCounted, isEmpty);
    expect(e.isEmpty, isFalse);
  });

  test('a cost counts only what the recipe uses', () {
    final soy = foodById('soy sauce')!;
    final e = estimate('2 tbsp soy sauce', servings: 1);
    final grams = 2 * 14.7868 / 236.588 * soy.gramsPerCup!;
    expect(e.cents, closeTo(soy.centsFor(grams), 0.001));
    expect(e.cents, lessThan(soy.packageGrams! * soy.centsPerKg / 1000 / 5));
  });

  test('optional lines and lines with no amount are left out', () {
    final e = estimate(
      '1 lb ground beef\nsalt to taste\n1/4 cup parmesan (optional)\n'
      'oil for frying',
      servings: 1,
    );
    expect(e.lines, hasLength(1));
    expect(e.kcal, closeTo(beef.kcal * lb / 100, 0.01));
    expect(e.notCounted, isEmpty);
  });

  test('lines it can\'t use are listed once each, the rest still count', () {
    final e = estimate(
      '1 lb ground beef\n1 pinch fenugreek\n2 tsp fenugreek\n1 pork shoulder',
      servings: 1,
    );
    expect(e.notCounted, ['fenugreek', 'pork shoulder']);
    expect(e.kcal, closeTo(beef.kcal * lb / 100, 0.01));
  });

  test('nothing counted: empty', () {
    final e = estimate('1 pinch fenugreek\nsalt');
    expect(e.isEmpty, isTrue);
    expect(e.kcal, 0);
    expect(e.cents, 0);
  });

  test('a range counts as its middle', () {
    final garlic = foodById('garlic')!;
    final e = estimate('2-4 cloves garlic', servings: 1);
    expect(e.kcal, closeTo(garlic.kcal * 9 / 100, 0.001));
  });

  test('servings below one count as one', () {
    final e = estimate('1 lb ground beef', servings: 0);
    expect(e.servings, 1);
    expect(e.kcal, closeTo(beef.kcal * lb / 100, 0.01));
  });

  test('whether a guessed price is in the cost', () {
    expect(estimate('1 lb ground beef').priceIsEstimate, isFalse);
    expect(estimate('1 lb ground beef\n1 tsp cumin').priceIsEstimate, isTrue);
    // Water is free: its price being a guess doesn't matter.
    expect(estimate('1 lb ground beef\n1 cup water').priceIsEstimate, isFalse);
  });
}
