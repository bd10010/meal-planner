import 'package:drift/drift.dart' show Value;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/periods.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/features/plan/day_totals.dart';
import 'package:meal_planner/features/plan/plan_format.dart';
import 'package:meal_planner/features/plan/plan_screen.dart';
import 'package:meal_planner/features/recipe/recipe_screen.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon.
final today = Day(2026, 12, 15);
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));

Future<AppDatabase> pumpPlan(WidgetTester tester) =>
    pumpApp(tester, overrides: [clock]);

/// The same at 8 am: breakfast isn't over yet, so what's added to it is
/// still to be made (D-455).
Future<AppDatabase> pumpPlanEarly(WidgetTester tester) => pumpApp(
  tester,
  overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 8))],
);

/// Adds the shopping period [from]…[to] (days of December 2026).
Future<ShoppingPeriod> addPeriod(AppDatabase db, int from, int to) =>
    PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(Day(2026, 12, from), Day(2026, 12, to));

ChoiceChip choiceChip(WidgetTester tester, String label) =>
    tester.widget(find.widgetWithText(ChoiceChip, label));

/// The meal-plan list's text, not the bottom bar's ("Shopping").
Finder inList(String text) => find.descendant(
  of: find.byType(CustomScrollView),
  matching: find.text(text, skipOffstage: false),
);

/// A day's heading row ("Sun 20 Dec" … 🛒 Shopping +).
Finder dayRow(String heading) =>
    find.ancestor(of: find.text(heading), matching: find.byType(Row)).first;

/// A day's section: its heading, badges and dishes.
Finder dayColumn(String heading) =>
    find.ancestor(of: find.text(heading), matching: find.byType(Column)).first;

/// The day [heading]'s row of numbers as shown: "Calories 600 · Protein
/// 40 g"; null without one (D-304).
String? dayNumbersShown(WidgetTester tester, String heading) {
  final row = find.descendant(
    of: dayColumn(heading),
    matching: find.byType(DayTotalsRow),
  );
  final texts = [
    for (final t in tester.widgetList<Text>(
      find.descendant(of: row, matching: find.byType(Text)),
    ))
      t.data!,
  ];
  if (texts.length < 2) return texts.firstOrNull;
  return [
    for (var i = 0; i < texts.length; i += 2) '${texts[i]} ${texts[i + 1]}',
  ].join(' · ');
}

/// [text] in the day [heading]'s section.
Finder inDay(String heading, String text) =>
    find.descendant(of: dayColumn(heading), matching: find.text(text));

/// Presses and holds [dish] until it lifts, then moves a little: a drag
/// only looks for targets once the finger moves after the lift.
Future<TestGesture> lift(WidgetTester tester, Finder dish) async {
  final g = await tester.startGesture(tester.getCenter(dish));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  await g.moveBy(const Offset(0, 30));
  await tester.pump();
  return g;
}

/// The meals that aren't deleted, by id.
Future<Map<String, PlannedMeal>> liveMeals(AppDatabase db) async => {
  for (final m in await (db.select(
    db.plannedMeals,
  )..where((m) => m.deletedAt.isNull())).get())
    m.id: m,
};

/// The "Feeds N people" badge.
Finder feeds(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label,
);

