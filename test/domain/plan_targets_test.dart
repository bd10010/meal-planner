import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/log/day_log.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';

/// Plans aiming at targets with portions, extra sides, each meal's share
/// of the day and a weekly budget (D-140).

final wed = Day(2026, 12, 23);
final thu = Day(2026, 12, 24);
final oneDay = PlanPeriod(wed, wed);

const tuna = PlannerRecipe(
  id: 'tuna',
  title: 'Tuna melt',
  mealSlots: {MealSlot.lunch},
  kcal: 600,
  protein: 30,
);
const curry = PlannerRecipe(
  id: 'curry',
  title: 'Chicken tikka masala',
  mealSlots: {MealSlot.dinner},
  kcal: 650,
  protein: 38,
);
const potatoes = PlannerRecipe(
  id: 'potatoes',
  title: 'Crispy roast potatoes',
  isSide: true,
  sideOnly: true,
  courses: {'side'},
  kcal: 300,
  protein: 5,
);
const salad = PlannerRecipe(
  id: 'salad',
  title: 'Green salad',
  isSide: true,
  sideOnly: true,
  courses: {'side'},
  kcal: 120,
  protein: 3,
);

/// Lunch and dinner, a person each, no leftovers.
PlanSettings lunchDinner({Aim aim = const Aim(), Dishes? dinner}) =>
    PlanSettings(
      meals: const {MealSlot.lunch, MealSlot.dinner},
      people: 1,
      leftovers: LeftoverRule.off,
      aim: aim,
      mealRules: {
        if (dinner != null) MealSlot.dinner: MealRule(dishes: dinner),
      },
    );

/// Only the planned meals are eaten: the day's whole target is theirs.
const onlyPlanned = Aim(
  eatenUnplanned: {
    MealSlot.breakfast: false,
    MealSlot.lunch: false,
    MealSlot.dinner: false,
    MealSlot.snack: false,
  },
);

List<PlannedMealDraft> at(PlanResult r, MealSlot slot) => [
  for (final m in r.meals)
    if (m.slot == slot) m,
];

