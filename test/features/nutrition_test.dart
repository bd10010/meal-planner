import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/nutrition/display.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/features/recipe/nutrition_parts.dart';

import '../helpers.dart';

/// The recipe page's estimate (1h step 3, D-080, D-082).
void main() {
  const lines =
      '1 lb chicken breast\n1 cup rice\n1 pinch saffron\nsalt to taste';

  RecipeEstimate expected() =>
      estimateRecipe(ingredientDraftsFromText(lines, newId: newId), 4);

  Finder inSheet(String text) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

  Future<void> open(WidgetTester tester, String title) async {
    await openLibrary(tester);
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('the page shows calories, macros, cost and what was missed', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Chicken and rice', ingredients: lines);
    await open(tester, 'Chicken and rice');

    final e = expected();
    expect(e.notCounted, ['saffron']);
    expect(find.text('Calories'), findsOneWidget);
    expect(find.text(kcalNumber(e.kcal)), findsOneWidget);
    expect(gramsText(e.protein), isNot(gramsText(e.fat)));
    expect(find.text(gramsText(e.protein)), findsOneWidget);
    expect(find.text(gramsText(e.fat)), findsOneWidget);
    expect(find.text('Per serving'), findsOneWidget);
    expect(find.text(approxMoney(e.cents)), findsOneWidget);
    expect(
      find.text('Estimated per serving · Not counted: saffron'),
      findsOneWidget,
    );
  });

  testWidgets(
    'a tap shows each ingredient\'s share, and what wasn\'t counted',
    (tester) async {
      final db = await pumpApp(tester);
      await addRecipe(db, 'Chicken and rice', ingredients: lines);
      await open(tester, 'Chicken and rice');

      await tester.tap(find.text('Calories'));
      await tester.pumpAndSettle();
      expect(find.text('Per serving, estimated'), findsOneWidget);
      expect(
        find.text('One of 4 servings. Each ingredient\'s share:'),
        findsOneWidget,
      );
      expect(inSheet('chicken breast, 454 g in all'), findsOneWidget);
      expect(inSheet('rice, 185 g in all'), findsOneWidget);
      expect(inSheet('Not counted'), findsOneWidget);
      expect(inSheet('1 pinch saffron'), findsOneWidget);
      // No amount: counts as nothing, and isn't listed.
      expect(inSheet('salt to taste'), findsNothing);

      // The sheet clears the 3-button bar (L-012).
      final sheetBottom = tester.getBottomLeft(find.byType(BottomSheet)).dy;
      expect(sheetBottom, lessThanOrEqualTo(832));
    },
  );

  testWidgets('a cost typed in wins over the estimate', (tester) async {
    final db = await pumpApp(tester);
    await RecipeRepository(db).saveRecipe(
      RecipeDraft(
        title: 'Priced',
        servings: 4,
        costPerServingCents: 250,
        ingredients: ingredientDraftsFromText(lines, newId: newId),
      ),
    );
    await open(tester, 'Priced');
    expect(find.text(r'$2.50'), findsOneWidget);
    expect(find.text(approxMoney(expected().cents)), findsNothing);

    await tester.tap(find.text('Calories'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(r'$2.50 a serving (yours); estimated ≈'),
      findsOneWidget,
    );
  });

  testWidgets('no ingredients: no numbers; none counted: says so', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Empty');
    await addRecipe(db, 'Odd', ingredients: '2 pinches saffron');
    await open(tester, 'Empty');
    expect(find.text('Calories'), findsNothing);
    expect(find.textContaining('Estimated'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Odd'));
    await tester.pumpAndSettle();
    expect(find.text('Calories'), findsNothing);
    expect(
      find.text('No estimate: no ingredient could be counted'),
      findsOneWidget,
    );
  });

  testWidgets('editing an ingredient changes the numbers', (tester) async {
    final db = await pumpApp(tester);
    final id = await addRecipe(db, 'Chicken and rice', ingredients: lines);
    await open(tester, 'Chicken and rice');
    final before = expected();
    expect(find.text(kcalNumber(before.kcal)), findsOneWidget);

    const more = '2 lb chicken breast\n1 cup rice\n1 pinch saffron';
    await RecipeRepository(db).saveRecipe(
      RecipeDraft(
        id: id,
        title: 'Chicken and rice',
        servings: 4,
        ingredients: ingredientDraftsFromText(more, newId: newId),
      ),
    );
    await tester.pumpAndSettle();
    final after = estimateRecipe(
      ingredientDraftsFromText(more, newId: newId),
      4,
    );
    expect(find.text(kcalNumber(after.kcal)), findsOneWidget);
  });
}
