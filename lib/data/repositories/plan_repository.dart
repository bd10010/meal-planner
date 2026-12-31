import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../domain/leftovers/leftovers.dart';
import '../../domain/nutrition/estimate.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/planner/planner.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/storage/shelf_life.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import 'formula_repository.dart';
import 'leftover_repository.dart';
import 'pantry_repository.dart';
import 'recipe_models.dart';
import 'recipe_repository.dart' show versionLetters;
import 'settings_repository.dart';
import 'shopping_repository.dart';

/// A meal on the calendar with what's needed to show it.
class MealView {
  const MealView(
    this.meal, {
    this.recipe,
    this.variantName,
    this.cuisine,
    this.versionLetter,
  });

  final PlannedMeal meal;

  /// Null for a meal without a recipe.
  final Recipe? recipe;

  /// The way to cook it ("Air fryer"), if not the recipe's own.
  final String? variantName;

  /// The recipe's cuisine, for its placeholder's colour.
  final String? cuisine;

  /// Its recipe's letter among its dish's versions ("B"; D-230); null when
  /// it has none.
  final String? versionLetter;

  /// "Chili (B)" for a version (D-230), so two of the same name differ.
  String get title => switch (recipe?.title) {
    final t? when versionLetter != null => '$t ($versionLetter)',
    final t? => t,
    null => meal.title ?? meal.mode.label,
  };
}

/// Where a meal was before [PlanRepository.moveMeal] moved it, so Undo
/// ([PlanRepository.putBack]) can put it back.
class MealSpot {
  MealSpot.of(PlannedMeal m)
    : id = m.id,
      day = m.day,
      slot = m.slot,
      position = m.position,
      locked = m.locked;

  final String id;
  final Day day;
  final MealSlot slot;
  final int position;
  final bool locked;
}

/// Meal plans, the calendar's meals and plan presets (1c, D-032).
class PlanRepository {
  /// [now] is the app's clock (`clockProvider`): a meal's `createdAt` is
  /// the day it was put on the plan, which decides when its food is bought
  /// (D-050), so tests set it.
  PlanRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _pantry = PantryRepository(_db, now: now),
      _leftovers = LeftoverRepository(_db, now: now);

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Marking a meal Made takes its food off the pantry (D-065).
  final PantryRepository _pantry;

  /// ...and puts what nobody ate on the leftovers list (3a, D-350).
  final LeftoverRepository _leftovers;

  static const lastUsedName = 'Last used';

  // ---------------------------------------------------------------------
  // What the planner needs.

  /// The meal formulas plans mix in (D-415).
  Future<List<MealFormula>> mealFormulas() => FormulaRepository(_db).all();

