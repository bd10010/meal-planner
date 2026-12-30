import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:meal_planner/app/router.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/features/common/screen_awake.dart';
import 'package:meal_planner/features/recipe/recipe_screen.dart';

import '../helpers.dart';

Future<void> openRecipe(WidgetTester tester, String title) async {
  await openLibrary(tester);
  await tester.tap(
    find.descendant(of: find.byType(GridView), matching: find.text(title)),
  );
  await tester.pumpAndSettle();
}

void main() {
  // There's no cook mode: the recipe page is the page to cook from (D-380).
  testWidgets('cooking from the page: no Cook mode in the menu, and the '
      'amounts follow the servings', (tester) async {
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
    expect(find.text('3 servings'), findsOneWidget);
    expect(richText('1½ cups flour'), findsOneWidget);

    expect(find.text('Cook'), findsNothing);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Cook mode'), findsNothing);
  });

  testWidgets('shows the chosen cooking method\'s steps', (tester) async {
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
  });

  // Wakelock is a plugin, which widget tests don't have; the page must
  // still work without it.
  testWidgets('the screen stays on while a recipe is open (D-024)', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Soup', steps: ['Heat.']);
    expect(ScreenAwake.holders, 0);

    await openRecipe(tester, 'Soup');
    expect(ScreenAwake.holders, 1);
    // A second recipe opened over it (a version, a side), then closed,
    // mustn't let the screen sleep under the first.
    final context = tester.element(find.byType(RecipeScreen));
    unawaited(GoRouter.of(context).push(Paths.recipe('another')));
    await tester.pumpAndSettle();
    expect(ScreenAwake.holders, 2);
    await pressBack(tester);
    expect(ScreenAwake.holders, 1);
    await pressBack(tester);
    expect(ScreenAwake.holders, 0);
  });
}
