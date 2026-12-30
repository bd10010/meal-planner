import 'dart:math';

import 'package:drift/drift.dart';

import '../../domain/leftovers/leftovers.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/aim.dart' show eaters;
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart' show defaultFridgeDays;
import '../db/database.dart';
import 'recipe_repository.dart' show versionLetters;

/// Cooked dishes that are left over (3a, D-350). They come from meals
/// marked Made (`PlanRepository` calls [mealChanged]) or by hand ([add]);
/// a leftovers meal marked Made takes its servings back off.
class LeftoverRepository {
  LeftoverRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  Day get _today => Day.of(_now());

  /// What's there now, each with the meals still planned from it.
  Stream<List<LeftoverDish>> watch() => _dishes().watch().map(_dishesOf);

  Future<List<LeftoverDish>> dishes() async => _dishesOf(await _dishes().get());

  JoinedSelectStatement<HasResultSet, dynamic> _dishes() {
    final d = _db.leftovers, m = _db.plannedMeals;
    return _db.select(d).join([
        leftOuterJoin(
          m,
          m.leftoverOfId.equalsExp(d.mealId) &
              m.deletedAt.isNull() &
              m.mode.equalsValue(MealMode.leftovers) &
              m.status.equalsValue(MealStatus.planned),
        ),
      ])
      ..where(d.deletedAt.isNull() & d.goneAt.isNull())
      ..orderBy([
        OrderingTerm.asc(d.createdAt),
        OrderingTerm.asc(d.rowId),
        OrderingTerm.asc(m.day),
      ]);
  }

  List<LeftoverDish> _dishesOf(List<TypedResult> rows) {
    final d = _db.leftovers, m = _db.plannedMeals;
    final dishes = <String, LeftoverRow>{};
    final planned = <String, List<PlannedLeftover>>{};
    for (final r in rows) {
      final row = r.readTable(d);
      dishes[row.id] = row;
      if (r.readTableOrNull(m) case final meal?) {
        planned.putIfAbsent(row.id, () => []).add((
          mealId: meal.id,
          day: meal.day,
          slot: meal.slot,
          servings: _eaten(meal),
        ));
      }
    }
    return [
      for (final row in dishes.values)
        LeftoverDish(
          id: row.id,
          title: row.title,
          recipeId: row.recipeId,
          mealId: row.mealId,
          left: row.servingsLeft,
          madeOn: row.madeOn,
          place: row.place,
          expiresOn: row.expiresOn,
          plannedFor: (planned[row.id] ?? [])
            ..sort((a, b) {
              final c = a.day.compareTo(b.day);
              return c != 0 ? c : a.slot.index - b.slot.index;
            }),
        ),
    ];
  }

  /// The servings left of the cooked meal [mealId], for its sheet: 0 when
  /// nothing is; null when it leaves no dish of yours (not made, a single
  /// item, or someone else is making it).
  Stream<double?> watchLeftOf(String mealId) {
    final d = _db.leftovers, m = _db.plannedMeals;
    return (_db.select(m).join([
      leftOuterJoin(d, d.mealId.equalsExp(m.id)),
    ])..where(m.id.equals(mealId))).watch().asyncMap((rows) async {
      if (rows.isEmpty) return null;
      final meal = rows.first.readTable(m);
      if (await _leaves(meal) == null) return null;
      final row = rows.first.readTableOrNull(d);
      return row == null || row.deletedAt != null || row.goneAt != null
          ? 0
          : row.servingsLeft;
    });
  }

  /// One dish as stored, for Undo ([putBack]).
  Future<LeftoverRow> row(String id) =>
      (_db.select(_db.leftovers)..where((l) => l.id.equals(id))).getSingle();

  // ---------------------------------------------------------------------
  // Adding and changing.

  /// Adds a dish by hand ("Mom's lasagna", 2 servings). Null for a blank
  /// name.
  Future<String?> add(
    String title, {
    double servings = 1,
    PantryPlace place = PantryPlace.fridge,
  }) async {
    final name = title.trim();
    if (name.isEmpty) return null;
    return _insert(
      title: name,
      left: servings,
      madeOn: _today,
      place: place,
      keeps: defaultFridgeDays,
    );
  }

  Future<String> _insert({
    required String title,
    required double left,
    required Day madeOn,
    PantryPlace place = PantryPlace.fridge,
    required int keeps,
    String? recipeId,
    String? mealId,
    double counted = 0,
  }) async {
    final id = newId();
    final now = _now();
    await _db
        .into(_db.leftovers)
        .insert(
          LeftoversCompanion.insert(
            id: Value(id),
            createdAt: Value(now),
            updatedAt: Value(now),
            title: title,
            recipeId: Value(recipeId),
            mealId: Value(mealId),
            counted: Value(counted),
            servingsLeft: left,
            madeOn: madeOn,
            place: place,
            expiresOn: Value(leftoverKeepsUntil(place, madeOn, keeps)),
          ),
        );
    return id;
  }