  /// The library as the planner sees it: recipes that aren't deleted,
  /// with their tags, ingredient names and ways to cook.
  Future<List<PlannerRecipe>> plannerRecipes() async {
    // Your own: others' recipes on shared plans stay out (D-281).
    final recipes =
        await (_db.select(_db.recipes)..where(
              (r) => r.deletedAt.isNull() & r.ownerId.isInQuery(meQuery(_db)),
            ))
            .get();

    final tagRows = await (_db.select(_db.recipeTags).join([
      innerJoin(_db.tags, _db.tags.id.equalsExp(_db.recipeTags.tagId)),
    ])..where(_db.tags.deletedAt.isNull())).get();
    final tags = <String, List<Tag>>{};
    for (final row in tagRows) {
      tags
          .putIfAbsent(row.readTable(_db.recipeTags).recipeId, () => [])
          .add(row.readTable(_db.tags));
    }

    final ingredientRows =
        await (_db.select(_db.recipeIngredients).join([
              leftOuterJoin(
                _db.ingredients,
                _db.ingredients.id.equalsExp(
                  _db.recipeIngredients.ingredientId,
                ),
              ),
            ])..orderBy([
              OrderingTerm.asc(_db.recipeIngredients.recipeId),
              OrderingTerm.asc(_db.recipeIngredients.position),
            ]))
            .get();
    final ingredients = <String, Set<String>>{};
    final lines = <String, List<StorageLine>>{};
    final drafts = <String, List<IngredientDraft>>{};
    for (final row in ingredientRows) {
      final line = row.readTable(_db.recipeIngredients);
      drafts.putIfAbsent(line.recipeId, () => []).add(ingredientDraftOf(line));
      final name = row.readTableOrNull(_db.ingredients)?.name ?? line.name;
      ingredients
          .putIfAbsent(line.recipeId, () => {})
          .add(name.trim().toLowerCase());
      // As the recipe wrote it, like the shopping list (D-048).
      lines.putIfAbsent(line.recipeId, () => []).add((
        name: line.name,
        unit: line.unit,
        optional: line.optional,
      ));
    }

    // Times as the recipe page shows them (wayTotalMinutes), so a recipe
    // that gives only prep and cook still meets a day's time limit or not.
    // A variant's prep and cook are its own, else the recipe's (D-057).
    final byId = {for (final r in recipes) r.id: r};
    final variants = <String, List<PlannerVariant>>{};
    for (final v in await (_db.select(
      _db.recipeVariants,
    )..orderBy([(v) => OrderingTerm(expression: v.position)])).get()) {
      final r = byId[v.recipeId];
      if (r == null) continue;
      variants
          .putIfAbsent(v.recipeId, () => [])
          .add(
            PlannerVariant(
              id: v.id,
              name: v.name,
              totalMinutes: wayTotalMinutes(
                total: r.totalMinutes,
                prep: r.prepMinutes,
                cook: r.cookMinutes,
                variantTotal: v.totalMinutes,
                variantPrep: v.prepMinutes,
                variantCook: v.cookMinutes,
              ),
              prepMinutes: v.prepMinutes ?? r.prepMinutes,
              cookMinutes: v.cookMinutes ?? r.cookMinutes,
            ),
          );
    }

    // "Goes with" lists (D-115), without deleted recipes and tags.
    final sideRecipes = <String, Set<String>>{};
    final sideTags = <String, Set<String>>{};
    for (final s in await _db.select(_db.recipeSides).get()) {
      if (s.sideRecipeId case final id? when byId.containsKey(id)) {
        sideRecipes.putIfAbsent(s.recipeId, () => {}).add(id);
      } else if (s.sideTagId case final id?) {
        sideTags.putIfAbsent(s.recipeId, () => {}).add(id);
      }
    }
    final allLiveTags = {
      for (final t in await (_db.select(
        _db.tags,
      )..where((t) => t.deletedAt.isNull())).get())
        t.id,
    };

    // Single items (D-108): the meals each own ingredient is ticked for;
    // restaurant food (D-180) is a main at those meals instead.
    final ownRows = await (_db.select(
      _db.ownFoods,
    )..where((f) => f.deletedAt.isNull())).get();
    final itemMeals = {for (final f in ownRows) f.id: mealsFromText(f.meals)};
    final eatenOut = {
      for (final f in ownRows)
        if (f.bought == BoughtFrom.restaurant.name) f.id,
    };
    // Drinks (D-210): a meal's drink, never a side or an item of a meal.
    final drinks = {
      for (final f in ownRows)
        if (f.course == ItemCourse.drink.saved) f.id,
    };

    // Nutrition and cost per serving (D-109, D-140): the recipe's own,
    // else the estimate from its ingredients; null when neither knows.
    _Numbers perServing(Recipe r) {
      final e = estimateRecipe(drafts[r.id] ?? const [], r.servings);
      // Each number its own, else the estimate's, as the food log has them.
      double? pick(double? own, double estimated) =>
          own ?? (e.isEmpty ? null : estimated);
      return (
        kcal: pick(r.caloriesPerServing, e.kcal),
        protein: pick(r.proteinGramsPerServing, e.protein),
        fat: pick(r.fatGramsPerServing, e.fat),
        carbs: pick(r.carbsGramsPerServing, e.carbs),
        cents:
            r.costPerServingCents?.toDouble() ?? (e.cents > 0 ? e.cents : null),
      );
    }

    return [
      for (final r in recipes)
        if (r.ownFoodId == null || itemMeals.containsKey(r.ownFoodId))
          _plannerRecipe(
            r,
            tags: tags[r.id] ?? const [],
            ingredientNames: ingredients[r.id] ?? const {},
            variants: variants[r.id] ?? const [],
            perishables: perishablesOf(lines[r.id] ?? const []),
            goesWithRecipeIds: sideRecipes[r.id] ?? const {},
            goesWithTagIds: {
              for (final id in sideTags[r.id] ?? const <String>{})
                if (allLiveTags.contains(id)) id,
            },
            itemMeals: itemMeals[r.ownFoodId],
            eatenOut: eatenOut.contains(r.ownFoodId),
            drink: drinks.contains(r.ownFoodId),
            nutrition: perServing(r),
          ),
    ];
  }

  static PlannerRecipe _plannerRecipe(
    Recipe r, {
    required List<Tag> tags,
    required Set<String> ingredientNames,
    required List<PlannerVariant> variants,
    required List<Perishable> perishables,
    required Set<String> goesWithRecipeIds,
    required Set<String> goesWithTagIds,
    required Set<MealSlot>? itemMeals,
    required bool eatenOut,
    required bool drink,
    required _Numbers nutrition,
  }) {
    final courseNames = [
      for (final t in tags)
        if (t.kind == TagKind.course) t.name,
      // A drink item is a Drink, as a recipe tagged so (D-210).
      if (drink && r.ownFoodId != null && !eatenOut) 'Drink',
    ];
    // Restaurant food is a main, not an item (D-180).
    final isItem = r.ownFoodId != null && !eatenOut;
    return PlannerRecipe(
      id: r.id,
      title: r.title,
      servings: r.servings,
      totalMinutes: effectiveTotalMinutes(
        r.totalMinutes,
        r.prepMinutes,
        r.cookMinutes,
      ),
      prepMinutes: r.prepMinutes,
      cookMinutes: r.cookMinutes,
      effort: r.effort,
      // A single item's meals are its ticks (D-108).
      mealSlots: isItem || eatenOut
          ? itemMeals ?? const {}
          : {
              for (final t in tags)
                if (t.kind == TagKind.mealType) ?MealSlot.fromTagName(t.name),
            },
      sideOnly: isItem || isSideOnly(courseNames),
      courses: {for (final c in courseNames) c.trim().toLowerCase()},
      tagIds: {for (final t in tags) t.id},
      cuisineIds: {
        for (final t in tags)
          if (t.kind == TagKind.cuisine) t.id,
      },
      ingredientNames: ingredientNames,
      isFavorite: r.isFavorite,
      rating: r.rating,
      leadTimeMinutes: r.leadTimeMinutes,
      // Untagged would mean lunch or dinner ([fitsMeal]): restaurant food
      // ticked for no meal is never planned.
      autoPlan: r.autoPlan && !(eatenOut && (itemMeals ?? const {}).isEmpty),
      lastCooked: r.lastCookedAt == null
          ? null
          : Day.of(r.lastCookedAt!.toLocal()),
      variants: variants,
      perishables: perishables,
      // A single item is a side at the meals it's ticked for.
      isSide: (isItem && !drink) || isSideCourse(courseNames),
      sideCount: r.sideCount,
      onlyListedSides: r.onlyListedSides,
      goesWithRecipeIds: goesWithRecipeIds,
      goesWithTagIds: goesWithTagIds,
      fridgeDays: r.fridgeDays,
      isItem: isItem,
      eatenOut: eatenOut,
      kcal: nutrition.kcal,
      protein: nutrition.protein,
      fat: nutrition.fat,
      carbs: nutrition.carbs,
      cents: nutrition.cents,
      // Versions of one dish (D-230); not for single items.
      dishId: r.ownFoodId == null ? r.dishId : null,
      versionOrder: r.versionOrder,
    );
  }

