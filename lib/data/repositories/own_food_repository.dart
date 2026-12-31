import 'package:drift/drift.dart';

import '../../domain/nutrition/food.dart';
import '../../domain/nutrition/food_match.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/nutrition/serving_nutrition.dart';
import '../../domain/nutrition/usual_serving.dart';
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
    place: r.place,
    bought: BoughtFrom.fromName(r.bought),
    course: ItemCourse.fromSaved(r.course),
  );

  /// Every own ingredient, by name.
  Stream<List<OwnFood>> watchAll() =>
      _live().watch().map((rows) => [for (final r in rows) _of(r)]);

  Future<List<OwnFood>> all() async => [
    for (final r in await _live().get()) _of(r),
  ];

  /// Every own food that stands for a one-line recipe (D-108), by that
  /// recipe's id: what a planned single item's amount is written in
  /// (D-260).
  Stream<Map<String, OwnFood>> watchItemFoods() {
    final f = _db.ownFoods, r = _db.recipes;
    final q = _db.select(f).join([innerJoin(r, r.ownFoodId.equalsExp(f.id))])
      ..where(f.deletedAt.isNull());
    return q.watch().map(
      (rows) => {
        for (final row in rows) row.readTable(r).id: _of(row.readTable(f)),
      },
    );
  }

  /// Restaurant and store food (D-180), each with the id of the one-line
  /// recipe that stands for it (made by [publish]), by place then name.
  Stream<List<BoughtItem>> watchBought() {
    final f = _db.ownFoods, r = _db.recipes;
    final q =
        _db.select(f).join([
            innerJoin(r, r.ownFoodId.equalsExp(f.id) & r.deletedAt.isNull()),
          ])
          ..where(f.deletedAt.isNull() & f.bought.equals('').not())
          ..orderBy([
            OrderingTerm.asc(f.place.lower()),
            OrderingTerm.asc(f.name.lower()),
          ]);
    return q.watch().map(
      (rows) =>
          [
            for (final row in rows)
              BoughtItem(_of(row.readTable(f)), row.readTable(r).id),
          ]..sort((a, b) {
            final p = a.food.place.toLowerCase().compareTo(
              b.food.place.toLowerCase(),
            );
            return p != 0 ? p : compareNames(a.food.name, b.food.name);
          }),
    );
  }

  /// The one-line recipe that stands for own food [foodId] (D-108), to list
  /// it in a recipe's "Goes with" (D-190); null for restaurant food, which
  /// is never a side (D-180), or a deleted food.
  Future<({String id, String title})?> sideItemOf(String foodId) async {
    final f = _db.ownFoods, r = _db.recipes;
    final row =
        await (_db.select(f).join([
                innerJoin(
                  r,
                  r.ownFoodId.equalsExp(f.id) & r.deletedAt.isNull(),
                ),
              ])
              ..where(
                f.id.equals(foodId) &
                    f.deletedAt.isNull() &
                    f.bought.equals(BoughtFrom.restaurant.name).not(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (row == null) return null;
    final recipe = row.readTable(r);
    return (id: recipe.id, title: recipe.title);
  }

  /// Hands the saved ones to the matcher (all but restaurant food, which
  /// is never an ingredient, D-180). Called once at start, and after every
  /// change here.
  Future<void> publish() async {
    final foods = await all();
    useOwnFoods([
      for (final f in foods)
        if (!f.isRestaurant) f.toFood(),
    ]);
    await _syncItems(foods);
    _db.markTablesUpdated([
      _db.recipes,
      _db.recipeIngredients,
      _db.foodLog,
      _db.shoppingItems,
    ]);
  }

  static OwnFoodsCompanion _row(OwnFood food, String id, DateTime now) =>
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
        place: Value(food.place.trim()),
        bought: Value(food.bought?.name ?? ''),
        course: Value(food.course.saved),
        updatedAt: Value(now),
        deletedAt: const Value(null),
      );

  /// Saves [food] (a new one when its id is empty); returns its id.
  Future<String> save(OwnFood food) async {
    final id = food.id.isEmpty ? newId() : food.id;
    await _db.into(_db.ownFoods).insertOnConflictUpdate(_row(food, id, _now()));
    await publish();
    return id;
  }

  /// One of the app's own foods, put on a meal (D-445): saved as a simple
  /// food called [name] at its usual serving, unless there's one of that
  /// name already. Returns its item recipe's id, and the new food's id
  /// ([madeFoodId]; null when it was there), to take it back with.
  Future<({String recipeId, String? madeFoodId})> addBuiltIn(
    Food food, {
    required String name,
  }) async {
    final key = sameNameKey(name);
    final have = (await all())
        .where((f) => !f.isRestaurant && sameNameKey(f.name) == key)
        .firstOrNull;
    final id = have?.id ?? await save(simpleFoodOf(food, name: name));
    return (
      recipeId: (await sideItemOf(id))!.id,
      madeFoodId: have == null ? id : null,
    );
  }

  /// Adds each of [foods] whose name isn't a saved one's (any case), all
  /// at once; returns how many were added (D-130's starter items). Bought
  /// food (D-180) counts the same name at another place as another food.
  Future<int> addMissing(List<OwnFood> foods) async {
    final have = {for (final f in await all()) sameFoodKey(f)};
    final now = _now();
    final rows = [
      for (final f in foods)
        if (have.add(sameFoodKey(f))) _row(f, newId(), now),
    ];
    if (rows.isEmpty) return 0;
    await _db.batch((b) => b.insertAll(_db.ownFoods, rows));
    await publish();
    return rows.length;
  }

  /// Deletes it (soft); [restore] brings it back.
  Future<void> delete(String id) => _setDeleted([id], _now());

  Future<void> restore(String id) => _setDeleted([id], null);

  /// Deletes them all (soft); [restoreAll] brings them back.
  Future<void> deleteAll(List<String> ids) => _setDeleted(ids, _now());

  Future<void> restoreAll(List<String> ids) => _setDeleted(ids, null);

  Future<void> _setDeleted(List<String> ids, DateTime? at) async {
    if (ids.isEmpty) return;
    await (_db.update(_db.ownFoods)..where((f) => f.id.isIn(ids))).write(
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
      // A restaurant's has no ingredient line (nothing to buy or keep, so
      // nothing on the shopping list or in the pantry) and its own cost
      // (D-180).
      final out = food.isRestaurant;
      final line = itemLine(food);
      final title = food.itemTitle;
      final cost = out ? food.servingCents : null;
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
            row.title == title &&
            row.servings == 1 &&
            row.costPerServingCents == cost &&
            row.caloriesPerServing == food.kcal &&
            row.proteinGramsPerServing == food.protein &&
            row.fatGramsPerServing == food.fat &&
            row.carbsGramsPerServing == food.carbs &&
            (out
                ? lines.isEmpty
                : lines.length == 1 &&
                      lines.single.rawText == line.rawText &&
                      lines.single.name == line.name &&
                      lines.single.quantity == line.quantity &&
                      lines.single.unit == line.unit);
        if (same) continue;
      }
      await recipes.saveRecipe(
        RecipeDraft(
          id: row?.id,
          title: title,
          servings: 1,
          nutrition: nutrition,
          costPerServingCents: cost,
          ingredients: [
            if (!out)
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
