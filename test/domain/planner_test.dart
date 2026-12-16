import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

/// Tuesday 15 December 2026.
final tuesday = Day(2026, 12, 15);

/// Monday 21 to Sunday 27 December 2026: the week after Sunday's shop.
final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));

/// [n] plain dinner-or-lunch recipes, r00 … r(n-1).
List<PlannerRecipe> plain(int n) => [
  for (var i = 0; i < n; i++)
    PlannerRecipe(id: 'r${i.toString().padLeft(2, '0')}', title: 'Recipe $i'),
];

PlanResult plan(
  List<PlannerRecipe> recipes, {
  PlanSettings settings = const PlanSettings(),
  PlanPeriod? period,
  List<KeptMeal> kept = const [],
  List<(Day, String)> recent = const [],
  int seed = 1,
}) => generatePlan(
  settings: settings,
  period: period ?? week,
  recipes: recipes,
  kept: kept,
  recentMeals: recent,
  seed: seed,
);

/// "Mon dinner cook r03 ×2"-style lines, for readable expectations.
List<String> lines(PlanResult r) => [
  for (final m in r.meals)
    '${weekdayName(m.day.weekday).substring(0, 3)} ${m.slot.name} '
        '${m.mode.name} ×${m.servings}',
];

void main() {
  group('Day and plan periods', () {
    test('ISO text, adding days across months and years, weekdays', () {
      expect(Day.parse('2026-12-31').add(1).iso, '2027-01-01');
      expect(Day(2027, 3, 1).add(-1), Day(2028 - 1, 2, 28));
      expect(tuesday.weekday, DateTime.tuesday);
      expect(Day(2026, 12, 27).difference(tuesday), 12);
      expect(Day.of(DateTime(2026, 12, 15, 23, 59)), tuesday);
    });

    test('shopping on Sunday: on a Tuesday, this week is Tuesday to Sunday '
        'and the next one Monday to Sunday (D-030)', () {
      expect(nextShoppingDay(tuesday, DateTime.sunday), Day(2026, 12, 20));
      expect(
        currentPeriod(tuesday, DateTime.sunday),
        PlanPeriod(tuesday, Day(2026, 12, 20)),
      );
      expect(nextPeriod(tuesday, DateTime.sunday), week);
      expect(week.length, 7);
      // On the shopping day itself, the next week starts tomorrow.
      final sunday = Day(2026, 12, 20);
      expect(currentPeriod(sunday, DateTime.sunday).length, 1);
      expect(nextPeriod(sunday, DateTime.sunday), week);
      // A Saturday shop: Sunday to Saturday.
      expect(
        nextPeriod(tuesday, DateTime.saturday),
        PlanPeriod(Day(2026, 12, 20), Day(2026, 12, 26)),
      );
    });
  });

  group('PlanSettings', () {
    test('defaults are the owner\'s: dinners, Sunday shop, 1 person, '
        'automatic leftovers (D-030)', () {
      const s = PlanSettings();
      expect(s.meals, {MealSlot.dinner});
      expect(s.shoppingDay, DateTime.sunday);
      expect(s.people, 1);
      expect(s.leftovers, LeftoverRule.auto);
      expect(s.days, isEmpty);
      expect(s.mealsOn(tuesday), {MealSlot.dinner});
    });

    test('JSON round trip, and old or broken JSON falls back to defaults', () {
      const s = PlanSettings(
        shoppingDay: DateTime.saturday,
        meals: {MealSlot.lunch, MealSlot.dinner},
        people: 3,
        leftovers: LeftoverRule.off,
        days: {
          1: DayRule(maxMinutes: 20),
          2: DayRule(maxEffort: Effort.easy, excludedTagIds: {'oven'}),
          6: DayRule.off,
        },
        dates: {},
        excludedRecipeIds: {'a'},
        excludedTagIds: {'t'},
        excludedIngredients: ['mushroom'],
        cuisineWeights: {'c': 2},
        noRepeatDays: 10,
        favoritesFirst: false,
        allowAdvancePrep: false,
      );
      final back = PlanSettings.fromJson(s.toJson());
      expect(back.toJson(), s.toJson());
      expect(back.days, s.days);
      // A date's rule, even a plain one, survives; presets drop them.
      final dated = s.copyWith(
        dates: {
          Day(2026, 12, 21): const DayRule(
            meals: {MealSlot.lunch, MealSlot.dinner},
            leftovers: {MealSlot.lunch},
          ),
          Day(2026, 12, 22): const DayRule(),
        },
      );
      expect(PlanSettings.fromJson(dated.toJson()).dates, dated.dates);
      expect(dated.withoutDates.dates, isEmpty);
      expect(dated.ruleFor(Day(2026, 12, 22)), const DayRule());
      expect(dated.ruleFor(Day(2026, 12, 29)), s.days[2]);

      final odd = PlanSettings.fromJson({
        'shoppingDay': 9,
        'meals': ['dinner', 'brunch'],
        'people': 0,
        'leftovers': 'sometimes',
        // Saved before day rules (D-046): weekdays and limits by weekday.
        'weekdays': [1, 2, 3, 4, 5, 9],
        'maxMinutes': {'x': 5, '2': 'soon', '3': 30},
        'maxEffort': {'3': 'easy'},
      });
      expect(odd.shoppingDay, DateTime.sunday);
      expect(odd.meals, {MealSlot.dinner});
      expect(odd.people, 1);
      expect(odd.leftovers, LeftoverRule.auto);
      expect(odd.days, {
        3: const DayRule(maxMinutes: 30, maxEffort: Effort.easy),
        6: DayRule.off,
        7: DayRule.off,
      });
      expect(PlanSettings.fromJson({}).toJson(), const PlanSettings().toJson());
    });

    test('where leftovers go', () {
      const dinners = {MealSlot.dinner};
      const both = {MealSlot.lunch, MealSlot.dinner};
      expect(LeftoverRule.auto.targetFor(dinners), MealSlot.dinner);
      expect(LeftoverRule.auto.targetFor(both), MealSlot.lunch);
      expect(LeftoverRule.nextDayDinner.targetFor(both), MealSlot.dinner);
      expect(LeftoverRule.nextDayLunch.targetFor(dinners), isNull);
      expect(LeftoverRule.off.targetFor(both), isNull);
    });

    test('meal tags name slots', () {
      expect(MealSlot.fromTagName('Dinner'), MealSlot.dinner);
      expect(MealSlot.fromTagName('snacks'), MealSlot.snack);
      expect(MealSlot.fromTagName('Brunch'), isNull);
    });

    test('adding a recipe starts on its meal: dinner unless it is only '
        'for other meals', () {
      expect(MealSlot.usual({}), MealSlot.dinner);
      expect(
        MealSlot.usual({MealSlot.lunch, MealSlot.dinner}),
        MealSlot.dinner,
      );
      expect(
        MealSlot.usual({MealSlot.snack, MealSlot.breakfast}),
        MealSlot.breakfast,
      );
      expect(MealSlot.usual({MealSlot.snack}), MealSlot.snack);
    });
  });

  group('generatePlan', () {
    test('dinners only: each cooked dinner makes the next day\'s dinner as '
        'leftovers; Sunday has no next day in the plan (D-030)', () {
      final r = plan(plain(10));
      expect(lines(r), [
        'Mon dinner cook ×2',
        'Tue dinner leftovers ×1',
        'Wed dinner cook ×2',
        'Thu dinner leftovers ×1',
        'Fri dinner cook ×2',
        'Sat dinner leftovers ×1',
        'Sun dinner cook ×1',
      ]);
      expect(r.meals[1].recipeId, r.meals[0].recipeId);
      expect(r.meals[1].leftoverOf, (week.start, MealSlot.dinner));
      expect(r.warnings, isEmpty);
    });

    test('lunch and dinner: dinner leftovers become the next day\'s lunch; '
        'Monday\'s lunch is cooked (D-030)', () {
      final r = plan(
        plain(20),
        settings: const PlanSettings(meals: {MealSlot.lunch, MealSlot.dinner}),
        period: PlanPeriod(week.start, week.start.add(2)),
      );
      expect(lines(r), [
        'Mon lunch cook ×1',
        'Mon dinner cook ×2',
        'Tue lunch leftovers ×1',
        'Tue dinner cook ×2',
        'Wed lunch leftovers ×1',
        'Wed dinner cook ×1',
      ]);
      expect(r.meals[2].recipeId, r.meals[1].recipeId);
    });

    test('no leftovers: every meal is cooked, for everyone', () {
      final r = plan(
        plain(10),
        settings: const PlanSettings(people: 3, leftovers: LeftoverRule.off),
      );
      expect(r.meals.map((m) => m.mode).toSet(), {MealMode.cook});
      expect(r.meals.map((m) => m.servings).toSet(), {3});
      expect(r.meals.map((m) => m.recipeId).toSet(), hasLength(7));
    });

    test('a day left out of the plan takes no leftovers', () {
      final r = plan(plain(10), settings: const PlanSettings().onlyOn({1, 3}));
      expect(lines(r), ['Mon dinner cook ×1', 'Wed dinner cook ×1']);
    });

    test('the same seed gives the same plan; another seed, another plan', () {
      final recipes = plain(30);
      String ids(int seed) =>
          plan(recipes, seed: seed).meals.map((m) => m.recipeId).join(',');
      expect(ids(7), ids(7));
      expect({for (var s = 0; s < 5; s++) ids(s)}.length, greaterThan(1));
    });

    test('no recipe twice within the no-repeat window, counting what was '
        'planned just before; too few recipes repeat, with a warning', () {
      // 10 days: Saturday's and Sunday's recipes are out all week.
      final settings = const PlanSettings(
        leftovers: LeftoverRule.off,
        noRepeatDays: 10,
      );
      final r = plan(
        plain(9),
        settings: settings,
        recent: [(week.start.add(-1), 'r00'), (week.start.add(-2), 'r01')],
      );
      final ids = r.meals.map((m) => m.recipeId).toList();
      expect(ids.toSet(), hasLength(7));
      expect(ids, isNot(contains('r00')));
      expect(ids, isNot(contains('r01')));
      expect(r.warnings, isEmpty);

      final few = plan(plain(3), settings: settings);
      expect(few.meals, hasLength(7));
      expect(few.warnings.single, contains('avoid repeats'));
    });

    test('hard filters: meal tags, exclusions, "don\'t auto-plan", advance '
        'prep, a cuisine weighted 0', () {
      final recipes = [
        const PlannerRecipe(
          id: 'oats',
          title: 'Oats',
          mealSlots: {MealSlot.breakfast},
        ),
        const PlannerRecipe(id: 'untagged', title: 'Stew'),
        const PlannerRecipe(
          id: 'curry',
          title: 'Curry',
          tagIds: {'indian'},
          cuisineIds: {'indian'},
        ),
        const PlannerRecipe(
          id: 'risotto',
          title: 'Risotto',
          ingredientNames: {'cremini mushrooms', 'rice'},
        ),
        const PlannerRecipe(id: 'manual', title: 'Manual', autoPlan: false),
        const PlannerRecipe(id: 'ribs', title: 'Ribs', leadTimeMinutes: 480),
        const PlannerRecipe(id: 'tacos', title: 'Tacos', cuisineIds: {'mex'}),
      ];
      Set<String?> picked(PlanSettings s) =>
          plan(recipes, settings: s).meals.map((m) => m.recipeId).toSet();

      final base = const PlanSettings(
        leftovers: LeftoverRule.off,
        noRepeatDays: 0,
      );
      expect(picked(base.copyWith(meals: {MealSlot.breakfast})), {'oats'});
      expect(
        picked(
          base.copyWith(
            excludedTagIds: {'indian'},
            excludedIngredients: ['Mushroom'],
            allowAdvancePrep: false,
            cuisineWeights: {'mex': 0},
          ),
        ),
        {'untagged'},
      );
      expect(
        picked(base.copyWith(excludedRecipeIds: {'untagged', 'curry'})),
        isNot(
          anyOf(contains('untagged'), contains('manual'), contains('oats')),
        ),
      );
    });

    test('a side, sauce or dessert is never a lunch or dinner by itself, '
        'but can be breakfast or a snack', () {
      expect(isSideOnly(['Side']), isTrue);
      expect(isSideOnly(['Dessert', ' appetizer ']), isTrue);
      expect(isSideOnly(['Side', 'Main']), isFalse);
      expect(isSideOnly(['Bowl']), isFalse, reason: "the owner's own course");
      expect(isSideOnly([]), isFalse);

      final recipes = [
        PlannerRecipe(
          id: 'potatoes',
          title: 'Roast potatoes',
          mealSlots: {MealSlot.dinner},
          sideOnly: isSideOnly(['Side']),
        ),
        PlannerRecipe(
          id: 'bread',
          title: 'Banana bread',
          mealSlots: {MealSlot.breakfast, MealSlot.dinner},
          sideOnly: isSideOnly(['Dessert']),
        ),
        const PlannerRecipe(id: 'stew', title: 'Stew'),
      ];
      final meals = plan(
        recipes,
        settings: const PlanSettings(
          meals: {MealSlot.breakfast, MealSlot.dinner},
          leftovers: LeftoverRule.off,
          noRepeatDays: 0,
        ),
      ).meals;
      expect(
        {
          for (final m in meals)
            if (m.slot == MealSlot.dinner) m.recipeId,
        },
        {'stew'},
      );
      expect(
        {
          for (final m in meals)
            if (m.slot == MealSlot.breakfast) m.recipeId,
        },
        {'bread'},
      );
    });

    test("a day's time limit picks a quick recipe, or a quick way to cook "
        'a slow one; when nothing fits it says so', () {
      final recipes = [
        const PlannerRecipe(id: 'slow', title: 'Roast', totalMinutes: 90),
        const PlannerRecipe(
          id: 'wings',
          title: 'Wings',
          totalMinutes: 50,
          variants: [
            PlannerVariant(id: 'oven', totalMinutes: 50),
            PlannerVariant(id: 'airfryer', totalMinutes: 25),
          ],
        ),
      ];
      final quickMonday = plan(
        recipes,
        settings: const PlanSettings(
          leftovers: LeftoverRule.off,
          days: {1: DayRule(maxMinutes: 30)},
        ).onlyOn({1}),
      );
      expect(quickMonday.meals.single.recipeId, 'wings');
      expect(quickMonday.meals.single.variantId, 'airfryer');

      final tooQuick = plan(
        recipes,
        settings: const PlanSettings(
          days: {1: DayRule(maxMinutes: 15, maxEffort: Effort.easy)},
          leftovers: LeftoverRule.off,
        ).onlyOn({1, 2}),
      );
      expect(tooQuick.meals.single.day.weekday, DateTime.tuesday);
      expect(tooQuick.warnings, [
        'Nothing fits dinner on Mon 21 Dec (15-minute limit, easy only).',
      ]);
    });

    test("a date's rule beats its weekday's: which meals, and tags to leave "
        'out (D-046)', () {
      final r = plan(
        plain(10),
        settings: PlanSettings(
          leftovers: LeftoverRule.off,
          days: const {
            1: DayRule(meals: {MealSlot.lunch, MealSlot.dinner}),
            2: DayRule.off,
          },
          dates: {
            // Tuesday is off, but Tuesday the 22nd is planned after all.
            Day(2026, 12, 22): const DayRule(),
            Day(2026, 12, 23): DayRule.off,
          },
        ),
        period: PlanPeriod(week.start, week.start.add(2)),
      );
      expect(lines(r), [
        'Mon lunch cook ×1',
        'Mon dinner cook ×1',
        'Tue dinner cook ×1',
      ]);

      final noOven = plan(
        [
          const PlannerRecipe(id: 'bake', title: 'Bake', tagIds: {'oven'}),
        ],
        settings: PlanSettings(
          leftovers: LeftoverRule.off,
          dates: {
            week.start: const DayRule(excludedTagIds: {'oven'}),
          },
        ),
        period: PlanPeriod(week.start, week.start.add(1)),
      );
      expect(lines(noOven), ['Tue dinner cook ×1']);
      expect(noOven.warnings, ['Nothing fits dinner on Mon 21 Dec.']);
    });

    test('a meal a date asks to be leftovers comes from the latest lunch or '
        'dinner before it, at most 3 days back; with none, it is cooked '
        'fresh, with a warning (D-046)', () {
      final tue = Day(2026, 12, 22);
      final r = plan(
        plain(20),
        settings: PlanSettings(
          meals: const {MealSlot.lunch, MealSlot.dinner},
          leftovers: LeftoverRule.off,
          dates: {
            tue: const DayRule(leftovers: {MealSlot.lunch}),
          },
        ),
        period: PlanPeriod(week.start, tue),
      );
      expect(lines(r), [
        'Mon lunch cook ×1',
        'Mon dinner cook ×2',
        'Tue lunch leftovers ×1',
        'Tue dinner cook ×1',
      ]);
      expect(r.meals[2].recipeId, r.meals[1].recipeId);
      expect(r.meals[2].leftoverOf, (week.start, MealSlot.dinner));
      expect(r.warnings, isEmpty);

      // Nothing before it in the plan, or only a kept meal: cooked fresh.
      final first = plan(
        plain(10),
        settings: PlanSettings(
          dates: {
            week.start: const DayRule(leftovers: {MealSlot.dinner}),
          },
        ),
        period: PlanPeriod(week.start, week.start),
      );
      expect(lines(first), ['Mon dinner cook ×1']);
      expect(first.warnings, [
        "No meal before dinner on Mon 21 Dec to make leftovers from: it's "
            'cooked fresh.',
      ]);
      final afterKept = plan(
        plain(10),
        settings: PlanSettings(
          dates: {
            tue: const DayRule(leftovers: {MealSlot.dinner}),
          },
        ),
        period: PlanPeriod(week.start, tue),
        kept: [KeptMeal(day: week.start, slot: MealSlot.dinner)],
      );
      expect(lines(afterKept), ['Tue dinner cook ×1']);
      expect(afterKept.warnings.single, contains('Tue 22 Dec'));

      // Monday's dinner keeps until Thursday, not until Friday.
      PlanResult mondayAnd(int weekday) => plan(
        plain(10),
        settings: PlanSettings(
          dates: {
            week.start.add(weekday - 1): const DayRule(
              leftovers: {MealSlot.dinner},
            ),
          },
        ).onlyOn({1, weekday}),
      );
      expect(lines(mondayAnd(4)), [
        'Mon dinner cook ×2',
        'Thu dinner leftovers ×1',
      ]);
      expect(lines(mondayAnd(5)), ['Mon dinner cook ×1', 'Fri dinner cook ×1']);
      expect(mondayAnd(5).warnings.single, contains('Fri 25 Dec'));
    });

    test("the plan's own leftovers never take a meal a date asked for, or "
        'the meal it comes from (D-046)', () {
      final period = PlanPeriod(week.start, week.start.add(2));
      expect(lines(plan(plain(10), period: period)), [
        'Mon dinner cook ×2',
        'Tue dinner leftovers ×1',
        'Wed dinner cook ×1',
      ]);
      final r = plan(
        plain(10),
        period: period,
        settings: PlanSettings(
          dates: {
            week.start.add(2): const DayRule(leftovers: {MealSlot.dinner}),
          },
        ),
      );
      expect(lines(r), [
        'Mon dinner cook ×1',
        'Tue dinner cook ×2',
        'Wed dinner leftovers ×1',
      ]);
    });

    test('kept meals keep their slots and count for repeats; a kept '
        'meal is never turned into leftovers', () {
      final r = plan(
        plain(8),
        kept: [
          KeptMeal(
            day: week.start.add(1),
            slot: MealSlot.dinner,
            recipeId: 'r00',
          ),
        ],
      );
      expect(lines(r), [
        'Mon dinner cook ×1',
        'Wed dinner cook ×2',
        'Thu dinner leftovers ×1',
        'Fri dinner cook ×2',
        'Sat dinner leftovers ×1',
        'Sun dinner cook ×1',
      ]);
      expect(r.meals.map((m) => m.recipeId), isNot(contains('r00')));
    });

    test('favorites, ratings and shared ingredients weigh more; recently '
        'cooked less', () {
      const settings = PlanSettings();
      double w(PlannerRecipe r, [Set<String> planned = const {}]) =>
          recipeWeight(r, settings, week, planned);
      const plainOne = PlannerRecipe(id: 'a', title: 'A');
      expect(
        w(const PlannerRecipe(id: 'f', title: 'F', isFavorite: true)),
        greaterThan(w(plainOne)),
      );
      expect(
        w(const PlannerRecipe(id: 'g', title: 'G', rating: 5)),
        greaterThan(w(const PlannerRecipe(id: 'b', title: 'B', rating: 2))),
      );
      const spinach = PlannerRecipe(
        id: 's',
        title: 'S',
        ingredientNames: {'spinach', 'feta'},
      );
      expect(w(spinach, {'spinach'}), greaterThan(w(spinach)));
      expect(
        w(PlannerRecipe(id: 'c', title: 'C', lastCooked: week.start.add(-3))),
        lessThan(w(plainOne)),
      );
    });
  });
}