  /// Each recipe's perishables (D-048), by recipe id, kept up to date: the
  /// calendar and the meal sheet say what to freeze from them.
  Stream<Map<String, List<Perishable>>> watchPerishables() {
    final i = _db.recipeIngredients;
    final q = _db.select(i)
      ..orderBy([
        (t) => OrderingTerm(expression: t.recipeId),
        (t) => OrderingTerm(expression: t.position),
      ]);
    return q.watch().map((rows) {
      final lines = <String, List<StorageLine>>{};
      for (final l in rows) {
        lines.putIfAbsent(l.recipeId, () => []).add((
          name: l.name,
          unit: l.unit,
          optional: l.optional,
        ));
      }
      return {
        for (final MapEntry(:key, :value) in lines.entries)
          key: perishablesOf(value),
      };
    });
  }

  /// Meals in [period] that a new plan keeps (D-032): locked ones, made or
  /// skipped ones, and ones added by hand. The rest were generated and are
  /// replaced.
  Future<List<KeptMeal>> keptMeals(PlanPeriod period) async => [
    for (final m in await _liveIn(period.start, period.end))
      if (_kept(m))
        KeptMeal(
          day: m.day,
          slot: m.slot,
          mode: m.mode,
          recipeId: m.recipeId,
          title: m.title,
          portion: m.portion,
        ),
  ];

  /// The food at home for a new plan of [period] (D-420): what's in the
  /// pantry your own meals use, less what the meals from today to the
  /// plan's end that it won't replace still take (the shared dishes you
  /// said you'd make that use the same pantry too), and the leftovers no
  /// other meal is planned to eat.
  Future<HomeFood> homeFood(PlanPeriod period) async {
    final today = Day.of(_now());
    final replaced = {
      for (final m in await _liveIn(period.start, period.end))
        if (!_kept(m)) m.id,
    };

    final picks = await _pantry.choices();
    var items = [
      for (final i in await _pantry.items())
        if (picks.own.has(i)) i,
    ];
    final shopping = ShoppingRepository(_db);
    if (items.isNotEmpty && !period.end.isBefore(today)) {
      items = withoutUses(items, [
        for (final s in await shopping.sources(PlanPeriod(today, period.end)))
          if (!replaced.contains(s.mealId) &&
              picks.forPlan(s.sharedPlanId) == picks.own)
            s,
      ]);
    }

    final recipes = <String, HomeRecipe>{};
    if (items.isNotEmpty) {
      final i = _db.recipeIngredients, r = _db.recipes;
      final rows =
          await (_db.select(i).join([
                  innerJoin(r, r.id.equalsExp(i.recipeId), useColumns: false),
                ])
                ..addColumns([r.servings])
                ..where(
                  r.deletedAt.isNull() & r.ownerId.isInQuery(meQuery(_db)),
                )
                ..orderBy([
                  OrderingTerm.asc(i.recipeId),
                  OrderingTerm.asc(i.position),
                ]))
              .get();
      for (final row in rows) {
        final line = row.readTable(i);
        recipes
            .putIfAbsent(
              line.recipeId,
              () => (servings: row.read(r.servings)!, lines: []),
            )
            .lines
            .add(ingredientDraftOf(line));
      }
    }

    // Only dishes from the calendar: a meal eating them points at the meal
    // they're from, which is how marking it Made takes them off the list.
    final dishes = [
      for (final d in await _leftovers.dishes())
        if (d.mealId != null && d.recipeId != null) d,
    ];
    final cooked = {
      for (final m in await (_db.select(
        _db.plannedMeals,
      )..where((m) => m.id.isIn([for (final d in dishes) d.mealId!]))).get())
        m.id: m,
    };
    final leftovers = [
      for (final d in dishes)
        if (cooked[d.mealId] case final meal? when meal.deletedAt == null)
          HomeLeftover(
            mealId: meal.id,
            recipeId: d.recipeId!,
            servings: d.plannedFor
                .where(
                  (p) => !p.day.isBefore(today) && !replaced.contains(p.mealId),
                )
                .fold(d.left, (left, p) => left - p.servings),
            cookedOn: meal.day,
            cookedFor: meal.slot,
            until: d.expiresOn,
            frozen: d.place == PantryPlace.freezer,
          ),
    ]..sort(HomeLeftover.byDate);

    final prefs = await shopping.prefs();
    return HomeFood.of(
      items: items,
      recipes: recipes,
      isStaple: (key) => prefs[key]?.staple ?? defaultStaples.contains(key),
      leftovers: leftovers,
    );
  }

  bool _kept(PlannedMeal m) =>
      m.sharedPlanId != null ||
      m.locked ||
      m.status != MealStatus.planned ||
      m.planId == null;

  /// (day, recipe id) of the meals in the [days] before [start], for the
  /// no-repeat window.
  Future<List<(Day, String)>> recentMeals(Day start, int days) async => [
    if (days > 0)
      for (final m in await _liveIn(start.add(-days), start.add(-1)))
        if (m.recipeId != null && m.status != MealStatus.skipped)
          (m.day, m.recipeId!),
  ];

