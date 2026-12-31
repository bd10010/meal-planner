import 'package:drift/drift.dart';

import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/shopping/shopping_key.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/shopping_trip.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import 'chosen_recipe_repository.dart';

/// The shopping list (1d, D-036): what the planned meals need, and what
/// the owner ticks, adds and chooses. Only the owner's actions are stored;
/// the list itself is worked out from the meals each time.
class ShoppingRepository {
  ShoppingRepository(this._db);

  final AppDatabase _db;

  /// The ingredient lines of every meal cooked in [period] (planned or
  /// made, not skipped), scaled to the meal's servings. Leftovers, eating
  /// out and the freezer add nothing; nor do deleted recipes.
  Stream<List<ShoppingSource>> watchSources(PlanPeriod period) => _sources(
    _db.plannedMeals.day.isBetweenValues(period.start.iso, period.end.iso),
  ).watch();

  /// The same, once: what a new plan finds taken already (D-420).
  Future<List<ShoppingSource>> sources(PlanPeriod period) => _sources(
    _db.plannedMeals.day.isBetweenValues(period.start.iso, period.end.iso),
  ).get();

  /// The same for the shared plan [planId]'s own list (D-283): the dishes
  /// you said you'd make, from [today] on, on days no period covers.
  Stream<List<ShoppingSource>> watchSharedSources(String planId, Day today) =>
      _sources(
        _db.plannedMeals.sharedPlanId.equals(planId) & _uncovered(today),
      ).watch();

  /// The shared plans with a list of their own (D-283), by first day.
  Stream<List<ShoppingTrip>> watchSharedTrips(Day today) {
    final m = _db.plannedMeals, p = _db.sharedPlans;
    final first = m.day.min(), last = m.day.max();
    final q = _onList([innerJoin(p, p.id.equalsExp(m.sharedPlanId))])
      ..where(_uncovered(today))
      ..addColumns([first, last])
      ..groupBy([p.id])
      ..orderBy([OrderingTerm.asc(first), OrderingTerm.asc(p.name)]);
    return q.watch().map(
      (rows) => [
        for (final row in rows)
          if (row.readTable(p) case final plan)
            ShoppingTrip.shared(
              sharedPlanId: plan.id,
              name: plan.name,
              range: PlanPeriod(
                Day.parse(row.read(first)!),
                Day.parse(row.read(last)!),
              ),
              end: plan.endDay,
              today: today,
            ),
      ],
    );
  }

  /// A meal from [today] on, on a day in no shopping period.
  Expression<bool> _uncovered(Day today) {
    final m = _db.plannedMeals, p = _db.shoppingPeriods;
    return m.day.isBiggerOrEqualValue(today.iso) &
        notExistsQuery(
          _db.select(p)..where(
            (p) =>
                p.deletedAt.isNull() &
                p.startDay.isSmallerOrEqual(m.day) &
                p.endDay.isBiggerOrEqual(m.day),
          ),
        );
  }

  Selectable<ShoppingSource> _sources(Expression<bool> which) {
    final m = _db.plannedMeals, r = _db.recipes, i = _db.recipeIngredients;
    final q = _onList(const [])
      ..where(which)
      ..orderBy([
        OrderingTerm.asc(m.day),
        OrderingTerm.asc(m.slot),
        OrderingTerm.asc(m.position),
        OrderingTerm.asc(i.position),
      ]);
    return q.map(
      (row) => sourceOf(row.readTable(m), row.readTable(r), row.readTable(i)),
    );
  }

  /// The ingredients of the meals whose food goes on your list.
  JoinedSelectStatement<HasResultSet, dynamic> _onList(List<Join> joins) {
    final m = _db.plannedMeals, r = _db.recipes, i = _db.recipeIngredients;
    return _db.select(m).join([
      innerJoin(r, r.id.equalsExp(m.recipeId)),
      innerJoin(i, i.recipeId.equalsExp(r.id)),
      ...joins,
    ])..where(
      m.deletedAt.isNull() &
          r.deletedAt.isNull() &
          m.mode.equalsValue(MealMode.cook) &
          m.status.equalsValue(MealStatus.skipped).not() &
          // A shared dish only once you've said you'll make it (D-280).
          onMyList(_db),
    );
  }

