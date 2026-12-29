import 'package:drift/drift.dart';

import '../../domain/log/day_log.dart';
import '../../domain/log/typed_food.dart';
import '../../domain/nutrition/estimate.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import 'pantry_repository.dart' show typedAmount;
import 'plan_repository.dart';
import 'recipe_models.dart';

/// The food log (3b, D-090): what was eaten each day. Planned meals come
/// from [PlanRepository]; this keeps the rows of `food_log`.
class FoodLogRepository {
  /// [now] is the app's clock (`clockProvider`), so tests set "today".
  FoodLogRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _plan = PlanRepository(_db, now: now);

  final AppDatabase _db;
  final DateTime Function() _now;
  final PlanRepository _plan;

  /// The planned meals of [from]…[to] with one serving's numbers as their
  /// recipes have them now. Updates when a meal or a recipe changes.
  Stream<List<PlanFood>> watchPlanFoods(Day from, Day to) =>
      _plan.watchDays(from, to).asyncMap(_planFoods);

  Future<List<PlanFood>> _planFoods(List<MealView> views) async {
    final numbers = await recipeNumbers({for (final v in views) ?v.recipe?.id});
    return [
      for (final v in views)
        PlanFood(
          mealId: v.meal.id,
          day: v.meal.day,
          slot: v.meal.slot,
          position: v.meal.position,
          title: v.title,
          recipeId: v.recipe?.id,
          mode: v.meal.mode,
          status: v.meal.status,
          perServing: numbers[v.recipe?.id]?.$1 ?? FoodNumbers.none,
          estimated: numbers[v.recipe?.id]?.$2 ?? false,
          portion: v.meal.portion,
        ),
    ];
  }

