import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/features/recipe_edit/editor_parts.dart';

import '../helpers.dart';

Finder tile(String title) =>
    find.descendant(of: find.byType(GridView), matching: find.text(title));

Finder get nameField => fieldLabelled('Recipe name');

/// Library → "+" → New recipe.
Future<void> openNewRecipe(WidgetTester tester) async {
  await openLibrary(tester);
  await tester.tap(find.byTooltip('Add a recipe'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'New recipe'));
  await tester.pumpAndSettle();
  expect(find.text('New recipe'), findsOneWidget); // the editor's title
}

/// Library → recipe → ⋮ → Edit.
Future<void> openEditor(WidgetTester tester, String title) async {
  await openLibrary(tester);
  await tester.tap(tile(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Show menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  expect(find.text('Edit recipe'), findsOneWidget);
}

/// Whether step [index]'s text box has the keyboard focus.
bool stepFocused(WidgetTester tester, int index) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byType(StepTile).at(index),
        matching: find.byType(EditableText),
      ),
    )
    .focusNode
    .hasFocus;

Future<void> save(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new recipe is saved and opens', (tester) async {
    final reported = recordBackHandling(tester);
    await pumpApp(tester);
    await openNewRecipe(tester);
    expect(reported.last, isTrue);

    await tester.enterText(nameField, 'Pancakes');
    final ingredients = fieldWithHint('One per line');
    await scrollTo(tester, ingredients);
    await tester.enterText(ingredients, '2 cups flour\n1 egg, beaten');
    await tester.pumpAndSettle();
    // The live preview shows how each line was read.
    expect(find.text('Read as'), findsOneWidget);
    expect(richText('2 cups  ·  flour'), findsOneWidget);
    expect(richText('1  ·  egg  ·  beaten'), findsOneWidget);

    final step = fieldWithHint('What to do');
    await scrollTo(tester, step);
    await tester.enterText(step, 'Mix and fry.');
    await save(tester);

    // The editor is replaced by the new recipe's page.
    expect(find.text('New recipe'), findsNothing);
    expect(find.text('Pancakes'), findsOneWidget);
    expect(richText('2 cups flour'), findsOneWidget);
    expect(richText('1 egg, beaten'), findsOneWidget);
    expect(find.text('Mix and fry.'), findsOneWidget);

    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(tile('Pancakes'), findsOneWidget);
  });

  testWidgets('saving needs a name', (tester) async {
    await pumpApp(tester);
    await openNewRecipe(tester);
    await save(tester);
    expect(find.text('Give the recipe a name'), findsOneWidget);
    expect(find.text('New recipe'), findsOneWidget); // still editing
  });

  testWidgets('a name already in the library is refused (D-027)', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Pancakes');
    await openNewRecipe(tester);
    await tester.enterText(nameField, ' pancakes ');
    // Save from far down the page: the name scrolls back into view.
    await scrollTo(tester, find.text('Add step'));
    await save(tester);
    expect(
      find.text('You already have a recipe with this name').hitTestable(),
      findsOneWidget,
    );
    expect(find.text('New recipe'), findsOneWidget); // still editing
    expect(await db.select(db.recipes).get(), hasLength(1));

    // Typing clears the message; a new name saves.
    await tester.enterText(nameField, 'Pancakes for two');
    await tester.pump();
    expect(find.text('You already have a recipe with this name'), findsNothing);
    await save(tester);
    expect(await db.select(db.recipes).get(), hasLength(2));
  });

  testWidgets('back with no changes closes at once', (tester) async {
    await pumpApp(tester);
    await openNewRecipe(tester);
    await pressBack(tester);
    expect(find.text('Discard changes?'), findsNothing);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('back with changes asks first', (tester) async {
    await pumpApp(tester);
    await openNewRecipe(tester);
    await tester.enterText(nameField, 'Half-typed');

    await pressBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('Half-typed'), findsOneWidget);

    // The close button asks too.
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(find.text('Add your first recipe'), findsOneWidget);
  });

  testWidgets('editing a recipe keeps what it had and saves the change', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(
      db,
      'Old name',
      ingredients: '1 cup rice',
      steps: ['Cook the rice.'],
    );
    await openEditor(tester, 'Old name');
    expect(find.text('Old name'), findsOneWidget);

    await tester.enterText(nameField, 'New name');
    await save(tester);

    // Back on the recipe page, with the new name and the old parts.
    expect(find.text('Edit recipe'), findsNothing);
    expect(find.text('New name'), findsOneWidget);
    expect(richText('1 cup rice'), findsOneWidget);
    expect(find.text('Cook the rice.'), findsOneWidget);
  });

  // Found on the emulator: the new step appeared, but the cursor stayed in
  // the old one, because `autofocus` does nothing while another box has
  // focus.
  testWidgets('the keyboard\'s "next" goes to the next step, or a new one', (
    tester,
  ) async {
    await pumpApp(tester);
    await openNewRecipe(tester);
    final first = fieldWithHint('What to do');
    await scrollTo(tester, first);
    await tester.tap(first);
    await tester.enterText(first, 'Boil the water.');

    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.byType(StepTile), findsNWidgets(2));
    expect(stepFocused(tester, 1), isTrue, reason: 'the new step');

    // Back up to step 1, then "next" goes to the existing step 2.
    await tester.tap(find.text('Boil the water.'));
    await tester.pumpAndSettle();
    expect(stepFocused(tester, 0), isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.byType(StepTile), findsNWidgets(2));
    expect(stepFocused(tester, 1), isTrue, reason: 'the existing step');

    // "Add step" while a step is being typed in.
    await tester.enterText(
      find.descendant(
        of: find.byType(StepTile).at(1),
        matching: find.byType(TextField),
      ),
      'Add the pasta.',
    );
    await tester.tap(find.text('Add step'));
    await tester.pumpAndSettle();
    expect(find.byType(StepTile), findsNWidgets(3));
    expect(stepFocused(tester, 2), isTrue, reason: 'the added step');
  });
}
