import 'package:drift/drift.dart';

import '../../domain/nutrition/food_match.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/nutrition/serving_nutrition.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../db/database.dart';
import 'recipe_repository.dart';

/// The owner's own ingredients (D-104). Every change is also handed to the
/// matcher ([useOwnFoods]), so estimates everywhere count them, and the
/// recipe tables are marked changed, so lists that show estimates redo
/// them.
///
/// Each own ingredient also has a one-line recipe that stands for it as a
/// single item (D-108; `recipes.own_food_id`): one serving of its amount,
/// with its numbers. Plans, the shopping list, the pantry and the food log
/// use it like any recipe; the Library never shows it. [publish] keeps
/// them in step: made, changed, deleted and restored with the ingredient.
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
    meals: mealsFromText(r.meals),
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
    final foods = await all();
    useOwnFoods([for (final f in foods) f.toFood()]);
    await _syncItems(foods);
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
            meals: Value(mealsText(food.meals)),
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

  /// The one-line recipe of each own ingredient in [live], made or brought
  /// up to date; those of deleted ones deleted (soft, so Undo of the
  /// ingredient brings back the planned meals with it). Only what changed
  /// is written.
  Future<void> _syncItems(List<OwnFood> live) => _db.transaction(() async {
    final recipes = RecipeRepository(_db);
    final rows =
        await (_db.select(_db.recipes)
              ..where((r) => r.ownFoodId.isNotNull())
              ..orderBy([(r) => OrderingTerm.asc(r.createdAt)]))
            .get();
    final byFood = <String, Recipe>{};
    final now = _now();
    for (final r in rows) {
      // One per ingredient: a second (never made by this code) goes.
      if (byFood.containsKey(r.ownFoodId)) {
        if (r.deletedAt == null) await _setRecipeDeleted(r.id, now);
        continue;
      }
      byFood[r.ownFoodId!] = r;
    }
    final liveIds = {for (final f in live) f.id};
    for (final r in byFood.values) {
      if (!liveIds.contains(r.ownFoodId) && r.deletedAt == null) {
        await _setRecipeDeleted(r.id, now);
      }
    }
    for (final food in live) {
      final row = byFood[food.id];
      final line = itemLine(food);
      final nutrition = ServingNutrition(
        kcal: food.kcal,
        protein: food.protein,
        fat: food.fat,
        carbs: food.carbs,
      );
      if (row != null) {
        if (row.deletedAt != null) await _setRecipeDeleted(row.id, null);
        final lines = await (_db.select(
          _db.recipeIngredients,
        )..where((i) => i.recipeId.equals(row.id))).get();
        final same =
            row.title == food.name.trim() &&
            row.servings == 1 &&
            row.caloriesPerServing == food.kcal &&
            row.proteinGramsPerServing == food.protein &&
            row.fatGramsPerServing == food.fat &&
            row.carbsGramsPerServing == food.carbs &&
            lines.length == 1 &&
            lines.single.rawText == line.rawText &&
            lines.single.name == line.name &&
            lines.single.quantity == line.quantity &&
            lines.single.unit == line.unit;
        if (same) continue;
      }
      await recipes.saveRecipe(
        RecipeDraft(
          id: row?.id,
          title: food.name.trim(),
          servings: 1,
          nutrition: nutrition,
          ingredients: [
            IngredientDraft(
              id: newId(),
              rawText: line.rawText,
              name: line.name,
              quantity: line.quantity,
              unit: line.unit,
            ),
          ],
        ),
        ownFoodId: food.id,
      );
    }
  });

  Future<void> _setRecipeDeleted(String id, DateTime? at) =>
      (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
        RecipesCompanion(deletedAt: Value(at), updatedAt: Value(_now())),
      );
}