  /// One serving's numbers of each recipe in [ids]: its own where it has
  /// them (D-085), else the estimate from its ingredients (D-083); and
  /// whether any of them is the estimate. A recipe with nothing to count
  /// has no numbers.
  Future<Map<String, (FoodNumbers, bool)>> recipeNumbers(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return {};
    final recipes = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.isIn(ids))).get();
    final lines = <String, List<IngredientDraft>>{};
    final q = _db.select(_db.recipeIngredients)
      ..where((i) => i.recipeId.isIn(ids))
      ..orderBy([(i) => OrderingTerm.asc(i.position)]);
    for (final i in await q.get()) {
      lines.putIfAbsent(i.recipeId, () => []).add(ingredientDraftOf(i));
    }
    return {
      for (final r in recipes) r.id: _numbersOf(r, lines[r.id] ?? const []),
    };
  }

  static (FoodNumbers, bool) _numbersOf(Recipe r, List<IngredientDraft> lines) {
    final e = estimateRecipe(lines, r.servings);
    double? pick(double? own, double estimated) =>
        own ?? (e.isEmpty ? null : estimated);
    final own = [
      r.caloriesPerServing,
      r.proteinGramsPerServing,
      r.fatGramsPerServing,
      r.carbsGramsPerServing,
    ];
    final cents =
        r.costPerServingCents?.toDouble() ?? (e.cents > 0 ? e.cents : null);
    final numbers = FoodNumbers(
      kcal: pick(own[0], e.kcal),
      protein: pick(own[1], e.protein),
      fat: pick(own[2], e.fat),
      carbs: pick(own[3], e.carbs),
      cents: cents,
    );
    final estimated =
        !e.isEmpty && own.any((n) => n == null) ||
        r.costPerServingCents == null && cents != null;
    return (numbers, estimated);
  }

  /// The rows of [from]…[to], in the order they were added.
  Stream<List<LoggedFood>> watchLogged(Day from, Day to) =>
      (_db.select(_db.foodLog)
            ..where(
              (r) =>
                  r.deletedAt.isNull() &
                  r.day.isBetweenValues(from.iso, to.iso),
            )
            ..orderBy([
              (r) => OrderingTerm.asc(r.createdAt),
              (r) => OrderingTerm.asc(r.rowId),
            ]))
          .watch()
          .map((rows) => [for (final r in rows) loggedOf(r)]);

  static LoggedFood loggedOf(FoodLogRow r) => LoggedFood(
    id: r.id,
    day: r.day,
    slot: r.slot,
    mealId: r.mealId,
    recipeId: r.recipeId,
    name: r.name,
    servings: r.servings,
    perServing: FoodNumbers(
      kcal: r.kcal,
      protein: r.protein,
      fat: r.fat,
      carbs: r.carbs,
      cents: r.cents,
    ),
    estimated: r.estimated,
  );

  /// Keeps the numbers of every planned meal whose day is over and that
  /// has no row yet, as one serving (the plan is the log, D-090), so
  /// changing its recipe later doesn't change the past. Skipped meals,
  /// Skip meals and meals of a deleted recipe are left alone. Returns how
  /// many were kept.
  Future<int> keepPastMeals() async {
    final today = Day.of(_now());
    final kept = _db.selectOnly(_db.foodLog)
      ..addColumns([_db.foodLog.mealId])
      ..where(_db.foodLog.deletedAt.isNull() & _db.foodLog.mealId.isNotNull());
    final meals =
        await (_db.select(_db.plannedMeals)..where(
              (m) =>
                  m.deletedAt.isNull() &
                  m.day.isSmallerThanValue(today.iso) &
                  m.status.equalsValue(MealStatus.skipped).not() &
                  m.mode.equalsValue(MealMode.skip).not() &
                  m.id.isNotInQuery(kept) &
                  // Shared dishes count only if you ate them (D-280).
                  eatenByMe(_db),
            ))
            .get();
    if (meals.isEmpty) return 0;
    final numbers = await recipeNumbers({for (final m in meals) ?m.recipeId});
    final titles = {
      for (final r in await (_db.select(
        _db.recipes,
      )..where((r) => r.id.isIn(numbers.keys))).get())
        r.id: r,
    };
    var count = 0;
    await _db.transaction(() async {
      for (final m in meals) {
        final recipe = titles[m.recipeId];
        if (m.recipeId != null &&
            (recipe == null || recipe.deletedAt != null)) {
          continue;
        }
        final (n, estimated) = numbers[m.recipeId] ?? (FoodNumbers.none, false);
        await _insert(
          day: m.day,
          slot: m.slot,
          mealId: m.id,
          recipeId: m.recipeId,
          name: recipe?.title ?? m.title ?? m.mode.label,
          numbers: n,
          estimated: estimated,
        );
        count++;
      }
    });
    return count;
  }

  Future<String> _insert({
    required Day day,
    required MealSlot slot,
    String? mealId,
    String? recipeId,
    String? foodId,
    required String name,
    double servings = 1,
    FoodNumbers numbers = FoodNumbers.none,
    bool estimated = false,
  }) async {
    final id = newId();
    final now = DateTime.now();
    await _db
        .into(_db.foodLog)
        .insert(
          FoodLogCompanion.insert(
            id: Value(id),
            createdAt: Value(now),
            updatedAt: Value(now),
            day: day,
            slot: slot,
            mealId: Value(mealId),
            recipeId: Value(recipeId),
            foodId: Value(foodId),
            name: name,
            servings: Value(servings),
            kcal: Value(numbers.kcal),
            protein: Value(numbers.protein),
            fat: Value(numbers.fat),
            carbs: Value(numbers.carbs),
            cents: Value(numbers.cents),
            estimated: Value(estimated),
          ),
        );
    return id;
  }

  /// How much of a planned meal was eaten ("Ate half"). The first change
  /// keeps the meal's numbers as they are now. Returns the row's id.
  Future<String> setMealServings(LogEntry meal, Day day, double servings) =>
      _db.transaction(() async {
        if (meal.logId case final id?) {
          await _write(id, FoodLogCompanion(servings: Value(servings)));
          return id;
        }
        return _insert(
          day: day,
          slot: meal.slot,
          mealId: meal.mealId,
          recipeId: meal.recipeId,
          name: meal.title,
          servings: servings,
          numbers: meal.perServing,
          estimated: meal.estimated,
        );
      });

  /// The owner's own numbers for an entry: food off the plan, or a planned
  /// meal with no recipe ("Eat out"). Returns the row's id.
  Future<String> setNumbers(LogEntry entry, Day day, FoodNumbers numbers) =>
      _db.transaction(() async {
        final c = FoodLogCompanion(
          kcal: Value(numbers.kcal),
          protein: Value(numbers.protein),
          fat: Value(numbers.fat),
          carbs: Value(numbers.carbs),
          cents: Value(numbers.cents),
          estimated: const Value(false),
        );
        if (entry.logId case final id?) {
          await _write(id, c);
          return id;
        }
        final id = await _insert(
          day: day,
          slot: entry.slot,
          mealId: entry.mealId,
          recipeId: entry.recipeId,
          name: entry.title,
          servings: entry.servings,
        );
        await _write(id, c);
        return id;
      });

  /// A row's amount, for food off the plan.
  Future<void> setServings(String id, double servings) =>
      _write(id, FoodLogCompanion(servings: Value(servings)));

  /// Food off the plan: typed, or with the owner's own numbers.
  Future<String> addFood({
    required Day day,
    required MealSlot slot,
    required String name,
    double servings = 1,
    FoodNumbers numbers = FoodNumbers.none,
    bool estimated = false,
    String? foodId,
  }) => _insert(
    day: day,
    slot: slot,
    name: name,
    servings: servings,
    numbers: numbers,
    estimated: estimated,
    foodId: foodId,
  );

  /// A recipe eaten off the plan, with its numbers as they are now.
  Future<String> addRecipe({
    required Day day,
    required MealSlot slot,
    required String recipeId,
    double servings = 1,
  }) async {
    final recipe = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(recipeId))).getSingle();
    final (numbers, estimated) =
        (await recipeNumbers({recipeId}))[recipeId] ??
        (FoodNumbers.none, false);
    return _insert(
      day: day,
      slot: slot,
      recipeId: recipeId,
      name: recipe.title,
      servings: servings,
      numbers: numbers,
      estimated: estimated,
    );
  }

  /// Copies [entries] (another day's meal: "Same as yesterday") to [slot]
  /// of [day] as food off the plan, with their numbers. Returns the new
  /// rows' ids, for Undo ([deleteAll]).
  Future<List<String>> copy(List<LogEntry> entries, Day day, MealSlot slot) =>
      _db.transaction(() async {
        return [
          for (final e in entries)
            if (e.state != EntryState.skipped)
              await _insert(
                day: day,
                slot: slot,
                recipeId: e.recipeId,
                name: e.title,
                servings: e.servings,
                numbers: e.perServing,
                estimated: e.estimated,
              ),
        ];
      });

  /// Typed food ("an apple", "2 slices bread") weighed with the food
  /// table; null when it can't be.
  static TypedFood? readTyped(String text) =>
      readTypedFood(typedAmount(text.trim()));

  /// Food off the plan added before, newest first, one per name (any
  /// case), at most [limit].
  Future<List<LoggedFood>> recents({int limit = 30}) async {
    final rows =
        await (_db.select(_db.foodLog)
              ..where((r) => r.deletedAt.isNull() & r.mealId.isNull())
              ..orderBy([
                (r) => OrderingTerm.desc(r.createdAt),
                (r) => OrderingTerm.desc(r.rowId),
              ])
              ..limit(400))
            .get();
    final seen = <String>{};
    return [
      for (final r in rows)
        if (seen.add(r.name.trim().toLowerCase())) loggedOf(r),
    ].take(limit).toList();
  }

  Future<void> delete(String id) => deleteAll([id]);

  Future<void> deleteAll(List<String> ids) =>
      (_db.update(_db.foodLog)..where((r) => r.id.isIn(ids))).write(
        FoodLogCompanion(
          deletedAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<void> restore(String id) =>
      (_db.update(_db.foodLog)..where((r) => r.id.equals(id))).write(
        FoodLogCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<void> _write(String id, FoodLogCompanion c) =>
      (_db.update(_db.foodLog)..where((r) => r.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );
}
