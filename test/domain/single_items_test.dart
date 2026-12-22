import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';

/// Single items (D-108) and planning to the targets (D-109).

final wed = Day(2026, 12, 23);
final oneDay = PlanPeriod(wed, wed);

/// A single item ticked for [meals], with [kcal] a serving.
PlannerRecipe item(
  String id,
  double? kcal, {
  Set<MealSlot> meals = const {MealSlot.breakfast},
  double? protein,
}) => PlannerRecipe(
  id: id,
  title: id,
  servings: 1,
  isItem: true,
  isSide: true,
  sideOnly: true,
  mealSlots: meals,
  kcal: kcal,
  protein: protein,
);

final banana = item('banana', 105);
final yogurt = item('yogurt', 150);
final bar = item('bar', 190);
final toast = item('toast', 160);
final oats = item('oats', 300);
final breakfastItems = [banana, yogurt, bar, toast, oats];

/// A breakfast recipe, so a recipe main is possible too.
const pancakes = PlannerRecipe(
  id: 'pancakes',
  title: 'Pancakes',
  mealSlots: {MealSlot.breakfast},
  kcal: 500,
);

/// Only the planned meals are eaten (D-140): the day's whole target is
/// theirs, as these tests had it before meals could be eaten unplanned.
const onlyPlanned = Aim(
  eatenUnplanned: {
    MealSlot.breakfast: false,
    MealSlot.lunch: false,
    MealSlot.dinner: false,
    MealSlot.snack: false,
  },
);

PlanSettings breakfast(Dishes dishes, {Set<MealSlot>? meals}) => PlanSettings(
  meals: meals ?? const {MealSlot.breakfast},
  people: 1,
  leftovers: LeftoverRule.off,
  mealRules: {MealSlot.breakfast: MealRule(dishes: dishes)},
  aim: onlyPlanned,
);

List<PlannedMealDraft> mealAt(PlanResult r, MealSlot slot) => [
  for (final m in r.meals)
    if (m.slot == slot) m,
];

PlanResult run(
  PlanSettings settings,
  List<PlannerRecipe> recipes, {
  PlanTargets? targets,
  List<KeptMeal> kept = const [],
  int seed = 1,
}) => generatePlan(
  settings: settings,
  period: oneDay,
  recipes: recipes,
  targets: targets,
  kept: kept,
  seed: seed,
);