  /// Your week's dishes (shared ones you're eating too), in day order.
  Future<List<PlannedMeal>> _liveIn(Day from, Day to) =>
      (_db.select(_db.plannedMeals)
            ..where(
              (m) =>
                  m.deletedAt.isNull() &
                  m.day.isBetweenValues(from.iso, to.iso) &
                  eatenByMe(_db),
            )
            ..orderBy([(m) => OrderingTerm(expression: m.day)]))
          .get();

  // ---------------------------------------------------------------------
  // Saving a plan.

  /// Saves a generated plan: the meals it would replace go (soft delete),
  /// [meals] are added, leftovers point at the meal they come from, days
  /// of [period] without a shopping period get one, and [settings] become
  /// the "Last used" preset. Meals at [locked] (the
  /// owner locked or picked them before saving) are saved locked, so
  /// planning the week again keeps them. Returns the plan's id.
  Future<String> savePlan({
    required PlanPeriod period,
    required Day shoppingDay,
    required PlanSettings settings,
    required int seed,
    String? presetId,
    required List<PlannedMealDraft> meals,
    Set<MealKey> locked = const {},
  }) => _db.transaction(() async {
    final now = _now();
    final replaced = [
      for (final m in await _liveIn(period.start, period.end))
        if (!_kept(m)) m.id,
    ];
    await _softDelete(replaced, now);

    // Every planned meal is on a shopping list: days no period covers get
    // periods of their own (D-040).
    final periods = [
      for (final r in await (_db.select(
        _db.shoppingPeriods,
      )..where((p) => p.deletedAt.isNull())).get())
        ShoppingPeriod(r.id, r.startDay, r.endDay),
    ];
    for (final gap in gapsIn(periods, period)) {
      await _db
          .into(_db.shoppingPeriods)
          .insert(
            ShoppingPeriodsCompanion.insert(
              startDay: gap.start,
              endDay: gap.end,
            ),
          );
      await ShoppingRepository(_db).takeOverShared(gap);
    }

    final json = jsonEncode(settings.toJson());
    final plan = await _db
        .into(_db.mealPlans)
        .insertReturning(
          MealPlansCompanion.insert(
            startDay: period.start,
            endDay: period.end,
            shoppingDay: shoppingDay,
            settings: json,
            seed: seed,
            presetId: Value(presetId),
          ),
        );

    // A dish's leftovers point at the dish in the same place of the meal
    // they come from (D-110).
    final ids = {for (final m in meals) m.dish: newId()};
    await _db.batch((b) {
      b.insertAll(_db.plannedMeals, [
        for (final m in meals)
          PlannedMealsCompanion.insert(
            id: Value(ids[m.dish]!),
            day: m.day,
            slot: m.slot,
            position: Value(m.position),
            mode: m.mode,
            recipeId: Value(m.recipeId),
            variantId: Value(m.variantId),
            servings: m.servings,
            people: m.people,
            portion: Value(m.portion),
            locked: Value(locked.contains(m.key)),
            leftoverOfId: Value(switch (m.leftoverOf) {
              (final day, final slot) => ids[(day, slot, m.position)],
              // What's at home already (D-420), or a cooked dish.
              null => m.madeMealId,
            }),
            planId: Value(plan.id),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
      ]);
    });

    // "Last used" is a preset: no rules for single dates, no Must include
    // (D-009, D-057).
    await _rememberSettings(jsonEncode(settings.forPreset.toJson()), now);
    if (presetId != null) {
      await (_db.update(_db.planPresets)..where((p) => p.id.equals(presetId)))
          .write(PlanPresetsCompanion(lastUsedAt: Value(now)));
    }
    return plan.id;
  });

  /// The plans that have a day in [from]…[to], for the calendar's
  /// shopping days.
  Stream<List<MealPlan>> watchPlans(Day from, Day to) =>
      (_db.select(_db.mealPlans)..where(
            (p) =>
                p.deletedAt.isNull() &
                p.startDay.isSmallerOrEqualValue(to.iso) &
                p.endDay.isBiggerOrEqualValue(from.iso),
          ))
          .watch();

  // ---------------------------------------------------------------------
  // The calendar.

  /// The meals of [from]…[to] in day, meal and position order: your own,
  /// and the shared dishes you're eating (Mine, D-280). Meals of a deleted
  /// recipe don't show (they come back if it's restored).
  Stream<List<MealView>> watchDays(Day from, Day to) => _watchViews(
    _db.plannedMeals.day.isBetweenValues(from.iso, to.iso) & eatenByMe(_db),
  ).map((views) => views..sort(_byTime));

  /// Every dish on the shared plan [planId] (Shared → List), eaten by you
  /// or not.
  Stream<List<MealView>> watchSharedDays(String planId) => _watchViews(
    _db.plannedMeals.sharedPlanId.equals(planId),
  ).map((views) => views..sort(_byTime));

  /// Every dish of [from]…[to] on the live shared plans you're in
  /// (Shared → Month).
  Stream<List<MealView>> watchShared(Day from, Day to) => _watchViews(
    _db.plannedMeals.day.isBetweenValues(from.iso, to.iso) &
        _db.plannedMeals.sharedPlanId.isInQuery(myPlansQuery(_db)),
  ).map((views) => views..sort(_byTime));

  /// One meal, for its sheet; null once it's deleted.
  Stream<MealView?> watchMeal(String id) => _watchViews(
    _db.plannedMeals.id.equals(id),
  ).map((views) => views.firstOrNull);

  Stream<List<MealView>> _watchViews(Expression<bool> which) {
    // The recipe's first cuisine, which tints its placeholder tile the
    // same as in the Library.
    final cuisine = subqueryExpression<String>(
      _db.selectOnly(_db.recipeTags).join([
          innerJoin(
            _db.tags,
            _db.tags.id.equalsExp(_db.recipeTags.tagId),
            useColumns: false,
          ),
        ])
        ..addColumns([_db.tags.name.min()])
        ..where(
          _db.recipeTags.recipeId.equalsExp(_db.plannedMeals.recipeId) &
              _db.tags.kind.equalsValue(TagKind.cuisine) &
              _db.tags.deletedAt.isNull(),
        ),
    );
    final q =
        _db.select(_db.plannedMeals).join([
            leftOuterJoin(
              _db.recipes,
              _db.recipes.id.equalsExp(_db.plannedMeals.recipeId),
            ),
            leftOuterJoin(
              _db.recipeVariants,
              _db.recipeVariants.id.equalsExp(_db.plannedMeals.variantId),
            ),
          ])
          ..addColumns([cuisine])
          ..where(
            _db.plannedMeals.deletedAt.isNull() &
                which &
                (_db.plannedMeals.recipeId.isNull() |
                    _db.recipes.deletedAt.isNull()),
          );
    return q.watch().asyncMap((rows) async {
      final letters = await versionLetters(_db, {
        for (final row in rows) ?row.readTableOrNull(_db.recipes)?.dishId,
      });
      return [
        for (final row in rows)
          MealView(
            row.readTable(_db.plannedMeals),
            recipe: row.readTableOrNull(_db.recipes),
            variantName: row.readTableOrNull(_db.recipeVariants)?.name,
            cuisine: row.read(cuisine),
            versionLetter: letters[row.readTableOrNull(_db.recipes)?.id],
          ),
      ];
    });
  }

  static int _byTime(MealView a, MealView b) {
    final x = a.meal, y = b.meal;
    final byDay = x.day.compareTo(y.day);
    if (byDay != 0) return byDay;
    final bySlot = x.slot.index - y.slot.index;
    return bySlot != 0 ? bySlot : x.position - y.position;
  }

  /// Adds a meal by hand ("Add to plan"), after the slot's other dishes.
  Future<String> addMeal({
    required Day day,
    required MealSlot slot,
    MealMode mode = MealMode.cook,
    String? recipeId,
    String? variantId,
    String? title,
    required int servings,
    required int people,
  }) async {
    final now = _now();
    final row = await _db
        .into(_db.plannedMeals)
        .insertReturning(
          PlannedMealsCompanion.insert(
            day: day,
            slot: slot,
            position: Value(await _nextPosition(day, slot)),
            mode: mode,
            recipeId: Value(recipeId),
            variantId: Value(variantId),
            title: Value(title),
            servings: servings,
            people: people,
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return row.id;
  }

  Future<int> _nextPosition(Day day, MealSlot slot) async {
    final max = _db.plannedMeals.position.max();
    final q = _db.selectOnly(_db.plannedMeals)
      ..addColumns([max])
      ..where(
        _db.plannedMeals.deletedAt.isNull() &
            _db.plannedMeals.day.equals(day.iso) &
            _db.plannedMeals.slot.equals(slot.name),
      );
    final top = (await q.getSingle()).read(max);
    return top == null ? 0 : top + 1;
  }

  /// Moves a meal to another day or meal. It's then locked: the owner put
  /// it there, so planning again keeps it. Its leftovers move by as many
  /// days (locked too), so they still come after it; those whose new day
  /// is in no shopping period stay where they are. Returns where every
  /// moved meal was, for Undo ([putBack]).
  Future<List<MealSpot>> moveMeal(
    String id,
    Day day,
    MealSlot slot,
  ) => _db.transaction(() async {
    final meal = await _meal(id);
    final spots = [MealSpot.of(meal)];
    // A shared dish stays on its plan's days (it moves for everyone).
    final plan = await _sharedPlanOf(meal);
    if (plan != null) day = _clamp(day, plan.startDay, plan.endDay);
    await _write(
      id,
      PlannedMealsCompanion(
        day: Value(day),
        slot: Value(slot),
        position: Value(await _nextPosition(day, slot)),
        locked: const Value(true),
      ),
    );
    final shift = day.difference(meal.day);
    if (shift == 0) return spots;
    final leftovers = await (_db.select(
      _db.plannedMeals,
    )..where((m) => m.leftoverOfId.equals(id) & m.deletedAt.isNull())).get();
    if (leftovers.isEmpty) return spots;
    final periods = await (_db.select(
      _db.shoppingPeriods,
    )..where((p) => p.deletedAt.isNull())).get();
    for (final l in leftovers) {
      final to = l.day.add(shift);
      if (plan != null &&
          l.sharedPlanId == plan.id &&
          _clamp(to, plan.startDay, plan.endDay) != to) {
        continue;
      }
      if (!periods.any(
        (p) => !to.isBefore(p.startDay) && !to.isAfter(p.endDay),
      )) {
        continue;
      }
      spots.add(MealSpot.of(l));
      await _write(
        l.id,
        PlannedMealsCompanion(
          day: Value(to),
          position: Value(await _nextPosition(to, l.slot)),
          locked: const Value(true),
        ),
      );
    }
    return spots;
  });

  /// Undoes [moveMeal].
  Future<void> putBack(List<MealSpot> spots) => _db.transaction(() async {
    for (final s in spots) {
      await _write(
        s.id,
        PlannedMealsCompanion(
          day: Value(s.day),
          slot: Value(s.slot),
          position: Value(s.position),
          locked: Value(s.locked),
        ),
      );
    }
  });

  /// Another recipe for a meal (and for its leftovers). Locked, as above.
  /// Leftovers given another recipe become a meal of their own, cooked for
  /// the people eating them, and the meal they came from is made for fewer.
  Future<void> changeRecipe(String id, String recipeId, {String? variantId}) =>
      _db.transaction(() async {
        final meal = await _meal(id);
        final change = PlannedMealsCompanion(
          recipeId: Value(recipeId),
          variantId: Value(variantId),
          title: const Value(null),
        );
        if (meal.mode == MealMode.leftovers) {
          await _shareServings(meal, -meal.people);
          await _write(
            id,
            change.copyWith(
              mode: const Value(MealMode.cook),
              servings: Value(meal.people),
              leftoverOfId: const Value(null),
              locked: const Value(true),
            ),
          );
          await _leftovers.mealChanged(id);
          if (meal.status == MealStatus.made) await _pantry.takeFor(id);
          return;
        }
        await _write(id, change.copyWith(locked: const Value(true)));
        await _leftovers.mealChanged(id);
        if (meal.status == MealStatus.made) {
          // It was this dish that was made: its food, not the other's.
          await _pantry.putBackFor(id);
          await _pantry.takeFor(id);
        }
        await (_db.update(_db.plannedMeals)
              ..where((m) => m.leftoverOfId.equals(id) & m.deletedAt.isNull()))
            .write(change.copyWith(updatedAt: Value(DateTime.now())));
      });

  /// Changes the servings of the meal [leftovers] come from by [by] (its
  /// extra servings were for them), never below the people it feeds. Not
  /// once that meal is made: what's cooked is cooked.
  Future<void> _shareServings(PlannedMeal leftovers, int by) async {
    final sourceId = leftovers.leftoverOfId;
    if (sourceId == null) return;
    final source = await (_db.select(
      _db.plannedMeals,
    )..where((m) => m.id.equals(sourceId))).getSingleOrNull();
    if (source == null ||
        source.deletedAt != null ||
        source.status == MealStatus.made) {
      return;
    }
    await _write(
      sourceId,
      PlannedMealsCompanion(
        servings: Value(max(source.people, source.servings + by)),
      ),
    );
  }

  Future<String> _meId() async => (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).id;

  Future<SharedPlanRow?> _sharedPlanOf(PlannedMeal meal) async =>
      meal.sharedPlanId == null
      ? null
      : await (_db.select(
          _db.sharedPlans,
        )..where((p) => p.id.equals(meal.sharedPlanId!))).getSingleOrNull();

  static Day _clamp(Day day, Day first, Day last) =>
      day.isBefore(first) ? first : (day.isAfter(last) ? last : day);

  Future<PlannedMeal> _meal(String id) =>
      (_db.select(_db.plannedMeals)..where((m) => m.id.equals(id))).getSingle();

  Future<void> setServings(String id, int servings, {int? people}) =>
      _db.transaction(() async {
        await _write(
          id,
          PlannedMealsCompanion(
            servings: Value(servings),
            people: people == null ? const Value.absent() : Value(people),
          ),
        );
        await _leftovers.mealChanged(id);
        await _pantry.takeAgainFor(id);
      });

  /// How much of a dish the owner eats, in servings ([portion], D-140,
  /// D-260). What's cooked follows it in whole servings: a cooked dish's
  /// servings change by as many as the owner's plate needs more or less
  /// (3 bananas: 3 on the shopping list), and leftovers change the
  /// servings of the meal they come from.
  Future<void> setPortion(String id, double portion) =>
      _db.transaction(() async {
        final meal = await _meal(id);
        if (meal.portion == portion) return;
        if (meal.sharedPlanId != null) {
          // Yours alone: what's cooked follows who's eating (D-281).
          await _write(id, PlannedMealsCompanion(portion: Value(portion)));
          return;
        }
        final by =
            wholeServings(eaters(meal.people, portion)) -
            wholeServings(eaters(meal.people, meal.portion));
        await _write(
          id,
          PlannedMealsCompanion(
            portion: Value(portion),
            servings: meal.mode == MealMode.cook
                ? Value(max(1, meal.servings + by))
                : meal.mode == MealMode.leftovers
                ? Value(wholeServings(eaters(meal.people, portion)))
                : const Value.absent(),
          ),
        );
        if (meal.mode == MealMode.leftovers && by != 0) {
          await _shareServings(meal, by);
        }
        await _leftovers.mealChanged(id);
        if (by != 0) await _pantry.takeAgainFor(id);
      });

  /// How many people eat a meal. Its servings change by as many, so a
  /// cooked meal still makes its leftovers.
  Future<void> setPeople(String id, int people) => _db.transaction(() async {
    final meal = await _meal(id);
    await setServings(
      id,
      max(1, meal.servings + people - meal.people),
      people: people,
    );
  });

  Future<void> setLocked(String id, bool locked) =>
      _write(id, PlannedMealsCompanion(locked: Value(locked)));

  Future<void> setNote(String id, String? note) => _write(
    id,
    PlannedMealsCompanion(
      note: Value(note == null || note.trim().isEmpty ? null : note.trim()),
    ),
  );

  /// Made, skipped or back to planned. Making a cooked meal counts as
  /// cooking its recipe (times cooked, last cooked) and takes its food off
  /// the pantry (D-065); undoing that takes the count back and puts the
  /// food back. The leftovers list follows ([LeftoverRepository]).
  Future<void> setStatus(String id, MealStatus status) =>
      _db.transaction(() async {
        final meal = await _meal(id);
        if (meal.status == status) return;
        await _write(id, PlannedMealsCompanion(status: Value(status)));
        await _leftovers.mealChanged(id, marked: true);
        final recipeId = meal.recipeId;
        if (meal.mode != MealMode.cook || recipeId == null) return;
        final made = status == MealStatus.made;
        if (!made && meal.status != MealStatus.made) return;
        if (made) {
          await _pantry.takeFor(id);
        } else {
          await _pantry.putBackFor(id);
        }
        final recipe = await (_db.select(
          _db.recipes,
        )..where((r) => r.id.equals(recipeId))).getSingleOrNull();
        if (recipe == null) return;
        final now = DateTime.now();
        await (_db.update(
          _db.recipes,
        )..where((r) => r.id.equals(recipeId))).write(
          RecipesCompanion(
            timesCooked: Value(
              made ? recipe.timesCooked + 1 : max(recipe.timesCooked - 1, 0),
            ),
            lastCookedAt: made ? Value(now) : const Value.absent(),
            updatedAt: Value(now),
          ),
        );
      });

  /// Eats from [dish] on the leftovers list (D-350): one tap's servings,
  /// or [all] of it. When today has a meal planned from it, that's the
  /// meal: it becomes Made, so it isn't taken off a second time. Returns
  /// what to give [undoEat].
  Future<EatenLeftover> eatLeftover(LeftoverDish dish, {bool all = false}) =>
      _db.transaction(() async {
        final today = Day.of(_now());
        final before = await _leftovers.row(dish.id);
        final meal = dish.mealToday(today);
        if (meal != null) await setStatus(meal.mealId, MealStatus.made);
        if (all) {
          await _leftovers.markGone(dish.id, LeftoverGone.eaten);
        } else if (meal == null) {
          await _leftovers.setLeft(
            dish.id,
            before.servingsLeft - dish.bite(today),
          );
        }
        return (before: before, mealId: meal?.mealId);
      });

  Future<void> undoEat(EatenLeftover eaten) => _db.transaction(() async {
    if (eaten.mealId case final id?) await setStatus(id, MealStatus.planned);
    await _leftovers.putBack(eaten.before);
  });

  /// The owner's "Count meals as made" (D-065): the meals from the day it
  /// was turned on up to yesterday that are still planned (any mode but
  /// skip) become made, through [setStatus], so their food comes off the
  /// pantry. Returns how many. Nothing while it's off.
  Future<int> markPastMealsMade() async {
    final since = await SettingsRepository(_db).autoMadeSinceDay();
    if (since == null) return 0;
    final yesterday = Day.of(_now()).add(-1);
    if (yesterday.isBefore(since)) return 0;
    final meals =
        await (_db.select(_db.plannedMeals)
              ..where(
                (m) =>
                    m.deletedAt.isNull() &
                    m.status.equalsValue(MealStatus.planned) &
                    m.mode.equalsValue(MealMode.skip).not() &
                    m.day.isBetweenValues(since.iso, yesterday.iso) &
                    // A shared dish is made by whoever cooks it.
                    m.sharedPlanId.isNull(),
              )
              ..orderBy([
                (m) => OrderingTerm.asc(m.day),
                (m) => OrderingTerm.asc(m.slot),
                (m) => OrderingTerm.asc(m.position),
              ]))
            .get();
    for (final m in meals) {
      await setStatus(m.id, MealStatus.made);
    }
    return meals.length;
  }

  /// Deletes a meal and the leftovers made from it. Returns every id
  /// deleted, for Undo ([restoreMeals]). Deleting leftovers alone makes
  /// the meal they came from for fewer.
  ///
  /// One dish deleted on its own was a mistake, so if it was made, the
  /// pantry gets its food back (D-455).
  Future<List<String>> deleteMeal(String id) => _db.transaction(() async {
    final ids = await deleteMeals([id]);
    if ((await _meal(id)).deletedAt != null) await _pantry.putBackFor(id);
    return ids;
  });

  /// [deleteMeal] for several meals at once (a selection, a period's
  /// days). Leftovers whose meal is deleted too don't change it. That's
  /// tidying up: what the made ones used stays off the pantry.
  Future<List<String>> deleteMeals(Iterable<String> ids) =>
      _db.transaction(() async {
        final all0 = await (_db.select(
          _db.plannedMeals,
        )..where((m) => m.id.isIn(ids) & m.deletedAt.isNull())).get();
        // On Mine, deleting a shared dish means you're not eating it
        // (PLAN_5c1); it stays on the plan for the others.
        final shared = [
          for (final m in all0)
            if (m.sharedPlanId != null) m.id,
        ];
        final me = await _meId();
        for (final id in shared) {
          await setEatingOf(_db, id, me, false);
        }
        final chosen = [
          for (final m in all0)
            if (m.sharedPlanId == null) m,
        ];
        if (chosen.isEmpty) return shared;
        final chosenIds = [for (final m in chosen) m.id];
        final leftovers =
            await (_db.select(_db.plannedMeals)..where(
                  (m) =>
                      m.leftoverOfId.isIn(chosenIds) &
                      m.id.isNotIn(chosenIds) &
                      m.deletedAt.isNull(),
                ))
                .get();
        final all = [...chosenIds, for (final m in leftovers) m.id];
        for (final m in chosen) {
          if (m.mode == MealMode.leftovers && !all.contains(m.leftoverOfId)) {
            await _shareServings(m, -m.people);
          }
        }
        await _softDelete(all, DateTime.now());
        return [...shared, ...all];
      });

  /// Undoes [deleteMeal]: leftovers that come back alone make the meal
  /// they come from for more again.
  Future<void> restoreMeals(List<String> ids) => _db.transaction(() async {
    // Shared dishes "deleted" on Mine: you're eating them again.
    final shared = await (_db.select(
      _db.plannedMeals,
    )..where((m) => m.id.isIn(ids) & m.sharedPlanId.isNotNull())).get();
    final me = await _meId();
    for (final m in shared) {
      await setEatingOf(_db, m.id, me, true);
    }
    ids = [
      for (final id in ids)
        if (!shared.any((m) => m.id == id)) id,
    ];
    final meals = await (_db.select(
      _db.plannedMeals,
    )..where((m) => m.id.isIn(ids) & m.deletedAt.isNotNull())).get();
    await (_db.update(_db.plannedMeals)..where((m) => m.id.isIn(ids))).write(
      PlannedMealsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
    for (final m in meals) {
      if (m.mode == MealMode.leftovers && !ids.contains(m.leftoverOfId)) {
        await _shareServings(m, m.people);
      }
      if (m.status == MealStatus.made) await _pantry.restoredFor(m.id);
    }
  });

  Future<void> _softDelete(List<String> ids, DateTime now) async {
    if (ids.isEmpty) return;
    await (_db.update(_db.plannedMeals)..where((m) => m.id.isIn(ids))).write(
      PlannedMealsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> _write(String id, PlannedMealsCompanion c) =>
      (_db.update(_db.plannedMeals)..where((m) => m.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );

  // ---------------------------------------------------------------------
  // Presets (D-009).

  /// Saved presets: the default first, then "Last used", then by name.
  Stream<List<PlanPreset>> watchPresets() =>
      (_db.select(_db.planPresets)..where((p) => p.deletedAt.isNull()))
          .watch()
          .map((all) => all..sort(presetOrder));

  /// [watchPresets]' order.
  static int presetOrder(PlanPreset a, PlanPreset b) {
    int rank(PlanPreset p) => p.isDefault ? 0 : (p.isLastUsed ? 1 : 2);
    final byRank = rank(a) - rank(b);
    return byRank != 0
        ? byRank
        : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  static PlanSettings settingsOf(PlanPreset p) {
    try {
      return PlanSettings.fromJson(
        jsonDecode(p.settings) as Map<String, Object?>,
      );
    } on Object {
      return const PlanSettings();
    }
  }

  /// The settings a new plan starts from: the default preset's, else the
  /// last used, else the app's defaults (D-030). A one-off query, not a
  /// stream's first value, which never came in widget tests (L-028).
  Future<PlanSettings> startingSettings() async => startingSettingsOf(
    await (_db.select(
      _db.planPresets,
    )..where((p) => p.deletedAt.isNull())).get(),
  );

  /// The same, from the presets as [watchPresets] gives them.
  static PlanSettings startingSettingsOf(List<PlanPreset> presets) {
    final first = ([...presets]..sort(presetOrder)).firstOrNull;
    return first == null ? const PlanSettings() : settingsOf(first);
  }

  /// Saves [settings] as a new preset. Null if another preset already has
  /// the name (any case).
  Future<PlanPreset?> addPreset(String name, PlanSettings settings) async {
    final clean = name.trim();
    if (clean.isEmpty || await _nameTaken(clean)) return null;
    return _db
        .into(_db.planPresets)
        .insertReturning(
          PlanPresetsCompanion.insert(
            name: clean,
            settings: jsonEncode(settings.forPreset.toJson()),
          ),
        );
  }

  Future<void> updatePreset(String id, PlanSettings settings) => _writePreset(
    id,
    PlanPresetsCompanion(
      settings: Value(jsonEncode(settings.forPreset.toJson())),
    ),
  );

  /// False if another preset already has the name (any case).
  Future<bool> renamePreset(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty || await _nameTaken(clean, exceptId: id)) return false;
    await _writePreset(
      id,
      PlanPresetsCompanion(name: Value(clean), isLastUsed: const Value(false)),
    );
    return true;
  }

  /// Makes [id] the default; null: no default.
  Future<void> setDefaultPreset(String? id) => _db.transaction(() async {
    await _db
        .update(_db.planPresets)
        .write(const PlanPresetsCompanion(isDefault: Value(false)));
    if (id != null) {
      await _writePreset(
        id,
        const PlanPresetsCompanion(isDefault: Value(true)),
      );
    }
  });

  Future<void> deletePreset(String id) => _writePreset(
    id,
    PlanPresetsCompanion(
      deletedAt: Value(DateTime.now()),
      isDefault: const Value(false),
    ),
  );

  Future<void> restorePreset(String id) =>
      _writePreset(id, const PlanPresetsCompanion(deletedAt: Value(null)));

  Future<bool> _nameTaken(String name, {String? exceptId}) async {
    final all = await (_db.select(
      _db.planPresets,
    )..where((p) => p.deletedAt.isNull())).get();
    return all.any(
      (p) => p.id != exceptId && p.name.toLowerCase() == name.toLowerCase(),
    );
  }

  /// Keeps [json] as the "Last used" preset (one row).
  Future<void> _rememberSettings(String json, DateTime now) async {
    final updated =
        await (_db.update(_db.planPresets)
              ..where((p) => p.isLastUsed.equals(true) & p.deletedAt.isNull()))
            .write(
              PlanPresetsCompanion(
                settings: Value(json),
                lastUsedAt: Value(now),
                updatedAt: Value(now),
              ),
            );
    if (updated == 0) {
      await _db
          .into(_db.planPresets)
          .insert(
            PlanPresetsCompanion.insert(
              name: lastUsedName,
              settings: json,
              isLastUsed: const Value(true),
              lastUsedAt: Value(now),
            ),
          );
    }
  }

  Future<void> _writePreset(String id, PlanPresetsCompanion c) =>
      (_db.update(_db.planPresets)..where((p) => p.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );
}

/// What [PlanRepository.eatLeftover] did: the dish as it was, and today's
/// meal it marked Made.
typedef EatenLeftover = ({LeftoverRow before, String? mealId});

/// A serving's nutrition and cost for the planner (D-140); null: not known.
typedef _Numbers = ({
  double? kcal,
  double? protein,
  double? fat,
  double? carbs,
  double? cents,
});
