import 'package:flutter/material.dart';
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
/// before it starts. Opened on More → Calendar.
Future<(AppDatabase, String)> pumpCalendar(
  WidgetTester tester, {
  Future<void> Function(AppDatabase db, String chili)? before,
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
  await pumpApp(tester, db: db, overrides: [clock]);
  await tester.tap(navTab('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Calendar'));
  await tester.pumpAndSettle();
  return (db, chili);
}

Future<void> pick(WidgetTester tester, Day d) async {
  await tester.tap(cell(d));
  await tester.pumpAndSettle();
}

/// Taps the day's entry (or a sheet's tile) titled [title].
Future<void> tapTile(WidgetTester tester, String title) async {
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
    expect(
      find.text('Nothing logged. Tap + to add what you ate.'),
      findsOneWidget,
    );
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
    expect(
      find.text('Nothing logged. Tap + to add what you ate.'),
      findsOneWidget,
    );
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
    await tester.enterText(find.byType(TextField), '1 apple');
    await tester.pumpAndSettle();
    await tapTile(tester, 'Add “1 apple”');
    expect(find.text("Added 1 apple to today's snack"), findsOneWidget);
    expect(inTotals('≈ ${kcalText(apple.kcal!)}'), findsOneWidget);

    await tapAdd(tester, MealSlot.lunch);
    await tester.enterText(find.byType(TextField), 'Chipotle bowl');
    await tester.pumpAndSettle();
    expect(find.textContaining('Add “Chipotle bowl”'), findsOneWidget);
    await tapTile(tester, 'Add “Chipotle bowl” with your own numbers');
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
    await tester.enterText(find.byType(TextField), 'chil');
    await tester.pumpAndSettle();
    await tapTile(tester, 'Chili');
    expect(find.text("Added Chili to today's lunch"), findsOneWidget);
    expect(inTotals('≈ ${kcalText(n.kcal! + 5)}'), findsOneWidget);
  });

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

  testWidgets("the page's end clears the phone's navigation buttons", (
    tester,
  ) async {
    await pumpCalendar(tester);
    final list = tester.widget<ListView>(
      find
          .descendant(
            of: find.byType(CalendarScreen),
            matching: find.byType(ListView),
          )
          .first,
    );
    // pumpApp's 48 dp bottom inset, plus the list's own 24.
    expect(list.padding!.resolve(TextDirection.ltr).bottom, 72);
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
