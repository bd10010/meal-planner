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
  pantryTabTests();
  pantryFindTests();
  countMadeTests();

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

  testWidgets('a meal already made: the row gives what the rest still need, '
      'and the sheet says which was made', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    final monday = await planChili(db, chili, Day(2026, 12, 14));
    await planChili(db, chili, thursday);
    await PlanRepository(db, now: now).setStatus(monday, MealStatus.made);
    final pantry = PantryRepository(db, now: now);
    await pantry.add('1 onion');
    await openShopping(tester);

    // Not in the pantry: the period's total, Monday's too.
    expect(
      find.descendant(
        of: rowWith('Garlic', 'Chili'),
        matching: find.text('4 cloves'),
      ),
      findsOneWidget,
    );
    await tapText(tester, 'You probably have · 2');
    final onion = rowWith('Onion', 'In the cupboard · 1');
    // 2 for the period, but Monday's took its own: 1, not "2".
    expect(
      find.descendant(of: onion, matching: find.text('1')),
      findsOneWidget,
    );
    await tester.longPress(find.text('Onion'));
    await tester.pumpAndSettle();
    expect(find.text('2 in all'), findsOneWidget);
    expect(find.text('Mon 14 · Chili · 1 · made'), findsOneWidget);
    expect(find.text('Thu 17 · Chili · 1'), findsOneWidget);
  });
}

/// Opens the Pantry tab.
Future<void> openPantry(WidgetTester tester) async {
  await tester.tap(navTab('Pantry'));
  await tester.pumpAndSettle();
}

/// The pantry's rows as the database has them, live or gone.
Future<PantryItemRow> itemRow(AppDatabase db, String id) =>
    (db.select(db.pantryItems)..where((p) => p.id.equals(id))).getSingle();

