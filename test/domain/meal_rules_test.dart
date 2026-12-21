import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';

/// Settings for each meal (D-110): what each meal asks for, its dishes, its
/// leftovers, Brunch.

/// Monday 21 to Sunday 27 December 2026.
final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
final mon = week.start;
final tue = week.start.add(1);
final wed = week.start.add(2);

/// [n] plain dinner-or-lunch recipes, r00 … r(n-1).
List<PlannerRecipe> plain(int n) => [
  for (var i = 0; i < n; i++)
    PlannerRecipe(id: 'r${i.toString().padLeft(2, '0')}', title: 'Recipe $i'),
];

/// [n] recipes whose course tag is [course] ("side", "dessert", "drink"),
/// named after it: side0, side1…
List<PlannerRecipe> course(String course, int n, {int? fridgeDays}) => [
  for (var i = 0; i < n; i++)
    PlannerRecipe(
      id: '$course$i',
      title: '$course $i',
      courses: {course},
      sideOnly: true,
      isSide: course == 'side',
      fridgeDays: fridgeDays,
    ),
];

PlanResult plan(
  List<PlannerRecipe> recipes,
  PlanSettings settings, {
  PlanPeriod? period,
  int seed = 1,
}) => generatePlan(
  settings: settings,
  period: period ?? week,
  recipes: recipes,
  seed: seed,
);

List<PlannedMealDraft> at(PlanResult r, Day day, MealSlot slot) => [
  for (final m in r.meals)
    if (m.day == day && m.slot == slot) m,
];