void main() {
  group('Aim (D-140)', () {
    test('defaults: on, Weight and graphs, no budget, the usual shares; '
        'brunch is skipped when not planned, the rest eaten anyway', () {
      const a = Aim();
      expect(a.on, isTrue);
      expect(a.own, isNull);
      expect(a.budgetCents, isNull);
      expect({for (final s in MealSlot.values) s: a.shareOf(s)}, defaultShares);
      expect(a.eatenWhenNotPlanned(MealSlot.breakfast), isTrue);
      expect(a.eatenWhenNotPlanned(MealSlot.snack), isTrue);
      expect(a.eatenWhenNotPlanned(MealSlot.brunch), isFalse);
      expect(a.isPlain, isTrue);
    });

    test('JSON both ways, with the plan settings and in presets; old '
        'settings read as the default', () {
      final a =
          const Aim(
                on: false,
                own: PlanTargets(kcal: 3000, protein: 150),
                budgetCents: 6000,
              )
              .withShare(MealSlot.dinner, 45)
              .withEatenWhenNotPlanned(MealSlot.snack, false);
      expect(Aim.fromJson(a.toJson()), a);
      final s = PlanSettings(aim: a);
      expect(PlanSettings.fromJson(s.toJson()).aim, a);
      expect(s.forPreset.aim, a);
      expect(
        PlanSettings.fromJson(const PlanSettings().toJson()).aim,
        const Aim(),
      );
      expect(const PlanSettings().toJson().containsKey('aim'), isFalse);
      expect(
        Aim.fromJson({
          'budgetCents': -5,
          'shares': {'dinner': 300},
        }),
        const Aim(),
      );
      // A share set back to its default is no change at all.
      expect(a.withShare(MealSlot.dinner, 35).shares, isEmpty);
      expect(
        a.withEatenWhenNotPlanned(MealSlot.snack, true).eatenUnplanned,
        isEmpty,
      );
    });

    test('goalShare: lunch and dinner planned, breakfast and snack eaten '
        'anyway, is 65 of 100; skipped meals leave the rest bigger', () {
      const a = Aim();
      expect(
        a.goalShare({MealSlot.lunch, MealSlot.dinner}),
        closeTo(0.65, 1e-9),
      );
      expect(a.eatenElsewhere({MealSlot.lunch, MealSlot.dinner}), [
        MealSlot.breakfast,
        MealSlot.snack,
      ]);
      // Breakfast taken off that day (removed): 65 of 75.
      expect(
        a.goalShare(
          {MealSlot.lunch, MealSlot.dinner},
          skipped: {MealSlot.breakfast},
        ),
        closeTo(65 / 75, 1e-9),
      );
      // Everything else skipped: the planned meals are the whole day.
      expect(onlyPlanned.goalShare({MealSlot.dinner}), 1);
      expect(onlyPlanned.eatenElsewhere({MealSlot.dinner}), isEmpty);
      // Bigger dinners: 45 of 110.
      expect(
        const Aim().withShare(MealSlot.dinner, 45).goalShare({MealSlot.dinner}),
        closeTo(45 / 110, 1e-9),
      );
    });
  });

  group('balancePortions (D-140)', () {
    const lunch = Nutrients(kcal: 600, protein: 30);
    const dinner = Nutrients(kcal: 650, protein: 38);

    test('a day well short gets bigger portions; close stays at 1; over '
        'gets smaller ones', () {
      final short = balancePortions(const [
        PortionMeal(lunch),
        PortionMeal(dinner),
      ], const PlanTargets(kcal: 1900));
      expect(short, [1.5, 1.5]);
      expect(
        balancePortions(const [
          PortionMeal(lunch),
          PortionMeal(dinner),
        ], const PlanTargets(kcal: 1300)),
        [1, 1],
      );
      final over = balancePortions(const [
        PortionMeal(lunch),
        PortionMeal(dinner),
      ], const PlanTargets(kcal: 700));
      expect(over.reduce((a, b) => a + b), lessThan(2));
      expect(over.every((p) => p >= 0.5), isTrue);
    });

    test('only up to 1 serving without growOk; fixed meals keep theirs; '
        'a target nothing knows is left out', () {
      expect(
        balancePortions(
          const [PortionMeal(lunch), PortionMeal(dinner)],
          const PlanTargets(kcal: 1900),
          growOk: false,
        ),
        [1, 1],
      );
      expect(
        balancePortions(const [
          PortionMeal(lunch, fixed: true),
          PortionMeal(dinner),
        ], const PlanTargets(kcal: 2000)),
        [1, 2],
      );
      // No meal knows its fat: the fat target can't make anything bigger.
      expect(
        balancePortions(const [
          PortionMeal(lunch),
          PortionMeal(dinner),
        ], const PlanTargets(kcal: 1250, fat: 400)),
        [1, 1],
      );
    });

    test('a bigger portion only while the budget can pay its extra '
        'serving', () {
      const curry = PortionMeal(dinner, cents: 300);
      const goal = PlanTargets(kcal: 1300);
      expect(balancePortions(const [curry], goal, spare: 100), [1]);
      expect(balancePortions(const [curry], goal, spare: 300), [2]);
      expect(balancePortions(const [curry], goal), [2]);
      // Two people: the owner's 1½ makes 2.5, so 3 servings, 1 more.
      expect(
        const PortionMeal(dinner, cents: 300, people: 2).extraCents(1.5),
        300,
      );
      expect(curry.extraCents(0.5), 0);
      // Already over budget: smaller portions still (emulator, L-151).
      expect(
        balancePortions(
          const [curry],
          const PlanTargets(kcal: 350),
          spare: -500,
        ),
        [0.5],
      );
    });

    test('fat and carbs only break ties: a day far short of fat doesn\'t '
        'push calories over (L-151)', () {
      const lunchF = Nutrients(kcal: 600, protein: 30, fat: 10, carbs: 80);
      const dinnerF = Nutrients(kcal: 650, protein: 38, fat: 12, carbs: 70);
      expect(
        balancePortions(const [
          PortionMeal(lunchF),
          PortionMeal(dinnerF),
          // Targets that add up (60 g fat 540 kcal, 140 g carbs 560): a
          // day low in fat is high in carbs, and both say "as it is".
        ], const PlanTargets(kcal: 1250, fat: 60, carbs: 140)),
        [1, 1],
      );
    });

    test('protein only counts when short', () {
      // Calories right, protein far over: nothing changes.
      expect(
        balancePortions(const [
          PortionMeal(dinner),
        ], const PlanTargets(kcal: 650, protein: 10)),
        [1],
      );
      expect(goalDistance(dinner, const PlanTargets(protein: 10)), 0);
      expect(
        goalDistance(dinner, const PlanTargets(protein: 80)),
        greaterThan(0),
      );
    });
  });

  group('generatePlan with targets (D-140)', () {
    test('the scene: lunch and dinner aim at their 65 % of 2,450; '
        'portions bring the day close', () {
      final r = generatePlan(
        settings: lunchDinner(),
        period: oneDay,
        recipes: const [tuna, curry],
        targets: const PlanTargets(kcal: 2450, protein: 95),
        seed: 1,
      );
      // 2,450 × 65 % ≈ 1,590: 600 + 650 = 1,250 is 21 % short.
      final lunch = at(r, MealSlot.lunch).single;
      final dinner = at(r, MealSlot.dinner).single;
      final kcal = lunch.portion * 600 + dinner.portion * 650;
      expect(kcal, inInclusiveRange(1590 * 0.9, 1590 * 1.1));
      expect([lunch.portion, dinner.portion], contains(1.5));
      // Servings follow the portion, rounded up.
      for (final m in [lunch, dinner]) {
        expect(m.servings, (m.portion - 1e-9).ceil());
      }
    });

    test('"Aim at these targets" off: a serving each, nothing added', () {
      final r = generatePlan(
        settings: lunchDinner(aim: const Aim(on: false)),
        period: oneDay,
        recipes: const [tuna, curry, potatoes, salad],
        targets: const PlanTargets(kcal: 4000),
        seed: 1,
      );
      expect([for (final m in r.meals) m.portion], [1, 1]);
      expect([for (final m in r.meals) m.recipeId], ['tuna', 'curry']);
    });

    test('a day still short at 2 servings gets an extra side where the '
        'sides are left to the recipe, at most 2 more', () {
      final r = generatePlan(
        settings: lunchDinner(aim: onlyPlanned),
        period: oneDay,
        recipes: const [tuna, curry, potatoes, salad],
        targets: const PlanTargets(kcal: 4200),
        seed: 1,
      );
      final dinner = at(r, MealSlot.dinner);
      final lunch = at(r, MealSlot.lunch);
      final sides = [
        ...dinner,
        ...lunch,
      ].where((m) => m.course == DishCourse.side).toList();
      expect(sides, isNotEmpty);
      expect(sides.length, lessThanOrEqualTo(4));
      for (final meal in [dinner, lunch]) {
        expect(
          meal.where((m) => m.course == DishCourse.side).length,
          lessThanOrEqualTo(2),
        );
        // A meal's dishes share its portion, in position order.
        expect({for (final m in meal) m.portion}, hasLength(1));
        expect(
          [for (final m in meal) m.position],
          [for (var i = 0; i < meal.length; i++) i],
        );
      }
      // The biggest meal first: dinner gets a side.
      expect(dinner.any((m) => m.course == DishCourse.side), isTrue);
    });

    test('never more than 2 extra sides a meal, however short the day', () {
      final sides = [
        for (var i = 0; i < 6; i++)
          PlannerRecipe(
            id: 'side$i',
            title: 'Side $i',
            isSide: true,
            sideOnly: true,
            courses: const {'side'},
            kcal: 200,
            protein: 5,
          ),
      ];
      final r = generatePlan(
        settings: lunchDinner(aim: onlyPlanned),
        period: oneDay,
        recipes: [tuna, curry, ...sides],
        targets: const PlanTargets(kcal: 9000),
        seed: 1,
      );
      for (final slot in [MealSlot.lunch, MealSlot.dinner]) {
        expect(
          at(r, slot).where((m) => m.course == DishCourse.side),
          hasLength(2),
          reason: slot.name,
        );
      }
    });

    test('short of protein alone, with the calories met: no side '
        '(L-151)', () {
      final r = generatePlan(
        settings: lunchDinner(aim: onlyPlanned),
        period: oneDay,
        recipes: const [tuna, curry, potatoes, salad],
        // 600 + 650 = 1,250 kcal is right; 68 g protein of 150.
        targets: const PlanTargets(kcal: 1250, protein: 150),
        seed: 1,
      );
      expect(r.meals.where((m) => m.course == DishCourse.side), isEmpty);
      expect(r.meals, hasLength(2));
    });

    test('a set number of sides stays as set: portions only', () {
      final r = generatePlan(
        settings: lunchDinner(aim: onlyPlanned, dinner: const Dishes(sides: 0)),
        period: oneDay,
        recipes: const [tuna, curry, potatoes, salad],
        targets: const PlanTargets(kcal: 4200),
        seed: 1,
      );
      expect(at(r, MealSlot.dinner), hasLength(1));
      expect(at(r, MealSlot.dinner).single.portion, 2);
    });

    test('leftovers: the dinner cooks for the next lunch\'s portion too; no '
        'extra sides on either', () {
      final r = generatePlan(
        settings: PlanSettings(
          meals: const {MealSlot.lunch, MealSlot.dinner},
          people: 1,
          leftovers: LeftoverRule.auto,
          aim: onlyPlanned,
        ),
        period: PlanPeriod(wed, thu),
        recipes: const [
          tuna,
          curry,
          potatoes,
          salad,
          PlannerRecipe(
            id: 'pasta',
            title: 'Pasta',
            mealSlots: {MealSlot.dinner},
            kcal: 700,
            protein: 25,
          ),
        ],
        // Far more than 2 servings of anything: sides would be wanted.
        targets: const PlanTargets(kcal: 6000),
        seed: 3,
      );
      final leftovers = r.meals
          .where((m) => m.mode == MealMode.leftovers)
          .toList();
      expect(leftovers, isNotEmpty);
      for (final l in leftovers) {
        final source = r.meals.singleWhere(
          (m) => m.key == l.leftoverOf && m.position == l.position,
        );
        expect(
          source.servings,
          ((source.portion + l.portion) - 1e-9).ceil(),
          reason: '$source feeds $l',
        );
        expect(
          r.meals.where((m) => m.key == l.key && m.course == DishCourse.side),
          isEmpty,
        );
        expect(
          r.meals.where(
            (m) => m.key == source.key && m.course == DishCourse.side,
          ),
          isEmpty,
        );
      }
    });

    test('a meal of single items keeps 1 serving; a kept meal counts with '
        'its portion', () {
      const banana = PlannerRecipe(
        id: 'banana',
        title: 'Banana',
        isItem: true,
        isSide: true,
        sideOnly: true,
        mealSlots: {MealSlot.breakfast},
        kcal: 105,
      );
      final r = generatePlan(
        settings: PlanSettings(
          meals: const {MealSlot.breakfast, MealSlot.dinner},
          people: 1,
          leftovers: LeftoverRule.off,
          aim: onlyPlanned,
          mealRules: const {
            MealSlot.breakfast: MealRule(
              dishes: Dishes(mainFrom: MainFrom.items, items: 1),
            ),
          },
        ),
        period: oneDay,
        recipes: const [banana, curry, tuna],
        targets: const PlanTargets(kcal: 2000),
        kept: [
          KeptMeal(
            day: wed,
            slot: MealSlot.lunch,
            recipeId: 'tuna',
            portion: 2,
          ),
        ],
        seed: 1,
      );
      expect(at(r, MealSlot.breakfast).single.portion, 1);
      // 105 + 2 × 600 (kept) = 1,305: dinner's 650 is about what's left.
      expect(at(r, MealSlot.dinner).first.portion, 1);
    });

    test('everyone else eats 1 serving: 2 people, the owner 1½, cook 3', () {
      expect(eaters(2, 1.5), 2.5);
      expect(wholeServings(2.5), 3);
      expect(wholeServings(2), 2);
      expect(wholeServings(0.5), 1);
    });
  });

  group('the budget (D-140)', () {
    const cheap = PlannerRecipe(
      id: 'cheap',
      title: 'Rice and beans',
      mealSlots: {MealSlot.dinner},
      cents: 120,
    );
    const dear = PlannerRecipe(
      id: 'dear',
      title: 'Steak',
      mealSlots: {MealSlot.dinner},
      cents: 900,
    );
    const unknown = PlannerRecipe(
      id: 'unknown',
      title: 'Stew',
      mealSlots: {MealSlot.dinner},
    );

    Map<String, int> picks(int? budgetCents) {
      final n = <String, int>{};
      for (var seed = 0; seed < 200; seed++) {
        final r = generatePlan(
          settings: PlanSettings(
            meals: const {MealSlot.dinner},
            people: 1,
            leftovers: LeftoverRule.off,
            noRepeatDays: 0,
            aim: Aim(budgetCents: budgetCents),
          ),
          period: oneDay,
          recipes: const [cheap, dear, unknown],
          seed: seed,
        );
        final id = r.meals.single.recipeId!;
        n[id] = (n[id] ?? 0) + 1;
      }
      return n;
    }

    test('a tight budget makes the dear dish rare; none: all alike', () {
      // $21 a week: $3 for the day's dinner.
      final tight = picks(2100);
      expect(tight['cheap']!, greaterThan((tight['dear'] ?? 0) * 3));
      expect(tight['unknown']!, greaterThan((tight['dear'] ?? 0) * 3));
      final none = picks(null);
      for (final id in ['cheap', 'dear', 'unknown']) {
        expect(none[id]!, inInclusiveRange(40, 100), reason: id);
      }
    });

    test('costFit: 1 at or under what\'s left, lower the dearer', () {
      expect(costFit(200, 300), 1);
      expect(costFit(null, 300), 1);
      expect(costFit(600, 300), closeTo(0.38, 0.02));
      expect(costFit(1200, 300), lessThan(0.1));
    });
  });

  test('targetFit with fat and carbs: right is 1, far is less', () {
    expect(
      targetFit(
        500,
        30,
        want: 500,
        fat: 20,
        wantFat: 20,
        carbs: 60,
        wantCarbs: 60,
      ),
      1,
    );
    expect(targetFit(500, 30, want: 500, fat: 60, wantFat: 20), lessThan(0.6));
    // No calorie target: only the rest count.
    expect(targetFit(900, null, carbs: 60, wantCarbs: 60), 1);
  });

  group('the editor (D-140)', () {
    PlanEditor editor({PlanTargets? targets, Aim aim = onlyPlanned}) =>
        PlanEditor(
          settings: lunchDinner(aim: aim),
          period: oneDay,
          recipes: const [tuna, curry, salad],
          targets: targets,
          seed: 1,
        );

    test('a portion set by hand stays; servings follow it; the day\'s '
        'numbers count it', () {
      final e = editor(targets: const PlanTargets(kcal: 1250));
      expect([for (final m in e.meals) m.portion], [1, 1]);
      e.setPortion((wed, MealSlot.dinner), 2);
      final dinner = e.dishesAt((wed, MealSlot.dinner)).single;
      expect(dinner.portion, 2);
      expect(dinner.servings, 2);
      // The day's goal is met by the bigger dinner: lunch gets smaller.
      expect(e.portionAt((wed, MealSlot.lunch)), lessThan(1));
      final n = e.dayNutrition(wed);
      expect(n.total.kcal, e.portionAt((wed, MealSlot.lunch)) * 600 + 2 * 650);
      // Undo brings it all back.
      final before = editor(targets: const PlanTargets(kcal: 1250));
      final s = before.state;
      before.setPortion((wed, MealSlot.dinner), 2);
      before.restore(s);
      expect([for (final m in before.meals) m.portion], [1, 1]);
    });

    test('the day\'s goal and the meals it leaves room for', () {
      final e = editor(
        targets: const PlanTargets(kcal: 2000),
        aim: const Aim(),
      );
      expect(e.dayGoal(wed)!.kcal, closeTo(1300, 1e-6));
      expect(e.eatenElsewhere(wed), [MealSlot.breakfast, MealSlot.snack]);
      e.remove((wed, MealSlot.lunch));
      // Lunch taken off: dinner alone, 35 of 70.
      expect(e.dayGoal(wed)!.kcal, closeTo(1000, 1e-6));
      expect(editor().dayGoal(wed), isNull);
    });

    test('planCost: servings at their cost, against the plan\'s part of '
        'the weekly budget', () {
      final e = PlanEditor(
        settings: const PlanSettings(
          meals: {MealSlot.dinner},
          people: 2,
          leftovers: LeftoverRule.off,
          aim: Aim(budgetCents: 7000),
        ),
        period: oneDay,
        recipes: const [
          PlannerRecipe(
            id: 'x',
            title: 'X',
            mealSlots: {MealSlot.dinner},
            cents: 250,
          ),
        ],
        seed: 1,
      );
      final c = e.planCost();
      expect(c.cents, 500);
      expect(c.unknown, 0);
      expect(c.budget, 1000);
    });
  });

  test('the log starts a planned meal at its portion (D-140)', () {
    final logs = buildDayLogs(
      days: [wed],
      today: Day(2026, 12, 21),
      meals: [
        PlanFood(
          mealId: 'm1',
          day: wed,
          slot: MealSlot.dinner,
          title: 'Curry',
          mode: MealMode.cook,
          perServing: const FoodNumbers(kcal: 650),
          portion: 1.5,
        ),
      ],
      logged: const [],
    );
    final entry = logs[wed]!.entries.single;
    expect(entry.servings, 1.5);
    expect(entry.total.kcal, 975);
  });
}