/// Taps a chip in an open sheet, scrolling it into view first (L-025).
Future<void> tapChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(ChoiceChip, label);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no shopping period: the way to make one; a new period shows '
      'its days, the first a shopping day', (tester) async {
    await pumpPlan(tester);
    expect(find.text('Plan by shopping period'), findsOneWidget);
    await tester.tap(find.text('New shopping period'));
    await tester.pumpAndSettle();

    // Starts today, a week long; 3 days instead.
    expect(find.text('First day'), findsOneWidget);
    expect(find.text('Tue 15 Dec'), findsOneWidget);
    expect(find.text('Mon 21 Dec'), findsOneWidget);
    expect(choiceChip(tester, '1 week').selected, isTrue);
    await tapChip(tester, '3 days');
    expect(find.text('Thu 17 Dec'), findsOneWidget);
    expect(find.text('3 days: Tue 15 – Thu 17'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Tue 15 – Thu 17'), findsOneWidget);
    // No help card above the days (D-425): their "+" is right there.
    expect(find.text('Nothing planned yet'), findsNothing);
    expect(find.byTooltip("Add today's dinner"), findsOneWidget);
    expect(find.text('Today · Tue 15 Dec'), findsOneWidget);
    expect(
      find.descendant(
        of: dayRow('Today · Tue 15 Dec'),
        matching: find.text('Shopping'),
      ),
      findsOneWidget,
    );
    expect(inList('Shopping'), findsOneWidget);
    await scrollTo(tester, find.text('Thu 17 Dec'));
    expect(find.text('Thu 17 Dec'), findsOneWidget);
    expect(find.text('Fri 18 Dec', skipOffstage: false), findsNothing);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Next period'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('the dates list every period and make new ones; the arrows '
      'switch; the period under way starts at today', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 13, 19);
    await tester.pumpAndSettle();
    expect(find.text('Sun 13 – Sat 19'), findsOneWidget);
    // Today first; the days before it are above, a scroll away.
    expect(
      tester.getTopLeft(find.text('Today · Tue 15 Dec')).dy,
      lessThan(tester.getTopLeft(find.text('Tomorrow · Wed 16 Dec')).dy),
    );
    expect(find.text('Sun 13 Dec'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('Sun 13 Dec'), findsOneWidget);

    await tester.tap(find.text('Sun 13 – Sat 19'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping periods'), findsOneWidget);
    expect(find.text('Now · 7 days · shopped Sun 13 Dec'), findsOneWidget);
    await tester.tap(find.text('New shopping period'));
    await tester.pumpAndSettle();
    // The day after the last period, a week.
    expect(find.text('Sun 20 Dec'), findsOneWidget);
    expect(find.text('Sat 26 Dec'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Sun 20 – Sat 26'), findsOneWidget);
    expect(find.text('Sun 20 Dec'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous period'));
    await tester.pumpAndSettle();
    expect(find.text('Sun 13 – Sat 19'), findsOneWidget);
    await tester.tap(find.byTooltip('Next period'));
    await tester.pumpAndSettle();
    expect(find.text('Sun 20 – Sat 26'), findsOneWidget);

    // From the list, too.
    await tester.tap(find.text('Sun 20 – Sat 26'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sun 13 – Sat 19').last);
    await tester.pumpAndSettle();
    expect(find.text('Shopping periods'), findsNothing);
    expect(find.text('Today · Tue 15 Dec'), findsOneWidget);
  });

  testWidgets('"Today" is in the bar only while today is off the screen '
      '(D-465): scrolled down, scrolled up, or in another period', (
    tester,
  ) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 5, 24);
    await addPeriod(db, 25, 31);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(TextButton, 'Today');
    final list = find.byType(CustomScrollView);
    final heading = find.text('Today · Tue 15 Dec');
    final top = tester.getTopLeft(heading).dy;
    expect(button, findsNothing);

    // A little down or up: today is still there.
    for (final by in [-40.0, 200.0]) {
      await tester.drag(list, Offset(0, by));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(heading).dy, isNot(top));
      expect(button, findsNothing);
    }

    await tester.drag(list, const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(heading, findsNothing);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(heading).dy, top);
    expect(button, findsNothing);

    // Up, in the days before.
    await tester.drag(list, const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(heading, findsNothing);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(heading).dy, top);
    expect(button, findsNothing);

    // Scrolled away and then on to the next period: back to today's, at
    // today.
    await tester.drag(list, const Offset(0, -1200));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next period'));
    await tester.pumpAndSettle();
    expect(find.text('Fri 25 – Thu 31'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Sat 5 – Thu 24'), findsOneWidget);
    expect(tester.getTopLeft(heading).dy, top);
    expect(button, findsNothing);

    // Away, to Month and back: the list starts at today again.
    await tester.drag(list, const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    await openMonth(tester);
    expect(button, findsNothing);
    await tester.tap(planView('List'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(heading).dy, top);
    expect(button, findsNothing);
  });

  testWidgets('no "Today" in the bar when no period has today', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 1, 7);
    await addPeriod(db, 20, 26);
    await tester.pumpAndSettle();
    expect(find.text('Sun 20 – Sat 26'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Today'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Today'), findsNothing);
    await tester.tap(find.byTooltip('Previous period'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Today'), findsNothing);
  });

  testWidgets("a period's options: change dates (meals outside go, with "
      'Undo), an overlap is refused, clear all meals, delete the period', (
    tester,
  ) async {
    final db = await pumpPlan(tester);
    final p = await addPeriod(db, 15, 21);
    await addPeriod(db, 22, 28);
    final chili = await addRecipe(db, 'Chili');
    final plans = PlanRepository(db);
    for (final day in [today, Day(2026, 12, 20)]) {
      await plans.addMeal(
        day: day,
        slot: MealSlot.dinner,
        recipeId: chili,
        servings: 1,
        people: 1,
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('Tue 15 – Mon 21'), findsOneWidget);

    Future<void> menu(String item) async {
      await tester.tap(find.byTooltip('Period options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    // Two weeks would run into the next period.
    await menu('Change dates');
    await tapChip(tester, '2 weeks');
    expect(
      find.text("Overlaps Tue 22 – Mon 28: shopping periods can't share days."),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );
    // Three days: Sunday's meal would go.
    await tapChip(tester, '3 days');
    expect(
      find.text('1 meal on the days left out will be deleted.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Now Tue 15 – Thu 17 · deleted 1 meal'), findsOneWidget);
    expect(find.text('Tue 15 – Thu 17'), findsOneWidget);
    expect(find.text('Chili'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Tue 15 – Mon 21'), findsOneWidget);
    expect(find.text('Chili'), findsOneWidget);
    expect(await liveMeals(db), hasLength(2));

    await menu('Clear all meals');
    expect(find.text('Cleared 2 meals'), findsOneWidget);
    expect(find.text('Chili', skipOffstage: false), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsOneWidget);
    expect(await liveMeals(db), hasLength(2));

    await menu('Delete period');
    expect(find.text('Deleted Tue 15 – Mon 21 and 2 meals'), findsOneWidget);
    // The next one shows.
    expect(find.text('Tue 22 – Mon 28'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Tue 15 – Mon 21'), findsOneWidget);
    expect((await PeriodRepository(db, plans).periods()).first.id, p.id);
  });

  testWidgets('each period in the list has ⋮: delete with Undo, change '
      'dates, also for one that is over (D-056)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 6, 12);
    final now = await addPeriod(db, 13, 19);
    final next = await addPeriod(db, 20, 26);
    final plans = PlanRepository(db);
    await plans.addMeal(
      day: Day(2026, 12, 11),
      slot: MealSlot.dinner,
      recipeId: await addRecipe(db, 'Chili'),
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    expect(find.text('Sun 13 – Sat 19'), findsOneWidget);

    Future<void> rowMenu(String range, String item) async {
      await tester.tap(find.text('Sun 13 – Sat 19'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Options for $range'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    // The next period, not the one shown: deleted, the tab stays put.
    await rowMenu('Sun 20 – Sat 26', 'Delete period');
    expect(find.text('Shopping periods'), findsNothing);
    expect(find.text('Deleted Sun 20 – Sat 26'), findsOneWidget);
    expect(find.text('Sun 13 – Sat 19'), findsOneWidget);
    expect((await PeriodRepository(db, plans).periods()).map((p) => p.id), [
      isNot(next.id),
      now.id,
    ]);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(
      (await PeriodRepository(db, plans).periods()).map((p) => p.id),
      contains(next.id),
    );
    expect(find.text('Sun 13 – Sat 19'), findsOneWidget);

    // One that's over, under "Earlier": its meal on Fri 11 counts.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await rowMenu('Sun 6 – Sat 12', 'Change dates');
    expect(find.text('Change dates'), findsOneWidget);
    await tapChip(tester, '3 days');
    expect(
      find.text('1 meal on the days left out will be deleted.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Now Sun 6 – Tue 8 · deleted 1 meal'), findsOneWidget);
    expect(await liveMeals(db), isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await liveMeals(db), hasLength(1));
  });

  testWidgets('a new first day moves a new period; on Change dates it keeps '
      'the last day, and the meals at the end', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 15, 21);
    final chili = await addRecipe(db, 'Chili');
    await PlanRepository(db).addMeal(
      day: Day(2026, 12, 21),
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();

    /// Picks the [day] of December in the date picker of the row [label].
    Future<void> pickDay(String label, int day) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('$day'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    Future<void> changeDates() async {
      await tester.tap(find.byTooltip('Period options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change dates'));
      await tester.pumpAndSettle();
    }

    // Shopped a day early: the period starts Monday, Monday's meal stays.
    await changeDates();
    await pickDay('First day', 14);
    expect(find.text('8 days: Mon 14 – Mon 21'), findsOneWidget);
    expect(find.textContaining('will be deleted'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Now Mon 14 – Mon 21'), findsOneWidget);
    expect(find.text('Mon 14 – Mon 21'), findsOneWidget);

    // Past the last day, the period moves after all.
    await changeDates();
    await pickDay('First day', 23);
    expect(find.text('8 days: Wed 23 – Wed 30'), findsOneWidget);
    expect(
      find.text('1 meal on the days left out will be deleted.'),
      findsOneWidget,
    );
    await pressBack(tester);
    expect(find.text('Change dates'), findsNothing);
    expect(find.text('Mon 14 – Mon 21'), findsOneWidget);

    // A new period moves as a whole: still a week.
    await tester.tap(find.text('Mon 14 – Mon 21'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New shopping period'));
    await tester.pumpAndSettle();
    expect(find.text('7 days: Tue 22 – Mon 28'), findsOneWidget);
    await pickDay('First day', 24);
    expect(find.text('7 days: Thu 24 – Wed 30'), findsOneWidget);
  });

  testWidgets('with no period from today on, adding a meal offers to make '
      'one first', (tester) async {
    final db = await pumpPlan(tester);
    await addRecipe(db, 'Chili');
    await openLibrary(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Add to plan'));
    await tester.tap(find.text('Add to plan'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No shopping period from today on. Make one to plan its meals.',
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('New shopping period…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(choiceChip(tester, 'Today').selected, isTrue);
    expect(find.widgetWithText(ChoiceChip, 'Mon 21'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text("Added Chili to today's dinner"), findsOneWidget);
  });

  testWidgets("a dish added to today's breakfast at noon was eaten already: "
      'made at once, off the pantry and not on the shopping list; "Not yet" '
      'plans it instead (D-455)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Boiled egg', ingredients: '1 egg', servings: 1);
    final pantry = PantryRepository(db, now: () => DateTime(2026, 12, 15, 12));
    await pantry.add('12 eggs');
    Future<double> eggsLeft() async => (await pantry.items()).single.left;
    await tester.pumpAndSettle();

    Future<void> add(String meal) async {
      final plus = find.descendant(
        of: dayColumn('Today · Tue 15 Dec'),
        matching: find.byTooltip("Add today's $meal"),
      );
      await tester.ensureVisible(plus);
      await tester.pumpAndSettle();
      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Boiled egg'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }

    await add('breakfast');
    expect(
      find.text("Added Boiled egg to today's breakfast as already eaten"),
      findsOneWidget,
    );
    expect((await liveMeals(db)).values.single.status, MealStatus.made);
    expect(await eggsLeft(), closeTo(11 / 12, 0.001));

    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    expect((await liveMeals(db)).values.single.status, MealStatus.planned);
    expect(await eggsLeft(), closeTo(1, 0.001));

    // Dinner is still to come.
    await add('dinner');
    expect(find.text("Added Boiled egg to today's dinner"), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(
      (await liveMeals(db)).values.every((m) => m.status == MealStatus.planned),
      isTrue,
    );
  });

  testWidgets("a day's + adds a meal: the day and dinner are chosen, then the "
      'recipe; Undo takes it away', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Chili');
    await tester.pumpAndSettle();

    await scrollTo(tester, find.byTooltip('Add a meal on Thursday'));
    await tester.tap(find.byTooltip('Add a meal on Thursday'));
    await tester.pumpAndSettle();
    expect(find.text('Add a meal'), findsOneWidget);
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Thu 17').selected, isTrue);
    // The period's days from today on: not Monday, nor next week.
    expect(find.widgetWithText(ChoiceChip, 'Mon 14'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Mon 21'), findsNothing);
    expect(chip('Dinner').selected, isTrue);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text("For Thursday's dinner"), findsOneWidget);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text("Added Chili to Thursday's dinner"), findsOneWidget);
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.text('Thu 17 Dec'),
              matching: find.byType(Column),
            )
            .first,
        matching: find.text('Chili'),
      ),
      findsOneWidget,
    );
    expect(feeds('Feeds 1 person'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsNothing);
    expect(await liveMeals(db), isEmpty);
  });

  testWidgets("a meal with a dish has a + for more (D-121): sides first, "
      'single items too; each tap adds, a second takes it out; Done, then '
      'Undo takes them all away', (tester) async {
    final db = await pumpPlanEarly(tester);
    await addPeriod(db, 14, 20);
    final side = await tagId(db, 'Side');
    final eggs = await addRecipe(db, 'Scrambled eggs');
    await addRecipe(db, 'Toast', tagIds: {side});
    await addRecipe(db, 'Hash browns', tagIds: {side});
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Banana',
        per: parseFoodAmount('1 medium')!,
        kcal: 105,
        meals: const {MealSlot.breakfast},
      ),
    );
    final first = await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.breakfast,
      recipeId: eggs,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    const todayHeading = 'Today · Tue 15 Dec';
    // Breakfast has a dish: no empty row, but a "+" by its name.
    expect(find.byTooltip("Add today's breakfast"), findsNothing);
    await tester.tap(
      find.descendant(
        of: dayColumn(todayHeading),
        matching: find.byTooltip("Add to today's breakfast"),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("For today's breakfast"), findsOneWidget);

    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    // Sides first, then single items, then every recipe.
    final sides = tester.getTopLeft(inSheet('Sides')).dy;
    final items = tester.getTopLeft(inSheet('Simple foods')).dy;
    final all = tester.getTopLeft(inSheet('All recipes')).dy;
    expect(sides < items && items < all, isTrue);
    expect(tester.getTopLeft(inSheet('Toast').first).dy, lessThan(items));
    expect(inSheet('Banana'), findsOneWidget);

    await tester.tap(inSheet('Toast').first);
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Banana'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Hash browns').first);
    await tester.pumpAndSettle();
    // Each tap added at once; the sheet stays open.
    List<String?> breakfast() => [
      for (final m
          in tester
              .widgetList<Text>(
                find.descendant(
                  of: dayColumn(todayHeading),
                  matching: find.byType(Text),
                ),
              )
              .map((t) => t.data))
        if (const {
          'Scrambled eggs',
          'Toast',
          'Banana',
          'Hash browns',
        }.contains(m))
          m,
    ];
    expect(await liveMeals(db), hasLength(4));
    // A second tap takes it out again.
    await tester.tap(inSheet('Hash browns').first);
    await tester.pumpAndSettle();
    expect(await liveMeals(db), hasLength(3));

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      find.text("Added Toast and Banana to today's breakfast"),
      findsOneWidget,
    );
    expect(breakfast(), ['Scrambled eggs', 'Toast', 'Banana']);
    final live = (await liveMeals(db)).values;
    expect(live.every((m) => m.slot == MealSlot.breakfast), isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await liveMeals(db)).keys, [first]);
    expect(breakfast(), ['Scrambled eggs']);
  });

  testWidgets("each day shows what its food comes to, and it follows every "
      'dish added; a dish with no numbers shows as a "+", and a tap names it '
      '(D-240, D-304)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final recipes = RecipeRepository(db);
    final stew = await recipes.saveRecipe(
      const RecipeDraft(
        title: 'Beef stew',
        servings: 1,
        nutrition: ServingNutrition(kcal: 600, protein: 40, fat: 20, carbs: 50),
        costPerServingCents: 350,
      ),
    );
    final toast = await recipes.saveRecipe(
      const RecipeDraft(
        title: 'Toast',
        servings: 1,
        nutrition: ServingNutrition(kcal: 200, protein: 6, fat: 4, carbs: 30),
        costPerServingCents: 40,
      ),
    );
    final mystery = await addRecipe(db, 'Mystery soup');
    final plans = PlanRepository(db);
    Future<void> add(String id, Day day) async {
      await plans.addMeal(
        day: day,
        slot: MealSlot.dinner,
        recipeId: id,
        servings: 1,
        people: 1,
      );
      await tester.pumpAndSettle();
    }

    String? line(String heading) => dayNumbersShown(tester, heading);

    const tomorrow = 'Tomorrow · Wed 16 Dec';
    await tester.pumpAndSettle();
    expect(line(tomorrow), isNull);
    await add(stew, today.add(1));
    expect(
      line(tomorrow),
      'Calories 600 · Protein 40 g · Fat 20 g · Carbs 50 g · Cost \$3.50',
    );
    // Another dish: the line follows at once.
    await add(toast, today.add(1));
    expect(
      line(tomorrow),
      'Calories 800 · Protein 46 g · Fat 24 g · Carbs 80 g · Cost \$3.90',
    );
    // A dish with no numbers isn't 0: the totals say there's more.
    await add(mystery, today.add(1));
    expect(
      line(tomorrow),
      'Calories 800+ · Protein 46+ g · Fat 24+ g · Carbs 80+ g · '
      'Cost \$3.90+',
    );
    // Other days keep their own.
    expect(line('Today · Tue 15 Dec'), isNull);

    // A tap says what's missing.
    await tester.tap(
      find.descendant(
        of: dayColumn(tomorrow),
        matching: find.byType(DayTotalsRow),
      ),
    );
    await tester.pumpAndSettle();
    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    expect(inSheet(tomorrow), findsOneWidget);
    expect(inSheet('46 g'), findsOneWidget);
    expect(inSheet('No calories for Mystery soup'), findsOneWidget);
    expect(inSheet('No price for Mystery soup'), findsOneWidget);
  });

  testWidgets("a single item whose numbers were left blank is named on its "
      'day, not counted as 0 (D-241)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final foods = OwnFoodRepository(db);
    await foods.save(
      OwnFood(
        id: '',
        name: 'Grandma cookies',
        per: parseFoodAmount('1 cookie')!,
        meals: const {MealSlot.lunch},
      ),
    );
    final food = (await foods.all()).firstWhere(
      (f) => f.name == 'Grandma cookies',
    );
    final recipe = await (db.select(
      db.recipes,
    )..where((r) => r.ownFoodId.equals(food.id))).getSingle();
    await PlanRepository(db).addMeal(
      day: today.add(1),
      slot: MealSlot.lunch,
      recipeId: recipe.id,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    expect(
      inDay('Tomorrow · Wed 16 Dec', 'No calories for Grandma cookies'),
      findsOneWidget,
    );
  });

  testWidgets('a single item says how much (D-260): its amount and calories '
      'on its row; a tap opens How much: a chip, Undo, a weight typed in; the '
      'day and the Month view follow', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final foods = OwnFoodRepository(db);
    final banana = await foods.save(
      OwnFood(
        id: '',
        name: 'Banana',
        per: parseFoodAmount('1 medium (118 g)')!,
        kcal: 105,
        protein: 1,
        meals: const {MealSlot.breakfast},
      ),
    );
    final item = (await foods.sideItemOf(banana))!.id;
    final meal = await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.breakfast,
      recipeId: item,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    const todayHeading = 'Today · Tue 15 Dec';
    String? row() => tester
        .widgetList<Text>(
          find.descendant(
            of: dayColumn(todayHeading),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data?.replaceAll('\u00a0', ' '))
        .where((t) => t != null && t.contains('medium'))
        .firstOrNull;
    Future<double> portion() async => (await (db.select(
      db.plannedMeals,
    )..where((m) => m.id.equals(meal))).getSingle()).portion;

    expect(row(), '1 medium (118 g) · 110 kcal');

    await tester.tap(inDay(todayHeading, 'Banana'));
    await tester.pumpAndSettle();
    expect(find.text('How much did you eat?'), findsOneWidget);
    expect(
      find.text("Today's breakfast · one serving is 1 medium (118 g)"),
      findsOneWidget,
    );
    await tapChip(tester, '½ medium');
    expect(find.text('How much did you eat?'), findsNothing);
    expect(find.text('Banana: ½ medium (59 g)'), findsOneWidget);
    expect(await portion(), 0.5);
    expect(row(), startsWith('½ medium (59 g) · '));
    // The day's line counts the half.
    expect(dayNumbersShown(tester, todayHeading), startsWith('Calories 50 · '));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await portion(), 1);
    expect(row(), '1 medium (118 g) · 110 kcal');

    // Weighed: 236 g is two of them; the count box follows.
    await tester.tap(inDay(todayHeading, 'Banana'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-grams')), '236');
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('amount-count')))
          .controller!
          .text,
      '2',
    );
    expect(
      find.text('2 medium (236 g) · 210 kcal · 2 g protein'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(await portion(), 2);
    expect(row(), '2 medium (236 g) · 210 kcal');

    // The Month view has the same amount.
    await openMonth(tester);
    expect(
      find.text('2 medium (236 g) · 210 kcal · 2 g protein'),
      findsOneWidget,
    );
  });

  testWidgets('a recipe: ⋮ → How much you eat, any amount typed (D-260); a '
      'tap still opens the recipe', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final chili = await RecipeRepository(db).saveRecipe(
      const RecipeDraft(
        title: 'Chili',
        servings: 1,
        nutrition: ServingNutrition(kcal: 600, protein: 40),
      ),
    );
    await PlanRepository(db).addMeal(
      day: today.add(1),
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    expect(find.text('How much you eat'), findsOneWidget);
    expect(find.text('1 serving · 600 kcal · 40 g protein'), findsOneWidget);
    await tester.tap(find.text('How much you eat'));
    await tester.pumpAndSettle();
    expect(find.text('How much will you eat?'), findsOneWidget);
    // No weight for a recipe.
    expect(find.byKey(const Key('amount-grams')), findsNothing);
    await tester.enterText(find.byKey(const Key('amount-count')), '.75');
    await tester.pump();
    expect(find.text('¾ serving · 450 kcal · 30 g protein'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Chili: ¾ serving'), findsOneWidget);
    expect(inList('you eat ¾'), findsOneWidget);

    await tester.tap(inList('Chili'));
    await tester.pumpAndSettle();
    expect(find.byType(RecipeScreen), findsOneWidget);
  });

  testWidgets("the dish picker's search finds single items; an empty meal's "
      'list has no Sides heading (D-121)', (tester) async {
    final db = await pumpPlanEarly(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Toast', tagIds: {await tagId(db, 'Side')});
    await addRecipe(db, 'Chili');
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Yogurt',
        per: parseFoodAmount('1 cup')!,
        kcal: 150,
        meals: const {MealSlot.breakfast},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: dayColumn('Today · Tue 15 Dec'),
        matching: find.byTooltip("Add today's breakfast"),
      ),
    );
    await tester.pumpAndSettle();
    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    expect(inSheet('Sides'), findsNothing);
    expect(inSheet('Recipes'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'yog',
    );
    await tester.pumpAndSettle();
    expect(inSheet('Yogurt'), findsOneWidget);
    expect(inSheet('Chili'), findsNothing);
    await tester.tap(inSheet('Yogurt'));
    await tester.pumpAndSettle();
    // Closed with Back, not Done: what was added stays.
    await pressBack(tester);
    await tester.pumpAndSettle();
    expect(find.text("Added Yogurt to today's breakfast"), findsOneWidget);
    expect(inDay('Today · Tue 15 Dec', 'Yogurt'), findsOneWidget);
  });

  /// Opens today's breakfast's "+" and types [query] in its search.
  Future<void> searchBreakfast(WidgetTester tester, String query) async {
    await tester.tap(
      find.descendant(
        of: dayColumn('Today · Tue 15 Dec'),
        matching: find.byTooltip("Add today's breakfast"),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      query,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapInSheet(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  testWidgets("the dish picker finds the app's own foods (D-445): a tap adds "
      'butter and keeps it as a simple food, a second takes both back, and so '
      'does Undo', (tester) async {
    final db = await pumpPlanEarly(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Butter chicken');
    final foods = OwnFoodRepository(db);
    await tester.pumpAndSettle();
    await searchBreakfast(tester, 'butter');
    final butter = find.byKey(const ValueKey('food-Butter'));
    Finder within(String text) =>
        find.descendant(of: butter, matching: find.text(text));
    expect(within('1 tbsp (14 g) · 100 kcal'), findsOneWidget);
    // The recipe is still in reach, below only the best few foods.
    expect(find.textContaining(RegExp(r'^Show \d+ more$')), findsOneWidget);

    await tapInSheet(tester, butter);
    expect((await liveMeals(db)), hasLength(1));
    expect((await foods.all()).single.name, 'Butter');
    // Still in its place, ticked; not listed a second time.
    expect(
      find.descendant(of: butter, matching: find.byIcon(Icons.check_circle)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Butter'),
      ),
      findsOneWidget,
    );

    await tapInSheet(tester, butter);
    expect(await liveMeals(db), isEmpty);
    expect(await foods.all(), isEmpty);

    await tapInSheet(tester, butter);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text("Added Butter to today's breakfast"), findsOneWidget);
    expect(inDay('Today · Tue 15 Dec', 'Butter'), findsOneWidget);
    expect(
      inDay('Today · Tue 15 Dec', '1 tbsp (14 g) · 100 kcal'),
      findsOneWidget,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await liveMeals(db), isEmpty);
    expect(await foods.all(), isEmpty);
  });

  testWidgets('the dish picker lists drinks too, and a food that is nowhere '
      'can be typed in (D-445)', (tester) async {
    final db = await pumpPlanEarly(tester);
    await addPeriod(db, 14, 20);
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Orange juice',
        per: parseFoodAmount('1 cup (249 g)')!,
        kcal: 122,
        course: ItemCourse.drink,
      ),
    );
    await tester.pumpAndSettle();
    await searchBreakfast(tester, '');
    await tapInSheet(
      tester,
      find.widgetWithText(ListTile, 'Orange juice').first,
    );
    expect(await liveMeals(db), hasLength(1));

    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'Zorblax stew',
    );
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.text('Add “Zorblax stew” as a new food'));
    expect(find.text('New food'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Serving size'),
      '1 bowl',
    );
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(await liveMeals(db), hasLength(2));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      find.text("Added Orange juice and Zorblax stew to today's breakfast"),
      findsOneWidget,
    );
  });

  testWidgets('butter added after breakfast is already eaten (D-455); "Not '
      'yet" plans it and keeps the simple food (D-445)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await tester.pumpAndSettle();
    await searchBreakfast(tester, 'butter');
    await tapInSheet(tester, find.byKey(const ValueKey('food-Butter')));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      find.text("Added Butter to today's breakfast as already eaten"),
      findsOneWidget,
    );
    expect((await liveMeals(db)).values.single.status, MealStatus.made);
    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    expect((await liveMeals(db)).values.single.status, MealStatus.planned);
    expect((await OwnFoodRepository(db).all()).single.name, 'Butter');
  });

  testWidgets("the dish picker: restaurant food's places as chips; a "
      'chip lists its foods; one tap adds it under its full name (D-180)', (
    tester,
  ) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Chili');
    final foods = OwnFoodRepository(db);
    for (final (place, name, kcal) in [
      ("McDonald's", 'Cheeseburger', 300.0),
      ("McDonald's", 'Medium Fries', 320.0),
      ('Taco Bell', 'Crunchy Taco', 170.0),
    ]) {
      await foods.save(
        OwnFood(
          id: '',
          name: name,
          per: parseFoodAmount('1 order')!,
          kcal: kcal,
          place: place,
          bought: BoughtFrom.restaurant,
        ),
      );
    }
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: dayColumn('Today · Tue 15 Dec'),
        matching: find.byTooltip("Add today's lunch"),
      ),
    );
    await tester.pumpAndSettle();
    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    expect(inSheet('Takeout & ready-made'), findsOneWidget);
    expect(inSheet('Cheeseburger'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, "McDonald's"));
    await tester.pumpAndSettle();
    expect(inSheet('Cheeseburger'), findsOneWidget);
    expect(inSheet('Medium Fries'), findsOneWidget);
    expect(inSheet('Crunchy Taco'), findsNothing);
    expect(inSheet('Chili'), findsNothing);
    await tester.tap(inSheet('Cheeseburger'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Medium Fries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "Added McDonald's Cheeseburger and McDonald's Medium Fries to "
        "today's lunch",
      ),
      findsOneWidget,
    );
    expect(
      inDay('Today · Tue 15 Dec', "McDonald's Cheeseburger"),
      findsOneWidget,
    );
  });

  testWidgets('"Add to plan" on a recipe page starts on its meal', (
    tester,
  ) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Chili', tagIds: {await tagId(db, 'Breakfast')});
    await openLibrary(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Add to plan'));
    await tester.tap(find.text('Add to plan'));
    await tester.pumpAndSettle();

    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Breakfast').selected, isTrue);
    await tapChip(tester, 'Tomorrow');
    await tapChip(tester, 'Lunch');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text("Added Chili to tomorrow's lunch"), findsOneWidget);

    await pressBack(tester);
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsOneWidget);
    // Tomorrow's lunch has it: no empty Lunch row there, unlike today's.
    expect(find.byTooltip("Add tomorrow's lunch"), findsNothing);
    expect(find.byTooltip("Add today's lunch"), findsOneWidget);
  });

  testWidgets('the meal sheet: made, people, lock, another recipe, move, '
      'delete with Undo; a tap opens the recipe', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final chili = await addRecipe(db, 'Chili');
    await addRecipe(db, 'Soup');
    await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Made'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More people'));
    await tester.pumpAndSettle();
    // It's cooked: what's left over, not what to cook (D-350).
    expect(find.text('Servings left over'), findsOneWidget);
    expect(find.text('Servings to cook'), findsNothing);
    await tester.tap(find.text('Lock'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock'), findsOneWidget);
    await pressBack(tester);

    expect(find.text('Made'), findsOneWidget);
    expect(feeds('Feeds 2 people'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    final cooked = await (db.select(
      db.recipes,
    )..where((r) => r.id.equals(chili))).getSingle();
    expect(cooked.timesCooked, 1);

    // A tap opens the recipe.
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.byType(RecipeScreen), findsOneWidget);
    await pressBack(tester);

    // Another recipe.
    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Swap recipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soup'));
    await tester.pumpAndSettle();
    expect(find.text('Soup'), findsOneWidget);
    expect(find.text('Chili'), findsNothing);

    // Move to Thursday.
    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await tapChip(tester, 'Thu 17');
    await tester.tap(find.widgetWithText(FilledButton, 'Move'));
    await tester.pumpAndSettle();
    expect(find.text("Moved to Thursday's dinner"), findsOneWidget);
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.text('Today · Tue 15 Dec'),
              matching: find.byType(Column),
            )
            .first,
        matching: find.byTooltip("Add today's dinner"),
      ),
      findsOneWidget,
    );

    // Delete, then Undo. (Thursday is below the fold now.)
    await tester.ensureVisible(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text("Deleted Soup from Thursday's dinner"), findsOneWidget);
    expect(find.text('Soup'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Soup'), findsOneWidget);
  });

  testWidgets('a saved plan shows its leftovers, and its period starts with '
      'a shopping day', (tester) async {
    final db = await pumpPlan(tester);
    await addRecipe(db, 'Chili');
    final plans = PlanRepository(db);
    final settings = const PlanSettings().onlyOn({1, 2});
    final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
    final result = generatePlan(
      settings: settings,
      period: week,
      recipes: await plans.plannerRecipes(),
      seed: 1,
    );
    await plans.savePlan(
      period: week,
      shoppingDay: week.start.add(-1),
      settings: settings,
      seed: 1,
      meals: result.meals,
    );
    await tester.pumpAndSettle();

    // Saving made the plan's days a shopping period (D-040).
    await scrollTo(tester, find.text('Mon 21 Dec'));
    expect(
      find.descendant(
        of: dayRow('Mon 21 Dec'),
        matching: find.text('Shopping'),
      ),
      findsOneWidget,
    );
    // Each day's dishes under their meal: Monday cooks for two days...
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.text('Mon 21 Dec'),
              matching: find.byType(Column),
            )
            .first,
        matching: find.text('2 servings'),
      ),
      findsOneWidget,
    );
    expect(find.text('Dinner'), findsWidgets);
    // ...and Tuesday eats the leftovers.
    await scrollTo(tester, find.text('Tue 22 Dec'));
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.text('Tue 22 Dec'),
              matching: find.byType(Column),
            )
            .first,
        matching: find.text('Leftovers'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('each day is a block of its own with a gap between them: '
      "today's in the theme colour, earlier days fainter; bigger headings; "
      'dishes on a lighter card (D-061)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.dinner,
      recipeId: await addRecipe(db, 'Chili'),
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    final theme = Theme.of(tester.element(find.text('Chili')));
    final colors = theme.colorScheme;

    /// The block of the day [day]: the first box under its heading's
    /// highlight, as `outlined` finds it in the edge test.
    Finder blockOf(Day day) => find
        .descendant(
          of: find
              .ancestor(
                of: find.text(dayHeading(day, today)),
                matching: find.byType(Stack),
              )
              .first,
          matching: find.byType(DecoratedBox),
        )
        .first;
    BoxDecoration look(Day day) =>
        tester.widget<DecoratedBox>(blockOf(day)).decoration as BoxDecoration;

    final tomorrow = Day(2026, 12, 16);
    expect(look(today).color, colors.primaryContainer);
    expect(look(today).border, isNull);
    expect(look(tomorrow).color, colors.surfaceContainerHigh);
    expect(look(tomorrow).color, isNot(theme.scaffoldBackgroundColor));
    // Apart: the page shows between one day and the next.
    expect(
      tester.getRect(blockOf(tomorrow)).top -
          tester.getRect(blockOf(today)).bottom,
      greaterThanOrEqualTo(8),
    );
    // The heading is bigger than before (titleSmall) and heavier.
    final heading = tester.widget<Text>(find.text(dayHeading(today, today)));
    expect(heading.style?.fontSize, theme.textTheme.titleMedium?.fontSize);
    expect(heading.style?.fontWeight, FontWeight.w800);
    expect(heading.style?.color, colors.onPrimaryContainer);
    final next = tester.widget<Text>(find.text(dayHeading(tomorrow, today)));
    expect(next.style?.color, colors.onSurface);
    // The dish's card stands out from its day's block.
    final card = tester.widget<Card>(
      find.ancestor(of: find.text('Chili'), matching: find.byType(Card)),
    );
    expect(card.color, colors.surfaceContainerLowest);

    // Mon 14, above today: a fainter block, a muted heading.
    final monday = Day(2026, 12, 14);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(look(monday).color, colors.surfaceContainer);
    expect(
      tester.widget<Text>(find.text(dayHeading(monday, today))).style?.color,
      colors.onSurfaceVariant,
    );

    // Dark mode: blocks a step off the page, dishes a step lighter again.
    final dark = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.green,
        brightness: Brightness.dark,
      ),
    );
    final d = dark.colorScheme;
    expect(dayBlockColor(dark, today: false, past: false), d.surfaceContainer);
    expect(
      dayBlockColor(dark, today: false, past: true),
      d.surfaceContainerLow,
    );
    expect(dayBlockColor(dark, today: true, past: false), d.primaryContainer);
    expect(dishCardColor(dark), d.surfaceContainerHighest);
  });

  testWidgets('food storage (D-048, D-050): a dish whose fish must be frozen '
      'says when to thaw, its sheet what to do; food that may not keep says '
      'so; a meal planned after the shop counts from then', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20); // shopped Mon 14
    await addPeriod(db, 21, 27); // shopping Mon 21
    final salmon = await addRecipe(
      db,
      'Salmon',
      ingredients: '2 salmon fillets',
    );
    final salad = await addRecipe(db, 'Salad', ingredients: '1 cucumber');
    Future<void> dinner(int day, String recipe, {int plannedOn = 13}) =>
        PlanRepository(
          db,
          now: () => DateTime(2026, 12, plannedOn, 18),
        ).addMeal(
          day: Day(2026, 12, day),
          slot: MealSlot.dinner,
          recipeId: recipe,
          servings: 1,
          people: 1,
        );
    // Planned on Sun 13, before the shop.
    await dinner(15, salmon); // 1 day after the shop: it keeps
    await dinner(16, salmon); // thawed today
    await dinner(18, salmon); // frozen, thawed Thu 17
    await dinner(19, salad); // 5 days: the cucumber keeps about 4
    await dinner(24, salmon); // the next period, not shopped yet
    // Planned today, after the shop: bought today, 2 days before.
    await dinner(17, salmon, plannedOn: 15);
    await tester.pumpAndSettle();

    Finder optionsIn(String heading) => find.descendant(
      of: dayColumn(heading),
      matching: find.byTooltip('Meal options'),
    );
    Future<void> sheetSays(String heading, String sentence) async {
      await tester.ensureVisible(optionsIn(heading));
      await tester.pumpAndSettle();
      await tester.tap(optionsIn(heading));
      await tester.pumpAndSettle();
      expect(find.text(sentence), findsOneWidget, reason: heading);
      await pressBack(tester);
    }

    ListTile tile(String heading, String dish) => tester.widget<ListTile>(
      find.ancestor(of: inDay(heading, dish), matching: find.byType(ListTile)),
    );

    // Today's salmon was bought yesterday: nothing to say.
    expect(tile('Today · Tue 15 Dec', 'Salmon').subtitle, isNull);
    await tester.tap(optionsIn('Today · Tue 15 Dec'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('reeze'),
      ),
      findsNothing,
    );
    await pressBack(tester);

    expect(inDay('Tomorrow · Wed 16 Dec', 'Thaw today'), findsOneWidget);
    await sheetSays(
      'Tomorrow · Wed 16 Dec',
      'Thaw the salmon fillets in the fridge today.',
    );

    // Planned today: its salmon isn't bought yet.
    await scrollTo(tester, find.text('Thu 17 Dec'));
    expect(inDay('Thu 17 Dec', 'Freeze when you shop'), findsOneWidget);
    await sheetSays(
      'Thu 17 Dec',
      'Freeze the salmon fillets when you shop; thaw in the fridge on '
          'Wed 16 Dec.',
    );

    await scrollTo(tester, find.text('Fri 18 Dec'));
    expect(inDay('Fri 18 Dec', 'Frozen · thaw Thu 17'), findsOneWidget);
    await sheetSays(
      'Fri 18 Dec',
      'Keep the salmon fillets in the freezer; thaw in the fridge on '
          'Thu 17 Dec.',
    );

    // The cucumber can't be frozen: the tile and the sheet warn.
    await scrollTo(tester, find.text('Sat 19 Dec'));
    expect(inDay('Sat 19 Dec', 'Cucumber may not keep'), findsOneWidget);
    await sheetSays(
      'Sat 19 Dec',
      'The cucumber may not keep until then: about 4 days from the shop.',
    );

    // Made: nothing left to freeze or thaw.
    await scrollTo(tester, find.text('Fri 18 Dec'));
    await tester.tap(optionsIn('Fri 18 Dec'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Made'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('reeze'),
      ),
      findsNothing,
    );
    await pressBack(tester);
    expect(tile('Fri 18 Dec', 'Salmon').subtitle, isA<Text>());
    expect(inDay('Fri 18 Dec', 'Made'), findsOneWidget);

    // Before the shop: freeze it then.
    await tester.tap(find.byTooltip('Next period'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Thu 24 Dec'));
    expect(inDay('Thu 24 Dec', 'Freeze when you shop'), findsOneWidget);
    await sheetSays(
      'Thu 24 Dec',
      'Freeze the salmon fillets when you shop; thaw in the fridge on '
          'Wed 23 Dec.',
    );
  });

  testWidgets('drag a dish onto another day: it keeps its meal, its '
      'leftovers follow, and Undo puts both back; onto a meal card: it joins '
      'that meal', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final plans = PlanRepository(db);
    final chili = await addRecipe(db, 'Chili');
    final cooked = await plans.addMeal(
      day: today,
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 2,
      people: 1,
    );
    final leftovers = await db
        .into(db.plannedMeals)
        .insertReturning(
          PlannedMealsCompanion.insert(
            day: Day(2026, 12, 16),
            slot: MealSlot.dinner,
            mode: MealMode.leftovers,
            recipeId: Value(chili),
            servings: 1,
            people: 1,
            leftoverOfId: Value(cooked),
          ),
        );
    await plans.addMeal(
      day: Day(2026, 12, 17),
      slot: MealSlot.breakfast,
      recipeId: await addRecipe(db, 'Oats'),
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();

    Future<List<(Day, MealSlot, bool)>> spots() async {
      final live = await liveMeals(db);
      return [
        for (final id in [cooked, leftovers.id])
          (live[id]!.day, live[id]!.slot, live[id]!.locked),
      ];
    }

    final before = [
      (today, MealSlot.dinner, false),
      (Day(2026, 12, 16), MealSlot.dinner, false),
    ];
    expect(await spots(), before);

    // Onto Thursday's heading: Thursday's dinner, though Thursday only
    // has a breakfast.
    var g = await lift(tester, inDay('Today · Tue 15 Dec', 'Chili'));
    await g.moveTo(tester.getCenter(find.text('Thu 17 Dec')));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(
      find.text("Moved to Thursday's dinner, with its leftovers"),
      findsOneWidget,
    );
    expect(await spots(), [
      (Day(2026, 12, 17), MealSlot.dinner, true),
      (Day(2026, 12, 18), MealSlot.dinner, true),
    ]);
    expect(inDay('Thu 17 Dec', 'Chili'), findsOneWidget);
    expect(
      find.descendant(
        of: dayColumn('Today · Tue 15 Dec'),
        matching: find.byTooltip("Add today's dinner"),
      ),
      findsOneWidget,
    );
    // Let go on a target, it's a move, not the start of a selection.
    expect(find.textContaining('selected'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await spots(), before);
    expect(inDay('Today · Tue 15 Dec', 'Chili'), findsOneWidget);

    // Onto Thursday's breakfast card: it lights up, and the dish joins it.
    // The list goes up a little first, so the card isn't in the strip at
    // the bottom where a drag scrolls the list.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    g = await lift(tester, inDay('Today · Tue 15 Dec', 'Chili'));
    await g.moveTo(tester.getCenter(find.text('Oats')));
    await tester.pump();
    final label = tester.widget<Text>(inDay('Thu 17 Dec', 'Breakfast'));
    expect(
      label.style?.color,
      Theme.of(tester.element(find.text('Oats'))).colorScheme.primary,
    );
    // Outlined outside its card, where the dragged copy doesn't cover it.
    final group = find
        .ancestor(
          of: inDay('Thu 17 Dec', 'Breakfast'),
          matching: find.byType(Stack),
        )
        .first;
    final outline = tester.widget<DecoratedBox>(
      find.descendant(of: group, matching: find.byType(DecoratedBox)).first,
    );
    expect((outline.decoration as BoxDecoration).border, isNotNull);
    await g.up();
    await tester.pumpAndSettle();
    expect(
      find.text("Moved to Thursday's breakfast, with its leftovers"),
      findsOneWidget,
    );
    expect((await spots()).first, (
      Day(2026, 12, 17),
      MealSlot.breakfast,
      true,
    ));

    // Dropped back where it is now, nothing happens.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    g = await lift(tester, inDay('Thu 17 Dec', 'Chili'));
    await g.moveTo(tester.getCenter(find.text('Oats')));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('Moved to'), findsNothing);
    expect((await spots()).first, (
      Day(2026, 12, 17),
      MealSlot.breakfast,
      true,
    ));
  });

  testWidgets('every day shows Breakfast, Lunch and Dinner: a dish dragged '
      'into an empty one can be dragged back; "+" on an empty one asks only '
      'for the recipe (D-055, L-060)', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    final chili = await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.lunch,
      recipeId: await addRecipe(db, 'Chili'),
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    const todayHeading = 'Today · Tue 15 Dec';
    Finder addTo(String meal) => find.descendant(
      of: dayColumn(todayHeading),
      matching: find.byTooltip("Add today's $meal"),
    );
    // Breakfast and Dinner are empty rows; Lunch has Chili; no Snack row.
    expect(addTo('breakfast'), findsOneWidget);
    expect(addTo('lunch'), findsNothing);
    expect(addTo('dinner'), findsOneWidget);
    expect(inDay(todayHeading, 'Snack'), findsNothing);

    Future<void> dragOnto(String meal) async {
      final g = await lift(tester, inDay(todayHeading, 'Chili'));
      // Over its own meal: the dragged copy shows its usual details.
      expect(find.textContaining('Move to'), findsNothing);
      final target = inDay(todayHeading, meal);
      await g.moveTo(tester.getCenter(target));
      await tester.pump();
      // The empty row under the finger lights up, and the dragged copy,
      // which covers it, says where it would land (D-058).
      expect(
        tester.widget<Text>(target).style?.color,
        Theme.of(tester.element(target)).colorScheme.primary,
      );
      final landing = find.text("Move to today's ${meal.toLowerCase()}");
      expect(landing, findsOneWidget);
      // The copy has no lock or ⋮, so the line has room for "Move to
      // Wednesday's breakfast" on the phone (D-058).
      expect(
        find.descendant(
          of: find.ancestor(of: landing, matching: find.byType(ListTile)),
          matching: find.byTooltip('Meal options'),
        ),
        findsNothing,
      );
      await g.up();
      await tester.pumpAndSettle();
      expect(find.textContaining('Move to'), findsNothing);
    }

    // Lunch → the empty Dinner row.
    await dragOnto('Dinner');
    expect(find.text("Moved to today's dinner"), findsOneWidget);
    expect((await liveMeals(db))[chili]!.slot, MealSlot.dinner);
    expect(addTo('lunch'), findsOneWidget);
    expect(addTo('dinner'), findsNothing);

    // Once the snack (and its Undo) is gone, the same drag takes it back.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    await dragOnto('Lunch');
    expect(find.text("Moved to today's lunch"), findsOneWidget);
    expect((await liveMeals(db))[chili]!.slot, MealSlot.lunch);
    expect(addTo('dinner'), findsOneWidget);

    // "+" on Thursday's empty Breakfast: straight to the recipe picker.
    await scrollTo(tester, find.byTooltip("Add Thursday's breakfast"));
    await tester.tap(find.byTooltip("Add Thursday's breakfast"));
    await tester.pumpAndSettle();
    expect(find.text('Add a meal'), findsNothing);
    expect(find.text("For Thursday's breakfast"), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Chili'),
      ),
    );
    await tester.pumpAndSettle();
    // Added at once (D-121): the sheet stays open for more, until Done.
    expect(find.text("For Thursday's breakfast"), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text("Added Chili to Thursday's breakfast"), findsOneWidget);
    expect(inDay('Thu 17 Dec', 'Chili'), findsOneWidget);
    expect(find.byTooltip("Add Thursday's breakfast"), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.byTooltip("Add Thursday's breakfast"), findsOneWidget);

    // While selecting, an empty row adds nothing.
    await tester.ensureVisible(find.text('Chili', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(
      tester
          .widget<InkWell>(
            find.descendant(
              of: addTo('dinner'),
              matching: find.byType(InkWell),
            ),
          )
          .onTap,
      isNull,
    );
  });

  testWidgets('held near an edge, a dragged dish scrolls the list (up into '
      'the earlier days too); let go there, it lands on the day under the '
      'finger, which is outlined (L-051)', (tester) async {
    final db = await pumpPlan(tester);
    // 16 days: Sun 13 and Mon 14 sit above today, Mon 28 far below.
    await addPeriod(db, 13, 28);
    final cooked = await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.dinner,
      recipeId: await addRecipe(db, 'Chili'),
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();

    final list = find.byType(CustomScrollView);
    final top = tester.getTopLeft(list).dy;
    final bottom = tester.getBottomLeft(list).dy;
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    final days = [for (var d = 13; d <= 28; d++) Day(2026, 12, d)];
    final todayHeading = dayHeading(today, today);

    /// Lets the drag's frames run with the finger held still.
    Future<void> hold(int frames) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    /// The day whose section is under [finger], worked out from the
    /// sections on screen.
    Day? dayAt(Offset finger) {
      for (final day in days) {
        final heading = find.text(dayHeading(day, today));
        if (heading.evaluate().isEmpty) continue;
        final section = find
            .ancestor(of: heading, matching: find.byType(MetaData))
            .first;
        if (tester.getRect(section).contains(finger)) return day;
      }
      return null;
    }

    /// [day]'s meal [slot] (its label), or the day itself (its heading).
    Finder anchor(Day day, MealSlot? slot) => slot == null
        ? find.text(dayHeading(day, today))
        : inDay(dayHeading(day, today), slot.label);

    /// The meal of [day] under [finger], if it's over one (an empty
    /// meal's box or a meal group, D-055) rather than the day around it.
    MealSlot? slotAt(Day day, Offset finger) {
      for (final slot in [
        MealSlot.breakfast,
        MealSlot.lunch,
        MealSlot.dinner,
      ]) {
        final label = anchor(day, slot);
        if (label.evaluate().isEmpty) continue;
        final spot = find.ancestor(of: label, matching: find.byType(MetaData));
        if (tester.getRect(spot.first).contains(finger)) return slot;
      }
      return null;
    }

    /// Whether [day] (or its meal [slot]) has the drop outline: the first
    /// box of its highlight.
    bool outlined(Day day, [MealSlot? slot]) {
      final stack = find
          .ancestor(of: anchor(day, slot), matching: find.byType(Stack))
          .first;
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: stack, matching: find.byType(DecoratedBox)).first,
      );
      return (box.decoration as BoxDecoration).border != null;
    }

    // The top edge: the list scrolls up, past today into the earlier days,
    // and the dish lands on Sunday, the day under the finger.
    expect(find.text('Sun 13 Dec'), findsNothing);
    var g = await lift(tester, inDay(todayHeading, 'Chili'));
    final high = Offset(100, top + 10);
    await g.moveTo(high);
    await hold(30);
    expect(position.pixels, position.minScrollExtent);
    expect(find.text('Sun 13 Dec'), findsOneWidget);
    expect(dayAt(high), Day(2026, 12, 13));
    expect(outlined(Day(2026, 12, 13)), isTrue);
    await g.up();
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Moved to ${mealName(Day(2026, 12, 13), MealSlot.dinner, today)}',
      ),
      findsOneWidget,
    );
    expect((await liveMeals(db))[cooked]!.day, Day(2026, 12, 13));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await liveMeals(db))[cooked]!.day, today);

    // The bottom edge: it keeps scrolling while held (by the frame, not
    // once by 20 dp), and letting go mid-list drops the dish on the day
    // now under the finger, not on the one there when it last moved.
    await tester.ensureVisible(find.text('Chili', skipOffstage: false));
    await tester.pumpAndSettle();
    final start = position.pixels;
    g = await lift(tester, inDay(todayHeading, 'Chili'));
    final low = Offset(100, bottom - 10);
    await g.moveTo(low);
    await tester.pump();
    final firstUnder = dayAt(low);
    await hold(8);
    // One frame with the finger still and no time passing, so the outline
    // catches up with the last scroll step (each frame scrolls ~50 dp,
    // more than an empty meal's height).
    await tester.pump();
    expect(position.pixels, greaterThan(start + 100));
    expect(position.pixels, lessThan(position.maxScrollExtent));
    final under = dayAt(low);
    expect(under, isNotNull);
    expect(under, isNot(firstUnder));
    // The day, or one of its empty meals if the finger is over one.
    final slot = slotAt(under!, low);
    expect(outlined(under, slot), isTrue);
    await g.up();
    await tester.pumpAndSettle();
    expect(
      find.text('Moved to ${mealName(under, slot ?? MealSlot.dinner, today)}'),
      findsOneWidget,
    );
    expect((await liveMeals(db))[cooked]!.day, under);
    expect((await liveMeals(db))[cooked]!.slot, slot ?? MealSlot.dinner);

    // Held there until the list ends, the finger is below the last day,
    // over the room left for the button, and over the snack of the move
    // just made: the last day lights up, and the dish lands there.
    final last = Day(2026, 12, 28);
    await tester.ensureVisible(find.text(dayHeading(under, today)));
    await tester.pump();
    g = await lift(tester, inDay(dayHeading(under, today), 'Chili'));
    await g.moveTo(low);
    await hold(40);
    expect(position.pixels, position.maxScrollExtent);
    expect(dayAt(low), isNull);
    expect(tester.getRect(find.byType(SnackBar)).contains(low), isTrue);
    expect(outlined(last), isTrue);
    await g.up();
    await tester.pumpAndSettle();
    // A day (not one of its meals) keeps the dish's own meal.
    expect(
      find.text('Moved to ${mealName(last, slot ?? MealSlot.dinner, today)}'),
      findsOneWidget,
    );
    expect((await liveMeals(db))[cooked]!.day, last);
  });

  testWidgets('press and let go selects: tap dishes or a day, select all, '
      'back ends it, Delete with Undo; another period ends it too', (
    tester,
  ) async {
    final reported = recordBackHandling(tester);
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await addPeriod(db, 21, 27);
    final plans = PlanRepository(db);
    for (final (day, slot, title) in [
      (15, MealSlot.dinner, 'Chili'),
      (16, MealSlot.breakfast, 'Oats'),
      (16, MealSlot.dinner, 'Soup'),
      (17, MealSlot.dinner, 'Pie'),
    ]) {
      await plans.addMeal(
        day: Day(2026, 12, day),
        slot: slot,
        recipeId: await addRecipe(db, title),
        servings: 1,
        people: 1,
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('Plan meals'), findsOneWidget);
    expect(reported.last, isFalse);

    await tester.longPress(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(RecipeScreen), findsNothing);
    expect(find.text('Plan meals'), findsNothing);
    // ⋮ is off, so a tap anywhere on a dish picks it.
    expect(
      tester
          .widgetList<IconButton>(
            find.ancestor(
              of: find.byTooltip('Meal options'),
              matching: find.byType(IconButton),
            ),
          )
          .map((b) => b.onPressed),
      everyElement(isNull),
    );
    expect(find.byTooltip('Add a meal on Wednesday'), findsNothing);
    // Back now ends selecting instead of leaving the app (L-014).
    expect(reported.last, isTrue);

    // A tap picks a dish rather than opening its recipe.
    await tester.tap(find.text('Soup'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.byType(RecipeScreen), findsNothing);

    // The day's button picks all its dishes, then drops them all.
    await tester.tap(find.byTooltip("Select Wednesday's meals"));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
    await tester.tap(find.byTooltip("Unselect Wednesday's meals"));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    // So does a tap on the day's heading.
    await tester.ensureVisible(find.text('Thu 17 Dec', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thu 17 Dec'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    // A press, too, picks or drops a dish while selecting.
    await tester.ensureVisible(find.text('Pie', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Pie'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('4 selected'), findsOneWidget);
    expect(find.byTooltip('Select all'), findsNothing);

    await pressBack(tester);
    expect(find.textContaining('selected'), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);
    expect(find.text('Plan meals'), findsOneWidget);
    expect(reported.last, isFalse);

    // Select all, Delete, Undo.
    await tester.ensureVisible(find.text('Oats', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Oats'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted 4 meals'), findsOneWidget);
    expect(find.textContaining('selected'), findsNothing);
    expect(await liveMeals(db), isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await liveMeals(db), hasLength(4));
    expect(find.text('Chili', skipOffstage: false), findsOneWidget);

    // ✕ ends selecting; so does showing another period.
    await tester.ensureVisible(find.text('Chili', skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cancel selection'));
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);
    await tester.longPress(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Next period'));
    await tester.pumpAndSettle();
    expect(find.text('Mon 21 – Sun 27'), findsOneWidget);
    expect(find.textContaining('selected'), findsNothing);
    expect(find.text('Plan meals'), findsOneWidget);
  });
}
