import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';

late AppDatabase db;
late RecipeRepository recipes;
late PlanRepository plans;

/// Monday 21 to Sunday 27 December 2026; shopping on Sunday the 20th.
final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
final shopping = Day(2026, 12, 20);

Future<String> tagId(String name) async => (await (db.select(
  db.tags,
)..where((t) => t.name.equals(name))).getSingle()).id;

Future<String> recipe(
  String title, {
  String ingredients = '',
  Set<String> tagIds = const {},
  List<VariantDraft> variants = const [],
}) => recipes.saveRecipe(
  RecipeDraft(
    title: title,
    tagIds: tagIds,
    variants: variants,
    ingredients: ingredientDraftsFromText(ingredients, newId: newId),
  ),
);

/// Plans [week] from the library and saves it.
Future<PlanResult> planWeek({
  PlanSettings settings = const PlanSettings(),
  int seed = 1,
  String? presetId,
}) async {
  final result = generatePlan(
    settings: settings,
    period: week,
    recipes: await plans.plannerRecipes(),
    kept: await plans.keptMeals(week),
    recentMeals: await plans.recentMeals(week.start, settings.noRepeatDays),
    seed: seed,
  );
  await plans.savePlan(
    period: week,
    shoppingDay: shopping,
    settings: settings,
    seed: seed,
    presetId: presetId,
    meals: result.meals,
  );
  return result;
}

Future<List<MealView>> meals([Day? from, Day? to]) =>
    plans.watchDays(from ?? week.start, to ?? week.end).first;

List<String> lines(List<MealView> views) => [
  for (final v in views)
    '${v.meal.day.iso} ${v.meal.slot.name} ${v.meal.mode.name} '
        '${v.title} ×${v.meal.servings}',
];

