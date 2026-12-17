import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/nutrition/display.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/nutrition/shopping_cost.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/features/common/money.dart';

import '../helpers.dart';

/// Protein and cost on the Library's tiles, and the shopping list's total
/// (1h step 5, D-086).
void main() {
  group('Library tiles', () {
    const lines = '1 lb chicken breast\n1 cup rice\nsalt to taste';

    testWidgets('show protein and cost per serving', (tester) async {
      final db = await pumpApp(tester);
      await addRecipe(db, 'Chicken and rice', ingredients: lines);
      await RecipeRepository(db).saveRecipe(
        RecipeDraft(
          title: 'Typed cost',
          costPerServingCents: 250,
          nutrition: const ServingNutrition(protein: 30),
          ingredients: ingredientDraftsFromText(lines, newId: newId),
        ),
      );
      await addRecipe(db, 'No ingredients');
      await openLibrary(tester);

      final e = estimateRecipe(
        ingredientDraftsFromText(lines, newId: newId),
        4,
      );
      final estimated =
          '${gramsText(e.protein)} protein · ${approxMoney(e.cents)}';
      expect(find.text(estimated), findsOneWidget);
      // Typed numbers win, and a typed cost isn't approximate.
      expect(find.text('30 g protein · \$2.50'), findsOneWidget);
      // Nothing for a recipe with no ingredients: the tile has its title
      // and no protein line.
      final tile = find.ancestor(
        of: find.text('No ingredients'),
        matching: find.byType(InkWell),
      );
      expect(
        find.descendant(
          of: tile.first,
          matching: find.textContaining('protein'),
        ),
        findsNothing,
      );
    });
  });

  group('the shopping list total', () {
    // Tuesday 15 December 2026, noon; the period Mon 14 – Sun 20.
    final clock = clockProvider.overrideWithValue(
      () => DateTime(2026, 12, 15, 12),
    );
    final sunday = Day(2026, 12, 20);

    Finder row(String name) => find
        .ancestor(of: find.text(name), matching: find.byType(ListTile))
        .first;

    Future<void> tick(WidgetTester tester, String name) async {
      final box = find.descendant(
        of: row(name),
        matching: find.byType(Checkbox),
      );
      await tester.ensureVisible(box);
      await tester.pumpAndSettle();
      await tester.tap(box);
      await tester.pumpAndSettle();
    }

    testWidgets('what is left costs, and what it could not price', (
      tester,
    ) async {
      final db = await pumpApp(tester, overrides: [clock]);
      await PeriodRepository(
        db,
        PlanRepository(db),
      ).addPeriod(Day(2026, 12, 14), sunday);
      final beef = await addRecipe(
        db,
        'Burgers',
        ingredients: '2 lb ground beef',
      );
      await PlanRepository(db, now: () => DateTime(2026, 12, 13, 18)).addMeal(
        day: Day(2026, 12, 17),
        slot: MealSlot.dinner,
        recipeId: beef,
        servings: 4,
        people: 1,
      );
      final shopping = ShoppingRepository(db);
      await shopping.addItem(sunday, '2 lemons');
      await shopping.addItem(sunday, 'paper towels');
      await tester.tap(navTab('Shopping'));
      await tester.pumpAndSettle();

      final beefCents = buyingCents(foodById('ground beef')!, 2 * 453.592)!;
      final lemonCents = typedItemCost('2 lemons')!.cents;
      expect(
        find.text(
          '${approxTotal(beefCents + lemonCents)} in all · 1 item not priced',
        ),
        findsOneWidget,
      );

      await tick(tester, 'Ground beef');
      expect(
        find.text(
          "${approxTotal(lemonCents)} for what's left · 1 item not priced",
        ),
        findsOneWidget,
      );

      // Only what can't be priced is left: no cost line.
      await tick(tester, '2 lemons');
      expect(find.textContaining('not priced'), findsNothing);
      expect(find.textContaining('≈'), findsNothing);

      await tick(tester, 'Paper towels');
      expect(find.textContaining('all ticked'), findsOneWidget);
      expect(find.textContaining('≈'), findsNothing);
    });
  });
}
