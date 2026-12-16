import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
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
  testWidgets('the calendar: today through next week, nothing planned yet, '
      "and a period's first day is its shopping day", (tester) async {
    final db = await pumpPlan(tester);
    expect(find.text('Nothing planned yet'), findsOneWidget);
    expect(find.text('Today · Tue 15 Dec'), findsOneWidget);
    expect(find.text('Tomorrow · Wed 16 Dec'), findsOneWidget);
    // No badge anywhere ("Shopping" is also the tab's name below).
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Shopping', skipOffstage: false),
      ),
      findsNothing,
    );

    await PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(Day(2026, 12, 20), Day(2026, 12, 26));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: dayRow('Today · Tue 15 Dec'),
        matching: find.text('Shopping'),
      ),
      findsNothing,
    );
    await scrollTo(tester, find.text('Sun 20 Dec'));
    expect(
      find.descendant(
        of: dayRow('Sun 20 Dec'),
        matching: find.text('Shopping'),
      ),
      findsOneWidget,
    );
    await scrollTo(tester, find.text('Sun 27 Dec'));
    expect(
      find.descendant(
        of: dayRow('Sun 27 Dec'),
        matching: find.text('Shopping'),
      ),
      findsNothing,
    );
    expect(find.text('Mon 28 Dec', skipOffstage: false), findsNothing);
  });

  testWidgets("a day's + adds a meal: the day and dinner are chosen, then the "
      'recipe; Undo takes it away', (tester) async {
    final db = await pumpPlan(tester);
    await addRecipe(db, 'Chili');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add a meal on Thursday').first);
    await tester.pumpAndSettle();
    expect(find.text('Add a meal'), findsOneWidget);
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Thu 17').selected, isTrue);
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

    await tester.longPress(find.text('Chili'));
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

    expect(find.text('Dinner · Made'), findsOneWidget);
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
    await scrollTo(tester, find.text('Tue 22 Dec'));
    expect(find.text('Dinner · 2 servings'), findsOneWidget);
    expect(find.text('Dinner · Leftovers'), findsOneWidget);
    expect(find.text('Chili'), findsNWidgets(2));
  });
}