void main() {
  final byId = {
    for (final r in [...breakfastItems, pancakes]) r.id: r,
  };
  double kcalOf(List<PlannedMealDraft> dishes) =>
      dishes.fold(0.0, (a, m) => a + (byId[m.recipeId]!.kcal ?? 0));

  group('a meal of single items (D-108)', () {
    test('fills to its share of the day\'s calories: breakfast alone is '
        'the whole target, about 450, never far past it', () {
      for (var seed = 0; seed < 40; seed++) {
        final r = run(
          breakfast(const Dishes(mainFrom: MainFrom.items)),
          [...breakfastItems, pancakes],
          targets: const PlanTargets(kcal: 450),
          seed: seed,
        );
        final dishes = mealAt(r, MealSlot.breakfast);
        expect(dishes, isNotEmpty);
        expect(dishes.every((m) => m.course == DishCourse.item), isTrue);
        expect(dishes.any((m) => m.recipeId == 'pancakes'), isFalse);
        expect({for (final m in dishes) m.recipeId}.length, dishes.length);
        final kcal = kcalOf(dishes);
        expect(kcal, greaterThanOrEqualTo(405), reason: 'seed $seed: $kcal');
        expect(kcal, lessThanOrEqualTo(450 * 1.25), reason: 'seed $seed');
        expect(
          [for (final m in dishes) m.position],
          [for (var i = 0; i < dishes.length; i++) i],
        );
      }
    });

    test("its share of the day: with lunch and dinner too, breakfast is "
        '25/90 of 1,800 = 500', () {
      final r = run(
        breakfast(
          const Dishes(mainFrom: MainFrom.items),
          meals: const {MealSlot.breakfast, MealSlot.lunch, MealSlot.dinner},
        ),
        [
          ...breakfastItems,
          const PlannerRecipe(id: 'chili', title: 'Chili', kcal: 600),
          const PlannerRecipe(id: 'soup', title: 'Soup', kcal: 600),
        ],
        targets: const PlanTargets(kcal: 1800),
      );
      final kcal = kcalOf(mealAt(r, MealSlot.breakfast));
      expect(kcal, inInclusiveRange(450, 625));
    });

    test('a number of items overrides the target', () {
      for (final n in [1, 3, 5]) {
        final r = run(
          breakfast(Dishes(mainFrom: MainFrom.items, items: n)),
          breakfastItems,
          targets: const PlanTargets(kcal: 450),
        );
        expect(mealAt(r, MealSlot.breakfast), hasLength(n));
      }
    });

    test('without targets or a number: two items', () {
      final r = run(
        breakfast(const Dishes(mainFrom: MainFrom.items)),
        breakfastItems,
      );
      expect(mealAt(r, MealSlot.breakfast), hasLength(Dishes.defaultItems));
    });

    test('only items ticked for the meal; none: a warning', () {
      final r = run(breakfast(const Dishes(mainFrom: MainFrom.items)), [
        item('chips', 150, meals: {MealSlot.lunch}),
        pancakes,
      ]);
      expect(mealAt(r, MealSlot.breakfast), isEmpty);
      expect(
        r.warnings,
        contains('No single items fit breakfast on Wed 23 Dec.'),
      );
    });

    test('a recipe meal never takes an item as its main, even one ticked '
        'for it', () {
      for (var seed = 0; seed < 20; seed++) {
        final r = run(breakfast(const Dishes()), [
          ...breakfastItems,
          pancakes,
        ], seed: seed);
        expect(
          [for (final m in mealAt(r, MealSlot.breakfast)) m.recipeId],
          ['pancakes'],
        );
      }
    });

    test('Either: sometimes a recipe, sometimes items', () {
      final kinds = {
        for (var seed = 0; seed < 30; seed++)
          mealAt(
            run(breakfast(const Dishes(mainFrom: MainFrom.either)), [
              ...breakfastItems,
              pancakes,
            ], seed: seed),
            MealSlot.breakfast,
          ).first.course,
      };
      expect(kinds, {DishCourse.main, DishCourse.item});
    });

    test('Either with no item that fits: the recipe', () {
      for (var seed = 0; seed < 10; seed++) {
        final r = run(breakfast(const Dishes(mainFrom: MainFrom.either)), [
          pancakes,
        ], seed: seed);
        expect(
          [for (final m in mealAt(r, MealSlot.breakfast)) m.recipeId],
          ['pancakes'],
        );
        expect(r.warnings, isEmpty);
      }
    });

    test('a meal of items can still have the sides it sets', () {
      final r = run(
        breakfast(const Dishes(mainFrom: MainFrom.items, items: 2, sides: 1)),
        [
          ...breakfastItems,
          const PlannerRecipe(
            id: 'fruit salad',
            title: 'Fruit salad',
            courses: {'side'},
            sideOnly: true,
            isSide: true,
          ),
        ],
      );
      final dishes = mealAt(r, MealSlot.breakfast);
      expect(
        [for (final m in dishes) m.course],
        [DishCourse.item, DishCourse.item, DishCourse.side],
      );
    });
  });

  group('single items as sides (D-108)', () {
    const tacos = PlannerRecipe(
      id: 'tacos',
      title: 'Tacos',
      mealSlots: {MealSlot.lunch, MealSlot.dinner},
      sideCount: 1,
    );
    PlanSettings meal(MealSlot slot, {bool fromList = true}) => PlanSettings(
      meals: {slot},
      people: 1,
      leftovers: LeftoverRule.off,
      mealRules: {slot: MealRule(dishes: Dishes(sidesFromList: fromList))},
    );

    test('a random side at the meals it is ticked for only', () {
      final chips = item('chips', 150, meals: {MealSlot.lunch});
      for (var seed = 0; seed < 10; seed++) {
        final lunch = run(meal(MealSlot.lunch), [tacos, chips], seed: seed);
        expect([for (final m in lunch.meals) m.recipeId], ['tacos', 'chips']);
        expect(lunch.meals.last.course, DishCourse.side);
        final dinner = run(meal(MealSlot.dinner), [tacos, chips], seed: seed);
        expect([for (final m in dinner.meals) m.recipeId], ['tacos']);
      }
    });

    test('listed in "Goes with": at any meal, ticked or not', () {
      final chips = item('chips', 150, meals: const {});
      const listing = PlannerRecipe(
        id: 'tacos',
        title: 'Tacos',
        mealSlots: {MealSlot.dinner},
        sideCount: 1,
        onlyListedSides: true,
        goesWithRecipeIds: {'chips'},
      );
      final r = run(meal(MealSlot.dinner), [listing, chips]);
      expect([for (final m in r.meals) m.recipeId], ['tacos', 'chips']);
    });

    test('an item ticked for nothing is never planned on its own', () {
      final chips = item('chips', 150, meals: const {});
      final r = run(meal(MealSlot.lunch), [tacos, chips]);
      expect([for (final m in r.meals) m.recipeId], ['tacos']);
    });
  });

  group('planning to the targets (D-109)', () {
    const light = PlannerRecipe(id: 'light', title: 'Salad', kcal: 300);
    const right = PlannerRecipe(id: 'right', title: 'Chili', kcal: 800);
    const unknown = PlannerRecipe(id: 'unknown', title: 'Stew');
    const dinner = PlanSettings(
      meals: {MealSlot.dinner},
      people: 1,
      leftovers: LeftoverRule.off,
      aim: onlyPlanned,
    );

    Map<String, int> picks({
      PlanTargets? targets,
      List<KeptMeal> kept = const [],
      List<PlannerRecipe> more = const [],
    }) {
      final n = <String, int>{};
      for (var seed = 0; seed < 300; seed++) {
        final id = run(
          dinner,
          [light, right, unknown, ...more],
          targets: targets,
          kept: kept,
          seed: seed,
        ).meals.single.recipeId!;
        n[id] = (n[id] ?? 0) + 1;
      }
      return n;
    }

    test('the closer dish comes up most, an unknown one in between, the '
        'far one least; close, not exact (every one still comes up)', () {
      final n = picks(targets: const PlanTargets(kcal: 800));
      expect(n['right']!, greaterThan(n['unknown']!));
      expect(n['unknown']!, greaterThan(n['light']!));
      expect(n['light'], isNotNull);
    });

    test('without targets, all alike', () {
      final n = picks();
      for (final id in ['light', 'right', 'unknown']) {
        expect(n[id]!, inInclusiveRange(60, 140), reason: id);
      }
    });

    test('a kept meal that day counts: after a 1,500 lunch, a 1,800 day '
        'wants a light dinner', () {
      const big = PlannerRecipe(id: 'big', title: 'Big lunch', kcal: 1500);
      final n = picks(
        targets: const PlanTargets(kcal: 1800),
        kept: [KeptMeal(day: wed, slot: MealSlot.lunch, recipeId: 'big')],
        more: [big],
      );
      expect(n['light']!, greaterThan((n['right'] ?? 0) * 3));
      final without = picks(targets: const PlanTargets(kcal: 1800));
      expect(without['right']!, greaterThan(without['light'] ?? 0));
    });

    test('protein short of its target weighs a dish down', () {
      const lean = PlannerRecipe(
        id: 'lean',
        title: 'Lean',
        kcal: 700,
        protein: 50,
      );
      const poor = PlannerRecipe(
        id: 'poor',
        title: 'Poor',
        kcal: 700,
        protein: 5,
      );
      final n = <String, int>{};
      for (var seed = 0; seed < 200; seed++) {
        final id = run(
          dinner,
          [lean, poor],
          targets: const PlanTargets(kcal: 700, protein: 50),
          seed: seed,
        ).meals.single.recipeId!;
        n[id] = (n[id] ?? 0) + 1;
      }
      expect(n['lean']!, greaterThan(n['poor']! * 2));
    });

    test('targetFit: 1 when right, lower further away, 0.5 unknown', () {
      expect(targetFit(500, null, want: 500), 1);
      expect(targetFit(250, null, want: 500), lessThan(0.2));
      expect(targetFit(1000, null, want: 500), lessThan(0.2));
      expect(targetFit(600, null, want: 500), greaterThan(0.8));
      expect(targetFit(null, null, want: 500), 0.5);
      expect(targetFit(500, 40, want: 500, wantProtein: 30), 1);
    });
  });

  group('the plan editor', () {
    test('Another item for an item: another item of the meal\'s kind', () {
      final e = PlanEditor(
        settings: breakfast(const Dishes(mainFrom: MainFrom.items, items: 2)),
        period: oneDay,
        recipes: [...breakfastItems, pancakes],
        seed: 1,
      );
      final dishes = e.dishesAt((wed, MealSlot.breakfast));
      expect(dishes, hasLength(2));
      final first = dishes.first;
      expect(e.suggestAnother(first.dish, 7), isTrue);
      final now = e.dishAt(first.dish)!;
      expect(now.recipeId, isNot(first.recipeId));
      expect(now.recipeId, isNot(dishes.last.recipeId));
      expect(byId[now.recipeId]!.isItem, isTrue);
    });

    test('dayNutrition adds the day\'s dishes and counts unknown ones', () {
      final e = PlanEditor(
        settings: const PlanSettings(
          meals: {MealSlot.breakfast, MealSlot.dinner},
          people: 1,
          leftovers: LeftoverRule.off,
        ),
        period: oneDay,
        recipes: [
          pancakes,
          const PlannerRecipe(id: 'stew', title: 'Stew'),
        ],
        seed: 1,
      );
      final n = e.dayNutrition(wed);
      expect(n.total.kcal, 500);
      expect(n.unknown, 1);
    });
  });

  test('Dishes keep where the main comes from and how many items', () {
    const d = Dishes(mainFrom: MainFrom.items, items: 3);
    expect(Dishes.fromJson(d.toJson()), d);
    expect(Dishes.fromJson(const Dishes().toJson()), const Dishes());
    expect(const Dishes().toJson().containsKey('mainFrom'), isFalse);
    expect(Dishes.fromJson({'items': 40})!.items, Dishes.mostItems);
  });
}
