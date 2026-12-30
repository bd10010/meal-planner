import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../helpers.dart';
import 'calendar_test.dart' as cal;

/// Restaurant and store food (D-180): its page in More, its sheet, and
/// logging it from the Plan tab's Month view.

OwnFood cheeseburger() => OwnFood(
  id: '',
  name: 'Cheeseburger',
  per: parseFoodAmount('1 burger')!,
  kcal: 300,
  protein: 15,
  priceCents: 279,
  place: "McDonald's",
  bought: BoughtFrom.restaurant,
);

void main() {
  testWidgets('More → Foods → Takeout & ready-made: add one with its place, '
      'listed under it; Ingredients doesn\'t list it (D-375)', (tester) async {
    final db = await pumpApp(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    // One row for both, opening on Ingredients.
    expect(find.text('Ingredients'), findsNothing);
    expect(find.textContaining('Takeout & ready-made'), findsNothing);
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('own-foods-search')), findsOneWidget);
    await tester.tap(find.text('Takeout & ready-made'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('own-foods-search')), findsNothing);
    expect(find.text('No takeout or ready-made food yet'), findsOneWidget);
    expect(find.text('Add popular foods'), findsOneWidget);

    await tester.tap(find.byTooltip('Add takeout or ready-made food'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    Finder box(String label) => find.descendant(
      of: sheet,
      matching: find.widgetWithText(TextField, label),
    );
    // Restaurant is picked; a serving is one order to start with; a
    // restaurant's price has no package size.
    final segments = tester.widget<SegmentedButton<BoughtFrom>>(
      find.byType(SegmentedButton<BoughtFrom>),
    );
    expect(segments.selected, {BoughtFrom.restaurant});
    expect(find.byKey(const Key('own-price-for')), findsNothing);
    await tester.enterText(box('Name'), 'Cheeseburger');
    await tester.enterText(find.byKey(const Key('own-place')), "McDonald's");
    await tester.enterText(box('Serving size'), '1 burger');
    await tester.enterText(box('Calories'), '300');
    await tester.enterText(box('Protein'), '15');
    await tester.enterText(find.byKey(const Key('own-price')), '2.79');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text("McDonald's"), findsOneWidget);
    expect(find.text('Cheeseburger'), findsOneWidget);
    expect(find.textContaining('1 burger:\u00a0300\u00a0kcal'), findsOneWidget);
    expect(find.textContaining(r'$2.79'), findsOneWidget);
    final saved = (await OwnFoodRepository(db).all()).single;
    expect(
      (saved.place, saved.bought, saved.priceCents, saved.priceFor),
      ("McDonald's", BoughtFrom.restaurant, 279, null),
    );

    // The search finds it by place.
    await tester.enterText(find.byKey(const Key('bought-search')), 'taco');
    await tester.pumpAndSettle();
    expect(find.text('Cheeseburger'), findsNothing);
    await tester.enterText(find.byKey(const Key('bought-search')), 'mcdon');
    await tester.pumpAndSettle();
    expect(find.text('Cheeseburger'), findsOneWidget);

    // A second one at the same place: the place is a chip to pick.
    await tester.tap(find.byTooltip('Add takeout or ready-made food'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: sheet,
        matching: find.widgetWithText(ActionChip, "McDonald's"),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('own-place')))
          .controller!
          .text,
      "McDonald's",
    );
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Back leaves the page, not the tab; it opens again on the same tab.
    await pressBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('Meal times & reminders'), findsOneWidget);
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    expect(find.text('Cheeseburger'), findsOneWidget);
    await tester.tap(find.text('Ingredients'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('own-foods-search')), findsOneWidget);
    expect(find.text('Cheeseburger'), findsNothing);
  });

  testWidgets("the Month view's + (D-180): places as chips; typed, it's "
      'found by place and name; one tap logs it', (tester) async {
    final (db, _) = await cal.pumpCalendar(
      tester,
      before: (db, _) async {
        await OwnFoodRepository(db).save(cheeseburger());
      },
    );
    await cal.tapAdd(tester, MealSlot.lunch);
    final chip = find.widgetWithText(ActionChip, "McDonald's");
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    // The place's name isn't offered as food of its own.
    expect(find.text('Type its numbers'), findsNothing);
    // Nor added as food: only Done, off until something is added.
    expect(find.widgetWithText(FilledButton, 'Add'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Done'))
          .onPressed,
      isNull,
    );
    expect(find.widgetWithText(ListTile, 'Cheeseburger'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('log-name')),
      'mcdonalds cheese',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Cheeseburger'));
    await tester.pumpAndSettle();
    expect(
      find.text("Added McDonald's Cheeseburger to today's lunch"),
      findsOneWidget,
    );
    expect(cal.inTotals('≈ 300 kcal'), findsOneWidget);
    final entry = (await db.select(db.foodLog).get()).single;
    expect(entry.recipeId, isNotNull);
  });
}
