import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/features/common/screen_awake.dart';

import '../helpers.dart';

Future<void> openRecipe(WidgetTester tester, String title) async {
  await openLibrary(tester);
  await tester.tap(
    find.descendant(of: find.byType(GridView), matching: find.text(title)),
  );
  await tester.pumpAndSettle();
}

/// Cook mode is in the recipe page's ⋮ menu; there's no Cook button
/// (D-024).
Future<void> openCookMode(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Show menu'));
  await tester.pumpAndSettle();
  await tapButton(tester, 'Cook mode');
}

Future<void> tapButton(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  // Wakelock is a plugin, which widget tests don't have; cook mode must
  // still work without it.
  testWidgets('walks through the ingredients and steps at the chosen '
      'servings', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(
      db,
      'Bread',
      ingredients: '1 cup flour',
      steps: ['Mix.', 'Bake.'],
      servings: 2,
    );
    await openRecipe(tester, 'Bread');
    await tester.tap(find.byTooltip('More servings'));
    await tester.pumpAndSettle();
    expect(find.text('Cook'), findsNothing);
    await openCookMode(tester);

    expect(find.text('Ingredients for 3'), findsOneWidget);
    expect(richText('1½ cups flour'), findsOneWidget);
    await tapButton(tester, 'Start');
    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(find.text('Mix.'), findsOneWidget);
    await tapButton(tester, 'Next');
    expect(find.text('Step 2 of 2'), findsOneWidget);
    await tapButton(tester, 'Back');
    expect(find.text('Step 1 of 2'), findsOneWidget);
    await tapButton(tester, 'Next');
    await tapButton(tester, 'Done');

    // Back on the recipe page, which kept the servings.
    expect(find.text('3 servings'), findsOneWidget);
  });

  testWidgets('cooks the chosen cooking method\'s steps', (tester) async {
    final db = await pumpApp(tester);
    final oven = newId(), airFryer = newId();
    await RecipeRepository(db).saveRecipe(
      RecipeDraft(
        title: 'Potatoes',
        ingredients: ingredientDraftsFromText('4 potatoes', newId: newId),
        variants: [
          VariantDraft(id: oven, name: 'Oven'),
          VariantDraft(id: airFryer, name: 'Air fryer'),
        ],
        steps: [
          StepDraft(id: newId(), text: 'Cut the potatoes.'),
          StepDraft(id: newId(), text: 'Roast in the oven.', variantId: oven),
          StepDraft(id: newId(), text: 'Air fry.', variantId: airFryer),
        ],
      ),
    );
    await openRecipe(tester, 'Potatoes');

    // The first method is chosen at first.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(find.text('Roast in the oven.'), findsOneWidget);
    expect(find.text('Air fry.'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Air fryer'));
    await tester.pumpAndSettle();
    expect(find.text('Air fry.'), findsOneWidget);
    expect(find.text('Roast in the oven.'), findsNothing);

    await openCookMode(tester);
    await tapButton(tester, 'Start');
    expect(find.text('Step 1 of 2'), findsOneWidget);
    await tapButton(tester, 'Next');
    expect(find.text('Air fry.'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('the screen stays on while a recipe is open (D-024)', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Soup', steps: ['Heat.']);
    expect(ScreenAwake.holders, 0);

    await openRecipe(tester, 'Soup');
    expect(ScreenAwake.holders, 1);
    await openCookMode(tester);
    expect(ScreenAwake.holders, 2);
    // Closing cook mode mustn't let the screen sleep under the recipe page.
    await pressBack(tester);
    expect(ScreenAwake.holders, 1);
    await pressBack(tester);
    expect(ScreenAwake.holders, 0);
  });
}