  /// One ingredient line of [meal], scaled to its servings (also what the
  /// pantry takes when it's made, D-065).
  static ShoppingSource sourceOf(
    PlannedMeal meal,
    Recipe recipe,
    RecipeIngredient ing,
  ) => ShoppingSource(
    mealId: meal.id,
    day: meal.day,
    slot: meal.slot,
    recipeTitle: recipe.title,
    name: ing.name,
    quantity: ing.quantity,
    quantityMax: ing.quantityMax,
    unit: ing.unit,
    factor: recipe.servings <= 0 ? 1 : meal.servings / recipe.servings,
    optional: ing.optional,
    addedOn: Day.of(meal.createdAt.toLocal()),
    made: meal.status == MealStatus.made,
    sharedPlanId: meal.sharedPlanId,
  );

  // ---------------------------------------------------------------------
  // Ticks and items added by hand.

  /// What the owner did on the list for the trip ending [tripEnd]: ticks,
  /// items added for it, and items added for earlier trips and never
  /// ticked (they carry over until bought).
  ///
  /// A shared plan's own list ([sharedPlanId], D-283) keeps its ticks
  /// apart ([_sharedTicks]): a period may end on the same day.
  Stream<List<ShoppingItem>> watchItems(Day tripEnd, {String? sharedPlanId}) {
    final prefix = _tickPrefix(sharedPlanId);
    final q = _db.select(_db.shoppingItems)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            (_ownRow(t, tripEnd, sharedPlanId) |
                (t.name.isNotNull() &
                    t.checkedAt.isNull() &
                    t.tripEnd.isSmallerThanValue(tripEnd.iso))),
      )
      ..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.rowId),
      ]);
    return q.watch().map(
      (rows) => [
        for (final t in rows)
          t.name == null
              ? t.copyWith(itemKey: t.itemKey.substring(prefix.length))
              : t,
      ],
    );
  }

  /// The day a shared plan's ticks are stored under, their keys starting
  /// with [_tickPrefix]: no period ever ends on it, so no period's list
  /// reads, moves or unticks them.
  static final _sharedTicks = Day(1970, 1, 1);

  static String _tickPrefix(String? sharedPlanId) =>
      sharedPlanId == null ? '' : 'plan:$sharedPlanId/';

  /// Where a list's ticks are: its trip's day and the start of their keys.
  static (Day, String) _ticksOf(Day tripEnd, String? sharedPlanId) => (
    sharedPlanId == null ? tripEnd : _sharedTicks,
    _tickPrefix(sharedPlanId),
  );

  /// A tick or a hand-added item of the list itself, not carried over.
  static Expression<bool> _ownRow(
    $ShoppingItemsTable t,
    Day tripEnd,
    String? sharedPlanId,
  ) {
    if (sharedPlanId == null) return t.tripEnd.equals(tripEnd.iso);
    final (day, prefix) = _ticksOf(tripEnd, sharedPlanId);
    return (t.name.isNotNull() & t.tripEnd.equals(tripEnd.iso)) |
        (t.name.isNull() &
            t.tripEnd.equals(day.iso) &
            t.itemKey.like('$prefix%'));
  }

  /// Ticks or unticks the item for [key]: for the planned meals that need
  /// it ([planned]), and for the recipes [chosen] (D-300), which keep what
  /// was bought for them themselves.
  Future<void> tick(
    Day tripEnd,
    String key,
    bool ticked, {
    String? sharedPlanId,
    bool planned = true,
    Set<String> chosen = const {},
  }) => _db.transaction(() async {
    if (planned) {
      await setTicked(tripEnd, key, ticked, sharedPlanId: sharedPlanId);
    }
    await ChosenRecipeRepository(_db).setBought(chosen, key, ticked);
  });

  /// Ticks or unticks the item for [key] from the planned meals.
  Future<void> setTicked(
    Day tripEnd,
    String key,
    bool ticked, {
    String? sharedPlanId,
  }) => _db.transaction(() async {
    final (day, prefix) = _ticksOf(tripEnd, sharedPlanId);
    final itemKey = '$prefix$key';
    final existing =
        await (_db.select(_db.shoppingItems)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.name.isNull() &
                  t.tripEnd.equals(day.iso) &
                  t.itemKey.equals(itemKey),
            ))
            .get();
    final at = Value(ticked ? DateTime.now() : null);
    if (existing.isEmpty) {
      if (!ticked) return;
      await _db
          .into(_db.shoppingItems)
          .insert(
            ShoppingItemsCompanion.insert(
              tripEnd: day,
              itemKey: itemKey,
              checkedAt: at,
            ),
          );
      return;
    }
    for (final e in existing) {
      await _updateItem(e.id, ShoppingItemsCompanion(checkedAt: at));
    }
  });

  /// Adds one line typed by the owner ("2 lemons") to the trip ending
  /// [tripEnd]. Returns its id, or null for a blank line.
  Future<String?> addItem(Day tripEnd, String text) async {
    final name = text.trim();
    if (name.isEmpty) return null;
    final id = newId();
    await _db
        .into(_db.shoppingItems)
        .insert(
          ShoppingItemsCompanion.insert(
            id: Value(id),
            tripEnd: tripEnd,
            itemKey: keyOfTyped(name),
            name: Value(name),
          ),
        );
    return id;
  }

  /// The shopping key of a line the owner typed: of the ingredient it
  /// names ("2 lemons" → "lemon"), else of the whole text.
  static String keyOfTyped(String text) {
    final line = parseIngredientLine(text);
    final name = line is IngredientLine ? line.name : text;
    final keys = shoppingKeys(name);
    return keys.isNotEmpty ? keys.first : text.trim().toLowerCase();
  }

  /// Ticks or unticks an item added by hand. With [tripEnd], it also moves
  /// to that trip: an item carried over from an earlier trip and ticked on
  /// a later one stays on that list, struck through, instead of vanishing.
  Future<void> setItemTicked(String id, bool ticked, {Day? tripEnd}) =>
      _updateItem(
        id,
        ShoppingItemsCompanion(
          checkedAt: Value(ticked ? DateTime.now() : null),
          tripEnd: tripEnd == null ? const Value.absent() : Value(tripEnd),
        ),
      );

  /// Soft delete; [restoreItem] undoes it.
  Future<void> deleteItem(String id) =>
      _updateItem(id, ShoppingItemsCompanion(deletedAt: Value(DateTime.now())));

  Future<void> restoreItem(String id) =>
      _updateItem(id, const ShoppingItemsCompanion(deletedAt: Value(null)));

  /// Unticks everything on the trip ending [tripEnd]; returns what was
  /// ticked and when, for Undo ([retick]).
  Future<Map<String, DateTime>> untickAll(
    Day tripEnd, {
    String? sharedPlanId,
  }) => _db.transaction(() async {
    final ticked =
        await (_db.select(_db.shoppingItems)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  _ownRow(t, tripEnd, sharedPlanId) &
                  t.checkedAt.isNotNull(),
            ))
            .get();
    for (final t in ticked) {
      await _updateItem(
        t.id,
        const ShoppingItemsCompanion(checkedAt: Value(null)),
      );
    }
    return {for (final t in ticked) t.id: t.checkedAt!};
  });

  /// Ticks the items again (Undo of [untickAll]), as of when they were:
  /// ticked anew, they'd be offered to the pantry again (D-460).
  Future<void> retick(Map<String, DateTime> ticked) =>
      _db.transaction(() async {
        for (final MapEntry(key: id, value: at) in ticked.entries) {
          await _updateItem(id, ShoppingItemsCompanion(checkedAt: Value(at)));
        }
      });

  /// A period now covers [period]: what you'd already ticked on a shared
  /// plan's own list for its dishes there stays ticked, and what you'd
  /// added by hand comes along (D-283). A tick the period has of its own
  /// wins, on or off.
  Future<void> takeOverShared(PlanPeriod period) => _db.transaction(() async {
    final m = _db.plannedMeals;
    final covered =
        await (_db.select(m)..where(
              (m) =>
                  m.sharedPlanId.isNotNull() &
                  m.deletedAt.isNull() &
                  m.day.isBetweenValues(period.start.iso, period.end.iso) &
                  onMyList(_db),
            ))
            .get();
    for (final planId in {for (final d in covered) d.sharedPlanId!}) {
      final plan = await (_db.select(
        _db.sharedPlans,
      )..where((p) => p.id.equals(planId))).getSingle();
      final lines = buildShoppingLines(
        await _sources(
          m.sharedPlanId.equals(planId) &
              m.day.isBetweenValues(period.start.iso, period.end.iso),
        ).get(),
      );
      final prefix = _tickPrefix(planId);
      Future<List<ShoppingItem>> ticks(Day day, String prefix) =>
          (_db.select(_db.shoppingItems)..where(
                (t) =>
                    t.deletedAt.isNull() &
                    t.name.isNull() &
                    t.tripEnd.equals(day.iso) &
                    t.itemKey.isIn([for (final l in lines) '$prefix${l.key}']),
              ))
              .get();
      final has = {for (final t in await ticks(period.end, '')) t.itemKey};
      for (final t in await ticks(_sharedTicks, prefix)) {
        final key = t.itemKey.substring(prefix.length);
        if (t.checkedAt == null || has.contains(key)) continue;
        await _db
            .into(_db.shoppingItems)
            .insert(
              ShoppingItemsCompanion.insert(
                tripEnd: period.end,
                itemKey: key,
                checkedAt: Value(t.checkedAt),
              ),
            );
      }
      // Earlier ones carry over by themselves (watchItems).
      if (plan.endDay.isAfter(period.end)) {
        await (_db.update(_db.shoppingItems)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.name.isNotNull() &
                  t.checkedAt.isNull() &
                  t.tripEnd.equals(plan.endDay.iso),
            ))
            .write(
              ShoppingItemsCompanion(
                tripEnd: Value(period.end),
                updatedAt: Value(DateTime.now()),
              ),
            );
      }
    }
  });

  Future<void> _updateItem(String id, ShoppingItemsCompanion c) =>
      (_db.update(_db.shoppingItems)..where((t) => t.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );

  // ---------------------------------------------------------------------
  // The owner's choices about items.

  Stream<Map<String, ShoppingPref>> watchPrefs() =>
      _livePrefs().watch().map(_prefsOf);

  Future<Map<String, ShoppingPref>> prefs() async =>
      _prefsOf(await _livePrefs().get());

  SimpleSelectStatement<$ShoppingPrefsTable, ShoppingPrefRow> _livePrefs() =>
      _db.select(_db.shoppingPrefs)..where((p) => p.deletedAt.isNull());

  static Map<String, ShoppingPref> _prefsOf(List<ShoppingPrefRow> rows) => {
    for (final p in rows)
      p.itemKey: ShoppingPref(staple: p.staple, aisle: p.aisle),
  };

  /// Marks [key] as always at home, or not (null: back to the default).
  Future<void> setStaple(String key, bool? staple) =>
      _setPref(key, ShoppingPrefsCompanion(staple: Value(staple)));

  /// Moves [key] to [aisle] (null: back to the guess).
  Future<void> setAisle(String key, Aisle? aisle) =>
      _setPref(key, ShoppingPrefsCompanion(aisle: Value(aisle)));

  Future<void> _setPref(String key, ShoppingPrefsCompanion c) =>
      _db.transaction(() async {
        final existing =
            await (_db.select(_db.shoppingPrefs)
                  ..where((p) => p.deletedAt.isNull() & p.itemKey.equals(key)))
                .getSingleOrNull();
        if (existing == null) {
          await _db
              .into(_db.shoppingPrefs)
              .insert(c.copyWith(itemKey: Value(key)));
        } else {
          await (_db.update(_db.shoppingPrefs)
                ..where((p) => p.id.equals(existing.id)))
              .write(c.copyWith(updatedAt: Value(DateTime.now())));
        }
      });
}
