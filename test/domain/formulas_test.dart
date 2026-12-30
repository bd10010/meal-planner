import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_editor.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';

/// Meal formulas (D-105, D-415): the owner's two examples, a sandwich lunch
/// with 3 sides, and chicken with a seasoning, a grain and a can.

final mon = Day(2026, 12, 21);
final week = PlanPeriod(mon, mon.add(6));
final oneDay = PlanPeriod(mon, mon);
const lunch = {MealSlot.lunch};
const dinner = {MealSlot.dinner};

PlannerRecipe recipe(
  String id, {
  Set<String> tags = const {},
  Set<MealSlot> meals = lunch,
  bool autoPlan = true,
  bool side = false,
  Set<String> courses = const {},
  int? minutes,
  double? kcal,
  int? fridgeDays,
  bool eatenOut = false,
  List<Perishable> perishables = const [],
}) => PlannerRecipe(
  id: id,
  title: id,
  tagIds: tags,
  mealSlots: meals,
  autoPlan: autoPlan,
  isSide: side,
  courses: courses,
  sideOnly: side,
  totalMinutes: minutes,
  kcal: kcal,
  fridgeDays: fridgeDays,
  eatenOut: eatenOut,
  perishables: perishables,
);

PlannerRecipe food(
  String id, {
  Set<MealSlot> meals = lunch,
  bool drink = false,
  double? kcal,
}) => PlannerRecipe(
  id: id,
  title: id,
  servings: 1,
  isItem: true,
  isSide: !drink,
  sideOnly: true,
  courses: drink ? const {'drink'} : const {},
  mealSlots: meals,
  kcal: kcal,
);

final turkey = recipe('turkey', tags: {'sandwich'});
final pbj = recipe('pbj', tags: {'sandwich'});
final ham = recipe('ham', tags: {'sandwich'});
final sandwiches = [turkey, pbj, ham];
final sides = [
  food('chips'),
  food('cheese stick'),
  food('raisins'),
  food('yogurt'),
];
final noodles = recipe('noodles');

const sandwichLunch = MealFormula(
  id: 'f1',
  name: 'Sandwich lunch',
  meals: lunch,
  parts: [
    FormulaPart(tagIds: ['sandwich']),
    FormulaPart(
      count: 3,
      recipeIds: ['chips', 'cheese stick', 'raisins', 'yogurt'],
    ),
  ],
);

/// Dinner-only things, none planned on their own.
final chicken = recipe('chicken', meals: dinner, autoPlan: false);
final chickenDinnerFood = [
  chicken,
  for (final (tag, names) in [
    ('seasoning', ['taco', 'lemon pepper', 'bbq']),
    ('grain', ['toast', 'rice']),
    ('can', ['beans', 'corn', 'potatoes']),
  ])
    for (final n in names)
      recipe(n, tags: {tag}, meals: dinner, autoPlan: false),
];
const chickenDinner = MealFormula(
  id: 'f2',
  name: 'Chicken dinner',
  meals: dinner,
  parts: [
    FormulaPart(recipeIds: ['chicken']),
    FormulaPart(tagIds: ['seasoning']),
    FormulaPart(tagIds: ['grain']),
    FormulaPart(tagIds: ['can']),
  ],
);

PlanSettings settingsFor(
  Set<MealSlot> meals, {
  MainFrom from = MainFrom.recipe,
  MealRule rule = const MealRule(),
  LeftoverRule leftovers = LeftoverRule.off,
  Set<String> includes = const {},
}) => PlanSettings(
  meals: meals,
  leftovers: leftovers,
  includedRecipeIds: includes,
  mealRules: {
    for (final m in meals)
      m: rule.copyWith(
        dishes: () =>
            (rule.dishes ?? Dishes.usualAt(m)).copyWith(mainFrom: from),
      ),
  },
);

