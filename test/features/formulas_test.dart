import 'package:drift/drift.dart' show innerJoin;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/formulas/formula_editor_screen.dart';
import 'package:meal_planner/features/formulas/formulas_screen.dart';

import '../helpers.dart';

/// Meal formulas (D-105, D-415): More → Meal formulas, and plans made
/// from them.

/// Tuesday 15 December 2026, noon.
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));
const sandwiches = ['Turkey sandwich', 'Ham sandwich', 'Grilled cheese'];
const snacks = ['Chips', 'Raisins', 'Yogurt', 'Cheese stick', 'Apple'];

/// Three recipes tagged Sandwich, Chili for any meal, and five simple
/// foods, good for lunch.
Future<AppDatabase> pumpKitchen(WidgetTester tester) async {
  final db = await pumpApp(tester, overrides: [clock]);
  final tag = await TagRepository(db).addTag(TagKind.custom, 'Sandwich');
  for (final s in sandwiches) {
    await addRecipe(db, s, tagIds: {tag.id});
  }
  await addRecipe(db, 'Chili');
  for (final s in snacks) {
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: s,
        per: parseFoodAmount('1')!,
        meals: const {MealSlot.lunch},
      ),
    );
  }
  await PeriodRepository(
    db,
    PlanRepository(db),
  ).addPeriod(Day(2026, 12, 15), Day(2026, 12, 15));
  await tester.pumpAndSettle();
  return db;
}

Future<void> saveLunchFormula(AppDatabase db) async {
  // The one the recipes have: the app starts with a course "Sandwich" too.
  final tag = (await db.select(db.tags).get()).singleWhere(
    (t) => t.name == 'Sandwich' && t.kind == TagKind.custom,
  );
  await FormulaRepository(db).save(
    MealFormula(
      id: '',
      name: 'Sandwich lunch',
      meals: const {MealSlot.lunch},
      parts: [
        FormulaPart(tagIds: [tag.id]),
        const FormulaPart(count: 3, anySide: true),
      ],
    ),
  );
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder chip(String label) => find.descendant(
  of: find.byType(BottomSheet).last,
  matching: find.widgetWithText(FilterChip, label, skipOffstage: false),
);

Finder choice(String label) => find.descendant(
  of: find.byType(BottomSheet).last,
  matching: find.widgetWithText(ChoiceChip, label, skipOffstage: false),
);

Future<void> openFormulas(WidgetTester tester) async {
  await tester.tap(navTab('More'));
  await tester.pumpAndSettle();
  await tap(tester, find.text('Meal formulas'));
}

/// Plan meals → Settings, with Lunch ticked and its sheet open.
Future<void> openLunchSettings(WidgetTester tester) async {
  await tester.tap(navTab('Plan'));
  await tester.pumpAndSettle();
  await tap(tester, find.text('Plan meals'));
  await tap(tester, find.text('Settings').first);
  final row = find.widgetWithText(ListTile, 'Lunch').last;
  await tap(tester, find.descendant(of: row, matching: find.byType(Checkbox)));
  await tap(tester, find.descendant(of: row, matching: find.text('Lunch')));
}

/// The titles of the plan screen's rows, top to bottom.
List<String> planned(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text)))
    if ([...sandwiches, ...snacks, 'Chili'].contains(t.data)) t.data!,
];

