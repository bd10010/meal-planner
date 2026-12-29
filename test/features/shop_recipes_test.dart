import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meal_planner/app/app.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import 'package:meal_planner/features/shopping/shopping_providers.dart';

import '../helpers.dart';
import 'shopping_test.dart'
    show addPeriods, chiliIngredients, chip, clock, row, tapText, ticked;

/// Shopping for recipes without planning them on days (1d2, D-300). It's
/// Tuesday 15 December 2026.
final wednesday = Day(2026, 12, 16);

Finder amountOf(String item, String amount) =>
    find.descendant(of: row(item), matching: find.text(amount));

Finder detailOf(String item, String detail) => amountOf(item, detail);

/// The chip of a recipe on the list: "Chili · for 4".
Finder chosenChip(String label) => find.widgetWithText(InputChip, label);

bool struck(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.decoration ==
    TextDecoration.lineThrough;

/// Selects [titles] in the Library and taps "Shop for these".
Future<void> shopFor(WidgetTester tester, List<String> titles) async {
  await openLibrary(tester);
  await tester.longPress(find.text(titles.first));
  await tester.pumpAndSettle();
  for (final t in titles.skip(1)) {
    await tester.tap(find.text(t));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Shop for these'));
  await tester.pumpAndSettle();
}

Future<void> planTacos(AppDatabase db, {Day? day}) async {
  final tacos = await addRecipe(
    db,
    'Tacos',
    ingredients: '2 onions\n8 tortillas',
  );
  await PlanRepository(db, now: () => DateTime(2026, 12, 13, 18)).addMeal(
    day: day ?? wednesday,
    slot: MealSlot.dinner,
    recipeId: tacos,
    servings: 4,
    people: 1,
  );
}

void main() {
  testWidgets('no period: two recipes from the Library get a list of their '
      'own, and the tab opens on it', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await addRecipe(db, 'Pancakes', ingredients: '2 eggs\n1 onion');
    await tester.pumpAndSettle();
    await shopFor(tester, ['Chili', 'Pancakes']);

    expect(visibleTitle('Shopping list'), findsOneWidget);
    expect(find.text('Added 2 recipes to the shopping list'), findsOneWidget);
    expect(find.text('Chosen recipes'), findsOneWidget);
    expect(find.text('No shopping period yet · 4 to buy'), findsOneWidget);
    expect(chosenChip('Chili · for 4'), findsOneWidget);
    expect(chosenChip('Pancakes · for 4'), findsOneWidget);
    expect(amountOf('Onion', '2'), findsOneWidget);
    expect(detailOf('Onion', 'Chili, Pancakes'), findsOneWidget);
    // Nothing was planned.
    expect(await db.select(db.plannedMeals).get(), isEmpty);
    expect(await db.select(db.shoppingPeriods).get(), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('No shopping period yet'), findsOneWidget);
  });

  testWidgets("a period: they join its list, amounts added up; a period's "
      'own list later takes over, ticks kept', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await planTacos(db);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await tester.pumpAndSettle();
    await shopFor(tester, ['Chili']);
    // Tacos' day is in no period yet: only Chili's list.
    expect(find.text('Chosen recipes'), findsOneWidget);
    expect(amountOf('Onion', '1'), findsOneWidget);
    await tester.tap(find.text('Garlic'));
    await tester.pumpAndSettle();

    await addPeriods(db, [(14, 20)]);
    await tester.pumpAndSettle();
    expect(find.text('Chosen recipes'), findsNothing);
    expect(find.text('Mon 14 – Sun 20'), findsOneWidget);
    expect(find.text('Also for'), findsOneWidget);
    expect(amountOf('Onions', '3'), findsOneWidget);
    expect(detailOf('Onions', 'Tacos, Chili'), findsOneWidget);
    expect(ticked(tester, 'Garlic'), isTrue);
  });

  testWidgets('bought for one, still to buy for the other: the row asks for '
      'the rest', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(14, 20)]);
    await planTacos(db);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    // Tacos' onions are in the bag before Chili is chosen.
    await tester.tap(find.text('Onions'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onions'), isTrue);

    await shopFor(tester, ['Chili']);
    expect(ticked(tester, 'Onions'), isFalse);
    expect(amountOf('Onions', '1'), findsOneWidget);
    expect(detailOf('Onions', 'Chili'), findsOneWidget);
    await tester.longPress(find.text('Onions'));
    await tester.pumpAndSettle();
    expect(find.text('3 in all'), findsOneWidget);
    expect(find.text('Tomorrow · Tacos · 2 · bought'), findsOneWidget);
    expect(find.text('Chili · 1'), findsOneWidget);
    await pressBack(tester);

    // Ticked: bought for both. Unticked: for neither.
    await tester.tap(find.text('Onions'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onions'), isTrue);
    expect(amountOf('Onions', '3'), findsOneWidget);
    await tester.tap(find.text('Onions'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onions'), isFalse);
    expect(amountOf('Onions', '3'), findsOneWidget);
  });

  testWidgets('bought for a chosen recipe only: a meal planned later still '
      'needs its own', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(14, 20)]);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await tester.pumpAndSettle();
    await shopFor(tester, ['Chili']);
    await tester.tap(find.text('Onion'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onion'), isTrue);
    await planTacos(db);
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onions'), isFalse);
    expect(amountOf('Onions', '2'), findsOneWidget);
    expect(detailOf('Onions', 'Tacos'), findsOneWidget);
  });

  testWidgets('all bought: struck through, and it stays until × takes it '
      'off, with Undo', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Chili', ingredients: '1 onion\n2 cloves garlic\nsalt');
    await tester.pumpAndSettle();
    await shopFor(tester, ['Chili']);
    await tester.tap(find.text('Garlic'));
    await tester.pumpAndSettle();
    expect(struck(tester, 'Chili · for 4'), isFalse);
    await tester.tap(find.text('Onion'));
    await tester.pumpAndSettle();
    expect(struck(tester, 'Chili · for 4'), isTrue);
    expect(find.text('No shopping period yet · all ticked'), findsOneWidget);

    await tester.tap(find.byTooltip('Take Chili off the list'));
    await tester.pumpAndSettle();
    expect(chosenChip('Chili · for 4'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(struck(tester, 'Chili · for 4'), isTrue);
    expect(ticked(tester, 'Onion'), isTrue);

    // Untick all, and its Undo, count them too.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Untick all'));
    await tester.pumpAndSettle();
    expect(find.text('Unticked 2 items'), findsOneWidget);
    expect(ticked(tester, 'Onion'), isFalse);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onion'), isTrue);
  });

  testWidgets("they're on the list that opens by itself, not on the other "
      "period's", (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(14, 20), (21, 27)]);
    await planTacos(db);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    // Choosing brings the tab back to the list they're on.
    await shopFor(tester, ['Chili']);
    expect(chip(tester, 'Mon 14 – Sun 20').selected, isTrue);
    expect(chosenChip('Chili · for 4'), findsOneWidget);
    await tester.tap(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    expect(chosenChip('Chili · for 4'), findsNothing);
    expect(find.text('Garlic'), findsNothing);
  });

  testWidgets("a chosen recipe's sheet changes the servings, and opens "
      'the recipe', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await tester.pumpAndSettle();
    await shopFor(tester, ['Chili']);
    await tester.tap(chosenChip('Chili · for 4'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('More servings'));
      await tester.pumpAndSettle();
    }
    expect(find.text('8 servings'), findsOneWidget);
    await tester.tap(find.text('Open the recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Add to plan'), findsOneWidget);
    await pressBack(tester);
    expect(chosenChip('Chili · for 8'), findsOneWidget);
    expect(amountOf('Garlic', '4 cloves'), findsOneWidget);
  });

  // Anything may change while the tab waits in the background; waking it
  // must not rebuild one provider in the middle of another (L-305).
  final changes = <String, Future<void> Function(AppDatabase, String)>{
    'a recipe chosen': (db, chili) async {
      await ChosenRecipeRepository(db).choose({chili: null});
    },
    'a meal planned': (db, chili) async {
      await PlanRepository(db).addMeal(
        day: Day(2026, 12, 22),
        slot: MealSlot.dinner,
        recipeId: chili,
        servings: 4,
        people: 1,
      );
    },
    'a period made': (db, _) => addPeriods(db, [(28, 31)]),
    'a recipe deleted': (db, chili) => RecipeRepository(db).delete(chili),
  };
  for (final MapEntry(key: what, value: change) in changes.entries) {
    for (final periods in [0, 1, 2]) {
      testWidgets('$what while Shopping is in the background, with '
          '$periods periods', (tester) async {
        final db = await pumpApp(tester, overrides: [clock]);
        await addPeriods(db, [(14, 20), (21, 27)].take(periods).toList());
        await planTacos(db);
        final chili = await addRecipe(
          db,
          'Chili',
          ingredients: chiliIngredients,
        );
        await tester.tap(navTab('Shopping'));
        await tester.pumpAndSettle();
        await tester.tap(navTab('Plan'));
        await tester.pumpAndSettle();
        await change(db, chili);
        ProviderScope.containerOf(
          tester.element(find.byType(MealPlannerApp)),
        ).read(pickedTripProvider.notifier).pickChosen();
        await tester.tap(navTab('Shopping'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(visibleTitle('Shopping list'), findsOneWidget);
        if (what == 'a recipe chosen') {
          expect(chosenChip('Chili · for 4'), findsOneWidget);
        }
      });
    }
  }

  testWidgets("the recipe page's Shopping list: what the servings shown "
      'need, and Add to shopping list', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await PantryRepository(db).add('1 clove garlic');
    await openLibrary(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byTooltip('More servings'));
    await tester.tap(find.byTooltip('More servings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More servings'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Shopping list');
    expect(find.text('Chili · 6 servings'), findsOneWidget);
    expect(find.text('1½ lb'), findsWidgets);
    expect(find.text('You have 1 clove'), findsOneWidget);
    expect(find.text('You probably have'), findsOneWidget);
    expect(find.text('Salt'), findsOneWidget);

    await tester.tap(find.text('Add to shopping list'));
    await tester.pumpAndSettle();
    expect(find.text('Added Chili to the shopping list'), findsOneWidget);
    final row = (await db.select(db.chosenRecipes).get()).single;
    expect(row.servings, 6);

    // Again: it's there already.
    await tapText(tester, 'Shopping list');
    expect(find.text('On your shopping list'), findsOneWidget);
    expect(find.text('Add to shopping list'), findsNothing);
  });
}
