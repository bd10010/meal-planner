import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/home_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';
import 'package:meal_planner/features/plan/home_food_parts.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon.
final now = DateTime(2026, 12, 15, 12);
final tuesday = Day(2026, 12, 15);

PantryItem item(String name, {int? until}) => PantryItem(
  id: name,
  name: name,
  key: name.toLowerCase(),
  place: PantryPlace.fridge,
  addedOn: tuesday,
  expiresOn: until == null ? null : Day(2026, 12, until),
);

/// Two dinners, Tuesday and Wednesday. At home: spinach for the pie, milk
/// for nothing, and a serving of Sunday's chili.
Future<AppDatabase> pumpHome(WidgetTester tester) async {
  final db = await pumpApp(
    tester,
    overrides: [clockProvider.overrideWithValue(() => now)],
  );
  final plans = PlanRepository(db, now: () => now);
  final chili = await addRecipe(db, 'Chili', ingredients: '1 lb ground beef');
  await addRecipe(
    db,
    'Spinach pie',
    ingredients: '10 oz spinach\n1 sheet puff pastry',
    servings: 1,
  );
  await PeriodRepository(db, plans).addPeriod(tuesday, tuesday.add(1));
  final cooked = await plans.addMeal(
    day: tuesday.add(-2),
    slot: MealSlot.dinner,
    recipeId: chili,
    servings: 2,
    people: 1,
  );
  await plans.setStatus(cooked, MealStatus.made);
  final pantry = PantryRepository(db, now: () => now);
  await pantry.addItem('Spinach', quantity: 10, unit: 'oz');
  final milk = await pantry.addItem('milk');
  await pantry.setExpiry(milk, tuesday.add(1));
  await tester.pumpAndSettle();
  return db;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a plan starts with the leftovers, uses the spinach, and says '
      'the milk is left; saved, the leftovers list knows its meal', (
    tester,
  ) async {
    final db = await pumpHome(tester);
    await tapText(tester, 'Plan meals');
    await tapText(tester, 'Generate');

    expect(
      find.text('Uses 1 food and 1 meal of leftovers you have.'),
      findsOneWidget,
    );
    expect(
      find.text("Won't keep and not in this plan: milk (use by tomorrow)."),
      findsOneWidget,
    );
    // Sunday's chili tonight, the pie tomorrow.
    expect(find.text('Dinner · Leftovers you have'), findsOneWidget);
    expect(find.textContaining('Uses your spinach'), findsOneWidget);

    await tapText(tester, 'Save plan');
    final dish = (await LeftoverRepository(db, now: () => now).dishes()).single;
    expect(dish.plannedFor.single.day, tuesday);
  });

  testWidgets('Settings → Food you have: Off plans without it, and is kept as '
      'Last used', (tester) async {
    final db = await pumpHome(tester);
    await tapText(tester, 'Plan meals');
    await tapText(tester, 'Settings');
    await scrollTo(tester, find.text('Food you have'));
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Prefer').selected, isTrue);
    final off = find.widgetWithText(ChoiceChip, 'Off');
    await tester.ensureVisible(off);
    await tester.pumpAndSettle();
    await tester.tap(off);
    await tester.pumpAndSettle();
    expect(chip('Off').selected, isTrue);
    await tapText(tester, 'Generate');
    expect(find.textContaining('you have'), findsNothing);
    expect(find.textContaining('Uses your'), findsNothing);
    await tapText(tester, 'Save plan');
    expect((await PlanRepository(db).startingSettings()).useHome, UseHome.off);
  });

  testWidgets('with nothing at home the setting says where to add food', (
    tester,
  ) async {
    final db = await pumpApp(
      tester,
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    await addRecipe(db, 'Chili');
    await PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(tuesday, tuesday.add(1));
    await tester.pumpAndSettle();
    await tapText(tester, 'Plan meals');
    await tapText(tester, 'Settings');
    await scrollTo(tester, find.text('Food you have'));
    expect(
      find.text('Nothing there now. Add food in Shopping, under Pantry.'),
      findsOneWidget,
    );
  });

  group('wording', () {
    test('what a dish uses: up to four by name', () {
      expect(usesText(const []), isNull);
      expect(usesText([item('Eggs')]), 'Uses your eggs');
      expect(
        usesText([for (final n in 'abcd'.split('')) item(n)]),
        'Uses your a, b, c and d',
      );
      expect(
        usesText([for (final n in 'abcde'.split('')) item(n)]),
        'Uses your a, b, c and 2 more',
      );
      expect(inSentence('BBQ sauce'), 'BBQ sauce');
    });

    test('the plan: foods counted once, leftovers named', () {
      final eggs = item('Eggs');
      final lines = homeFoodLines(
        HomeFoodUse(
          uses: {
            (tuesday, MealSlot.dinner, 0): [eggs, item('rice')],
            (tuesday.add(1), MealSlot.dinner, 0): [eggs],
          },
          unused: [item('Milk', until: 18)],
          uneaten: [
            HomeLeftover(
              mealId: 'm',
              recipeId: 'chili',
              servings: 1,
              cookedOn: tuesday,
              cookedFor: MealSlot.dinner,
              until: Day(2026, 12, 17),
            ),
          ],
        ),
        today: tuesday,
        titleOf: (_) => 'Chili',
      );
      expect(lines, [
        'Uses 2 foods you have.',
        "Won't keep and not in this plan: milk (use by Fri 18) and "
            'leftover Chili (use by Thu 17).',
      ]);
      expect(
        homeFoodLines(const HomeFoodUse(), today: tuesday, titleOf: (_) => ''),
        isEmpty,
      );
    });

    test('food that is at home is not to freeze when you shop', () {
      const salmon = Perishable('salmon fillets', ShelfLife(1, freezes: true));
      const beef = Perishable('ground beef', ShelfLife(1, freezes: true));
      const both = Storage(freeze: [salmon, beef]);
      expect(toBuyOnly(both, [item('salmon fillets')]).freeze, [beef]);
      expect(toBuyOnly(both, const []).freeze, [salmon, beef]);
    });
  });
}
