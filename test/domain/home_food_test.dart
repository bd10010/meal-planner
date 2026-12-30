import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/shopping/shopping_key.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

/// Monday 21 to Sunday 27 December 2026.
final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
final monday = week.start;
MealKey dinner(int day) => (monday.add(day), MealSlot.dinner);
MealKey lunch(int day) => (monday.add(day), MealSlot.lunch);

IngredientDraft line(
  String name, {
  double? q,
  String? unit,
  bool optional = false,
}) => IngredientDraft(
  id: name,
  rawText: name,
  name: name,
  quantity: q,
  unit: unit,
  optional: optional,
);

/// [until]: days from Monday; null: it keeps.
PantryItem item(
  String name, {
  double? q,
  String? unit,
  int? until,
  double left = 1,
  PantryPlace place = PantryPlace.fridge,
}) => PantryItem(
  id: name,
  name: name,
  key: shoppingKeys(name).first,
  quantity: q,
  unit: unit,
  left: left,
  place: place,
  addedOn: monday,
  expiresOn: until == null ? null : monday.add(until),
);

HomeFood home(
  List<PantryItem> items,
  Map<String, HomeRecipe> recipes, {
  List<HomeLeftover> leftovers = const [],
}) => HomeFood.of(items: items, recipes: recipes, leftovers: leftovers);

HomeRecipe serves(int servings, List<IngredientDraft> lines) =>
    (servings: servings, lines: lines);

HomeLeftover leftover(
  String recipeId, {
  double servings = 2,
  int? until = 2,
  bool frozen = false,
  String? mealId,
  int cooked = -1,
}) => HomeLeftover(
  mealId: mealId ?? 'made-$recipeId',
  recipeId: recipeId,
  servings: servings,
  cookedOn: monday.add(cooked),
  cookedFor: MealSlot.dinner,
  until: until == null ? null : monday.add(until),
  frozen: frozen,
);

List<PlannerRecipe> plain(int n) => [
  for (var i = 0; i < n; i++)
    PlannerRecipe(id: 'r${i.toString().padLeft(2, '0')}', title: 'Recipe $i'),
];

PlanResult plan(
  List<PlannerRecipe> recipes,
  HomeFood? home, {
  PlanSettings settings = const PlanSettings(leftovers: LeftoverRule.off),
  List<KeptMeal> kept = const [],
  DateTime? now,
  PlanPeriod? period,
  int seed = 1,
}) => generatePlan(
  settings: settings,
  period: period ?? week,
  recipes: recipes,
  kept: kept,
  home: home,
  now: now,
  seed: seed,
);