PlanResult plan(
  List<PlannerRecipe> recipes,
  List<MealFormula> formulas, {
  PlanSettings? settings,
  PlanPeriod? period,
  PlanTargets? targets,
  int seed = 1,
}) => generatePlan(
  settings: settings ?? settingsFor(lunch, from: MainFrom.formulas),
  period: period ?? oneDay,
  recipes: recipes,
  formulas: formulas,
  targets: targets,
  seed: seed,
);

List<String?> ids(Iterable<PlannedMealDraft> meals) => [
  for (final m in meals) m.recipeId,
];

void main() {
  group('a meal made from a formula', () {
    test('has a dish for each part, in order, none twice', () {
      final r = plan([...sandwiches, ...sides, noodles], [sandwichLunch]);
      expect(r.warnings, isEmpty);
      expect(r.meals, hasLength(4));
      expect(['turkey', 'pbj', 'ham'], contains(r.meals.first.recipeId));
      expect(r.meals.first.course, DishCourse.main);
      final rest = r.meals.skip(1);
      expect(ids(rest).toSet(), hasLength(3));
      expect(
        ids(rest).toSet().difference({for (final s in sides) s.id}),
        isEmpty,
      );
      expect({for (final m in rest) m.course}, {DishCourse.side});
      expect([for (final m in r.meals) m.position], [0, 1, 2, 3]);
      expect([for (final m in r.meals) m.formulaPart], [0, 1, 1, 1]);
      expect({for (final m in r.meals) m.formulaId}, {'f1'});
    });

    test('changes from day to day: every sandwich comes up before one comes '
        'back, and the sides vary', () {
      for (var seed = 0; seed < 20; seed++) {
        final r = plan(
          [...sandwiches, ...sides],
          [sandwichLunch],
          period: week,
          seed: seed,
        );
        final mains = ids(r.meals.where((m) => m.position == 0));
        expect(mains, hasLength(7));
        expect(mains.take(3).toSet(), hasLength(3), reason: '$mains');
        expect(mains.skip(3).take(3).toSet(), hasLength(3), reason: '$mains');
        final monday = ids(r.meals.where((m) => m.day == mon)).toSet();
        final tuesday = ids(r.meals.where((m) => m.day == mon.add(1))).toSet();
        final left = sides.firstWhere((s) => !monday.contains(s.id));
        expect(tuesday, contains(left.id));
        // Repeats are what a formula is for: nothing to warn about.
        expect(r.warnings, isEmpty);
      }
    });

    test('takes dishes the planner never picks on its own', () {
      final r = plan(
        chickenDinnerFood,
        [chickenDinner],
        settings: settingsFor(dinner),
        period: week,
      );
      expect(r.warnings, isEmpty);
      for (var i = 0; i < 7; i++) {
        final meal = [
          for (final m in r.meals)
            if (m.day == mon.add(i)) m,
        ];
        expect(meal.first.recipeId, 'chicken');
        expect(meal, hasLength(4));
      }
    });

    test('the same seed gives the same plan', () {
      PlanResult run() => plan(
        [...sandwiches, ...sides, noodles],
        [sandwichLunch],
        settings: settingsFor(lunch),
        period: week,
        seed: 7,
      );
      expect('${run().meals}', '${run().meals}');
    });

    test('without a formula for the meal, plans are as before', () {
      final recipes = [...sandwiches, ...sides, noodles];
      for (var seed = 0; seed < 10; seed++) {
        PlanResult run(List<MealFormula> f) => plan(
          recipes,
          f,
          settings: settingsFor(lunch),
          period: week,
          seed: seed,
        );
        final plain = '${run(const []).meals}';
        expect('${run([chickenDinner]).meals}', plain);
        expect('${run([sandwichLunch.copyWith(meals: {})]).meals}', plain);
      }
    });

    test('keeps the meal\'s drink, and leaves its number of sides to the '
        'formula', () {
      final r = plan(
        [...sandwiches, ...sides, food('milk', drink: true)],
        [sandwichLunch],
        settings: settingsFor(
          lunch,
          from: MainFrom.formulas,
          rule: const MealRule(dishes: Dishes(sides: 1)),
        ),
      );
      expect(r.meals, hasLength(5));
      expect(r.meals.last.recipeId, 'milk');
      expect(r.meals.last.formulaId, isNull);
    });

    test('a drink that is a part of it is the meal\'s drink', () {
      final r = plan(
        [turkey, food('milk', drink: true), food('juice', drink: true)],
        [
          const MealFormula(
            id: 'f',
            name: 'f',
            meals: lunch,
            parts: [
              FormulaPart(tagIds: ['sandwich']),
              FormulaPart(recipeIds: ['milk']),
            ],
          ),
        ],
      );
      expect(ids(r.meals), ['turkey', 'milk']);
      expect(r.meals.last.course, DishCourse.drink);
    });
  });

  group('mixed in with recipes', () {
    int formulasIn(
      List<PlannerRecipe> recipes, {
      int runs = 600,
      PlanPeriod? period,
    }) {
      var n = 0;
      for (var seed = 0; seed < runs; seed++) {
        final r = plan(
          recipes,
          [sandwichLunch],
          settings: settingsFor(lunch),
          period: period,
          seed: seed,
        );
        n += r.meals
            .where((m) => m.position == 0 && m.formulaId != null)
            .length;
      }
      return n;
    }

    test('it is as likely as one of the recipes', () {
      // Three other lunches, and the sandwiches kept off plans: 1 in 4.
      final n = formulasIn([
        for (final s in sandwiches)
          recipe(s.id, tags: {'sandwich'}, autoPlan: false),
        ...sides,
        noodles,
        recipe('salad'),
        recipe('wrap'),
      ]);
      expect(n / 600, closeTo(0.25, 0.06));
    });

    test('planned often, it gives way to recipes', () {
      final many = [
        ...sides,
        for (final s in sandwiches)
          recipe(s.id, tags: {'sandwich'}, autoPlan: false),
        for (var i = 0; i < 14; i++) recipe('r$i'),
      ];
      // 7 days of 1 in 15 at most, however many days.
      expect(formulasIn(many, runs: 200, period: week) / 1400, lessThan(0.1));
    });

    test('it comes before a repeat or an empty meal', () {
      final r = plan(
        [
          noodles,
          for (final s in sandwiches)
            recipe(s.id, tags: {'sandwich'}, autoPlan: false),
          ...sides,
        ],
        [sandwichLunch],
        settings: settingsFor(lunch),
        period: PlanPeriod(mon, mon.add(3)),
      );
      expect(r.warnings, isEmpty);
      expect(
        r.meals.where((m) => m.position == 0 && m.formulaId != null).length,
        greaterThanOrEqualTo(3),
      );
    });

    test('one that can\'t be filled never comes up', () {
      for (var seed = 0; seed < 50; seed++) {
        final r = plan(
          [...sandwiches, noodles, ...sides.take(2)],
          [sandwichLunch],
          settings: settingsFor(lunch),
          seed: seed,
        );
        expect(r.meals.first.formulaId, isNull);
        expect(r.warnings, isEmpty);
      }
    });

    test('two parts that need the same dish can\'t be filled, nor can two '
        'versions of a dish fill a part', () {
      MealFormula of(List<FormulaPart> parts) =>
          MealFormula(id: 'f', name: 'f', meals: lunch, parts: parts);
      PlannerRecipe version(String id, int order) => PlannerRecipe(
        id: id,
        title: 'Slaw',
        dishId: 'slaw',
        versionOrder: order,
        isSide: true,
        sideOnly: true,
        tagIds: const {'slaw'},
      );
      final recipes = [...sandwiches, noodles, sides.first];
      const sandwich = FormulaPart(tagIds: ['sandwich']);
      const any = FormulaPart(anySide: true);
      bool comesUp(List<PlannerRecipe> recipes, List<FormulaPart> parts) => [
        for (var seed = 0; seed < 40; seed++)
          plan(
            recipes,
            [of(parts)],
            settings: settingsFor(lunch),
            seed: seed,
          ).meals.first.formulaId,
      ].any((id) => id != null);

      expect(comesUp(recipes, [sandwich, any]), isTrue);
      expect(comesUp(recipes, [sandwich, any, any]), isFalse);
      expect(comesUp([...recipes, sides[1]], [sandwich, any, any]), isTrue);
      expect(
        comesUp(
          [...recipes, version('a', 0), version('b', 1)],
          [
            sandwich,
            const FormulaPart(count: 2, tagIds: ['slaw']),
          ],
        ),
        isFalse,
      );
    });

    test('not with "Simple foods", nor where Must include has a recipe', () {
      for (var seed = 0; seed < 30; seed++) {
        final items = plan(
          [...sandwiches, ...sides],
          [sandwichLunch],
          settings: settingsFor(lunch, from: MainFrom.items),
          seed: seed,
        );
        expect(items.meals.every((m) => m.formulaId == null), isTrue);
        final must = plan(
          [...sandwiches, ...sides, noodles],
          [sandwichLunch],
          settings: settingsFor(
            lunch,
            from: MainFrom.formulas,
            includes: {'noodles'},
          ),
          seed: seed,
        );
        expect(ids(must.meals), ['noodles']);
      }
    });
  });

  group('only formulas', () {
    test('too few choices: the meal is short, and says so', () {
      final r = plan([...sandwiches, ...sides.take(2)], [sandwichLunch]);
      expect(r.meals, hasLength(3));
      expect(r.warnings, [
        'Not enough to pick from for Sandwich lunch: lunch on Mon 21 Dec is '
            '1 dish short.',
      ]);
    });

    test('no formula at all: nothing planned, and it says so', () {
      final r = plan(
        [...sandwiches, noodles, food('milk', drink: true)],
        [chickenDinner],
      );
      expect(r.meals, isEmpty);
      expect(r.warnings, ['No meal formula fits lunch on Mon 21 Dec.']);
    });

    test('a full one is picked before a short one', () {
      final other = sandwichLunch.copyWith(
        id: 'f0',
        name: 'Too much',
        parts: [
          sandwichLunch.parts.first,
          sandwichLunch.parts.last.copyWith(count: 6),
        ],
      );
      for (var seed = 0; seed < 20; seed++) {
        final r = plan(
          [...sandwiches, ...sides],
          [other, sandwichLunch],
          seed: seed,
        );
        expect(r.meals.first.formulaId, 'f1');
      }
    });

    test('a dish one part needs isn\'t taken by another', () {
      const f = MealFormula(
        id: 'f',
        name: 'f',
        meals: lunch,
        parts: [
          FormulaPart(tagIds: ['sandwich']),
          FormulaPart(count: 2, anySide: true),
          FormulaPart(recipeIds: ['chips']),
        ],
      );
      for (var seed = 0; seed < 30; seed++) {
        final r = plan([...sandwiches, ...sides], [f], seed: seed);
        expect(r.warnings, isEmpty);
        expect(ids(r.meals).last, 'chips');
        expect(ids(r.meals).toSet(), hasLength(4));
      }
    });

    test('dinner\'s leftovers don\'t take its place', () {
      final r = plan(
        [
          ...sandwiches,
          ...sides,
          for (var i = 0; i < 7; i++) recipe('dinner$i', meals: dinner),
        ],
        [sandwichLunch],
        period: week,
        settings: PlanSettings(
          meals: const {MealSlot.lunch, MealSlot.dinner},
          mealRules: const {
            MealSlot.lunch: MealRule(
              dishes: Dishes(mainFrom: MainFrom.formulas),
            ),
          },
        ),
      );
      final lunches = r.meals.where((m) => m.slot == MealSlot.lunch);
      expect(lunches.every((m) => m.formulaId == 'f1'), isTrue);
      expect(lunches.where((m) => m.position == 0), hasLength(7));
    });
  });

  group('the meal\'s limits', () {
    test('Leave out and the time limit go for every part', () {
      for (var seed = 0; seed < 20; seed++) {
        final r = plan(
          [
            recipe('slow', tags: {'sandwich'}, minutes: 60),
            recipe('quick', tags: {'sandwich'}, minutes: 5),
            ...sides,
          ],
          [sandwichLunch],
          settings: settingsFor(
            lunch,
            from: MainFrom.formulas,
            rule: const MealRule(
              maxMinutes: 15,
              leaveOut: LeaveOut(recipeIds: {'raisins'}),
            ),
          ),
          seed: seed,
        );
        expect(r.meals.first.recipeId, 'quick');
        expect(ids(r.meals), isNot(contains('raisins')));
      }
    });

    test('"Any side": sides, and simple foods marked for the meal', () {
      const part = FormulaPart(anySide: true);
      expect(part.takes(recipe('salad', side: true), MealSlot.lunch), isTrue);
      expect(part.takes(sides.first, MealSlot.lunch), isTrue);
      expect(part.takes(sides.first, MealSlot.dinner), isFalse);
      expect(part.takes(food('milk', drink: true), MealSlot.lunch), isFalse);
      expect(part.takes(noodles, MealSlot.lunch), isFalse);
      // Named, a simple food goes with any meal; restaurant food never.
      const named = FormulaPart(recipeIds: ['chips', 'burger']);
      expect(named.takes(sides.first, MealSlot.dinner), isTrue);
      expect(
        named.takes(recipe('burger', eatenOut: true), MealSlot.dinner),
        isFalse,
      );
    });

    test('leftovers: the dinner is cooked for the next lunch too', () {
      final r = plan(
        [
          recipe('stew', meals: dinner, fridgeDays: 3),
          recipe('rice', meals: dinner, tags: {'grain'}, fridgeDays: 3),
        ],
        [
          const MealFormula(
            id: 'f',
            name: 'f',
            meals: dinner,
            parts: [
              FormulaPart(recipeIds: ['stew']),
              FormulaPart(tagIds: ['grain']),
            ],
          ),
        ],
        period: PlanPeriod(mon, mon.add(1)),
        settings: const PlanSettings(
          meals: {MealSlot.lunch, MealSlot.dinner},
          leftovers: LeftoverRule.nextDayLunch,
          mealRules: {
            MealSlot.dinner: MealRule(
              dishes: Dishes(mainFrom: MainFrom.formulas),
            ),
          },
        ),
      );
      final cooked = r.meals.where(
        (m) => m.day == mon && m.slot == MealSlot.dinner,
      );
      expect([for (final m in cooked) m.servings], [2, 2]);
      final eaten = r.meals.where(
        (m) => m.day == mon.add(1) && m.slot == MealSlot.lunch,
      );
      expect(ids(eaten), ['stew', 'rice']);
      expect({for (final m in eaten) m.mode}, {MealMode.leftovers});
    });

    test('with targets, no sides are added to it', () {
      final r = plan(
        [
          recipe('turkey', tags: {'sandwich'}, kcal: 200),
          for (final s in sides) food(s.id, kcal: 50),
          recipe('salad', side: true, kcal: 300),
        ],
        [sandwichLunch],
        targets: const PlanTargets(kcal: 2500),
      );
      expect(r.meals, hasLength(4));
      expect(ids(r.meals), isNot(contains('salad')));
    });
  });

  group('the plan editor', () {
    PlanEditor editor({
      List<PlannerRecipe>? recipes,
      List<MealFormula> formulas = const [sandwichLunch],
      PlanSettings? settings,
      int seed = 1,
    }) => PlanEditor(
      settings: settings ?? settingsFor(lunch, from: MainFrom.formulas),
      period: oneDay,
      recipes: recipes ?? [...sandwiches, ...sides, noodles],
      formulas: formulas,
      seed: seed,
    );
    final key = (mon, MealSlot.lunch);

    test('a swap picks from the same part, and nothing else changes', () {
      for (var seed = 0; seed < 20; seed++) {
        final e = editor(seed: seed);
        final before = e.dishesAt(key);
        expect(e.suggestAnother(before.first.dish, seed), isTrue);
        final after = e.dishesAt(key);
        expect(after.first.recipeId, isNot(before.first.recipeId));
        expect({for (final s in sandwiches) s.id}, contains(ids(after).first));
        expect(ids(after).skip(1), ids(before).skip(1));

        // Only one side isn't in the meal yet.
        expect(e.suggestAnother(before[2].dish, seed), isTrue);
        final now = ids(e.dishesAt(key));
        expect(now.toSet(), hasLength(4));
        expect(now[2], isNot(before[2].recipeId));
        expect(e.dishesAt(key)[2].formulaPart, 1);
      }
    });

    test('a part with one choice has nothing to swap to', () {
      final e = editor(
        recipes: chickenDinnerFood,
        formulas: [chickenDinner],
        settings: settingsFor(dinner, from: MainFrom.formulas),
      );
      final chickenDish = (mon, MealSlot.dinner, 0);
      expect(e.suggestAnother(chickenDish, 3), isFalse);
      expect(e.dishAt(chickenDish)!.recipeId, 'chicken');
      // The mix still changes the rest of it.
      final before = ids(e.dishesAt((mon, MealSlot.dinner)));
      expect(e.mixAgain((mon, MealSlot.dinner), 3), isTrue);
      final after = ids(e.dishesAt((mon, MealSlot.dinner)));
      expect(after.first, 'chicken');
      for (var i = 1; i < 4; i++) {
        expect(after[i], isNot(before[i]));
      }
    });

    test('a removed meal gets a whole formula again', () {
      final e = editor();
      e.remove(key);
      expect(e.dishesAt(key), isEmpty);
      expect(e.suggestAnother((mon, MealSlot.lunch, 0), 5), isTrue);
      expect(e.isRemoved(key), isFalse);
      expect(e.dishesAt(key), hasLength(4));
      expect(e.formulaOf(e.draftAt(key))!.name, 'Sandwich lunch');
    });

    test('swapping an ordinary dish is as before with formulas around', () {
      for (var seed = 0; seed < 20; seed++) {
        final e = editor(
          recipes: [noodles, recipe('salad'), ...sides],
          formulas: const [],
          seed: seed,
        );
        final withFormulas = PlanEditor(
          settings: settingsFor(lunch),
          period: oneDay,
          recipes: [noodles, recipe('salad'), ...sides],
          formulas: [chickenDinner],
          seed: seed,
        );
        expect(e.dishesAt(key), isEmpty);
        final was = withFormulas.draftAt(key)!.recipeId;
        expect(
          withFormulas.suggestAnother((mon, MealSlot.lunch, 0), 1),
          isTrue,
        );
        expect(withFormulas.draftAt(key)!.recipeId, isNot(was));
      }
    });
  });

  group('saving', () {
    test('parts read back as written; bad text is no parts', () {
      final parts = [
        const FormulaPart(tagIds: ['sandwich']),
        const FormulaPart(count: 3, recipeIds: ['b', 'a'], anySide: true),
      ];
      expect(partsFromText(partsToText(parts)), parts);
      expect(partsFromText('nope'), isEmpty);
      expect(partsFromText('{"a": 1}'), isEmpty);
      expect(partsFromText('[{"count": 40}, 3]'), [
        const FormulaPart(count: FormulaPart.most),
      ]);
    });

    test('"Meal formulas" is kept in a preset', () {
      const d = Dishes(mainFrom: MainFrom.formulas);
      expect(Dishes.fromJson(d.toJson()), d);
    });

    test('a name from the parts', () {
      expect(formulaNameFrom(const []), 'Meal formula');
      expect(formulaNameFrom(['Any Sandwich']), 'Any Sandwich');
      expect(
        formulaNameFrom(['Any Sandwich', 'Any side', 'Milk']),
        'Any Sandwich and any side',
      );
    });
  });
}
