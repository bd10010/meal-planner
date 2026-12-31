import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/log/day_log.dart';
import 'package:meal_planner/domain/nutrition/display.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/features/calendar/calendar_screen.dart';
import 'package:meal_planner/features/calendar/log_sheets.dart';

import '../helpers.dart';

/// Tuesday 22 December 2026, noon. One period, Mon 21 – Sun 27 (shopped
/// Mon 21).
DateTime now() => DateTime(2026, 12, 22, 12);
final clock = clockProvider.overrideWithValue(now);
final sun = Day(2026, 12, 20);
final mon = Day(2026, 12, 21);
final tue = Day(2026, 12, 22);
final wed = Day(2026, 12, 23);

Finder cell(Day d) => find.byWidgetPredicate((w) => w is DayCell && w.day == d);

/// Text inside the picked day's totals card.
Finder inTotals(String text) =>
    find.descendant(of: find.byType(DayTotals), matching: find.text(text));

Future<String> meal(
  AppDatabase db,
  Day day,
  String recipeId, {
  MealSlot slot = MealSlot.dinner,
}) => PlanRepository(
  db,
  now: now,
).addMeal(day: day, slot: slot, recipeId: recipeId, servings: 2, people: 1);

/// The app with the period and Chili in the library; [before] adds more
/// before it starts. Opened on the Plan tab's Month view (D-101).
Future<(AppDatabase, String)> pumpCalendar(
  WidgetTester tester, {
  Future<void> Function(AppDatabase db, String chili)? before,
  List<Override> overrides = const [],
}) async {
  final db = testDatabase();
  await PeriodRepository(
    db,
    PlanRepository(db),
  ).addPeriod(mon, Day(2026, 12, 27));
  final chili = await addRecipe(
    db,
    'Chili',
    ingredients: '1 lb ground beef\n1 can black beans\n1 onion',
    servings: 4,
  );
  await before?.call(db, chili);
  await pumpApp(tester, db: db, overrides: [clock, ...overrides]);
  await openMonth(tester);
  return (db, chili);
}

Future<void> pick(WidgetTester tester, Day d) async {
  await tester.tap(cell(d));
  await tester.pumpAndSettle();
}