void main() {
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    recipes = RecipeRepository(db);
    plans = PlanRepository(db);
  });
  tearDown(() => db.close());

  test('the planner sees recipes with their meal tags, cuisines, '
      'ingredients, ways to cook and whether they are only a side; deleted '
      'recipes not at all', () async {
    final dinner = await tagId('Dinner');
    final italian = await tagId('Italian');
    final id = await recipe(
      'Lasagna',
      ingredients: '2 cups flour\n1 lb Cremini mushrooms, sliced',
      tagIds: {dinner, italian, await tagId('Main')},
      variants: [
        VariantDraft(id: newId(), name: 'Oven', totalMinutes: 90),
        VariantDraft(id: newId(), name: 'Slow cooker', totalMinutes: 300),
      ],
    );
    final potatoes = await recipe(
      'Roast potatoes',
      tagIds: {dinner, await tagId('Side')},
    );
    await recipes.delete(await recipe('Gone'));

    final seen = {for (final r in await plans.plannerRecipes()) r.id: r};
    expect(seen.keys, unorderedEquals([id, potatoes]));
    final r = seen[id]!;
    expect(r.mealSlots, {MealSlot.dinner});
    expect(r.cuisineIds, {italian});
    expect(r.tagIds, contains(italian));
    expect(r.ingredientNames, contains('flour'));
    expect(r.ingredientNames.any((n) => n.contains('mushroom')), isTrue);
    expect(r.variants.map((v) => v.totalMinutes), [90, 300]);
    expect(r.sideOnly, isFalse);
    expect(seen[potatoes]!.sideOnly, isTrue);

    // The calendar knows the cuisine, to tint a meal's tile like the
    // Library does.
    await plans.addMeal(
      day: week.start,
      slot: MealSlot.dinner,
      recipeId: id,
      servings: 1,
      people: 1,
    );
    expect((await meals()).single.cuisine, 'Italian');
  });

  test('the planner sees the times the recipe page shows: prep + cook when '
      'there is no total, and a variant\'s own times over the recipe\'s '
      '(L-054)', () async {
    final id = await recipes.saveRecipe(
      RecipeDraft(
        title: 'Chicken tikka masala',
        prepMinutes: 20,
        cookMinutes: 35,
        variants: [
          VariantDraft(id: newId(), name: 'Stovetop'),
          VariantDraft(id: newId(), name: 'Pressure cooker', cookMinutes: 10),
        ],
      ),
    );
    final r = (await plans.plannerRecipes()).singleWhere((r) => r.id == id);
    expect(r.totalMinutes, 55);
    expect(r.variants.map((v) => v.totalMinutes), [55, 30]);
    // Prep and cook too (D-057): a variant's own, else the recipe's.
    expect((r.prepMinutes, r.cookMinutes), (20, 35));
    expect(r.variants.map((v) => (v.prepMinutes, v.cookMinutes)), [
      (20, 35),
      (20, 10),
    ]);

    // A 30-minute day gets the quick way; a 15-minute day, nothing.
    final quick = (fits: true, variantId: r.variants[1].id);
    expect(wayToCook(r, const TimeLimits(total: 30)), quick);
    expect(wayToCook(r, const TimeLimits(total: 15)).fits, isFalse);
    // Cook up to 15 min: the pressure cooker; prep up to 15: nothing.
    expect(wayToCook(r, const TimeLimits(cook: 15)), quick);
    expect(wayToCook(r, const TimeLimits(prep: 15)).fits, isFalse);
  });

  test(
    'the planner sees what fresh food a recipe needs and how long its '
    'dish keeps; optional lines and the pantry don\'t count (D-048)',
    () async {
      final id = await recipes.saveRecipe(
        RecipeDraft(
          title: 'Chicken salad',
          fridgeDays: 2,
          ingredients: ingredientDraftsFromText(
            '1 lb boneless chicken thighs, cut into pieces\n'
            '1 cucumber, diced\n'
            '2 tbsp olive oil\n'
            '1 can chickpeas\n'
            '1/2 cup sour cream (optional)',
            newId: newId,
          ),
        ),
      );
      final plain = await recipe('Toast', ingredients: '2 slices bread');
      final seen = {for (final r in await plans.plannerRecipes()) r.id: r};
      const expected = [
        Perishable('chicken thighs', ShelfLife(1, freezes: true)),
        Perishable('cucumber', ShelfLife(4)),
      ];
      expect(seen[id]!.perishables, expected);
      expect(seen[id]!.leftoversKeep, 2);
      expect(seen[plain]!.leftoversKeep, defaultFridgeDays);

      final byRecipe = await plans.watchPerishables().first;
      expect(byRecipe[id], expected);
      expect(byRecipe[plain], [
        const Perishable('bread', ShelfLife(14, freezes: true)),
      ]);
    },
  );

  test('a saved plan is on the calendar, leftovers point at the meal they '
      'come from, the shopping day is kept, and the settings become '
      '"Last used"', () async {
    for (var i = 0; i < 6; i++) {
      await recipe('Recipe $i');
    }
    await planWeek();

    final views = await meals();
    expect(views.map((v) => '${v.meal.day.weekday} ${v.meal.mode.name}'), [
      '1 cook',
      '2 leftovers',
      '3 cook',
      '4 leftovers',
      '5 cook',
      '6 leftovers',
      '7 cook',
    ]);
    expect(views[1].meal.leftoverOfId, views[0].meal.id);
    expect(views[1].title, views[0].title);
    expect(views[0].meal.servings, 2);
    expect(views[0].meal.people, 1);

    final plan = (await plans.watchPlans(week.start, week.start).first).single;
    expect(plan.shoppingDay, shopping);
    expect(plan.startDay, week.start);

    final presets = await plans.watchPresets().first;
    expect(presets.single.name, PlanRepository.lastUsedName);
    expect(presets.single.isLastUsed, isTrue);
  });

  test('planning the week again replaces generated meals but keeps locked, '
      'made and hand-added ones', () async {
    final ids = [for (var i = 0; i < 12; i++) await recipe('Recipe $i')];
    const settings = PlanSettings(leftovers: LeftoverRule.off);
    await planWeek(settings: settings, seed: 1);
    var views = await meals();
    await plans.setLocked(views[0].meal.id, true);
    await plans.setStatus(views[1].meal.id, MealStatus.made);
    final added = await plans.addMeal(
      day: week.start.add(2),
      slot: MealSlot.dinner,
      recipeId: ids.last,
      servings: 1,
      people: 1,
    );
    final keptIds = {views[0].meal.id, views[1].meal.id, added};

    expect(
      (await plans.keptMeals(week)).map((k) => k.day.weekday),
      unorderedEquals([1, 2, 3]),
    );
    await planWeek(settings: settings, seed: 2);
    views = await meals();
    // Wednesday had a generated dinner and the added one; the generated
    // one went, and the new plan left Wednesday alone.
    expect(views, hasLength(7));
    expect(views.where((v) => keptIds.contains(v.meal.id)), hasLength(3));
    expect(await plans.watchPlans(week.start, week.end).first, hasLength(2));
    expect(await plans.watchPresets().first, hasLength(1));
  });

  test('recent meals: those in the window before the plan, not skipped '
      'ones', () async {
    final a = await recipe('A');
    final b = await recipe('B');
    for (final (day, id) in [(-1, a), (-3, b), (-9, a)]) {
      await plans.addMeal(
        day: week.start.add(day),
        slot: MealSlot.dinner,
        recipeId: id,
        servings: 1,
        people: 1,
      );
    }
    final skipped = await plans.addMeal(
      day: week.start.add(-2),
      slot: MealSlot.lunch,
      recipeId: b,
      servings: 1,
      people: 1,
    );
    await plans.setStatus(skipped, MealStatus.skipped);

    expect(await plans.recentMeals(week.start, 7), [
      (week.start.add(-3), b),
      (week.start.add(-1), a),
    ]);
    expect(await plans.recentMeals(week.start, 0), isEmpty);
  });

  test('hand edits: added meals go after the slot\'s others; moving or '
      'changing a meal locks it; a new recipe reaches its leftovers', () async {
    final a = await recipe('Chili');
    await planWeek(settings: const PlanSettings().onlyOn({1, 2}));
    final b = await recipe('Soup');
    var views = await meals();
    expect(
      lines(views),
      [
        '2026-12-21 dinner cook Chili ×2',
        '2026-12-22 dinner leftovers Chili ×1',
      ]..sort(),
    );
    final cooked = views.first.meal;
    expect(cooked.recipeId, a);

    await plans.changeRecipe(cooked.id, b);
    views = await meals();
    expect(views.map((v) => v.title), ['Soup', 'Soup']);
    expect(views.first.meal.locked, isTrue);

    await plans.addMeal(
      day: week.start,
      slot: MealSlot.dinner,
      mode: MealMode.eatOut,
      title: 'Pizza with friends',
      servings: 1,
      people: 3,
    );
    views = await meals(week.start, week.start);
    expect(views.map((v) => (v.title, v.meal.position)), [
      ('Soup', 0),
      ('Pizza with friends', 1),
    ]);

    await plans.moveMeal(views[1].meal.id, week.end, MealSlot.lunch);
    final moved = (await meals(week.end, week.end)).single.meal;
    expect((moved.slot, moved.locked, moved.people), (MealSlot.lunch, true, 3));
  });

  test(
    'deleting a cooked meal takes its leftovers too, and Undo brings '
    'both back; a deleted recipe\'s meals hide until it\'s restored',
    () async {
      final a = await recipe('Chili');
      await planWeek(settings: const PlanSettings().onlyOn({1, 2}));
      final cooked = (await meals()).first.meal;

      final gone = await plans.deleteMeal(cooked.id);
      expect(gone, hasLength(2));
      expect(await meals(), isEmpty);
      await plans.restoreMeals(gone);
      expect(await meals(), hasLength(2));

      await recipes.delete(a);
      expect(await meals(), isEmpty);
      await recipes.restore(a);
      expect(await meals(), hasLength(2));
    },
  );

  test('moving a cooked meal moves its leftovers by as many days, both '
      'locked, but only onto days in a shopping period; a move within the '
      'day leaves them; Undo puts everything back', () async {
    await recipe('Chili');
    await planWeek(settings: const PlanSettings().onlyOn({1, 2}));
    // Saving the plan made the period Mon 21 – Sun 27 for it.
    final periods = await db.select(db.shoppingPeriods).get();
    expect(periods.map((p) => (p.startDay, p.endDay)), [
      (week.start, week.end),
    ]);
    final [cooked, leftovers] = [for (final v in await meals()) v.meal];
    final before = [
      '2026-12-21 dinner cook Chili ×2',
      '2026-12-22 dinner leftovers Chili ×1',
    ];
    Future<List<bool>> locks() async => [
      for (final v in await meals()) v.meal.locked,
    ];
    expect(lines(await meals()), before);
    expect(await locks(), [false, false]);

    // Monday → Thursday: the leftovers go from Tuesday to Friday.
    var spots = await plans.moveMeal(
      cooked.id,
      week.start.add(3),
      MealSlot.dinner,
    );
    expect(spots.map((s) => s.id), [cooked.id, leftovers.id]);
    expect(lines(await meals()), [
      '2026-12-24 dinner cook Chili ×2',
      '2026-12-25 dinner leftovers Chili ×1',
    ]);
    expect(await locks(), [true, true]);
    await plans.putBack(spots);
    expect(lines(await meals()), before);
    expect(await locks(), [false, false]);

    // Monday → Sunday 27: the leftovers' Monday 28 is in no period, so
    // they stay on Tuesday (and aren't part of the Undo).
    spots = await plans.moveMeal(cooked.id, week.end, MealSlot.dinner);
    expect(spots.map((s) => s.id), [cooked.id]);
    expect(lines(await meals()), [
      '2026-12-22 dinner leftovers Chili ×1',
      '2026-12-27 dinner cook Chili ×2',
    ]);
    expect(await locks(), [false, true]);
    await plans.putBack(spots);
    expect(lines(await meals()), before);

    // Monday's dinner → Monday's lunch: same day, the leftovers stay.
    spots = await plans.moveMeal(cooked.id, week.start, MealSlot.lunch);
    expect(spots.map((s) => s.id), [cooked.id]);
    expect(lines(await meals()), [
      '2026-12-21 lunch cook Chili ×2',
      '2026-12-22 dinner leftovers Chili ×1',
    ]);
    await plans.putBack(spots);
    expect(lines(await meals()), before);
    expect(await locks(), [false, false]);
  });

  test('leftovers: given another recipe they become a meal of their own; '
      'deleted alone, the meal they came from is made for fewer, and Undo '
      'puts that back; people change the servings with them', () async {
    await recipe('Chili');
    await planWeek(settings: const PlanSettings().onlyOn({1, 2, 3, 4}));
    final soup = await recipe('Soup');
    Future<List<String>> now() async => lines(await meals());
    expect(await now(), [
      '2026-12-21 dinner cook Chili ×2',
      '2026-12-22 dinner leftovers Chili ×1',
      '2026-12-23 dinner cook Chili ×2',
      '2026-12-24 dinner leftovers Chili ×1',
    ]);
    var views = await meals();

    await plans.changeRecipe(views[1].meal.id, soup);
    expect((await now()).take(2), [
      '2026-12-21 dinner cook Chili ×1',
      '2026-12-22 dinner cook Soup ×1',
    ]);
    views = await meals();
    expect(views[1].meal.leftoverOfId, isNull);
    expect(views[1].meal.locked, isTrue);

    final gone = await plans.deleteMeal(views[3].meal.id);
    expect(gone, [views[3].meal.id]);
    expect((await now()).last, '2026-12-23 dinner cook Chili ×1');
    await plans.restoreMeals(gone);
    expect((await now()).skip(2), [
      '2026-12-23 dinner cook Chili ×2',
      '2026-12-24 dinner leftovers Chili ×1',
    ]);

    // Deleting the cooked meal with its leftovers, then Undo: unchanged.
    final both = await plans.deleteMeal(views[2].meal.id);
    expect(both, hasLength(2));
    await plans.restoreMeals(both);
    expect((await now()).skip(2).first, '2026-12-23 dinner cook Chili ×2');

    await plans.setPeople(views[2].meal.id, 3);
    final wednesday = (await meals())[2].meal;
    expect((wednesday.people, wednesday.servings), (3, 4));
    await plans.setPeople(views[2].meal.id, 1);
    expect((await meals())[2].meal.servings, 2);
  });

  test('how much the owner eats (D-260): the portion, and what is cooked '
      'follows it in whole servings, leftovers included', () async {
    final chips = await recipe('Chips');
    final id = await plans.addMeal(
      day: week.start,
      slot: MealSlot.lunch,
      recipeId: chips,
      servings: 1,
      people: 1,
    );
    Future<PlannedMeal> get(String id) =>
        (db.select(db.plannedMeals)..where((m) => m.id.equals(id))).getSingle();

    await plans.setPortion(id, 3);
    var m = await get(id);
    expect((m.portion, m.servings), (3.0, 3));
    await plans.setPortion(id, 0.5);
    m = await get(id);
    expect((m.portion, m.servings), (0.5, 1));

    // Two people, two servings more for leftovers: only the owner's plate
    // changes them.
    final stew = await plans.addMeal(
      day: week.start,
      slot: MealSlot.dinner,
      recipeId: chips,
      servings: 4,
      people: 2,
    );
    await plans.setPortion(stew, 1.5);
    expect((await get(stew)).servings, 5);
    await plans.setPortion(stew, 1);
    expect((await get(stew)).servings, 4);

    // Leftovers eaten bigger: the meal they come from cooks more.
    final later = await plans.addMeal(
      day: week.start.add(1),
      slot: MealSlot.lunch,
      recipeId: chips,
      servings: 1,
      people: 1,
    );
    await (db.update(db.plannedMeals)..where((m) => m.id.equals(later))).write(
      PlannedMealsCompanion(
        mode: const Value(MealMode.leftovers),
        leftoverOfId: Value(stew),
      ),
    );
    await plans.setPortion(later, 2);
    expect((await get(later)).servings, 2);
    expect((await get(stew)).servings, 5);
  });

  test('meals locked before saving are saved locked; kept meals carry '
      'their titles', () async {
    await recipe('Chili');
    final settings = const PlanSettings().onlyOn({1, 2, 3});
    final result = generatePlan(
      settings: settings,
      period: week,
      recipes: await plans.plannerRecipes(),
      seed: 1,
    );
    await plans.savePlan(
      period: week,
      shoppingDay: shopping,
      settings: settings,
      seed: 1,
      meals: result.meals,
      locked: {
        (week.start, MealSlot.dinner),
        (week.start.add(1), MealSlot.dinner),
      },
    );
    final views = await meals();
    expect(views.map((v) => v.meal.locked), [true, true, false]);

    await plans.addMeal(
      day: week.end,
      slot: MealSlot.dinner,
      mode: MealMode.eatOut,
      title: 'Pizza with friends',
      servings: 1,
      people: 2,
    );
    final kept = await plans.keptMeals(week);
    expect(kept.map((k) => k.title), [null, null, 'Pizza with friends']);
  });

  test('marking a cooked meal made counts as cooking the recipe; undoing it '
      'takes the count back; leftovers don\'t count', () async {
    final a = await recipe('Chili');
    await planWeek(settings: const PlanSettings().onlyOn({1, 2}));
    final [cooked, leftovers] = [for (final v in await meals()) v.meal];

    Future<Recipe> chili() =>
        (db.select(db.recipes)..where((r) => r.id.equals(a))).getSingle();

    await plans.setStatus(cooked.id, MealStatus.made);
    await plans.setStatus(cooked.id, MealStatus.made);
    await plans.setStatus(leftovers.id, MealStatus.made);
    expect((await chili()).timesCooked, 1);
    expect((await chili()).lastCookedAt, isNotNull);
    expect(
      (await plans.plannerRecipes()).single.lastCooked,
      Day.of(DateTime.now()),
    );

    await plans.setStatus(cooked.id, MealStatus.planned);
    expect((await chili()).timesCooked, 0);
    await plans.setStatus(cooked.id, MealStatus.skipped);
    expect((await chili()).timesCooked, 0);
  });

  test('presets: names are unique, one default, and a new plan starts from '
      'the default, else the last used, else the app\'s defaults', () async {
    expect(
      (await plans.startingSettings()).toJson(),
      const PlanSettings().toJson(),
    );

    await recipe('Chili');
    const lunches = PlanSettings(meals: {MealSlot.lunch, MealSlot.dinner});
    await planWeek(settings: lunches);
    expect((await plans.startingSettings()).meals, lunches.meals);

    final exam = await plans.addPreset(
      'Exam week',
      const PlanSettings(people: 2),
    );
    expect(exam, isNotNull);
    expect(await plans.addPreset(' exam WEEK ', const PlanSettings()), isNull);
    final school = (await plans.addPreset('School', const PlanSettings()))!;
    expect(await plans.renamePreset(school.id, 'Exam week'), isFalse);
    expect(await plans.renamePreset(school.id, 'School week'), isTrue);

    await plans.setDefaultPreset(school.id);
    await plans.setDefaultPreset(exam!.id);
    var presets = await plans.watchPresets().first;
    expect(presets.map((p) => p.name), [
      'Exam week',
      PlanRepository.lastUsedName,
      'School week',
    ]);
    expect(presets.where((p) => p.isDefault), hasLength(1));
    expect((await plans.startingSettings()).people, 2);

    await plans.updatePreset(exam.id, const PlanSettings(people: 3));
    expect((await plans.startingSettings()).people, 3);

    await plans.deletePreset(exam.id);
    expect((await plans.startingSettings()).meals, lunches.meals);
    await plans.restorePreset(exam.id);
    presets = await plans.watchPresets().first;
    expect(presets, hasLength(3));
    expect(presets.where((p) => p.isDefault), isEmpty);

    // A broken settings text falls back to the defaults.
    await (db.update(db.planPresets)..where((p) => p.id.equals(exam.id))).write(
      const PlanPresetsCompanion(settings: Value('{not json')),
    );
    final broken = (await plans.watchPresets().first).firstWhere(
      (p) => p.id == exam.id,
    );
    expect(
      PlanRepository.settingsOf(broken).toJson(),
      const PlanSettings().toJson(),
    );
  });

  test('Must include and single dates stay with the plan; "Last used" and '
      'presets keep the rest, the switch included (D-057)', () async {
    final chili = await recipe('Chili');
    await recipe('Soup');
    final settings = PlanSettings(
      maxMinutes: 30,
      maxEffort: Effort.easy,
      perDay: true,
      days: {2: DayRule.everyMeal(maxPrepMinutes: 10)},
      dates: {week.start: DayRule.everyMeal(maxMinutes: MealRule.anyTime)},
      includedRecipeIds: {chili},
    );
    await planWeek(settings: settings);

    final plan = (await db.select(db.mealPlans).get()).single;
    final saved = PlanSettings.fromJson(
      jsonDecode(plan.settings) as Map<String, Object?>,
    );
    expect(saved.includedRecipeIds, {chili});
    expect(saved.dates, settings.dates);

    final lastUsed = await plans.startingSettings();
    expect(lastUsed.includedRecipeIds, isEmpty);
    expect(lastUsed.dates, isEmpty);
    expect(lastUsed.days, settings.days);
    expect(lastUsed.perDay, isTrue);
    expect(lastUsed.limits, const TimeLimits(total: 30));
    expect(lastUsed.maxEffort, Effort.easy);

    final preset = (await plans.addPreset('Quick', settings))!;
    final kept = PlanRepository.settingsOf(preset);
    expect(kept.includedRecipeIds, isEmpty);
    expect(kept.toJson(), settings.forPreset.toJson());
  });

  test('the planner sees each recipe\'s sides (D-115)', () async {
    final side = await tagId('Side');
    final parm = await recipe('Chicken Parmesan');
    final bread = await recipe('Garlic bread', tagIds: {side});
    final gone = await recipe('Old side', tagIds: {side});
    final veggie = await TagRepository(db).addTag(TagKind.custom, 'Veggie');
    final oldTag = await TagRepository(db).addTag(TagKind.custom, 'Old');
    await recipes.setSides(
      parm,
      sideCount: 2,
      onlyListedSides: true,
      goesWith: [
        SideDraft.recipe(bread),
        SideDraft.recipe(gone),
        SideDraft.tag(veggie.id),
        SideDraft.tag(oldTag.id),
      ],
    );
    await recipes.delete(gone);
    await TagRepository(db).deleteTag(oldTag.id);
    final seen = {for (final r in await plans.plannerRecipes()) r.id: r};
    final p = seen[parm]!;
    expect(p.sideCount, 2);
    expect(p.onlyListedSides, isTrue);
    expect(p.goesWithRecipeIds, {bread});
    expect(p.goesWithTagIds, {veggie.id});
    expect(p.isSide, isFalse);
    expect(seen[bread]!.isSide, isTrue);
    expect(seen[bread]!.sideCount, 0);
  });

  test('portions (D-140): saved with each dish, kept meals carry theirs; '
      'the planner gets fat, carbs and cost per serving', () async {
    await recipes.saveRecipe(
      const RecipeDraft(
        title: 'Chili',
        servings: 4,
        costPerServingCents: 250,
        nutrition: ServingNutrition(kcal: 500, protein: 30, fat: 20, carbs: 45),
      ),
    );
    final planner = await plans.plannerRecipes();
    final chili = planner.single;
    expect(
      (chili.kcal, chili.protein, chili.fat, chili.carbs, chili.cents),
      (500.0, 30.0, 20.0, 45.0, 250.0),
    );
    const settings = PlanSettings(
      people: 2,
      leftovers: LeftoverRule.off,
      noRepeatDays: 0,
    );
    final period = PlanPeriod(week.start, week.start);
    final result = generatePlan(
      settings: settings,
      period: period,
      recipes: planner,
      seed: 1,
    );
    final meal = result.meals.single.copyWith(portion: 1.5, servings: 3);
    await plans.savePlan(
      period: period,
      shoppingDay: shopping,
      settings: settings,
      seed: 1,
      meals: [meal],
      locked: {meal.key},
    );
    final saved = (await meals(week.start, week.start)).single.meal;
    expect((saved.portion, saved.servings, saved.people), (1.5, 3, 2));
    expect((await plans.keptMeals(period)).single.portion, 1.5);
  });
}
