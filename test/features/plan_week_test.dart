import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/features/plan/plan_providers.dart';
import 'package:meal_planner/features/plan/plan_result_screen.dart';
import 'package:meal_planner/features/plan/plan_settings_screen.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon.
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));

/// Chili for dinners, and Soup tagged Breakfast, which the planner never
/// picks for dinner but the recipe picker offers.
Future<AppDatabase> pumpWithRecipes(WidgetTester tester) async {
  final db = await pumpApp(tester, overrides: [clock]);
  await addRecipe(db, 'Chili');
  await addRecipe(db, 'Soup', tagIds: {await tagId(db, 'Breakfast')});
  await tester.pumpAndSettle();
  return db;
}

Future<void> openPlanSheet(WidgetTester tester) async {
  await tester.tap(find.text('Plan a week'));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('with an empty library, Generate says to add recipes first', (
    tester,
  ) async {
    await pumpApp(tester, overrides: [clock]);
    await openPlanSheet(tester);
    expect(
      find.text(
        'Dinners · 1 person · leftovers for the next day\'s '
        'dinner',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Generate');
    expect(
      find.text('Add some recipes first: plans are made from your library'),
      findsOneWidget,
    );
    expect(find.byType(PlanResultScreen), findsNothing);
  });

  testWidgets('Plan a week: the rest of this week, Generate, tweak, Save', (
    tester,
  ) async {
    final db = await pumpWithRecipes(tester);
    await openPlanSheet(tester);
    final rest = find.widgetWithText(
      ChoiceChip,
      'Rest of this week · Tue 15 – Sun 20',
    );
    expect(tester.widget<ChoiceChip>(rest).selected, isTrue);
    await tapText(tester, 'Generate');

    expect(find.byType(PlanResultScreen), findsOneWidget);
    expect(find.text('Tue 15 – Sun 20'), findsOneWidget);
    expect(find.textContaining('avoid repeats'), findsOneWidget);
    expect(find.text('Dinner · 2 servings'), findsWidgets);
    expect(find.text('Dinner · Leftovers'), findsWidgets);

    // Only Chili fits a dinner.
    await tester.tap(find.byTooltip('Another suggestion').first);
    await tester.pumpAndSettle();
    expect(find.text("No other recipe fits today's dinner"), findsOneWidget);

    // Pick Soup for today: its leftovers follow, and both are locked.
    await tapText(tester, 'Chili');
    expect(find.text('Tue 15 Dec · Dinner'), findsOneWidget, reason: 'heading');
    await tapText(tester, 'Pick a recipe');
    await tapText(tester, 'Soup');
    expect(find.text('Soup'), findsNWidgets(2));
    expect(find.byTooltip('Unlock'), findsNWidgets(2));

    // Remove Thursday's dinner (and Friday's leftovers), then Undo.
    await tapText(tester, 'Chili');
    await tapText(tester, 'Remove');
    expect(find.text("Removed Thursday's dinner"), findsOneWidget);
    expect(find.text('Removed'), findsOneWidget);
    expect(find.text('Nothing planned'), findsOneWidget);
    await tapText(tester, 'Undo');
    expect(find.text('Removed'), findsNothing);

    // New suggestions keep the locked meals.
    await tester.tap(find.byTooltip('New suggestions'));
    await tester.pumpAndSettle();
    expect(find.text('Soup'), findsNWidgets(2));

    await tapText(tester, 'Save plan');
    expect(find.byType(PlanResultScreen), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);
    expect(find.text('Plan saved: Tue 15 – Sun 20'), findsOneWidget);
    expect(find.text('Soup'), findsNWidgets(2));
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));

    final presets = await db.select(db.planPresets).get();
    expect(presets.single.name, PlanRepository.lastUsedName);

    // The rest of this week is planned now: next week is offered first.
    await openPlanSheet(tester);
    final next = find.widgetWithText(ChoiceChip, 'Next week · Mon 21 – Sun 27');
    expect(tester.widget<ChoiceChip>(next).selected, isTrue);
  });

  testWidgets('back from the proposed plan saves nothing', (tester) async {
    final db = await pumpWithRecipes(tester);
    await openPlanSheet(tester);
    await tapText(tester, 'Generate');
    expect(find.byType(PlanResultScreen), findsOneWidget);
    await pressBack(tester);
    expect(find.byType(PlanResultScreen), findsNothing);
    // Nothing saved, so still no shopping period either.
    expect(find.text('Plan by shopping period'), findsOneWidget);
    expect(await db.select(db.planPresets).get(), isEmpty);
    expect(await db.select(db.shoppingPeriods).get(), isEmpty);
  });

  testWidgets('Adjust: settings for this plan, saved as a preset that can be '
      'made the default', (tester) async {
    final db = await pumpWithRecipes(tester);
    await openPlanSheet(tester);
    await tapText(tester, 'Adjust');
    expect(find.byType(PlanSettingsScreen), findsOneWidget);

    // The screen's list builds lazily: scroll until it's there (L-025).
    // Not `.first`: it throws while nothing is found yet.
    Future<void> tapChip(String label) async {
      final chip = find.text(label);
      await scrollTo(tester, chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    await tapChip('Next week · Mon 21 – Sun 27');
    await tapChip('Lunch');
    await tester.tap(find.byTooltip('More people'));
    await tester.pumpAndSettle();
    await tapChip('Monday');
    await tapText(tester, 'Up to 30 min');
    await tapText(tester, 'Done');
    expect(find.text('Up to 30 min'), findsOneWidget);
    await tapChip('Ingredient…');
    await tester.enterText(find.byType(TextField), 'Mushrooms');
    await tapText(tester, 'Add');
    expect(find.text('mushrooms'), findsOneWidget);

    // Save as a preset from the ⋮ menu.
    await tester.tap(find.byTooltip('Save as a preset'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save as a new preset…');
    await tester.enterText(find.byType(TextField), 'Exam week');
    await tapText(tester, 'Save');
    expect(find.text('Saved as Exam week'), findsOneWidget);
    await tester.tap(find.byTooltip('Save as a preset'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save to Exam week');
    expect(find.text('Saved to Exam week'), findsOneWidget);

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanResultScreen), findsOneWidget);
    expect(find.text('Mon 21 – Sun 27'), findsOneWidget);
    expect(find.text('Lunch · Leftovers'), findsWidgets);

    // Back to the settings, then to the Plan tab.
    await pressBack(tester);
    expect(find.byType(PlanSettingsScreen), findsOneWidget);
    await pressBack(tester);
    expect(visibleTitle('Meal plan'), findsOneWidget);

    // The preset is there; make it the default.
    await openPlanSheet(tester);
    await tester.longPress(find.text('Exam week'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Make default');
    expect(find.byIcon(Icons.star), findsOneWidget);
    await tapText(tester, 'Exam week');
    expect(
      find.text(
        'Lunches and dinners · 2 people · leftovers for the next day\'s '
        'lunch · busy days · 1 left out',
      ),
      findsOneWidget,
    );
    final settings = await PlanRepository(db).startingSettings();
    expect(settings.people, 2);
    expect(settings.days[DateTime.monday]?.maxMinutes, 30);
    expect(settings.excludedIngredients, ['mushrooms']);
  });
}