  /// How many servings are left; none: eaten up. More of a dish that was
  /// gone brings it back.
  Future<void> setLeft(String id, double left) => _write(
    id,
    left < finishedBelow
        ? LeftoversCompanion(
            servingsLeft: const Value(0),
            goneAt: Value(_now()),
            goneReason: const Value(LeftoverGone.eaten),
          )
        : LeftoversCompanion(
            servingsLeft: Value(left),
            goneAt: const Value(null),
            goneReason: const Value(null),
          ),
  );

  /// The same from the cooked meal's sheet, whose dish may not be there.
  Future<void> setLeftOf(String mealId, double left) => _db.transaction(
    () async {
      final dish = await _dishOf(mealId);
      if (dish != null) {
        await _write(dish.id, const LeftoversCompanion(deletedAt: Value(null)));
        return setLeft(dish.id, left);
      }
      if (left < finishedBelow) return;
      await _addFrom(await _meal(mealId), counted: 0, left: left);
    },
  );

  /// Into the freezer its date goes; out of it, it gets a fresh one from
  /// today, as in the pantry (D-065).
  Future<void> setPlace(String id, PantryPlace place) =>
      _db.transaction(() async {
        final r = await row(id);
        if (r.place == place) return;
        await _write(
          id,
          LeftoversCompanion(
            place: Value(place),
            expiresOn: Value(
              leftoverKeepsUntil(place, _today, await _keeps(r.recipeId)),
            ),
          ),
        );
      });

  Future<void> setExpiry(String id, Day? day) =>
      _write(id, LeftoversCompanion(expiresOn: Value(day)));

  /// All of it eaten or thrown out. [putBack] undoes it.
  Future<void> markGone(String id, LeftoverGone reason) => _write(
    id,
    LeftoversCompanion(goneAt: Value(_now()), goneReason: Value(reason)),
  );

  /// Added by mistake.
  Future<void> delete(String id) =>
      _write(id, LeftoversCompanion(deletedAt: Value(_now())));

  /// Puts the dish back as [before] had it (Undo).
  Future<void> putBack(LeftoverRow before) => _write(
    before.id,
    LeftoversCompanion(
      servingsLeft: Value(before.servingsLeft),
      place: Value(before.place),
      expiresOn: Value(before.expiresOn),
      goneAt: Value(before.goneAt),
      goneReason: Value(before.goneReason),
      deletedAt: Value(before.deletedAt),
    ),
  );

  Future<void> _write(String id, LeftoversCompanion c) => (_db.update(
    _db.leftovers,
  )..where((l) => l.id.equals(id))).write(c.copyWith(updatedAt: Value(_now())));

  // ---------------------------------------------------------------------
  // Meals.

  /// Brings the list in line with the meal [mealId] after a change to it:
  /// a cooked meal that's Made leaves its extra servings, one that isn't
  /// leaves nothing; a leftovers meal that's Made takes what it eats.
  /// [marked]: its status is what changed. Runs in the caller's
  /// transaction.
  Future<void> mealChanged(String mealId, {bool marked = false}) async {
    final meal = await _meal(mealId);
    await _putBackFor(mealId);
    if (meal.mode == MealMode.cook) {
      await _follow(meal, marked: marked);
    } else if (meal.mode == MealMode.leftovers &&
        meal.status == MealStatus.made) {
      await _takeFor(meal);
    }
  }

  Future<void> _follow(PlannedMeal meal, {required bool marked}) async {
    final leaves = await _leaves(meal);
    final dish = await _dishOf(meal.id);
    if (leaves == null) {
      if (dish != null && dish.deletedAt == null) await delete(dish.id);
      return;
    }
    if (dish == null) {
      if (leaves > 0) await _addFrom(meal, counted: leaves, left: leaves);
      return;
    }
    // Deleted from the list by hand: only marking it Made again brings it
    // back.
    if (dish.deletedAt != null && !marked) return;
    final was = dish.goneReason == LeftoverGone.eaten ? 0.0 : dish.servingsLeft;
    final change = leaves - dish.counted;
    await _write(
      dish.id,
      LeftoversCompanion(
        deletedAt: const Value(null),
        title: Value(await _titleOf(meal)),
        recipeId: Value(meal.recipeId),
        counted: Value(leaves),
      ),
    );
    if (change != 0 && dish.goneReason != LeftoverGone.thrownOut) {
      await setLeft(dish.id, max(0, was + change));
    }
  }