/// Taps the day's entry (or a sheet's tile) titled [title].
Future<void> tapTile(WidgetTester tester, String title) async {
  // Let the last snack go: on the Plan tab it sits over the day's lower
  // entries.
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  final tile = find.widgetWithText(ListTile, title);
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> tapAdd(WidgetTester tester, MealSlot slot) async {
  // Let the last snack go: it sits over the day's lower "+" buttons.
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  final add = find.byTooltip('Add to ${slot.label.toLowerCase()}');
  await tester.ensureVisible(add);
  await tester.pumpAndSettle();
  await tester.tap(add);
  await tester.pumpAndSettle();
}

Future<FoodNumbers> numbersOf(AppDatabase db, String recipeId) async =>
    (await FoodLogRepository(db).recipeNumbers({recipeId}))[recipeId]!.$1;

void main() {
  testWidgets('the month, today, shopping days, eaten and planned days', (
    tester,
  ) async {
    final (db, chili) = await pumpCalendar(
      tester,
      before: (db, chili) async {
        await meal(db, mon, chili);
        await meal(db, wed, chili);
      },
    );
    final n = await numbersOf(db, chili);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Today · Tue 22 Dec'), findsOneWidget);
    // Nothing in the day: no totals, and no card saying so (D-425).
    expect(find.byType(DayTotals), findsNothing);
    expect(
      find.descendant(
        of: cell(mon),
        matching: find.byIcon(Icons.shopping_cart),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: cell(tue),
        matching: find.byIcon(Icons.shopping_cart),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: cell(mon), matching: find.text(kcalNumber(n.kcal!))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell(wed), matching: find.text(kcalNumber(n.kcal!))),
      findsOneWidget,
      reason: 'planned calories on a day to come',
    );

    await pick(tester, mon);
    expect(find.text('Mon 21 Dec'), findsOneWidget);
    expect(inTotals('Eaten'), findsOneWidget);
    expect(inTotals('≈ ${kcalText(n.kcal!)}'), findsOneWidget);
    expect(find.text(entryLineFor(n, 1)), findsOneWidget);

    await pick(tester, wed);
    expect(inTotals('Planned'), findsOneWidget);
    expect(find.text('Planned · ${entryLineFor(n, 1)}'), findsOneWidget);

    // Next month, then Today.
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Today · Tue 22 Dec'), findsOneWidget);
  });

  testWidgets('a planned meal: Ate half, Skipped with Undo', (tester) async {
    final (db, chili) = await pumpCalendar(
      tester,
      before: (db, chili) => meal(db, mon, chili),
    );
    final n = await numbersOf(db, chili);
    await pick(tester, mon);
    await tapTile(tester, 'Chili');
    expect(find.text('How much did you eat?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '½ serving'));
    await tester.pumpAndSettle();
    expect(find.text('Chili: ½ serving'), findsOneWidget);
    expect(inTotals('≈ ${kcalText(n.kcal! / 2)}'), findsOneWidget);
    expect(find.text(entryLineFor(n, 0.5)), findsOneWidget);

    await tapTile(tester, 'Chili');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Skipped'));
    await tester.pumpAndSettle();
    expect(find.text('Chili: skipped'), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget);
    // Nothing in the day: no totals, and no card saying so (D-425).
    expect(find.byType(DayTotals), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(inTotals('≈ ${kcalText(n.kcal! / 2)}'), findsOneWidget);
  });

  testWidgets('add food: typed, with own numbers, then delete with Undo', (
    tester,
  ) async {
    final (db, _) = await pumpCalendar(tester);
    final apple = FoodLogRepository.readTyped('1 apple')!.numbers;

    await tapAdd(tester, MealSlot.snack);
    await tester.enterText(find.byKey(const Key('log-name')), '1 apple');
    await tester.pumpAndSettle();
    // What it comes to wraps only between items (L-114).
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining(
          RegExp('^≈\u00a0[0-9]+\u00a0kcal · <?[0-9]+\u00a0g protein'),
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text("Added 1 apple to today's snack"), findsOneWidget);
    expect(inTotals('≈ ${kcalText(apple.kcal!)}'), findsOneWidget);

    await tapAdd(tester, MealSlot.lunch);
    await tester.enterText(find.byKey(const Key('log-name')), 'Chipotle bowl');
    await tester.pumpAndSettle();
    expect(find.text('No nutrition for “Chipotle bowl” yet.'), findsOneWidget);
    await tester.tap(find.text('Type its numbers'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Calories'), '900');
    await tester.enterText(find.widgetWithText(TextField, 'Protein'), '45');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text("Added Chipotle bowl to today's lunch"), findsOneWidget);
    expect(inTotals('≈ ${kcalText(apple.kcal! + 900)}'), findsOneWidget);
    expect(find.text('900 kcal · 45 g protein'), findsOneWidget);

    await tapTile(tester, 'Chipotle bowl');
    await tester.ensureVisible(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted Chipotle bowl'), findsOneWidget);
    expect(inTotals('≈ ${kcalText(apple.kcal!)}'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(inTotals('≈ ${kcalText(apple.kcal! + 900)}'), findsOneWidget);

    // It's offered again next time, as a recent.
    await tapAdd(tester, MealSlot.dinner);
    final recent = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.widgetWithText(ListTile, 'Chipotle bowl'),
    );
    expect(recent, findsOneWidget);
    await tester.tap(recent);
    await tester.pumpAndSettle();
    expect(find.text("Added Chipotle bowl to today's dinner"), findsOneWidget);
    final rows = await db.select(db.foodLog).get();
    expect(rows.length, 3);
  });

  testWidgets("a recipe off the plan, and Same as yesterday's breakfast", (
    tester,
  ) async {
    final (db, chili) = await pumpCalendar(
      tester,
      before: (db, chili) => FoodLogRepository(db).addFood(
        day: mon,
        slot: MealSlot.breakfast,
        name: 'Coffee',
        numbers: const FoodNumbers(kcal: 5),
      ),
    );
    final n = await numbersOf(db, chili);

    await tapAdd(tester, MealSlot.breakfast);
    await tapTile(tester, "Same as yesterday's breakfast");
    expect(
      find.text("Added yesterday's breakfast to today's breakfast"),
      findsOneWidget,
    );
    expect(inTotals('≈ ${kcalText(5)}'), findsOneWidget);

    await tapAdd(tester, MealSlot.lunch);
    await tester.enterText(find.byKey(const Key('log-name')), 'chil');
    await tester.pumpAndSettle();
    await tapTile(tester, 'Chili');
    expect(find.text("Added Chili to today's lunch"), findsOneWidget);
    expect(inTotals('≈ ${kcalText(n.kcal! + 5)}'), findsOneWidget);
  });

  testWidgets(
    'add food: two typed with Add another, saved as a recipe (D-107)',
    (tester) async {
      final (db, _) = await pumpCalendar(tester);
      await tapAdd(tester, MealSlot.lunch);
      final name = find.byKey(const Key('log-name'));
      final node = tester.widget<TextField>(name).focusNode!;
      bool typing() => node.hasFocus;
      // No keyboard at first: it would hide the one-tap choices.
      expect(typing(), isFalse);
      await tester.enterText(name, '2 slices bread');
      await tester.pumpAndSettle();
      // Focus must never drop on the way, not only come back: on the phone
      // the keyboard closing for a moment ends it (KeyboardFocusGuard), and
      // tests have no keyboard (L-118).
      var dropped = 0;
      node.addListener(() => node.hasFocus ? null : dropped++);
      final editable = find.descendant(
        of: name,
        matching: find.byType(EditableText),
      );
      final box = tester.state(editable);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add another'));
      await tester.pumpAndSettle();
      // The "Added:" row showed up above the boxes; the same box stays.
      expect(tester.state(editable), same(box));
      expect(typing(), isTrue);
      await tester.enterText(name, '2 tbsp peanut butter');
      await tester.pumpAndSettle();
      // The keyboard's Enter adds it too, and keeps the keyboard.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(typing(), isTrue);
      expect(dropped, 0);
      expect(find.widgetWithText(InputChip, '2 slices bread'), findsOneWidget);
      expect(
        find.widgetWithText(InputChip, '2 tbsp peanut butter'),
        findsOneWidget,
      );
      expect((await db.select(db.foodLog).get()).length, 2);

      await tester.tap(find.text('Save as a recipe'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'PB toast',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Saved “PB toast” as a recipe:'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(find.text("Added PB toast to today's lunch"), findsOneWidget);

      final part = (await (db.select(
        db.recipes,
      )..where((r) => r.title.equals('PB toast'))).get()).single;
      expect(part.servings, 1);
      final lines = await (db.select(
        db.recipeIngredients,
      )..where((i) => i.recipeId.equals(part.id))).get();
      expect(lines.length, 2);
      final rows = await (db.select(
        db.foodLog,
      )..where((r) => r.deletedAt.isNull())).get();
      expect(rows.single.recipeId, part.id);

      // Next time it's one tap, among what was added before.
      await tapAdd(tester, MealSlot.dinner);
      expect(find.text('Your meal parts'), findsNothing);
      expect(find.text('Recent'), findsOneWidget);
      final tile = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.widgetWithText(ListTile, 'PB toast'),
      );
      await tester.tap(tile.first);
      await tester.pumpAndSettle();
      expect(find.text("Added PB toast to today's dinner"), findsOneWidget);

      // It's a recipe like any other: its entry says so.
      await tester.pump(const Duration(seconds: 6)); // the snack goes
      await tester.pumpAndSettle();
      final entry = find.widgetWithText(ListTile, 'PB toast').first;
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.text('Open recipe'), findsOneWidget);
      expect(find.text('Open meal part'), findsNothing);
    },
  );

  testWidgets('starting the app keeps the numbers of past meals', (
    tester,
  ) async {
    final (db, _) = await pumpCalendar(
      tester,
      before: (db, chili) async {
        await meal(db, sun, chili);
        await meal(db, tue, chili);
      },
    );
    final rows = await db.select(db.foodLog).get();
    expect(rows.single.day, sun);
  });

  test("an entry says it's leftovers, not a dish to cook", () {
    LogEntry entry(MealMode mode) => LogEntry(
      slot: MealSlot.dinner,
      title: 'Chili',
      state: EntryState.eaten,
      servings: 1,
      perServing: const FoodNumbers(kcal: 520, protein: 41),
      mealId: 'm',
      recipeId: 'r',
      mode: mode,
    );
    expect(
      entryLine(entry(MealMode.leftovers)),
      'Leftovers · 1 serving · 520 kcal · 41 g protein',
    );
    expect(
      entryLine(entry(MealMode.cook)),
      '1 serving · 520 kcal · 41 g protein',
    );
  });

  testWidgets('the numbers form shows estimates rounded, not 12.56 g', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NumbersForm(
            initial: const FoodNumbers(
              kcal: 143.4,
              protein: 12.56,
              fat: 9.02,
              carbs: 0.72,
              cents: 39,
            ),
            action: 'Save',
            onSave: (_) {},
          ),
        ),
      ),
    );
    String box(String label) => tester
        .widget<TextField>(find.widgetWithText(TextField, label))
        .controller!
        .text;
    expect(box('Calories'), '143');
    expect(box('Protein'), '12.6');
    expect(box('Fat'), '9');
    expect(box('Carbs'), '0.7');
    expect(box('Cost'), '0.39');
  });

  testWidgets('the Plan tab switches between the period and the month '
      '(D-101); the choice stays while moving between tabs', (tester) async {
    final db = testDatabase();
    await PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(mon, Day(2026, 12, 27));
    await pumpApp(tester, db: db, overrides: [clock]);
    bool on(String view) =>
        tester.getSemantics(planView(view)).flagsCollection.isSelected ==
        Tristate.isTrue;

    // The app starts on the period: its bar, no month grid.
    expect((on('List'), on('Month')), (true, false));
    // The switch is at the right, off the title, each half easy to hit.
    final title = tester.getRect(visibleTitle('Meal plan'));
    final month = tester.getRect(planView('Month'));
    expect(month.left, greaterThan(title.right + 60));
    expect(month.height, greaterThanOrEqualTo(48));
    expect(find.byTooltip('Period options'), findsOneWidget);
    expect(find.byType(DayCell), findsNothing);

    await openMonth(tester);
    expect((on('List'), on('Month')), (false, true));
    // Another tap on the same spot goes back (D-450).
    expect(tester.getRect(planView('List')).contains(month.center), isTrue);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Today · Tue 22 Dec'), findsOneWidget);
    expect(find.byTooltip('Period options'), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);
    // "Plan meals" would cover the "+" buttons at the right edge.
    expect(find.text('Plan meals'), findsNothing);

    // Another month: "Today" joins the bar and the title still fits.
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Today'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Today'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);

    // Away to Shopping and back: still the month.
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    expect((on('List'), on('Month')), (false, true));
    expect(find.text('December 2026'), findsOneWidget);

    // More no longer has its own Calendar row.
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Calendar'), findsNothing);
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();

    await tester.tap(planView('List'));
    await tester.pumpAndSettle();
    expect((on('List'), on('Month')), (true, false));
    expect(find.byTooltip('Period options'), findsOneWidget);
    expect(find.byType(DayCell), findsNothing);
    expect(find.text('Plan meals'), findsOneWidget);
  });

  testWidgets("the month's end stays above the tab bar", (tester) async {
    // On the Plan tab the tab bar sits over the phone's navigation
    // buttons, so the list needs only its own 24 dp (L-100 still holds:
    // the view adds the bottom inset wherever it has one).
    await pumpCalendar(tester);
    final view = find.byType(CalendarView);
    final list = tester.widget<ListView>(
      find.descendant(of: view, matching: find.byType(ListView)).first,
    );
    expect(list.padding!.resolve(TextDirection.ltr).bottom, 24);
    expect(
      tester.getRect(view).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
    );
  });
}

/// The entry's line under its name, as `entryLine` makes it.
String entryLineFor(FoodNumbers n, double servings) => entryLine(
  LogEntry(
    slot: MealSlot.dinner,
    title: '',
    state: EntryState.eaten,
    servings: servings,
    perServing: n,
    mealId: 'm',
    recipeId: 'r',
  ),
);
