import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';

import '../helpers.dart';

/// A recipe tile in the library grid.
Finder tile(String title) =>
    find.descendant(of: find.byType(GridView), matching: find.text(title));

/// The ⋮ menu in the app bar.
Finder get menu => find.byTooltip('Show menu');

Future<void> openRecipe(WidgetTester tester, String title) async {
  await tester.tap(tile(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty library offers the sample recipes', (tester) async {
    await pumpApp(tester);
    await openLibrary(tester);
    expect(find.text('Add your first recipe'), findsOneWidget);

    await tester.tap(find.text('Load sample recipes'));
    await tester.pumpAndSettle();

    expect(find.text('Added 25 sample recipes'), findsOneWidget);
    expect(tile('Spaghetti aglio e olio'), findsOneWidget);
    expect(tile('Chicken fried rice'), findsOneWidget);
    expect(find.text('Add your first recipe'), findsNothing);
  });

  testWidgets('the ⋮ menu removes the samples, with Undo', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'My own soup');
    await openLibrary(tester);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load sample recipes'));
    await tester.pumpAndSettle();
    expect(tile('Spaghetti aglio e olio'), findsOneWidget);

    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove sample recipes'));
    await tester.pumpAndSettle();
    expect(find.text('Removed 25 sample recipes'), findsOneWidget);
    expect(tile('Spaghetti aglio e olio'), findsNothing);
    expect(tile('My own soup'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tile('Spaghetti aglio e olio'), findsOneWidget);
  });

  testWidgets('the servings stepper rescales the ingredients', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(
      db,
      'Test',
      ingredients: '1 cup flour\n2 eggs',
      servings: 2,
    );
    await openLibrary(tester);
    await openRecipe(tester, 'Test');

    expect(find.text('2 servings'), findsOneWidget);
    expect(richText('1 cup flour'), findsOneWidget);
    expect(richText('2 eggs'), findsOneWidget);

    await tester.tap(find.byTooltip('More servings'));
    await tester.pumpAndSettle();
    expect(find.text('3 servings'), findsOneWidget);
    expect(richText('1½ cups flour'), findsOneWidget);
    expect(richText('3 eggs'), findsOneWidget);

    await tester.tap(find.text('Back to 2 (the recipe)'));
    await tester.pumpAndSettle();
    expect(richText('1 cup flour'), findsOneWidget);
    expect(find.text('Back to 2 (the recipe)'), findsNothing);
  });

  testWidgets('search, favorites, a tag filter, and Clear filters', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final breakfast = await tagId(db, 'Breakfast');
    await addRecipe(db, 'Tomato soup', ingredients: '4 tomatoes\n1 onion');
    await addRecipe(db, 'Pancakes', ingredients: '1 cup flour\n1 egg');
    final pasta = await addRecipe(
      db,
      'Baked pasta',
      ingredients: '200 g pasta\n1 can tomato sauce',
    );
    await addRecipe(db, 'Shakshuka', tagIds: {breakfast});
    await RecipeRepository(db).setFavorite(pasta, true);
    await openLibrary(tester);

    // Search matches ingredients as well as titles, after the debounce.
    await tester.enterText(fieldWithHint('Search recipes'), 'tomato');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(tile('Tomato soup'), findsOneWidget);
    expect(tile('Baked pasta'), findsOneWidget);
    expect(tile('Pancakes'), findsNothing);
    expect(find.text('2 recipes'), findsOneWidget);

    // Favorites narrows it further.
    await tester.tap(find.widgetWithText(FilterChip, 'Favorites'));
    await tester.pumpAndSettle();
    expect(tile('Baked pasta'), findsOneWidget);
    expect(tile('Tomato soup'), findsNothing);
    expect(find.text('1 recipe'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(tile('Pancakes'), findsOneWidget);
    expect(tile('Shakshuka'), findsOneWidget);
    expect(find.text('Clear filters'), findsNothing);
    expect(
      tester
          .widget<TextField>(fieldWithHint('Search recipes'))
          .controller!
          .text,
      isEmpty,
    );

    // A tag filter, picked from the Meal sheet. The chip row scrolls
    // sideways; in tests every letter is 1 em wide, so Meal starts off screen.
    final mealChip = find.widgetWithText(
      FilterChip,
      'Meal',
      skipOffstage: false,
    );
    await tester.ensureVisible(mealChip);
    await tester.pumpAndSettle();
    await tester.tap(mealChip);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Breakfast'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Meal · 1'), findsOneWidget);
    expect(tile('Shakshuka'), findsOneWidget);
    expect(tile('Pancakes'), findsNothing);

    // Nothing matches: the empty state has its own Clear filters.
    await tester.enterText(fieldWithHint('Search recipes'), 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('No recipes match'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Clear filters'));
    await tester.pumpAndSettle();
    expect(tile('Pancakes'), findsOneWidget);
  });

  testWidgets('delete from the recipe page, then Undo', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Keep me');
    await addRecipe(db, 'Delete me');
    await openLibrary(tester);
    await openRecipe(tester, 'Delete me');

    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Back on the library, with the recipe gone and an Undo bar.
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(tile('Delete me'), findsNothing);
    expect(tile('Keep me'), findsOneWidget);
    expect(find.text('Recipe deleted'), findsOneWidget);

    // The bar doesn't cover the "+" (L-018). Snackbars float (app theme),
    // so the Scaffold puts the bar above the button.
    final fab = tester.getRect(find.byType(FloatingActionButton));
    final bar = tester.getRect(
      find
          .descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(bar.overlaps(fab), isFalse, reason: 'bar $bar, "+" $fab');

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tile('Delete me'), findsOneWidget);
  });

  testWidgets('back from a recipe returns to the Library tab', (tester) async {
    final reported = recordBackHandling(tester);
    final db = await pumpApp(tester);
    await addRecipe(db, 'Soup');
    await openLibrary(tester);
    await openRecipe(tester, 'Soup');
    expect(visibleTitle('Recipes'), findsNothing);
    expect(reported.last, isTrue);

    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(reported.last, isTrue, reason: 'back on Library goes to Plan');

    await pressBack(tester);
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });

  testWidgets('the time filter: a limit, a custom one, then any time', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Quick', minutes: 10);
    await addRecipe(db, 'Twenty', minutes: 20);
    await addRecipe(db, 'Slow', minutes: 120);
    await openLibrary(tester);

    await tester.tap(find.widgetWithText(FilterChip, 'Time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Less than 30 min'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Less than 30 min'), findsOneWidget);
    expect(tile('Twenty'), findsOneWidget);
    expect(tile('Slow'), findsNothing);

    // Any number of minutes.
    await tester.tap(find.widgetWithText(FilterChip, 'Less than 30 min'));
    await tester.pumpAndSettle();
    // Test letters are 1 em wide, so the chips stack and the sheet scrolls.
    await tester.ensureVisible(find.text('Custom…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom…'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '15',
    );
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Less than 15 min'), findsOneWidget);
    expect(tile('Quick'), findsOneWidget);
    expect(tile('Twenty'), findsNothing);

    // The sheet shows the custom limit as chosen; Any time clears it.
    await tester.tap(find.widgetWithText(FilterChip, 'Less than 15 min'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, 'Less than 15 min'),
          )
          .selected,
      isTrue,
    );
    await tester.ensureVisible(find.text('Any time'));
    await tester.tap(find.text('Any time'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Time'), findsOneWidget);
    expect(tile('Slow'), findsOneWidget);
  });

  testWidgets('long-press selects recipes to delete together, with Undo', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    for (final title in ['One', 'Two', 'Three']) {
      await addRecipe(db, title);
    }
    await openLibrary(tester);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await tester.longPress(tile('One'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    // While selecting, a tap picks or unpicks instead of opening.
    await tester.tap(tile('Two'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(tile('One'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(tile('One'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted 2 recipes'), findsOneWidget);
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(tile('One'), findsNothing);
    expect(tile('Two'), findsNothing);
    expect(tile('Three'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tile('One'), findsOneWidget);
    expect(tile('Two'), findsOneWidget);
  });

  testWidgets('select all; back or a new search ends selecting', (
    tester,
  ) async {
    final reported = recordBackHandling(tester);
    final db = await pumpApp(tester);
    await addRecipe(db, 'One');
    await addRecipe(db, 'Two');
    await openLibrary(tester);

    await tester.longPress(tile('One'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.byTooltip('Select all'), findsNothing);

    // Back ends selecting first, and only then goes to Plan.
    expect(reported.last, isTrue);
    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(find.text('2 selected'), findsNothing);

    await tester.longPress(tile('One'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.enterText(fieldWithHint('Search recipes'), 'tw');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(tile('Two'), findsOneWidget);

    await pressBack(tester);
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });
}