void main() {
  group('what a meal asks for (askAt)', () {
    const plan = PlanSettings(
      meals: {MealSlot.lunch, MealSlot.dinner},
      people: 1,
      maxMinutes: 30,
      maxEffort: Effort.medium,
      excludedTagIds: {'oven'},
    );

    test('the plan\'s, else every day\'s meal, else that day\'s meal', () {
      final s = plan
          .withMealRule(
            MealSlot.lunch,
            const MealRule(maxMinutes: 15, maxEffort: Effort.easy),
          )
          .withMealRule(
            MealSlot.dinner,
            const MealRule(
              people: 2,
              maxMinutes: 45,
              dishes: Dishes(sides: 2, desserts: 1),
            ),
          )
          .copyWith(
            perDay: true,
            dates: {
              tue: const DayRule().withMeal(
                MealSlot.dinner,
                const MealRule(people: 3),
              ),
            },
          );
      final lunch = s.askAt(mon, MealSlot.lunch);
      expect(lunch.people, 1);
      expect(lunch.limits, const TimeLimits(total: 15));
      expect(lunch.effort, Effort.easy);
      expect(lunch.leaveOut, plan.leaveOut);
      expect(lunch.dishes, Dishes.usual);

      final dinner = s.askAt(mon, MealSlot.dinner);
      expect(dinner.people, 2);
      expect(dinner.limits, const TimeLimits(total: 45));
      expect(dinner.effort, Effort.medium);
      expect(dinner.dishes, const Dishes(sides: 2, desserts: 1));

      // Tue 22: only that dinner is for 3; the rest is every dinner's.
      final tuesday = s.askAt(tue, MealSlot.dinner);
      expect(tuesday.people, 3);
      expect(tuesday.limits, const TimeLimits(total: 45));
      expect(tuesday.dishes, const Dishes(sides: 2, desserts: 1));
      expect(s.askAt(tue, MealSlot.lunch).people, 1);

      // A day's meals apply only with "Each day on its own".
      expect(s.copyWith(perDay: false).askAt(tue, MealSlot.dinner).people, 2);
      expect(s.askEvery(MealSlot.dinner).people, 2);
    });

    test('"Any time" and "Any effort" lift a limit from above; a Leave out '
        'replaces the one above whole', () {
      final s = plan.withMealRule(
        MealSlot.dinner,
        const MealRule(
          maxMinutes: MealRule.anyTime,
          maxEffort: Effort.hard,
          leaveOut: LeaveOut(ingredients: ['mushroom']),
        ),
      );
      final dinner = s.askAt(mon, MealSlot.dinner);
      expect(dinner.limits, TimeLimits.none);
      expect(dinner.effort, isNull);
      expect(dinner.leaveOut, const LeaveOut(ingredients: ['mushroom']));
    });

    test('JSON: meal rules round-trip, on the plan and on a day', () {
      final s = plan
          .withMealRule(
            MealSlot.dinner,
            const MealRule(
              people: 2,
              maxPrepMinutes: 10,
              includedRecipeIds: {'chili'},
              leaveOut: LeaveOut(recipeIds: {'stew'}),
              dishes: Dishes(mains: 2, sides: 1, sidesFromList: false),
              leftovers: MealLeftovers.cookExtra(MealSlot.lunch, days: 2),
            ),
          )
          .withMealRule(
            MealSlot.lunch,
            const MealRule(leftovers: MealLeftovers.eatHere(days: 1)),
          )
          .withMealRule(
            MealSlot.breakfast,
            const MealRule(leftovers: MealLeftovers.never),
          )
          .copyWith(
            perDay: true,
            days: {
              3: DayRule(
                includedRecipeIds: const {'tacos'},
                mealRules: const {
                  MealSlot.brunch: MealRule(dishes: Dishes(drinks: 1)),
                },
              ),
            },
          );
      final back = PlanSettings.fromJson(s.toJson());
      expect(back.toJson(), s.toJson());
      expect(back.mealRules, s.mealRules);
      expect(back.days[3], s.days[3]);
      // Nothing set is the same as no rule.
      expect(
        const MealRule().isPlain &&
            plan
                .withMealRule(MealSlot.snack, const MealRule())
                .mealRules
                .isEmpty,
        isTrue,
      );
      // Broken values fall back.
      expect(
        MealRule.fromJson({
          'dishes': {'mains': 9, 'sides': 'many', 'desserts': -1},
          'leftovers': {'choice': 'cookExtra'},
        }),
        const MealRule(dishes: Dishes(mains: 3, desserts: 0)),
      );
    });

    test('an old day-wide rule reads as the same on each of its meals, so it '
        'plans as before', () {
      final old = DayRule.fromJson({
        'meals': ['lunch', 'dinner'],
        'people': 2,
        'maxMinutes': 20,
        'leftovers': ['lunch'],
        'leaveOut': {
          'tagIds': ['oven'],
        },
        'includedRecipeIds': ['chili'],
      });
      expect(old.meals, {MealSlot.lunch, MealSlot.dinner});
      expect(old.includedRecipeIds, {'chili'});
      expect(
        old.mealRules[MealSlot.dinner],
        const MealRule(
          people: 2,
          maxMinutes: 20,
          leaveOut: LeaveOut(tagIds: {'oven'}),
        ),
      );
      expect(
        old.mealRules[MealSlot.lunch]!.leftovers,
        const MealLeftovers.eatHere(),
      );
      // Read again from what it writes now: the same.
      expect(DayRule.fromJson(old.toJson()), old);
    });

    test('presets keep every day\'s meals but not their Must include; a '
        'weekday\'s meals keep theirs', () {
      final s = plan
          .withMealRule(
            MealSlot.dinner,
            const MealRule(people: 2, includedRecipeIds: {'chili'}),
          )
          .withMealRule(
            MealSlot.lunch,
            const MealRule(includedRecipeIds: {'soup'}),
          )
          .copyWith(
            days: {
              3: const DayRule().withMeal(
                MealSlot.dinner,
                const MealRule(includedRecipeIds: {'tacos'}),
              ),
            },
          );
      final p = s.forPreset;
      expect(p.mealRules, {MealSlot.dinner: const MealRule(people: 2)});
      expect(p.days[3]!.mealRules[MealSlot.dinner]!.includedRecipeIds, {
        'tacos',
      });
    });

    test('Must include by meal: a recipe on a meal\'s list goes on that '
        'meal only; with each day on its own, each day\'s and its meals\'', () {
      final s = plan
          .copyWith(includedRecipeIds: {'chili', 'pie'})
          .withMealRule(
            MealSlot.dinner,
            const MealRule(includedRecipeIds: {'chili'}),
          );
      expect(s.includesIn(week), [
        (id: 'pie', day: null, slot: null),
        (id: 'chili', day: null, slot: MealSlot.dinner),
      ]);
      final byDay = s.copyWith(
        perDay: true,
        dates: {
          tue: const DayRule(includedRecipeIds: {'tacos'}).withMeal(
            MealSlot.lunch,
            const MealRule(includedRecipeIds: {'soup'}),
          ),
        },
      );
      expect(byDay.includesIn(PlanPeriod(mon, wed)), [
        (id: 'tacos', day: tue, slot: null),
        (id: 'soup', day: tue, slot: MealSlot.lunch),
      ]);
    });
  });

  group('planning by meal', () {
    test('every lunch quick and for 1, every dinner for 2: each meal gets '
        'its own people and time limit', () {
      final recipes = [
        // A time a recipe doesn't give fits any limit (D-057): 40 minutes.
        for (final r in plain(6))
          PlannerRecipe(id: r.id, title: r.title, totalMinutes: 40),
        const PlannerRecipe(id: 'quick', title: 'Quick', totalMinutes: 10),
        const PlannerRecipe(id: 'quick2', title: 'Quick 2', totalMinutes: 15),
      ];
      final s =
          const PlanSettings(
                meals: {MealSlot.lunch, MealSlot.dinner},
                leftovers: LeftoverRule.off,
              )
              .withMealRule(MealSlot.lunch, const MealRule(maxMinutes: 15))
              .withMealRule(MealSlot.dinner, const MealRule(people: 2));
      final r = plan(recipes, s, period: PlanPeriod(mon, tue));
      for (final day in [mon, tue]) {
        final lunch = at(r, day, MealSlot.lunch).single;
        expect(lunch.recipeId, startsWith('quick'));
        expect(lunch.people, 1);
        final dinner = at(r, day, MealSlot.dinner).single;
        expect(dinner.people, 2);
        expect(dinner.servings, 2);
      }
    });

    test('Brunch: off by default; on, it takes what is tagged Brunch, '
        'Breakfast or Lunch (or nothing), never a dinner-only recipe', () {
      final recipes = [
        const PlannerRecipe(
          id: 'eggs',
          title: 'Eggs',
          mealSlots: {MealSlot.breakfast},
        ),
        const PlannerRecipe(
          id: 'muffin',
          title: 'Muffin',
          mealSlots: {MealSlot.breakfast},
          sideOnly: true,
        ),
        const PlannerRecipe(
          id: 'roast',
          title: 'Roast',
          mealSlots: {MealSlot.dinner},
        ),
        const PlannerRecipe(
          id: 'cake',
          title: 'Cake',
          mealSlots: {MealSlot.lunch},
          sideOnly: true,
        ),
        const PlannerRecipe(id: 'wrap', title: 'Wrap'),
      ];
      expect(const PlanSettings().meals, isNot(contains(MealSlot.brunch)));
      final r = plan(
        recipes,
        const PlanSettings(meals: {MealSlot.brunch}, noRepeatDays: 1),
      );
      final picked = {for (final m in r.meals) m.recipeId};
      expect(picked, {'eggs', 'muffin', 'wrap'});
      expect(MealSlot.values.indexOf(MealSlot.brunch), 1);
      expect(MealSlot.brunch.usualHour, 11);
    });

    test('dishes: two mains, a dessert and a drink, each a dish of its own '
        'kind, in order, never the same recipe twice', () {
      final recipes = [
        ...plain(8),
        ...course('dessert', 3),
        ...course('drink', 2),
      ];
      final s = const PlanSettings(leftovers: LeftoverRule.off).withMealRule(
        MealSlot.dinner,
        const MealRule(dishes: Dishes(mains: 2, desserts: 1, drinks: 1)),
      );
      final r = plan(recipes, s, period: PlanPeriod(mon, tue));
      for (final day in [mon, tue]) {
        final dishes = at(r, day, MealSlot.dinner);
        expect(
          [for (final d in dishes) d.course],
          [
            DishCourse.main,
            DishCourse.main,
            DishCourse.dessert,
            DishCourse.drink,
          ],
        );
        expect([for (final d in dishes) d.position], [0, 1, 2, 3]);
        expect({for (final d in dishes) d.recipeId}.length, 4);
        expect(dishes[0].recipeId, startsWith('r'));
        expect(dishes[2].recipeId, startsWith('dessert'));
        expect(dishes[3].recipeId, startsWith('drink'));
      }
      expect(r.warnings, isEmpty);
    });

    test('sides: a number set on the meal, picked among side recipes; '
        'fewer than asked, with a warning', () {
      final recipes = [...plain(4), ...course('side', 3)];
      final s = const PlanSettings(leftovers: LeftoverRule.off).withMealRule(
        MealSlot.dinner,
        const MealRule(dishes: Dishes(sides: 2, sidesFromList: false)),
      );
      final r = plan(recipes, s, period: PlanPeriod(mon, mon));
      final dishes = at(r, mon, MealSlot.dinner);
      expect(
        [for (final d in dishes) d.course],
        [DishCourse.main, DishCourse.side, DishCourse.side],
      );
      expect(dishes[1].recipeId, isNot(dishes[2].recipeId));

      final few = plan(
        [...plain(4), ...course('side', 1)],
        s,
        period: PlanPeriod(mon, mon),
      );
      expect(at(few, mon, MealSlot.dinner), hasLength(2));
      expect(few.warnings, ['Only 1 of 2 sides fit dinner on Mon 21 Dec.']);
      final none = plan(
        plain(4),
        s.withMealRule(
          MealSlot.dinner,
          const MealRule(dishes: Dishes(desserts: 1)),
        ),
        period: PlanPeriod(mon, mon),
      );
      expect(none.warnings, ['No dessert fits dinner on Mon 21 Dec.']);
    });

    test('every dish must fit the meal\'s time limit on its own', () {
      final recipes = [
        const PlannerRecipe(id: 'main', title: 'Main', totalMinutes: 30),
        const PlannerRecipe(
          id: 'slowpie',
          title: 'Slow pie',
          totalMinutes: 90,
          courses: {'dessert'},
          sideOnly: true,
        ),
        const PlannerRecipe(
          id: 'fruit',
          title: 'Fruit',
          totalMinutes: 5,
          courses: {'dessert'},
          sideOnly: true,
        ),
      ];
      final s = const PlanSettings(leftovers: LeftoverRule.off).withMealRule(
        MealSlot.dinner,
        const MealRule(maxMinutes: 45, dishes: Dishes(desserts: 1)),
      );
      for (var seed = 0; seed < 10; seed++) {
        final r = plan(recipes, s, period: PlanPeriod(mon, mon), seed: seed);
        expect([for (final m in r.meals) m.recipeId], ['main', 'fruit']);
      }
    });

    test('a meal with no dishes at all is not planned', () {
      final s = const PlanSettings(
        meals: {MealSlot.lunch, MealSlot.dinner},
      ).withMealRule(MealSlot.lunch, const MealRule(dishes: Dishes(mains: 0)));
      final r = plan(plain(10), s, period: PlanPeriod(mon, tue));
      expect(r.meals.every((m) => m.slot == MealSlot.dinner), isTrue);
      // Only a dessert: no main, still planned.
      final sweet = plan(
        [...plain(4), ...course('dessert', 2)],
        s.withMealRule(
          MealSlot.lunch,
          const MealRule(dishes: Dishes(mains: 0, desserts: 1)),
        ),
        period: PlanPeriod(mon, mon),
      );
      expect(at(sweet, mon, MealSlot.lunch).single.course, DishCourse.dessert);
    });
  });

  group('leftovers by meal', () {
    const twoMeals = PlanSettings(meals: {MealSlot.lunch, MealSlot.dinner});

    test('"Cook extra for" a meal days later: that meal is the leftovers, '
        'and the dinner is cooked for both', () {
      final s = twoMeals.withMealRule(
        MealSlot.dinner,
        const MealRule(
          leftovers: MealLeftovers.cookExtra(MealSlot.lunch, days: 2),
        ),
      );
      final r = plan(plain(20), s, period: PlanPeriod(mon, wed));
      final monDinner = at(r, mon, MealSlot.dinner).single;
      final wedLunch = at(r, wed, MealSlot.lunch).single;
      expect(wedLunch.mode, MealMode.leftovers);
      expect(wedLunch.leftoverOf, (mon, MealSlot.dinner));
      expect(wedLunch.recipeId, monDinner.recipeId);
      expect(monDinner.servings, 2);
      // The plan's own rule (next day's lunch) doesn't apply to a dinner
      // that says where its leftovers go: Tuesday's lunch is cooked.
      expect(at(r, tue, MealSlot.lunch).single.mode, MealMode.cook);
    });

    test('"Never": a dinner that never makes extra, a lunch that never '
        'takes leftovers', () {
      final noExtra = plan(
        plain(20),
        twoMeals.withMealRule(
          MealSlot.dinner,
          const MealRule(leftovers: MealLeftovers.never),
        ),
        period: PlanPeriod(mon, wed),
      );
      expect(noExtra.meals.every((m) => m.mode == MealMode.cook), isTrue);
      expect(noExtra.meals.every((m) => m.servings == 1), isTrue);
      final freshLunch = plan(
        plain(20),
        twoMeals.withMealRule(
          MealSlot.lunch,
          const MealRule(leftovers: MealLeftovers.never),
        ),
        period: PlanPeriod(mon, wed),
      );
      expect(freshLunch.meals.every((m) => m.mode == MealMode.cook), isTrue);
    });

    test('"Eat leftovers here" goes back at most its days', () {
      final s =
          const PlanSettings(
                meals: {MealSlot.lunch, MealSlot.dinner},
                leftovers: LeftoverRule.off,
              )
              .withMealRule(
                MealSlot.dinner,
                const MealRule(leftovers: MealLeftovers.never),
              )
              .copyWith(
                perDay: true,
                dates: {
                  wed: const DayRule(meals: {MealSlot.lunch}).withMeal(
                    MealSlot.lunch,
                    const MealRule(leftovers: MealLeftovers.eatHere(days: 1)),
                  ),
                  mon: const DayRule(meals: {MealSlot.lunch}),
                  tue: const DayRule(meals: {}),
                },
              );
      // Monday's lunch is two days before: too long ago.
      final r = plan(plain(20), s, period: PlanPeriod(mon, wed));
      expect(at(r, wed, MealSlot.lunch).single.mode, MealMode.cook);
      expect(r.warnings, [
        'No meal before lunch on Wed 23 Dec to make leftovers from: '
            "it's cooked fresh.",
      ]);
    });

    test('a leftovers meal gets every dish of its meal that keeps', () {
      final recipes = [
        ...plain(6),
        ...course('side', 2),
        ...course('dessert', 2, fridgeDays: 0),
      ];
      final s = twoMeals.withMealRule(
        MealSlot.dinner,
        const MealRule(dishes: Dishes(sides: 1, desserts: 1)),
      );
      final r = plan(recipes, s, period: PlanPeriod(mon, tue));
      final cooked = at(r, mon, MealSlot.dinner);
      final lunch = at(r, tue, MealSlot.lunch);
      expect(
        [for (final d in lunch) d.mode],
        [MealMode.leftovers, MealMode.leftovers],
      );
      expect(
        [for (final d in lunch) d.recipeId],
        [cooked[0].recipeId, cooked[1].recipeId],
      );
      expect([for (final d in lunch) d.position], [0, 1]);
      // The dessert doesn't keep: cooked for dinner only.
      expect([for (final d in cooked) d.servings], [2, 2, 1]);
    });

    test('"Cook extra for" a meal that isn\'t ticked plans it, from the '
        'leftovers only', () {
      final s = const PlanSettings(meals: {MealSlot.dinner}).withMealRule(
        MealSlot.dinner,
        const MealRule(leftovers: MealLeftovers.cookExtra(MealSlot.lunch)),
      );
      final r = plan(plain(20), s, period: PlanPeriod(mon, wed));
      // No lunch on Monday: nothing was cooked for it. Wednesday's dinner
      // would feed Thursday, after the plan: cooked for one.
      expect(at(r, mon, MealSlot.lunch), isEmpty);
      for (final (day, before) in [(tue, mon), (wed, tue)]) {
        final lunch = at(r, day, MealSlot.lunch).single;
        expect(lunch.mode, MealMode.leftovers);
        expect(lunch.leftoverOf, (before, MealSlot.dinner));
      }
      expect(
        [
          for (final d in [mon, tue, wed])
            at(r, d, MealSlot.dinner).single.servings,
        ],
        [2, 2, 1],
      );
      // On the result screen too.
      final e = PlanEditor(
        settings: s,
        period: PlanPeriod(mon, wed),
        recipes: plain(20),
        seed: 1,
      );
      expect(e.slots, [
        (mon, MealSlot.dinner),
        (tue, MealSlot.lunch),
        (tue, MealSlot.dinner),
        (wed, MealSlot.lunch),
        (wed, MealSlot.dinner),
      ]);
      // Nothing to cook: no lunches either.
      expect(plan(const [], s, period: PlanPeriod(mon, wed)).meals, isEmpty);
    });
  });

  test('a dessert that spoils is warned about as a dessert, not the meal', () {
    const bread = PlannerRecipe(
      id: 'bread',
      title: 'Banana bread',
      courses: {'dessert'},
      sideOnly: true,
      perishables: [Perishable('bananas', ShelfLife(3))],
    );
    // Shopped on Monday; bananas keep about 3 days, until Thursday.
    final r = generatePlan(
      settings: const PlanSettings(leftovers: LeftoverRule.off).withMealRule(
        MealSlot.dinner,
        const MealRule(dishes: Dishes(desserts: 1)),
      ),
      period: PlanPeriod(wed.add(2), wed.add(2)),
      recipes: [...plain(3), bread],
      shoppingDay: mon,
      seed: 1,
    );
    expect(at(r, wed.add(2), MealSlot.dinner).last.recipeId, 'bread');
    expect(r.warnings, [
      'No dessert that keeps fits dinner on Fri 25 Dec. Banana bread\'s '
          'bananas may not keep until then: about 3 days from the shop.',
    ]);
  });

  group('Must include by meal', () {
    test('on every dinner\'s list: on every dinner, never a lunch (D-120)', () {
      final s =
          const PlanSettings(
            meals: {MealSlot.lunch, MealSlot.dinner},
            leftovers: LeftoverRule.off,
          ).withMealRule(
            MealSlot.dinner,
            const MealRule(includedRecipeIds: {'r00'}),
          );
      for (var seed = 0; seed < 8; seed++) {
        final r = plan(plain(30), s, seed: seed);
        final chili = [
          for (final m in r.meals)
            if (m.recipeId == 'r00') m.key,
        ];
        expect(chili, [
          for (final d in week.days) (d, MealSlot.dinner),
        ], reason: 'seed $seed');
        expect(r.warnings, isEmpty);
      }
    });

    test('two on every lunch\'s list, 1 main: both on every lunch, as '
        'mains; with 2 mains, one more beside one', () {
      const lunch = PlanSettings(
        meals: {MealSlot.lunch},
        leftovers: LeftoverRule.off,
      );
      final both = plan(
        plain(30),
        lunch.withMealRule(
          MealSlot.lunch,
          const MealRule(includedRecipeIds: {'r00', 'r01'}),
        ),
      );
      for (final d in week.days) {
        final dishes = at(both, d, MealSlot.lunch);
        expect({for (final m in dishes) m.recipeId}, {'r00', 'r01'});
        expect(dishes.every((m) => m.course == DishCourse.main), isTrue);
      }
      expect(both.warnings, isEmpty);

      final two = plan(
        plain(30),
        lunch.withMealRule(
          MealSlot.lunch,
          const MealRule(includedRecipeIds: {'r00'}, dishes: Dishes(mains: 2)),
        ),
      );
      for (final d in week.days) {
        final ids = [for (final m in at(two, d, MealSlot.lunch)) m.recipeId];
        expect(ids, hasLength(2));
        expect(ids.first, 'r00');
      }
    });

    test('every lunch: a kept lunch stays as it is; the plan\'s own Must '
        'include goes on one lunch, beside it, when all have one', () {
      final s =
          const PlanSettings(
            meals: {MealSlot.lunch},
            leftovers: LeftoverRule.off,
            includedRecipeIds: {'r05'},
          ).withMealRule(
            MealSlot.lunch,
            const MealRule(includedRecipeIds: {'r00'}),
          );
      final r = generatePlan(
        settings: s,
        period: week,
        recipes: plain(30),
        kept: [KeptMeal(day: mon, slot: MealSlot.lunch, recipeId: 'r09')],
        seed: 1,
      );
      expect(at(r, mon, MealSlot.lunch), isEmpty);
      for (final d in week.days.skip(1)) {
        expect(at(r, d, MealSlot.lunch).first.recipeId, 'r00');
      }
      final once = [
        for (final m in r.meals)
          if (m.recipeId == 'r05') m,
      ];
      expect(once.single.slot, MealSlot.lunch);
      expect(at(r, once.single.day, MealSlot.lunch).map((m) => m.recipeId), {
        'r00',
        'r05',
      });
      expect(r.warnings, isEmpty);
    });

    test('every lunch: one warning when it fits none; when its food may not '
        'keep, there anyway, with a warning for each', () {
      const slow = PlannerRecipe(id: 'slow', title: 'Slow', totalMinutes: 90);
      final none = plan(
        [...plain(30), slow],
        const PlanSettings(
          meals: {MealSlot.lunch},
          leftovers: LeftoverRule.off,
        ).withMealRule(
          MealSlot.lunch,
          const MealRule(includedRecipeIds: {'slow'}, maxMinutes: 30),
        ),
      );
      expect(none.meals.where((m) => m.recipeId == 'slow'), isEmpty);
      expect(none.warnings, [
        "Slow didn't fit any lunch of this plan (its meal type, a time or "
            "effort limit, or what's left out).",
      ]);

      const fish = PlannerRecipe(
        id: 'fish',
        title: 'Fish',
        perishables: [Perishable('cod', ShelfLife(1))],
      );
      final r = plan(
        [...plain(30), fish],
        const PlanSettings(
          meals: {MealSlot.lunch},
          leftovers: LeftoverRule.off,
        ).withMealRule(
          MealSlot.lunch,
          const MealRule(includedRecipeIds: {'fish'}),
        ),
        period: PlanPeriod(mon, wed),
      );
      expect([for (final m in r.meals) m.recipeId], ['fish', 'fish', 'fish']);
      expect(r.warnings, [
        'Fish is on lunch on Wed 23 Dec as asked, but its cod may not keep '
            'until then: about 1 day from the shop.',
      ]);
    });

    test('on one day\'s meal: that meal; a warning names it when it does not '
        'fit', () {
      const slow = PlannerRecipe(id: 'slow', title: 'Slow', totalMinutes: 90);
      final s =
          const PlanSettings(
            meals: {MealSlot.lunch, MealSlot.dinner},
            leftovers: LeftoverRule.off,
            perDay: true,
          ).copyWith(
            dates: {
              tue: const DayRule().withMeal(
                MealSlot.lunch,
                const MealRule(includedRecipeIds: {'r05'}),
              ),
              wed: const DayRule().withMeal(
                MealSlot.dinner,
                const MealRule(includedRecipeIds: {'slow'}, maxMinutes: 30),
              ),
            },
          );
      final r = plan([...plain(30), slow], s);
      final included = [
        for (final m in r.meals)
          if (m.recipeId == 'r05') m.key,
      ];
      expect(included, [(tue, MealSlot.lunch)]);
      expect(
        r.warnings,
        contains(
          "Slow didn't fit dinner on Wed 23 Dec (its meal type, a time or "
          "effort limit, or what's left out).",
        ),
      );
    });
  });

  group('sides with their main (D-115)', () {
    const chili = PlannerRecipe(
      id: 'chili',
      title: 'Chili',
      sideCount: 1,
      goesWithRecipeIds: {'side0'},
      onlyListedSides: true,
    );

    test("each main's own number of sides, from its list; the meal's number "
        'wins', () {
      final recipes = [chili, ...course('side', 4)];
      const s = PlanSettings(leftovers: LeftoverRule.off);
      final own = plan(recipes, s, period: PlanPeriod(mon, mon));
      expect([for (final m in own.meals) m.recipeId], ['chili', 'side0']);
      // Two asked for, one on its list, and the tick wins: one, with a
      // warning.
      final two = plan(
        recipes,
        s.withMealRule(
          MealSlot.dinner,
          const MealRule(dishes: Dishes(sides: 2, sidesFromList: false)),
        ),
        period: PlanPeriod(mon, mon),
      );
      expect([for (final m in two.meals) m.recipeId], ['chili', 'side0']);
      expect(two.warnings, ['Only 1 of 2 sides fit dinner on Mon 21 Dec.']);
      // None asked for: none.
      final none = plan(
        recipes,
        s.withMealRule(
          MealSlot.dinner,
          const MealRule(dishes: Dishes(sides: 0)),
        ),
        period: PlanPeriod(mon, mon),
      );
      expect([for (final m in none.meals) m.recipeId], ['chili']);
    });

    test('a side on the list needs no Side tag; one that is left out is not '
        'planned', () {
      // Tagged Lunch: never the dinner's main itself.
      const rice = PlannerRecipe(
        id: 'rice',
        title: 'Rice',
        tagIds: {'grain'},
        mealSlots: {MealSlot.lunch},
      );
      const main = PlannerRecipe(
        id: 'curry',
        title: 'Curry',
        sideCount: 1,
        goesWithRecipeIds: {'rice'},
        onlyListedSides: true,
        mealSlots: {MealSlot.dinner},
      );
      final s = const PlanSettings(
        leftovers: LeftoverRule.off,
      ).withMealRule(MealSlot.dinner, const MealRule());
      final r = plan([main, rice], s, period: PlanPeriod(mon, mon));
      expect([for (final m in r.meals) m.recipeId], ['curry', 'rice']);
      final noRice = plan(
        [main, rice],
        s.copyWith(excludedTagIds: {'grain'}),
        period: PlanPeriod(mon, mon),
      );
      expect([for (final m in noRice.meals) m.recipeId], ['curry']);
    });

    test('"Another side" keeps to the main\'s list when it is ticked', () {
      const tacos = PlannerRecipe(
        id: 'tacos',
        title: 'Tacos',
        sideCount: 1,
        goesWithRecipeIds: {'side0', 'side1'},
        onlyListedSides: true,
      );
      final e = PlanEditor(
        settings: const PlanSettings(leftovers: LeftoverRule.off),
        period: PlanPeriod(mon, mon),
        recipes: [tacos, ...course('side', 5)],
        seed: 1,
      );
      final side = (mon, MealSlot.dinner, 1);
      final first = e.dishAt(side)!.recipeId;
      expect(first, anyOf('side0', 'side1'));
      expect(e.suggestAnother(side, 1), isTrue);
      expect(e.dishAt(side)!.recipeId, anyOf('side0', 'side1'));
      expect(e.dishAt(side)!.recipeId, isNot(first));
      expect(e.dishAt((mon, MealSlot.dinner, 0))!.recipeId, 'tacos');
    });
  });

  group('editing dishes', () {
    final recipes = [
      ...plain(10),
      ...course('side', 4),
      ...course('dessert', 3),
    ];
    final s = const PlanSettings(leftovers: LeftoverRule.off).withMealRule(
      MealSlot.dinner,
      const MealRule(dishes: Dishes(sides: 1, desserts: 1)),
    );
    PlanEditor editor() => PlanEditor(
      settings: s,
      period: PlanPeriod(mon, tue),
      recipes: recipes,
      seed: 1,
    );

    test('another suggestion for a side is another side, never a dish the '
        'meal has already', () {
      final e = editor();
      final meal = (mon, MealSlot.dinner);
      expect(e.dishesAt(meal), hasLength(3));
      for (var i = 0; i < 6; i++) {
        final before = e.dishAt((mon, MealSlot.dinner, 1))!.recipeId;
        expect(e.suggestAnother((mon, MealSlot.dinner, 1), i), isTrue);
        final side = e.dishAt((mon, MealSlot.dinner, 1))!;
        expect(side.course, DishCourse.side);
        expect(side.recipeId, startsWith('side'));
        expect(side.recipeId, isNot(before));
      }
      final dessert = e.dishAt((mon, MealSlot.dinner, 2))!.recipeId;
      expect(e.suggestAnother((mon, MealSlot.dinner, 2), 3), isTrue);
      expect(e.dishAt((mon, MealSlot.dinner, 2))!.recipeId, isNot(dessert));
      expect(e.dishAt((mon, MealSlot.dinner, 2))!.recipeId, startsWith('des'));
    });

    test('one dish out; the last dish out empties the meal', () {
      final e = editor();
      final meal = (mon, MealSlot.dinner);
      e.removeDish((mon, MealSlot.dinner, 2));
      expect(
        [for (final d in e.dishesAt(meal)) d.course],
        [DishCourse.main, DishCourse.side],
      );
      e
        ..removeDish((mon, MealSlot.dinner, 1))
        ..removeDish((mon, MealSlot.dinner, 0));
      expect(e.dishesAt(meal), isEmpty);
      expect(e.isRemoved(meal), isTrue);
      e.regenerate(5);
      expect(e.dishesAt(meal), isEmpty);
      expect(e.dishesAt((tue, MealSlot.dinner)), hasLength(3));
    });

    test('the owner\'s pick for one dish locks the meal; regenerating keeps '
        'all its dishes', () {
      final e = editor();
      e.setRecipe((mon, MealSlot.dinner, 1), 'side3');
      expect(e.isLocked((mon, MealSlot.dinner)), isTrue);
      final kept = [for (final d in e.dishesAt((mon, MealSlot.dinner))) d];
      e.regenerate(9);
      expect(e.dishesAt((mon, MealSlot.dinner)), kept);
      expect(e.dishAt((mon, MealSlot.dinner, 1))!.recipeId, 'side3');
    });
  });
}