/// The app goes to the background and comes back.
void resume(WidgetTester tester) {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

void pantryTabTests() {
  testWidgets('the Pantry tab: empty, then Use soon first, then Fridge, '
      'Freezer and Cupboard', (tester) async {
    final (db, _) = await pumpPantry(tester);
    await openPantry(tester);
    expect(find.text('Nothing here yet'), findsOneWidget);

    final pantry = PantryRepository(db, now: now);
    await pantry.add('1 gallon milk');
    await pantry.add('1 lb ground beef'); // good until tomorrow
    final yogurt = (await pantry.add('yogurt'))!;
    await pantry.setExpiry(yogurt, Day(2026, 12, 14));
    await pantry.add('2 lb frozen peas');
    await pantry.add('rice');
    await tester.pumpAndSettle();

    final order = [
      'Use soon',
      'Yogurt',
      'Ground beef',
      'Fridge',
      'Milk',
      'Freezer',
      'Frozen peas',
      'Cupboard',
      'Rice',
    ];
    // A place is a chip at the top too (D-089): the heading is the last.
    Finder at(String t) => find.text(t).last;
    for (var i = 1; i < order.length; i++) {
      expect(
        tester.getTopLeft(at(order[i])).dy,
        greaterThan(tester.getTopLeft(at(order[i - 1])).dy),
        reason: '${order[i]} below ${order[i - 1]}',
      );
    }
    expect(find.text('Past its date: Mon 14'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Past its date: Mon 14')).style?.color,
      Theme.of(tester.element(find.text('Rice'))).colorScheme.error,
    );
    expect(find.text('Use by tomorrow'), findsOneWidget);
    expect(find.text('Keeps until about Tue 22'), findsOneWidget);
    expect(find.text('Frozen since today'), findsOneWidget);
    expect(find.text('Added today'), findsOneWidget);
    expect(find.text('1 lb'), findsOneWidget);
    expect(find.text('2 lb'), findsOneWidget);
  });

  testWidgets('swipe right: used up; swipe left: thrown out; each with '
      'Undo', (tester) async {
    final (db, _) = await pumpPantry(tester);
    final pantry = PantryRepository(db, now: now);
    final milk = (await pantry.add('1 gallon milk'))!;
    final rice = (await pantry.add('rice'))!;
    await openPantry(tester);

    await tester.drag(find.text('Milk'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Milk used up'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    expect((await itemRow(db, milk)).goneReason, PantryGone.used);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    expect((await itemRow(db, milk)).goneAt, isNull);

    await tester.drag(find.text('Rice'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Rice thrown out'), findsOneWidget);
    expect((await itemRow(db, rice)).goneReason, PantryGone.thrownOut);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets("a tap opens the item's sheet: how much is left, the place, "
      'the date, Delete; each with Undo', (tester) async {
    final (db, _) = await pumpPantry(tester);
    final pantry = PantryRepository(db, now: now);
    final milk = (await pantry.add('1 gallon milk'))!;
    await openPantry(tester);

    Future<void> openMilk() async {
      await tester.tap(find.text('Milk'));
      await tester.pumpAndSettle();
    }

    await openMilk();
    expect(find.text('How much is left'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
          .selected,
      isTrue,
    );
    await tapText(tester, '½');
    expect((await itemRow(db, milk)).shareLeft, 0.5);
    expect(find.text('Milk: about ½ of 1 gallon left'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await itemRow(db, milk)).shareLeft, 1);

    await openMilk();
    // The sheet's Freezer, not the filter chip behind it (D-089).
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Freezer'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Moved Milk to the freezer'), findsOneWidget);
    expect((await itemRow(db, milk)).expiresOn, isNull);
    expect(find.text('Frozen since today'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    final back = await itemRow(db, milk);
    expect(back.place, PantryPlace.fridge);
    expect(back.expiresOn, Day(2026, 12, 22));

    await openMilk();
    expect(find.text('Good until Tue 22 Dec'), findsOneWidget);
    await tapText(tester, 'No date');
    expect(find.text('Milk has no date now'), findsOneWidget);
    expect((await itemRow(db, milk)).expiresOn, isNull);

    await openMilk();
    await tapText(tester, 'Delete');
    expect(find.text('Deleted Milk'), findsOneWidget);
    expect(find.text('Nothing here yet'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
  });

  testWidgets('"+": a typed line is added, the box clears and keeps the '
      'keyboard; ✕ takes it back out', (tester) async {
    final (db, _) = await pumpPantry(tester);
    await openPantry(tester);
    await tester.tap(find.byTooltip('Add to the pantry'));
    await tester.pumpAndSettle();
    expect(find.text('Add to the pantry'), findsOneWidget);
    // Nothing on the shopping list: straight to typing. The sheet's box,
    // not the Pantry's search behind it (D-089).
    Finder inSheet(Finder f) =>
        find.descendant(of: find.byType(BottomSheet), matching: f);
    final field = inSheet(find.byType(EditableText));
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);

    await tester.enterText(
      inSheet(find.byType(TextField)),
      '2 lb chicken thighs',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Chicken thighs · 2 lb'), findsOneWidget);
    expect(find.text('In the fridge · Use by tomorrow'), findsOneWidget);
    expect(tester.widget<EditableText>(field).controller.text, isEmpty);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);

    await tester.enterText(inSheet(find.byType(TextField)), 'a dozen eggs');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Eggs · 12'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Chicken thighs'));
    await tester.pumpAndSettle();
    expect(find.text('Chicken thighs · 2 lb'), findsNothing);
    expect((await PantryRepository(db).items()).map((i) => i.name), ['eggs']);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Eggs'), findsOneWidget);
  });

  testWidgets('"+": chips with the shopping list\'s items add one with its '
      'amount, into the freezer when the list says so; they stay put, and a '
      'second tap takes it back out', (tester) async {
    final (db, chili) = await pumpPantry(tester);
    await planChili(db, chili, thursday);
    // Ticked at the shop: its chip comes first.
    await ShoppingRepository(db).setTicked(Day(2026, 12, 20), 'onion', true);
    await openPantry(tester);
    await tester.tap(find.byTooltip('Add to the pantry'));
    await tester.pumpAndSettle();
    expect(find.text('From the shopping list'), findsOneWidget);
    expect(
      find.text('Tap what you bought: what you ticked comes first'),
      findsOneWidget,
    );
    // Cloves are the recipe's, not what's bought: the name alone.
    final labels = [
      for (final c in tester.widgetList<FilterChip>(find.byType(FilterChip)))
        (c.label as Text).data,
    ];
    expect(labels, ['Onion · 1', 'Garlic', 'Ground beef · 1 lb']);
    // Chips to tap: the keyboard waits.
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );

    bool selected(String label) => tester
        .widget<FilterChip>(find.widgetWithText(FilterChip, label))
        .selected;
    // Nothing moves under the finger: not the chip, not the ones after it.
    Map<String, Rect> where() => {
      for (final l in labels) l!: tester.getRect(find.text(l)),
    };
    final before = where();
    await tapText(tester, 'Onion · 1');
    expect(selected('Onion · 1'), isTrue);
    expect(where(), before);
    await tapText(tester, 'Onion · 1');
    expect(selected('Onion · 1'), isFalse);

    await tapText(tester, 'Ground beef · 1 lb');
    expect(selected('Ground beef · 1 lb'), isTrue);
    expect(find.text('Just added'), findsNothing);
    final beef = (await PantryRepository(db).items()).single;
    expect(
      (beef.quantity, beef.unit, beef.place),
      (1.0, 'lb', PantryPlace.freezer),
    );
    // Garlic came home as a head, not the recipe's 2 cloves: "some".
    await tapText(tester, 'Garlic');
    final garlic = (await PantryRepository(db).items()).last;
    expect((garlic.name, garlic.quantity), ('Garlic', null));

    // A second tap: a mistake, taken back out.
    await tapText(tester, 'Ground beef · 1 lb');
    expect(selected('Ground beef · 1 lb'), isFalse);
    expect((await PantryRepository(db).items()).map((i) => i.name), ['Garlic']);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    // The beef is back on the list; the onion is ticked, the garlic home.
    expect(find.text('Shopping day was Mon 14 · 1 to buy'), findsOneWidget);
    expect(rowWith('Ground beef', 'Chili · Freeze it'), findsOneWidget);
  });
}

void countMadeTests() {
  testWidgets('More: "Count meals as made" turns on from today', (
    tester,
  ) async {
    final (db, _) = await pumpPantry(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(SwitchListTile, 'Auto-mark meals as made');
    // Below the fold since More got its Account row (5b).
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(await SettingsRepository(db).autoMadeSinceDay(), Day(2026, 12, 15));
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(await SettingsRepository(db).autoMadeSinceDay(), isNull);
  });

  testWidgets('with it on, past meals count as made when the app starts and '
      'when it comes back, and take their food', (tester) async {
    var time = DateTime(2026, 12, 15, 12);
    final db = testDatabase();
    await SettingsRepository(db).setAutoMadeSince(Day(2026, 12, 14));
    final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    final plans = PlanRepository(db, now: () => time);
    Future<String> dinner(int day) => plans.addMeal(
      day: Day(2026, 12, day),
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 4,
      people: 1,
    );
    final before = await dinner(13); // before the switch: never touched
    final mon = await dinner(14);
    final tue = await dinner(15);
    final pantry = PantryRepository(db, now: () => time);
    await pantry.add('3 onions');

    Future<MealStatus> status(String id) async => (await (db.select(
      db.plannedMeals,
    )..where((m) => m.id.equals(id))).getSingle()).status;

    await pumpApp(
      tester,
      db: db,
      overrides: [clockProvider.overrideWithValue(() => time)],
    );
    await tester.pumpAndSettle();
    expect(await status(before), MealStatus.planned);
    expect(await status(mon), MealStatus.made);
    expect(await status(tue), MealStatus.planned);
    expect((await pantry.items()).single.quantityLeft, closeTo(2, 1e-9));

    time = DateTime(2026, 12, 16, 9);
    resume(tester);
    await tester.pumpAndSettle();
    expect(await status(tue), MealStatus.made);
    expect((await pantry.items()).single.quantityLeft, closeTo(1, 1e-9));
  });
}

/// Finding things, and the same food bought twice (D-089).
void pantryFindTests() {
  testWidgets('as the Library: a search, then "Where" and "Food group" '
      'chips that open a sheet; a count line; nothing found clears', (
    tester,
  ) async {
    final (db, _) = await pumpPantry(tester);
    final pantry = PantryRepository(db, now: now);
    await pantry.add('1 gallon milk');
    await pantry.add('8 oz cheddar cheese');
    await pantry.add('2 lb frozen peas');
    await pantry.add('ground cumin');
    await pantry.add('rice');
    await openPantry(tester);

    /// Opens [menu]'s sheet, taps [picks] in it, then Done.
    Future<void> pick(String menu, List<String> picks) async {
      await tester.tap(find.widgetWithText(FilterChip, menu));
      await tester.pumpAndSettle();
      for (final p in picks) {
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.widgetWithText(FilterChip, p),
          ),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }

    for (final n in [
      'Milk',
      'Cheddar cheese',
      'Frozen peas',
      'Ground cumin',
      'Rice',
    ]) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(find.text('Clear filters'), findsNothing);

    await pick('Where', ['Fridge']);
    expect(find.widgetWithText(FilterChip, 'Fridge'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Frozen peas'), findsNothing);
    await pick('Fridge', ['Freezer']); // two places: either
    expect(find.widgetWithText(FilterChip, 'Where · 2'), findsOneWidget);
    expect(find.text('Frozen peas'), findsOneWidget);
    expect(find.text('Rice'), findsNothing);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);

    // Only the groups at home are offered.
    await tester.tap(find.widgetWithText(FilterChip, 'Food group'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Produce'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Dairy & eggs'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await pick('Food group', ['Spices & baking']);
    expect(find.text('Ground cumin'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    await pick('Spices & baking', ['Spices & baking', 'Dairy & eggs']);
    await pick('Where', ['Cupboard']); // dairy in the cupboard: none
    expect(find.text('Nothing like that at home'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'chee');
    await tester.pumpAndSettle();
    expect(find.text('Cheddar cheese'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    expect(find.text('1 item'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
  });

  testWidgets('the same food bought twice is one row; a swipe takes the one '
      'to use first; a tap lists each', (tester) async {
    final (db, _) = await pumpPantry(tester);
    final pantry = PantryRepository(db, now: now);
    final older = await pantry.addItem(
      '2% milk',
      quantity: 1,
      unit: 'gallon',
      addedOn: Day(2026, 12, 12),
    );
    final newer = await pantry.addItem(
      '2% milk',
      quantity: 1,
      unit: 'gallon',
      addedOn: Day(2026, 12, 15),
    );
    await openPantry(tester);

    expect(find.text('2% milk'), findsOneWidget);
    expect(find.text('2 gallons'), findsOneWidget);
    expect(find.text('Keeps until about Sat 19 · first of 2'), findsOneWidget);

    await tester.tap(find.text('2% milk'));
    await tester.pumpAndSettle();
    expect(find.text('1 gallon · added Sat 12 Dec'), findsOneWidget);
    expect(find.text('1 gallon · added Tue 15 Dec'), findsOneWidget);
    await tester.tap(find.text('1 gallon · added Tue 15 Dec'));
    await tester.pumpAndSettle();
    expect(find.text('How much is left'), findsOneWidget);
    await tapText(tester, '½');
    expect((await itemRow(db, newer)).shareLeft, 0.5);
    expect(find.text('1½ gallons'), findsOneWidget);

    await tester.drag(find.text('2% milk'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect((await itemRow(db, older)).goneReason, PantryGone.used);
    expect((await itemRow(db, newer)).goneAt, isNull);
    expect(find.text('2% milk'), findsOneWidget);
    expect(find.text('about ½ of 1 gallon'), findsOneWidget);
  });
}