  /// The servings [meal] leaves in your kitchen; null when it isn't one
  /// that can: not made yet, a single item (what's left of a bag of chips
  /// is no dish), or a shared dish someone else makes.
  Future<double?> _leaves(PlannedMeal meal) async {
    if (meal.mode != MealMode.cook ||
        meal.status != MealStatus.made ||
        meal.deletedAt != null) {
      return null;
    }
    if (meal.sharedPlanId != null) {
      final me = await (_db.select(
        _db.profiles,
      )..where((p) => p.isMe.equals(true))).getSingle();
      if (meal.claimedBy != me.id) return null;
    }
    final ownFoodId = (await _recipe(meal.recipeId))?.ownFoodId;
    if (ownFoodId != null) {
      final food = await (_db.select(
        _db.ownFoods,
      )..where((f) => f.id.equals(ownFoodId))).getSingleOrNull();
      if (food?.bought != BoughtFrom.restaurant.name) return null;
    }
    return servingsLeftOver(cooked: meal.servings, eaten: _eaten(meal));
  }

  /// What [meal]'s people eat. Your portion of a shared dish is yours
  /// alone and changes nothing for the cook (D-281).
  static double _eaten(PlannedMeal meal) => meal.sharedPlanId != null
      ? meal.people.toDouble()
      : eaters(meal.people, meal.portion);

  Future<void> _addFrom(
    PlannedMeal meal, {
    required double counted,
    required double left,
  }) async {
    final today = _today;
    await _insert(
      title: await _titleOf(meal),
      left: left,
      // Marked ahead of its day: it's cooked now.
      madeOn: meal.day.isAfter(today) ? today : meal.day,
      keeps: await _keeps(meal.recipeId),
      recipeId: meal.recipeId,
      mealId: meal.id,
      counted: counted,
    );
    // Its leftovers may have been marked Made before it was.
    final eaten =
        await (_db.select(_db.plannedMeals)..where(
              (m) =>
                  m.leftoverOfId.equals(meal.id) &
                  m.deletedAt.isNull() &
                  m.mode.equalsValue(MealMode.leftovers) &
                  m.status.equalsValue(MealStatus.made),
            ))
            .get();
    for (final m in eaten) {
      await _takeFor(m);
    }
  }

  /// Takes what the leftovers meal [meal] eats off its dish, if it's there.
  Future<void> _takeFor(PlannedMeal meal) async {
    final source = meal.leftoverOfId;
    final dish = source == null ? null : await _dishOf(source);
    if (dish == null || dish.deletedAt != null || dish.goneAt != null) return;
    final taken = min(dish.servingsLeft, _eaten(meal));
    final left = dish.servingsLeft - taken;
    await setLeft(dish.id, left);
    await _db
        .into(_db.leftoverUses)
        .insert(
          LeftoverUsesCompanion.insert(
            mealId: meal.id,
            leftoverId: dish.id,
            taken: left < finishedBelow ? dish.servingsLeft : taken,
            finished: Value(left < finishedBelow),
          ),
        );
  }

  /// Puts back what [_takeFor] took for the meal, unless the dish was
  /// thrown out since.
  Future<void> _putBackFor(String mealId) async {
    final uses = await (_db.select(
      _db.leftoverUses,
    )..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())).get();
    if (uses.isEmpty) return;
    for (final u in uses) {
      final dish = await row(u.leftoverId);
      if (dish.goneReason == LeftoverGone.thrownOut) continue;
      await setLeft(dish.id, dish.servingsLeft + u.taken);
    }
    final now = _now();
    await (_db.update(
      _db.leftoverUses,
    )..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())).write(
      LeftoverUsesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<PlannedMeal> _meal(String id) =>
      (_db.select(_db.plannedMeals)..where((m) => m.id.equals(id))).getSingle();

  /// The dish [mealId] left, in any state: a meal has one at most.
  Future<LeftoverRow?> _dishOf(String mealId) => (_db.select(
    _db.leftovers,
  )..where((l) => l.mealId.equals(mealId))).getSingleOrNull();

  Future<Recipe?> _recipe(String? id) async => id == null
      ? null
      : await (_db.select(
          _db.recipes,
        )..where((r) => r.id.equals(id))).getSingleOrNull();

  /// The days a dish keeps in the fridge: its recipe's own, else the usual
  /// (D-048).
  Future<int> _keeps(String? recipeId) async =>
      (await _recipe(recipeId))?.fridgeDays ?? defaultFridgeDays;

  /// "Chili (B)", as the plan shows it (D-230).
  Future<String> _titleOf(PlannedMeal meal) async {
    final recipe = await _recipe(meal.recipeId);
    if (recipe == null) return meal.title ?? meal.slot.label;
    final letters = await versionLetters(_db, {?recipe.dishId});
    final letter = letters[recipe.id];
    return letter == null ? recipe.title : '${recipe.title} ($letter)';
  }
}
