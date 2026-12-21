import 'package:drift/drift.dart';

import '../../domain/nutrition/food_match.dart';
import '../../domain/nutrition/own_food.dart';
import '../db/database.dart';

/// The owner's own ingredients (D-104). Every change is also handed to the
/// matcher ([useOwnFoods]), so estimates everywhere count them, and the
/// recipe tables are marked changed, so lists that show estimates redo
/// them.
class OwnFoodRepository {
  OwnFoodRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  SimpleSelectStatement<$OwnFoodsTable, OwnFoodRow> _live() =>
      _db.select(_db.ownFoods)
        ..where((f) => f.deletedAt.isNull())
        ..orderBy([
          (f) => OrderingTerm.asc(f.name.lower()),
          (f) => OrderingTerm.asc(f.createdAt),
        ]);

  static OwnFood _of(OwnFoodRow r) => OwnFood(
    id: r.id,
    name: r.name,
    per: parseFoodAmount(r.amount) ?? const FoodAmount(1),
    kcal: r.kcal,
    protein: r.protein,
    fat: r.fat,
    carbs: r.carbs,
    priceCents: r.priceCents,
    priceFor: r.priceAmount == null ? null : parseFoodAmount(r.priceAmount!),
  );

  /// Every own ingredient, by name.
  Stream<List<OwnFood>> watchAll() =>
      _live().watch().map((rows) => [for (final r in rows) _of(r)]);

  Future<List<OwnFood>> all() async => [
    for (final r in await _live().get()) _of(r),
  ];

  /// Hands the saved ones to the matcher. Called once at start, and after
  /// every change here.
  Future<void> publish() async {
    useOwnFoods([for (final f in await all()) f.toFood()]);
    _db.markTablesUpdated([
      _db.recipes,
      _db.recipeIngredients,
      _db.foodLog,
      _db.shoppingItems,
    ]);
  }

  /// Saves [food] (a new one when its id is empty); returns its id.
  Future<String> save(OwnFood food) async {
    final id = food.id.isEmpty ? newId() : food.id;
    final now = _now();
    await _db
        .into(_db.ownFoods)
        .insertOnConflictUpdate(
          OwnFoodsCompanion(
            id: Value(id),
            name: Value(food.name.trim()),
            amount: Value(food.per.text),
            kcal: Value(food.kcal),
            protein: Value(food.protein),
            fat: Value(food.fat),
            carbs: Value(food.carbs),
            priceCents: Value(food.priceCents),
            priceAmount: Value(food.priceFor?.text),
            updatedAt: Value(now),
            deletedAt: const Value(null),
          ),
        );
    await publish();
    return id;
  }

  /// Deletes it (soft); [restore] brings it back.
  Future<void> delete(String id) => _setDeleted(id, _now());

  Future<void> restore(String id) => _setDeleted(id, null);

  Future<void> _setDeleted(String id, DateTime? at) async {
    await (_db.update(_db.ownFoods)..where((f) => f.id.equals(id))).write(
      OwnFoodsCompanion(deletedAt: Value(at), updatedAt: Value(_now())),
    );
    await publish();
  }
}
