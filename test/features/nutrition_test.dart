import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/nutrition/display.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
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

  // Step 4: the recipe's own numbers, from its site or typed in (D-085).

  Future<String> addWithOwn(
    AppDatabase db,
    ServingNutrition own, {
    NutritionSource source = NutritionSource.site,
    String ingredients = lines,
  }) => RecipeRepository(db).saveRecipe(
    RecipeDraft(
      title: 'Chili',
      servings: 4,
      nutrition: own,
      nutritionSource: source,
      ingredients: ingredientDraftsFromText(ingredients, newId: newId),
    ),
  );

  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await scrollTo(tester, fieldLabelled('Carbs'));
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
  }

  Future<Recipe> stored(AppDatabase db) => (db.select(
    db.recipes,
  )..where((r) => r.title.equals('Chili'))).getSingle();

  String hintOf(WidgetTester tester, String label) =>
      tester.widget<TextField>(fieldLabelled(label)).decoration!.hintText ?? '';

  testWidgets("the site's numbers show as they are, the estimate fills in "
      'the rest', (tester) async {
    final db = await pumpApp(tester);
    await addWithOwn(db, const ServingNutrition(kcal: 146, protein: 33.4));
    await open(tester, 'Chili');

    final e = expected();
    // Whole, as the site gives them: not rounded to 10 like the estimate.
    expect(find.text('146'), findsOneWidget);
    expect(find.text('33 g'), findsOneWidget);
    expect(find.text(gramsText(e.fat)), findsOneWidget);
    expect(
      find.text('From the site, per serving · Fat and carbs estimated'),
      findsOneWidget,
    );

    await tester.tap(find.text('Calories'));
    await tester.pumpAndSettle();
    expect(inSheet('Per serving'), findsOneWidget);
    expect(
      inSheet(
        "From the recipe's site. Fat and carbs: the app's estimate. "
        'Edit the recipe to change them.',
      ),
      findsOneWidget,
    );
    // The estimate stays there to compare.
    expect(inSheet("The app's estimate"), findsOneWidget);
    expect(inSheet('chicken breast, 454 g in all'), findsOneWidget);
    expect(inSheet('1 pinch saffron'), findsOneWidget);
  });

  testWidgets('numbers of its own show with no ingredients at all', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addWithOwn(
      db,
      const ServingNutrition(kcal: 500, protein: 20, fat: 10, carbs: 60),
      source: NutritionSource.manual,
      ingredients: '',
    );
    await open(tester, 'Chili');
    expect(find.text('500'), findsOneWidget);
    expect(find.text('Your numbers, per serving'), findsOneWidget);

    await tester.tap(find.text('Calories'));
    await tester.pumpAndSettle();
    expect(
      inSheet('Typed in by you. Edit the recipe to change them.'),
      findsOneWidget,
    );
    expect(inSheet("The app's estimate"), findsNothing);
  });

  testWidgets("the editor keeps the site's exact numbers until they're "
      'changed; then they are yours', (tester) async {
    final db = await pumpApp(tester);
    await addWithOwn(
      db,
      const ServingNutrition(kcal: 380, protein: 33, fat: 16.08, carbs: 21.09),
    );
    await open(tester, 'Chili');
    await openEditor(tester);
    expect(find.text('16'), findsOneWidget); // fat, shown whole
    expect(
      find.textContaining('These came with the recipe from its site'),
      findsOneWidget,
    );

    // Saved untouched: still the site's, to the hundredth.
    await save(tester);
    var r = await stored(db);
    expect(r.fatGramsPerServing, 16.08);
    expect(r.nutritionSource, NutritionSource.site);

    // One box changed: all four are the owner's now.
    await openEditor(tester);
    await tester.enterText(fieldLabelled('Calories'), '420');
    await save(tester);
    r = await stored(db);
    expect(r.caloriesPerServing, 420);
    expect(r.fatGramsPerServing, 16);
    expect(r.nutritionSource, NutritionSource.manual);
    expect(find.text('Your numbers, per serving'), findsOneWidget);

    // All emptied: back to the estimate.
    await openEditor(tester);
    for (final label in ['Calories', 'Protein', 'Fat', 'Carbs']) {
      await tester.enterText(fieldLabelled(label), '');
    }
    await save(tester);
    r = await stored(db);
    expect(r.caloriesPerServing, isNull);
    expect(r.nutritionSource, isNull);
    expect(
      find.text('Estimated per serving · Not counted: saffron'),
      findsOneWidget,
    );
  });

  testWidgets('empty boxes show the estimate in grey, following the '
      'ingredients as they are typed', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Chili', ingredients: lines);
    await open(tester, 'Chili');
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    // Folded away while the recipe has no numbers of its own.
    await scrollTo(tester, find.text('Nutrition and cost'));
    await tester.tap(find.text('Nutrition and cost'));
    await tester.pumpAndSettle();
    await scrollTo(tester, fieldLabelled('Carbs'));

    final e = expected();
    expect(hintOf(tester, 'Calories'), '≈ ${kcalNumber(e.kcal)}');
    expect(hintOf(tester, 'Protein'), '≈ ${roundGrams(e.protein)}');
    expect(
      hintOf(tester, 'Cost per serving'),
      '≈ ${(roundCents(e.cents) / 100).toStringAsFixed(2)}',
    );

    const more = '2 lb chicken breast\n1 cup rice';
    final ingredients = fieldWithHint('One per line');
    await tester.scrollUntilVisible(
      ingredients,
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(ingredients, more);
    await tester.pumpAndSettle();
    await scrollTo(tester, fieldLabelled('Carbs'));
    final after = estimateRecipe(
      ingredientDraftsFromText(more, newId: newId),
      4,
    );
    expect(hintOf(tester, 'Calories'), '≈ ${kcalNumber(after.kcal)}');

    // Nothing typed in the boxes: saving keeps the estimate.
    await save(tester);
    expect((await stored(db)).nutritionSource, isNull);
  });
}
