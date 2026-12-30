import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/features/plan/plan_screen.dart';

import '../helpers.dart';
import 'shopping_test.dart' show addPeriods, clock, pumpShopping, thursday;

/// Shopping's List | Pantry (D-321).
void main() {
  testWidgets('the tab stays while you look elsewhere, and "+" follows it', (
    tester,
  ) async {
    await pumpShopping(tester, day: thursday);
    expect(visibleTitle('Shopping list'), findsOneWidget);
    expect(find.byTooltip('Add an item'), findsOneWidget);
    expect(find.byTooltip('Add to the pantry'), findsNothing);

    await tester.tap(shoppingTab('Pantry'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Pantry'), findsOneWidget);
    expect(find.byTooltip('Add to the pantry'), findsOneWidget);
    expect(find.byTooltip('Add an item'), findsNothing);

    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to the pantry'), findsNothing);
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Pantry'), findsOneWidget);

    await tester.tap(shoppingTab('List'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Shopping list'), findsOneWidget);
    expect(find.text('Garlic').hitTestable(), findsOneWidget);
  });

  testWidgets('back on Pantry goes to Plan, and says so to Android', (
    tester,
  ) async {
    final reported = recordBackHandling(tester);
    await pumpApp(tester, overrides: [clock]);
    await openPantry(tester);
    expect(reported.last, isTrue);
    await pressBack(tester);
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });

  testWidgets('going to Pantry ends picking what to send', (tester) async {
    await pumpShopping(tester, day: thursday);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send some items'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Garlic'));
    await tester.pumpAndSettle();
    expect(visibleTitle('1 selected'), findsOneWidget);

    await tester.tap(shoppingTab('Pantry'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to the pantry'), findsOneWidget);
    await tester.tap(shoppingTab('List'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Shopping list'), findsOneWidget);
  });

  testWidgets('"Shop for these" and the plan\'s cart open the list, not the '
      'pantry looked at last', (tester) async {
    final db = await pumpShopping(tester, day: thursday, periods: false);
    // Shopped today, so the plan shows its cart without scrolling.
    await addPeriods(db, [(15, 20)]);
    await addRecipe(db, 'Pancakes', ingredients: '2 cups flour');
    await tester.tap(shoppingTab('Pantry'));
    await tester.pumpAndSettle();

    await openLibrary(tester);
    await tester.longPress(find.text('Pancakes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Shop for these'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Shopping list'), findsOneWidget);

    await tester.tap(shoppingTab('Pantry'));
    await tester.pumpAndSettle();
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PlanScreen),
        matching: find.byIcon(Icons.shopping_cart_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(visibleTitle('Shopping list'), findsOneWidget);
  });

  testWidgets('food added while the pantry was away is there on return '
      '(L-305)', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await openPantry(tester);
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await PantryRepository(db).add('butter');
    await tester.pumpAndSettle();
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Butter').hitTestable(), findsOneWidget);
  });
}