void main() {
  group('What a dish uses from home', () {
    final chicken = item('chicken thighs', q: 2, unit: 'lb', until: 1);
    final rice = item('rice', place: PantryPlace.cupboard);

    test('the share of its ingredients there; staples and optional lines '
        'say nothing', () {
      final pool = HomePool(
        home(
          [chicken, rice],
          {
            'curry': serves(2, [
              line('chicken thighs', q: 1, unit: 'lb'),
              line('rice', q: 1, unit: 'cup'),
              line('curry paste', q: 2, unit: 'tbsp'),
              line('coconut milk', q: 1, unit: 'can'),
              line('salt'),
              line('olive oil', q: 1, unit: 'tbsp'),
              line('cilantro', optional: true),
            ]),
            'soup': serves(2, [line('lentils', q: 1, unit: 'cup')]),
          },
        ),
      );
      final u = pool.use('curry', 2, monday);
      expect([for (final i in u.items) i.name], ['chicken thighs', 'rice']);
      expect(u.have, 0.5);
      expect(pool.use('soup', 2, monday).items, isEmpty);
      expect(pool.use('not in the library', 2, monday).items, isEmpty);
    });

    test('taking it leaves less for the next dish; asking takes nothing', () {
      final pool = HomePool(
        home(
          [chicken],
          {
            'curry': serves(2, [line('chicken thighs', q: 1.5, unit: 'lb')]),
          },
        ),
      );
      expect(pool.use('curry', 2, monday).have, 1);
      expect(pool.use('curry', 2, monday).have, 1);
      pool.take('curry', 2, monday);
      // Half a pound left of the pound and a half it needs.
      expect(pool.use('curry', 2, monday).have, closeTo(1 / 3, 1e-6));
      pool.take('curry', 2, monday);
      expect(pool.use('curry', 2, monday).items, isEmpty);
    });

    test('scaled to the servings cooked', () {
      final pool = HomePool(
        home(
          [chicken],
          {
            'curry': serves(4, [line('chicken thighs', q: 4, unit: 'lb')]),
          },
        ),
      );
      expect(pool.use('curry', 4, monday).have, 0.5);
      expect(pool.use('curry', 2, monday).have, 1);
    });

    test('only while it is good, and the closer its date the more it '
        'counts', () {
      final pool = HomePool(
        home(
          [chicken, rice],
          {
            'curry': serves(2, [line('chicken thighs', q: 2, unit: 'lb')]),
            'rice bowl': serves(2, [line('rice', q: 1, unit: 'cup')]),
          },
        ),
      );
      final early = pool.use('curry', 2, monday).urgency;
      final last = pool.use('curry', 2, monday.add(1)).urgency;
      expect(last, greaterThan(early));
      expect(last, closeTo(1, 1e-9));
      expect(pool.use('curry', 2, monday.add(2)).items, isEmpty);
      // No date: worth using, but nothing to save.
      expect(pool.use('rice bowl', 2, monday).urgency, 0);
      expect(pool.use('rice bowl', 2, monday).have, 1);
    });

    test('a little of something saves little of it; half is as good as '
        'all', () {
      final pool = HomePool(
        home(
          [item('spinach', q: 10, unit: 'oz', until: 1)],
          {
            'pie': serves(1, [line('spinach', q: 10, unit: 'oz')]),
            'garnish': serves(1, [line('spinach', q: 1, unit: 'oz')]),
            'half': serves(1, [line('spinach', q: 5, unit: 'oz')]),
          },
        ),
      );
      final pie = pool.use('pie', 1, monday),
          some = pool.use('garnish', 1, monday);
      expect(some.have, pie.have);
      expect(pool.use('half', 1, monday).urgency, pie.urgency);
      expect(some.urgency, closeTo(pie.urgency / 5, 1e-6));
    });

    test('homeWeight: 1 for nothing and when off, more for the strongest', () {
      const all = HomeUse([], have: 1, urgency: 1);
      expect(homeWeight(HomeUse.nothing, UseHome.prefer), 1);
      expect(homeWeight(HomeUse.nothing, UseHome.most), 1);
      expect(homeWeight(all, UseHome.off), 1);
      expect(
        homeWeight(all, UseHome.most),
        greaterThan(homeWeight(all, UseHome.prefer)),
      );
    });

    test('withoutUses: what planned meals take is not there twice; made '
        'meals took theirs', () {
      ShoppingSource needs(double lb, int day, {bool made = false}) =>
          ShoppingSource(
            mealId: 'm',
            day: monday.add(day),
            slot: MealSlot.dinner,
            recipeTitle: 'Curry',
            name: 'chicken thighs',
            quantity: lb,
            unit: 'lb',
            made: made,
          );
      double left(List<ShoppingSource> lines) =>
          withoutUses([chicken], lines).single.left;
      expect(left([needs(1, 0)]), closeTo(0.5, 1e-9));
      expect(left([needs(1, 0, made: true)]), 1);
      // It's off by then: that meal buys its own.
      expect(left([needs(1, 3)]), 1);
      expect(left([needs(5, 0)]), 0);
    });
  });

  group('Plans use the pantry (D-420)', () {
    final recipes = [
      ...plain(40),
      const PlannerRecipe(id: 'pie', title: 'Spinach pie'),
    ];
    final there = home(
      [item('spinach', q: 10, unit: 'oz', until: 2)],
      {
        'pie': serves(1, [
          line('spinach', q: 10, unit: 'oz'),
          line('eggs', q: 2),
        ]),
      },
    );
    int inTime(UseHome use, HomeFood home) => [
      for (var seed = 0; seed < 200; seed++)
        if (plan(
          recipes,
          home,
          settings: PlanSettings(leftovers: LeftoverRule.off, useHome: use),
          seed: seed,
        ).meals.any(
          (m) => m.recipeId == 'pie' && !m.day.isAfter(monday.add(2)),
        ))
          seed,
    ].length;

    test('one recipe in 41 that saves the spinach: rare without, mostly '
        'with Prefer, nearly always with the most', () {
      final off = inTime(UseHome.off, there);
      final prefer = inTime(UseHome.prefer, there);
      final most = inTime(UseHome.most, there);
      printOnFailure('off $off, prefer $prefer, most $most of 200');
      expect(off, lessThan(40));
      expect(prefer, greaterThan(140));
      expect(most, greaterThan(190));
    });

    test('nothing at home that fits: the same plan as before', () {
      final without = plan(recipes, null, seed: 7);
      final empty = plan(recipes, home([item('kale', until: 1)], {}), seed: 7);
      expect('${empty.meals}', '${without.meals}');
    });

    test('Must include takes its food first', () {
      // Beef for one dinner; the chili Thursday must have it.
      final beef = home(
        [item('ground beef', q: 1, unit: 'lb', until: 6)],
        {
          'chili': serves(1, [line('ground beef', q: 1, unit: 'lb')]),
          'tacos': serves(1, [line('ground beef', q: 1, unit: 'lb')]),
        },
      );
      final list = [
        ...plain(20),
        const PlannerRecipe(id: 'chili', title: 'Chili'),
        const PlannerRecipe(id: 'tacos', title: 'Tacos'),
      ];
      var tacos = 0;
      for (var seed = 0; seed < 100; seed++) {
        final r = plan(
          list,
          beef,
          settings: PlanSettings(
            leftovers: LeftoverRule.off,
            useHome: UseHome.most,
            perDay: true,
            dates: {
              monday.add(3): const DayRule(includedRecipeIds: {'chili'}),
            },
          ),
          seed: seed,
        );
        expect(
          r.meals.singleWhere((m) => m.recipeId == 'chili').day,
          monday.add(3),
        );
        if (r.meals.any((m) => m.recipeId == 'tacos')) tacos++;
      }
      // As likely as any other recipe: 6 dinners among 21.
      expect(tacos, lessThan(50));
    });
  });

  group('Leftovers at home (D-420)', () {
    final recipes = [
      ...plain(20),
      const PlannerRecipe(id: 'chili', title: 'Chili'),
      const PlannerRecipe(id: 'stew', title: 'Stew'),
      const PlannerRecipe(id: 'cornbread', title: 'Cornbread', sideOnly: true),
    ];
    HomeFood left(List<HomeLeftover> l) =>
        home(const [], const {}, leftovers: l);
    List<PlannedMealDraft> atHome(PlanResult r) => [
      for (final m in r.meals)
        if (m.madeMealId != null) m,
    ];

    test('go on the plan first, soonest date first, a meal a day', () {
      final r = plan(
        recipes,
        left([
          leftover('stew', servings: 1, until: 3),
          leftover('chili', until: 2),
        ]),
        settings: const PlanSettings(),
      );
      expect(
        [for (final m in atHome(r)) (m.key, m.recipeId, m.madeMealId)],
        [
          (dinner(0), 'chili', 'made-chili'),
          (dinner(1), 'chili', 'made-chili'),
          (dinner(2), 'stew', 'made-stew'),
        ],
      );
      for (final m in atHome(r)) {
        expect(m.mode, MealMode.leftovers);
        expect(m.leftoverOf, isNull);
        expect(m.servings, 1);
      }
    });

    test('on lunches when lunches are planned (the leftovers rule)', () {
      final r = plan(
        recipes,
        left([leftover('chili')]),
        settings: const PlanSettings(meals: {MealSlot.lunch, MealSlot.dinner}),
      );
      expect([for (final m in atHome(r)) m.key], [lunch(0), lunch(1)]);
      // Monday's dinner doesn't cook for Tuesday's lunch, which has some.
      expect(r.meals.where((m) => m.leftoverOf == dinner(0)), isEmpty);
    });

    test('not past their date, not for more people than there is', () {
      expect(
        atHome(plan(recipes, left([leftover('chili', until: -1)]))),
        isEmpty,
      );
      final two = plan(
        recipes,
        left([leftover('chili', servings: 3, until: 5)]),
        settings: const PlanSettings(people: 2),
      );
      expect([for (final m in atHome(two)) m.key], [dinner(0)]);
      expect(atHome(two).single.servings, 2);
    });

    test(
      '"No leftovers", the setting off, and what a meal says are kept to',
      () {
        final l = left([leftover('chili')]);
        expect(atHome(plan(recipes, l)), isEmpty);
        expect(
          atHome(
            plan(
              recipes,
              l,
              settings: const PlanSettings(useHome: UseHome.off),
            ),
          ),
          isEmpty,
        );
        final never = plan(
          recipes,
          l,
          settings: const PlanSettings(
            mealRules: {
              MealSlot.dinner: MealRule(leftovers: MealLeftovers.never),
            },
          ),
        );
        expect(atHome(never), isEmpty);
        final leftOut = plan(
          recipes,
          l,
          settings: const PlanSettings(excludedRecipeIds: {'chili'}),
        );
        expect(atHome(leftOut), isEmpty);
      },
    );

    test('frozen ones only with "As much as possible"', () {
      final l = left([leftover('chili', until: null, frozen: true)]);
      expect(atHome(plan(recipes, l, settings: const PlanSettings())), isEmpty);
      expect(
        atHome(
          plan(recipes, l, settings: const PlanSettings(useHome: UseHome.most)),
        ),
        hasLength(2),
      );
    });

    test('what is eaten as leftovers is not cooked fresh within the days '
        'without repeats', () {
      // Cooked weeks ago, so the calendar's last meals don't have it.
      final l = left([
        leftover('chili', until: null, frozen: true, cooked: -30),
      ]);
      for (var seed = 0; seed < 40; seed++) {
        final meals = plan(
          recipes,
          l,
          settings: const PlanSettings(useHome: UseHome.most),
          seed: seed,
        ).meals;
        expect(meals.where((m) => m.madeMealId != null), isNotEmpty);
        expect(
          meals.where((m) => m.mode == MealMode.cook).map((m) => m.recipeId),
          isNot(contains('chili')),
          reason: 'seed $seed',
        );
      }
    });

    test('a meal that eats leftovers gets them when no meal before it can '
        'give any', () {
      const eats = PlanSettings(
        leftovers: LeftoverRule.off,
        mealRules: {
          MealSlot.lunch: MealRule(leftovers: MealLeftovers.eatHere()),
        },
        meals: {MealSlot.lunch},
      );
      final one = PlanPeriod(monday, monday);
      expect(plan(recipes, null, settings: eats, period: one).warnings, [
        contains("it's cooked fresh"),
      ]);
      final fed = plan(
        recipes,
        left([leftover('chili')]),
        settings: eats,
        period: one,
      );
      expect(fed.warnings, isEmpty);
      expect(atHome(fed).single.recipeId, 'chili');
    });

    test('Must include and kept meals keep their place', () {
      final r = plan(
        recipes,
        left([leftover('chili', servings: 1)]),
        settings: PlanSettings(
          perDay: true,
          dates: {
            monday.add(1): const DayRule(includedRecipeIds: {'stew'}),
          },
        ),
        kept: [KeptMeal(day: monday, slot: MealSlot.dinner, recipeId: 'r01')],
      );
      expect(atHome(r).single.key, dinner(2));
    });

    test('what was cooked with it is eaten with it', () {
      final r = plan(
        recipes,
        left([leftover('cornbread', servings: 1), leftover('chili')]),
        settings: const PlanSettings(),
      );
      expect(
        [for (final m in atHome(r)) (m.dish, m.recipeId, m.course)],
        [
          ((monday, MealSlot.dinner, 0), 'chili', DishCourse.main),
          ((monday, MealSlot.dinner, 1), 'cornbread', DishCourse.side),
          ((monday.add(1), MealSlot.dinner, 0), 'chili', DishCourse.main),
        ],
      );
    });

    test('not on a lunch that is over', () {
      final r = plan(
        recipes,
        left([leftover('chili', servings: 1)]),
        settings: const PlanSettings(meals: {MealSlot.lunch, MealSlot.dinner}),
        now: DateTime(2026, 12, 21, 17),
      );
      expect(atHome(r).single.key, lunch(1));
    });
  });

  group('The proposed plan', () {
    final recipes = [
      ...plain(20),
      const PlannerRecipe(id: 'pie', title: 'Spinach pie'),
      const PlannerRecipe(id: 'chili', title: 'Chili'),
    ];
    final there = home(
      [
        item('spinach', q: 10, unit: 'oz', until: 2),
        item('milk', q: 1, unit: 'gallon', until: 4),
        item('rice', place: PantryPlace.cupboard),
      ],
      {
        'pie': serves(1, [line('spinach', q: 10, unit: 'oz')]),
      },
      leftovers: [leftover('chili', servings: 1)],
    );
    PlanEditor editor({UseHome use = UseHome.most, int seed = 1}) => PlanEditor(
      settings: PlanSettings(useHome: use),
      period: week,
      recipes: recipes,
      home: there,
      seed: seed,
    );

    test('says what each dish uses, and what goes off with nothing planned '
        'from it', () {
      final e = editor();
      final pie = e.meals.firstWhere(
        (m) => m.recipeId == 'pie' && m.mode == MealMode.cook,
      );
      final h = e.homeUse();
      expect([for (final i in h.uses[pie.dish]!) i.name], ['spinach']);
      expect([for (final i in h.unused) i.name], ['milk']);
      expect(h.uneaten, isEmpty);

      e.remove(pie.key);
      e.remove(dinner(0));
      final after = e.homeUse();
      expect([for (final i in after.unused) i.name], ['spinach', 'milk']);
      expect(after.uneaten.single.recipeId, 'chili');
    });

    test('off: nothing to say', () {
      final h = editor(use: UseHome.off).homeUse();
      expect(h.uses, isEmpty);
      expect(h.unused, isEmpty);
      expect(h.uneaten, isEmpty);
    });

    test('a locked leftovers meal is not planned a second time', () {
      final e = editor();
      final key = e.meals.singleWhere((m) => m.madeMealId != null).key;
      e.toggleLock(key);
      for (var seed = 2; seed < 12; seed++) {
        e.regenerate(seed);
        expect(e.meals.where((m) => m.madeMealId != null), hasLength(1));
        expect(e.isLocked(key), isTrue);
      }
    });

    test('Swap on it cooks something else', () {
      final e = editor();
      final m = e.meals.singleWhere((m) => m.madeMealId != null);
      expect(e.suggestAnother(m.dish, 5), isTrue);
      final now = e.dishAt(m.dish)!;
      expect(now.mode, MealMode.cook);
      expect(now.madeMealId, isNull);
      expect(now.recipeId, isNot('chili'));
    });
  });

  test('the setting is kept with presets; older ones prefer', () {
    const s = PlanSettings(useHome: UseHome.most);
    expect(PlanSettings.fromJson(s.toJson()).useHome, UseHome.most);
    expect(PlanSettings.fromJson(const {}).useHome, UseHome.prefer);
    expect(s.forPreset.useHome, UseHome.most);
  });
}
