import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/periods.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/features/plan/plan_providers.dart';
import 'package:meal_planner/features/recipe/recipe_screen.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon.
final today = Day(2026, 12, 15);
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));

Future<AppDatabase> pumpPlan(WidgetTester tester) =>
    pumpApp(tester, overrides: [clock]);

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
    expect(find.text('Nothing planned yet'), findsOneWidget);
    expect(find.text('Today · Tue 15 Dec'), findsOneWidget);
    expect(find.text('Thu 17 Dec'), findsOneWidget);
    expect(find.text('Fri 18 Dec', skipOffstage: false), findsNothing);
    expect(
      find.descendant(
        of: dayRow('Today · Tue 15 Dec'),
        matching: find.text('Shopping'),
      ),
      findsOneWidget,
    );
    expect(inList('Shopping'), findsOneWidget);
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
    expect(find.text('Chili', skipOffstage: false), findsNWidgets(2));

    await menu('Clear all meals');
    expect(find.text('Cleared 2 meals'), findsOneWidget);
    expect(find.text('Chili', skipOffstage: false), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Chili', skipOffstage: false), findsNWidgets(2));

    await menu('Delete period');
    expect(find.text('Deleted Tue 15 – Mon 21 and 2 meals'), findsOneWidget);
    // The next one shows.
    expect(find.text('Tue 22 – Mon 28'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Tue 15 – Mon 21'), findsOneWidget);
    expect((await PeriodRepository(db, plans).periods()).first.id, p.id);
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

  testWidgets("a day's + adds a meal: the day and dinner are chosen, then the "
      'recipe; Undo takes it away', (tester) async {
    final db = await pumpPlan(tester);
    await addPeriod(db, 14, 20);
    await addRecipe(db, 'Chili');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add a meal on Thursday').first);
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

    expect(find.text('Pick a recipe'), findsOneWidget);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.text("Added Chili to Thursday's dinner"), findsOneWidget);
    expect(find.text('Nothing planned yet'), findsNothing);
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
    expect(find.text('Nothing planned yet'), findsOneWidget);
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
    expect(find.text('Lunch'), findsOneWidget);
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
    expect(find.text('Servings to cook'), findsOneWidget);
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
    await tester.tap(find.text('Another recipe'));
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
        matching: find.text('Nothing planned'),
      ),
      findsOneWidget,
    );

    // Delete, then Undo.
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
    const settings = PlanSettings(weekdays: {1, 2});
    final week = nextPeriod(today, DateTime.sunday);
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
}
