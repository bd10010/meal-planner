import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';

/// Monday 21 to Sunday 27 December 2026.
final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
final mon = (week.start, MealSlot.dinner);
final tue = (week.start.add(1), MealSlot.dinner);
final wed = (week.start.add(2), MealSlot.dinner);

/// [n] plain dinner-or-lunch recipes, r00 … r(n-1).
List<PlannerRecipe> plain(int n) => [
  for (var i = 0; i < n; i++)
    PlannerRecipe(id: 'r${i.toString().padLeft(2, '0')}', title: 'Recipe $i'),
];

PlanEditor editor(
  List<PlannerRecipe> recipes, {
  PlanSettings settings = const PlanSettings(),
  List<KeptMeal> kept = const [],
  Day? shop,
  int seed = 1,
}) => PlanEditor(
  settings: settings,
  period: week,
  recipes: recipes,
  kept: kept,
  shoppingDay: shop,
  seed: seed,
);

/// "Mon cook r03 ×2"-style lines.
List<String> lines(PlanEditor e) => [
  for (final m in e.meals)
    '${weekdayName(m.day.weekday).substring(0, 3)} ${m.mode.name} '
        '${m.recipeId} ×${m.servings}',
];

void main() {
  test('starts as the planner\'s plan for the seed', () {
    final recipes = plain(10);
    final e = editor(recipes, seed: 3);
    final plan = generatePlan(
      settings: const PlanSettings(),
      period: week,
      recipes: recipes,
      seed: 3,
    );
    expect(e.meals.map((m) => '$m'), plan.meals.map((m) => '$m'));
    expect(e.seed, 3);
    expect(e.slots, hasLength(7));
    expect(e.locked, isEmpty);
  });

  test('a locked meal keeps its leftovers through regenerating; the rest '
      'changes', () {
    final e = editor(plain(30));
    final monday = e.draftAt(mon)!;
    e.toggleLock(tue); // Tuesday's leftovers lock Monday too.
    expect(e.locked, {mon, tue});

    final before = lines(e);
    for (var seed = 2; seed < 6; seed++) {
      e.regenerate(seed);
      expect(e.draftAt(mon).toString(), monday.toString());
      expect(e.draftAt(tue)!.leftoverOf, mon);
    }
    expect(lines(e), isNot(before));
    expect(e.seed, 5);

    e.toggleLock(mon);
    expect(e.locked, isEmpty);
  });

  test('another suggestion: a recipe not planned elsewhere that week, '
      'carried to the leftovers with the same servings; each tap a new one, '
      'then the week\'s others, then round again', () {
    final e = editor(plain(6));
    final first = e.draftAt(mon)!.recipeId;
    final others = {
      for (final m in e.meals)
        if (m.key != mon && m.leftoverOf != mon) m.recipeId,
    };
    expect(others, hasLength(3));

    final seen = <String?>{};
    for (var i = 0; i < 2; i++) {
      expect(e.suggestAnother(mon, i), isTrue);
      final now = e.draftAt(mon)!;
      expect(now.servings, 2);
      expect(e.draftAt(tue)!.recipeId, now.recipeId);
      seen.add(now.recipeId);
    }
    // 6 recipes, 3 planned on other days: the other 2 come first.
    expect(seen, hasLength(2));
    expect(seen.intersection({first, ...others}), isEmpty);

    // Then the week's other recipes, then the round starts again.
    final later = [
      for (var i = 2; i < 8; i++)
        if (e.suggestAnother(mon, i)) e.draftAt(mon)!.recipeId,
    ];
    expect(later, hasLength(6));
    expect(later.take(3).toSet(), others);
  });

  test('another suggestion fails only when no other recipe fits', () {
    final e = editor(plain(1), settings: const PlanSettings().onlyOn({1}));
    expect(e.suggestAnother(mon, 1), isFalse);
    expect(e.draftAt(mon)!.recipeId, 'r00');
  });

  test('leftovers given a recipe become a meal of their own, and the meal '
      'they came from is made for fewer', () {
    final e = editor(plain(10));
    final monday = e.draftAt(mon)!.recipeId;
    expect(e.suggestAnother(tue, 1), isTrue);
    final tuesday = e.draftAt(tue)!;
    expect(tuesday.mode, MealMode.cook);
    expect(tuesday.leftoverOf, isNull);
    expect(tuesday.recipeId, isNot(monday));
    expect(tuesday.servings, 1);
    expect(e.draftAt(mon)!.servings, 1);
    expect(e.draftAt(mon)!.recipeId, monday);
  });

  test('the owner\'s pick is cooked the way that fits the day\'s limit, '
      'and is locked with its leftovers', () {
    const wings = PlannerRecipe(
      id: 'wings',
      title: 'Wings',
      totalMinutes: 50,
      variants: [
        PlannerVariant(id: 'oven', name: 'Oven', totalMinutes: 50),
        PlannerVariant(id: 'air', name: 'Air fryer', totalMinutes: 25),
      ],
    );
    final e = editor(
      [...plain(10), wings],
      settings: const PlanSettings(
        days: {DateTime.monday: DayRule(maxMinutes: 30)},
      ),
    );
    e.setRecipe(mon, 'wings');
    expect(e.draftAt(mon)!.variantId, 'air');
    expect(e.draftAt(tue)!.recipeId, 'wings');
    expect(e.locked, {mon, tue});

    // No limit on Wednesday: its own way.
    e.setRecipe(wed, 'wings');
    expect(e.draftAt(wed)!.variantId, isNull);
    expect(e.recipe('wings')!.variants.last.name, 'Air fryer');
  });

  test('removing: a cooked meal takes its leftovers, whose day opens up '
      'again; removed meals stay empty when regenerating; Undo', () {
    final e = editor(plain(10));
    final undo = e.state;
    e.toggleLock(mon);
    e.remove(mon);
    expect(e.draftAt(mon), isNull);
    expect(e.draftAt(tue), isNull);
    expect(e.isRemoved(mon), isTrue);
    expect(e.isRemoved(tue), isFalse);
    expect(e.locked, isEmpty);

    e.regenerate(2);
    expect(e.draftAt(mon), isNull);
    expect(e.draftAt(tue)!.mode, MealMode.cook);

    e.restore(undo);
    expect(e.draftAt(mon)!.servings, 2);
    expect(e.draftAt(tue)!.mode, MealMode.leftovers);
    expect(e.isRemoved(mon), isFalse);

    // Removing leftovers: Monday is made for one.
    e.remove(tue);
    expect(e.draftAt(mon)!.servings, 1);
    expect(e.isRemoved(tue), isTrue);

    // A removed meal can be filled again.
    expect(e.suggestAnother(tue, 1), isTrue);
    expect(e.draftAt(tue)!.mode, MealMode.cook);
    expect(e.isRemoved(tue), isFalse);
  });

  test('meals already on the calendar aren\'t planned or offered', () {
    final e = editor(
      plain(10),
      kept: [KeptMeal(day: mon.$1, slot: MealSlot.dinner, recipeId: 'r00')],
    );
    expect(e.slots, isNot(contains(mon)));
    expect(e.draftAt(mon), isNull);
    expect(e.meals.map((m) => m.recipeId), isNot(contains('r00')));
    for (var i = 0; i < 6; i++) {
      e.suggestAnother(wed, i);
      expect(e.draftAt(wed)!.recipeId, isNot('r00'));
    }
  });

  test('storageAt: what to freeze when you shop, and what may not keep, '
      'for a cooked meal; leftovers need nothing (D-048)', () {
    const chicken = Perishable('chicken thighs', ShelfLife(1, freezes: true));
    const cucumber = Perishable('cucumber', ShelfLife(4));
    final recipes = [
      ...plain(10),
      const PlannerRecipe(id: 'chicken', title: 'C', perishables: [chicken]),
      const PlannerRecipe(id: 'salad', title: 'S', perishables: [cucumber]),
    ];
    final fri = (week.start.add(4), MealSlot.dinner);
    final thu = (week.start.add(3), MealSlot.dinner);

    // Shopped the Sunday before.
    final e = editor(recipes, shop: week.start.add(-1))
      ..setRecipe(mon, 'chicken')
      ..setRecipe(wed, 'chicken')
      ..setRecipe(fri, 'salad');
    expect(e.storageAt(mon).fresh, isTrue);
    expect(e.storageAt(wed).freeze, [chicken]);
    expect(e.storageAt(wed).spoils, isEmpty);
    expect(e.storageAt(thu).fresh, isTrue); // Wednesday's leftovers
    expect(e.storageAt(fri).spoils, [cucumber]);
    expect(e.storageAt(fri).keeps, isFalse);

    // Shopped on the period's first day: the cucumber keeps until Friday.
    final onMonday = editor(recipes)..setRecipe(fri, 'salad');
    expect(onMonday.storageAt(fri).fresh, isTrue);
  });

  test('a recipe that needs prep ahead stays off a meal whose prep should '
      'have started, whatever is tapped; the clock is read each time '
      '(D-051)', () {
    var now = DateTime(2026, 12, 21, 12); // Mon 21 at noon.
    final e = PlanEditor(
      settings: const PlanSettings(leftovers: LeftoverRule.off),
      period: week,
      recipes: [
        const PlannerRecipe(
          id: 'tikka',
          title: 'Tikka masala',
          leadTimeMinutes: 720,
        ),
        ...plain(3),
      ],
      now: () => now,
      seed: 1,
    );
    for (var seed = 1; seed <= 10; seed++) {
      e.regenerate(seed);
      expect(e.draftAt(mon)!.recipeId, isNot('tikka'), reason: 'seed $seed');
    }
    final offered = <String?>{};
    for (var seed = 1; seed <= 8; seed++) {
      expect(e.suggestAnother(mon, seed), isTrue);
      offered.add(e.draftAt(mon)!.recipeId);
    }
    expect(offered, {'r00', 'r01', 'r02'});

    // The night before, its marinade can still start in time.
    now = DateTime(2026, 12, 20, 22);
    final later = <String?>{};
    for (var seed = 1; seed <= 8; seed++) {
      expect(e.suggestAnother(mon, seed), isTrue);
      later.add(e.draftAt(mon)!.recipeId);
    }
    expect(later, contains('tikka'));
  });

  test('wayToCook: its own way, a quicker variant, or not at all', () {
    const r = PlannerRecipe(
      id: 'r',
      title: 'R',
      totalMinutes: 60,
      variants: [PlannerVariant(id: 'quick', totalMinutes: 20)],
    );
    expect(wayToCook(r, null), (fits: true, variantId: null));
    expect(wayToCook(r, 60), (fits: true, variantId: null));
    expect(wayToCook(r, 30), (fits: true, variantId: 'quick'));
    expect(wayToCook(r, 10), (fits: false, variantId: null));
    expect(wayToCook(const PlannerRecipe(id: 'x', title: 'X'), 5).fits, isTrue);
  });
}