void main() {
  testWidgets('a new one from More: any Sandwich and 3 of any side, for '
      'lunch, named by itself; then changed, deleted and undone', (
    tester,
  ) async {
    final db = await pumpKitchen(tester);
    await openFormulas(tester);
    expect(find.text('No meal formulas yet'), findsOneWidget);
    await tap(tester, find.text('New meal formula'));

    // Saving without a dish, then without a meal, says what's missing.
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Add a dish first'), findsOneWidget);

    await tap(tester, find.widgetWithText(OutlinedButton, 'Main dish'));
    await tap(tester, chip('Any Sandwich'));
    await tap(tester, find.text('Done'));
    expect(find.widgetWithText(ListTile, 'Any Sandwich'), findsOneWidget);

    await tap(tester, find.text('Add a dish'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, chip('Any side'));
    await tap(tester, find.text('Done'));
    expect(find.text('3 × Any side'), findsOneWidget);

    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Pick a meal it’s for'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilterChip, 'Lunch'));
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));

    expect(find.byType(FormulasScreen), findsOneWidget);
    expect(find.text('Any Sandwich and any side'), findsOneWidget);
    expect(
      find.textContaining('Any Sandwich + 3 × Any side\nLunch'),
      findsOneWidget,
    );
    final saved = (await FormulaRepository(db).all()).single;
    expect([for (final p in saved.parts) p.count], [1, 3]);

    // Change its name.
    await tap(tester, find.text('Any Sandwich and any side'));
    await tester.enterText(find.byType(TextField), 'Sandwich lunch');
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Sandwich lunch'), findsOneWidget);

    // Swipe it away, and back.
    await tester.drag(find.text('Sandwich lunch'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Deleted Sandwich lunch'), findsOneWidget);
    expect(find.text('No meal formulas yet'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect(find.text('Sandwich lunch'), findsOneWidget);

    // Deleted from its own page.
    await tap(tester, find.text('Sandwich lunch'));
    await tap(tester, find.byTooltip('Delete'));
    expect(find.byType(FormulaEditorScreen), findsNothing);
    expect(await FormulaRepository(db).all(), isEmpty);
  });

  testWidgets('the search finds recipes, simple foods and tags; × takes one '
      'off; too few to pick from says so', (tester) async {
    await pumpKitchen(tester);
    await openFormulas(tester);
    await tap(tester, find.text('New meal formula'));
    await tap(tester, find.widgetWithText(OutlinedButton, 'Main dish'));
    expect(chip('Turkey sandwich'), findsNothing);

    final search = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, 'chi');
    await tester.pumpAndSettle();
    expect(chip('Chips'), findsOneWidget);
    expect(chip('Any Sandwich'), findsNothing);
    await tap(tester, chip('Chili'));
    await tap(tester, find.byTooltip('More'));
    expect(find.text('Only 1 dish to pick from'), findsOneWidget);
    await tester.enterText(search, 'sandw');
    await tester.pumpAndSettle();
    await tap(tester, chip('Ham sandwich'));
    expect(find.text('Only 1 dish to pick from'), findsNothing);
    await tester.enterText(search, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing called "zzz".'), findsOneWidget);

    // Off with its ×; the page then says the 2 can't be picked.
    final ham = find.widgetWithText(InputChip, 'Ham sandwich');
    await tap(
      tester,
      find.descendant(of: ham, matching: find.byTooltip('Take off')),
    );
    await tap(tester, find.text('Done'));
    expect(find.text('2 × Chili'), findsOneWidget);
    expect(find.text('Only 1 dish to pick from'), findsOneWidget);

    // Back asks first.
    await pressBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tap(tester, find.text('Discard'));
    expect(find.byType(FormulasScreen), findsOneWidget);
    expect(find.text('No meal formulas yet'), findsOneWidget);
  });

  testWidgets('a lunch made only from formulas: planned, one side swapped, '
      'all swapped with Undo, and saved', (tester) async {
    final db = await pumpKitchen(tester);
    await saveLunchFormula(db);
    await openLunchSettings(tester);
    expect(find.text('Sides'), findsOneWidget);
    await tap(tester, choice('Meal formulas'));
    expect(find.text('Sides'), findsNothing);
    expect(find.text('Mains'), findsNothing);
    expect(find.text('Picks from: Sandwich lunch'), findsOneWidget);
    await tap(tester, find.text('Done'));
    expect(find.textContaining('A meal formula'), findsOneWidget);

    await tap(tester, find.text('Generate'));
    final before = planned(tester);
    expect(sandwiches, contains(before.first));
    expect(before.skip(1).take(3).toSet(), hasLength(3));
    expect(snacks, containsAll(before.skip(1).take(3)));
    expect(find.textContaining('Lunch · Sandwich lunch'), findsOneWidget);
    expect(find.textContaining('Lunch · Side'), findsNWidgets(3));

    // One side: another of the two left.
    await tap(tester, find.byTooltip('Swap side').first);
    final swapped = planned(tester);
    expect(swapped[1], isNot(before[1]));
    expect(swapped[0], before[0]);
    expect(swapped.sublist(2, 4), before.sublist(2, 4));

    await tap(tester, find.text(swapped.first));
    expect(find.text('Tue 15 Dec · Lunch · Sandwich lunch'), findsOneWidget);
    await tap(tester, find.text('Swap all dishes'));
    expect(find.text("New dishes for today's lunch"), findsOneWidget);
    expect(planned(tester).first, isNot(swapped.first));
    await tap(tester, find.text('Undo'));
    expect(planned(tester), swapped);

    await tap(tester, find.text('Save plan'));
    final lunch = await (db.select(db.plannedMeals).join([
      innerJoin(db.recipes, db.recipes.id.equalsExp(db.plannedMeals.recipeId)),
    ])..where(db.plannedMeals.slot.equalsValue(MealSlot.lunch))).get();
    expect({
      for (final r in lunch) r.readTable(db.recipes).title,
    }, swapped.take(4).toSet());
  });

  testWidgets('with no formula for lunch, its settings start one', (
    tester,
  ) async {
    await pumpKitchen(tester);
    await openLunchSettings(tester);
    await tap(tester, choice('Meal formulas'));
    expect(find.text('No meal formula for lunch yet.'), findsOneWidget);
    await tap(tester, find.text('New meal formula'));
    expect(find.byType(FormulaEditorScreen), findsOneWidget);
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Lunch'))
          .selected,
      isTrue,
    );
    await tap(tester, find.widgetWithText(OutlinedButton, 'Main dish'));
    await tap(tester, chip('Any Sandwich'));
    await tap(tester, find.text('Done').last);
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));

    // Back on the lunch's sheet, which now names it.
    expect(find.text('Picks from: Any Sandwich'), findsOneWidget);
  });
}
