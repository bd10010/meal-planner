import 'dart:convert';

import 'package:drift/drift.dart' show innerJoin;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/body/targets.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/periods.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/features/plan/plan_result_screen.dart';
import 'package:meal_planner/features/ingredients/own_food_sheet.dart';
import 'package:meal_planner/features/plan/plan_settings_screen.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon.
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));

Day dec(int day) => Day(2026, 12, day);

Future<ShoppingPeriod> addPeriod(AppDatabase db, Day from, Day to) =>
    PeriodRepository(db, PlanRepository(db)).addPeriod(from, to);

/// Chili for lunches and dinners, and Soup tagged Breakfast, which the
/// planner never picks for dinner but the recipe picker offers; and a
/// shopping period [from]…[to].
Future<AppDatabase> pumpWithRecipes(
  WidgetTester tester, {
  required Day from,
  required Day to,
}) async {
  final db = await pumpApp(tester, overrides: [clock]);
  await addRecipe(db, 'Chili');
  await addRecipe(db, 'Soup', tagIds: {await tagId(db, 'Breakfast')});
  await addPeriod(db, from, to);
  await tester.pumpAndSettle();
  return db;
}

Future<void> openPlanSheet(WidgetTester tester) async {
  await tester.tap(find.text('Plan meals'));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

/// Text in the bottom sheet on top (the screen behind has some of the same
/// words, "Lunch").
Finder inSheet(String text) => find.descendant(
  of: find.byType(BottomSheet).last,
  matching: find.text(text),
);

/// Taps [finder] after scrolling it into view (chips wrap far more in
/// tests than on the phone, L-025).
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the screen's list up until [finder] shows (`scrollTo` only
/// scrolls down; rows above it aren't built any more, L-048).
Future<void> scrollUp(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    -200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// A day's row on the settings screen, by its heading.
Finder dayRow(String heading) => find.widgetWithText(ListTile, heading);

/// On the settings screen: scrolls to a day's row (above or below) and
/// opens its sheet.
Future<void> openDay(WidgetTester tester, String heading) async {
  await scrollFromTop(tester, find.text(heading));
  await tester.tap(find.text(heading));
  await tester.pumpAndSettle();
}

/// Scrolls the screen's list back to the top, then down to [finder]
/// (which may be above or below what shows).
Future<void> scrollFromTop(WidgetTester tester, Finder finder) async {
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  position.jumpTo(position.minScrollExtent);
  await tester.pumpAndSettle();
  await scrollTo(tester, finder);
}

/// On the settings screen: picks "Each day on its own" (the days are
/// listed), or with [on] false "All days at once" (D-057, D-062).
Future<void> setEachDay(WidgetTester tester, {bool on = true}) async {
  final segment = find.text(on ? 'By day' : 'Same every day');
  await scrollFromTop(tester, segment);
  await tester.tap(segment);
  await tester.pumpAndSettle();
}

/// Whether the settings screen shows "Each day on its own" (scrolled to
/// the top, where the choice is).
Future<bool> eachDayShown(WidgetTester tester) async {
  final choice = find.byType(SegmentedButton<bool>);
  await scrollFromTop(tester, choice);
  return tester.widget<SegmentedButton<bool>>(choice).selected.single;
}

/// Picks [choice] ("Up to 30 min", "Any time") from a time row's menu:
/// [kind] is Total, Prep or Cook. The day sheet's rows, when it's open.
Future<void> pickTime(WidgetTester tester, String kind, String choice) async {
  final row = find.byTooltip('$kind time').last;
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  // The menu is on top of everything.
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

/// A meal's row ("Lunch", D-110) on the settings screen, or in the day's
/// sheet when one is open (the last).
Finder mealRow(String meal) => find.widgetWithText(ListTile, meal).last;

/// Ticks or unticks [meal]'s row: planned or not.
Future<void> tickMeal(WidgetTester tester, String meal) => tapVisible(
  tester,
  find.descendant(of: mealRow(meal), matching: find.byType(Checkbox)),
);

/// Opens [meal]'s sheet from its row.
Future<void> openMeal(WidgetTester tester, String meal) => tapVisible(
  tester,
  find.descendant(of: mealRow(meal), matching: find.text(meal)),
);

/// "Done" on the sheet on top.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.tap(find.text('Done').last);
  await tester.pumpAndSettle();
}

bool everyWeekday(WidgetTester tester, String weekday) => tester
    .widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Repeat every $weekday'),
    )
    .value;

Map<String, Object?> json(String settings) =>
    jsonDecode(settings) as Map<String, Object?>;

void main() {
  testWidgets('with no shopping period, Plan meals makes one first; an '
      'empty library says to add recipes', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await openPlanSheet(tester);
    // The new-period sheet, from today, a week long.
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('7 days: Tue 15 – Mon 21'), findsOneWidget);
    await tapText(tester, 'Create');

    expect(find.text('7 days · shopping today'), findsOneWidget);
    expect(
      find.text(
        'Dinners · 1 person · leftovers for the next day\'s '
        'dinner',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Generate');
    expect(
      find.text('Add some recipes first: plans are made from them'),
      findsOneWidget,
    );
    expect(find.byType(PlanResultScreen), findsNothing);
    final periods = await db.select(db.shoppingPeriods).get();
    expect(
      [periods.single.startDay, periods.single.endDay],
      [dec(15), dec(21)],
    );
  });

  testWidgets('Plan meals fills the shown period from today on: Generate, '
      'tweak, Save', (tester) async {
    final db = await pumpWithRecipes(tester, from: dec(14), to: dec(20));
    await openPlanSheet(tester);
    expect(inSheet('Tue 15 – Sun 20'), findsOneWidget);
    expect(find.text('6 days left · shopped Mon 14 Dec'), findsOneWidget);
    expect(find.textContaining('Keeps meals you locked'), findsNothing);
    await tapText(tester, 'Generate');

    expect(find.byType(PlanResultScreen), findsOneWidget);
    expect(find.text('Tue 15 – Sun 20'), findsOneWidget);
    expect(find.textContaining('6 days from today.'), findsOneWidget);
    expect(find.textContaining('avoid repeats'), findsOneWidget);
    expect(find.text('Dinner · 2 servings'), findsWidgets);
    expect(find.text('Dinner · Leftovers'), findsWidgets);

    // Only Chili fits a dinner.
    await tester.tap(find.byTooltip('Swap').first);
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
    await tester.tap(find.text('Regenerate'));
    await tester.pumpAndSettle();
    expect(find.text('Soup'), findsNWidgets(2));

    await tapText(tester, 'Save plan');
    expect(find.byType(PlanResultScreen), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);
    expect(find.text('Plan saved: Tue 15 – Sun 20'), findsOneWidget);
    expect(find.text('Soup'), findsNWidgets(2));
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));

    // Today to the period's end, shopped on its first day; no new period.
    final plan = (await db.select(db.mealPlans).get()).single;
    expect(
      [plan.startDay, plan.endDay, plan.shoppingDay],
      [dec(15), dec(20), dec(14)],
    );
    final meals = await (db.select(
      db.plannedMeals,
    )..where((m) => m.deletedAt.isNull())).get();
    expect(meals, hasLength(6));
    expect(
      meals.every((m) => !m.day.isBefore(dec(15)) && !m.day.isAfter(dec(20))),
      isTrue,
    );
    expect(await db.select(db.shoppingPeriods).get(), hasLength(1));
    final presets = await db.select(db.planPresets).get();
    expect(presets.single.name, PlanRepository.lastUsedName);

    await openPlanSheet(tester);
    expect(find.textContaining('Keeps meals you locked'), findsOneWidget);
  });

  testWidgets('back from the proposed plan saves nothing', (tester) async {
    final db = await pumpWithRecipes(tester, from: dec(14), to: dec(20));
    await openPlanSheet(tester);
    await tapText(tester, 'Generate');
    expect(find.byType(PlanResultScreen), findsOneWidget);
    await pressBack(tester);
    expect(find.byType(PlanResultScreen), findsNothing);
    expect(find.text('Nothing planned yet'), findsOneWidget);
    expect(await db.select(db.planPresets).get(), isEmpty);
    expect(await db.select(db.mealPlans).get(), isEmpty);
    expect(await db.select(db.shoppingPeriods).get(), hasLength(1));
  });

  testWidgets('food storage (D-048): fish planned days after the shop is to '
      'be frozen when you shop, and its sheet says when to thaw it', (
    tester,
  ) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Salmon', ingredients: '2 salmon fillets');
    await addPeriod(db, dec(13), dec(19)); // shopped Sun 13
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Generate');
    expect(find.byType(PlanResultScreen), findsOneWidget);

    // Planned today, after Sunday's shop: the food is bought today (D-050).
    // Cooked Tue 15 and Thu 17, eaten again the next day, and Sat 19: only
    // Tuesday's salmon keeps.
    const frozen =
        'Dinner · 2 servings\nFreeze the salmon fillets when you shop';
    expect(find.text('Dinner · 2 servings'), findsOneWidget);
    expect(find.text('Dinner · Leftovers'), findsWidgets);
    expect(find.text(frozen), findsWidgets);
    await tester.ensureVisible(find.text(frozen).first);
    await tester.pumpAndSettle();
    await tapText(tester, frozen);
    expect(find.text('Thu 17 Dec · Dinner'), findsOneWidget);
    expect(
      find.text(
        'Freeze the salmon fillets when you shop; thaw in the fridge on '
        'Wed 16 Dec.',
      ),
      findsOneWidget,
    );
    await pressBack(tester);

    // On the calendar too, Thursday's salmon is still to be frozen.
    await tapText(tester, 'Save plan');
    await scrollTo(tester, find.text('Thu 17 Dec'));
    final thursday = find
        .ancestor(of: find.text('Thu 17 Dec'), matching: find.byType(Column))
        .first;
    expect(
      find.descendant(
        of: thursday,
        matching: find.text('2 servings\nFreeze when you shop'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('planned at noon, a 12-hour marinade is not tonight\'s dinner '
      'but tomorrow\'s (D-051, L-059)', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Tikka masala', leadMinutes: 720);
    await addPeriod(db, dec(14), dec(17));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Generate');

    expect(find.byType(PlanResultScreen), findsOneWidget);
    expect(
      find.textContaining('Nothing fits dinner on Tue 15 Dec.'),
      findsOneWidget,
    );
    // Today's dinner is empty: between today's heading and tomorrow's.
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(
      top('Nothing planned'),
      allOf(
        greaterThan(top('Today · Tue 15 Dec')),
        lessThan(top('Tomorrow · Wed 16 Dec')),
      ),
    );
    // Wednesday's dinner, and its leftovers on Thursday.
    expect(find.text('Tikka masala'), findsNWidgets(2));
    expect(find.text('Dinner · 2 servings'), findsOneWidget);
    expect(find.text('Dinner · Leftovers'), findsOneWidget);
  });

  testWidgets('on a period that is over, Plan meals plans the one under way; '
      'with none, it makes one first', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriod(db, dec(7), dec(13));
    final now = await addPeriod(db, dec(14), dec(20));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous period'));
    await tester.pumpAndSettle();
    expect(find.text('This shopping period is over.'), findsOneWidget);

    await openPlanSheet(tester);
    expect(find.text('Create'), findsNothing);
    expect(find.text('6 days left · shopped Mon 14 Dec'), findsOneWidget);
    await pressBack(tester);
    // The tab shows the period being planned.
    expect(find.text('Mon 14 – Sun 20'), findsOneWidget);

    await PeriodRepository(db, PlanRepository(db)).deletePeriod(now.id);
    await tester.pumpAndSettle();
    expect(find.text('This shopping period is over.'), findsOneWidget);
    await openPlanSheet(tester);
    expect(find.text('7 days: Tue 15 – Mon 21'), findsOneWidget);
    await tapText(tester, 'Create');
    expect(find.text('7 days · shopping today'), findsOneWidget);
  });

  testWidgets('the sheet\'s dates open Change dates', (tester) async {
    await pumpWithRecipes(tester, from: dec(14), to: dec(20));
    await openPlanSheet(tester);
    await tapText(tester, '6 days left · shopped Mon 14 Dec');
    expect(find.text('Change dates'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(ChoiceChip, '2 weeks'));
    await tapText(tester, 'Save');

    expect(find.text('13 days left · shopped Mon 14 Dec'), findsOneWidget);
    expect(inSheet('Tue 15 – Sun 27'), findsOneWidget);
    await tapText(tester, 'Generate');
    expect(find.text('Tue 15 – Sun 27'), findsOneWidget);
  });

  testWidgets('Adjust: settings for this plan, saved as a preset that can be '
      'made the default; a custom Variety', (tester) async {
    final db = await pumpWithRecipes(tester, from: dec(21), to: dec(27));
    await openPlanSheet(tester);
    expect(find.text('7 days · shopping Mon 21 Dec'), findsOneWidget);
    await tapText(tester, 'Settings');
    expect(find.byType(PlanSettingsScreen), findsOneWidget);
    expect(find.text('Mon 21 – Sun 27 · 7 days'), findsOneWidget);
    await tester.tap(find.byTooltip('About Plan settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('save them as a preset'), findsOneWidget);
    await tapText(tester, 'OK');

    // The screen's list builds lazily: scroll until it's there (L-025).
    // Not `.first`: it throws while nothing is found yet.
    Future<void> tapChip(String label) async {
      final chip = find.text(label);
      await scrollTo(tester, chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    await tickMeal(tester, 'Lunch');
    await tester.tap(find.byTooltip('More people'));
    await tester.pumpAndSettle();
    await tapChip('Ingredient…');
    await tester.enterText(find.byType(TextField), 'Mushrooms');
    await tapText(tester, 'Add');
    expect(find.text('mushrooms'), findsOneWidget);

    // Monday 21 only: quick meals. It starts as all days have it.
    await setEachDay(tester);
    await openDay(tester, 'Mon 21 Dec');
    for (final meal in ['Lunch', 'Dinner']) {
      await openMeal(tester, meal);
      await pickTime(tester, 'Total', 'Up to 30 min');
      await closeSheet(tester);
    }
    await closeSheet(tester);
    expect(
      find.text('Lunch, dinner · 2 people · up to 30 min · no mushrooms'),
      findsOneWidget,
    );

    await tapChip('Custom…');
    await tester.enterText(find.byType(TextField), '21');
    await tapText(tester, 'Set');
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '21 days')),
      isA<ChoiceChip>().having((c) => c.selected, 'selected', isTrue),
    );

    // Save as a preset from the ⋮ menu.
    await tester.tap(find.byTooltip('Save as a preset'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save as new preset…');
    await tester.enterText(find.byType(TextField), 'Exam week');
    await tapText(tester, 'Save');
    expect(find.text('Saved as Exam week'), findsOneWidget);
    await tester.tap(find.byTooltip('Save as a preset'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Update Exam week');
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

    // The preset is there; make it the default. Monday 21's limit was for
    // that date: presets don't keep it.
    await openPlanSheet(tester);
    await tester.longPress(find.text('Exam week'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Make default');
    expect(find.byIcon(Icons.star), findsOneWidget);
    await tapText(tester, 'Exam week');
    expect(
      find.text(
        'Lunches and dinners · 2 people · leftovers for the next day\'s '
        'lunch · 1 left out',
      ),
      findsOneWidget,
    );
    final settings = await PlanRepository(db).startingSettings();
    expect(settings.people, 2);
    expect(settings.days, isEmpty);
    expect(settings.dates, isEmpty);
    expect(settings.excludedIngredients, ['mushrooms']);
    expect(settings.noRepeatDays, 21);
  });

  testWidgets('a day\'s options are for its date, unless "Every Monday" is '
      'on', (tester) async {
    // Two weeks: Mon 21 and Mon 28.
    final db = await pumpWithRecipes(
      tester,
      from: dec(21),
      to: Day(2027, 1, 3),
    );
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');
    await setEachDay(tester);

    await openDay(tester, 'Mon 21 Dec');
    expect(everyWeekday(tester, 'Monday'), isFalse);
    expect(inSheet('Only Mon 21 Dec'), findsOneWidget);
    await openMeal(tester, 'Dinner');
    await pickTime(tester, 'Total', 'Up to 30 min');
    await closeSheet(tester);
    await closeSheet(tester);
    expect(find.text('Dinner · up to 30 min'), findsOneWidget);

    // Every Monday: Mon 28 shows it, Mon 21 keeps its own.
    await openDay(tester, 'Mon 28 Dec');
    await openMeal(tester, 'Dinner');
    await tapVisible(tester, inSheet('Easy only'));
    await closeSheet(tester);
    await tapVisible(
      tester,
      find.widgetWithText(SwitchListTile, 'Repeat every Monday'),
    );
    expect(everyWeekday(tester, 'Monday'), isTrue);
    await closeSheet(tester);
    await scrollTo(tester, find.text('Mon 28 Dec'));
    expect(find.text('Dinner · easy only · every Monday'), findsOneWidget);
    await scrollUp(tester, find.text('Mon 21 Dec'));
    expect(find.text('Dinner · up to 30 min'), findsOneWidget);

    // Opened again, the switch is on; off, Mon 28 gets a copy of its own
    // and every other Monday keeps the rule. As usual on Mon 28, then.
    await openDay(tester, 'Mon 28 Dec');
    expect(everyWeekday(tester, 'Monday'), isTrue);
    await tapVisible(
      tester,
      find.widgetWithText(SwitchListTile, 'Repeat every Monday'),
    );
    await openMeal(tester, 'Dinner');
    await tapVisible(tester, inSheet('Any'));
    await closeSheet(tester);
    await closeSheet(tester);
    await scrollTo(tester, find.text('Mon 28 Dec'));
    expect(
      find.descendant(of: dayRow('Mon 28 Dec'), matching: find.text('Dinner')),
      findsOneWidget,
    );

    // A preset keeps the weekday's rule only.
    await tester.tap(find.byTooltip('Save as a preset'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save as new preset…');
    await tester.enterText(find.byType(TextField), 'Mondays');
    await tapText(tester, 'Save');
    final preset = (await db.select(db.planPresets).get()).single;
    expect(json(preset.settings)['days'], {
      '1': {
        'mealRules': {
          'dinner': {'maxEffort': 'easy'},
        },
      },
    });
    expect(json(preset.settings)['dates'], isEmpty);

    // The plan keeps both; "Last used" only the weekday's.
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save plan');
    final plan = (await db.select(db.mealPlans).get()).single;
    expect(json(plan.settings)['days'], {
      '1': {
        'mealRules': {
          'dinner': {'maxEffort': 'easy'},
        },
      },
    });
    expect(json(plan.settings)['dates'], {
      '2026-12-21': {
        'mealRules': {
          'dinner': {'maxMinutes': 30},
        },
      },
      '2026-12-28': <String, Object?>{},
    });
    final lastUsed = (await db.select(db.planPresets).get()).singleWhere(
      (p) => p.isLastUsed,
    );
    expect(json(lastUsed.settings)['dates'], isEmpty);
    expect(json(lastUsed.settings)['days'], {
      '1': {
        'mealRules': {
          'dinner': {'maxEffort': 'easy'},
        },
      },
    });
  });

  testWidgets('a day can ask for leftovers: an earlier meal is cooked for '
      'more, or the plan says there is none', (tester) async {
    await pumpWithRecipes(tester, from: dec(21), to: dec(27));
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');
    await setEachDay(tester);

    for (final day in ['Mon 21 Dec', 'Tue 22 Dec']) {
      await openDay(tester, day);
      await tickMeal(tester, 'Lunch');
      // A meal's leftover choice is on its sheet (D-110).
      await openMeal(tester, 'Lunch');
      await tapVisible(tester, inSheet('Eat leftovers'));
      await closeSheet(tester);
      await closeSheet(tester);
      expect(
        find.descendant(
          of: dayRow(day),
          matching: find.text('Lunch from leftovers, dinner'),
        ),
        findsOneWidget,
      );
    }

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanResultScreen), findsOneWidget);
    // Tuesday's lunch is Monday's dinner, cooked for two; Monday's lunch
    // has nothing before it in the plan.
    expect(find.text('Lunch · Leftovers'), findsOneWidget);
    expect(
      find.textContaining('No meal before lunch on Mon 21 Dec'),
      findsOneWidget,
    );
  });

  /// The live cooked meals of [recipeId] saved in the database.
  Future<List<PlannedMeal>> cooked(AppDatabase db, String recipeId) async => [
    for (final m in await db.select(db.plannedMeals).get())
      if (m.recipeId == recipeId &&
          m.mode == MealMode.cook &&
          m.deletedAt == null)
        m,
  ];

  testWidgets('a time limit for the whole plan: Generate keeps to it '
      '(D-057)', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    final chili = await addRecipe(db, 'Chili', minutes: 60);
    await addRecipe(db, 'Quesadillas', minutes: 15);
    await addPeriod(db, dec(21), dec(27));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');

    await scrollTo(tester, find.byTooltip('Cook time'));
    expect(
      find.descendant(
        of: find.byType(PopupMenuButton<int>),
        matching: find.text('No limit'),
      ),
      findsNWidgets(3),
    );
    await pickTime(tester, 'Total', 'Up to 30 min');
    expect(find.text('Up to 30 min'), findsOneWidget);
    // No days listed with all days at once.
    expect(find.text('Mon 21 Dec'), findsNothing);
    expect(await eachDayShown(tester), isFalse);

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save plan');
    expect(await cooked(db, chili), isEmpty);
    final saved = (await db.select(db.mealPlans).get()).single;
    expect(json(saved.settings)['maxMinutes'], 30);
  });

  testWidgets('Must include Chili: planned on exactly one day; a recipe is '
      'never both included and left out (D-057)', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    final chili = await addRecipe(db, 'Chili');
    await addRecipe(db, 'Quesadillas');
    await addPeriod(db, dec(21), dec(27));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');

    Future<void> pick(String title) async {
      await scrollFromTop(tester, find.byTooltip(title));
      await tapVisible(tester, find.byTooltip(title));
      expect(inSheet(title), findsOneWidget);
      await tapVisible(tester, inSheet('Chili'));
    }

    // Left out first, then included: it moves.
    await pick('Leave out a recipe');
    final chip = find.widgetWithText(InputChip, 'Chili', skipOffstage: false);
    expect(chip, findsOneWidget);
    await pick('Must include a recipe');
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(chip).dy,
      lessThan(tester.getTopLeft(find.text('Leave out')).dy),
    );

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save plan');
    expect(await cooked(db, chili), hasLength(1));
    // For this plan only.
    final lastUsed = await PlanRepository(db).startingSettings();
    expect(lastUsed.includedRecipeIds, isEmpty);
  });

  testWidgets('"All days at once" hides the days, and their options stop '
      'applying until "Each day on its own" again (D-057, D-062)', (
    tester,
  ) async {
    final db = await pumpWithRecipes(tester, from: dec(21), to: dec(27));
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');

    // Nothing on Monday 21.
    await setEachDay(tester);
    await openDay(tester, 'Mon 21 Dec');
    await tickMeal(tester, 'Dinner');
    await closeSheet(tester);
    expect(
      find.descendant(
        of: dayRow('Mon 21 Dec'),
        matching: find.text('Nothing planned'),
      ),
      findsOneWidget,
    );

    // All days at once: the days go, the option is kept for later.
    await setEachDay(tester, on: false);
    expect(find.text('Mon 21 Dec'), findsNothing);
    expect(
      find.text("Changes made under By day are kept, but don't apply now."),
      findsOneWidget,
    );
    await setEachDay(tester);
    await scrollTo(tester, dayRow('Mon 21 Dec'));
    expect(
      find.descendant(
        of: dayRow('Mon 21 Dec'),
        matching: find.text('Nothing planned'),
      ),
      findsOneWidget,
    );
    await setEachDay(tester, on: false);

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save plan');
    final meals = await (db.select(
      db.plannedMeals,
    )..where((m) => m.deletedAt.isNull())).get();
    expect(meals.map((m) => m.day), contains(dec(21)));
    final saved = (await db.select(db.mealPlans).get()).single;
    expect(json(saved.settings)['perDay'], isFalse);
    expect(json(saved.settings)['dates'], {
      '2026-12-21': {'meals': <String>[]},
    });
  });

  testWidgets('Each day on its own (D-062, D-110): only the days show, each '
      'with its Must include and its meals\' People and Leave out; Generate '
      'follows them', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    final chili = await addRecipe(db, 'Chili');
    final quesadillas = await addRecipe(db, 'Quesadillas');
    await addPeriod(db, dec(21), dec(27));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');

    // All days at once: the plan's own settings, no days.
    expect(await eachDayShown(tester), isFalse);
    expect(find.text('Meals'), findsOneWidget);
    expect(find.byTooltip('More people'), findsOneWidget);
    expect(find.text('Mon 21 Dec'), findsNothing);
    for (final heading in ['Must include', 'Leave out']) {
      await scrollTo(tester, find.text(heading));
      expect(find.text(heading), findsOneWidget);
    }

    // Each day on its own: the days, and none of the plan's own.
    await setEachDay(tester);
    expect(find.text('Meals'), findsNothing);
    expect(find.byTooltip('More people'), findsNothing);
    expect(find.text('Mon 21 Dec'), findsOneWidget);
    expect(
      find.descendant(of: dayRow('Wed 23 Dec'), matching: find.text('Dinner')),
      findsOneWidget,
    );
    // Leftovers and Variety are for every day either way.
    for (final heading in ['Leftovers', 'Variety']) {
      await scrollTo(tester, find.text(heading));
      expect(find.text(heading), findsOneWidget);
    }
    for (final heading in ['Must include', 'Leave out']) {
      expect(find.text(heading, skipOffstage: false), findsNothing);
    }

    // Wednesday: Chili, and a dinner for two with no Quesadillas.
    await openDay(tester, 'Wed 23 Dec');
    await tapVisible(tester, find.byTooltip('Must include a recipe'));
    await tapVisible(tester, inSheet('Chili'));
    await openMeal(tester, 'Dinner');
    await tapVisible(tester, find.byTooltip('More people').last);
    await tapVisible(tester, find.byTooltip('Leave out a recipe').last);
    await tapVisible(tester, inSheet('Quesadillas'));
    await closeSheet(tester);
    await closeSheet(tester);
    expect(
      find.descendant(
        of: dayRow('Wed 23 Dec'),
        matching: find.text('Dinner · 2 people · with Chili · no Quesadillas'),
      ),
      findsOneWidget,
    );

    // Thursday: no Chili, not even Wednesday's leftovers.
    await openDay(tester, 'Thu 24 Dec');
    await openMeal(tester, 'Dinner');
    await tapVisible(tester, find.byTooltip('Leave out a recipe').last);
    await tapVisible(tester, inSheet('Chili'));
    await closeSheet(tester);
    await closeSheet(tester);
    expect(
      find.descendant(
        of: dayRow('Thu 24 Dec'),
        matching: find.text('Dinner · no Chili'),
      ),
      findsOneWidget,
    );

    // Friday's dinner: left out, then included: it moves, and the dinner
    // leaves out nothing of its own again.
    await openDay(tester, 'Fri 25 Dec');
    await openMeal(tester, 'Dinner');
    await tapVisible(tester, find.byTooltip('Leave out a recipe').last);
    await tapVisible(tester, inSheet('Chili'));
    await tapVisible(tester, find.byTooltip('Must include a recipe').last);
    await tapVisible(tester, inSheet('Chili'));
    await closeSheet(tester);
    await closeSheet(tester);
    expect(
      find.descendant(
        of: dayRow('Fri 25 Dec'),
        matching: find.text('Dinner · with Chili'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save plan');
    final meals = await (db.select(
      db.plannedMeals,
    )..where((m) => m.deletedAt.isNull())).get();
    PlannedMeal on(int day) => meals.singleWhere((m) => m.day == dec(day));
    expect(
      [on(23).recipeId, on(23).mode, on(23).people, on(23).servings],
      [chili, MealMode.cook, 2, 2],
    );
    expect([on(24).recipeId, on(24).mode], [quesadillas, MealMode.cook]);
    expect([on(25).recipeId, on(25).mode], [chili, MealMode.cook]);
    expect(await cooked(db, chili), hasLength(2));
    final saved = (await db.select(db.mealPlans).get()).single;
    expect(json(saved.settings)['dates'], {
      '2026-12-23': {
        'includedRecipeIds': [chili],
        'mealRules': {
          'dinner': {
            'people': 2,
            'leaveOut': {
              'recipeIds': [quesadillas],
              'tagIds': <String>[],
              'ingredients': <String>[],
            },
          },
        },
      },
      '2026-12-24': {
        'mealRules': {
          'dinner': {
            'leaveOut': {
              'recipeIds': [chili],
              'tagIds': <String>[],
              'ingredients': <String>[],
            },
          },
        },
      },
      '2026-12-25': {
        'mealRules': {
          'dinner': {
            'includedRecipeIds': [chili],
          },
        },
      },
    });
  });

  testWidgets('single items (D-108): Banana ticked for Breakfast in My '
      'ingredients; Adjust → Breakfast → Single items, 2: a breakfast of '
      'two items', (tester) async {
    final db = await pumpWithRecipes(tester, from: dec(21), to: dec(21));
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Yogurt',
        per: parseFoodAmount('1 cup')!,
        kcal: 150,
        meals: const {MealSlot.breakfast},
      ),
    );

    // Banana through the form, ticked for Breakfast.
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Foods');
    await tester.tap(find.byTooltip('Add an ingredient'));
    await tester.pumpAndSettle();
    Finder field(String label) => find.descendant(
      of: find.byType(OwnFoodSheet),
      matching: fieldLabelled(label),
    );
    await tester.enterText(field('Name'), 'Banana');
    await tester.enterText(field('Serving size'), '1 medium');
    await tester.enterText(field('Calories'), '105');
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Breakfast'));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save').last);
    expect(find.textContaining('Good for breakfast'), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();

    await openPlanSheet(tester);
    await tapText(tester, 'Settings');
    await tickMeal(tester, 'Breakfast');
    await openMeal(tester, 'Breakfast');
    expect(inSheet('Main dish'), findsOneWidget);
    await tapVisible(tester, inSheet('Simple foods'));
    await tapVisible(tester, inSheet('2').first);
    await closeSheet(tester);
    expect(
      find.descendant(
        of: mealRow('Breakfast'),
        matching: find.textContaining('2 simple foods'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(find.text('Banana'), findsOneWidget);
    expect(find.text('Yogurt'), findsOneWidget);
    expect(find.textContaining('Breakfast · Item'), findsNWidgets(2));
    await tapText(tester, 'Save plan');

    final breakfast = await (db.select(db.plannedMeals).join([
      innerJoin(db.recipes, db.recipes.id.equalsExp(db.plannedMeals.recipeId)),
    ])..where(db.plannedMeals.slot.equalsValue(MealSlot.breakfast))).get();
    expect(
      {for (final r in breakfast) r.readTable(db.recipes).title},
      {'Banana', 'Yogurt'},
    );
  });

  testWidgets('drinks (D-210): Milk marked a drink in Ingredients; Adjust → '
      'Dinner → Drink… names it: every dinner has it as its drink', (
    tester,
  ) async {
    final db = await pumpWithRecipes(tester, from: dec(21), to: dec(21));
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Foods');
    await tester.tap(find.byTooltip('Add an ingredient'));
    await tester.pumpAndSettle();
    Finder field(String label) => find.descendant(
      of: find.byType(OwnFoodSheet),
      matching: fieldLabelled(label),
    );
    await tester.enterText(field('Name'), 'Milk');
    await tester.enterText(field('Serving size'), '1 cup (244 g)');
    await tester.enterText(field('Calories'), '122');
    // Ticked for breakfast only: named on dinner, it still goes there.
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Breakfast'));
    await tapVisible(tester, find.byKey(const Key('own-drink')));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save').last);
    expect(find.textContaining('A drink for breakfast'), findsOneWidget);
    expect((await OwnFoodRepository(db).all()).single.isDrink, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();

    await openPlanSheet(tester);
    await tapText(tester, 'Settings');
    await openMeal(tester, 'Dinner');
    await tapVisible(tester, inSheet('Drink…'));
    await tapVisible(tester, find.widgetWithText(ListTile, 'Milk'));
    expect(find.widgetWithText(InputChip, 'Milk'), findsOneWidget);
    await closeSheet(tester);
    expect(
      find.descendant(
        of: mealRow('Dinner'),
        matching: find.textContaining('Milk to drink'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    expect(find.textContaining('Dinner · Drink'), findsOneWidget);
    await tapText(tester, 'Save plan');
    final dinner = await (db.select(db.plannedMeals).join([
      innerJoin(db.recipes, db.recipes.id.equalsExp(db.plannedMeals.recipeId)),
    ])..where(db.plannedMeals.slot.equalsValue(MealSlot.dinner))).get();
    expect([
      for (final r in dinner) r.readTable(db.recipes).title,
    ], contains('Milk'));
  });

  testWidgets('with targets set, each day of a proposed plan says how close '
      'it comes (D-109)', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await RecipeRepository(db).saveRecipe(
      const RecipeDraft(
        title: 'Chili',
        servings: 1,
        nutrition: ServingNutrition(kcal: 650, protein: 40),
      ),
    );
    await SettingsRepository(
      db,
    ).setBodyProfile(const BodyProfile(ownKcal: 2000, ownProtein: 120));
    await addPeriod(db, dec(21), dec(21));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Generate');
    // Dinner of Chili: 650 of dinner's 35 % of 2,000; the other meals
    // are eaten anyway (D-140).
    expect(
      find.text(
        '≈\u00a0650 of 700\u00a0kcal · 40 of 42\u00a0g protein · leaves '
        'room for breakfast, lunch and snack',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Split by meal (D-160): breakfast skipped, its share goes to '
      'the other meals, the sheet shows their part of the day, and the plan '
      'aims dinner at it', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await RecipeRepository(db).saveRecipe(
      const RecipeDraft(
        title: 'Chili',
        servings: 1,
        nutrition: ServingNutrition(kcal: 650, protein: 40),
      ),
    );
    await SettingsRepository(
      db,
    ).setBodyProfile(const BodyProfile(ownKcal: 2000, ownProtein: 120));
    await addPeriod(db, dec(21), dec(21));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');
    final row = find.text('≈\u00a02,000\u00a0kcal · 120\u00a0g protein');
    await scrollTo(tester, row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(inSheet('Split by meal'), findsOneWidget);
    expect(inSheet('Eaten anyway'), findsNothing);
    expect(inSheet('If not planned:'), findsNWidgets(5));
    // Breakfast, lunch, dinner and snack make 100 %: only brunch (skipped
    // unless planned) says how much of the day it is.
    expect(inSheet('0% of your day'), findsOneWidget);
    expect(inSheet('40% of your day'), findsNothing);

    // Breakfast (the first row) skipped: 25 of 100 goes to the rest.
    final skip = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.widgetWithText(ChoiceChip, 'Skipped'),
    );
    await tapVisible(tester, skip.first);
    expect(inSheet('0% of your day'), findsNWidgets(2));
    expect(inSheet('40% of your day'), findsOneWidget); // lunch, 30 of 75
    expect(inSheet('47% of your day'), findsOneWidget); // dinner, 35 of 75
    expect(inSheet('13% of your day'), findsOneWidget); // snack, 10 of 75

    // Back to Still eaten: as before.
    final eaten = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.widgetWithText(ChoiceChip, 'Still eaten'),
    );
    await tapVisible(tester, eaten.first);
    expect(inSheet('40% of your day'), findsNothing);
    await tapVisible(tester, skip.first);
    await closeSheet(tester);

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    // Dinner aims at 35 of 75 of 2,000 ≈ 930 kcal, not 700.
    expect(find.textContaining('of 930\u00a0kcal · '), findsOneWidget);
    expect(
      find.textContaining('leaves room for lunch and snack'),
      findsOneWidget,
    );
  });

  testWidgets('Adjust → Targets (D-140): numbers just for planning and a '
      'budget; the plan gives your portion to reach them; set it by hand; '
      'Weight and graphs keeps its own', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await RecipeRepository(db).saveRecipe(
      const RecipeDraft(
        title: 'Chili',
        servings: 1,
        costPerServingCents: 300,
        nutrition: ServingNutrition(kcal: 650, protein: 40),
      ),
    );
    final settings = SettingsRepository(db);
    await settings.setBodyProfile(
      const BodyProfile(ownKcal: 2000, ownProtein: 120),
    );
    await addPeriod(db, dec(15), dec(15));
    await tester.pumpAndSettle();
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');

    // The row shows Weight and graphs' targets.
    final graphs = find.text('≈\u00a02,000\u00a0kcal · 120\u00a0g protein');
    await scrollTo(tester, graphs);
    await tester.tap(graphs);
    await tester.pumpAndSettle();
    expect(inSheet('Plan to hit targets'), findsOneWidget);
    await tapVisible(tester, inSheet('Custom'));
    // The boxes start from Weight and graphs' numbers.
    expect(find.widgetWithText(TextField, '2000'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Calories'), '3000');
    final budget = find.widgetWithText(TextField, 'No budget');
    await tester.ensureVisible(budget);
    await tester.enterText(budget, '70');
    await tester.pumpAndSettle();
    await closeSheet(tester);
    expect(
      find.text(
        '≈\u00a03,000\u00a0kcal · 120\u00a0g protein (custom) · '
        r'$70 a week',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    // Dinner wants its 35 % of 3,000 = 1,050: Chili ×1½ ≈ 975.
    expect(
      find.text(
        '≈\u00a0980 of 1,050\u00a0kcal · 60 of 42\u00a0g protein · leaves '
        'room for breakfast, lunch and snack',
      ),
      findsOneWidget,
    );
    expect(find.text('Dinner · 2 servings · you eat 1½'), findsOneWidget);
    // 2 servings at $3, of $70 a week's $10 for the day.
    expect(find.text('≈\u00a0\$6.00 of \$10 for this day'), findsOneWidget);

    // By hand: 2 servings, then Undo.
    await tapText(tester, 'Chili');
    await tapVisible(tester, inSheet('2'));
    expect(find.text('Dinner · 2 servings · you eat 2'), findsOneWidget);
    expect(
      find.text("Your portion: 2 servings of today's dinner"),
      findsOneWidget,
    );
    await tapText(tester, 'Undo');
    expect(find.text('Dinner · 2 servings · you eat 1½'), findsOneWidget);

    await tapText(tester, 'Save plan');
    expect(find.textContaining('you eat 1½'), findsOneWidget);
    final saved = await db.select(db.plannedMeals).getSingle();
    expect((saved.portion, saved.servings), (1.5, 2));
    // Weight and graphs' targets are as they were.
    expect((await settings.profile())?.ownKcal, 2000);
  });

  testWidgets('Plan settings (D-151): each section has a heading bigger than '
      'its chips, on one line; an ⓘ says what it does', (tester) async {
    await pumpWithRecipes(tester, from: dec(21), to: dec(27));
    await openPlanSheet(tester);
    await tapText(tester, 'Settings');

    final heading = find.text('Leftovers');
    await scrollTo(tester, heading);
    final chip = find.widgetWithText(ChoiceChip, 'Automatic');
    final headingSize = tester.widget<Text>(heading).style!.fontSize!;
    final chipText = find.descendant(of: chip, matching: find.byType(Text));
    final chipSize = DefaultTextStyle.of(
      tester.element(chipText),
    ).style.merge(tester.widget<Text>(chipText).style).fontSize!;
    expect(headingSize, greaterThan(chipSize));
    // "Nutrition targets" fits on one line next to its ⓘ.
    final targets = find.text('Nutrition targets');
    await scrollUp(tester, targets);
    expect(tester.getSize(targets).height, lessThan(headingSize * 2));

    await tester.tap(find.byTooltip('About Leftovers'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('Automatic: '),
      ),
      findsOneWidget,
    );
    await tapText(tester, 'OK');
    expect(find.byType(AlertDialog), findsNothing);
  });
}
