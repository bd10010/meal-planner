import 'package:drift/drift.dart';

import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/shopping/shopping_key.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/trips.dart';
import '../db/database.dart';

/// The shopping list (1d, D-036): what the planned meals need, and what
/// the owner ticks, adds and chooses. Only the owner's actions are stored;
/// the list itself is worked out from the meals each time.
class ShoppingRepository {
  ShoppingRepository(this._db);

  final AppDatabase _db;

  /// The ingredient lines of every meal cooked in [period] (planned or
  /// made, not skipped), scaled to the meal's servings. Leftovers, eating
  /// out and the freezer add nothing; nor do deleted recipes.
  Stream<List<ShoppingSource>> watchSources(PlanPeriod period) {
    final m = _db.plannedMeals, r = _db.recipes, i = _db.recipeIngredients;
    final q =
        _db.select(m).join([
            innerJoin(r, r.id.equalsExp(m.recipeId)),
            innerJoin(i, i.recipeId.equalsExp(r.id)),
          ])
          ..where(
            m.deletedAt.isNull() &
                r.deletedAt.isNull() &
                m.day.isBetweenValues(period.start.iso, period.end.iso) &
                m.mode.equalsValue(MealMode.cook) &
                m.status.equalsValue(MealStatus.skipped).not(),
          )
          ..orderBy([
            OrderingTerm.asc(m.day),
            OrderingTerm.asc(m.slot),
            OrderingTerm.asc(m.position),
            OrderingTerm.asc(i.position),
          ]);
    return q.watch().map(
      (rows) => [
        for (final row in rows)
          _source(row.readTable(m), row.readTable(r), row.readTable(i)),
      ],
    );
  }

  static ShoppingSource _source(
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
  );

  /// Saved plans as shopping trips, those that end on or after [from].
  Stream<List<ShoppingTrip>> watchPlanTrips(Day from) {
    final q = _db.select(_db.mealPlans)
      ..where(
        (p) => p.deletedAt.isNull() & p.endDay.isBiggerOrEqualValue(from.iso),
      )
      ..orderBy([(p) => OrderingTerm.asc(p.shoppingDay)]);
    return q.watch().map(
      (plans) => [
        for (final p in plans)
          ShoppingTrip(p.shoppingDay, PlanPeriod(p.startDay, p.endDay)),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Ticks and items added by hand.

  /// What the owner did on the list for the trip ending [tripEnd]: ticks,
  /// items added for it, and items added for earlier trips and never
  /// ticked (they carry over until bought).
  Stream<List<ShoppingItem>> watchItems(Day tripEnd) {
    final q = _db.select(_db.shoppingItems)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            (t.tripEnd.equals(tripEnd.iso) |
                (t.name.isNotNull() &
                    t.checkedAt.isNull() &
                    t.tripEnd.isSmallerThanValue(tripEnd.iso))),
      )
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return q.watch();
  }

  /// Ticks or unticks the item for [key] from the planned meals.
  Future<void> setTicked(Day tripEnd, String key, bool ticked) =>
      _db.transaction(() async {
        final existing =
            await (_db.select(_db.shoppingItems)..where(
                  (t) =>
                      t.deletedAt.isNull() &
                      t.name.isNull() &
                      t.tripEnd.equals(tripEnd.iso) &
                      t.itemKey.equals(key),
                ))
                .get();
        final at = Value(ticked ? DateTime.now() : null);
        if (existing.isEmpty) {
          if (!ticked) return;
          await _db
              .into(_db.shoppingItems)
              .insert(
                ShoppingItemsCompanion.insert(
                  tripEnd: tripEnd,
                  itemKey: key,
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
  /// ticked, for Undo ([retick]).
  Future<List<String>> untickAll(Day tripEnd) => _db.transaction(() async {
    final ticked =
        await (_db.select(_db.shoppingItems)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.tripEnd.equals(tripEnd.iso) &
                  t.checkedAt.isNotNull(),
            ))
            .get();
    for (final t in ticked) {
      await _updateItem(
        t.id,
        const ShoppingItemsCompanion(checkedAt: Value(null)),
      );
    }
    return [for (final t in ticked) t.id];
  });

  /// Ticks the items [ids] again (Undo of [untickAll]).
  Future<void> retick(List<String> ids) => _db.transaction(() async {
    for (final id in ids) {
      await _updateItem(
        id,
        ShoppingItemsCompanion(checkedAt: Value(DateTime.now())),
      );
    }
  });

  Future<void> _updateItem(String id, ShoppingItemsCompanion c) =>
      (_db.update(_db.shoppingItems)..where((t) => t.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );

  // ---------------------------------------------------------------------
  // The owner's choices about items.

  Stream<Map<String, ShoppingPref>> watchPrefs() =>
      (_db.select(
        _db.shoppingPrefs,
      )..where((p) => p.deletedAt.isNull())).watch().map(
        (rows) => {
          for (final p in rows)
            p.itemKey: ShoppingPref(staple: p.staple, aisle: p.aisle),
        },
      );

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
