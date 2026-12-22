import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/nutrition/shown_nutrition.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

/// Which numbers a recipe shows: its own, else the estimate (D-085).
void main() {
  var n = 0;
  RecipeEstimate estimate(String lines) =>
      estimateRecipe(ingredientDraftsFromText(lines, newId: () => '${n++}'), 4);
  final e = estimate('1 lb chicken breast\n1 cup rice');

  test('no numbers of its own: the estimate, and no source', () {
    final s = ShownNutrition(
      own: const ServingNutrition(),
      source: NutritionSource.site,
      estimate: e,
    );
    expect(s.source, isNull);
    expect(s.kcal, e.kcal);
    expect(s.carbs, e.carbs);
    expect(s.estimatedNames, isEmpty);
  });

  test("its own numbers win; the estimate fills in the rest", () {
    final s = ShownNutrition(
      own: const ServingNutrition(kcal: 380, protein: 33),
      source: NutritionSource.site,
      estimate: e,
    );
    expect(s.kcal, 380);
    expect(s.protein, 33);
    expect(s.fat, e.fat);
    expect(s.carbs, e.carbs);
    expect(s.estimatedNames, ['fat', 'carbs']);
    expect(andList(s.estimatedNames), 'fat and carbs');
  });

  test('nothing to fill in with: those stay unknown', () {
    final s = ShownNutrition(
      own: const ServingNutrition(kcal: 380),
      source: null,
      estimate: estimate('1 pinch fenugreek'),
    );
    expect(s.source, NutritionSource.manual);
    expect(s.kcal, 380);
    expect(s.protein, isNull);
    expect(s.estimatedNames, isEmpty);
    expect(s.isEmpty, isFalse);
    expect(
      ShownNutrition(
        own: const ServingNutrition(),
        estimate: estimate(''),
      ).isEmpty,
      isTrue,
    );
  });

  test('andList', () {
    expect(andList([]), '');
    expect(andList(['carbs']), 'carbs');
    expect(andList(['protein', 'fat', 'carbs']), 'protein, fat and carbs');
  });
}
