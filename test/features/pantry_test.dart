import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon. The periods are Mon 14 – Sun 20 (under
/// way, shopped Mon 14) and Mon 21 – Sun 27 (shop Mon 21).
DateTime now() => DateTime(2026, 12, 15, 12);
final clock = clockProvider.overrideWithValue(now);
final thursday = Day(2026, 12, 17);
final nextTuesday = Day(2026, 12, 22);

const chiliIngredients =
    '1 onion, chopped\n'
    '2 cloves garlic\n'
    '1 lb ground beef\n'
    'salt to taste';

/// The app on the Plan tab, with both periods and Chili in the library.
Future<(AppDatabase, String)> pumpPantry(WidgetTester tester) async {
  final db = await pumpApp(tester, overrides: [clock]);
  final periods = PeriodRepository(db, PlanRepository(db));
  await periods.addPeriod(Day(2026, 12, 14), Day(2026, 12, 20));
  await periods.addPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
  final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
  return (db, chili);
}

/// Chili for one on [day]'s dinner, planned on Sun 13 (before the shop).
Future<String> planChili(AppDatabase db, String chili, Day day) =>
    PlanRepository(db, now: () => DateTime(2026, 12, 13, 18)).addMeal(
      day: day,
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 4,
      people: 1,
    );

Future<void> openShopping(WidgetTester tester) async {
  await tester.tap(navTab('Shopping'));
  await tester.pumpAndSettle();
}

/// The "You probably have" section's tile, folded or not.
Finder probablyHave(int count) => find.text('You probably have · $count');

/// A row of the list, by its name and what's under it.
Finder rowWith(String name, String detail) => find.ancestor(
  of: find.text(detail),
  matching: find.ancestor(of: find.text(name), matching: find.byType(ListTile)),
);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the shopping list: what the pantry has moves to You probably '
      'have, says where it is, and leaves the count (D-065)', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    await planChili(db, chili, thursday);
    final pantry = PantryRepository(db, now: now);
    await pantry.add('2 onions');
    await openShopping(tester);

    expect(find.text('Shopping day was Mon 14 · 2 to buy'), findsOneWidget);
    expect(probablyHave(2), findsOneWidget); // salt and the onion
    await tapText(tester, 'You probably have · 2');
    expect(rowWith('Onion', 'In the cupboard · 2'), findsOneWidget);
    // Garlic and the beef are still to buy, with their recipe.
    expect(rowWith('Garlic', 'Chili'), findsOneWidget);
    expect(rowWith('Ground beef', 'Chili · Freeze it'), findsOneWidget);
  });

  testWidgets('an item past its date by the meal stays on the list; a part '
      'says "You have"', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    await planChili(db, chili, thursday);
    final pantry = PantryRepository(db, now: now);
    // Good until Wed 16; the chili is on Thu 17.
    final onion = (await pantry.add('1 onion'))!;
    await pantry.setExpiry(onion, Day(2026, 12, 16));
    // Half of what the chili needs, in the freezer (no date).
    final beef = (await pantry.add('½ lb ground beef'))!;
    await pantry.setPlace(beef, PantryPlace.freezer);
    await openShopping(tester);

    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);
    expect(probablyHave(1), findsOneWidget); // salt only
    expect(rowWith('Onion', 'Chili'), findsOneWidget);
    expect(
      rowWith('Ground beef', 'Chili · Freeze it · You have ½ lb'),
      findsOneWidget,
    );

    // Good on the day: covered.
    await pantry.setExpiry(onion, thursday);
    await tester.pumpAndSettle();
    expect(find.text('Shopping day was Mon 14 · 2 to buy'), findsOneWidget);
    expect(probablyHave(2), findsOneWidget);
  });

  testWidgets('"I\'m out of it" in the sheet puts it back on the list, with '
      'Undo', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    await planChili(db, chili, thursday);
    final pantry = PantryRepository(db, now: now);
    final onions = (await pantry.add('2 onions'))!;
    await openShopping(tester);

    await tapText(tester, 'You probably have · 2');
    await tester.longPress(find.text('Onion'));
    await tester.pumpAndSettle();
    expect(find.text('At home'), findsOneWidget);
    expect(
      find.text('Onions · 2 · in the cupboard · Added today'),
      findsOneWidget,
    );
    await tapText(tester, "I'm out of it");

    expect(find.text('Onion is back on the list'), findsOneWidget);
    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);
    expect(rowWith('Onion', 'Chili'), findsOneWidget);
    final gone = await (db.select(
      db.pantryItems,
    )..where((p) => p.id.equals(onions))).getSingle();
    expect(gone.goneReason, PantryGone.used);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping day was Mon 14 · 2 to buy'), findsOneWidget);
    expect(rowWith('Onion', 'In the cupboard · 2'), findsOneWidget);
  });

  testWidgets('a part: "I\'m out of it" takes it off the pantry, and the '
      'row stays', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    await planChili(db, chili, thursday);
    final pantry = PantryRepository(db, now: now);
    final beef = (await pantry.add('½ lb ground beef'))!;
    await pantry.setPlace(beef, PantryPlace.freezer);
    await openShopping(tester);

    await tester.longPress(find.text('Ground beef'));
    await tester.pumpAndSettle();
    expect(find.text('At home'), findsOneWidget);
    await tapText(tester, "I'm out of it");
    expect(find.text('Ground beef is out of the pantry'), findsOneWidget);
    expect(rowWith('Ground beef', 'Chili · Freeze it'), findsOneWidget);
    expect(find.textContaining('You have'), findsNothing);
  });

  testWidgets('the next period: meals before its shopping day use the pantry '
      'first', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    await planChili(db, chili, thursday);
    await planChili(db, chili, nextTuesday);
    final pantry = PantryRepository(db, now: now);
    await pantry.add('1 onion');
    await openShopping(tester);

    // The list for Mon 21 – Sun 27: Thursday's chili takes the one onion.
    expect(find.text('Shopping day: Mon 21 · 3 to buy'), findsOneWidget);
    expect(rowWith('Onion', 'Chili'), findsOneWidget);

    // A second onion is left for Tuesday's.
    await pantry.add('1 onion');
    await tester.pumpAndSettle();
    expect(find.text('Shopping day: Mon 21 · 2 to buy'), findsOneWidget);
    expect(probablyHave(2), findsOneWidget);

    // Thursday's made: its onion comes off the pantry, and isn't counted
    // a second time for it.
    await PlanRepository(db, now: now).setStatus(
      (await db.select(db.plannedMeals).get())
          .firstWhere((m) => m.day == thursday)
          .id,
      MealStatus.made,
    );
    await tester.pumpAndSettle();
    expect((await pantry.items()).length, 1);
    expect(find.text('Shopping day: Mon 21 · 2 to buy'), findsOneWidget);
    expect(probablyHave(2), findsOneWidget);
  });
}
