import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../helpers.dart';
import 'shopping_test.dart' show addPeriods, clock;

DateTime now() => DateTime(2026, 12, 15, 12);
final tuesday = Day(2026, 12, 15);

/// The app with Chili planned today for 1 person, 4 servings, and [made].
Future<(AppDatabase, String)> pumpChili(
  WidgetTester tester, {
  bool made = true,
}) async {
  final db = await pumpApp(tester, overrides: [clock]);
  final chili = await addRecipe(db, 'Chili');
  final plans = PlanRepository(db, now: now);
  final id = await plans.addMeal(
    day: tuesday,
    slot: MealSlot.dinner,
    recipeId: chili,
    servings: 4,
    people: 1,
  );
  if (made) await plans.setStatus(id, MealStatus.made);
  return (db, id);
}

/// Tomorrow's lunch, eating the leftovers of [dinner].
Future<void> planLunch(AppDatabase db, String dinner) async {
  final id = await PlanRepository(db, now: now).addMeal(
    day: tuesday.add(1),
    slot: MealSlot.lunch,
    mode: MealMode.leftovers,
    servings: 1,
    people: 1,
  );
  await (db.update(db.plannedMeals)..where((m) => m.id.equals(id))).write(
    PlannedMealsCompanion(leftoverOfId: Value(dinner)),
  );
}

Future<void> openLeftovers(WidgetTester tester) async {
  await tester.tap(navTab('Shopping'));
  await tester.pumpAndSettle();
  await tester.tap(shoppingTab('Leftovers'));
  await tester.pumpAndSettle();
}

Future<void> undo(WidgetTester tester) async {
  await tester.tap(find.text('Undo'));
  await tester.pumpAndSettle();
}

/// Shopping → Leftovers (3a, D-350).
void main() {
  testWidgets('empty at first; "+" adds a dish by hand, and Delete takes it '
      'back off', (tester) async {
    await pumpApp(tester, overrides: [clock]);
    await openLeftovers(tester);
    expect(visibleTitle('Leftovers'), findsOneWidget);
    expect(find.text('No leftovers'), findsOneWidget);
    expect(find.byTooltip('Add to the pantry'), findsNothing);

    await tester.tap(find.byTooltip('Add leftovers'));
    await tester.pumpAndSettle();
    await tester.enterText(fieldWithHint('Pizza'), 'Lasagna');
    await tester.pump();
    await tester.tap(find.byTooltip('More servings left'));
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Lasagna'), findsOneWidget);
    expect(find.text('2 servings'), findsOneWidget);
    expect(find.text('Keeps until about Fri 18'), findsOneWidget);

    await tester.tap(find.text('Lasagna'));
    await tester.pumpAndSettle();
    expect(find.text('Open recipe'), findsNothing);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No leftovers'), findsOneWidget);
    await undo(tester);
    expect(find.text('Lasagna'), findsOneWidget);
  });

  testWidgets('"Ate 1" takes a serving, a swipe right all of it, a swipe '
      'left throws it out; each with Undo', (tester) async {
    await pumpChili(tester);
    await openLeftovers(tester);
    expect(find.text('3 servings'), findsOneWidget);

    await tester.tap(find.text('Ate 1'));
    await tester.pumpAndSettle();
    expect(find.text('2 servings'), findsOneWidget);
    expect(find.text('Ate 1 serving of Chili, 2 left'), findsOneWidget);
    await undo(tester);
    expect(find.text('3 servings'), findsOneWidget);

    for (final (dx, said) in [
      (300.0, 'Chili: all eaten'),
      (-300.0, 'Chili thrown out'),
    ]) {
      await tester.drag(find.text('Chili'), Offset(dx, 0));
      await tester.pumpAndSettle();
      expect(find.text(said), findsOneWidget);
      expect(find.text('No leftovers'), findsOneWidget);
      await undo(tester);
      expect(find.text('Chili'), findsOneWidget);
      expect(find.text('3 servings'), findsOneWidget);
    }
  });

  testWidgets('the sheet: servings in place, the freezer, the recipe', (
    tester,
  ) async {
    await pumpChili(tester);
    await openLeftovers(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fewer servings left'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Freezer'));
    await tester.pumpAndSettle();
    expect(find.text('Moved Chili to the freezer'), findsOneWidget);
    expect(find.text('2 servings'), findsOneWidget);
    expect(find.text('Frozen · made today'), findsOneWidget);
    await undo(tester);
    expect(find.text('Keeps until about Fri 18'), findsOneWidget);
    expect(find.text('2 servings'), findsOneWidget);

    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Leftovers').hitTestable(), findsNothing);
    expect(find.text('Chili').hitTestable(), findsWidgets);
  });

  testWidgets("a meal's sheet asks how much is left over once it's Made", (
    tester,
  ) async {
    final (db, _) = await pumpChili(tester, made: false);
    await addPeriods(db, [(15, 20)]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    expect(find.text('Servings left over'), findsNothing);
    await tester.tap(find.text('Made'));
    await tester.pumpAndSettle();
    expect(find.text('Servings left over'), findsOneWidget);
    expect(find.text('Servings to cook'), findsNothing);
    await tester.tap(find.byTooltip('More servings left'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(190, 40));
    await tester.pumpAndSettle();
    await openLeftovers(tester);
    expect(find.text('4 servings'), findsOneWidget);
  });

  testWidgets('nothing overflows with large text, a long name and a planned '
      'meal', (tester) async {
    final (db, dinner) = await pumpChili(tester);
    await planLunch(db, dinner);
    await LeftoverRepository(
      db,
      now: now,
    ).add('Slow cooker chicken tikka masala with rice', servings: 1.5);
    await openLeftovers(tester);
    // Set here: the empty shopping list overflows by itself (L-350).
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.text('1½ servings'), findsOneWidget);
    expect(find.text("Planned for tomorrow's lunch"), findsOneWidget);
    await tester.tap(find.byTooltip('Add leftovers'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
